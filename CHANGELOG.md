# changelog

## v1.162 (2026-12-03)

### new features & improvements

- **forever / camelot dungeon maps & position sync (fdj v3.0.1)** (`data/dj_camelot.lua`, `data/dj_maps_camelot.lua`, `frames/dungeonjournal/dj_position.lua`, `sfui_dungeon_maps/data/dungeon_maps_camelot.lua`, `sfui_dungeon_maps/data/dungeon_position_camelot.lua`, `sfui_dungeon_maps/media/MaraudonVylestemVine.blp`):
  - synced updated dungeon map pins, shadowfang keep fresh floor textures, maraudon vylestem vine overlay, and expanded live in-instance position calibration data.
- **automation & release tooling hardening** (`scripts/fdj-autosync.py`, `scripts/bugjar-autofix.py`, `scripts/weekly-release.py`):
  - added `luacheck .` pre-commit verification to the automated fdj sync and bugjar patcher scripts and updated the weekly release script to bump all companion `.toc` files together.

### bug fixes

- **tier 0.5 quest chain class detection** (`frames/dungeonjournal/dj_chains.lua`):
  - fixed `UnitClass("player")` class token capture in `BuildStepsForKey` so non-warrior classes display their correct tier 0.5 chain and `luacheck` passes cleanly.
