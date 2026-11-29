--[[
    SFUI Adventure Guide Extension: Onyxia Attunement Readiness & Tracker
    frames/dungeonjournal/dj_onyxia.lua

    - Tracks the Alliance (6502, lvl 48+) and Horde (6602, lvl 55+) Onyxia attunement
      chains directly from sfui.dj_camelot.raids ("onyxias_lair").
    - Shows a clickable notification toast once per character when reaching the chain
      start level (48 Alliance / 55 Horde) if not yet attuned.
    - Attaches a compact status badge into the Adventure Guide header that jumps directly
      to the next unfinished quest step and supports instant waypoint placement.
]]

local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
local sfui = _G.sfui or {}
sfui.dungeonjournal = sfui.dungeonjournal or {}
sfui.dungeonjournal.onyxia = sfui.dungeonjournal.onyxia or {}

-- Guard: Non-Retail (Camelot / Forever / Classic) only
if sfui.isRetail then
    return
end

local _G = _G
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local C_QuestLog = _G.C_QuestLog
local C_Timer = _G.C_Timer
local C_Item = _G.C_Item
local C_Map = _G.C_Map
local UnitLevel = _G.UnitLevel
local UnitFactionGroup = _G.UnitFactionGroup
local IsShiftKeyDown = _G.IsShiftKeyDown

local ipairs, type, tonumber = _G.ipairs, _G.type, _G.tonumber
local math_max = math.max
local string_format = string.format

local common = sfui.common or {}
local issecretvalue = (sfui.safety and sfui.safety.issecretvalue)
    or (sfui.common and sfui.common.issecretvalue)
    or _G.issecretvalue
    or function() return false end

-- ─── Constants ────────────────────────────────────────────────────────────────
local ONYXIA_ICON         = "Interface\\Icons\\INV_Misc_Head_Dragon_01"
local DRAKEFIRE_AMULET_ID = 16309
local TOAST_DURATION_SEC  = 12
local FADE_OUT_SEC        = 0.5

local toastFrame = nil
local toastTickerActive = false
local headerBtn = nil

local function StopToastTicker()
    if toastTickerActive then
        toastTickerActive = false
        if sfui.events and sfui.events.UnregisterUpdate then
            sfui.events.UnregisterUpdate("OnyxiaToastFade")
        elseif toastFrame then
            toastFrame:SetScript("OnUpdate", nil)
        end
    end
end

local function OnToastFadeTick(arg1, arg2)
    local f = toastFrame
    if not f or not f:IsShown() then
        StopToastTicker()
        return
    end
    local elapsed = (type(arg1) == "number" and arg1) or (type(arg2) == "number" and arg2) or 0
    if f.hovered then return end
    f.elapsed = (f.elapsed or 0) + elapsed
    if f.elapsed >= TOAST_DURATION_SEC then
        f:Hide()
        return
    end
    local rem = TOAST_DURATION_SEC - f.elapsed
    if rem < FADE_OUT_SEC then
        f:SetAlpha(math_max(0, rem / FADE_OUT_SEC))
    else
        f:SetAlpha(1)
    end
end

local function StartToastTicker()
    if toastTickerActive then return end
    toastTickerActive = true
    if sfui.events and sfui.events.RegisterUpdate then
        sfui.events.RegisterUpdate("OnyxiaToastFade", 0.05, OnToastFadeTick)
    elseif toastFrame then
        toastFrame:SetScript("OnUpdate", OnToastFadeTick)
    end
end

-- ─── Safe Helpers ─────────────────────────────────────────────────────────────
local function SafeNum(v)
    if v == nil or issecretvalue(v) then return nil end
    return tonumber(v)
end

local function SafeStr(v)
    if v == nil or issecretvalue(v) or type(v) ~= "string" then return nil end
    if v == "" then return nil end
    return v
end

local function GetFont(size, flags)
    if common.get_font_file then
        return common.get_font_file(), size or 12, flags or ""
    end
    return _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size or 12, flags or ""
end

local function GetTooltip()
    return (common.get_tooltip and common.get_tooltip()) or _G.GameTooltip
end

local function GetPlayerFaction()
    local f = UnitFactionGroup and SafeStr((UnitFactionGroup("player")))
    return (f == "Horde") and "Horde" or "Alliance"
end

local function IsQuestCompleted(questID)
    if not questID then return false end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
        local done = C_QuestLog.IsQuestFlaggedCompleted(questID)
        if not issecretvalue(done) and done == true then
            return true
        end
    end
    if _G.IsQuestFlaggedCompleted then
        local done = _G.IsQuestFlaggedCompleted(questID)
        if not issecretvalue(done) and done == true then
            return true
        end
    end
    return false
end

local function IsQuestOnLog(questID)
    if not questID then return false end
    if C_QuestLog and C_QuestLog.IsOnQuest then
        local onQ = C_QuestLog.IsOnQuest(questID)
        if not issecretvalue(onQ) and onQ == true then
            return true
        end
    end
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local idx = SafeNum(C_QuestLog.GetLogIndexForQuestID(questID))
        if idx and idx > 0 then return true end
    elseif _G.GetQuestLogIndexByID then
        local idx = SafeNum(_G.GetQuestLogIndexByID(questID))
        if idx and idx > 0 then return true end
    end
    return false
end

local function HasDrakefireAmulet()
    if C_Item and C_Item.GetItemCount then
        local cnt = SafeNum(C_Item.GetItemCount(DRAKEFIRE_AMULET_ID, true))
        if cnt and cnt > 0 then return true end
    elseif _G.GetItemCount then
        local cnt = SafeNum(_G.GetItemCount(DRAKEFIRE_AMULET_ID, true))
        if cnt and cnt > 0 then return true end
    end
    return false
end

local function FindOnyxiaRaid()
    local dj = sfui.dj_camelot or (sfui.data and sfui.data.dj_camelot)
    if not dj then return nil end
    for _, list in ipairs({ dj.raids or {}, dj.dungeons or {} }) do
        for _, entry in ipairs(list) do
            if entry.id == "onyxias_lair" then
                return entry
            end
        end
    end
    return nil
end

local function GetCharKey()
    if common.get_player_unique_key then
        return common.get_player_unique_key()
    end
    local name = (UnitName and SafeStr((UnitName("player")))) or "player"
    local realm = (_G.GetRealmName and SafeStr((_G.GetRealmName()))) or "realm"
    return name .. "-" .. realm
end

local function EnsureDJDB()
    _G.SfuiDB = _G.SfuiDB or {}
    _G.SfuiDB.dungeonjournal = _G.SfuiDB.dungeonjournal or {}
    local db = _G.SfuiDB.dungeonjournal
    if type(db.onyxiaAlertSeen) ~= "table" then
        db.onyxiaAlertSeen = {}
    end
    return db
end

-- ─── Status Query ─────────────────────────────────────────────────────────────
function sfui.dungeonjournal.onyxia.GetStatus(overrideLevel)
    local faction = GetPlayerFaction()
    local raid = FindOnyxiaRaid()
    local finalQuestID = (faction == "Horde") and 6602 or 6502
    local questDef = nil
    if raid and raid.quests then
        for _, q in ipairs(raid.quests) do
            if (not q.faction or q.faction == faction) and q.id == finalQuestID then
                questDef = q
                break
            end
        end
        if not questDef then
            for _, q in ipairs(raid.quests) do
                if q.faction == faction then
                    questDef = q
                    finalQuestID = q.id
                    break
                end
            end
        end
    end

    local chain = (questDef and questDef.chain) or {}
    local fallbackMin = (faction == "Horde") and 55 or 48
    local startLevel = tonumber(questDef and questDef.chainStart and questDef.chainStart.minLevel) or fallbackMin
    local playerLevel = SafeNum(overrideLevel) or (UnitLevel and SafeNum(UnitLevel("player"))) or 1

    local attuned = IsQuestCompleted(finalQuestID) or HasDrakefireAmulet()
    local completedCount = 0
    local nextStep = nil
    local anyInProgress = false

    for i, step in ipairs(chain) do
        local done = IsQuestCompleted(step.id)
        if done then
            completedCount = completedCount + 1
        elseif not nextStep then
            local active = IsQuestOnLog(step.id)
            if active then anyInProgress = true end
            nextStep = {
                index    = i,
                id       = step.id,
                name     = step.name,
                pickup   = step.pickup,
                coords   = step.coords,
                isActive = active,
            }
        end
    end

    if attuned then
        completedCount = #chain
        nextStep = nil
    end

    local started = attuned or (completedCount > 0) or anyInProgress or IsQuestOnLog(finalQuestID)
    local eligible = (playerLevel >= startLevel) and not attuned

    return {
        eligible       = eligible,
        attuned        = attuned,
        started        = started,
        faction        = faction,
        startLevel     = startLevel,
        playerLevel    = playerLevel,
        finalQuestID   = finalQuestID,
        completedCount = completedCount,
        totalCount     = #chain,
        nextStep       = nextStep,
        chain          = chain,
    }
end

-- ─── Actions (Open Journal / Waypoint) ────────────────────────────────────────
function sfui.dungeonjournal.onyxia.OpenChain()
    local status = sfui.dungeonjournal.onyxia.GetStatus()
    if sfui.dungeonjournal.SelectQuest then
        sfui.dungeonjournal.SelectQuest("onyxias_lair", status.finalQuestID)
    elseif sfui.dungeonjournal.OpenToDungeon then
        sfui.dungeonjournal.OpenToDungeon("onyxias_lair", "quests")
    end
end

function sfui.dungeonjournal.onyxia.SetNextStepWaypoint()
    local status = sfui.dungeonjournal.onyxia.GetStatus()
    local step = status.nextStep
    local coords = step and step.coords
    if not coords and step and step.id and sfui.dj_camelot and sfui.dj_camelot.GetQuestCoords then
        coords = sfui.dj_camelot.GetQuestCoords(step.id)
    end
    if not (coords and coords.mapID and coords.x and coords.y) then
        return false
    end

    local label = string_format("onyxia: %s (%s)", (step.name or "step"):lower(), (step.pickup or ""):lower())
    if sfui.map and sfui.map.SetUserWaypoint then
        sfui.map.SetUserWaypoint(coords.mapID, coords.x, coords.y, label)
        return true
    elseif C_Map and C_Map.SetUserWaypoint and _G.UiMapPoint then
        local pt = _G.UiMapPoint.CreateFromCoordinates(coords.mapID, coords.x, coords.y)
        C_Map.SetUserWaypoint(pt)
        if _G.C_SuperTrack and _G.C_SuperTrack.SetSuperTrackedUserWaypoint then
            _G.C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        end
        return true
    end
    return false
end

-- ─── Clickable Readiness Toast ────────────────────────────────────────────────
local function BuildToast()
    if toastFrame then return toastFrame end

    local f = CreateFrame("Button", "sfui_onyxia_alert_toast", UIParent, "BackdropTemplate")
    f:SetSize(336, 62)
    f:SetPoint("TOP", UIParent, "TOP", 0, -110)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    if common.apply_flat_backdrop then
        common.apply_flat_backdrop(f, { 0.05, 0.05, 0.07, 0.96 }, { 0.85, 0.62, 0.18, 0.95 })
    elseif f.SetBackdrop then
        f:SetBackdrop({
            bgFile   = [[Interface\Buttons\WHITE8x8]],
            edgeFile = [[Interface\Buttons\WHITE8x8]],
            edgeSize = sfui.pixelScale or 1,
        })
        f:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
        f:SetBackdropBorderColor(0.85, 0.62, 0.18, 0.95)
    end

    local accent = f:CreateTexture(nil, "ARTWORK")
    accent:SetWidth(3)
    accent:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    accent:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    accent:SetColorTexture(1.0, 0.72, 0.18, 1)
    f.accent = accent

    local ico = f:CreateTexture(nil, "ARTWORK")
    ico:SetSize(38, 38)
    ico:SetPoint("LEFT", f, "LEFT", 10, 0)
    ico:SetTexture(ONYXIA_ICON)
    if common.set_square_icon_coords then
        common.set_square_icon_coords(ico)
    elseif ico.SetTexCoord then
        ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
    f.icon = ico

    local title = f:CreateFontString(nil, "OVERLAY")
    local ff, _ = GetFont(12, "")
    title:SetFont(ff, 12, "")
    title:SetPoint("TOPLEFT", ico, "TOPRIGHT", 10, -2)
    title:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    title:SetJustifyH("LEFT")
    title:SetTextColor(1.0, 0.82, 0.25, 1)
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY")
    sub:SetFont(ff, 11, "")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    sub:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(false)
    sub:SetTextColor(0.88, 0.88, 0.92, 1)
    f.sub = sub

    local hint = f:CreateFontString(nil, "OVERLAY")
    hint:SetFont(ff, 10, "")
    hint:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -2)
    hint:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    hint:SetJustifyH("LEFT")
    hint:SetTextColor(0.55, 0.58, 0.65, 1)
    hint:SetText("click: open guide  ·  shift-click: waypoint  ·  right-click: hide")
    f.hint = hint

    f:SetScript("OnEnter", function(self)
        self.hovered = true
        self:SetAlpha(1)
    end)
    f:SetScript("OnLeave", function(self)
        self.hovered = false
        self.elapsed = 0
    end)
    f:SetScript("OnClick", function(self, button)
        self:Hide()
        if button == "RightButton" then
            return
        end
        if IsShiftKeyDown and IsShiftKeyDown() then
            sfui.dungeonjournal.onyxia.SetNextStepWaypoint()
        end
        sfui.dungeonjournal.onyxia.OpenChain()
    end)
    f:SetScript("OnHide", StopToastTicker)

    f:Hide()
    toastFrame = f
    return f
end

function sfui.dungeonjournal.onyxia.ShowAlert(force, overrideLevel)
    local db = EnsureDJDB()
    if not force and db.onyxiaAlert == false then
        return false
    end

    local status = sfui.dungeonjournal.onyxia.GetStatus(overrideLevel)
    if not force and (not status.eligible or status.attuned) then
        return false
    end

    local f = BuildToast()
    if status.attuned then
        f.title:SetText("onyxia attunement complete")
        f.sub:SetText("drakefire amulet unlocked")
    elseif status.nextStep then
        f.title:SetText(string_format("onyxia attunement ready (%d/%d)", status.completedCount, status.totalCount))
        local pickup = status.nextStep.pickup and (" — " .. status.nextStep.pickup:lower()) or ""
        f.sub:SetText("next: " .. (status.nextStep.name or "start chain"):lower() .. pickup)
    else
        f.title:SetText("onyxia attunement available")
        f.sub:SetText(string_format("unlocked at level %d (%s)", status.startLevel, status.faction:lower()))
    end

    f.elapsed = 0
    f.hovered = false
    f:SetAlpha(1)
    f:Show()
    StartToastTicker()
    return true
end

-- ─── Adventure Guide Header Badge ─────────────────────────────────────────────
function sfui.dungeonjournal.onyxia.RefreshHeaderButton()
    if not headerBtn then return end
    local status = sfui.dungeonjournal.onyxia.GetStatus()
    if not status.eligible or status.attuned then
        headerBtn:Hide()
        return
    end
    headerBtn.label:SetText(string_format("onyxia %d/%d", status.completedCount, status.totalCount))
    local w = math_max(86, (headerBtn.label:GetStringWidth() or 60) + 28)
    headerBtn:SetWidth(w)
    headerBtn:Show()
end

function sfui.dungeonjournal.onyxia.AttachHeaderButton(parentFrame, anchorBtn)
    if not parentFrame or not anchorBtn then return end
    if headerBtn then
        sfui.dungeonjournal.onyxia.RefreshHeaderButton()
        return headerBtn
    end

    local b = CreateFrame("Button", nil, parentFrame, "BackdropTemplate")
    b:SetSize(96, 22)
    b:SetPoint("RIGHT", anchorBtn, "LEFT", -6, 0)
    b:SetFrameLevel((parentFrame:GetFrameLevel() or 1) + 20)
    b:RegisterForClicks("LeftButtonUp")

    if common.apply_flat_backdrop then
        common.apply_flat_backdrop(b, { 0.11, 0.08, 0.05, 0.92 }, { 0.72, 0.52, 0.18, 0.9 })
    elseif b.SetBackdrop then
        b:SetBackdrop({
            bgFile   = [[Interface\Buttons\WHITE8x8]],
            edgeFile = [[Interface\Buttons\WHITE8x8]],
            edgeSize = sfui.pixelScale or 1,
        })
        b:SetBackdropColor(0.11, 0.08, 0.05, 0.92)
        b:SetBackdropBorderColor(0.72, 0.52, 0.18, 0.9)
    end

    local ico = b:CreateTexture(nil, "ARTWORK")
    ico:SetSize(14, 14)
    ico:SetPoint("LEFT", b, "LEFT", 5, 0)
    ico:SetTexture(ONYXIA_ICON)
    if common.set_square_icon_coords then
        common.set_square_icon_coords(ico)
    elseif ico.SetTexCoord then
        ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end

    local label = b:CreateFontString(nil, "OVERLAY")
    local ff, _ = GetFont(11, "")
    label:SetFont(ff, 11, "")
    label:SetPoint("LEFT", ico, "RIGHT", 4, 0)
    label:SetPoint("RIGHT", b, "RIGHT", -5, 0)
    label:SetJustifyH("LEFT")
    label:SetTextColor(1.0, 0.84, 0.35, 1)
    b.label = label

    local hi = b:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints()
    hi:SetColorTexture(1, 0.82, 0.35, 0.18)

    b:SetScript("OnEnter", function(self)
        local tip = GetTooltip()
        if not tip then return end
        local status = sfui.dungeonjournal.onyxia.GetStatus()
        tip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        tip:ClearLines()
        tip:AddLine(string_format("onyxia attunement (%d/%d)", status.completedCount, status.totalCount), 1, 0.82, 0.25)
        if status.nextStep then
            tip:AddLine("next: " .. (status.nextStep.name or "start chain"):lower(), 0.9, 0.9, 0.95)
            if status.nextStep.pickup then
                tip:AddLine(status.nextStep.pickup:lower(), 0.72, 0.72, 0.78, true)
            end
        end
        tip:AddLine(" ")
        tip:AddLine("|cff00ff00left-click: open chain in journal|r", 0, 1, 0)
        tip:AddLine("|cff00ff00shift-click: set waypoint to next step|r", 0, 1, 0)
        tip:Show()
    end)
    b:SetScript("OnLeave", function()
        local tip = GetTooltip()
        if tip and tip.Hide then tip:Hide() end
    end)
    b:SetScript("OnClick", function()
        if IsShiftKeyDown and IsShiftKeyDown() then
            sfui.dungeonjournal.onyxia.SetNextStepWaypoint()
        end
        sfui.dungeonjournal.onyxia.OpenChain()
    end)

    headerBtn = b
    parentFrame.onyxiaBadgeBtn = b
    sfui.dungeonjournal.onyxia.RefreshHeaderButton()
    return b
end

-- ─── Automatic Alert Triggering ───────────────────────────────────────────────
local function TryTriggerAlert(overrideLevel, requireUnstarted)
    local db = EnsureDJDB()
    if db.onyxiaAlert == false then return false end
    local charKey = GetCharKey()
    if db.onyxiaAlertSeen[charKey] then return false end

    local status = sfui.dungeonjournal.onyxia.GetStatus(overrideLevel)
    if not status.eligible or status.attuned then
        return false
    end
    if requireUnstarted and status.started then
        return false
    end

    if sfui.dungeonjournal.onyxia.ShowAlert(false, overrideLevel) then
        db.onyxiaAlertSeen[charKey] = true
        return true
    end
    return false
end

local function OnOnyxiaEvent(event, arg1)
    if event == "PLAYER_LEVEL_UP" then
        local newLevel = SafeNum(arg1)
        sfui.dungeonjournal.onyxia.RefreshHeaderButton()
        if newLevel then
            local status = sfui.dungeonjournal.onyxia.GetStatus(newLevel)
            if newLevel >= status.startLevel and status.eligible and not status.attuned then
                TryTriggerAlert(newLevel, false)
            end
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        sfui.dungeonjournal.onyxia.RefreshHeaderButton()
        if C_Timer and C_Timer.After then
            C_Timer.After(4.0, function()
                TryTriggerAlert(nil, true)
            end)
        else
            TryTriggerAlert(nil, true)
        end
    elseif event == "QUEST_TURNED_IN" then
        sfui.dungeonjournal.onyxia.RefreshHeaderButton()
    end
end

if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_LEVEL_UP", OnOnyxiaEvent)
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", OnOnyxiaEvent)
    sfui.events.RegisterEvent("QUEST_TURNED_IN", OnOnyxiaEvent)
end

local _onyDebug = {}
function sfui.dungeonjournal.onyxia.GetDebugInfo()
    local st = sfui.dungeonjournal.onyxia.GetStatus()
    _onyDebug.eligible   = st.eligible
    _onyDebug.attuned    = st.attuned
    _onyDebug.completed  = st.completedCount
    _onyDebug.total      = st.totalCount
    _onyDebug.toastShown = (toastFrame ~= nil and toastFrame:IsShown() == true)
    return _onyDebug
end
