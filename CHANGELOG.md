# changelog

## v1.161 (2026-12-02)

### bug fixes

- **shield armor & thousands-separator tooltip parsing** (`core/items.lua`, `frames/gear/highest/validator.lua`, `frames/gear/lootfeed.lua`):
  - fixed `get_shield_stats` and `parse_tooltip_stat_line` so armor and stat values with thousands separators (`1,391 armor`, `1.391 armor`, `+1,200 armor`, `1,050` ap) parse cleanly instead of returning `0` (which caused 1,000+ armor shields like `aegis of the scarlet commander` to be scored as downgrades for tanks), prevented `armor penetration` lines from bleeding into armor, unified grouped dps and weapon damage range parsing, and fixed 1,000+ scaled tooltip item levels and reputation gains.
- **quest & progress objective fraction parsing** (`frames/quests/helpers/q_common.lua`, `frames/quests/helpers/q_tooltip.lua`, `frames/sync/sync.lua`, `frames/alts/alts_standard.lua`):
  - fixed `cur/max` objective matching so comma-formatted targets like `500/1,500` are no longer misread as `500/1` and falsely marked finished.
- **dungeon journal quest detail crash & tab initialization** (`frames/dungeonjournal/dj_quests.lua`, `frames/dungeonjournal/dj_bosses.lua`, `frames/dungeonjournal/dungeonjournal.lua`):
  - hoisted `FindTurninSpot`, `ResolveQuestMapCoords`, and `NormalizeCoordPair` to module scope (fixing the `dj_quests.lua:1199` nil call crash), switched `FindTurninSpot` to `pairs` over hash-keyed `turninSpots`, localized `UpdateAllBossButtonsWishlistState`, and hardened `SyncActivePanel` / lazy tab initialization order so tab highlights stay aligned with the active panel.
