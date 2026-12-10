#!/usr/bin/env python3
"""
SFUI ForeverDungeonJournal Automated Sync & AI Feature Integrator
Polls CurseForge for ForeverDungeonJournal releases (with local zip/extraction caching),
runs deterministic map/data builders, invokes `agy` to integrate any new maps, pins,
loot, quests, or systems while strictly adhering to SFUI's architecture & coding philosophy,
validates Lua syntax and data integrity, and commits/pushes cleanly to main.
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.parse
import urllib.request
import zipfile
from datetime import datetime
from pathlib import Path

SFUI_DIR = Path(__file__).resolve().parent.parent
CFWIDGET_URL = "https://api.cfwidget.com/wow/addons/dungeonjournal"
CF_PROJECT_URL = "https://www.curseforge.com/wow/addons/dungeonjournal"
FDJ_CACHE_DIR = SFUI_DIR / ".agent" / "fdj_cache"
FDJ_CACHE_ADDON_DIR = FDJ_CACHE_DIR / "ForeverDungeonJournal"
FDJ_CACHE_ID_FILE = FDJ_CACHE_DIR / ".cached_file_id"
STATE_FILE = SFUI_DIR / ".agent" / "fdj_sync_state.json"


def load_state() -> dict:
    if STATE_FILE.exists():
        try:
            return json.loads(STATE_FILE.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {
        "last_version": "0.0.0",
        "last_fingerprint": "",
        "last_remote_file_id": None,
        "last_remote_file_name": "",
        "last_run": 0,
        "last_sync": "none",
        "last_sync_time": 0,
        "total_synced": 0,
        "last_summary": "",
    }


def save_state(state: dict) -> None:
    STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
    STATE_FILE.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")


def fetch_remote_metadata() -> dict:
    req = urllib.request.Request(
        CFWIDGET_URL,
        headers={"User-Agent": "sfui-fdj-sync/1.0", "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=20) as resp:
        data = json.loads(resp.read().decode("utf-8"))

    dl = data.get("download") or ((data.get("files") or [None])[0])
    if not isinstance(dl, dict) or not dl.get("id") or not dl.get("name"):
        raise RuntimeError(f"unexpected cfwidget payload from {CFWIDGET_URL}")

    file_id = int(dl["id"])
    fid_str = str(file_id)
    if len(fid_str) < 4:
        raise RuntimeError(f"unexpected CurseForge file_id format: {fid_str}")
    p1 = fid_str[:-3]
    p2 = str(int(fid_str[-3:]))
    qname = urllib.parse.quote(dl["name"])
    urls = [
        f"https://mediafilez.forgecdn.net/files/{p1}/{p2}/{qname}",
        f"https://edge.forgecdn.net/files/{p1}/{p2}/{qname}",
    ]
    return {
        "file_id": file_id,
        "file_name": dl["name"],
        "uploaded_at": dl.get("uploaded_at", ""),
        "filesize": int(dl.get("filesize") or 0),
        "urls": urls,
    }


def _safe_extract_zip(zip_path: Path, dest_dir: Path) -> None:
    dest_real = dest_dir.resolve()
    with zipfile.ZipFile(zip_path, "r") as zf:
        for member in zf.infolist():
            member_path = (dest_dir / member.filename).resolve()
            if member_path != dest_real and dest_real not in member_path.parents:
                raise RuntimeError(f"unsafe zip path detected: {member.filename}")
        zf.extractall(dest_dir)


def download_and_extract_fdj(meta: dict) -> Path:
    FDJ_CACHE_DIR.mkdir(parents=True, exist_ok=True)
    file_id_str = str(meta["file_id"])

    if (
        FDJ_CACHE_ID_FILE.exists()
        and FDJ_CACHE_ID_FILE.read_text(encoding="utf-8").strip() == file_id_str
        and (FDJ_CACHE_ADDON_DIR / "ForeverDungeonJournal.toc").exists()
    ):
        return FDJ_CACHE_ADDON_DIR

    tmp_zip = FDJ_CACHE_DIR / ".download.zip.tmp"
    staging = FDJ_CACHE_DIR / ".staging"
    old_dir = FDJ_CACHE_DIR / ".old"

    last_err = None
    downloaded = False
    for url in meta["urls"]:
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "sfui-fdj-sync/1.0"})
            with urllib.request.urlopen(req, timeout=120) as resp, open(tmp_zip, "wb") as out:
                while True:
                    chunk = resp.read(65536)
                    if not chunk:
                        break
                    out.write(chunk)
            downloaded = True
            break
        except Exception as ex:
            last_err = ex
            if tmp_zip.exists():
                tmp_zip.unlink()

    if not downloaded:
        raise RuntimeError(f"failed to download {meta['file_name']} from CurseForge CDN: {last_err}")

    if staging.exists():
        shutil.rmtree(staging)
    staging.mkdir(parents=True, exist_ok=True)

    try:
        _safe_extract_zip(tmp_zip, staging)
        direct_candidate = staging / "ForeverDungeonJournal"
        if (direct_candidate / "ForeverDungeonJournal.toc").exists():
            extracted_addon = direct_candidate
        else:
            toc_match = next(staging.rglob("ForeverDungeonJournal.toc"), None)
            if toc_match is None:
                raise RuntimeError(f"ForeverDungeonJournal.toc not found in archive {meta['file_name']}")
            extracted_addon = toc_match.parent

        if old_dir.exists():
            shutil.rmtree(old_dir)
        if FDJ_CACHE_ADDON_DIR.exists():
            shutil.move(str(FDJ_CACHE_ADDON_DIR), str(old_dir))
        shutil.move(str(extracted_addon), str(FDJ_CACHE_ADDON_DIR))
        if old_dir.exists():
            shutil.rmtree(old_dir)
        FDJ_CACHE_ID_FILE.write_text(file_id_str + "\n", encoding="utf-8")
    finally:
        if staging.exists():
            shutil.rmtree(staging, ignore_errors=True)
        if tmp_zip.exists():
            tmp_zip.unlink()

    return FDJ_CACHE_ADDON_DIR


def get_fdj_version(fdj_dir: Path) -> str:
    toc = fdj_dir / "ForeverDungeonJournal.toc"
    if not toc.exists():
        return "unknown"
    m = re.search(r"^##\s*Version:\s*(.+)$", toc.read_text(encoding="utf-8", errors="replace"), re.M)
    return m.group(1).strip() if m else "unknown"


def _hash_file_chunks(h: "hashlib._Hash", path: Path) -> None:
    with open(path, "rb") as f:
        while True:
            chunk = f.read(65536)
            if not chunk:
                break
            h.update(chunk)


def compute_fdj_fingerprint(fdj_dir: Path) -> str:
    """Compute a deterministic SHA-256 across FDJ code, data, and media assets."""
    h = hashlib.sha256()
    if not fdj_dir.exists():
        return ""

    paths = []
    for sub in ("ForeverDungeonJournal.toc", "Core/Journal.lua"):
        p = fdj_dir / sub
        if p.exists():
            paths.append(p)
    for folder in ("Data", "Systems"):
        d = fdj_dir / folder
        if d.exists():
            paths.extend(sorted(d.glob("*.lua")))

    for p in paths:
        if p.name == "WalkNet.lua":
            continue
        rel = str(p.relative_to(fdj_dir)).replace("\\", "/")
        h.update(rel.encode("utf-8"))
        _hash_file_chunks(h, p)

    for media_sub in ("Media", "Media/Maps", "Media/MapPatches"):
        md = fdj_dir / media_sub
        if md.exists():
            for f in sorted(md.iterdir()):
                if f.is_file():
                    rel = str(f.relative_to(fdj_dir)).replace("\\", "/")
                    h.update(rel.encode("utf-8"))
                    _hash_file_chunks(h, f)

    return h.hexdigest()


def run_cmd(cmd, cwd=SFUI_DIR, check=True, timeout=None):
    return subprocess.run(cmd, cwd=str(cwd), capture_output=True, text=True, check=check, timeout=timeout)


def notify(summary: str, body: str) -> None:
    try:
        subprocess.run(["notify-send", summary, body], check=False)
    except Exception:
        pass


def get_best_high_model() -> str:
    default_model = "gemini-4-argon-high"
    try:
        res = subprocess.run(["agy", "models"], capture_output=True, text=True, timeout=10, check=False)
        candidates = []
        for line in res.stdout.splitlines():
            m = re.search(r"(gemini-(\d+(?:\.\d+)?)-[a-z0-9-]+-high)\b", line.strip())
            if m:
                model_id = m.group(1)
                ver = float(m.group(2))
                is_non_flash = 0 if "flash" in model_id else 1
                candidates.append((ver, is_non_flash, model_id))
        if candidates:
            candidates.sort(reverse=True)
            return candidates[0][2]
    except Exception:
        pass
    return default_model


def get_diff_report(fdj_dir: Path) -> dict:
    res = run_cmd(
        [sys.executable, str(SFUI_DIR / "scripts" / "import_fdj_data.py"), "--diff-json", "--fdj-dir", str(fdj_dir)],
        check=False,
    )
    if res.returncode == 0 and res.stdout.strip():
        try:
            return json.loads(res.stdout)
        except Exception:
            pass
    return {}


def build_agy_prompt(version: str, diff_report: dict, git_stat: str, fdj_dir: Path, remote_meta: dict | None = None) -> str:
    source_note = (
        f"CurseForge release {remote_meta['file_name']} (file_id={remote_meta['file_id']}, {CF_PROJECT_URL}), cached at {fdj_dir}"
        if remote_meta
        else f"local directory {fdj_dir}"
    )
    return (
        f"ForeverDungeonJournal updated to v{version} from {source_note}.\n"
        f"Our deterministic scripts (`build_dungeon_maps.py`, `import_fdj_data.py`, `pack_dj_camelot.py`) "
        f"have already synced textures, patches, boss/trash loot, quests, and pins.\n\n"
        f"Detected diff before deterministic import:\n{json.dumps(diff_report, indent=2)}\n\n"
        f"Deterministic file changes (`git status --short`):\n{git_stat or '(none)'}\n\n"
        f"Task:\n"
        f"1. Inspect the updated FDJ files under `{fdj_dir}` (`Core/Journal.lua`, `Data/*.lua`, `Systems/*.lua`) "
        f"for any NEW dungeon maps, floor layouts, new quest chains, new boss mechanics/summons, or new features "
        f"that our deterministic scripts did not automatically handle (e.g., new map entries in FDJ_TO_SFUI_ID, "
        f"new UI features, or new utility textures).\n"
        f"2. Only if genuinely needed, adapt and integrate them into `sfui` (`sfui_camelot_ui/dungeonjournal/*`, "
        f"`frames/dungeonjournal/*`, `scripts/build_dungeon_maps.py`, `scripts/import_fdj_data.py`). If the deterministic "
        f"import already handled everything cleanly, make no extra code edits.\n\n"
        f"Mandatory SFUI Project Philosophies (STRICT):\n"
        f"- Strictly lowercase text in all UI strings, tooltips, labels, comments, and commit messages ('no caps').\n"
        f"- NEVER create standalone event frames (`CreateFrame` + `RegisterEvent`). Route ALL events and `RegisterUpdate` "
        f"loops through `sfui.events` (`dispatcher.lua`) with an `_initialized` guard and 0% idle CPU when hidden/inactive.\n"
        f"- Keep heavy cold tables (maps, BLPs) inside the `LoadOnDemand: 1` "
        f"companion addons `sfui_dungeon_maps/` and `sfui_camelot_data/` so main `sfui` startup heap stays minimal.\n"
        f"- WalkNet / dynamic waypoint routing and DungeonPosition (`C_Navigation.GetDistance` trilateration, blocked in 1.60.1 build 71309) are intentionally excluded from `sfui`; do not import or wire them.\n"
        f"- Zero taint & secret-value safety: NEVER inspect, compare, branch on, format, or do math on secret values "
        f"(`sfui.safety.issecretvalue`). Guard any secure attributes with `InCombatLockdown()` and `PLAYER_REGEN_ENABLED`.\n"
        f"- Preserve all `sfui`-exclusive assets & features (`PrismaticTalusMap.blp`, upgrade scoring, wishlist, `sets.lua`, "
        f"`the_barrow_deeps`, `hyjal_summit`, `onyxias_lair`, `pins_camelot_quests.lua`).\n"
        f"- Release protection: Do NOT bump `## Version:` in any `.toc` file, do NOT edit `CHANGELOG.md`, do NOT touch gamepad code.\n"
        f"- Run `luac5.1 -p` (or `luac -p`) on all modified Lua files and `luacheck .` before finishing.\n"
    )


def verify_sfui_lua() -> bool:
    luac_bin = "luac5.1" if subprocess.run(["which", "luac5.1"], capture_output=True).returncode == 0 else "luac"
    syntax = run_cmd(
        ["bash", "-c", f"find . -maxdepth 4 -name '*.lua' -not -path './Libs/*' -exec {luac_bin} -p {{}} +"],
        check=False,
    )
    if syntax.returncode != 0:
        print("syntax check failed:", syntax.stderr)
        return False

    if subprocess.run(["which", "luacheck"], capture_output=True).returncode == 0:
        lc = run_cmd(["luacheck", "."], check=False)
        if lc.returncode != 0:
            print("luacheck failed:", lc.stdout or lc.stderr)
            return False

    smoke = run_cmd(
        [
            "lua5.1",
            "-e",
            (
                '_G.sfui = { isRetail = false }; '
                'dofile("sfui_camelot_data/data/dj_camelot.lua"); '
                'dofile("sfui_camelot_data/data/dj_maps_camelot.lua"); '
                'dofile("sfui_dungeon_maps/data/dungeon_maps_camelot.lua"); '
                'assert(sfui.dj_camelot.maps.shapers_terrace and #sfui.dj_camelot.maps.shapers_terrace.floors >= 2)'
            ),
        ],
        check=False,
    )
    if smoke.returncode != 0:
        print("lua smoke check failed:", smoke.stderr)
        return False
    return True


def main() -> None:
    parser = argparse.ArgumentParser(description="SFUI ForeverDungeonJournal Automated Sync")
    parser.add_argument("--dry-run", action="store_true", help="Simulate without modifying files, invoking agy, or pushing")
    parser.add_argument("--force", action="store_true", help="Run even if remote file_id / FDJ fingerprint matches state")
    parser.add_argument("--seed-baseline", action="store_true", help="Record current FDJ version/fingerprint as synced baseline without modifying files")
    parser.add_argument("--local-dir", help="Override remote CurseForge fetch and scan a local ForeverDungeonJournal directory")
    parser.add_argument("--verbose", action="store_true", help="Print verbose diagnostic details")
    args = parser.parse_args()

    state = load_state()
    state["last_run"] = int(time.time())
    remote_meta = None

    if args.local_dir:
        fdj_dir = Path(args.local_dir)
        if not (fdj_dir / "ForeverDungeonJournal.toc").exists():
            print(f"fdj directory not found: {fdj_dir}")
            return
    else:
        remote_meta = fetch_remote_metadata()
        if (
            not args.force
            and not args.seed_baseline
            and remote_meta["file_id"] == state.get("last_remote_file_id")
            and state.get("last_fingerprint")
        ):
            if not args.dry_run:
                save_state(state)
            print(f"no new dungeonjournal updates (remote file_id={remote_meta['file_id']}).")
            return
        fdj_dir = download_and_extract_fdj(remote_meta)

    version = get_fdj_version(fdj_dir)
    fp = compute_fdj_fingerprint(fdj_dir)

    if args.seed_baseline:
        state["last_version"] = version
        state["last_fingerprint"] = fp
        if remote_meta:
            state["last_remote_file_id"] = remote_meta["file_id"]
            state["last_remote_file_name"] = remote_meta["file_name"]
        state["last_sync"] = f"v{version} baseline"
        state["last_sync_time"] = int(time.time())
        save_state(state)
        print(f"seeded fdj baseline v{version} ({fp[:12]}).")
        return

    if not args.force and fp and fp == state.get("last_fingerprint"):
        if remote_meta:
            state["last_remote_file_id"] = remote_meta["file_id"]
            state["last_remote_file_name"] = remote_meta["file_name"]
        if not args.dry_run:
            save_state(state)
        print("no new dungeonjournal updates.")
        return

    src_desc = f"remote file_id={remote_meta['file_id']} ({remote_meta['file_name']})" if remote_meta else f"local={fdj_dir}"
    print(f"detected fdj state change: v{version} (fp={fp[:12]}, {src_desc})")
    diff_report = get_diff_report(fdj_dir)

    if args.dry_run:
        prompt = build_agy_prompt(version, diff_report, "(dry-run)", fdj_dir, remote_meta=remote_meta)
        print("\n[DRY RUN] Diff summary:")
        print(json.dumps(diff_report, indent=2))
        print("\n[DRY RUN] Generated agy prompt:")
        print("=" * 60)
        print(prompt.strip())
        print("=" * 60)
        return

    # Guard uncommitted working tree changes (matching bugjar-autofix.py)
    status_proc = run_cmd(["git", "status", "--porcelain"], check=False)
    if status_proc.stdout.strip():
        print("working tree has uncommitted changes; skipping fdj auto-sync to avoid disrupting active development.")
        save_state(state)
        return

    try:
        run_cmd(["git", "pull", "--rebase", "origin", "main"], check=False)
        head_before = run_cmd(["git", "rev-parse", "HEAD"], check=False).stdout.strip()

        # 1. Deterministic map/data rebuild
        run_cmd([sys.executable, str(SFUI_DIR / "scripts" / "build_dungeon_maps.py"), "--fdj-dir", str(fdj_dir)], check=True)
        run_cmd([sys.executable, str(SFUI_DIR / "scripts" / "import_fdj_data.py"), "--fdj-dir", str(fdj_dir)], check=True)
        run_cmd([sys.executable, str(SFUI_DIR / "scripts" / "pack_dj_camelot.py")], check=True)

        # 2. Invoke agy for any new maps/systems/quirks beyond deterministic tables
        git_stat = run_cmd(["git", "status", "--short"], check=False).stdout.strip()
        prompt = build_agy_prompt(version, diff_report, git_stat, fdj_dir, remote_meta=remote_meta)
        best_model = get_best_high_model()
        print(f"invoking agy ({best_model}) for fdj v{version} integration check...")
        res = subprocess.run(
            ["agy", "--model", best_model, "--effort", "high", "--print", prompt, "--dangerously-skip-permissions"],
            cwd=str(SFUI_DIR),
            capture_output=True,
            text=True,
            timeout=600,
        )
        print("agy finished. returncode:", res.returncode)

        # 3. Release protection: ensure .toc versions & CHANGELOG.md are never bumped by auto-sync
        run_cmd(
            [
                "git",
                "checkout",
                "--",
                "sfui.toc",
                "sfui_camelot_data/sfui_camelot_data.toc",
                "sfui_camelot_ui/sfui_camelot_ui.toc",
                "CHANGELOG.md",
            ],
            check=False,
        )

        if not verify_sfui_lua():
            print("verification failed! reverting changes.")
            run_cmd(["git", "checkout", "--", "."], check=False)
            save_state(state)
            return

        changes = run_cmd(["git", "status", "--porcelain"], check=False).stdout.strip()
        if changes:
            run_cmd(["git", "add", "-A"], check=True)
            commit_msg = f"feat(dj): sync fdj v{version.lower()} maps & data"
            run_cmd(["git", "commit", "-m", commit_msg], check=True)
            run_cmd(["git", "push", "origin", "main"], check=False)

        head_after = run_cmd(["git", "rev-parse", "HEAD"], check=False).stdout.strip()
        did_sync = bool(head_before and head_after and head_before != head_after)

        state["last_version"] = version
        state["last_fingerprint"] = fp
        if remote_meta:
            state["last_remote_file_id"] = remote_meta["file_id"]
            state["last_remote_file_name"] = remote_meta["file_name"]
        if did_sync:
            state["total_synced"] = state.get("total_synced", 0) + 1
            state["last_sync"] = f"v{version.lower()} synced"
            state["last_sync_time"] = int(time.time())
            state["last_summary"] = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
            notify("SFUI FDJ Sync", f"Synced ForeverDungeonJournal v{version} updates")
        else:
            state["last_sync"] = f"v{version.lower()} up to date"
            state["last_sync_time"] = int(time.time())
        save_state(state)

    except subprocess.TimeoutExpired:
        print("fdj-autosync timed out; reverting working tree.")
        run_cmd(["git", "checkout", "--", "."], check=False)
        save_state(state)
    except Exception as ex:
        print(f"error during fdj-autosync: {ex}")
        run_cmd(["git", "checkout", "--", "."], check=False)
        save_state(state)


if __name__ == "__main__":
    main()
