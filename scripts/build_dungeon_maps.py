#!/usr/bin/env python3
"""Build the sfui_dungeon_maps companion addon: DXT1/DXT5 BLP2 textures and Classic map patch table."""
import argparse
import os
import re
import shutil
import struct
import subprocess
from pathlib import Path
from PIL import Image

REPO_ROOT = Path("/home/james/projects/sfui")
SRC_MEDIA = REPO_ROOT / "media" / "dungeonmaps"
DEFAULT_CACHE_FDJ = REPO_ROOT / ".agent" / "fdj_cache" / "ForeverDungeonJournal"
LEGACY_LOCAL_FDJ = Path("/home/james/Games/World of Warcraft/_forever_/Interface/AddOns/ForeverDungeonJournal")


def resolve_fdj_root(cli_dir: str | None = None) -> Path:
    if cli_dir:
        return Path(cli_dir)
    env_dir = os.environ.get("SFUI_FDJ_DIR")
    if env_dir:
        return Path(env_dir)
    if (DEFAULT_CACHE_FDJ / "ForeverDungeonJournal.toc").exists():
        return DEFAULT_CACHE_FDJ
    return LEGACY_LOCAL_FDJ


FDJ_ROOT = resolve_fdj_root()
FDJ_JOURNAL = FDJ_ROOT / "Core" / "Journal.lua"
FDJ_MAPS_DIR = FDJ_ROOT / "Media" / "Maps"
FDJ_PATCHES = FDJ_ROOT / "Media" / "MapPatches"
OM_DRAWN = Path("/home/james/Games/World of Warcraft/_forever_/Interface/AddOns/OpenMap/Media/Textures/Forever/MapDungeonDrawn")

ADDON_OUT = REPO_ROOT / "sfui_dungeon_maps"
MEDIA_OUT = ADDON_OUT / "media"
PATCH_OUT = MEDIA_OUT / "patches"
DATA_OUT = ADDON_OUT / "data" / "dungeon_maps_camelot.lua"

CUSTOM_MAP_NAMES = [
    "AlcazPrisonMap",
    "AlcazPrisonMap2",
    "BlackmawHoldBurrowMap",
    "BlackmawHoldEldersMap",
    "BlackmawHoldFallenGroveMap",
    "BlackmawHoldFesteringGrottoMap",
    "BlackmawHoldForbiddenMagicMap",
    "BlackmawHoldGroveMap",
    "DalaranCityMap",
    "DalaranUnderbellyMap",
    "DrownedCityAtalByzalMap",
    "DrownedCityMap",
    "ExcavationSiteMap",
    "HallOfThanesMap",
    "KroldokMap",
    "RuinsOfLordaeronMap",
    "ShapersTerraceMap",
    "SunkenTempleMap",
    "UpperBlackrockSpireMap",
    "WailingCavernsFull",
    "ZulFarrakMap",
]

DXT5_MAPS = {"DalaranCityMap", "DalaranUnderbellyMap"}

FDJ_TO_SFUI_DUNGEON = {
    "Blackfathom Deeps": "blackfathom_deeps",
    "Dire Maul: North": "dire_maul_north",
    "Gnomeregan": "gnomeregan",
    "Maraudon": "maraudon",
    "Ragefire Chasm": "ragefire_chasm",
    "Razorfen Kraul": "razorfen_kraul",
    "Scarlet Monastery: Graveyard": "scarlet_monastery_graveyard",
    "Shadowfang Keep": "shadowfang_keep",
    "Stratholme: Living": "stratholme_main",
    "Stratholme: Undead": "stratholme_main",
    "The Deadmines": "the_deadmines",
    "The Stockade": "the_stockade",
}

FDJ_MAP_ALL_TO_SFUI = {
    **FDJ_TO_SFUI_DUNGEON,
    "Alcaz Prison": "alcaz_prison",
    "Blackmaw Hold": "blackmaw_hold",
    "Blackrock Depths": "blackrock_depths",
    "City of Dalaran": "city_of_dalaran",
    "Dire Maul: East": "dire_maul_east",
    "Dire Maul: West": "dire_maul_west",
    "Excavation Site: Wetlands": "excavation_site_wetlands",
    "Hall of Thanes": "hall_of_thanes",
    "Krol'dok Stronghold": "kroldok_stronghold",
    "Razorfen Downs": "razorfen_downs",
    "Ruins of Lordaeron": "ruins_of_lordaeron",
    "Scarlet Monastery: Armory": "scarlet_monastery_armory",
    "Scarlet Monastery: Cathedral": "scarlet_monastery_cathedral",
    "Scarlet Monastery: Library": "scarlet_monastery_library",
    "Scholomance": "scholomance",
    "Shaper's Terrace": "shapers_terrace",
    "Sunken Temple": "sunken_temple",
    "The Drowned City": "the_drowned_city",
    "Uldaman": "uldaman",
    "Upper Blackrock Spire": "upper_blackrock_spire",
    "Wailing Caverns": "wailing_caverns",
    "Zul'Farrak": "zulfarrak",
}

EXTRA_UTILITY_TGAS = [
    ("gate", "MapGate", "dxt5"),
    ("linkArrow", "MapLinkArrow", "dxt5"),
    ("uldamanCommon", "UldamanCommonHallMinimap", "auto"),
    ("uldamanExcavation", "UldamanExcavationMinimap", "auto"),
    ("maraudonVylestem", "MaraudonVylestemVine", "auto"),
]


def encode_blp2(out_path: Path, im: Image.Image, fmt: str) -> None:
    """Encode a power-of-two PIL Image into WoW BLP2 (DXT1 or DXT5 with full mipmaps)."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    w, h = im.size
    assert w > 0 and (w & (w - 1)) == 0, f"non-POT width {w} for {out_path.name}"
    assert h > 0 and (h & (h - 1)) == 0, f"non-POT height {h} for {out_path.name}"

    if fmt == "dxt5":
        im_conv = im.convert("RGBA")
        alpha_depth, alpha_enc, block_bytes = 8, 7, 16
    elif fmt == "dxt1":
        im_conv = im.convert("RGB")
        alpha_depth, alpha_enc, block_bytes = 0, 0, 8
    else:
        raise ValueError(f"unsupported fmt: {fmt}")

    mip_dims = []
    cw, ch = w, h
    while True:
        mip_dims.append((cw, ch))
        if cw == 1 and ch == 1:
            break
        cw = max(1, cw // 2)
        ch = max(1, ch // 2)
    extra_mips = max(0, len(mip_dims) - 1)

    import io
    png_buf = io.BytesIO()
    im_conv.save(png_buf, format="PNG", compress_level=1)

    proc = subprocess.run(
        [
            "/usr/bin/magick",
            "-limit", "thread", "2",
            "-limit", "memory", "256MiB",
            "-limit", "map", "256MiB",
            "png:-",
            "-define", f"dds:compression={fmt}",
            "-define", f"dds:mipmaps={extra_mips}",
            "dds:-",
        ],
        input=png_buf.getvalue(),
        capture_output=True,
        check=True,
    )
    dds = proc.stdout
    if len(dds) < 128 or dds[:4] != b"DDS ":
        raise RuntimeError(f"Unexpected DDS header from magick for {out_path.name}")

    cursor = 128
    header_size = 148 + 1024
    mip_offsets = [0] * 16
    mip_sizes = [0] * 16
    mip_blobs = []
    cur_out = header_size

    for idx, (mw, mh) in enumerate(mip_dims):
        if idx >= 16:
            break
        bw = max(1, (mw + 3) // 4)
        bh = max(1, (mh + 3) // 4)
        sz = bw * bh * block_bytes
        if cursor + sz > len(dds):
            raise RuntimeError(
                f"DDS mip {idx} ({mw}x{mh}) truncated for {out_path.name}: need {cursor + sz}, got {len(dds)}"
            )
        mip_offsets[idx] = cur_out
        mip_sizes[idx] = sz
        mip_blobs.append(dds[cursor : cursor + sz])
        cursor += sz
        cur_out += sz

    header = struct.pack(
        "<4sIBBBBII",
        b"BLP2",
        1,
        2,
        alpha_depth,
        alpha_enc,
        1 if extra_mips > 0 else 0,
        w,
        h,
    )
    table = struct.pack("<16I16I", *(mip_offsets + mip_sizes))
    out_path.write_bytes(header + table + bytes(1024) + b"".join(mip_blobs))


def validate_blp2(path: Path, expected_w: int, expected_h: int) -> None:
    data = path.read_bytes()
    assert len(data) >= 1172, f"file too small: {path}"
    magic, ver, enc, _adepth, _aenc, _mips, w, h = struct.unpack("<4sIBBBBII", data[:20])
    assert magic == b"BLP2" and ver == 1 and enc == 2, f"bad header in {path}: {(magic, ver, enc)}"
    assert (w, h) == (expected_w, expected_h), f"dim mismatch in {path}: {(w, h)} != {(expected_w, expected_h)}"
    offs = struct.unpack("<16I", data[20:84])
    sizes = struct.unpack("<16I", data[84:148])
    total_mips = sum(s for s in sizes if s > 0)
    assert len(data) == 1172 + total_mips, f"byte length mismatch in {path}: {len(data)} != {1172 + total_mips}"
    for off, sz in zip(offs, sizes):
        if sz > 0:
            assert off + sz <= len(data), f"mip out of bounds in {path}"


def parse_fdj_patches():
    """Parse exact per-dungeon, per-floor patches from FDJ Core/Journal.lua."""
    src = FDJ_JOURNAL.read_text(encoding="utf-8")
    start = src.index("FDJ.DUNGEON_MAPS = {")
    end = src.index("FDJ.RenderMapLinks =", start)
    block = src[start:end]

    result = {}
    used_names = set()
    # Split per top-level dungeon key inside FDJ.DUNGEON_MAPS
    entries = list(re.finditer(r'^\s{4}\["([^"]+)"\]\s*=\s*\{', block, re.M))
    for idx, m in enumerate(entries):
        dname = m.group(1)
        seg_start = m.end()
        seg_end = entries[idx + 1].start() if idx + 1 < len(entries) else len(block)
        seg = block[seg_start:seg_end]
        if "patches =" not in seg:
            continue
        assert dname in FDJ_TO_SFUI_DUNGEON, f"unmapped patched dungeon in FDJ: {dname}"
        did = FDJ_TO_SFUI_DUNGEON[dname]

        fl_m = re.search(r'\bfloors\s*=\s*\{(.*?)\n\s{8}\},', seg, re.S)
        assert fl_m, f"could not isolate floors table for {dname}"
        fl_body = fl_m.group(1)
        # Each floor starts with `{ uiMapID = ...`
        floor_chunks = re.findall(r'\{\s*uiMapID\s*=.*?(?=\n\s*\{\s*uiMapID\s*=|\Z)', fl_body, re.S)
        assert floor_chunks, f"no floor chunks matched for {dname}"

        floor_offset = 1 if dname == "Stratholme: Undead" else 0
        floor_patches = result.setdefault(did, {})
        patch_item_re = re.compile(
            r'\{\s*tex\s*=\s*"[^"]*MapPatches\\\\([^"]+)"\s*,'
            r'\s*x0\s*=\s*([0-9.]+)\s*,\s*y0\s*=\s*([0-9.]+)\s*,'
            r'\s*x1\s*=\s*([0-9.]+)\s*,\s*y1\s*=\s*([0-9.]+)'
            r'(?:\s*,\s*alpha\s*=\s*([0-9.]+))?\s*\}'
        )
        for fi, fc in enumerate(floor_chunks, 1):
            plist = []
            for pm in patch_item_re.finditer(fc):
                pname, x0, y0, x1, y1, alpha = pm.groups()
                used_names.add(pname)
                plist.append((pname, float(x0), float(y0), float(x1), float(y1), float(alpha) if alpha else None))
            if plist:
                target_fi = fi + floor_offset
                floor_patches.setdefault(target_fi, []).extend(plist)
        if not floor_patches:
            result.pop(did, None)
    return result, used_names


def parse_fdj_patrols():
    """Parse in-dungeon boss walk/patrol paths from FDJ Core/Journal.lua."""
    src = FDJ_JOURNAL.read_text(encoding="utf-8")
    start = src.index("FDJ.DUNGEON_MAPS = {")
    end = src.index("FDJ.RenderMapLinks =", start)
    block = src[start:end]

    patrols = {}
    entries = list(re.finditer(r'^\s{4}\["([^"]+)"\]\s*=\s*\{', block, re.M))
    walk_re = re.compile(
        r'name\s*=\s*"([^"]+)"[^}]*?floor\s*=\s*(\d+)[^}]*?walk\s*=\s*\{([^}]+)\}',
        re.S,
    )
    for idx, m in enumerate(entries):
        dname = m.group(1)
        did = FDJ_MAP_ALL_TO_SFUI.get(dname)
        if not did:
            continue
        seg = block[m.end():(entries[idx + 1].start() if idx + 1 < len(entries) else len(block))]
        if "walk =" not in seg:
            continue
        floor_offset = 1 if dname == "Stratholme: Undead" else 0
        for wm in walk_re.finditer(seg):
            bname, fl, coords_raw = wm.groups()
            nums = [float(x) for x in re.findall(r'-?[0-9]+(?:\.[0-9]+)?', coords_raw)]
            pts = [(nums[i], nums[i + 1]) for i in range(0, len(nums) - 1, 2)]
            if len(pts) >= 2:
                patrols.setdefault(did, []).append({
                    "boss": bname,
                    "floor": int(fl) + floor_offset,
                    "points": pts,
                })
    return patrols


def main():
    global FDJ_ROOT, FDJ_JOURNAL, FDJ_MAPS_DIR, FDJ_PATCHES
    parser = argparse.ArgumentParser(description="Build sfui_dungeon_maps from ForeverDungeonJournal")
    parser.add_argument("--fdj-dir", help="Path to ForeverDungeonJournal directory")
    args = parser.parse_args()

    FDJ_ROOT = resolve_fdj_root(args.fdj_dir)
    FDJ_JOURNAL = FDJ_ROOT / "Core" / "Journal.lua"
    FDJ_MAPS_DIR = FDJ_ROOT / "Media" / "Maps"
    FDJ_PATCHES = FDJ_ROOT / "Media" / "MapPatches"
    assert FDJ_JOURNAL.exists(), f"missing ForeverDungeonJournal Core/Journal.lua: {FDJ_JOURNAL}"

    total_src = 0
    total_dst = 0

    # 1. Convert existing custom map TGAs (or validate already-built BLP2s if TGAs aren't stored)
    for name in CUSTOM_MAP_NAMES:
        src = SRC_MEDIA / f"{name}.tga"
        dst = MEDIA_OUT / f"{name}.blp"
        if src.exists():
            fmt = "dxt5" if name in DXT5_MAPS else "dxt1"
            with Image.open(src) as im:
                w, h = im.size
                encode_blp2(dst, im, fmt)
            validate_blp2(dst, w, h)
            total_src += src.stat().st_size
            total_dst += dst.stat().st_size
            print(f"map   {name:32s} {fmt.upper():4s} {src.stat().st_size:9,d} -> {dst.stat().st_size:7,d}")
        else:
            assert dst.exists(), f"missing source TGA and built BLP: {dst}"
            validate_blp2(dst, 1024, 1024)
            total_dst += dst.stat().st_size

    # 2. Stitch OpenMap prismatic-talus_1..12.tga -> PrismaticTalusMap.blp
    pt_dst = MEDIA_OUT / "PrismaticTalusMap.blp"
    if (OM_DRAWN / "prismatic-talus_1.tga").exists():
        canvas = Image.new("RGB", (1024, 1024), (0, 0, 0))
        tile_src_bytes = 0
        for i in range(1, 13):
            tp = OM_DRAWN / f"prismatic-talus_{i}.tga"
            assert tp.exists(), f"missing tile {tp}"
            tile_src_bytes += tp.stat().st_size
            col, row = (i - 1) % 4, (i - 1) // 4
            with Image.open(tp) as tim:
                canvas.paste(tim.convert("RGB"), (col * 256, row * 256))
        encode_blp2(pt_dst, canvas, "dxt1")
        validate_blp2(pt_dst, 1024, 1024)
        total_src += tile_src_bytes
        total_dst += pt_dst.stat().st_size
        print(f"map   {'PrismaticTalusMap':32s} DXT1 {tile_src_bytes:9,d} -> {pt_dst.stat().st_size:7,d}")
    else:
        assert pt_dst.exists(), f"missing OpenMap tiles and built BLP: {pt_dst}"
        validate_blp2(pt_dst, 1024, 1024)
        total_dst += pt_dst.stat().st_size

    # 2b. Copy & validate FDJ Shadowfang Keep fresh full-floor BLPs
    for name in ("ShadowfangKeep1Fresh", "ShadowfangKeep313Fresh", "ShadowfangKeep6Fresh"):
        src = FDJ_MAPS_DIR / f"{name}.blp"
        dst = MEDIA_OUT / f"{name}.blp"
        assert src.exists(), f"missing FDJ fresh map BLP: {src}"
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)
        os.chmod(dst, 0o644)
        validate_blp2(dst, 1024, 1024)
        total_src += src.stat().st_size
        total_dst += dst.stat().st_size
        print(f"fresh {name:32s} BLP2 {src.stat().st_size:9,d} -> {dst.stat().st_size:7,d}")

    # 3. Parse and encode the used FDJ MapPatches, pruning stale patches
    patches_by_dungeon, used_names = parse_fdj_patches()
    assert len(used_names) > 0, "expected used patches from FDJ"

    if PATCH_OUT.exists():
        for existing in PATCH_OUT.glob("*.blp"):
            if existing.stem not in used_names:
                existing.unlink()
                print(f"prune {existing.name}")

    patch_src_bytes = 0
    patch_dst_bytes = 0
    for pname in sorted(used_names):
        src = FDJ_PATCHES / f"{pname}.tga"
        assert src.exists(), f"missing FDJ patch TGA: {src}"
        dst = PATCH_OUT / f"{pname}.blp"
        with Image.open(src) as im:
            w, h = im.size
            use_dxt5 = ("A" in im.mode) and (im.getchannel("A").getextrema()[0] < 255)
            fmt = "dxt5" if use_dxt5 else "dxt1"
            encode_blp2(dst, im, fmt)
        validate_blp2(dst, w, h)
        patch_src_bytes += src.stat().st_size
        patch_dst_bytes += dst.stat().st_size
    print(f"patch {len(used_names)} files                        {patch_src_bytes:9,d} -> {patch_dst_bytes:7,d}")

    # 3b. Encode utility & minimap TGAs from FDJ Media/
    extra_tex_meta = {}
    for key, stem, mode in EXTRA_UTILITY_TGAS:
        src = FDJ_ROOT / "Media" / f"{stem}.tga"
        dst = MEDIA_OUT / f"{stem}.blp"
        if src.exists():
            with Image.open(src) as im:
                w, h = im.size
                if mode == "auto":
                    use_dxt5 = ("A" in im.mode) and (im.getchannel("A").getextrema()[0] < 255)
                    fmt = "dxt5" if use_dxt5 else "dxt1"
                else:
                    fmt = mode
                pw = 1 << (w - 1).bit_length()
                ph = 1 << (h - 1).bit_length()
                if (pw, ph) != (w, h):
                    canvas = Image.new("RGBA" if fmt == "dxt5" else "RGB", (pw, ph), (0, 0, 0, 0) if fmt == "dxt5" else (0, 0, 0))
                    canvas.paste(im.convert("RGBA" if fmt == "dxt5" else "RGB"), (0, 0))
                    encode_blp2(dst, canvas, fmt)
                else:
                    encode_blp2(dst, im, fmt)
            validate_blp2(dst, pw, ph)
            total_src += src.stat().st_size
            total_dst += dst.stat().st_size
            extra_tex_meta[key] = (stem, w / pw, h / ph)
            print(f"util  {stem:32s} {fmt.upper():4s} {src.stat().st_size:9,d} -> {dst.stat().st_size:7,d}")
        else:
            assert dst.exists(), f"missing FDJ utility TGA and built BLP: {dst}"
            extra_tex_meta[key] = (stem, 1.0, 1.0)

    # 3c. Parse boss patrol paths
    patrols_by_dungeon = parse_fdj_patrols()

    # 4. Generate sfui_dungeon_maps/data/dungeon_maps_camelot.lua
    DATA_OUT.parent.mkdir(parents=True, exist_ok=True)
    lines = [
        "-- Auto-generated by scripts/build_dungeon_maps.py",
        "sfui = sfui or {}",
        "",
        "sfui.dungeon_maps_pack = {",
        '    texBase = "Interface\\\\AddOns\\\\sfui_dungeon_maps\\\\media\\\\",',
        '    patchBase = "Interface\\\\AddOns\\\\sfui_dungeon_maps\\\\media\\\\patches\\\\",',
        "    extraTex = {",
    ]
    for key, (stem, tr, tb) in extra_tex_meta.items():
        if tr == 1.0 and tb == 1.0:
            lines.append(f'        {key} = "Interface\\\\AddOns\\\\sfui_dungeon_maps\\\\media\\\\{stem}",')
        else:
            lines.append(f'        {key} = {{ tex = "Interface\\\\AddOns\\\\sfui_dungeon_maps\\\\media\\\\{stem}", texRight = {tr:.6f}, texBottom = {tb:.6f} }},')
    lines.extend([
        "    },",
        "    patches = {",
    ])
    for did in sorted(patches_by_dungeon):
        lines.append(f"        {did} = {{")
        for fidx in sorted(patches_by_dungeon[did]):
            items = []
            for pname, x0, y0, x1, y1, alpha in patches_by_dungeon[did][fidx]:
                if alpha is not None:
                    a_str = f"{alpha:g}"
                    items.append(f'{{ "{pname}", {x0:.4f}, {y0:.4f}, {x1:.4f}, {y1:.4f}, {a_str} }}')
                else:
                    items.append(f'{{ "{pname}", {x0:.4f}, {y0:.4f}, {x1:.4f}, {y1:.4f} }}')
            lines.append(f"            [{fidx}] = {{ {', '.join(items)} }},")
        lines.append("        },")
    lines.append("    },")
    lines.append("    patrols = {")
    for did in sorted(patrols_by_dungeon):
        lines.append(f"        {did} = {{")
        for p in patrols_by_dungeon[did]:
            pts_str = ", ".join(f"{{ {x:.4f}, {y:.4f} }}" for x, y in p["points"])
            b_escaped = p["boss"].replace('"', '\\"')
            lines.append(f'            {{ boss = "{b_escaped}", floor = {p["floor"]}, points = {{ {pts_str} }} }},')
        lines.append("        },")
    lines.append("    },")
    lines.append("}")
    DATA_OUT.write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(f"\nTOTAL encoded maps+patches: {total_src + patch_src_bytes:,} -> {total_dst + patch_dst_bytes:,} bytes")
    print(f"Generated {DATA_OUT}")


if __name__ == "__main__":
    main()
