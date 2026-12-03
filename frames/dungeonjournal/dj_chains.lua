local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.dj_chains = sfui.dj_chains or {}

if sfui.isRetail then return end

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/dungeonjournal/dj_chains.lua
--  Interactive Quest Chain Guides for Camelot / Classic Forever:
--    - tier 0.5 upgrade chain (faction + class aware)
--    - cozy sleeping bag chain
--    - mallet of zul'farrak (gahz'rilla summon)
--    - onyxia attunement shortcut
-- ══════════════════════════════════════════════════════════════════════════════

local _G               = _G
local CreateFrame      = _G.CreateFrame
local UIParent         = _G.UIParent
local UnitFactionGroup = _G.UnitFactionGroup
local UnitClass        = _G.UnitClass
local C_QuestLog       = _G.C_QuestLog
local C_Item           = _G.C_Item
local C_Map            = _G.C_Map
local C_SuperTrack     = _G.C_SuperTrack
local UiMapPoint       = _G.UiMapPoint

local ipairs, pairs, type = _G.ipairs, _G.pairs, _G.type
local tonumber, tostring  = _G.tonumber, _G.tostring
local math_max, math_ceil = math.max, math.ceil
local string_format       = _G.string.format

local common = sfui.common
local theme  = sfui.theme

local issecretvalue = (sfui.safety and sfui.safety.issecretvalue)
    or (common and common.issecretvalue)
    or _G.issecretvalue
    or function() return false end

local C = sfui.dj_chains

local guideFrame   = nil
local activeKey    = "tier05"
local tabButtons   = {}
local stepRows     = {}
local headerBtn    = nil
local eventsWired  = false

local TABS = {
    { key = "tier05",       label = "tier 0.5 chain" },
    { key = "sleeping_bag", label = "cozy sleeping bag" },
    { key = "mallet_zf",    label = "mallet of zul'farrak" },
}

local function SafeStr(v)
    if issecretvalue(v) then return nil end
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

local function SafeNum(v)
    if issecretvalue(v) then return nil end
    if type(v) == "number" then return v end
    return tonumber(v)
end

local function IsQuestCompleted(qid)
    if not qid or qid <= 0 then return false end
    if common and common.is_quest_completed then
        return common.is_quest_completed(qid) == true
    end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        return C_QuestLog.IsQuestFlaggedCompleted(qid) == true
    end
    return false
end

local function IsQuestInLog(qid)
    if not qid or qid <= 0 then return false end
    if C_QuestLog and C_QuestLog.IsOnQuest then
        return C_QuestLog.IsOnQuest(qid) == true
    end
    return false
end

local function HasItem(itemID)
    if not itemID then return false end
    local count
    if C_Item and C_Item.GetItemCount then
        local ok, n = pcall(C_Item.GetItemCount, itemID, true)
        count = ok and SafeNum(n) or nil
    elseif _G.GetItemCount then
        local ok, n = pcall(_G.GetItemCount, itemID, true)
        count = ok and SafeNum(n) or nil
    end
    return (count or 0) > 0
end

local function OpenSpotOnMap(mapID, x, y, label)
    if not mapID then return end
    if x and y and sfui.dj_map and sfui.dj_map.OpenWorldMapSpot then
        sfui.dj_map.OpenWorldMapSpot({ mapID = mapID, x = x, y = y, label = label }, label)
        return
    end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates and x and y then
        pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(mapID, x, y))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
            pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
    end
    if sfui.map and sfui.map.OpenWorldMap then
        sfui.map.OpenWorldMap(mapID)
    elseif _G.OpenWorldMap then
        _G.OpenWorldMap(mapID)
    end
end

local function BuildStepsForKey(key)
    local chains = sfui.dj_camelot and sfui.dj_camelot.questChains
    if not chains then return {}, 0, 0, "no chain data loaded" end

    local steps = {}
    local doneCount = 0

    if key == "tier05" then
        local faction = SafeStr(UnitFactionGroup and UnitFactionGroup("player")) or "Alliance"
        local classToken
        if UnitClass then
            local _, tok = UnitClass("player")
            classToken = SafeStr(tok)
        end
        classToken = classToken or "WARRIOR"
        local fTbl = chains.tier05 and chains.tier05[faction]
        local cData = fTbl and fTbl[classToken]
        if not cData then
            return {}, 0, 0, "tier 0.5 chain unavailable for " .. classToken:lower()
        end
        for _, st in ipairs(cData.steps or {}) do
            local done = IsQuestCompleted(st.id)
            local inLog = (not done) and IsQuestInLog(st.id)
            if done then doneCount = doneCount + 1 end
            steps[#steps + 1] = {
                id = st.id,
                name = st.name or ("quest #" .. tostring(st.id)),
                sub = st.pickup or st.objective or st.note,
                note = st.note,
                done = done,
                inLog = inLog,
                mapID = st.mapID,
                x = st.x,
                y = st.y,
                targetName = st.targetName,
            }
        end
        local sub = string_format("%s %s · %d/%d steps completed", faction:lower(), classToken:lower(), doneCount, #steps)
        return steps, doneCount, #steps, sub
    elseif key == "sleeping_bag" then
        local faction = SafeStr(UnitFactionGroup and UnitFactionGroup("player")) or "Alliance"
        local rawSteps = chains.sleeping_bag or {}
        local firstID = (faction == "Horde") and 79007 or 79008
        for idx, st in ipairs(rawSteps) do
            local qid = st.id
            if idx == 1 then qid = firstID end
            local mapID, x, y, pickup = st.mapID, st.x, st.y, st.pickup
            if idx == 1 and faction == "Horde" then
                mapID, x, y = 1413, 0.460, 0.740
                pickup = "burned-out remains south of camp taurajo, the barrens"
            elseif idx == 2 and faction == "Horde" then
                mapID, x, y = 1436, 0.374, 0.508
                pickup = "alexston farmstead cart wreckage, westfall"
            end
            local done = IsQuestCompleted(qid)
            local inLog = (not done) and IsQuestInLog(qid)
            if done then doneCount = doneCount + 1 end
            steps[#steps + 1] = {
                id = qid,
                name = st.name or ("step " .. tostring(idx)),
                sub = pickup or st.objective or st.note,
                note = st.note,
                done = done,
                inLog = inLog,
                mapID = mapID,
                x = x,
                y = y,
            }
        end
        local sub = string_format("%s · %d/%d steps completed · rewards cozy sleeping bag", faction:lower(), doneCount, #steps)
        return steps, doneCount, #steps, sub
    elseif key == "mallet_zf" then
        local hasMallet = HasItem(9240)
        local hasSacred = HasItem(9241)
        for idx, st in ipairs(chains.mallet_zf or {}) do
            local done = false
            if idx == 1 then
                done = hasSacred or hasMallet
            elseif idx == 2 then
                done = hasMallet
            elseif idx == 3 then
                done = IsQuestCompleted(2770)
            end
            if done then doneCount = doneCount + 1 end
            steps[#steps + 1] = {
                id = st.id,
                name = st.name,
                sub = st.location,
                note = st.note,
                done = done,
                inLog = (idx == 3 and IsQuestInLog(2770)) or false,
                mapID = st.mapID,
                x = st.x,
                y = st.y,
                targetName = st.targetName,
                dungeon = st.dungeon,
            }
        end
        local sub = hasMallet and "mallet of zul'farrak forged (ready to summon gahz'rilla)"
            or (hasSacred and "sacred mallet obtained · forge at jintha'alor altar" or "forges the gong mallet to summon gahz'rilla in zul'farrak")
        return steps, doneCount, #steps, sub
    end

    return {}, 0, 0, ""
end

local function RefreshGuide()
    if not guideFrame or not guideFrame:IsShown() then return end

    local pal = theme and theme.GetPalette and theme.GetPalette()
    local accent = pal and pal.accentColor or { 0.66, 0.40, 1.0, 1 }

    for _, tbtn in ipairs(tabButtons) do
        local isSel = (tbtn._key == activeKey)
        if isSel then
            tbtn:SetBackdropColor(accent[1], accent[2], accent[3], 0.22)
            tbtn:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.9)
            tbtn.label:SetTextColor(1, 1, 1, 1)
        else
            tbtn:SetBackdropColor(0.08, 0.08, 0.11, 0.9)
            tbtn:SetBackdropBorderColor(0.22, 0.22, 0.28, 0.8)
            tbtn.label:SetTextColor(0.7, 0.7, 0.76, 1)
        end
    end

    local steps, _, _, subText = BuildStepsForKey(activeKey)
    guideFrame.subTitle:SetText(subText or "")

    for _, r in ipairs(stepRows) do r:Hide() end

    local cw = math_max(400, (guideFrame.scroll:GetWidth() or 480) - 8)
    guideFrame.content:SetWidth(cw)

    local foundNext = false
    local y = 0
    for idx, st in ipairs(steps) do
        local row = stepRows[idx]
        if not row then
            row = CreateFrame("Frame", nil, guideFrame.content, "BackdropTemplate")
            common.apply_flat_backdrop(row, { 0.08, 0.08, 0.11, 0.92 }, { 0.20, 0.20, 0.25, 0.85 })

            row.title = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.title:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -7)
            row.title:SetJustifyH("LEFT")
            row.title:SetWordWrap(true)

            row.body = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.body:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4)
            row.body:SetJustifyH("LEFT")
            row.body:SetWordWrap(true)
            row.body:SetTextColor(0.75, 0.75, 0.82, 1)

            row.mapBtn = common.create_flat_button(row, "map", 50, 18)
            row.mapBtn:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -6)
            row.mapBtn:SetScript("OnClick", function(self)
                if self._dungeon and sfui.dungeonjournal and sfui.dungeonjournal.OpenToDungeon then
                    sfui.dungeonjournal.OpenToDungeon(self._dungeon, "map")
                elseif self._mapID then
                    OpenSpotOnMap(self._mapID, self._x, self._y, self._label)
                end
            end)

            row.routeBtn = common.create_flat_button(row, "route", 54, 18)
            row.routeBtn:SetPoint("RIGHT", row.mapBtn, "LEFT", -4, 0)
            row.routeBtn:SetScript("OnClick", function(self)
                if sfui.dj_travel and sfui.dj_travel.RouteTo and self._mapID and self._x and self._y then
                    sfui.dj_travel.RouteTo(self._mapID, self._x, self._y, self._label, self._targetName)
                end
            end)

            stepRows[idx] = row
        end

        local isNext = (not st.done) and (not foundNext)
        if isNext then foundNext = true end

        local badge, numClr
        if st.done then
            badge = "  |cff33ff88[completed]|r"
            numClr = "|cff66aa77"
            row:SetBackdropBorderColor(0.18, 0.45, 0.25, 0.7)
        elseif st.inLog then
            badge = "  |cff00e5ff[in log]|r"
            numClr = "|cff00e5ff"
            row:SetBackdropBorderColor(0.18, 0.65, 0.85, 0.85)
        elseif isNext then
            badge = "  |cffffd100[next step]|r"
            numClr = "|cffffd100"
            row:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.9)
        else
            badge = ""
            numClr = "|cff888892"
            row:SetBackdropBorderColor(0.20, 0.20, 0.25, 0.75)
        end

        local hasMap = (st.mapID and st.x and st.y) or st.dungeon
        row.title:SetWidth(cw - (hasMap and 126 or 20))
        row.title:SetText(string_format("%s%d.|r %s%s", numClr, idx, tostring(st.name or ""):lower(), badge))

        local bodyParts = {}
        if st.sub and st.sub ~= "" then
            bodyParts[#bodyParts + 1] = st.sub:lower()
        end
        if st.note and st.note ~= "" and st.note ~= st.sub then
            bodyParts[#bodyParts + 1] = "|cff9999a8" .. st.note:lower() .. "|r"
        end
        local bodyStr = table.concat(bodyParts, "\n")
        row.body:SetWidth(cw - 20)
        row.body:SetText(bodyStr)

        if hasMap then
            row.mapBtn._mapID = st.mapID
            row.mapBtn._x = st.x
            row.mapBtn._y = st.y
            row.mapBtn._label = st.name
            row.mapBtn._dungeon = st.dungeon
            row.mapBtn:Show()
            if st.mapID and st.x and st.y and sfui.dj_travel and sfui.dj_travel.RouteTo then
                row.routeBtn._mapID = st.mapID
                row.routeBtn._x = st.x
                row.routeBtn._y = st.y
                row.routeBtn._label = st.name
                row.routeBtn._targetName = st.targetName
                row.routeBtn:Show()
            else
                row.routeBtn:Hide()
            end
        else
            row.mapBtn:Hide()
            row.routeBtn:Hide()
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", guideFrame.content, "TOPLEFT", 0, -y)
        row:SetWidth(cw)
        local th = math_max(16, math_ceil(row.title:GetStringHeight() or 16))
        local bh = (bodyStr ~= "") and math_max(14, math_ceil(row.body:GetStringHeight() or 14)) or 0
        local rh = th + (bh > 0 and (bh + 6) or 0) + 16
        row:SetHeight(rh)
        row:Show()
        y = y + rh + 6
    end

    guideFrame.content:SetHeight(math_max(1, y))
    if guideFrame.scroll.ScrollBar and guideFrame.scroll.ScrollBar.UpdateVisibility then
        guideFrame.scroll.ScrollBar:UpdateVisibility()
    end
end

local function CreateGuideFrame()
    if guideFrame then return guideFrame end

    local f = CreateFrame("Frame", "SfuiDJChainsFrame", UIParent, "BackdropTemplate")
    f:SetSize(560, 520)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    common.apply_flat_backdrop(f, { 0.05, 0.05, 0.07, 0.96 }, { 0.28, 0.28, 0.34, 1 })

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -12)
    title:SetText("quest chain guides")
    title:SetTextColor(1, 0.82, 0.25, 1)

    local closeBtn = common.create_flat_button(f, "x", 22, 20)
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -10)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local onyxBtn = common.create_flat_button(f, "onyxia chain", 88, 20)
    onyxBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
    onyxBtn:SetScript("OnClick", function()
        f:Hide()
        if sfui.dungeonjournal and sfui.dungeonjournal.onyxia and sfui.dungeonjournal.onyxia.OpenChain then
            sfui.dungeonjournal.onyxia.OpenChain()
        end
    end)

    -- Tab bar
    local prevTab = nil
    for i, t in ipairs(TABS) do
        local tb = CreateFrame("Button", nil, f, "BackdropTemplate")
        tb:SetHeight(22)
        common.apply_flat_backdrop(tb, { 0.08, 0.08, 0.11, 0.9 }, { 0.22, 0.22, 0.28, 0.8 })
        tb.label = tb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tb.label:SetPoint("CENTER")
        tb.label:SetText(t.label)
        local w = math_max(90, math_ceil((tb.label:GetStringWidth() or 70) + 18))
        tb:SetWidth(w)
        if prevTab then
            tb:SetPoint("LEFT", prevTab, "RIGHT", 6, 0)
        else
            tb:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -40)
        end
        tb._key = t.key
        tb:SetScript("OnClick", function(self)
            activeKey = self._key
            RefreshGuide()
        end)
        tabButtons[i] = tb
        prevTab = tb
    end

    local subTitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subTitle:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -68)
    subTitle:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -68)
    subTitle:SetJustifyH("LEFT")
    subTitle:SetTextColor(0.72, 0.72, 0.78, 1)
    f.subTitle = subTitle

    local scroll = CreateFrame("ScrollFrame", "SfuiDJChainsScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -88)
    scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -28, 12)
    if scroll.ScrollBar and common.style_scrollbar then
        common.style_scrollbar(scroll.ScrollBar)
    end
    f.scroll = scroll

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(500, 1)
    scroll:SetScrollChild(content)
    f.content = content

    if not eventsWired and sfui.events then
        eventsWired = true
        local function onQuestChanged()
            if guideFrame and guideFrame:IsShown() then RefreshGuide() end
        end
        sfui.events.RegisterEvent("QUEST_LOG_UPDATE", onQuestChanged)
        sfui.events.RegisterEvent("QUEST_TURNED_IN", onQuestChanged)
        sfui.events.RegisterEvent("BAG_UPDATE_DELAYED", onQuestChanged)
    end

    f:Hide()
    guideFrame = f
    return f
end

function C.Open(key)
    if key == "onyxia" and sfui.dungeonjournal and sfui.dungeonjournal.onyxia and sfui.dungeonjournal.onyxia.OpenChain then
        sfui.dungeonjournal.onyxia.OpenChain()
        return
    end
    if key then activeKey = key end
    local f = CreateGuideFrame()
    f:Show()
    if f.Raise then f:Raise() end
    RefreshGuide()
end

function C.RefreshHeaderAnchor(parentFrame, anchorBtn)
    if not (headerBtn and parentFrame) then return end
    local onyx = parentFrame.onyxiaBadgeBtn
    local target = (onyx and onyx:IsShown()) and onyx or anchorBtn
    headerBtn:ClearAllPoints()
    if target then
        headerBtn:SetPoint("RIGHT", target, "LEFT", -6, 0)
    else
        headerBtn:SetPoint("TOPRIGHT", parentFrame, "TOPRIGHT", -140, -10)
    end
end

function C.AttachHeaderButton(parentFrame, anchorBtn)
    if not parentFrame or headerBtn then return headerBtn end
    local b = CreateFrame("Button", nil, parentFrame, "BackdropTemplate")
    b:SetSize(74, 20)
    b:SetFrameLevel((parentFrame:GetFrameLevel() or 1) + 20)
    common.apply_flat_backdrop(b, { 0.09, 0.08, 0.14, 0.92 }, { 0.45, 0.35, 0.75, 0.85 })
    local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER")
    lbl:SetText("guides")
    lbl:SetTextColor(0.88, 0.78, 1.0, 1)
    b.label = lbl
    b:SetScript("OnEnter", function(self)
        if _G.GameTooltip then
            _G.GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
            _G.GameTooltip:SetText("quest chain guides", 1, 0.82, 0.25)
            _G.GameTooltip:AddLine("tier 0.5 chain, cozy sleeping bag & mallet of zul'farrak.", 0.85, 0.85, 0.90, true)
            _G.GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
        if guideFrame and guideFrame:IsShown() then
            guideFrame:Hide()
        else
            C.Open(activeKey)
        end
    end)
    headerBtn = b
    parentFrame.guidesHeaderBtn = b
    C.RefreshHeaderAnchor(parentFrame, anchorBtn)
    return b
end
