# changelog

## v1.157 (2026-11-29)

### new features & improvements

- **forever dungeon run tracker & in-dungeon objective filter** (`frames/quests/modules/q_camelot_dungeon.lua`, `frames/quests/engine/q_tracker.lua`, `frames/quests/engine/q_layout.lua`, `frames/quests/engine/q_blocks.lua`, `frames/options/tabs/tab_objectives.lua`, `sfui.toc`):
  - added a top-stacked objective tracker hud inside forever/classic dungeons with a live 1 hz timer, non-rare boss progress (`BOSS_KILL`/`ENCOUNTER_END` via `encounterBosses`, `UNIT_DIED` npc id, and combat death matching), xp/hr, coin + loot value, wishlist boss stars, and automatic hiding of non-dungeon objectives while inside an instance.
- **onyxia attunement alert & journal badge** (`frames/dungeonjournal/dj_onyxia.lua`, `frames/dungeonjournal/dungeonjournal.lua`, `sfui.toc`):
  - added a level-gated readiness toast (48 alliance / 55 horde) and journal header progress badge with click-to-open quest chain, shift-click waypoint setting, and automatic hide once attuned.
- **dungeon journal data & maps sync** (`data/dj_camelot.lua`, `data/dj_maps_camelot.lua`, `scripts/build_dungeon_maps.py`, `sfui_dungeon_maps/data/dungeon_maps_camelot.lua`, `sfui_dungeon_maps/media/`):
  - updated shadowfang keep to the 4-floor fresh map layout and pins, added blackmaw hold boss pins, transitions, passage links, and quest pins, backfilled +58 bosses, +16 rare flags, +1,513 items, +238 quests with prereq chains, and added 266 encounter id mappings.
- **group loot rolls ux & independent mover** (`frames/gear/lootrolls.lua`):
  - added an independent movers-supported anchor (centered by default), post-roll row persistence until winner announcement, roll counts on buttons with hover breakdowns, and dispatcher `RegisterUpdate` loop wiring.
- **dispatcher, helpers & memory telemetry wiring** (`dispatcher.lua`, `core/module.lua`, `frames/mem.lua`, `frames/crafting/engine.lua`, `frames/crafting/radar.lua`):
  - added `FILE_MODULE_MAP` attribution for `lootrolls` and `camelot_dungeon`, `RegisterUpdate` loops across new modules for `sfuibug` tracking, shared formatting/item helpers, and `mem.lua` telemetry cards for `lootrolls`, `camelot_dungeon`, `crafting`, and `dungeonjournal` onyxia status.

### bug fixes & reliability

- **group loot rolls parsing & deduplication** (`frames/gear/lootrolls.lua`):
  - fixed winner announcements showing numeric ids instead of player names and resolved first/last name roll count deduplication in 5-player groups.
- **shaman totem state tracking** (`frames/bars/totembar.lua`, `frames/tracking/tracking_classic.lua`):
  - improved totem state tracking and parsing reliability.
