# changelog

## v1.169 (2026-12-19)

### forever 1.60.2 readiness & bug fixes

- **interface version**: added `16002` support across `sfui.toc` and all companion addon `.toc` files.
- **alts bank scanning** (`frames/alts/alts.lua`): switched `Enum.BagIndex.CharacterBankTab_*` scanning from a fixed 1–6 loop to dynamic iteration to cover the 7th camelot bank tab.
- **super-tracking combat safety** (`frames/quests/modules/q_worldevents.lua`, `frames/quests/modules/q_collectables.lua`): added `InCombatLockdown()` guards to direct `C_SuperTrack` fallbacks.
- **camelot data updates**: refreshed drop rates, zone metadata, fishing data, presets, rares, and recipe catalog (`sfui_camelot_data/data/recipes_camelot.lua`, `sfui_camelot_data/data/fishing_camelot.lua`, `data/presets_camelot.lua`, `data/rares_camelot.lua`).
