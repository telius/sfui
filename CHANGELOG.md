# changelog

## v1.159 (2026-11-30)

### new features & improvements

- **multi-set gear tracking & best-owned baselines (forever / camelot)** (`frames/gear/gear_camelot.lua`, `frames/gear/highest.lua`, `frames/gear/upgrades.lua`, `frames/alts/alts.lua`, `frames/automation/triage.lua`, `frames/gear/lootfeed.lua`, `frames/dungeonjournal/dj_bosses.lua`, `frames/dungeonjournal/dj_sidebar.lua`):
  - added class-prefixed per-role config isolation, quick-dock multi-set role and resistance tracking, bank-scanned owned gear baselines, multi-set and `best owned:` upgrade tooltips, triage protection for tracked off-sets/resists, and decoupled role filtering in the upgrades finder.
- **forever dungeon tracker vendor/ah split & layout** (`frames/quests/modules/q_camelot_dungeon.lua`):
  - split dungeon loot valuation into vendor vs auction house estimates (skipping soulbound/quest items from ah totals) and reorganized the summary block into a cleaner 3-row layout.
- **warlock demonic sacrifice reminder & camelot trait caching** (`core/talents_camelot.lua`, `frames/reminders/buffs_data.lua`, `frames/reminders/buffs_scan.lua`):
  - added `demonic sacrifice` (`18788`) reminder tracking all four sacrifice buffs (`18789`–`18792`), suppressed conflicting `pet` and `soul link` reminders while active, and added cached `C_Traits` talent fallback for forever.
- **disable blizzard auto-add spells to actionbars** (`config.lua`, `frames/actionbars/actionbars.lua`, `frames/actionbars/presets.lua`, `sfui_options/tabs/tab_actionbars.lua`):
  - added an action bars option to stop blizzard from automatically adding newly learned spells to action bars.
- **load-on-demand options & memory/cpu optimizations** (`sfui_options/sfui_options.toc`, `frames/options/options_loader.lua`, `data/dj_camelot.lua`, `data/recipes_camelot.lua`, `frames/gear/upgrades_data.lua`, `.pkgmeta`):
  - split the options panel into a standalone load-on-demand `sfui_options` addon, packed camelot dungeon journal and recipe datasets with lazy decoding, split static upgrades metadata, and reduced idle ticker and table allocation overhead.

### bug fixes

- **classic 1h/2h, shield, off-hand & dual-wield scoring** (`data/rules.lua`, `frames/gear/highest/validator.lua`, `frames/gear/highest/scorer.lua`, `frames/gear/highest/solvers.lua`, `frames/gear/highest.lua`):
  - gated shield armor/block scoring strictly to tanks and required caster/healer stats on shields for intellect specs, tightened classic role weapon rules (`ret`, `arms`, `fury`, `enh`, `prot`), scaled classic off-hand melee dps to 50%, unified 2h vs 1h+oh pair evaluation across solver/baseline/upgrades, and fixed per-slot pooled weapon aliasing in `GetBestItems`.
