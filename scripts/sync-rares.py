#!/usr/bin/env python3
"""
SFUI Rares, Treasures & Sightings Synchronizer (Camelot / Classic Forever)
Assembles `data/rares_camelot.lua` exclusively from free open online & community sources:
  1. `kemayo/wow-handynotes-forever` GitHub archive (cached in `.agent/wago_cache/`)
     or optional local `--handynotes PATH` seed merged into `data/rares_wowhead.json["seed"]`.
  2. Free Wago Tools `wowf` DB2 (`Item`, `ItemSparse`) + `wowsims/forever` + Nether JSON
     item metadata (`quality`, `is_recipe`).
  3. Nether CDN NPC JSON (`https://nether.wowhead.com/forever/tooltip/npc/<id>`) for
     rare NPC coords, zone, level, and classification (zero Wowhead HTML scraping).
  4. Optional `--rarescanner`, `MANUAL_COORDS`, and SavedVariables sightings.

Usage:
    python3 scripts/sync-rares.py [--handynotes PATH] [--offline]
                                  [--no-item-db] [--sightings PATH]
                                  [--refresh] [--dry-run] [--verbose]
                                  [--only-zone WHID]
"""

import argparse
import datetime
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from sync_core import (
    DATA_DIR,
    REPO_ROOT,
    WAGO_CACHE_DIR,
    fetch_item_metadata_nether,
    fetch_npc_tooltip_nether,
    fetch_wago_db2_csv,
    fetch_wowsims_forever_db,
    load_forever_zones,
    write_lua_atomically,
)

CACHE_FILE = os.path.join(DATA_DIR, "rares_wowhead.json")
LUA_TARGET = os.path.join(DATA_DIR, "rares_camelot.lua")
HANDYNOTES_GITHUB_TARBALL = "https://codeload.github.com/kemayo/wow-handynotes-forever/tar.gz/refs/heads/main"

CHEST_NAME_RE = re.compile(
    r"chest|strongbox|coffer|cache|trunk|footlocker|lockbox|clam|stash|reliquary",
    re.IGNORECASE,
)
SUBTITLE_RE = re.compile(r"\s*<[^>]+>\s*")

# Manual coordinate overrides for unmapped/brand-new rares:
# { npc_id: { ui_map_id: [[x_norm, y_norm], ...] } }
MANUAL_COORDS: dict[int, dict[int, list[list[float]]]] = {}

LUA_JSON_LIB = r"""
local function json_str(s)
    s = tostring(s)
    s = s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\r", "\\r"):gsub("\n", "\\n"):gsub("\t", "\\t")
    return '"' .. s .. '"'
end
local function is_array(t)
    local n = #t
    local cnt = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k > n or math.floor(k) ~= k then return false end
        cnt = cnt + 1
    end
    return cnt == n
end
local function to_json(v)
    local tv = type(v)
    if v == nil then return "null"
    elseif tv == "boolean" then return v and "true" or "false"
    elseif tv == "number" then return tostring(v)
    elseif tv == "string" then return json_str(v)
    elseif tv == "table" then
        if next(v) == nil then return "{}" end
        if is_array(v) then
            local p = {}
            for i = 1, #v do p[i] = to_json(v[i]) end
            return "[" .. table.concat(p, ",") .. "]"
        else
            local keys = {}
            for k in pairs(v) do keys[#keys + 1] = tostring(k) end
            table.sort(keys)
            local p = {}
            for _, k in ipairs(keys) do
                local val = v[k]
                if val == nil then val = v[tonumber(k)] end
                p[#p + 1] = json_str(k) .. ":" .. to_json(val)
            end
            return "{" .. table.concat(p, ",") .. "}"
        end
    end
    return "null"
end
"""

DUMP_SIGHTINGS_LUA = LUA_JSON_LIB + r"""
dofile("__PATH__")
local s = SfuiDB and SfuiDB.rares and SfuiDB.rares.sightings or {}
print(to_json(s))
"""

DUMP_HANDYNOTES_LUA = LUA_JSON_LIB + r"""
local dir = "__DIR__"
local ns = {}
assert(loadfile(dir .. "/data.lua"))("HN", ns)
assert(loadfile(dir .. "/loot.lua"))("HN", ns)
assert(loadfile(dir .. "/zones.lua"))("HN", ns)
print(to_json({
    points   = ns.points or {},
    loot     = ns.loot or {},
    newZones = ns.newZones or {},
    wanted   = ns.wanted or {},
}))
"""

DUMP_RARESCANNERS_LUA = LUA_JSON_LIB + r"""
local dir = "__DIR__"
local priv = {}
assert(loadfile(dir .. "/Tables/NpcInfoTables.lua"))("RS", priv)
local out = {}
for id, info in pairs(priv.NPC_INFO or {}) do
    if type(info) == "table" then
        local byZone = {}
        if type(info.zoneID) == "number" and info.zoneID > 0 then
            if type(info.overlay) == "table" and #info.overlay > 0 then
                byZone[info.zoneID] = info.overlay
            end
        elseif type(info.zoneID) == "table" then
            for z, zinfo in pairs(info.zoneID) do
                if type(z) == "number" and z > 0 and type(zinfo) == "table"
                    and type(zinfo.overlay) == "table" and #zinfo.overlay > 0 then
                    byZone[z] = zinfo.overlay
                end
            end
        end
        if next(byZone) ~= nil then
            out[tostring(id)] = byZone
        end
    end
end
print(to_json(out))
"""


class WowheadBlockedError(RuntimeError):
    """Raised when Wowhead blocks or challenges requests consecutively."""


def _lua_str(s: str) -> str:
    s = (s or "").replace("\\", "\\\\").replace('"', '\\"').replace("\r", "").replace("\n", " ")
    return f'"{s}"'


def _encode_coord(x: float, y: float) -> str:
    ix = max(0, min(9999, int(round(x * 10000.0))))
    iy = max(0, min(9999, int(round(y * 10000.0))))
    return f"{ix:04d}{iy:04d}"


def _decode_coord_pair(c_str: str) -> tuple[float, float]:
    val = int(c_str)
    return (val // 10000) / 10000.0, (val % 10000) / 10000.0


def _load_cache() -> dict:
    if os.path.exists(CACHE_FILE):
        try:
            with open(CACHE_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                data.setdefault("zones", {})
                data.setdefault("npcs", {})
                data.setdefault("objects", {})
                data.setdefault("items", {})
                data.setdefault("seed", {})
                data.setdefault("rs_overlays", {})
                return data
        except Exception:
            pass
    return {"zones": {}, "npcs": {}, "objects": {}, "items": {}, "seed": {}, "rs_overlays": {}}


def _save_cache(cache: dict):
    os.makedirs(DATA_DIR, exist_ok=True)
    tmp = CACHE_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(cache, f, indent=1, sort_keys=True)
    os.replace(tmp, CACHE_FILE)


def _extract_mapper_coords(html: str, valid_uimaps: set[int]) -> dict[str, list[list[float]]]:
    """Parses g_mapperData into { str(uiMapId): [[x_norm, y_norm], ...] }."""
    coords_by_map: dict[str, list[list[float]]] = {}
    for m in re.finditer(r"(?:var\s+)?g_mapperData\s*=\s*(\{.*?\});", html, re.DOTALL):
        raw = m.group(1)
        data = None
        try:
            data = json.loads(raw)
        except Exception:
            try:
                data = parse_relaxed_json(raw)
            except Exception:
                data = None
        if not isinstance(data, dict):
            continue
        for _wh_zid, entries in data.items():
            if not isinstance(entries, list):
                continue
            for entry in entries:
                if not isinstance(entry, dict):
                    continue
                uimap = entry.get("uiMapId")
                if not uimap:
                    continue
                uimap = int(uimap)
                if uimap not in valid_uimaps:
                    continue
                pts = entry.get("coords") or []
                key = str(uimap)
                bucket = coords_by_map.setdefault(key, [])
                for pt in pts:
                    if isinstance(pt, (list, tuple)) and len(pt) >= 2:
                        try:
                            x = round(float(pt[0]) / 100.0, 4)
                            y = round(float(pt[1]) / 100.0, 4)
                            if 0.0 <= x <= 1.0 and 0.0 <= y <= 1.0:
                                bucket.append([x, y])
                        except (TypeError, ValueError):
                            pass
        if coords_by_map:
            break
    return coords_by_map


def _filter_and_sort_drops(rows: list[dict], cap: int) -> list[list]:
    """
    Keeps notable/useful drops:
      quality >= 3, OR classs == 9 (recipe), OR (quality == 2 and pct >= 2.0),
      OR forever-new (id >= 200000 or envChange new/changed).
    Returns sorted list of [itemID, pct, quality, isNewInt, classs].
    """
    seen_ids: set[int] = set()
    kept: list[list] = []
    for row in rows:
        if not isinstance(row, dict):
            continue
        item_id = int(row.get("id") or 0)
        if item_id <= 0 or item_id in seen_ids:
            continue
        seen_ids.add(item_id)

        quality = int(row.get("quality") or 0)
        classs = int(row.get("classs") or 0)
        cnt = row.get("count")
        outof = row.get("outof")
        if cnt is not None and outof is not None and float(outof) > 0:
            pct = round((float(cnt) / float(outof)) * 100.0, 1)
        else:
            pct = 0.0

        env_status = ((row.get("envChange") or {}).get("status") or "").lower()
        is_new = (item_id >= 200000) or (env_status in ("new", "changed"))

        keep = (
            quality >= 3
            or classs == 9
            or (quality == 2 and pct >= 2.0)
            or is_new
        )
        if keep:
            kept.append([item_id, pct, quality, 1 if is_new else 0, classs])

    kept.sort(key=lambda d: (-d[2], -d[1], d[0]))
    return kept[:cap]


def _cluster_rare_coords(pts: list[list[float]], radius: float = 0.03, max_total: int = 8) -> list[list[float]]:
    """
    Greedy-clusters rare spawns at radius 0.03.
    Primary coord = member nearest centroid of the largest cluster.
    Then adds one representative per other cluster (nearest centroid), up to max_total.
    """
    if not pts:
        return []

    # Deduplicate exact/near-identical raw coords first
    unique_pts: list[list[float]] = []
    seen_codes: set[str] = set()
    for p in pts:
        code = _encode_coord(p[0], p[1])
        if code not in seen_codes:
            seen_codes.add(code)
            unique_pts.append([p[0], p[1]])

    clusters: list[list[list[float]]] = []
    centroids: list[list[float]] = []

    for pt in unique_pts:
        placed = False
        for i, c in enumerate(centroids):
            dx = pt[0] - c[0]
            dy = pt[1] - c[1]
            if math.hypot(dx, dy) <= radius:
                cl = clusters[i]
                cl.append(pt)
                n = len(cl)
                centroids[i] = [
                    sum(p[0] for p in cl) / n,
                    sum(p[1] for p in cl) / n,
                ]
                placed = True
                break
        if not placed:
            clusters.append([pt])
            centroids.append([pt[0], pt[1]])

    # Sort clusters largest first (tie-break determinism by centroid)
    indexed = list(enumerate(clusters))
    indexed.sort(key=lambda pair: (-len(pair[1]), centroids[pair[0]][0], centroids[pair[0]][1]))

    reps: list[list[float]] = []
    for cl_idx, cl in indexed:
        cx, cy = centroids[cl_idx]
        best = min(cl, key=lambda p: (p[0] - cx) ** 2 + (p[1] - cy) ** 2)
        reps.append(best)
        if len(reps) >= max_total:
            break
    return reps


def _dedupe_treasure_coords(pts: list[list[float]], grid: float = 0.002) -> list[list[float]]:
    out: list[list[float]] = []
    seen: set[tuple[int, int]] = set()
    for p in pts:
        gx = int(round(p[0] / grid))
        gy = int(round(p[1] / grid))
        if (gx, gy) not in seen:
            seen.add((gx, gy))
            out.append([round(gx * grid, 4), round(gy * grid, 4)])
    out.sort(key=lambda p: (p[0], p[1]))
    return out


def _run_lua_json(script: str, warn_label: str) -> dict:
    lua_bin = shutil.which("lua5.1") or shutil.which("lua")
    if not lua_bin:
        print(f"Warning: lua5.1/lua binary not found; skipping {warn_label}.", file=sys.stderr)
        return {}
    proc = subprocess.run([lua_bin, "-e", script], capture_output=True, text=True)
    if proc.returncode != 0:
        print(f"Warning: failed to run {warn_label}: {proc.stderr}", file=sys.stderr)
        return {}
    try:
        data = json.loads(proc.stdout.strip() or "{}")
        return data if isinstance(data, dict) else {}
    except Exception as e:
        print(f"Warning: could not decode {warn_label} JSON: {e}", file=sys.stderr)
        return {}


def _load_sightings_file(path: str) -> dict:
    abs_path = os.path.abspath(path).replace("\\", "\\\\").replace('"', '\\"')
    script = DUMP_SIGHTINGS_LUA.replace("__PATH__", abs_path)
    return _run_lua_json(script, f"sightings {path}")


def _resolve_handynotes_dir(path: str) -> str:
    abs_path = os.path.abspath(path)
    if os.path.exists(os.path.join(abs_path, "data.lua")):
        return abs_path
    nested = os.path.join(abs_path, "HandyNotes_RaresTreasuresForever")
    if os.path.exists(os.path.join(nested, "data.lua")):
        return nested
    raise FileNotFoundError(f"Could not find data.lua in HandyNotes path: {path}")


def _dedupe_ordered_coords(pts: list[list[float]], max_total: int = 8) -> list[list[float]]:
    out: list[list[float]] = []
    seen: set[str] = set()
    for pt in pts:
        x = round(float(pt[0]), 4)
        y = round(float(pt[1]), 4)
        if not (0.0 <= x <= 1.0 and 0.0 <= y <= 1.0):
            continue
        code = _encode_coord(x, y)
        if code not in seen:
            seen.add(code)
            out.append([x, y])
            if len(out) >= max_total:
                break
    return out


def _load_handynotes_seed(path: str, verbose: bool = False) -> dict:
    hn_dir = _resolve_handynotes_dir(path)
    esc_dir = hn_dir.replace("\\", "\\\\").replace('"', '\\"')
    raw = _run_lua_json(DUMP_HANDYNOTES_LUA.replace("__DIR__", esc_dir), f"HandyNotes {hn_dir}")
    if not raw:
        return {}

    new_zones = {int(k) for k, v in (raw.get("newZones") or {}).items() if v}
    loot_tbl = raw.get("loot") or {}

    def extract_drops(prefix: str, eid: int) -> list[list]:
        rows = (loot_tbl.get(f"{prefix}:{eid}") or {}).get("i") or []
        out = []
        seen_i = set()
        for r in rows:
            if not isinstance(r, list) or not r:
                continue
            iid = int(r[0] or 0)
            if iid <= 0 or iid in seen_i:
                continue
            seen_i.add(iid)
            pct = round(float(r[1] or 0), 2) if len(r) >= 2 else 0.0
            obs = 1 if (len(r) >= 3 and r[2]) else 0
            out.append([iid, pct, obs])
        return out

    rare_prim: dict[int, dict[int, list[list[float]]]] = {}
    rare_alts: dict[int, dict[int, list[list[float]]]] = {}
    seed_rares: dict[str, dict] = {}
    treas_pts: dict[int, dict[int, list[list[float]]]] = {}
    seed_treasures: dict[str, dict] = {}

    points = raw.get("points") or {}
    for m_str, entries in points.items():
        if not str(m_str).isdigit() or not isinstance(entries, dict):
            continue
        mid = int(m_str)
        for c_str, entry in entries.items():
            if not str(c_str).isdigit() or not isinstance(entry, dict):
                continue
            c_int = int(c_str)
            px, py = (c_int // 10000) / 10000.0, (c_int % 10000) / 10000.0
            if not (0.0 <= px <= 1.0 and 0.0 <= py <= 1.0):
                continue
            eid = int(entry.get("id") or 0)
            if eid <= 0:
                continue
            kind = entry.get("k")
            clean_name = SUBTITLE_RE.sub("", str(entry.get("n") or "")).strip().lower()

            if kind == "rare":
                rkey = str(eid)
                lv = int(entry.get("lv") or 0)
                rec = seed_rares.setdefault(rkey, {
                    "name": clean_name or f"rare {eid}",
                    "minlevel": lv,
                    "maxlevel": lv,
                    "elite": False,
                    "new": (eid >= 200000) or (mid in new_zones),
                    "coords": {},
                    "drops_raw": extract_drops("rare", eid),
                })
                if clean_name and rec["name"].startswith("rare "):
                    rec["name"] = clean_name
                if lv > 0:
                    rec["minlevel"] = lv if rec["minlevel"] <= 0 else min(rec["minlevel"], lv)
                    rec["maxlevel"] = max(rec["maxlevel"], lv)
                if entry.get("el"):
                    rec["elite"] = True
                if mid in new_zones or eid >= 200000:
                    rec["new"] = True

                rare_prim.setdefault(eid, {}).setdefault(mid, []).append([px, py])
                for a_val in entry.get("alt") or []:
                    try:
                        ai = int(a_val)
                        ax, ay = (ai // 10000) / 10000.0, (ai % 10000) / 10000.0
                        if 0.0 <= ax <= 1.0 and 0.0 <= ay <= 1.0:
                            rare_alts.setdefault(eid, {}).setdefault(mid, []).append([ax, ay])
                    except (TypeError, ValueError):
                        pass

            elif kind == "treasure":
                okey = str(eid)
                rec = seed_treasures.setdefault(okey, {
                    "name": clean_name or f"treasure {eid}",
                    "new": (eid >= 200000) or (mid in new_zones),
                    "coords": {},
                    "drops_raw": extract_drops("treasure", eid),
                })
                if mid in new_zones or eid >= 200000:
                    rec["new"] = True
                treas_pts.setdefault(eid, {}).setdefault(mid, []).append([px, py])

    for eid, by_m in rare_prim.items():
        rec = seed_rares[str(eid)]
        for mid, p_pts in by_m.items():
            combined = list(p_pts) + list((rare_alts.get(eid) or {}).get(mid) or [])
            deduped = _dedupe_ordered_coords(combined, max_total=8)
            if deduped:
                rec["coords"][str(mid)] = deduped

    for eid, by_m in treas_pts.items():
        rec = seed_treasures[str(eid)]
        for mid, pts in by_m.items():
            deduped = _dedupe_treasure_coords(pts, grid=0.002)
            if deduped:
                rec["coords"][str(mid)] = deduped

    for nid_str, w_name in (raw.get("wanted") or {}).items():
        if not str(nid_str).isdigit():
            continue
        nid = int(nid_str)
        rkey = str(nid)
        if rkey not in seed_rares:
            seed_rares[rkey] = {
                "name": SUBTITLE_RE.sub("", str(w_name or "")).strip().lower() or f"rare {nid}",
                "minlevel": 1,
                "maxlevel": 1,
                "elite": False,
                "new": True,
                "coords": {},
                "drops_raw": extract_drops("rare", nid),
            }

    if verbose:
        print(f"[HandyNotes Seed] rares={len(seed_rares)}, treasures={len(seed_treasures)} from {hn_dir}")

    return {"rares": seed_rares, "treasures": seed_treasures}


def _load_item_metadata(
    item_ids: set[int],
    cache: dict,
    refresh: bool = False,
    no_item_db: bool = False,
    verbose: bool = False,
):
    """Resolves rare/treasure drop item quality and recipe class using Wago DB2 (`Item`, `ItemSparse`) + WowSims + Nether JSON."""
    items_cache = cache.setdefault("items", {})
    missing = sorted(iid for iid in item_ids if str(iid) not in items_cache)
    if not missing or no_item_db:
        return

    item_rows = fetch_wago_db2_csv("Item", refresh=False)
    sparse_rows = fetch_wago_db2_csv("ItemSparse", refresh=False)
    cls_by_id = {int(r["ID"]): int(r.get("ClassID") or 0) for r in item_rows if str(r.get("ID") or "").isdigit()}
    qual_by_id = {int(r["ID"]): int(r.get("OverallQualityID") or 1) for r in sparse_rows if str(r.get("ID") or "").isdigit()}
    wdb = fetch_wowsims_forever_db(refresh=False)
    w_qual = {int(it["id"]): int(it.get("quality") or 1) for it in (wdb.get("items") or []) if isinstance(it, dict) and it.get("id")}

    resolved = 0
    still_missing = []
    for iid in missing:
        q = qual_by_id.get(iid) or w_qual.get(iid)
        is_rec = 1 if cls_by_id.get(iid) == 9 else 0
        if q is not None:
            items_cache[str(iid)] = [int(q), is_rec]
            resolved += 1
        else:
            still_missing.append(iid)

    for iid in still_missing[:40]:
        meta = fetch_item_metadata_nether(iid)
        if meta:
            items_cache[str(iid)] = [int(meta.get("quality", 1)), 1 if cls_by_id.get(iid) == 9 else 0]
            resolved += 1

    if verbose and resolved:
        print(f"[Open ItemDB] resolved {resolved}/{len(missing)} items from Wago DB2 / WowSims / Nether.")


def _fetch_online_handynotes_seed(refresh: bool = False, verbose: bool = False) -> dict | None:
    """
    Fetches and parses `kemayo/wow-handynotes-forever` directly from GitHub tarball (1 HTTP request),
    extracting `ns.<ZONE>` uiMapIDs and `[coord8] = { npc=..., loot={...} }` rare/treasure points.
    """
    cache_dir = os.path.join(WAGO_CACHE_DIR, "handynotes_forever")
    os.makedirs(cache_dir, exist_ok=True)
    tgz_path = os.path.join(cache_dir, "main.tar.gz")
    stale = refresh or (not os.path.exists(tgz_path)) or ((time.time() - os.path.getmtime(tgz_path)) > 43200)

    if stale:
        if verbose:
            print(f"[HandyNotes GitHub] Downloading {HANDYNOTES_GITHUB_TARBALL}...")
        try:
            tmp = tgz_path + ".tmp"
            req = urllib.request.Request(HANDYNOTES_GITHUB_TARBALL, headers={"User-Agent": "sfui-sync/2.0"})
            with urllib.request.urlopen(req, timeout=25) as resp, open(tmp, "wb") as out_f:
                out_f.write(resp.read())
            os.replace(tmp, tgz_path)
        except Exception as e:
            if verbose:
                print(f"Warning: could not fetch kemayo/wow-handynotes-forever ({e}); using cache if present.", file=sys.stderr)

    if not os.path.exists(tgz_path):
        return None

    constants_text = ""
    zone_texts: dict[str, str] = {}
    try:
        with tarfile.open(tgz_path, "r:gz") as tf:
            for member in tf.getmembers():
                if not member.isfile():
                    continue
                nm = member.name.replace("\\", "/")
                if nm.endswith("/constants.lua") or nm == "constants.lua":
                    f = tf.extractfile(member)
                    if f:
                        constants_text = f.read().decode("utf-8", errors="ignore")
                elif "/zones/" in nm and nm.endswith(".lua"):
                    f = tf.extractfile(member)
                    if f:
                        zone_texts[os.path.basename(nm)] = f.read().decode("utf-8", errors="ignore")
    except Exception as e:
        if verbose:
            print(f"Warning: failed reading {tgz_path}: {e}", file=sys.stderr)
        return None

    zone_const_to_uimap: dict[str, int] = {}
    for m in re.finditer(r"\bns\.([A-Z0-9_]+)\s*=\s*(\d+)", constants_text):
        zone_const_to_uimap[m.group(1)] = int(m.group(2))

    seed_rares: dict[str, dict] = {}
    for _, text in sorted(zone_texts.items()):
        m_reg = re.search(r"ns\.RegisterPoints\s*\(\s*ns\.([A-Z0-9_]+)\s*,", text)
        if not m_reg:
            continue
        uimap = zone_const_to_uimap.get(m_reg.group(1))
        if not uimap:
            continue
        m_str = str(uimap)

        lines = text.splitlines()
        cur_coord = None
        cur_name = None
        cur_coords: list[list[float]] = []
        cur_npc = None
        cur_loot: list[list] = []
        in_loot = False

        def flush_entry():
            nonlocal cur_coord, cur_name, cur_coords, cur_npc, cur_loot, in_loot
            if cur_npc and cur_coords:
                nkey = str(cur_npc)
                rec = seed_rares.setdefault(nkey, {
                    "name": (cur_name or f"rare {cur_npc}").lower(),
                    "minlevel": 0,
                    "maxlevel": 0,
                    "elite": False,
                    "new": cur_npc >= 200000,
                    "coords": {},
                    "drops_raw": [],
                })
                c_list = rec["coords"].setdefault(m_str, [])
                for pt in cur_coords:
                    if pt not in c_list:
                        c_list.append(pt)
                seen_iids = {d[0] for d in rec["drops_raw"]}
                for d in cur_loot:
                    if d[0] not in seen_iids:
                        rec["drops_raw"].append(d)
                        seen_iids.add(d[0])
            cur_coord, cur_name, cur_coords, cur_npc, cur_loot, in_loot = None, None, [], None, [], False

        for ln in lines:
            m_pt = re.match(r"^\s*\[(\d{8})\]\s*=\s*\{(?:\s*--\s*(.+))?$", ln)
            if m_pt:
                flush_entry()
                c8 = m_pt.group(1)
                cur_coord = [round(int(c8[:4]) / 10000.0, 4), round(int(c8[4:]) / 10000.0, 4)]
                cur_coords = [cur_coord]
                cur_name = (m_pt.group(2) or "").strip() or None
                continue
            if cur_coord is None:
                continue
            if re.match(r"^\s*\},?\s*$", ln):
                if in_loot:
                    in_loot = False
                else:
                    flush_entry()
                continue
            m_multi = re.match(r"^\s*--\s*\[([0-9,\s]+)\]\s*$", ln)
            if m_multi:
                for tok in re.findall(r"\b(\d{8})\b", m_multi.group(1)):
                    pt = [round(int(tok[:4]) / 10000.0, 4), round(int(tok[4:]) / 10000.0, 4)]
                    if pt not in cur_coords:
                        cur_coords.append(pt)
                continue
            m_npc = re.search(r"\bnpc\s*=\s*(\d+)", ln)
            if m_npc:
                cur_npc = int(m_npc.group(1))
                continue
            if re.search(r"\bloot\s*=\s*\{", ln):
                if "}" in ln.split("{", 1)[1]:
                    for iid_s in re.findall(r"\b(\d+)\b", ln.split("{", 1)[1]):
                        cur_loot.append([int(iid_s), 0.0, True])
                else:
                    in_loot = True
                continue
            if in_loot:
                m_it = re.match(r"^\s*(\d+)\s*,", ln)
                if m_it:
                    cur_loot.append([int(m_it.group(1)), 0.0, True])
        flush_entry()

    if verbose:
        print(f"[HandyNotes GitHub] parsed rares={len(seed_rares)} from kemayo/wow-handynotes-forever")
    return {"rares": seed_rares, "treasures": {}}


def _merge_seeds_additive(base_seed: dict, extra_seed: dict) -> dict:
    """Merges `extra_seed` into `base_seed` without deleting existing rares, spawns, treasures, or drops."""
    base_seed = base_seed or {}
    out = {
        "rares": {str(k): dict(v) for k, v in (base_seed.get("rares") or {}).items()},
        "treasures": {str(k): dict(v) for k, v in (base_seed.get("treasures") or {}).items()},
    }
    for k, erec in (extra_seed.get("rares") or {}).items():
        if k not in out["rares"]:
            out["rares"][k] = dict(erec)
        else:
            cur = out["rares"][k]
            cur_coords = cur.setdefault("coords", {})
            for m_str, pts in (erec.get("coords") or {}).items():
                dest = cur_coords.setdefault(str(m_str), [])
                for pt in pts:
                    if pt not in dest:
                        dest.append(pt)
            cur_drops = cur.setdefault("drops_raw", [])
            seen_iids = {d[0] for d in cur_drops if isinstance(d, list) and d}
            for d in (erec.get("drops_raw") or []):
                if isinstance(d, list) and d and d[0] not in seen_iids:
                    cur_drops.append(d)
                    seen_iids.add(d[0])
    return out


def _filter_seed_drops(raw_drops: list[list], items_cache: dict, cap: int) -> list[list]:
    kept: list[list] = []
    seen: set[int] = set()
    for r in raw_drops:
        if not isinstance(r, list) or not r:
            continue
        iid = int(r[0] or 0)
        if iid <= 0 or iid in seen:
            continue
        seen.add(iid)
        pct = round(float(r[1] or 0), 1) if len(r) >= 2 else 0.0
        obs = bool(r[2]) if len(r) >= 3 else False
        meta = items_cache.get(str(iid))
        q = int(meta[0]) if meta else 1
        is_rec = int(meta[1]) if (meta and len(meta) >= 2) else 0
        is_new = 1 if iid >= 200000 else 0
        if q >= 3 or is_rec == 1 or is_new == 1 or (q == 2 and (pct >= 2.0 or obs)):
            kept.append([iid, pct, q, is_new, 9 if is_rec == 1 else 0])
    kept.sort(key=lambda d: (-d[2], -d[1], d[0]))
    return kept[:cap]


def _merge_drops(primary: list[list], secondary: list[list], cap: int) -> list[list]:
    by_id: dict[int, list] = {}
    for src in (primary or [], secondary or []):
        for d in src:
            if not isinstance(d, list) or len(d) < 4:
                continue
            iid = int(d[0])
            pct = float(d[1] or 0)
            q = int(d[2] or 0)
            is_new = int(d[3] or 0)
            cls = int(d[4] or 0) if len(d) >= 5 else 0
            cur = by_id.get(iid)
            if cur is None:
                by_id[iid] = [iid, pct, q, is_new, cls]
            else:
                cur[1] = max(cur[1], pct)
                cur[2] = max(cur[2], q)
                cur[3] = max(cur[3], is_new)
                cur[4] = 9 if (cur[4] == 9 or cls == 9) else max(cur[4], cls)
    merged = sorted(by_id.values(), key=lambda d: (-d[2], -d[1], d[0]))
    return merged[:cap]


def _resolve_rarescanner_dir(path: str) -> str:
    abs_path = os.path.abspath(path)
    if os.path.exists(os.path.join(abs_path, "Tables", "NpcInfoTables.lua")):
        return abs_path
    nested = os.path.join(abs_path, "RareScanner")
    if os.path.exists(os.path.join(nested, "Tables", "NpcInfoTables.lua")):
        return nested
    raise FileNotFoundError(f"Could not find Tables/NpcInfoTables.lua in RareScanner path: {path}")


def _load_rarescanner_overlays(path: str, verbose: bool = False) -> dict[str, dict[str, list[list[float]]]]:
    rs_dir = _resolve_rarescanner_dir(path)
    esc_dir = rs_dir.replace("\\", "\\\\").replace('"', '\\"')
    raw = _run_lua_json(DUMP_RARESCANNERS_LUA.replace("__DIR__", esc_dir), f"RareScanner {rs_dir}")
    if not raw:
        return {}

    overlays: dict[str, dict[str, list[list[float]]]] = {}
    zone_count = 0
    for nid_str, by_zone in raw.items():
        if not str(nid_str).isdigit() or not isinstance(by_zone, dict):
            continue
        npc_zones: dict[str, list[list[float]]] = {}
        for mid_str, coord_list in by_zone.items():
            if not str(mid_str).isdigit() or not isinstance(coord_list, list):
                continue
            pts: list[list[float]] = []
            seen: set[str] = set()
            for entry in coord_list:
                if not isinstance(entry, str) or "-" not in entry:
                    continue
                x_s, y_s = entry.split("-", 1)
                try:
                    x = round(int(x_s) / 10000.0, 4)
                    y = round(int(y_s) / 10000.0, 4)
                except ValueError:
                    continue
                if 0.0 <= x <= 1.0 and 0.0 <= y <= 1.0:
                    code = _encode_coord(x, y)
                    if code not in seen:
                        seen.add(code)
                        pts.append([x, y])
            if pts:
                npc_zones[str(int(mid_str))] = pts
                zone_count += 1
        if npc_zones:
            overlays[str(int(nid_str))] = npc_zones

    if verbose:
        print(f"[RareScanner Overlays] npcs={len(overlays)}, zone_overlays={zone_count} from {rs_dir}")
    return overlays


def _sample_spread_coords(
    primary_pts: list[list[float]],
    extra_pts: list[list[float]],
    max_total: int = 16,
) -> list[list[float]]:
    """
    Preserve the first curated primary anchor, then select evenly spread points
    via deterministic greedy farthest-point sampling up to max_total.
    """
    selected: list[list[float]] = []
    seen: set[str] = set()
    pool: list[list[float]] = []

    for src_idx, src in enumerate((primary_pts or [], extra_pts or [])):
        for pt in src:
            x = round(float(pt[0]), 4)
            y = round(float(pt[1]), 4)
            if not (0.0 <= x <= 1.0 and 0.0 <= y <= 1.0):
                continue
            code = _encode_coord(x, y)
            if code in seen:
                continue
            seen.add(code)
            norm = [x, y]
            if src_idx == 0 and len(selected) == 0:
                selected.append(norm)
            else:
                pool.append(norm)

    while len(selected) < max_total and pool:
        if not selected:
            pool.sort(key=lambda p: (p[0], p[1]))
            selected.append(pool.pop(0))
            continue

        best_idx = 0
        best_dist_sq = -1.0
        best_pt = pool[0]
        for idx, cand in enumerate(pool):
            cx, cy = cand[0], cand[1]
            min_sq = min(((cx - s[0]) * 1.5) ** 2 + (cy - s[1]) ** 2 for s in selected)
            if min_sq > best_dist_sq + 1e-12 or (
                abs(min_sq - best_dist_sq) <= 1e-12 and (cx, cy) < (best_pt[0], best_pt[1])
            ):
                best_dist_sq = min_sq
                best_idx = idx
                best_pt = cand
        selected.append(pool.pop(best_idx))

    return selected


def sync_rares(
    refresh: bool = False,
    dry_run: bool = False,
    verbose: bool = False,
    sightings: str | None = None,
    only_zone: int | None = None,
    offline: bool = False,
    interval: float = 2.0,
    handynotes: str | None = None,
    no_item_db: bool = False,
    rarescanner: str | None = None,
) -> dict:
    _ = interval  # retained in signature for CLI compatibility
    zones_all = load_forever_zones(refresh=False, verbose=verbose)

    # Keep open-world zones (category 0 = eastern kingdoms, 1 = kalimdor) with valid uimap
    zone_by_wh: dict[int, dict] = {}
    zone_by_uimap: dict[int, dict] = {}
    for wh_str, z in zones_all.items():
        cat = z.get("category")
        uimap = z.get("uimap")
        if cat in (0, 1) and uimap:
            wh_id = int(z.get("wh_id") or wh_str)
            uimap_int = int(uimap)
            rec = {
                "wh_id": wh_id,
                "uimap": uimap_int,
                "name": str(z.get("name") or "").lower(),
                "continent": 1 if z.get("continent") == "kalimdor" else 2,
                "is_new": wh_id >= 15000,
            }
            zone_by_wh[wh_id] = rec
            zone_by_uimap[uimap_int] = rec

    valid_uimaps = set(zone_by_uimap.keys())
    cache = _load_cache()

    if handynotes:
        loaded_seed = _load_handynotes_seed(handynotes, verbose=verbose)
        if loaded_seed:
            cache["seed"] = _merge_seeds_additive(cache.get("seed") or {}, loaded_seed)

    if not offline and (refresh or not (cache.get("seed") or {}).get("rares")):
        online_hn = _fetch_online_handynotes_seed(refresh=refresh, verbose=verbose)
        if online_hn:
            cache["seed"] = _merge_seeds_additive(cache.get("seed") or {}, online_hn)

    if rarescanner:
        loaded_rs = _load_rarescanner_overlays(rarescanner, verbose=verbose)
        if loaded_rs:
            cache["rs_overlays"] = loaded_rs

    seed = cache.get("seed") or {}
    rs_overlays: dict[str, dict[str, list[list[float]]]] = cache.get("rs_overlays") or {}
    seed_rares: dict[str, dict] = seed.get("rares") or {}
    seed_treasures: dict[str, dict] = seed.get("treasures") or {}

    seed_item_ids: set[int] = set()
    for s_map in (seed_rares, seed_treasures):
        for srec in s_map.values():
            for d in srec.get("drops_raw") or []:
                if isinstance(d, list) and d and int(d[0] or 0) > 0:
                    seed_item_ids.add(int(d[0]))
    if seed_item_ids:
        _load_item_metadata(
            seed_item_ids,
            cache,
            refresh=refresh,
            no_item_db=no_item_db,
            verbose=verbose,
        )

    target_wh_ids = sorted(zone_by_wh.keys())
    if only_zone is not None:
        if only_zone not in zone_by_wh:
            raise ValueError(f"Zone wh_id={only_zone} not found in open-world zones.")
        target_wh_ids = [only_zone]

    # Collect rares & chests from cached zones
    zone_rare_ids: set[int] = set()
    zone_chest_ids: set[int] = set()

    for wh_id in target_wh_ids:
        zentry = cache["zones"].get(str(wh_id)) or {}
        for r in zentry.get("npcs") or []:
            zone_rare_ids.add(int(r["id"]))
        for c in zentry.get("chests") or []:
            zone_chest_ids.add(int(c["id"]))

    # Build base rare metadata map across targeted zones
    rare_meta: dict[int, dict] = {}
    for wh_id in target_wh_ids:
        zentry = cache["zones"].get(str(wh_id)) or {}
        for r in zentry.get("npcs") or []:
            nid = int(r["id"])
            if nid not in rare_meta:
                rare_meta[nid] = dict(r)
            else:
                rare_meta[nid]["elite"] = rare_meta[nid]["elite"] or r.get("elite", False)
                rare_meta[nid]["new"] = rare_meta[nid]["new"] or r.get("new", False)

    chest_meta: dict[int, dict] = {}
    for wh_id in target_wh_ids:
        zentry = cache["zones"].get(str(wh_id)) or {}
        for c in zentry.get("chests") or []:
            oid = int(c["id"])
            if oid not in chest_meta:
                chest_meta[oid] = dict(c)

    # Enrich rare NPCs missing coords or metadata via Nether JSON CDN (zero WAF)
    if not offline and refresh:
        nether_targets = []
        for nid_str, srec in seed_rares.items():
            if not str(nid_str).isdigit():
                continue
            nid = int(nid_str)
            nc = cache["npcs"].get(nid_str) or {}
            has_coords = bool(nc.get("coords")) or bool(srec.get("coords"))
            needs_lvl = int(srec.get("minlevel") or 0) == 0 and not (nid in rare_meta and int(rare_meta[nid].get("maxlevel") or 0) > 0)
            if (not nc and not has_coords) or (needs_lvl and nid_str not in cache["npcs"]):
                nether_targets.append(nid)

        if nether_targets:
            if verbose:
                print(f"[Rares Nether] Enriching {len(nether_targets)} rare NPCs via Nether JSON CDN...")

            def fetch_one_rare(nid: int):
                tip = fetch_npc_tooltip_nether(nid)
                return nid, tip

            with ThreadPoolExecutor(max_workers=4) as pool:
                for nid, tip in pool.map(fetch_one_rare, nether_targets):
                    if not tip:
                        continue
                    nkey = str(nid)
                    nc = cache["npcs"].setdefault(nkey, {"coords": {}, "drops": []})
                    zid = tip.get("zone")
                    zrec = zone_by_wh.get(zid) if zid else None
                    if zrec and tip.get("coords"):
                        m_str = str(zrec["uimap"])
                        pts = nc["coords"].setdefault(m_str, [])
                        for _, clist in tip["coords"].items():
                            if isinstance(clist, list):
                                for pt in clist:
                                    if isinstance(pt, (list, tuple)) and len(pt) >= 2:
                                        norm_pt = [round(float(pt[0]) / 100.0, 4), round(float(pt[1]) / 100.0, 4)]
                                        if norm_pt not in pts:
                                            pts.append(norm_pt)
                    tip_html = tip.get("tooltip") or ""
                    m_lvl = re.search(r"Level\s+(\d+)(?:\s*-\s*(\d+))?\s+[^(]*\((Rare(?:\s+Elite)?)\)", tip_html, re.I)
                    if m_lvl and nkey in seed_rares:
                        lo = int(m_lvl.group(1))
                        hi = int(m_lvl.group(2) or lo)
                        seed_rares[nkey]["minlevel"] = lo
                        seed_rares[nkey]["maxlevel"] = hi
                        seed_rares[nkey]["elite"] = "elite" in m_lvl.group(3).lower()

    _save_cache(cache)

    # 4. Assemble final structures + seed + optional sightings & MANUAL_COORDS
    sightings_data = _load_sightings_file(sightings) if sightings else {}
    items_cache = cache.get("items") or {}

    target_uimaps = {zone_by_wh[wh]["uimap"] for wh in target_wh_ids}
    all_rare_ids: set[int] = set(zone_rare_ids)
    for nid_str, srec in seed_rares.items():
        if str(nid_str).isdigit():
            if only_zone is None or any(
                int(m) in target_uimaps for m in (srec.get("coords") or {}).keys() if str(m).isdigit()
            ):
                all_rare_ids.add(int(nid_str))

    final_rares: dict[int, dict] = {}

    for nid in sorted(all_rare_ids):
        wh_meta = rare_meta.get(nid) or {}
        s_meta = seed_rares.get(str(nid)) or {}
        ncache = cache["npcs"].get(str(nid)) or {}
        wh_raw_coords = ncache.get("coords") or {}
        wh_drops = ncache.get("drops") or []
        seed_coords = s_meta.get("coords") or {}
        rs_npc_coords = rs_overlays.get(str(nid)) or {}
        seed_drops = _filter_seed_drops(s_meta.get("drops_raw") or [], items_cache, 32)
        drops = _merge_drops(wh_drops, seed_drops, 16)

        clustered_by_map: dict[int, list[list[float]]] = {}
        all_mids: set[int] = set()
        for m_str in wh_raw_coords.keys():
            if str(m_str).isdigit():
                all_mids.add(int(m_str))
        for m_str in seed_coords.keys():
            if str(m_str).isdigit():
                all_mids.add(int(m_str))
        if not all_mids:
            for m_str in rs_npc_coords.keys():
                if str(m_str).isdigit():
                    all_mids.add(int(m_str))

        for mid in sorted(all_mids):
            if mid not in target_uimaps:
                continue
            s_pts = list(seed_coords.get(str(mid)) or [])
            wh_pts = _cluster_rare_coords(wh_raw_coords.get(str(mid)) or [], radius=0.03, max_total=16)
            rs_pts = list(rs_npc_coords.get(str(mid)) or [])
            merged_pts = _sample_spread_coords(s_pts + wh_pts, rs_pts, max_total=16)
            if merged_pts:
                clustered_by_map[mid] = merged_pts

        # Apply manual coords if present
        if nid in MANUAL_COORDS:
            for mid, pts in MANUAL_COORDS[nid].items():
                if mid in target_uimaps and pts:
                    clustered_by_map[mid] = _cluster_rare_coords(pts, radius=0.03, max_total=8)

        is_unmapped = (len(clustered_by_map) == 0)

        # Apply sightings fallback if unmapped
        if is_unmapped and str(nid) in sightings_data:
            s = sightings_data[str(nid)]
            sm = int(s.get("m") or 0)
            sx = s.get("x")
            sy = s.get("y")
            if sm in target_uimaps and sx is not None and sy is not None:
                clustered_by_map[sm] = [[float(sx), float(sy)]]
                is_unmapped = False

        r_name = wh_meta.get("name") or s_meta.get("name") or f"rare {nid}"
        min_lv = int(wh_meta.get("minlevel") or 0) or int(s_meta.get("minlevel") or 0) or 1
        max_lv = int(wh_meta.get("maxlevel") or 0) or int(s_meta.get("maxlevel") or 0) or min_lv
        is_elite = bool(wh_meta.get("elite") or s_meta.get("elite"))
        is_new = bool(wh_meta.get("new") or s_meta.get("new") or nid >= 200000)

        is_notable = any((d[2] >= 3) or (len(d) >= 5 and d[4] == 9) or (d[3] == 1) for d in drops)
        flags = 0
        if is_new:
            flags |= 1
        if is_elite:
            flags |= 2
        if is_notable:
            flags |= 4
        if is_unmapped:
            flags |= 8

        final_rares[nid] = {
            "name": r_name,
            "minLvl": min_lv,
            "maxLvl": max_lv,
            "flags": flags,
            "coords": clustered_by_map,
            "drops": drops,
        }

    # Add completely unknown rares discovered in sightings
    for nid_str, s in sorted(sightings_data.items()):
        if not str(nid_str).isdigit():
            continue
        nid = int(nid_str)
        if nid in final_rares:
            continue
        sm = int(s.get("m") or 0)
        sx = s.get("x")
        sy = s.get("y")
        coords_map = {}
        if sm in target_uimaps and sx is not None and sy is not None:
            coords_map[sm] = [[float(sx), float(sy)]]
        lv = int(s.get("lv") or 1)
        is_elite = (s.get("c") == "rareelite")
        flags = 8 | (2 if is_elite else 0) | (1 if nid >= 200000 else 0)
        final_rares[nid] = {
            "name": str(s.get("n") or f"rare {nid}").lower(),
            "minLvl": lv,
            "maxLvl": lv,
            "flags": flags,
            "coords": coords_map,
            "drops": [],
        }

    # Treasures
    all_chest_ids: set[int] = set(zone_chest_ids)
    for oid_str, srec in seed_treasures.items():
        if str(oid_str).isdigit():
            if only_zone is None or any(
                int(m) in target_uimaps for m in (srec.get("coords") or {}).keys() if str(m).isdigit()
            ):
                all_chest_ids.add(int(oid_str))

    final_treasures: dict[int, dict] = {}
    for oid in sorted(all_chest_ids):
        wh_meta = chest_meta.get(oid) or {}
        s_meta = seed_treasures.get(str(oid)) or {}
        ocache = cache["objects"].get(str(oid)) or {}
        wh_coords = ocache.get("coords") or {}
        seed_coords = s_meta.get("coords") or {}
        wh_drops = ocache.get("drops") or []
        seed_drops = _filter_seed_drops(s_meta.get("drops_raw") or [], items_cache, 24)
        drops = _merge_drops(wh_drops, seed_drops, 12)

        deduped_by_map: dict[int, list[list[float]]] = {}
        all_t_mids: set[int] = set()
        for m_str in wh_coords.keys():
            if str(m_str).isdigit():
                all_t_mids.add(int(m_str))
        for m_str in seed_coords.keys():
            if str(m_str).isdigit():
                all_t_mids.add(int(m_str))

        for mid in sorted(all_t_mids):
            if mid not in target_uimaps:
                continue
            combined = list(seed_coords.get(str(mid)) or []) + list(wh_coords.get(str(mid)) or [])
            dp = _dedupe_treasure_coords(combined, grid=0.002)
            if dp:
                deduped_by_map[mid] = dp

        if not deduped_by_map:
            continue  # drop chests with zero coords

        t_name = wh_meta.get("name") or s_meta.get("name") or f"treasure {oid}"
        t_new = bool(wh_meta.get("new") or s_meta.get("new") or oid >= 200000)
        is_notable = any((d[2] >= 3) or (len(d) >= 5 and d[4] == 9) or (d[3] == 1) for d in drops)
        flags = 0
        if t_new:
            flags |= 1
        if is_notable:
            flags |= 4

        final_treasures[oid] = {
            "name": t_name,
            "flags": flags,
            "coords": deduped_by_map,
            "drops": drops,
        }

    # Build BY_MAP index
    by_map: dict[int, dict] = {}
    for wh_id in target_wh_ids:
        zrec = zone_by_wh[wh_id]
        by_map[zrec["uimap"]] = {"r": [], "t": {}}

    for nid in sorted(final_rares.keys()):
        r = final_rares[nid]
        for mid in r["coords"].keys():
            if mid in by_map:
                by_map[mid]["r"].append(nid)

    # Also attach unmapped rare without sighting to its first discovered zone so browser can still show it
    for wh_id in target_wh_ids:
        zrec = zone_by_wh[wh_id]
        mid = zrec["uimap"]
        zentry = cache["zones"].get(str(wh_id)) or {}
        for rinfo in zentry.get("npcs") or []:
            nid = int(rinfo["id"])
            if nid in final_rares and not final_rares[nid]["coords"]:
                if nid not in by_map[mid]["r"]:
                    by_map[mid]["r"].append(nid)

    for mid in by_map:
        by_map[mid]["r"].sort()

    for oid in sorted(final_treasures.keys()):
        t = final_treasures[oid]
        for mid, pts in t["coords"].items():
            if mid in by_map and pts:
                by_map[mid]["t"][oid] = ",".join(_encode_coord(p[0], p[1]) for p in pts)

    # Serialize Lua
    def fmt_drops(drops: list[list]) -> str:
        parts = []
        for d in drops:
            item_id, pct, qual, is_new = int(d[0]), float(d[1]), int(d[2]), int(d[3])
            pct10 = int(round(pct * 10))
            if is_new:
                parts.append(f"{item_id}:{pct10}:{qual}:1")
            else:
                parts.append(f"{item_id}:{pct10}:{qual}")
        return ",".join(parts)

    today = datetime.date.today().isoformat()
    lines = [
        "local addonName, addon = ...",
        "---@diagnostic disable: undefined-global, undefined-field",
        "sfui = sfui or {}",
        "sfui.rares_data = sfui.rares_data or {}",
        "",
        "-- ══════════════════════════════════════════════════════════════════════════════",
        "--  sfui/data/rares_camelot.lua",
        "--  Authoritative Rares & Treasures Database for Camelot / Classic Forever.",
        "--  Generated automatically via scripts/sync-rares.py from Wowhead Forever.",
        "-- ══════════════════════════════════════════════════════════════════════════════",
        "",
        "local D = sfui.rares_data",
        f'D.version = "{today}"',
        "",
        "-- uiMapID -> { name, continent (1 kalimdor, 2 eastern kingdoms), isNewZone }",
        "D.ZONES = {",
    ]

    for mid in sorted(by_map.keys()):
        z = zone_by_uimap[mid]
        is_new_lua = "true" if z["is_new"] else "false"
        lines.append(f'    [{mid}] = {{ {_lua_str(z["name"])}, {z["continent"]}, {is_new_lua} }},')
    lines.append("}")
    lines.append("")

    lines.append("-- npcID -> { name, minLvl, maxLvl, flags (1=new,2=elite,4=notable,8=unmapped), coords, drops }")
    lines.append("D.RARES = {")
    total_rare_drops = 0
    for nid in sorted(final_rares.keys()):
        r = final_rares[nid]
        total_rare_drops += len(r["drops"])
        c_parts = []
        for mid in sorted(r["coords"].keys()):
            pts = r["coords"][mid]
            c_parts.append(f"{mid}:" + ",".join(_encode_coord(p[0], p[1]) for p in pts))
        c_str = ";".join(c_parts)
        d_str = fmt_drops(r["drops"])
        lines.append(
            f'    [{nid}] = {{ {_lua_str(r["name"])}, {r["minLvl"]}, {r["maxLvl"]}, {r["flags"]}, {_lua_str(c_str)}, {_lua_str(d_str)} }},'
        )
    lines.append("}")
    lines.append("")

    lines.append("-- objectID -> { name, flags (1=new,4=notable), drops }")
    lines.append("D.TREASURES = {")
    total_treasure_drops = 0
    for oid in sorted(final_treasures.keys()):
        t = final_treasures[oid]
        total_treasure_drops += len(t["drops"])
        d_str = fmt_drops(t["drops"])
        lines.append(f'    [{oid}] = {{ {_lua_str(t["name"])}, {t["flags"]}, {_lua_str(d_str)} }},')
    lines.append("}")
    lines.append("")

    lines.append("-- uiMapID -> { r = { npcID, ... }, t = { [objectID] = \"xxxxyyyy,...\" } }")
    lines.append("D.BY_MAP = {")
    total_treasure_spawns = 0
    for mid in sorted(by_map.keys()):
        bm = by_map[mid]
        r_list = ", ".join(str(x) for x in bm["r"])
        t_parts = []
        for oid in sorted(bm["t"].keys()):
            c_str = bm["t"][oid]
            total_treasure_spawns += len(c_str.split(",")) if c_str else 0
            t_parts.append(f"[{oid}] = {_lua_str(c_str)}")
        t_str = ", ".join(t_parts)
        lines.append(f"    [{mid}] = {{ r = {{ {r_list} }}, t = {{ {t_str} }} }},")
    lines.append("}")
    lines.append("")

    content = "\n".join(lines)
    size_bytes = len(content.encode("utf-8"))

    mapped_rares = sum(1 for r in final_rares.values() if not (r["flags"] & 8))
    unmapped_rares = sum(1 for r in final_rares.values() if (r["flags"] & 8))
    new_rares = sum(1 for r in final_rares.values() if (r["flags"] & 1))
    notable_rares = sum(1 for r in final_rares.values() if (r["flags"] & 4))

    print(
        f"[Rares Sync Summary] zones={len(by_map)} rares={len(final_rares)} "
        f"(mapped={mapped_rares}, unmapped={unmapped_rares}, new={new_rares}, notable={notable_rares}) "
        f"treasure_types={len(final_treasures)} treasure_spawns={total_treasure_spawns} "
        f"drops={total_rare_drops + total_treasure_drops} size={size_bytes}B ({size_bytes / 1024:.1f} KB)"
    )

    if only_zone is None and size_bytes > 400 * 1024:
        raise RuntimeError(f"Generated data/rares_camelot.lua exceeds 400 KB ({size_bytes} bytes).")

    if only_zone is not None and not dry_run:
        print("Note: --only-zone runs do not overwrite data/rares_camelot.lua; use without --only-zone to write full output.")
    else:
        write_lua_atomically(LUA_TARGET, content, dry_run=dry_run)

    return {
        "zones": len(by_map),
        "rares": len(final_rares),
        "mapped_rares": mapped_rares,
        "unmapped_rares": unmapped_rares,
        "new_rares": new_rares,
        "notable_rares": notable_rares,
        "treasures": len(final_treasures),
        "treasure_spawns": total_treasure_spawns,
        "drops": total_rare_drops + total_treasure_drops,
        "bytes": size_bytes,
    }


def main():
    parser = argparse.ArgumentParser(description="SFUI Rares & Treasures Synchronizer (Wowhead Forever).")
    parser.add_argument("--refresh", action="store_true", help="Force re-fetch cached Wowhead pages.")
    parser.add_argument("--dry-run", action="store_true", help="Verify without writing data/rares_camelot.lua.")
    parser.add_argument("--verbose", "-v", action="store_true", help="Verbose logging.")
    parser.add_argument("--sightings", type=str, default=None, help="Path to SavedVariables sfui.lua to merge sightings.")
    parser.add_argument("--only-zone", type=int, default=None, help="Test/scrape a single Wowhead zone ID.")
    parser.add_argument("--handynotes", type=str, default=None, help="Import/update Forever seed from HandyNotes_RaresTreasuresForever directory.")
    parser.add_argument("--rarescanner", type=str, default=None, help="Enrich spawn/patrol area coords from RareScanner directory.")
    parser.add_argument("--no-item-db", action="store_true", help="Skip downloading wow_forever.db item metadata; use cached items only.")
    parser.add_argument("--offline", action="store_true", help="Build without Wowhead HTTP calls (uses seed + cached data/rares_wowhead.json).")
    parser.add_argument("--interval", type=float, default=2.0, help="Minimum seconds between Wowhead requests (default 2.0).")
    args = parser.parse_args()

    try:
        sync_rares(
            refresh=args.refresh,
            dry_run=args.dry_run,
            verbose=args.verbose,
            sightings=args.sightings,
            only_zone=args.only_zone,
            offline=args.offline,
            interval=args.interval,
            handynotes=args.handynotes,
            no_item_db=args.no_item_db,
            rarescanner=args.rarescanner,
        )
    except WowheadBlockedError as e:
        print(f"ERROR: {e}", file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
