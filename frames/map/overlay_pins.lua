local _, _ = ...
sfui = sfui or {}
sfui.map = sfui.map or {}
sfui.map.overlay = sfui.map.overlay or {}

if sfui.isRetail then return end

local overlay            = sfui.map.overlay
local I                  = overlay._internal
local S                  = I.state

local _G                 = _G
local CreateVector2D     = _G.CreateVector2D
local Minimap            = _G.Minimap
local UnitPosition       = _G.UnitPosition
local UnitFactionGroup   = _G.UnitFactionGroup
local GetPlayerFacing    = _G.GetPlayerFacing
local GetUnitSpeed       = _G.GetUnitSpeed
local IsIndoors          = _G.IsIndoors
local IsInInstance       = _G.IsInInstance
local GetInstanceInfo    = _G.GetInstanceInfo
local GetTime            = _G.GetTime
local math_min           = math.min
local ipairs, pairs, next, type, pcall = ipairs, pairs, next, type, pcall

local is_secret          = I.is_secret
local ZOOM_RADII_OUTDOOR = I.ZOOM_RADII_OUTDOOR
local ZOOM_RADII_INDOOR  = I.ZOOM_RADII_INDOOR
local ICON_QUEST_TURNIN  = I.ICON_QUEST_TURNIN
local ICON_OBJECTIVE     = I.ICON_OBJECTIVE
local ICON_BOSS          = I.ICON_BOSS
local get_map_data       = I.get_map_data
local get_rotate_cvar    = I.get_rotate_cvar
local is_dead_or_ghost_now = I.is_dead_or_ghost_now
local directPinCache     = I.directPinCache
local instPinCache       = I.instPinCache
local perfState          = I.perfState
local navTargets         = I.navTargets
local viewCache          = I.viewCache

local function get_player_world_state()
    local bestMapID = _G.C_Map and _G.C_Map.GetBestMapForUnit and _G.C_Map.GetBestMapForUnit("player")
    if is_secret(bestMapID) or type(bestMapID) ~= "number" then
        bestMapID = nil
    end

    local wx, wy, cont
    if UnitPosition then
        local ux, uy, _, ucont = UnitPosition("player")
        if ux ~= nil and uy ~= nil and not is_secret(ux) and not is_secret(uy) and not is_secret(ucont) then
            wx, wy, cont = ux, uy, ucont
        end
    end

    local inInst = sfui.state and sfui.state.Is and sfui.state.Is("inInstance")
    if inInst == nil and IsInInstance then
        local r = IsInInstance()
        inInst = (not is_secret(r)) and (r and true or false) or false
    end

    if not wx or not wy then
        local instID = perfState.cachedInstID
        if inInst and instID == nil and GetInstanceInfo then
            local _, _, _, _, _, _, _, iid = GetInstanceInfo()
            if iid ~= nil and not is_secret(iid) and type(iid) == "number" and iid > 0 then
                instID = iid
                perfState.cachedInstID = iid
            end
        end
        if cont == nil and instID then
            cont = instID
        end

        local data = get_map_data()
        local isUnmappedInst = inInst and (not data or not data.instances or not instID or data.instances[instID] == nil)
        if not isUnmappedInst and bestMapID and _G.C_Map and _G.C_Map.GetPlayerMapPosition and _G.C_Map.GetWorldPosFromMapPos then
            local now = (GetTime and GetTime()) or 0
            local spd = GetUnitSpeed and GetUnitSpeed("player")
            local pollInterval = (spd and not is_secret(spd) and spd == 0) and 0.5 or 0.1
            if perfState.lastFallbackMapID == bestMapID and perfState.lastFallbackPosAt >= 0 and (now - perfState.lastFallbackPosAt) < pollInterval then
                wx, wy, cont = perfState.lastFallbackWX, perfState.lastFallbackWY, perfState.lastFallbackCont
            else
                local pos = _G.C_Map.GetPlayerMapPosition(bestMapID, "player")
                if pos and not is_secret(pos) and pos.GetXY then
                    local c, wpos = _G.C_Map.GetWorldPosFromMapPos(bestMapID, pos)
                    if c ~= nil and wpos ~= nil and not is_secret(c) and not is_secret(wpos) and wpos.GetXY then
                        local pwX, pwY = wpos:GetXY()
                        if pwX ~= nil and pwY ~= nil and not is_secret(pwX) and not is_secret(pwY) then
                            wx, wy, cont = pwX, pwY, c
                        end
                    end
                end
                perfState.lastFallbackPosAt = now
                perfState.lastFallbackMapID = bestMapID
                perfState.lastFallbackWX    = wx
                perfState.lastFallbackWY    = wy
                perfState.lastFallbackCont  = cont
            end
        end
    end

    if cont == nil and GetInstanceInfo then
        local instID = perfState.cachedInstID
        if instID == nil then
            local _, _, _, _, _, _, _, iid = GetInstanceInfo()
            if iid ~= nil and not is_secret(iid) and type(iid) == "number" and iid > 0 then
                instID = iid
                perfState.cachedInstID = iid
            end
        end
        if instID then
            cont = instID
        end
    end

    local viewRadius = _G.C_Minimap and _G.C_Minimap.GetViewRadius and _G.C_Minimap.GetViewRadius()
    if is_secret(viewRadius) or type(viewRadius) ~= "number" or viewRadius <= 0 then
        local z = (Minimap and Minimap.GetZoom and Minimap:GetZoom()) or 0
        if is_secret(z) or type(z) ~= "number" then z = 0 end
        local rawIndoors = IsIndoors and IsIndoors()
        local indoors = (not is_secret(rawIndoors)) and rawIndoors or false
        if inInst then indoors = true end
        viewRadius = (indoors and ZOOM_RADII_INDOOR[z] or ZOOM_RADII_OUTDOOR[z]) or 100
    end

    if perfState.rotateMinimap == nil then
        perfState.rotateMinimap = (get_rotate_cvar() == "1")
    end
    local rotate = perfState.rotateMinimap
    local facing = 0
    if rotate and GetPlayerFacing then
        local f = GetPlayerFacing()
        if f ~= nil and not is_secret(f) and type(f) == "number" then
            facing = f
        end
    end

    return wx, wy, cont, bestMapID, facing, viewRadius, rotate
end

local function refresh_nav_targets()
    if not S.isActive then return end
    local newWP = nil
    local cMap = _G.C_Map
    if cMap and cMap.GetUserWaypoint and cMap.GetWorldPosFromMapPos then
        local hasWP = (cMap.HasUserWaypoint == nil) or cMap.HasUserWaypoint()
        if not is_secret(hasWP) and hasWP then
            local wp = cMap.GetUserWaypoint()
            if wp and not is_secret(wp) and type(wp) == "table" then
                local mapID = wp.uiMapID
                local pos = wp.position
                if not is_secret(mapID) and type(mapID) == "number"
                    and pos and not is_secret(pos) and pos.GetXY then
                    local c, wpos = cMap.GetWorldPosFromMapPos(mapID, pos)
                    if c ~= nil and wpos ~= nil and not is_secret(c) and not is_secret(wpos) and wpos.GetXY then
                        local twx, twy = wpos:GetXY()
                        if twx ~= nil and twy ~= nil and not is_secret(twx) and not is_secret(twy) then
                            newWP = {
                                cont = c,
                                wx = twx,
                                wy = twy,
                                kind = "waypoint",
                                title = "user waypoint",
                                r = 0.35,
                                g = 0.85,
                                b = 1.0,
                            }
                        end
                    end
                end
            end
        end
    end

    local newCorpse = nil
    local cDeath = _G.C_DeathInfo
    if is_dead_or_ghost_now() and cDeath and cDeath.GetCorpseMapPosition
        and cMap and cMap.GetBestMapForUnit and cMap.GetWorldPosFromMapPos then
        local bMap = cMap.GetBestMapForUnit("player")
        if not is_secret(bMap) and type(bMap) == "number" then
            local candidateMaps = { bMap }
            if cMap.GetMapInfo then
                local mInfo = cMap.GetMapInfo(bMap)
                if mInfo and not is_secret(mInfo) and type(mInfo.parentMapID) == "number" and mInfo.parentMapID > 0 then
                    candidateMaps[#candidateMaps + 1] = mInfo.parentMapID
                end
            end
            for _, mid in ipairs(candidateMaps) do
                local cpos = cDeath.GetCorpseMapPosition(mid)
                if cpos and not is_secret(cpos) and cpos.GetXY then
                    local cx, cy = cpos:GetXY()
                    if cx and cy and not is_secret(cx) and not is_secret(cy) and (cx > 0 or cy > 0) then
                        local c, wpos = cMap.GetWorldPosFromMapPos(mid, cpos)
                        if c ~= nil and wpos ~= nil and not is_secret(c) and not is_secret(wpos) and wpos.GetXY then
                            local cwx, cwy = wpos:GetXY()
                            if cwx ~= nil and cwy ~= nil and not is_secret(cwx) and not is_secret(cwy) then
                                newCorpse = {
                                    cont = c,
                                    wx = cwx,
                                    wy = cwy,
                                    kind = "corpse",
                                    title = "corpse",
                                    r = 1.0,
                                    g = 0.32,
                                    b = 0.32,
                                }
                                break
                            end
                        end
                    end
                end
            end
        end
    end

    navTargets.waypoint = newWP
    navTargets.corpse = newCorpse
    navTargets.rev = navTargets.rev + 1
    viewCache.dirty = true
end

-- ── Lean Active-Quest-Only Direct LibQuestieDB Pin Engine ─────────────────────
local function release_pin_cache(cache)
    local rel = sfui.pool and sfui.pool.release_table
    for i = #cache, 1, -1 do
        local rec = cache[i]
        cache[i] = nil
        if rel and type(rec) == "table" then
            rel(rec)
        end
    end
end

local function new_pin_record()
    local acq = sfui.pool and sfui.pool.acquire_table
    return acq and acq() or {}
end

local _emptyQuests = {}
local function get_active_quests_map()
    local qs = sfui.queststate
    return (qs and qs.GetAllActive and qs.GetAllActive()) or _emptyQuests
end

local function get_quest_revision()
    local qs = sfui.queststate
    return (qs and qs.GetRevision and qs.GetRevision()) or 0
end

local QDB_FIELDS = { "name", "objectives", "finishedBy", "triggerEnd" }
local REBUILD_CLUSTER_DIST_SQ = 32 * 32
local REBUILD_MAX_COORDS = 16
local REBUILD_MAX_CLUSTERS = 6
local scratchByType = {
    monster = {},
    object  = {},
    item    = {},
    event   = {},
}

local function compute_quest_mask(qid, isComplete)
    local mask = isComplete and 1 or 0
    local rawObjs = _G.C_QuestLog and _G.C_QuestLog.GetQuestObjectives and _G.C_QuestLog.GetQuestObjectives(qid)
    if type(rawObjs) == "table" and not is_secret(rawObjs) then
        local bitVal = 2
        for i = 1, #rawObjs do
            local o = rawObjs[i]
            if type(o) == "table" and not is_secret(o) then
                local fin = o.finished
                if not is_secret(fin) and fin == true then
                    mask = mask + bitVal
                end
            end
            bitVal = bitVal * 2
        end
    end
    return mask
end

local function has_quest_pin_state_changed(inLog)
    local lastMasks = perfState.lastQuestMasks
    local count = 0
    local changed = false
    for qid, entry in pairs(inLog) do
        count = count + 1
        local mask = compute_quest_mask(qid, entry.isComplete)
        if lastMasks[qid] ~= mask then
            changed = true
            lastMasks[qid] = mask
        end
    end
    if count ~= perfState.lastQuestCount then
        changed = true
        perfState.lastQuestCount = count
        for qid in pairs(lastMasks) do
            if not inLog[qid] then
                lastMasks[qid] = nil
            end
        end
    end
    return changed
end

local function sync_quest_pin_dirty()
    if S.directPinsDirty then return true end
    local inLog = get_active_quests_map()
    if has_quest_pin_state_changed(inLog) then
        S.directPinsDirty = true
        S.hbdFilterDirty = true
        S.lastInstPinCont = nil
        return true
    end
    return false
end

local function project_zone_percent_to_world(uiMapID, xPct, yPct, expectedCont)
    if not (_G.C_Map and _G.C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil, nil end
    local vec = perfState.scratchVec2
    if vec and vec.SetXY then
        vec:SetXY(xPct * 0.01, yPct * 0.01)
    else
        vec = CreateVector2D(xPct * 0.01, yPct * 0.01)
        if vec and vec.SetXY then
            perfState.scratchVec2 = vec
        end
    end
    local c, wpos = _G.C_Map.GetWorldPosFromMapPos(uiMapID, vec)
    if c == nil or not wpos or is_secret(c) or is_secret(wpos) or not wpos.GetXY then return nil, nil end
    if expectedCont ~= nil and c ~= expectedCont then return nil, nil end
    local wx, wy = wpos:GetXY()
    if wx == nil or wy == nil or is_secret(wx) or is_secret(wy) then return nil, nil end
    return wx, wy
end

local function resolve_area_to_uimap(areaId, subToUi)
    local cached = perfState.areaToMapCache[areaId]
    if cached ~= nil then
        return cached or nil
    end
    local m = subToUi and subToUi[areaId]
    if m and m > 0 then
        perfState.areaToMapCache[areaId] = m
        return m
    end
    local loader = _G.QuestieLoader
    if loader and loader._modules and loader._modules["ZoneDB"] and loader.ImportModule then
        local zdb = perfState.zdb
        if perfState.zdbLoader ~= loader then
            local ok, mod = pcall(loader.ImportModule, loader, "ZoneDB")
            zdb = (ok and mod) or false
            perfState.zdb = zdb
            perfState.zdbLoader = loader
        end
        if zdb and zdb.GetUiMapIdByAreaId then
            local zm = zdb:GetUiMapIdByAreaId(areaId)
            if type(zm) == "number" and zm > 0 then
                perfState.areaToMapCache[areaId] = zm
                return zm
            end
        end
    end
    perfState.areaToMapCache[areaId] = false
    return nil
end

local function get_player_faction_code()
    local faction = (sfui.common and sfui.common.get_player_faction and sfui.common.get_player_faction())
        or (UnitFactionGroup and UnitFactionGroup("player"))
    if is_secret(faction) then return "AH" end
    return (faction == "Alliance" and "A") or (faction == "Horde" and "H") or "AH"
end

local function add_clustered_spawns(spawns, icon, title, subtitle, kind, size, clusterBase, activeCont, subToUi)
    if type(spawns) ~= "table" then return end
    for areaId, list in pairs(spawns) do
        local uiMapID = resolve_area_to_uimap(areaId, subToUi)
        if uiMapID and type(list) == "table" then
            local limit = math_min(#list, REBUILD_MAX_COORDS)
            for i = 1, limit do
                local coord = list[i]
                if type(coord) == "table" and coord[1] and coord[2] then
                    local pwx, pwy = project_zone_percent_to_world(uiMapID, coord[1], coord[2], activeCont)
                    if pwx and pwy then
                        local merged = false
                        for j = clusterBase, #directPinCache do
                            local cPin = directPinCache[j]
                            local dx = pwx - cPin.wx
                            local dy = pwy - cPin.wy
                            if (dx * dx + dy * dy) <= REBUILD_CLUSTER_DIST_SQ then
                                local n = cPin._count + 1
                                cPin.wx = cPin.wx + (dx / n)
                                cPin.wy = cPin.wy + (dy / n)
                                cPin._count = n
                                merged = true
                                break
                            end
                        end
                        if (not merged) and ((#directPinCache - clusterBase + 1) < REBUILD_MAX_CLUSTERS) then
                            local rec = new_pin_record()
                            rec.wx = pwx
                            rec.wy = pwy
                            rec.icon = icon
                            rec.title = title
                            rec.subtitle = subtitle
                            rec.kind = kind
                            rec.size = size or 15
                            rec._count = 1
                            directPinCache[#directPinCache + 1] = rec
                        end
                    end
                end
            end
        end
    end
end

local function is_obj_done(byType, kindKey, idx, total)
    if not byType then return false end
    local arr = byType[kindKey]
    if not arr or #arr == 0 then return false end
    if #arr == total then
        return arr[idx] == true
    end
    for k = 1, #arr do
        if not arr[k] then return false end
    end
    return true
end

local function rebuild_direct_pins(activeCont)
    release_pin_cache(directPinCache)
    S.directPinsDirty = false
    S.lastPinCont = activeCont

    local data = get_map_data()
    local QuestDB = _G.QuestDB
    local NpcDB = _G.NpcDB
    local ObjectDB = _G.ObjectDB
    if not (data and QuestDB and NpcDB and ObjectDB and activeCont ~= nil) then return end

    local inLog = get_active_quests_map()
    has_quest_pin_state_changed(inLog)
    if next(inLog) == nil then return end

    local ItemDB = _G.ItemDB
    local subToUi = data.subZoneToUiMapId or {}

    for qid, entry in pairs(inLog) do
        local qRow = QuestDB.GetAll(qid, QDB_FIELDS)
        local qTitle = (qRow and qRow[1]) or entry.title or ("quest #" .. tostring(qid))

        if entry.isComplete then
            local fin = qRow and qRow[3]
            if type(fin) == "table" then
                if type(fin[1]) == "table" then
                    for _, nid in ipairs(fin[1]) do
                        local base = #directPinCache + 1
                        local sp = NpcDB.spawns and NpcDB.spawns(nid)
                        local nm = (NpcDB.name and NpcDB.name(nid)) or "npc"
                        add_clustered_spawns(sp, ICON_QUEST_TURNIN, qTitle, nm .. " (turn-in)", "turnin", 17, base,
                            activeCont, subToUi)
                    end
                end
                if type(fin[2]) == "table" then
                    for _, oid in ipairs(fin[2]) do
                        local base = #directPinCache + 1
                        local sp = ObjectDB.spawns and ObjectDB.spawns(oid)
                        local nm = (ObjectDB.name and ObjectDB.name(oid)) or "object"
                        add_clustered_spawns(sp, ICON_QUEST_TURNIN, qTitle, nm .. " (turn-in)", "turnin", 17, base,
                            activeCont, subToUi)
                    end
                end
            end
        else
            local byType = nil
            local rawObjs = _G.C_QuestLog and _G.C_QuestLog.GetQuestObjectives and _G.C_QuestLog.GetQuestObjectives(qid)
            if type(rawObjs) == "table" and not is_secret(rawObjs) then
                byType = scratchByType
                for i = 1, #byType.monster do byType.monster[i] = nil end
                for i = 1, #byType.object do byType.object[i] = nil end
                for i = 1, #byType.item do byType.item[i] = nil end
                for i = 1, #byType.event do byType.event[i] = nil end
                for _, o in ipairs(rawObjs) do
                    if type(o) == "table" and not is_secret(o) then
                        local ot = o.type
                        local finFlag = o.finished
                        if not is_secret(ot) and byType[ot] then
                            local arr = byType[ot]
                            arr[#arr + 1] = (not is_secret(finFlag)) and (finFlag == true) or false
                        end
                    end
                end
            end

            local objsGrp = qRow and qRow[2]
            if type(objsGrp) == "table" then
                if type(objsGrp[1]) == "table" then
                    local total = #objsGrp[1]
                    for idx, pair in ipairs(objsGrp[1]) do
                        local nid = type(pair) == "table" and pair[1]
                        if nid and not is_obj_done(byType, "monster", idx, total) then
                            local base = #directPinCache + 1
                            local sp = NpcDB.spawns and NpcDB.spawns(nid)
                            local nName = (pair[2] and pair[2] ~= "" and pair[2]) or (NpcDB.name and NpcDB.name(nid)) or
                            qTitle
                            add_clustered_spawns(sp, ICON_OBJECTIVE, qTitle, nName, "objective", 14, base, activeCont,
                                subToUi)
                        end
                    end
                end
                if type(objsGrp[2]) == "table" then
                    local total = #objsGrp[2]
                    for idx, pair in ipairs(objsGrp[2]) do
                        local oid = type(pair) == "table" and pair[1]
                        if oid and not is_obj_done(byType, "object", idx, total) then
                            local base = #directPinCache + 1
                            local sp = ObjectDB.spawns and ObjectDB.spawns(oid)
                            local oName = (pair[2] and pair[2] ~= "" and pair[2]) or
                            (ObjectDB.name and ObjectDB.name(oid)) or qTitle
                            add_clustered_spawns(sp, ICON_OBJECTIVE, qTitle, oName, "objective", 14, base, activeCont,
                                subToUi)
                        end
                    end
                end
                if ItemDB and type(objsGrp[3]) == "table" then
                    local total = #objsGrp[3]
                    for idx, pair in ipairs(objsGrp[3]) do
                        local itemId = type(pair) == "table" and pair[1]
                        if itemId and not is_obj_done(byType, "item", idx, total) then
                            local base = #directPinCache + 1
                            local itemName = (pair[2] and pair[2] ~= "" and pair[2]) or
                            (ItemDB.name and ItemDB.name(itemId)) or qTitle
                            local npcs = ItemDB.npcDrops and ItemDB.npcDrops(itemId)
                            if type(npcs) == "table" then
                                for i = 1, math_min(#npcs, 4) do
                                    local sp = NpcDB.spawns and NpcDB.spawns(npcs[i])
                                    add_clustered_spawns(sp, ICON_OBJECTIVE, qTitle, itemName, "objective", 14, base,
                                        activeCont, subToUi)
                                end
                            end
                            local objs = ItemDB.objectDrops and ItemDB.objectDrops(itemId)
                            if type(objs) == "table" then
                                for i = 1, math_min(#objs, 4) do
                                    local sp = ObjectDB.spawns and ObjectDB.spawns(objs[i])
                                    add_clustered_spawns(sp, ICON_OBJECTIVE, qTitle, itemName, "objective", 14, base,
                                        activeCont, subToUi)
                                end
                            end
                        end
                    end
                end
                if type(objsGrp[5]) == "table" then
                    local total = #objsGrp[5]
                    for idx, tup in ipairs(objsGrp[5]) do
                        if type(tup) == "table" and type(tup[1]) == "table" and not is_obj_done(byType, "monster", idx, total) then
                            local base = #directPinCache + 1
                            local kName = (tup[3] and tup[3] ~= "" and tup[3])
                                or (tup[2] and NpcDB.name and NpcDB.name(tup[2]))
                                or qTitle
                            local ids = tup[1]
                            for i = 1, math_min(#ids, 6) do
                                local sp = NpcDB.spawns and NpcDB.spawns(ids[i])
                                add_clustered_spawns(sp, ICON_OBJECTIVE, qTitle, kName, "objective", 14, base, activeCont,
                                    subToUi)
                            end
                        end
                    end
                end
            end

            local trig = qRow and qRow[4]
            if type(trig) == "table" and type(trig[2]) == "table" and not is_obj_done(byType, "event", 1, 1) then
                local base = #directPinCache + 1
                add_clustered_spawns(trig[2], ICON_OBJECTIVE, qTitle, trig[1] or "explore", "objective", 14, base,
                    activeCont, subToUi)
            end
        end
    end
end

local function rebuild_instance_pins(instData, contID)
    release_pin_cache(instPinCache)
    S.lastInstPinCont = contID
    if not (instData and instData.pins) then return end

    local inLog = get_active_quests_map()
    local factionCode = get_player_faction_code()
    for _, p in ipairs(instData.pins) do
        local show = false
        local icon = ICON_BOSS
        local size = 16
        if p.kind == "boss" then
            show = true
            icon = ICON_BOSS
            size = 16
        elseif not p.faction or factionCode == "AH" or p.faction == factionCode then
            local qid = p.questId
            if qid and inLog[qid] then
                if p.kind == "quest_start" and inLog[qid].isComplete then
                    show = true
                    icon = ICON_QUEST_TURNIN
                    size = 16
                elseif p.kind == "quest_obj" and not inLog[qid].isComplete then
                    show = true
                    icon = ICON_OBJECTIVE
                    size = 14
                end
            end
        end
        if show and p.wx and p.wy then
            local rec = new_pin_record()
            rec.wx = p.wx
            rec.wy = p.wy
            rec.icon = icon
            rec.tc = nil
            rec.title = p.title
            rec.subtitle = p.subtitle
            rec.kind = p.kind
            rec.size = size
            instPinCache[#instPinCache + 1] = rec
        end
    end
end

-- ── Pooled Tile & Pin Renderers ───────────────────────────────────────────────

I.get_player_world_state = get_player_world_state
I.refresh_nav_targets    = refresh_nav_targets
I.release_pin_cache      = release_pin_cache
I.get_quest_revision     = get_quest_revision
I.sync_quest_pin_dirty   = sync_quest_pin_dirty
I.rebuild_direct_pins    = rebuild_direct_pins
I.rebuild_instance_pins  = rebuild_instance_pins
