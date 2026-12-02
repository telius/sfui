local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.dj_travel = sfui.dj_travel or {}

if sfui.isRetail then return end

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/dungeonjournal/dj_travel.lua
--  On-Demand WalkNet World Travel Pathing, Auto-Clearing Waypoints,
--  and Combat-Safe NPC Target & Raid-Mark Secure Button.
-- ══════════════════════════════════════════════════════════════════════════════

local _G               = _G
local CreateFrame      = _G.CreateFrame
local InCombatLockdown = _G.InCombatLockdown
local UnitPosition     = _G.UnitPosition
local C_Map            = _G.C_Map
local C_SuperTrack     = _G.C_SuperTrack
local C_AddOns         = _G.C_AddOns
local UiMapPoint       = _G.UiMapPoint

local ipairs, pairs, type = _G.ipairs, _G.pairs, _G.type
local pcall, tonumber, tostring = _G.pcall, _G.tonumber, _G.tostring
local math_sqrt        = math.sqrt
local string_format    = _G.string.format
local setmetatable     = _G.setmetatable

local common = sfui.common
local theme  = sfui.theme

local issecretvalue = (sfui.safety and sfui.safety.issecretvalue)
    or (common and common.issecretvalue)
    or _G.issecretvalue
    or function() return false end

local T = sfui.dj_travel

local CONTINENT_BY_MAP = {}
local CONTINENT_UI_MAP = { [0] = 1415, [1] = 1414 }
local ARRIVE_YARDS     = 25
local activeRoute      = nil
local tickRegistered   = false
local regenWired       = false
local pendingMarkBtns  = setmetatable({}, { __mode = "k" })
local nextMarkIdx      = 1

local function SafeNum(v)
    if issecretvalue(v) then return nil end
    if type(v) == "number" then return v end
    return tonumber(v)
end

local function SafeStr(v)
    if issecretvalue(v) then return nil end
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

local function EnsureWalkNetLoaded()
    if sfui.walknet and sfui.walknet.Aim then return true end
    if C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, "sfui_dungeon_maps")
    elseif _G.LoadAddOn then
        pcall(_G.LoadAddOn, "sfui_dungeon_maps")
    end
    return sfui.walknet and sfui.walknet.Aim ~= nil
end

local function GetContinentForMap(mapID)
    if not mapID then return nil end
    if CONTINENT_BY_MAP[mapID] ~= nil then
        return CONTINENT_BY_MAP[mapID] or nil
    end
    if C_Map and C_Map.GetMapInfo then
        local cur = mapID
        for _ = 1, 8 do
            local ok, info = pcall(C_Map.GetMapInfo, cur)
            if not ok or type(info) ~= "table" then break end
            if info.mapID == 1415 then CONTINENT_BY_MAP[mapID] = 0; return 0 end
            if info.mapID == 1414 then CONTINENT_BY_MAP[mapID] = 1; return 1 end
            local p = SafeNum(info.parentMapID)
            if not p or p == 0 or p == cur then break end
            cur = p
        end
    end
    CONTINENT_BY_MAP[mapID] = false
    return nil
end

local function MapToWorld(mapID, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and mapID and x and y) then return nil end
    local ok, instanceID, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, { x = x, y = y })
    if not ok or not pos or not pos.GetXY then return nil end
    local wx, wy = pos:GetXY()
    wx, wy = SafeNum(wx), SafeNum(wy)
    instanceID = SafeNum(instanceID)
    if not (instanceID and wx and wy) then return nil end
    return instanceID, wx, wy
end

local function WorldToMap(instanceID, wx, wy, targetMapID)
    if not (C_Map and C_Map.GetMapPosFromWorldPos and instanceID and wx and wy and targetMapID) then return nil end
    local ok, outMapID, pos = pcall(C_Map.GetMapPosFromWorldPos, instanceID, { x = wx, y = wy }, targetMapID)
    if not ok or not pos or not pos.GetXY then return nil end
    local mx, my = pos:GetXY()
    mx, my = SafeNum(mx), SafeNum(my)
    outMapID = SafeNum(outMapID) or targetMapID
    if not (mx and my) then return nil end
    return outMapID, mx, my
end

local function GetPlayerWorld()
    if type(UnitPosition) == "function" then
        local ok, y, x, _, instanceID = pcall(UnitPosition, "player")
        if ok then
            local px, py, pid = SafeNum(y), SafeNum(x), SafeNum(instanceID)
            if px and py and pid then
                return pid, px, py
            end
        end
    end
    if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
        local okM, mapID = pcall(C_Map.GetBestMapForUnit, "player")
        mapID = okM and SafeNum(mapID) or nil
        if mapID then
            local okP, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
            if okP and pos and pos.GetXY then
                local ux, uy = pos:GetXY()
                ux, uy = SafeNum(ux), SafeNum(uy)
                if ux and uy then
                    return MapToWorld(mapID, ux, uy)
                end
            end
        end
    end
    return nil
end

local function ClearActiveRoute()
    if not activeRoute then return end
    activeRoute = nil
    if C_Map and C_Map.ClearUserWaypoint then
        pcall(C_Map.ClearUserWaypoint)
    end
    if sfui.dj_map and sfui.dj_map.ClearRouteOnWorldMap then
        sfui.dj_map.ClearRouteOnWorldMap()
    end
end

local function OnTravelTick()
    if not activeRoute then return end
    local pid, px, py = GetPlayerWorld()
    if not (pid and px and py and activeRoute.continent == pid and activeRoute.tx and activeRoute.ty) then
        return
    end
    local dx = px - activeRoute.tx
    local dy = py - activeRoute.ty
    local dist = math_sqrt(dx * dx + dy * dy)
    if dist <= ARRIVE_YARDS then
        local lbl = activeRoute.label or "destination"
        ClearActiveRoute()
        if sfui.print then
            sfui.print("arrived at " .. tostring(lbl):lower() .. " (waypoint cleared).")
        end
    end
end

local function EnsureTravelTick()
    if tickRegistered then return end
    tickRegistered = true
    if sfui.events and sfui.events.RegisterUpdate then
        sfui.events.RegisterUpdate("dj_travel", 0.5, OnTravelTick)
    end
end

function T.RouteTo(destMapID, destX, destY, label, npcName)
    destMapID = SafeNum(destMapID)
    destX = SafeNum(destX)
    destY = SafeNum(destY)
    if not (destMapID and destX and destY) then return false end
    if destX > 1 then destX = destX / 100 end
    if destY > 1 then destY = destY / 100 end

    EnsureTravelTick()
    EnsureWalkNetLoaded()

    -- Set user waypoint
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local canSet = true
        if C_Map.CanSetUserWaypointOnMap then
            local okCan, res = pcall(C_Map.CanSetUserWaypointOnMap, destMapID)
            canSet = (not okCan) or (res ~= false)
        end
        if canSet then
            pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(destMapID, destX, destY))
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
                pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
            end
        end
    end

    local destCont, tx, ty = MapToWorld(destMapID, destX, destY)
    if destCont == nil then destCont = GetContinentForMap(destMapID) end

    activeRoute = {
        mapID = destMapID,
        x = destX,
        y = destY,
        tx = tx,
        ty = ty,
        continent = destCont,
        label = label and tostring(label):lower() or "destination",
        npcName = SafeStr(npcName),
    }

    local pid, px, py = GetPlayerWorld()
    local drawn = false
    if pid and px and py and destCont and tx and ty and pid == destCont and sfui.walknet and sfui.walknet.Aim then
        local pts = sfui.walknet.Aim(nil, tx, ty, px, py, destCont)
        local contMapID = CONTINENT_UI_MAP[destCont] or destMapID
        if type(pts) == "table" and #pts >= 2 and sfui.dj_map and sfui.dj_map.ShowRouteOnWorldMap then
            local mapPts = {}
            for _, pt in ipairs(pts) do
                local wx, wy = pt[1] or pt.x, pt[2] or pt.y
                local mid, mx, my = WorldToMap(destCont, wx, wy, contMapID)
                if mid and mx and my then
                    mapPts[#mapPts + 1] = { mapID = mid, x = mx, y = my, corner = pt.corner }
                end
            end
            if #mapPts >= 2 then
                sfui.dj_map.ShowRouteOnWorldMap({
                    mapID = contMapID,
                    points = mapPts,
                })
                drawn = true
            end
        end
    end

    if not drawn and sfui.map and sfui.map.OpenWorldMap then
        sfui.map.OpenWorldMap(destMapID, true)
    elseif not drawn and _G.OpenWorldMap then
        _G.OpenWorldMap(destMapID)
    end

    if sfui.print then
        local dMsg = "waypoint set for " .. (activeRoute.label or "destination")
        if pid and px and py and destCont == pid and tx and ty then
            local yards = math_sqrt((tx - px) ^ 2 + (ty - py) ^ 2)
            dMsg = dMsg .. string_format(" (~%.0f yds)", yards)
        elseif destCont ~= nil and pid ~= nil and destCont ~= pid then
            dMsg = dMsg .. " (other continent)"
        end
        sfui.print(dMsg .. ".")
    end
    return true
end

function T.ClearRoute()
    ClearActiveRoute()
end

-- ─── Combat-Safe Secure NPC Target & Raid-Mark Button ─────────────────────────
local function ApplyMarkAttributes(btn)
    if not btn then return end
    if InCombatLockdown and InCombatLockdown() then
        pendingMarkBtns[btn] = true
        return
    end
    pendingMarkBtns[btn] = nil
    local npc = btn._targetNpcName
    if not npc or npc == "" then
        btn:SetAttribute("type1", nil)
        btn:SetAttribute("macrotext1", nil)
        return
    end
    local markIdx = btn._raidMarkIndex or 1
    local macroText = "/targetexact " .. npc .. "\n/tm ~" .. tostring(markIdx)
    btn:SetAttribute("type1", "macro")
    btn:SetAttribute("macrotext1", macroText)
    btn:SetAttribute("useOnKeyDown", false)
end

local function EnsureRegenFlush()
    if regenWired then return end
    regenWired = true
    if sfui.events and sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED", function()
            for btn in pairs(pendingMarkBtns) do
                ApplyMarkAttributes(btn)
            end
        end)
    end
end

function T.ConfigureMarkButton(btn, npcName)
    if not btn then return end
    EnsureRegenFlush()
    local clean = SafeStr(npcName)
    btn._targetNpcName = clean
    if clean and not btn._raidMarkIndex then
        btn._raidMarkIndex = nextMarkIdx
        nextMarkIdx = (nextMarkIdx % 6) + 1
    end
    ApplyMarkAttributes(btn)
end

function T.CreateMarkButton(parent, width, height)
    EnsureRegenFlush()
    local btn = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate, BackdropTemplate")
    btn:SetSize(width or 104, height or 22)
    btn:RegisterForClicks("AnyUp")
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btn.fs = fs
    fs:SetPoint("CENTER")
    fs:SetText("target & mark")
    if theme and theme.ApplyButtonStyle then
        theme.ApplyButtonStyle(btn, false)
        theme.RegisterButton(btn, false)
    elseif common and common.apply_flat_backdrop then
        common.apply_flat_backdrop(btn, { 0.10, 0.10, 0.14, 0.9 }, { 0.24, 0.24, 0.28, 1 })
    end
    btn:SetScript("OnEnter", function(self)
        if _G.GameTooltip and self._targetNpcName then
            _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            _G.GameTooltip:SetText("target & mark npc", 1, 0.82, 0.25)
            _G.GameTooltip:AddLine("targets " .. self._targetNpcName:lower() .. " and toggles raid mark.", 0.85, 0.85, 0.90, true)
            _G.GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)
    btn:Hide()
    return btn
end
