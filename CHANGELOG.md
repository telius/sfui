# changelog

## v1.156 (2026-11-29)

### new features & improvements

- **shaman totem bar calls & totemic recall (`frames/bars/totembar.lua`, `frames/options/tabs/tab_classutility.lua`, `config.lua`, `core.lua`)**:
  - added unified multicast call support for call of the elements, call of the ancestors, and call of the spirits on the left of the totem bar with mouse-wheel/right-click call switching, per-call server slot syncing, empty/skip slot selection, and automatic class utility keybind handoff with classic era `/castsequence` fallback.
  - added totemic recall (`36936`) button on the right of the totem bar with active-totem alpha feedback, cooldown tracking, `/click SfuiTotemRecallBtn` macro support, and bar visibility toggles in class utility options.
- **camelot craft profit engine & radar (`frames/crafting/engine.lua`, `frames/crafting/prices.lua`, `frames/crafting/professions.lua`, `frames/crafting/radar.lua`, `frames/crafting/tooltips.lua`, `frames/crafting/trainer.lua`, `frames/options/tabs/tab_recipes.lua`, `commands.lua`)**:
  - added tsm/auctionator freshness-aware pricing, recipe break-even and cross-alt sub-craft arbitrage calculations, inline professions/trainer profit annotations, tooltips, and the on-demand `/sf craft` profit radar.
- **pooled group loot rolls ui (`frames/gear/lootrolls.lua`, `frames/gear/lootfeed.lua`, `frames/options/tabs/tab_lootfeed.lua`, `config.lua`)**:
  - added a lightweight pooled replacement for blizzard group loot roll frames with configurable sizing, growth direction, timers, and a test roll button in loot options.
- **action bar presets & shared bars (`frames/actionbars/presets.lua`, `frames/options/tabs/tab_actionbars.lua`, `commands.lua`)**:
  - added action bar presets, per-spec auto-save/restore, shared utility bars across specs, and `/sf bars` slash commands.
- **shaman reminders & camelot data/ui updates (`frames/reminders/buffs_data.lua`, `frames/options/tabs/tab_buffs.lua`, `frames/fishing/fishing_atlas.lua`, `frames/fishing/fishing_hud.lua`, `frames/professions/`, `frames/quests/modules/q_camelot_recipes.lua`, `frames/merchant/merchant.lua`, `frames/alts/alts.lua`, `data/`)**:
  - added preferred shaman shield reminder selection (`auto`, `lightning shield`, `water shield`) and updated camelot recipe, fishing, dungeon journal, and merchant/alt integrations.

### bug fixes & reliability

- **active & multicast totem textures (`frames/bars/totembar.lua`)**:
  - fixed ranked totems summoned via call spells swapping to question-mark textures by forwarding `GetTotemInfo` icon/spellid and `C_ActionBar.GetActionTexture` fallbacks, stripping trailing roman numeral ranks in `StripRank`, and preventing `INV_Misc_QuestionMark` misses from poisoning `iconCache`.
