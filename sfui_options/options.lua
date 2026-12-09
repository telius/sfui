local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local c = sfui.config.options_panel
local g = sfui.config
local common = sfui.common
local ui = sfui.options.ui

local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local C_Timer = _G.C_Timer
local select = _G.select
local pcall = _G.pcall
local xpcall = _G.xpcall
local type = _G.type
local ipairs = _G.ipairs
local table_insert = table.insert
local table_sort = table.sort
local math_min = math.min
local math_max = math.max

local frame = nil
local registered_tabs = {}

local default_tab_icons = sfui.options.DEFAULT_TAB_ICONS or {}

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

-- ─────────────────────────────────────────────────────────────────────────────
--  Protected Tab Lifecycle Calls (Re-entrancy-safe, Zero Per-Call Closures)
-- ─────────────────────────────────────────────────────────────────────────────
local _activeOptErrLabel = "options"
local _activeOptErrTab   = "options"
local _callTabDef, _callMethod, _callA1, _callA2, _callA3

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

local function _invoke_tab_thunk()
    return _callTabDef[_callMethod](_callA1, _callA2, _callA3)
end

local function _safe_tab_call(tabDef, method, a1, a2, a3)
    if not tabDef or type(tabDef[method]) ~= "function" then return true end
    local prevErrLabel, prevErrTab = _activeOptErrLabel, _activeOptErrTab
    local prevDef, prevM, prev1, prev2, prev3 = _callTabDef, _callMethod, _callA1, _callA2, _callA3

    _activeOptErrLabel = method
    _activeOptErrTab   = tabDef.id or "tab"
    _callTabDef, _callMethod, _callA1, _callA2, _callA3 = tabDef, method, a1, a2, a3

    local ok, err = xpcall(_invoke_tab_thunk, _options_err_handler)

    _activeOptErrLabel, _activeOptErrTab = prevErrLabel, prevErrTab
    _callTabDef, _callMethod, _callA1, _callA2, _callA3 = prevDef, prevM, prev1, prev2, prev3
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
--  Shared Notification & Movers Helpers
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
    local sizeArg = (opts and opts.width) and { opts.width, 22 } or "md"
    local combatGuard = opts and opts.combat_guard
    local useExperienceFallback = opts and opts.experience_fallback
    local onAfterToggle = opts and opts.on_toggle

    local function is_unlocked()
        return sfui.options.is_movers_unlocked(useExperienceFallback)
    end

    local btn = ui.button(parent, is_unlocked() and "lock ui" or "unlock / move ui", sizeArg)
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

local function apply_tab_button_state(btn, state, curPal)
    if not btn then return end
    curPal = curPal or (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or sfui.config.appearance
    local fs = btn.GetFontString and btn:GetFontString()

    if state == "hover" then
        if fs then
            local ac = curPal.accentColor or { 0, 1, 1 }
            fs:SetTextColor(ac[1], ac[2], ac[3])
        end
        if btn ~= (frame and frame.selected_tab) then
            if btn.icon then
                btn.icon:SetVertexColor(ICON_COLOR_HOVER[1], ICON_COLOR_HOVER[2], ICON_COLOR_HOVER[3], ICON_COLOR_HOVER[4])
            end
            if btn.iconBorder then
                btn.iconBorder:SetColorTexture(PLATE_BORDER_HOVER[1], PLATE_BORDER_HOVER[2], PLATE_BORDER_HOVER[3], PLATE_BORDER_HOVER[4])
            end
        end
        return
    end

    local isSelected = (state == "selected")
    if fs then
        local textCol = isSelected and (curPal.tabSelected or c.tabs.selected_color) or (curPal.tabNormal or c.tabs.color)
        fs:SetTextColor(textCol[1], textCol[2], textCol[3])
    end
    if btn.indicator then
        btn.indicator:SetShown(isSelected)
    end
    local iconCol = isSelected and ICON_COLOR_SELECTED or ICON_COLOR_INACTIVE
    local borderCol = isSelected and PLATE_BORDER_SELECTED or PLATE_BORDER_INACTIVE
    local bgCol = isSelected and PLATE_BG_SELECTED or PLATE_BG_INACTIVE
    if btn.icon then
        btn.icon:SetVertexColor(iconCol[1], iconCol[2], iconCol[3], iconCol[4])
    end
    if btn.iconBorder then
        btn.iconBorder:SetColorTexture(borderCol[1], borderCol[2], borderCol[3], borderCol[4])
    end
    if btn.iconBg then
        btn.iconBg:SetColorTexture(bgCol[1], bgCol[2], bgCol[3], bgCol[4])
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Shared Scroll Height Scanner & Mouse Wheel Handlers (O(N), Zero Allocation)
-- ─────────────────────────────────────────────────────────────────────────────
local function scan_regions(top, maxOff, ...)
    for i = 1, select("#", ...) do
        local reg = select(i, ...)
        if reg and (not reg.IsShown or reg:IsShown()) and reg.GetBottom then
            local b = reg:GetBottom()
            if b then
                local offset = top - b + 25
                if offset > maxOff then
                    maxOff = offset
                end
            end
        end
    end
    return maxOff
end

local function scan_children(depth, top, maxOff, ...)
    if depth > 3 then return maxOff end
    for i = 1, select("#", ...) do
        local child = select(i, ...)
        if child and (not child.IsShown or child:IsShown()) then
            if child.GetBottom then
                local b = child:GetBottom()
                if b then
                    local offset = top - b + 25
                    if offset > maxOff then
                        maxOff = offset
                    end
                end
            end
            if depth < 3 then
                maxOff = scan_children(depth + 1, top, maxOff, child:GetChildren())
            end
            maxOff = scan_regions(top, maxOff, child:GetRegions())
        end
    end
    return maxOff
end

local function update_scroll_height(content_panel)
    if not content_panel then return end
    content_panel._scrollUpdatePending = nil
    local container_panel = content_panel._containerPanel
    local scroll_frame = content_panel._scrollFrame
    if not container_panel or not scroll_frame then return end

    local top = content_panel:GetTop()
    if not top then return end

    local minH = container_panel:GetHeight() - 8
    if content_panel.customContentHeight then
        content_panel:SetHeight(math_max(minH, content_panel.customContentHeight))
        scroll_frame:UpdateScrollChildRect()
    else
        local maxBottomOffset = scan_children(1, top, minH, content_panel:GetChildren())
        maxBottomOffset = scan_regions(top, maxBottomOffset, content_panel:GetRegions())
        if maxBottomOffset < minH then maxBottomOffset = minH end
        content_panel:SetHeight(maxBottomOffset)
        scroll_frame:UpdateScrollChildRect()
    end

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

local function schedule_scroll_update(content_panel)
    if not content_panel or content_panel._scrollUpdatePending then return end
    content_panel._scrollUpdatePending = true
    C_Timer.After(0.01, function()
        update_scroll_height(content_panel)
    end)
end

local function on_mouse_wheel(self, delta)
    local scroll_frame = self._scrollFrame or self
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

local function on_container_show(container_panel)
    schedule_scroll_update(container_panel._contentPanel)
end

local function set_content_height(content_panel, height)
    content_panel.customContentHeight = height
    update_scroll_height(content_panel)
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Lazy Tab Container + ScrollFrame + Content Construction
-- ─────────────────────────────────────────────────────────────────────────────
local function ensure_tab_panel(tab_button)
    if tab_button.panel and tab_button.content_panel then
        return tab_button.content_panel, tab_button.panel
    end

    local id = tab_button.tabID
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

    scroll_frame._scrollFrame = scroll_frame
    content_panel._scrollFrame = scroll_frame
    content_panel._containerPanel = container_panel
    container_panel._contentPanel = content_panel

    scroll_frame:SetScript("OnMouseWheel", on_mouse_wheel)
    content_panel:SetScript("OnMouseWheel", on_mouse_wheel)
    content_panel.SetContentHeight = set_content_height
    content_panel.update_scroll_height = function() update_scroll_height(content_panel) end
    container_panel.update_scroll_height = content_panel.update_scroll_height
    container_panel:HookScript("OnShow", on_container_show)

    tab_button.panel = container_panel
    tab_button.content_panel = content_panel
    if tab_button._tabData then
        tab_button._tabData.panel = container_panel
    end

    return content_panel, container_panel
end

local function ensure_tab_built(tab_button)
    local tabDef = tab_button.tabDef
    local content_panel = ensure_tab_panel(tab_button)
    if not tabDef or tabDef._built then return end
    tabDef._built = true
    if tabDef.build and content_panel then
        local ok, err = _safe_tab_call(tabDef, "build", content_panel, tab_button, frame)
        if not ok then
            sfui.print("|cffff0000options tab build error:|r", tabDef.id or "tab", err)
        end
        schedule_scroll_update(content_panel)
    end
end

local function select_tab(selected_tab_button)
    if not frame or not frame.tabs or not selected_tab_button then return end

    local prev = frame.selected_tab
    if prev == selected_tab_button and prev.panel and prev.panel:IsShown() then
        return
    end

    local curPal = (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or sfui.config.appearance

    if prev and prev ~= selected_tab_button then
        apply_tab_button_state(prev, "inactive", curPal)
        if prev.panel then
            prev.panel:Hide()
        end
        if prev.tabDef and prev.tabDef.onHide then
            _safe_tab_call(prev.tabDef, "onHide", prev.panel, prev, frame)
        end
    end

    ensure_tab_built(selected_tab_button)

    if selected_tab_button.panel then
        selected_tab_button.panel:Show()
    end
    frame.selected_tab = selected_tab_button
    apply_tab_button_state(selected_tab_button, "selected", curPal)

    local tabDef = selected_tab_button.tabDef
    if tabDef and tabDef.id and SfuiDB then
        SfuiDB.lastOptionsTab = tabDef.id
    end

    if tabDef and tabDef.onShow then
        _safe_tab_call(tabDef, "onShow", selected_tab_button.panel, selected_tab_button, frame)
    end

    schedule_scroll_update(selected_tab_button.content_panel)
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

    local edit_mode_button = ui.button(frame, "edit mode", "sm", function()
        if frame and frame.Hide then frame:Hide() end
        if sfui.movers and sfui.movers.Toggle then
            sfui.movers.Toggle(true)
        end
    end, "unlock frames and open sfui edit mode (/sfui move)")
    edit_mode_button:SetPoint("RIGHT", close_button, "LEFT", -6, 0)
    edit_mode_button:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)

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
        apply_tab_button_state(self, "hover")
    end

    local function on_tab_leave(self)
        apply_tab_button_state(self, (self == frame.selected_tab) and "selected" or "inactive")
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
        tab_button.iconBorder = iconBorder

        local iconBg = tab_button:CreateTexture(nil, "BORDER")
        iconBg:SetPoint("TOPLEFT", iconBorder, "TOPLEFT", 1, -1)
        iconBg:SetPoint("BOTTOMRIGHT", iconBorder, "BOTTOMRIGHT", -1, 1)
        tab_button.iconBg = iconBg

        -- Tab Icon (desaturated duotone dark purple & blueish theme)
        local icon = tab_button:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        icon:SetPoint("CENTER", iconBg, "CENTER", 0, 0)
        common.set_square_icon_coords(icon)
        local iconPath = (tabDef and tabDef.icon) or default_tab_icons[id] or "Interface\\Icons\\Spell_Shadow_Shadowform"
        icon:SetTexture(iconPath)
        icon:SetDesaturated(true)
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
        end

        apply_tab_button_state(tab_button, "inactive", curPal)

        tab_button:SetScript("OnClick", on_tab_click)
        tab_button:SetScript("OnEnter", on_tab_enter)
        tab_button:SetScript("OnLeave", on_tab_leave)

        local tab_data = { id = id, button = tab_button, panel = nil }
        tab_button._tabData = tab_data
        table_insert(frame.tabs, tab_data)
        return tab_button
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
        local tab_button = create_tab(tabDef.id, tabDef.name or tabDef.id, tabDef)
        tab_button.tabDef = tabDef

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
                if btn then
                    apply_tab_button_state(btn, (btn == f.selected_tab) and "selected" or "inactive", curPal)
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
