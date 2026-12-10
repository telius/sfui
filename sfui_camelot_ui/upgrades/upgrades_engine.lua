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
local LEVEL_FILTER_BY_ID      = I.LEVEL_FILTER_BY_ID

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

local DB            = I.DB
local GetCharHidden = I.GetCharHidden
local CountHidden   = I.CountHidden
local IsItemHidden  = I.IsItemHidden
local R             = I.R
local LowerText     = I.LowerText

-- ─── Runtime State ────────────────────────────────────────────────────────────
local state        = {
    scanSerial            = 0,
    isDirty               = true,
    isScanning            = false,
    scanProgress          = 0,
    scanTotal             = 0,
    scanPhase             = "idle",
    lastContextSig        = nil,
    lastFilterSig         = nil,
    candidates            = {},
    sourceDedup           = {},
    evaluatedInScan       = {},
    resultsByID           = {},
    renderDirtyRev        = 0,
    pendingLoadQueue      = {},
    pendingLoadSet        = {},
    pendingLoadCount      = 0,
    pendingBuckets        = { {}, {}, {} },
    pendingCursors        = { 1, 1, 1 },
    loadSentSet           = {},
    lastPumpTime          = 0,
    deferredBySlot        = {},
    deferredSet           = {},
    loadDrainCompleted    = false,
    results               = { bySlot = {}, all = {}, bestBySlot = {} },
    coroutine             = nil,
    loadPumpActive        = false,
    refreshPending        = false,
    rescanPending         = false,
    lastContext           = nil,
    lastMinLvl            = 1,
    lastMaxLvl            = 60,
    lastEquipOnly         = false,
    resistFilter          = nil,
    resistAnyArmor        = false,
    resistCraftedOverride = nil,
    targetRole            = nil,
    ownedRev              = 0,
}

local sessionIndex = {
    valid       = false,
    itemDBRef   = nil,
    allIdsCount = 0,
    classFile   = nil,
    specID      = nil,
    wearable    = nil,
    sourced     = nil,
}

local function ClearSessionIndex()
    sessionIndex.valid       = false
    sessionIndex.itemDBRef   = nil
    sessionIndex.allIdsCount = 0
    sessionIndex.classFile   = nil
    sessionIndex.specID      = nil
    sessionIndex.wearable    = nil
    sessionIndex.sourced     = nil
end

local function IsSessionIndexValid(ItemDB, allIds, ctx)
    return sessionIndex.valid == true
        and sessionIndex.itemDBRef == ItemDB
        and type(allIds) == "table"
        and sessionIndex.allIdsCount == #allIds
        and sessionIndex.classFile == ctx.classFile
        and sessionIndex.specID == ctx.activeSpecID
        and type(sessionIndex.wearable) == "table"
        and type(sessionIndex.sourced) == "table"
        and (sessionIndex.wearable[1] == nil or sessionIndex.wearable[1].classID ~= nil)
end

local ui = {
    frame               = nil,
    hostFrame           = nil,
    mounted             = false,
    slotBtns            = {},
    rowPool             = {},
    filterBtns          = {},
    resistBtns          = {},
    roleBtns            = {},
    roleBar             = nil,
    anyArmorBtn         = nil,
    resistEquippedLabel = nil,
    driver              = nil,
    selectedSlotKey     = nil,
    _lastRenderSlot     = nil,
    _lastRenderFirst    = nil,
    _lastRenderLast     = nil,
    _lastRenderCount    = nil,
    _lastRenderRev      = nil,
    _lastRenderBusy     = nil,
}

local function IsPanelVisible()
    if not ui.frame then return false end
    if ui.hostFrame and ui.hostFrame ~= ui.frame and ui.hostFrame.IsShown and not ui.hostFrame:IsShown() then
        return false
    end
    if ui.frame.IsVisible then
        return ui.frame:IsVisible() == true
    end
    return ui.frame:IsShown() == true
end

-- ─── Low-level Bitmask, DB, & Coordinate Helpers ──────────────────────────────
local function BitHas(mask, bitVal)
    if type(mask) ~= "number" or mask <= 0 or type(bitVal) ~= "number" or bitVal <= 0 then
        return false
    end
    return math.floor(mask / bitVal) % 2 == 1
end


local function HasQuestieDB()
    return type(_G.ItemDB) == "table"
        and type(_G.ItemDB.GetAllIds) == "function"
        and type(_G.QuestDB) == "table"
        and type(_G.NpcDB) == "table"
end

local function HasTSM()
    return sfui.prices and sfui.prices.HasAnyPriceSource and sfui.prices.HasAnyPriceSource() or false
end

local function GetTSMBuyoutCopper(itemID)
    if type(itemID) ~= "number" or itemID <= 0 then
        return nil
    end
    local price = sfui.prices and sfui.prices.GetAHPrice and sfui.prices.GetAHPrice(itemID)
    return (type(price) == "number" and price > 0) and price or nil
end

local function FormatCopperShort(copper)
    return common.format_money_short(copper, { compact_gold = true, omit_copper_with_silver = true })
end

local GetTooltip = common.get_tooltip

local HideTooltip = common.hide_tooltip

local SetSquareIconCoords = sfui.widgets.set_square_icon_coords

local IsQuestCompleted = sfui.queststate.IsCompleted

local function NormalizeCoords(x, y)
    if type(x) ~= "number" or type(y) ~= "number" then return nil, nil end
    if x <= 0 or y <= 0 then return nil, nil end
    if x > 1 or y > 1 then
        x = x / 100
        y = y / 100
    end
    if x < 0 or x > 1 or y < 0 or y > 1 then return nil, nil end
    return x, y
end

local function ResolveZoneAndMap(areaID)
    if type(areaID) ~= "number" or areaID <= 0 then return nil, nil end
    local uiMapID = nil
    local loader = _G.QuestieLoader
    if type(loader) == "table" and type(loader._modules) == "table" then
        local zdb = loader._modules["ZoneDB"]
        if type(zdb) == "table" and type(zdb.GetUiMapIdByAreaId) == "function" then
            local m = zdb:GetUiMapIdByAreaId(areaID)
            if type(m) == "number" and m > 0 then
                uiMapID = m
            end
        end
    end
    local zoneName = nil
    if C_Map and type(C_Map.GetAreaInfo) == "function" then
        local z = C_Map.GetAreaInfo(areaID)
        if z and not issecretvalue(z) and type(z) == "string" and z ~= "" then
            zoneName = LowerText(z)
        end
    end
    return uiMapID, zoneName
end

local function ExtractSpawnCoords(spawns)
    if type(spawns) ~= "table" then return nil end
    local fallback = nil
    for areaID, points in pairs(spawns) do
        if type(points) == "table" then
            for _, pt in ipairs(points) do
                if type(pt) == "table" then
                    local nx, ny = NormalizeCoords(pt[1], pt[2])
                    if nx and ny then
                        local mapID, zoneName = ResolveZoneAndMap(areaID)
                        local info = { mapID = mapID, x = nx, y = ny, areaID = areaID, zoneName = zoneName }
                        if mapID then
                            return info
                        elseif not fallback then
                            fallback = info
                        end
                    end
                end
            end
        end
    end
    return fallback
end

local function SafeGetItemInfoInstant(itemID)
    return sfui.items.get_item_instant_info(itemID)
end

local function SafeGetItemInfo(itemID)
    return sfui.items.get_item_info(itemID)
end

local function SafeGetItemLevel(itemLinkOrID, baseIlvl)
    local ilvl = common and common.get_item_level and common.get_item_level(itemLinkOrID) or 0
    if not ilvl or ilvl <= 0 then ilvl = baseIlvl or 0 end
    return ilvl
end

local function SafeGetItemQualityByID(itemID)
    if not itemID or issecretvalue(itemID) then return nil end
    local cItem = _G.C_Item
    if cItem and cItem.GetItemQualityByID then
        local q = cItem.GetItemQualityByID(itemID)
        if type(q) == "number" and not issecretvalue(q) then
            return q
        end
    end
    return nil
end

-- ─── Player Context, Pre-Load Pruning & Filter Signatures ─────────────────────
local function GetPlayerContext()
    local playerLevel = (UnitLevel and UnitLevel("player")) or 1
    if issecretvalue(playerLevel) or type(playerLevel) ~= "number" or playerLevel < 1 then
        playerLevel = 1
    end

    local classFile, classID
    if sfui.talents and sfui.talents.get_player_class then
        classFile, classID = sfui.talents.get_player_class()
    end
    if not classFile and UnitClass then
        local _, eng, cid = UnitClass("player")
        classFile = eng
        classID = cid
    end
    classFile = classFile and string.upper(tostring(classFile)) or "WARRIOR"
    local classMask = CLASS_MASK_BY_FILE[classFile] or (classID and (2 ^ (classID - 1))) or 0

    local raceID = UnitRace and select(3, UnitRace("player")) or nil
    local raceMask = (type(raceID) == "number" and RACE_MASK_BY_ID[raceID]) or 0

    local faction = UnitFactionGroup and UnitFactionGroup("player") or "Alliance"
    local factionLetter = (faction == "Horde") and "H" or "A"

    local activeSpecID = (common and common.get_current_spec_id and common.get_current_spec_id()) or 0
    local activeRole = nil
    local specDB = _G.SfuiDB and _G.SfuiDB.gear and _G.SfuiDB.gear[activeSpecID]
    if sfui.gear and sfui.gear.GetClassicRole then
        activeRole = sfui.gear.GetClassicRole(activeSpecID, specDB)
    elseif specDB and specDB.classic_role then
        activeRole = specDB.classic_role
    end
    activeRole = activeRole and LowerText(activeRole) or "dps"

    local targetLower = (type(state.targetRole) == "string" and state.targetRole ~= "") and LowerText(state.targetRole) or
    nil
    local roleLabel = targetLower or activeRole
    local isNonActiveRole = (targetLower ~= nil and targetLower ~= activeRole)
    local effectiveSpecDB = isNonActiveRole
        and (sfui.gear and sfui.gear.GetRoleConfig and sfui.gear.GetRoleConfig(roleLabel, false))
        or specDB

    local eqParts = {}
    local equippedSlots = {}
    local equippedMinIlvlBySlot = {}
    local equippedLinksBySlot = {}
    local mainHandIs2H = false

    local ownedBaseline = isNonActiveRole and sfui.highest and sfui.highest.GetOwnedRoleBaseline
        and sfui.highest.GetOwnedRoleBaseline(roleLabel) or nil
    local baselineBySlot = ownedBaseline and ownedBaseline.bySlot or nil

    if isNonActiveRole and baselineBySlot then
        for sID = 1, 18 do
            if sID ~= 4 then
                local entry = baselineBySlot[sID]
                local link = entry and entry.link
                if link and not issecretvalue(link) and link ~= "" then
                    eqParts[#eqParts + 1] = tostring(sID) .. "=" .. tostring(link)
                else
                    eqParts[#eqParts + 1] = tostring(sID) .. "=0"
                end
            end
        end
        for _, def in ipairs(SLOT_DEFS) do
            if def.slotIDs then
                local eqTex, eqIlvl = nil, 0
                local bestEqIlvl = nil
                local hasEmpty = false
                local slotLinks = {}
                for _, sID in ipairs(def.slotIDs) do
                    local entry = baselineBySlot[sID]
                    local link = entry and entry.link
                    if not link or issecretvalue(link) or link == "" then
                        hasEmpty = true
                    else
                        slotLinks[#slotLinks + 1] = link
                        local ilvl = entry.ilvl or SafeGetItemLevel(link, 0)
                        local _, _, _, _, iconTex = SafeGetItemInfoInstant(link)
                        if not bestEqIlvl or ilvl < bestEqIlvl then
                            bestEqIlvl = ilvl
                            eqIlvl = ilvl
                            eqTex = iconTex
                        end
                    end
                end
                equippedSlots[def.key] = { tex = eqTex, ilvl = eqIlvl or 0 }
                equippedMinIlvlBySlot[def.key] = hasEmpty and 0 or (bestEqIlvl or 0)
                equippedLinksBySlot[def.key] = slotLinks
            end
        end
        local mhEntry = baselineBySlot[16]
        if mhEntry and mhEntry.link then
            mainHandIs2H = mhEntry.is2H == true
        end
    else
        for sID = 1, 18 do
            if sID ~= 4 then
                local link = GetInventoryItemLink and GetInventoryItemLink("player", sID)
                if link and not issecretvalue(link) then
                    eqParts[#eqParts + 1] = tostring(sID) .. "=" .. tostring(link)
                else
                    eqParts[#eqParts + 1] = tostring(sID) .. "=0"
                end
            end
        end

        for _, def in ipairs(SLOT_DEFS) do
            if def.slotIDs then
                local eqTex, eqIlvl = nil, 0
                local bestEqIlvl = nil
                local hasEmpty = false
                local slotLinks = {}
                for _, sID in ipairs(def.slotIDs) do
                    local link = GetInventoryItemLink and GetInventoryItemLink("player", sID)
                    local tex = GetInventoryItemTexture and GetInventoryItemTexture("player", sID)
                    if not link or issecretvalue(link) or link == "" then
                        hasEmpty = true
                    else
                        slotLinks[#slotLinks + 1] = link
                        local ilvl = SafeGetItemLevel(link, 0)
                        if not bestEqIlvl or ilvl < bestEqIlvl then
                            bestEqIlvl = ilvl
                            eqIlvl = ilvl
                            eqTex = tex
                        end
                    end
                end
                equippedSlots[def.key] = { tex = eqTex, ilvl = eqIlvl or 0 }
                equippedMinIlvlBySlot[def.key] = hasEmpty and 0 or (bestEqIlvl or 0)
                equippedLinksBySlot[def.key] = slotLinks
            end
        end

        local mhLink = GetInventoryItemLink and GetInventoryItemLink("player", 16)
        if mhLink and not issecretvalue(mhLink) and mhLink ~= "" then
            local _, _, _, mhEqLoc = SafeGetItemInfoInstant(mhLink)
            mainHandIs2H = (mhEqLoc == "INVTYPE_2HWEAPON")
        end
    end

    local weightSig = tostring(roleLabel) .. ":" .. tostring(isNonActiveRole and 1 or 0)
    if effectiveSpecDB then
        local orderStr = type(effectiveSpecDB.stat_order) == "table" and table.concat(effectiveSpecDB.stat_order, ",") or
        ""
        local eqStr = ""
        if type(effectiveSpecDB.stat_equals) == "table" then
            local eqParts2 = {}
            for k, v in pairs(effectiveSpecDB.stat_equals) do
                if v then eqParts2[#eqParts2 + 1] = tostring(k) end
            end
            table.sort(eqParts2)
            eqStr = table.concat(eqParts2, ",")
        end
        local disStr = ""
        if type(effectiveSpecDB.stat_disabled) == "table" then
            local disParts = {}
            for k, v in pairs(effectiveSpecDB.stat_disabled) do
                if v then disParts[#disParts + 1] = tostring(k) end
            end
            table.sort(disParts)
            disStr = table.concat(disParts, ",")
        end
        local pwStr = ""
        if type(effectiveSpecDB.pawn_weights) == "table" then
            local pwParts = {}
            for k, v in pairs(effectiveSpecDB.pawn_weights) do
                pwParts[#pwParts + 1] = tostring(k) .. "=" .. tostring(v)
            end
            table.sort(pwParts)
            pwStr = table.concat(pwParts, ",")
        end
        local pawnStr = tostring(effectiveSpecDB.pawn_string or "")
        weightSig = weightSig .. ":" .. orderStr .. ":" .. eqStr .. ":" .. disStr .. ":" .. pwStr .. ":" .. pawnStr
    end

    local equippedSig = table.concat(eqParts, ";")
    local contextSig = string.format("%d|%s|%s|%s|%s|%s|%s|%d",
        playerLevel, tostring(activeSpecID), roleLabel, tostring(state.targetRole or "active"), factionLetter, weightSig,
        equippedSig, state.ownedRev or 0)

    return {
        playerLevel           = playerLevel,
        classFile             = classFile,
        classID               = classID,
        classMask             = classMask,
        raceID                = raceID,
        raceMask              = raceMask,
        faction               = faction,
        factionLetter         = factionLetter,
        activeSpecID          = activeSpecID,
        activeRole            = activeRole,
        roleLabel             = roleLabel,
        isNonActiveRole       = isNonActiveRole,
        equippedSlots         = equippedSlots,
        equippedMinIlvlBySlot = equippedMinIlvlBySlot,
        equippedLinksBySlot   = equippedLinksBySlot,
        mainHandIs2H          = mainHandIs2H,
        contextSig            = contextSig,
    }
end

local function GetEquippedFloorForEquipLoc(equipLoc, ctx)
    if not equipLoc or not ctx or not ctx.equippedMinIlvlBySlot then
        return 0
    end
    local floors = ctx.equippedMinIlvlBySlot
    if equipLoc == "INVTYPE_WEAPON" then
        local mh = floors.mainhand or 0
        if ctx.mainHandIs2H then
            return mh
        end
        local oh = floors.offhand or 0
        return math.min(mh, oh)
    end
    local sk = EQUIP_LOC_TO_SLOT_KEY[equipLoc]
    return (sk and floors[sk]) or 0
end

local function IsBelowEquippedIlvlFloor(equipLoc, itemIlvl, ctx)
    if not equipLoc or equipLoc == "INVTYPE_TRINKET" then
        return false
    end
    if type(itemIlvl) ~= "number" or itemIlvl <= 0 then
        return false
    end
    local eqIlvl = GetEquippedFloorForEquipLoc(equipLoc, ctx)
    if eqIlvl <= 0 then
        return false
    end
    local sk = EQUIP_LOC_TO_SLOT_KEY[equipLoc]
    local margin = (sk and WIDE_MARGIN_SLOTS[sk]) and CONST.WEAPON_ACC_ILVL_MARGIN or CONST.ARMOR_ILVL_MARGIN
    return itemIlvl < (eqIlvl - margin)
end

local function IsPreLoadQualityRejected(itemID, ctx, ahOnly)
    local q = SafeGetItemQualityByID(itemID)
    if q == nil then
        return false
    end
    if ahOnly and q < 3 then
        return true
    end
    if ctx and ctx.playerLevel and ctx.playerLevel >= 12 and q < 2 then
        return true
    end
    return false
end

local function GetLevelWindow(db, playerLevel)
    local maxCap = (_G.GetMaxPlayerLevel and _G.GetMaxPlayerLevel()) or 60
    local mode = LEVEL_FILTER_BY_ID[db and db.levelFilter] or LEVEL_FILTER_BY_ID.range_20_4
    local minLvl = mode.below and math.max(1, playerLevel - mode.below) or 1
    local equipOnly = (mode.equippableOnly == true)
    local maxLvl = equipOnly and playerLevel or math.min(maxCap, playerLevel + (mode.above or 4))
    if maxLvl < minLvl then maxLvl = minLvl end
    return minLvl, maxLvl, equipOnly, mode
end

function R.IsCraftedEnabled(db)
    if state.resistFilter ~= nil then
        if state.resistCraftedOverride ~= nil then
            return state.resistCraftedOverride == true
        end
        return true
    end
    return (db and db.sources and db.sources.crafted == true) or false
end

local function MakeFilterSig(db)
    return string.format("%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%s:%d",
        tostring((db and db.levelFilter) or "range_20_4"),
        (db.sources and db.sources.dungeon) and "1" or "0",
        (db.sources and db.sources.rare) and "1" or "0",
        (db.sources and db.sources.quest) and "1" or "0",
        (db.sources and db.sources.vendor) and "1" or "0",
        R.IsCraftedEnabled(db) and "1" or "0",
        (db.sources and db.sources.ah and HasTSM()) and "1" or "0",
        tostring((db and db.ahMaxGold) or 0),
        tostring(state.resistFilter or "none"),
        state.resistAnyArmor and "1" or "0",
        tostring(state.targetRole or "active"),
        state.ownedRev or 0
    )
end

-- ─── Resistance & Armor-Type Helpers ──────────────────────────────────────────
function R.GetItemResistances(itemID, itemLink)
    if common and common.get_item_resistances then
        return common.get_item_resistances(itemID, itemLink)
    end
    local safeLink = (type(itemLink) == "string" and not issecretvalue(itemLink) and itemLink ~= "") and itemLink
        or (itemID and not issecretvalue(itemID) and ("item:" .. tostring(itemID)))
        or nil
    if not safeLink then return nil end
    local getStats = (_G.C_Item and _G.C_Item.GetItemStats) or _G.GetItemStats
    if not getStats then return nil end
    local raw = getStats(safeLink)
    if issecretvalue(raw) or type(raw) ~= "table" then return nil end
    local res = nil
    for i = 1, #R.SCHOOLS do
        local def = R.SCHOOLS[i]
        local v = raw[def.statKey]
        if type(v) == "number" and not issecretvalue(v) and v > 0 then
            if not res then res = {} end
            res[def.key] = v
        end
    end
    return res
end

function R.GetPlayerEquippedResist(schoolKey)
    local def = schoolKey and R.SCHOOL_BY_KEY[schoolKey]
    if not def then return 0 end
    if UnitResistance then
        local _, total = UnitResistance("player", def.damageClass)
        if type(total) == "number" and not issecretvalue(total) then
            return math.floor(total + 0.5)
        end
    end
    local sum = 0
    for sID = 1, 18 do
        if sID ~= 4 and GetInventoryItemLink then
            local link = GetInventoryItemLink("player", sID)
            if link and not issecretvalue(link) and link ~= "" then
                local rTbl = R.GetItemResistances(nil, link)
                if rTbl and rTbl[schoolKey] then
                    sum = sum + rTbl[schoolKey]
                end
            end
        end
    end
    return sum
end

function R.BuildEquippedResistBySlot(ctx, schoolKey)
    local out = {}
    if not ctx or not schoolKey then return out end
    if sfui.highest and sfui.highest.GetOwnedResistBaseline then
        local bl = sfui.highest.GetOwnedResistBaseline(schoolKey, state.resistAnyArmor == true)
        local bySlot = bl and bl.bySlot
        if bySlot then
            for _, slotDef in ipairs(SLOT_DEFS) do
                if slotDef.slotIDs then
                    local minR = nil
                    local hasMissing = false
                    for _, sID in ipairs(slotDef.slotIDs) do
                        local entry = bySlot[sID]
                        local rv = entry and entry.resistVal or 0
                        if not entry or rv <= 0 then
                            hasMissing = true
                            break
                        end
                        if minR == nil or rv < minR then
                            minR = rv
                        end
                    end
                    out[slotDef.key] = hasMissing and 0 or (minR or 0)
                end
            end
            return out
        end
    end
    for sKey, links in pairs(ctx.equippedLinksBySlot or {}) do
        local slotDef = SLOT_KEY_TO_DEF[sKey]
        local expectedCount = (slotDef and slotDef.slotIDs and #slotDef.slotIDs) or 1
        if #links < expectedCount then
            out[sKey] = 0
        else
            local minR = nil
            for _, eqLink in ipairs(links) do
                local rTbl = R.GetItemResistances(nil, eqLink)
                local rv = (rTbl and rTbl[schoolKey]) or 0
                if minR == nil or rv < minR then
                    minR = rv
                end
            end
            out[sKey] = minR or 0
        end
    end
    return out
end

function R.GetProperArmorRange(classFile, playerLevel, maxLvl, equipOnly)
    local lvl = playerLevel or 1
    local topLvl = maxLvl or lvl
    if classFile == "MAGE" or classFile == "PRIEST" or classFile == "WARLOCK" then
        return 1, 1, 1
    elseif classFile == "ROGUE" or classFile == "DRUID" then
        return 2, 2, 2
    elseif classFile == "HUNTER" or classFile == "SHAMAN" then
        if lvl >= 40 then return 3, 3, 3 end
        if equipOnly or topLvl < 40 then return 2, 2, 2 end
        return 2, 3, 3
    elseif classFile == "WARRIOR" or classFile == "PALADIN" then
        if lvl >= 40 then return 4, 4, 4 end
        if equipOnly or topLvl < 40 then return 3, 3, 3 end
        return 3, 4, 4
    elseif classFile == "DEATHKNIGHT" then
        return 4, 4, 4
    end
    local maxArmor = CLASS_MAX_ARMOR[classFile] or 4
    return maxArmor, maxArmor, maxArmor
end

function R.MatchesArmorRule(equipLoc, classID, subClassID, itemReq, ctx, maxLvl, equipOnly, anyArmor)
    if classID ~= 4 or not equipLoc or ACCESSORY_EQUIP_LOCS[equipLoc] then
        return true, nil
    end
    if not subClassID or subClassID < 1 or subClassID > 4 then
        return false, nil
    end
    local minA, maxA, primaryA = R.GetProperArmorRange(ctx.classFile, ctx.playerLevel, maxLvl, equipOnly)
    local expectedA = (minA ~= maxA and itemReq and itemReq > 0 and itemReq < 40) and minA or primaryA
    if anyArmor then
        if subClassID <= maxA then
            return true, expectedA
        end
        return false, expectedA
    end
    if minA == maxA then
        return subClassID == primaryA, primaryA
    end
    if itemReq and itemReq > 0 then
        return subClassID == expectedA, expectedA
    end
    return (subClassID == minA or subClassID == maxA), expectedA
end

function R.GetCraftMeta(spellID)
    local recMod = sfui.recipes_camelot
    if not recMod or not spellID then return nil, nil end
    local raw = recMod._raw and recMod._raw[spellID]
    if raw then
        return raw[2], (raw[3] and raw[3] >= 0) and raw[3] or nil
    end
    local decoded = recMod.recipes and recMod.recipes[spellID]
    if decoded then
        return decoded.skillID, (decoded.minSkill and decoded.minSkill >= 0) and decoded.minSkill or nil
    end
    return nil, nil
end

function R.UpdateEquippedLabel(db)
    local lbl = ui.resistEquippedLabel
    if not lbl then return end
    local schoolKey = state.resistFilter
    local def = schoolKey and R.SCHOOL_BY_KEY[schoolKey]
    if not def then
        lbl:Hide()
        return
    end
    local eqVal = R.GetPlayerEquippedResist(schoolKey) or 0
    local ownedBl = sfui.highest and sfui.highest.GetOwnedResistBaseline
        and sfui.highest.GetOwnedResistBaseline(schoolKey, state.resistAnyArmor == true)
    local ownedTotal = (ownedBl and ownedBl.totalResist) or 0
    if ownedTotal > eqVal then
        lbl:SetText(string.format("owned: %d (worn: %d)", ownedTotal, eqVal))
    else
        lbl:SetText("equipped: " .. tostring(eqVal) .. " " .. def.label)
    end
    lbl:SetTextColor(def.color[1], def.color[2], def.color[3], 1)
    lbl:Show()
end

-- ─── Instant Pre-filter (C++ GetItemInfoInstant) ─────────────────────────────
local function CanClassWearInstant(itemID, classFile, activeSpecID)
    local _, _, _, equipLoc, _, classID, subClassID = SafeGetItemInfoInstant(itemID)
    if (classID ~= 2 and classID ~= 4) or not EQUIP_LOC_VALID[equipLoc] then
        return false
    end

    if classID == 4 then
        if equipLoc == "INVTYPE_SHIELD" then
            if not SHIELD_CLASSES[classFile] then return false end
        elseif equipLoc == "INVTYPE_RELIC" then
            local allowedRelic = RELIC_SUBCLASS_BY_CLASS[classFile]
            if not allowedRelic then return false end
            if subClassID and subClassID ~= allowedRelic and subClassID ~= 11 and subClassID ~= 0 then
                return false
            end
        elseif not ACCESSORY_EQUIP_LOCS[equipLoc] then
            local maxArmor = CLASS_MAX_ARMOR[classFile] or 4
            if subClassID and subClassID ~= 5 and subClassID > maxArmor then
                return false
            end
        end
    elseif classID == 2 and activeSpecID and activeSpecID ~= 0 and sfui.highest and sfui.highest.GetRule then
        local rule = sfui.highest.GetRule(activeSpecID)
        if rule and rule.allowedWeapons and subClassID and not rule.allowedWeapons[subClassID] then
            return false
        end
    end

    return true, equipLoc, classID, subClassID
end

-- ─── Candidate Aggregation & Deduplication ───────────────────────────────────
local function BuildSourceDedupKey(itemID, src)
    if src.kind == "dungeon" then
        return tostring(itemID) .. "|d|" .. tostring(src.dungeonID or "") .. "|" .. tostring(src.bossName or "")
    elseif src.kind == "rare" then
        return tostring(itemID) .. "|r|" .. tostring(src.rareKind or "") .. "|" .. tostring(src.sourceID or "")
    elseif src.kind == "quest" then
        return tostring(itemID) .. "|q|" .. tostring(src.questID or src.questName or "")
    elseif src.kind == "vendor" then
        return tostring(itemID) .. "|v|" .. tostring(src.npcID or src.npcName or "")
    elseif src.kind == "crafted" then
        return tostring(itemID) .. "|c|" .. tostring(src.spellID or "")
    elseif src.kind == "ah" then
        return tostring(itemID) .. "|ah"
    end
    return tostring(itemID) .. "|x|" .. tostring(src.kind or "")
end

local function AddCandidateSource(candidates, dedupMap, itemID, src, equipLoc, itemIlvl)
    if not itemID or not src then return false end
    local dKey = BuildSourceDedupKey(itemID, src)
    if dedupMap[dKey] then return false end
    dedupMap[dKey] = true

    local cand = candidates[itemID]
    if not cand then
        cand = {
            itemID      = itemID,
            sources     = {},
            sourceKinds = {},
            equipLoc    = equipLoc,
            ilvl        = (type(itemIlvl) == "number" and itemIlvl > 0) and itemIlvl or nil,
        }
        candidates[itemID] = cand
    else
        if equipLoc and not cand.equipLoc then
            cand.equipLoc = equipLoc
        end
        if type(itemIlvl) == "number" and itemIlvl > 0 and not cand.ilvl then
            cand.ilvl = itemIlvl
        end
    end

    if src.kind == "vendor" then
        local vCount = 0
        for _, existing in ipairs(cand.sources) do
            if existing.kind == "vendor" then vCount = vCount + 1 end
        end
        if vCount >= 3 then return false end
    end

    cand.sources[#cand.sources + 1] = src
    cand.sourceKinds[src.kind] = true
    if src.kind == "dungeon" or src.kind == "rare" or src.kind == "quest" or src.kind == "crafted" then
        cand.hasDungeonOrQuest = true
    end
    return true
end

-- ─── Stage A: SFUI Dungeon Journal Indexer ────────────────────────────────────
local function BuildDungeonCandidates(ctx, db, minLvl, maxLvl, equipOnly, candidates, dedupMap, djQuestSeen)
    local dj = sfui.dj_camelot
    if not dj or type(dj.dungeons) ~= "table" then return end

    local ItemDB       = _G.ItemDB
    local hasItemIlvl  = (type(ItemDB) == "table" and type(ItemDB.itemLevel) == "function")
    local wantDungeon  = db.sources.dungeon == true
    local wantQuest    = db.sources.quest == true
    local maxCap       = (_G.GetMaxPlayerLevel and _G.GetMaxPlayerLevel()) or 60
    local questMaxLvl  = equipOnly and math.min(maxCap, ctx.playerLevel + 5) or maxLvl
    local bossMaxLvl   = equipOnly and math.min(maxCap, ctx.playerLevel + 5) or maxLvl
    local isResistMode = (state.resistFilter ~= nil)
    local anyArmor     = (state.resistAnyArmor == true)

    for _, dungeon in ipairs(dj.dungeons) do
        local dMin = tonumber(dungeon.minLevel) or 1
        local dMax = tonumber(dungeon.maxLevel) or dMin

        if wantDungeon and type(dungeon.bosses) == "table" then
            if dMax >= (minLvl - 3) and dMin <= (bossMaxLvl + 3) then
                for _, boss in ipairs(dungeon.bosses) do
                    if type(boss.items) == "table" then
                        for _, itemID in ipairs(boss.items) do
                            local canWear, equipLoc, cID, scID = CanClassWearInstant(itemID, ctx.classFile,
                                ctx.activeSpecID)
                            if canWear and not IsPreLoadQualityRejected(itemID, ctx, false) then
                                local armorOK = (not isResistMode) or
                                R.MatchesArmorRule(equipLoc, cID, scID, nil, ctx, maxLvl, equipOnly, anyArmor)
                                if armorOK then
                                    local itemIlvl = hasItemIlvl and (ItemDB.itemLevel(itemID) or 0) or 0
                                    if isResistMode or not IsBelowEquippedIlvlFloor(equipLoc, itemIlvl, ctx) then
                                        AddCandidateSource(candidates, dedupMap, itemID, {
                                            kind        = "dungeon",
                                            dungeonID   = dungeon.id,
                                            dungeonName = LowerText(dungeon.name or dungeon.id),
                                            bossName    = LowerText(boss.name or "boss"),
                                            bossLevel   = tonumber(boss.level) or dMax,
                                            dropRate    = boss.dropRates and boss.dropRates[itemID] or nil,
                                            entrance    = dungeon.entrance,
                                            isRaid      = (dungeon.category == "raid"),
                                        }, equipLoc, itemIlvl)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end

        if wantQuest and type(dungeon.quests) == "table" then
            for _, quest in ipairs(dungeon.quests) do
                local qID = quest.id
                if qID then
                    djQuestSeen[qID] = true
                end
                if qID and type(quest.rewardItems) == "table" and #quest.rewardItems > 0 then
                    if not IsQuestCompleted(qID) then
                        local qFaction = quest.faction
                        local factionOK = (not qFaction or qFaction == "Both" or qFaction == ctx.faction)
                        local qLvl = tonumber(quest.level) or dMax
                        local qMin = tonumber(quest.minLevel) or 0
                        local levelOK = (qLvl >= minLvl and qLvl <= questMaxLvl and qMin <= (equipOnly and ctx.playerLevel or maxLvl))
                        if factionOK and levelOK then
                            local coords = (quest.chainStart and quest.chainStart.coords)
                                or (quest.chain and quest.chain[1] and quest.chain[1].coords)
                                or dungeon.entrance
                            for _, itemID in ipairs(quest.rewardItems) do
                                local canWear, equipLoc, cID, scID = CanClassWearInstant(itemID, ctx.classFile,
                                    ctx.activeSpecID)
                                if canWear and not IsPreLoadQualityRejected(itemID, ctx, false) then
                                    local armorOK = (not isResistMode) or
                                    R.MatchesArmorRule(equipLoc, cID, scID, qMin > 0 and qMin or nil, ctx, maxLvl,
                                        equipOnly, anyArmor)
                                    if armorOK then
                                        local itemIlvl = hasItemIlvl and (ItemDB.itemLevel(itemID) or 0) or 0
                                        if isResistMode or not IsBelowEquippedIlvlFloor(equipLoc, itemIlvl, ctx) then
                                            AddCandidateSource(candidates, dedupMap, itemID, {
                                                kind        = "quest",
                                                fromDJ      = true,
                                                questID     = qID,
                                                questName   = LowerText(quest.name or ("quest #" .. tostring(qID))),
                                                questLevel  = qLvl,
                                                reqLevel    = qMin,
                                                dungeonID   = dungeon.id,
                                                dungeonName = LowerText(dungeon.name or ""),
                                                pickup      = quest.pickup and LowerText(quest.pickup) or nil,
                                                hasPrereq   = quest.hasPrereq == true,
                                                coords      = coords,
                                            }, equipLoc, itemIlvl)
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

-- ─── Stage A2: Crafted Recipe & BoE AH Candidates ─────────────────────────────
function R.TryAddCrafted(
    itemID, spellID, ctx, minLvl, maxLvl, equipOnly, ItemDB, isResistMode, anyArmor, candidates, dedupMap
)
    if type(itemID) ~= "number" then return false end
    local canWear, equipLoc, classID, subClassID = CanClassWearInstant(itemID, ctx.classFile, ctx.activeSpecID)
    if not canWear or IsPreLoadQualityRejected(itemID, ctx, false) then
        return false
    end

    local itemReq = 0
    local itemIlvl = 0
    local lvlOK = true
    if type(ItemDB) == "table" then
        itemReq = (ItemDB.requiredLevel and ItemDB.requiredLevel(itemID)) or 0
        itemIlvl = (ItemDB.itemLevel and ItemDB.itemLevel(itemID)) or 0
        if itemReq > 0 then
            if itemReq > maxLvl or (equipOnly and itemReq > ctx.playerLevel) then
                lvlOK = false
            elseif not isResistMode and itemReq < (minLvl - 3) then
                lvlOK = false
            end
        elseif itemIlvl > 0 then
            local maxCap = (_G.GetMaxPlayerLevel and _G.GetMaxPlayerLevel()) or 60
            local maxIlvlBound = (isResistMode and maxLvl >= maxCap) and (maxLvl + 35) or (maxLvl + 14)
            if (not isResistMode and itemIlvl < (minLvl - 8)) or itemIlvl > maxIlvlBound then
                lvlOK = false
            end
        end
    end
    if not lvlOK then
        return false
    end
    if isResistMode then
        if not R.MatchesArmorRule(equipLoc, classID, subClassID, itemReq, ctx, maxLvl, equipOnly, anyArmor) then
            return false
        end
    elseif IsBelowEquippedIlvlFloor(equipLoc, itemIlvl, ctx) then
        return false
    end

    local skillID, minSkill = R.GetCraftMeta(spellID)
    local profName = (skillID and R.SKILL_NAMES[skillID]) or "recipe"
    local buyout = HasTSM() and GetTSMBuyoutCopper(itemID) or nil

    return AddCandidateSource(candidates, dedupMap, itemID, {
        kind       = "crafted",
        spellID    = spellID,
        skillID    = skillID,
        profession = profName,
        minSkill   = minSkill,
        buyout     = buyout,
        isCrafted  = true,
    }, equipLoc, itemIlvl)
end

local function TryAddCraftedAHCandidate(
    itemID, spellID, ctx, minLvl, maxLvl, equipOnly, ItemDB, maxCopper, candidates, dedupMap
)
    if type(itemID) ~= "number" then return false end
    local isResistMode = (state.resistFilter ~= nil)
    local anyArmor = (state.resistAnyArmor == true)
    local canWear, equipLoc, classID, subClassID = CanClassWearInstant(itemID, ctx.classFile, ctx.activeSpecID)
    if not canWear or IsPreLoadQualityRejected(itemID, ctx, not isResistMode) then
        return false
    end

    local itemReq = 0
    local itemIlvl = 0
    local lvlOK = true
    if type(ItemDB) == "table" then
        itemReq = (ItemDB.requiredLevel and ItemDB.requiredLevel(itemID)) or 0
        itemIlvl = (ItemDB.itemLevel and ItemDB.itemLevel(itemID)) or 0
        if itemReq > 0 then
            if itemReq > maxLvl or (equipOnly and itemReq > ctx.playerLevel) or (not isResistMode and itemReq < (minLvl - 3)) then
                lvlOK = false
            end
        elseif itemIlvl > 0 then
            local maxCap = (_G.GetMaxPlayerLevel and _G.GetMaxPlayerLevel()) or 60
            local maxIlvlBound = (isResistMode and maxLvl >= maxCap) and (maxLvl + 35) or (maxLvl + 14)
            if (not isResistMode and itemIlvl < (minLvl - 8)) or itemIlvl > maxIlvlBound then
                lvlOK = false
            end
        end
    end
    if not lvlOK then
        return false
    end
    if isResistMode then
        if not R.MatchesArmorRule(equipLoc, classID, subClassID, itemReq, ctx, maxLvl, equipOnly, anyArmor) then
            return false
        end
    elseif IsBelowEquippedIlvlFloor(equipLoc, itemIlvl, ctx) then
        return false
    end

    local buyout = GetTSMBuyoutCopper(itemID)
    if not buyout or (maxCopper > 0 and buyout > maxCopper) then
        return false
    end

    return AddCandidateSource(candidates, dedupMap, itemID, {
        kind      = "ah",
        buyout    = buyout,
        isCrafted = true,
        spellID   = spellID,
    }, equipLoc, itemIlvl)
end

local function BuildCraftedAHCandidates(ctx, db, minLvl, maxLvl, equipOnly, candidates, dedupMap)
    if not (db.sources.ah == true and HasTSM()) then return end
    local rec = sfui.recipes_camelot
    local outputs = rec and rec.outputs
    if type(outputs) ~= "table" then return end

    local ItemDB = _G.ItemDB
    local maxCopper = (db.ahMaxGold and db.ahMaxGold > 0) and (db.ahMaxGold * 10000) or 0

    for itemID, spellID in pairs(outputs) do
        TryAddCraftedAHCandidate(
            itemID, spellID, ctx, minLvl, maxLvl, equipOnly, ItemDB, maxCopper, candidates, dedupMap
        )
    end
end

-- ─── Stage B: QuestieDB Open-World Quests, Vendors & TSM AH Indexer ───────────
local function IsAnyQuestCompleted(questList)
    if type(questList) ~= "table" then return false end
    for _, qID in ipairs(questList) do
        if IsQuestCompleted(qID) then return true end
    end
    return false
end

local function EvaluateQuestieQuest(questID, ctx, equipOnly, minLvl, maxLvl, questEvalCache)
    if questEvalCache[questID] ~= nil then
        return questEvalCache[questID] or nil
    end

    local QuestDB  = _G.QuestDB
    local NpcDB    = _G.NpcDB
    local ObjectDB = _G.ObjectDB

    if IsQuestCompleted(questID) then
        questEvalCache[questID] = false
        return nil
    end

    local reqRaces = QuestDB.requiredRaces and QuestDB.requiredRaces(questID)
    if reqRaces and reqRaces > 0 and ctx.raceMask and ctx.raceMask > 0 and not BitHas(reqRaces, ctx.raceMask) then
        questEvalCache[questID] = false
        return nil
    end

    local reqClasses = QuestDB.requiredClasses and QuestDB.requiredClasses(questID)
    if reqClasses and reqClasses > 0 and ctx.classMask and ctx.classMask > 0 and not BitHas(reqClasses, ctx.classMask) then
        questEvalCache[questID] = false
        return nil
    end

    local reqMaxLvl = QuestDB.requiredMaxLevel and QuestDB.requiredMaxLevel(questID)
    if reqMaxLvl and reqMaxLvl > 0 and ctx.playerLevel > reqMaxLvl then
        questEvalCache[questID] = false
        return nil
    end

    local availUntil = QuestDB.availableUntilCompleted and QuestDB.availableUntilCompleted(questID)
    if availUntil and availUntil > 0 and IsQuestCompleted(availUntil) then
        questEvalCache[questID] = false
        return nil
    end

    local nextInChain = QuestDB.nextQuestInChain and QuestDB.nextQuestInChain(questID)
    if nextInChain and nextInChain > 0 and IsQuestCompleted(nextInChain) then
        questEvalCache[questID] = false
        return nil
    end

    local excl = QuestDB.exclusiveTo and QuestDB.exclusiveTo(questID)
    if IsAnyQuestCompleted(excl) then
        questEvalCache[questID] = false
        return nil
    end

    local qReq = (QuestDB.requiredLevel and QuestDB.requiredLevel(questID)) or 0
    local qLvl = (QuestDB.questLevel and QuestDB.questLevel(questID)) or 0
    if qLvl == -1 then
        qLvl = (qReq > 0) and qReq or ctx.playerLevel
    elseif qLvl <= 0 then
        qLvl = qReq
    end
    local maxCap = (_G.GetMaxPlayerLevel and _G.GetMaxPlayerLevel()) or 60
    local questMaxLvl = equipOnly and math.min(maxCap, ctx.playerLevel + 5) or maxLvl
    if qLvl <= 0 or qLvl < minLvl or qLvl > questMaxLvl or qReq > (equipOnly and ctx.playerLevel or maxLvl) then
        questEvalCache[questID] = false
        return nil
    end

    local hasPrereq = false
    local preSingle = QuestDB.preQuestSingle and QuestDB.preQuestSingle(questID)
    if type(preSingle) == "table" and #preSingle > 0 and not IsAnyQuestCompleted(preSingle) then
        hasPrereq = true
    end
    if not hasPrereq then
        local preGroup = QuestDB.preQuestGroup and QuestDB.preQuestGroup(questID)
        if type(preGroup) == "table" and #preGroup > 0 then
            for _, pq in ipairs(preGroup) do
                if not IsQuestCompleted(pq) then
                    hasPrereq = true
                    break
                end
            end
        end
    end

    local giverName = nil
    local coords = nil
    local zoneName = nil

    local startedBy = QuestDB.startedBy and QuestDB.startedBy(questID)
    if type(startedBy) == "table" then
        if type(startedBy[1]) == "table" and NpcDB then
            for _, npcID in ipairs(startedBy[1]) do
                local friendly = NpcDB.friendlyToFaction and NpcDB.friendlyToFaction(npcID)
                local fOK = (not friendly) or friendly:find(ctx.factionLetter, 1, true)
                if fOK then
                    giverName = giverName or (NpcDB.name and NpcDB.name(npcID))
                    local spawns = NpcDB.spawns and NpcDB.spawns(npcID)
                    coords = ExtractSpawnCoords(spawns)
                    if coords then
                        zoneName = coords.zoneName
                        break
                    end
                end
            end
        end
        if not coords and type(startedBy[2]) == "table" and ObjectDB then
            for _, objID in ipairs(startedBy[2]) do
                giverName = giverName or (ObjectDB.name and ObjectDB.name(objID))
                local spawns = ObjectDB.spawns and ObjectDB.spawns(objID)
                coords = ExtractSpawnCoords(spawns)
                if coords then
                    zoneName = coords.zoneName
                    break
                end
            end
        end
    end

    if not zoneName and QuestDB.zoneOrSort then
        local zOrS = QuestDB.zoneOrSort(questID)
        if type(zOrS) == "number" and zOrS > 0 then
            local _, z = ResolveZoneAndMap(zOrS)
            zoneName = z
        end
    end

    local qName = QuestDB.name and QuestDB.name(questID)
    local src = {
        kind       = "quest",
        fromDJ     = false,
        questID    = questID,
        questName  = LowerText(qName or ("quest #" .. tostring(questID))),
        questLevel = qLvl,
        reqLevel   = qReq,
        giverName  = giverName and LowerText(giverName) or nil,
        zoneName   = zoneName and LowerText(zoneName) or nil,
        hasPrereq  = hasPrereq,
        coords     = coords,
    }
    questEvalCache[questID] = src
    return src
end

local function EvaluateQuestieVendor(npcID, ctx, vendorEvalCache)
    if vendorEvalCache[npcID] ~= nil then
        return vendorEvalCache[npcID] or nil
    end

    local NpcDB = _G.NpcDB
    local friendly = NpcDB.friendlyToFaction and NpcDB.friendlyToFaction(npcID)
    if type(friendly) ~= "string" or not friendly:find(ctx.factionLetter, 1, true) then
        vendorEvalCache[npcID] = false
        return nil
    end

    local spawns = NpcDB.spawns and NpcDB.spawns(npcID)
    local coords = ExtractSpawnCoords(spawns)
    if not coords then
        vendorEvalCache[npcID] = false
        return nil
    end

    local npcName = NpcDB.name and NpcDB.name(npcID)
    local src = {
        kind     = "vendor",
        npcID    = npcID,
        npcName  = LowerText(npcName or ("vendor #" .. tostring(npcID))),
        zoneName = coords.zoneName,
        coords   = coords,
    }
    vendorEvalCache[npcID] = src
    return src
end

-- ─── Stage C: Scoring, Grouping, & Async Item Load ────────────────────────────
local function HasEmptyTrinketSlot()
    if not GetInventoryItemLink then return false end
    local l13 = GetInventoryItemLink("player", 13)
    local l14 = GetInventoryItemLink("player", 14)
    return (not l13 or l13 == "") or (not l14 or l14 == "")
end

local function IsItemCurrentlyEquipped(itemID, slotIDs)
    if not itemID or not GetInventoryItemLink or not slotIDs then return false end
    for _, sID in ipairs(slotIDs) do
        local link = GetInventoryItemLink("player", sID)
        if link and not issecretvalue(link) then
            local eqID = common and common.get_item_id and common.get_item_id(link)
            if eqID == itemID then
                return true
            end
        end
    end
    return false
end

local function CompareTrinkets(a, b)
    if a.requiresHigherLevel ~= b.requiresHigherLevel then
        return not a.requiresHigherLevel
    end
    if (a.ilvl or 0) ~= (b.ilvl or 0) then
        return (a.ilvl or 0) > (b.ilvl or 0)
    end
    if (a.quality or 0) ~= (b.quality or 0) then
        return (a.quality or 0) > (b.quality or 0)
    end
    return (a.itemID or 0) < (b.itemID or 0)
end

function R.BuildEntry(itemID, name, link, quality, baseIlvl, exactReq, equipLoc, icon, ctx, maxLvl, equipOnly, cand)
    local schoolKey = state.resistFilter
    if not schoolKey then return nil end

    local _, _, _, instEquipLoc, _, classID, subClassID = SafeGetItemInfoInstant(itemID)
    if not equipLoc or equipLoc == "" then
        equipLoc = instEquipLoc
    end
    if not EQUIP_LOC_VALID[equipLoc] then
        return nil
    end

    local anyArmor = (state.resistAnyArmor == true)
    local armorOK, expectedArmor = R.MatchesArmorRule(equipLoc, classID, subClassID, exactReq, ctx, maxLvl, equipOnly,
        anyArmor)
    if not armorOK then
        return nil
    end

    if sfui.highest and sfui.highest.CanPlayerUseItem then
        if not sfui.highest.CanPlayerUseItem(link, itemID, not equipOnly) then
            return nil
        end
    end

    local resists = R.GetItemResistances(itemID, link)
    local rVal = resists and resists[schoolKey] or 0
    if rVal <= 0 then
        return nil
    end

    local slotKey = EQUIP_LOC_TO_SLOT_KEY[equipLoc]
    local slotDef = slotKey and SLOT_KEY_TO_DEF[slotKey]
    if not slotKey or not slotDef then
        return nil
    end

    local eqResistMap = ctx.equippedResistBySlot
    if not eqResistMap then
        eqResistMap = R.BuildEquippedResistBySlot(ctx, schoolKey)
        ctx.equippedResistBySlot = eqResistMap
    end
    local eqSlotResist = eqResistMap[slotKey] or 0
    local isEquipped = IsItemCurrentlyEquipped(itemID, slotDef.slotIDs)
    local armorLabel = nil
    if expectedArmor and subClassID and subClassID ~= expectedArmor then
        armorLabel = R.ARMOR_LABELS[subClassID]
    end

    return {
        itemID              = itemID,
        link                = link or ("item:" .. tostring(itemID)),
        name                = LowerText(name),
        quality             = quality or 1,
        ilvl                = SafeGetItemLevel(link or itemID, baseIlvl),
        reqLevel            = exactReq,
        icon                = icon or 134400,
        slotID              = slotDef.slotIDs and slotDef.slotIDs[1] or 0,
        slotKey             = slotKey,
        isUnrated           = false,
        isResistEntry       = true,
        resistSchool        = schoolKey,
        resistValue         = rVal,
        resistAll           = resists,
        equippedSlotResist  = eqSlotResist,
        resistDelta         = rVal - eqSlotResist,
        isEquipped          = isEquipped,
        armorLabel          = armorLabel,
        requiresHigherLevel = exactReq > ctx.playerLevel,
        roleLabel           = ctx.roleLabel,
        sources             = cand and cand.sources or {},
    }
end

local function BuildUpgradeEntry(itemID, ctx, minLvl, maxLvl, equipOnly)
    local name, link, quality, baseIlvl, reqLvl, _, _, _, equipLoc, icon, _, _, _, bindType = SafeGetItemInfo(itemID)
    if not name then
        return nil, true -- uncached
    end

    local isResistMode = (state.resistFilter ~= nil)
    local cand = state.candidates[itemID]
    if cand and cand.sourceKinds and cand.sourceKinds.ah then
        local minAHQual = isResistMode and 2 or 3
        local isValidAH = (quality and quality >= minAHQual) and (bindType == 2)
        if isValidAH and common and common.is_random_enchant_item then
            local itemRef = link or ("item:" .. tostring(itemID))
            if common.is_random_enchant_item(itemRef) then
                isValidAH = false
            end
        end
        if not isValidAH then
            for idx = #cand.sources, 1, -1 do
                if cand.sources[idx].kind == "ah" then
                    table.remove(cand.sources, idx)
                end
            end
            cand.sourceKinds.ah = nil
            if #cand.sources == 0 then
                return nil, false
            end
        end
    end

    local exactReq = tonumber(reqLvl) or 0
    if exactReq > 0 then
        if exactReq > maxLvl then return nil, false end
        if equipOnly and exactReq > ctx.playerLevel then return nil, false end
        if not isResistMode and exactReq < (minLvl - 3) then return nil, false end
    elseif cand and cand.sourceKinds and cand.sourceKinds.ah
        and not cand.sourceKinds.dungeon and not cand.sourceKinds.quest and not cand.sourceKinds.vendor and not cand.sourceKinds.crafted
    then
        local maxCap = (_G.GetMaxPlayerLevel and _G.GetMaxPlayerLevel()) or 60
        if baseIlvl and baseIlvl > 0 then
            if (not isResistMode and baseIlvl < (minLvl - 5)) or ((not isResistMode or maxLvl < maxCap) and baseIlvl > (maxLvl + 8)) then
                return nil, false
            end
        end
    end

    if ctx.playerLevel >= 12 and quality and quality < 2 then
        return nil, false
    end

    if isResistMode then
        return R.BuildEntry(itemID, name, link, quality, baseIlvl, exactReq, equipLoc, icon, ctx, maxLvl, equipOnly, cand),
            false
    end

    if not equipLoc or equipLoc == "" then
        local _, _, _, eqLoc = SafeGetItemInfoInstant(itemID)
        equipLoc = eqLoc
    end

    if equipLoc == "INVTYPE_TRINKET" then
        if IsItemCurrentlyEquipped(itemID, { 13, 14 }) then
            return nil, false
        end
        if sfui.highest and sfui.highest.CanPlayerUseItem then
            if not sfui.highest.CanPlayerUseItem(link, itemID, true) then
                return nil, false
            end
        end
        local ilvl = SafeGetItemLevel(link or itemID, baseIlvl)
        return {
            itemID              = itemID,
            link                = link or ("item:" .. tostring(itemID)),
            name                = LowerText(name),
            quality             = quality or 1,
            ilvl                = ilvl,
            reqLevel            = exactReq,
            icon                = icon or 134400,
            slotID              = 13,
            slotKey             = "trinket",
            isUnrated           = true,
            pctGain             = nil,
            scoreDelta          = 0,
            ilvlDelta           = 0,
            requiresHigherLevel = exactReq > ctx.playerLevel,
            roleLabel           = ctx.roleLabel,
            sources             = cand and cand.sources or {},
        }, false
    end

    if not (sfui.gear and sfui.gear.EvaluateItemUpgrade) then
        return nil, false
    end

    local res
    if ctx.isNonActiveRole and sfui.gear.EvaluateItemUpgradeForRole then
        res = sfui.gear.EvaluateItemUpgradeForRole(itemID, ctx.roleLabel, true, true)
    else
        local specArg = (ctx.activeSpecID and ctx.activeSpecID ~= 0) and ctx.activeSpecID or nil
        res = sfui.gear.EvaluateItemUpgrade(itemID, specArg, true)
    end
    if not res or not res.isUpgrade or (res.pctGain or 0) <= 0 or not res.slotID then
        return nil, false
    end

    local slotKey = SLOT_ID_TO_KEY[res.slotID]
    if not slotKey then return nil, false end

    local ilvl = SafeGetItemLevel(link or itemID, baseIlvl)
    return {
        itemID              = itemID,
        link                = link or ("item:" .. tostring(itemID)),
        name                = LowerText(name),
        quality             = quality or 1,
        ilvl                = ilvl,
        reqLevel            = exactReq,
        icon                = icon or 134400,
        slotID              = res.slotID,
        slotKey             = slotKey,
        isUnrated           = false,
        pctGain             = res.pctGain,
        scoreDelta          = res.scoreDelta or 0,
        ilvlDelta           = res.ilvlDelta or 0,
        requiresHigherLevel = res.requiresHigherLevel == true or (exactReq > ctx.playerLevel),
        roleLabel           = res.roleLabel or ctx.roleLabel,
        sources             = cand and cand.sources or {},
    }, false
end

function R.CompareItems(a, b)
    if (a.resistValue or 0) ~= (b.resistValue or 0) then
        return (a.resistValue or 0) > (b.resistValue or 0)
    end
    if a.requiresHigherLevel ~= b.requiresHigherLevel then
        return not a.requiresHigherLevel
    end
    if (a.ilvl or 0) ~= (b.ilvl or 0) then
        return (a.ilvl or 0) > (b.ilvl or 0)
    end
    if (a.quality or 0) ~= (b.quality or 0) then
        return (a.quality or 0) > (b.quality or 0)
    end
    return (a.itemID or 0) < (b.itemID or 0)
end

local function CompareUpgrades(a, b)
    if (a.isUnrated == true) ~= (b.isUnrated == true) then
        return not a.isUnrated
    end
    if a.isUnrated and b.isUnrated then
        return CompareTrinkets(a, b)
    end
    if math.abs((a.pctGain or 0) - (b.pctGain or 0)) > 0.05 then
        return (a.pctGain or 0) > (b.pctGain or 0)
    end
    if a.requiresHigherLevel ~= b.requiresHigherLevel then
        return not a.requiresHigherLevel
    end
    if (a.ilvl or 0) ~= (b.ilvl or 0) then
        return (a.ilvl or 0) > (b.ilvl or 0)
    end
    return (a.itemID or 0) < (b.itemID or 0)
end

local function RebuildGroupedResults()
    local db = DB()
    local hidden = GetCharHidden()
    local showHidden = (db.showHidden == true)
    local isResistMode = (state.resistFilter ~= nil)
    local emptyTrinket = (not isResistMode) and HasEmptyTrinketSlot()

    local bySlot = {}
    local all = {}
    local bestBySlot = {}

    for _, def in ipairs(SLOT_DEFS) do
        if def.key ~= "all" then
            bySlot[def.key] = {}
        end
    end

    for _, entry in pairs(state.resultsByID or {}) do
        local isHidden = (hidden[entry.itemID] == true)
        if showHidden or not isHidden then
            entry.isHidden = isHidden
            local list = bySlot[entry.slotKey]
            if list then
                list[#list + 1] = entry
            end
            if isResistMode or not entry.isUnrated or emptyTrinket then
                all[#all + 1] = entry
            end
        end
    end

    if isResistMode then
        for k, list in pairs(bySlot) do
            table.sort(list, R.CompareItems)
            if list[1] then
                bestBySlot[k] = list[1]
            end
        end
        table.sort(all, R.CompareItems)
    else
        for k, list in pairs(bySlot) do
            if k == "trinket" then
                table.sort(list, CompareTrinkets)
            else
                table.sort(list, CompareUpgrades)
                if list[1] then
                    bestBySlot[k] = list[1]
                end
            end
        end
        table.sort(all, CompareUpgrades)
    end

    state.results.bySlot = bySlot
    state.results.all = all
    state.results.bestBySlot = bestBySlot
    state.renderDirtyRev = (state.renderDirtyRev or 0) + 1
end

local function RefreshUI() if I.RefreshUI then return I.RefreshUI() end end
local function UpdateStatusLabel() if I.UpdateStatusLabel then return I.UpdateStatusLabel() end end

local function DoesEquipLocMatchSlot(equipLoc, selectedSlot)
    if not selectedSlot or selectedSlot == "all" then
        return true
    end
    if not equipLoc then
        return false
    end
    if EQUIP_LOC_TO_SLOT_KEY[equipLoc] == selectedSlot then
        return true
    end
    if selectedSlot == "offhand" and equipLoc == "INVTYPE_WEAPON" then
        return true
    end
    return false
end

local function ComputeLoadPriority(itemID, equipLoc, itemIlvl, ctx, selectedSlot)
    local cand = state.candidates[itemID]
    local hasHighSrc = (cand and cand.hasDungeonOrQuest == true) or false
    local floorIlvl = (not state.resistFilter) and GetEquippedFloorForEquipLoc(equipLoc, ctx) or 0
    if (selectedSlot and selectedSlot ~= "all" and DoesEquipLocMatchSlot(equipLoc, selectedSlot))
        or floorIlvl == 0
        or (hasHighSrc and ((itemIlvl or 0) == 0 or itemIlvl >= floorIlvl))
    then
        return 1
    end
    if hasHighSrc then
        return 2
    end
    return 3
end

local function EnqueueActiveLoad(itemID, prio)
    if state.pendingLoadSet[itemID] then return end
    state.pendingLoadSet[itemID] = true
    state.pendingLoadCount = state.pendingLoadCount + 1
    local bucket = state.pendingBuckets[prio] or state.pendingBuckets[2]
    bucket[#bucket + 1] = itemID
    state.pendingLoadQueue[#state.pendingLoadQueue + 1] = itemID
end

local function QueueMissingItemLoad(itemID, equipLoc, itemIlvl, ctx)
    if state.pendingLoadSet[itemID] or state.deferredSet[itemID] then return end
    local cand = state.candidates[itemID]
    if not equipLoc then
        equipLoc = (cand and cand.equipLoc) or select(4, SafeGetItemInfoInstant(itemID))
    end
    local ilvl = (type(itemIlvl) == "number" and itemIlvl > 0 and itemIlvl) or (cand and cand.ilvl) or 0
    local selectedSlot = DB().selectedSlot or "all"
    local activeCtx = ctx or state.lastContext
    local prio = ComputeLoadPriority(itemID, equipLoc, ilvl, activeCtx, selectedSlot)

    if selectedSlot ~= "all" and not DoesEquipLocMatchSlot(equipLoc, selectedSlot) then
        local slotKey = (equipLoc and EQUIP_LOC_TO_SLOT_KEY[equipLoc]) or "other"
        local defBucket = state.deferredBySlot[slotKey]
        if not defBucket then
            defBucket = {}
            state.deferredBySlot[slotKey] = defBucket
        end
        defBucket[#defBucket + 1] = { itemID = itemID, prio = prio, equipLoc = equipLoc }
        state.deferredSet[itemID] = true
        return
    end

    EnqueueActiveLoad(itemID, prio)
end

local function EvaluateCandidateItem(itemID, ctx, minLvl, maxLvl, equipOnly)
    local entry, needsLoad = BuildUpgradeEntry(itemID, ctx, minLvl, maxLvl, equipOnly)
    if needsLoad then
        local cand = state.candidates[itemID]
        QueueMissingItemLoad(itemID, cand and cand.equipLoc, cand and cand.ilvl, ctx)
        return false
    end
    state.evaluatedInScan[itemID] = true
    state.resultsByID = state.resultsByID or {}
    if entry then
        state.resultsByID[itemID] = entry
        return true
    else
        state.resultsByID[itemID] = nil
        return false
    end
end

local function DrainOneLoadBatch(serial)
    if state.scanSerial ~= serial then
        return 0, false
    end
    if InCombatLockdown and InCombatLockdown() then
        return 0, state.pendingLoadCount > 0
    end

    local sent = 0
    for p = 1, 3 do
        local b = state.pendingBuckets[p]
        local cur = state.pendingCursors[p] or 1
        while b and cur <= #b and sent < CONST.LOAD_BATCH_SIZE do
            local id = b[cur]
            cur = cur + 1
            if state.pendingLoadSet[id] and not state.loadSentSet[id] then
                state.loadSentSet[id] = true
                if common and common.request_item_load then
                    common.request_item_load(id)
                elseif _G.C_Item and _G.C_Item.RequestLoadItemDataByID then
                    _G.C_Item.RequestLoadItemDataByID(id)
                end
                sent = sent + 1
            end
        end
        state.pendingCursors[p] = cur
        if sent >= CONST.LOAD_BATCH_SIZE then break end
    end

    local hasMore = false
    for p = 1, 3 do
        local b = state.pendingBuckets[p]
        local cur = state.pendingCursors[p] or 1
        while b and cur <= #b do
            local id = b[cur]
            if state.pendingLoadSet[id] and not state.loadSentSet[id] then
                hasMore = true
                break
            end
            cur = cur + 1
        end
        state.pendingCursors[p] = cur
        if hasMore then break end
    end

    state.lastPumpTime = (GetTime and GetTime()) or 0
    return sent, hasMore
end

local function SetItemHidden(itemID, hide)
    if not itemID then return end
    local hidden = GetCharHidden()
    if hide then
        hidden[itemID] = true
    else
        hidden[itemID] = nil
    end
    RebuildGroupedResults()
    if RefreshUI and IsPanelVisible() then
        RefreshUI()
    end
end

local function ClearAllHidden()
    local hidden = GetCharHidden()
    wipe(hidden)
    DB().showHidden = false
    RebuildGroupedResults()
    if RefreshUI and IsPanelVisible() then
        RefreshUI()
    end
end

local function PruneSourceFilterInPlace(kind)
    for itemID, cand in pairs(state.candidates or {}) do
        if cand and cand.sources then
            local kept = {}
            local hasDQ = false
            for _, src in ipairs(cand.sources) do
                if src.kind ~= kind then
                    kept[#kept + 1] = src
                    if src.kind == "dungeon" or src.kind == "rare" or src.kind == "quest" or src.kind == "crafted" then
                        hasDQ = true
                    end
                end
            end
            if #kept == 0 then
                state.candidates[itemID] = nil
                state.evaluatedInScan[itemID] = nil
            else
                cand.sources = kept
                if cand.sourceKinds then
                    cand.sourceKinds[kind] = nil
                end
                cand.hasDungeonOrQuest = hasDQ or nil
            end
        end
    end

    for itemID, entry in pairs(state.resultsByID or {}) do
        local cand = state.candidates[itemID]
        if cand then
            entry.sources = cand.sources
        else
            local kept = {}
            if entry and entry.sources then
                for _, src in ipairs(entry.sources) do
                    if src.kind ~= kind then
                        kept[#kept + 1] = src
                    end
                end
            end
            if #kept == 0 then
                state.resultsByID[itemID] = nil
            else
                entry.sources = kept
            end
        end
    end

    state.lastFilterSig = MakeFilterSig(DB())
    RebuildGroupedResults()
    if RefreshUI and IsPanelVisible() then
        RefreshUI()
    end
end

local function ScheduleUIRefresh()
    if state.refreshPending then return end
    state.refreshPending = true
    local flush = function()
        state.refreshPending = false
        RebuildGroupedResults()
        if RefreshUI and IsPanelVisible() then
            RefreshUI()
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.15, flush)
    else
        flush()
    end
end

local function PumpPendingItemLoads(serial)
    if state.scanSerial ~= serial or state.loadPumpActive then return end
    if state.pendingLoadCount == 0 then
        if not state.isScanning then
            state.loadDrainCompleted = true
        end
        return
    end

    state.loadPumpActive = true
    local function Step()
        if state.scanSerial ~= serial then
            state.loadPumpActive = false
            return
        end
        if InCombatLockdown and InCombatLockdown() then
            if C_Timer and C_Timer.After then
                C_Timer.After(0.5, Step)
            end
            return
        end

        local _, hasMore = DrainOneLoadBatch(serial)
        if hasMore and C_Timer and C_Timer.After then
            C_Timer.After(CONST.LOAD_BATCH_DELAY, Step)
        else
            state.loadPumpActive = false
            if not state.isScanning then
                state.loadDrainCompleted = true
                if state.pendingLoadCount > 0 and C_Timer and C_Timer.After then
                    C_Timer.After(CONST.LOAD_TIMEOUT_SEC, function()
                        if state.scanSerial == serial and state.pendingLoadCount > 0 and not state.isScanning then
                            wipe(state.pendingLoadSet)
                            state.pendingLoadCount = 0
                            state.scanPhase = "done"
                            if UpdateStatusLabel and IsPanelVisible() then
                                UpdateStatusLabel()
                            elseif RefreshUI and IsPanelVisible() then
                                RefreshUI()
                            end
                        end
                    end)
                end
            end
        end
    end
    Step()
end

local function PromoteSlotLoads(targetSlot)
    local promoted = false
    if not targetSlot or targetSlot == "all" then
        for sk, list in pairs(state.deferredBySlot) do
            for _, rec in ipairs(list) do
                state.deferredSet[rec.itemID] = nil
                if not state.pendingLoadSet[rec.itemID] and not state.evaluatedInScan[rec.itemID] then
                    EnqueueActiveLoad(rec.itemID, rec.prio)
                    promoted = true
                end
            end
            state.deferredBySlot[sk] = nil
        end
    else
        local list = state.deferredBySlot[targetSlot]
        if list then
            for _, rec in ipairs(list) do
                state.deferredSet[rec.itemID] = nil
                if not state.pendingLoadSet[rec.itemID] and not state.evaluatedInScan[rec.itemID] then
                    EnqueueActiveLoad(rec.itemID, 1)
                    promoted = true
                end
            end
            state.deferredBySlot[targetSlot] = nil
        end
        if targetSlot == "offhand" and state.deferredBySlot.mainhand then
            local keep = {}
            for _, rec in ipairs(state.deferredBySlot.mainhand) do
                if rec.equipLoc == "INVTYPE_WEAPON" then
                    state.deferredSet[rec.itemID] = nil
                    if not state.pendingLoadSet[rec.itemID] and not state.evaluatedInScan[rec.itemID] then
                        EnqueueActiveLoad(rec.itemID, 1)
                        promoted = true
                    end
                else
                    keep[#keep + 1] = rec
                end
            end
            state.deferredBySlot.mainhand = (#keep > 0) and keep or nil
        end
        for p = 2, 3 do
            local b = state.pendingBuckets[p]
            local cur = state.pendingCursors[p] or 1
            if b then
                for i = cur, #b do
                    local id = b[i]
                    if state.pendingLoadSet[id] and not state.loadSentSet[id] then
                        local cand = state.candidates[id]
                        local eqLoc = (cand and cand.equipLoc) or select(4, SafeGetItemInfoInstant(id))
                        if DoesEquipLocMatchSlot(eqLoc, targetSlot) then
                            state.pendingBuckets[1][#state.pendingBuckets[1] + 1] = id
                            promoted = true
                        end
                    end
                end
            end
        end
    end

    if promoted then
        state.loadDrainCompleted = false
        if state.isScanning then
            DrainOneLoadBatch(state.scanSerial)
        else
            state.scanPhase = "loading"
            PumpPendingItemLoads(state.scanSerial)
        end
    end
end

-- ─── Coroutine Driver for Time-Sliced Scan & Pipelined Loads ──────────────────
local driverActive = false
local function StopScanDriver()
    if not driverActive then return end
    driverActive = false
    if sfui.events and sfui.events.UnregisterUpdate then
        sfui.events.UnregisterUpdate("SfuiUpgradesScan")
    elseif ui.driver then
        ui.driver:Hide()
    end
end

local function OnDriverTick()
    local co = state.coroutine
    if not co or not IsPanelVisible() then
        StopScanDriver()
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    local ok, err = coroutine.resume(co)
    if not ok then
        state.coroutine = nil
        state.isScanning = false
        state.scanPhase = "error"
        StopScanDriver()
        if common and common.print and err then
            common.print("upgrades scan error: " .. LowerText(err))
        end
        return
    end
    if coroutine.status(co) == "dead" then
        state.coroutine = nil
        state.isScanning = false
        state.scanPhase = (state.pendingLoadCount > 0) and "loading" or "done"
        StopScanDriver()
        RebuildGroupedResults()
        if state.pendingLoadCount > 0 then
            PumpPendingItemLoads(state.scanSerial)
        end
        if RefreshUI and IsPanelVisible() then
            RefreshUI()
        end
    end
end

local function StartScanDriver()
    if driverActive then return end
    driverActive = true
    if sfui.events and sfui.events.RegisterUpdate then
        sfui.events.RegisterUpdate("SfuiUpgradesScan", 0, OnDriverTick)
        return
    end
    if not ui.driver then
        local drv = CreateFrame("Frame", nil, UIParent)
        drv:Hide()
        drv:SetScript("OnUpdate", OnDriverTick)
        ui.driver = drv
    end
    ui.driver:Show()
end

local function ProcessQuestieCandidate(
    itemID, equipLoc, itemReq, itemIlvl, qIdsPre, vIdsPre,
    ctx, minLvl, maxLvl, equipOnly, wantQuest, wantVendor, wantAH, maxCopper,
    djQuestSeen, questEvalCache, vendorEvalCache, ItemDB, itemClassID, itemSubClassID
)
    local isResistMode = (state.resistFilter ~= nil)
    local anyArmor = (state.resistAnyArmor == true)
    local maxCap = (_G.GetMaxPlayerLevel and _G.GetMaxPlayerLevel()) or 60
    local reqOK = true
    if itemReq > 0 then
        if itemReq > maxLvl or (not isResistMode and itemReq < (minLvl - 3)) then
            reqOK = false
        elseif equipOnly and itemReq > ctx.playerLevel then
            reqOK = false
        end
    elseif itemIlvl > 0 then
        local maxIlvlBound = (isResistMode and maxLvl >= maxCap) and (maxLvl + 35) or (maxLvl + 14)
        if (not isResistMode and itemIlvl < (minLvl - 8)) or itemIlvl > maxIlvlBound then
            reqOK = false
        end
    end
    if not reqOK then
        return false
    end

    if isResistMode then
        if not itemClassID then
            local _, _, _, eqLoc, _, cID, scID = SafeGetItemInfoInstant(itemID)
            equipLoc = equipLoc or eqLoc
            itemClassID, itemSubClassID = cID, scID
        end
        if not R.MatchesArmorRule(equipLoc, itemClassID, itemSubClassID, itemReq, ctx, maxLvl, equipOnly, anyArmor) then
            return false
        end
    elseif IsBelowEquippedIlvlFloor(equipLoc, itemIlvl, ctx) then
        return false
    end
    if IsPreLoadQualityRejected(itemID, ctx, false) then
        return false
    end

    local added = false
    if wantQuest then
        local qIds = qIdsPre or (ItemDB.questRewards and ItemDB.questRewards(itemID))
        if type(qIds) == "table" then
            for _, qID in ipairs(qIds) do
                if not djQuestSeen[qID] then
                    local qSrc = EvaluateQuestieQuest(qID, ctx, equipOnly, minLvl, maxLvl, questEvalCache)
                    if qSrc and AddCandidateSource(state.candidates, state.sourceDedup, itemID, qSrc, equipLoc, itemIlvl) then
                        added = true
                    end
                end
            end
        end
    end

    if wantVendor then
        local vendorLvlOK = (itemReq > 0 and itemReq >= minLvl and itemReq <= maxLvl)
            or (itemReq == 0 and ((isResistMode and (itemIlvl == 0 or maxLvl >= maxCap or itemIlvl <= (maxLvl + 14)))
                or (not isResistMode and itemIlvl >= minLvl and itemIlvl <= (maxLvl + 5))))
        if vendorLvlOK then
            local vIds = vIdsPre or (ItemDB.vendors and ItemDB.vendors(itemID))
            if type(vIds) == "table" then
                for _, npcID in ipairs(vIds) do
                    local vSrc = EvaluateQuestieVendor(npcID, ctx, vendorEvalCache)
                    if vSrc and AddCandidateSource(state.candidates, state.sourceDedup, itemID, vSrc, equipLoc, itemIlvl) then
                        added = true
                    end
                end
            end
        end
    end

    if wantAH and not IsPreLoadQualityRejected(itemID, ctx, not isResistMode) then
        local buyout = GetTSMBuyoutCopper(itemID)
        if buyout and (maxCopper == 0 or buyout <= maxCopper) then
            if AddCandidateSource(state.candidates, state.sourceDedup, itemID, {
                    kind   = "ah",
                    buyout = buyout,
                }, equipLoc, itemIlvl) then
                added = true
            end
        end
    end

    if added and not state.evaluatedInScan[itemID] and not state.pendingLoadSet[itemID] and not state.deferredSet[itemID] then
        return EvaluateCandidateItem(itemID, ctx, minLvl, maxLvl, equipOnly)
    end
    return false
end

local function RunCraftedPass(serial, ctx, db, minLvl, maxLvl, equipOnly, yieldState)
    if not R.IsCraftedEnabled(db) then return end
    local rec = sfui.recipes_camelot
    local outputs = rec and rec.outputs
    if type(outputs) ~= "table" then return end

    local ItemDB = _G.ItemDB
    local isResistMode = (state.resistFilter ~= nil)
    local anyArmor = (state.resistAnyArmor == true)
    state.scanPhase = "scanning"

    for itemID, spellID in pairs(outputs) do
        if state.scanSerial ~= serial then return end
        yieldState.processedInSlice = yieldState.processedInSlice + 1

        if R.TryAddCrafted(
                itemID, spellID, ctx, minLvl, maxLvl, equipOnly, ItemDB, isResistMode, anyArmor, state.candidates, state.sourceDedup
            ) then
            if not state.evaluatedInScan[itemID] and not state.pendingLoadSet[itemID] and not state.deferredSet[itemID] then
                if EvaluateCandidateItem(itemID, ctx, minLvl, maxLvl, equipOnly) then
                    yieldState.batchHits = yieldState.batchHits + 1
                end
            end
        end

        if yieldState.maybeYield() then
            return
        end
    end
end

local function RunCraftedAHPass(serial, ctx, db, minLvl, maxLvl, equipOnly, yieldState)
    if not (db.sources.ah == true and HasTSM()) then return end
    local rec = sfui.recipes_camelot
    local outputs = rec and rec.outputs
    if type(outputs) ~= "table" then return end

    local ItemDB = _G.ItemDB
    local maxCopper = (db.ahMaxGold and db.ahMaxGold > 0) and (db.ahMaxGold * 10000) or 0
    state.scanPhase = "scanning"

    for itemID, spellID in pairs(outputs) do
        if state.scanSerial ~= serial then return end
        yieldState.processedInSlice = yieldState.processedInSlice + 1

        if TryAddCraftedAHCandidate(
                itemID, spellID, ctx, minLvl, maxLvl, equipOnly, ItemDB, maxCopper, state.candidates, state.sourceDedup
            ) then
            if not state.evaluatedInScan[itemID] and not state.pendingLoadSet[itemID] and not state.deferredSet[itemID] then
                if EvaluateCandidateItem(itemID, ctx, minLvl, maxLvl, equipOnly) then
                    yieldState.batchHits = yieldState.batchHits + 1
                end
            end
        end

        if yieldState.maybeYield() then
            return
        end
    end
end

local function BuildRareCandidates(ctx, db, minLvl, maxLvl, equipOnly, candidates, dedupMap)
    if not (db.sources and db.sources.rare == true) then return end
    if not (sfui.rares and sfui.rares.loot and sfui.rares.loot.GetItemIndex and sfui.rares_data) then return end

    local itemIndex = sfui.rares.loot.GetItemIndex()
    if type(itemIndex) ~= "table" then return end

    local ItemDB       = _G.ItemDB
    local hasItemIlvl  = (type(ItemDB) == "table" and type(ItemDB.itemLevel) == "function")
    local maxCap       = (_G.GetMaxPlayerLevel and _G.GetMaxPlayerLevel()) or 60
    local bossMaxLvl   = equipOnly and math.min(maxCap, ctx.playerLevel + 5) or maxLvl
    local isResistMode = (state.resistFilter ~= nil)
    local anyArmor     = (state.resistAnyArmor == true)

    for itemID, srcList in pairs(itemIndex) do
        local canWear, equipLoc, cID, scID = CanClassWearInstant(itemID, ctx.classFile, ctx.activeSpecID)
        if canWear and not IsPreLoadQualityRejected(itemID, ctx, false) then
            local armorOK = (not isResistMode) or
                R.MatchesArmorRule(equipLoc, cID, scID, nil, ctx, maxLvl, equipOnly, anyArmor)
            if armorOK then
                local itemIlvl = hasItemIlvl and (ItemDB.itemLevel(itemID) or 0) or 0
                if isResistMode or not IsBelowEquippedIlvlFloor(equipLoc, itemIlvl, ctx) then
                    for _, s in ipairs(srcList) do
                        local lvl = tonumber(s.level)
                        if lvl == nil or (lvl >= (minLvl - 3) and lvl <= (bossMaxLvl + 3)) then
                            local zName = (s.mapID and sfui.rares.GetZoneInfo and sfui.rares.GetZoneInfo(s.mapID)) or nil
                            AddCandidateSource(candidates, dedupMap, itemID, {
                                kind      = "rare",
                                rareKind  = s.kind,
                                sourceID  = s.id,
                                rareName  = s.name,
                                zoneName  = zName,
                                mapID     = s.mapID,
                                rareLevel = lvl,
                                isElite   = s.isElite,
                                dropRate  = (s.pct and s.pct > 0) and s.pct or nil,
                                coords    = (s.mapID and s.x and s.y) and { mapID = s.mapID, x = s.x, y = s.y } or nil,
                            }, equipLoc, itemIlvl)
                        end
                    end
                end
            end
        end
    end
end

local function RunQuestiePass(serial, ctx, db, minLvl, maxLvl, equipOnly, djQuestSeen, yieldState)
    local ItemDB = _G.ItemDB
    local allIds = ItemDB.GetAllIds()
    if type(allIds) ~= "table" or #allIds == 0 then return end

    local wantQuest       = db.sources.quest == true
    local wantVendor      = db.sources.vendor == true
    local wantAH          = (db.sources.ah == true) and HasTSM()
    local maxCopper       = (db.ahMaxGold and db.ahMaxGold > 0) and (db.ahMaxGold * 10000) or 0
    local questEvalCache  = {}
    local vendorEvalCache = {}

    local useIndex        = IsSessionIndexValid(ItemDB, allIds, ctx)
    if useIndex then
        local idxList = wantAH and sessionIndex.wearable or sessionIndex.sourced
        state.scanTotal = #idxList
        state.scanProgress = 0
        state.scanPhase = "scanning"

        for i = 1, #idxList do
            if state.scanSerial ~= serial then return end
            local rec = idxList[i]
            state.scanProgress = i
            yieldState.processedInSlice = yieldState.processedInSlice + 1

            if ProcessQuestieCandidate(
                    rec.id, rec.equipLoc, rec.req, rec.ilvl, nil, nil,
                    ctx, minLvl, maxLvl, equipOnly, wantQuest and rec.hasQ, wantVendor and rec.hasV, wantAH, maxCopper,
                    djQuestSeen, questEvalCache, vendorEvalCache, ItemDB, rec.classID, rec.subClassID
                ) then
                yieldState.batchHits = yieldState.batchHits + 1
            end

            if i < #idxList and yieldState.maybeYield() then
                return
            end
        end
        return
    end

    local buildingWearable = {}
    local buildingSourced  = {}
    state.scanTotal        = #allIds
    state.scanProgress     = 0
    state.scanPhase        = "scanning"

    for i = 1, #allIds do
        if state.scanSerial ~= serial then return end
        local itemID = allIds[i]
        state.scanProgress = i
        yieldState.processedInSlice = yieldState.processedInSlice + 1

        local canWear, equipLoc, itemClassID, itemSubClassID = CanClassWearInstant(itemID, ctx.classFile,
            ctx.activeSpecID)
        if canWear then
            local itemReq = (ItemDB.requiredLevel and ItemDB.requiredLevel(itemID)) or 0
            local itemIlvl = (ItemDB.itemLevel and ItemDB.itemLevel(itemID)) or 0
            local qIds = ItemDB.questRewards and ItemDB.questRewards(itemID)
            local vIds = ItemDB.vendors and ItemDB.vendors(itemID)
            local hasQ = type(qIds) == "table" and #qIds > 0
            local hasV = type(vIds) == "table" and #vIds > 0
            local rec = {
                id         = itemID,
                equipLoc   = equipLoc,
                classID    = itemClassID,
                subClassID = itemSubClassID,
                req        = itemReq,
                ilvl       = itemIlvl,
                hasQ       = hasQ,
                hasV       = hasV,
            }
            buildingWearable[#buildingWearable + 1] = rec
            if hasQ or hasV then
                buildingSourced[#buildingSourced + 1] = rec
            end

            if ProcessQuestieCandidate(
                    itemID, equipLoc, itemReq, itemIlvl, qIds, vIds,
                    ctx, minLvl, maxLvl, equipOnly, wantQuest and hasQ, wantVendor and hasV, wantAH, maxCopper,
                    djQuestSeen, questEvalCache, vendorEvalCache, ItemDB, itemClassID, itemSubClassID
                ) then
                yieldState.batchHits = yieldState.batchHits + 1
            end
        end

        if i < #allIds and yieldState.maybeYield() then
            return
        end
    end

    if state.scanSerial == serial then
        sessionIndex.valid       = true
        sessionIndex.itemDBRef   = ItemDB
        sessionIndex.allIdsCount = #allIds
        sessionIndex.classFile   = ctx.classFile
        sessionIndex.specID      = ctx.activeSpecID
        sessionIndex.wearable    = buildingWearable
        sessionIndex.sourced     = buildingSourced
    end
end

local QueueCombatDirtyScan

local function StartScan(force)
    if InCombatLockdown and InCombatLockdown() then
        state.isDirty = true
        QueueCombatDirtyScan()
        if RefreshUI and IsPanelVisible() then
            RefreshUI()
        end
        return
    end

    local db = DB()
    local ctx = GetPlayerContext()
    local filterSig = MakeFilterSig(db)

    if not force and not state.isDirty and state.lastContextSig == ctx.contextSig and state.lastFilterSig == filterSig then
        if RefreshUI and IsPanelVisible() then
            RefreshUI()
        end
        return
    end

    state.scanSerial = state.scanSerial + 1
    local serial = state.scanSerial

    state.isDirty = false
    state.lastContextSig = ctx.contextSig
    state.lastFilterSig = filterSig
    state.lastContext = ctx

    local minLvl, maxLvl, equipOnly = GetLevelWindow(db, ctx.playerLevel)
    if state.resistFilter ~= nil then
        minLvl = 1
        ctx.equippedResistBySlot = R.BuildEquippedResistBySlot(ctx, state.resistFilter)
    end
    state.lastMinLvl = minLvl
    state.lastMaxLvl = maxLvl
    state.lastEquipOnly = equipOnly

    wipe(state.candidates)
    wipe(state.sourceDedup)
    wipe(state.evaluatedInScan)
    state.resultsByID = state.resultsByID or {}
    wipe(state.resultsByID)
    wipe(state.pendingLoadQueue)
    wipe(state.pendingLoadSet)
    state.pendingLoadCount = 0
    if state.pendingBuckets then
        wipe(state.pendingBuckets[1])
        wipe(state.pendingBuckets[2])
        wipe(state.pendingBuckets[3])
    else
        state.pendingBuckets = { {}, {}, {} }
    end
    if state.pendingCursors then
        state.pendingCursors[1] = 1
        state.pendingCursors[2] = 1
        state.pendingCursors[3] = 1
    else
        state.pendingCursors = { 1, 1, 1 }
    end
    wipe(state.loadSentSet)
    state.lastPumpTime = 0
    wipe(state.deferredBySlot)
    wipe(state.deferredSet)
    state.loadDrainCompleted = false
    state.loadPumpActive = false
    state.coroutine = nil
    state.results = { bySlot = {}, all = {}, bestBySlot = {} }

    local djQuestSeen = {}
    BuildDungeonCandidates(ctx, db, minLvl, maxLvl, equipOnly, state.candidates, state.sourceDedup, djQuestSeen)
    BuildRareCandidates(ctx, db, minLvl, maxLvl, equipOnly, state.candidates, state.sourceDedup)

    local stageAIds = {}
    local selectedSlot = db.selectedSlot or "all"
    if selectedSlot ~= "all" then
        local tailIds = {}
        for itemID, cand in pairs(state.candidates) do
            if DoesEquipLocMatchSlot(cand.equipLoc, selectedSlot) then
                stageAIds[#stageAIds + 1] = itemID
            else
                tailIds[#tailIds + 1] = itemID
            end
        end
        for _, itemID in ipairs(tailIds) do
            stageAIds[#stageAIds + 1] = itemID
        end
    else
        for itemID in pairs(state.candidates) do
            stageAIds[#stageAIds + 1] = itemID
        end
    end

    local syncStart = debugprofilestop and debugprofilestop() or 0
    local stageACursor = 1
    while stageACursor <= #stageAIds and stageACursor <= CONST.STAGE_A_SYNC_LIMIT do
        if debugprofilestop and stageACursor > 1 and (debugprofilestop() - syncStart) >= CONST.SCAN_BUDGET_MS then
            break
        end
        EvaluateCandidateItem(stageAIds[stageACursor], ctx, minLvl, maxLvl, equipOnly)
        stageACursor = stageACursor + 1
    end
    RebuildGroupedResults()

    if state.pendingLoadCount > 0 then
        DrainOneLoadBatch(serial)
    end

    local needStageACo = stageACursor <= #stageAIds
    local needCraftedCo = R.IsCraftedEnabled(db)
        and (sfui.recipes_camelot ~= nil) and (type(sfui.recipes_camelot.outputs) == "table")
    local needCraftedAHCo = (db.sources.ah == true) and HasTSM()
        and (sfui.recipes_camelot ~= nil) and (type(sfui.recipes_camelot.outputs) == "table")
    local needQuestieCo = HasQuestieDB() and (db.sources.quest or db.sources.vendor or (db.sources.ah and HasTSM()))

    local visible = IsPanelVisible()
    if needStageACo or needCraftedCo or needCraftedAHCo or needQuestieCo then
        state.isScanning = true
        state.scanPhase = "scanning"
        state.scanTotal = #stageAIds
        state.scanProgress = math.min(stageACursor - 1, #stageAIds)
        state.coroutine = coroutine.create(function()
            local yieldState = {
                sliceStart       = debugprofilestop and debugprofilestop() or 0,
                processedInSlice = 0,
                batchHits        = 0,
                lastUiTick       = (GetTime and GetTime()) or 0,
                lastStatusTick   = (GetTime and GetTime()) or 0,
            }
            yieldState.maybeYield = function()
                local shouldYield = false
                if debugprofilestop then
                    if (debugprofilestop() - yieldState.sliceStart) >= CONST.SCAN_BUDGET_MS then
                        shouldYield = true
                    end
                elseif yieldState.processedInSlice >= CONST.SCAN_FALLBACK_STEP then
                    shouldYield = true
                end
                if not shouldYield then
                    return false
                end

                local now = (GetTime and GetTime()) or 0
                if state.pendingLoadCount > 0 and (now - state.lastPumpTime) >= CONST.LOAD_BATCH_DELAY then
                    DrainOneLoadBatch(serial)
                end

                if IsPanelVisible() then
                    if yieldState.batchHits > 0 and (now - yieldState.lastUiTick) >= 0.15 then
                        yieldState.batchHits = 0
                        yieldState.lastUiTick = now
                        yieldState.lastStatusTick = now
                        RebuildGroupedResults()
                        if RefreshUI then RefreshUI() end
                    elseif (now - yieldState.lastStatusTick) >= 0.10 then
                        yieldState.lastStatusTick = now
                        if UpdateStatusLabel then UpdateStatusLabel() end
                    end
                elseif yieldState.batchHits > 0 then
                    yieldState.batchHits = 0
                    RebuildGroupedResults()
                end

                coroutine.yield()
                if state.scanSerial ~= serial then return true end
                yieldState.sliceStart = debugprofilestop and debugprofilestop() or 0
                yieldState.processedInSlice = 0
                return false
            end

            for idx = stageACursor, #stageAIds do
                if state.scanSerial ~= serial then return end
                local itemID = stageAIds[idx]
                state.scanProgress = idx
                yieldState.processedInSlice = yieldState.processedInSlice + 1
                if not state.evaluatedInScan[itemID] and not state.pendingLoadSet[itemID] and not state.deferredSet[itemID] then
                    if EvaluateCandidateItem(itemID, ctx, minLvl, maxLvl, equipOnly) then
                        yieldState.batchHits = yieldState.batchHits + 1
                    end
                end
                if (idx < #stageAIds or needCraftedCo or needCraftedAHCo or needQuestieCo) and yieldState.maybeYield() then
                    return
                end
            end

            if needCraftedCo then
                RunCraftedPass(serial, ctx, db, minLvl, maxLvl, equipOnly, yieldState)
                if state.scanSerial ~= serial then return end
            end

            if needCraftedAHCo then
                RunCraftedAHPass(serial, ctx, db, minLvl, maxLvl, equipOnly, yieldState)
                if state.scanSerial ~= serial then return end
            end

            if needQuestieCo then
                RunQuestiePass(serial, ctx, db, minLvl, maxLvl, equipOnly, djQuestSeen, yieldState)
            end
        end)
        if visible then
            StartScanDriver()
        end
    else
        state.isScanning = false
        state.scanPhase = (state.pendingLoadCount > 0) and "loading" or "done"
        if state.pendingLoadCount > 0 then
            PumpPendingItemLoads(serial)
        end
    end

    if RefreshUI and visible then
        RefreshUI()
    end
end

local function FlushCombatDirtyScan()
    if state.isDirty and IsPanelVisible() then
        StartScan(false)
    end
end

QueueCombatDirtyScan = function()
    if InCombatLockdown and InCombatLockdown() and sfui.safety and sfui.safety.DeferOutOfCombat then
        sfui.safety.DeferOutOfCombat("upgrades_dirty_scan", sfui.safety.OOC_P2, FlushCombatDirtyScan)
    end
end

-- ─── Formatting & Source Actions ──────────────────────────────────────────────
local function FormatPct(pct)
    if not pct then return "" end
    if pct >= 10 then
        return string.format("+%d%%", math.floor(pct + 0.5))
    end
    return string.format("+%.1f%%", pct)
end

local function FormatSourceSummary(src)
    if not src then return "" end
    if src.kind == "dungeon" then
        local text = "dungeon · " .. tostring(src.dungeonName or "?") .. " · " .. tostring(src.bossName or "boss")
        if src.dropRate and src.dropRate > 0 then
            text = text .. string.format(" (%d%%)", src.dropRate)
        end
        return text
    elseif src.kind == "rare" then
        local prefix = (src.rareKind == "treasure" and "treasure")
            or (src.isElite and "rare elite")
            or "rare"
        local text = prefix .. " · " .. tostring(src.rareName or "rare")
        if src.zoneName and src.zoneName ~= "" then
            text = text .. " · " .. tostring(src.zoneName)
        end
        if src.dropRate and src.dropRate > 0 then
            text = text .. string.format(" (%.1f%%)", src.dropRate)
        end
        return text
    elseif src.kind == "quest" then
        local text = "quest · " .. tostring(src.questName or "?")
        if src.questLevel and src.questLevel > 0 then
            text = text .. " · lvl " .. tostring(src.questLevel)
        end
        if src.fromDJ and src.dungeonName and src.dungeonName ~= "" then
            text = text .. " (" .. src.dungeonName .. ")"
        elseif src.zoneName and src.zoneName ~= "" then
            text = text .. " (" .. src.zoneName .. ")"
        end
        if src.hasPrereq then
            text = text .. " · chain"
        end
        return text
    elseif src.kind == "vendor" then
        local text = "vendor · " .. tostring(src.npcName or "vendor")
        if src.zoneName and src.zoneName ~= "" then
            text = text .. " · " .. src.zoneName
        end
        return text
    elseif src.kind == "crafted" then
        local text = "crafted · " .. tostring(src.profession or "recipe")
        if src.minSkill and src.minSkill > 0 then
            text = text .. " (" .. tostring(src.minSkill) .. ")"
        end
        if src.buyout and src.buyout > 0 then
            text = text .. " · ah " .. FormatCopperShort(src.buyout)
        end
        return text
    elseif src.kind == "ah" then
        local text = "ah · " .. FormatCopperShort(src.buyout)
        if src.isCrafted then
            text = text .. " · crafted"
        end
        return text
    end
    return LowerText(src.kind or "")
end

local function CanRunAction(src)
    if not src then return false, nil end
    if src.kind == "dungeon" and sfui.dungeonjournal and (sfui.dungeonjournal.OpenToBoss or sfui.dungeonjournal.SelectDungeon) then
        return true, "boss"
    end
    if src.kind == "rare" and sfui.rares and sfui.rares.browser and sfui.rares.browser.OpenTo then
        return true, "rare"
    end
    if src.kind == "quest" and src.fromDJ and sfui.dungeonjournal and (sfui.dungeonjournal.SelectQuest or sfui.dungeonjournal.OpenToQuest or sfui.dungeonjournal.SelectDungeon) then
        return true, "quest"
    end
    if (src.kind == "crafted" or (src.kind == "ah" and src.isCrafted))
        and src.spellID and sfui.recipes and sfui.recipes.OpenBrowserToRecipe
    then
        return true, "recipe"
    end
    local wp = src.coords or src.entrance
    if wp and wp.mapID and wp.x and wp.y and sfui.map and sfui.map.SetUserWaypoint then
        return true, "way"
    end
    return false, nil
end

local function ExecuteSourceAction(src, mouseButton)
    if not src then return false end
    local wp = src.coords or src.entrance
    if mouseButton == "RightButton" then
        if wp and wp.mapID and wp.x and wp.y and sfui.map and sfui.map.SetUserWaypoint then
            local lbl = (src.kind == "dungeon" and (src.dungeonName or src.bossName))
                or src.rareName or src.questName or src.npcName or "upgrade"
            sfui.map.SetUserWaypoint(wp.mapID, wp.x, wp.y, LowerText(lbl))
            return true
        end
        return false
    end

    if src.kind == "dungeon" and sfui.dungeonjournal then
        if sfui.dungeonjournal.OpenToBoss and src.bossName and src.dungeonID then
            if sfui.dungeonjournal.OpenToBoss(src.bossName, src.dungeonID) then
                return true
            end
        end
        if sfui.dungeonjournal.SelectDungeon and src.dungeonID then
            sfui.dungeonjournal.SelectDungeon(src.dungeonID, "bosses", true)
            return true
        end
    elseif src.kind == "rare" and sfui.rares and sfui.rares.browser and sfui.rares.browser.OpenTo then
        sfui.rares.browser.OpenTo(src.rareKind, src.sourceID, src.mapID)
        return true
    elseif src.kind == "quest" and src.fromDJ and sfui.dungeonjournal then
        if sfui.dungeonjournal.SelectQuest and src.questID and sfui.dungeonjournal.SelectQuest(src.dungeonID, src.questID) then
            return true
        elseif sfui.dungeonjournal.OpenToQuest and src.questID then
            sfui.dungeonjournal.OpenToQuest(src.questID)
            return true
        elseif sfui.dungeonjournal.SelectDungeon and src.dungeonID then
            sfui.dungeonjournal.SelectDungeon(src.dungeonID, "quests", true)
            return true
        end
    elseif (src.kind == "crafted" or (src.kind == "ah" and src.isCrafted))
        and src.spellID and sfui.recipes and sfui.recipes.OpenBrowserToRecipe
    then
        sfui.recipes.OpenBrowserToRecipe(src.spellID)
        return true
    end

    if wp and wp.mapID and wp.x and wp.y and sfui.map and sfui.map.SetUserWaypoint then
        local lbl = src.questName or src.npcName or src.dungeonName or "upgrade"
        sfui.map.SetUserWaypoint(wp.mapID, wp.x, wp.y, LowerText(lbl))
        return true
    end
    return false
end


I.state                    = state
I.sessionIndex             = sessionIndex
I.ui                       = ui
I.IsPanelVisible           = IsPanelVisible
I.ClearSessionIndex        = ClearSessionIndex
I.BitHas                   = BitHas
I.HasQuestieDB             = HasQuestieDB
I.HasTSM                   = HasTSM
I.GetTSMBuyoutCopper       = GetTSMBuyoutCopper
I.FormatCopperShort        = FormatCopperShort
I.SafeGetItemInfo          = SafeGetItemInfo
I.SafeGetItemLevel         = SafeGetItemLevel
I.GetTooltip               = GetTooltip
I.HideTooltip              = HideTooltip
I.SetSquareIconCoords      = SetSquareIconCoords
I.NormalizeCoords          = NormalizeCoords
I.CanClassWearInstant      = CanClassWearInstant
I.GetLevelWindow           = GetLevelWindow
I.GetPlayerContext         = GetPlayerContext
I.BuildDungeonCandidates   = BuildDungeonCandidates
I.BuildCraftedAHCandidates = BuildCraftedAHCandidates
I.EvaluateQuestieQuest     = EvaluateQuestieQuest
I.EvaluateQuestieVendor    = EvaluateQuestieVendor
I.EvaluateCandidateItem    = EvaluateCandidateItem
I.RebuildGroupedResults    = RebuildGroupedResults
I.SetItemHidden            = SetItemHidden
I.ClearAllHidden           = ClearAllHidden
I.PruneSourceFilterInPlace = PruneSourceFilterInPlace
I.ScheduleUIRefresh        = ScheduleUIRefresh
I.PromoteSlotLoads         = PromoteSlotLoads
I.DrainOneLoadBatch        = DrainOneLoadBatch
I.StartScanDriver          = StartScanDriver
I.StartScan                = StartScan
I.QueueCombatDirtyScan     = QueueCombatDirtyScan
I.FormatPct                = FormatPct
I.FormatSourceSummary      = FormatSourceSummary
I.CanRunAction             = CanRunAction
I.ExecuteSourceAction      = ExecuteSourceAction
I.HasEmptyTrinketSlot      = HasEmptyTrinketSlot
I.IsBelowEquippedIlvlFloor = IsBelowEquippedIlvlFloor
