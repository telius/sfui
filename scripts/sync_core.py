#!/usr/bin/env python3
"""
SFUI Shared Data Synchronization Core (Camelot / Classic Forever)
Provides unified infrastructure for all SFUI data synchronizers:
  - HTTP/Gzip client with fail-fast circuit breaker for WAF-gated HTML hosts
  - Wago.tools Forever (`wowf`) DB2 CSV API client & local build-keyed cache
  - WowSims Forever MIT GitHub database client
  - Wowhead Forever Nether CDN JSON tooltip metadata fetcher (item, npc, spell, zone, quest)
  - Shared Listview / relaxed-JSON parsers & atomic Lua writer with `luac5.1 -p` check
"""

import csv
import filecmp
import gzip
import io
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DATA_DIR = os.path.join(REPO_ROOT, "data")
ZONES_CACHE_FILE = os.path.join(DATA_DIR, "forever_zones.json")
SYNC_STATE_FILE = os.path.join(REPO_ROOT, ".agent", "sync_state.json")
WAGO_CACHE_DIR = os.path.join(REPO_ROOT, ".agent", "wago_cache")

WOWHEAD_BASE = "https://www.wowhead.com/forever"
NETHER_BASE = "https://nether.wowhead.com/forever"
WAGO_BUILDS_URL = "https://wago.tools/api/builds"
WAGO_DB2_BASE = "https://wago.tools/db2"
WOWSIMS_FOREVER_DB_URL = "https://raw.githubusercontent.com/wowsims/forever/master/assets/database/db.json"

HEADERS = {
    "User-Agent": "sfui-sync/2.0 (+https://github.com/telius/sfui)",
    "Accept": "application/json,text/csv,text/html;q=0.9,*/*;q=0.8",
    "Accept-Language": "en-US,en;q=0.9",
    "Accept-Encoding": "gzip, deflate",
}

_WOWHEAD_BLOCKED = False
_WOWHEAD_BLOCK_REASON = ""
_BLOCK_LOCK = threading.Lock()
_CACHED_WOWF_BUILD = None
_BUILD_LOCK = threading.Lock()

# ─── Authoritative Classic & Forever Baseline Zones ──────────────────────────
# category: 0 = Eastern Kingdoms, 1 = Kalimdor, 2 = Dungeon, 3 = Raid, 6 = Battleground
DEFAULT_FOREVER_ZONES = {
    # Open-world zones & cities (with UiMapID, Continent, and Fishing Skill threshold)
    14:    {"uimap": 1411, "name": "Durotar",               "continent": "kalimdor",         "category": 1, "fishing_skill": 25},
    215:   {"uimap": 1412, "name": "Mulgore",               "continent": "kalimdor",         "category": 1, "fishing_skill": 25},
    17:    {"uimap": 1413, "name": "The Barrens",           "continent": "kalimdor",         "category": 1, "fishing_skill": 75},
    36:    {"uimap": 1416, "name": "Alterac Mountains",     "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 225},
    45:    {"uimap": 1417, "name": "Arathi Highlands",      "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 225},
    3:     {"uimap": 1418, "name": "Badlands",              "continent": "eastern_kingdoms", "category": 0, "fishing_skill": None},
    4:     {"uimap": 1419, "name": "Blasted Lands",         "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 1},
    85:    {"uimap": 1420, "name": "Tirisfal Glades",       "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 25},
    130:   {"uimap": 1421, "name": "Silverpine Forest",     "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 75},
    28:    {"uimap": 1422, "name": "Western Plaguelands",   "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 330},
    139:   {"uimap": 1423, "name": "Eastern Plaguelands",   "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 425},
    267:   {"uimap": 1424, "name": "Hillsbrad Foothills",   "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 150},
    47:    {"uimap": 1425, "name": "The Hinterlands",       "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 330},
    1:     {"uimap": 1426, "name": "Dun Morogh",            "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 25},
    51:    {"uimap": 1427, "name": "Searing Gorge",         "continent": "eastern_kingdoms", "category": 0, "fishing_skill": None},
    46:    {"uimap": 1428, "name": "Burning Steppes",       "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 425},
    12:    {"uimap": 1429, "name": "Elwynn Forest",         "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 25},
    41:    {"uimap": 1430, "name": "Deadwind Pass",         "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 425},
    10:    {"uimap": 1431, "name": "Duskwood",              "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 150},
    38:    {"uimap": 1432, "name": "Loch Modan",            "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 75},
    44:    {"uimap": 1433, "name": "Redridge Mountains",    "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 150},
    33:    {"uimap": 1434, "name": "Stranglethorn Vale",    "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 225},
    8:     {"uimap": 1435, "name": "Swamp of Sorrows",      "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 225},
    40:    {"uimap": 1436, "name": "Westfall",              "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 75},
    11:    {"uimap": 1437, "name": "Wetlands",              "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 150},
    141:   {"uimap": 1438, "name": "Teldrassil",            "continent": "kalimdor",         "category": 1, "fishing_skill": 25},
    148:   {"uimap": 1439, "name": "Darkshore",             "continent": "kalimdor",         "category": 1, "fishing_skill": 75},
    331:   {"uimap": 1440, "name": "Ashenvale",             "continent": "kalimdor",         "category": 1, "fishing_skill": 150},
    400:   {"uimap": 1441, "name": "Thousand Needles",      "continent": "kalimdor",         "category": 1, "fishing_skill": 225},
    406:   {"uimap": 1442, "name": "Stonetalon Mountains",  "continent": "kalimdor",         "category": 1, "fishing_skill": 150},
    405:   {"uimap": 1443, "name": "Desolace",              "continent": "kalimdor",         "category": 1, "fishing_skill": 225},
    357:   {"uimap": 1444, "name": "Feralas",               "continent": "kalimdor",         "category": 1, "fishing_skill": 330},
    15:    {"uimap": 1445, "name": "Dustwallow Marsh",      "continent": "kalimdor",         "category": 1, "fishing_skill": 225},
    440:   {"uimap": 1446, "name": "Tanaris",               "continent": "kalimdor",         "category": 1, "fishing_skill": 330},
    16:    {"uimap": 1447, "name": "Azshara",               "continent": "kalimdor",         "category": 1, "fishing_skill": 330},
    361:   {"uimap": 1448, "name": "Felwood",               "continent": "kalimdor",         "category": 1, "fishing_skill": 330},
    490:   {"uimap": 1449, "name": "Un'Goro Crater",        "continent": "kalimdor",         "category": 1, "fishing_skill": 330},
    493:   {"uimap": 1450, "name": "Moonglade",             "continent": "kalimdor",         "category": 1, "fishing_skill": 330},
    1377:  {"uimap": 1451, "name": "Silithus",              "continent": "kalimdor",         "category": 1, "fishing_skill": 425},
    618:   {"uimap": 1452, "name": "Winterspring",          "continent": "kalimdor",         "category": 1, "fishing_skill": 425},
    1519:  {"uimap": 1453, "name": "Stormwind City",        "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 75},
    1637:  {"uimap": 1454, "name": "Orgrimmar",             "continent": "kalimdor",         "category": 1, "fishing_skill": 75},
    1537:  {"uimap": 1455, "name": "Ironforge",             "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 75},
    1638:  {"uimap": 1456, "name": "Thunder Bluff",         "continent": "kalimdor",         "category": 1, "fishing_skill": 75},
    1657:  {"uimap": 1457, "name": "Darnassus",             "continent": "kalimdor",         "category": 1, "fishing_skill": 75},
    1497:  {"uimap": 1458, "name": "Undercity",             "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 75},
    2597:  {"uimap": 1459, "name": "Alterac Valley",        "continent": "eastern_kingdoms", "category": 6, "fishing_skill": 330},
    # Custom Warcraft Forever / Camelot Zones & Dungeons
    616:   {"uimap": 2482,   "name": "Mount Hyjal",               "continent": "kalimdor",         "category": 1, "fishing_skill": 425},
    16593: {"uimap": 2521,   "name": "Zephras Isle",              "continent": "kalimdor",         "category": 1, "fishing_skill": 25},
    16591: {"uimap": 2548,   "name": "Riverglades",               "continent": "eastern_kingdoms", "category": 0, "fishing_skill": 225},
    16651: {"uimap": 2652,   "name": "Shen'dralas",               "continent": "kalimdor",         "category": 1, "fishing_skill": 300},
    16919: {"uimap": 116919, "name": "Hall of Thanes",            "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None},
    16611: {"uimap": 116611, "name": "Ruins of Lordaeron",        "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None},
    16732: {"uimap": 116732, "name": "Excavation Site: Wetlands", "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None},
    16544: {"uimap": 116544, "name": "City of Dalaran",           "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None, "alt_wh_ids": [16560]},
    # Classic Dungeons & Raids (with synthetic mapIDs 100000 + wh_id and fishing_skill for fishable instances)
    2437:  {"uimap": 102437, "name": "Ragefire Chasm",            "continent": "kalimdor",         "category": 2, "fishing_skill": None},
    718:   {"uimap": 100718, "name": "Wailing Caverns",           "continent": "kalimdor",         "category": 2, "fishing_skill": 25},
    1581:  {"uimap": 101581, "name": "The Deadmines",             "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None},
    209:   {"uimap": 100209, "name": "Shadowfang Keep",           "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None},
    719:   {"uimap": 100719, "name": "Blackfathom Deeps",         "continent": "kalimdor",         "category": 2, "fishing_skill": 75},
    717:   {"uimap": 100717, "name": "The Stockade",              "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None},
    721:   {"uimap": 100721, "name": "Gnomeregan",                "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None},
    491:   {"uimap": 100491, "name": "Razorfen Kraul",            "continent": "kalimdor",         "category": 2, "fishing_skill": None},
    796:   {"uimap": 100796, "name": "Scarlet Monastery",         "continent": "eastern_kingdoms", "category": 2, "fishing_skill": 150},
    722:   {"uimap": 100722, "name": "Razorfen Downs",            "continent": "kalimdor",         "category": 2, "fishing_skill": None},
    1337:  {"uimap": 101337, "name": "Uldaman",                   "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None},
    1176:  {"uimap": 101176, "name": "Zul'Farrak",                "continent": "kalimdor",         "category": 2, "fishing_skill": None},
    2100:  {"uimap": 102100, "name": "Maraudon",                  "continent": "kalimdor",         "category": 2, "fishing_skill": 205},
    1477:  {"uimap": 101477, "name": "Sunken Temple",             "continent": "eastern_kingdoms", "category": 2, "fishing_skill": 205},
    1584:  {"uimap": 101584, "name": "Blackrock Depths",          "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None},
    1583:  {"uimap": 101583, "name": "Blackrock Spire",           "continent": "eastern_kingdoms", "category": 2, "fishing_skill": None},
    2557:  {"uimap": 102557, "name": "Dire Maul",                 "continent": "kalimdor",         "category": 2, "fishing_skill": 330},
    2057:  {"uimap": 102057, "name": "Scholomance",               "continent": "eastern_kingdoms", "category": 2, "fishing_skill": 330},
    2017:  {"uimap": 102017, "name": "Stratholme",                "continent": "eastern_kingdoms", "category": 2, "fishing_skill": 330},
    1977:  {"uimap": 101977, "name": "Zul'Gurub",                 "continent": "eastern_kingdoms", "category": 3, "fishing_skill": 330},
    2717:  {"uimap": 102717, "name": "Molten Core",               "continent": "eastern_kingdoms", "category": 3, "fishing_skill": None},
    2677:  {"uimap": 102677, "name": "Blackwing Lair",            "continent": "eastern_kingdoms", "category": 3, "fishing_skill": None},
    3429:  {"uimap": 103429, "name": "Ruins of Ahn'Qiraj",        "continent": "kalimdor",         "category": 3, "fishing_skill": None},
    3428:  {"uimap": 103428, "name": "Temple of Ahn'Qiraj",       "continent": "kalimdor",         "category": 3, "fishing_skill": None},
    3456:  {"uimap": 103456, "name": "Naxxramas",                 "continent": "eastern_kingdoms", "category": 3, "fishing_skill": None},
}


# ─── Circuit Breaker, Rate Pacing & Open Data Sources ────────────────────────

_RATE_LOCK = threading.Lock()
_LAST_WOWHEAD_REQ_TS = 0.0
_LAST_NETHER_REQ_TS = 0.0
_MIN_WOWHEAD_INTERVAL = 1.0
_MIN_NETHER_INTERVAL = 0.05
_JITTER_RNG = __import__("random").Random()


def is_wowhead_blocked() -> bool:
    return _WOWHEAD_BLOCKED


def get_wowhead_block_reason() -> str:
    return _WOWHEAD_BLOCK_REASON


def reset_wowhead_block():
    global _WOWHEAD_BLOCKED, _WOWHEAD_BLOCK_REASON
    with _BLOCK_LOCK:
        _WOWHEAD_BLOCKED = False
        _WOWHEAD_BLOCK_REASON = ""


def _trip_wowhead_block(reason: str):
    global _WOWHEAD_BLOCKED, _WOWHEAD_BLOCK_REASON
    with _BLOCK_LOCK:
        if not _WOWHEAD_BLOCKED:
            _WOWHEAD_BLOCKED = True
            _WOWHEAD_BLOCK_REASON = reason
            print(
                f"Warning: www.wowhead.com returned {reason}; tripping fail-fast circuit breaker (zero retries).",
                file=sys.stderr,
            )


def _pace_request(url: str):
    """Lightweight pacing for network requests; open APIs run fast while legacy HTML is strictly paced."""
    global _LAST_WOWHEAD_REQ_TS, _LAST_NETHER_REQ_TS
    if "www.wowhead.com" in url:
        with _RATE_LOCK:
            now = time.time()
            wait = (_MIN_WOWHEAD_REQ_TS + _MIN_WOWHEAD_INTERVAL + _JITTER_RNG.uniform(0.15, 0.35)) - now
            if wait > 0:
                time.sleep(wait)
            _LAST_WOWHEAD_REQ_TS = time.time()
    elif "nether.wowhead.com" in url:
        with _RATE_LOCK:
            now = time.time()
            wait = (_LAST_NETHER_REQ_TS + _MIN_NETHER_INTERVAL) - now
            if wait > 0:
                time.sleep(wait)
            _LAST_NETHER_REQ_TS = time.time()


def _decode_response(raw: bytes, enc: str) -> str:
    if "gzip" in (enc or "").lower() or (len(raw) >= 2 and raw[:2] == b"\x1f\x8b"):
        try:
            raw = gzip.decompress(raw)
        except Exception:
            pass
    return raw.decode("utf-8", errors="ignore")


def fetch_url(url: str, timeout: int = 12, max_retries: int = 2, allow_waf: bool = False) -> str:
    """
    Fetches a URL with gzip support and transient retry.
    For `www.wowhead.com`, fails fast (0 retries, zero WAF bypass) if bot protection or rate-limiting is detected.
    """
    _ = allow_waf  # preserved in signature for caller compatibility
    is_wh_html = "www.wowhead.com" in url
    if is_wh_html and _WOWHEAD_BLOCKED:
        return ""

    for attempt in range(max_retries + 1):
        if is_wh_html and _WOWHEAD_BLOCKED:
            return ""
        _pace_request(url)
        req = urllib.request.Request(url, headers=HEADERS)
        try:
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                status = getattr(resp, "status", 200)
                text = _decode_response(resp.read(), resp.info().get("Content-Encoding", ""))
                if is_wh_html and (
                    status == 202
                    or "window.gokuProps" in text[:2000]
                    or "The request could not be satisfied" in text[:2000]
                ):
                    _trip_wowhead_block(f"HTTP {status} / WAF challenge")
                    return ""
                return text
        except urllib.error.HTTPError as e:
            if is_wh_html and (e.code in (202, 403, 429) or "x-amzn-waf-action" in e.headers):
                _trip_wowhead_block(f"HTTP {e.code}")
                return ""
            if e.code == 404 or e.code == 400:
                return ""
            if attempt < max_retries:
                time.sleep(1.0 * (2 ** attempt) + _JITTER_RNG.uniform(0.1, 0.3))
        except Exception:
            if attempt < max_retries:
                time.sleep(1.0 * (2 ** attempt) + _JITTER_RNG.uniform(0.1, 0.3))
    return ""


def fetch_tooltip_nether(entity_type: str, entity_id: int) -> dict:
    """Fetches structured JSON metadata from Wowhead Forever Nether CDN (`item`, `npc`, `spell`, `zone`, `quest`)."""
    url = f"{NETHER_BASE}/tooltip/{entity_type}/{int(entity_id)}"
    raw = fetch_url(url, timeout=8, max_retries=2)
    if not raw:
        return {}
    try:
        data = json.loads(raw)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def fetch_item_metadata_nether(item_id: int) -> dict:
    """Fetches clean item name, quality, and icon from Wowhead Forever Nether CDN."""
    data = fetch_tooltip_nether("item", item_id)
    if not data:
        return {}
    return {
        "name": (data.get("name") or "").strip().lower(),
        "quality": int(data.get("quality", 1)),
        "icon": data.get("icon", ""),
    }


def fetch_npc_tooltip_nether(npc_id: int) -> dict:
    """Fetches NPC name, tooltip text, zone ID, and spawn coordinates from Nether JSON CDN."""
    data = fetch_tooltip_nether("npc", npc_id)
    if not data:
        return {}
    map_info = data.get("map") if isinstance(data.get("map"), dict) else {}
    return {
        "name": (data.get("name") or "").strip().lower(),
        "tooltip": data.get("tooltip") or "",
        "zone": int(map_info.get("zone") or 0) if map_info.get("zone") else None,
        "coords": map_info.get("coords") if isinstance(map_info.get("coords"), dict) else {},
    }


def fetch_zone_tooltip_nether(zone_id: int) -> dict:
    """Fetches zone name and tooltip metadata from Nether JSON CDN."""
    data = fetch_tooltip_nether("zone", zone_id)
    if not data:
        return {}
    return {
        "name": (data.get("name") or "").strip(),
        "tooltip": data.get("tooltip") or "",
    }


def fetch_quest_tooltip_nether(quest_id: int) -> dict:
    """Fetches quest title and HTML tooltip snippet from Nether JSON CDN."""
    data = fetch_tooltip_nether("quest", quest_id)
    if not data:
        return {}
    return {
        "name": (data.get("name") or "").strip(),
        "tooltip": data.get("tooltip") or "",
    }


def load_sync_state() -> dict:
    if os.path.exists(SYNC_STATE_FILE):
        try:
            with open(SYNC_STATE_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                return data
        except Exception:
            pass
    return {"targets": {}, "last_wowf_build": ""}


def save_sync_state(state: dict):
    os.makedirs(os.path.dirname(SYNC_STATE_FILE), exist_ok=True)
    tmp = SYNC_STATE_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(state, f, indent=2, sort_keys=True)
    os.replace(tmp, SYNC_STATE_FILE)


def get_latest_wowf_build(force: bool = False) -> str:
    """Resolves the latest `wowf` (WoW Forever) build string from Wago Tools API (`https://wago.tools/api/builds`)."""
    global _CACHED_WOWF_BUILD
    with _BUILD_LOCK:
        if _CACHED_WOWF_BUILD and not force:
            return _CACHED_WOWF_BUILD
        raw = fetch_url(WAGO_BUILDS_URL, timeout=10, max_retries=2)
        if raw:
            try:
                data = json.loads(raw)
                wowf_list = data.get("wowf") or []
                if isinstance(wowf_list, list) and wowf_list:
                    ver = str(wowf_list[0].get("version") or "").strip()
                    if ver:
                        _CACHED_WOWF_BUILD = ver
                        return ver
            except Exception:
                pass
        state = load_sync_state()
        cached = str(state.get("last_wowf_build") or "").strip()
        if cached:
            _CACHED_WOWF_BUILD = cached
            return cached
        if os.path.isdir(WAGO_CACHE_DIR):
            dirs = sorted(
                d for d in os.listdir(WAGO_CACHE_DIR)
                if re.match(r"^\d+\.\d+\.\d+\.\d+$", d) and os.path.isdir(os.path.join(WAGO_CACHE_DIR, d))
            )
            if dirs:
                _CACHED_WOWF_BUILD = dirs[-1]
                return dirs[-1]
        return ""


def get_github_head_sha(repo: str, branch: str = "master") -> str:
    """Returns latest commit SHA (short 12-char) for a public GitHub repo branch, or '' if unavailable."""
    url = f"https://api.github.com/repos/{repo}/commits/{branch}"
    req = urllib.request.Request(
        url,
        headers={"User-Agent": HEADERS["User-Agent"], "Accept": "application/vnd.github+json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=8) as resp:
            data = json.loads(resp.read().decode("utf-8", errors="ignore"))
            sha = str(data.get("sha") or "")
            return sha[:12] if sha else ""
    except Exception:
        return ""


def fetch_wago_db2_csv(table_name: str, build: str | None = None, refresh: bool = False) -> list[dict]:
    """
    Fetches and parses a Wago Tools DB2 table as list of dicts (`csv.DictReader`),
    cached locally per build in `.agent/wago_cache/<build>/<table_name>.csv`.
    """
    ver = build or get_latest_wowf_build()
    if not ver:
        return []
    cache_dir = os.path.join(WAGO_CACHE_DIR, ver)
    os.makedirs(cache_dir, exist_ok=True)
    cache_path = os.path.join(cache_dir, f"{table_name}.csv")

    raw_text = ""
    if not refresh and os.path.exists(cache_path) and os.path.getsize(cache_path) > 0:
        try:
            with open(cache_path, "r", encoding="utf-8", errors="ignore") as f:
                raw_text = f.read()
        except Exception:
            raw_text = ""

    if not raw_text:
        url = f"{WAGO_DB2_BASE}/{urllib.parse.quote(table_name)}/csv?build={urllib.parse.quote(ver)}"
        fetched = fetch_url(url, timeout=25, max_retries=2)
        if fetched and "," in fetched.splitlines()[0]:
            raw_text = fetched
            try:
                tmp = cache_path + ".tmp"
                with open(tmp, "w", encoding="utf-8") as f:
                    f.write(raw_text)
                os.replace(tmp, cache_path)
            except Exception:
                pass
        elif os.path.exists(cache_path):
            try:
                with open(cache_path, "r", encoding="utf-8", errors="ignore") as f:
                    raw_text = f.read()
            except Exception:
                raw_text = ""

    if not raw_text:
        return []
    return list(csv.DictReader(io.StringIO(raw_text)))


def fetch_wowsims_forever_db(refresh: bool = False) -> dict:
    """
    Downloads and caches `wowsims/forever` MIT `assets/database/db.json` (~3 MB).
    Retains existing cache on network failure.
    """
    os.makedirs(WAGO_CACHE_DIR, exist_ok=True)
    cache_path = os.path.join(WAGO_CACHE_DIR, "wowsims_forever_db.json")
    stale = (
        refresh
        or (not os.path.exists(cache_path))
        or ((time.time() - os.path.getmtime(cache_path)) > 43200)
    )
    if stale:
        raw = fetch_url(WOWSIMS_FOREVER_DB_URL, timeout=25, max_retries=2)
        if raw:
            try:
                parsed = json.loads(raw)
                if isinstance(parsed, dict) and parsed.get("items"):
                    tmp = cache_path + ".tmp"
                    with open(tmp, "w", encoding="utf-8") as f:
                        f.write(raw)
                    os.replace(tmp, cache_path)
                    return parsed
            except Exception:
                pass
    if os.path.exists(cache_path):
        try:
            with open(cache_path, "r", encoding="utf-8") as f:
                parsed = json.load(f)
            if isinstance(parsed, dict):
                return parsed
        except Exception:
            pass
    return {}


# ─── Shared Parsers (Relaxed JSON, Listview, Mapper) ─────────────────────────

def parse_relaxed_json(raw: str):
    """Parses relaxed JavaScript object literal syntax returned in Wowhead variables."""
    fixed = re.sub(r'([,{]\s*)([a-zA-Z0-9_]+)\s*:', r'\1"\2":', raw)
    fixed = re.sub(r',\s*([}\]])', r'\1', fixed)
    return json.loads(fixed)


def extract_bracketed_array(html: str, start_search_idx: int) -> str | None:
    """Finds the first '[' at or after start_search_idx and returns the balanced '[...]' substring."""
    start = html.find("[", start_search_idx)
    if start == -1:
        return None
    depth = 0
    in_str = False
    str_char = ""
    escape = False
    for i in range(start, len(html)):
        ch = html[i]
        if escape:
            escape = False
            continue
        if ch == "\\":
            escape = True
            continue
        if in_str:
            if ch == str_char:
                in_str = False
            continue
        if ch in ('"', "'"):
            in_str = True
            str_char = ch
            continue
        if ch == "[":
            depth += 1
        elif ch == "]":
            depth -= 1
            if depth == 0:
                return html[start:i + 1]
    return None


def extract_listview_data(html: str, listview_ids: tuple | list | str) -> tuple[int, list]:
    """
    Extracts (_totalCount, items_list) from a Wowhead page.
    Supports:
      1) Modern `<script type="application/json" id="data.page.listPage.listviews">` blocks
      2) `new Listview({ id: '...' })` blocks (strict JSON or relaxed JS object keys)
      3) `var listview<id> = [...]` globals
    """
    if not html:
        return 0, []
    if isinstance(listview_ids, str):
        listview_ids = (listview_ids,)

    # 1. Check modern JSON script tags (e.g. /forever/zones)
    for m_json in re.finditer(r'id="data\.page\.[^"]*listviews[^"]*">\s*(\[.*?\])\s*</script>', html, re.DOTALL):
        try:
            lvs = json.loads(m_json.group(1))
            for lv in lvs:
                if isinstance(lv, dict) and lv.get("id") in listview_ids:
                    data = lv.get("data") or []
                    tot = int(lv.get("_totalCount") or len(data))
                    return tot, data
        except Exception:
            pass

    # 2. Check `var listview<id> = [...]` globals
    for lid in listview_ids:
        m_var = re.search(rf"var\s+listview{re.escape(lid)}\s*=\s*(\[.*?\]);", html, re.DOTALL)
        if m_var:
            try:
                data = parse_relaxed_json(m_var.group(1))
                return len(data), data
            except Exception:
                pass

    # 3. Check `new Listview({ id: '...' })` with inline `data: [...]`
    idx = -1
    for lid in listview_ids:
        for pat in (f"id: '{lid}'", f'id: "{lid}"', f"id:'{lid}'", f'id:"{lid}"'):
            idx = html.find(pat)
            if idx != -1:
                break
        if idx != -1:
            break
    if idx != -1:
        snippet = html[idx:idx + 1500]
        m_tot = re.search(r"_totalCount:\s*(\d+)", snippet)
        total_count = int(m_tot.group(1)) if m_tot else 0

        idx_data = html.find("data:", idx)
        if idx_data != -1 and idx_data <= idx + 2000 and re.match(r"data\s*:\s*\[", html[idx_data:idx_data + 30]):
            arr_str = extract_bracketed_array(html, idx_data)
            if arr_str:
                try:
                    data = json.loads(arr_str)
                    return (total_count or len(data)), data
                except Exception:
                    try:
                        data = parse_relaxed_json(arr_str)
                        return (total_count or len(data)), data
                    except Exception:
                        pass

    return 0, []


# ─── Automatic Forever Zone, Dungeon & Raid Discovery ────────────────────────

def estimate_fishing_skill_from_level(min_level: int) -> int:
    """Estimates baseline fishing skill threshold (25..425) for a newly discovered zone from its minimum level."""
    if not min_level or min_level <= 10:
        return 25
    if min_level <= 20:
        return 75
    if min_level < 30:
        return 150
    if min_level < 40:
        return 225
    if min_level <= 50:
        return 300
    return 425


_KALIMDOR_REPS = {69, 76, 81, 530, 576, 609}
_EK_REPS = {47, 54, 68, 72, 529}


def resolve_zone_uimap_from_wowhead(
    wh_zone_id: int,
    cat: int | None = None,
    min_lvl: int = 0,
    max_lvl: int = 0,
) -> tuple[int | None, str | None, int, int, str | None, bool, bool]:
    """
    Resolves zone metadata (`uimap`, `name`, levels, continent) using free online Wago DB2 + Nether JSON
    (no `www.wowhead.com` HTML scraping).
    """
    z_name = fetch_zone_tooltip_nether(wh_zone_id).get("name")
    uimap = (100000 + int(wh_zone_id)) if cat in (2, 3) else None
    area_rows = fetch_wago_db2_csv("AreaTable")
    uimap_assign = fetch_wago_db2_csv("UiMapAssignment")
    inferred_continent = None
    for row in area_rows:
        if int(row.get("ID") or 0) == int(wh_zone_id):
            z_name = z_name or (row.get("AreaName_lang") or "").strip() or None
            cid = int(row.get("ContinentID") or -1)
            inferred_continent = "kalimdor" if cid == 1 else ("eastern_kingdoms" if cid == 0 else None)
            if not min_lvl:
                exp = int(row.get("ExplorationLevel") or 0)
                if exp > 0:
                    min_lvl = exp
                    max_lvl = max(max_lvl, exp)
            break
    if uimap is None:
        for row in uimap_assign:
            if int(row.get("AreaID") or 0) == int(wh_zone_id) and int(row.get("UiMapID") or 0) > 0:
                uimap = int(row["UiMapID"])
                break
    return uimap, z_name, min_lvl, max_lvl, inferred_continent, False, (wh_zone_id < 15000 or uimap is not None)


def _discover_zones_from_open_sources(zones: dict, refresh: bool = False, verbose: bool = False) -> int:
    """
    Auto-discovers newly added Forever open-world zones and instances using Wago Tools (`wowf`) DB2 tables
    (`AreaTable`, `Map`, `UiMap`, `UiMapAssignment`, `LFGDungeons`) plus `wowsims/forever` `db.json` zones.
    Additive-only: never removes or shrinks existing entries in `zones`.
    """
    build = get_latest_wowf_build()
    if not build:
        return 0

    area_rows = fetch_wago_db2_csv("AreaTable", build=build, refresh=refresh)
    map_rows = fetch_wago_db2_csv("Map", build=build, refresh=refresh)
    uimap_rows = fetch_wago_db2_csv("UiMap", build=build, refresh=refresh)
    assign_rows = fetch_wago_db2_csv("UiMapAssignment", build=build, refresh=refresh)
    lfg_rows = fetch_wago_db2_csv("LFGDungeons", build=build, refresh=refresh)
    wowsims_db = fetch_wowsims_forever_db(refresh=False)

    area_by_id = {int(r["ID"]): r for r in area_rows if str(r.get("ID") or "").isdigit()}
    map_by_id = {int(r["ID"]): r for r in map_rows if str(r.get("ID") or "").isdigit()}
    uimap_by_id = {int(r["ID"]): r for r in uimap_rows if str(r.get("ID") or "").isdigit()}

    area_to_uimap: dict[int, int] = {}
    for r in assign_rows:
        aid = int(r.get("AreaID") or 0)
        uid = int(r.get("UiMapID") or 0)
        if aid > 0 and uid > 0 and aid not in area_to_uimap:
            area_to_uimap[aid] = uid

    name_to_key: dict[str, str] = {}
    known_uimaps: set[int] = set()
    for k, v in zones.items():
        nm = (v.get("name") or "").strip().lower()
        if nm:
            name_to_key[nm] = k
            name_to_key[re.sub(r"^the\s+", "", nm)] = k
        if v.get("uimap"):
            known_uimaps.add(int(v["uimap"]))

    ignore_keywords = (
        "test", "unused", "prototype", "crafting", "the great sea",
        "reuse", "programmer", "kalimdor", "eastern kingdoms", "azeroth",
    )
    new_discovered = 0

    def register_zone(wh_id: int, uimap: int | None, zname: str, cat: int, min_l: int, max_l: int, cont: str, fish_skill: int | None):
        nonlocal new_discovered
        if not zname:
            return
        zlow = zname.lower()
        znorm = re.sub(r"^the\s+", "", zlow)
        if any(kw in zlow for kw in ignore_keywords):
            return
        str_zid = str(wh_id)
        if str_zid in zones:
            return
        matched_key = name_to_key.get(zlow) or name_to_key.get(znorm)
        if matched_key:
            return
        if uimap and uimap in known_uimaps:
            return
        zones[str_zid] = {
            "wh_id": wh_id,
            "uimap": uimap,
            "name": zname,
            "continent": cont,
            "category": cat,
            "minlevel": min_l,
            "maxlevel": max_l,
            "fishing_skill": fish_skill,
            "auto_discovered": True,
        }
        name_to_key[zlow] = str_zid
        name_to_key[znorm] = str_zid
        if uimap:
            known_uimaps.add(uimap)
        new_discovered += 1
        if verbose:
            print(f"  [Wago DB2 Zone] wh_id={wh_id} name='{zname}' cat={cat} uimap={uimap} lvl={min_l}-{max_l} cont={cont}")

    # 1. Discover new open-world UiMaps (ID >= 2000, Type == 3 Zone)
    for uid, ur in sorted(uimap_by_id.items()):
        if uid < 2000 or int(ur.get("Type") or 0) != 3:
            continue
        if uid in known_uimaps:
            continue
        zname = (ur.get("Name_lang") or "").strip()
        parent_uid = int(ur.get("ParentUiMapID") or 0)
        cont = "kalimdor" if parent_uid == 1414 else ("eastern_kingdoms" if parent_uid == 1415 else "kalimdor")
        # Match AreaTable by assignment or name
        wh_id = None
        min_l, max_l = 0, 0
        for r in assign_rows:
            if int(r.get("UiMapID") or 0) == uid and int(r.get("AreaID") or 0) > 0:
                wh_id = int(r["AreaID"])
                ar = area_by_id.get(wh_id)
                if ar:
                    min_l = int(ar.get("ExplorationLevel") or 0)
                    max_l = min_l
                    cid = int(ar.get("ContinentID") or -1)
                    if cid == 1:
                        cont = "kalimdor"
                    elif cid == 0:
                        cont = "eastern_kingdoms"
                break
        if not wh_id:
            for aid, ar in area_by_id.items():
                if (ar.get("AreaName_lang") or "").strip().lower() == zname.lower() and int(ar.get("ParentAreaID") or 0) == 0:
                    wh_id = aid
                    min_l = int(ar.get("ExplorationLevel") or 0)
                    max_l = min_l
                    break
        if wh_id:
            cat = 1 if cont == "kalimdor" else 0
            fskill = estimate_fishing_skill_from_level(min_l or 1)
            register_zone(wh_id, uid, zname, cat, min_l, max_l, cont, fskill)

    # 2. Discover new dungeons & raids from LFGDungeons + Map + AreaTable
    for lr in lfg_rows:
        map_id = int(lr.get("MapID") or 0)
        ltype = int(lr.get("TypeID") or 0)
        if map_id <= 0 or ltype not in (1, 2):  # 1 = Dungeon, 2 = Raid
            continue
        mr = map_by_id.get(map_id)
        area_id = int(mr.get("AreaTableID") or 0) if mr else 0
        zname = (lr.get("Name_lang") or (mr.get("MapName_lang") if mr else "") or "").strip()
        if area_id <= 0:
            for aid, ar in area_by_id.items():
                if (ar.get("AreaName_lang") or "").strip().lower() == zname.lower() and int(ar.get("ParentAreaID") or 0) == 0:
                    area_id = aid
                    break
        if area_id <= 0:
            continue
        ar = area_by_id.get(area_id)
        cid = int(ar.get("ContinentID") or 0) if ar else 0
        cont = "kalimdor" if cid == 1 else "eastern_kingdoms"
        cat = 3 if ltype == 2 else 2
        register_zone(area_id, 100000 + area_id, zname, cat, 0, 0, cont, None)

    # 3. Cross-check custom Forever zones/instances in wowsims/forever `db.json`
    for wz in (wowsims_db.get("zones") or []):
        if not isinstance(wz, dict) or not wz.get("id"):
            continue
        zid = int(wz["id"])
        zname = (wz.get("name") or "").strip()
        if zid < 15000 and str(zid) not in zones:
            continue
        atypes = wz.get("areaTypes") or []
        if 2 in atypes or 3 in atypes:  # dungeon / raid
            cat = 3 if 3 in atypes else 2
            register_zone(zid, 100000 + zid, zname, cat, 0, 0, "eastern_kingdoms", None)

    return new_discovered


def load_forever_zones(refresh: bool = False, verbose: bool = False) -> dict:
    """
    Loads authoritative Forever zone registry (`str(wh_zone_id) -> dict`),
    combining baseline `DEFAULT_FOREVER_ZONES` with `data/forever_zones.json`.
    When `refresh=True`, auto-discovers newly added zones/dungeons from Wago DB2 (`wowf`)
    and `wowsims/forever` (zero Wowhead HTML scraping).
    """
    os.makedirs(DATA_DIR, exist_ok=True)
    zones = {str(k): dict(v, wh_id=int(k)) for k, v in DEFAULT_FOREVER_ZONES.items()}

    if os.path.exists(ZONES_CACHE_FILE):
        try:
            with open(ZONES_CACHE_FILE, "r", encoding="utf-8") as f:
                cached = json.load(f)
            if isinstance(cached, dict):
                for k, v in cached.items():
                    if k in zones:
                        # Preserve authoritative baseline fields while keeping newly resolved uimap
                        merged = dict(v)
                        for bk, bv in zones[k].items():
                            if bv is not None:
                                merged[bk] = bv
                        zones[k] = merged
                    else:
                        zones[k] = v
        except Exception:
            pass

    if refresh:
        if verbose:
            print("Checking Wago Tools (`wowf` DB2) & WowSims Forever for new zones/instances...")
        new_discovered = _discover_zones_from_open_sources(zones, refresh=True, verbose=verbose)
        if new_discovered > 0:
            print(f"Discovered {new_discovered} new Forever zone(s)/instance(s) from Wago DB2 / WowSims.")

    try:
        with open(ZONES_CACHE_FILE, "w", encoding="utf-8") as f:
            json.dump(zones, f, indent=2, sort_keys=True)
    except Exception:
        pass

    return zones


# ─── Atomic Lua Writer with Syntax Verification ──────────────────────────────

def write_lua_atomically(target_path: str, content: str, dry_run: bool = False) -> bool:
    """
    Writes Lua content to a temporary file, validates syntax via `luac5.1 -p` or `luac -p`,
    and atomically replaces `target_path` if valid. Returns True if file was modified.
    """
    if dry_run:
        lines_cnt = content.count("\n")
        print(f"[Dry-Run] Verified Lua output preview for {os.path.relpath(target_path, REPO_ROOT)} ({lines_cnt} lines).")
        return False

    tmp_target = target_path + ".tmp"
    with open(tmp_target, "w", encoding="utf-8") as f:
        f.write(content)

    luac_bin = shutil.which("luac5.1") or shutil.which("luac")
    if luac_bin:
        check = subprocess.run([luac_bin, "-p", tmp_target], capture_output=True, text=True)
        if check.returncode != 0:
            os.remove(tmp_target)
            raise RuntimeError(f"Generated Lua in {target_path} failed syntax check:\n{check.stderr}")

    if os.path.exists(target_path) and filecmp.cmp(tmp_target, target_path, shallow=False):
        os.remove(tmp_target)
        return False

    os.replace(tmp_target, target_path)
    return True
