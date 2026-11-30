local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}

-- Static filter definitions, slot maps, and lookup tables for frames/gear/upgrades.lua.
local _G = _G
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
