# changelog

## v1.160 (2026-12-02)

### new features & improvements

- **forever / camelot dungeon maps, patrols, loot & quest data** (`sfui_dungeon_maps/data/dungeon_maps_camelot.lua`, `data/dj_camelot.lua`, `data/dj_maps_camelot.lua`, `frames/dungeonjournal/dj_map.lua`, `frames/dungeonjournal/dj_bosses.lua`, `frames/dungeonjournal/dj_tooltips.lua`, `frames/quests/modules/q_camelot_dungeon.lua`):
  - imported updated map patches (`dire maul: north`, `maraudon`, `stratholme: living`, `stratholme: undead`), locked gate icons, boss patrol paths with hover highlights, `shapers_terrace` boss/quest pins, boss summon tooltips, faction-only tags, trash drop tables, and container/box loot tooltips.
- **live in-instance player position** (`frames/dungeonjournal/dj_position.lua`, `sfui_dungeon_maps/data/dungeon_position_camelot.lua`, `frames/dungeonjournal/dj_map.lua`, `frames/dungeonjournal/dungeonjournal.lua`):
  - added trilateration-based live player position tracking inside classic/forever dungeon maps with a class-colored player dot and toggle option.
- **quest chain guides & walkthrough enrichments** (`frames/dungeonjournal/dj_chains.lua`, `frames/dungeonjournal/dj_quests.lua`, `frames/gear/sets.lua`):
  - added dungeon quest chain guides (`tier 0.5`, `sleeping bag`, `mallet of zul'farrak`, `onyxia` shortcut), walkthrough callouts, quest xp tags, breadcrumb checklists, inline uldaman minimap previews, and turn-in map links.
- **walknet travel routing & npc raid-marking** (`frames/dungeonjournal/dj_travel.lua`, `sfui_dungeon_maps/data/walknet_camelot.lua`, `frames/map/providers/pins_dungeonjournal.lua`, `frames/dungeonjournal/dj_map.lua`, `frames/dungeonjournal/dj_quests.lua`):
  - added walknet world travel routing with automatic waypoint clearing, alt-click/menu dungeon pin routing, and combat-safe target & raid-mark buttons.
- **tooltip item comparison & camelot database updates** (`core/items.lua`, `frames/dungeonjournal/dungeonjournal.lua`, `data/recipes_camelot.lua`, `data/fishing_camelot.lua`, `frames/reminders/buffs_data.lua`, `frames/reminders/buffs_providers.lua`):
  - enabled native shopping tooltip item comparison on `sfui.tooltip` and dungeon journal tooltips, updated camelot recipe and fishing datasets, and expanded warlock `demonic sacrifice` provider matching.
- **core caching, aura scanning & sync performance** (`common.lua`, `core/items.lua`, `core/pool.lua`, `core/widgets.lua`, `sfui_options/options.lua`, `frames/reminders/buffs_scan.lua`, `frames/sync/codec.lua`, `frames/sync/merge.lua`, `frames/sync/sync.lua`, `frames/map/pins.lua`, `frames/map/overlay.lua`):
  - added bounded cache eviction primitives, consolidated item caching and common widget/api helpers, reduced aura scan and map polling overhead, and filtered redundant sync updates.

### bug fixes

- **secret-value validation & api hardening** (`compat.lua`, `core/safety.lua`, `frames/tracking/cdm.lua`, `frames/sync/merge.lua`):
  - added secret-safe wrappers (`safe_lower`, `safe_num`, `safe_str`, `are_auras_secret`, `format_number_short`, `split_copper`), guarded spell/item/cooldown compatibility apis against secret values, fixed multi-return `GetItemInfo` handling in cooldown manager drops, and isolated peer quest delta scratch storage in sync merge.
