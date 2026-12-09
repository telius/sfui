local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui_options/helpers.lua
--  Standardized typography, colors, sizing tokens, control builders, and
--  shared setting-refresh dispatcher for all options tabs.
-- ══════════════════════════════════════════════════════════════════════════════

local g = sfui.config
local common = sfui.common

local _G = _G
local type = _G.type

local ui = {}
sfui.options.ui = ui
sfui.options.helpers = ui

-- ─── client capability helpers ───────────────────────────────────────────────
function ui.is_camelot_client()
    if sfui.compat and sfui.compat.is_camelot_client then
        return sfui.compat.is_camelot_client()
    end
    return sfui.isCamelot == true
        or (sfui.compat ~= nil and sfui.compat.is_camelot == true)
        or (_G.ToggleLegacyChallenges ~= nil)
        or (_G.LegacySystemFrame_LoadUI ~= nil)
        or (_G.LegacySystem ~= nil)
        or (_G.Constants ~= nil and _G.Constants.LegacyConsts ~= nil)
end

-- ─── Layout & Sizing Tokens ──────────────────────────────────────────────────
ui.PAD_X          = 15
ui.PAD_Y          = -15
ui.COL2_X         = 265
ui.GAP_TITLE_DESC = -4
ui.GAP_SECTION    = -18
ui.GAP_HEADER     = -10
ui.GAP_ROW        = -8
ui.GAP_CTRL       = -12
ui.GAP_INLINE     = 8

ui.FONTS = {
    title   = (g and g.font_large) or "SfuiFontNormalLarge",
    section = (g and g.font) or "SfuiFontNormal",
    label   = (g and g.font) or "SfuiFontNormal",
    body    = (g and g.font_small) or "SfuiFontNormalSmall",
    muted   = (g and g.font_disable_small) or "SfuiFontDisableSmall",
}

ui.COLORS = {
    title   = { 1.00, 1.00, 1.00, 1.00 },
    section = { 0.00, 1.00, 1.00, 1.00 },
    label   = { 1.00, 1.00, 1.00, 1.00 },
    desc    = { 0.70, 0.70, 0.72, 1.00 },
    muted   = { 0.55, 0.55, 0.60, 1.00 },
    hint    = { 0.55, 0.80, 0.90, 1.00 },
    warn    = { 1.00, 0.82, 0.20, 1.00 },
    danger  = { 1.00, 0.35, 0.35, 1.00 },
    ok      = { 0.30, 0.95, 0.45, 1.00 },
}

ui.BUTTON_SIZES = {
    icon   = { 20, 20 },
    pill   = { 46, 20 },
    xs     = { 60, 20 },
    sm     = { 100, 22 },
    md     = { 130, 22 },
    lg     = { 170, 22 },
    full   = { 250, 22 },
    subtab = { 140, 22 },
}

ui.SLIDER_SIZES = {
    sm = 200,
    md = 240,
    lg = 280,
}

ui.DROPDOWN_SIZES = {
    sm = 150,
    md = 190,
    lg = 230,
}

-- ─── Color & FontString Builders ─────────────────────────────────────────────
function ui.apply_color(fs, colorKey)
    if not fs or not fs.SetTextColor then return fs end
    local col = type(colorKey) == "table" and colorKey or ui.COLORS[colorKey] or ui.COLORS.label
    fs:SetTextColor(col[1], col[2], col[3], col[4] or 1)
    return fs
end

local function make_text(parent, fontKey, colorKey, text, anchorTo, offsetY, wrapRightPad)
    local fs = parent:CreateFontString(nil, "OVERLAY", ui.FONTS[fontKey] or ui.FONTS.label)
    ui.apply_color(fs, colorKey)
    if anchorTo then
        fs:SetPoint("TOPLEFT", anchorTo, "BOTTOMLEFT", 0, offsetY or ui.GAP_HEADER)
    else
        fs:SetPoint("TOPLEFT", parent, "TOPLEFT", ui.PAD_X, offsetY or ui.PAD_Y)
    end
    if wrapRightPad then
        local pad = type(wrapRightPad) == "number" and wrapRightPad or ui.PAD_X
        fs:SetPoint("RIGHT", parent, "RIGHT", -pad, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
    else
        fs:SetJustifyH("LEFT")
    end
    if text ~= nil then
        fs:SetText(text)
    end
    return fs
end

function ui.title(parent, text, anchorTo, offsetY)
    return make_text(parent, "title", "title", text, anchorTo, offsetY or (anchorTo and ui.GAP_SECTION or ui.PAD_Y))
end

function ui.section(parent, text, anchorTo, offsetY)
    return make_text(parent, "section", "section", text, anchorTo, offsetY or (anchorTo and ui.GAP_SECTION or ui.PAD_Y))
end

function ui.label(parent, text, anchorTo, offsetY)
    return make_text(parent, "label", "label", text, anchorTo, offsetY or (anchorTo and ui.GAP_CTRL or ui.PAD_Y))
end

function ui.desc(parent, text, anchorTo, offsetY, wrapRightPad)
    return make_text(parent, "body", "desc", text, anchorTo, offsetY or ui.GAP_TITLE_DESC, wrapRightPad)
end

function ui.muted(parent, text, anchorTo, offsetY, wrapRightPad)
    return make_text(parent, "body", "muted", text, anchorTo, offsetY or ui.GAP_TITLE_DESC, wrapRightPad)
end

function ui.hint(parent, text, anchorTo, offsetY, wrapRightPad)
    return make_text(parent, "body", "hint", text, anchorTo, offsetY or ui.GAP_ROW, wrapRightPad)
end

function ui.divider(parent, anchorTo, offsetY)
    return sfui.widgets.create_section_divider(parent, anchorTo, offsetY or -12, -ui.PAD_X)
end

-- ─── Standardized Controls ───────────────────────────────────────────────────
function ui.button(parent, text, sizeKey, onClick, tooltip)
    local sz = (type(sizeKey) == "table" and sizeKey) or ui.BUTTON_SIZES[sizeKey or "md"] or ui.BUTTON_SIZES.md
    local btn = common.create_flat_button(parent, text, sz[1], sz[2], onClick)
    if tooltip then
        btn.tooltip = tooltip
    end
    return btn
end

function ui.subtab(parent, text, onClick)
    local btn = ui.button(parent, text, "subtab", onClick)
    local ul = btn:CreateTexture(nil, "OVERLAY")
    ul:SetHeight(2)
    ul:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 0, 0)
    ul:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 0, 0)
    ul:SetColorTexture(ui.COLORS.section[1], ui.COLORS.section[2], ui.COLORS.section[3], 1)
    ul:Hide()
    btn.underline = ul

    function btn:SetActive(active)
        local fs = self.GetFontString and self:GetFontString()
        if fs and fs.SetTextColor then
            if active then
                ui.apply_color(fs, "section")
            else
                ui.apply_color(fs, "desc")
            end
        end
        if self.underline then
            self.underline:SetShown(active and true or false)
        end
        self._sfuiSubtabActive = active and true or false
    end

    if btn.HookScript then
        btn:HookScript("OnLeave", function(self)
            self:SetActive(self._sfuiSubtabActive)
        end)
    end
    return btn
end

function ui.checkbox(parent, label, keyOrGetter, setter, tooltip)
    return common.create_checkbox(parent, label, keyOrGetter, setter, tooltip)
end

function ui.db_checkbox(parent, moduleName, key, label, defaultVal, tooltip, onAfterChange)
    return common.create_checkbox(parent, label, function()
        if sfui.db and sfui.db.Get then
            return sfui.db.Get(moduleName, key, defaultVal) == true
        end
        return defaultVal == true
    end, function(checked)
        local val = checked and true or false
        if sfui.db and sfui.db.Set then
            sfui.db.Set(moduleName, key, val)
        end
        if onAfterChange then
            onAfterChange(val)
        end
    end, tooltip)
end

function ui.slider(parent, label, keyOrGetter, minVal, maxVal, step, onChange, tooltip, sizeKey)
    local w = (type(sizeKey) == "number" and sizeKey) or ui.SLIDER_SIZES[sizeKey or "md"] or ui.SLIDER_SIZES.md
    return common.create_slider_input(parent, label, keyOrGetter, minVal, maxVal, step, onChange, tooltip, w)
end

function ui.dropdown(parent, optionsOrFn, onSelect, initialVal, sizeKey, menuWidth)
    local w = (type(sizeKey) == "number" and sizeKey) or ui.DROPDOWN_SIZES[sizeKey or "md"] or ui.DROPDOWN_SIZES.md
    return common.create_dropdown(parent, w, optionsOrFn, onSelect, initialVal, nil, menuWidth or w)
end

function ui.labeled_dropdown(parent, labelText, optionsOrFn, onSelect, initialVal, sizeKey, anchorTo, offsetY)
    local lbl = ui.label(parent, labelText, anchorTo, offsetY)
    local dd = ui.dropdown(parent, optionsOrFn, onSelect, initialVal, sizeKey)
    dd:SetPoint("LEFT", lbl, "RIGHT", ui.GAP_INLINE, 0)
    return dd, lbl
end

function ui.button_row(parent, specs, anchorTo, offsetY, gap)
    local buttons = {}
    local spacing = gap or ui.GAP_INLINE
    local prev
    for i = 1, #specs do
        local sp = specs[i]
        local btn = ui.button(parent, sp.label or sp[1], sp.size or sp[2], sp.onClick or sp[3], sp.tooltip or sp[4])
        if i == 1 then
            if anchorTo then
                btn:SetPoint("TOPLEFT", anchorTo, "BOTTOMLEFT", 0, offsetY or ui.GAP_HEADER)
            else
                btn:SetPoint("TOPLEFT", parent, "TOPLEFT", ui.PAD_X, offsetY or ui.PAD_Y)
            end
        else
            btn:SetPoint("LEFT", prev, "RIGHT", spacing, 0)
        end
        buttons[i] = btn
        prev = btn
    end
    return buttons
end

-- ─── Shared Tab Setting-Refresh Dispatcher ───────────────────────────────────
local refreshGroups = {}
local refreshEventsWired = false

local function on_setting_event(_, moduleName)
    for i = 1, #refreshGroups do
        local grp = refreshGroups[i]
        if grp.panel and grp.panel:IsShown() then
            if not grp.modules or (moduleName and grp.modules[moduleName]) then
                grp:refresh()
            end
        end
    end
end

local function ensure_refresh_events()
    if refreshEventsWired then return end
    refreshEventsWired = true
    if sfui.events and sfui.events.RegisterMessage then
        sfui.events.RegisterMessage("SFUI_SETTING_CHANGED", on_setting_event)
        sfui.events.RegisterMessage("SFUI_MODULE_STATE_CHANGED", on_setting_event)
        sfui.events.RegisterMessage("SFUI_THEME_CHANGED", function()
            on_setting_event(nil, "theme")
        end)
    end
end

function ui.create_refresh_group(panel, moduleNames)
    ensure_refresh_events()

    local modSet = nil
    if type(moduleNames) == "string" then
        modSet = { [moduleNames] = true }
    elseif type(moduleNames) == "table" then
        modSet = {}
        for i = 1, #moduleNames do
            modSet[moduleNames[i]] = true
        end
        for k, v in _G.pairs(moduleNames) do
            if type(k) == "string" and v then
                modSet[k] = true
            end
        end
    end

    local grp = {
        panel    = panel,
        modules  = modSet,
        controls = {},
        fns      = {},
    }

    function grp:add(ctrl)
        if ctrl then
            self.controls[#self.controls + 1] = ctrl
        end
        return ctrl
    end

    function grp:add_fn(fn)
        if type(fn) == "function" then
            self.fns[#self.fns + 1] = fn
        end
        return fn
    end

    function grp:refresh()
        for i = 1, #self.controls do
            local ctrl = self.controls[i]
            if ctrl.update then
                ctrl:update()
            elseif ctrl.Update then
                ctrl:Update()
            elseif ctrl.Refresh then
                ctrl:Refresh()
            end
        end
        for i = 1, #self.fns do
            self.fns[i]()
        end
    end

    refreshGroups[#refreshGroups + 1] = grp
    return grp
end
