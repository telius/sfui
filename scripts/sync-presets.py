#!/usr/bin/env python3
"""
SFUI WoWSims Forever Spec & Off-Meta EP Synchronizer
Pulls baked Stats.fromMap EP weights AND runs on-demand wowsimcli finite-difference
EP simulations for specs/off-meta builds without committed weights (Paladin Prot,
Warlock 5 builds, Mage 4 builds), generating `data/presets_camelot.lua`.

Usage:
    python3 scripts/sync-presets.py [--refresh] [--recompute] [--iterations 1500] [--dry-run] [--verbose]
"""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
import urllib.request
import zipfile
import io

REPO_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CACHE_DIR = os.path.join(REPO_ROOT, ".agent", "wowsims_cache")
SIM_REPO_DIR = os.path.join(CACHE_DIR, "repo")
BIN_PATH = os.path.join(CACHE_DIR, "bin", "wowsimcli")
CLI_VER_FILE = os.path.join(CACHE_DIR, "cli_version.txt")
EP_CACHE_FILE = os.path.join(CACHE_DIR, "ep_cache.json")
OUT_LUA = os.path.join(REPO_ROOT, "data", "presets_camelot.lua")

WOWSIMS_REPO_URL = "https://github.com/wowsims/forever.git"
WOWSIMS_RELEASE_API = "https://api.github.com/repos/wowsims/forever/releases/latest"

# ClassIDs matching data/stats.lua (1482..1491)
CLASS_NAMES = {
    1482: "MAGE",
    1484: "DRUID",
    1485: "HUNTER",
    1486: "PALADIN",
    1487: "PRIEST",
    1488: "ROGUE",
    1489: "SHAMAN",
    1490: "WARLOCK",
    1491: "WARRIOR",
}

# WoWSims proto Stat enum index (proto/common.proto)
STAT_INDEX = {
    "StatStrength": 0,
    "StatAgility": 1,
    "StatStamina": 2,
    "StatIntellect": 3,
    "StatHealingPower": 4,
    "StatSpellDamage": 5,
    "StatArcaneDamage": 6,
    "StatFireDamage": 7,
    "StatFrostDamage": 8,
    "StatHolyDamage": 9,
    "StatNatureDamage": 10,
    "StatShadowDamage": 11,
    "StatSpirit": 13,
    "StatAttackPower": 14,
    "StatRangedAttackPower": 15,
    "StatHitRating": 17,
    "StatCritRating": 18,
    "StatHasteRating": 19,
    "StatArmorPenetration": 20,
    "StatExpertiseRating": 21,
    "StatDefenseRating": 22,
    "StatBlockRating": 23,
    "StatBlockValue": 24,
    "StatDodgeRating": 25,
    "StatParryRating": 26,
    "StatArmor": 27,
    "StatBonusArmor": 28,
    "StatArmorNoMods": 38,
    "StatMP5": 31,
}

WOWSIMS_TO_PAWN = {
    "StatStrength": "Strength",
    "StatAgility": "Agility",
    "StatStamina": "Stamina",
    "StatIntellect": "Intellect",
    "StatSpirit": "Spirit",
    "StatHealingPower": "Healing",
    "StatSpellDamage": "SpellPower",
    "StatArcaneDamage": "ArcaneSpellDamage",
    "StatFireDamage": "FireSpellDamage",
    "StatFrostDamage": "FrostSpellDamage",
    "StatHolyDamage": "HolySpellDamage",
    "StatNatureDamage": "NatureSpellDamage",
    "StatShadowDamage": "ShadowSpellDamage",
    "StatAttackPower": "AttackPower",
    "StatRangedAttackPower": "RangedAP",
    "StatHitRating": "Hit",
    "StatCritRating": "Crit",
    "StatHasteRating": "Haste",
    "StatArmorPenetration": "ArmorPenetration",
    "StatExpertiseRating": "Expertise",
    "StatDefenseRating": "Defense",
    "StatBlockRating": "Block",
    "StatBlockValue": "BlockValue",
    "StatDodgeRating": "Dodge",
    "StatParryRating": "Parry",
    "StatArmor": "Armor",
    "StatBonusArmor": "Armor",
    "StatArmorNoMods": "Armor",
    "StatMP5": "ManaRegen",
}

PAWN_TO_ORDER_TOKEN = {
    "SpellPower": "SP",
    "Healing": "Heal",
    "Hit": "Hit",
    "Crit": "Crit",
    "Haste": "H",
    "AttackPower": "AP",
    "RangedAP": "RAP",
    "ManaRegen": "MP5",
    "Strength": "Str",
    "Agility": "Agi",
    "Intellect": "Int",
    "Spirit": "Spi",
    "Stamina": "Stam",
    "Defense": "Def",
    "Dodge": "Dodge",
    "Parry": "Parry",
    "Block": "Block",
    "BlockValue": "BlockVal",
    "Armor": "Arm",
}

DEFAULT_ENCOUNTER = {
    "duration": 180,
    "durationVariation": 5,
    "executeProportion20": 0.2,
    "executeProportion35": 0.35,
    "targets": [{
        "id": 31146,
        "name": "Raid Target",
        "level": 63,
        "stats": [0] * 14 + [320] + [0] * 9 + [54, 0, 0, 3731, 0, 1428900] + [0] * 10,
        "minBaseDamage": 2601,
        "damageSpread": 0.5,
        "swingSpeed": 2,
        "parryHaste": True,
        "canCrush": True,
    }],
}


def ensure_sparse_repo(refresh: bool = False, verbose: bool = False) -> str:
    os.makedirs(CACHE_DIR, exist_ok=True)
    if not os.path.isdir(os.path.join(SIM_REPO_DIR, ".git")):
        if verbose:
            print(f"[presets] cloning sparse wowsims/forever -> {SIM_REPO_DIR}")
        subprocess.run(
            ["git", "clone", "--depth=1", "--filter=blob:none", "--sparse", WOWSIMS_REPO_URL, SIM_REPO_DIR],
            check=True,
        )
        subprocess.run(["git", "-C", SIM_REPO_DIR, "sparse-checkout", "set", "ui/specs"], check=True)
    elif refresh:
        if verbose:
            print("[presets] fetching latest wowsims/forever master...")
        subprocess.run(["git", "-C", SIM_REPO_DIR, "fetch", "--depth=1", "origin", "master"], check=True)
        subprocess.run(["git", "-C", SIM_REPO_DIR, "reset", "--hard", "origin/master"], check=True)

    sha = subprocess.check_output(["git", "-C", SIM_REPO_DIR, "rev-parse", "HEAD"], text=True).strip()
    return sha


def ensure_wowsimcli(refresh: bool = False, verbose: bool = False) -> str:
    if os.path.isfile(BIN_PATH) and not refresh:
        return BIN_PATH

    req = urllib.request.Request(WOWSIMS_RELEASE_API, headers={"User-Agent": "sfui-sync/2.0"})
    with urllib.request.urlopen(req, timeout=20) as resp:
        rel = json.loads(resp.read().decode("utf-8"))

    tag = rel.get("tag_name", "")
    cur_tag = ""
    if os.path.isfile(CLI_VER_FILE):
        with open(CLI_VER_FILE, "r", encoding="utf-8") as f:
            cur_tag = f.read().strip()

    if os.path.isfile(BIN_PATH) and cur_tag == tag:
        return BIN_PATH

    asset = next((a for a in rel.get("assets", []) if a.get("name") == "wowsimcli_linux_amd64.zip"), None)
    if not asset:
        if os.path.isfile(BIN_PATH):
            return BIN_PATH
        raise RuntimeError("Could not find wowsimcli_linux_amd64.zip in latest wowsims/forever release")

    if verbose:
        print(f"[presets] downloading wowsimcli {tag}...")
    dl_req = urllib.request.Request(asset["browser_download_url"], headers={"User-Agent": "sfui-sync/2.0"})
    with urllib.request.urlopen(dl_req, timeout=60) as resp:
        zbytes = resp.read()

    os.makedirs(os.path.dirname(BIN_PATH), exist_ok=True)
    with zipfile.ZipFile(io.BytesIO(zbytes)) as zf:
        for name in zf.namelist():
            if "wowsimcli" in name and not name.endswith("/"):
                with open(BIN_PATH, "wb") as f:
                    f.write(zf.read(name))
                os.chmod(BIN_PATH, os.stat(BIN_PATH).st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
                break
    with open(CLI_VER_FILE, "w", encoding="utf-8") as f:
        f.write(tag)
    return BIN_PATH


# ─────────────────────────────────────────────────────────────────────────────
# Tier 1: Parse Baked Stats.fromMap EP Weights
# ─────────────────────────────────────────────────────────────────────────────
def _parse_stat_map_block(block: str) -> dict[str, float]:
    raw: dict[str, float] = {}
    for stat_key, val_str in re.findall(r"\[Stat\.(\w+)\]\s*:\s*([-+]?\d*\.?\d+)", block):
        pawn_key = WOWSIMS_TO_PAWN.get(stat_key)
        if not pawn_key:
            continue
        val = float(val_str)
        if val <= 0:
            continue
        raw[pawn_key] = max(raw.get(pawn_key, 0.0), val)
    return raw


def parse_baked_presets_file(rel_path: str) -> dict[str, dict[str, float]]:
    path = os.path.join(SIM_REPO_DIR, rel_path)
    if not os.path.isfile(path):
        return {}
    txt = open(path, "r", encoding="utf-8").read()
    found: dict[str, dict[str, float]] = {}

    pattern = re.compile(
        r"makePresetEpWeights\(\s*['\"]([^'\"]+)['\"]\s*,\s*Stats\.fromMap\(\s*\{([^}]*)\}",
        re.MULTILINE,
    )
    for m in pattern.finditer(txt):
        found[m.group(1)] = _parse_stat_map_block(m.group(2))

    # Also handle named exports like CatEp / BearEp in druid/feral_ep.ts
    named_pattern = re.compile(
        r"export\s+const\s+(\w+)\s*=\s*Stats\.fromMap\(\s*\{([^}]*)\}",
        re.MULTILINE,
    )
    for m in named_pattern.finditer(txt):
        found.setdefault(m.group(1), _parse_stat_map_block(m.group(2)))

    return found


# ─────────────────────────────────────────────────────────────────────────────
# Tier 2: On-Demand Finite-Difference EP Simulation via wowsimcli
# ─────────────────────────────────────────────────────────────────────────────
def run_wowsimcli(cli_bin: str, req_dict: dict) -> dict:
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as tf:
        json.dump(req_dict, tf)
        path = tf.name
    try:
        res = subprocess.run([cli_bin, "sim", "--infile", path], capture_output=True, text=True, check=True)
        data = json.loads(res.stdout)
        return data["raidMetrics"]["parties"][0]["players"][0]
    finally:
        if os.path.exists(path):
            os.unlink(path)


def parse_siml_to_settings(cli_bin: str, siml_rel_path: str, gear_swap: tuple[str, str] | None = None) -> dict:
    abs_path = os.path.join(SIM_REPO_DIR, siml_rel_path)
    target_path = abs_path
    tmp_path = None
    if gear_swap:
        src = open(abs_path, "r", encoding="utf-8").read()
        src = src.replace(gear_swap[0], gear_swap[1])
        tmp_path = os.path.join(os.path.dirname(abs_path), ".sfui_tmp_ep.siml")
        with open(tmp_path, "w", encoding="utf-8") as f:
            f.write(src)
        target_path = tmp_path
    try:
        res = subprocess.run([cli_bin, "siml", "parse", "-json", target_path], capture_output=True, text=True, check=True)
        return json.loads(res.stdout)
    finally:
        if tmp_path and os.path.exists(tmp_path):
            os.unlink(tmp_path)


def wrap_individual_settings(settings: dict, bonus_idx: int | None = None, bonus_val: float = 0.0, iters: int = 1500) -> dict:
    player = json.loads(json.dumps(settings["player"]))
    bs = [0.0] * 40
    if bonus_idx is not None:
        bs[bonus_idx] = bonus_val
    player["bonusStats"] = {"stats": bs}
    return {
        "type": "SimTypeIndividual",
        "raid": {
            "parties": [
                {"players": [player], "buffs": settings.get("partyBuffs", {})},
                {}, {}, {}, {},
            ],
            "buffs": settings.get("raidBuffs", {}),
            "debuffs": settings.get("debuffs", {}),
            "tanks": settings.get("tanks", []),
        },
        "encounter": settings.get("encounter") or DEFAULT_ENCOUNTER,
        "simOptions": {"iterations": iters, "randomSeed": "1"},
    }


def compute_ep_finite_diff(
    cli_bin: str,
    settings: dict,
    stat_specs: list[tuple[str, float, bool]],
    mode: str = "dps",
    iters: int = 1500,
) -> dict[str, float]:
    """
    stat_specs: [(wowsims_stat_name, delta, check_below_cap), ...]
    mode: 'dps' | 'tank_balanced' | 'tank_threat'
    """
    jobs: list[tuple[str, str, int | None, float]] = [("base", "base", None, 0.0)]
    for sname, delta, check_below in stat_specs:
        idx = STAT_INDEX[sname]
        jobs.append((sname, "plus", idx, float(delta)))
        if check_below:
            jobs.append((sname, "minus", idx, -float(delta)))

    def _run_job(job):
        sname, direction, idx, val = job
        req = wrap_individual_settings(settings, idx, val, iters=iters)
        metrics = run_wowsimcli(cli_bin, req)
        return sname, direction, val, metrics

    results: dict[tuple[str, str], tuple[float, dict]] = {}
    workers = min(len(jobs), max(4, (os.cpu_count() or 8) // 2))
    with ThreadPoolExecutor(max_workers=workers) as ex:
        for sname, direction, val, metrics in ex.map(_run_job, jobs):
            results[(sname, direction)] = (val, metrics)

    base = results[("base", "base")][1]
    base_dps = float((base.get("dps") or {}).get("avg") or 0.0)
    base_tps = float((base.get("threat") or {}).get("avg") or 0.0)
    base_tmi = float((base.get("tmi") or {}).get("avg") or 0.0)
    base_dtps = float((base.get("dtps") or {}).get("avg") or 0.0)

    def _slope(m: dict, d: float) -> tuple[float, float, float]:
        dps = float((m.get("dps") or {}).get("avg") or 0.0)
        tps = float((m.get("threat") or {}).get("avg") or 0.0)
        tmi = float((m.get("tmi") or {}).get("avg") or 0.0)
        dtps = float((m.get("dtps") or {}).get("avg") or 0.0)
        ddps = (dps - base_dps) / d
        dtps_threat = (tps - base_tps) / d
        # Lower TMI and DTPS = better survival; invert sign for mitigation benefit per point
        dmit = ((base_tmi - tmi) / d) * 18.0 + ((base_dtps - dtps) / d) * 0.65
        return ddps, dtps_threat, dmit

    raw_dps: dict[str, float] = {}
    raw_tps: dict[str, float] = {}
    raw_mit: dict[str, float] = {}

    for sname, delta, check_below in stat_specs:
        d_plus, m_plus = results[(sname, "plus")]
        ddps_p, dtps_p, dmit_p = _slope(m_plus, d_plus)
        if check_below:
            d_minus, m_minus = results[(sname, "minus")]
            # d_minus is negative, so (m - base) / d_minus already has positive sign when losing stat hurts!
            ddps_m, dtps_m, dmit_m = _slope(m_minus, d_minus)
            ddps_p = max(ddps_p, ddps_m)
            dtps_p = max(dtps_p, dtps_m)
            dmit_p = max(dmit_p, dmit_m)

        pawn_key = WOWSIMS_TO_PAWN[sname]
        raw_dps[pawn_key] = max(raw_dps.get(pawn_key, 0.0), max(0.0, ddps_p))
        raw_tps[pawn_key] = max(raw_tps.get(pawn_key, 0.0), max(0.0, dtps_p))
        raw_mit[pawn_key] = max(raw_mit.get(pawn_key, 0.0), max(0.0, dmit_p))

    if mode == "dps":
        return {k: v for k, v in raw_dps.items() if v > 0}
    if mode == "tank_threat":
        # Anchor Stamina slightly so pure-threat tank gear keeps basic Stamina sanity
        out = dict(raw_tps)
        out["Stamina"] = max(out.get("Stamina", 0.0), (raw_mit.get("Stamina", 0.0) * 0.25))
        return {k: v for k, v in out.items() if v > 0}

    # tank_balanced: blend TPS threat (normalized to Str/SP threat) + mitigation (normalized to Stamina)
    max_t = max(raw_tps.values() or [1.0]) or 1.0
    max_m = max(raw_mit.values() or [1.0]) or 1.0
    combined: dict[str, float] = {}
    for k in set(raw_tps) | set(raw_mit):
        v = (0.45 * (raw_tps.get(k, 0.0) / max_t)) + (0.55 * (raw_mit.get(k, 0.0) / max_m))
        if v > 0:
            combined[k] = v
    return combined


# ─────────────────────────────────────────────────────────────────────────────
# Normalization & SFUI Token Order Builder
# ─────────────────────────────────────────────────────────────────────────────
def normalize_preset(raw_weights: dict[str, float], label: str, desc: str) -> dict:
    non_armor = [v for k, v in raw_weights.items() if k != "Armor" and v > 0]
    scale_ref = max(non_armor) if non_armor else (max(raw_weights.values()) if raw_weights else 1.0)
    if scale_ref <= 0:
        scale_ref = 1.0

    factor = 4.0 / scale_ref
    weights: dict[str, float] = {}
    for k, v in raw_weights.items():
        if v <= 0:
            continue
        scaled = v * factor
        if k == "Armor":
            scaled = min(0.95, scaled)
        rounded = round(scaled, 2)
        if rounded >= 0.02:
            weights[k] = rounded

    # Sort descending to build SFUI rank token list
    token_scores: dict[str, float] = {}
    for pk, w in weights.items():
        tok = PAWN_TO_ORDER_TOKEN.get(pk)
        if tok:
            token_scores[tok] = max(token_scores.get(tok, 0.0), w)

    # Fold school spell damage peak into SP token ordering if SpellPower was absent
    for school_pk in ("HolySpellDamage", "FireSpellDamage", "ShadowSpellDamage", "FrostSpellDamage", "ArcaneSpellDamage", "NatureSpellDamage"):
        if school_pk in weights:
            token_scores["SP"] = max(token_scores.get("SP", 0.0), weights[school_pk])

    sorted_tokens = [
        tok for tok, _ in sorted(token_scores.items(), key=lambda kv: (-kv[1], kv[0]))
    ]

    return {
        "label": label.lower(),
        "desc": desc.lower(),
        "order": sorted_tokens,
        "weights": dict(sorted(weights.items(), key=lambda kv: (-kv[1], kv[0]))),
    }


def _mage_presets_from_repo(cli_bin: str) -> list[tuple[str, str, str, dict]]:
    """Builds Mage DPS IndividualSimSettings from mage/dps JSON gear + APLs + talents."""
    mage_dir = os.path.join(SIM_REPO_DIR, "ui", "specs", "mage", "dps")
    presets_txt = open(os.path.join(mage_dir, "presets.ts"), "r", encoding="utf-8").read()

    talents = {}
    for m in re.finditer(r"export const (\w+Talents)\s*=\s*PresetUtils\.makePresetTalents\([^,]+,\s*SavedTalents\.create\(\{\s*talentsString:\s*'([^']+)'", presets_txt):
        talents[m.group(1)] = m.group(2)

    specs = [
        ("arc",   "arcane",    talents.get("ArcaneTalents", "050205223101311531-5500003-003"),    "preraid.gear.json",     "arcane.apl.json"),
        ("fire",  "deep fire", talents.get("FireTalents", "0502052001001-55500001230133031-003"), "preraidFire.gear.json", "deepFire.apl.json"),
        ("fire",  "frostfire", talents.get("FFBTalents", "-5550000123011303-2035010311013002"),   "preraidFire.gear.json", "ffb.apl.json"),
        ("frost", "frost",     talents.get("FrostIncinTalents", "203205-5-053500011121331251"),   "preraidFrost.gear.json","frost.apl.json"),
    ]

    out = []
    for role, label, tstr, gear_fn, apl_fn in specs:
        gear = json.load(open(os.path.join(mage_dir, "gear_sets", gear_fn), "r", encoding="utf-8"))
        apl = json.load(open(os.path.join(mage_dir, "apls", apl_fn), "r", encoding="utf-8"))
        settings = {
            "raidBuffs": {"prayerOfSpirit": True, "arcaneIntellect": True, "markOfTheWild": True, "powerWordFortitude": True, "moonkinAura": True},
            "partyBuffs": {"manaSpringTotem": 2, "manaTideTotems": 1, "darkInspiration": 5},
            "debuffs": {"curseOfElements": True, "judgementOfWisdom": True},
            "player": {
                "name": "Player",
                "race": "RaceHuman",
                "class": "ClassMage",
                "equipment": gear,
                "talentsString": tstr,
                "profession1": "Engineering",
                "profession2": "Tailoring",
                "distanceFromTarget": 28 if role == "frost" else 20,
                "reactionTimeMs": 150,
                "reactionTimeMaxMs": 350,
                "rotation": apl,
                "mage": {"options": {"classOptions": {"armor": "MageArmor"}}},
                "consumables": {"flaskId": 13512, "foodId": 13928, "mhImbueId": 20749, "resourcePotId": 13444},
                "buffs": {"greaterBlessingOfKings": True, "greaterBlessingOfWisdom": 1},
            },
        }
        out.append((role, label, f"mage_{label.replace(' ', '_')}", settings))
    return out


# ─────────────────────────────────────────────────────────────────────────────
# Collector + Atomic Lua Generator
# ─────────────────────────────────────────────────────────────────────────────
def build_all_presets(
    wowsims_sha: str,
    cli_bin: str,
    recompute: bool = False,
    iterations: int = 1500,
    verbose: bool = False,
) -> dict[int, dict[str, list[dict]]]:
    data: dict[int, dict[str, list[dict]]] = {}

    def add_preset(class_id: int, role: str, raw: dict[str, float], label: str, desc: str):
        if not raw:
            return
        by_class = data.setdefault(class_id, {})
        lst = by_class.setdefault(role, [])
        lst.append(normalize_preset(raw, label, desc))

    # ── Tier 1: Baked EP presets from TypeScript specs ───────────────────────
    baked_druid_moon = parse_baked_presets_file("ui/specs/druid/balance/presets.ts")
    add_preset(1484, "moon", baked_druid_moon.get("Pre-BiS", {}), "balance", "wowsims forever (baked)")

    baked_feral = parse_baked_presets_file("ui/specs/druid/feral_ep.ts")
    cat_ep = baked_feral.get("CatEp", {})
    bear_ep = baked_feral.get("BearEp", {})
    add_preset(1484, "cat", cat_ep, "feral cat", "wowsims forever (baked)")
    add_preset(1484, "bear", bear_ep, "feral bear", "wowsims forever (baked)")
    if cat_ep and bear_ep:
        max_c = max(cat_ep.values()) or 1.0
        max_b = max(bear_ep.values()) or 1.0
        hybrid_ep = {}
        for k in set(cat_ep) | set(bear_ep):
            hybrid_ep[k] = 0.5 * (cat_ep.get(k, 0.0) / max_c + bear_ep.get(k, 0.0) / max_b)
        add_preset(1484, "cat", hybrid_ep, "hybrid feral", "wowsims forever (cat+bear average)")
        add_preset(1484, "bear", hybrid_ep, "hybrid feral", "wowsims forever (cat+bear average)")

    hunter_eps = parse_baked_presets_file("ui/specs/hunter/dps/presets.ts")
    add_preset(1485, "mm", hunter_eps.get("Turret", {}), "turret", "wowsims forever mm/turret (baked)")
    add_preset(1485, "mm", hunter_eps.get("Weave", {}), "weave", "wowsims forever melee weave (baked)")
    add_preset(1485, "bm", hunter_eps.get("Weave", {}), "weave", "wowsims forever melee weave (baked)")
    add_preset(1485, "bm", hunter_eps.get("Turret", {}), "turret", "wowsims forever ranged turret (baked)")
    add_preset(1485, "surv", hunter_eps.get("Melee", {}), "melee", "wowsims forever melee survival (baked)")
    add_preset(1485, "surv", hunter_eps.get("Weave", {}), "weave", "wowsims forever survival weave (baked)")

    ret_eps = parse_baked_presets_file("ui/specs/paladin/retribution/presets.ts")
    add_preset(1486, "ret", ret_eps.get("Unsealed Wrath", {}), "unsealed wrath", "wowsims forever ret dps (baked)")
    add_preset(1486, "ret", ret_eps.get("Holy Shock", {}), "holy shock", "wowsims forever shockadin hybrid (baked)")

    priest_dps = parse_baked_presets_file("ui/specs/priest/dps/presets.ts")
    add_preset(1487, "shad", priest_dps.get("Shadow", {}), "shadow", "wowsims forever shadow dps (baked)")
    add_preset(1487, "shad", priest_dps.get("Smite", {}), "smite", "wowsims forever off-meta smite dps (baked)")

    priest_heal = parse_baked_presets_file("ui/specs/priest/healer/presets.ts")
    add_preset(1487, "disc", priest_heal.get("Disc Single-Target", {}), "disc st", "wowsims forever disc single-target (baked)")
    add_preset(1487, "disc", priest_heal.get("Disc Raid Healing", {}), "disc raid", "wowsims forever disc raid healing (baked)")
    add_preset(1487, "disc", priest_dps.get("Smite", {}), "smite dps", "wowsims forever off-meta smite dps (baked)")
    add_preset(1487, "holy", priest_heal.get("Holy Single-Target", {}), "holy st", "wowsims forever holy single-target (baked)")
    add_preset(1487, "holy", priest_heal.get("Holy Raid Healing", {}), "holy raid", "wowsims forever holy raid healing (baked)")

    rogue_eps = parse_baked_presets_file("ui/specs/rogue/dps/presets.ts")
    add_preset(1488, "sin", rogue_eps.get("Assassination", {}), "assassination", "wowsims forever mutilate/assassination (baked)")
    add_preset(1488, "combat", rogue_eps.get("Combat Sinister", {}), "sinister", "wowsims forever combat swords (baked)")
    add_preset(1488, "combat", rogue_eps.get("Combat Daggers", {}), "daggers", "wowsims forever combat backstab/daggers (baked)")
    add_preset(1488, "sub", rogue_eps.get("Subtlety", {}), "subtlety", "wowsims forever subtlety/hemo (baked)")

    ele_eps = parse_baked_presets_file("ui/specs/shaman/elemental/presets.ts")
    enh_eps = parse_baked_presets_file("ui/specs/shaman/enhancement/presets.ts")
    add_preset(1489, "ele", ele_eps.get("Default", {}), "elemental", "wowsims forever elemental dps (baked)")
    add_preset(1489, "enh", enh_eps.get("Pre-BiS", {}), "enhancement", "wowsims forever enhancement dps (baked)")

    war_dps = parse_baked_presets_file("ui/specs/warrior/dps/presets.ts")
    add_preset(1491, "arms", war_dps.get("Pre-BiS - Arms", {}), "arms", "wowsims forever arms 2h (baked)")
    add_preset(1491, "arms", war_dps.get("Pre-BiS - Fury 2H", {}), "fury 2h", "wowsims forever 2h slam/fury (baked)")
    add_preset(1491, "fury", war_dps.get("Pre-BiS - Fury", {}), "fury dw", "wowsims forever dual-wield fury (baked)")
    add_preset(1491, "fury", war_dps.get("Pre-BiS - Fury 2H", {}), "fury 2h", "wowsims forever 2h fury (baked)")

    war_prot = parse_baked_presets_file("ui/specs/warrior/protection/presets.ts")
    add_preset(1491, "prot", war_prot.get("Pre-BiS - Balanced", {}), "balanced", "wowsims forever prot balanced (baked)")
    add_preset(1491, "prot", war_prot.get("Pre-BiS - Offensive", {}), "offensive", "wowsims forever prot threat (baked)")

    # ── Tier 2: On-Demand wowsimcli EP Sims (cached by wowsims_sha) ──────────
    ep_cache = {}
    if not recompute and os.path.isfile(EP_CACHE_FILE):
        try:
            cached = json.load(open(EP_CACHE_FILE, "r", encoding="utf-8"))
            if cached.get("wowsims_sha") == wowsims_sha:
                ep_cache = cached.get("builds", {})
        except Exception:
            ep_cache = {}

    def sim_or_cached(build_id: str, builder_fn) -> dict[str, float]:
        if build_id in ep_cache:
            if verbose:
                print(f"[presets] cached EP for {build_id}")
            return ep_cache[build_id]
        if verbose:
            print(f"[presets] simming EP via wowsimcli -> {build_id} ({iterations} iters)...")
        w = builder_fn()
        ep_cache[build_id] = w
        return w

    # Paladin Protection: Balanced + Threat
    prot_stats = [
        ("StatStamina", 50, False),
        ("StatStrength", 50, False),
        ("StatAgility", 50, False),
        ("StatIntellect", 50, False),
        ("StatSpellDamage", 50, False),
        ("StatHolyDamage", 50, False),
        ("StatAttackPower", 100, False),
        ("StatHitRating", 40, True),
        ("StatCritRating", 40, False),
        ("StatHasteRating", 40, False),
        ("StatExpertiseRating", 30, True),
        ("StatDefenseRating", 50, False),
        ("StatBlockRating", 40, False),
        ("StatBlockValue", 50, False),
        ("StatDodgeRating", 40, False),
        ("StatParryRating", 40, False),
        ("StatArmor", 500, False),
    ]
    prot_bal = sim_or_cached(
        "paladin_prot_balanced",
        lambda: compute_ep_finite_diff(
            cli_bin,
            parse_siml_to_settings(cli_bin, "ui/specs/paladin/protection/defaults.siml"),
            prot_stats,
            mode="tank_balanced",
            iters=iterations,
        ),
    )
    add_preset(1486, "prot", prot_bal, "sim balanced", "wowsims forever prot balanced (simmed)")

    prot_off = sim_or_cached(
        "paladin_prot_offensive",
        lambda: compute_ep_finite_diff(
            cli_bin,
            parse_siml_to_settings(
                cli_bin,
                "ui/specs/paladin/protection/defaults.siml",
                gear_swap=("gear_sets/balanced_bis.gear.siml", "gear_sets/offensive_bis.gear.siml"),
            ),
            prot_stats,
            mode="tank_threat",
            iters=iterations,
        ),
    )
    add_preset(1486, "prot", prot_off, "sim threat", "wowsims forever prot offensive threat (simmed)")

    # Warlock DPS: 5 off-meta & meta builds
    warlock_stats = [
        ("StatIntellect", 50, False),
        ("StatSpirit", 50, False),
        ("StatSpellDamage", 50, False),
        ("StatFireDamage", 50, False),
        ("StatShadowDamage", 50, False),
        ("StatHitRating", 30, True),
        ("StatCritRating", 40, False),
        ("StatHasteRating", 40, False),
        ("StatMP5", 30, False),
    ]
    warlock_builds = [
        ("aff",    "aff wrack",   "aff_wrack.build.json",         "wowsims forever affliction wrack (simmed)"),
        ("aff",    "sm/ruin",     "sm_ruin.build.json",           "wowsims forever sm/ruin hybrid (simmed)"),
        ("demo",   "demo fire",   "demo_fire_brand.build.json",   "wowsims forever demonology fire brand (simmed)"),
        ("demo",   "demo shadow", "demo_shadow_brand.build.json", "wowsims forever demonology shadow brand (simmed)"),
        ("destro", "destro",      "destro.build.json",            "wowsims forever destruction (simmed)"),
    ]
    for role, label, fn, desc in warlock_builds:
        bpath = os.path.join(SIM_REPO_DIR, "ui", "specs", "warlock", "dps", "builds", fn)
        w = sim_or_cached(
            f"warlock_{fn}",
            lambda p=bpath: compute_ep_finite_diff(
                cli_bin,
                json.load(open(p, "r", encoding="utf-8")),
                warlock_stats,
                mode="dps",
                iters=iterations,
            ),
        )
        add_preset(1490, role, w, label, desc)

    # Mage DPS: Arcane, Deep Fire, Frostfire (FFB), Frost
    mage_stats = [
        ("StatIntellect", 50, False),
        ("StatSpirit", 50, False),
        ("StatSpellDamage", 50, False),
        ("StatArcaneDamage", 50, False),
        ("StatFireDamage", 50, False),
        ("StatFrostDamage", 50, False),
        ("StatHitRating", 30, True),
        ("StatCritRating", 40, False),
        ("StatHasteRating", 40, False),
        ("StatMP5", 30, False),
    ]
    mage_builds = _mage_presets_from_repo(cli_bin)
    ffb_weights = None
    for role, label, bid, settings in mage_builds:
        w = sim_or_cached(
            bid,
            lambda s=settings: compute_ep_finite_diff(cli_bin, s, mage_stats, mode="dps", iters=iterations),
        )
        add_preset(1482, role, w, label, f"wowsims forever {label} (simmed)")
        if label == "frostfire":
            ffb_weights = w
    if ffb_weights:
        add_preset(1482, "frost", ffb_weights, "frostfire", "wowsims forever frostfire off-meta (simmed)")

    # Persist EP cache
    os.makedirs(CACHE_DIR, exist_ok=True)
    with open(EP_CACHE_FILE, "w", encoding="utf-8") as f:
        json.dump({"wowsims_sha": wowsims_sha, "builds": ep_cache}, f, indent=2)

    return data


def format_lua_presets(presets: dict[int, dict[str, list[dict]]], wowsims_sha: str, cli_ver: str) -> str:
    lines = [
        "local addonName, addon = ...",
        "sfui = sfui or {}",
        "sfui.data = sfui.data or {}",
        "",
        "-- ══════════════════════════════════════════════════════════════════════════════",
        "--  sfui/data/presets_camelot.lua",
        "--  Auto-generated by scripts/sync-presets.py from wowsims/forever",
        f"--  Upstream SHA: {wowsims_sha} | wowsimcli: {cli_ver}",
        "--  DO NOT EDIT BY HAND — re-run `python3 scripts/sync-presets.py --refresh`",
        "-- ══════════════════════════════════════════════════════════════════════════════",
        "",
        "sfui.data.forever_presets_meta = {",
        f'    wowsims_sha = "{wowsims_sha}",',
        f'    wowsimcli_version = "{cli_ver}",',
        "}",
        "",
        "sfui.data.forever_presets = {",
    ]

    for class_id in sorted(presets):
        cname = CLASS_NAMES.get(class_id, str(class_id))
        lines.append(f"    [{class_id}] = {{ -- {cname}")
        for role in sorted(presets[class_id]):
            lines.append(f'        ["{role}"] = {{')
            for p in presets[class_id][role]:
                order_str = ", ".join(f'"{t}"' for t in p["order"])
                w_str = ", ".join(f'{k} = {v:.2f}' for k, v in p["weights"].items())
                lbl = p["label"].replace('"', '\\"')
                dsc = p["desc"].replace('"', '\\"')
                lines.append("            {")
                lines.append(f'                label = "{lbl}",')
                lines.append(f'                desc = "{dsc}",')
                lines.append(f"                order = {{ {order_str} }},")
                lines.append(f"                weights = {{ {w_str} }},")
                lines.append("            },")
            lines.append("        },")
        lines.append("    },")

    lines.append("}")
    lines.append("")
    return "\n".join(lines)


def write_lua_atomically(content: str, out_path: str) -> None:
    tmp_path = out_path + ".tmp"
    with open(tmp_path, "w", encoding="utf-8") as f:
        f.write(content)
    try:
        subprocess.run(["luac5.1", "-p", tmp_path], check=True, capture_output=True, text=True)
        os.replace(tmp_path, out_path)
    except Exception:
        if os.path.exists(tmp_path):
            os.unlink(tmp_path)
        raise


def sync_presets(
    refresh: bool = False,
    recompute: bool = False,
    iterations: int = 1500,
    dry_run: bool = False,
    verbose: bool = False,
) -> dict:
    sha = ensure_sparse_repo(refresh=refresh, verbose=verbose)
    cli_bin = ensure_wowsimcli(refresh=refresh, verbose=verbose)
    cli_ver = "unknown"
    if os.path.isfile(CLI_VER_FILE):
        cli_ver = open(CLI_VER_FILE, "r", encoding="utf-8").read().strip()

    presets = build_all_presets(sha, cli_bin, recompute=recompute, iterations=iterations, verbose=verbose)
    total_count = sum(len(roles_list) for by_role in presets.values() for roles_list in by_role.values())
    lua_src = format_lua_presets(presets, sha, cli_ver)

    if dry_run:
        with tempfile.NamedTemporaryFile("w", suffix=".lua", delete=False) as tf:
            tf.write(lua_src)
            tname = tf.name
        try:
            subprocess.run(["luac5.1", "-p", tname], check=True, capture_output=True, text=True)
        finally:
            os.unlink(tname)
        print(f"[presets] dry-run validated {total_count} presets across {len(presets)} classes (sha={sha[:8]}).")
    else:
        write_lua_atomically(lua_src, OUT_LUA)
        print(f"[presets] wrote {total_count} presets across {len(presets)} classes -> {os.path.relpath(OUT_LUA, REPO_ROOT)}")

    return presets


def main():
    parser = argparse.ArgumentParser(description="Sync WoW Forever spec & off-meta EP presets via wowsims/forever.")
    parser.add_argument("--refresh", action="store_true", help="Fetch latest wowsims/forever master and wowsimcli release.")
    parser.add_argument("--recompute", action="store_true", help="Ignore cached sim results and re-run wowsimcli EP sims.")
    parser.add_argument("--iterations", type=int, default=1500, help="Iterations per finite-difference EP sim (default: 1500).")
    parser.add_argument("--dry-run", action="store_true", help="Compute and validate Lua syntax without writing data/presets_camelot.lua.")
    parser.add_argument("--verbose", "-v", action="store_true", help="Verbose logging.")
    args = parser.parse_args()

    sync_presets(
        refresh=args.refresh,
        recompute=args.recompute,
        iterations=args.iterations,
        dry_run=args.dry_run,
        verbose=args.verbose,
    )


if __name__ == "__main__":
    main()
