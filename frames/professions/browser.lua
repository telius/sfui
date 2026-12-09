local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.recipes = sfui.recipes or {}
sfui.recipes.browser = sfui.recipes.browser or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/professions/browser.lua
--  Native Recipe Catalog & Source Browser (Camelot / Classic Forever)
--
--  Searchable, filterable browser populated with the character's professions.
--  Rows display: [ Recipe Link ] - Trainer/Vendor - Location (x, y).
--  Clicking any row sets a map waypoint with super-tracking navigation.
--  Shift-clicking any row inserts the recipe hyperlink directly into chat.
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

local B                      = sfui.recipes.browser
local common                 = sfui.common
local theme                  = sfui.theme
local GameTooltip            = sfui.common.get_tooltip()
local set_square_icon_coords = sfui.widgets.set_square_icon_coords

--- Dynamically refresh profession tabs based only on character's learned professions
function B.UpdateProfessionTabs()
    local ui = B.ui
    if not ui.profRow then return end
    B.playerProfessions = B.GetPlayerProfessionsList()

    -- Hide all existing tab frames
    for _, btn in pairs(ui.profButtons) do
        btn:Hide()
    end

    -- If character has not learned any crafting professions, do not inject all skills as filter buttons
    if #B.playerProfessions == 0 then
        -- Check if an external action explicitly requested a single profession to inspect (e.g. from vendor or chat link)
        if B.selectedSkillID and B.ALL_PROFESSIONS then
            for _, p in ipairs(B.ALL_PROFESSIONS) do
                if p.skillID == B.selectedSkillID then
                    table.insert(B.playerProfessions, {
                        skillID = p.skillID,
                        name    = p.name,
                        rank    = 0,
                        maxRank = 0,
                        icon    = p.icon,
                    })
                    break
                end
            end
        end
    end

    if #B.playerProfessions == 0 then
        B.selectedSkillID = nil
        B.activeSpecFilter = nil
        B.activeCategoryFilter = nil
        if B.UpdateSpecButtons then B.UpdateSpecButtons() end
        B.RebuildFilteredList()
        B.ResetScroll()
        B.UpdateList()
        if ui.emptyStateText then
            ui.emptyStateText:SetText("no learned crafting professions")
            ui.emptyStateText:Show()
        end
        return
    end

    -- Verify selectedSkillID belongs to this character or was explicitly requested
    local valid = false
    for _, p in ipairs(B.playerProfessions) do
        if p.skillID == B.selectedSkillID then
            valid = true
            break
        end
    end
    if not valid and B.selectedSkillID and B.ALL_PROFESSIONS then
        for _, p in ipairs(B.ALL_PROFESSIONS) do
            if p.skillID == B.selectedSkillID then
                valid = true
                table.insert(B.playerProfessions, {
                    skillID = p.skillID,
                    name    = p.name,
                    rank    = 0,
                    maxRank = 0,
                    icon    = p.icon,
                })
                break
            end
        end
    end
    if not valid then
        B.selectedSkillID = B.playerProfessions[1] and B.playerProfessions[1].skillID
        B.activeSpecFilter = nil
        B.activeCategoryFilter = nil
    end

    local maxAvailW = (ui.profRow:GetWidth() and ui.profRow:GetWidth() > 300 and (ui.profRow:GetWidth() - 240)) or 560
    local totalEstimatedW = 0
    for _, p in ipairs(B.playerProfessions) do
        local txt = ((p.maxRank or 0) > 0) and string.format("%s (%d/%d)", p.name:lower(), p.rank or 0, p.maxRank or 0) or
        p.name:lower()
        totalEstimatedW = totalEstimatedW + (#txt * 7 + 18) + 6
    end
    local useCompact = (totalEstimatedW > maxAvailW)

    local prevBtn = nil
    for i, p in ipairs(B.playerProfessions) do
        local btn = ui.profButtons[i]
        if not btn then
            btn = CreateFrame("Button", nil, ui.profRow, "BackdropTemplate")
            btn:SetHeight(22)
            local fs = btn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
            fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
            fs:SetWordWrap(false)
            btn.fs = fs
            if btn.SetFontString then btn:SetFontString(fs) end
            ui.profButtons[i] = btn
        end

        local isSelected = (p.skillID == B.selectedSkillID)
        local tabLabel
        if not useCompact and (p.maxRank or 0) > 0 then
            tabLabel = string.format("%s (%d/%d)", p.name:lower(), p.rank or 0, p.maxRank or 0)
        else
            tabLabel = p.name:lower()
        end
        btn.fs:SetWordWrap(false)
        btn.fs:SetText(tabLabel)
        btn:SetWidth(btn.fs:GetStringWidth() + 18)

        if theme and theme.ApplyTabStyle then
            theme.ApplyTabStyle(btn, isSelected)
        else
            common.apply_flat_backdrop(btn, isSelected and { 0.25, 0.20, 0.06, 0.85 } or { 0.08, 0.08, 0.10, 0.50 },
                isSelected and { 1, 0.82, 0, 0.85 } or { 0.20, 0.20, 0.24, 0.50 })
            btn.fs:SetTextColor(isSelected and 1 or 0.66, isSelected and 0.82 or 0.66, isSelected and 0 or 0.66, 1)
        end

        btn:ClearAllPoints()
        if not prevBtn then
            btn:SetPoint("LEFT", ui.profRow, "LEFT", 4, 0)
        else
            btn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
        end
        prevBtn = btn
        btn.skillID = p.skillID
        btn.profData = p
        btn:Show()

        btn:SetScript("OnEnter", function(self)
            if GameTooltip and self.profData then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:ClearLines()
                GameTooltip:AddLine(self.profData.name:lower(), 1, 0.82, 0)
                if (self.profData.maxRank or 0) > 0 then
                    GameTooltip:AddLine(
                    string.format("rank: %d / %d", self.profData.rank or 0, self.profData.maxRank or 0), 1, 1, 1)
                end
                GameTooltip:Show()
            end
        end)
        btn:SetScript("OnLeave", function()
            if GameTooltip and GameTooltip:IsShown() then
                GameTooltip:Hide()
            end
        end)

        btn:SetScript("OnClick", function()
            B.selectedSkillID = p.skillID
            B.activeSpecFilter = nil
            B.activeCategoryFilter = nil
            B.UpdateProfessionTabs()
            if B.UpdateSpecButtons then B.UpdateSpecButtons() end
            B.RebuildFilteredList()
            B.ResetScroll()
            B.UpdateList()
        end)
    end
end

--- Update state filter buttons (unlearned, all, learned)
function B.UpdateStateButtons()
    local ui = B.ui
    for sKey, b in pairs(ui.stateButtons) do
        local isSelected = (sKey == B.filterState)
        if theme and theme.ApplyTabStyle then
            theme.ApplyTabStyle(b, isSelected)
        else
            if isSelected then
                b:SetBackdropColor(0.25, 0.20, 0.06, 0.90)
                b:SetBackdropBorderColor(1, 0.82, 0, 0.90)
                b.fs:SetTextColor(1, 0.82, 0, 1)
            else
                b:SetBackdropColor(0.08, 0.08, 0.10, 0.60)
                b:SetBackdropBorderColor(0.20, 0.20, 0.24, 0.60)
                b.fs:SetTextColor(0.66, 0.66, 0.66, 1)
            end
        end
    end
end

--- Update events filter button appearance
function B.UpdateEventsButton()
    local eb = B.ui.eventsButton
    if not eb then return end
    eb.fs:SetText(B.showEventRecipes and "events: show" or "events: hide")
    if theme and theme.ApplyTabStyle then
        theme.ApplyTabStyle(eb, B.showEventRecipes)
    else
        if B.showEventRecipes then
            eb:SetBackdropColor(0.25, 0.20, 0.06, 0.90)
            eb:SetBackdropBorderColor(1, 0.82, 0, 0.90)
            eb.fs:SetTextColor(1, 0.82, 0, 1)
        else
            eb:SetBackdropColor(0.08, 0.08, 0.10, 0.60)
            eb:SetBackdropBorderColor(0.20, 0.20, 0.24, 0.60)
            eb.fs:SetTextColor(0.55, 0.55, 0.55, 1)
        end
    end
end

--- Update current zone filter button appearance
function B.UpdateZoneButton()
    local zb = B.ui.zoneButton
    if not zb then return end
    zb.fs:SetText(B.showCurrentZoneOnly and "zone: current" or "zone: all")
    if theme and theme.ApplyTabStyle then
        theme.ApplyTabStyle(zb, B.showCurrentZoneOnly)
    else
        if B.showCurrentZoneOnly then
            zb:SetBackdropColor(0.25, 0.20, 0.06, 0.90)
            zb:SetBackdropBorderColor(1, 0.82, 0, 0.90)
            zb.fs:SetTextColor(1, 0.82, 0, 1)
        else
            zb:SetBackdropColor(0.08, 0.08, 0.10, 0.60)
            zb:SetBackdropBorderColor(0.20, 0.20, 0.24, 0.60)
            zb.fs:SetTextColor(0.55, 0.55, 0.55, 1)
        end
    end
end

--- Update source filter buttons appearance
function B.UpdateSourceButtons()
    local ui = B.ui
    for _, item in ipairs(B.SOURCE_FILTERS) do
        local b = ui.sourceButtons[item.key]
        if b then
            local isSelected = (B.sourceFilters[item.key] == true)
            if theme and theme.ApplyTabStyle then
                theme.ApplyTabStyle(b, isSelected)
            else
                if isSelected then
                    b:SetBackdropColor(0.25, 0.20, 0.06, 0.90)
                    b:SetBackdropBorderColor(1, 0.82, 0, 0.90)
                    b.fs:SetTextColor(1, 0.82, 0, 1)
                else
                    b:SetBackdropColor(0.08, 0.08, 0.10, 0.60)
                    b:SetBackdropBorderColor(0.20, 0.20, 0.24, 0.60)
                    b.fs:SetTextColor(0.66, 0.66, 0.66, 1)
                end
            end
        end
    end
end

--- Update specialization buttons and category filter pills
function B.UpdateSpecButtons()
    local ui = B.ui
    if not ui.specRow then return end

    for _, b in ipairs(ui.specButtons) do
        b:Hide()
    end
    for _, b in ipairs(ui.categoryButtons) do
        b:Hide()
    end
    if ui.catDivider then
        ui.catDivider:Hide()
    end

    local specs = B.GetSpecsForProfession(B.selectedSkillID)
    local cats = B.PROFESSION_CATEGORIES[B.selectedSkillID]
    local prevBtn = nil

    -- 1. Render Specialization Buttons
    if specs and #specs > 0 then
        ui.specLabel:SetText("|cffaaaaaaspec:|r")
        ui.specLabel:Show()

        local btnDefs = {
            { key = nil,       label = "all specs", isAll = true },
            { key = "general", label = "general" },
        }
        for _, item in ipairs(specs) do
            local isKnown = B.PlayerHasSpec(item.key)
            local displayLabel = isKnown and (item.label .. " *") or item.label
            table.insert(btnDefs, {
                key = item.key,
                label = displayLabel,
                rawLabel = item.label,
                isKnown = isKnown,
            })
        end

        for i, def in ipairs(btnDefs) do
            local btn = ui.specButtons[i]
            if not btn then
                btn = CreateFrame("Button", nil, ui.specRow, "BackdropTemplate")
                btn:SetHeight(20)
                local fs = btn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
                fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
                btn.fs = fs
                if btn.SetFontString then btn:SetFontString(fs) end
                ui.specButtons[i] = btn
            end

            local isSelected = (def.key == B.activeSpecFilter)
            if def.isAll and (B.activeSpecFilter == nil) then
                isSelected = true
            end

            btn.fs:SetText(def.label)
            btn:SetWidth(btn.fs:GetStringWidth() + 14)

            if theme and theme.ApplyTabStyle then
                theme.ApplyTabStyle(btn, isSelected)
            else
                if isSelected then
                    btn:SetBackdropColor(0.25, 0.20, 0.06, 0.90)
                    btn:SetBackdropBorderColor(1, 0.82, 0, 0.90)
                    btn.fs:SetTextColor(1, 0.82, 0, 1)
                else
                    btn:SetBackdropColor(0.08, 0.08, 0.10, 0.60)
                    btn:SetBackdropBorderColor(0.20, 0.20, 0.24, 0.60)
                    btn.fs:SetTextColor(def.isKnown and 0.90 or 0.66, def.isKnown and 0.80 or 0.66,
                        def.isKnown and 0.40 or 0.66, 1)
                end
            end

            btn:ClearAllPoints()
            if not prevBtn then
                btn:SetPoint("LEFT", ui.specLabel, "RIGHT", 6, 0)
            else
                btn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
            end
            prevBtn = btn

            btn:SetScript("OnClick", function()
                if def.isAll then
                    B.activeSpecFilter = nil
                else
                    if B.activeSpecFilter == def.key then
                        B.activeSpecFilter = nil
                    else
                        B.activeSpecFilter = def.key
                    end
                end
                B.UpdateSpecButtons()
                B.RebuildFilteredList()
                B.ResetScroll()
                B.UpdateList()
            end)

            btn:SetScript("OnEnter", function(self)
                if GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    if def.isAll then
                        GameTooltip:AddLine("all specializations", 1, 0.82, 0)
                        GameTooltip:AddLine("show all recipes regardless of specialization requirement.", 0.9, 0.9, 0.9,
                            true)
                    elseif def.key == "general" then
                        GameTooltip:AddLine("general recipes", 1, 0.82, 0)
                        GameTooltip:AddLine("show only base recipes that do not require any specialization.", 0.9, 0.9,
                            0.9, true)
                    else
                        local title = def.rawLabel or def.key
                        if def.isKnown then
                            GameTooltip:AddLine(title .. " |cff40c040(learned)|r", 1, 0.82, 0)
                            GameTooltip:AddLine("this character has learned this specialization.", 0.6, 1, 0.6, true)
                        else
                            GameTooltip:AddLine(title, 1, 0.82, 0)
                        end
                        GameTooltip:AddLine("filter recipes requiring the " .. title .. " specialization.", 0.9, 0.9, 0.9,
                            true)
                        GameTooltip:AddLine("click to toggle filter.", 0.6, 0.8, 1, true)
                    end
                    GameTooltip:Show()
                end
            end)

            btn:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            btn:Show()
        end
    else
        B.activeSpecFilter = nil
    end

    -- 2. Render Sub-Category / Slot Filter Pills
    if cats and #cats > 0 then
        if specs and #specs > 0 then
            ui.catDivider:ClearAllPoints()
            ui.catDivider:SetPoint("LEFT", prevBtn, "RIGHT", 8, 0)
            ui.catDivider:Show()
            prevBtn = ui.catDivider
        else
            ui.specLabel:SetText("|cffaaaaaacategory:|r")
            ui.specLabel:Show()
            prevBtn = ui.specLabel
        end

        for cIdx, cDef in ipairs(cats) do
            local cBtn = ui.categoryButtons[cIdx]
            if not cBtn then
                cBtn = CreateFrame("Button", nil, ui.specRow, "BackdropTemplate")
                cBtn:SetHeight(20)
                local fs = cBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
                fs:SetPoint("CENTER", cBtn, "CENTER", 0, 0)
                cBtn.fs = fs
                if cBtn.SetFontString then cBtn:SetFontString(fs) end
                ui.categoryButtons[cIdx] = cBtn
            end

            local isSelected = (cDef.key == B.activeCategoryFilter)
            if cDef.key == nil and (B.activeCategoryFilter == nil) then
                isSelected = true
            end

            cBtn.fs:SetText(cDef.label)
            cBtn:SetWidth(cBtn.fs:GetStringWidth() + 14)

            if theme and theme.ApplyTabStyle then
                theme.ApplyTabStyle(cBtn, isSelected)
            else
                if isSelected then
                    cBtn:SetBackdropColor(0.25, 0.20, 0.06, 0.90)
                    cBtn:SetBackdropBorderColor(1, 0.82, 0, 0.90)
                    cBtn.fs:SetTextColor(1, 0.82, 0, 1)
                else
                    cBtn:SetBackdropColor(0.08, 0.08, 0.10, 0.60)
                    cBtn:SetBackdropBorderColor(0.20, 0.20, 0.24, 0.60)
                    cBtn.fs:SetTextColor(0.66, 0.66, 0.66, 1)
                end
            end

            cBtn:ClearAllPoints()
            if prevBtn == ui.catDivider then
                cBtn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
            elseif prevBtn == ui.specLabel then
                cBtn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
            else
                cBtn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
            end
            prevBtn = cBtn

            cBtn:SetScript("OnClick", function()
                if cDef.key == nil then
                    B.activeCategoryFilter = nil
                else
                    if B.activeCategoryFilter == cDef.key then
                        B.activeCategoryFilter = nil
                    else
                        B.activeCategoryFilter = cDef.key
                    end
                end
                B.UpdateSpecButtons()
                B.RebuildFilteredList()
                B.ResetScroll()
                B.UpdateList()
            end)

            cBtn:SetScript("OnEnter", function(self)
                if GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_TOP")
                    GameTooltip:AddLine("category: " .. cDef.label, 1, 0.82, 0)
                    GameTooltip:AddLine("filter recipes by " .. cDef.label .. ".", 0.9, 0.9, 0.9, true)
                    GameTooltip:AddLine("click to toggle filter.", 0.6, 0.8, 1, true)
                    GameTooltip:Show()
                end
            end)

            cBtn:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)

            cBtn:Show()
        end
    else
        B.activeCategoryFilter = nil
        if not specs or #specs == 0 then
            ui.specLabel:SetText("|cff666666filters: none available for this profession|r")
            ui.specLabel:Show()
        end
    end
end

local debouncedItemInfoHandle = nil

--- Return whether the recipe browser panel is currently visible to the user
--- @return boolean visible
function B.IsPanelVisible()
    local f = B.ui and B.ui.frame
    if not f then return false end
    if B.ui.hostFrame and B.ui.hostFrame ~= f then
        return B.ui.hostFrame:IsShown() == true and f:IsShown() == true
    end
    return f:IsShown() == true
end

sfui.recipes.IsPanelVisible = B.IsPanelVisible

local function RegisterItemInfoListener()
    if debouncedItemInfoHandle then return end
    if sfui.events and sfui.events.RegisterDebouncedEvent then
        debouncedItemInfoHandle = sfui.events.RegisterDebouncedEvent("GET_ITEM_INFO_RECEIVED", 0.25, function()
            if B.IsPanelVisible() then
                B.UpdateList()
            end
        end)
    end
end

local function UnregisterItemInfoListener()
    if debouncedItemInfoHandle and sfui.events and sfui.events.UnregisterEvent then
        sfui.events.UnregisterEvent("GET_ITEM_INFO_RECEIVED", debouncedItemInfoHandle)
        debouncedItemInfoHandle = nil
    end
end

--- Refresh the recipe browser contents when shown or switched to
function B.OnPanelShown()
    local ui = B.ui
    if not ui or not ui.frame then return end
    local wanted = B.filterText or ""
    if ui.searchBox and ui.searchBox.GetText and ui.searchBox:GetText() ~= wanted then
        ui.searchBox:SetText(wanted)
    end
    B.UpdateProfessionTabs()
    B.UpdateStateButtons()
    B.UpdateEventsButton()
    if B.UpdateZoneButton then B.UpdateZoneButton() end
    B.UpdateSourceButtons()
    if B.UpdateSpecButtons then B.UpdateSpecButtons() end
    B.RebuildFilteredList()
    B.ResetScroll()
    B.UpdateList()
end

--- Apply the active sfui theme palette to the recipe browser panel
--- @param pal table?
function B.ApplyTheme()
    local ui = B.ui
    local f = ui and ui.frame
    if not f then return end
    if not ui.mounted then
        if theme and theme.ApplyWindowStyle then
            theme.ApplyWindowStyle(f)
        end
        if f.headerBar and theme and theme.ApplyHeaderStyle then
            theme.ApplyHeaderStyle(f.headerBar, "recipe catalogue")
        end
    end
    if f.listContainer and theme and theme.ApplyContainerStyle then
        theme.ApplyContainerStyle(f.listContainer)
    end
    if ui.searchBox and theme and theme.ApplyInputStyle then
        theme.ApplyInputStyle(ui.searchBox)
    end
    B.UpdateProfessionTabs()
    if sfui.recipes and sfui.recipes.SetBarTexture then
        sfui.recipes.SetBarTexture()
    end
    B.UpdateStateButtons()
    B.UpdateEventsButton()
    if B.UpdateZoneButton then B.UpdateZoneButton() end
    B.UpdateSourceButtons()
    if B.UpdateSpecButtons then B.UpdateSpecButtons() end
    if B.IsPanelVisible() then
        B.UpdateList()
    end
end

local function BuildBrowserContents(container, topOffset, sidePad, bottomPad, visibleRows)
    local ui = B.ui
    local cfg = B.CFG
    cfg.VISIBLE_ROWS = visibleRows

    -- ── Row 1: Profession Tabs & State Filters ────────────────────────────────
    ui.profRow = CreateFrame("Frame", nil, container)
    container.profRow = ui.profRow
    ui.profRow:SetPoint("TOPLEFT", container, "TOPLEFT", sidePad, topOffset)
    ui.profRow:SetPoint("TOPRIGHT", container, "TOPRIGHT", -sidePad, topOffset)
    ui.profRow:SetHeight(24)
    ui.profRow:SetFrameLevel((container:GetFrameLevel() or 1) + 5)

    -- State filter buttons (all, unlearned, learned)
    local reverseStateFilters = { "learned", "unlearned", "all" }
    local lastStateBtn = nil

    for _, st in ipairs(reverseStateFilters) do
        local btn = CreateFrame("Button", nil, ui.profRow, "BackdropTemplate")
        btn:SetSize(72, 22)
        local fs = btn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
        fs:SetText(st)
        btn.fs = fs
        if btn.SetFontString then btn:SetFontString(fs) end

        if not lastStateBtn then
            btn:SetPoint("RIGHT", ui.profRow, "RIGHT", -4, 0)
        else
            btn:SetPoint("RIGHT", lastStateBtn, "LEFT", -5, 0)
        end
        lastStateBtn = btn
        ui.stateButtons[st] = btn

        btn:SetScript("OnClick", function()
            if B.filterState == st then return end
            B.filterState = st
            B.UpdateStateButtons()
            B.RebuildFilteredList()
            B.ResetScroll()
            B.UpdateList()
        end)
    end
    B.UpdateStateButtons()

    -- ── Row 2: Completionist Progress Bar ─────────────────────────────────────
    B.CreateProgressBar(container, ui.profRow)

    -- ── Row 3: Search, Events, Zone & Source Filters ──────────────────────────
    local toolbar = CreateFrame("Frame", nil, container)
    container.toolbar = toolbar
    toolbar:SetPoint("TOPLEFT", ui.progressBar, "BOTTOMLEFT", 0, -4)
    toolbar:SetPoint("TOPRIGHT", ui.progressBar, "BOTTOMRIGHT", 0, -4)
    toolbar:SetHeight(24)
    toolbar:SetFrameLevel((container:GetFrameLevel() or 1) + 5)

    -- Search Box
    local sb = CreateFrame("EditBox", nil, toolbar, "BackdropTemplate")
    sb:SetSize(160, 22)
    sb:SetPoint("LEFT", toolbar, "LEFT", 4, 0)
    sb:SetAutoFocus(false)
    sb:SetFontObject("SfuiFontHighlightSmall")
    sb:SetTextInsets(6, 6, 0, 0)
    if theme and theme.ApplyInputStyle then
        theme.ApplyInputStyle(sb)
    end
    ui.searchBox = sb

    local placeholder = sb:CreateFontString(nil, "ARTWORK", "SfuiFontDisableSmall")
    placeholder:SetPoint("LEFT", sb, "LEFT", 6, 0)
    placeholder:SetText("search recipes, npcs, zones...")

    local function ApplySearchText()
        B.activeReagentItemID = nil
        B.activeReagentSpellSet = nil
        B.RebuildFilteredList()
        B.ResetScroll()
        B.UpdateList()
    end

    sb:SetScript("OnTextChanged", function(self, userInput)
        local txt = self:GetText():trim()
        placeholder:SetShown(txt == "")
        B.filterText = txt
        if not userInput then return end
        if txt == "" then
            ApplySearchText()
        elseif sfui.common and sfui.common.debounce then
            sfui.common.debounce("recipes_search", 0.15, ApplySearchText)
        else
            ApplySearchText()
        end
    end)
    sb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    -- Events Filter Button
    local eb = CreateFrame("Button", nil, toolbar, "BackdropTemplate")
    eb:SetSize(82, 22)
    eb:SetPoint("LEFT", sb, "RIGHT", 5, 0)
    local ebfs = eb:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    ebfs:SetPoint("CENTER", eb, "CENTER", 0, 0)
    eb.fs = ebfs
    if eb.SetFontString then eb:SetFontString(ebfs) end

    eb:SetScript("OnClick", function()
        B.showEventRecipes = not B.showEventRecipes
        B.UpdateEventsButton()
        B.RebuildFilteredList()
        B.ResetScroll()
        B.UpdateList()
    end)

    eb:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("seasonal event recipes", 1, 0.82, 0)
            GameTooltip:AddLine(
            "toggle display of seasonal and holiday event recipes (e.g. feast of winter veil, lunar festival).", 0.9, 0.9,
                0.9, true)
            if B.showEventRecipes then
                GameTooltip:AddLine("currently showing all seasonal event recipes.", 0.6, 0.8, 1, true)
            else
                GameTooltip:AddLine(
                "currently hiding unlearned seasonal recipes (unless their holiday is currently active).", 0.6, 0.8, 1,
                    true)
            end
            GameTooltip:Show()
        end
    end)

    eb:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    ui.eventsButton = eb
    B.UpdateEventsButton()

    -- Zone Filter Button (current zone vs all zones)
    local zb = CreateFrame("Button", nil, toolbar, "BackdropTemplate")
    zb:SetSize(84, 22)
    zb:SetPoint("LEFT", eb, "RIGHT", 5, 0)
    local zbfs = zb:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    zbfs:SetPoint("CENTER", zb, "CENTER", 0, 0)
    zb.fs = zbfs
    if zb.SetFontString then zb:SetFontString(zbfs) end

    zb:SetScript("OnClick", function()
        B.showCurrentZoneOnly = not B.showCurrentZoneOnly
        B.UpdateZoneButton()
        B.RebuildFilteredList()
        B.ResetScroll()
        B.UpdateList()
    end)

    zb:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local zName = (GetZoneText and GetZoneText():lower()) or "current zone"
            GameTooltip:AddLine("current zone filter", 1, 0.82, 0)
            GameTooltip:AddLine("show only recipes obtainable in your current zone (" .. zName .. ").", 0.9, 0.9, 0.9,
                true)
            if B.showCurrentZoneOnly then
                GameTooltip:AddLine("currently filtering by current zone.", 0.6, 0.8, 1, true)
            else
                GameTooltip:AddLine("currently showing recipes across all zones.", 0.6, 0.8, 1, true)
            end
            GameTooltip:AddLine("click to toggle filter.", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end
    end)

    zb:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)
    ui.zoneButton = zb
    B.UpdateZoneButton()

    -- Source Filter Buttons
    local lastSrcBtn = nil
    for i = #B.SOURCE_FILTERS, 1, -1 do
        local item = B.SOURCE_FILTERS[i]
        local btn = CreateFrame("Button", nil, toolbar, "BackdropTemplate")
        btn:SetSize(item.width, 22)
        local fs = btn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
        fs:SetText(item.label)
        btn.fs = fs
        if btn.SetFontString then btn:SetFontString(fs) end

        if not lastSrcBtn then
            btn:SetPoint("RIGHT", toolbar, "RIGHT", -4, 0)
        else
            btn:SetPoint("RIGHT", lastSrcBtn, "LEFT", -5, 0)
        end
        lastSrcBtn = btn
        ui.sourceButtons[item.key] = btn

        btn:SetScript("OnClick", function()
            local key = item.key
            if IsShiftKeyDown() then
                B.sourceFilters[key] = not B.sourceFilters[key]
            else
                local wasActive = B.sourceFilters[key]
                local activeCount = 0
                for _, it in ipairs(B.SOURCE_FILTERS) do
                    if B.sourceFilters[it.key] then
                        activeCount = activeCount + 1
                    end
                end

                if wasActive and activeCount == 1 then
                    B.sourceFilters[key] = false
                else
                    for _, it in ipairs(B.SOURCE_FILTERS) do
                        B.sourceFilters[it.key] = (it.key == key)
                    end
                end
            end

            B.UpdateSourceButtons()
            B.RebuildFilteredList()
            B.ResetScroll()
            B.UpdateList()
        end)

        btn:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine("filter: " .. item.label, 1, 0.82, 0)
                GameTooltip:AddLine("click to filter recipes by " .. item.label .. ".", 0.9, 0.9, 0.9, true)
                GameTooltip:AddLine("click again to clear filter.", 0.6, 0.8, 1, true)
                GameTooltip:AddLine("shift-click to toggle multi-selection.", 0.6, 0.8, 1, true)
                GameTooltip:Show()
            end
        end)

        btn:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
        end)
    end
    B.UpdateSourceButtons()

    -- ── Row 4: Specialization & Sub-Category Filters ─────────────────────────
    ui.specRow = CreateFrame("Frame", nil, container)
    container.specRow = ui.specRow
    ui.specRow:SetPoint("TOPLEFT", toolbar, "BOTTOMLEFT", 0, -4)
    ui.specRow:SetPoint("TOPRIGHT", toolbar, "BOTTOMRIGHT", 0, -4)
    ui.specRow:SetHeight(22)
    ui.specRow:SetFrameLevel((container:GetFrameLevel() or 1) + 5)

    ui.specLabel = ui.specRow:CreateFontString(nil, "ARTWORK", "SfuiFontHighlightSmall")
    ui.specLabel:SetPoint("LEFT", ui.specRow, "LEFT", 4, 0)
    ui.specLabel:SetTextColor(0.66, 0.66, 0.66, 1)

    local catDivider = ui.specRow:CreateFontString(nil, "ARTWORK", "SfuiFontHighlightSmall")
    catDivider:SetText("|cff333338|||r |cff888888cat:|r")
    ui.catDivider = catDivider

    B.UpdateSpecButtons()

    -- ── List Container & Rows ────────────────────────────────────────────────
    local lc = CreateFrame("Frame", nil, container, "BackdropTemplate")
    container.listContainer = lc
    lc:SetPoint("TOPLEFT", ui.specRow, "BOTTOMLEFT", 0, -6)
    lc:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -sidePad, bottomPad)
    lc:EnableMouseWheel(true)
    lc:SetScript("OnMouseWheel", B.OnListMouseWheel)
    if theme and theme.ApplyContainerStyle then
        theme.ApplyContainerStyle(lc)
    end
    ui.listContainer = lc

    -- ── FauxScrollFrame (Blizzard Virtual Scroll Controller) ─────────────────
    local sf = CreateFrame("ScrollFrame", "SfuiRecipeBrowserScroll", lc, "FauxScrollFrameTemplate")
    sf:SetAllPoints(lc)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", B.OnListMouseWheel)
    ui.scrollFrame = sf

    local scroller = sf.ScrollBar
    if scroller then
        scroller.scrollStep = (cfg.ROW_H + cfg.ROW_PAD) * 3
        if theme and theme.ApplyScrollBarStyle then
            theme.ApplyScrollBarStyle(scroller)
        elseif common and common.style_scrollbar then
            common.style_scrollbar(scroller)
        end
        scroller:ClearAllPoints()
        scroller:SetPoint("TOPRIGHT", lc, "TOPRIGHT", -3, -4)
        scroller:SetPoint("BOTTOMRIGHT", lc, "BOTTOMRIGHT", -3, 4)
        scroller:SetWidth(6)
        scroller:SetHitRectInsets(-8, -8, 0, 0)
    end

    sf:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, cfg.ROW_H + cfg.ROW_PAD, B.UpdateList)
    end)

    -- Pre-create visible rows parented to listContainer
    for i = 1, cfg.VISIBLE_ROWS do
        ui.rows[i] = B.CreateRow(lc, i)
    end

    -- Empty State Banner
    ui.emptyStateText = lc:CreateFontString(nil, "ARTWORK", "SfuiFontHighlight")
    ui.emptyStateText:SetPoint("CENTER", lc, "CENTER", 0, 0)
    ui.emptyStateText:SetJustifyH("CENTER")
    ui.emptyStateText:Hide()

    -- Enable mouse wheel on entire container
    container:EnableMouseWheel(true)
    container:SetScript("OnMouseWheel", B.OnListMouseWheel)

    -- Bottom Status Bar & Profit Controls
    local bottomY = ui.mounted and 2 or 5
    local radarBtn = common.create_flat_button(container, "craft radar", 72, 18, function()
        if sfui.crafting and sfui.crafting.ToggleRadar then
            sfui.crafting.ToggleRadar()
        end
    end)
    radarBtn:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -sidePad, bottomY)
    radarBtn.tooltip = "opens the cross-alt craft profit radar (/sf craft)."
    ui.radarBtn = radarBtn

    local profFilterBtn = common.create_flat_button(container, "profitable", 68, 18, function()
        B.profitableOnly = not B.profitableOnly
        B.UpdateProfitButtons()
        B.RebuildFilteredList()
        B.ResetScroll()
        B.UpdateList()
    end)
    profFilterBtn:SetPoint("RIGHT", radarBtn, "LEFT", -4, 0)
    profFilterBtn.tooltip = "shows only recipes with positive crafting profit."
    ui.profitableBtn = profFilterBtn

    local profSortBtn = common.create_flat_button(container, "profit sort", 70, 18, function()
        B.sortByProfit = not B.sortByProfit
        B.UpdateProfitButtons()
        B.RebuildFilteredList()
        B.ResetScroll()
        B.UpdateList()
    end)
    profSortBtn:SetPoint("RIGHT", profFilterBtn, "LEFT", -4, 0)
    profSortBtn.tooltip = "sorts recipes by highest crafting profit first."
    ui.profitSortBtn = profSortBtn

    function B.UpdateProfitButtons()
        local craftOn = sfui.crafting and sfui.crafting.IsEnabled and sfui.crafting.IsEnabled()
        radarBtn:SetShown(craftOn and true or false)
        profFilterBtn:SetShown(craftOn and true or false)
        profSortBtn:SetShown(craftOn and true or false)
        if not craftOn then return end
        if theme and theme.ApplyButtonStyle then
            theme.ApplyButtonStyle(profFilterBtn, B.profitableOnly and true or false)
            theme.ApplyButtonStyle(profSortBtn, B.sortByProfit and true or false)
        end
    end

    B.UpdateProfitButtons()

    ui.statusText = container:CreateFontString(nil, "ARTWORK", "SfuiFontDisableSmall")
    ui.statusText:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", sidePad + 2, ui.mounted and 4 or 8)
    ui.statusText:SetPoint("RIGHT", profSortBtn, "LEFT", -8, 0)
    ui.statusText:SetJustifyH("LEFT")
    ui.statusText:SetWordWrap(false)
    ui.statusText:SetText("loading catalogue...")

    -- Refresh on show & dynamic item info listening
    container:SetScript("OnShow", function()
        RegisterItemInfoListener()
        if not ui.mounted then
            B.OnPanelShown()
        end
    end)

    container:HookScript("OnHide", function()
        UnregisterItemInfoListener()
    end)
end

--- Mount the recipe browser panel inside a shared host container (Adventure Guide)
--- @param parentContainer Frame
--- @param hostWindow Frame?
--- @return Frame panel
function B.MountPanel(parentContainer, hostWindow)
    if not parentContainer then return nil end
    local ui = B.ui
    if ui.mounted and ui.frame == parentContainer then
        ui.hostFrame = hostWindow or ui.hostFrame
        return ui.frame
    end

    ui.frame = parentContainer
    ui.hostFrame = hostWindow or (parentContainer.GetParent and parentContainer:GetParent()) or parentContainer
    ui.mounted = true

    BuildBrowserContents(parentContainer, -2, 2, 22, 10)
    B.ApplyTheme(theme and theme.GetPalette and theme.GetPalette())
    return ui.frame
end

sfui.recipes.MountPanel = B.MountPanel

--- Create the standalone recipe browser frame
--- @return Frame frame
function B.CreateBrowserFrame()
    local ui = B.ui
    local cfg = B.CFG
    if ui.frame then return ui.frame end

    local f = CreateFrame("Frame", "SfuiRecipeBrowserFrame", UIParent, "BackdropTemplate")
    f:SetSize(cfg.FRAME_W, cfg.FRAME_H)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)

    if sfui.common and sfui.common.register_special_frame then
        sfui.common.register_special_frame(f)
    end

    common.apply_flat_backdrop(f, { 0.05, 0.05, 0.07, 0.97 }, { 0.12, 0.12, 0.14, 1 })

    -- ── Header Bar ────────────────────────────────────────────────────────────
    local headerBar = (theme.CreateWindowHeader or sfui.theme.CreateWindowHeader)(f, "recipe catalogue")
    f.headerBar = headerBar

    -- ── Close Button ──────────────────────────────────────────────────────────
    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.closeBtn = closeBtn
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", 2, 2)
    closeBtn:SetSize(28, 28)
    closeBtn:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    if theme and theme.ApplyCloseButtonStyle then
        theme.ApplyCloseButtonStyle(closeBtn)
    end

    ui.frame = f
    ui.hostFrame = f
    ui.mounted = false

    BuildBrowserContents(f, -38, 10, 26, 11)

    -- ── Theme registration ─────────────────────────────────────────────────────
    if theme and theme.ApplyWindowStyle then
        theme.ApplyWindowStyle(f)
    end
    if theme and theme.RegisterWindow then
        theme.RegisterWindow(f, function(_, pal)
            B.ApplyTheme(pal)
        end)
    end

    f:Hide()
    return f
end

--- Select a specific profession by name or skill ID
--- @param prof string|number
--- @return boolean success
function B:SelectProfession(prof)
    if not prof then return false end
    local target = tostring(prof):lower()
    B.playerProfessions = B.GetPlayerProfessionsList()
    for _, p in ipairs(B.playerProfessions) do
        if tostring(p.skillID) == target or p.name:lower() == target or p.name:lower():find(target, 1, true) then
            B.selectedSkillID = p.skillID
            return true
        end
    end
    for _, p in ipairs(B.ALL_PROFESSIONS or {}) do
        if tostring(p.skillID) == target or p.name:lower() == target or p.name:lower():find(target, 1, true) then
            B.selectedSkillID = p.skillID
            return true
        end
    end
    return false
end

local function OpenHostedOrStandalone()
    if sfui.dungeonjournal and sfui.dungeonjournal.OpenTab then
        sfui.dungeonjournal.OpenTab("recipes")
        return
    end
    local f = B.CreateBrowserFrame()
    local wasShown = f:IsShown()
    f:Show()
    if wasShown then
        B.OnPanelShown()
    end
end

--- Open the recipe browser window
--- @param optionalProfession string|number?
function sfui.recipes.OpenBrowser(optionalProfession)
    if optionalProfession and optionalProfession ~= "" then
        B:SelectProfession(optionalProfession)
    end
    OpenHostedOrStandalone()
end

--- Open the recipe browser window pre-filtered to a specific vendor
--- @param vendorName string
function sfui.recipes.OpenBrowserForVendor(vendorName)
    B.activeReagentItemID = nil
    B.activeReagentSpellSet = nil
    if vendorName and vendorName ~= "" then
        B.sourceFilters.vendor = true
        B.sourceFilters.trainer = false
        B.sourceFilters.quest = false
        B.sourceFilters.drop = false
        B.sourceFilters.reputation = false
        B.sourceFilters.limited_stock = false
        B.sourceFilters.alt_unlearned = false
        B.filterText = vendorName:lower()
        if B.ui.searchBox then
            B.ui.searchBox:SetText(vendorName:lower())
        end
    end

    OpenHostedOrStandalone()
end

--- Open the recipe browser window pre-filtered to a specific recipe
--- @param spellID number
function sfui.recipes.OpenBrowserToRecipe(spellID)
    spellID = tonumber(spellID) or spellID
    if not spellID then return end

    local db = sfui.recipes_camelot and sfui.recipes_camelot.recipes
    local r = db and db[spellID]

    B.activeReagentItemID = nil
    B.activeReagentSpellSet = nil
    B.activeCategoryFilter = nil
    B.activeSpecFilter = nil
    B.showCurrentZoneOnly = false
    for k in pairs(B.sourceFilters) do
        B.sourceFilters[k] = false
    end

    if r then
        if r.skillID then
            B.selectedSkillID = r.skillID
        elseif r.profession then
            B:SelectProfession(r.profession)
        end
        local isLearned = B.IsRecipeLearned and B.IsRecipeLearned(spellID, r)
        if isLearned and B.filterState == "unlearned" then
            B.filterState = "all"
        elseif not isLearned and B.filterState == "learned" then
            B.filterState = "all"
        end
        if r.isEvent or r.event or (B.EVENT_RECIPES and B.EVENT_RECIPES[spellID]) then
            B.showEventRecipes = true
        end
        if r.name then
            B.filterText = r.name:lower()
            if B.ui.searchBox then
                B.ui.searchBox:SetText(r.name:lower())
            end
        end
    end

    OpenHostedOrStandalone()
end

--- Open the recipe browser window pre-filtered to recipes consuming a given reagent item
--- @param itemID number
--- @return boolean opened
function sfui.recipes.OpenBrowserForReagent(itemID)
    itemID = tonumber(itemID)
    if not itemID or not sfui.recipes.GetRecipesUsingReagent then return false end
    local spellIDs = sfui.recipes.GetRecipesUsingReagent(itemID)
    if not spellIDs or #spellIDs == 0 then return false end

    local db = sfui.recipes_camelot and sfui.recipes_camelot.recipes
    if not db then return false end

    local spellSet = {}
    local skillCounts = {}
    for _, sid in ipairs(spellIDs) do
        spellSet[sid] = true
        local r = db[sid]
        if r and r.skillID then
            skillCounts[r.skillID] = (skillCounts[r.skillID] or 0) + 1
        end
    end

    local bestSkillID = nil
    local bestKnownCount = 0
    for skillID, cnt in pairs(skillCounts) do
        local rank = (B.GetCurrentProfessionRank and B.GetCurrentProfessionRank(skillID)) or 0
        if rank > 0 and cnt > bestKnownCount then
            bestKnownCount = cnt
            bestSkillID = skillID
        end
    end
    if not bestSkillID then
        if B.selectedSkillID and skillCounts[B.selectedSkillID] then
            bestSkillID = B.selectedSkillID
        else
            local maxCnt = 0
            for skillID, cnt in pairs(skillCounts) do
                if cnt > maxCnt then
                    maxCnt = cnt
                    bestSkillID = skillID
                end
            end
        end
    end
    if bestSkillID then
        B.selectedSkillID = bestSkillID
    end

    B.activeReagentItemID = itemID
    B.activeReagentSpellSet = spellSet
    B.filterState = "all"
    B.activeCategoryFilter = nil
    B.activeSpecFilter = nil
    B.showCurrentZoneOnly = false
    for k in pairs(B.sourceFilters) do
        B.sourceFilters[k] = false
    end

    local itemName = (_G.C_Item and _G.C_Item.GetItemNameByID and _G.C_Item.GetItemNameByID(itemID))
        or (sfui.common and sfui.common.get_item_info and sfui.common.get_item_info(itemID))
        or ("item #" .. itemID)
    local label = tostring(itemName):lower()
    B.filterText = label
    if B.ui.searchBox then
        B.ui.searchBox:SetText(label)
    end

    OpenHostedOrStandalone()
    return true
end

--- Close the recipe browser window
function sfui.recipes.CloseBrowser()
    if B.ui.hostFrame and B.ui.hostFrame ~= B.ui.frame then
        if B.IsPanelVisible() and sfui.dungeonjournal and sfui.dungeonjournal.Close then
            sfui.dungeonjournal.Close()
        end
    elseif B.ui.frame and B.ui.frame:IsShown() then
        B.ui.frame:Hide()
    end
end

local lastBrowserToggleTime = 0

--- Toggle the recipe browser window
--- @param optionalProfession string|number?
function sfui.recipes.ToggleBrowser(optionalProfession)
    local now = GetTime()
    if (now - lastBrowserToggleTime) < 0.15 then return end
    lastBrowserToggleTime = now

    if B.IsPanelVisible() and (not optionalProfession or optionalProfession == "") then
        sfui.recipes.CloseBrowser()
    else
        sfui.recipes.OpenBrowser(optionalProfession)
    end
end

local debugCache = {}

--- Real-time memory & diagnostics stats inspector for sfui.mem
--- @return table stats
function sfui.recipes_debug_info()
    local numRecipes = (sfui.recipes_camelot and sfui.recipes_camelot.num_recipes) or 0
    if numRecipes == 0 and sfui.recipes_camelot and sfui.recipes_camelot._raw then
        for _ in pairs(sfui.recipes_camelot._raw) do
            numRecipes = numRecipes + 1
        end
    end
    local numSources = 0
    local srcPool = (sfui.recipes_camelot and sfui.recipes_camelot.sources) or (sfui.recipes and sfui.recipes.sources)
    if srcPool then
        for _ in pairs(srcPool) do
            numSources = numSources + 1
        end
    end
    local isShown = B.IsPanelVisible()
    local shownCount = (B.filteredRecipes and #B.filteredRecipes) or 0
    local curProf = "all"
    if B.selectedSkillID and B.playerProfessions then
        for _, p in ipairs(B.playerProfessions) do
            if p.skillID == B.selectedSkillID then
                curProf = p.name or "profession"
                break
            end
        end
    end
    local pinnedCount = 0
    if sfui.recipes.GetPinnedRecipes then
        for _ in pairs(sfui.recipes.GetPinnedRecipes()) do
            pinnedCount = pinnedCount + 1
        end
    end
    local mapPins               = (sfui.recipes.pins and sfui.recipes.pins.GetActiveCount and sfui.recipes.pins.GetActiveCount()) or
    0

    debugCache.isOpen           = isShown
    debugCache.isBrowserOpen    = isShown
    debugCache.totalRecipes     = numRecipes
    debugCache.totalSources     = numSources
    debugCache.activeFilter     = curProf:lower()
    debugCache.shownCount       = shownCount
    debugCache.pinnedCount      = pinnedCount
    debugCache.mapPins          = mapPins
    debugCache.activePins       = mapPins
    debugCache.selectedSkillID  = B.selectedSkillID or 0
    debugCache.filterState      = B.filterState or "unknown"
    debugCache.learnedCacheSize = (B.GetLearnedCacheSize and B.GetLearnedCacheSize()) or 0
    debugCache.poolSize         = (B.ui and B.ui.rows and #B.ui.rows) or 0

    return debugCache
end

-- ─── Blizzard TradeSkill Frame Hook ───────────────────────────────────────────
local function HookBlizzardFrames()
    local function AttachButton(parentFrame, getProfFunc)
        if not parentFrame or parentFrame._sfuiRecipeBtn then return end
        local closeBtn = parentFrame.CloseButton or _G[parentFrame:GetName() .. "CloseButton"]
        if not closeBtn then return end

        local btn = CreateFrame("Button", nil, parentFrame, "BackdropTemplate")
        parentFrame._sfuiRecipeBtn = btn
        btn:SetSize(20, 20)
        btn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
        btn:SetFrameLevel(closeBtn:GetFrameLevel() + 1)

        btn:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
        btn:SetBackdropColor(0.10, 0.10, 0.12, 0.85)
        btn:SetBackdropBorderColor(0.25, 0.25, 0.30, 0.85)

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
        icon:SetSize(14, 14)
        icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
        set_square_icon_coords(icon)

        btn:SetScript("OnClick", function()
            local prof = getProfFunc and getProfFunc()
            sfui.recipes.OpenBrowser(prof)
        end)

        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("recipe browser", 1, 0.82, 0)
            GameTooltip:AddLine("click to open sfui recipe and source browser.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end

    if _G.TradeSkillFrame then
        AttachButton(_G.TradeSkillFrame, _G.GetTradeSkillLine)
    end
    if _G.CraftFrame then
        AttachButton(_G.CraftFrame, _G.GetCraftSkillLine)
    end
    if _G.ProfessionsFrame then
        AttachButton(_G.ProfessionsFrame, function()
            if C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo then
                local p = C_TradeSkillUI.GetBaseProfessionInfo()
                return p and p.professionName
            end
        end)
    end
end

if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", HookBlizzardFrames)
    sfui.events.RegisterEvent("TRADE_SKILL_SHOW", HookBlizzardFrames)
    sfui.events.RegisterEvent("CRAFT_SHOW", HookBlizzardFrames)
    sfui.events.RegisterEvent("ADDON_LOADED", function(_, loadedAddon)
        if loadedAddon == "Blizzard_TradeSkillUI" or loadedAddon == "Blizzard_CraftUI" or loadedAddon == "Blizzard_Professions" then
            HookBlizzardFrames()
        end
    end)
end

-- ─── Live Theme Synchronization ──────────────────────────────────────────────
if sfui.events and sfui.events.RegisterMessage then
    sfui.events.RegisterMessage("SFUI_THEME_CHANGED", function()
        if not B.ui.mounted and B.IsPanelVisible() then
            B.ApplyTheme()
        end
    end)
    local function OnCraftingChanged()
        if B.UpdateProfitButtons then B.UpdateProfitButtons() end
        if B.IsPanelVisible() then
            B.RebuildFilteredList()
            B.UpdateList()
        end
    end
    sfui.events.RegisterMessage("SFUI_CRAFTING_PRICES_UPDATED", OnCraftingChanged)
    sfui.events.RegisterMessage("SFUI_CRAFTING_SETTINGS_CHANGED", OnCraftingChanged)
end


-- ─── Debug Telemetry & Module Registration ───────────────────────────────────
sfui.recipes.GetDebugInfo = sfui.recipes_debug_info

local modDef = {
    name = "recipes",
    OnInit = function()
        -- Sanitize any legacy config keys from alt database table SfuiDB.recipes
        if SfuiDB and SfuiDB.recipes then
            for k in pairs(SfuiDB.recipes) do
                if type(k) ~= "number" then
                    SfuiDB.recipes[k] = nil
                end
            end
        end
        if sfui.db and sfui.db.RegisterDefaults then
            sfui.db.RegisterDefaults("recipe_catalog", {
                showMapPins         = true,
                filterState         = "unlearned",
                showEventRecipes    = false,
                showCurrentZoneOnly = false,
            })
        end
    end,
    OnEnable = function()
        HookBlizzardFrames()
    end,
    OnSettingsChanged = function(_, key)
        if key == "showMapPins" then
            if sfui.recipes.pins and sfui.recipes.pins.UpdatePins then
                sfui.recipes.pins.UpdatePins(true)
            end
        end
    end,
    GetDebugInfo = sfui.recipes_debug_info,
}

if sfui.RegisterModule then
    sfui.RegisterModule("recipes", modDef)
    sfui.recipe_catalog = sfui.recipes
end
