# changelog

## v1.167 (2026-12-09)

### improvements & cleanup

- **standardized typography & shadow/outline removal** (`config.lua`, `common.lua`, `core/widgets.lua`, `frames/`, `sfui_options/`):
  - removed text outlines and drop shadows globally across frames, bars, tooltips, and options panels, unifying font setup through shared helpers.
- **standardized options panel & tab helpers** (`sfui_options/helpers.lua`, `sfui_options/options.lua`, `sfui_options/tabs/`):
  - unified tab typography, colors, button sizes, layout spacing, and refresh groups across all options tabs.
- **shared ui widgets, compat & database primitives** (`core/widgets.lua`, `compat.lua`, `common.lua`):
  - added `WHITE_TEX`, `FLAT_BACKDROP`, `BG_ONLY_BACKDROP`, `get_pixel_backdrop`, `create_editbox`, `attach_hover_border`, `make_draggable`, `sfui.compat.is_camelot_client()`, and table-driven scalar defaults in `initialize_database`.
- **data-driven theme engine & theme options** (`frames/themes/engine.lua`, `frames/themes/oldgod.lua`, `frames/themes/fallensanctum.lua`, `frames/themes/maw.lua`, `frames/themes/necrolord.lua`, `sfui_options/tabs/tab_theme.lua`):
  - consolidated theme alias resolution, slice backdrop toggles, bar texture dispatch, close/selected button styles, and theme preview/option wiring into lookup tables.
- **codebase leanness & module deduplication** (`frames/tracking/trackedoptions.lua`, `frames/quests/helpers/q_common.lua`, `frames/quests/modules/`, `frames/gear/sets.lua`, `frames/gear/upgrades.lua`, `sfui_options/tabs/`):
  - removed dead code and unused locals, migrated inline backdrops, square icon crops, secret-value wrappers, tsm pricing lookups, editboxes, and custom tooltips to shared primitives, and deduplicated tracked options and quest tracker event/section helpers.
