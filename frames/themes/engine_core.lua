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

local insetBackdropCache = {}
local function get_inset_backdrop(inset)
    local bd = insetBackdropCache[inset]
    if not bd then
        local white = sfui.widgets.WHITE_TEX
        bd = {
            bgFile   = white,
            tile     = true,
            tileSize = 32,
            insets   = { left = inset, right = inset, top = inset, bottom = inset },
        }
        insetBackdropCache[inset] = bd
    end
    return bd
end

local THEME_ID_ALIASES = {
    bronze     = "camelot",
    oldgods    = "oldgod",
    sanctum    = "fallensanctum",
    torghast   = "fallensanctum",
    necrolords = "necrolord",
    maldraxxus = "necrolord",
}

local function normalize_theme_id(id)
    if type(id) ~= "string" then return id end
    return THEME_ID_ALIASES[id] or id
end

local SLICE_KEYS_BY_THEME = {
    oldgod        = { layer = "sfuiOldGodLayers",        container = "sfuiOldGodContainer",        header = "sfuiOldGodHeader" },
    fallensanctum = { layer = "sfuiFallenSanctumLayers", container = "sfuiFallenSanctumContainer", header = "sfuiFallenSanctumHeader" },
    maw           = { layer = "sfuiMawLayers",           container = "sfuiMawContainer",           header = "sfuiMawHeader" },
    necrolord     = { layer = "sfuiNecrolordLayers",     container = "sfuiNecrolordContainer",     header = "sfuiNecrolordHeader" },
}

function sfui.theme.IsBackdropActive(themeKey, legacyKey)
    if sfui.db and sfui.db.Get then
        local v = sfui.db.Get("theme", themeKey)
        if v ~= nil then return v == true end
    end
    if SfuiDB and SfuiDB.theme and SfuiDB.theme[themeKey] ~= nil then
        return SfuiDB.theme[themeKey] == true
    end
    return SfuiDB and legacyKey and SfuiDB[legacyKey] == true or false
end

function sfui.theme.SetBackdropActive(themeKey, legacyKey, enabled)
    local val = enabled and true or false
    SfuiDB = SfuiDB or {}
    if legacyKey then
        SfuiDB[legacyKey] = val
    end
    SfuiDB.theme = SfuiDB.theme or {}
    SfuiDB.theme[themeKey] = val
    if sfui.db and sfui.db.Set then
        sfui.db.Set("theme", themeKey, val)
    end
end

-- ─── Internal Theme Store ─────────────────────────────────────────────────────
local registeredThemes = {}
local themeOrder = {}

-- ─── Widget Tracking (Weak Metatables for Automatic Garbage Collection) ───────
local registered_windows       = {} -- Array of { frame = frame, callback = cb, options = opt }
local registered_buttons       = setmetatable({}, { __mode = "k" })
local registered_close_buttons = setmetatable({}, { __mode = "k" })
local registered_dropdowns     = setmetatable({}, { __mode = "k" })
local registered_cards         = setmetatable({}, { __mode = "k" })
local registered_headers       = setmetatable({}, { __mode = "k" })
local registered_inputs        = setmetatable({}, { __mode = "k" })
local registered_tabs          = setmetatable({}, { __mode = "k" })
local registered_bars          = setmetatable({}, { __mode = "k" }) -- { [barObj] = barType }
local registered_scrollbars    = setmetatable({}, { __mode = "k" })

-- ─── Public Theme Registration API ────────────────────────────────────────────
--- Register a new theme definition with the engine.
--- @param themeDef table
function sfui.theme.RegisterTheme(themeDef)
    if not themeDef or not themeDef.id then return end
    registeredThemes[themeDef.id] = themeDef

    local exists = false
    for _, id in ipairs(themeOrder) do
        if id == themeDef.id then
            exists = true
            break
        end
    end
    if not exists then
        table_insert(themeOrder, themeDef.id)
    end

    -- Keep legacy sfui.theme.palettes in sync for backwards compatibility
    sfui.theme.palettes = sfui.theme.palettes or {}
    if themeDef.colors then
        sfui.theme.palettes[themeDef.id] = themeDef.colors
    end

    if themeDef.id == "camelot" then
        registeredThemes["bronze"] = themeDef
        if themeDef.colors then
            sfui.theme.palettes["bronze"] = themeDef.colors
        end
    end
end

--- Get a registered theme definition by ID.
--- @param id string
--- @return table|nil
function sfui.theme.GetTheme(id)
    return registeredThemes[normalize_theme_id(id)]
end

--- Get all registered themes and their insertion order.
--- @return table, table
function sfui.theme.GetRegisteredThemes()
    return registeredThemes, themeOrder
end

-- ─── Atlas Validation Helpers ─────────────────────────────────────────────────
function sfui.theme.HasAtlas(atlasName)
    if not atlasName then return false end
    if C_Texture and C_Texture.GetAtlasInfo then
        local ok, info = pcall(C_Texture.GetAtlasInfo, atlasName)
        return ok and (info ~= nil)
    end
    return false
end

function sfui.theme.GetCornerBracketAtlas(corner, themeDef)
    themeDef = themeDef or sfui.theme.GetTheme(sfui.theme.GetActiveThemeID())
    local atlases = themeDef and themeDef.atlases
    if not atlases then return nil end

    local nativeKey = "corner" .. corner .. "Native"
    local fallbackKey = "corner" .. corner .. "Fallback"
    if atlases[nativeKey] and sfui.theme.HasAtlas(atlases[nativeKey]) then
        return atlases[nativeKey]
    end
    if atlases[fallbackKey] and sfui.theme.HasAtlas(atlases[fallbackKey]) then
        return atlases[fallbackKey]
    end
    return nil
end

function sfui.theme.IsCamelotSupported()
    if sfui.isCamelot or (sfui.compat and sfui.compat.is_camelot) then
        return true
    end
    -- Fallback: check if the client actually has the native bronze frame atlas
    return sfui.theme.HasAtlas("heavybronze-frame-basic")
end

--- true when a theme's art exists on this client (themes may define isAvailable()).
--- @param id string
--- @return boolean
function sfui.theme.IsThemeAvailable(id)
    if id == "auto" then return true end
    if id == "camelot" or id == "bronze" then return sfui.theme.IsCamelotSupported() end
    local def = registeredThemes[id]
    if not def then return false end
    if def.isAvailable then
        local ok, res = pcall(def.isAvailable, def)
        return ok and res and true or false
    end
    return true
end

-- ─── Active Theme Resolution & Setting ────────────────────────────────────────
function sfui.theme.GetActiveThemeID()
    local isCamelot = sfui.theme.IsCamelotSupported()
    local defaultTheme = isCamelot and "camelot" or "modern"

    if sfui.theme.forcedMode then
        local forced = sfui.theme.forcedMode
        if (forced == "camelot" or forced == "bronze") and not isCamelot then
            return "modern"
        end
        return (forced == "bronze") and "camelot" or forced
    end

    local mode
    if SfuiDB then
        mode = SfuiDB.themeMode or (SfuiDB.theme and SfuiDB.theme.mode)
    end
    if not mode and sfui.config and sfui.config.theme then
        mode = sfui.config.theme.mode
    end

    -- Default in Camelot is bronze, Retail is modern
    if not mode or mode == "auto" then
        return defaultTheme
    end

    mode = normalize_theme_id(mode)
    if mode == "camelot" then
        return isCamelot and "camelot" or "modern"
    end

    if registeredThemes[mode] and sfui.theme.IsThemeAvailable(mode) then
        return mode
    end

    return defaultTheme
end

local BAR_TEX_TARGETS = {
    { key = "bars",          method = "set_bar_texture" },
    { key = "castbar",       method = "set_bar_texture" },
    { key = "vehicle",       method = "set_bar_texture" },
    { key = "trackedbars",   method = "SetBarTexture" },
    { key = "experience",    method = "SetBarTexture" },
    { key = "recipes",       method = "SetBarTexture" },
    { key = "soulfragments", method = "SetBarTexture", retailOnly = true },
    { key = "swing",         method = "SetBarTexture", classicOnly = true },
    { key = "target",        method = "SetBarTexture", classicOnly = true },
    { key = "threat",        method = "SetBarTexture", classicOnly = true },
    { key = "pet",           method = "SetBarTexture", classicOnly = true },
}
local BAR_TEX_NOTIFY_ALL     = { "bars", "castbar", "trackedbars", "experience" }
local BAR_TEX_NOTIFY_CLASSIC = { "target", "pet" }

--- Apply a bar texture to all SFUI status bars, saving it to database and updating configs/options.
--- @param textureName string e.g. "Blizzard Nameplate", "Flat", or an atlas/path
function sfui.theme.ApplyThemeBarTexture(textureName)
    if not textureName or textureName == "" then return end

    local val = textureName
    local texturePath = sfui.widgets.resolve_statusbar_texture(val)

    SfuiDB = SfuiDB or {}
    SfuiDB.barTexture = val
    sfui.config.barTexture = texturePath

    local isRetail = sfui.isRetail
    for i = 1, #BAR_TEX_TARGETS do
        local entry = BAR_TEX_TARGETS[i]
        if (not entry.retailOnly or isRetail) and (not entry.classicOnly or not isRetail) then
            local mod = sfui[entry.key]
            local fn = mod and mod[entry.method]
            if fn then fn(texturePath) end
        end
    end

    sfui.tracker.blocks.SetBarTexture(texturePath)
    if sfui.tracker and sfui.tracker.helpers and sfui.tracker.helpers.timerbars then
        sfui.tracker.helpers.timerbars.SetBarTexture(texturePath)
    end
    sfui.tracker.RequestRefresh()

    for i = 1, #BAR_TEX_NOTIFY_ALL do
        sfui.options.notify_setting_changed(BAR_TEX_NOTIFY_ALL[i], "barTexture", val)
    end
    if not isRetail then
        for i = 1, #BAR_TEX_NOTIFY_CLASSIC do
            sfui.options.notify_setting_changed(BAR_TEX_NOTIFY_CLASSIC[i], "barTexture", val)
        end
    end

    if sfui.options.mainTab and sfui.options.mainTab.texture_dropdown then
        sfui.options.mainTab.texture_dropdown.SetSelectedTexture(val)
    end
end
sfui.ApplyThemeBarTexture = sfui.theme.ApplyThemeBarTexture

function sfui.theme.SetTheme(mode)
    mode = mode and mode:lower()
    if (mode == "camelot" or mode == "bronze") and not sfui.theme.IsCamelotSupported() then
        return false, "the bronze theme is exclusive to camelot/forever (bronze assets are not in retail)."
    end

    local targetTheme = normalize_theme_id(mode)
    if targetTheme ~= "camelot" then
        mode = targetTheme
    end
    if mode ~= "auto" and not registeredThemes[targetTheme] then
        return false, "Unknown theme mode: " .. tostring(mode)
    end
    if not sfui.theme.IsThemeAvailable(targetTheme) then
        return false, "the art for this theme is not available on this client."
    end

    SfuiDB = SfuiDB or {}
    SfuiDB.themeMode = mode
    SfuiDB.theme = SfuiDB.theme or {}
    SfuiDB.theme.mode = mode
    sfui.db.Set("theme", "mode", mode)

    local activeID = sfui.theme.GetActiveThemeID()
    local themeDef = registeredThemes[activeID]
    local themeBarTex = themeDef and (themeDef.barTexture or (themeDef.bars and themeDef.bars.texture))
    if themeBarTex then
        SfuiDB._barTextureCustomized = nil
        sfui.theme.ApplyThemeBarTexture(themeBarTex)
    end

    -- Default to round minimap for Bronze Camelot theme if not explicitly customized
    local isBronzeCamelot = (sfui.isCamelot or (sfui.compat and sfui.compat.is_camelot)) and (activeID == "camelot" or activeID == "bronze")
    if isBronzeCamelot and not SfuiDB._minimapSquareCustomized then
        SfuiDB.minimap_square = false
        if sfui.map and sfui.map.square and sfui.map.square.Apply then
            sfui.map.square:Apply()
        end
    elseif not isBronzeCamelot and not SfuiDB._minimapSquareCustomized and activeID == "modern" then
        SfuiDB.minimap_square = true
        if sfui.map and sfui.map.square and sfui.map.square.Apply then
            sfui.map.square:Apply()
        end
    end

    if isBronzeCamelot and not SfuiDB._minimapSquareBronzeCustomized then
        SfuiDB.minimap_square_bronze = true
    elseif not isBronzeCamelot and not SfuiDB._minimapSquareBronzeCustomized and activeID == "modern" then
        SfuiDB.minimap_square_bronze = false
    end

    sfui.theme.ApplyCurrentTheme()
    return true, mode
end

function sfui.theme.IsCamelotActive()
    local activeID = sfui.theme.GetActiveThemeID()
    return sfui.theme.IsCamelotSupported() and (activeID == "camelot" or activeID == "bronze")
end

function sfui.theme.IsFlatButtonActive()
    if not sfui.theme.IsCamelotActive() then return true end
    if SfuiDB then
        if SfuiDB.themeFlatButtons ~= nil then
            return (SfuiDB.themeFlatButtons == true)
        end
        if SfuiDB.themeButtonStyle ~= nil then
            return (SfuiDB.themeButtonStyle == "flat")
        end
    end
    if sfui.config and sfui.config.theme and sfui.config.theme.buttonStyle ~= nil then
        return (sfui.config.theme.buttonStyle == "flat")
    end
    return false
end

function sfui.theme.IsAuctionHouseButtonActive()
    return sfui.theme.IsCamelotActive() and not sfui.theme.IsFlatButtonActive()
end

function sfui.theme.SetFlatButtons(isFlat)
    if not SfuiDB then SfuiDB = {} end
    SfuiDB.themeFlatButtons = (isFlat == true)
    local style = isFlat and "flat" or "auctionhouse"
    SfuiDB.themeButtonStyle = style
    SfuiDB.theme = SfuiDB.theme or {}
    SfuiDB.theme.buttonStyle = style
    sfui.db.Set("theme", "buttonStyle", style)
    if sfui.config and sfui.config.theme then
        sfui.config.theme.buttonStyle = style
    end
    SfuiDB.themeAuctionHouseButtons = not isFlat
    SfuiDB.themeBronzeButtons = nil
end

local function SetupAuctionHouseTextures(btn, isSelected)
    -- 1. Normal Background Texture (Auction House beveled pill texture)
    if not btn._sfuiAHBg then
        btn._sfuiAHBg = btn:CreateTexture(nil, "BACKGROUND", nil, 1)
    end

    if sfui.theme.HasAtlas("auctionhouse-nav-button") then
        btn._sfuiAHBg:SetAtlas("auctionhouse-nav-button", false)
        btn._sfuiAHBg:ClearAllPoints()
        btn._sfuiAHBg:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 0)
        btn._sfuiAHBg:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 2, 0)
        local btnH = btn:GetHeight()
        if not btnH or btnH <= 0 then btnH = 20 end
        btn._sfuiAHBg:SetHeight(btnH * (32 / 21))
    else
        btn._sfuiAHBg:SetTexture("Interface\\AuctionFrame\\UI-AuctionFrame-FilterBg")
        btn._sfuiAHBg:SetTexCoord(0, 0.53125, 0, 0.625)
        btn._sfuiAHBg:ClearAllPoints()
        btn._sfuiAHBg:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 0)
        btn._sfuiAHBg:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, 0)
    end
    btn._sfuiAHBg:Show()
    local isEnabled = (not btn.IsEnabled) or btn:IsEnabled()
    if not isEnabled then
        btn._sfuiAHBg:SetVertexColor(0.45, 0.45, 0.45, 0.70)
        btn._sfuiAHBg:SetDesaturated(true)
    else
        btn._sfuiAHBg:SetVertexColor(1.0, 1.0, 1.0, 1.0)
        btn._sfuiAHBg:SetDesaturated(false)
    end

    if not btn._sfuiAHSizeHook then
        btn._sfuiAHSizeHook = true
        btn:HookScript("OnSizeChanged", function(self, _, newH)
            if self._sfuiBypassTheme then return end
            if self._sfuiAHBg and newH and newH > 0 and sfui.theme.HasAtlas("auctionhouse-nav-button") then
                self._sfuiAHBg:SetHeight(newH * (32 / 21))
            end
        end)
    end

    -- 2. Mouseover Highlight Texture (Blueish glow: auctionhouse-nav-button-highlight or UI-Character-Tab-Highlight)
    if not btn._sfuiAHHighlight then
        btn._sfuiAHHighlight = btn:CreateTexture(nil, "BORDER", nil, 1)
        btn._sfuiAHHighlight:SetBlendMode("ADD")
        if sfui.theme.HasAtlas("auctionhouse-nav-button-highlight") then
            btn._sfuiAHHighlight:SetAtlas("auctionhouse-nav-button-highlight", false)
        else
            btn._sfuiAHHighlight:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
        end
    end
    btn._sfuiAHHighlight:ClearAllPoints()
    btn._sfuiAHHighlight:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 1)
    btn._sfuiAHHighlight:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -1)
    if not btn._sfuiPassThroughMouse and btn.IsMouseOver and btn:IsMouseOver() and isEnabled then
        btn._sfuiAHHighlight:Show()
    else
        btn._sfuiAHHighlight:Hide()
    end

    -- 3. Selected Texture (Gold glowing outline: auctionhouse-nav-button-select with ADD blend mode)
    if not btn._sfuiAHSelected then
        btn._sfuiAHSelected = btn:CreateTexture(nil, "BORDER", nil, 2)
        btn._sfuiAHSelected:SetBlendMode("ADD")
        if sfui.theme.HasAtlas("auctionhouse-nav-button-select") then
            btn._sfuiAHSelected:SetAtlas("auctionhouse-nav-button-select", false)
        else
            btn._sfuiAHSelected:SetTexture("Interface\\AuctionFrame\\UI-AuctionFrame-FilterBg")
            btn._sfuiAHSelected:SetTexCoord(0, 0.53125, 0, 0.625)
            btn._sfuiAHSelected:SetVertexColor(1.0, 0.85, 0.25, 0.85)
        end
    end
    btn._sfuiAHSelected:ClearAllPoints()
    btn._sfuiAHSelected:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 1)
    btn._sfuiAHSelected:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -1)

    local sel = (isSelected == true) or (btn.isSelected == true) or (btn.isSelectedTab == true)
    btn._sfuiAHSelected:SetShown(sel)

    local fs = (btn.GetFontString and btn:GetFontString()) or btn.text or btn.fs
    if fs then
        fs:SetDrawLayer("OVERLAY", 1)
    end

    if btn._sfuiCamelotBg then btn._sfuiCamelotBg:Hide() end
    if btn.SetBackdropColor then btn:SetBackdropColor(0, 0, 0, 0) end
    if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(0, 0, 0, 0) end
end

local SELECTED_BTN_BG = {
    camelot       = { 0.18, 0.14, 0.10, 0.98 },
    oldgod        = { 0.22, 0.12, 0.35, 0.98 },
    fallensanctum = { 0.28, 0.08, 0.09, 0.98 },
    maw           = { 0.08, 0.14, 0.18, 0.98 },
    necrolord     = { 0.08, 0.18, 0.10, 0.98 },
}

function sfui.theme.SetButtonSelected(btn, isSelected)
    if not btn then return end
    btn.isSelected = (isSelected == true)
    local useAH = sfui.theme.IsAuctionHouseButtonActive()
    if useAH then
        if not btn._sfuiAHBg then
            SetupAuctionHouseTextures(btn, isSelected)
        elseif btn._sfuiAHSelected then
            btn._sfuiAHSelected:SetShown(isSelected == true)
            if not isSelected then
                btn._sfuiAHSelected:SetVertexColor(1.0, 1.0, 1.0, 1.0)
            end
        end
        if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(0, 0, 0, 0) end
        if btn.SetBackdropColor then btn:SetBackdropColor(0, 0, 0, 0) end
    end
    local fs = (btn.GetFontString and btn:GetFontString()) or btn.text or btn.fs
    if fs then
        if isSelected then
            fs:SetTextColor(1.0, 1.0, 1.0, 1.0)
        else
            local pal = sfui.theme.GetPalette()
            local col = pal.accentColor or pal.tabNormal or { 0.95, 0.85, 0.55, 1.0 }
            fs:SetTextColor(col[1], col[2], col[3], 1.0)
        end
    end
    if not useAH then
        local pal = sfui.theme.GetPalette()
        local activeID = sfui.theme.GetActiveThemeID()
        if isSelected then
            local hl = pal.accentColor or pal.highlightColor or { 0.82, 0.65, 0.32, 1.0 }
            if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(hl[1], hl[2], hl[3], 1.0) end
            if btn.SetBackdropColor then
                local bg = SELECTED_BTN_BG[activeID] or { 0.15, 0.15, 0.15, 1.0 }
                btn:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
            end
        else
            if activeID == "camelot" then
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(0.28, 0.22, 0.14, 0.85) end
                if btn.SetBackdropColor then btn:SetBackdropColor(0.12, 0.10, 0.08, 0.95) end
            elseif SLICE_KEYS_BY_THEME[activeID] then
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(pal.borderColor[1], pal.borderColor[2], pal.borderColor[3], 0.90) end
                if btn.SetBackdropColor then btn:SetBackdropColor(pal.containerColor[1], pal.containerColor[2], pal.containerColor[3], 0.95) end
            else
                if btn.SetBackdropBorderColor then btn:SetBackdropBorderColor(0, 0, 0, 1) end
                if btn.SetBackdropColor then btn:SetBackdropColor(0, 0, 0, 1) end
            end
        end
    end
end

-- effective palette = active theme colours + user overrides from the theme tab
-- (SfuiDB.customAccentColor / customHighlightColor). the merged table is cached and
-- only rebuilt when the theme or an override table changes (zero alloc steady state).
local effectivePalette = {}
local effBase, effAccent, effHighlight = nil, nil, nil

function sfui.theme.GetPalette()
    local themeID = sfui.theme.GetActiveThemeID()
    local fallbackDef = sfui.theme.IsCamelotSupported() and (registeredThemes.camelot or registeredThemes.bronze) or registeredThemes.modern
    local theme = registeredThemes[themeID] or fallbackDef
    local base = (theme and theme.colors) or sfui.config.appearance

    local customAccent    = SfuiDB and (SfuiDB.customAccentColor or (SfuiDB.theme and SfuiDB.theme.accentColor))
    local customHighlight = SfuiDB and (SfuiDB.customHighlightColor or (SfuiDB.theme and SfuiDB.theme.highlightColor))
    if not customAccent and not customHighlight then
        return base
    end

    if effBase ~= base or effAccent ~= customAccent or effHighlight ~= customHighlight then
        for k in pairs(effectivePalette) do effectivePalette[k] = nil end
        for k, v in pairs(base) do effectivePalette[k] = v end
        if customAccent then
            effectivePalette.accentColor = customAccent
            -- selected tab text follows the accent unless the theme has no tab colours at all
            if base.tabSelected then effectivePalette.tabSelected = customAccent end
        end
        if customHighlight then
            effectivePalette.highlightColor = customHighlight
        end
        effBase, effAccent, effHighlight = base, customAccent, customHighlight
    end
    return effectivePalette
end

-- ─── Component Style Providers ────────────────────────────────────────────────

-- 0. Window Layer Elevation & Header Helpers
--- Create and register a standardized window title header bar (centered banner).
--- @param parent Frame The window frame hosting the header
--- @param titleText string? Title label displayed in the banner
--- @param customWidth number? Optional custom width for the banner
--- @return Frame headerBar The configured header frame
function sfui.theme.CreateWindowHeader(parent, titleText, customWidth)
    if not parent then return end
    local base = parent:GetFrameLevel() or 1
    local headerBar = parent.headerBar or CreateFrame("Frame", nil, parent)
    parent.headerBar = headerBar

    headerBar.isWindowHeader = true
    local pWidth = parent:GetWidth() or 0
    local targetW = customWidth or (pWidth > 0 and pWidth < 300 and math_max(120, pWidth - 55)) or 280
    headerBar.customWidth = targetW
    headerBar:SetSize(targetW, 26)
    headerBar:ClearAllPoints()
    headerBar:SetPoint("TOP", parent, "TOP", 0, -8)
    headerBar:SetFrameLevel(base + 15)
    headerBar:EnableMouse(false)

    sfui.theme.ApplyHeaderStyle(headerBar, titleText)
    parent.title = headerBar.title
    return headerBar
end

--- Elevate child headers, close buttons, and tab panels above the theme borderFrame layer.
--- In WoW, any child frame (borderFrame at base + 1) renders after all regions on the parent frame (base).
--- Elevating headers to base + 15 and close buttons to base + 20 prevents them from being occluded.
--- @param frame Frame
function sfui.theme.ElevateWindowContents(frame)
    if not frame then return end
    local base = frame:GetFrameLevel() or 1
    if frame.sfuiThemeLayers and frame.sfuiThemeLayers.borderFrame then
        frame.sfuiThemeLayers.borderFrame:SetFrameLevel(base + 1)
    end
    if frame.sfuiActiveNineSlice then
        frame.sfuiActiveNineSlice:SetFrameLevel(base + 1)
    end
    for _, keys in pairs(SLICE_KEYS_BY_THEME) do
        local l = frame[keys.layer]
        if l and l.borderFrame then l.borderFrame:SetFrameLevel(base + 1) end
    end
    local h = frame.headerFrame or frame.headerBar or frame.header
    if h and h.SetFrameLevel then
        h:SetFrameLevel(base + 15)
    end
    if frame.overlayFrame and frame.overlayFrame.SetFrameLevel then
        frame.overlayFrame:SetFrameLevel(base + 4)
    end
    if frame.quickDock and frame.quickDock.SetFrameLevel then
        frame.quickDock:SetFrameLevel(base + 4)
    end
    if frame.collapsedRoleBar and frame.collapsedRoleBar.SetFrameLevel then
        frame.collapsedRoleBar:SetFrameLevel(base + 15)
    end
    local cb = frame.closeBtn or frame.close_button or frame.close or frame.closeButton
    if cb and cb.SetFrameLevel then
        cb:SetFrameLevel(base + 20)
    end
    local topButtons = {
        frame.collapseBtn, frame.mapOptBtn, frame.navWpBtn, frame.showMapBtn, frame.settingsBtn,
    }
    for _, btn in ipairs(topButtons) do
        if btn and btn.SetFrameLevel then
            btn:SetFrameLevel(base + 20)
        end
    end
    if frame.tabs then
        for _, tab_data in ipairs(frame.tabs) do
            if tab_data.panel and tab_data.panel.SetFrameLevel then
                tab_data.panel:SetFrameLevel(base + 5)
            end
            if tab_data.button and tab_data.button.SetFrameLevel then
                tab_data.button:SetFrameLevel(base + 10)
            end
        end
    end
    if frame.tabBtns then
        for _, btn in ipairs(frame.tabBtns) do
            if btn and btn.SetFrameLevel then
                btn:SetFrameLevel(base + 10)
            end
        end
    end
    if frame.specBtns then
        for _, btn in ipairs(frame.specBtns) do
            if btn and btn.SetFrameLevel then
                btn:SetFrameLevel(base + 10)
            end
        end
    end
    if frame.statBtns then
        for _, btn in ipairs(frame.statBtns) do
            if btn and btn.SetFrameLevel then
                btn:SetFrameLevel(base + 10)
            end
        end
    end
    local extraWidgets = {
        frame.slotDropdown, frame.defBtn, frame.searchBox, frame.enableCB, frame.card,
    }
    for _, w in ipairs(extraWidgets) do
        if w and w.SetFrameLevel then
            w:SetFrameLevel(base + 10)
        end
    end

    local content = frame.content or frame.contentPanel or frame.container
    if not content and frame.scrollFrame then
        local p = frame.scrollFrame:GetParent()
        if p and p ~= frame and p ~= _G.UIParent then
            content = p
        end
    end
    local cLevel = base + 2
    if content and content.SetFrameLevel then
        content:SetFrameLevel(cLevel)
        for _, keys in pairs(SLICE_KEYS_BY_THEME) do
            local c = content[keys.container]
            if c and c.frame then c.frame:SetFrameLevel(cLevel + 1) end
        end
    end

    local scrollBase = content and (cLevel + 2) or (base + 3)
    if frame.scrollFrame and frame.scrollFrame.SetFrameLevel then
        frame.scrollFrame:SetFrameLevel(scrollBase)
    end
    if frame.scrollChild and frame.scrollChild.SetFrameLevel then
        frame.scrollChild:SetFrameLevel(scrollBase + 1)
    end
    local sb = frame.scrollFrame and (frame.scrollFrame.ScrollBar or frame.scrollFrame.scrollbar)
    if sb and sb.SetFrameLevel then
        sb:SetFrameLevel(scrollBase + 2)
    end
    if frame.refreshable then
        for _, btn in ipairs(frame.refreshable) do
            if btn and btn.SetFrameLevel then
                btn:SetFrameLevel(base + 5)
            end
        end
    end
    if frame.legacyHeaders then
        for _, btn in ipairs(frame.legacyHeaders) do
            if btn and btn.SetFrameLevel then
                btn:SetFrameLevel(base + 5)
            end
        end
    end
end

--- Create, style, and register a complete standard window with theme, header, and close button.
--- @param name string|nil Global frame name (optional, registers in UISpecialFrames if provided)
--- @param width number Width in pixels
--- @param height number Height in pixels
--- @param titleText string|nil Title text displayed in header
--- @param opts table|nil Options { movable = boolean, escClose = boolean, closeSize = number, onClose = function, headerWidth = number }
--- @return table window Window frame with .headerBar, .closeBtn, .title, and standard methods
function sfui.theme.create_window(name, width, height, titleText, opts)
    opts = opts or {}
    local f = CreateFrame("Frame", name, _G.UIParent, "BackdropTemplate")
    f:SetSize(width or 400, height or 300)
    f:SetPoint("CENTER")
    f:SetClampedToScreen(true)

    if opts.movable ~= false then
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
    end

    sfui.theme.ApplyWindowStyle(f)
    sfui.theme.RegisterWindow(f)

    if titleText and titleText ~= "" then
        local headerBar = sfui.theme.CreateWindowHeader(f, titleText, opts.headerWidth)
        f.headerBar = headerBar
    end

    local closeSize = opts.closeSize or 24
    local closeBtn = sfui.common.create_close_button(f, opts.onClose or function() f:Hide() end, closeSize)
    f.closeBtn = closeBtn
    f.close = closeBtn

    if opts.escClose ~= false and sfui.common and sfui.common.register_special_frame then
        sfui.common.register_special_frame(f)
    end

    sfui.theme.ElevateWindowContents(f)
    return f
end

sfui.theme.CreateWindow = sfui.theme.create_window
sfui.common.create_window = sfui.theme.create_window

-- 1. Window Styling (Frames / Dialogs / Windows)

sfui.theme._internal = sfui.theme._internal or {}
local I = sfui.theme._internal
I.SLICE_KEYS_BY_THEME       = SLICE_KEYS_BY_THEME
I.get_inset_backdrop        = get_inset_backdrop
I.SetupAuctionHouseTextures = SetupAuctionHouseTextures
I.registeredThemes          = registeredThemes
I.registered_windows        = registered_windows
I.registered_headers        = registered_headers
I.registered_buttons        = registered_buttons
I.registered_close_buttons  = registered_close_buttons
I.registered_inputs         = registered_inputs
I.registered_dropdowns      = registered_dropdowns
I.registered_cards          = registered_cards
I.registered_tabs           = registered_tabs
I.registered_bars           = registered_bars
I.registered_scrollbars     = registered_scrollbars
