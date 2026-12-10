local addonName, addon = ...
sfui = sfui or {}
sfui.widgets = sfui.widgets or {}
sfui.common = sfui.common or {}
local GameTooltip      = sfui.common.get_tooltip()
local CreateFrame      = _G.CreateFrame
local UIParent         = _G.UIParent
local FLAT_BACKDROP    = sfui.widgets.FLAT_BACKDROP
local BG_ONLY_BACKDROP = sfui.widgets.BG_ONLY_BACKDROP

-- ─────────────────────────────────────────────────────────────────────────────
--  Dropdown System (Clean & Modern Rebuild)
-- ─────────────────────────────────────────────────────────────────────────────
local activeDropdown = nil
local activeTextureMenu = nil

-- Clean up any legacy blocking catcher frames from prior versions
if sfui._dropdownCatcher then
    sfui._dropdownCatcher:Hide()
    sfui._dropdownCatcher:EnableMouse(false)
    sfui._dropdownCatcher = nil
end

local function HandlesGlobalMouseEvent(self, buttonName, event)
    return true
end

-- Hook CloseDropDownMenus so ESC / Blizzard UI closes active dropdown,
-- but NEVER dismiss if the user is clicking inside the active dropdown or its anchor button!
if not sfui._dropdownCloseHooked and hooksecurefunc then
    sfui._dropdownCloseHooked = true
    hooksecurefunc("CloseDropDownMenus", function()
        if activeDropdown then
            if activeDropdown:IsMouseOver() or (activeDropdown.dropdownButton and activeDropdown.dropdownButton:IsShown() and activeDropdown.dropdownButton:IsMouseOver()) then
                return
            end
            if DoesAncestryIncludeAny and GetMouseFoci then
                local foci = GetMouseFoci()
                if DoesAncestryIncludeAny(activeDropdown, foci) or (activeDropdown.dropdownButton and DoesAncestryIncludeAny(activeDropdown.dropdownButton, foci)) then
                    return
                end
            end
            activeDropdown:Hide()
            activeDropdown = nil
        end
        if activeTextureMenu then
            if activeTextureMenu:IsMouseOver() or (activeTextureMenu.dropdownButton and activeTextureMenu.dropdownButton:IsShown() and activeTextureMenu.dropdownButton:IsMouseOver()) then
                return
            end
            if DoesAncestryIncludeAny and GetMouseFoci then
                local foci = GetMouseFoci()
                if DoesAncestryIncludeAny(activeTextureMenu, foci) or (activeTextureMenu.dropdownButton and DoesAncestryIncludeAny(activeTextureMenu.dropdownButton, foci)) then
                    return
                end
            end
            activeTextureMenu:Hide()
            activeTextureMenu = nil
        end
    end)
end

function sfui.widgets.create_dropdown(parent, width, options, onSelectFunc, initialValue, fixedText, menuWidth)
    local actualOptions = (type(options) == "function") and options() or options or {}
    local initialText = fixedText or "Select..."
    local currentValue = initialValue
    if not fixedText then
        if initialValue ~= nil then
            for _, opt in ipairs(actualOptions) do
                if opt.value == initialValue or opt.text == initialValue or opt.label == initialValue then
                    initialText = opt.text or opt.label or tostring(initialValue)
                    currentValue = opt.value
                    break
                end
            end
        elseif #actualOptions > 0 and (actualOptions[1].text or actualOptions[1].label) then
            initialText = actualOptions[1].text or actualOptions[1].label
            currentValue = actualOptions[1].value
        end
    end

    local mult = sfui.pixelScale or 1
    local btnH = (width and width <= 24) and width or 20
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn.isDropdownButton = true
    btn.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetSize(width or 120, btnH)
    btn:SetNormalFontObject((sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall")
    btn:SetText(initialText)

    local fs = btn:GetFontString()
    if fs then
        sfui.common.apply_font(fs, (width and width <= 24) and 12 or 11)
        fs:SetTextColor(1, 1, 1, 1)
        if not width or width > 24 then
            fs:SetWordWrap(false)
        end
    end

    btn:SetBackdrop(sfui.widgets.get_pixel_backdrop(mult))
    btn:SetBackdropColor(0, 0, 0, 1)
    btn:SetBackdropBorderColor(0, 0, 0, 1)

    btn:SetScript("OnEnter", function(self)
        if sfui.theme and sfui.theme.IsAuctionHouseButtonActive and sfui.theme.IsAuctionHouseButtonActive() then
            if self._sfuiAHHighlight then self._sfuiAHHighlight:Show() end
            if self.SetBackdropBorderColor then self:SetBackdropBorderColor(0, 0, 0, 0) end
            if self.SetBackdropColor then self:SetBackdropColor(0, 0, 0, 0) end
            local sfs = self:GetFontString()
            if sfs then sfs:SetTextColor(1.0, 1.0, 1.0, 1) end
        elseif self._sfuiCamelotBg and self._sfuiCamelotBg:IsShown() then
            self._sfuiCamelotBg:SetAtlas(self._sfuiAtlasHover or "common-dropdown-c-button-hover-1")
            local sfs = self:GetFontString()
            if sfs then sfs:SetTextColor(1.0, 0.95, 0.70, 1) end
        else
            local purple = (sfui.config and sfui.config.colors and sfui.config.colors.purple) or { 0.4, 0, 1 }
            self:SetBackdropBorderColor(purple[1], purple[2], purple[3], 1)
        end
        if self.tooltip then
            local tip = sfui.common.get_tooltip()
            if tip then
                tip:SetOwner(self, "ANCHOR_TOP")
                tip:SetText(self.tooltip, 1, 1, 1)
                tip:Show()
            end
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if sfui.theme and sfui.theme.IsAuctionHouseButtonActive and sfui.theme.IsAuctionHouseButtonActive() then
            if self._sfuiAHHighlight then self._sfuiAHHighlight:Hide() end
            if self.SetBackdropBorderColor then self:SetBackdropBorderColor(0, 0, 0, 0) end
            if self.SetBackdropColor then self:SetBackdropColor(0, 0, 0, 0) end
            local sfs = self:GetFontString()
            if sfs then
                local p = sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()
                local col = (p and (p.accentColor or p.tabNormal)) or { 0.95, 0.85, 0.55, 1 }
                sfs:SetTextColor(col[1], col[2], col[3], 1)
            end
        elseif self._sfuiCamelotBg and self._sfuiCamelotBg:IsShown() then
            if not (self.menu and self.menu:IsShown()) then
                self._sfuiCamelotBg:SetAtlas(self._sfuiAtlasNormal or "common-dropdown-c-button")
                local sfs = self:GetFontString()
                if sfs then
                    local p = sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()
                    local col = (p and p.tabNormal) or { 0.95, 0.85, 0.55, 1 }
                    sfs:SetTextColor(col[1], col[2], col[3], 1)
                end
            end
        else
            if not (self.menu and self.menu:IsShown()) then
                self:SetBackdropBorderColor(0, 0, 0, 1)
            end
        end
        local tip = sfui.common.get_tooltip()
        if tip then tip:Hide() end
    end)

    if parent and parent.GetFrameLevel then
        btn:SetFrameLevel(parent:GetFrameLevel() + 20)
    end

    -- Menu Frame: parented to UIParent so it escapes ScrollFrame clipping in option panels
    local menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    menu:SetFrameStrata("TOOLTIP")
    menu:SetFrameLevel(200)
    menu:EnableMouse(true)
    menu:SetClampedToScreen(true)
    menu:SetBackdrop(sfui.widgets.get_pixel_backdrop(mult))
    menu:SetBackdropColor(0.06, 0.06, 0.06, 0.98)
    menu:SetBackdropBorderColor(0.25, 0.25, 0.25, 1)
    menu:Hide()

    btn.menu = menu
    menu.dropdownButton = btn
    menu.isDropdownMenu = true
    menu.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
    menu.rows = {}
    menu.scrollOffset = 0

    if sfui.theme and sfui.theme.ApplyDropdownStyle then
        sfui.theme.ApplyDropdownStyle(btn)
        sfui.theme.RegisterDropdown(btn)
    end

    local MAX_VISIBLE_ROWS = 14
    local ROW_HEIGHT = 20
    local PADDING = 4

    local mouseDownRegistered = false
    local function onGlobalMouseDown(_, mouseButton)
        if mouseButton == "LeftButton" or mouseButton == "RightButton" then
            if not menu:IsShown() then return end
            if menu:IsMouseOver() then return end
            if btn and btn:IsShown() and btn:IsMouseOver() then return end
            if DoesAncestryIncludeAny and GetMouseFoci then
                local foci = GetMouseFoci()
                if DoesAncestryIncludeAny(menu, foci) then return end
                if btn and DoesAncestryIncludeAny(btn, foci) then return end
            elseif GetMouseFocus and not GetMouseFoci then
                local focus = GetMouseFocus()
                if focus and (focus == menu or focus == btn or (focus.IsDescendantOf and (focus:IsDescendantOf(menu) or focus:IsDescendantOf(btn)))) then
                    return
                end
            end
            menu:Hide()
            if activeDropdown == menu then
                activeDropdown = nil
            end
        end
    end

    menu:SetScript("OnShow", function(self)
        if not mouseDownRegistered and sfui.events and sfui.events.RegisterEvent then
            mouseDownRegistered = true
            sfui.events.RegisterEvent("GLOBAL_MOUSE_DOWN", onGlobalMouseDown)
        end
        if sfui.theme and sfui.theme.ApplyDropdownStyle then
            sfui.theme.ApplyDropdownStyle(btn)
        end
        if not (sfui.theme and sfui.theme.IsAuctionHouseButtonActive and sfui.theme.IsAuctionHouseButtonActive()) then
            if btn._sfuiCamelotBg and btn._sfuiCamelotBg:IsShown() then
                btn._sfuiCamelotBg:SetAtlas(btn._sfuiAtlasPressed or "common-dropdown-c-button-pressed-1")
            else
                local purple = (sfui.config and sfui.config.colors and sfui.config.colors.purple) or { 0.4, 0, 1 }
                btn:SetBackdropBorderColor(purple[1], purple[2], purple[3], 1)
            end
        end
    end)

    menu:SetScript("OnHide", function(self)
        if mouseDownRegistered and sfui.events and sfui.events.UnregisterEvent then
            sfui.events.UnregisterEvent("GLOBAL_MOUSE_DOWN", onGlobalMouseDown)
        end
        mouseDownRegistered = false
        if activeDropdown == self then
            activeDropdown = nil
        end
        if sfui.theme and sfui.theme.ApplyDropdownStyle then
            sfui.theme.ApplyDropdownStyle(btn)
        end
        if not (sfui.theme and sfui.theme.IsAuctionHouseButtonActive and sfui.theme.IsAuctionHouseButtonActive()) then
            if btn._sfuiCamelotBg and btn._sfuiCamelotBg:IsShown() then
                btn._sfuiCamelotBg:SetAtlas(btn:IsMouseOver() and (btn._sfuiAtlasHover or "common-dropdown-c-button-hover-1") or (btn._sfuiAtlasNormal or "common-dropdown-c-button"))
                local sfs = btn:GetFontString()
                if sfs then
                    if btn:IsMouseOver() then
                        sfs:SetTextColor(1.0, 0.95, 0.70, 1.0)
                    else
                        local p = sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()
                        local col = (p and p.tabNormal) or { 0.95, 0.85, 0.55, 1 }
                        sfs:SetTextColor(col[1], col[2], col[3], 1)
                    end
                end
            else
                if btn and btn.SetBackdropBorderColor then
                    btn:SetBackdropBorderColor(0, 0, 0, 1)
                end
            end
        end
    end)

    local function getOptionList()
        if type(options) == "function" then
            return options() or {}
        end
        return options or {}
    end

    local function updateMenuLayout()
        local curOptions = getOptionList()
        local numOptions = #curOptions
        local maxW = menuWidth or (width and width > 40 and width) or 140

        if not menuWidth then
            for _, opt in ipairs(curOptions) do
                local txt = opt.text or opt.label
                if txt then
                    local clean = sfui.common.strip_colors(txt)
                    local textWidth = #clean * 7 + 28
                    if opt.hasDelete then textWidth = textWidth + 24 end
                    if opt.isToggle or opt.checked ~= nil then textWidth = textWidth + 28 end
                    if textWidth > maxW then maxW = textWidth end
                end
            end
        end

        local visibleCount = math.min(numOptions, MAX_VISIBLE_ROWS)
        local totalH = PADDING + (visibleCount * ROW_HEIGHT) + PADDING
        menu:SetSize(maxW, math.max(totalH, 24))

        menu:ClearAllPoints()
        local btnRight = btn:GetRight() or 0
        local btnBottom = btn:GetBottom() or 0
        local screenW = UIParent:GetWidth() or 1000

        local point = "TOPLEFT"
        local relPoint = "BOTTOMLEFT"
        local yOffset = -2

        if btnBottom < (totalH + 20) then
            point = "BOTTOMLEFT"
            relPoint = "TOPLEFT"
            yOffset = 2
        end

        local xOffset = 0
        if (width and width <= 40) or (btnRight + maxW > screenW - 20) or (btnRight > screenW * 0.6) then
            if point == "TOPLEFT" then
                point = "TOPRIGHT"
                relPoint = "BOTTOMRIGHT"
            else
                point = "BOTTOMRIGHT"
                relPoint = "TOPRIGHT"
            end
        end

        menu:SetPoint(point, btn, relPoint, xOffset, yOffset)
    end

    local fillOptions -- forward declaration

    -- Single shared onWheel handler across all rows, buttons, and scrollbar
    local function onWheel(self, delta)
        local curOpts = getOptionList()
        local num = #curOpts
        local vis = math.min(num, MAX_VISIBLE_ROWS)
        local maxOff = math.max(0, num - vis)
        if maxOff <= 0 then return end
        if delta > 0 then
            menu.scrollOffset = math.max(0, menu.scrollOffset - 2)
        else
            menu.scrollOffset = math.min(maxOff, menu.scrollOffset + 2)
        end
        fillOptions()
    end

    local function createRow(index)
        local row = CreateFrame("Frame", nil, menu)
        row:SetHeight(ROW_HEIGHT)
        row.isDropdownOption = true
        row.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent

        -- 1. Main row button (Label / Click Area)
        local rowBtn = CreateFrame("Button", nil, row)
        rowBtn.isDropdownOption = true
        rowBtn.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
        rowBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        rowBtn:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
        rowBtn:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.08)

        local hlFont = (sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall"
        local check = rowBtn:CreateFontString(nil, "OVERLAY", hlFont)
        check:SetPoint("LEFT", rowBtn, "LEFT", 4, 0)
        sfui.common.apply_font(check, 11, fontFile)
        check:SetText("|cffffcc00>|r")
        check:Hide()

        local label = rowBtn:CreateFontString(nil, "OVERLAY", hlFont)
        label:SetPoint("LEFT", rowBtn, "LEFT", 4, 0)
        label:SetPoint("RIGHT", rowBtn, "RIGHT", -4, 0)
        sfui.common.apply_font(label, 11, fontFile)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)

        row.rowBtn = rowBtn
        row.check = check
        row.label = label
        row.textString = label -- backward compatibility

        -- 2. Delete button [X]
        local delBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
        delBtn.isDropdownOption = true
        delBtn.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
        delBtn:SetSize(18, 16)
        delBtn:RegisterForClicks("LeftButtonUp")
        delBtn:SetNormalFontObject(hlFont)
        delBtn:SetText("|cffff4444x|r")
        local delFs = delBtn:GetFontString()
        if delFs then sfui.common.apply_font(delFs, 10, fontFile) end
        delBtn:SetBackdrop(FLAT_BACKDROP)
        delBtn:SetBackdropColor(0.12, 0.12, 0.12, 0.95)
        delBtn:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
        delBtn:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(1, 0.3, 0.3, 1)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("delete from list", 1, 0.3, 0.3)
                GameTooltip:Show()
            end
        end)
        delBtn:SetScript("OnLeave", function(self)
            self:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
            if GameTooltip then GameTooltip:Hide() end
        end)
        delBtn:Hide()
        row.delBtn = delBtn
        row.xBtn = delBtn -- backward compatibility

        -- 3. Toggle button [V] / [H]
        local tglBtn = CreateFrame("Button", nil, row, "BackdropTemplate")
        tglBtn.isDropdownOption = true
        tglBtn.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
        tglBtn:SetSize(22, 16)
        tglBtn:RegisterForClicks("LeftButtonUp")
        tglBtn:SetNormalFontObject((sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall")
        local tglFs = tglBtn:GetFontString()
        if tglFs then sfui.common.apply_font(tglFs, 10, fontFile) end
        tglBtn:SetBackdrop(FLAT_BACKDROP)
        tglBtn:SetBackdropColor(0.12, 0.12, 0.12, 0.95)
        tglBtn:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
        tglBtn:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(0.8, 0.8, 0.8, 1)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText("toggle visibility", 1, 1, 1)
                GameTooltip:Show()
            end
        end)
        tglBtn:SetScript("OnLeave", function(self)
            self:SetBackdropBorderColor(0.3, 0.3, 0.3, 1)
            if GameTooltip then GameTooltip:Hide() end
        end)
        tglBtn:Hide()
        row.tglBtn = tglBtn
        row.hBtn = tglBtn -- backward compatibility

        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", onWheel)
        rowBtn:EnableMouseWheel(true)
        rowBtn:SetScript("OnMouseWheel", onWheel)
        delBtn:EnableMouseWheel(true)
        delBtn:SetScript("OnMouseWheel", onWheel)
        tglBtn:EnableMouseWheel(true)
        tglBtn:SetScript("OnMouseWheel", onWheel)

        menu.rows[index] = row
        return row
    end

    fillOptions = function()
        local curOptions = getOptionList()
        local numOptions = #curOptions
        local visibleCount = math.min(numOptions, MAX_VISIBLE_ROWS)
        local maxOffset = math.max(0, numOptions - visibleCount)

        if menu.scrollOffset > maxOffset then menu.scrollOffset = maxOffset end
        if menu.scrollOffset < 0 then menu.scrollOffset = 0 end

        local hasScroll = numOptions > visibleCount
        local menuW = menu:GetWidth()
        if not menuW or menuW < 20 then
            menuW = menuWidth or (width and width > 40 and width) or 140
        end

        for _, r in ipairs(menu.rows) do
            r:Hide()
            r.delBtn:Hide()
            r.delBtn:SetScript("OnClick", nil)
            r.tglBtn:Hide()
            r.tglBtn:SetScript("OnClick", nil)
            r.check:Hide()
            r.rowBtn:SetScript("OnClick", nil)
        end

        local y = -PADDING
        for i = 1, visibleCount do
            local optIndex = menu.scrollOffset + i
            local opt = curOptions[optIndex]
            if not opt then break end

            local row = menu.rows[i] or createRow(i)
            local rowW = menuW - (hasScroll and 16 or 8)

            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, y)
            row:SetSize(rowW, ROW_HEIGHT)
            row:SetFrameLevel(menu:GetFrameLevel() + 5)
            row.rowBtn:SetFrameLevel(row:GetFrameLevel() + 2)
            row.tglBtn:SetFrameLevel(row:GetFrameLevel() + 4)
            row.delBtn:SetFrameLevel(row:GetFrameLevel() + 4)
            row.fillOptions = fillOptions

            local displayText = opt.text or opt.label or tostring(opt.value ~= nil and opt.value or "")

            -- Layout hitboxes with ZERO overlap
            local rightOffset = 0
            if opt.hasDelete then
                row.delBtn:ClearAllPoints()
                row.delBtn:SetPoint("RIGHT", row, "RIGHT", -2, 0)
                row.delBtn:Show()
                row.delBtn:SetScript("OnClick", function()
                    menu:Hide()
                    if opt.onDelete then
                        opt.onDelete(opt)
                    end
                end)
                rightOffset = rightOffset + 22
            else
                row.delBtn:Hide()
            end

            local isToggle = (opt.isToggle or opt.checked ~= nil)
            if isToggle then
                row.tglBtn:ClearAllPoints()
                if opt.hasDelete then
                    row.tglBtn:SetPoint("RIGHT", row.delBtn, "LEFT", -3, 0)
                else
                    row.tglBtn:SetPoint("RIGHT", row, "RIGHT", -2, 0)
                end
                row.tglBtn:Show()
                if opt.checked then
                    row.tglBtn:SetText("|cff00ff00v|r")
                else
                    row.tglBtn:SetText("|cffff4444h|r")
                end
                rightOffset = rightOffset + 26
            else
                row.tglBtn:Hide()
            end

            -- rowBtn covers remaining width
            row.rowBtn:ClearAllPoints()
            row.rowBtn:SetPoint("TOPLEFT", row, 0, 0)
            row.rowBtn:SetPoint("BOTTOMRIGHT", row, -rightOffset, 0)

            local isSelected = (currentValue ~= nil and (opt.value == currentValue or opt.text == currentValue or opt.label == currentValue))

            row.label:ClearAllPoints()
            if isSelected and not isToggle then
                row.check:Show()
                row.label:SetPoint("LEFT", row.rowBtn, "LEFT", 16, 0)
                row.label:SetPoint("RIGHT", row.rowBtn, "RIGHT", -4, 0)
                row.label:SetTextColor(1, 0.82, 0)
            else
                row.check:Hide()
                row.label:SetPoint("LEFT", row.rowBtn, "LEFT", 4, 0)
                row.label:SetPoint("RIGHT", row.rowBtn, "RIGHT", -4, 0)
                row.label:SetTextColor(1, 1, 1)
            end
            row.label:SetText(displayText)

            row.rowBtn:SetScript("OnEnter", function()
                if row.label then row.label:SetTextColor(1, 0.82, 0) end
            end)
            row.rowBtn:SetScript("OnLeave", function()
                if row.label then
                    if isSelected and not isToggle then
                        row.label:SetTextColor(1, 0.82, 0)
                    else
                        row.label:SetTextColor(1, 1, 1)
                    end
                end
            end)

            -- Click behavior
            if isToggle then
                local function doToggle()
                    if opt.onToggle then
                        opt.onToggle(opt)
                    elseif opt.onClick then
                        opt.onClick(opt)
                    end
                    fillOptions()
                end
                row.rowBtn:SetScript("OnClick", doToggle)
                row.tglBtn:SetScript("OnClick", doToggle)
            else
                row.rowBtn:SetScript("OnClick", function()
                    local val = opt.value ~= nil and opt.value or (opt.text or opt.label)
                    currentValue = val
                    if not fixedText then
                        btn:SetText(displayText)
                        local btnFs = btn:GetFontString()
                        if btnFs then btnFs:SetText(displayText) end
                    end
                    if opt.onClick then
                        opt.onClick(opt)
                    end
                    if onSelectFunc then
                        local ok, err = pcall(onSelectFunc, val)
                        if not ok then
                            print("|cffff0000[sfui dropdown error]|r", err)
                        end
                    end
                    if not opt.keepOpen then
                        menu:Hide()
                    else
                        fillOptions()
                    end
                end)
            end

            -- Legacy hook for onRender if defined
            if opt.onRender then
                opt.onRender(row, opt)
            end

            row:Show()
            y = y - ROW_HEIGHT
        end

        -- Scrollbar
        if hasScroll then
            if not menu.scrollBar then
                local bar = CreateFrame("Frame", nil, menu, "BackdropTemplate")
                bar.isDropdownOption = true
                bar.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
                bar:SetWidth(4)
                bar:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -2, -PADDING)
                bar:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -2, PADDING)
                bar:SetBackdrop(BG_ONLY_BACKDROP)
                bar:SetBackdropColor(0.2, 0.2, 0.2, 0.5)

                local thumb = bar:CreateTexture(nil, "OVERLAY")
                thumb:SetColorTexture(0.5, 0.5, 0.5, 0.8)
                bar.thumb = thumb

                bar:EnableMouseWheel(true)
                bar:SetScript("OnMouseWheel", onWheel)

                menu.scrollBar = bar
            end

            menu.scrollBar:Show()
            local trackH = (visibleCount * ROW_HEIGHT)
            local thumbH = math.max(12, math.floor(trackH * (visibleCount / numOptions)))
            local thumbY = -(trackH - thumbH) * (menu.scrollOffset / maxOffset)
            menu.scrollBar.thumb:ClearAllPoints()
            menu.scrollBar.thumb:SetPoint("TOPLEFT", menu.scrollBar, "TOPLEFT", 0, thumbY)
            menu.scrollBar.thumb:SetSize(4, thumbH)
        else
            if menu.scrollBar then
                menu.scrollBar:Hide()
            end
        end
    end

    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", onWheel)

    btn:SetScript("OnClick", function()
        if menu:IsShown() then
            menu:Hide()
            activeDropdown = nil
        else
            if activeDropdown and activeDropdown ~= menu then
                activeDropdown:Hide()
            end
            if activeTextureMenu and activeTextureMenu:IsShown() then
                activeTextureMenu:Hide()
            end

            local curOpts = getOptionList()
            local num = #curOpts
            local vis = math.min(num, MAX_VISIBLE_ROWS)
            local maxOff = math.max(0, num - vis)

            local selIdx = nil
            for idx, opt in ipairs(curOpts) do
                if opt.value == currentValue or (currentValue ~= nil and (opt.text == currentValue or opt.label == currentValue)) then
                    selIdx = idx
                    break
                end
            end
            if selIdx and selIdx > vis then
                menu.scrollOffset = math.min(maxOff, selIdx - math.floor(vis / 2))
            else
                menu.scrollOffset = 0
            end

            updateMenuLayout()
            menu:Show()
            fillOptions()
            activeDropdown = menu
        end
    end)

    function btn:SetSelectedValue(val)
        currentValue = val
        local opts = getOptionList()
        local found = false
        for _, opt in ipairs(opts) do
            if opt.value == val or opt.text == val or opt.label == val then
                currentValue = opt.value
                if not fixedText then
                    local text = opt.text or opt.label or tostring(val)
                    btn:SetText(text)
                    local btnFs = btn:GetFontString()
                    if btnFs then btnFs:SetText(text) end
                end
                found = true
                break
            end
        end
        if not found and not fixedText and val ~= nil then
            btn:SetText(tostring(val))
            local btnFs = btn:GetFontString()
            if btnFs then btnFs:SetText(tostring(val)) end
        end
    end

    function btn:GetSelectedValue()
        return currentValue
    end

    function btn:SetOptions(newOptions, newVal)
        options = newOptions
        if newVal ~= nil then
            self:SetSelectedValue(newVal)
        elseif currentValue ~= nil then
            self:SetSelectedValue(currentValue)
        end
        if menu:IsShown() then
            updateMenuLayout()
            fillOptions()
        end
    end

    btn:HookScript("OnHide", function()
        if menu:IsShown() then
            menu:Hide()
            if activeDropdown == menu then activeDropdown = nil end
        end
    end)

    if parent and parent.HookScript then
        parent:HookScript("OnHide", function()
            if menu:IsShown() then
                menu:Hide()
                if activeDropdown == menu then activeDropdown = nil end
            end
        end)
    end

    return btn
end
sfui.common.create_dropdown = sfui.widgets.create_dropdown

-- ─────────────────────────────────────────────────────────────────────────────
--  Texture Selection Dropdown (ElvUI / SharedMedia Style)
-- ─────────────────────────────────────────────────────────────────────────────
local resolve_statusbar_texture = sfui.widgets.resolve_statusbar_texture


local function get_all_statusbar_textures()
    local list = {}
    local seen = {}
    local LSM = _G.LibStub and _G.LibStub("LibSharedMedia-3.0", true)

    if LSM then
        local lsmList = LSM:List("statusbar")
        if lsmList then
            for _, name in ipairs(lsmList) do
                if not seen[name] then
                    seen[name] = true
                    table.insert(list, name)
                end
            end
        else
            local hash = LSM:HashTable("statusbar")
            if hash then
                for name, _ in pairs(hash) do
                    if not seen[name] then
                        seen[name] = true
                        table.insert(list, name)
                    end
                end
            end
        end
    end

    if sfui.config.blizzard_bar_textures then
        for name, path in pairs(sfui.config.blizzard_bar_textures) do
            if not seen[name] then
                local isAtlas = type(path) == "string" and not path:find("^[iI]nterface[/\\]")
                local isValid = false
                if isAtlas then
                    isValid = (_G.C_Texture and _G.C_Texture.GetAtlasInfo and _G.C_Texture.GetAtlasInfo(path)) ~= nil
                elseif type(path) == "number" then
                    isValid = true
                elseif _G.C_UIFileAsset and _G.C_UIFileAsset.IsKnownFile then
                    isValid = _G.C_UIFileAsset.IsKnownFile(path)
                else
                    isValid = true
                end
                if isValid then
                    seen[name] = true
                    table.insert(list, name)
                end
            end
        end
    end

    table.sort(list, function(a, b)
        return string.upper(a) < string.upper(b)
    end)

    return list
end

function sfui.widgets.create_texture_dropdown(parent, width, onSelectFunc, initialValue, labelText)
    width = width or 200
    local ROW_HEIGHT = 20
    local MAX_VISIBLE = 12
    local PADDING = 4
    local SCROLL_WIDTH = 8
    local currentValue = initialValue or "Flat"

    -- Container frame (holds label + dropdown button)
    local container = CreateFrame("Frame", nil, parent)
    local hasLabel = (labelText and labelText ~= "")
    container:SetSize(width, hasLabel and 44 or 22)

    local btn = CreateFrame("Button", nil, container, "BackdropTemplate")
    btn.isDropdownButton = true
    btn.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetSize(width, 22)
    btn:SetBackdrop(FLAT_BACKDROP)
    btn:SetBackdropColor(0.12, 0.12, 0.12, 0.95)
    btn:SetBackdropBorderColor(0, 0, 0, 1)

    if hasLabel then
        local label = container:CreateFontString(nil, "OVERLAY")
        label:SetFontObject(sfui.config and sfui.config.font or "SfuiFontNormal")
        label:SetTextColor(1, 0.82, 0, 1) -- Golden yellow matching ElvUI
        label:SetPoint("TOPLEFT", container, "TOPLEFT", 0, 0)
        label:SetText(labelText)
        container.label = label
        btn:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -4)
    else
        btn:SetAllPoints(container)
    end
    container.btn = btn

    -- Texture preview bar on the closed button
    local btnBar = btn:CreateTexture(nil, "BACKGROUND")
    btnBar:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    btnBar:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    btnBar:SetAlpha(0.35)
    btn.bar = btnBar

    -- Selected texture text
    local hlFont = (sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall"
    local btnText = btn:CreateFontString(nil, "OVERLAY")
    btnText:SetFontObject(hlFont)
    local _, fontSize = btnText:GetFont()
    sfui.common.apply_font(btnText, fontSize)
    btnText:SetPoint("LEFT", btn, "LEFT", 8, 0)
    btnText:SetPoint("RIGHT", btn, "RIGHT", -22, 0)
    btnText:SetJustifyH("LEFT")
    btnText:SetTextColor(1, 1, 1, 1)
    btn.text = btnText

    -- Down-arrow indicator
    local arrow = btn:CreateFontString(nil, "OVERLAY", hlFont)
    arrow:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
    arrow:SetText("|cffffcc00▼|r")
    btn.arrow = arrow

    -- Highlight on hover
    btn:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
    local btnHl = btn:GetHighlightTexture()
    btnHl:SetVertexColor(1, 1, 1, 0.15)

    local function setTexturePreview(tex, path)
        if not tex then return end
        if type(path) == "string" and _G.C_Texture and _G.C_Texture.GetAtlasInfo and _G.C_Texture.GetAtlasInfo(path) then
            tex:SetAtlas(path, false)
        else
            tex:SetTexCoord(0, 1, 0, 1)
            tex:SetTexture(path)
        end
    end

    local function updateButtonDisplay(val)
        currentValue = val
        btnText:SetText(tostring(val or "Flat"))
        local path = resolve_statusbar_texture(val)
        setTexturePreview(btnBar, path)
    end
    updateButtonDisplay(currentValue)

    -- Floating dropdown menu frame
    local menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    menu.dropdownButton = btn
    menu.isDropdownMenu = true
    menu.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
    menu:SetFrameStrata("TOOLTIP")
    menu:SetFrameLevel(250)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    menu:SetBackdrop(FLAT_BACKDROP)
    menu:SetBackdropColor(0.10, 0.10, 0.10, 0.98)
    menu:SetBackdropBorderColor(0, 0, 0, 1)
    menu:Hide()

    local texMouseDownRegistered = false
    local function onTexGlobalMouseDown(_, mouseButton)
        if mouseButton == "LeftButton" or mouseButton == "RightButton" then
            if not menu:IsShown() then return end
            if menu:IsMouseOver() then return end
            if btn and btn:IsShown() and btn:IsMouseOver() then return end
            if DoesAncestryIncludeAny and GetMouseFoci then
                local foci = GetMouseFoci()
                if DoesAncestryIncludeAny(menu, foci) then return end
                if btn and DoesAncestryIncludeAny(btn, foci) then return end
            end
            menu:Hide()
            if activeTextureMenu == menu then
                activeTextureMenu = nil
            end
        end
    end

    menu:SetScript("OnShow", function()
        if not texMouseDownRegistered and sfui.events and sfui.events.RegisterEvent then
            texMouseDownRegistered = true
            sfui.events.RegisterEvent("GLOBAL_MOUSE_DOWN", onTexGlobalMouseDown)
        end
    end)

    menu.scrollOffset = 0
    menu.rows = {}

    -- Scrollbar track
    local scrollbar = CreateFrame("Frame", nil, menu, "BackdropTemplate")
    scrollbar.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
    scrollbar:SetWidth(SCROLL_WIDTH)
    scrollbar:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -3, -PADDING)
    scrollbar:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -3, PADDING)
    scrollbar:SetBackdrop(FLAT_BACKDROP)
    scrollbar:SetBackdropColor(0.06, 0.06, 0.06, 0.9)
    scrollbar:SetBackdropBorderColor(0, 0, 0, 1)
    scrollbar:EnableMouse(true)
    menu.scrollbar = scrollbar

    -- Scrollbar thumb (bright yellow/gold, matching ElvUI)
    local thumb = CreateFrame("Frame", nil, scrollbar)
    thumb.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
    thumb:SetWidth(SCROLL_WIDTH - 2)
    local thumbTex = thumb:CreateTexture(nil, "OVERLAY")
    thumbTex:SetAllPoints(thumb)
    thumbTex:SetColorTexture(1, 0.82, 0, 1) -- Golden yellow
    thumb:EnableMouse(true)
    scrollbar.thumb = thumb

    local allTextures = {}

    local function updateList()
        local numTextures = #allTextures
        local visibleCount = math.min(numTextures, MAX_VISIBLE)
        local maxOffset = math.max(0, numTextures - visibleCount)

        if menu.scrollOffset > maxOffset then menu.scrollOffset = maxOffset end
        if menu.scrollOffset < 0 then menu.scrollOffset = 0 end

        local hasScroll = numTextures > visibleCount
        if hasScroll then
            scrollbar:Show()
            local trackH = scrollbar:GetHeight()
            if trackH and trackH > 10 then
                local thumbH = math.max(14, math.floor(trackH * (visibleCount / numTextures)))
                local thumbY = -(trackH - thumbH) * (maxOffset > 0 and (menu.scrollOffset / maxOffset) or 0)
                thumb:ClearAllPoints()
                thumb:SetPoint("TOPLEFT", scrollbar, "TOPLEFT", 1, thumbY)
                thumb:SetSize(SCROLL_WIDTH - 2, thumbH)
            end
        else
            scrollbar:Hide()
        end

        local rowWidth = (menu:GetWidth() or width or 200) - (hasScroll and (SCROLL_WIDTH + 8) or 6)

        for i = 1, MAX_VISIBLE do
            local row = menu.rows[i]
            local idx = menu.scrollOffset + i
            local name = allTextures[idx]

            if name and i <= visibleCount then
                row.textureName = name
                row:SetWidth(rowWidth)

                local isSelected = (name == currentValue)
                if isSelected then
                    row.check:Show()
                else
                    row.check:Hide()
                end

                local path = resolve_statusbar_texture(name)
                setTexturePreview(row.bar, path)
                row.text:SetText(name)

                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", menu, "TOPLEFT", 3, -PADDING - ((i - 1) * ROW_HEIGHT))
                row:Show()
            else
                row.textureName = nil
                row:Hide()
            end
        end
    end

    local function onTextureWheel(_, delta)
        local maxOffset = math.max(0, #allTextures - MAX_VISIBLE)
        if maxOffset <= 0 then return end
        if delta > 0 then
            menu.scrollOffset = math.max(0, menu.scrollOffset - 3)
        else
            menu.scrollOffset = math.min(maxOffset, menu.scrollOffset + 3)
        end
        updateList()
    end

    -- Create reusable row frames
    for i = 1, MAX_VISIBLE do
        local row = CreateFrame("Button", nil, menu)
        row.isDropdownOption = true
        row.HandlesGlobalMouseEvent = HandlesGlobalMouseEvent
        row:SetHeight(ROW_HEIGHT)
        row:SetFrameLevel(menu:GetFrameLevel() + 2)
        row:RegisterForClicks("LeftButtonUp")

        local hlFont = (sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall"
        local check = row:CreateFontString(nil, "OVERLAY")
        check:SetFontObject(hlFont)
        check:SetText("|cffffcc00>|r")
        check:SetSize(14, 14)
        check:SetPoint("LEFT", row, "LEFT", 2, 0)
        check:SetJustifyH("CENTER")
        check:Hide()
        row.check = check

        local bar = row:CreateTexture(nil, "ARTWORK")
        bar:SetHeight(16)
        bar:SetPoint("LEFT", check, "RIGHT", 2, 0)
        bar:SetPoint("RIGHT", row, "RIGHT", -2, 0)
        row.bar = bar

        local text = row:CreateFontString(nil, "OVERLAY")
        text:SetFontObject(hlFont)
        local _, fSize = text:GetFont()
        sfui.common.apply_font(text, fSize)
        text:SetWordWrap(false)
        text:SetPoint("LEFT", bar, "LEFT", 4, 0)
        text:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
        text:SetJustifyH("LEFT")
        text:SetTextColor(1, 1, 1, 1)
        row.text = text

        row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
        local rowHl = row:GetHighlightTexture()
        rowHl:SetVertexColor(1, 1, 1, 0.2)

        row:SetScript("OnClick", function()
            if row.textureName then
                local chosen = row.textureName
                updateButtonDisplay(chosen)
                menu:Hide()
                if onSelectFunc then
                    local path = resolve_statusbar_texture(chosen)
                    pcall(onSelectFunc, chosen, path)
                end
            end
        end)

        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", onTextureWheel)

        menu.rows[i] = row
    end

    -- Mousewheel on menu container
    menu:EnableMouseWheel(true)
    menu:SetScript("OnMouseWheel", onTextureWheel)

    -- Thumb dragging logic (attached only during active drag to eliminate idle frame updates)
    local dragStartY = 0
    local dragStartOffset = 0

    local function onDragUpdate()
        local numTextures = #allTextures
        local maxOffset = math.max(0, numTextures - MAX_VISIBLE)
        if maxOffset <= 0 then return end

        local curY = select(2, _G.GetCursorPosition()) / (_G.UIParent:GetEffectiveScale() or 1)
        local dy = dragStartY - curY
        local trackH = scrollbar:GetHeight() - thumb:GetHeight()
        if trackH > 0 then
            local offsetDelta = (dy / trackH) * maxOffset
            local newOffset = math.floor(dragStartOffset + offsetDelta + 0.5)
            menu.scrollOffset = math.max(0, math.min(maxOffset, newOffset))
            updateList()
        end
    end

    local function stopDragging()
        menu:SetScript("OnUpdate", nil)
    end

    thumb:SetScript("OnMouseDown", function(_, mouseBtn)
        if mouseBtn == "LeftButton" then
            dragStartY = select(2, _G.GetCursorPosition()) / (_G.UIParent:GetEffectiveScale() or 1)
            dragStartOffset = menu.scrollOffset
            menu:SetScript("OnUpdate", onDragUpdate)
        end
    end)
    thumb:SetScript("OnMouseUp", stopDragging)

    -- Scrollbar track clicking
    scrollbar:SetScript("OnMouseDown", function(_, mouseBtn)
        if mouseBtn ~= "LeftButton" then return end
        local curY = select(2, _G.GetCursorPosition()) / (_G.UIParent:GetEffectiveScale() or 1)
        local thumbTop = thumb:GetTop() or 0
        local thumbBottom = thumb:GetBottom() or 0
        local maxOffset = math.max(0, #allTextures - MAX_VISIBLE)
        if maxOffset <= 0 then return end

        if curY > thumbTop then
            menu.scrollOffset = math.max(0, menu.scrollOffset - MAX_VISIBLE)
        elseif curY < thumbBottom then
            menu.scrollOffset = math.min(maxOffset, menu.scrollOffset + MAX_VISIBLE)
        end
        updateList()
    end)

    menu:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        if texMouseDownRegistered and sfui.events and sfui.events.UnregisterEvent then
            sfui.events.UnregisterEvent("GLOBAL_MOUSE_DOWN", onTexGlobalMouseDown)
        end
        texMouseDownRegistered = false
        if activeTextureMenu == self then
            activeTextureMenu = nil
        end
    end)

    -- Button toggle
    btn:SetScript("OnClick", function()
        if menu:IsShown() then
            menu:Hide()
            activeTextureMenu = nil
        else
            if activeTextureMenu and activeTextureMenu ~= menu then
                activeTextureMenu:Hide()
            end
            if activeDropdown then
                activeDropdown:Hide()
            end

            allTextures = get_all_statusbar_textures()
            local numTextures = #allTextures
            local visibleCount = math.min(numTextures, MAX_VISIBLE)
            local totalH = PADDING * 2 + (visibleCount * ROW_HEIGHT)
            local menuW = math.max(width or 200, 200)

            menu:SetSize(menuW, totalH)

            -- Scroll to selected item so it is immediately in view
            local selIdx = nil
            for idx, name in ipairs(allTextures) do
                if name == currentValue then
                    selIdx = idx
                    break
                end
            end
            local maxOffset = math.max(0, numTextures - visibleCount)
            if selIdx and selIdx > visibleCount then
                menu.scrollOffset = math.min(maxOffset, selIdx - math.floor(visibleCount / 2))
            else
                menu.scrollOffset = 0
            end

            menu:ClearAllPoints()
            local btnBottom = btn:GetBottom() or 0
            if btnBottom < (totalH + 20) then
                -- Open above
                menu:SetPoint("BOTTOMLEFT", btn, "TOPLEFT", 0, 2)
            else
                -- Open below
                menu:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2)
            end

            menu:Show()
            updateList()
            activeTextureMenu = menu
        end
    end)

    function container:SetSelectedTexture(val)
        updateButtonDisplay(val)
    end

    if parent and parent.HookScript then
        parent:HookScript("OnHide", function()
            if menu:IsShown() then
                menu:Hide()
            end
        end)
    end

    return container
end

sfui.common.create_texture_dropdown = sfui.widgets.create_texture_dropdown


