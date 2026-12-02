local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.dungeonjournal = sfui.dungeonjournal or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/map/providers/pins_dungeonjournal.lua
--  WorldMap Pin Provider: Camelot & Classic Dungeon Entrances & Quests
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

local pins = sfui.pins
if not pins then return end

local _G                  = _G
local UnitLevel           = _G.UnitLevel
local IsShiftKeyDown      = _G.IsShiftKeyDown
local ipairs              = _G.ipairs
local pairs               = _G.pairs
local tostring            = _G.tostring
local wipe                = sfui.common.wipe
local string_format       = string.format
local table_insert        = _G.table.insert

local TEX_COORD_08        = { 0.08, 0.92, 0.08, 0.92 }
local TEX_COORD_01        = { 0, 1, 0, 1 }
local COLOR_BLACK         = { 0, 0, 0, 1 }
local COLOR_WHITE         = { 1, 1, 1, 1 }
local COLOR_UNDERLEVEL    = { 0.85, 0.55, 0.55, 0.85 }
local COLOR_GOLD          = { 1, 0.82, 0, 1 }

local entrancePinCache    = {}
local entrancePinCacheSig = nil
local questPinCache       = {}
local questPinCacheSig    = nil
local djPinCacheRev       = 0

-- ─── Helper: DB Access ────────────────────────────────────────────────────────
local DJ_DB = sfui.dungeonjournal.GetDB

local function GetOption(key)
    if sfui.dungeonjournal and sfui.dungeonjournal.GetOption and sfui.dungeonjournal.GetOption ~= GetOption then
        return sfui.dungeonjournal.GetOption(key) == true
    end
    local saved = DJ_DB()
    if key == "showEntrancePins" or key == "showQuestPins" or key == "questPinsRequireLevel" then
        return saved[key] ~= false
    elseif key == "autoHideTrivialPins" then
        return saved[key] == true
    end
    return saved[key] == true
end

local function SetOption(key, val)
    if sfui.dungeonjournal and sfui.dungeonjournal.SetOption and sfui.dungeonjournal.SetOption ~= SetOption then
        sfui.dungeonjournal.SetOption(key, val)
        return
    end
    local saved = DJ_DB()
    saved[key] = val
    pins.RequestRefresh(0)
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_SETTING_CHANGED", key, val)
    end
end

sfui.dungeonjournal.GetOption = sfui.dungeonjournal.GetOption or GetOption
sfui.dungeonjournal.SetOption = sfui.dungeonjournal.SetOption or SetOption

local function IsQuestPickedUpInDungeon(q)
    if not q then return false end
    local cached = q._inDungeon
    if cached ~= nil then return cached end
    local res = false
    if q.pickedUpInDungeon == true or q.inDungeon == true then
        res = true
    elseif q.pickup then
        local lower = q.pickup:lower()
        if (lower:find("inside ", 1, true)
            or lower:find("in dungeon", 1, true)
            or lower:find("dropped by ", 1, true)
            or lower:find("drops from ", 1, true)
            or lower:find("drop from ", 1, true)
            or lower:find("dropped inside", 1, true)
            or lower:find("drops in ", 1, true)
            or lower:find("item start:", 1, true)
            or lower:find("found inside", 1, true)
            or lower:find("looted in ", 1, true)
            or lower:find("looted from ", 1, true))
            and not lower:find("outside", 1, true)
        then
            res = true
        end
    end
    q._inDungeon = res
    return res
end

-- ─── Interactive Tooltip Handlers ─────────────────────────────────────────────
local function OnEnterEntrance(pin, tooltip, pinData)
    local d = pinData.dungeon
    if not d then return end

    tooltip:SetOwner(pin, "ANCHOR_RIGHT")
    tooltip:AddLine((pinData.title or d.name or "dungeon entrance"):lower(), 1, 0.82, 0)
    if d.level then tooltip:AddLine("level: " .. d.level, 0.85, 0.85, 0.85) end
    if d.zone then tooltip:AddLine("zone: " .. d.zone:lower(), 0.65, 0.65, 0.65) end
    if pinData.detail and pinData.detail ~= "" then tooltip:AddLine(pinData.detail:lower(), 0.75, 0.85, 1.0, true) end

    local db = sfui.dj_camelot or (sfui.data and sfui.data.dj_camelot)
    local playerFaction = (sfui.common and sfui.common.get_player_faction and sfui.common.get_player_faction()) or "Alliance"
    local playerLevel = (UnitLevel and UnitLevel("player")) or 1

    local totalQuests = 0
    local available = 0
    local inLog = 0
    local completed = 0
    local pFaction = playerFaction and playerFaction:lower() or "alliance"
    local checkClassRace = sfui.dungeonjournal and sfui.dungeonjournal.IsQuestClassRaceEligible
    local getChainInfo = sfui.dungeonjournal and sfui.dungeonjournal.GetQuestChainInfo
    for _, q in ipairs(d.quests or {}) do
        local f = q.faction and q.faction:lower() or "both"
        local classRaceOk = (not checkClassRace) or checkClassRace(q)
        if (f == "both" or f == pFaction) and classRaceOk then
            totalQuests = totalQuests + 1
            local minLvl = q.minLevel or (db and db.questMinLevels and db.questMinLevels[q.id]) or 1
            if pins.IsQuestCompleted(q.id) then
                completed = completed + 1
            elseif pins.IsQuestActive(q.id) then
                inLog = inLog + 1
            else
                local steps, currentStep, currentStepIndex = nil, nil, nil
                if getChainInfo then
                    steps, currentStep, currentStepIndex = getChainInfo(q)
                end
                if steps and currentStep then
                    local stepMinLvl = currentStep.minLevel
                        or (currentStepIndex == 1 and q.chainStart and q.chainStart.minLevel)
                        or (db and db.questMinLevels and currentStep.id and db.questMinLevels[currentStep.id])
                        or minLvl
                    if currentStep.id and pins.IsQuestActive(currentStep.id) then
                        inLog = inLog + 1
                    elseif playerLevel >= stepMinLvl then
                        available = available + 1
                    end
                elseif playerLevel >= minLvl then
                    available = available + 1
                end
            end
        end
    end

    if totalQuests > 0 then
        tooltip:AddLine(
            string_format("quests: %d available · %d in log · %d completed", available, inLog, completed),
            0.75, 0.75, 0.75)
    end

    tooltip:AddLine(" ")
    tooltip:AddLine("|cff00ff00<click to open adventure guide>|r", 0, 1, 0)
    tooltip:AddLine("|cff00bfff<shift-click to set map waypoint>|r", 0, 0.75, 1)
    tooltip:AddLine("|cffcc88ff<alt-click to draw travel route>|r", 0.8, 0.55, 1)
    tooltip:AddLine("|cffff4444<right-click for pin options>|r", 1, 0.35, 0.35)
    tooltip:AddLine("|cff888888<shift-right-click to fast hide>|r", 0.6, 0.6, 0.6)
    tooltip:Show()
end

local function OnClickEntrance(pin, mouseBtn, pinData)
    local d = pinData.dungeon
    if not d then return end
    local dID = d.id

    if mouseBtn == "RightButton" then
        if IsShiftKeyDown() then
            if sfui.dungeonjournal and sfui.dungeonjournal.SetDungeonHidden then
                sfui.dungeonjournal.SetDungeonHidden(dID, true)
                if sfui.print then
                    sfui.print(string_format("hidden |cffffd100%s|r and its map pins. |cff00ccff|Hsfui_undo:dungeon:%s|h[undo]|h|r", d.name or "dungeon", dID))
                end
            end
            return
        else
            local items = {
                {
                    text = "hide pins for " .. (d.name and d.name:lower() or "dungeon"),
                    color = { 1.0, 0.7, 0.4 },
                    func = function()
                        if sfui.dungeonjournal and sfui.dungeonjournal.SetDungeonPinsHidden then
                            sfui.dungeonjournal.SetDungeonPinsHidden(dID, true)
                            if sfui.print then
                                sfui.print(string_format("hidden map pins for |cffffd100%s|r. |cff00ccff|Hsfui_undo:pins:%s|h[undo]|h|r", d.name or "dungeon", dID))
                            end
                        end
                    end,
                },
                {
                    text = "hide " .. (d.name and d.name:lower() or "dungeon") .. " & pins",
                    color = { 1.0, 0.4, 0.4 },
                    func = function()
                        if sfui.dungeonjournal and sfui.dungeonjournal.SetDungeonHidden then
                            sfui.dungeonjournal.SetDungeonHidden(dID, true)
                            if sfui.print then
                                sfui.print(string_format("hidden |cffffd100%s|r and its map pins. |cff00ccff|Hsfui_undo:dungeon:%s|h[undo]|h|r", d.name or "dungeon", dID))
                            end
                        end
                    end,
                },
                {
                    text = "draw travel route",
                    color = { 0.8, 0.55, 1.0 },
                    func = function()
                        local ent = d.entrance
                        if ent and ent.mapID and ent.x and ent.y and sfui.dj_travel and sfui.dj_travel.RouteTo then
                            sfui.dj_travel.RouteTo(ent.mapID, ent.x, ent.y, (d.name or "dungeon") .. " entrance", ent.label)
                        end
                    end,
                },
                {
                    text = "open in adventure guide",
                    color = { 0.4, 1.0, 0.4 },
                    func = function()
                        if sfui.dungeonjournal and sfui.dungeonjournal.SelectDungeon then
                            sfui.dungeonjournal.SelectDungeon(dID, nil, true)
                        end
                    end,
                },
            }

            if sfui.dungeonjournal and sfui.dungeonjournal.GetHiddenCounts then
                local _, _, _, totalHidden = sfui.dungeonjournal.GetHiddenCounts()
                if totalHidden and totalHidden > 0 then
                    table_insert(items, {
                        text = "manage hidden items (" .. totalHidden .. ")...",
                        color = { 1.0, 0.82, 0.0 },
                        func = function()
                            if sfui.dungeonjournal.OpenHiddenManager then
                                sfui.dungeonjournal.OpenHiddenManager()
                            end
                        end,
                    })
                end
            end

            table_insert(items, {
                text = "cancel",
                color = { 0.6, 0.6, 0.6 },
                func = function() end,
            })

            if sfui.dungeonjournal and sfui.dungeonjournal.ShowContextMenu then
                sfui.dungeonjournal.ShowContextMenu(pin, d.name and d.name:lower() or "dungeon entrance", items)
            end
            return
        end
    end

    if _G.IsAltKeyDown and _G.IsAltKeyDown() and sfui.dj_travel and sfui.dj_travel.RouteTo then
        local ent = d.entrance
        if ent and ent.mapID and ent.x and ent.y then
            sfui.dj_travel.RouteTo(ent.mapID, ent.x, ent.y, (d.name or "dungeon") .. " entrance", ent.label)
            return
        end
    end

    if sfui.dungeonjournal and sfui.dungeonjournal.SelectDungeon then
        sfui.dungeonjournal.SelectDungeon(dID, nil, true)
    end
end

local function OnEnterQuestGroup(pin, tooltip, pinData)
    local g = pinData.groupData
    if not g or not g.quests or #g.quests == 0 then return end
    local playerLevel = (UnitLevel and UnitLevel("player")) or 1

    tooltip:SetOwner(pin, "ANCHOR_RIGHT")
    if #g.quests == 1 then
        local item = g.quests[1]
        local q = item.quest
        local d = item.dungeon
        local minLvl = item.minLevel or q.minLevel or 1
        local underlevel = (playerLevel < minLvl)

        tooltip:AddLine(q.name or "dungeon quest", 1, 0.82, 0)
        tooltip:AddLine("dungeon: " .. (d.name or ""), 0.85, 0.85, 0.85)
        if (q.isChainStep or q.isChainStart) and q.parentQuest then
            local stepStr = string_format("step %d of %d in quest chain for: %s", q.chainStep or 1, q.chainTotal or 1, q.parentQuest.name or "dungeon quest")
            tooltip:AddLine("|cffffaa00" .. stepStr .. "|r", 1, 0.85, 0.3)
        end
        if q.pickup and q.pickup ~= "" then
            tooltip:AddLine("starts from: " .. q.pickup, 0.85, 0.85, 0.85)
        end
        local qCoords = sfui.dj_camelot and sfui.dj_camelot.GetQuestCoords and q.id and sfui.dj_camelot.GetQuestCoords(q.id)
        if qCoords and qCoords.detail and qCoords.detail ~= "" then
            tooltip:AddLine("location: " .. tostring(qCoords.detail):lower(), 0.75, 0.85, 1.0, true)
        end
        if underlevel then
            tooltip:AddLine(string_format("requires level: %d  (your level %d)", minLvl, playerLevel), 1, 0.35, 0.35)
            tooltip:AddLine("status: |cffff4444locked (level requirement not met)|r", 1, 0.35, 0.35)
        else
            if q.level then
                tooltip:AddLine(string_format("requires level: %d  (rec %s)", minLvl, tostring(q.level)), 0.65, 0.65, 0.65)
            else
                tooltip:AddLine(string_format("requires level: %d", minLvl), 0.65, 0.65, 0.65)
            end
            if q.isChainStep or q.isChainStart then
                tooltip:AddLine(string_format("status: |cffffd100available to pick up (chain step %d/%d)|r", q.chainStep or 1, q.chainTotal or 1), 0.65, 0.65, 0.65)
            else
                tooltip:AddLine("status: |cffffd100available to pick up|r", 0.65, 0.65, 0.65)
            end
        end
        if q.objective and q.objective ~= "" then
            tooltip:AddLine(" ")
            tooltip:AddLine(q.objective, 0.75, 0.75, 0.75, true)
        end
    else
        tooltip:AddLine(string_format("dungeon quests (%d)", #g.quests), 1, 0.82, 0)
        local giver = g.quests[1].quest.pickup
        if giver and giver ~= "" then
            tooltip:AddLine("starts from: " .. giver, 0.85, 0.85, 0.85)
        end
        tooltip:AddLine(" ")
        for _, item in ipairs(g.quests) do
            local q = item.quest
            local d = item.dungeon
            local minLvl = item.minLevel or q.minLevel or 1
            local statusBadge
            if playerLevel < minLvl then
                statusBadge = string_format(" |cffff4444[req lvl %d]|r", minLvl)
            else
                statusBadge = string_format(" |cff888888[lvl %s]|r", tostring(q.level or minLvl))
            end
            local chainBadge = (q.isChainStep or q.isChainStart) and string_format(" |cffffaa00[step %d/%d]|r", q.chainStep or 1, q.chainTotal or 1) or ""
            tooltip:AddLine(string_format("- [%s] %s%s%s", d.name or "", q.name or "", chainBadge, statusBadge), 0.9, 0.9, 0.9)
        end
    end

    tooltip:AddLine(" ")
    tooltip:AddLine("|cff00ff00<click to open adventure guide>|r", 0, 1, 0)
    tooltip:AddLine("|cff00bfff<shift-click to set map waypoint>|r", 0, 0.75, 1)
    tooltip:AddLine("|cffcc88ff<alt-click to draw travel route>|r", 0.8, 0.55, 1)
    tooltip:AddLine("|cffff4444<right-click for pin options>|r", 1, 0.35, 0.35)
    tooltip:AddLine("|cff888888<shift-right-click to fast hide pin>|r", 0.6, 0.6, 0.6)
    tooltip:Show()
end

local function OnClickQuestGroup(pin, mouseBtn, pinData)
    local g = pinData.groupData
    if not g or not g.quests or #g.quests == 0 then return end
    local item = g.quests[1]
    local q = item.quest
    local d = item.dungeon

    if mouseBtn == "RightButton" then
        if IsShiftKeyDown() then
            local qID = q.id
            if sfui.dungeonjournal and sfui.dungeonjournal.SetQuestPinHidden then
                sfui.dungeonjournal.SetQuestPinHidden(qID, true)
                if sfui.print then
                    sfui.print(string_format("hidden quest pin |cffffd100%s|r. |cff00ccff|Hsfui_undo:quest:%s|h[undo]|h|r", q.name or "quest", tostring(qID)))
                end
            end
            return
        else
            local items = {}
            if #g.quests == 1 then
                table_insert(items, {
                    text = "hide this quest pin",
                    color = { 1.0, 0.7, 0.4 },
                    func = function()
                        if sfui.dungeonjournal and sfui.dungeonjournal.SetQuestPinHidden then
                            sfui.dungeonjournal.SetQuestPinHidden(q.id, true)
                            if sfui.print then
                                sfui.print(string_format("hidden quest pin |cffffd100%s|r. |cff00ccff|Hsfui_undo:quest:%s|h[undo]|h|r", q.name or "quest", tostring(q.id)))
                            end
                        end
                    end,
                })
            else
                for _, it in ipairs(g.quests) do
                    local curQ = it.quest
                    table_insert(items, {
                        text = "hide pin: " .. (curQ.name or "quest"),
                        color = { 1.0, 0.7, 0.4 },
                        func = function()
                            if sfui.dungeonjournal and sfui.dungeonjournal.SetQuestPinHidden then
                                sfui.dungeonjournal.SetQuestPinHidden(curQ.id, true)
                                if sfui.print then
                                    sfui.print(string_format("hidden quest pin |cffffd100%s|r. |cff00ccff|Hsfui_undo:quest:%s|h[undo]|h|r", curQ.name or "quest", tostring(curQ.id)))
                                end
                            end
                        end,
                    })
                end
                table_insert(items, {
                    text = "hide all " .. #g.quests .. " pins at location",
                    color = { 1.0, 0.5, 0.3 },
                    func = function()
                        for _, it in ipairs(g.quests) do
                            if sfui.dungeonjournal and sfui.dungeonjournal.SetQuestPinHidden then
                                sfui.dungeonjournal.SetQuestPinHidden(it.quest.id, true)
                            end
                        end
                        if sfui.print then
                            sfui.print(string_format("hidden %d quest pins at this location.", #g.quests))
                        end
                    end,
                })
            end

            table_insert(items, {
                text = "hide all pins for " .. (d.name and d.name:lower() or "dungeon"),
                color = { 1.0, 0.5, 0.5 },
                func = function()
                    if sfui.dungeonjournal and sfui.dungeonjournal.SetDungeonPinsHidden then
                        sfui.dungeonjournal.SetDungeonPinsHidden(d.id, true)
                        if sfui.print then
                            sfui.print(string_format("hidden map pins for |cffffd100%s|r. |cff00ccff|Hsfui_undo:pins:%s|h[undo]|h|r", d.name or "dungeon", d.id))
                        end
                    end
                end,
            })

            table_insert(items, {
                text = "hide " .. (d.name and d.name:lower() or "dungeon") .. " & pins",
                color = { 1.0, 0.3, 0.3 },
                func = function()
                    if sfui.dungeonjournal and sfui.dungeonjournal.SetDungeonHidden then
                        sfui.dungeonjournal.SetDungeonHidden(d.id, true)
                        if sfui.print then
                            sfui.print(string_format("hidden |cffffd100%s|r and its map pins. |cff00ccff|Hsfui_undo:dungeon:%s|h[undo]|h|r", d.name or "dungeon", d.id))
                        end
                    end
                end,
            })

            table_insert(items, {
                text = "draw travel route",
                color = { 0.8, 0.55, 1.0 },
                func = function()
                    if pinData.mapID and pinData.x and pinData.y and sfui.dj_travel and sfui.dj_travel.RouteTo then
                        sfui.dj_travel.RouteTo(pinData.mapID, pinData.x, pinData.y, q.name or "dungeon quest")
                    end
                end,
            })

            table_insert(items, {
                text = "open in adventure guide",
                color = { 0.4, 1.0, 0.4 },
                func = function()
                    local targetQuestID = (q.parentQuest and q.parentQuest.id) or q.id
                    if sfui.dungeonjournal and sfui.dungeonjournal.SelectQuest then
                        sfui.dungeonjournal.SelectQuest(d.id, targetQuestID)
                    elseif sfui.dungeonjournal and sfui.dungeonjournal.SelectDungeon then
                        sfui.dungeonjournal.SelectDungeon(d.id, nil, true)
                    end
                end,
            })

            if sfui.dungeonjournal and sfui.dungeonjournal.GetHiddenCounts then
                local _, _, _, totalHidden = sfui.dungeonjournal.GetHiddenCounts()
                if totalHidden and totalHidden > 0 then
                    table_insert(items, {
                        text = "manage hidden items (" .. totalHidden .. ")...",
                        color = { 1.0, 0.82, 0.0 },
                        func = function()
                            if sfui.dungeonjournal.OpenHiddenManager then
                                sfui.dungeonjournal.OpenHiddenManager()
                            end
                        end,
                    })
                end
            end

            table_insert(items, {
                text = "cancel",
                color = { 0.6, 0.6, 0.6 },
                func = function() end,
            })

            local menuTitle = (#g.quests == 1) and (q.name and q.name:lower() or "quest") or string_format("%d quests (%s)", #g.quests, d.name and d.name:lower() or "")
            if sfui.dungeonjournal and sfui.dungeonjournal.ShowContextMenu then
                sfui.dungeonjournal.ShowContextMenu(pin, menuTitle, items)
            end
            return
        end
    end

    if _G.IsAltKeyDown and _G.IsAltKeyDown() and sfui.dj_travel and sfui.dj_travel.RouteTo and pinData.mapID and pinData.x and pinData.y then
        sfui.dj_travel.RouteTo(pinData.mapID, pinData.x, pinData.y, q.name or "dungeon quest")
        return
    end

    local targetQuestID = (q.parentQuest and q.parentQuest.id) or q.id
    if sfui.dungeonjournal and sfui.dungeonjournal.SelectQuest then
        sfui.dungeonjournal.SelectQuest(item.dungeon.id, targetQuestID)
    elseif sfui.dungeonjournal and sfui.dungeonjournal.SelectDungeon then
        sfui.dungeonjournal.SelectDungeon(item.dungeon.id, nil, true)
    end
end

-- ─── Spatial Indices (lazy built once per db) ─────────────────────────────────
local indexedEntranceDB = nil
local entrancesByMapID = {}
local indexedQuestDB = nil
local questsByMapID = {}

local function AddBucketEntry(mapTable, mapID, entry)
    if not mapID then return end
    local bucket = mapTable[mapID]
    if not bucket then
        bucket = {}
        mapTable[mapID] = bucket
    end
    table_insert(bucket, entry)
end

local function EnsureEntranceIndex(db)
    if indexedEntranceDB == db then return end
    indexedEntranceDB = db
    entrancesByMapID = {}

    local function IndexList(list)
        if not list then return end
        for _, d in ipairs(list) do
            if d.entrance and d.entrance.mapID and d.entrance.x and d.entrance.y then
                AddBucketEntry(entrancesByMapID, d.entrance.mapID, {
                    dungeon  = d,
                    entrance = d.entrance,
                    extraIdx = nil,
                })
            end
            if d.extraEntrances then
                for idx, ex in ipairs(d.extraEntrances) do
                    if ex and ex.mapID and ex.x and ex.y then
                        AddBucketEntry(entrancesByMapID, ex.mapID, {
                            dungeon  = d,
                            entrance = ex,
                            extraIdx = idx,
                        })
                    end
                end
            end
        end
    end

    IndexList(db.dungeons)
    IndexList(db.raids)
end

local function EnsureQuestMapIndex(db)
    if indexedQuestDB == db then return end
    indexedQuestDB = db
    questsByMapID = {}
    local questCoords = db.questCoords

    local function IndexQuestList(list)
        if not list then return end
        for _, d in ipairs(list) do
            for _, q in ipairs(d.quests or {}) do
                local seenMaps = {}
                local function MarkCoord(coords)
                    if coords and coords.mapID and not seenMaps[coords.mapID] then
                        seenMaps[coords.mapID] = true
                        AddBucketEntry(questsByMapID, coords.mapID, {
                            dungeon = d,
                            quest   = q,
                        })
                    end
                end

                MarkCoord(questCoords and q.id and questCoords[q.id])
                MarkCoord(q.coords)

                if q.chainStart then
                    MarkCoord(q.chainStart.coords)
                    MarkCoord(questCoords and q.chainStart.id and questCoords[q.chainStart.id])
                end
                if q.chain then
                    for _, s in ipairs(q.chain) do
                        MarkCoord(s.coords)
                        MarkCoord(questCoords and s.id and questCoords[s.id])
                    end
                end
            end
        end
    end

    IndexQuestList(db.dungeons)
    IndexQuestList(db.raids)
end

-- ─── Provider Implementation ──────────────────────────────────────────────────
local function GetEntrancePins(mapID, playerLevel, playerFaction)
    local djdb = DJ_DB()
    if djdb.showEntrancePins == false then return nil end
    local db = sfui.dj_camelot or (sfui.data and sfui.data.dj_camelot)
    if not db then return nil end

    EnsureEntranceIndex(db)
    local entries = entrancesByMapID[mapID]
    if not entries then return nil end

    local autoHideTrivial = djdb.autoHideTrivialPins == true
    local sig = tostring(djPinCacheRev) .. ":" .. tostring(autoHideTrivial and (playerLevel or 1) or 0) .. ":" .. tostring(db)
    if entrancePinCacheSig ~= sig then
        entrancePinCacheSig = sig
        wipe(entrancePinCache)
    end
    local cached = entrancePinCache[mapID]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end

    local out = {}
    local dj = sfui.dungeonjournal
    for _, item in ipairs(entries) do
        local d = item.dungeon
        local ent = item.entrance
        local extraIdx = item.extraIdx
        local hidden = dj and dj.AreDungeonPinsHidden and dj.AreDungeonPinsHidden(d.id)
        local trivial = autoHideTrivial and dj and dj.IsDungeonTrivial and dj.IsDungeonTrivial(d, playerLevel)
        if not hidden and not trivial then
            local iconTexture = d.iconStr or d.icon or "Interface\\Icons\\INV_Misc_Rune_01"
            table_insert(out, {
                id          = extraIdx and ("dj_entrance_" .. d.id .. "_extra_" .. extraIdx) or ("dj_entrance_" .. d.id),
                dungeonID   = d.id,
                provider    = "dj_entrances",
                mapID       = ent.mapID,
                x           = ent.x,
                y           = ent.y,
                size        = 22,
                icon        = iconTexture,
                texCoord    = TEX_COORD_08,
                borderColor = COLOR_BLACK,
                title       = (extraIdx and ent.label) or d.name or ent.label or "dungeon entrance",
                detail      = ent.detail,
                dungeon     = d,
                OnEnter     = OnEnterEntrance,
                OnClick     = OnClickEntrance,
            })
        end
    end

    if #out == 0 then
        entrancePinCache[mapID] = false
        return nil
    end
    entrancePinCache[mapID] = out
    return out
end

local function GetQuestPins(mapID, playerLevel, playerFaction)
    local djdb = DJ_DB()
    if djdb.showQuestPins == false then return nil end
    local db = sfui.dj_camelot or (sfui.data and sfui.data.dj_camelot)
    if not db then return nil end

    EnsureQuestMapIndex(db)
    local entries = questsByMapID[mapID]
    if not entries then return nil end

    local requireLevel = djdb.questPinsRequireLevel ~= false
    local pFaction     = playerFaction and playerFaction:lower() or "alliance"
    local qsRev        = (sfui.queststate and sfui.queststate.GetRevision and sfui.queststate.GetRevision()) or 0
    local sig          = tostring(djPinCacheRev) .. ":" .. tostring(qsRev) .. ":" .. tostring(playerLevel or 1) .. ":" .. pFaction .. ":" .. (requireLevel and "1" or "0") .. ":" .. tostring(db)
    if questPinCacheSig ~= sig then
        questPinCacheSig = sig
        wipe(questPinCache)
    end
    local cached = questPinCache[mapID]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end

    local questCoords  = db.questCoords
    local groups       = {}
    local dj           = sfui.dungeonjournal
    local checkClassRace = dj and dj.IsQuestClassRaceEligible
    local isDungeonHidden = dj and dj.AreDungeonPinsHidden
    local isQuestPinHidden = dj and dj.IsQuestPinHidden
    local getChainInfo = dj and dj.GetQuestChainInfo

    for _, entry in ipairs(entries) do
        local d = entry.dungeon
        local q = entry.quest
        if not (isDungeonHidden and isDungeonHidden(d.id)) then
            local minLevel = q.minLevel or (db.questMinLevels and db.questMinLevels[q.id]) or 1
            local levelEligible = (not requireLevel) or (playerLevel >= minLevel)
            local f = q.faction and q.faction:lower() or "both"
            local factionEligible = (f == "both" or f == pFaction)
            local classRaceEligible = (not checkClassRace) or checkClassRace(q)

            if factionEligible and classRaceEligible then
                local steps, currentStep, currentStepIndex, allDone = nil, nil, nil, nil
                if getChainInfo then
                    steps, currentStep, currentStepIndex, allDone = getChainInfo(q)
                end

                if steps then
                    if not allDone and currentStep then
                        local sf = currentStep.faction and currentStep.faction:lower() or f
                        local stepFactionEligible = (sf == "both" or sf == pFaction)
                        local stepClassRaceEligible = (not checkClassRace) or checkClassRace(currentStep)
                        local stepMinLevel = currentStep.minLevel or
                            (currentStepIndex == 1 and q.chainStart and q.chainStart.minLevel) or
                            (db.questMinLevels and currentStep.id and db.questMinLevels[currentStep.id]) or minLevel
                        local stepLevelEligible = (not requireLevel) or (playerLevel >= stepMinLevel)
                        local stepActive = currentStep.id and pins.IsQuestActive(currentStep.id)
                        local insideDungeon = IsQuestPickedUpInDungeon(currentStep)
                            or (currentStep.id == q.id and IsQuestPickedUpInDungeon(q))
                        local stepID = currentStep.id or q.id
                        local isStepHidden = isQuestPinHidden and isQuestPinHidden(stepID, d.id)

                        if stepFactionEligible and stepClassRaceEligible and not isStepHidden and stepLevelEligible and not stepActive and not insideDungeon then
                            local coords = currentStep.coords or (questCoords and currentStep.id and questCoords[currentStep.id])
                            if coords and coords.mapID == mapID then
                                local cx = coords.x or 0
                                local cy = coords.y or 0
                                if cx > 1 then cx = cx / 100 end
                                if cy > 1 then cy = cy / 100 end

                                local targetGroup = pins.FindOrCreateGroup(groups, cx, cy, 0.008, coords.mapID)
                                targetGroup.quests = targetGroup.quests or {}
                                local alreadyPresent = false
                                for _, it in ipairs(targetGroup.quests) do
                                    if it.quest and (it.quest.id == currentStep.id or it.quest.name == currentStep.name) then
                                        alreadyPresent = true
                                        break
                                    end
                                end
                                if not alreadyPresent then
                                    local chainItem = {
                                        id = currentStep.id or q.id,
                                        name = currentStep.name or q.name,
                                        pickup = currentStep.pickup or q.pickup,
                                        level = currentStep.level or q.level,
                                        minLevel = stepMinLevel,
                                        faction = currentStep.faction or f,
                                        objective = currentStep.objective or
                                            string_format("step %d of %d in the quest chain for %s.", currentStepIndex, #steps, q.name or "dungeon quest"),
                                        isChainStep = true,
                                        chainStep = currentStepIndex,
                                        chainTotal = #steps,
                                        parentQuest = q,
                                    }
                                    table_insert(targetGroup.quests, { quest = chainItem, dungeon = d, minLevel = stepMinLevel })
                                end
                            end
                        end
                    end
                else
                    local isDone = pins.IsQuestCompleted(q.id)
                    local isActive = pins.IsQuestActive(q.id)
                    local insideDungeon = IsQuestPickedUpInDungeon(q)
                    local isQuestHidden = isQuestPinHidden and isQuestPinHidden(q.id, d.id)

                    if not isQuestHidden and levelEligible and not isDone and not isActive and not insideDungeon then
                        local coords = (questCoords and questCoords[q.id]) or q.coords
                        if coords and coords.mapID == mapID then
                            local cx = coords.x or 0
                            local cy = coords.y or 0
                            if cx > 1 then cx = cx / 100 end
                            if cy > 1 then cy = cy / 100 end

                            local targetGroup = pins.FindOrCreateGroup(groups, cx, cy, 0.008, coords.mapID)
                            targetGroup.quests = targetGroup.quests or {}
                            table_insert(targetGroup.quests, { quest = q, dungeon = d, minLevel = minLevel })
                        end
                    end
                end
            end
        end
    end

    local out = {}
    for _, g in ipairs(groups) do
        if g.quests and #g.quests > 0 then
            local anyLevelMet = false
            for _, it in ipairs(g.quests) do
                if playerLevel >= (it.minLevel or 1) then
                    anyLevelMet = true
                    break
                end
            end

            local firstQuest = g.quests[1].quest
            local pinData = {
                id          = "dj_quest_" .. (firstQuest.id or "q"),
                provider    = "dj_quests",
                mapID       = g.mapID,
                x           = g.x,
                y           = g.y,
                size        = 20,
                icon        = "Interface\\GossipFrame\\AvailableQuestIcon",
                texCoord    = TEX_COORD_01,
                desaturated = not anyLevelMet,
                vertexColor = (not anyLevelMet and COLOR_UNDERLEVEL) or COLOR_WHITE,
                borderColor = COLOR_BLACK,
                count       = (#g.quests > 1 and #g.quests) or nil,
                countColor  = COLOR_GOLD,
                title       = firstQuest.name or "dungeon quest",
                groupData   = g,
                OnEnter     = OnEnterQuestGroup,
                OnClick     = OnClickQuestGroup,
            }
            table_insert(out, pinData)
        end
    end

    if #out == 0 then
        questPinCache[mapID] = false
        return nil
    end
    questPinCache[mapID] = out
    return out
end

-- ─── Provider & Menu Registration ─────────────────────────────────────────────
pins.RegisterProvider("dj_entrances", {
    priority    = 10,
    defaultSize = 22,
    enabled     = function() return GetOption("showEntrancePins") end,
    GetPins     = GetEntrancePins,
})

pins.RegisterProvider("dj_quests", {
    priority    = 15,
    defaultSize = 20,
    enabled     = function() return GetOption("showQuestPins") end,
    GetPins     = GetQuestPins,
})

pins.RegisterTrackingCategory("adventure guide", {
    { text = "dungeon entrances", get = function() return GetOption("showEntrancePins") end, set = function(v) SetOption("showEntrancePins", v) end },
    { text = "dungeon quests", get = function() return GetOption("showQuestPins") end, set = function(v) SetOption("showQuestPins", v) end },
    { text = "filter quests by level", get = function() return GetOption("questPinsRequireLevel") end, set = function(v) SetOption("questPinsRequireLevel", v) end },
    { text = "hide outleveled entrances", get = function() return GetOption("autoHideTrivialPins") end, set = function(v) SetOption("autoHideTrivialPins", v) end },
})

local function InvalidateDJPinCache()
    djPinCacheRev = djPinCacheRev + 1
    wipe(entrancePinCache)
    wipe(questPinCache)
end

function sfui.dungeonjournal.UpdatePins()
    InvalidateDJPinCache()
    pins.RequestRefresh(0)
end
function sfui.dungeonjournal.HighlightEntrancePin(dungeonID)
    if not dungeonID then return end
    pins.HighlightPin("dj_entrance_" .. dungeonID, 0.6, 28)
end

if sfui.events and sfui.events.RegisterMessage then
    sfui.events.RegisterMessage("SFUI_DJ_SETTING_CHANGED", function()
        InvalidateDJPinCache()
        pins.RequestRefresh(0)
    end)
    sfui.events.RegisterMessage("SFUI_QUEST_STATE_UPDATED", function()
        InvalidateDJPinCache()
    end)
end

if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_LEVEL_UP", InvalidateDJPinCache)
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", InvalidateDJPinCache)
end
