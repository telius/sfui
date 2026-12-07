# changelog

## v1.164 (2026-12-07)

### new features & improvements

- **warband rare kill tracking & multi-account sync** (`frames/rares/rares_core.lua`, `frames/rares/rares_recorder.lua`, `frames/rares/rares_tab.lua`, `frames/rares/rares_tab_list.lua`, `frames/rares/rares_tab_detail.lua`, `frames/map/providers/pins_rares.lua`, `frames/sync/merge.lua`, `frames/sync/sync.lua`, `sfui_options/tabs/tab_sync.lua`):
  - added warband-wide rare kill ledger detecting `PARTY_KILL`, combat-engaged `UNIT_DIED`, and `LOOT_OPENED` with guid/npc deduplication.
  - added crdt manifest/delta sync (`DATA_RARES_KILLED`, `DELTA_RARE_KILL`), same-pc machine-store reconciliation, and the `sync rare kills (warband)` option toggle.
  - marked killed rares in the dungeon journal rares tab (`✓`, `[killed]` / `[killed xN]` badges, subtle green borders, zone `killed/total` counters, detail killer/toon summary) and map pin tooltips.
- **open-source data sync pipeline & refreshed camelot datasets** (`scripts/sync_core.py`, `scripts/sync-data.py`, `scripts/sync-recipes.py`, `scripts/sync-dj-loot.py`, `scripts/sync-fishing.py`, `scripts/sync-rares.py`, `data/recipes_camelot.lua`, `data/rares_camelot.lua`):
  - migrated `zones`, `dj`, `recipes`, `fishing`, and `rares` sync pipelines off waf-gated html scraping onto open online/community sources (`wago.tools` `wowf` db2 csvs, `nether.wowhead.com` json tooltips, `wowsims/forever`, and `kemayo/wow-handynotes-forever`), with fail-fast circuit breaking and `--on-update` build/sha gating.
  - refreshed forever datasets (`2,236` recipes with `674` exact map waypoints and `0` missing npcs; `431` rares / `420` mapped / `5,536` spawn points).

### bug fixes

- **rare alert toast layering** (`frames/rares/rares_radar.lua`):
  - parented rare alert toast text and buttons inside a dedicated elevated `content` frame so text never renders behind themed window backdrops.
