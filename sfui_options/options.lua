local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local c = sfui.config.options_panel
local g = sfui.config
local common = sfui.common

local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local C_Timer = _G.C_Timer
local select = _G.select
local pcall = _G.pcall
local type = _G.type
local ipairs = _G.ipairs
local table_insert = table.insert
local table_sort = table.sort
local math_min = math.min
local math_max = math.max

local frame = nil
local registered_tabs = {}

local default_tab_icons = {
    ["main"]         = "Interface\\Icons\\Spell_Shadow_Shadowform",
    ["actionbars"]   = "Interface\\Icons\\Spell_Shadow_ShadowBolt",
    ["automation"]   = "Interface\\Icons\\Spell_Shadow_SoulLeech_3",
    ["bars"]         = "Interface\\Icons\\Spell_Shadow_ManaBurn",
    ["buffs"]        = "Interface\\Icons\\Spell_Shadow_AbyssalProtection",
    ["castbars"]     = "Interface\\Icons\\Spell_Shadow_Haunting",
    ["chat"]         = "Interface\\Icons\\Spell_Shadow_MindSteal",
    ["classutility"] = "Interface\\Icons\\Spell_Shadow_GhostKey",
    ["combattext"]   = "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
    ["currency"]     = "Interface\\Icons\\Spell_Shadow_SoulGem",
    ["debug"]        = "Interface\\Icons\\Spell_Shadow_EvilEye",
    ["experience"]   = "Interface\\Icons\\Spell_DeathKnight_EmpowerRuneblade",
    ["fishing"]      = "Interface\\Icons\\Spell_Shadow_ChillTouch",
    ["gear"]         = "Interface\\Icons\\Spell_Shadow_Twilight",
    ["hide"]         = "Interface\\Icons\\Spell_Shadow_Shadesofdarkness",
    ["lootfeed"]     = "Interface\\Icons\\Spell_Shadow_GatherShadows",
    ["merchant"]     = "Interface\\Icons\\Spell_Shadow_GrimWard",
    ["minimap"]      = "Interface\\Icons\\Spell_Shadow_PsychicScream",
    ["objectives"]   = "Interface\\Icons\\Spell_Shadow_DarkRitual",
    ["pets"]         = "Interface\\Icons\\Spell_Shadow_SummonVoidWalker",
    ["portals"]      = "Interface\\Icons\\Spell_Shadow_Teleport",
    ["rares"]        = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    ["recipes"]      = "Interface\\Icons\\INV_Scroll_03",
    ["research"]     = "Interface\\Icons\\Spell_Shadow_TomeOfSacrifice",
    ["ring"]         = "Interface\\Icons\\Spell_Shadow_DeathPact",
    ["sync"]         = "Interface\\Icons\\Spell_Shadow_MindTwisting",
    ["theme"]        = "Interface\\Icons\\Spell_Shadow_AntiShadow",
}

-- ─────────────────────────────────────────────────────────────────────────────
--  Tab Registry API
-- ─────────────────────────────────────────────────────────────────────────────
function sfui.options.RegisterTab(tabDef)
    if not tabDef or not tabDef.id then return end
    for i, t in ipairs(registered_tabs) do
        if t.id == tabDef.id then
            registered_tabs[i] = tabDef
            return
        end
    end
    table_insert(registered_tabs, tabDef)
end

if sfui.options._pendingTabs then
    for i = 1, #sfui.options._pendingTabs do
        sfui.options.RegisterTab(sfui.options._pendingTabs[i])
    end
    sfui.options._pendingTabs = nil
end
sfui.options._realLoaded = true

function sfui.options.GetRegisteredTabs()
    return registered_tabs
end

function sfui.options.GetTabIcon(tabID)
    if not tabID then return nil end
    for _, t in ipairs(registered_tabs) do
        if t.id == tabID and t.icon then
            return t.icon
        end
    end
    return default_tab_icons[tabID]
end

function sfui.options.GetFrame()
    return frame
end

local _activeOptErrLabel = "options"
local _activeOptErrTab   = "options"
local function _options_err_handler(err)
    local stack = debugstack and debugstack(2) or ""
    if _G.sfuibug and _G.sfuibug.RecordError then
        _G.sfuibug.RecordError({
            module = "options",
            file = "sfui_options/options.lua",
            label = _activeOptErrLabel .. ":" .. tostring(_activeOptErrTab),
        }, err, stack)
    elseif _G.geterrorhandler then
        _G.geterrorhandler()(err)
    end
    return err
end

local function _safe_tab_call(tabDef, method, a1, a2, a3)
    if not tabDef or type(tabDef[method]) ~= "function" then return true end
    _activeOptErrLabel = method
    _activeOptErrTab   = tabDef.id or "tab"
    local ok, err = xpcall(function()
        return tabDef[method](a1, a2, a3)
    end, _options_err_handler)
    return ok, err
end

function sfui.options.ResetTab(tabID)
    if not tabID then return false end
    for _, tabDef in ipairs(registered_tabs) do
        if tabDef.id == tabID and type(tabDef.resetDefaults) == "function" then
            _safe_tab_call(tabDef, "resetDefaults")
            if frame and frame.selected_tab and frame.selected_tab.tabDef and frame.selected_tab.tabDef.id == tabID then
                if tabDef.onShow and frame.selected_tab.panel then
                    _safe_tab_call(tabDef, "onShow", frame.selected_tab.panel, frame.selected_tab, frame)
                end
            end
            return true
        end
    end
    return false
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Shared Notification Helpers
-- ─────────────────────────────────────────────────────────────────────────────
function sfui.options.notify_setting_changed(moduleName, key, value)
    sfui.events.SendMessage("SFUI_SETTING_CHANGED", moduleName, key, value)
end

function sfui.options.notify_spec_colors_updated()
    sfui.colors.invalidate_spec_color_cache()
    sfui.events.SendMessage("SFUI_SPEC_COLORS_UPDATED")
end

--- Return whether frame movers / edit mode is currently unlocked.
function sfui.options.is_movers_unlocked(includeExperience)
    return (sfui.movers and sfui.movers.isUnlocked)
        or (sfui.actionbars and sfui.actionbars.moversUnlocked)
        or (includeExperience and sfui.experience and sfui.experience.IsUnlocked and sfui.experience.IsUnlocked())
        or false
end

--- Create a standardized "unlock / move ui" / "lock ui" toggle button.
function sfui.options.create_movers_toggle_button(parent, opts)
    local width = (opts and opts.width) or 120
    local combatGuard = opts and opts.combat_guard
    local useExperienceFallback = opts and opts.experience_fallback
    local onAfterToggle = opts and opts.on_toggle

    local function is_unlocked()
        return sfui.options.is_movers_unlocked(useExperienceFallback)
    end

    local btn = common.create_flat_button(parent, is_unlocked() and "lock ui" or "unlock / move ui", width, 22)
    btn:SetScript("OnClick", function(self)
        if combatGuard and _G.InCombatLockdown and _G.InCombatLockdown() then return end
        local currentlyUnlocked = is_unlocked()
        if currentlyUnlocked then
            if sfui.movers and sfui.movers.Toggle then
                sfui.movers.Toggle(false)
            elseif useExperienceFallback and sfui.experience and sfui.experience.ToggleUnlock then
                sfui.experience.ToggleUnlock()
            elseif sfui.actionbars and sfui.actionbars.ToggleMovers then
                sfui.actionbars.ToggleMovers(false)
            end
            self:SetText("unlock / move ui")
        else
            if sfui.options and sfui.options.Toggle then
                sfui.options.Toggle()
            end
            if sfui.movers and sfui.movers.Toggle then
                sfui.movers.Toggle(true)
            elseif useExperienceFallback and sfui.experience and sfui.experience.ToggleUnlock then
                sfui.experience.ToggleUnlock()
            elseif sfui.actionbars and sfui.actionbars.ToggleMovers then
                sfui.actionbars.ToggleMovers(true)
            end
            self:SetText("lock ui")
        end
        if onAfterToggle then
            onAfterToggle(self)
        end
    end)

    function btn:RefreshMoversText()
        if self.SetText then
            self:SetText(is_unlocked() and "lock ui" or "unlock / move ui")
        end
    end

    if opts and opts.register_panel_refresh and parent then
        parent._refreshMoversBtn = function()
            btn:RefreshMoversText()
        end
    end

    return btn
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Tab Icon Palette: Dark Purple / Blueish Duotone Theme
-- ─────────────────────────────────────────────────────────────────────────────
local ICON_COLOR_INACTIVE   = { 0.52, 0.50, 0.72, 0.85 }   -- muted slate-indigo / dusky purple
local ICON_COLOR_HOVER      = { 0.85, 0.82, 1.00, 1.00 }   -- radiant celestial lavender / soft astral blue
local ICON_COLOR_SELECTED   = { 0.82, 0.58, 1.00, 1.00 }   -- vibrant void purple

local PLATE_BORDER_INACTIVE = { 0.18, 0.16, 0.28, 0.90 }   -- deep twilight slate-violet border
local PLATE_BORDER_HOVER    = { 0.40, 0.35, 0.62, 1.00 }   -- glowing indigo border
local PLATE_BORDER_SELECTED = { 0.60, 0.42, 0.90, 1.00 }   -- radiant void purple border

local PLATE_BG_INACTIVE     = { 0.04, 0.03, 0.08, 0.95 }   -- dark void plate
local PLATE_BG_SELECTED     = { 0.09, 0.06, 0.16, 0.95 }   -- deep purple-tinted plate

-- ─────────────────────────────────────────────────────────────────────────────
--  Lazy Tab Construction & Tab Selection
-- ─────────────────────────────────────────────────────────────────────────────
local function ensure_tab_built(tabDef, content_panel, tab_button)
    if not tabDef or tabDef._built then return end
    tabDef._built = true
    if tabDef.build and content_panel then
        local ok, err = _safe_tab_call(tabDef, "build", content_panel, tab_button, frame)
        if not ok then
            sfui.print("|cffff0000options tab build error:|r", tabDef.id or "tab", err)
        end
        if content_panel.update_scroll_height then
            C_Timer.After(0.01, content_panel.update_scroll_height)
        end
    end
end

local function select_tab(selected_tab_button)
    if not frame or not frame.tabs or not selected_tab_button then return end

    local tabDef = selected_tab_button.tabDef
    if tabDef and not tabDef._built then
        ensure_tab_built(tabDef, selected_tab_button.content_panel, selected_tab_button)
    end

    local pal = (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or sfui.config.appearance
    local normalCol = pal.tabNormal or c.tabs.color
    local selectedCol = pal.tabSelected or c.tabs.selected_color

    for _, tab_data in ipairs(frame.tabs) do
        tab_data.button:GetFontString():SetTextColor(normalCol[1], normalCol[2], normalCol[3])
        if tab_data.button.indicator then tab_data.button.indicator:Hide() end
        if tab_data.button.icon then
            tab_data.button.icon:SetVertexColor(ICON_COLOR_INACTIVE[1], ICON_COLOR_INACTIVE[2], ICON_COLOR_INACTIVE[3], ICON_COLOR_INACTIVE[4])
        end
        if tab_data.button.iconBorder then
            tab_data.button.iconBorder:SetColorTexture(PLATE_BORDER_INACTIVE[1], PLATE_BORDER_INACTIVE[2], PLATE_BORDER_INACTIVE[3], PLATE_BORDER_INACTIVE[4])
        end
        if tab_data.button.iconBg then
            tab_data.button.iconBg:SetColorTexture(PLATE_BG_INACTIVE[1], PLATE_BG_INACTIVE[2], PLATE_BG_INACTIVE[3], PLATE_BG_INACTIVE[4])
        end
        tab_data.panel:Hide()
        if tab_data.button.tabDef and tab_data.button.tabDef.onHide then
            _safe_tab_call(tab_data.button.tabDef, "onHide", tab_data.panel, tab_data.button, frame)
        end
    end

    selected_tab_button.panel:Show()
    selected_tab_button:GetFontString():SetTextColor(selectedCol[1], selectedCol[2], selectedCol[3])
    if selected_tab_button.indicator then selected_tab_button.indicator:Show() end
    if selected_tab_button.icon then
        selected_tab_button.icon:SetVertexColor(ICON_COLOR_SELECTED[1], ICON_COLOR_SELECTED[2], ICON_COLOR_SELECTED[3], ICON_COLOR_SELECTED[4])
    end
    if selected_tab_button.iconBorder then
        selected_tab_button.iconBorder:SetColorTexture(PLATE_BORDER_SELECTED[1], PLATE_BORDER_SELECTED[2], PLATE_BORDER_SELECTED[3], PLATE_BORDER_SELECTED[4])
    end
    if selected_tab_button.iconBg then
        selected_tab_button.iconBg:SetColorTexture(PLATE_BG_SELECTED[1], PLATE_BG_SELECTED[2], PLATE_BG_SELECTED[3], PLATE_BG_SELECTED[4])
    end
    frame.selected_tab = selected_tab_button

    if tabDef and tabDef.id and SfuiDB then
        SfuiDB.lastOptionsTab = tabDef.id
    end

    if tabDef and tabDef.onShow then
        _safe_tab_call(tabDef, "onShow", selected_tab_button.panel, selected_tab_button, frame)
    end

    if selected_tab_button.panel and selected_tab_button.panel.update_scroll_height then
        C_Timer.After(0.01, selected_tab_button.panel.update_scroll_height)
    end
end

function sfui.select_options_tab(tabIDOrName)
    if not frame or not frame.tabs then
        sfui.create_options_panel()
    end
    if not frame or not frame.tabs then return end

    local targetLower = tabIDOrName and tabIDOrName:lower()
    for _, tab_data in ipairs(frame.tabs) do
        local btn = tab_data.button
        local id = tab_data.id or (btn.tabDef and btn.tabDef.id)
        local name = btn:GetText()
        if (id and id:lower() == targetLower) or (name and name:lower() == targetLower) then
            select_tab(btn)
            return
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Options Frame Construction
-- ─────────────────────────────────────────────────────────────────────────────
function sfui.create_options_panel()
    if frame then return end


    frame = CreateFrame("Frame", "sfui_options_frame", UIParent, "BackdropTemplate")
    frame:SetSize(c.width, c.height)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    sfui.theme.ApplyWindowStyle(frame)
    frame:SetScript("OnHide", function(self)
        if self.selected_tab and self.selected_tab.tabDef and self.selected_tab.tabDef.onHide then
            pcall(self.selected_tab.tabDef.onHide, self.selected_tab.panel, self.selected_tab, self)
        end
    end)
    frame:Hide()
    frame.tabs = {}

    if sfui.common and sfui.common.register_special_frame then
        sfui.common.register_special_frame(frame)
    end

    local pal = (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or sfui.config.appearance
    local headerCol = pal.headerColor or g.header_color

    local headerFrame = CreateFrame("Frame", "sfui_options_header", frame)
    headerFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    headerFrame:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    headerFrame:SetHeight(40)
    headerFrame:SetFrameLevel((frame:GetFrameLevel() or 1) + 15)
    headerFrame:EnableMouse(false)
    frame.headerFrame = headerFrame

    local header_text = headerFrame:CreateFontString(nil, "OVERLAY", g.font_large)
    header_text:SetPoint("TOP", headerFrame, "TOP", 0, -10)
    header_text:SetTextColor(headerCol[1], headerCol[2], headerCol[3])
    local ver = g.version or ""
    if not ver:find("^[vV]") and ver ~= "" then
        ver = "v" .. ver
    end
    header_text:SetText(g.title .. " " .. ver:lower())
    headerFrame.text = header_text

    local addon_icon = headerFrame:CreateTexture(nil, "ARTWORK")
    addon_icon:SetSize(28, 28)
    addon_icon:SetPoint("LEFT", headerFrame, "LEFT", 10, 0)
    addon_icon:SetTexture("Interface\\Icons\\Spell_shadow_deathcoil")
    common.set_square_icon_coords(addon_icon)
    headerFrame.icon = addon_icon

    local close_button = common.create_close_button(frame)
    close_button:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)

    local edit_mode_button = common.create_flat_button(frame, "edit mode", 72, 24, function()
        if frame and frame.Hide then frame:Hide() end
        if sfui.movers and sfui.movers.Toggle then
            sfui.movers.Toggle(true)
        end
    end)
    edit_mode_button:SetPoint("RIGHT", close_button, "LEFT", -6, 0)
    edit_mode_button:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    edit_mode_button.tooltip = "unlock frames and open sfui edit mode (/sfui move)"

    local function refresh_frame_levels()
        local base = frame:GetFrameLevel() or 1
        if frame.sfuiThemeLayers and frame.sfuiThemeLayers.borderFrame then
            frame.sfuiThemeLayers.borderFrame:SetFrameLevel(base + 1)
        end
        if frame.tabs then
            for _, tab_data in ipairs(frame.tabs) do
                if tab_data.panel then
                    tab_data.panel:SetFrameLevel(base + 5)
                end
                if tab_data.button then
                    tab_data.button:SetFrameLevel(base + 10)
                end
            end
        end
        if headerFrame then
            headerFrame:SetFrameLevel(base + 15)
        end
        if close_button then
            close_button:SetFrameLevel(base + 20)
        end
        if edit_mode_button then
            edit_mode_button:SetFrameLevel(base + 20)
        end
    end

    local function on_tab_click(self)
        select_tab(self)
    end

    local function on_tab_enter(self)
        local curPal = (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or sfui.config.appearance
        self:GetFontString():SetTextColor(curPal.accentColor[1], curPal.accentColor[2], curPal.accentColor[3])
        if self ~= frame.selected_tab then
            if self.icon then
                self.icon:SetVertexColor(ICON_COLOR_HOVER[1], ICON_COLOR_HOVER[2], ICON_COLOR_HOVER[3], ICON_COLOR_HOVER[4])
            end
            if self.iconBorder then
                self.iconBorder:SetColorTexture(PLATE_BORDER_HOVER[1], PLATE_BORDER_HOVER[2], PLATE_BORDER_HOVER[3], PLATE_BORDER_HOVER[4])
            end
        end
    end

    local function on_tab_leave(self)
        local curPal = (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or sfui.config.appearance
        local normalCol = curPal.tabNormal or c.tabs.color
        local selectedCol = curPal.tabSelected or c.tabs.selected_color
        if self == frame.selected_tab then
            self:GetFontString():SetTextColor(selectedCol[1], selectedCol[2], selectedCol[3])
            if self.icon then
                self.icon:SetVertexColor(ICON_COLOR_SELECTED[1], ICON_COLOR_SELECTED[2], ICON_COLOR_SELECTED[3], ICON_COLOR_SELECTED[4])
            end
            if self.iconBorder then
                self.iconBorder:SetColorTexture(PLATE_BORDER_SELECTED[1], PLATE_BORDER_SELECTED[2], PLATE_BORDER_SELECTED[3], PLATE_BORDER_SELECTED[4])
            end
            if self.iconBg then
                self.iconBg:SetColorTexture(PLATE_BG_SELECTED[1], PLATE_BG_SELECTED[2], PLATE_BG_SELECTED[3], PLATE_BG_SELECTED[4])
            end
        else
            self:GetFontString():SetTextColor(normalCol[1], normalCol[2], normalCol[3])
            if self.icon then
                self.icon:SetVertexColor(ICON_COLOR_INACTIVE[1], ICON_COLOR_INACTIVE[2], ICON_COLOR_INACTIVE[3], ICON_COLOR_INACTIVE[4])
            end
            if self.iconBorder then
                self.iconBorder:SetColorTexture(PLATE_BORDER_INACTIVE[1], PLATE_BORDER_INACTIVE[2], PLATE_BORDER_INACTIVE[3], PLATE_BORDER_INACTIVE[4])
            end
            if self.iconBg then
                self.iconBg:SetColorTexture(PLATE_BG_INACTIVE[1], PLATE_BG_INACTIVE[2], PLATE_BG_INACTIVE[3], PLATE_BG_INACTIVE[4])
            end
        end
    end

    local function create_tab(id, displayName, tabDef)
        local tab_button = CreateFrame("Button", "sfui_options_tab_" .. id, frame)
        tab_button:SetSize(c.tabs.width, c.tabs.height)
        tab_button:SetText(displayName or id)
        tab_button.tabID = id
        tab_button.tabDef = tabDef
        tab_button:SetFrameLevel((frame:GetFrameLevel() or 1) + 10)

        local curPal = (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or sfui.config.appearance
        local accentCol = curPal.accentColor or { 0, 1, 1, 1 }
        local normalCol = curPal.tabNormal or c.tabs.color

        local indicator = tab_button:CreateTexture(nil, "OVERLAY")
        indicator:SetSize(2, c.tabs.height - 8)
        indicator:SetPoint("LEFT", tab_button, "LEFT", 0, 0)
        indicator:SetColorTexture(accentCol[1], accentCol[2], accentCol[3], 1)
        indicator:Hide()
        tab_button.indicator = indicator

        -- Sleek dark indigo plate behind icon (1px twilight border + dark void base)
        local iconBorder = tab_button:CreateTexture(nil, "BACKGROUND")
        iconBorder:SetSize(22, 22)
        iconBorder:SetPoint("LEFT", tab_button, "LEFT", 5, 0)
        iconBorder:SetColorTexture(PLATE_BORDER_INACTIVE[1], PLATE_BORDER_INACTIVE[2], PLATE_BORDER_INACTIVE[3], PLATE_BORDER_INACTIVE[4])
        tab_button.iconBorder = iconBorder

        local iconBg = tab_button:CreateTexture(nil, "BORDER")
        iconBg:SetPoint("TOPLEFT", iconBorder, "TOPLEFT", 1, -1)
        iconBg:SetPoint("BOTTOMRIGHT", iconBorder, "BOTTOMRIGHT", -1, 1)
        iconBg:SetColorTexture(PLATE_BG_INACTIVE[1], PLATE_BG_INACTIVE[2], PLATE_BG_INACTIVE[3], PLATE_BG_INACTIVE[4])
        tab_button.iconBg = iconBg

        -- Tab Icon (desaturated duotone dark purple & blueish theme)
        local icon = tab_button:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        icon:SetPoint("CENTER", iconBg, "CENTER", 0, 0)
        common.set_square_icon_coords(icon)
        local iconPath = (tabDef and tabDef.icon) or default_tab_icons[id] or "Interface\\Icons\\Spell_Shadow_Shadowform"
        icon:SetTexture(iconPath)
        icon:SetDesaturated(true)
        icon:SetVertexColor(ICON_COLOR_INACTIVE[1], ICON_COLOR_INACTIVE[2], ICON_COLOR_INACTIVE[3], ICON_COLOR_INACTIVE[4])
        tab_button.icon = icon

        local font_string = tab_button:GetFontString()
        if font_string then
            font_string:SetFontObject(g.font)
            font_string:SetJustifyH("LEFT")
            font_string:SetJustifyV("MIDDLE")
            font_string:SetWordWrap(false)
            font_string:ClearAllPoints()
            font_string:SetPoint("LEFT", iconBorder, "RIGHT", 7, 0)
            font_string:SetPoint("RIGHT", tab_button, "RIGHT", -2, 0)
            font_string:SetTextColor(normalCol[1], normalCol[2], normalCol[3])
        end

        local container_panel = CreateFrame("Frame", "sfui_options_container_" .. id, frame, "BackdropTemplate")
        container_panel:SetPoint("TOPLEFT", frame, "TOPLEFT", c.tabs.width + 20, -40)
        container_panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -5, 5)
        container_panel:SetFrameLevel((frame:GetFrameLevel() or 1) + 5)
        sfui.theme.ApplyContainerStyle(container_panel)
        container_panel:Hide()

        local scroll_frame = CreateFrame("ScrollFrame", "sfui_options_scroll_" .. id, container_panel, "UIPanelScrollFrameTemplate")
        scroll_frame:SetPoint("TOPLEFT", container_panel, "TOPLEFT", 4, -4)
        scroll_frame:SetPoint("BOTTOMRIGHT", container_panel, "BOTTOMRIGHT", -22, 4)
        scroll_frame:EnableMouseWheel(true)
        common.style_scrollbar(scroll_frame.ScrollBar)

        local content_panel = CreateFrame("Frame", "sfui_options_panel_" .. id, scroll_frame)
        content_panel:SetSize(c.width - c.tabs.width - 35, c.height - 50)
        scroll_frame:SetScrollChild(content_panel)
        content_panel:EnableMouseWheel(true)

        local function on_mouse_wheel(self, delta)
            local scrollBar = scroll_frame.ScrollBar
            if scrollBar then
                local minVal, maxVal = scrollBar:GetMinMaxValues()
                if maxVal and maxVal > (minVal or 0) then
                    local cur = scrollBar:GetValue()
                    scrollBar:SetValue(math_max(minVal, math_min(maxVal, cur - delta * 30)))
                    return
                end
            end
            local cur = scroll_frame:GetVerticalScroll()
            local maxScroll = scroll_frame:GetVerticalScrollRange()
            if maxScroll > 0 then
                scroll_frame:SetVerticalScroll(math_max(0, math_min(maxScroll, cur - delta * 30)))
            end
        end

        scroll_frame:SetScript("OnMouseWheel", on_mouse_wheel)
        content_panel:SetScript("OnMouseWheel", on_mouse_wheel)

        local function update_scroll_height()
            local top = content_panel:GetTop()
            if not top then return end
            if content_panel.customContentHeight then
                local minH = container_panel:GetHeight() - 8
                local h = math_max(minH, content_panel.customContentHeight)
                content_panel:SetHeight(h)
                scroll_frame:UpdateScrollChildRect()
                return
            end

            local maxBottomOffset = container_panel:GetHeight() - 8
            local function checkEl(el)
                if el and el.GetBottom then
                    local b = el:GetBottom()
                    if b then
                        local offset = top - b + 25
                        if offset > maxBottomOffset then
                            maxBottomOffset = offset
                        end
                    end
                end
            end
            local function scan(f, depth)
                if depth > 3 then return end
                local numChildren = select("#", f:GetChildren())
                for i = 1, numChildren do
                    local child = select(i, f:GetChildren())
                    if child then
                        checkEl(child)
                        scan(child, depth + 1)
                    end
                end
                local numRegions = select("#", f:GetRegions())
                for i = 1, numRegions do
                    local reg = select(i, f:GetRegions())
                    if reg then
                        checkEl(reg)
                    end
                end
            end
            scan(content_panel, 1)

            local minH = container_panel:GetHeight() - 8
            if maxBottomOffset < minH then maxBottomOffset = minH end
            content_panel:SetHeight(maxBottomOffset)
            scroll_frame:UpdateScrollChildRect()

            if scroll_frame.ScrollBar then
                if scroll_frame.ScrollBar.UpdateVisibility then
                    scroll_frame.ScrollBar:UpdateVisibility()
                else
                    local minVal, maxVal = scroll_frame.ScrollBar:GetMinMaxValues()
                    if not maxVal or maxVal <= (minVal or 0) or scroll_frame:GetVerticalScrollRange() <= 0 then
                        scroll_frame.ScrollBar:Hide()
                    else
                        scroll_frame.ScrollBar:Show()
                    end
                end
            end
        end

        function content_panel:SetContentHeight(height)
            content_panel.customContentHeight = height
            update_scroll_height()
        end

        container_panel.update_scroll_height = update_scroll_height
        content_panel.update_scroll_height = update_scroll_height

        container_panel:HookScript("OnShow", function()
            C_Timer.After(0.01, update_scroll_height)
        end)

        tab_button.panel = container_panel
        tab_button.content_panel = content_panel
        tab_button:SetScript("OnClick", on_tab_click)
        tab_button:SetScript("OnEnter", on_tab_enter)
        tab_button:SetScript("OnLeave", on_tab_leave)

        table_insert(frame.tabs, { id = id, button = tab_button, panel = container_panel })
        return content_panel, tab_button
    end

    -- ─────────────────────────────────────────────────────────────────────────
    --  Filter & Sort Tabs:
    --  1. "main" is always at the top.
    --  2. "debug" is always at the bottom.
    --  3. All tabs in between are strictly sorted alphabetically by display name.
    -- ─────────────────────────────────────────────────────────────────────────
    local tabs_to_show = {}
    for _, t in ipairs(registered_tabs) do
        local canShow = true
        if t.condition then
            if type(t.condition) == "function" then
                canShow = t.condition()
            else
                canShow = not not t.condition
            end
        end
        if canShow then
            table_insert(tabs_to_show, t)
        end
    end

    table_sort(tabs_to_show, function(a, b)
        if a.id == "main" then return true end
        if b.id == "main" then return false end
        if a.id == "debug" then return false end
        if b.id == "debug" then return true end
        local nameA = (a.name or a.id):lower()
        local nameB = (b.name or b.id):lower()
        return nameA < nameB
    end)

    local last_tab_button = nil
    for i, tabDef in ipairs(tabs_to_show) do
        local content_panel, tab_button = create_tab(tabDef.id, tabDef.name or tabDef.id, tabDef)
        tab_button.tabDef = tabDef
        tab_button.content_panel = content_panel

        if i == 1 then
            tab_button:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, -40)
        elseif tabDef.id == "debug" then
            -- Distinct gap before debug at the bottom
            tab_button:SetPoint("TOPLEFT", last_tab_button, "BOTTOMLEFT", 0, -10)
        elseif last_tab_button and last_tab_button.tabDef and last_tab_button.tabDef.id == "main" then
            -- Distinct gap after main
            tab_button:SetPoint("TOPLEFT", last_tab_button, "BOTTOMLEFT", 0, -10)
        else
            -- Standard gap
            tab_button:SetPoint("TOPLEFT", last_tab_button, "BOTTOMLEFT", 0, 5)
        end
        last_tab_button = tab_button
    end

    refresh_frame_levels()
    frame:HookScript("OnShow", refresh_frame_levels)

    sfui.theme.RegisterWindow(frame, function(f, curPal)
        refresh_frame_levels()
        if header_text then
            header_text:SetTextColor(curPal.headerColor[1], curPal.headerColor[2], curPal.headerColor[3])
        end
        if f.tabs then
            for _, tab_data in ipairs(f.tabs) do
                local btn = tab_data.button
                if btn and btn.indicator then
                    btn.indicator:SetColorTexture(curPal.accentColor[1], curPal.accentColor[2], curPal.accentColor[3], 1)
                end
                if tab_data.panel then
                    sfui.theme.ApplyContainerStyle(tab_data.panel)
                end
                if btn and btn:GetFontString() then
                    if btn == f.selected_tab then
                        btn:GetFontString():SetTextColor(curPal.tabSelected[1], curPal.tabSelected[2], curPal.tabSelected[3])
                    else
                        btn:GetFontString():SetTextColor(curPal.tabNormal[1], curPal.tabNormal[2], curPal.tabNormal[3])
                    end
                end
            end
        end
    end)
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Toggle & Open API
-- ─────────────────────────────────────────────────────────────────────────────
function sfui.open_options_panel(tabName)
    if not frame then sfui.create_options_panel() end
    frame:Show()
    if tabName then
        sfui.select_options_tab(tabName)
    elseif not frame.selected_tab then
        local savedTab = SfuiDB and SfuiDB.lastOptionsTab
        if savedTab then
            sfui.select_options_tab(savedTab)
        end
        if not frame.selected_tab and frame.tabs and frame.tabs[1] then
            select_tab(frame.tabs[1].button)
        end
    end
end

function sfui.toggle_options_panel(tabName)
    if not frame then sfui.create_options_panel() end

    local currentTabID = frame.selected_tab and (frame.selected_tab.tabID or (frame.selected_tab.tabDef and frame.selected_tab.tabDef.id) or frame.selected_tab:GetText():lower())
    local targetLower = tabName and tabName:lower()

    if frame:IsShown() then
        if not targetLower or currentTabID == targetLower then
            frame:Hide()
        else
            sfui.select_options_tab(targetLower)
        end
    else
        frame:Show()
        if targetLower then
            sfui.select_options_tab(targetLower)
        elseif not frame.selected_tab then
            local savedTab = SfuiDB and SfuiDB.lastOptionsTab
            if savedTab then
                sfui.select_options_tab(savedTab)
            end
            if not frame.selected_tab and frame.tabs and frame.tabs[1] then
                select_tab(frame.tabs[1].button)
            end
        end
    end
end

sfui.options._realOpen   = sfui.open_options_panel
sfui.options._realToggle = sfui.toggle_options_panel
sfui.options.Toggle  = sfui.toggle_options_panel
sfui.options.Open    = sfui.open_options_panel
sfui.options.OpenTab = function(tabName)
    sfui.open_options_panel(tabName)
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Shared Tab Layout & Control Registration Builder
-- ─────────────────────────────────────────────────────────────────────────────
function sfui.options.create_tab_builder(panel, startY, leftX)
    local b = {
        panel      = panel,
        y          = startY or -15,
        leftX      = leftX or 15,
        controls   = {},
        checkboxes = {},
        sliders    = {},
        dropdowns  = {},
        lastCtrl   = nil,
    }

    function b:register_control(ctrl, kind)
        self.controls[#self.controls + 1] = ctrl
        if kind == "checkbox" then
            self.checkboxes[#self.checkboxes + 1] = ctrl
        elseif kind == "slider" then
            self.sliders[#self.sliders + 1] = ctrl
        elseif kind == "dropdown" then
            self.dropdowns[#self.dropdowns + 1] = ctrl
        end
        self.lastCtrl = ctrl
        return ctrl
    end

    function b:add_header(text, gapBefore, gapAfter)
        if gapBefore then self.y = self.y - gapBefore end
        local header = self.panel:CreateFontString(nil, "OVERLAY", (sfui.config and sfui.config.font) or "GameFontNormal")
        header:SetPoint("TOPLEFT", self.panel, "TOPLEFT", self.leftX, self.y)
        local white = (sfui.config and sfui.config.colors and sfui.config.colors.white)
        if white then
            header:SetTextColor(white[1], white[2], white[3])
        end
        header:SetText(text)
        self.lastCtrl = header
        self.y = self.y - (gapAfter or 22)
        return header
    end

    function b:add_divider(offsetY, gapAfter)
        local sep = sfui.widgets and sfui.widgets.create_section_divider
            and sfui.widgets.create_section_divider(self.panel, self.lastCtrl, offsetY or -8, -(self.leftX))
        self.y = self.y - (gapAfter or 18)
        return sep
    end

    function b:add_checkbox(label, getter, setter, tooltip, indentX, stepY)
        local cb = sfui.common.create_checkbox(self.panel, label, getter, setter, tooltip)
        cb:SetPoint("TOPLEFT", self.panel, "TOPLEFT", self.leftX + (indentX or 0), self.y)
        self.y = self.y - (stepY or 26)
        return self:register_control(cb, "checkbox")
    end

    function b:add_slider(label, minVal, maxVal, step, getter, setter, tooltip, width, indentX, stepY)
        local sl = sfui.common.create_slider_input(self.panel, label, minVal, maxVal, step, getter, setter, tooltip, width)
        sl:SetPoint("TOPLEFT", self.panel, "TOPLEFT", self.leftX + (indentX or 0), self.y)
        self.y = self.y - (stepY or 44)
        return self:register_control(sl, "slider")
    end

    function b:refresh_all()
        for i = 1, #self.controls do
            local c = self.controls[i]
            if c.Refresh then
                c:Refresh()
            elseif c.Update then
                c:Update()
            end
        end
    end

    return b
end
