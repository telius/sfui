local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}

-- Static filter definitions, slot maps, and lookup tables for frames/gear/upgrades.lua.
local ipairs = ipairs

local D = {}
sfui.upgrades_data = D

D.LEVEL_FILTER_OPTIONS = {
    { value = "all_equippable", text = "all equippable",        below = nil, above = 0,  equippableOnly = true  },
    { value = "equippable_20",  text = "equippable (-20 lvls)", below = 20,  above = 0,  equippableOnly = true  },
    { value = "range_20_4",     text = "lvl -20 to +4",         below = 20,  above = 4,  equippableOnly = false },
    { value = "range_10_6",     text = "lvl -10 to +6",         below = 10,  above = 6,  equippableOnly = false },
    { value = "range_5_4",      text = "lvl -5 to +4",          below = 5,   above = 4,  equippableOnly = false },
    { value = "range_20_10",    text = "lvl -20 to +10",        below = 20,  above = 10, equippableOnly = false },
}

D.LEVEL_FILTER_BY_ID = {}
for _, opt in ipairs(D.LEVEL_FILTER_OPTIONS) do
    D.LEVEL_FILTER_BY_ID[opt.value] = opt
end

D.AH_GOLD_CAP_OPTIONS = {
    { value = 0,    text = "ah: any gold"  },
    { value = 10,   text = "ah: <= 10g"    },
    { value = 50,   text = "ah: <= 50g"    },
    { value = 100,  text = "ah: <= 100g"   },
    { value = 250,  text = "ah: <= 250g"   },
    { value = 500,  text = "ah: <= 500g"   },
    { value = 1000, text = "ah: <= 1000g"  },
}

D.AH_GOLD_CAP_BY_VAL = {}
for _, opt in ipairs(D.AH_GOLD_CAP_OPTIONS) do
    D.AH_GOLD_CAP_BY_VAL[opt.value] = opt
end

D.CONST = {
    FRAME_W                = 760,
    FRAME_H                = 540,
    RAIL_W                 = 200,
    SLOT_BTN_H             = 24,
    SLOT_BTN_GAP           = 1,
    ROW_H                  = 46,
    ROW_GAP                = 2,
    SCAN_BUDGET_MS         = 3.5,
    SCAN_FALLBACK_STEP     = 120,
    STAGE_A_SYNC_LIMIT     = 40,
    LOAD_BATCH_SIZE        = 40,
    LOAD_BATCH_DELAY       = 0.05,
    LOAD_TIMEOUT_SEC       = 4.0,
    ARMOR_ILVL_MARGIN      = 12,
    WEAPON_ACC_ILVL_MARGIN = 16,
}

D.SLOT_DEFS = {
    { key = "all",      label = "all slots", slotIDs = nil },
    { key = "head",     label = "head",      slotIDs = { 1 } },
    { key = "neck",     label = "neck",      slotIDs = { 2 } },
    { key = "shoulder", label = "shoulder",  slotIDs = { 3 } },
    { key = "back",     label = "back",      slotIDs = { 15 } },
    { key = "chest",    label = "chest",     slotIDs = { 5 } },
    { key = "wrist",    label = "wrist",     slotIDs = { 9 } },
    { key = "hands",    label = "hands",     slotIDs = { 10 } },
    { key = "waist",    label = "waist",     slotIDs = { 6 } },
    { key = "legs",     label = "legs",      slotIDs = { 7 } },
    { key = "feet",     label = "feet",      slotIDs = { 8 } },
    { key = "finger",   label = "finger",    slotIDs = { 11, 12 } },
    { key = "trinket",  label = "trinket",   slotIDs = { 13, 14 } },
    { key = "mainhand", label = "main hand", slotIDs = { 16 } },
    { key = "offhand",  label = "off hand",  slotIDs = { 17 } },
    { key = "ranged",   label = "ranged",    slotIDs = { 18 } },
}

D.SLOT_ID_TO_KEY = {}
D.SLOT_KEY_TO_DEF = {}
for _, def in ipairs(D.SLOT_DEFS) do
    D.SLOT_KEY_TO_DEF[def.key] = def
    if def.slotIDs then
        for _, sID in ipairs(def.slotIDs) do
            D.SLOT_ID_TO_KEY[sID] = def.key
        end
    end
end

D.EQUIP_LOC_VALID = {
    INVTYPE_HEAD           = true,
    INVTYPE_NECK           = true,
    INVTYPE_SHOULDER       = true,
    INVTYPE_CLOAK          = true,
    INVTYPE_CHEST          = true,
    INVTYPE_ROBE           = true,
    INVTYPE_WRIST          = true,
    INVTYPE_HAND           = true,
    INVTYPE_WAIST          = true,
    INVTYPE_LEGS           = true,
    INVTYPE_FEET           = true,
    INVTYPE_FINGER         = true,
    INVTYPE_TRINKET        = true,
    INVTYPE_WEAPON         = true,
    INVTYPE_2HWEAPON       = true,
    INVTYPE_WEAPONMAINHAND = true,
    INVTYPE_WEAPONOFFHAND  = true,
    INVTYPE_HOLDABLE       = true,
    INVTYPE_SHIELD         = true,
    INVTYPE_RANGED         = true,
    INVTYPE_RANGEDRIGHT    = true,
    INVTYPE_THROWN         = true,
    INVTYPE_RELIC          = true,
}

D.ACCESSORY_EQUIP_LOCS = {
    INVTYPE_CLOAK    = true,
    INVTYPE_FINGER   = true,
    INVTYPE_TRINKET  = true,
    INVTYPE_NECK     = true,
    INVTYPE_HOLDABLE = true,
    INVTYPE_SHIELD   = true,
    INVTYPE_RELIC    = true,
}

D.EQUIP_LOC_TO_SLOT_KEY = {
    INVTYPE_HEAD           = "head",
    INVTYPE_NECK           = "neck",
    INVTYPE_SHOULDER       = "shoulder",
    INVTYPE_CLOAK          = "back",
    INVTYPE_CHEST          = "chest",
    INVTYPE_ROBE           = "chest",
    INVTYPE_WRIST          = "wrist",
    INVTYPE_HAND           = "hands",
    INVTYPE_WAIST          = "waist",
    INVTYPE_LEGS           = "legs",
    INVTYPE_FEET           = "feet",
    INVTYPE_FINGER         = "finger",
    INVTYPE_TRINKET        = "trinket",
    INVTYPE_WEAPON         = "mainhand",
    INVTYPE_2HWEAPON       = "mainhand",
    INVTYPE_WEAPONMAINHAND = "mainhand",
    INVTYPE_WEAPONOFFHAND  = "offhand",
    INVTYPE_HOLDABLE       = "offhand",
    INVTYPE_SHIELD         = "offhand",
    INVTYPE_RANGED         = "ranged",
    INVTYPE_RANGEDRIGHT    = "ranged",
    INVTYPE_THROWN         = "ranged",
    INVTYPE_RELIC          = "ranged",
}

D.WIDE_MARGIN_SLOTS = {
    neck     = true,
    back     = true,
    finger   = true,
    mainhand = true,
    offhand  = true,
    ranged   = true,
}

-- Matches QuestieDB/src/corrections/enum/expansions.lua (Forever bits 32/33 for Skyborne)
D.RACE_MASK_BY_ID = {
    [1]  = 1,
    [2]  = 2,
    [3]  = 4,
    [4]  = 8,
    [5]  = 16,
    [6]  = 32,
    [7]  = 64,
    [8]  = 128,
    [9]  = 256,
    [10] = 512,
    [11] = 1024,
    [22] = 2097152,
    [24] = 8388608,
    [25] = 16777216,
    [26] = 33554432,
    [95] = 4294967296,
    [96] = 8589934592,
}

D.CLASS_MASK_BY_FILE = {
    WARRIOR     = 1,
    PALADIN     = 2,
    HUNTER      = 4,
    ROGUE       = 8,
    PRIEST      = 16,
    DEATHKNIGHT = 32,
    SHAMAN      = 64,
    MAGE        = 128,
    WARLOCK     = 256,
    MONK        = 512,
    DRUID       = 1024,
}

D.CLASS_MAX_ARMOR = {
    MAGE        = 1,
    PRIEST      = 1,
    WARLOCK     = 1,
    ROGUE       = 2,
    DRUID       = 2,
    HUNTER      = 3,
    SHAMAN      = 3,
    WARRIOR     = 4,
    PALADIN     = 4,
    DEATHKNIGHT = 4,
}

D.SHIELD_CLASSES = {
    WARRIOR = true,
    PALADIN = true,
    SHAMAN  = true,
}

D.RELIC_SUBCLASS_BY_CLASS = {
    PALADIN     = 7,
    DRUID       = 8,
    SHAMAN      = 9,
    DEATHKNIGHT = 10,
}

D.ARMOR_LABELS = { [1] = "cloth", [2] = "leather", [3] = "mail", [4] = "plate" }
D.SKILL_NAMES = {
    [164] = "blacksmithing",
    [165] = "leatherworking",
    [197] = "tailoring",
    [202] = "engineering",
    [171] = "alchemy",
    [333] = "enchanting",
    [185] = "cooking",
    [129] = "first aid",
}

if sfui.isRetail then
    return
end

sfui.upgrades = sfui.upgrades or {}
local U = sfui.upgrades
local common = sfui.common
local _G = _G
local UnitName = _G.UnitName
local GetRealmName = _G.GetNormalizedRealmName or _G.GetRealmName
local pairs, ipairs, type, tostring = _G.pairs, _G.ipairs, _G.type, _G.tostring

local UD = D
local UD                      = sfui.upgrades_data or {}
local LEVEL_FILTER_OPTIONS    = UD.LEVEL_FILTER_OPTIONS
local LEVEL_FILTER_BY_ID      = UD.LEVEL_FILTER_BY_ID
local AH_GOLD_CAP_OPTIONS     = UD.AH_GOLD_CAP_OPTIONS
local AH_GOLD_CAP_BY_VAL      = UD.AH_GOLD_CAP_BY_VAL

-- ─── SavedVariables Defaults ──────────────────────────────────────────────────
if sfui.db and sfui.db.RegisterDefaults then
    sfui.db.RegisterDefaults("upgrades", {
        levelFilter  = "range_20_4",
        sources      = { dungeon = true, rare = true, quest = true, vendor = true, crafted = false, ah = false },
        ahMaxGold    = 0,
        selectedSlot = "all",
        showHidden   = false,
        hiddenByChar = {},
        pos          = nil,
    }, 7, function(cur, oldVer)
        if type(cur) == "table" then
            if not LEVEL_FILTER_BY_ID[cur.levelFilter] then
                if cur.equippableOnly == true then
                    cur.levelFilter = "equippable_20"
                else
                    cur.levelFilter = "range_20_4"
                end
            end
            if type(cur.sources) ~= "table" then
                cur.sources = { dungeon = true, rare = true, quest = true, vendor = true, crafted = false, ah = false }
            else
                if cur.sources.dungeon == nil then cur.sources.dungeon = true end
                if (oldVer or 0) < 7 or cur.sources.rare == nil then
                    cur.sources.rare = true
                end
                if cur.sources.quest == nil then cur.sources.quest = true end
                if cur.sources.vendor == nil then cur.sources.vendor = true end
                if (oldVer or 0) < 5 or cur.sources.ah == nil then
                    cur.sources.ah = false
                end
                if (oldVer or 0) < 6 or cur.sources.crafted == nil then
                    cur.sources.crafted = false
                end
            end
            if type(cur.ahMaxGold) ~= "number" or not AH_GOLD_CAP_BY_VAL[cur.ahMaxGold] then
                cur.ahMaxGold = 0
            end
        end
    end)
end

local function DB()
    _G.SfuiDB = _G.SfuiDB or {}
    local root = _G.SfuiDB
    if type(root.upgrades) ~= "table" then
        root.upgrades = {}
    end
    local db = root.upgrades
    if not LEVEL_FILTER_BY_ID[db.levelFilter] then
        db.levelFilter = (db.equippableOnly == true) and "equippable_20" or "range_20_4"
    end
    if type(db.sources) ~= "table" then
        db.sources = { dungeon = true, rare = true, quest = true, vendor = true, crafted = false, ah = false }
    else
        if db.sources.dungeon == nil then db.sources.dungeon = true end
        if db.sources.rare == nil then db.sources.rare = true end
        if db.sources.quest == nil then db.sources.quest = true end
        if db.sources.vendor == nil then db.sources.vendor = true end
        if db.sources.crafted == nil then db.sources.crafted = false end
        if db.sources.ah == nil then db.sources.ah = false end
    end
    if type(db.ahMaxGold) ~= "number" or not AH_GOLD_CAP_BY_VAL[db.ahMaxGold] then
        db.ahMaxGold = 0
    end
    if type(db.selectedSlot) ~= "string" then db.selectedSlot = "all" end
    if db.showHidden == nil then db.showHidden = false end
    if type(db.hiddenByChar) ~= "table" then db.hiddenByChar = {} end
    return db
end

local function GetCharKey()
    if common and common.get_player_unique_key then
        local key = common.get_player_unique_key()
        if key and key ~= "" then return key end
    end
    local pName = (UnitName and UnitName("player")) or "player"
    local pRealm = (GetRealmName and GetRealmName()) or "realm"
    return tostring(pName) .. "-" .. tostring(pRealm)
end

local function GetCharHidden()
    local db = DB()
    local key = GetCharKey()
    if type(db.hiddenByChar[key]) ~= "table" then
        db.hiddenByChar[key] = {}
    end
    return db.hiddenByChar[key]
end

local function CountHidden()
    local count = 0
    for _ in pairs(GetCharHidden()) do
        count = count + 1
    end
    return count
end

local function IsItemHidden(itemID)
    if not itemID then return false end
    return GetCharHidden()[itemID] == true
end

-- ─── Constants & Lookups ──────────────────────────────────────────────────────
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

local R                       = {}
do
    if common and common.RESIST_SCHOOLS and common.RESIST_SCHOOL_BY_KEY then
        R.SCHOOLS = common.RESIST_SCHOOLS
        R.SCHOOL_BY_KEY = common.RESIST_SCHOOL_BY_KEY
    else
        local dmg = (_G.Enum and _G.Enum.Damageclass) or {}
        R.SCHOOLS = {
            { key = "fire",   label = "fire",   damageClass = dmg.Fire or 2,   statKey = "RESISTANCE2_NAME", color = { 1.0, 0.55, 0.25 }, atlas = "UI-Character-Info-Resistance-Fire",   fallbackIcon = "Interface\\Icons\\Spell_Fire_FireArmor" },
            { key = "nature", label = "nature", damageClass = dmg.Nature or 3, statKey = "RESISTANCE3_NAME", color = { 0.45, 0.9, 0.35 }, atlas = "UI-Character-Info-Resistance-Nature", fallbackIcon = "Interface\\Icons\\Spell_Nature_ResistNature" },
            { key = "frost",  label = "frost",  damageClass = dmg.Frost or 4,  statKey = "RESISTANCE4_NAME", color = { 0.55, 0.8, 1.0 },  atlas = "UI-Character-Info-Resistance-Frost",  fallbackIcon = "Interface\\Icons\\Spell_Frost_FrostWard" },
            { key = "shadow", label = "shadow", damageClass = dmg.Shadow or 5, statKey = "RESISTANCE5_NAME", color = { 0.7, 0.5, 1.0 },   atlas = "UI-Character-Info-Resistance-Shadow", fallbackIcon = "Interface\\Icons\\Spell_Shadow_AntiShadow" },
            { key = "arcane", label = "arcane", damageClass = dmg.Arcane or 6, statKey = "RESISTANCE6_NAME", color = { 0.95, 0.7, 1.0 },  atlas = "UI-Character-Info-Resistance-Arcane", fallbackIcon = "Interface\\Icons\\Spell_Nature_WispSplode" },
        }
        R.SCHOOL_BY_KEY = {}
        for _, def in ipairs(R.SCHOOLS) do
            R.SCHOOL_BY_KEY[def.key] = def
        end
    end
end

R.ARMOR_LABELS     = UD.ARMOR_LABELS
R.SKILL_NAMES      = UD.SKILL_NAMES


local LowerText = sfui.safety and sfui.safety.safe_lower or function(s) return type(s) == "string" and s:lower() or "" end

U._internal = U._internal or {}
local I = U._internal
I.DB = DB
I.GetCharHidden = GetCharHidden
I.CountHidden = CountHidden
I.IsItemHidden = IsItemHidden
I.R = R
I.LowerText = LowerText
I.UD = UD
I.LEVEL_FILTER_OPTIONS = LEVEL_FILTER_OPTIONS
I.LEVEL_FILTER_BY_ID = LEVEL_FILTER_BY_ID
I.AH_GOLD_CAP_OPTIONS = AH_GOLD_CAP_OPTIONS
I.AH_GOLD_CAP_BY_VAL = AH_GOLD_CAP_BY_VAL
