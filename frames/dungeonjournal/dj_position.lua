local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.dj_position = sfui.dj_position or {}

if sfui.isRetail then return end

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/dungeonjournal/dj_position.lua
--  Live In-Instance Player Position via C_SuperTrack Trilateration
--  Reads cold calibration data from LoadOnDemand `sfui_dungeon_maps`.
--  0% idle CPU when map is hidden or player is outside a calibrated instance.
-- ══════════════════════════════════════════════════════════════════════════════

local _G            = _G
local CreateFrame   = _G.CreateFrame
local GetTime       = _G.GetTime
local IsInInstance  = _G.IsInInstance
local GetInstanceInfo = _G.GetInstanceInfo
local GetSubZoneText = _G.GetSubZoneText
local GetUnitSpeed  = _G.GetUnitSpeed
local GetPlayerFacing = _G.GetPlayerFacing
local UnitClass     = _G.UnitClass
local RAID_CLASS_COLORS = _G.RAID_CLASS_COLORS
local C_SuperTrack  = _G.C_SuperTrack
local C_Navigation  = _G.C_Navigation
local Enum          = _G.Enum

local pairs, ipairs, type = _G.pairs, _G.ipairs, _G.type
local pcall, tonumber, tostring = _G.pcall, _G.tonumber, _G.tostring
local math_abs, math_sqrt = math.abs, math.sqrt
local math_min, math_max = math.min, math.max
local table_remove  = _G.table.remove
local unpack        = _G.unpack or _G.table.unpack

local issecretvalue = (sfui.safety and sfui.safety.issecretvalue)
    or (sfui.common and sfui.common.issecretvalue)
    or _G.issecretvalue
    or function() return false end

local P = sfui.dj_position

local OLD       = 10
local MAX_MISS  = 15
local GLIDE     = 0.12
local SETTLE    = 0.10
local WAIT      = 0.80
local MIN_SHOWN = 6
local STAY      = 4
local CONFIRM   = 3

local running      = false
local initialized  = false
local activeCtrl   = nil
local dotFrame     = nil
local kept         = nil
local keptAlpha    = nil
local shownFor     = nil
local state        = { readings = {}, index = 0 }
local last         = {}
local shownPart    = {}
local nextPart     = {}
local levelNow     = {}
local giveBackLater = false
local detailsHooked = false
local RestoreSuperTrack

local function QuestDetailsOpen()
    local f = _G.QuestMapFrame
    local d = f and f.DetailsFrame
    return d and d.IsShown and d:IsShown() and true or false
end

local function HookQuestDetails()
    if detailsHooked then return end
    local f = _G.QuestMapFrame
    local d = f and f.DetailsFrame
    if not (d and d.HookScript) then return end
    detailsHooked = true
    d:HookScript("OnHide", function()
        local function later()
            if giveBackLater and not running and not QuestDetailsOpen() and RestoreSuperTrack then
                RestoreSuperTrack()
            end
        end
        if _G.C_Timer and _G.C_Timer.After then _G.C_Timer.After(0, later) else later() end
    end)
end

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

local function SafeBool(v)
    if issecretvalue(v) then return nil end
    return v and true or false
end

local function IsEnabled()
    if sfui.dungeonjournal and sfui.dungeonjournal.GetOption then
        return sfui.dungeonjournal.GetOption("djShowLivePos") ~= false
    end
    return true
end

local function GetData()
    return sfui.dungeon_position_data
end

local function Available()
    return type(C_SuperTrack) == "table"
        and type(C_SuperTrack.SetSuperTrackedMapPin) == "function"
        and type(C_Navigation) == "table"
        and type(C_Navigation.GetDistance) == "function"
end

local function PinType()
    return (Enum and Enum.SuperTrackingMapPinType and Enum.SuperTrackingMapPinType.TaxiNode) or 2
end

-- ─── Levenberg-Marquardt 3D Trilateration Solver ──────────────────────────────
local function Solve(points, x, y, z)
    if #points < 4 then return nil end
    local function Miss(px, py, pz)
        local sum = 0
        for _, pt in ipairs(points) do
            local e = math_sqrt((px - pt[1]) ^ 2 + (py - pt[2]) ^ 2 + (pz - pt[3]) ^ 2) - pt[4]
            sum = sum + e * e
        end
        return sum
    end

    local miss = Miss(x, y, z)
    local damp = 0.001
    for _ = 1, 80 do
        local m = { 0, 0, 0, 0, 0, 0, 0, 0, 0 }
        local r = { 0, 0, 0 }
        for _, pt in ipairs(points) do
            local dx, dy, dz = x - pt[1], y - pt[2], z - pt[3]
            local len = math_sqrt(dx * dx + dy * dy + dz * dz)
            if len < 0.001 then len = 0.001 end
            local g = { dx / len, dy / len, dz / len }
            local e = len - pt[4]
            for a = 1, 3 do
                r[a] = r[a] + g[a] * e
                for b = 1, 3 do
                    m[(a - 1) * 3 + b] = m[(a - 1) * 3 + b] + g[a] * g[b]
                end
            end
        end
        m[1] = m[1] * (1 + damp) + 1e-9
        m[5] = m[5] * (1 + damp) + 1e-9
        m[9] = m[9] * (1 + damp) + 1e-6
        local det = m[1] * (m[5] * m[9] - m[6] * m[8])
            - m[2] * (m[4] * m[9] - m[6] * m[7])
            + m[3] * (m[4] * m[8] - m[5] * m[7])
        if math_abs(det) < 1e-18 then return nil end
        local sx = (r[1] * (m[5] * m[9] - m[6] * m[8]) - m[2] * (r[2] * m[9] - m[6] * r[3]) + m[3] * (r[2] * m[8] - m[5] * r[3])) / det
        local sy = (m[1] * (r[2] * m[9] - m[6] * r[3]) - r[1] * (m[4] * m[9] - m[6] * m[7]) + m[3] * (m[4] * r[3] - r[2] * m[7])) / det
        local sz = (m[1] * (m[5] * r[3] - r[2] * m[8]) - m[2] * (m[4] * r[3] - r[2] * m[7]) + r[1] * (m[4] * m[8] - m[5] * m[7])) / det
        local nx, ny, nz = x - sx, y - sy, z - sz
        local nowMiss = Miss(nx, ny, nz)
        if nowMiss < miss then
            x, y, z, miss = nx, ny, nz, nowMiss
            damp = math_max(damp / 3, 1e-7)
            if math_abs(sx) + math_abs(sy) + math_abs(sz) < 0.01 then break end
        else
            damp = damp * 4
            if damp > 1e6 then break end
        end
    end
    return x, y, z, math_sqrt(miss / #points)
end

local function SolveMoving(points, x, y, z, now)
    if #points < 8 then return nil end
    local vx, vy = 0, 0
    for _ = 1, 10 do
        local m, r = {}, { 0, 0, 0, 0, 0 }
        for i = 1, 25 do m[i] = 0 end
        for _, pt in ipairs(points) do
            local dt = pt[5] - now
            local px, py, pz = x + vx * dt, y + vy * dt, z
            local dx, dy, dz = px - pt[1], py - pt[2], pz - pt[3]
            local len = math_sqrt(dx * dx + dy * dy + dz * dz)
            if len < 0.001 then len = 0.001 end
            local gx, gy, gz = dx / len, dy / len, dz / len
            local g = { gx, gy, gz, gx * dt, gy * dt }
            local e = len - pt[4]
            for a = 1, 5 do
                r[a] = r[a] + g[a] * e
                for b = 1, 5 do
                    m[(a - 1) * 5 + b] = m[(a - 1) * 5 + b] + g[a] * g[b]
                end
            end
        end
        for a = 1, 5 do
            m[(a - 1) * 5 + a] = m[(a - 1) * 5 + a] + 1e-3
        end
        -- Gaussian elimination 5x5
        local A = {}
        for a = 1, 5 do
            A[a] = { m[(a-1)*5+1], m[(a-1)*5+2], m[(a-1)*5+3], m[(a-1)*5+4], m[(a-1)*5+5], r[a] }
        end
        for col = 1, 5 do
            local piv = col
            for row = col + 1, 5 do
                if math_abs(A[row][col]) > math_abs(A[piv][col]) then piv = row end
            end
            A[col], A[piv] = A[piv], A[col]
            if math_abs(A[col][col]) < 1e-12 then return nil end
            for row = col + 1, 5 do
                local f = A[row][col] / A[col][col]
                for c = col, 6 do
                    A[row][c] = A[row][c] - f * A[col][c]
                end
            end
        end
        local s = {}
        for a = 5, 1, -1 do
            local sum = A[a][6]
            for c = a + 1, 5 do sum = sum - A[a][c] * s[c] end
            s[a] = sum / A[a][a]
        end
        x, y, z, vx, vy = x - s[1], y - s[2], z - s[3], vx - s[4], vy - s[5]
        if math_abs(s[1]) + math_abs(s[2]) < 0.01 then break end
    end
    return x, y
end

-- ─── Map Projection & Calibration Helpers ─────────────────────────────────────
local cornerCache = {}
local function Corners(uiMapID)
    if type(uiMapID) ~= "number" then return nil end
    local cached = cornerCache[uiMapID]
    if cached ~= nil then return cached or nil end
    if not (_G.C_Map and type(_G.C_Map.GetWorldPosFromMapPos) == "function"
        and type(_G.CreateVector2D) == "function") then
        cornerCache[uiMapID] = false
        return nil
    end
    local function At(u, v)
        local _, pos = _G.C_Map.GetWorldPosFromMapPos(uiMapID, _G.CreateVector2D(u, v))
        if type(pos) ~= "table" then return nil end
        local x, y = pos.x, pos.y
        if (x == nil or y == nil) and pos.GetXY then
            x, y = pos:GetXY()
        end
        return SafeNum(x), SafeNum(y)
    end
    local x0, y0 = At(0, 0)
    local x1, y1 = At(1, 0)
    local x2, y2 = At(0, 1)
    if not (x0 and y0 and x1 and y1 and x2 and y2) then
        cornerCache[uiMapID] = false
        return nil
    end
    local ux, uy = x1 - x0, y1 - y0
    local vx, vy = x2 - x0, y2 - y0
    local det = ux * vy - uy * vx
    if math_abs(det) < 1e-6 then
        cornerCache[uiMapID] = false
        return nil
    end
    local c = { x0, y0, ux, uy, vx, vy, det }
    cornerCache[uiMapID] = c
    return c
end

local function ByHeight(key, list, x, y, z, areas, extra)
    extra = extra or 0
    local function Fits(i, give)
        local a = areas and areas[i]
        local ag = (list[i].areaStay or 0) * ((give > 0 and 1) or (give < 0 and -1) or 0)
        if a and (not x or x < a.x[1] - ag or x > a.x[2] + ag or y < a.y[1] - ag or y > a.y[2] + ag) then return false end
        if a and a.past and (x - a.past[1]) * a.past[3] + (y - a.past[2]) * a.past[4] < -ag then return false end
        if list[i].sub then
            local sz = type(GetSubZoneText) == "function" and SafeStr(GetSubZoneText()) or nil
            if sz ~= list[i].sub then return false end
        end
        local top = list[i].zMax or (list[i - 1] and list[i - 1].zMin)
        local bottom = list[i].zMin or (list[i - 1] and list[i - 1].zMax)
        if (top or bottom) and not z then return false end
        if top and z >= top + give then return false end
        if bottom and z < bottom - give then return false end
        return true
    end

    local now = shownPart[key]
    if now and list[now] and Fits(now, (list[now].stay or STAY) + extra) then
        local over
        for i = 1, now - 1 do
            if Fits(i, -((list[i].stay or STAY) + extra)) then over = i break end
        end
        if not over then
            nextPart[key] = nil
            return list[now]
        end
    end

    local want
    for i = 1, #list do
        if Fits(i, 0) then want = i break end
    end
    want = want or #list
    if now and list[now] and want ~= now then
        local ask = nextPart[key]
        if ask and ask.i == want then ask.n = ask.n + 1 else ask = { i = want, n = 1 } nextPart[key] = ask end
        if ask.n < (list[want].confirm or CONFIRM) then return list[now] end
    end
    nextPart[key] = nil
    shownPart[key] = want
    return list[want]
end

local function Nudge(key, x, y, u, v, z)
    local data = GetData()
    local list = data and data.NEAR and data.NEAR[key]
    if not list or not u then return u, v end
    local su, sv, sw = 0, 0, 0
    for _, n in ipairs(list) do
        local d = math_sqrt((x - n.x) ^ 2 + (y - n.y) ^ 2)
        local full = n.full or 0
        if d < n.r then
            local t = d <= full and 0 or (d - full) / (n.r - full)
            local w = 1 - t * t * (3 - 2 * t)
            if n.z and n.dz then
                local h = z and math_abs(z - n.z) / n.dz or 1
                w = h >= 1 and 0 or w * (1 - h * h * (3 - 2 * h))
            end
            su, sv, sw = su + w * n.du, sv + w * n.dv, sw + w
        end
    end
    if sw > 1 then su, sv = su / sw, sv / sw end
    return u + su, v + sv
end

local function PathSnap(key, x, y, z, u, v)
    local data = GetData()
    local path = data and data.PATHS and data.PATHS[key]
    if not (path and u and z) then return u, v end
    if not path.ws then
        local function Curve(pts, dim)
            local n, q, out = #pts, {}, {}
            q[1] = {}
            for d = 1, dim do q[1][d] = 2 * pts[1][d] - pts[2][d] end
            for i = 1, n do q[i + 1] = pts[i] end
            q[n + 2] = {}
            for d = 1, dim do q[n + 2][d] = 2 * pts[n][d] - pts[n - 1][d] end
            for k = 2, n do
                local p0, p1, p2, p3 = q[k - 1], q[k], q[k + 1], q[k + 2]
                for i = 0, 23 do
                    local t = i / 24
                    local pt = {}
                    for d = 1, dim do
                        pt[d] = 0.5 * (2 * p1[d] + (p2[d] - p0[d]) * t
                            + (2 * p0[d] - 5 * p1[d] + 4 * p2[d] - p3[d]) * t * t
                            + (3 * p1[d] - p0[d] - 3 * p2[d] + p3[d]) * t * t * t)
                    end
                    out[#out + 1] = pt
                end
            end
            out[#out + 1] = { unpack(pts[n]) }
            return out
        end
        path.ws = Curve(path.world, 3)
        path.ms = Curve(path.map, 2)
    end

    local ws, ms = path.ws, path.ms
    local bd, bi, bt
    for i = 1, #ws - 1 do
        local a, b = ws[i], ws[i + 1]
        local ax, ay = b[1] - a[1], b[2] - a[2]
        local len = ax * ax + ay * ay
        local t = len > 0 and math_max(0, math_min(1, ((x - a[1]) * ax + (y - a[2]) * ay) / len)) or 0
        local dx, dy = x - (a[1] + t * ax), y - (a[2] + t * ay)
        local d = math_sqrt(dx * dx + dy * dy)
        if not bd or d < bd then bd, bi, bt = d, i, t end
    end
    if not bi then return u, v end
    local zexp = ws[bi][3] + bt * (ws[bi + 1][3] - ws[bi][3])
    local function Fade(lo, hi, qv)
        if qv <= lo then return 1 end
        if qv >= hi then return 0 end
        local f = (qv - lo) / (hi - lo)
        return 1 - f * f * (3 - 2 * f)
    end
    local w = Fade(path.near, path.far, bd) * Fade(path.zNear, path.zFar, math_abs(z - zexp))
    if w <= 0 then return u, v end
    local pu = ms[bi][1] + bt * (ms[bi + 1][1] - ms[bi][1])
    local pv = ms[bi][2] + bt * (ms[bi + 1][2] - ms[bi][2])
    return u + (pu - u) * w, v + (pv - v) * w
end

local function OnMap(key, x, y, z)
    local data = GetData()
    if not data then return nil end
    local m = data.MEASURED and data.MEASURED[key]
    if m and m.parts then
        local part = ByHeight(key, m.parts, x, y, z, data.PART_AREA and data.PART_AREA[key])
        m = part and part.m
    end
    if m then
        local u, v = Nudge(key, x, y, m[1] + m[2] * y + (m[5] or 0) * x, m[3] + m[4] * x + (m[6] or 0) * y, z)
        return PathSnap(key, x, y, z, u, v)
    end
    if type(key) ~= "number" then return nil end
    local c = Corners(key)
    if not c then return nil end
    local px, py = x - c[1], y - c[2]
    return Nudge(key, x, y, (px * c[6] - py * c[5]) / c[7], (c[3] * py - c[4] * px) / c[7], z)
end

local function Calibrated(did)
    local data = GetData()
    if not (did and data) then return false end
    if data.BY_HEIGHT and data.BY_HEIGHT[did] then return true end
    local m = sfui.dj_camelot and sfui.dj_camelot.maps and sfui.dj_camelot.maps[did]
    for i, fl in ipairs((m and m.floors) or {}) do
        if (data.MEASURED and data.MEASURED[did .. "|" .. i])
            or (tonumber(fl.uiMapID) and data.MEASURED and data.MEASURED[tonumber(fl.uiMapID)]) then
            return true
        end
    end
    return false
end

-- ─── C_SuperTrack Save / Restore ──────────────────────────────────────────────
local function KeepSuperTrack()
    if kept then return end
    kept = {}
    local ST = C_SuperTrack
    if ST.GetSuperTrackedMapPin then
        local ok, kind, id = pcall(ST.GetSuperTrackedMapPin)
        if ok then
            kept.kind = SafeNum(kind) or (not issecretvalue(kind) and kind or nil)
            kept.id = SafeNum(id)
        end
    end
    if ST.GetSuperTrackedQuestID then
        local ok, qid = pcall(ST.GetSuperTrackedQuestID)
        if ok then kept.quest = SafeNum(qid) end
    end
    if ST.IsSuperTrackingUserWaypoint then
        local ok, on = pcall(ST.IsSuperTrackingUserWaypoint)
        if ok then kept.waypoint = SafeBool(on) end
    end
    local marker = _G.SuperTrackedFrame
    if marker and marker.GetAlpha and marker.SetAlpha then
        local a = SafeNum(marker:GetAlpha())
        keptAlpha = a or 1
        marker:SetAlpha(0)
    end
end

RestoreSuperTrack = function()
    if QuestDetailsOpen() then
        giveBackLater = true
        HookQuestDetails()
        return
    end
    giveBackLater = false
    local ST = C_SuperTrack
    if kept and ST then
        if ST.ClearSuperTrackedMapPin then pcall(ST.ClearSuperTrackedMapPin) end
        if kept.kind and kept.id then pcall(ST.SetSuperTrackedMapPin, kept.kind, kept.id) end
        if kept.quest and kept.quest ~= 0 and ST.SetSuperTrackedQuestID then
            pcall(ST.SetSuperTrackedQuestID, kept.quest)
        end
        if kept.waypoint and ST.SetSuperTrackedUserWaypoint then
            pcall(ST.SetSuperTrackedUserWaypoint, true)
        end
    end
    kept = nil
    local marker = _G.SuperTrackedFrame
    if keptAlpha ~= nil and marker and marker.SetAlpha then
        marker:SetAlpha(keptAlpha)
    end
    keptAlpha = nil
end

-- ─── Player Dot Frame ─────────────────────────────────────────────────────────
local function EnsureDot(holder)
    if not dotFrame then
        dotFrame = CreateFrame("Frame", nil, holder)
        dotFrame:SetSize(16, 16)
        dotFrame:EnableMouse(false)

        dotFrame.edge = dotFrame:CreateTexture(nil, "OVERLAY", nil, 1)
        dotFrame.edge:SetAllPoints()
        dotFrame.edge:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        dotFrame.edge:SetVertexColor(0, 0, 0, 1)

        dotFrame.fill = dotFrame:CreateTexture(nil, "OVERLAY", nil, 2)
        dotFrame.fill:SetPoint("TOPLEFT", 2, -2)
        dotFrame.fill:SetPoint("BOTTOMRIGHT", -2, 2)
        dotFrame.fill:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")

        local r, g, b = 1, 1, 1
        if type(UnitClass) == "function" and RAID_CLASS_COLORS then
            local ok, _, token = pcall(UnitClass, "player")
            token = ok and SafeStr(token) or nil
            local color = token and RAID_CLASS_COLORS[token]
            if color then r, g, b = color.r, color.g, color.b end
        end
        dotFrame.fill:SetVertexColor(r, g, b, 1)
    end
    if dotFrame:GetParent() ~= holder then
        dotFrame:SetParent(holder)
    end
    dotFrame:SetFrameLevel(holder:GetFrameLevel() + 40)
    return dotFrame
end

local function LevelHeight(now, z, miss, full)
    local h = state.zHist or {}
    state.zHist = h
    if full then h[#h + 1] = { at = now, z = z } end
    while h[1] and now - h[1].at > 4 do table_remove(h, 1) end
    local moving = miss > 0.6
    if not moving and type(GetUnitSpeed) == "function" then
        local ok, speed = pcall(GetUnitSpeed, "player")
        local sp = ok and SafeNum(speed) or 0
        moving = (sp or 0) > 0
    end
    if not moving then return z, 0 end
    if not h[1] or now - h[1].at < 2 then return nil end
    local sum = 0
    for _, e in ipairs(h) do sum = sum + e.z end
    return sum / #h, 2
end

local function ResolveActiveKey()
    if not activeCtrl or not activeCtrl.holder or not activeCtrl.holder.IsVisible or not activeCtrl.holder:IsVisible() then
        return nil
    end
    if not IsEnabled() then return nil end
    if type(IsInInstance) ~= "function" then return nil end
    local inside = SafeBool(IsInInstance())
    if not inside then return nil end
    local did = activeCtrl.dungeon and activeCtrl.dungeon.id
    if not did then return nil end

    -- Confirm player is actually inside this dungeon (or a wing of Scarlet Monastery / Dire Maul / BRS)
    if sfui.dj_camelot and sfui.dj_camelot.GetCurrentInstanceDungeon then
        local hereID = sfui.dj_camelot.GetCurrentInstanceDungeon()
        local _, _, _, _, _, _, _, instID = GetInstanceInfo()
        local numInst = SafeNum(instID)
        local smMatch = (numInst == 189 and did:find("^scarlet_monastery_"))
        local dmMatch = (numInst == 429 and did:find("^dire_maul_"))
        local brsMatch = (numInst == 229 and (did == "lower_blackrock_spire" or did == "upper_blackrock_spire"))
        if hereID ~= did and not smMatch and not dmMatch and not brsMatch then
            return nil
        end
    end

    if not Calibrated(did) then return nil end
    local data = GetData()
    local fIdx = activeCtrl.floorIndex or 1
    local key = did .. "|" .. tostring(fIdx)
    if data and data.MEASURED and data.MEASURED[key] then
        return key
    end
    local m = sfui.dj_camelot and sfui.dj_camelot.maps and sfui.dj_camelot.maps[did]
    local fl = m and m.floors and m.floors[fIdx]
    return fl and tonumber(fl.uiMapID) or nil
end

local function Stop()
    if not running then return end
    running = false
    RestoreSuperTrack()
    if dotFrame then dotFrame:Hide() end
    state = { readings = {}, index = 0 }
    shownPart, nextPart = {}, {}
    levelNow = {}
end

local function OnTick(elapsed)
    if not running then return end
    local uiMapKey = ResolveActiveKey()
    if not uiMapKey then
        Stop()
        return
    end
    local data = GetData()
    local anchors = data and data.ANCHORS
    if not anchors or #anchors == 0 then
        Stop()
        return
    end

    local now = (GetTime and GetTime()) or 0
    local artW = (activeCtrl.baseW or 600) * (activeCtrl.zoom or 1)
    local artH = (activeCtrl.baseH or 400) * (activeCtrl.zoom or 1)

    if dotFrame and state.gu and state.du and activeCtrl and activeCtrl.holder
        and dotFrame:IsShown() and dotFrame:GetParent() == activeCtrl.holder then
        local k = math_min(1, (tonumber(elapsed) or 0) / GLIDE)
        state.du = state.du + (state.gu - state.du) * k
        state.dv = state.dv + (state.gv - state.dv) * k
        dotFrame.normX, dotFrame.normY = state.du, state.dv
        dotFrame:ClearAllPoints()
        dotFrame:SetPoint("CENTER", activeCtrl.holder, "TOPLEFT", state.du * artW, -state.dv * artH)
    end

    if QuestDetailsOpen() then return end

    local anchor = anchors[state.index]
    local nextOne = (anchor == nil)
    if anchor then
        local waited = now - (state.switched or now)
        local ok, d = pcall(C_Navigation.GetDistance)
        d = ok and SafeNum(d) or nil
        if waited >= SETTLE and d and d > 0 and d ~= state.lastValue then
            state.readings[state.index] = { d = d, at = now }
            nextOne = true
        elseif waited > WAIT then
            state.readings[state.index] = nil
            nextOne = true
        end
    end
    if not nextOne then return end

    do
        local okB, before = pcall(C_Navigation.GetDistance)
        state.lastValue = okB and SafeNum(before) or nil
    end
    state.index = (state.index % #anchors) + 1
    state.switched = now
    pcall(C_SuperTrack.SetSuperTrackedMapPin, PinType(), anchors[state.index][1])

    local points = {}
    for i, reading in pairs(state.readings) do
        if now - reading.at <= OLD then
            local a = anchors[i]
            points[#points + 1] = { a[2], a[3], a[4], reading.d, reading.at }
        end
    end

    local x, y, z, miss
    if #points >= 4 then
        x, y, z, miss = Solve(points, state.x or 0, state.y or 0, state.z or 0)
    end
    if not x or not miss or miss > MAX_MISS or #points < MIN_SHOWN then
        if dotFrame and dotFrame:IsShown() then dotFrame:SetAlpha(0.45) end
        return
    end

    state.x, state.y, state.z = x, y, z
    local lz, extra = LevelHeight(now, z, miss, #points >= #anchors)
    local px, py = x, y
    if miss > 0.6 then
        local mx, my = SolveMoving(points, x, y, z, now)
        if mx then px, py = mx, my end
    end

    local did = activeCtrl.dungeon and activeCtrl.dungeon.id
    local lv = did and data.LEVEL_BY_PLACE and data.LEVEL_BY_PLACE[did]
    if lv then
        local lkey = did .. "|level"
        local lx, ly = lv.current and px or x, lv.current and py or y
        local at = lz and ByHeight(lkey, lv.list, lx, ly, lz, lv.areas, extra)
            or (shownPart[lkey] and lv.list[shownPart[lkey]])
            or ByHeight(lkey, lv.list, lx, ly, z, lv.areas)
        local level = at and at.floor
        if not level then levelNow[did] = nil end
        if level and level ~= levelNow[did] then
            levelNow[did] = level
            if level ~= (activeCtrl.floorIndex or 1) and activeCtrl.SetFloor then
                if dotFrame then dotFrame:Hide() end
                activeCtrl:SetFloor(level)
                return
            end
        end
        if level and level ~= (activeCtrl.floorIndex or 1) then
            if dotFrame then dotFrame:Hide() end
            return
        end
    end

    local u, v = OnMap(uiMapKey, px, py, z)
    last.u, last.v = u, v
    if not u or u < 0 or u > 1 or v < 0 or v > 1 then
        if dotFrame then dotFrame:Hide() end
        return
    end

    local d = EnsureDot(activeCtrl.holder)
    if not d:IsShown() or (d:GetAlpha() or 1) < 1 or shownFor ~= uiMapKey or not state.du
        or math_abs(u - state.du) > 0.1 or math_abs(v - state.dv) > 0.1 then
        state.du, state.dv = u, v
    end
    state.gu, state.gv = u, v
    d.normX, d.normY = state.du, state.dv
    d:ClearAllPoints()
    d:SetPoint("CENTER", activeCtrl.holder, "TOPLEFT", state.du * artW, -state.dv * artH)
    d:SetAlpha(1)
    d:Show()
    shownFor = uiMapKey
end

local function EnsureInitialized()
    if initialized then return end
    initialized = true
    if sfui.events then
        sfui.events.RegisterUpdate("dj_position", 0.05, OnTick)
        sfui.events.RegisterEvent("PLAYER_LOGOUT", Stop)
        sfui.events.RegisterEvent("ZONE_CHANGED_NEW_AREA", function()
            if running and not ResolveActiveKey() then Stop() end
        end)
        sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", function()
            if running and not ResolveActiveKey() then Stop() end
        end)
    end
end

local function Start()
    EnsureInitialized()
    if running or not Available() or not ResolveActiveKey() then return end
    running = true
    KeepSuperTrack()
    state = { readings = {}, index = 0 }
end

function P.Attach(ctrl)
    if not ctrl then return end
    activeCtrl = ctrl
    EnsureInitialized()
    local key = ResolveActiveKey()
    if not key then
        Stop()
        return
    end
    if not running then
        Start()
        local artW = (ctrl.baseW or 600) * (ctrl.zoom or 1)
        local artH = (ctrl.baseH or 400) * (ctrl.zoom or 1)
        if running and shownFor == key and last.u and last.v and last.u >= 0 and last.u <= 1 and last.v >= 0 and last.v <= 1 then
            local d = EnsureDot(ctrl.holder)
            d.normX, d.normY = last.u, last.v
            d:ClearAllPoints()
            d:SetPoint("CENTER", ctrl.holder, "TOPLEFT", last.u * artW, -last.v * artH)
            d:SetAlpha(0.45)
            d:Show()
        end
    elseif dotFrame and dotFrame:IsShown() and last.u then
        if key ~= shownFor then
            dotFrame:Hide()
        else
            local artW = (ctrl.baseW or 600) * (ctrl.zoom or 1)
            local artH = (ctrl.baseH or 400) * (ctrl.zoom or 1)
            dotFrame:SetParent(ctrl.holder)
            dotFrame.normX, dotFrame.normY = last.u, last.v
            dotFrame:ClearAllPoints()
            dotFrame:SetPoint("CENTER", ctrl.holder, "TOPLEFT", last.u * artW, -last.v * artH)
        end
    end
end

function P.Detach(ctrl)
    if ctrl and activeCtrl ~= ctrl then return end
    Stop()
    if activeCtrl == ctrl then
        activeCtrl = nil
    end
end

function P.UpdateDotLayout(ctrl)
    if not dotFrame or not dotFrame:IsShown() or not ctrl or dotFrame:GetParent() ~= ctrl.holder then return end
    if dotFrame.normX and dotFrame.normY then
        local artW = (ctrl.baseW or 600) * (ctrl.zoom or 1)
        local artH = (ctrl.baseH or 400) * (ctrl.zoom or 1)
        dotFrame:ClearAllPoints()
        dotFrame:SetPoint("CENTER", ctrl.holder, "TOPLEFT", dotFrame.normX * artW, -dotFrame.normY * artH)
    end
end

function P.IsRunning()
    return running
end
