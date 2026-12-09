local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.crafting = sfui.crafting or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/crafting/professions.lua
--  Inline ProfessionsFrame Overlay: Row Profit Tags, Reagent Slot Costs & Panel
--
--  Read-only & taint-safe:
--    - Never modifies Blizzard's RecipeList DataProvider or comparators.
--    - Uses ScrollBox:RegisterCallback(OnInitializedFrame) for row tags.
--    - Docks profit summary cleanly below SchematicForm when vertical room is
--      tight (e.g. 4-reagent recipes).
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

local _G            = _G
local ipairs        = _G.ipairs
local pairs         = _G.pairs
local select        = _G.select
local type          = _G.type
local tonumber      = _G.tonumber
local math_min      = math.min
local math_max      = math.max
local string_format = string.format

local common        = sfui.common or {}
local theme         = sfui.theme or {}
local issecretvalue = sfui.safety.issecretvalue

local C             = sfui.crafting
local P             = C.prices
local E             = C.engine
local UI            = {}
C.professions       = UI

local PANEL_HEIGHT  = 78
local PANEL_INSET   = 24
local PANEL_BOTTOM  = 46
local PANEL_GAP     = 10

local TAG_WIDTH     = {
    profit = 52,
    margin = 44,
    both   = 92,
}

local function NodeData(node)
    if not node or issecretvalue(node) then return nil end
    if type(node.GetData) == "function" then
        return node:GetData()
    end
    return node.data or node
end

-- ── Recipe List Row Profit Tags ──────────────────────────────────────────────

local function EnsureRowTag(row)
    if row.sfuiCraftTag then return row.sfuiCraftTag end
    local tag = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    tag:SetJustifyH("RIGHT")
    if tag.SetWordWrap then tag:SetWordWrap(false) end
    row.sfuiCraftTag = tag
    return tag
end

function UI.UpdateRow(row, node)
    if not row or not row.Label then return end
    local tag = EnsureRowTag(row)

    if not C.IsEnabled() or not C.GetSetting("showRowTags") then
        tag:Hide()
        return
    end

    local data = NodeData(node)
    local info = data and data.recipeInfo
    local recipeID = info and info.recipeID
    if not recipeID or issecretvalue(recipeID) then
        tag:Hide()
        return
    end

    local eco = E and E.Get(recipeID)
    local net, margin
    if E then
        net, margin = E.PickNet(eco)
    end

    if eco and not eco.outputItemID and net == nil then
        tag:Hide()
        return
    end

    local mode = C.GetSetting("tagMode") or "profit"
    local tagW = TAG_WIDTH[mode] or TAG_WIDTH.profit
    tag:SetWidth(tagW)
    tag:SetText(C.FormatProfitTag(net, margin, eco and eco.isOutlier, mode))
    tag:ClearAllPoints()
    if row.LockedIcon and row.LockedIcon:IsShown() then
        tag:SetPoint("RIGHT", row.LockedIcon, "LEFT", -2, 0)
    else
        tag:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    end
    tag:Show()

    -- Re-clamp label width so recipe title never overlaps our tag
    local rowW = row:GetWidth() or 0
    if rowW > 80 then
        local reserve = tagW + 10
        local countW = (row.Count and row.Count:IsShown() and row.Count:GetStringWidth()) or 0
        local skillW = (row.SkillUps and row.SkillUps:GetWidth()) or 26
        local labelLeft = skillW - 5
        local avail = rowW - labelLeft - countW - reserve
        if avail < 30 then avail = 30 end
        local strW = row.Label:GetStringWidth() or avail
        row.Label:SetWidth(math_min(strW, avail))
    end
end

-- ── Reagent Slot Cost Annotations ────────────────────────────────────────────

local function PositionSlotCost(slot)
    local fs = slot.sfuiCraftCost
    local name = slot.Name
    if not fs then return end
    fs:ClearAllPoints()
    local yOff = -39
    if name and type(name.GetStringHeight) == "function" then
        local h = name:GetStringHeight()
        if type(h) == "number" and h > 0 then
            local drop = (h / 2) + 27
            if drop > 39 then yOff = -drop end
        end
    end
    fs:SetPoint("TOPLEFT", slot, "TOPLEFT", 46, yOff)
    fs:SetWidth(134)
    fs:SetJustifyH("LEFT")
end

local function UpdateReagentSlot(slot, reagentsList)
    if not slot then return end
    if not slot.sfuiCraftCost then
        local fs = slot:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        if fs.SetMaxLines then fs:SetMaxLines(1) end
        slot.sfuiCraftCost = fs
        if slot.Name and type(_G.hooksecurefunc) == "function" then
            if type(slot.Name.SetText) == "function" then
                _G.hooksecurefunc(slot.Name, "SetText", function() PositionSlotCost(slot) end)
            end
            if type(slot.Name.SetWidth) == "function" then
                _G.hooksecurefunc(slot.Name, "SetWidth", function() PositionSlotCost(slot) end)
            end
        end
    end

    local fs = slot.sfuiCraftCost
    if not C.IsEnabled() or not C.GetSetting("showReagentCosts") then
        fs:Hide()
        return
    end

    if type(slot.GetReagentSlotSchematic) ~= "function" then
        fs:Hide()
        return
    end

    local rss = slot:GetReagentSlotSchematic()
    if not rss or rss.reagentType ~= C.BasicReagentType() or rss.required == false then
        fs:Hide()
        return
    end

    local qty = (type(rss.quantityRequired) == "number" and rss.quantityRequired > 0) and rss.quantityRequired or 1
    local matched = nil
    if type(reagentsList) == "table" then
        for _, r in ipairs(rss.reagents or {}) do
            if r.itemID then
                for _, entry in ipairs(reagentsList) do
                    if entry.itemID == r.itemID then
                        matched = entry
                        break
                    end
                end
            end
            if matched then break end
        end
    end

    local unit, kind, isOutlier
    if matched then
        unit, kind, isOutlier = matched.unit, matched.kind, matched.isOutlier
    elseif rss.reagents and rss.reagents[1] and rss.reagents[1].itemID then
        unit, kind, _, _, isOutlier = E.GetReagentCost(rss.reagents[1].itemID, 0)
    end

    if not unit then
        fs:SetText("|cff777777no price|r")
        PositionSlotCost(slot)
        fs:Show()
        return
    end

    local totalStr = C.FormatMoneyCompact(unit * qty)
    local tag = ""
    if kind == "vendor" then
        tag = " |cff80c0ffv|r"
    elseif kind == "craft" then
        tag = " |cff40e070c|r"
    end
    if isOutlier then
        tag = tag .. "|cffffaa33!|r"
    end

    if qty > 1 then
        fs:SetText(string_format("|cffe0e0e0%s|r |cff888888(@%s)|r%s", totalStr, C.FormatMoneyCompact(unit), tag))
    else
        fs:SetText(string_format("|cffe0e0e0%s|r%s", totalStr, tag))
    end
    PositionSlotCost(slot)
    fs:Show()
end

local function UpdateSlots(form, eco)
    local slots = form and form.reagentSlots and form.reagentSlots[C.BasicReagentType()]
    if type(slots) ~= "table" then return end
    local rList = eco and eco.reagents
    for _, slot in ipairs(slots) do
        UpdateReagentSlot(slot, rList)
    end
end

-- ── SchematicForm Profit Strip / Dock ────────────────────────────────────────

local function MakeMicroButton(parent, text, w, onClick)
    if common.create_flat_button then
        return common.create_flat_button(parent, text, w, 16, onClick)
    end
    local btn = _G.CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(w, 16)
    local fs = btn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    fs:SetPoint("CENTER")
    fs:SetText(text)
    btn.fs = fs
    if onClick then btn:SetScript("OnClick", onClick) end
    return btn
end

local function MakeMicroCheck(parent, label, getFn, setFn)
    local cb = _G.CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(18, 18)
    local text = cb:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    text:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    text:SetTextColor(0.80, 0.80, 0.85)
    text:SetText(label)
    cb.labelText = text
    cb:SetScript("OnClick", function(self)
        local checked = self:GetChecked() and true or false
        setFn(checked)
    end)
    cb.Sync = function(self)
        self:SetChecked(getFn() and true or false)
    end
    return cb
end

local function OnPanelTooltipEnter(p)
    local eco = p._eco
    if not eco then return end
    local tt = _G.GameTooltip
    if not tt then return end
    tt:SetOwner(p, "ANCHOR_TOP")
    tt:AddLine("craft profit breakdown", 1, 0.82, 0)

    if eco.reagents and #eco.reagents > 0 then
        tt:AddLine(" ")
        for _, r in ipairs(eco.reagents) do
            local name = (r.itemID and P and P.GetItemName and P.GetItemName(r.itemID))
                or (r.itemID and ("item #" .. r.itemID))
                or "reagent"
            local srcTag = ""
            if r.kind == "vendor" then
                srcTag = "|cff80c0ff[vendor]|r"
            elseif r.kind == "craft" then
                srcTag = string_format("|cff40e070[craft: %s]|r", r.crafterName or "alt")
            elseif r.source then
                srcTag = string_format("|cff888888[%s %s]|r", r.source, C.FormatAge(r.age))
            end
            if r.isOutlier then
                srcTag = srcTag .. " |cffffaa33!|r"
            end
            local right = r.total and (C.FormatMoneyCompact(r.total) .. " " .. srcTag) or "|cffff5555no price|r"
            if r.breakEven then
                right = right .. string_format(" |cff888888(be %s)|r", C.FormatMoneyCompact(r.breakEven))
            end
            tt:AddDoubleLine(string_format("%dx %s", r.qty, tostring(name):lower()), right, 0.9, 0.9, 0.9, 1, 1, 1)
        end
    end

    tt:AddLine(" ")
    if eco.costComplete then
        tt:AddDoubleLine("total craft cost:", C.FormatMoneyCompact(eco.cost), 0.75, 0.75, 0.8, 1, 1, 1)
    else
        tt:AddDoubleLine("total craft cost:", "missing reagent price(s)", 0.75, 0.75, 0.8, 1, 0.35, 0.35)
    end
    if eco.saleUnit then
        local saleLabel = (eco.quantity > 1)
            and string_format("ah sale (%.1fx @ %s):", eco.quantity, C.FormatMoneyCompact(eco.saleUnit))
            or "ah sale price:"
        tt:AddDoubleLine(saleLabel,
            C.FormatMoneyCompact(eco.sale) .. string_format(" |cff888888(-%s cut)|r", C.FormatMoneyCompact(eco.cut or 0)),
            0.75, 0.75, 0.8, 1, 1, 1)
    end
    if eco.net ~= nil then
        local hex = (eco.net >= 0) and "40e070" or "ff5555"
        local marginStr = eco.margin and (" (" .. C.FormatMargin(eco.margin) .. ")") or ""
        tt:AddDoubleLine("ah net profit:", string_format("|cff%s%s%s|r", hex, C.FormatMoneySigned(eco.net), marginStr),
            0.75, 0.75, 0.8, 1, 1, 1)
    end
    if eco.vendorNet ~= nil then
        local hex = (eco.vendorNet >= 0) and "40e070" or "ff5555"
        tt:AddDoubleLine("vendor sell net:", string_format("|cff%s%s|r", hex, C.FormatMoneySigned(eco.vendorNet)), 0.75,
            0.75, 0.8, 1, 1, 1)
    end
    if eco.sellRawBetter and eco.rawMatsAHValue then
        tt:AddLine(
        string_format("|cffffaa33note: raw mats resell for %s on ah (beats crafting)|r",
            C.FormatMoneyCompact(eco.rawMatsAHValue)), 1, 0.7, 0.25, true)
    end
    if eco.isOutlier and eco.outlierNote then
        tt:AddLine("|cffffaa33! price outlier detected: " .. eco.outlierNote .. "|r", 1, 0.7, 0.25, true)
    end

    tt:Show()
end

local function CreateProfitPanel(form)
    local p = _G.CreateFrame("Frame", nil, form, "BackdropTemplate")
    p:SetHeight(PANEL_HEIGHT)
    p:EnableMouse(true)
    common.apply_flat_backdrop(p, { 0.05, 0.05, 0.08, 0.92 }, { 0.22, 0.22, 0.28, 1 })

    local title = p:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    title:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -6)
    title:SetTextColor(1, 0.82, 0)
    title:SetText("craft profit")
    p.Title = title

    local radarBtn = MakeMicroButton(p, "radar", 44, function()
        if C.ToggleRadar then C.ToggleRadar() end
    end)
    radarBtn:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6, -4)
    p.RadarBtn = radarBtn

    local pinBtn = MakeMicroButton(p, "pin", 34, function()
        if p._recipeID and sfui.recipes and sfui.recipes.TogglePinRecipe then
            sfui.recipes.TogglePinRecipe(p._recipeID)
            UI.UpdatePanel(form, p._recipeInfo)
        end
    end)
    pinBtn:SetPoint("RIGHT", radarBtn, "LEFT", -4, 0)
    p.PinBtn = pinBtn

    local srcText = p:CreateFontString(nil, "OVERLAY", "SfuiFontDisableSmall")
    srcText:SetPoint("LEFT", title, "RIGHT", 6, 0)
    srcText:SetPoint("RIGHT", pinBtn, "LEFT", -4, 0)
    srcText:SetJustifyH("RIGHT")
    srcText:SetWordWrap(false)
    p.SrcText = srcText

    local line1 = p:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    line1:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    line1:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    line1:SetJustifyH("LEFT")
    line1:SetWordWrap(false)
    p.Line1 = line1

    local line2 = p:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    line2:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 0, -4)
    line2:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    line2:SetJustifyH("LEFT")
    line2:SetWordWrap(false)
    p.Line2 = line2

    local craftCb = MakeMicroCheck(p, "craft mats",
        function() return C.GetSetting("craftIntermediates") ~= false end,
        function(v) C.SetSetting("craftIntermediates", v) end)
    craftCb:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 6, 4)
    p.CraftCb = craftCb

    local vendorCb = MakeMicroCheck(p, "vendor net",
        function() return C.GetSetting("netBasis") == "vendor" end,
        function(v) C.SetSetting("netBasis", v and "vendor" or "ah") end)
    vendorCb:SetPoint("LEFT", craftCb.labelText, "RIGHT", 10, 0)
    p.VendorCb = vendorCb

    local warnText = p:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    warnText:SetPoint("LEFT", vendorCb.labelText, "RIGHT", 8, 0)
    warnText:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    warnText:SetJustifyH("RIGHT")
    warnText:SetWordWrap(false)
    p.WarnText = warnText

    -- Dock frame used only when SchematicForm lacks vertical room
    local dock = _G.CreateFrame("Frame", "SfuiCraftProfitDock", _G.ProfessionsFrame or form, "BackdropTemplate")
    dock:SetHeight(PANEL_HEIGHT + 6)
    common.apply_flat_backdrop(dock, { 0.04, 0.04, 0.06, 0.96 }, { 0.22, 0.22, 0.28, 1 })
    dock:Hide()
    p._dock = dock

    p:SetScript("OnEnter", OnPanelTooltipEnter)
    p:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    return p
end

local function ConsiderFrameBottom(lowest, widget, yAdjust)
    if not widget or not widget.IsShown or not widget:IsShown() then return lowest end
    if type(widget.GetBottom) ~= "function" then return lowest end
    local b = widget:GetBottom()
    if type(b) ~= "number" or issecretvalue(b) then return lowest end
    b = b + (yAdjust or 0)
    if not lowest or b < lowest then
        return b
    end
    return lowest
end

local function ScanExtraChildrenBottom(lowest, form, formBottom, formHeight, p, ...)
    local minAllowedBottom = formBottom + PANEL_BOTTOM
    local maxChildHeight = formHeight and (formHeight * 0.60) or nil
    for i = 1, select("#", ...) do
        local child = select(i, ...)
        if child and child ~= p
            and child ~= form.TrackRecipeCheckbox
            and child ~= form.AllocateBestQualityCheckbox
            and child ~= form.QualityDialog
            and child ~= form.Details
            and child ~= form.OutputIcon
            and child ~= form.FavoriteButton
            and child ~= form.Reagents
            and child ~= form.OptionalReagents
            and child ~= form.FinishingReagents
            and child.IsShown and child:IsShown()
            and type(child.GetBottom) == "function"
        then
            local b = child:GetBottom()
            local h = type(child.GetHeight) == "function" and child:GetHeight() or nil
            if type(b) == "number" and not issecretvalue(b)
                and b >= minAllowedBottom
                and (not maxChildHeight or type(h) ~= "number" or issecretvalue(h) or h <= maxChildHeight)
            then
                if not lowest or b < lowest then
                    lowest = b
                end
            end
        end
    end
    return lowest
end

local function AnchorProfitPanel(p, form)
    local dock = p._dock
    local slots = form.reagentSlots and form.reagentSlots[C.BasicReagentType()]
    local lowestBottom = nil

    if type(slots) == "table" and #slots > 0 then
        local idx = math_min(#slots, 4)                                   -- Blizzard stacks up to 4 per column
        lowestBottom = ConsiderFrameBottom(lowestBottom, slots[idx], -16) -- include sfuiCraftCost line
    end
    lowestBottom = ConsiderFrameBottom(lowestBottom, form.Reagents)
    lowestBottom = ConsiderFrameBottom(lowestBottom, form.OptionalReagents)
    lowestBottom = ConsiderFrameBottom(lowestBottom, form.FinishingReagents)

    local formBottom = type(form.GetBottom) == "function" and form:GetBottom() or nil
    local formHeight = type(form.GetHeight) == "function" and form:GetHeight() or nil
    if type(formBottom) == "number" and not issecretvalue(formBottom) and type(form.GetChildren) == "function" then
        lowestBottom = ScanExtraChildrenBottom(lowestBottom, form, formBottom, formHeight, p, form:GetChildren())
    end

    local room = (formBottom and lowestBottom) and (lowestBottom - formBottom - PANEL_BOTTOM - PANEL_GAP) or 120

    p:ClearAllPoints()
    if room >= PANEL_HEIGHT then
        if dock then dock:Hide() end
        if p:GetParent() ~= form then
            p:SetParent(form)
            p:SetFrameLevel((form:GetFrameLevel() or 1) + 5)
        end
        p:SetPoint("BOTTOMLEFT", form, "BOTTOMLEFT", PANEL_INSET, PANEL_BOTTOM)
        p:SetPoint("BOTTOMRIGHT", form, "BOTTOMRIGHT", -PANEL_INSET, PANEL_BOTTOM)
        p:SetHeight(PANEL_HEIGHT)
    else
        local outer = _G.ProfessionsFrame or form
        local formW = form:GetWidth() or 360
        local formLeft = form:GetLeft()
        local outerLeft = outer:GetLeft()
        local xOff = (formLeft and outerLeft) and (formLeft - outerLeft) or 0

        dock:ClearAllPoints()
        dock:SetPoint("TOPLEFT", outer, "BOTTOMLEFT", xOff, -3)
        dock:SetWidth(math_max(320, formW))
        dock:SetFrameStrata(outer:GetFrameStrata() or "HIGH")
        dock:SetFrameLevel((outer:GetFrameLevel() or 5) + 10)
        dock:Show()

        if p:GetParent() ~= dock then
            p:SetParent(dock)
            p:SetFrameLevel(dock:GetFrameLevel() + 2)
        end
        p:SetPoint("TOPLEFT", dock, "TOPLEFT", 3, -3)
        p:SetPoint("BOTTOMRIGHT", dock, "BOTTOMRIGHT", -3, 3)
    end
end

function UI.UpdatePanel(form, recipeInfo)
    if not form then return end
    local p = form.sfuiProfitPanel
    if not p then
        p = CreateProfitPanel(form)
        form.sfuiProfitPanel = p
    end

    if not C.IsEnabled() or not C.GetSetting("showPanel") or not recipeInfo or not recipeInfo.recipeID then
        p:Hide()
        if p._dock then p._dock:Hide() end
        return
    end

    local recipeID = recipeInfo.recipeID
    local eco = E and E.Get(recipeID)
    p._eco = eco
    p._recipeID = recipeID
    p._recipeInfo = recipeInfo

    local isPinned = sfui.recipes and sfui.recipes.IsRecipePinned and sfui.recipes.IsRecipePinned(recipeID)
    local pinLabel = isPinned and "unpin" or "pin"
    if type(p.PinBtn.SetText) == "function" then
        p.PinBtn:SetText(pinLabel)
    elseif p.PinBtn.fs then
        p.PinBtn.fs:SetText(pinLabel)
    end

    local srcStr = ""
    if eco and eco.source then
        srcStr = string_format("%s %s", eco.source, C.FormatAge(eco.age))
    else
        srcStr = "no ah data"
    end
    p.SrcText:SetText(srcStr)

    local costStr = (eco and eco.costComplete) and C.FormatMoneyCompact(eco.cost) or "|cffff5555?|r"
    local saleStr = (eco and eco.saleUnit) and C.FormatMoneyCompact((eco.sale or 0) - (eco.cut or 0)) or "|cff777777—|r"
    local soldStr = (eco and eco.soldPerDay) and string_format("%.1f/d", eco.soldPerDay) or "—"
    p.Line1:SetText(string_format("|cff9999aacost:|r %s   |cff9999aasale(-cut):|r %s   |cff9999aasold:|r %s", costStr,
        saleStr, soldStr))

    local net, margin, kind = E.PickNet(eco)
    local netLabel = (kind == "vendor") and "vendor net:" or "ah net:"
    local netStr = C.FormatProfitTag(net, margin, false, "both")
    local altBasisStr = ""
    if kind == "ah" and eco and eco.vendorNet ~= nil then
        local vHex = (eco.vendorNet >= 0) and "40e070" or "888888"
        altBasisStr = string_format("   |cff9999aa vendor:|r |cff%s%s|r", vHex, C.FormatMoneySigned(eco.vendorNet))
    elseif kind == "vendor" and eco and eco.net ~= nil then
        local aHex = (eco.net >= 0) and "40e070" or "888888"
        altBasisStr = string_format("   |cff9999aa ah:|r |cff%s%s|r", aHex, C.FormatMoneySigned(eco.net))
    end
    p.Line2:SetText(string_format("|cff9999aa%s|r %s%s", netLabel, netStr, altBasisStr))

    p.CraftCb:Sync()
    p.VendorCb:Sync()

    local warn = ""
    if eco and eco.isOutlier then
        warn = "|cffffaa33! outlier|r"
    elseif eco and eco.sellRawBetter then
        warn = "|cffffaa33sell raw|r"
    end
    p.WarnText:SetText(warn)

    AnchorProfitPanel(p, form)
    p:Show()

    if not p._reanchorPending and _G.C_Timer and type(_G.C_Timer.After) == "function" then
        p._reanchorPending = true
        _G.C_Timer.After(0, function()
            p._reanchorPending = false
            if form:IsShown() and (p:IsShown() or (p._dock and p._dock:IsShown())) then
                AnchorProfitPanel(p, form)
            end
        end)
    end
end

-- ── Setup & Refresh ──────────────────────────────────────────────────────────

function UI.RefreshAll()
    local pf = _G.ProfessionsFrame
    local page = pf and pf.CraftingPage
    if not page or not pf:IsShown() then
        if page and page.SchematicForm and page.SchematicForm.sfuiProfitPanel then
            local panel = page.SchematicForm.sfuiProfitPanel
            if panel._dock then panel._dock:Hide() end
        end
        return
    end

    local list = page.RecipeList
    if list and list.ScrollBox and type(list.ScrollBox.ForEachFrame) == "function" then
        list.ScrollBox:ForEachFrame(function(frame, elementData)
            if frame and frame.Label then
                local node = elementData or (type(frame.GetElementData) == "function" and frame:GetElementData())
                if node then
                    UI.UpdateRow(frame, node)
                end
            end
        end)
    end

    local form = page.SchematicForm
    if form then
        local info = (type(form.GetRecipeInfo) == "function") and form:GetRecipeInfo() or nil
        local eco = (info and info.recipeID) and E.Get(info.recipeID) or nil
        UpdateSlots(form, eco)
        UI.UpdatePanel(form, info)
    end
end

function UI.Setup()
    if UI.ready then return end
    local pf = _G.ProfessionsFrame
    local page = pf and pf.CraftingPage
    if not page or not page.RecipeList or not page.RecipeList.ScrollBox or not page.SchematicForm then
        return
    end
    UI.ready = true

    local scrollBox = page.RecipeList.ScrollBox
    local sbMixin = _G.ScrollBoxListMixin
    local initEvent = sbMixin and sbMixin.Event and sbMixin.Event.OnInitializedFrame
    if initEvent and type(scrollBox.RegisterCallback) == "function" then
        scrollBox:RegisterCallback(initEvent, function(_, frame, elementData)
            if frame and frame.Label then
                UI.UpdateRow(frame, elementData)
            end
        end, UI)
    elseif _G.ProfessionsRecipeListRecipeMixin and type(_G.ProfessionsRecipeListRecipeMixin.Init) == "function" and type(_G.hooksecurefunc) == "function" then
        _G.hooksecurefunc(_G.ProfessionsRecipeListRecipeMixin, "Init", function(row, node)
            UI.UpdateRow(row, node)
        end)
    end

    local form = page.SchematicForm
    if type(_G.hooksecurefunc) == "function" then
        _G.hooksecurefunc(form, "Init", function(self, recipeInfo)
            local eco = (recipeInfo and recipeInfo.recipeID) and E.Get(recipeInfo.recipeID) or nil
            UpdateSlots(self, eco)
            UI.UpdatePanel(self, recipeInfo)
        end)
    end

    pf:HookScript("OnHide", function()
        if form.sfuiProfitPanel and form.sfuiProfitPanel._dock then
            form.sfuiProfitPanel._dock:Hide()
        end
    end)

    UI.RefreshAll()
end

if sfui.events then
    if sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("ADDON_LOADED", function(_, loadedAddon)
            if loadedAddon == "Blizzard_Professions" then
                UI.Setup()
            end
        end)
        sfui.events.RegisterEvent("PLAYER_LOGIN", UI.Setup)
        sfui.events.RegisterEvent("TRADE_SKILL_SHOW", UI.Setup)
    end
    if sfui.events.RegisterMessage then
        sfui.events.RegisterMessage("SFUI_CRAFTING_PRICES_UPDATED", UI.RefreshAll)
        sfui.events.RegisterMessage("SFUI_CRAFTING_ITEMS_CACHED", UI.RefreshAll)
        sfui.events.RegisterMessage("SFUI_CRAFTING_SETTINGS_CHANGED", UI.RefreshAll)
    end
end
