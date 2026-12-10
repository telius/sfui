#!/usr/bin/env python3
"""
SFUI ForeverDungeonJournal Automated Sync & AI Feature Integrator
Watches ForeverDungeonJournal for updates, runs deterministic map/data builders,
invokes `agy` to integrate any new maps, pins, loot, quests, or systems while
strictly adhering to SFUI's architecture & coding philosophy, validates Lua syntax
and data integrity, and commits/pushes cleanly to main.
"""

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import time
from datetime import datetime
from pathlib import Path

SFUI_DIR = Path(__file__).resolve().parent.parent
FDJ_DIR = Path("/home/james/Games/World of Warcraft/_forever_/Interface/AddOns/ForeverDungeonJournal")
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
        "last_run": 0,
        "last_sync": "none",
        "last_sync_time": 0,
        "total_synced": 0,
        "last_summary": "",
    }


def save_state(state: dict) -> None:
    STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
    STATE_FILE.write_text(json.dumps(state, indent=2) + "\n", encoding="utf-8")


def get_fdj_version() -> str:
    toc = FDJ_DIR / "ForeverDungeonJournal.toc"
    if not toc.exists():
        return "unknown"
    m = re.search(r"^##\s*Version:\s*(.+)$", toc.read_text(encoding="utf-8", errors="replace"), re.M)
    return m.group(1).strip() if m else "unknown"


def compute_fdj_fingerprint() -> str:
    """Compute a deterministic SHA-256 across FDJ code, data, and media assets."""
    h = hashlib.sha256()
    if not FDJ_DIR.exists():
        return ""

    paths = []
    for sub in ("ForeverDungeonJournal.toc", "Core/Journal.lua"):
        p = FDJ_DIR / sub
        if p.exists():
            paths.append(p)
    for folder in ("Data", "Systems"):
        d = FDJ_DIR / folder
        if d.exists():
            paths.extend(sorted(d.glob("*.lua")))

    for p in paths:
        if p.name == "WalkNet.lua":
            continue
        rel = str(p.relative_to(FDJ_DIR)).replace("\\", "/")
        h.update(rel.encode("utf-8"))
        h.update(p.read_bytes())

    for media_sub in ("Media", "Media/Maps", "Media/MapPatches"):
        md = FDJ_DIR / media_sub
        if md.exists():
            for f in sorted(md.iterdir()):
                if f.is_file():
                    st = f.stat()
                    rel = str(f.relative_to(FDJ_DIR)).replace("\\", "/")
                    h.update(f"{rel}:{st.st_size}:{int(st.st_mtime)}".encode("utf-8"))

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


def get_diff_report() -> dict:
    res = run_cmd([sys.executable, str(SFUI_DIR / "scripts" / "import_fdj_data.py"), "--diff-json"], check=False)
    if res.returncode == 0 and res.stdout.strip():
        try:
            return json.loads(res.stdout)
        except Exception:
            pass
    return {}


def build_agy_prompt(version: str, diff_report: dict, git_stat: str) -> str:
    return (
        f"ForeverDungeonJournal updated to v{version} at {FDJ_DIR}.\n"
        f"Our deterministic scripts (`build_dungeon_maps.py`, `import_fdj_data.py`, `pack_dj_camelot.py`) "
        f"have already synced textures, patches, boss/trash loot, quests, and pins.\n\n"
        f"Detected diff before deterministic import:\n{json.dumps(diff_report, indent=2)}\n\n"
        f"Deterministic file changes (`git status --short`):\n{git_stat or '(none)'}\n\n"
        f"Task:\n"
        f"1. Inspect the updated FDJ files (`ForeverDungeonJournal/Core/Journal.lua`, `Data/*.lua`, `Systems/*.lua`) "
        f"for any NEW dungeon maps, floor layouts, new quest chains, new boss mechanics/summons, or new features "
        f"that our deterministic scripts did not automatically handle (e.g., new map entries in FDJ_TO_SFUI_ID, "
        f"new UI features, or new utility textures).\n"
        f"2. Only if genuinely needed, adapt and integrate them into `sfui` (`frames/dungeonjournal/*`, "
        f"`scripts/build_dungeon_maps.py`, `scripts/import_fdj_data.py`). If the deterministic import already "
        f"handled everything cleanly, make no extra code edits.\n\n"
        f"Mandatory SFUI Project Philosophies (STRICT):\n"
        f"- Strictly lowercase text in all UI strings, tooltips, labels, comments, and commit messages ('no caps').\n"
        f"- NEVER create standalone event frames (`CreateFrame` + `RegisterEvent`). Route ALL events and `RegisterUpdate` "
        f"loops through `sfui.events` (`dispatcher.lua`) with an `_initialized` guard and 0% idle CPU when hidden/inactive.\n"
        f"- Keep heavy cold tables (maps, BLPs) inside the `LoadOnDemand: 1` "
        f"companion addon `sfui_dungeon_maps/` so main `sfui` startup heap stays minimal.\n"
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
    parser.add_argument("--force", action="store_true", help="Run even if FDJ fingerprint matches last_fingerprint")
    parser.add_argument("--seed-baseline", action="store_true", help="Record current FDJ v/fingerprint as synced baseline without modifying files")
    parser.add_argument("--verbose", action="store_true", help="Print verbose diagnostic details")
    args = parser.parse_args()

    if not FDJ_DIR.exists():
        print(f"fdj directory not found: {FDJ_DIR}")
        return

    state = load_state()
    state["last_run"] = int(time.time())
    version = get_fdj_version()
    fp = compute_fdj_fingerprint()

    if args.seed_baseline:
        state["last_version"] = version
        state["last_fingerprint"] = fp
        state["last_sync"] = f"v{version} baseline"
        state["last_sync_time"] = int(time.time())
        save_state(state)
        print(f"seeded fdj baseline v{version} ({fp[:12]}).")
        return

    if not args.force and fp and fp == state.get("last_fingerprint"):
        if not args.dry_run:
            save_state(state)
        print("no new dungeonjournal updates.")
        return

    print(f"detected fdj state change: v{version} (fp={fp[:12]})")
    diff_report = get_diff_report()

    if args.dry_run:
        prompt = build_agy_prompt(version, diff_report, "(dry-run)")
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
        run_cmd([sys.executable, str(SFUI_DIR / "scripts" / "build_dungeon_maps.py")], check=True)
        run_cmd([sys.executable, str(SFUI_DIR / "scripts" / "import_fdj_data.py")], check=True)
        run_cmd([sys.executable, str(SFUI_DIR / "scripts" / "pack_dj_camelot.py")], check=True)

        # 2. Invoke agy for any new maps/systems/quirks beyond deterministic tables
        git_stat = run_cmd(["git", "status", "--short"], check=False).stdout.strip()
        prompt = build_agy_prompt(version, diff_report, git_stat)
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

        # 3. Release protection: ensure sfui.toc version & CHANGELOG.md are never bumped by auto-sync
        run_cmd(["git", "checkout", "--", "sfui.toc", "CHANGELOG.md"], check=False)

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
