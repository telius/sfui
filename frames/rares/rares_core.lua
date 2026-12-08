local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.rares = sfui.rares or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/rares/rares_core.lua
--  Rares, Treasures & Secrets Core Registry, Lazy Decoder & Lifecycle
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local R = sfui.rares
local _G = _G
local pairs, ipairs, next = _G.pairs, _G.ipairs, _G.next
local tonumber, tostring, type = _G.tonumber, _G.tostring, _G.type
local math_floor, math_max, math_min = math.floor, math.max, math.min
local string_sub = string.sub
local table_insert, table_sort = table.insert, table.sort
local setmetatable = setmetatable

local issecretvalue = (sfui.safety and sfui.safety.issecretvalue) or _G.issecretvalue or function() return false end

-- ─── Defaults & DB Helpers ───────────────────────────────────────────────────
if sfui.db and sfui.db.RegisterDefaults then
    sfui.db.RegisterDefaults("rares", {
        -- Map pins
        showRares            = true,
        showTreasures        = false,
        showSecrets          = true,
        notableOnly          = false,
        showAllSpawns        = false,
        hideTrivialTreasures = true,
        hideCompletedSteps   = true,
        hideKilledRares      = true,
        pinStyle             = "plate",
        spawnAreas           = "always",
        -- Radar
        alertMode            = "all",
        alertSound           = true,
        alertChat            = true,
        alertToast           = true,
        alertPos             = false,
        -- Recorder
        recordSightings      = true,
        announceSightings    = true,
        -- Browser
        lastSubTab           = "rares",
        lastZone             = false,
        filterNotable        = false,
        filterNew            = false,
        filterLoot           = false,
        filterTrivial        = false,
        -- Storage
        sightings            = {},
        loot                 = {},
        seen                 = {},
        killed               = {},
        chars                = {},
        hidden               = {},
    }, 6, function(cur, oldVer)
        if type(cur) == "table" then
            if (oldVer or 0) < 2 then
                cur.filterTrivial = false
            end
            if (oldVer or 0) < 4 then
                cur.showAllSpawns = false
                cur.showTreasures = false
                cur.notableOnly = false
                cur.pinStyle = "plate"
                cur.alertMode = "all"
            end
            if (oldVer or 0) < 5 or cur.spawnAreas == nil then
                cur.spawnAreas = "always"
            end
            if (oldVer or 0) < 6 or cur.hideKilledRares == nil then
                cur.hideKilledRares = true
            end
        end
    end)
end

function R.Get(key)
    if sfui.db and sfui.db.Get then
        return sfui.db.Get("rares", key)
    end
    return SfuiDB and SfuiDB.rares and SfuiDB.rares[key]
end

function R.Set(key, val)
    if sfui.db and sfui.db.Set then
        sfui.db.Set("rares", key, val)
        return
    end
    _G.SfuiDB = _G.SfuiDB or {}
    _G.SfuiDB.rares = _G.SfuiDB.rares or {}
    _G.SfuiDB.rares[key] = val
end

function R.GetStore(subKey)
    _G.SfuiDB = _G.SfuiDB or {}
    _G.SfuiDB.rares = _G.SfuiDB.rares or {}
    local store = _G.SfuiDB.rares[subKey]
    if type(store) ~= "table" then
        store = {}
        _G.SfuiDB.rares[subKey] = store
    end
    return store
end

-- ─── Bit Flag Helper (Lua 5.1 safe) ──────────────────────────────────────────
local function has_flag(flags, bitVal)
    return math_floor((tonumber(flags) or 0) / bitVal) % 2 == 1
end

-- ─── Coordinate Codec & Lazy Decoders ────────────────────────────────────────
local function decode_coord_pair(code)
    if not code or #code ~= 8 then return nil, nil end
    local ix = tonumber(string_sub(code, 1, 4))
    local iy = tonumber(string_sub(code, 5, 8))
    if not ix or not iy then return nil, nil end
    return ix / 10000, iy / 10000
end

local function decode_rare_spawns(coordsStr)
    local spawns = {}
    if not coordsStr or coordsStr == "" then return spawns end
    for block in coordsStr:gmatch("([^;]+)") do
        local mStr, listStr = block:match("^(%d+):(.+)$")
        local mid = tonumber(mStr)
        if mid and listStr then
            local pts = {}
            for code in listStr:gmatch("([^,]+)") do
                local x, y = decode_coord_pair(code)
                if x and y then
                    pts[#pts + 1] = { x = x, y = y }
                end
            end
            if #pts > 0 then
                spawns[mid] = pts
            end
        end
    end
    return spawns
end

local rareDecoded = {}
local rareCache = setmetatable(rareDecoded, {
    __index = function(t, npcID)
        local data = sfui.rares_data
        local raw = data and data.RARES and data.RARES[npcID]
        if not raw then return nil end
        local flags = raw[4] or 0
        local entry = {
            kind       = "rare",
            id         = npcID,
            name       = raw[1] or ("rare " .. tostring(npcID)),
            minLevel   = raw[2] or 1,
            maxLevel   = raw[3] or raw[2] or 1,
            flags      = flags,
            isNew      = has_flag(flags, 1),
            isElite    = has_flag(flags, 2),
            isNotable  = has_flag(flags, 4),
            isUnmapped = has_flag(flags, 8),
            spawns     = decode_rare_spawns(raw[5]),
            dropsRaw   = raw[6] or "",
        }
        t[npcID] = entry
        return entry
    end,
})

local treasureDecoded = {}
local treasureCache = setmetatable(treasureDecoded, {
    __index = function(t, objID)
        local data = sfui.rares_data
        local raw = data and data.TREASURES and data.TREASURES[objID]
        if not raw then return nil end
        local flags = raw[2] or 0
        local entry = {
            kind      = "treasure",
            id        = objID,
            name      = raw[1] or ("treasure " .. tostring(objID)),
            flags     = flags,
            isNew     = has_flag(flags, 1),
            isNotable = has_flag(flags, 4),
            dropsRaw  = raw[3] or "",
        }
        t[objID] = entry
        return entry
    end,
})

local treasureSpawnsCache = {}
local zoneRangeCache = {}
local sortedZoneList = nil

function R.InvalidateEntry(npcID)
    if npcID then
        rareDecoded[npcID] = nil
    end
end

local function find_sighting(npcID)
    local sTbl = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.sightings
    if type(sTbl) ~= "table" then return nil end
    return sTbl[npcID] or sTbl[tostring(npcID)]
end

function R.GetSighting(npcID)
    return find_sighting(npcID)
end

function R.GetRare(npcID)
    npcID = tonumber(npcID)
    if not npcID then return nil end
    local entry = rareCache[npcID]
    local s = find_sighting(npcID)
    if entry then
        if s and s.m and s.x and s.y and not (entry.spawns and entry.spawns[s.m]) then
            entry.spawns = entry.spawns or {}
            entry.spawns[s.m] = { { x = s.x, y = s.y } }
            entry.hasSighting = true
        end
        return entry
    end
    if s then
        local lv = tonumber(s.lv) or 1
        local isElite = (s.c == "rareelite")
        local flags = 8 + (isElite and 2 or 0) + (npcID >= 200000 and 1 or 0)
        local spawns = {}
        if s.m and s.x and s.y then
            spawns[s.m] = { { x = s.x, y = s.y } }
        end
        local synth = {
            kind        = "rare",
            id          = npcID,
            name        = s.n or ("rare " .. tostring(npcID)),
            minLevel    = lv,
            maxLevel    = lv,
            flags       = flags,
            isNew       = npcID >= 200000,
            isElite     = isElite,
            isNotable   = false,
            isUnmapped  = true,
            hasSighting = true,
            spawns      = spawns,
            dropsRaw    = "",
        }
        rareDecoded[npcID] = synth
        return synth
    end
    return nil
end

function R.GetTreasure(objID)
    objID = tonumber(objID)
    if not objID then return nil end
    return treasureCache[objID]
end

function R.GetTreasureSpawns(mapID, objID)
    local byMap = sfui.rares_data and sfui.rares_data.BY_MAP
    local mRec = byMap and byMap[mapID]
    local cStr = mRec and mRec.t and mRec.t[objID]
    if not cStr or cStr == "" then return {} end

    treasureSpawnsCache[mapID] = treasureSpawnsCache[mapID] or {}
    local cached = treasureSpawnsCache[mapID][objID]
    if cached then return cached end

    local pts = {}
    for code in cStr:gmatch("([^,]+)") do
        local x, y = decode_coord_pair(code)
        if x and y then
            pts[#pts + 1] = { x = x, y = y }
        end
    end
    treasureSpawnsCache[mapID][objID] = pts
    return pts
end

function R.GetZoneEntries(mapID, kind)
    local out = {}
    local byMap = sfui.rares_data and sfui.rares_data.BY_MAP
    local mRec = byMap and byMap[mapID]

    if kind == "rare" then
        local seenIDs = {}
        if mRec and mRec.r then
            for _, npcID in ipairs(mRec.r) do
                seenIDs[npcID] = true
                local e = R.GetRare(npcID)
                if e then out[#out + 1] = e end
            end
        end
        local sTbl = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.sightings
        if type(sTbl) == "table" then
            local extra = {}
            for k, s in pairs(sTbl) do
                local nid = tonumber(k)
                if nid and not seenIDs[nid] and type(s) == "table" and tonumber(s.m) == mapID then
                    local e = R.GetRare(nid)
                    if e then extra[#extra + 1] = e end
                end
            end
            table_sort(extra, function(a, b) return a.id < b.id end)
            for _, e in ipairs(extra) do
                out[#out + 1] = e
            end
        end
        return out
    elseif kind == "treasure" then
        if not (mRec and mRec.t) then return out end
        local ids = {}
        for oid in pairs(mRec.t) do
            ids[#ids + 1] = oid
        end
        table_sort(ids)
        for _, oid in ipairs(ids) do
            local e = R.GetTreasure(oid)
            if e then out[#out + 1] = e end
        end
        return out
    end
    return out
end

local function ensure_sorted_zones()
    if sortedZoneList then return sortedZoneList end
    sortedZoneList = {}
    local zones = sfui.rares_data and sfui.rares_data.ZONES
    if not zones then return sortedZoneList end
    for mid in pairs(zones) do
        sortedZoneList[#sortedZoneList + 1] = mid
    end
    table_sort(sortedZoneList)
    return sortedZoneList
end

function R.IterateZones()
    local list = ensure_sorted_zones()
    local zones = sfui.rares_data and sfui.rares_data.ZONES or {}
    local idx = 0
    return function()
        idx = idx + 1
        local mid = list[idx]
        if mid then
            return mid, zones[mid]
        end
    end
end

function R.GetZoneInfo(mapID)
    local zones = sfui.rares_data and sfui.rares_data.ZONES
    local z = zones and zones[mapID]
    if not z then return nil end

    local minL, maxL
    if sfui.zonelevels and sfui.zonelevels.GetRange then
        minL, maxL = sfui.zonelevels.GetRange(mapID)
    end
    if not minL then
        local cached = zoneRangeCache[mapID]
        if cached == nil then
            local lo, hi = nil, nil
            local rares = R.GetZoneEntries(mapID, "rare")
            for _, r in ipairs(rares) do
                if r.minLevel and r.minLevel > 0 then
                    lo = lo and math_min(lo, r.minLevel) or r.minLevel
                end
                if r.maxLevel and r.maxLevel > 0 then
                    hi = hi and math_max(hi, r.maxLevel) or r.maxLevel
                end
            end
            cached = lo and { lo, hi or lo } or false
            zoneRangeCache[mapID] = cached
        end
        if cached then
            minL, maxL = cached[1], cached[2]
        end
    end
    return z[1], z[2], z[3], minL, maxL
end

-- ─── Unit, Map & Difficulty Utilities ────────────────────────────────────────
function R.GetPlayerZoneMapID()
    local C_Map = _G.C_Map
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local mid = C_Map.GetBestMapForUnit("player")
    if not mid or issecretvalue(mid) or type(mid) ~= "number" then return nil end
    local zones = sfui.rares_data and sfui.rares_data.ZONES
    if not zones then return mid end

    local cur = mid
    for _ = 1, 8 do
        if zones[cur] then return cur end
        if not C_Map.GetMapInfo then break end
        local info = C_Map.GetMapInfo(cur)
        local parent = info and info.parentMapID
        if not parent or parent == 0 or parent == cur or issecretvalue(parent) then break end
        cur = parent
    end
    return nil
end

function R.IsTrivial(level)
    local lv = tonumber(level)
    if not lv or lv <= 0 or issecretvalue(lv) then return false end
    local pl = _G.UnitLevel and _G.UnitLevel("player") or 1
    if issecretvalue(pl) or type(pl) ~= "number" then return false end
    return lv < (pl - 10)
end

function R.GetUnitNpcID(unit)
    if not (_G.UnitExists and _G.UnitGUID) then return nil end
    if not _G.UnitExists(unit) then return nil end
    local guid = _G.UnitGUID(unit)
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

function R.GetDifficultyColor(level)
    local lv = tonumber(level)
    if lv and lv > 0 and _G.GetQuestDifficultyColor then
        local c = _G.GetQuestDifficultyColor(lv)
        if c and c.r and c.g and c.b then
            return c.r, c.g, c.b
        end
    end
    return 0.85, 0.85, 0.85
end

function R.GetDifficultyHex(level)
    local lv = tonumber(level)
    local diff = sfui.tracker and sfui.tracker.helpers and sfui.tracker.helpers.difficulty
    if lv and lv > 0 and diff and diff.GetDifficultyColorCode then
        return diff.GetDifficultyColorCode(lv)
    end
    local r, g, b = R.GetDifficultyColor(lv)
    if sfui.colors and sfui.colors.rgb_to_hex then
        return "|cff" .. sfui.colors.rgb_to_hex(r, g, b)
    end
    return "|cffcccccc"
end

function R.FormatAgo(ts)
    ts = tonumber(ts)
    if not ts or ts <= 0 then return nil end
    local now = _G.time and _G.time() or 0
    local d = now - ts
    if d < 0 then d = 0 end
    if d < 60 then return "just now" end
    if d < 3600 then return tostring(math_floor(d / 60)) .. "m ago" end
    if d < 86400 then return tostring(math_floor(d / 3600)) .. "h ago" end
    return tostring(math_floor(d / 86400)) .. "d ago"
end

-- ─── Warband Kill Ledger & Queries ───────────────────────────────────────────
local recentKillByGuid = {}
local recentKillByNpc  = {}

local function get_killed_record(npcID, create)
    npcID = tonumber(npcID)
    if not npcID then return nil, nil end
    local tbl = create and R.GetStore("killed") or (_G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.killed)
    if type(tbl) ~= "table" then return nil, nil end
    local strKey = tostring(npcID)
    local rec = tbl[npcID] or tbl[strKey]
    if create then
        if type(rec) ~= "table" then
            rec = { n = 0, t = 0, by = {} }
        elseif tbl[strKey] and not tbl[npcID] then
            tbl[strKey] = nil
        end
        tbl[npcID] = rec
        if type(rec.by) ~= "table" then rec.by = {} end
    end
    return rec, npcID
end

local function recompute_kill_totals(rec)
    local totalN, maxT, minT = 0, 0, nil
    if type(rec.by) == "table" then
        for _, b in pairs(rec.by) do
            if type(b) == "table" then
                totalN = totalN + (tonumber(b.n) or 1)
                local bt = tonumber(b.t) or 0
                if bt > maxT then maxT = bt end
                if bt > 0 and (not minT or bt < minT) then minT = bt end
            end
        end
    end
    rec.n = math_max(totalN, tonumber(rec.n) or 0)
    if maxT > (tonumber(rec.t) or 0) then rec.t = maxT end
    if minT and (not rec.first or minT < rec.first) then rec.first = minT end
end

function R.RecordKill(npcID, unitGUID)
    npcID = tonumber(npcID)
    if not npcID or npcID <= 0 then return false end

    local nowMono = (_G.GetTime and _G.GetTime()) or 0
    if unitGUID and not issecretvalue(unitGUID) and type(unitGUID) == "string" and unitGUID ~= "" then
        local prevG = recentKillByGuid[unitGUID]
        if prevG and (nowMono - prevG) < 60 then return false end
        recentKillByGuid[unitGUID] = nowMono
    end
    local prevN = recentKillByNpc[npcID]
    if prevN and (nowMono - prevN) < 15 then return false end
    recentKillByNpc[npcID] = nowMono

    local pName = _G.UnitName and _G.UnitName("player")
    if not pName or issecretvalue(pName) or type(pName) ~= "string" or pName == "" then
        pName = "player"
    end
    pName = pName:lower()

    local guid = _G.UnitGUID and _G.UnitGUID("player")
    if not guid or issecretvalue(guid) or type(guid) ~= "string" or guid == "" then
        guid = "local:" .. pName
    end

    local classFile = nil
    if _G.UnitClass then
        local _, cf = _G.UnitClass("player")
        if cf and not issecretvalue(cf) and type(cf) == "string" then
            classFile = cf
        end
    end

    local nowTs = (_G.GetServerTime and _G.GetServerTime()) or (_G.time and _G.time()) or 0

    local rec = get_killed_record(npcID, true)
    if not rec then return false end

    local b = rec.by[guid]
    if type(b) ~= "table" then
        b = { nm = pName, cl = classFile, t = nowTs, n = 1 }
        rec.by[guid] = b
    else
        b.nm = pName
        if classFile then b.cl = classFile end
        if nowTs > (tonumber(b.t) or 0) then b.t = nowTs end
        b.n = (tonumber(b.n) or 0) + 1
    end
    recompute_kill_totals(rec)

    local seenStore = R.GetStore("seen")
    seenStore[npcID] = nowTs

    R.Bump("kill")
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_RARE_KILLED", npcID, guid)
    end
    return true
end

function R.IsKilled(npcID)
    local rec = get_killed_record(npcID, false)
    if type(rec) ~= "table" then return false end
    if (tonumber(rec.n) or 0) > 0 then return true end
    return type(rec.by) == "table" and next(rec.by) ~= nil
end

function R.GetKillInfo(npcID)
    local rec = get_killed_record(npcID, false)
    if type(rec) ~= "table" then return nil end

    local totalN = 0
    local lastT = tonumber(rec.t) or 0
    local firstT = tonumber(rec.first)
    local lastBy, lastClass
    local charCount = 0

    if type(rec.by) == "table" then
        for _, b in pairs(rec.by) do
            if type(b) == "table" then
                charCount = charCount + 1
                totalN = totalN + (tonumber(b.n) or 1)
                local bt = tonumber(b.t) or 0
                if bt >= lastT then
                    lastT = bt
                    lastBy = b.nm
                    lastClass = b.cl
                end
                if bt > 0 and (not firstT or bt < firstT) then
                    firstT = bt
                end
            end
        end
    end
    totalN = math_max(totalN, tonumber(rec.n) or 0)
    if totalN <= 0 and charCount == 0 then return nil end

    return {
        killed    = true,
        count     = math_max(1, totalN),
        lastTime  = lastT,
        firstTime = firstT or lastT,
        lastBy    = lastBy,
        lastClass = lastClass,
        charCount = math_max(1, charCount),
        by        = rec.by,
    }
end

function R.GetZoneKilledCount(mapID)
    local entries = R.GetZoneEntries(mapID, "rare")
    local killed, total = 0, #entries
    for _, e in ipairs(entries) do
        if R.IsKilled(e.id) then
            killed = killed + 1
        end
    end
    return killed, total
end

function R.GetTotalKilledCount()
    local tbl = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.killed
    if type(tbl) ~= "table" then return 0 end
    local n = 0
    for k in pairs(tbl) do
        if R.IsKilled(k) then
            n = n + 1
        end
    end
    return n
end

-- ─── Revision, Refresh & Map Focus ───────────────────────────────────────────
R.revision = 1

local function on_browser_debounce()
    if R.browser and R.browser.IsVisible and R.browser.IsVisible() and R.browser.Refresh then
        R.browser.Refresh()
    end
end

function R.Bump(_reason)
    R.revision = R.revision + 1
    if sfui.pins and sfui.pins.RequestRefresh then
        sfui.pins.RequestRefresh(0.05)
    end
    if sfui.common and sfui.common.debounce then
        sfui.common.debounce("sfui_rares_refresh", 0.1, on_browser_debounce)
    end
end

local activeFocus = nil

function R.SetFocus(kind, id, mapID)
    if not kind or not id then
        activeFocus = nil
        return
    end
    activeFocus = {
        kind  = kind,
        id    = id,
        mapID = mapID,
        ts    = (_G.GetTime and _G.GetTime()) or 0,
    }
end

function R.GetFocus()
    if not activeFocus then return nil end
    local now = (_G.GetTime and _G.GetTime()) or 0
    if (now - (activeFocus.ts or 0)) > 120 then
        activeFocus = nil
        return nil
    end
    return activeFocus
end

function R.IsHidden(kind, id)
    if not (kind and id) then return false end
    local tbl = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.hidden
    if type(tbl) ~= "table" then return false end
    return tbl[tostring(kind) .. ":" .. tostring(id)] == true
end

function R.SetHidden(kind, id, hide)
    if not (kind and id) then return end
    local store = R.GetStore("hidden")
    local key = tostring(kind) .. ":" .. tostring(id)
    if hide then
        store[key] = true
        if activeFocus and activeFocus.kind == kind and activeFocus.id == id then
            activeFocus = nil
        end
    else
        store[key] = nil
    end
    R.Bump("hidden")
end

function R.GetHiddenCount()
    local tbl = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.hidden
    if type(tbl) ~= "table" then return 0 end
    local n = 0
    for _ in pairs(tbl) do
        n = n + 1
    end
    return n
end

function R.RestoreHiddenPins()
    local tbl = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.hidden
    if type(tbl) ~= "table" then return 0 end
    local n = 0
    for k in pairs(tbl) do
        tbl[k] = nil
        n = n + 1
    end
    if n > 0 then
        R.Bump("hidden")
    end
    return n
end

-- ─── Module Telemetry & Lifecycle ────────────────────────────────────────────
local _debugInfo = {}
local _staticCounts = nil

local function ensure_static_counts()
    if _staticCounts then return _staticCounts end
    local data = sfui.rares_data
    local rCount, tCount, zCount = 0, 0, 0
    if data then
        if data.RARES then for _ in pairs(data.RARES) do rCount = rCount + 1 end end
        if data.TREASURES then for _ in pairs(data.TREASURES) do tCount = tCount + 1 end end
        if data.ZONES then for _ in pairs(data.ZONES) do zCount = zCount + 1 end end
    end
    _staticCounts = { rares = rCount, treasures = tCount, zones = zCount }
    return _staticCounts
end

function sfui.rares_debug_info()
    local sc = ensure_static_counts()
    local decoded = 0
    for _ in pairs(rareDecoded) do decoded = decoded + 1 end
    for _ in pairs(treasureDecoded) do decoded = decoded + 1 end

    local chainsDone, chainsTotal = 0, 0
    if R.secrets and R.secrets.GetSummary then
        chainsDone, chainsTotal = R.secrets.GetSummary()
    end

    local sightingsCount = 0
    local sTbl = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.sightings
    if type(sTbl) == "table" then
        for _ in pairs(sTbl) do sightingsCount = sightingsCount + 1 end
    end

    local pins = sfui.pins
    _debugInfo.rares       = sc.rares
    _debugInfo.treasures   = sc.treasures
    _debugInfo.zones       = sc.zones
    _debugInfo.decoded     = decoded
    _debugInfo.chainsDone  = chainsDone
    _debugInfo.chainsTotal = chainsTotal
    _debugInfo.sightings   = sightingsCount
    _debugInfo.killed      = R.GetTotalKilledCount()
    _debugInfo.alerts      = (R.radar and R.radar.alertCount) or 0
    _debugInfo.panelOpen   = (R.browser and R.browser.IsVisible and R.browser.IsVisible()) and true or false
    _debugInfo.mapPins     = (pins and pins.GetActiveCount and pins.GetActiveCount("rares")) or 0
    _debugInfo.secretPins  = (pins and pins.GetActiveCount and pins.GetActiveCount("secrets")) or 0
    return _debugInfo
end

local function on_equip_debounce()
    R.Bump("equipment")
end

local function on_setting_changed(_, modName)
    if modName == "rares" then
        R.Bump("setting")
        local api = _G.OpenMapAPI
        if type(api) == "table" and api.RefreshMenuToggles then
            api.RefreshMenuToggles()
        end
    end
end

local function on_wishlist_updated()
    R.Bump("wishlist")
end

local function on_spec_changed()
    R.Bump("spec")
end

local function on_equipment_delta()
    if sfui.common and sfui.common.debounce then
        sfui.common.debounce("sfui_rares_equip", 1.0, on_equip_debounce)
    end
end

local function on_player_level_up()
    R.Bump("level")
end

if sfui.RegisterModule then
    sfui.RegisterModule("rares", {
        OnEnable = function(self)
            self:RegisterMessage("SFUI_SETTING_CHANGED", on_setting_changed)
            self:RegisterMessage("SFUI_DJ_WISHLIST_UPDATED", on_wishlist_updated)
            self:RegisterMessage("SFUI_SPEC_CHANGED", on_spec_changed)
            self:RegisterMessage("SFUI_EQUIPMENT_DELTA", on_equipment_delta)
            self:RegisterEvent("PLAYER_LEVEL_UP", on_player_level_up)
            if R.secrets and R.secrets.Enable then R.secrets.Enable(self) end
            if R.recorder and R.recorder.Enable then R.recorder.Enable(self) end
            if R.radar and R.radar.Enable then R.radar.Enable(self) end
        end,
        OnDisable = function()
            if sfui.pins and sfui.pins.RequestRefresh then
                sfui.pins.RequestRefresh(0.05)
            end
        end,
        GetDebugInfo = sfui.rares_debug_info,
    })
end
