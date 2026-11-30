# changelog

## v1.158 (2026-11-30)

### new features & improvements

- **dungeon journal equipped item comparison tooltips** (`frames/dungeonjournal/dungeonjournal.lua`, `frames/dungeonjournal/dj_bosses.lua`, `frames/dungeonjournal/dj_quests.lua`):
  - automatically shows equipped-slot comparison tooltips when hovering boss loot and quest reward items in the dungeon journal without holding shift, preserves comparisons across async tooltip data refreshes, skips comparisons on recipe items, and cleanly hides shopping tooltips on mouseout.
