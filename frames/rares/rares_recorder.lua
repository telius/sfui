local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.rares = sfui.rares or {}
sfui.rares.recorder = sfui.rares.recorder or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/rares/rares_recorder.lua
--  Local Sightings & Drop Recorder + Plaintext Export Window
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local R                        = sfui.rares
local REC                      = R.recorder
local _G                       = _G
local pairs, ipairs, select    = _G.pairs, _G.ipairs, _G.select
local tonumber, tostring, type = _G.tonumber, _G.tostring, _G.type
local math_floor               = math.floor
local string_format            = string.format
local table_concat, table_sort = table.concat, table.sort

local issecretvalue            = (sfui.safety and sfui.safety.issecretvalue) or _G.issecretvalue or
function() return false end

local sightingThrottle         = {}
local announcedSession         = {}
local recentRareGUIDs          = {}
local engagedRareGUIDs         = {}
local exportFrame              = nil

local function round4(v)
    return math_floor(v * 10000 + 0.5) / 10000
end

local function extract_creature_id(guid)
    if not guid or issecretvalue(guid) or type(guid) ~= "string" then return nil end
    local kind, _, _, _, _, id
    if _G.strsplit then
        kind, _, _, _, _, id = _G.strsplit("-", guid)
    else
        kind, id = guid:match("^([^%-]+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    end
    if kind == "Creature" or kind == "Vehicle" then
        return tonumber(id)
    end
    return nil
end

function REC.OnRareUnit(npcID, unit, classification)
    if not npcID then return end
    local nowTs = _G.time and _G.time() or 0
    local seenStore = R.GetStore("seen")
    seenStore[npcID] = nowTs

    local uGuid = unit and _G.UnitGUID and _G.UnitGUID(unit)
    if uGuid and not issecretvalue(uGuid) and type(uGuid) == "string" and uGuid ~= "" then
        recentRareGUIDs[uGuid] = npcID
        local inCombat = _G.UnitAffectingCombat and _G.UnitAffectingCombat("player")
        local tapDenied = _G.UnitIsTapDenied and _G.UnitIsTapDenied(unit)
        if inCombat and not issecretvalue(inCombat) and not issecretvalue(tapDenied) and not tapDenied then
            engagedRareGUIDs[uGuid] = (_G.GetTime and _G.GetTime()) or 0
        end
    end

    if R.Get("recordSightings") == false then return end

    local knownRaw = sfui.rares_data and sfui.rares_data.RARES and sfui.rares_data.RARES[npcID]
    local entry = R.GetRare(npcID)
    local isUnmapped = (not knownRaw) or (entry and entry.isUnmapped)
    if not isUnmapped then return end

    local nowMono = _G.GetTime and _G.GetTime() or 0
    local lastRec = sightingThrottle[npcID]
    if lastRec and (nowMono - lastRec) < 60 then return end
    sightingThrottle[npcID] = nowMono

    local mapID = R.GetPlayerZoneMapID()
    local px, py = nil, nil
    if mapID and _G.C_Map and _G.C_Map.GetPlayerMapPosition then
        local pos = _G.C_Map.GetPlayerMapPosition(mapID, "player")
        if pos and not issecretvalue(pos) then
            local x, y = pos:GetXY()
            if x and y and not issecretvalue(x) and not issecretvalue(y) then
                px, py = round4(x), round4(y)
            end
        end
    end

    local uName = unit and _G.UnitName and _G.UnitName(unit)
    if not uName or issecretvalue(uName) or type(uName) ~= "string" or uName == "" then
        uName = (entry and entry.name) or ("rare " .. tostring(npcID))
    end
    uName = uName:lower()

    local uLv = unit and _G.UnitLevel and _G.UnitLevel(unit)
    if not uLv or issecretvalue(uLv) or type(uLv) ~= "number" or uLv < 1 then
        uLv = (entry and entry.maxLevel) or 1
    end

    local sightings = R.GetStore("sightings")
    local existing = sightings[npcID] or sightings[tostring(npcID)]
    local count = (type(existing) == "table" and tonumber(existing.count) or 0) + 1
    if sightings[tostring(npcID)] and not sightings[npcID] then
        sightings[tostring(npcID)] = nil
    end
    sightings[npcID] = {
        n     = uName,
        lv    = uLv,
        c     = classification or "rare",
        m     = mapID or (type(existing) == "table" and existing.m) or 0,
        x     = px or (type(existing) == "table" and existing.x) or 0,
        y     = py or (type(existing) == "table" and existing.y) or 0,
        t     = nowTs,
        count = count,
    }

    if not announcedSession[npcID] then
        announcedSession[npcID] = true
        if R.Get("announceSightings") ~= false and sfui.common and sfui.common.print then
            local zName = (mapID and R.GetZoneInfo(mapID)) or "unknown zone"
            sfui.common.print(string_format("new rare sighting recorded: %s (%s). /sfrares export to share.", uName,
                zName))
        end
    end

    R.InvalidateEntry(npcID)
    R.Bump("sighting")
end

local function is_known_or_recent_rare(npcID, guid)
    if not npcID then return false end
    if R.GetRare and R.GetRare(npcID) then return true end
    if guid and recentRareGUIDs[guid] == npcID then return true end
    return false
end

local function on_party_kill(_, _attackerGUID, targetGUID)
    if not targetGUID or issecretvalue(targetGUID) or type(targetGUID) ~= "string" then return end
    local npcID = extract_creature_id(targetGUID)
    if npcID and is_known_or_recent_rare(npcID, targetGUID) and R.RecordKill then
        engagedRareGUIDs[targetGUID] = nil
        R.RecordKill(npcID, targetGUID)
    end
end

local function on_player_target_changed()
    if not (_G.UnitExists and _G.UnitExists("target")) then return end
    local inCombat = _G.UnitAffectingCombat and _G.UnitAffectingCombat("player")
    if not inCombat or issecretvalue(inCombat) then return end
    local tapDenied = _G.UnitIsTapDenied and _G.UnitIsTapDenied("target")
    if issecretvalue(tapDenied) or tapDenied then return end
    local guid = _G.UnitGUID and _G.UnitGUID("target")
    if not guid or issecretvalue(guid) or type(guid) ~= "string" then return end
    local npcID = extract_creature_id(guid)
    if npcID and is_known_or_recent_rare(npcID, guid) then
        engagedRareGUIDs[guid] = (_G.GetTime and _G.GetTime()) or 0
    end
end

local function on_unit_died(_, unitGUID)
    if not unitGUID or issecretvalue(unitGUID) or type(unitGUID) ~= "string" then return end
    local npcID = extract_creature_id(unitGUID)
    if not (npcID and is_known_or_recent_rare(npcID, unitGUID)) then return end

    local nowMono = (_G.GetTime and _G.GetTime()) or 0
    local engAt = engagedRareGUIDs[unitGUID]
    local isCredit = (engAt ~= nil and (nowMono - engAt) <= 60)
    if not isCredit and _G.UnitGUID then
        local tGuid = _G.UnitGUID("target")
        local inCombat = _G.UnitAffectingCombat and _G.UnitAffectingCombat("player")
        local tapDenied = _G.UnitIsTapDenied and _G.UnitIsTapDenied("target")
        if tGuid and not issecretvalue(tGuid) and tGuid == unitGUID
            and inCombat and not issecretvalue(inCombat)
            and not issecretvalue(tapDenied) and not tapDenied then
            isCredit = true
        end
    end

    if isCredit then
        engagedRareGUIDs[unitGUID] = nil
        if R.RecordKill then
            R.RecordKill(npcID, unitGUID)
        end
    end
end

local function on_loot_opened()
    local num = _G.GetNumLootItems and _G.GetNumLootItems() or 0
    if num <= 0 or not _G.GetLootSourceInfo then return end

    local canRecordLoot = (R.Get("recordSightings") ~= false) and (_G.GetLootSlotLink ~= nil)
    local lootStore = canRecordLoot and R.GetStore("loot") or nil
    local changed = false

    for slot = 1, num do
        local itemID = nil
        if canRecordLoot then
            local link = _G.GetLootSlotLink(slot)
            if link and not issecretvalue(link) and type(link) == "string" then
                itemID = tonumber(link:match("item:(%d+)"))
            end
        end

        local srcCount = select("#", _G.GetLootSourceInfo(slot))
        for i = 1, srcCount, 2 do
            local guid = select(i, _G.GetLootSourceInfo(slot))
            local npcID = extract_creature_id(guid)
            if npcID and is_known_or_recent_rare(npcID, guid) then
                if R.RecordKill then
                    R.RecordKill(npcID, guid)
                end
                if canRecordLoot and lootStore and itemID and itemID > 0 and R.GetRare(npcID) then
                    local tbl = lootStore[npcID]
                    if type(tbl) ~= "table" then
                        tbl = {}
                        lootStore[npcID] = tbl
                    end
                    tbl[itemID] = (tonumber(tbl[itemID]) or 0) + 1
                    changed = true
                end
            end
        end
    end

    if changed then
        if R.loot and R.loot.BumpLootRevision then
            R.loot.BumpLootRevision()
        end
        R.Bump("loot")
    end
end

function REC.BuildExport()
    local lines = {}
    local sightings = R.GetStore("sightings")
    local rareIDs = {}
    for k in pairs(sightings) do
        local nid = tonumber(k)
        if nid then rareIDs[#rareIDs + 1] = nid end
    end
    table_sort(rareIDs)

    for _, nid in ipairs(rareIDs) do
        local s = sightings[nid] or sightings[tostring(nid)]
        if type(s) == "table" then
            lines[#lines + 1] = string_format(
                "rare|%d|%s|%d|%s|%d|%.4f|%.4f|%d",
                nid,
                tostring(s.n or ""):gsub("|", "/"),
                tonumber(s.lv) or 1,
                tostring(s.c or "rare"),
                tonumber(s.m) or 0,
                tonumber(s.x) or 0,
                tonumber(s.y) or 0,
                tonumber(s.count) or 1
            )
        end
    end

    local lootStore = R.GetStore("loot")
    local lootNpcIDs = {}
    for k in pairs(lootStore) do
        local nid = tonumber(k)
        if nid then lootNpcIDs[#lootNpcIDs + 1] = nid end
    end
    table_sort(lootNpcIDs)

    for _, nid in ipairs(lootNpcIDs) do
        local tbl = lootStore[nid] or lootStore[tostring(nid)]
        if type(tbl) == "table" then
            local iids = {}
            for ik in pairs(tbl) do
                local iid = tonumber(ik)
                if iid then iids[#iids + 1] = iid end
            end
            table_sort(iids)
            for _, iid in ipairs(iids) do
                lines[#lines + 1] = string_format("loot|%d|%d|%d", nid, iid, tonumber(tbl[iid]) or 1)
            end
        end
    end

    if #lines == 0 then
        return "no sightings or rare loot recorded yet."
    end
    return table_concat(lines, "\n")
end

local function create_export_frame()
    if exportFrame then return exportFrame end
    local theme = sfui.theme
    local widgets = sfui.widgets

    local f = _G.CreateFrame("Frame", "sfui_rares_export", _G.UIParent, "BackdropTemplate")
    f:SetSize(480, 320)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)

    if theme and theme.ApplyWindowStyle then theme.ApplyWindowStyle(f) end
    if theme and theme.CreateWindowHeader then
        f.headerBar = theme.CreateWindowHeader(f, "rares sightings export", 480)
    else
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText("rares sightings export")
        f.titleText = title
    end

    local closeBtn = widgets and widgets.create_close_button and
    widgets.create_close_button(f, function() f:Hide() end, 20)
    if closeBtn then
        closeBtn:SetPoint("TOPRIGHT", -8, -8)
        f.closeBtn = closeBtn
    end

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", 14, -38)
    hint:SetTextColor(0.7, 0.7, 0.7)
    hint:SetText("press ctrl+c to copy and feed into sync-rares.py --sightings")

    local sf, sc = widgets.create_scroll_frame(f, "sfui_rares_export_scroll", 430, 240)
    sf:SetPoint("TOPLEFT", 14, -58)
    sf:SetPoint("BOTTOMRIGHT", -30, 14)
    if theme and theme.ApplyScrollBarStyle and sf.ScrollBar then
        theme.ApplyScrollBarStyle(sf.ScrollBar)
    end

    local eb = _G.CreateFrame("EditBox", nil, sc, "BackdropTemplate")
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetFontObject("ChatFontNormal")
    eb:SetWidth(426)
    eb:SetPoint("TOPLEFT", sc, "TOPLEFT", 2, -2)
    eb:SetScript("OnEscapePressed", function() f:Hide() end)
    if theme and theme.ApplyInputStyle then theme.ApplyInputStyle(eb) end
    f.editBox = eb

    if theme and theme.RegisterWindow then
        theme.RegisterWindow(f, function(_, pal)
            if f.headerBar and theme.ApplyHeaderStyle then
                theme.ApplyHeaderStyle(f.headerBar, "rares sightings export")
            end
            if theme.ApplyInputStyle then theme.ApplyInputStyle(eb) end
        end)
    end

    if _G.UISpecialFrames then
        _G.UISpecialFrames[#_G.UISpecialFrames + 1] = "sfui_rares_export"
    end
    f:Hide()
    exportFrame = f
    return f
end

function REC.ShowExport()
    local f = create_export_frame()
    local txt = REC.BuildExport()
    f.editBox:SetText(txt)
    f:Show()
    f:Raise()
    f.editBox:SetFocus()
    f.editBox:HighlightText()
end

function REC.Enable(mod)
    if not mod or REC._enabled then return end
    REC._enabled = true
    mod:RegisterEvent("LOOT_OPENED", on_loot_opened)
    mod:RegisterEvent("PARTY_KILL", on_party_kill)
    mod:RegisterEvent("UNIT_DIED", on_unit_died)
    mod:RegisterEvent("PLAYER_TARGET_CHANGED", on_player_target_changed)
end
