# changelog

## v1.165 (2026-12-08)

### new features & improvements

- **forever / classic stat priority & weight editor** (`frames/gear/stat_editor.lua`, `frames/gear/gear.lua`, `frames/gear/gear_camelot.lua`, `frames/gear/highest/scorer.lua`, `frames/gear/highest.lua`, `frames/gear/upgrades.lua`, `sfui.toc`):
  - replaced the cramped classic stat priority strip with a clickable color-coded summary bar plus `edit` and `rst` controls.
  - added a docked pop-out stat editor with **rank mode** (drag-and-drop reordering, `shift+click` pin to `#1`, `= / >` tie toggles, `^ / v` nudges, `on / off` mute toggles), **weights mode** (per-stat sliders, exact numeric inputs, pawn string `import`/`export`, and clean rank <-> weight conversion), contextual per-role presets, and a live read-only bag-swap preview with `apply`.
  - added `stat_disabled` scoring support across role persistence and upgrades caching, aligned classic default tie fallback with the `>` ui, and fixed classic `pawn_weights` independent primary-stat mapping.
- **warband rare kill tracking & multi-account sync** (`frames/rares/rares_core.lua`, `frames/rares/rares_recorder.lua`, `frames/rares/rares_tab.lua`, `frames/rares/rares_tab_list.lua`, `frames/rares/rares_tab_detail.lua`, `frames/map/providers/pins_rares.lua`, `frames/sync/merge.lua`, `frames/sync/sync.lua`, `sfui_options/tabs/tab_sync.lua`):
  - added warband-wide rare kill ledger (`PARTY_KILL`, combat-engaged `UNIT_DIED`, `LOOT_OPENED`), crdt manifest/delta sync, machine-store reconciliation, and killed badges/counters in the adventure guide and map tooltips.
- **open-source data sync pipeline & refreshed camelot datasets** (`scripts/sync_core.py`, `scripts/sync-data.py`, `scripts/sync-recipes.py`, `scripts/sync-dj-loot.py`, `scripts/sync-fishing.py`, `scripts/sync-rares.py`, `data/recipes_camelot.lua`, `data/rares_camelot.lua`):
  - migrated data sync pipelines onto open online/community sources (`wago.tools` `wowf` db2 csvs, `nether.wowhead.com` json tooltips, `wowsims/forever`, and `kemayo/wow-handynotes-forever`) with `--on-update` gating and refreshed recipe/rare datasets.

### bug fixes

- **pet manager minimap menu lod crash** (`core.lua`, `frames/automation/pets.lua`):
  - registered load-on-demand safe `sfui.pets` ui entrypoints at startup and guarded the minimap button callback so opening `pet manager` before loading `sfui_options` no longer throws `attempt to call a nil value`.
- **rare alert toast layering** (`frames/rares/rares_radar.lua`):
  - parented rare alert toast text and buttons inside an elevated `content` frame so text never renders behind themed window backdrops.
