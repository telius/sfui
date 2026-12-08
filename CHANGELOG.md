# changelog

## v1.166 (2026-12-08)

### new features & improvements

- **player buffs, debuffs & external defensives styling** (`frames/bars/auras.lua`, `config.lua`, `frames/tracking/trackedoptions.lua`, `sfui_options/tabs/tab_buffs.lua`, `sfui.toc`, `sfui_options/sfui_options.toc`):
  - integrated blizzard's native player buffs, debuffs, and external defensives buckets with taint-safe sfui icon skinning, debuff type borders, duration/stack typography, optional horizontal centering, and live buffs tab controls across all clients.
- **wowsims forever spec & off-meta gear presets** (`scripts/sync-presets.py`, `scripts/sync-data.py`, `data/presets_camelot.lua`, `frames/gear/stat_editor.lua`, `core/bridge.lua`, `sfui.toc`):
  - added automated `wowsims/forever` ep preset generation (44 presets across all 9 classes, combining parsed sim weights with on-demand `wowsimcli` finite-difference sims for prot paladin, warlock, and mage) wired into `sync-data.py --on-update`.
  - upgraded the classic/forever stat editor with multi-row preset chips (up to 8 per spec plus `default`), hover weight tooltips, and spirit stat support for warrior tank/dps pools.
- **world map pin filtering & clutter controls** (`frames/dungeonjournal/dungeonjournal.lua`, `frames/map/providers/pins_dungeonjournal.lua`, `sfui_options/tabs/tab_objectives.lua`, `frames/map/providers/pins_recipes.lua`, `sfui_options/tabs/tab_recipes.lua`, `frames/rares/rares_core.lua`, `frames/map/providers/pins_rares.lua`, `sfui_options/tabs/tab_rares.lua`):
  - added default-on dungeon quest pin level-range filtering (`only dungeons in level range`) with automatic refresh on level up.
  - added `ctrl+click` hiding for recipe world map pins plus a `restore hidden pins` button in the recipes options tab.
  - enabled `hide killed rares` by default for warband-killed rares with a toggle in the rares options tab.
- **removed legacy in-dungeon live position tracker** (`frames/dungeonjournal/dj_map.lua`, `frames/dungeonjournal/dungeonjournal.lua`, `sfui.toc`, `sfui_dungeon_maps/sfui_dungeon_maps.toc`, `scripts/fdj-autosync.py`, `scripts/import_fdj_data.py`):
  - removed `dj_position.lua` and `dungeon_position_camelot.lua` along with unused calibration sync references.

### bug fixes

- **classic / forever gear scoring for gray & low-stat armor** (`frames/gear/highest/validator.lua`, `frames/gear/highest/scorer.lua`):
  - rejected poor/gray non-ammo equipment at level 10+ (including `best owned:` baselines) and rebalanced classic armor scaling so unstated gray pieces no longer outscore statted blues.
