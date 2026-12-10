local addonName, addon = ...
sfui = sfui or {}
sfui.theme = sfui.theme or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/themes/engine.lua
--  Extensible Driver-Based Theme Engine
-- ══════════════════════════════════════════════════════════════════════════════

local C_Texture = _G.C_Texture
local unpack = _G.unpack or table.unpack
local type = _G.type
local pairs = _G.pairs
local ipairs = _G.ipairs
local table_insert = table.insert
local table_remove = table.remove
local pcall = _G.pcall
local CreateFrame = _G.CreateFrame
local math_max = math.max
local math_min = math.min


local I                     = sfui.theme._internal
local registeredThemes      = I.registeredThemes
local registered_windows    = I.registered_windows
local registered_headers    = I.registered_headers
local registered_buttons    = I.registered_buttons
local registered_close_buttons = I.registered_close_buttons
local registered_inputs     = I.registered_inputs
local registered_dropdowns  = I.registered_dropdowns
local registered_cards      = I.registered_cards
local registered_tabs       = I.registered_tabs
local registered_bars       = I.registered_bars
local registered_scrollbars = I.registered_scrollbars

-- ─── Bar / StatusBar Theming API ──────────────────────────────────────────────
--
-- bar types passed to ApplyStatusBarStyle / RegisterBar:
--   "health"       – player health bar (bar0)
--   "power"        – player primary power (bar_minus_1)
--   "secondary"    – player secondary resource (bar1: combo points, holy power…)
--   "rune"         – individual DK rune segment
--   "vigor"        – dragonriding vigor
--   "mountspeed"   – dragonriding mount speed
--   "threat"       – threat status bar
--   "castbar"      – any cast-bar backdrop/bar
--   "swing"        – swing timer bar (main-hand, off-hand, ranged)
--   "target"       – target health / power bar
--

--- Apply theme colors to a status-bar backdrop.
--- Touches ONLY backdrop color & border — never the bar fill color, which
--- is managed by each bar's own combat-update logic.
--- @param bar Frame   the StatusBar (must have a .backdrop child, or be a backdrop frame itself)
--- @param barType string
function sfui.theme.ApplyStatusBarStyle(bar, barType)
    if not bar then return end
    local backdrop = bar.backdrop or bar
    if not backdrop then return end
    sfui.common.set_pixel_snapping(bar)
    sfui.common.set_pixel_snapping(backdrop)

    local activeID  = sfui.theme.GetActiveThemeID()
    local theme     = registeredThemes[activeID] or registeredThemes.modern or {}
    local pal       = sfui.theme.GetPalette()
    local bars_def  = theme.bars or {}
    local isCamelot = (activeID == "camelot")

    -- Resolve per-type override from theme definition, fall back to palette
    local bgCol  = (bars_def[barType] and bars_def[barType].backdropColor) or bars_def.backdropColor or pal.backdropColor or { 0, 0, 0, 0.55 }
    local bdCol  = (bars_def[barType] and bars_def[barType].borderColor)   or bars_def.borderColor   or pal.borderColor   or { 0, 0, 0, 1 }
    local bdSize = (bars_def[barType] and bars_def[barType].borderSize)    or 1

    if backdrop.SetBackdrop then
        backdrop:SetBackdrop(sfui.widgets.get_pixel_backdrop(bdSize))
        backdrop:SetBackdropColor(bgCol[1], bgCol[2], bgCol[3], bgCol[4] or 0.55)

        if backdrop.SetBackdropBorderColor then
            if isCamelot then
                backdrop:SetBackdropBorderColor(0, 0, 0, 1)
            else
                backdrop:SetBackdropBorderColor(bdCol[1], bdCol[2], bdCol[3], bdCol[4] or 1)
            end
        end
    end

    -- Target bar with native Nameplate bezel: preserve nameplateBorder
    if barType == "target" and backdrop.nameplateBorder and backdrop.nameplateBorder:IsShown() then
        if backdrop.SetBackdropBorderColor then
            backdrop:SetBackdropBorderColor(0, 0, 0, 0)
        end
    end
end

--- Apply themed decorations to a cast-bar (icon border, spark color).
--- Safe to call every time the cast bar is shown; only styles static elements.
--- @param bar Frame   the cast StatusBar (must have .IconFrame and/or .Spark)
function sfui.theme.ApplyCastBarDecoration(bar)
    if not bar then return end
    local activeID = sfui.theme.GetActiveThemeID()
    local theme    = registeredThemes[activeID] or registeredThemes.modern or {}
    local bars_def = theme.bars or {}
    local isCamelot = (activeID == "camelot")

    -- Style the icon frame border
    local iconFrame = bar.IconFrame
    if iconFrame and iconFrame.SetBackdrop then
        local bc = (bars_def.castbar and bars_def.castbar.iconBorderColor) or { 0, 0, 0, 1 }
        iconFrame:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
        iconFrame:SetBackdropColor(0, 0, 0, 1)
        iconFrame:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4] or 1)
        if iconFrame.borderBackdrop then
            iconFrame.borderBackdrop:SetBackdropColor(0, 0, 0, 1)
            iconFrame.borderBackdrop:SetBackdropBorderColor(bc[1], bc[2], bc[3], bc[4] or 1)
        end
    end

    -- Style the cast spark / leading pip
    local spark = bar.Spark
    if spark then
        local sc = (bars_def.castbar and bars_def.castbar.sparkColor) or (bars_def.sparkColor)
        if sc then
            spark:SetVertexColor(sc[1], sc[2], sc[3], sc[4] or 1.0)
        elseif isCamelot then
            -- Warm gold radiant spark for Camelot
            spark:SetVertexColor(1.0, 0.85, 0.55, 1.0)
        else
            spark:SetVertexColor(1, 1, 1, 0.9)
        end
    end
end

--- Register a bar (StatusBar + its .backdrop) with the theme engine.
--- The engine will call ApplyStatusBarStyle(bar, barType) on every theme switch.
--- @param bar Frame      the StatusBar that has a .backdrop field
--- @param barType string one of the bar type strings listed above
function sfui.theme.RegisterBar(bar, barType)
    if not bar or not barType then return end
    registered_bars[bar] = barType
    sfui.theme.ApplyStatusBarStyle(bar, barType)
end

-- ─── Window Registration API ──────────────────────────────────────────────────
function sfui.theme.RegisterWindow(frame, callback, options)
    if not frame then return end
    if not frame.sfuiLevelHookInstalled and frame.HookScript then
        frame.sfuiLevelHookInstalled = true
        frame:HookScript("OnShow", function(self)
            sfui.theme.ElevateWindowContents(self)
        end)
    end
    for _, item in ipairs(registered_windows) do
        if item.frame == frame then
            item.callback = callback or item.callback
            item.options = options or item.options
            sfui.theme.ApplyWindowStyle(frame, item.options)
            sfui.theme.ElevateWindowContents(frame)
            if item.callback then
                pcall(item.callback, frame, sfui.theme.GetPalette())
            end
            return
        end
    end
    table_insert(registered_windows, { frame = frame, callback = callback, options = options })
    sfui.theme.ApplyWindowStyle(frame, options)
    sfui.theme.ElevateWindowContents(frame)
    if callback then
        pcall(callback, frame, sfui.theme.GetPalette())
    end
end

function sfui.theme.UnregisterWindow(frame)
    if not frame then return end
    for i = #registered_windows, 1, -1 do
        if registered_windows[i].frame == frame then
            table_remove(registered_windows, i)
            break
        end
    end
end

-- ─── Master Live Theme Refresh ────────────────────────────────────────────────
function sfui.theme.ApplyCurrentTheme()
    local themeID = sfui.theme.GetActiveThemeID()
    local defaultTheme = sfui.theme.IsCamelotSupported() and (registeredThemes.camelot or registeredThemes.bronze) or registeredThemes.modern
    local theme = registeredThemes[themeID] or defaultTheme or {}
    local pal = sfui.theme.GetPalette()

    -- Sync global config appearance tokens
    sfui.config.appearance.highlightColor = pal.highlightColor
    sfui.config.appearance.accentColor    = pal.accentColor
    sfui.config.appearance.backdropColor  = pal.backdropColor
    sfui.config.appearance.borderColor    = pal.borderColor
    sfui.config.header_color              = { pal.headerColor[1], pal.headerColor[2], pal.headerColor[3] }

    -- Theme lifecycle hook if defined
    if theme.OnApply then
        pcall(theme.OnApply, theme)
    end

    -- 1. Re-style all registered windows
    for _, item in ipairs(registered_windows) do
        if item.frame then
            sfui.theme.ApplyWindowStyle(item.frame, item.options)
            sfui.theme.ElevateWindowContents(item.frame)
            if item.callback then
                pcall(item.callback, item.frame, pal)
            end
        end
    end

    -- 2. Re-style all active registered cards
    for card, depth in pairs(registered_cards) do
        if card then
            sfui.theme.ApplyCardStyle(card, depth)
        end
    end

    -- 3. Re-style all active registered headers
    for header, titleText in pairs(registered_headers) do
        if header then
            sfui.theme.ApplyQuestHeaderStyle(header)
            if type(titleText) == "string" and header.title then
                header.title:SetText(titleText)
            end
        end
    end

    -- 4. Re-style all active registered buttons
    for btn, isStyled in pairs(registered_buttons) do
        if btn then
            sfui.theme.ApplyButtonStyle(btn, isStyled)
        end
    end

    -- 4b. Re-style all active registered dropdown buttons
    for ddBtn, _ in pairs(registered_dropdowns) do
        if ddBtn then
            sfui.theme.ApplyDropdownStyle(ddBtn)
        end
    end

    -- 5. Re-style all active registered close buttons
    for btn, _ in pairs(registered_close_buttons) do
        if btn then
            sfui.theme.ApplyCloseButtonStyle(btn)
        end
    end

    -- 6. Re-style all active registered inputs
    for editBox, _ in pairs(registered_inputs) do
        if editBox then
            sfui.theme.ApplyInputStyle(editBox)
        end
    end

    -- 7. Re-style all active registered navigation tabs
    for tabBtn, isSelected in pairs(registered_tabs) do
        if tabBtn then
            sfui.theme.ApplyTabStyle(tabBtn, isSelected)
        end
    end

    -- 8. Refresh Minimap theme
    sfui.minimap.UpdateMinimapTheme()
    if sfui.map and sfui.map.square and sfui.map.square.Apply then
        sfui.map.square:Apply()
    end

    -- 9. Refresh quest trackers
    sfui.tracker.RequestRefresh(0.01)
    sfui.questlog.RequestRefresh()

    -- 10. Refresh loot feed theme
    sfui.lootfeed.UpdateTheme()

    -- 11. Broadcast message to any listening modules
    sfui.events.SendMessage("SFUI_THEME_CHANGED", pal.id, pal, theme)

    -- 12b. Refresh experience & reputation bar textures and theme
    if sfui.experience and sfui.experience.SetBarTexture then
        sfui.experience.SetBarTexture()
    end
    if sfui.experience and sfui.experience.bar and sfui.experience.bar.ApplyTheme then
        sfui.experience.bar.ApplyTheme()
    end
    if sfui.experience and sfui.experience.reputation and sfui.experience.reputation.ApplyTheme then
        sfui.experience.reputation.ApplyTheme()
    end
    if sfui.experience and sfui.experience.challenges and sfui.experience.challenges.ApplyTheme then
        sfui.experience.challenges.ApplyTheme()
    end
    if sfui.experience and sfui.experience.pet and sfui.experience.pet.ApplyTheme then
        sfui.experience.pet.ApplyTheme()
    end

    -- 13. Re-style all registered bars
    for bar, barType in pairs(registered_bars) do
        if bar then
            sfui.theme.ApplyStatusBarStyle(bar, barType)
        end
    end

    -- 14. Re-style all registered scrollbars
    for scrollBar in pairs(registered_scrollbars) do
        if scrollBar then
            sfui.theme.ApplyScrollBarStyle(scrollBar)
        end
    end

    -- 15. Refresh chat theme (honors flat vs themed & opacity settings)
    if sfui.chat and sfui.chat.ApplyTheme then
        sfui.chat.ApplyTheme()
    end
end

-- ─── Database Defaults ────────────────────────────────────────────────────────
local defaultMode = (sfui.theme and sfui.theme.IsCamelotSupported and sfui.theme.IsCamelotSupported()) and "bronze" or "modern"
sfui.db.RegisterDefaults("theme", {
    mode             = defaultMode,
    cornerBrackets   = true,
    texturedBackdrop = true,
    minimapArt       = true,
    buttonStyle      = "auctionhouse",
})

-- Export public API alias
sfui.ApplyTheme = sfui.theme.ApplyCurrentTheme
