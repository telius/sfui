local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.upgrades = sfui.upgrades or {}

-- Guard: Forever / Camelot only (never load on Retail)
if sfui.isRetail then
    return
end

local U                       = sfui.upgrades
local common                  = sfui.common
local theme                   = sfui.theme

local _G                      = _G
local CreateFrame             = _G.CreateFrame
local UIParent                = _G.UIParent
local UnitName                = _G.UnitName
local UnitLevel               = _G.UnitLevel
local UnitClass               = _G.UnitClass
local UnitRace                = _G.UnitRace
local UnitFactionGroup        = _G.UnitFactionGroup
local GetRealmName            = _G.GetNormalizedRealmName or _G.GetRealmName
local InCombatLockdown        = _G.InCombatLockdown
local IsShiftKeyDown          = _G.IsShiftKeyDown
local GetTime                 = _G.GetTime
local GetInventoryItemLink    = _G.GetInventoryItemLink
local GetInventoryItemTexture = _G.GetInventoryItemTexture
local UnitResistance          = _G.UnitResistance
local C_Timer                 = _G.C_Timer
local C_Map                   = _G.C_Map
local debugprofilestop        = _G.debugprofilestop

local coroutine               = _G.coroutine
local math                    = _G.math
local table                   = _G.table
local string                  = _G.string
local pairs                   = _G.pairs
local ipairs                  = _G.ipairs
local type                    = _G.type
local tonumber                = _G.tonumber
local tostring                = _G.tostring
local select                  = _G.select
local wipe                    = (sfui.common and sfui.common.wipe) or _G.wipe

local issecretvalue = sfui.safety.issecretvalue
    or (sfui.common and sfui.common.issecretvalue)
    or _G.issecretvalue
    or function() return false end

local I                       = U._internal
local UD                      = I.UD
local LEVEL_FILTER_OPTIONS    = I.LEVEL_FILTER_OPTIONS
local LEVEL_FILTER_BY_ID      = I.LEVEL_FILTER_BY_ID
local AH_GOLD_CAP_OPTIONS     = I.AH_GOLD_CAP_OPTIONS
local AH_GOLD_CAP_BY_VAL      = I.AH_GOLD_CAP_BY_VAL

local CONST                   = UD.CONST
local SLOT_DEFS               = UD.SLOT_DEFS
local SLOT_ID_TO_KEY          = UD.SLOT_ID_TO_KEY
local SLOT_KEY_TO_DEF         = UD.SLOT_KEY_TO_DEF
local EQUIP_LOC_VALID         = UD.EQUIP_LOC_VALID
local ACCESSORY_EQUIP_LOCS    = UD.ACCESSORY_EQUIP_LOCS
local EQUIP_LOC_TO_SLOT_KEY   = UD.EQUIP_LOC_TO_SLOT_KEY
local WIDE_MARGIN_SLOTS       = UD.WIDE_MARGIN_SLOTS
local RACE_MASK_BY_ID         = UD.RACE_MASK_BY_ID
local CLASS_MASK_BY_FILE      = UD.CLASS_MASK_BY_FILE
local CLASS_MAX_ARMOR         = UD.CLASS_MAX_ARMOR
local SHIELD_CLASSES          = UD.SHIELD_CLASSES
local RELIC_SUBCLASS_BY_CLASS = UD.RELIC_SUBCLASS_BY_CLASS

local DB                      = I.DB
local GetCharHidden           = I.GetCharHidden
local CountHidden             = I.CountHidden
local IsItemHidden            = I.IsItemHidden
local R                       = I.R
local LowerText               = I.LowerText
local HasEmptyTrinketSlot     = I.HasEmptyTrinketSlot
local IsBelowEquippedIlvlFloor = I.IsBelowEquippedIlvlFloor
local state                   = I.state
local sessionIndex            = I.sessionIndex
local ui                      = I.ui
local IsPanelVisible          = I.IsPanelVisible
local ClearSessionIndex       = I.ClearSessionIndex
local BitHas                  = I.BitHas
local HasQuestieDB            = I.HasQuestieDB
local HasTSM                  = I.HasTSM
local GetTSMBuyoutCopper      = I.GetTSMBuyoutCopper
local FormatCopperShort       = I.FormatCopperShort
local SafeGetItemInfo         = I.SafeGetItemInfo
local SafeGetItemLevel        = I.SafeGetItemLevel
local GetTooltip              = I.GetTooltip
local HideTooltip             = I.HideTooltip
local SetSquareIconCoords     = I.SetSquareIconCoords
local NormalizeCoords         = I.NormalizeCoords
local CanClassWearInstant     = I.CanClassWearInstant
local GetLevelWindow          = I.GetLevelWindow
local GetPlayerContext        = I.GetPlayerContext
local BuildDungeonCandidates  = I.BuildDungeonCandidates
local BuildCraftedAHCandidates = I.BuildCraftedAHCandidates
local EvaluateQuestieQuest    = I.EvaluateQuestieQuest
local EvaluateQuestieVendor   = I.EvaluateQuestieVendor
local EvaluateCandidateItem   = I.EvaluateCandidateItem
local RebuildGroupedResults   = I.RebuildGroupedResults
local SetItemHidden           = I.SetItemHidden
local ClearAllHidden          = I.ClearAllHidden
local PruneSourceFilterInPlace = I.PruneSourceFilterInPlace
local ScheduleUIRefresh       = I.ScheduleUIRefresh
local PromoteSlotLoads        = I.PromoteSlotLoads
local DrainOneLoadBatch       = I.DrainOneLoadBatch
local StartScanDriver         = I.StartScanDriver
local StartScan               = I.StartScan
local QueueCombatDirtyScan    = I.QueueCombatDirtyScan
local FormatPct               = I.FormatPct
local FormatSourceSummary     = I.FormatSourceSummary
local CanRunAction            = I.CanRunAction
local ExecuteSourceAction     = I.ExecuteSourceAction

local RefreshUI
local UpdateStatusLabel
local RenderVisibleRows
-- ─── Theme & Visual Styling ───────────────────────────────────────────────────
local function GetClassRoleListAndID()
    local specID = (common and common.get_current_spec_id and common.get_current_spec_id()) or 0
    local numID = tonumber(specID) or 0
    local classID = (sfui.gear and sfui.gear.GetClassicClassID and sfui.gear.GetClassicClassID(numID)) or numID
    local roles = sfui.gear and sfui.gear.CLASSIC_ROLES_BY_SPEC
        and (sfui.gear.CLASSIC_ROLES_BY_SPEC[numID] or (classID and sfui.gear.CLASSIC_ROLES_BY_SPEC[classID]))
    return roles, classID, specID
end

local function IsValidClassRole(roleKey)
    if type(roleKey) ~= "string" or roleKey == "" then return false end
    local rLow = LowerText(roleKey)
    local roles = GetClassRoleListAndID()
    if roles then
        for _, r in ipairs(roles) do
            if LowerText(r) == rLow then
                return true
            end
        end
    end
    return (sfui.gear and sfui.gear.ROLE_COLORS and sfui.gear.ROLE_COLORS[rLow] ~= nil) or false
end

local function EnsureRoleBarButtons()
    local bar = ui.roleBar
    if not bar then return end
    local roles, classID = GetClassRoleListAndID()
    ui.roleBtns = ui.roleBtns or {}
    if not roles or #roles == 0 then
        for _, btn in pairs(ui.roleBtns) do btn:Hide() end
        return
    end

    local count = #roles
    local gap = (count >= 4) and 2 or 3
    local btnW = math.floor((CONST.RAIL_W - (count - 1) * gap) / count)
    local roleColors = (sfui.gear and sfui.gear.ROLE_COLORS) or {}
    local curX = 0
    local activeMap = {}

    for i, rKey in ipairs(roles) do
        local rLow = LowerText(rKey)
        activeMap[rLow] = true
        local btn = ui.roleBtns[rLow]
        if not btn then
            btn = common.create_flat_button(bar, rLow, btnW, 20)
            btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

            local ico = btn:CreateTexture(nil, "ARTWORK")
            ico:SetSize(12, 12)
            ico:SetPoint("LEFT", btn, "LEFT", 4, 0)
            SetSquareIconCoords(ico)
            btn.ico = ico

            local pip = btn:CreateTexture(nil, "OVERLAY")
            pip:SetSize(4, 4)
            pip:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
            pip:Hide()
            btn.trackPip = pip

            local fs = btn.GetFontString and btn:GetFontString()
            if fs and fs.ClearAllPoints and fs.SetPoint then
                fs:ClearAllPoints()
                fs:SetPoint("LEFT", ico, "RIGHT", 3, 0)
                fs:SetPoint("RIGHT", btn, "RIGHT", -2, 0)
                if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
                if fs.SetFont then common.apply_font(fs, 10) end
            end

            local capturedRole = rLow
            btn:SetScript("OnClick", function(_, button)
                if button == "RightButton" or (IsShiftKeyDown and IsShiftKeyDown()) then
                    if sfui.gear and sfui.gear.ToggleTrackedRole then
                        sfui.gear.ToggleTrackedRole(capturedRole)
                    end
                    return
                end
                if U.SetTargetRole then
                    U.SetTargetRole(capturedRole)
                end
            end)
            btn:SetScript("OnEnter", function(self)
                local tip = GetTooltip()
                if not tip then return end
                local isTracked = sfui.gear and sfui.gear.IsRoleTracked and sfui.gear.IsRoleTracked(capturedRole)
                tip:SetOwner(self, "ANCHOR_TOP")
                tip:AddLine(capturedRole .. (isTracked and " [tracked]" or ""), self.roleColor[1], self.roleColor[2],
                    self.roleColor[3])
                tip:AddLine("left-click: browse " .. capturedRole .. " upgrades (vs best owned)", 0.8, 0.8, 0.8)
                tip:AddLine("shift-click or right-click: track / untrack", 0.65, 0.65, 0.70)
                tip:Show()
            end)
            btn:SetScript("OnLeave", function()
                HideTooltip()
            end)
            ui.roleBtns[rLow] = btn
        end

        btn.roleColor = roleColors[rLow] or { 0.85, 0.85, 0.90 }
        local actualW = (i == count) and (CONST.RAIL_W - curX) or btnW
        btn:SetSize(actualW, 20)
        btn:ClearAllPoints()
        btn:SetPoint("LEFT", bar, "LEFT", curX, 0)
        btn:SetText(rLow)
        if btn.ico and sfui.gear and sfui.gear.GetClassicRoleIcon then
            btn.ico:SetTexture(sfui.gear.GetClassicRoleIcon(classID, rLow))
        end
        btn:Show()
        curX = curX + actualW + gap
    end

    for k, btn in pairs(ui.roleBtns) do
        if not activeMap[k] then
            btn:Hide()
        end
    end
end

local function UpdateFilterVisuals()
    local db = DB()
    local hasQDB = HasQuestieDB()
    local hasTSM = HasTSM()

    if ui.levelDrop and ui.levelDrop.SetSelectedValue then
        ui.levelDrop:SetSelectedValue(db.levelFilter)
    end

    if ui.ahGoldDrop then
        if ui.ahGoldDrop.SetSelectedValue then
            ui.ahGoldDrop:SetSelectedValue(db.ahMaxGold or 0)
        end
        local showCap = hasTSM and (db.sources.ah == true)
        if ui.ahGoldDrop.SetShown then
            ui.ahGoldDrop:SetShown(showCap)
        elseif showCap then
            ui.ahGoldDrop:Show()
        else
            ui.ahGoldDrop:Hide()
        end
    end

    if ui.hiddenBtn then
        local hiddenCount = CountHidden()
        ui.hiddenBtn:SetText(hiddenCount > 0 and ("hidden (" .. tostring(hiddenCount) .. ")") or "hidden")
        if theme and theme.SetButtonSelected then
            theme.SetButtonSelected(ui.hiddenBtn, db.showHidden == true)
        end
        ui.hiddenBtn:SetAlpha((hiddenCount == 0 and not db.showHidden) and 0.65 or 1.0)
    end

    if ui.sourceBtns then
        local hasRecipes = (sfui.recipes_camelot ~= nil) and (type(sfui.recipes_camelot.outputs) == "table")
        for kind, btn in pairs(ui.sourceBtns) do
            local on
            if kind == "crafted" then
                on = R.IsCraftedEnabled(db)
            else
                on = (db.sources[kind] == true)
            end
            local available = (kind == "dungeon") or (kind == "rare" and sfui.rares_data ~= nil) or (kind == "quest")
                or (kind == "crafted" and hasRecipes)
                or (kind == "ah" and hasTSM)
                or (kind == "vendor" and hasQDB)
            if theme and theme.SetButtonSelected then
                theme.SetButtonSelected(btn, on and available)
            end
            btn:SetAlpha(available and 1.0 or 0.45)
        end
    end

    if ui.roleBar then
        EnsureRoleBarButtons()
        local ctx = state.lastContext or GetPlayerContext()
        local effRole = ctx and LowerText(ctx.roleLabel or "") or ""
        local inResist = (state.resistFilter ~= nil)
        local useAH = theme and theme.IsAuctionHouseButtonActive and theme.IsAuctionHouseButtonActive()
        for rLow, btn in pairs(ui.roleBtns or {}) do
            if btn:IsShown() then
                local isActive = (not inResist) and (rLow == effRole)
                local isTracked = sfui.gear and sfui.gear.IsRoleTracked and sfui.gear.IsRoleTracked(rLow)
                local c = btn.roleColor or { 0.85, 0.85, 0.90 }
                if theme and theme.SetButtonSelected then
                    theme.SetButtonSelected(btn, isActive)
                end
                if btn.trackPip then
                    if isTracked then
                        btn.trackPip:SetColorTexture(c[1], c[2], c[3], 1.0)
                        btn.trackPip:Show()
                    else
                        btn.trackPip:Hide()
                    end
                end
                local fs = btn.GetFontString and btn:GetFontString()
                if isActive then
                    if not useAH and btn.SetBackdropBorderColor then
                        btn:SetBackdropBorderColor(c[1], c[2], c[3], 1)
                    end
                    if fs and fs.SetTextColor then fs:SetTextColor(c[1], c[2], c[3], 1) end
                    btn:SetAlpha(1.0)
                else
                    if fs and fs.SetTextColor then fs:SetTextColor(0.82, 0.82, 0.86, 1) end
                    btn:SetAlpha(inResist and 0.65 or (isTracked and 0.92 or 0.80))
                end
            end
        end
    end

    if ui.resistBtns then
        local activeKey = state.resistFilter
        local useAH = theme and theme.IsAuctionHouseButtonActive and theme.IsAuctionHouseButtonActive()
        for _, def in ipairs(R.SCHOOLS) do
            local btn = ui.resistBtns[def.key]
            if btn then
                local isActive = (activeKey == def.key)
                if theme and theme.SetButtonSelected then
                    theme.SetButtonSelected(btn, isActive)
                end
                local fs = btn.GetFontString and btn:GetFontString()
                if isActive then
                    if not useAH and btn.SetBackdropBorderColor then
                        btn:SetBackdropBorderColor(def.color[1], def.color[2], def.color[3], 1)
                    end
                    if fs and fs.SetTextColor then
                        fs:SetTextColor(def.color[1], def.color[2], def.color[3], 1)
                    end
                    btn:SetAlpha(1.0)
                else
                    if fs and fs.SetTextColor then
                        fs:SetTextColor(0.82, 0.82, 0.86, 1)
                    end
                    btn:SetAlpha(activeKey and 0.72 or 0.90)
                end
            end
        end
    end

    if ui.anyArmorBtn then
        local showResist = (state.resistFilter ~= nil)
        if ui.anyArmorBtn.SetShown then
            ui.anyArmorBtn:SetShown(showResist)
        elseif showResist then
            ui.anyArmorBtn:Show()
        else
            ui.anyArmorBtn:Hide()
        end
        if showResist and theme and theme.SetButtonSelected then
            theme.SetButtonSelected(ui.anyArmorBtn, state.resistAnyArmor == true)
        end
    end

    R.UpdateEquippedLabel(db)
end

local function ApplyRowTheme(frame, pal)
    if not frame or not pal then return end
    local acc = pal.accentColor or { 0.85, 0.72, 0.42 }
    if ui.contextLabel and ui.contextLabel.SetTextColor then
        ui.contextLabel:SetTextColor(acc[1], acc[2], acc[3], 1)
    end
    for _, pane in ipairs({ ui.leftRail, ui.rightPane }) do
        if pane and theme and theme.ApplyContainerStyle then
            theme.ApplyContainerStyle(pane)
        end
    end
    UpdateFilterVisuals()
end

local function AcquireRow(idx)
    if ui.rowPool[idx] then
        return ui.rowPool[idx]
    end

    local row = CreateFrame("Button", nil, ui.scrollChild, "BackdropTemplate")
    row:SetHeight(CONST.ROW_H)
    if common and common.apply_flat_backdrop then
        common.apply_flat_backdrop(row, { 0.06, 0.06, 0.08, 0.72 }, { 0.14, 0.14, 0.18, 0.7 })
    end

    local hi = row:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints()
    hi:SetColorTexture(1, 1, 1, 0.05)

    local icoFrame = CreateFrame("Frame", nil, row, "BackdropTemplate")
    icoFrame:SetSize(36, 36)
    icoFrame:SetPoint("LEFT", row, "LEFT", 6, 0)
    if common and common.apply_flat_backdrop then
        common.apply_flat_backdrop(icoFrame, { 0.03, 0.03, 0.04, 0.95 }, { 0.35, 0.35, 0.35, 1 })
    end
    local ico = icoFrame:CreateTexture(nil, "ARTWORK")
    ico:SetPoint("TOPLEFT", icoFrame, "TOPLEFT", 1, -1)
    ico:SetPoint("BOTTOMRIGHT", icoFrame, "BOTTOMRIGHT", -1, 1)
    SetSquareIconCoords(ico)
    row.icoFrame = icoFrame
    row.icon = ico

    local starBtn = CreateFrame("Button", nil, row)
    starBtn:SetSize(22, 22)
    starBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    local starIcon = starBtn:CreateTexture(nil, "ARTWORK")
    starIcon:SetSize(16, 16)
    starIcon:SetPoint("CENTER", 0, 0)
    starIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_3")
    if starIcon.SetDesaturated then
        starIcon:SetDesaturated(true)
    end
    starIcon:SetAlpha(0.25)
    starBtn.starIcon = starIcon
    row.starBtn = starBtn

    local actionBtn = common.create_flat_button(row, "way", 56, 20)
    if sfui.dungeonjournal and sfui.dungeonjournal.ToggleWishlist then
        actionBtn:SetPoint("RIGHT", starBtn, "LEFT", -6, 0)
    else
        starBtn:Hide()
        actionBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    end
    row.actionBtn = actionBtn

    local pctFS = row:CreateFontString(nil, "OVERLAY", "SfuiFontNormal")
    common.apply_font(pctFS, 12)
    pctFS:SetPoint("RIGHT", actionBtn, "LEFT", -8, 0)
    pctFS:SetJustifyH("RIGHT")
    pctFS:SetWidth(54)
    row.pctText = pctFS

    local nameFS = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    common.apply_font(nameFS, 11)
    nameFS:SetPoint("TOPLEFT", icoFrame, "TOPRIGHT", 8, -3)
    nameFS:SetPoint("RIGHT", pctFS, "LEFT", -6, 0)
    nameFS:SetJustifyH("LEFT")
    nameFS:SetWordWrap(false)
    row.nameText = nameFS

    local srcFS = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    common.apply_font(srcFS, 10)
    srcFS:SetPoint("BOTTOMLEFT", icoFrame, "BOTTOMRIGHT", 8, 3)
    srcFS:SetPoint("RIGHT", pctFS, "LEFT", -6, 0)
    srcFS:SetJustifyH("LEFT")
    srcFS:SetWordWrap(false)
    srcFS:SetTextColor(0.68, 0.68, 0.72, 1)
    row.srcText = srcFS

    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, mouseBtn)
        local entry = self.entry
        if not entry then return end
        if mouseBtn == "RightButton" then
            SetItemHidden(entry.itemID, not IsItemHidden(entry.itemID))
            HideTooltip()
            return
        end
        if IsShiftKeyDown and IsShiftKeyDown() and entry.link and _G.ChatEdit_InsertLink then
            _G.ChatEdit_InsertLink(entry.link)
        end
    end)

    row:SetScript("OnEnter", function(self)
        local entry = self.entry
        if not entry or not entry.itemID then return end
        local tip = GetTooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_RIGHT")
        if entry.link and entry.link:find("|H", 1, true) and tip.SetHyperlink then
            tip:SetHyperlink(entry.link)
        elseif tip.SetItemByID then
            tip:SetItemByID(entry.itemID)
        elseif tip.SetHyperlink then
            tip:SetHyperlink("item:" .. tostring(entry.itemID))
        end
        tip:AddLine(" ")
        if entry.isResistEntry then
            local def = R.SCHOOL_BY_KEY[entry.resistSchool]
            local sc = (def and def.color) or { 0.85, 0.85, 0.90 }
            local resLine = (def and def.label or entry.resistSchool or "resist")
                .. " resistance: +" .. tostring(entry.resistValue or 0)
            if entry.equippedSlotResist ~= nil then
                local delta = entry.resistDelta or 0
                local dStr = (delta > 0 and ("+" .. tostring(delta))) or tostring(delta)
                resLine = resLine .. " (slot equipped: +" .. tostring(entry.equippedSlotResist) .. ", " .. dStr .. ")"
            end
            tip:AddLine(resLine, sc[1], sc[2], sc[3])
            if entry.resistAll then
                local others = {}
                for _, d in ipairs(R.SCHOOLS) do
                    if d.key ~= entry.resistSchool then
                        local v = entry.resistAll[d.key]
                        if v and v > 0 then
                            others[#others + 1] = "+" .. tostring(v) .. " " .. d.label
                        end
                    end
                end
                if #others > 0 then
                    tip:AddLine("other resists: " .. table.concat(others, ", "), 0.72, 0.82, 0.92, true)
                end
            end
            if entry.armorLabel then
                tip:AddLine("armor type: " .. entry.armorLabel .. " (below primary)", 0.85, 0.72, 0.45)
            end
        elseif entry.isUnrated then
            tip:AddLine("trinket · ilvl " .. tostring(entry.ilvl or 0) .. " (unrated)", 0.75, 0.82, 0.95)
        else
            tip:AddLine("upgrade: " .. FormatPct(entry.pctGain) .. " (" .. LowerText(entry.roleLabel or "dps") .. ")",
                0.35, 0.95, 0.45)
        end
        for i = 1, math.min(#entry.sources, 5) do
            tip:AddLine(FormatSourceSummary(entry.sources[i]), 0.78, 0.78, 0.82, true)
        end
        if #entry.sources > 5 then
            tip:AddLine("+" .. tostring(#entry.sources - 5) .. " more sources", 0.6, 0.6, 0.6)
        end
        tip:AddLine("shift-click to link in chat", 0.5, 0.75, 0.95)
        if entry.isHidden then
            tip:AddLine("right-click to restore item", 0.55, 0.90, 0.55)
        else
            tip:AddLine("right-click to hide item", 0.85, 0.60, 0.60)
        end
        tip:Show()
    end)
    row:SetScript("OnLeave", function()
        HideTooltip()
    end)

    starBtn:SetScript("OnEnter", function(self)
        local isWish = self.isWishlisted
        if not isWish and self.starIcon then
            self.starIcon:SetAlpha(0.7)
        end
        local tip = GetTooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_RIGHT")
        if isWish then
            tip:AddLine("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:14:14:0:0|t |cffcc44ffwishlisted item|r")
            tip:AddLine("click to remove from your loot wishlist.", 0.85, 0.85, 0.85)
            tip:AddLine("wishlisted items trigger special alert banners and sounds when dropped.", 0.6, 0.6, 0.6, true)
        else
            tip:AddLine("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:14:14:0:0|t |cffffffffadd to wishlist|r")
            tip:AddLine("click to track this item on your loot wishlist.", 0.85, 0.85, 0.85)
            tip:AddLine("triggers alerts and highlights whenever this item drops.", 0.6, 0.6, 0.6, true)
        end
        tip:Show()
    end)
    starBtn:SetScript("OnLeave", function(self)
        if not self.isWishlisted and self.starIcon then
            self.starIcon:SetAlpha(0.25)
        end
        HideTooltip()
    end)
    starBtn:SetScript("OnClick", function(self)
        local entry = row.entry
        if entry and entry.itemID and sfui.dungeonjournal and sfui.dungeonjournal.ToggleWishlist then
            local active = sfui.dungeonjournal.ToggleWishlist(entry.itemID)
            state.renderDirtyRev = (state.renderDirtyRev or 0) + 1
            self.isWishlisted = active
            if self.starIcon then
                if self.starIcon.SetDesaturated then
                    self.starIcon:SetDesaturated(not active)
                end
                self.starIcon:SetAlpha(active and 1.0 or 0.25)
            end
            if row.SetBackdropBorderColor then
                if active then
                    row:SetBackdropBorderColor(0.8, 0.27, 1.0, 0.7)
                else
                    row:SetBackdropBorderColor(0.14, 0.14, 0.18, 0.7)
                end
            end
            local tip = GetTooltip()
            if tip and tip.IsOwned and tip:IsOwned(self) then
                self:GetScript("OnEnter")(self)
            end
        end
    end)

    actionBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    actionBtn:SetScript("OnClick", function(self, btn)
        local src = self.src
        if src then
            ExecuteSourceAction(src, btn)
        end
    end)
    actionBtn:SetScript("OnEnter", function(self)
        local src = self.src
        if not src then return end
        local tip = GetTooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_TOP")
        if self.actionKind == "boss" then
            tip:AddLine("view boss in adventure guide", 1, 0.82, 0.2)
            tip:AddLine("left-click: switch to boss encounter & loot", 0.8, 0.8, 0.8)
            local wp = src.coords or src.entrance
            if wp and wp.mapID then
                tip:AddLine("right-click: set navigation waypoint", 0.4, 0.85, 1.0)
            end
        elseif self.actionKind == "rare" then
            tip:AddLine("view in rares tab", 1, 0.82, 0.2)
            tip:AddLine("left-click: open rare & loot", 0.8, 0.8, 0.8)
            if src.coords and src.coords.mapID then
                tip:AddLine("right-click: set navigation waypoint", 0.4, 0.85, 1.0)
            end
        elseif self.actionKind == "quest" then
            tip:AddLine("view quest in adventure guide", 1, 0.82, 0.2)
            tip:AddLine("left-click: switch to dungeon quest", 0.8, 0.8, 0.8)
            local wp = src.coords or src.entrance
            if wp and wp.mapID then
                tip:AddLine("right-click: set navigation waypoint", 0.4, 0.85, 1.0)
            end
        elseif self.actionKind == "recipe" then
            tip:AddLine("open in recipe browser", 1, 0.82, 0.2)
            tip:AddLine("left-click: view crafting recipe & mats", 0.8, 0.8, 0.8)
        else
            tip:AddLine("set navigation waypoint", 1, 0.82, 0.2)
            tip:AddLine("left-click: track location on map & compass", 0.8, 0.8, 0.8)
        end
        tip:Show()
    end)
    actionBtn:SetScript("OnLeave", function()
        HideTooltip()
    end)

    ui.rowPool[idx] = row
    return row
end

UpdateStatusLabel = function()
    if not ui.statusLabel or not IsPanelVisible() then return end
    local db = DB()
    local ctx = state.lastContext or GetPlayerContext()
    local schoolDef = state.resistFilter and R.SCHOOL_BY_KEY[state.resistFilter]
    if InCombatLockdown and InCombatLockdown() and state.isDirty then
        ui.statusLabel:SetText("|cffff9944in combat — scan paused until combat ends|r")
    elseif state.isScanning and state.scanTotal > 0 then
        local pct = math.floor((state.scanProgress / state.scanTotal) * 100)
        if schoolDef then
            ui.statusLabel:SetText(string.format("|cff88ccffscanning for %s resist... %d%% (%d items)|r",
                schoolDef.label, pct, #state.results.all))
        else
            ui.statusLabel:SetText(string.format("|cff88ccffscanning questiedb... %d%% (%d upgrades)|r", pct,
                #state.results.all))
        end
    elseif state.pendingLoadCount > 0 then
        if schoolDef then
            ui.statusLabel:SetText(string.format("|cff88ccffloading %d items... (%d %s resist)|r",
                state.pendingLoadCount, #state.results.all, schoolDef.label))
        else
            ui.statusLabel:SetText(string.format("|cff88ccffloading %d items... (%d upgrades)|r", state.pendingLoadCount,
                #state.results.all))
        end
    elseif schoolDef then
        local suffix = HasQuestieDB() and "" or " · questiedb not loaded (adventure guide only)"
        local armorDesc
        if state.resistAnyArmor then
            armorDesc = "any armor"
        else
            local _, _, primA = R.GetProperArmorRange(ctx.classFile, ctx.playerLevel, state.lastMaxLvl,
                state.lastEquipOnly)
            armorDesc = R.ARMOR_LABELS[primA] or "all armor"
        end
        ui.statusLabel:SetText(string.format("%d %s resist items · lvl 1-%d · %s%s",
            #state.results.all, schoolDef.label, state.lastMaxLvl, armorDesc, suffix))
    else
        local suffix = HasQuestieDB() and "" or " · questiedb not loaded (adventure guide only)"
        local rangeDesc = (db.levelFilter == "all_equippable")
            and string.format("all equippable (lvl 1-%d)", state.lastMaxLvl)
            or string.format("lvl %d-%d", state.lastMinLvl, state.lastMaxLvl)
        ui.statusLabel:SetText(string.format("%d upgrades · %s · %s%s",
            #state.results.all, rangeDesc, LowerText(ctx.roleLabel or "dps"), suffix))
    end
end

local function ApplySlotButtonSelection(slotKey, isSelected, acc)
    local btn = slotKey and ui.slotBtns[slotKey]
    if not btn then return end
    if not acc then
        local pal = (theme and theme.GetPalette and theme.GetPalette()) or {}
        acc = pal.accentColor or { 0.85, 0.72, 0.42 }
    end
    if isSelected then
        btn:SetBackdropBorderColor(acc[1], acc[2], acc[3], 1)
        btn:SetBackdropColor(acc[1] * 0.22, acc[2] * 0.22, acc[3] * 0.22, 0.92)
    else
        btn:SetBackdropBorderColor(0.16, 0.16, 0.20, 0.65)
        btn:SetBackdropColor(0.06, 0.06, 0.08, 0.72)
    end
end

RenderVisibleRows = function()
    if not ui.scrollChild or not IsPanelVisible() then return end
    local db = DB()
    local selectedSlot = db.selectedSlot
    if not SLOT_KEY_TO_DEF[selectedSlot] then
        selectedSlot = "all"
    end

    local list = (selectedSlot == "all") and state.results.all or (state.results.bySlot[selectedSlot] or {})
    local showSlotTag = (selectedSlot == "all")
    local rowStep = CONST.ROW_H + CONST.ROW_GAP
    local totalH = math.max(1, #list * rowStep)
    if ui._lastRenderCount ~= #list then
        ui.scrollChild:SetHeight(totalH)
    end

    local rawH = (ui.scroll and ui.scroll.GetHeight and ui.scroll:GetHeight()) or 0
    local viewH = (rawH and rawH >= 100) and rawH or 440
    local rawScroll = (ui.scroll and ui.scroll.GetVerticalScroll and ui.scroll:GetVerticalScroll()) or 0
    local maxScroll = math.max(0, totalH - viewH)
    local scrollTop = math.max(0, math.min(maxScroll, rawScroll))
    local firstIdx = math.max(1, math.floor(scrollTop / rowStep) + 1)
    local lastIdx = math.min(#list, firstIdx + math.ceil(viewH / rowStep) + 1)
    local isBusy = (state.isScanning == true) or (state.pendingLoadCount > 0)

    if ui._lastRenderSlot == selectedSlot
        and ui._lastRenderFirst == firstIdx
        and ui._lastRenderLast == lastIdx
        and ui._lastRenderCount == #list
        and ui._lastRenderRev == state.renderDirtyRev
        and ui._lastRenderBusy == isBusy
    then
        return
    end
    ui._lastRenderSlot = selectedSlot
    ui._lastRenderFirst = firstIdx
    ui._lastRenderLast = lastIdx
    ui._lastRenderCount = #list
    ui._lastRenderRev = state.renderDirtyRev
    ui._lastRenderBusy = isBusy

    local hasWishlistAPI = (sfui.dungeonjournal and sfui.dungeonjournal.ToggleWishlist ~= nil)
    local isWishFn = sfui.dungeonjournal and sfui.dungeonjournal.IsWishlisted
    local poolIdx = 0

    for i = firstIdx, lastIdx do
        local entry = list[i]
        poolIdx = poolIdx + 1
        local row = AcquireRow(poolIdx)
        local yOfs = (i - 1) * rowStep
        row.entry = entry
        if row._lastYOfs ~= yOfs then
            row._lastYOfs = yOfs
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", ui.scrollChild, "TOPLEFT", 2, -yOfs)
            row:SetPoint("TOPRIGHT", ui.scrollChild, "TOPRIGHT", -2, -yOfs)
        end

        local altBg = (i % 2 == 0) and 0.08 or 0.055
        row:SetBackdropColor(altBg, altBg, altBg + 0.02, 0.78)
        row:SetAlpha(entry.isHidden and 0.50 or 1.0)

        row.icon:SetTexture(entry.icon or 134400)
        local qr, qg, qb = 1, 1, 1
        if common and common.get_item_quality_color then
            qr, qg, qb = common.get_item_quality_color(entry.quality or 1)
        end
        row.icoFrame:SetBackdropBorderColor(qr, qg, qb, 0.95)

        local titleHex = sfui.colors.rgb_to_hex(qr, qg, qb)
        local title = "|cff" .. titleHex .. (entry.name or ("item #" .. tostring(entry.itemID))) .. "|r"

        if showSlotTag then
            local slotDef = SLOT_KEY_TO_DEF[entry.slotKey]
            local sLbl = (slotDef and slotDef.label) or entry.slotKey or ""
            title = title .. "  |cff7a99bb[" .. sLbl .. "]|r"
        end
        if entry.reqLevel and entry.reqLevel > 0 then
            if entry.requiresHigherLevel then
                title = title .. "  |cffffbb44lvl " .. tostring(entry.reqLevel) .. "|r"
            else
                title = title .. "  |cff888888lvl " .. tostring(entry.reqLevel) .. "|r"
            end
        end
        if entry.isResistEntry and entry.armorLabel then
            title = title .. "  |cff9999aa[" .. entry.armorLabel .. "]|r"
        end
        if entry.isResistEntry and entry.isEquipped then
            title = title .. "  |cff66ddaa[equipped]|r"
        end
        local setMeta = sfui.sets_camelot and sfui.sets_camelot.GetItemSetInfo and
        sfui.sets_camelot.GetItemSetInfo(entry.itemID)
        if setMeta and setMeta.badgeTag then
            title = title .. "  |cff" .. (setMeta.badgeColor or "44ddaa") .. "[" .. setMeta.badgeTag .. "]|r"
        end
        if entry.isHidden then
            title = title .. "  |cffaa6666[hidden]|r"
        end
        row.nameText:SetText(title)

        local primarySrc = entry.sources and entry.sources[1]
        local srcLine = primarySrc and FormatSourceSummary(primarySrc) or "unknown source"
        if entry.sources and #entry.sources > 1 then
            srcLine = srcLine .. " |cff88aacc(+" .. tostring(#entry.sources - 1) .. ")|r"
        end
        row.srcText:SetText(srcLine)

        if entry.isResistEntry then
            local schoolDef = R.SCHOOL_BY_KEY[entry.resistSchool]
            local sc = (schoolDef and schoolDef.color) or { 0.85, 0.85, 0.90 }
            row.pctText:SetText("+" .. tostring(entry.resistValue or 0))
            if entry.requiresHigherLevel then
                row.pctText:SetTextColor(sc[1] * 0.75, sc[2] * 0.75, sc[3] * 0.75, 1)
            else
                row.pctText:SetTextColor(sc[1], sc[2], sc[3], 1)
            end
        elseif entry.isUnrated then
            row.pctText:SetText("ilvl " .. tostring(entry.ilvl or 0))
            if entry.requiresHigherLevel then
                row.pctText:SetTextColor(0.78, 0.70, 0.48, 1)
            else
                row.pctText:SetTextColor(0.75, 0.82, 0.95, 1)
            end
        else
            row.pctText:SetText(FormatPct(entry.pctGain))
            if entry.requiresHigherLevel then
                row.pctText:SetTextColor(0.65, 0.85, 0.45, 1)
            else
                row.pctText:SetTextColor(0.32, 0.95, 0.42, 1)
            end
        end

        local isWish = (isWishFn and isWishFn(entry.itemID)) == true
        if row.starBtn then
            if hasWishlistAPI then
                row.starBtn:Show()
                row.starBtn.isWishlisted = isWish
                if row.starBtn.starIcon then
                    if row.starBtn.starIcon.SetDesaturated then
                        row.starBtn.starIcon:SetDesaturated(not isWish)
                    end
                    row.starBtn.starIcon:SetAlpha(isWish and 1.0 or 0.25)
                end
                if row.actionBtn and row._lastHasWishAPI ~= true then
                    row._lastHasWishAPI = true
                    row.actionBtn:ClearAllPoints()
                    row.actionBtn:SetPoint("RIGHT", row.starBtn, "LEFT", -6, 0)
                end
            else
                row.starBtn:Hide()
                if row.actionBtn and row._lastHasWishAPI ~= false then
                    row._lastHasWishAPI = false
                    row.actionBtn:ClearAllPoints()
                    row.actionBtn:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                end
            end
        end
        if row.SetBackdropBorderColor then
            if isWish then
                row:SetBackdropBorderColor(0.8, 0.27, 1.0, 0.7)
            else
                row:SetBackdropBorderColor(0.14, 0.14, 0.18, 0.7)
            end
        end

        local canAct, actLabel = CanRunAction(primarySrc)
        if canAct then
            row.actionBtn.src = primarySrc
            row.actionBtn.actionKind = actLabel
            row.actionBtn:SetText(actLabel)
            row.actionBtn:Show()
        else
            row.actionBtn.src = nil
            row.actionBtn.actionKind = nil
            row.actionBtn:Hide()
        end

        row:Show()
    end

    for i = poolIdx + 1, #ui.rowPool do
        ui.rowPool[i]:Hide()
    end

    if ui.emptyText then
        if #list == 0 then
            if state.isScanning or state.pendingLoadCount > 0 then
                if state.resistFilter then
                    ui.emptyText:SetText("scanning for " .. state.resistFilter .. " resist gear...")
                else
                    ui.emptyText:SetText("scanning for upgrades in your level range...")
                end
            elseif not db.sources.dungeon and not db.sources.quest and not db.sources.vendor
                and not R.IsCraftedEnabled(db) and not (db.sources.ah and HasTSM())
            then
                ui.emptyText:SetText("all upgrade sources are disabled")
            elseif state.resistFilter then
                ui.emptyText:SetText("no " .. state.resistFilter .. " resist gear found in this slot / level range")
            elseif selectedSlot == "trinket" then
                ui.emptyText:SetText("no available trinkets in this level range")
            else
                ui.emptyText:SetText("no upgrades found in this slot / level range")
            end
            ui.emptyText:Show()
        else
            ui.emptyText:Hide()
        end
    end
end

RefreshUI = function()
    if not IsPanelVisible() then return end
    local db = DB()
    local pal = (theme and theme.GetPalette and theme.GetPalette()) or {}
    local acc = pal.accentColor or { 0.85, 0.72, 0.42 }
    local ctx = state.lastContext or GetPlayerContext()
    local schoolDef = state.resistFilter and R.SCHOOL_BY_KEY[state.resistFilter]

    UpdateFilterVisuals()

    if ui.contextLabel then
        ui.contextLabel:SetText("lvl " .. tostring(ctx.playerLevel) .. " · " .. LowerText(ctx.roleLabel or "dps"))
    end

    UpdateStatusLabel()

    local selectedSlot = db.selectedSlot
    if not SLOT_KEY_TO_DEF[selectedSlot] then
        selectedSlot = "all"
        db.selectedSlot = "all"
    end
    ui.selectedSlotKey = selectedSlot

    local cachedSlots = ctx.equippedSlots
    for _, def in ipairs(SLOT_DEFS) do
        local btn = ui.slotBtns[def.key]
        if btn then
            ApplySlotButtonSelection(def.key, def.key == selectedSlot, acc)

            if def.key == "all" then
                btn.badgeText:SetText("(" .. tostring(#state.results.all) .. ")")
                if #state.results.all > 0 then
                    if schoolDef then
                        local sc = schoolDef.color
                        btn.badgeText:SetTextColor(sc[1], sc[2], sc[3], 1)
                    else
                        btn.badgeText:SetTextColor(acc[1], acc[2], acc[3], 1)
                    end
                else
                    btn.badgeText:SetTextColor(0.5, 0.5, 0.55, 1)
                end
            else
                local eqTex, eqIlvl = nil, 0
                local cached = cachedSlots and cachedSlots[def.key]
                if cached then
                    eqTex = cached.tex
                    eqIlvl = cached.ilvl or 0
                elseif def.slotIDs then
                    local bestEqIlvl = nil
                    for _, sID in ipairs(def.slotIDs) do
                        local link = GetInventoryItemLink and GetInventoryItemLink("player", sID)
                        local tex = GetInventoryItemTexture and GetInventoryItemTexture("player", sID)
                        local ilvl = link and SafeGetItemLevel(link, 0) or 0
                        if not bestEqIlvl or ilvl < bestEqIlvl then
                            bestEqIlvl = ilvl
                            eqIlvl = ilvl
                            eqTex = tex
                        end
                    end
                end
                if eqTex then
                    btn.icon:SetTexture(eqTex)
                    btn.icon:SetAlpha(1.0)
                else
                    btn.icon:SetTexture(nil)
                    btn.icon:SetAlpha(0.15)
                end
                if eqIlvl > 0 then
                    btn.ilvlText:SetText("i" .. tostring(eqIlvl))
                else
                    btn.ilvlText:SetText("")
                end

                if schoolDef then
                    local best = state.results.bestBySlot[def.key]
                    if best then
                        btn.badgeText:SetText("+" .. tostring(best.resistValue or 0))
                        local sc = schoolDef.color
                        if best.requiresHigherLevel then
                            btn.badgeText:SetTextColor(sc[1] * 0.75, sc[2] * 0.75, sc[3] * 0.75, 1)
                        else
                            btn.badgeText:SetTextColor(sc[1], sc[2], sc[3], 1)
                        end
                    else
                        btn.badgeText:SetText("-")
                        btn.badgeText:SetTextColor(0.45, 0.45, 0.50, 1)
                    end
                elseif def.key == "trinket" then
                    local tCount = #(state.results.bySlot.trinket or {})
                    if tCount > 0 then
                        btn.badgeText:SetText("(" .. tostring(tCount) .. ")")
                        if HasEmptyTrinketSlot() then
                            btn.badgeText:SetTextColor(0.32, 0.95, 0.42, 1)
                        else
                            btn.badgeText:SetTextColor(acc[1], acc[2], acc[3], 1)
                        end
                    else
                        btn.badgeText:SetText("-")
                        btn.badgeText:SetTextColor(0.45, 0.45, 0.50, 1)
                    end
                else
                    local best = state.results.bestBySlot[def.key]
                    if best then
                        btn.badgeText:SetText(FormatPct(best.pctGain))
                        if best.requiresHigherLevel then
                            btn.badgeText:SetTextColor(0.65, 0.85, 0.45, 1)
                        else
                            btn.badgeText:SetTextColor(0.32, 0.95, 0.42, 1)
                        end
                    else
                        btn.badgeText:SetText("-")
                        btn.badgeText:SetTextColor(0.45, 0.45, 0.50, 1)
                    end
                end
            end
        end
    end

    state.renderDirtyRev = (state.renderDirtyRev or 0) + 1
    RenderVisibleRows()
end

I.RefreshUI = RefreshUI
I.UpdateStatusLabel = UpdateStatusLabel

-- ─── Panel & Window Construction ──────────────────────────────────────────────
local function BuildPanelContents(container, insetX, topY, bottomInset)
    if not container or ui.leftRail then return end

    local db = DB()
    local baseLevel = container:GetFrameLevel() or 1

    -- ── Filter Bar ──
    local filterBar = CreateFrame("Frame", nil, container)
    filterBar:SetPoint("TOPLEFT", container, "TOPLEFT", insetX + 2, topY - 2)
    filterBar:SetPoint("TOPRIGHT", container, "TOPRIGHT", -(insetX + 2), topY - 2)
    filterBar:SetHeight(26)
    filterBar:SetFrameLevel(baseLevel + 5)

    local contextLabel = filterBar:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    common.apply_font(contextLabel, 11)
    contextLabel:SetPoint("LEFT", filterBar, "LEFT", 2, 0)
    ui.contextLabel = contextLabel

    local levelDrop = common.create_dropdown(filterBar, 142, LEVEL_FILTER_OPTIONS, function(val)
        if LEVEL_FILTER_BY_ID[val] then
            DB().levelFilter = val
            StartScan(true)
        end
    end, db.levelFilter, nil, 176)
    levelDrop:SetPoint("LEFT", contextLabel, "RIGHT", 10, 0)
    levelDrop.tooltip = "choose which character level range to search for upgrades"
    ui.levelDrop = levelDrop

    local ahGoldDrop = common.create_dropdown(filterBar, 100, AH_GOLD_CAP_OPTIONS, function(val)
        if AH_GOLD_CAP_BY_VAL[val] then
            DB().ahMaxGold = val
            StartScan(true)
        end
    end, db.ahMaxGold or 0, nil, 124)
    ahGoldDrop:SetPoint("LEFT", levelDrop, "RIGHT", 6, 0)
    ahGoldDrop.tooltip = "maximum buyout price for auction house upgrades (tsm)"
    ui.ahGoldDrop = ahGoldDrop

    local scanBtn = common.create_flat_button(filterBar, "scan", 42, 20)
    scanBtn:SetPoint("RIGHT", filterBar, "RIGHT", -2, 0)
    scanBtn:SetScript("OnClick", function()
        StartScan(true)
    end)
    ui.scanBtn = scanBtn

    ui.sourceBtns = {}
    local sourceDefs = {
        { kind = "ah",      label = "ah",      w = 28, desc = "boe items on the ah (tsm)" },
        { kind = "crafted", label = "craft",   w = 44, desc = "craftable items from recipe browser" },
        { kind = "vendor",  label = "vendor",  w = 50, desc = "vendors from questiedb" },
        { kind = "quest",   label = "quest",   w = 46, desc = "dungeon & world quest rewards" },
        { kind = "rare",    label = "rare",    w = 36, desc = "rare & treasure drops from the rares tab" },
        { kind = "dungeon", label = "dungeon", w = 58, desc = "boss drops from adventure guide" },
    }
    local anchorRight = scanBtn
    for _, sDef in ipairs(sourceDefs) do
        local sBtn = common.create_flat_button(filterBar, sDef.label or sDef.kind, sDef.w, 20)
        sBtn:SetPoint("RIGHT", anchorRight, "LEFT", -4, 0)
        sBtn:SetScript("OnClick", function()
            local udb = DB()
            local nowEnabled
            if sDef.kind == "crafted" and state.resistFilter ~= nil then
                nowEnabled = not R.IsCraftedEnabled(udb)
                state.resistCraftedOverride = nowEnabled
            else
                nowEnabled = not udb.sources[sDef.kind]
                udb.sources[sDef.kind] = nowEnabled
            end
            if not nowEnabled and not state.isScanning and not state.isDirty and not state.coroutine then
                PruneSourceFilterInPlace(sDef.kind)
            else
                StartScan(true)
            end
        end)
        sBtn:SetScript("OnEnter", function(self)
            local tip = GetTooltip()
            if not tip then return end
            tip:SetOwner(self, "ANCHOR_TOP")
            tip:AddLine(sDef.kind .. " source", 1, 0.82, 0.2)
            tip:AddLine(sDef.desc, 0.8, 0.8, 0.8)
            if sDef.kind == "vendor" and not HasQuestieDB() then
                tip:AddLine("requires questiedb addon", 1, 0.35, 0.35)
            elseif sDef.kind == "ah" and not HasTSM() then
                tip:AddLine("requires tradeskillmaster addon", 1, 0.35, 0.35)
            elseif sDef.kind == "crafted" and not (sfui.recipes_camelot and type(sfui.recipes_camelot.outputs) == "table") then
                tip:AddLine("requires camelot recipe database", 1, 0.35, 0.35)
            elseif sDef.kind == "rare" and not sfui.rares_data then
                tip:AddLine("requires camelot rares database", 1, 0.35, 0.35)
            end
            tip:Show()
        end)
        sBtn:SetScript("OnLeave", function()
            HideTooltip()
        end)
        ui.sourceBtns[sDef.kind] = sBtn
        anchorRight = sBtn
    end

    local hiddenBtn = common.create_flat_button(filterBar, "hidden", 72, 20)
    hiddenBtn:SetPoint("RIGHT", ui.sourceBtns.dungeon, "LEFT", -6, 0)
    hiddenBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    hiddenBtn:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then
            ClearAllHidden()
        else
            local udb = DB()
            udb.showHidden = not udb.showHidden
            RebuildGroupedResults()
            RefreshUI()
        end
    end)
    hiddenBtn:SetScript("OnEnter", function(self)
        local tip = GetTooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_TOP")
        tip:AddLine("hidden items", 1, 0.82, 0.2)
        tip:AddLine("left-click: toggle showing hidden items", 0.8, 0.8, 0.8)
        tip:AddLine("right-click: restore all hidden items", 0.8, 0.8, 0.8)
        tip:Show()
    end)
    hiddenBtn:SetScript("OnLeave", function()
        HideTooltip()
    end)
    ui.hiddenBtn = hiddenBtn

    -- ── Status Line ──
    local statusLabel = container:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    common.apply_font(statusLabel, 10)
    statusLabel:SetPoint("TOPLEFT", container, "TOPLEFT", insetX + 4, topY - 30)
    statusLabel:SetPoint("TOPRIGHT", container, "TOPRIGHT", -(insetX + 4), topY - 30)
    statusLabel:SetJustifyH("LEFT")
    statusLabel:SetWordWrap(false)
    statusLabel:SetTextColor(0.68, 0.68, 0.72, 1)
    ui.statusLabel = statusLabel

    -- ── Role Target Switcher Bar (above Left Slot Rail) ──
    local roleBar = CreateFrame("Frame", nil, container)
    roleBar:SetPoint("TOPLEFT", container, "TOPLEFT", insetX, topY - 48)
    roleBar:SetSize(CONST.RAIL_W, 24)
    roleBar:SetFrameLevel(baseLevel + 4)
    ui.roleBar = roleBar
    EnsureRoleBarButtons()

    -- ── Left Slot Rail ──
    local leftRail = CreateFrame("Frame", nil, container, "BackdropTemplate")
    leftRail:SetPoint("TOPLEFT", roleBar, "BOTTOMLEFT", 0, -4)
    leftRail:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", insetX, bottomInset)
    leftRail:SetWidth(CONST.RAIL_W)
    leftRail:SetFrameLevel(baseLevel + 2)
    if theme and theme.ApplyContainerStyle then
        theme.ApplyContainerStyle(leftRail)
    elseif common and common.apply_flat_backdrop then
        common.apply_flat_backdrop(leftRail, { 0.04, 0.04, 0.05, 0.9 }, { 0.18, 0.18, 0.22, 1 })
    end
    ui.leftRail = leftRail

    local ySlot = 4
    for _, def in ipairs(SLOT_DEFS) do
        local sBtn = CreateFrame("Button", nil, leftRail, "BackdropTemplate")
        sBtn:SetHeight(CONST.SLOT_BTN_H)
        sBtn:SetPoint("TOPLEFT", leftRail, "TOPLEFT", 4, -ySlot)
        sBtn:SetPoint("TOPRIGHT", leftRail, "TOPRIGHT", -4, -ySlot)
        if common and common.apply_flat_backdrop then
            common.apply_flat_backdrop(sBtn, { 0.06, 0.06, 0.08, 0.72 }, { 0.16, 0.16, 0.20, 0.65 })
        end

        local sHi = sBtn:CreateTexture(nil, "HIGHLIGHT")
        sHi:SetAllPoints()
        sHi:SetColorTexture(1, 1, 1, 0.05)

        if def.key ~= "all" then
            local ico = sBtn:CreateTexture(nil, "ARTWORK")
            ico:SetSize(18, 18)
            ico:SetPoint("LEFT", sBtn, "LEFT", 5, 0)
            SetSquareIconCoords(ico)
            sBtn.icon = ico
        end

        local badge = sBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        common.apply_font(badge, 10)
        badge:SetPoint("RIGHT", sBtn, "RIGHT", -6, 0)
        badge:SetJustifyH("RIGHT")
        sBtn.badgeText = badge

        local ilvlFS = sBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        common.apply_font(ilvlFS, 10)
        ilvlFS:SetPoint("RIGHT", badge, "LEFT", -6, 0)
        ilvlFS:SetTextColor(0.55, 0.55, 0.60, 1)
        sBtn.ilvlText = ilvlFS

        local lbl = sBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        common.apply_font(lbl, 11)
        if sBtn.icon then
            lbl:SetPoint("LEFT", sBtn.icon, "RIGHT", 6, 0)
        else
            lbl:SetPoint("LEFT", sBtn, "LEFT", 8, 0)
        end
        lbl:SetPoint("RIGHT", ilvlFS, "LEFT", -4, 0)
        lbl:SetJustifyH("LEFT")
        lbl:SetWordWrap(false)
        lbl:SetText(def.label)
        lbl:SetTextColor(0.92, 0.92, 0.95, 1)

        sBtn:SetScript("OnClick", function()
            local prevSlot = ui.selectedSlotKey or DB().selectedSlot
            DB().selectedSlot = def.key
            ui.selectedSlotKey = def.key
            if ui.scroll and ui.scroll.SetVerticalScroll then
                ui.scroll:SetVerticalScroll(0)
            end
            PromoteSlotLoads(def.key)
            if prevSlot and prevSlot ~= def.key then
                ApplySlotButtonSelection(prevSlot, false)
            end
            ApplySlotButtonSelection(def.key, true)
            if UpdateStatusLabel then UpdateStatusLabel() end
            RenderVisibleRows()
        end)
        sBtn:SetScript("OnEnter", function(self)
            local tip = GetTooltip()
            if not tip then return end
            tip:SetOwner(self, "ANCHOR_RIGHT")
            if def.key == "all" or not def.slotIDs then
                tip:AddLine("all equipment slots", 1, 0.82, 0.2)
                tip:AddLine("shows highest % upgrades across every slot", 0.8, 0.8, 0.8)
            else
                local shownItem = false
                local ctx = state.lastContext
                local baselineLinks = ctx and ctx.isNonActiveRole and ctx.equippedLinksBySlot and
                ctx.equippedLinksBySlot[def.key]
                if baselineLinks then
                    for _, link in ipairs(baselineLinks) do
                        if not shownItem and tip.SetHyperlink then
                            tip:SetHyperlink(link)
                            shownItem = true
                        else
                            local n2 = SafeGetItemInfo(link)
                            tip:AddLine("second slot: " .. LowerText(n2 or link), 0.78, 0.78, 0.82)
                        end
                    end
                    if not shownItem then
                        tip:AddLine(def.label .. ": empty (" .. tostring(ctx.roleLabel or "role") .. " owned)", 0.8, 0.8,
                            0.8)
                    end
                elseif tip.SetInventoryItem then
                    for _, sID in ipairs(def.slotIDs) do
                        local link = GetInventoryItemLink and GetInventoryItemLink("player", sID)
                        if link then
                            if not shownItem then
                                tip:SetInventoryItem("player", sID)
                                shownItem = true
                            else
                                local n2 = SafeGetItemInfo(link)
                                tip:AddLine("second slot: " .. LowerText(n2 or link), 0.78, 0.78, 0.82)
                            end
                        end
                    end
                    if not shownItem then
                        tip:AddLine(def.label .. ": empty", 0.8, 0.8, 0.8)
                    end
                end
            end
            tip:Show()
        end)
        sBtn:SetScript("OnLeave", function()
            HideTooltip()
        end)

        ui.slotBtns[def.key] = sBtn
        ySlot = ySlot + CONST.SLOT_BTN_H + CONST.SLOT_BTN_GAP
    end

    -- ── Resistance Filter Bar (above Right Pane only so Left Rail never clips) ──
    local resistBar = CreateFrame("Frame", nil, container)
    resistBar:SetPoint("TOPLEFT", roleBar, "TOPRIGHT", 8, 0)
    resistBar:SetPoint("TOPRIGHT", container, "TOPRIGHT", -insetX, topY - 48)
    resistBar:SetHeight(24)
    resistBar:SetFrameLevel(baseLevel + 4)

    ui.resistBtns = {}
    local schoolWidths = { fire = 50, nature = 62, frost = 54, shadow = 66, arcane = 62 }
    local prevRBtn = nil
    for _, def in ipairs(R.SCHOOLS) do
        local w = schoolWidths[def.key] or 58
        local rBtn = common.create_flat_button(resistBar, def.label, w, 20)
        if prevRBtn then
            rBtn:SetPoint("LEFT", prevRBtn, "RIGHT", 4, 0)
        else
            rBtn:SetPoint("LEFT", resistBar, "LEFT", 0, 0)
        end

        local ico = rBtn:CreateTexture(nil, "ARTWORK")
        ico:SetSize(12, 12)
        ico:SetPoint("LEFT", rBtn, "LEFT", 6, 0)
        if ico.SetAtlas and _G.C_Texture and _G.C_Texture.GetAtlasInfo and _G.C_Texture.GetAtlasInfo(def.atlas) then
            ico:SetAtlas(def.atlas)
        else
            ico:SetTexture(def.fallbackIcon)
            SetSquareIconCoords(ico)
        end
        rBtn.ico = ico

        local fs = rBtn.GetFontString and rBtn:GetFontString()
        if fs and fs.ClearAllPoints and fs.SetPoint then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", ico, "RIGHT", 4, 0)
        end

        rBtn:SetScript("OnClick", function()
            if state.resistFilter == def.key then
                U.SetResistFilter(nil)
            else
                U.SetResistFilter(def.key)
            end
        end)
        rBtn:SetScript("OnEnter", function(self)
            local tip = GetTooltip()
            if not tip then return end
            tip:SetOwner(self, "ANCHOR_TOP")
            tip:AddLine(def.label .. " resistance gear", def.color[1], def.color[2], def.color[3])
            tip:AddLine("click to list " .. def.label .. " resist gear for your armor type", 0.8, 0.8, 0.8)
            tip:AddLine("click again to return to normal upgrades", 0.65, 0.65, 0.70)
            tip:Show()
        end)
        rBtn:SetScript("OnLeave", function()
            HideTooltip()
        end)

        ui.resistBtns[def.key] = rBtn
        prevRBtn = rBtn
    end

    local anyArmorBtn = common.create_flat_button(resistBar, "any armor", 68, 20)
    anyArmorBtn:SetPoint("RIGHT", resistBar, "RIGHT", -2, 0)
    anyArmorBtn:SetScript("OnClick", function()
        state.resistAnyArmor = not state.resistAnyArmor
        if state.resistFilter then
            StartScan(true)
        end
    end)
    anyArmorBtn:SetScript("OnEnter", function(self)
        local tip = GetTooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_TOP")
        tip:AddLine("armor type filter", 1, 0.82, 0.2)
        tip:AddLine("off: strict proper armor type (e.g. plate at 40+)", 0.8, 0.8, 0.8)
        tip:AddLine("on: include lower wearable armor types (mail / leather / cloth)", 0.8, 0.8, 0.8)
        tip:Show()
    end)
    anyArmorBtn:SetScript("OnLeave", function()
        HideTooltip()
    end)
    anyArmorBtn:Hide()
    ui.anyArmorBtn = anyArmorBtn

    local resistEquippedLabel = resistBar:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    common.apply_font(resistEquippedLabel, 10)
    if prevRBtn then
        resistEquippedLabel:SetPoint("LEFT", prevRBtn, "RIGHT", 6, 0)
    end
    resistEquippedLabel:SetPoint("RIGHT", anyArmorBtn, "LEFT", -6, 0)
    resistEquippedLabel:SetJustifyH("RIGHT")
    resistEquippedLabel:SetWordWrap(false)
    resistEquippedLabel:Hide()
    ui.resistEquippedLabel = resistEquippedLabel

    -- ── Right Upgrade Pane ──
    local rightPane = CreateFrame("Frame", nil, container, "BackdropTemplate")
    rightPane:SetPoint("TOPLEFT", resistBar, "BOTTOMLEFT", 0, -4)
    rightPane:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -insetX, bottomInset)
    rightPane:SetFrameLevel(baseLevel + 2)
    if theme and theme.ApplyContainerStyle then
        theme.ApplyContainerStyle(rightPane)
    elseif common and common.apply_flat_backdrop then
        common.apply_flat_backdrop(rightPane, { 0.04, 0.04, 0.05, 0.9 }, { 0.18, 0.18, 0.22, 1 })
    end
    ui.rightPane = rightPane

    local scroll, scrollChild = common.create_scroll_frame(rightPane, "SfuiGearUpgradesScroll", 600, 440)
    scroll:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", -24, 6)
    scroll:SetScript("OnSizeChanged", function(self, w)
        if w and w > 0 then
            scrollChild:SetWidth(w)
        end
        if IsPanelVisible() then
            RenderVisibleRows()
        end
    end)
    if scroll.HookScript then
        scroll:HookScript("OnVerticalScroll", function()
            if IsPanelVisible() then
                RenderVisibleRows()
            end
        end)
    end
    ui.scroll = scroll
    ui.scrollChild = scrollChild

    local emptyText = rightPane:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    common.apply_font(emptyText, 11)
    emptyText:SetPoint("CENTER", rightPane, "CENTER", 0, 0)
    emptyText:SetTextColor(0.55, 0.55, 0.60, 1)
    emptyText:Hide()
    ui.emptyText = emptyText
end

local sessionEvictionTimer = nil

local SyncItemDataListener

local function CancelSessionEviction()
    if sessionEvictionTimer then
        if sessionEvictionTimer.Cancel then
            sessionEvictionTimer:Cancel()
        end
        sessionEvictionTimer = nil
    end
end

local function OnSessionEvict()
    sessionEvictionTimer = nil
    if SyncItemDataListener then SyncItemDataListener(false) end
    ClearSessionIndex()
end

local function ScheduleSessionEviction()
    CancelSessionEviction()
    if SyncItemDataListener and state.pendingLoadCount == 0 then
        SyncItemDataListener(false)
    end
    if C_Timer and C_Timer.NewTimer then
        sessionEvictionTimer = C_Timer.NewTimer(60, OnSessionEvict)
    end
end

local function CreateUpgradesWindow()
    if ui.frame then return ui.frame end

    local db = DB()
    local f
    if theme and theme.create_window then
        f = theme.create_window("SfuiGearUpgradesFrame", CONST.FRAME_W, CONST.FRAME_H, "gear upgrades",
            { closeSize = 22 })
    else
        f = CreateFrame("Frame", "SfuiGearUpgradesFrame", UIParent, "BackdropTemplate")
        f:SetSize(CONST.FRAME_W, CONST.FRAME_H)
        f:SetPoint("CENTER")
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        if common and common.register_special_frame then common.register_special_frame(f) end
    end

    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    if db.pos and db.pos.point then
        f:ClearAllPoints()
        f:SetPoint(db.pos.point, UIParent, db.pos.relPoint or "CENTER", db.pos.x or 0, db.pos.y or 0)
    end
    f:HookScript("OnDragStop", function(self)
        local point, _, relPoint, x, y = self:GetPoint()
        if point then
            DB().pos = { point = point, relPoint = relPoint, x = x, y = y }
        end
    end)

    ui.frame = f
    ui.hostFrame = f
    U.frame = f
    BuildPanelContents(f, 12, -38, 12)

    if theme and theme.RegisterWindow then
        theme.RegisterWindow(f, function(win, pal)
            if win.headerBar and theme.ApplyHeaderStyle then
                theme.ApplyHeaderStyle(win.headerBar, "gear upgrades")
            end
            if win.closeBtn and theme.ApplyCloseButtonStyle then
                theme.ApplyCloseButtonStyle(win.closeBtn)
            end
            ApplyRowTheme(win, pal)
            state.renderDirtyRev = (state.renderDirtyRev or 0) + 1
            if IsPanelVisible() then
                RefreshUI()
            end
        end)
    end

    f:SetScript("OnShow", function()
        U.OnPanelShown()
    end)
    f:SetScript("OnHide", ScheduleSessionEviction)

    f:Hide()
    return f
end

-- ─── Public API ───────────────────────────────────────────────────────────────
function U.MountPanel(parentContainer, hostWindow)
    if not parentContainer then return nil end
    if ui.mounted and ui.frame == parentContainer then
        ui.hostFrame = hostWindow or ui.hostFrame
        return ui.frame
    end
    ui.frame = parentContainer
    ui.hostFrame = hostWindow or (parentContainer.GetParent and parentContainer:GetParent()) or parentContainer
    ui.mounted = true
    U.frame = ui.frame

    BuildPanelContents(parentContainer, 0, 0, 0)
    parentContainer:SetScript("OnShow", function()
        U.OnPanelShown()
    end)
    parentContainer:HookScript("OnHide", ScheduleSessionEviction)
    ApplyRowTheme(parentContainer, theme and theme.GetPalette and theme.GetPalette())
    return ui.frame
end

function U.OnPanelShown()
    CancelSessionEviction()
    if SyncItemDataListener then SyncItemDataListener(true) end
    StartScan(false)
    if state.coroutine and coroutine.status(state.coroutine) ~= "dead" then
        StartScanDriver()
    end
end

function U.ApplyTheme(pal)
    local p = pal or (theme and theme.GetPalette and theme.GetPalette())
    if ui.frame and p then
        ApplyRowTheme(ui.frame, p)
    end
    state.renderDirtyRev = (state.renderDirtyRev or 0) + 1
    if IsPanelVisible() then
        RefreshUI()
    end
end

function U.MarkDirty()
    state.isDirty = true
    if not IsPanelVisible() then return end
    QueueCombatDirtyScan()
    local run = function()
        if IsPanelVisible() then
            StartScan(true)
        end
    end
    if common and common.debounce then
        common.debounce("upgrades_rescan", 0.20, run)
        return
    end
    if not state.rescanPending then
        state.rescanPending = true
        local fallbackRun = function()
            state.rescanPending = false
            run()
        end
        if C_Timer and C_Timer.After then
            C_Timer.After(0.20, fallbackRun)
        else
            fallbackRun()
        end
    end
end

function U.Refresh()
    StartScan(true)
end

function U.SetTargetRole(roleKey)
    local clean = (type(roleKey) == "string" and roleKey ~= "") and LowerText(roleKey):gsub("^%s*(.-)%s*$", "%1") or nil
    if clean ~= nil and not IsValidClassRole(clean) then
        clean = nil
    end
    if state.targetRole == clean and state.resistFilter == nil then
        return
    end
    state.targetRole = clean
    state.resistFilter = nil
    state.isDirty = true
    QueueCombatDirtyScan()
    if ui.scroll and ui.scroll.SetVerticalScroll then
        ui.scroll:SetVerticalScroll(0)
    end
    if IsPanelVisible() then
        StartScan(true)
    end
end

function U.GetTargetRole()
    return state.targetRole
end

function U.SetResistFilter(schoolKey)
    local clean = (type(schoolKey) == "string") and LowerText(schoolKey):gsub("^%s*(.-)%s*$", "%1") or nil
    if clean ~= nil and not R.SCHOOL_BY_KEY[clean] then
        clean = nil
    end
    if state.resistFilter == clean then
        return
    end
    state.resistFilter = clean
    state.isDirty = true
    QueueCombatDirtyScan()
    if ui.scroll and ui.scroll.SetVerticalScroll then
        ui.scroll:SetVerticalScroll(0)
    end
    if IsPanelVisible() then
        StartScan(true)
    end
end

function U.GetResistFilter()
    return state.resistFilter
end

function U.Open(slotArg)
    if slotArg and type(slotArg) == "string" and slotArg ~= "" then
        local clean = LowerText(slotArg):gsub("^%s*(.-)%s*$", "%1")
        if R.SCHOOL_BY_KEY[clean] then
            if state.resistFilter ~= clean then
                state.resistFilter = clean
                state.isDirty = true
                QueueCombatDirtyScan()
            end
            if ui.scroll and ui.scroll.SetVerticalScroll then
                ui.scroll:SetVerticalScroll(0)
            end
        elseif IsValidClassRole(clean) then
            if state.targetRole ~= clean or state.resistFilter ~= nil then
                state.targetRole = clean
                state.resistFilter = nil
                state.isDirty = true
                QueueCombatDirtyScan()
            end
            if ui.scroll and ui.scroll.SetVerticalScroll then
                ui.scroll:SetVerticalScroll(0)
            end
        elseif clean == "normal" or clean == "clear" then
            if state.resistFilter ~= nil then
                state.resistFilter = nil
                state.isDirty = true
                QueueCombatDirtyScan()
            end
        elseif SLOT_KEY_TO_DEF[clean] then
            DB().selectedSlot = clean
            if ui.scroll and ui.scroll.SetVerticalScroll then
                ui.scroll:SetVerticalScroll(0)
            end
            PromoteSlotLoads(clean)
        end
    end
    if sfui.dungeonjournal and sfui.dungeonjournal.OpenTab then
        sfui.dungeonjournal.OpenTab("upgrades")
        if IsPanelVisible() then
            StartScan(false)
            if RefreshUI then
                RefreshUI()
            end
        end
        return
    end
    local f = CreateUpgradesWindow()
    if f then
        f:Show()
        StartScan(false)
    end
end

function U.Close()
    if ui.hostFrame and ui.hostFrame ~= ui.frame then
        if sfui.dungeonjournal and sfui.dungeonjournal.Close and IsPanelVisible() then
            sfui.dungeonjournal.Close()
        end
    elseif ui.frame and ui.frame:IsShown() then
        ui.frame:Hide()
    end
end

function U.Toggle(slotArg)
    if IsPanelVisible() and not slotArg then
        U.Close()
    else
        U.Open(slotArg)
    end
end

function U.GetResults()
    return state.results
end

function U.HideItem(itemID)
    SetItemHidden(itemID, true)
end

function U.UnhideItem(itemID)
    SetItemHidden(itemID, false)
end

function U.ClearHidden()
    ClearAllHidden()
end

function U.IsItemHidden(itemID)
    return IsItemHidden(itemID)
end

-- ─── Events & Messages (Zero Idle CPU When Closed) ────────────────────────────
local function OnGameEvent(event, arg1, arg2)
    if event == "ITEM_DATA_LOAD_RESULT" then
        local itemID = arg1
        local success = arg2
        if issecretvalue(itemID) or type(itemID) ~= "number" then return end
        local wasPending = state.pendingLoadSet[itemID]
        local wasDeferred = state.deferredSet[itemID]
        if not wasPending and not wasDeferred then return end
        if wasPending then
            state.pendingLoadSet[itemID] = nil
            state.pendingLoadCount = math.max(0, state.pendingLoadCount - 1)
            if state.pendingLoadCount == 0 and state.loadDrainCompleted and not state.isScanning then
                state.scanPhase = "done"
                if not IsPanelVisible() and SyncItemDataListener then
                    SyncItemDataListener(false)
                end
            end
        end
        if wasDeferred then
            state.deferredSet[itemID] = nil
        end
        if success == true and state.candidates[itemID] and IsPanelVisible() and state.lastContext then
            EvaluateCandidateItem(itemID, state.lastContext, state.lastMinLvl, state.lastMaxLvl, state.lastEquipOnly)
            ScheduleUIRefresh()
        elseif wasPending and IsPanelVisible() and (state.pendingLoadCount == 0 or state.pendingLoadCount % 5 == 0) then
            ScheduleUIRefresh()
        end
        return
    end

    if event == "UNIT_RESISTANCES" then
        if not issecretvalue(arg1) and (arg1 == nil or arg1 == "player") and state.resistFilter and IsPanelVisible() then
            R.UpdateEquippedLabel(DB())
        end
        return
    end

    if event == "PLAYER_EQUIPMENT_CHANGED" or event == "PLAYER_LEVEL_UP"
        or event == "QUEST_TURNED_IN" or event == "PLAYER_TALENT_UPDATE"
        or event == "SKILL_LINES_CHANGED" then
        U.MarkDirty()
    end
end

local _itemDataListenerActive = false
SyncItemDataListener = function(active)
    local want = active == true
    if want == _itemDataListenerActive then return end
    _itemDataListenerActive = want
    if want then
        if sfui.events and sfui.events.RegisterEvent then
            sfui.events.RegisterEvent("ITEM_DATA_LOAD_RESULT", OnGameEvent)
        end
    else
        if sfui.events and sfui.events.UnregisterEvent then
            sfui.events.UnregisterEvent("ITEM_DATA_LOAD_RESULT", OnGameEvent)
        end
    end
end

if sfui.events then
    if sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", OnGameEvent)
        sfui.events.RegisterEvent("PLAYER_LEVEL_UP", OnGameEvent)
        sfui.events.RegisterEvent("QUEST_TURNED_IN", OnGameEvent)
        sfui.events.RegisterEvent("PLAYER_TALENT_UPDATE", OnGameEvent)
        sfui.events.RegisterEvent("SKILL_LINES_CHANGED", OnGameEvent)
    end
    if sfui.events.RegisterUnitEvent then
        sfui.events.RegisterUnitEvent("UNIT_RESISTANCES", "player", OnGameEvent)
    elseif sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("UNIT_RESISTANCES", OnGameEvent)
    end
    if sfui.events.RegisterMessage then
        sfui.events.RegisterMessage("SFUI_GEAR_ROLE_CHANGED", function() U.MarkDirty() end)
        sfui.events.RegisterMessage("SFUI_SPEC_CHANGED", function() U.MarkDirty() end)
        sfui.events.RegisterMessage("SFUI_GEAR_TRACKED_CHANGED", function()
            state.ownedRev = (state.ownedRev or 0) + 1
            if IsPanelVisible() then
                UpdateFilterVisuals()
                if state.resistFilter ~= nil or state.targetRole ~= nil then
                    U.MarkDirty()
                end
            else
                state.isDirty = true
            end
        end)
        sfui.events.RegisterMessage("SFUI_BANK_GEAR_UPDATED", function()
            state.ownedRev = (state.ownedRev or 0) + 1
            U.MarkDirty()
        end)
        sfui.events.RegisterMessage("SFUI_INVENTORY_DELTA", function()
            if state.targetRole ~= nil or state.resistFilter ~= nil then
                state.ownedRev = (state.ownedRev or 0) + 1
                U.MarkDirty()
            end
        end)
        sfui.events.RegisterMessage("SFUI_DJ_WISHLIST_UPDATED", function()
            state.renderDirtyRev = (state.renderDirtyRev or 0) + 1
            if IsPanelVisible() then
                ScheduleUIRefresh()
            end
        end)
    end
end

-- Expose internal helpers for verification
U._internals = {
    BitHas                   = BitHas,
    NormalizeCoords          = NormalizeCoords,
    HasQuestieDB             = HasQuestieDB,
    HasTSM                   = HasTSM,
    GetTSMBuyoutCopper       = GetTSMBuyoutCopper,
    FormatCopperShort        = FormatCopperShort,
    CanClassWearInstant      = CanClassWearInstant,
    GetLevelWindow           = GetLevelWindow,
    GetPlayerContext         = GetPlayerContext,
    BuildDungeonCandidates   = BuildDungeonCandidates,
    BuildCraftedAHCandidates = BuildCraftedAHCandidates,
    EvaluateQuestieQuest     = EvaluateQuestieQuest,
    EvaluateQuestieVendor    = EvaluateQuestieVendor,
    EvaluateCandidateItem    = EvaluateCandidateItem,
    RebuildGroupedResults    = RebuildGroupedResults,
    StartScan                = StartScan,
    ExecuteSourceAction      = ExecuteSourceAction,
    FormatSourceSummary      = FormatSourceSummary,
    OnGameEvent              = OnGameEvent,
    IsPanelVisible           = IsPanelVisible,
    CountHidden              = CountHidden,
    SetItemHidden            = SetItemHidden,
    ClearAllHidden           = ClearAllHidden,
    HasEmptyTrinketSlot      = HasEmptyTrinketSlot,
    ClearSessionIndex        = ClearSessionIndex,
    IsBelowEquippedIlvlFloor = IsBelowEquippedIlvlFloor,
    PromoteSlotLoads         = PromoteSlotLoads,
    DrainOneLoadBatch        = DrainOneLoadBatch,
    RenderVisibleRows        = RenderVisibleRows,
    PruneSourceFilterInPlace = PruneSourceFilterInPlace,
    ApplySlotButtonSelection = ApplySlotButtonSelection,
    RESIST_SCHOOLS           = R.SCHOOLS,
    GetProperArmorRange      = R.GetProperArmorRange,
    MatchesResistArmorRule   = R.MatchesArmorRule,
    SafeGetItemResistances   = R.GetItemResistances,
    CompareResistItems       = R.CompareItems,
    TryAddCraftedCandidate   = R.TryAddCrafted,
    SetResistFilter          = U.SetResistFilter,
    SetTargetRole            = U.SetTargetRole,
    GetTargetRole            = U.GetTargetRole,
    rowPoolCount             = function() return #ui.rowPool end,
    sessionIndex             = sessionIndex,
    SLOT_DEFS                = SLOT_DEFS,
    SLOT_ID_TO_KEY           = SLOT_ID_TO_KEY,
    state                    = state,
}
