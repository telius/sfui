# changelog

## v1.163 (2026-12-04)

### new features & improvements

- **forever / camelot rares, treasures & secrets tracker** (`frames/rares/`, `data/rares_camelot.lua`, `data/rares_secrets_camelot.lua`, `frames/map/providers/pins_rares.lua`, `frames/map/providers/pins_secrets.lua`, `sfui_options/tabs/tab_rares.lua`, `commands.lua`, `frames/gear/upgrades.lua`, `scripts/sync-rares.py`):
  - added full rare mob, treasure, and secrets tracking with adventure guide tab (`/rares`, `/sfrares`), live rare radar alerts with combat-safe target/mark buttons (`core/widgets.lua`), and rare drop integration in the gear upgrades browser.
  - added fitted spawn-area and patrol-path overlays (`frames/map/pin_areas.lua`, `media/pins/area_*.tga`), left-click spawn toggle, right-click adventure guide shortcut, ctrl-click pin hiding, and a restore hidden pins button in options.
  - rebuilt the camelot rare dataset (`424` rares, `2118` spawns across `50` zones) using open community sources and local item metadata.
- **map & minimap pin engine overhaul** (`frames/map/pins.lua`, `media/pins/`):
  - added dark badge plate, icon, and clean pin styles, inverse zoom scaling, hover elevation, and stitched continent projection with map filter menu toggles.
- **spell school damage, healing & protection paladin gear scoring** (`data/stats.lua`, `core/items.lua`, `frames/gear/highest.lua`, `frames/gear/highest/scorer.lua`, `frames/gear/highest/validator.lua`):
  - added tooltip parsing, per-spec school affinity scoring, and validation for school-specific spell damage (`frost`, `fire`, `shadow`, `nature`, `arcane`, `holy`), pure healing, and hybrid healing+damage stats without double-counting.
  - configured healer spell-damage affinities (`0.5x` vs `1.0x` healing for holy/disc priest, resto druid, resto shaman, and holy paladin), demo warlock (`fire=1.0`, `shadow=0.5`), and protection paladin spell power / holy damage priority with fast 1h spellpower weapon scoring.
- **consumable reminders, shared item tags & datasets** (`frames/reminders/buffs_consumables.lua`, `frames/reminders/buffs.lua`, `frames/reminders/buffs_scan.lua`, `frames/dungeonjournal/dj_itemtags.lua`, `data/fishing_camelot.lua`, `data/recipes_camelot.lua`):
  - expanded consumable buff filters and item lookup behavior, added shared adventure guide item status tags (recipe, upgrade, wishlist, ah price), and refreshed fishing and recipe datasets.

### bug fixes & cleanup

- **rares dispatcher callbacks** (`frames/rares/rares_core.lua`, `frames/rares/rares_radar.lua`):
  - fixed `on_setting_changed` and `on_nameplate_added` callback signatures to account for the dispatcher event/message argument so live option changes and nameplate radar detection apply immediately.
- **legacy map & travel cleanup** (`frames/dungeonjournal/dj_travel.lua`, `frames/map/providers/pins_camelot_quests.lua`, `sfui_dungeon_maps/data/walknet_camelot.lua`):
  - removed obsolete walknet travel routing and legacy camelot quest pin provider files.
