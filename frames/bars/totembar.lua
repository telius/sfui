--[[
    sfui/frames/bars/totembar.lua
    shaman totem bar with scroll selection and in-combat right-click destroy.
    architected following smarttotem principles for classic / camelot.
]]

local _, _ = ...
sfui = sfui or {}
sfui.totembar = sfui.totembar or {}

-- Shamans on Classic / Camelot only
if sfui.isRetail then return end
local _, playerClass = UnitClass("player")
if playerClass ~= "SHAMAN" then
    local _stubDebug = { enabled = false, activeTotems = 0, isUnlocked = false, frameCreated = false }
    sfui.totembar.GetDebugInfo = function() return _stubDebug end
    sfui.totembar_debug_info = sfui.totembar.GetDebugInfo
    if sfui.RegisterModule then
        sfui.RegisterModule("totembar", sfui.totembar)
    end
    return
end

-- ---------------------------------------------------------------------------
-- Upvalues & Localization
-- ---------------------------------------------------------------------------
local CreateFrame         = _G.CreateFrame
local UIParent            = _G.UIParent
local GameTooltip         = sfui.common.get_tooltip()
local InCombatLockdown    = _G.InCombatLockdown
local GetTotemInfo        = _G.GetTotemInfo
local GetTime             = _G.GetTime
local issecretvalue = sfui.common.issecretvalue
local pcall, type         = _G.pcall, _G.type
local tonumber, tostring  = _G.tonumber, _G.tostring
local ipairs, pairs, wipe = _G.ipairs, _G.pairs, _G.wipe
local select              = _G.select
local math_floor          = math.floor
local string_format       = string.format
local C_ActionBar         = _G.C_ActionBar
local C_Spell             = _G.C_Spell
local C_SpellBook         = _G.C_SpellBook
local IsPlayerSpell       = _G.IsPlayerSpell
local IsSpellKnown        = _G.IsSpellKnown
local GetActionInfo       = _G.GetActionInfo
local GetSpellCooldown    = _G.GetSpellCooldown
local SetMultiCastSpell   = _G.SetMultiCastSpell
local GetMultiCastTotemSpells = _G.GetMultiCastTotemSpells
local GetSpellBookItemName = _G.GetSpellBookItemName
local BOOKTYPE_SPELL      = _G.BOOKTYPE_SPELL
local Enum                = _G.Enum
local GetBindingKey       = _G.GetBindingKey
local table_insert        = table.insert
local table_concat        = table.concat


-- ---------------------------------------------------------------------------
-- Constants & Static Totem Database
-- ---------------------------------------------------------------------------
local ELEMENTS = { "Earth", "Fire", "Water", "Air" }
local NONE_TOTEM = "__NONE__"
local RECALL_SPELL_ID = 36936

local CALL_SPELLS = {
    { page = 1, id = 66842, fallbackName = "Call of the Elements",  icon = "Spell_Shaman_Dropall_01" },
    { page = 2, id = 66843, fallbackName = "Call of the Ancestors", icon = "Spell_Shaman_Dropall_02" },
    { page = 3, id = 66844, fallbackName = "Call of the Spirits",   icon = "Spell_Shaman_Dropall_03" },
}

local CALL_PAGE_BY_ID = {
    [66842] = 1,
    [66843] = 2,
    [66844] = 3,
}

-- Blizzard slot indices: Fire = 1, Earth = 2, Water = 3, Air = 4
local ELEMENT_SLOT = {
    Fire  = 1,
    Earth = 2,
    Water = 3,
    Air   = 4,
}

local SLOT_TO_ELEMENT = {
    [1] = "Fire",
    [2] = "Earth",
    [3] = "Water",
    [4] = "Air",
}

local ELEMENT_COLORS = {
    Earth = { 0.85, 0.55, 0.20 },
    Fire  = { 1.00, 0.25, 0.10 },
    Water = { 0.10, 0.60, 1.00 },
    Air   = { 0.75, 0.90, 1.00 },
}

local DEFAULT_TOTEMS = {
    Earth = "Stoneskin Totem",
    Fire  = "Searing Totem",
    Water = "Healing Stream Totem",
    Air   = "Windfury Totem",
}

local TOTEM_LIST = {
    Earth = {
        "Strength of Earth Totem",
        "Stoneskin Totem",
        "Tremor Totem",
        "Earthbind Totem",
        "Stoneclaw Totem",
        "Earth Elemental Totem",
    },
    Fire = {
        "Searing Totem",
        "Magma Totem",
        "Fire Nova Totem",
        "Flametongue Totem",
        "Frost Resistance Totem",
        "Totem of Wrath",
        "Fire Elemental Totem",
    },
    Water = {
        "Healing Stream Totem",
        "Mana Spring Totem",
        "Poison Cleansing Totem",
        "Disease Cleansing Totem",
        "Fire Resistance Totem",
        "Mana Tide Totem",
    },
    Air = {
        "Windfury Totem",
        "Grace of Air Totem",
        "Wrath of Air Totem",
        "Grounding Totem",
        "Nature Resistance Totem",
        "Windwall Totem",
        "Tranquil Air Totem",
        "Sentry Totem",
    },
}

local TOTEM_ELEMENT = {}
for element, list in pairs(TOTEM_LIST) do
    for _, name in ipairs(list) do
        TOTEM_ELEMENT[name] = element
    end
end

local TOTEM_DURATIONS = {
    ["Strength of Earth Totem"] = 120,
    ["Stoneskin Totem"]         = 120,
    ["Tremor Totem"]            = 120,
    ["Earthbind Totem"]         = 45,
    ["Stoneclaw Totem"]         = 15,
    ["Earth Elemental Totem"]   = 120,

    ["Searing Totem"]           = 55,
    ["Magma Totem"]             = 20,
    ["Fire Nova Totem"]         = 5,
    ["Flametongue Totem"]       = 120,
    ["Frost Resistance Totem"]  = 120,
    ["Totem of Wrath"]          = 120,
    ["Fire Elemental Totem"]    = 120,

    ["Healing Stream Totem"]    = 120,
    ["Mana Spring Totem"]       = 120,
    ["Poison Cleansing Totem"]  = 120,
    ["Disease Cleansing Totem"] = 120,
    ["Fire Resistance Totem"]   = 120,
    ["Mana Tide Totem"]         = 12,

    ["Windfury Totem"]          = 120,
    ["Grace of Air Totem"]      = 120,
    ["Wrath of Air Totem"]      = 120,
    ["Grounding Totem"]         = 45,
    ["Nature Resistance Totem"] = 120,
    ["Windwall Totem"]          = 120,
    ["Tranquil Air Totem"]      = 120,
    ["Sentry Totem"]            = 300,
}

local ICON_FILES = {
    ["Windfury Totem"]          = "Spell_Nature_Windfury",
    ["Grace of Air Totem"]      = "Spell_Nature_InvisibilityTotem",
    ["Wrath of Air Totem"]      = "Spell_Nature_SlowingTotem",
    ["Grounding Totem"]         = "Spell_Nature_GroundingTotem",
    ["Tranquil Air Totem"]      = "Spell_Nature_Brilliance",
    ["Windwall Totem"]          = "Spell_Nature_EarthBind",
    ["Nature Resistance Totem"] = "Spell_Nature_NatureResistanceTotem",
    ["Sentry Totem"]            = "Spell_Nature_RemoveCurse",
    ["Strength of Earth Totem"] = "Spell_Nature_EarthBindTotem",
    ["Stoneskin Totem"]         = "Spell_Nature_StoneSkin",
    ["Stoneclaw Totem"]         = "Spell_Nature_StoneClawTotem",
    ["Earthbind Totem"]         = "Spell_Nature_StrengthOfEarth",
    ["Tremor Totem"]            = "Spell_Nature_TremorTotem",
    ["Earth Elemental Totem"]   = "Spell_Nature_EarthElemental_Totem",
    ["Searing Totem"]           = "Spell_Fire_SearingTotem",
    ["Magma Totem"]             = "Spell_Fire_SelfDestruct",
    ["Fire Nova Totem"]         = "Spell_Fire_SealOfFire",
    ["Flametongue Totem"]       = "Spell_Nature_GuardianWard",
    ["Frost Resistance Totem"]  = "Spell_FrostResistanceTotem_01",
    ["Totem of Wrath"]          = "Spell_Fire_TotemOfWrath",
    ["Fire Elemental Totem"]    = "Spell_Fire_Elemental_Totem",
    ["Healing Stream Totem"]    = "INV_Spear_04",
    ["Mana Spring Totem"]       = "Spell_Nature_ManaRegenTotem",
    ["Mana Tide Totem"]         = "Spell_Frost_SummonWaterElemental",
    ["Poison Cleansing Totem"]  = "Spell_Nature_PoisonCleansingTotem",
    ["Disease Cleansing Totem"] = "Spell_Nature_DiseaseCleansingTotem",
    ["Fire Resistance Totem"]   = "Spell_FireResistanceTotem_01",
    ["Totemic Call"]            = "Spell_Shaman_TotemRecall",
    ["Totemic Recall"]          = "Spell_Shaman_TotemRecall",
}

-- SmartTotem static icon IDs (numeric spell IDs that resolve directly in CASC)
local TOTEM_SPELL_IDS = {
    ["Windfury Totem"]          = 8512,
    ["Grace of Air Totem"]      = 8835,
    ["Wrath of Air Totem"]      = 3738,
    ["Grounding Totem"]         = 8177,
    ["Tranquil Air Totem"]      = 25908,
    ["Windwall Totem"]          = 15107,
    ["Nature Resistance Totem"] = 10595,
    ["Sentry Totem"]            = 6495,
    ["Strength of Earth Totem"] = 8075,
    ["Stoneskin Totem"]         = 8071,
    ["Stoneclaw Totem"]         = 5730,
    ["Earthbind Totem"]         = 2484,
    ["Tremor Totem"]            = 8143,
    ["Earth Elemental Totem"]   = 2062,
    ["Searing Totem"]           = 3599,
    ["Magma Totem"]             = 8190,
    ["Fire Nova Totem"]         = 1535,
    ["Flametongue Totem"]       = 8227,
    ["Frost Resistance Totem"]  = 8181,
    ["Totem of Wrath"]          = 30706,
    ["Fire Elemental Totem"]    = 2894,
    ["Healing Stream Totem"]    = 5394,
    ["Mana Spring Totem"]       = 5675,
    ["Mana Tide Totem"]         = 16190,
    ["Poison Cleansing Totem"]  = 8166,
    ["Disease Cleansing Totem"] = 8170,
    ["Fire Resistance Totem"]   = 8184,
    ["Totemic Call"]            = 36936,
    ["Totemic Recall"]          = 36936,
}

local REST_ALPHA = 0.72

-- ---------------------------------------------------------------------------
-- Helper: Format Time
-- ---------------------------------------------------------------------------
local function FormatTime(seconds)
    return sfui.common.format_timer_clock(seconds, "", true)
end


-- ---------------------------------------------------------------------------
-- Helper: Font Path Resolver
-- ---------------------------------------------------------------------------
local GetFontPath = sfui.common.get_font_file

-- ---------------------------------------------------------------------------
-- Helper: SmartTotem-Style Infallible Totem Icon Resolver
-- Queries spell ID / client texture database first, falls back to loose icon
-- ---------------------------------------------------------------------------
local iconCache = {}

local function IsUsableTotemIcon(value)
    if issecretvalue and issecretvalue(value) then return false end
    if type(value) == "number" then return value > 0 and value ~= 134400 end
    if type(value) == "string" then
        return value ~= "" and not value:lower():find("inv_misc_questionmark", 1, true)
    end
    return false
end

local function StripRank(name)
    if not name then return "" end
    local stripped = name:gsub("%s*%(Rank %d+%)", ""):gsub("%s*%(.*%)", "")
    stripped = stripped:gsub("%s+[IVX]+$", "")
    return stripped
end

local function GetIconForTotem(totemName, spellID, directIcon)
    if IsUsableTotemIcon(directIcon) then
        if totemName and totemName ~= "" and totemName ~= NONE_TOTEM then
            iconCache[totemName] = directIcon
            local baseName = StripRank(totemName)
            if baseName ~= "" and baseName ~= totemName then
                iconCache[baseName] = iconCache[baseName] or directIcon
            end
        end
        return directIcon
    end

    if not totemName or totemName == "" or totemName == NONE_TOTEM then
        if type(spellID) == "number" and spellID > 0 then
            local idTex = sfui.common.get_spell_icon(spellID)
            if IsUsableTotemIcon(idTex) then
                return idTex
            end
        end
        return "Interface\\Icons\\INV_Misc_QuestionMark"
    end

    local baseName = StripRank(totemName)

    if type(spellID) == "number" and spellID > 0 then
        local idTex = sfui.common.get_spell_icon(spellID)
        if IsUsableTotemIcon(idTex) then
            iconCache[totemName] = idTex
            if baseName ~= "" and baseName ~= totemName then
                iconCache[baseName] = iconCache[baseName] or idTex
            end
            return idTex
        end
    end

    if iconCache[totemName] then
        return iconCache[totemName]
    end
    if baseName ~= "" and iconCache[baseName] then
        return iconCache[baseName]
    end

    local query = TOTEM_SPELL_IDS[totemName] or (baseName ~= "" and TOTEM_SPELL_IDS[baseName]) or totemName
    local texture = sfui.common.get_spell_icon(query)
    if not IsUsableTotemIcon(texture) and baseName ~= "" and baseName ~= query then
        texture = sfui.common.get_spell_icon(baseName)
    end
    if IsUsableTotemIcon(texture) then
        iconCache[totemName] = texture
        if baseName ~= "" and baseName ~= totemName then
            iconCache[baseName] = iconCache[baseName] or texture
        end
        return texture
    end

    local file = ICON_FILES[totemName] or (baseName ~= "" and ICON_FILES[baseName])
    if file then
        local fallback = "Interface\\Icons\\" .. file
        iconCache[totemName] = fallback
        if baseName ~= "" and baseName ~= totemName then
            iconCache[baseName] = iconCache[baseName] or fallback
        end
        return fallback
    end

    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- ---------------------------------------------------------------------------
-- Helper: Learned-Spell Scanner (SmartTotem Compat.PlayerHasSpell pattern)
-- Strictly verifies the player has actually learned this totem
-- ---------------------------------------------------------------------------
local knownSpellsCache = {}

local function RefreshSpellBookCache()
    wipe(knownSpellsCache)

    -- 1. Modern / Forever C_SpellBook inspection (bounded by skill lines, no pcall)
    if C_SpellBook and C_SpellBook.GetSpellBookItemName then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 1
        local maxSlot = 0
        if C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo then
            local numLines = C_SpellBook.GetNumSpellBookSkillLines() or 0
            for i = 1, numLines do
                local info = C_SpellBook.GetSpellBookSkillLineInfo(i)
                if info and info.itemIndexOffset and info.numSpellBookItems then
                    local lineEnd = info.itemIndexOffset + info.numSpellBookItems
                    if lineEnd > maxSlot then
                        maxSlot = lineEnd
                    end
                end
            end
        end
        if maxSlot <= 0 then
            maxSlot = 200
        end
        for slot = 1, maxSlot do
            local name = C_SpellBook.GetSpellBookItemName(slot, bank)
            if name and not (issecretvalue and issecretvalue(name)) and name ~= "" then
                knownSpellsCache[name] = true
                knownSpellsCache[StripRank(name)] = true
                if C_SpellBook.GetSpellBookItemType then
                    local _, _, spellID = C_SpellBook.GetSpellBookItemType(slot, bank)
                    if spellID and not (issecretvalue and issecretvalue(spellID)) and spellID > 0 then
                        knownSpellsCache[spellID] = true
                    end
                end
            elseif maxSlot == 200 and not name then
                break
            end
        end
        return
    end

    -- 2. Legacy GetSpellBookItemName fallback
    if GetSpellBookItemName then
        local bookType = BOOKTYPE_SPELL or "spell"
        for slot = 1, 200 do
            local name, _, spellID = GetSpellBookItemName(slot, bookType)
            if not name then break end
            if not (issecretvalue and issecretvalue(name)) and name ~= "" then
                knownSpellsCache[name] = true
                knownSpellsCache[StripRank(name)] = true
            end
            if spellID and not (issecretvalue and issecretvalue(spellID)) and spellID > 0 then
                knownSpellsCache[spellID] = true
            end
        end
    end
end

local function IsSpellIDKnown(spellID)
    if not spellID or (issecretvalue and issecretvalue(spellID)) or type(spellID) ~= "number" or spellID <= 0 then
        return false
    end
    if knownSpellsCache[spellID] then
        return true
    end
    if C_SpellBook and C_SpellBook.IsSpellInSpellBook then
        local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 1
        if C_SpellBook.IsSpellInSpellBook(spellID, bank, false) then
            knownSpellsCache[spellID] = true
            return true
        end
    end
    if (C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(spellID))
        or (IsPlayerSpell and IsPlayerSpell(spellID))
        or (IsSpellKnown and IsSpellKnown(spellID)) then
        knownSpellsCache[spellID] = true
        return true
    end
    return false
end

local function IsTotemKnown(totemName)
    if not totemName or totemName == "" or totemName == NONE_TOTEM then return false end

    -- Check cached spellbook entries
    if knownSpellsCache[totemName] or knownSpellsCache[StripRank(totemName)] then
        return true
    end

    -- Check learned spell ID APIs
    local id = TOTEM_SPELL_IDS[totemName]
    if id then
        if knownSpellsCache[id] then
            knownSpellsCache[totemName] = true
            return true
        end

        local locName = sfui.common.get_spell_name(id)
        if locName and (knownSpellsCache[locName] or knownSpellsCache[StripRank(locName)]) then
            knownSpellsCache[totemName] = true
            return true
        end

        if IsSpellIDKnown(id) then
            knownSpellsCache[totemName] = true
            return true
        end
    end

    return false
end

-- ---------------------------------------------------------------------------
-- MultiCast Call & Totemic Recall Helpers
-- ---------------------------------------------------------------------------
local function GetKnownCallPages()
    local known = {}
    if not SetMultiCastSpell then
        return known
    end
    for _, entry in ipairs(CALL_SPELLS) do
        if IsSpellIDKnown(entry.id) then
            known[#known + 1] = entry
        end
    end
    return known
end

local function HasMultiCastCalls()
    if not SetMultiCastSpell then return false end
    for _, entry in ipairs(CALL_SPELLS) do
        if IsSpellIDKnown(entry.id) then
            return true
        end
    end
    return false
end

local function IsRecallKnown()
    return IsSpellIDKnown(RECALL_SPELL_ID)
end

local function GetActiveCallEntry()
    local known = GetKnownCallPages()
    if #known == 0 then return nil end

    local wanted = SfuiDB and SfuiDB.totembar and SfuiDB.totembar.activeCallPage
    if not wanted and sfui.config and sfui.config.totembar then
        wanted = sfui.config.totembar.activeCallPage
    end
    wanted = tonumber(wanted) or 1

    for _, entry in ipairs(known) do
        if entry.page == wanted then
            return entry
        end
    end
    return known[1]
end

local function GetCallSpellName(entry)
    if not entry then return "" end
    local name = sfui.common.get_spell_name(entry.id)
    if name and not (issecretvalue and issecretvalue(name)) and name ~= "" then
        return name
    end
    return entry.fallbackName or ""
end

local function GetCallSpellIcon(entry)
    if not entry then return "Interface\\Icons\\INV_Misc_QuestionMark" end
    local tex = sfui.common.get_spell_icon(entry.id)
    if IsUsableTotemIcon(tex) then
        return tex
    end
    if entry.icon then
        return "Interface\\Icons\\" .. entry.icon
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function GetRecallSpellName()
    local name = sfui.common.get_spell_name(RECALL_SPELL_ID)
    if name and not (issecretvalue and issecretvalue(name)) and name ~= "" then
        return name
    end
    return "Totemic Recall"
end

local function GetRecallSpellIcon()
    local tex = sfui.common.get_spell_icon(RECALL_SPELL_ID)
    if IsUsableTotemIcon(tex) then
        return tex
    end
    return "Interface\\Icons\\Spell_Shaman_TotemRecall"
end

local function GetMultiCastActionSlot(page, element)
    local slot = ELEMENT_SLOT[element]
    if not slot or not page or page < 1 then return nil end
    local barIndex = (C_ActionBar and C_ActionBar.GetMultiCastBarIndex and C_ActionBar.GetMultiCastBarIndex())
        or (_G.GetMultiCastBarIndex and _G.GetMultiCastBarIndex())
        or 12
    local numActionBtns = _G.NUM_ACTIONBAR_BUTTONS or 12
    local numPerPage = _G.NUM_MULTI_CAST_BUTTONS_PER_PAGE or 4
    return ((barIndex - 1) * numActionBtns) + ((page - 1) * numPerPage) + slot
end

local function GetMultiCastSlotTexture(page, element)
    local action = GetMultiCastActionSlot(page, element)
    if not action then return nil end
    local tex
    if C_ActionBar and C_ActionBar.GetActionTexture then
        tex = C_ActionBar.GetActionTexture(action)
    elseif _G.GetActionTexture then
        tex = _G.GetActionTexture(action)
    end
    if IsUsableTotemIcon(tex) then
        return tex
    end
    return nil
end

local function GetMultiCastAssignedSpell(page, element)
    if not GetActionInfo then return 0, NONE_TOTEM end
    local action = GetMultiCastActionSlot(page, element)
    if not action then return 0, NONE_TOTEM end
    local actionType, actionID = GetActionInfo(action)
    if issecretvalue and (issecretvalue(actionType) or issecretvalue(actionID)) then
        return 0, NONE_TOTEM
    end
    if actionType == "spell" and type(actionID) == "number" and actionID > 0 then
        local name = sfui.common.get_spell_name(actionID)
        if name and not (issecretvalue and issecretvalue(name)) and name ~= "" then
            TOTEM_SPELL_IDS[name] = TOTEM_SPELL_IDS[name] or actionID
            TOTEM_ELEMENT[name] = TOTEM_ELEMENT[name] or element
            return actionID, name
        end
        return actionID, tostring(actionID)
    end
    return 0, NONE_TOTEM
end

local function SetMultiCastAssignedSpell(page, element, spellID)
    if InCombatLockdown and InCombatLockdown() then return end
    if not SetMultiCastSpell then return end
    local action = GetMultiCastActionSlot(page, element)
    if not action then return end
    SetMultiCastSpell(action, tonumber(spellID) or 0)
end

local function CollectMultiCastTotemSpells(element, entries, seen, ...)
    local count = select("#", ...)
    for i = 1, count do
        local spellID = select(i, ...)
        if not (issecretvalue and issecretvalue(spellID)) and type(spellID) == "number" and spellID > 0 then
            local name = sfui.common.get_spell_name(spellID)
            if name and not (issecretvalue and issecretvalue(name)) and name ~= "" then
                local base = StripRank(name)
                if not seen[base] then
                    seen[base] = true
                    TOTEM_SPELL_IDS[name] = TOTEM_SPELL_IDS[name] or spellID
                    TOTEM_ELEMENT[name] = TOTEM_ELEMENT[name] or element
                    if base ~= "" and base ~= name then
                        TOTEM_SPELL_IDS[base] = TOTEM_SPELL_IDS[base] or spellID
                        TOTEM_ELEMENT[base] = TOTEM_ELEMENT[base] or element
                    end
                    entries[#entries + 1] = { id = spellID, name = name }
                end
            end
        end
    end
end

local function GetKnownTotemEntries(element, includeNone)
    local entries = {}
    local seen = {}

    if GetMultiCastTotemSpells and ELEMENT_SLOT[element] then
        CollectMultiCastTotemSpells(element, entries, seen, GetMultiCastTotemSpells(ELEMENT_SLOT[element]))
    end

    if #entries == 0 then
        local fullList = TOTEM_LIST[element] or {}
        for _, name in ipairs(fullList) do
            if IsTotemKnown(name) then
                entries[#entries + 1] = { id = TOTEM_SPELL_IDS[name] or 0, name = name }
            end
        end
    end

    if includeNone and HasMultiCastCalls() and #entries > 0 then
        entries[#entries + 1] = { id = 0, name = NONE_TOTEM }
    end

    return entries
end

local function GetKnownTotems(element)
    local entries = GetKnownTotemEntries(element, false)
    local knownList = {}
    for _, entry in ipairs(entries) do
        knownList[#knownList + 1] = entry.name
    end
    return knownList
end

local function GetDefaultTotemForElement(element)
    if HasMultiCastCalls() then
        local activeCall = GetActiveCallEntry()
        if activeCall then
            local spellID, name = GetMultiCastAssignedSpell(activeCall.page, element)
            if spellID > 0 and name and name ~= NONE_TOTEM then
                return name, true, spellID
            end
            return NONE_TOTEM, false, 0
        end
    end

    local selected = SfuiDB and SfuiDB.totembar and SfuiDB.totembar.selectedTotems and SfuiDB.totembar.selectedTotems[element]
    if selected and IsTotemKnown(selected) then
        return selected, true, TOTEM_SPELL_IDS[selected] or 0
    end
    local known = GetKnownTotems(element)
    if known and #known > 0 then
        return known[1], true, TOTEM_SPELL_IDS[known[1]] or 0
    end
    return DEFAULT_TOTEMS[element], false, TOTEM_SPELL_IDS[DEFAULT_TOTEMS[element]] or 0
end

-- ---------------------------------------------------------------------------
-- Helper: Secret-Value-Safe Totem Reader
-- Returns:
--   true, name, startTime, duration, icon (totem active and readable)
--   false                                 (slot empty and readable)
--   nil                                   (secret / unreadable in combat)
-- ---------------------------------------------------------------------------
local function SafeTotemInfo(slot)
    if not GetTotemInfo then return false end
    local haveTotem, name, startTime, duration, icon, _, spellID = GetTotemInfo(slot)
    if issecretvalue and (issecretvalue(haveTotem) or issecretvalue(name) or issecretvalue(startTime) or issecretvalue(duration) or issecretvalue(icon)) then
        return nil
    end
    if issecretvalue and issecretvalue(spellID) then
        spellID = nil
    end
    if haveTotem and name and name ~= "" and type(duration) == "number" and duration > 0 then
        return true, name, startTime, duration, icon, spellID
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Border & Button Skinning Helpers (SFUI Icon Styling)
-- ---------------------------------------------------------------------------
local function AddBorder(frame, r, g, b, a, subLevel)
    local mult = sfui.pixelScale or 1
    local thickness = math.max(1, math.floor(1 * mult + 0.5))
    local sub = subLevel or 6

    local r_val, g_val, b_val, a_val = 1, 1, 1, 1
    if type(r) == "table" then
        r_val = r[1] or r.r or 1
        g_val = r[2] or r.g or 1
        b_val = r[3] or r.b or 1
        a_val = r[4] or r.a or (type(g) == "number" and g) or 1
    elseif type(r) == "number" then
        r_val = r
        g_val = g or 1
        b_val = b or 1
        a_val = a or 1
    end

    local top = frame:CreateTexture(nil, "OVERLAY", nil, sub)
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    top:SetHeight(thickness)

    local bottom = frame:CreateTexture(nil, "OVERLAY", nil, sub)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(thickness)

    local left = frame:CreateTexture(nil, "OVERLAY", nil, sub)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    left:SetWidth(thickness)

    local right = frame:CreateTexture(nil, "OVERLAY", nil, sub)
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(thickness)

    local parts = { top, bottom, left, right }
    for _, p in ipairs(parts) do
        p:SetTexture("Interface\\Buttons\\WHITE8x8")
        p:SetVertexColor(r_val, g_val, b_val, a_val)
    end
    return parts
end

local function SkinTotemButton(btn, iconTex, r, g, b)
    -- Dark solid backdrop underneath icon
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.06, 1)
    btn.bg = bg

    -- Icon texture with standard SFUI square crop (0.08, 0.92) & 1px inset
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    sfui.common.set_square_icon_coords(icon)
    if iconTex then
        icon:SetTexture(iconTex)
    end
    btn.icon = icon

    -- 1px pixel-perfect colored border (OVERLAY, 6)
    btn.border = AddBorder(btn, r or 1, g or 1, b or 1, 0.85, 6)

    -- Highlight texture (ADD blend, ButtonHilight-Square)
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    hl:SetAllPoints(icon)
    hl:SetBlendMode("ADD")
    btn:SetHighlightTexture(hl)

    -- Pushed texture (UI-Quickslot-Depress)
    local pushed = btn:CreateTexture(nil, "OVERLAY", nil, 5)
    pushed:SetTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    pushed:SetAllPoints(icon)
    btn:SetPushedTexture(pushed)

    return icon
end


-- ---------------------------------------------------------------------------
-- Module State
-- ---------------------------------------------------------------------------
local bar
local dragOverlay
local seqBtn
local recallBtn
local buttons = {}      -- element -> { frame, icon, cooldown, overlay, timerText, emptyText, border, activeBorder, selectedTotem, selectedSpellID }
local activeState = {}  -- element -> { name, startTime, duration }
local statePool = {}
local deferredArm = {}  -- element -> string or { name, id, page } (deferred if scrolled in combat)
local deferredCallPage = nil
local deferredSeqUpdate = false
local deferredSettingsUpdate = false
local lastPlayerCastTime = 0
local lastCallCastPage = nil
local lastCallCastTime = 0
local lastRecallCastTime = 0
local lastElementClickTime = {}

local isUnlocked = false

local UpdateButtonCooldown
local UpdateRecallButtonAlpha
local UpdateCallTooltip
local UpdateRecallTooltip
local CycleCallPage

-- ---------------------------------------------------------------------------
-- Active Color Resolver (Spec Color)
-- ---------------------------------------------------------------------------
local function GetActiveTotemColor()
    if sfui.common and sfui.common.get_spec_color then
        local r, g, b = sfui.common.get_spec_color()
        if r and g and b then
            return r, g, b
        end
    end
    if sfui.common and sfui.common.get_class_or_spec_color then
        local c = sfui.common.get_class_or_spec_color()
        if c then
            return c[1] or c.r or 0.0, c[2] or c.g or 0.8, c[3] or c.b or 1.0
        end
    end
    return 0.0, 0.8, 1.0
end

-- ---------------------------------------------------------------------------
-- Config & Timer Helpers
-- ---------------------------------------------------------------------------
local function ShouldColorByElement()
    if SfuiDB and SfuiDB.totembar and SfuiDB.totembar.colorByElement ~= nil then
        return SfuiDB.totembar.colorByElement ~= false
    end
    if sfui.config and sfui.config.totembar and sfui.config.totembar.colorByElement ~= nil then
        return sfui.config.totembar.colorByElement ~= false
    end
    return true
end

local function UpdateButtonBorderAlpha(btn, isKnown)
    if btn and btn.border then
        local a = isKnown and 0.9 or 0.28
        if not ShouldColorByElement() and isKnown then
            a = 1.0
        end
        for _, p in ipairs(btn.border) do p:SetAlpha(a) end
    end
end

local function ShouldShowTimerText()
    if SfuiDB and SfuiDB.totembar and SfuiDB.totembar.showTimerText ~= nil then
        return SfuiDB.totembar.showTimerText ~= false
    end
    if sfui.config and sfui.config.totembar and sfui.config.totembar.showTimerText ~= nil then
        return sfui.config.totembar.showTimerText ~= false
    end
    return true
end

local function ShouldShowGlow()
    if SfuiDB and SfuiDB.totembar and SfuiDB.totembar.showGlow ~= nil then
        return SfuiDB.totembar.showGlow ~= false
    end
    if sfui.config and sfui.config.totembar and sfui.config.totembar.showGlow ~= nil then
        return sfui.config.totembar.showGlow ~= false
    end
    return true
end

local function SanitizeTimeAndDuration(name, startTime, duration, existingState)
    local dur
    if type(duration) == "number" and duration > 0 then
        dur = duration
    elseif existingState and existingState.duration and existingState.duration > 0 then
        dur = existingState.duration
    else
        dur = TOTEM_DURATIONS[name] or TOTEM_DURATIONS[StripRank(name)] or 120
    end

    local st
    local now = GetTime()
    if type(startTime) == "number" and startTime > 0 and (now - startTime) <= dur and (startTime - now) <= 1.0 then
        st = startTime
    elseif existingState and existingState.name == name and existingState.startTime and existingState.startTime > 0
        and (now - (lastCallCastTime or 0)) > 0.5 and (now - (lastPlayerCastTime or 0)) > 0.5
        and (now - existingState.startTime) <= dur then
        st = existingState.startTime
    else
        st = now
    end

    return st, dur
end

local function GetElementTimeLeft(element, state, now)
    local slot = ELEMENT_SLOT[element]
    local fnTimeLeft = _G.GetTotemTimeLeft
    if slot and fnTimeLeft then
        local tl = fnTimeLeft(slot)
        if not (issecretvalue and issecretvalue(tl)) and type(tl) == "number" then
            if tl > 0 then
                return tl
            elseif state and state.startTime and (now - state.startTime) > 0.5 then
                return 0
            end
        end
    end
    if state and state.duration and state.startTime then
        return state.duration - (now - state.startTime)
    end
    return 0
end

-- ---------------------------------------------------------------------------
-- Glow Helper (sfui.glows Integration)
-- ---------------------------------------------------------------------------
local function StartActiveGlow(btn)
    if not btn or not btn.frame then return end
    if not ShouldShowGlow() then return end
    if sfui.glows and sfui.glows.start_glow then
        local gr, gg, gb
        local elem = btn.element
        if not elem then
            for e, b in pairs(buttons) do
                if b == btn or b.frame == btn.frame then
                    elem = e
                    break
                end
            end
        end
        if ShouldColorByElement() and elem and ELEMENT_COLORS[elem] then
            gr, gg, gb = unpack(ELEMENT_COLORS[elem])
        else
            gr, gg, gb = GetActiveTotemColor()
        end
        local gType = "pixel"
        local gScale = 1.0
        local gSpeed = 0.25
        local gLines = 8
        local gThick = 2
        local cfg = (SfuiDB and SfuiDB.totembar) or (sfui.config and sfui.config.totembar)
        if cfg then
            if cfg.glowType then gType = cfg.glowType end
            if cfg.glowScale then gScale = cfg.glowScale end
            if cfg.glowSpeed then gSpeed = cfg.glowSpeed end
            if cfg.glowLines then gLines = cfg.glowLines end
            if cfg.glowThickness then gThick = cfg.glowThickness end
        end

        local gOpts = btn._glowOpts
        if not gOpts then
            gOpts = { glowColor = { gr, gg, gb, 1.0 } }
            btn._glowOpts = gOpts
        else
            local gc = gOpts.glowColor
            gc[1], gc[2], gc[3], gc[4] = gr, gg, gb, 1.0
        end
        gOpts.glowType      = gType
        gOpts.glowLines     = gLines
        gOpts.glowThickness = gThick
        gOpts.glowSpeed     = gSpeed
        gOpts.glowScale     = gScale

        sfui.glows.start_glow(btn.frame, gOpts)
    end
end

local function StopActiveGlow(btn)
    if not btn or not btn.frame then return end
    if sfui.glows and sfui.glows.stop_glow then
        sfui.glows.stop_glow(btn.frame)
    end
end

local function UpdateActiveColors()
    local colorByElement = ShouldColorByElement()
    local sr, sg, sb = GetActiveTotemColor()
    for _, element in ipairs(ELEMENTS) do
        local btn = buttons[element]
        if btn then
            local ar, ag, ab = sr, sg, sb
            if colorByElement and ELEMENT_COLORS[element] then
                ar, ag, ab = unpack(ELEMENT_COLORS[element])
            end
            if btn.activeBorder then
                for _, p in ipairs(btn.activeBorder) do
                    p:SetVertexColor(ar, ag, ab, 1)
                end
            end
            if activeState[element] then
                if ShouldShowGlow() then
                    StartActiveGlow(btn)
                else
                    StopActiveGlow(btn)
                end
            end
        end
    end
    if seqBtn and seqBtn.border and seqBtn.activeCall then
        for _, p in ipairs(seqBtn.border) do
            p:SetVertexColor(sr, sg, sb, 0.9)
        end
    end
end

UpdateRecallButtonAlpha = function()
    if not recallBtn or not recallBtn.icon then return end
    recallBtn.icon:SetAlpha(next(activeState) ~= nil and 1.0 or REST_ALPHA)
end

UpdateButtonCooldown = function(btn, spellID)
    if not btn or not btn.cooldown then return end
    if not spellID or spellID <= 0 then
        btn.cooldown:Clear()
        btn.cooldown:Hide()
        return
    end

    local startTime, duration, enabled
    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(spellID)
        if info and not (issecretvalue and issecretvalue(info)) then
            startTime = info.startTime
            duration = info.duration
            enabled = info.isEnabled
        end
    elseif GetSpellCooldown then
        startTime, duration, enabled = GetSpellCooldown(spellID)
    end

    if issecretvalue and (issecretvalue(startTime) or issecretvalue(duration) or issecretvalue(enabled)) then
        btn.cooldown:Clear()
        btn.cooldown:Hide()
        return
    end

    if type(startTime) == "number" and type(duration) == "number" and duration > 0 and enabled ~= 0 and enabled ~= false then
        btn.cooldown:SetCooldown(startTime, duration)
        btn.cooldown:Show()
    else
        btn.cooldown:Clear()
        btn.cooldown:Hide()
    end
end

local function UpdateSpecialCooldowns()
    if seqBtn then
        if HasMultiCastCalls() then
            local activeCall = GetActiveCallEntry()
            UpdateButtonCooldown(seqBtn, activeCall and activeCall.id)
        else
            UpdateButtonCooldown(seqBtn, nil)
        end
    end
    if recallBtn then
        if IsRecallKnown() then
            UpdateButtonCooldown(recallBtn, RECALL_SPELL_ID)
        else
            UpdateButtonCooldown(recallBtn, nil)
        end
    end
end

local SyncTotemTicker

-- ---------------------------------------------------------------------------
-- Core Functions: Set Active / Inactive
-- ---------------------------------------------------------------------------
local function SetActive(element, name, startTime, duration, directIcon, spellID)
    local btn = buttons[element]
    if not btn then return end

    local existing = activeState[element]
    local st, dur = SanitizeTimeAndDuration(name, startTime, duration, existing)

    local tex = GetIconForTotem(name, spellID, directIcon)

    local state = existing or table.remove(statePool) or {}
    state.name      = name
    state.startTime = st
    state.duration  = dur
    state.icon      = tex
    state.spellID   = spellID

    activeState[element] = state

    if btn.emptyText then
        btn.emptyText:Hide()
    end
    btn.icon:SetTexture(tex)
    btn.icon:SetAlpha(1.0)

    if btn.cooldown then
        btn.cooldown:Clear()
        if st and dur and dur > 0 then
            btn.cooldown:SetCooldown(st, dur)
            btn.cooldown:Show()
        else
            btn.cooldown:Hide()
        end
    end

    if btn.timerText then
        if ShouldShowTimerText() then
            local rem = dur - (GetTime() - st)
            if rem > 0 then
                local formatted = FormatTime(rem)
                btn._lastTimerStr = formatted
                btn.timerText:SetText(formatted)
                btn.timerText:Show()
            else
                btn._lastTimerStr = nil
                btn.timerText:SetText("")
                btn.timerText:Hide()
            end
        else
            btn._lastTimerStr = nil
            btn.timerText:SetText("")
            btn.timerText:Hide()
        end
    end

    if btn.activeBorder then
        local ar, ag, ab
        if ShouldColorByElement() and ELEMENT_COLORS[element] then
            ar, ag, ab = unpack(ELEMENT_COLORS[element])
        else
            ar, ag, ab = GetActiveTotemColor()
        end
        for _, p in ipairs(btn.activeBorder) do
            p:SetVertexColor(ar, ag, ab, 1)
            p:SetAlpha(1)
        end
    end
    UpdateButtonBorderAlpha(btn, true)
    StartActiveGlow(btn)
    UpdateRecallButtonAlpha()
    if SyncTotemTicker then SyncTotemTicker() end
end

local function SetInactive(element)
    local btn = buttons[element]
    if not btn then return end

    local existing = activeState[element]
    if existing then
        activeState[element] = nil
        wipe(existing)
        statePool[#statePool + 1] = existing
    end

    StopActiveGlow(btn)

    if btn.cooldown then
        btn.cooldown:Clear()
        btn.cooldown:Hide()
    end

    if btn.timerText then
        btn._lastTimerStr = nil
        btn.timerText:SetText("")
        btn.timerText:Hide()
    end
    if SyncTotemTicker then SyncTotemTicker() end

    local selected, isKnown, selectedID = GetDefaultTotemForElement(element)
    if selected == NONE_TOTEM then
        btn.icon:SetTexture(nil)
        btn.icon:SetAlpha(0)
        if btn.emptyText then btn.emptyText:Show() end
        UpdateButtonBorderAlpha(btn, false)
    else
        local slotTex = nil
        if HasMultiCastCalls() then
            local activeCall = GetActiveCallEntry()
            if activeCall then
                slotTex = GetMultiCastSlotTexture(activeCall.page, element)
            end
        end
        if btn.emptyText then btn.emptyText:Hide() end
        btn.icon:SetTexture(GetIconForTotem(selected, selectedID, slotTex))
        btn.icon:SetAlpha(isKnown and REST_ALPHA or 0.28)
        UpdateButtonBorderAlpha(btn, isKnown)
    end

    if btn.activeBorder then
        for _, p in ipairs(btn.activeBorder) do p:SetAlpha(0) end
    end
    UpdateRecallButtonAlpha()
end

local function HandleTotemicRecall(now)
    lastRecallCastTime = now or GetTime()
    lastPlayerCastTime = 0
    lastCallCastPage = nil
    lastCallCastTime = 0
    wipe(lastElementClickTime)
    for _, el in ipairs(ELEMENTS) do
        SetInactive(el)
    end
end

-- ---------------------------------------------------------------------------
-- Arm Main Button (Out of Combat only)
-- ---------------------------------------------------------------------------
local function ArmMainButton(element, totemName, spellID)
    local btn = buttons[element]
    if not btn or not btn.frame then return end

    if InCombatLockdown and InCombatLockdown() then
        local activeCall = HasMultiCastCalls() and GetActiveCallEntry() or nil
        deferredArm[element] = {
            name = totemName,
            id   = spellID,
            page = activeCall and activeCall.page or nil,
        }
        return
    end

    local fallbackTotem, isKnown, fallbackID = GetDefaultTotemForElement(element)
    totemName = totemName or fallbackTotem
    if totemName == NONE_TOTEM then
        btn.selectedTotem = NONE_TOTEM
        btn.selectedSpellID = 0
        btn.frame:SetAttribute("type", nil)
        btn.frame:SetAttribute("type1", nil)
        btn.frame:SetAttribute("spell", nil)
        btn.frame:SetAttribute("spell1", nil)
        btn.frame:SetAttribute("type2", "destroytotem")
        btn.frame:SetAttribute("totem-slot", ELEMENT_SLOT[element])

        if not activeState[element] then
            btn.icon:SetTexture(nil)
            btn.icon:SetAlpha(0)
            if btn.emptyText then btn.emptyText:Show() end
            UpdateButtonBorderAlpha(btn, false)
        end
        return
    end

    if not spellID or spellID == 0 then
        spellID = (fallbackID and fallbackID > 0 and fallbackID) or TOTEM_SPELL_IDS[totemName] or 0
    end
    isKnown = IsTotemKnown(totemName) or (type(spellID) == "number" and spellID > 0 and IsSpellIDKnown(spellID)) or isKnown

    btn.selectedTotem = totemName
    btn.selectedSpellID = spellID

    if not HasMultiCastCalls() then
        SfuiDB = SfuiDB or {}
        SfuiDB.totembar = SfuiDB.totembar or {}
        SfuiDB.totembar.selectedTotems = SfuiDB.totembar.selectedTotems or {}
        if isKnown then
            SfuiDB.totembar.selectedTotems[element] = totemName
        end
    end

    if isKnown then
        btn.frame:SetAttribute("type", "spell")
        btn.frame:SetAttribute("type1", "spell")
        btn.frame:SetAttribute("spell", totemName)
        btn.frame:SetAttribute("spell1", totemName)
    else
        btn.frame:SetAttribute("type", nil)
        btn.frame:SetAttribute("type1", nil)
        btn.frame:SetAttribute("spell", nil)
        btn.frame:SetAttribute("spell1", nil)
    end
    btn.frame:SetAttribute("type2", "destroytotem")
    btn.frame:SetAttribute("totem-slot", ELEMENT_SLOT[element])

    if not activeState[element] then
        local slotTex = nil
        if HasMultiCastCalls() then
            local activeCall = GetActiveCallEntry()
            if activeCall then
                slotTex = GetMultiCastSlotTexture(activeCall.page, element)
            end
        end
        if btn.emptyText then btn.emptyText:Hide() end
        btn.icon:SetTexture(GetIconForTotem(totemName, spellID, slotTex))
        btn.icon:SetAlpha(isKnown and REST_ALPHA or 0.28)
        UpdateButtonBorderAlpha(btn, isKnown)
    end
end

-- ---------------------------------------------------------------------------
-- Cast Sequence / Call Button Generator & Updater
-- ---------------------------------------------------------------------------
local function GetSequenceSpells()
    local spells = {}
    local order = { "Earth", "Fire", "Water", "Air" }
    local cfg = (SfuiDB and SfuiDB.totembar) or (sfui.config and sfui.config.totembar) or {}
    if cfg.castOrder and type(cfg.castOrder) == "table" and #cfg.castOrder > 0 then
        order = cfg.castOrder
    end

    for _, element in ipairs(order) do
        local chosen, isKnown = GetDefaultTotemForElement(element)
        local btn = buttons[element]
        if btn and btn.selectedTotem then
            chosen = btn.selectedTotem
            isKnown = IsTotemKnown(chosen)
        end
        if chosen and chosen ~= NONE_TOTEM and isKnown then
            table_insert(spells, chosen)
        end
    end
    return spells
end

local function GetSequenceMacroText()
    local spells = GetSequenceSpells()
    if #spells == 0 then
        return ""
    end

    local cfg = (SfuiDB and SfuiDB.totembar) or (sfui.config and sfui.config.totembar) or {}
    local resetTimer = tonumber(cfg.resetTimer) or 15
    local resetStr = "reset=" .. resetTimer .. "/combat"

    return "/castsequence " .. resetStr .. " " .. table_concat(spells, ", ")
end

local function UpdateCallOrSequenceButton()
    if not seqBtn then return end

    if InCombatLockdown and InCombatLockdown() then
        deferredSeqUpdate = true
        return
    end

    if HasMultiCastCalls() then
        local activeCall = GetActiveCallEntry()
        if activeCall then
            seqBtn.activeCall = activeCall
            seqBtn:SetAttribute("type", "spell")
            seqBtn:SetAttribute("type1", "spell")
            seqBtn:SetAttribute("spell", activeCall.id)
            seqBtn:SetAttribute("spell1", activeCall.id)
            seqBtn:SetAttribute("macrotext", nil)
            seqBtn:SetAttribute("type2", nil)

            if seqBtn.icon then
                seqBtn.icon:SetTexture(GetCallSpellIcon(activeCall))
                seqBtn.icon:SetAlpha(1.0)
            end
            if seqBtn.border then
                local sr, sg, sb = GetActiveTotemColor()
                for _, p in ipairs(seqBtn.border) do
                    p:SetVertexColor(sr, sg, sb, 0.9)
                end
            end
            UpdateButtonCooldown(seqBtn, activeCall.id)
            return
        end
    end

    seqBtn.activeCall = nil
    seqBtn:SetAttribute("type1", nil)
    seqBtn:SetAttribute("spell", nil)
    seqBtn:SetAttribute("spell1", nil)
    seqBtn:SetAttribute("type2", nil)

    local macroText = GetSequenceMacroText()
    if macroText and macroText ~= "" then
        seqBtn:SetAttribute("type", "macro")
        seqBtn:SetAttribute("macrotext", macroText)
    else
        seqBtn:SetAttribute("type", nil)
        seqBtn:SetAttribute("macrotext", nil)
    end

    if seqBtn.icon then
        local spells = GetSequenceSpells()
        local firstSpell = spells[1]
        local tex = firstSpell and GetIconForTotem(firstSpell) or "Interface\\Icons\\INV_Misc_QuestionMark"
        seqBtn.icon:SetTexture(tex)
        seqBtn.icon:SetAlpha(1.0)
    end
    if seqBtn.border then
        for _, p in ipairs(seqBtn.border) do
            p:SetVertexColor(0, 0, 0, 0.85)
        end
    end
    UpdateButtonCooldown(seqBtn, nil)
end

local function RefreshAllArming(skipCacheRefresh)
    if InCombatLockdown and InCombatLockdown() then return end
    if not skipCacheRefresh then
        RefreshSpellBookCache()
    end

    local hasCalls = HasMultiCastCalls()
    if hasCalls and deferredCallPage then
        SfuiDB = SfuiDB or {}
        SfuiDB.totembar = SfuiDB.totembar or {}
        SfuiDB.totembar.activeCallPage = deferredCallPage
        deferredCallPage = nil
    end

    local activeCall = hasCalls and GetActiveCallEntry() or nil

    for _, element in ipairs(ELEMENTS) do
        local pending = deferredArm[element]
        deferredArm[element] = nil
        if hasCalls and activeCall then
            if type(pending) == "table" and pending.page then
                SetMultiCastAssignedSpell(pending.page, element, pending.id or 0)
            elseif type(pending) == "string" then
                local pendingID = (pending == NONE_TOTEM) and 0 or (TOTEM_SPELL_IDS[pending] or 0)
                SetMultiCastAssignedSpell(activeCall.page, element, pendingID)
            end
            local spellID, assignedName = GetMultiCastAssignedSpell(activeCall.page, element)
            ArmMainButton(element, assignedName, spellID)
        else
            local chosen = (type(pending) == "table" and pending.name) or pending
                or (SfuiDB and SfuiDB.totembar and SfuiDB.totembar.selectedTotems and SfuiDB.totembar.selectedTotems[element])
            ArmMainButton(element, chosen)
        end
    end

    UpdateCallOrSequenceButton()

    if recallBtn then
        if IsRecallKnown() then
            recallBtn:SetAttribute("type", "spell")
            recallBtn:SetAttribute("type1", "spell")
            recallBtn:SetAttribute("spell", RECALL_SPELL_ID)
            recallBtn:SetAttribute("spell1", RECALL_SPELL_ID)
            if recallBtn.icon then
                recallBtn.icon:SetTexture(GetRecallSpellIcon())
            end
            UpdateRecallButtonAlpha()
            UpdateButtonCooldown(recallBtn, RECALL_SPELL_ID)
        else
            recallBtn:SetAttribute("type", nil)
            recallBtn:SetAttribute("type1", nil)
            recallBtn:SetAttribute("spell", nil)
            recallBtn:SetAttribute("spell1", nil)
            UpdateButtonCooldown(recallBtn, nil)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Tooltip Helpers
-- ---------------------------------------------------------------------------
local function UpdateTotemTooltip(element, btn)
    if not btn or not btn.frame or not btn.frame.isHovered then return end
    if not GameTooltip or GameTooltip:GetOwner() ~= btn.frame then return end

    local er, eg, eb = unpack(ELEMENT_COLORS[element] or { 0.5, 0.5, 0.5 })
    GameTooltip:SetOwner(btn.frame, "ANCHOR_RIGHT")
    GameTooltip:SetText(element:lower() .. " totem", er, eg, eb)

    local current = activeState[element]
    local arm, armKnown = GetDefaultTotemForElement(element)
    if current then
        GameTooltip:AddLine("active: " .. current.name:lower(), 0.4, 1, 0.4)
        GameTooltip:AddLine("right-click: destroy active totem", 1, 0.4, 0.4)
    end
    if arm == NONE_TOTEM then
        GameTooltip:AddLine("selected: none (skipped)", 0.75, 0.75, 0.75)
    elseif armKnown then
        GameTooltip:AddLine("selected: " .. arm:lower(), 1, 1, 1)
        GameTooltip:AddLine("left-click: cast " .. arm:lower(), 0.8, 0.8, 0.8)
    else
        GameTooltip:AddLine("no totems learned for this element", 0.6, 0.6, 0.6)
    end

    local pending = deferredArm[element]
    if pending then
        local pendingName = type(pending) == "table" and pending.name or pending
        if pendingName then
            local label = (pendingName == NONE_TOTEM) and "none (skipped)" or pendingName:lower()
            GameTooltip:AddLine("pending after combat: " .. label, 1, 0.82, 0)
        end
    end

    local allEntries = GetKnownTotemEntries(element, true)
    if allEntries and #allEntries > 1 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("scroll wheel to select:", 0.5, 0.8, 1)
        for _, entry in ipairs(allEntries) do
            local label = (entry.name == NONE_TOTEM) and "none (skip)" or entry.name:lower()
            if entry.name == arm then
                GameTooltip:AddLine("  > " .. label, 1, 0.82, 0)
            else
                GameTooltip:AddLine("    " .. label, 0.6, 0.6, 0.6)
            end
        end
    end
    GameTooltip:Show()
end

UpdateCallTooltip = function(self)
    if not self or not self.isHovered or not GameTooltip then return end
    if GameTooltip:GetOwner() ~= self then return end

    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")

    if HasMultiCastCalls() then
        local activeCall = GetActiveCallEntry()
        local knownCalls = GetKnownCallPages()
        if activeCall then
            local callName = GetCallSpellName(activeCall):lower()
            GameTooltip:SetText(callName, 1, 1, 1)
            for _, element in ipairs(ELEMENTS) do
                local _, assignedName = GetMultiCastAssignedSpell(activeCall.page, element)
                local label = (assignedName and assignedName ~= NONE_TOTEM) and assignedName:lower() or "none (skipped)"
                local er, eg, eb = unpack(ELEMENT_COLORS[element] or { 0.8, 0.8, 0.8 })
                GameTooltip:AddLine("  " .. element:lower() .. ": " .. label, er, eg, eb)
            end

            local _, formattedKey = sfui.totembar.GetBoundKey()
            if formattedKey and formattedKey ~= "" then
                GameTooltip:AddLine("keybind: |cff00ffff" .. formattedKey:lower() .. "|r", 0.9, 0.9, 0.9)
            else
                GameTooltip:AddLine("keybind: |cff888888none (bind in options)|r", 0.9, 0.9, 0.9)
            end
            GameTooltip:AddLine("left-click: cast " .. callName, 0.7, 0.7, 0.7)

            if #knownCalls > 1 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine("scroll / right-click: switch call", 0.5, 0.8, 1)
                for _, entry in ipairs(knownCalls) do
                    local entryName = GetCallSpellName(entry):lower()
                    if entry.page == activeCall.page then
                        GameTooltip:AddLine("  > " .. entryName, 1, 0.82, 0)
                    else
                        GameTooltip:AddLine("    " .. entryName, 0.6, 0.6, 0.6)
                    end
                end
                if deferredCallPage and deferredCallPage ~= activeCall.page then
                    for _, entry in ipairs(knownCalls) do
                        if entry.page == deferredCallPage then
                            GameTooltip:AddLine("pending after combat: " .. GetCallSpellName(entry):lower(), 1, 0.82, 0)
                            break
                        end
                    end
                end
            end
        else
            GameTooltip:SetText("totem call", 1, 1, 1)
        end
    else
        GameTooltip:SetText("totem cast sequence", 1, 1, 1)
        local spells = GetSequenceSpells()
        if #spells > 0 then
            GameTooltip:AddLine("casts selected totems in sequence:", 0.8, 0.8, 0.8)
            for idx, sp in ipairs(spells) do
                GameTooltip:AddLine(string_format("  %d. %s", idx, sp:lower()), 0.6, 0.8, 1)
            end
        else
            GameTooltip:AddLine("no totems selected / learned", 0.6, 0.6, 0.6)
        end
        local _, formattedKey = sfui.totembar.GetBoundKey()
        if formattedKey and formattedKey ~= "" then
            GameTooltip:AddLine("keybind: |cff00ffff" .. formattedKey:lower() .. "|r", 0.9, 0.9, 0.9)
        else
            GameTooltip:AddLine("keybind: |cff888888none (bind in options)|r", 0.9, 0.9, 0.9)
        end
        GameTooltip:AddLine("left-click: cast sequence", 0.7, 0.7, 0.7)
    end
    GameTooltip:Show()
end

UpdateRecallTooltip = function(self)
    if not self or not self.isHovered or not GameTooltip then return end
    if GameTooltip:GetOwner() ~= self then return end

    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(GetRecallSpellName():lower(), 1, 1, 1)
    GameTooltip:AddLine("destroys all active totems and refunds mana", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("left-click: recall all totems", 0.7, 0.7, 0.7)
    GameTooltip:AddLine("macro: /click SfuiTotemRecallBtn", 0.5, 0.75, 0.85)
    GameTooltip:Show()
end

-- ---------------------------------------------------------------------------
-- Mouse Wheel Totem & Call Cycling
-- ---------------------------------------------------------------------------
local function CycleTotem(element, delta)
    local entries = GetKnownTotemEntries(element, true)
    if not entries or #entries <= 1 then return end

    local btn = buttons[element]
    local pending = deferredArm[element]
    local current = (type(pending) == "table" and pending.name)
        or (type(pending) == "string" and pending)
        or (btn and btn.selectedTotem)
        or (SfuiDB and SfuiDB.totembar and SfuiDB.totembar.selectedTotems and SfuiDB.totembar.selectedTotems[element])

    local currentIndex = 1
    for idx, entry in ipairs(entries) do
        if entry.name == current then
            currentIndex = idx
            break
        end
    end

    -- delta > 0: scroll up -> next totem; delta < 0: scroll down -> previous totem
    local nextIndex = currentIndex + (delta > 0 and 1 or -1)
    if nextIndex > #entries then
        nextIndex = 1
    elseif nextIndex < 1 then
        nextIndex = #entries
    end

    local chosen = entries[nextIndex]
    if not chosen then return end

    if InCombatLockdown and InCombatLockdown() then
        if HasMultiCastCalls() then
            local activeCall = GetActiveCallEntry()
            deferredArm[element] = {
                name = chosen.name,
                id   = chosen.id,
                page = activeCall and activeCall.page or 1,
            }
        else
            deferredArm[element] = chosen.name
            deferredSeqUpdate = true
            if btn then
                btn.selectedTotem = chosen.name
                btn.selectedSpellID = chosen.id or 0
                if not activeState[element] and btn.icon then
                    btn.icon:SetTexture(GetIconForTotem(chosen.name, chosen.id))
                    btn.icon:SetAlpha(REST_ALPHA)
                    UpdateButtonBorderAlpha(btn, true)
                end
            end
            SfuiDB = SfuiDB or {}
            SfuiDB.totembar = SfuiDB.totembar or {}
            SfuiDB.totembar.selectedTotems = SfuiDB.totembar.selectedTotems or {}
            SfuiDB.totembar.selectedTotems[element] = chosen.name
        end
    else
        if HasMultiCastCalls() then
            local activeCall = GetActiveCallEntry()
            if activeCall then
                SetMultiCastAssignedSpell(activeCall.page, element, chosen.id)
            end
            ArmMainButton(element, chosen.name, chosen.id)
            UpdateCallTooltip(seqBtn)
        else
            ArmMainButton(element, chosen.name, chosen.id)
            UpdateCallOrSequenceButton()
        end
    end

    UpdateTotemTooltip(element, btn)
end

CycleCallPage = function(delta)
    local knownCalls = GetKnownCallPages()
    if #knownCalls <= 1 then return end

    local activeCall = GetActiveCallEntry()
    local currentPage = deferredCallPage or (activeCall and activeCall.page) or knownCalls[1].page
    local currentIndex = 1
    for idx, entry in ipairs(knownCalls) do
        if entry.page == currentPage then
            currentIndex = idx
            break
        end
    end

    local nextIndex = currentIndex + (delta > 0 and 1 or -1)
    if nextIndex > #knownCalls then
        nextIndex = 1
    elseif nextIndex < 1 then
        nextIndex = #knownCalls
    end

    local nextCall = knownCalls[nextIndex]
    if not nextCall then return end

    if InCombatLockdown and InCombatLockdown() then
        deferredCallPage = nextCall.page
        UpdateCallTooltip(seqBtn)
        return
    end

    SfuiDB = SfuiDB or {}
    SfuiDB.totembar = SfuiDB.totembar or {}
    SfuiDB.totembar.activeCallPage = nextCall.page
    deferredCallPage = nil
    RefreshAllArming(true)
    UpdateCallTooltip(seqBtn)
end

-- ---------------------------------------------------------------------------
-- Combat Handlers
-- ---------------------------------------------------------------------------
local CreateTotemBar

local function OnCombatStart()
end

local function OnCombatEnd()
    if not bar then
        CreateTotemBar()
    end
    if deferredSettingsUpdate or deferredSeqUpdate or deferredCallPage ~= nil or next(deferredArm) then
        deferredSettingsUpdate = false
        deferredSeqUpdate = false
        sfui.totembar.ApplySettings()
    end
    for slot = 1, 4 do
        local element = SLOT_TO_ELEMENT[slot]
        if element then
            local present, name, startTime, duration, icon, spellID = SafeTotemInfo(slot)
            if present == false then
                SetInactive(element)
            elseif present == true then
                local current = activeState[element]
                local activeName = (name and name ~= "") and name or (current and current.name) or DEFAULT_TOTEMS[element]
                local activeStart, activeDur = SanitizeTimeAndDuration(activeName, startTime, duration, current)
                SetActive(element, activeName, activeStart, activeDur, icon, spellID)
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- Build Main Totem Bar
-- ---------------------------------------------------------------------------
function CreateTotemBar()
    if bar then return end
    if InCombatLockdown and InCombatLockdown() then
        deferredSettingsUpdate = true
        return
    end

    local cfg = (SfuiDB and SfuiDB.totembar) or {}
    local bSize = cfg.size or 36
    local spacing = cfg.spacing or 4

    bar = CreateFrame("Frame", "SfuiTotemBar", UIParent)
    bar:SetSize(4 * bSize + 3 * spacing + 8, bSize + 8)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)

    local pos = cfg.pos or { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 88 }
    bar:SetPoint(pos.point or "BOTTOM", UIParent, pos.relPoint or "BOTTOM", pos.x or 0, pos.y or 88)

    local font = GetFontPath()
    local fontSize = math.max(9, math.min(14, math.floor(bSize * 0.32 + 0.5)))

    for i, element in ipairs(ELEMENTS) do
        local b = CreateFrame("Button", "SfuiTotemBtn_" .. element, bar, "SecureActionButtonTemplate")
        b:SetSize(bSize, bSize)
        b:SetPoint("LEFT", bar, "LEFT", 4 + (i - 1) * (bSize + spacing), 0)
        b:EnableMouse(true)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:Hide()

        local colorByElement = ShouldColorByElement()
        local er, eg, eb
        if colorByElement then
            er, eg, eb = unpack(ELEMENT_COLORS[element])
        else
            er, eg, eb = 0, 0, 0
        end
        local chosen, isKnown, chosenID = GetDefaultTotemForElement(element)

        local icon = SkinTotemButton(b, chosen ~= NONE_TOTEM and GetIconForTotem(chosen, chosenID) or nil, er, eg, eb)
        icon:SetAlpha((chosen ~= NONE_TOTEM and isKnown) and REST_ALPHA or (chosen == NONE_TOTEM and 0 or 0.28))

        local cooldown = CreateFrame("Cooldown", "SfuiTotemBtn_" .. element .. "Cooldown", b, "CooldownFrameTemplate")
        cooldown:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
        cooldown:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
        if cooldown.SetDrawEdge then cooldown:SetDrawEdge(false) end
        if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(true) end
        cooldown:SetFrameLevel(b:GetFrameLevel() + 2)
        cooldown:Hide()

        local overlay = CreateFrame("Frame", nil, b)
        overlay:SetAllPoints(b)
        overlay:EnableMouse(false)
        overlay:SetFrameLevel(cooldown:GetFrameLevel() + 5)
        b.overlay = overlay

        local emptyText = overlay:CreateFontString(nil, "OVERLAY", nil, 6)
        emptyText:SetPoint("CENTER", overlay, "CENTER", 0, 0)
        emptyText:SetFont(font, math.max(10, fontSize), "OUTLINE")
        emptyText:SetTextColor(0.55, 0.55, 0.55, 0.9)
        emptyText:SetText("-")
        if chosen == NONE_TOTEM then
            emptyText:Show()
        else
            emptyText:Hide()
        end

        local timerText = overlay:CreateFontString(nil, "OVERLAY", nil, 7)
        timerText:SetPoint("BOTTOM", overlay, "BOTTOM", 0, 2)
        timerText:SetFont(font, fontSize, "OUTLINE")
        timerText:SetTextColor(1, 1, 1, 1)
        timerText:SetShadowOffset(1, -1)
        timerText:SetShadowColor(0, 0, 0, 1)
        timerText:Hide()

        local ar, ag, ab
        if colorByElement and ELEMENT_COLORS[element] then
            ar, ag, ab = unpack(ELEMENT_COLORS[element])
        else
            ar, ag, ab = GetActiveTotemColor()
        end
        local activeBorder = AddBorder(overlay, ar, ag, ab, 1, 6)
        for _, p in ipairs(activeBorder) do p:SetAlpha(0) end

        if sfui.common and sfui.common.sync_masque then
            sfui.common.sync_masque(b, { Icon = icon, Cooldown = cooldown })
        end

        b:HookScript("OnEnter", function(self)
            self.isHovered = true
            UpdateTotemTooltip(element, buttons[element] or { frame = self })
        end)

        b:HookScript("OnLeave", function(self)
            self.isHovered = false
            sfui.common.hide_tooltip()
        end)

        b:EnableMouseWheel(true)
        b:HookScript("OnMouseWheel", function(_, delta)
            CycleTotem(element, delta)
        end)

        b:HookScript("PostClick", function(_, clickedBtn, down)
            if down then return end
            if clickedBtn == "RightButton" then
                SetInactive(element)
            else
                local now = GetTime()
                lastRecallCastTime = 0
                lastPlayerCastTime = now
                lastElementClickTime[element] = now
            end
        end)

        buttons[element] = {
            frame           = b,
            icon            = icon,
            cooldown        = cooldown,
            overlay         = overlay,
            emptyText       = emptyText,
            timerText       = timerText,
            border          = b.border,
            activeBorder    = activeBorder,
            selectedTotem   = chosen,
            selectedSpellID = chosenID or 0,
            element         = element,
        }

        UpdateButtonBorderAlpha(buttons[element], isKnown)
        ArmMainButton(element, chosen, chosenID)
    end

    -- Call / Sequence Secure Action Button (SfuiTotemSequenceBtn)
    if not seqBtn then
        seqBtn = CreateFrame("Button", "SfuiTotemSequenceBtn", UIParent, "SecureActionButtonTemplate")
        seqBtn:RegisterForClicks("AnyUp", "AnyDown")
        local icon = SkinTotemButton(seqBtn, "Interface\\Icons\\INV_Misc_QuestionMark", 0, 0, 0)
        seqBtn.icon = icon

        local cooldown = CreateFrame("Cooldown", "SfuiTotemSequenceBtnCooldown", seqBtn, "CooldownFrameTemplate")
        cooldown:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
        cooldown:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
        if cooldown.SetDrawEdge then cooldown:SetDrawEdge(false) end
        if cooldown.SetHideCountdownNumbers then cooldown:SetHideCountdownNumbers(true) end
        cooldown:SetFrameLevel(seqBtn:GetFrameLevel() + 2)
        cooldown:Hide()
        seqBtn.cooldown = cooldown

        if sfui.common and sfui.common.sync_masque then
            sfui.common.sync_masque(seqBtn, { Icon = icon, Cooldown = cooldown })
        end

        if _G.SfuiClassUtilityBtn then
            _G.SfuiClassUtilityBtn:SetAttribute("type", "click")
            _G.SfuiClassUtilityBtn:SetAttribute("clickbutton", seqBtn)
        end

        seqBtn:HookScript("OnEnter", function(self)
            self.isHovered = true
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                UpdateCallTooltip(self)
            end
        end)

        seqBtn:HookScript("OnLeave", function(self)
            self.isHovered = false
            sfui.common.hide_tooltip()
        end)

        seqBtn:EnableMouseWheel(true)
        seqBtn:HookScript("OnMouseWheel", function(_, delta)
            if HasMultiCastCalls() then
                CycleCallPage(delta)
            end
        end)

        seqBtn:HookScript("PostClick", function(_, clickedBtn, down)
            if down then return end
            if clickedBtn == "RightButton" then
                if HasMultiCastCalls() then
                    CycleCallPage(1)
                end
                return
            end
            local now = GetTime()
            lastRecallCastTime = 0
            lastPlayerCastTime = now
            if seqBtn.activeCall then
                lastCallCastPage = seqBtn.activeCall.page
                lastCallCastTime = now
            end
        end)
    end

    -- Totemic Recall Secure Action Button (SfuiTotemRecallBtn)
    if not recallBtn then
        recallBtn = CreateFrame("Button", "SfuiTotemRecallBtn", bar, "SecureActionButtonTemplate")
        recallBtn:SetSize(bSize, bSize)
        recallBtn:EnableMouse(true)
        recallBtn:RegisterForClicks("AnyUp", "AnyDown")
        local rIcon = SkinTotemButton(recallBtn, GetRecallSpellIcon(), 0, 0, 0)
        recallBtn.icon = rIcon
        recallBtn:Hide()

        local rCooldown = CreateFrame("Cooldown", "SfuiTotemRecallBtnCooldown", recallBtn, "CooldownFrameTemplate")
        rCooldown:SetPoint("TOPLEFT", rIcon, "TOPLEFT", 0, 0)
        rCooldown:SetPoint("BOTTOMRIGHT", rIcon, "BOTTOMRIGHT", 0, 0)
        if rCooldown.SetDrawEdge then rCooldown:SetDrawEdge(false) end
        if rCooldown.SetHideCountdownNumbers then rCooldown:SetHideCountdownNumbers(true) end
        rCooldown:SetFrameLevel(recallBtn:GetFrameLevel() + 2)
        rCooldown:Hide()
        recallBtn.cooldown = rCooldown

        if sfui.common and sfui.common.sync_masque then
            sfui.common.sync_masque(recallBtn, { Icon = rIcon, Cooldown = rCooldown })
        end

        recallBtn:HookScript("OnEnter", function(self)
            self.isHovered = true
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                UpdateRecallTooltip(self)
            end
        end)

        recallBtn:HookScript("OnLeave", function(self)
            self.isHovered = false
            sfui.common.hide_tooltip()
        end)

        recallBtn:HookScript("PostClick", function(_, _, down)
            if down then return end
            HandleTotemicRecall(GetTime())
        end)
    end

    -- Movable drag overlay
    dragOverlay = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    dragOverlay:SetAllPoints()
    dragOverlay:SetFrameStrata("DIALOG")
    dragOverlay:EnableMouse(true)
    dragOverlay:RegisterForDrag("LeftButton")
    dragOverlay:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        tile = false, tileSize = 0, edgeSize = 1,
        insets = { left = 0, right = 0, top = 0, bottom = 0 },
    })
    dragOverlay:SetBackdropColor(0, 0.6, 0.3, 0.35)
    dragOverlay:SetBackdropBorderColor(0, 1, 0.5, 0.9)

    local dragText = dragOverlay:CreateFontString(nil, "OVERLAY")
    dragText:SetPoint("CENTER", 0, 0)
    dragText:SetFont(font, 10, "OUTLINE")
    dragText:SetTextColor(1, 1, 1)
    dragText:SetText("totem bar (drag)")

    dragOverlay:SetScript("OnDragStart", function()
        if InCombatLockdown and InCombatLockdown() then return end
        bar:SetMovable(true)
        bar:StartMoving()
    end)
    dragOverlay:SetScript("OnDragStop", function()
        bar:StopMovingOrSizing()
        bar:SetUserPlaced(false)
        local pt, _, relPt, x, y = bar:GetPoint(1)
        SfuiDB = SfuiDB or {}
        SfuiDB.totembar = SfuiDB.totembar or {}
        SfuiDB.totembar.pos = {
            point    = pt or "BOTTOM",
            relPoint = relPt or "BOTTOM",
            x        = math_floor((x or 0) + 0.5),
            y        = math_floor((y or 0) + 0.5),
        }
    end)
    dragOverlay:Hide()

    if sfui.movers and sfui.movers.Register then
        sfui.movers.Register(bar, {
            key = "totembar",
            label = "totem bar",
            preferredPoint = "BOTTOM",
            customSize = function()
                return bar:GetWidth(), bar:GetHeight()
            end,
            getPoint = function()
                local p = (SfuiDB and SfuiDB.totembar and SfuiDB.totembar.pos) or { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 88 }
                return p.point or "BOTTOM", UIParent, p.relPoint or "BOTTOM", p.x or 0, p.y or 88
            end,
            setPoint = function(point, relTo, relPoint, x, y)
                SfuiDB = SfuiDB or {}
                SfuiDB.totembar = SfuiDB.totembar or {}
                SfuiDB.totembar.pos = { point = point, relPoint = relPoint, x = x, y = y }
                sfui.totembar.ApplySettings()
            end,
            resetPosition = function()
                sfui.totembar.ResetPosition()
            end,
            isEnabled = function()
                return bar ~= nil and not (SfuiDB and SfuiDB.totembar and SfuiDB.totembar.enabled == false)
            end,
            onEnterEditMode = function()
                bar:Show()
                bar:SetAlpha(1)
            end,
            onExitEditMode = function()
                sfui.totembar.ApplySettings()
            end,
        })
    end

    sfui.totembar.ApplySettings()
end

-- ---------------------------------------------------------------------------
-- OnUpdate Loop (Throttled Active Totem Timers)
-- ---------------------------------------------------------------------------
local totemTickerActive = false

local function OnTotemUpdate(_)
    if not next(activeState) then
        if SyncTotemTicker then SyncTotemTicker() end
        return
    end

    -- Countdown timer updates on active totems
    local now = GetTime()
    local showTimer = ShouldShowTimerText()
    for i = 1, #ELEMENTS do
        local element = ELEMENTS[i]
        local state = activeState[element]
        if state then
            local rem = GetElementTimeLeft(element, state, now)
            if rem <= 0 then
                SetInactive(element)
            else
                local btn = buttons[element]
                if btn and btn.timerText then
                    if showTimer then
                        local formatted = FormatTime(rem)
                        if btn._lastTimerStr ~= formatted then
                            btn._lastTimerStr = formatted
                            btn.timerText:SetText(formatted)
                        end
                        if not btn.timerText:IsShown() then
                            btn.timerText:Show()
                        end
                    else
                        if btn.timerText:IsShown() then
                            btn._lastTimerStr = nil
                            btn.timerText:SetText("")
                            btn.timerText:Hide()
                        end
                    end
                end
            end
        end
    end
    if not next(activeState) and SyncTotemTicker then
        SyncTotemTicker()
    end
end

SyncTotemTicker = function()
    local want = next(activeState) ~= nil
    if want == totemTickerActive then return end
    totemTickerActive = want
    if want then
        if sfui.events and sfui.events.RegisterUpdate then
            sfui.events.RegisterUpdate("TotemBar", 0.2, OnTotemUpdate)
        end
    else
        if sfui.events and sfui.events.UnregisterUpdate then
            sfui.events.UnregisterUpdate("TotemBar")
        end
    end
end

-- ---------------------------------------------------------------------------
-- Event Handlers
-- ---------------------------------------------------------------------------
local function OnSpellcastSucceeded(_, unit, castGUID, spellID)
    if not (issecretvalue and issecretvalue(unit)) and unit ~= "player" then return end

    local now = GetTime()

    local id = nil
    if not (issecretvalue and issecretvalue(spellID)) and type(spellID) == "number" then
        id = spellID
    elseif not (issecretvalue and issecretvalue(castGUID)) and type(castGUID) == "number" then
        id = castGUID
    end

    if id == RECALL_SPELL_ID then
        HandleTotemicRecall(now)
        return
    end

    if id and CALL_PAGE_BY_ID[id] then
        lastRecallCastTime = 0
        lastPlayerCastTime = now
        lastCallCastPage = CALL_PAGE_BY_ID[id]
        lastCallCastTime = now
        return
    end

    local spellName = id and sfui.common.get_spell_name(id)
    if not spellName or (issecretvalue and issecretvalue(spellName)) or spellName == "" then
        spellName = nil
        if not (issecretvalue and issecretvalue(castGUID)) and type(castGUID) == "string" and TOTEM_ELEMENT[castGUID] then
            spellName = castGUID
        elseif not (issecretvalue and issecretvalue(spellID)) and type(spellID) == "string" and TOTEM_ELEMENT[spellID] then
            spellName = spellID
        end
    end
    if not spellName or spellName == "" then return end

    if spellName == "Totemic Call" or spellName == "Totemic Recall" then
        HandleTotemicRecall(now)
        return
    end

    lastRecallCastTime = 0
    lastPlayerCastTime = now

    local element = TOTEM_ELEMENT[spellName] or TOTEM_ELEMENT[StripRank(spellName)]
    if element then
        local duration = TOTEM_DURATIONS[spellName] or TOTEM_DURATIONS[StripRank(spellName)] or 120
        SetActive(element, spellName, now, duration, nil, id)
    end
end

local function OnPlayerTotemUpdate(_, slot)
    if issecretvalue and issecretvalue(slot) then return end
    slot = tonumber(slot)
    if not slot or slot < 1 or slot > 4 then return end

    local element = SLOT_TO_ELEMENT[slot]
    if not element then return end

    local present, name, startTime, duration, icon, spellID = SafeTotemInfo(slot)
    if present == false then
        SetInactive(element)
    elseif present == true then
        local current = activeState[element]
        local activeName = (name and name ~= "") and name or (current and current.name) or DEFAULT_TOTEMS[element]
        local activeStart, activeDur = SanitizeTimeAndDuration(activeName, startTime, duration, current)
        SetActive(element, activeName, activeStart, activeDur, icon, spellID)
    else
        -- present == nil: GetTotemInfo returned secret values (e.g. inside an instance).
        -- PLAYER_TOTEM_UPDATE slot is non-secret: if a player spellcast or totem click just
        -- occurred on this tick, activate the selected totem for this slot; otherwise if the
        -- slot updated with no recent player cast, the existing totem expired or was destroyed.
        local now = GetTime()
        if lastRecallCastTime > 0 and (now - lastRecallCastTime) <= 0.5 then
            SetInactive(element)
            return
        end
        if lastCallCastPage and (now - lastCallCastTime) <= 0.5 then
            local assignedID, assignedName = GetMultiCastAssignedSpell(lastCallCastPage, element)
            if assignedID and assignedID > 0 and assignedName and assignedName ~= NONE_TOTEM then
                local slotTex = GetMultiCastSlotTexture(lastCallCastPage, element)
                local activeDur = TOTEM_DURATIONS[assignedName] or TOTEM_DURATIONS[StripRank(assignedName)] or 120
                SetActive(element, assignedName, now, activeDur, slotTex, assignedID)
            end
            return
        end
        local recentCast = (now - (lastPlayerCastTime or 0)) <= 0.35
            or (lastElementClickTime[element] and (now - lastElementClickTime[element]) <= 0.35)
        if recentCast then
            local btn = buttons[element]
            local activeName = (btn and btn.selectedTotem)
                or (activeState[element] and activeState[element].name)
                or GetDefaultTotemForElement(element)
            local activeID = (btn and btn.selectedSpellID) or (activeState[element] and activeState[element].spellID)
            if activeName and activeName ~= NONE_TOTEM then
                local activeDur = TOTEM_DURATIONS[activeName] or TOTEM_DURATIONS[StripRank(activeName)] or 120
                SetActive(element, activeName, now, activeDur, nil, activeID)
            end
        elseif activeState[element] then
            SetInactive(element)
        end
    end
end

local _scratchActiveTotem = { applications = 1 }

function sfui.totembar.GetActiveTotemByName(spellName)
    if not spellName or (issecretvalue and issecretvalue(spellName)) or spellName == "" then return nil end
    local now = GetTime()
    local nameLen = #spellName
    for i = 1, #ELEMENTS do
        local st = activeState[ELEMENTS[i]]
        if st and st.name and st.duration and st.startTime then
            if st.name == spellName or st.name:sub(1, nameLen) == spellName then
                local exp = st.startTime + st.duration
                if exp > now then
                    _scratchActiveTotem.name           = spellName
                    _scratchActiveTotem.icon           = st.icon or GetIconForTotem(st.name, st.spellID)
                    _scratchActiveTotem.duration       = st.duration
                    _scratchActiveTotem.expirationTime = exp
                    _scratchActiveTotem.applications   = 1
                    return _scratchActiveTotem
                end
            end
        end
    end
    return nil
end

local function OnPlayerEnteringWorld()
    if not bar then
        CreateTotemBar()
    else
        sfui.totembar.ApplySettings()
    end
    if not InCombatLockdown() then
        if SfuiDB and SfuiDB.totembar and SfuiDB.totembar.keybind then
            local k1 = sfui.totembar.GetBoundKey()
            if not k1 or k1 == "" then
                sfui.totembar.SetKeybind(SfuiDB.totembar.keybind)
            end
        end
    end
    for slot = 1, 4 do
        OnPlayerTotemUpdate(nil, slot)
    end
end

local function OnBindingsUpdated()
    if GetBindingKey then
        local k1 = sfui.totembar.GetBoundKey()
        SfuiDB = SfuiDB or {}
        SfuiDB.totembar = SfuiDB.totembar or {}
        SfuiDB.totembar.keybind = (k1 and k1 ~= "") and k1 or nil
        SfuiDB.classUtilityKeybind = (k1 and k1 ~= "") and k1 or nil
    end
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------
local function ParkButtonOffscreen(btn)
    if not btn then return end
    btn:SetParent(UIParent)
    btn:ClearAllPoints()
    btn:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", -1000, -1000)
    btn:SetSize(1, 1)
    btn:SetAlpha(0)
    btn:EnableMouse(true)
    btn:Show()
end

function sfui.totembar.ApplySettings()
    if not bar then return end
    if InCombatLockdown and InCombatLockdown() then
        deferredSettingsUpdate = true
        return
    end
    local cfg = (SfuiDB and SfuiDB.totembar) or {}

    if cfg.enabled == false then
        bar:Hide()
        return
    end

    local blizzTotemFrame = _G.TotemFrame
    if blizzTotemFrame then
        if blizzTotemFrame.UnregisterAllEvents then
            blizzTotemFrame:UnregisterAllEvents()
        end
        if blizzTotemFrame.totemPool and blizzTotemFrame.totemPool.ReleaseAll then
            blizzTotemFrame.totemPool:ReleaseAll()
        end
        if blizzTotemFrame.Hide then
            blizzTotemFrame:Hide()
        end
    end

    RefreshSpellBookCache()

    local bSize = cfg.size or 36
    local spacing = cfg.spacing or 4
    local hasCalls = HasMultiCastCalls()
    local showCallOnLeft = hasCalls and (cfg.showCallButton ~= false)
    local showSeqOnRight = (not hasCalls) and (cfg.showSequenceButton == true)
    local recallKnown = IsRecallKnown()
    local showRecallOnRight = recallKnown and (cfg.showRecallButton ~= false)

    local visibleCount = 0
    local visibleElements = {}
    for _, element in ipairs(ELEMENTS) do
        local known = GetKnownTotems(element)
        local isLearned = (known and #known > 0) or (activeState[element] ~= nil)
        if isLearned then
            visibleCount = visibleCount + 1
            visibleElements[element] = true
        else
            visibleElements[element] = false
        end
    end

    if visibleCount == 0 and not showCallOnLeft and not showRecallOnRight and not isUnlocked then
        bar:Hide()
        ParkButtonOffscreen(seqBtn)
        if recallBtn then
            if recallKnown then
                ParkButtonOffscreen(recallBtn)
            else
                recallBtn:SetParent(UIParent)
                recallBtn:Hide()
            end
        end
        RefreshAllArming(true)
        return
    end

    bar:Show()

    local showSeqOnBar = showSeqOnRight and (visibleCount > 0)
    local totalBtns = (showCallOnLeft and 1 or 0) + visibleCount + (showSeqOnBar and 1 or 0) + (showRecallOnRight and 1 or 0)
    local barWidth
    if totalBtns > 0 then
        barWidth = totalBtns * bSize + math.max(0, totalBtns - 1) * spacing + 8
    else
        barWidth = bSize + 8
    end
    bar:SetSize(barWidth, bSize + 8)

    local font = GetFontPath()
    local fontSize = math.max(9, math.min(14, math.floor(bSize * 0.32 + 0.5)))
    local showTimer = ShouldShowTimerText()
    local colorByElement = ShouldColorByElement()

    local btnIndex = 0
    if showCallOnLeft and seqBtn then
        seqBtn:SetParent(bar)
        seqBtn:ClearAllPoints()
        seqBtn:SetPoint("LEFT", bar, "LEFT", 4 + btnIndex * (bSize + spacing), 0)
        seqBtn:SetSize(bSize, bSize)
        seqBtn:SetAlpha(1.0)
        seqBtn:EnableMouse(true)
        seqBtn:Show()
        btnIndex = btnIndex + 1
    end

    for _, element in ipairs(ELEMENTS) do
        local btn = buttons[element]
        if btn and btn.frame then
            if visibleElements[element] then
                btn.frame:ClearAllPoints()
                btn.frame:SetPoint("LEFT", bar, "LEFT", 4 + btnIndex * (bSize + spacing), 0)
                btn.frame:SetSize(bSize, bSize)
                btn.frame:Show()
                btnIndex = btnIndex + 1

                local selected, isKnown = GetDefaultTotemForElement(element)
                local er, eg, eb
                if colorByElement then
                    er, eg, eb = unpack(ELEMENT_COLORS[element])
                else
                    er, eg, eb = 0, 0, 0
                end
                if btn.border then
                    for _, p in ipairs(btn.border) do p:SetVertexColor(er, eg, eb, 1) end
                end
                UpdateButtonBorderAlpha(btn, selected ~= NONE_TOTEM and isKnown)

                if btn.emptyText then
                    btn.emptyText:SetFont(font, math.max(10, fontSize), "OUTLINE")
                end
                if btn.timerText then
                    btn.timerText:SetFont(font, fontSize, "OUTLINE")
                    if showTimer then
                        if activeState[element] then
                            btn.timerText:Show()
                        end
                    else
                        btn._lastTimerStr = nil
                        btn.timerText:SetText("")
                        btn.timerText:Hide()
                    end
                end
            else
                btn.frame:ClearAllPoints()
                btn.frame:Hide()
                StopActiveGlow(btn)
                if btn.timerText then
                    btn._lastTimerStr = nil
                    btn.timerText:SetText("")
                    btn.timerText:Hide()
                end
            end
        end
    end

    if showSeqOnBar and seqBtn then
        seqBtn:SetParent(bar)
        seqBtn:ClearAllPoints()
        seqBtn:SetPoint("LEFT", bar, "LEFT", 4 + btnIndex * (bSize + spacing), 0)
        seqBtn:SetSize(bSize, bSize)
        seqBtn:SetAlpha(1.0)
        seqBtn:EnableMouse(true)
        seqBtn:Show()
        btnIndex = btnIndex + 1
    elseif not showCallOnLeft then
        ParkButtonOffscreen(seqBtn)
    end

    if recallBtn then
        if showRecallOnRight then
            recallBtn:SetParent(bar)
            recallBtn:ClearAllPoints()
            recallBtn:SetPoint("LEFT", bar, "LEFT", 4 + btnIndex * (bSize + spacing), 0)
            recallBtn:SetSize(bSize, bSize)
            recallBtn:SetAlpha(1.0)
            recallBtn:EnableMouse(true)
            recallBtn:Show()
        elseif recallKnown then
            ParkButtonOffscreen(recallBtn)
        else
            recallBtn:SetParent(UIParent)
            recallBtn:Hide()
        end
    end

    UpdateActiveColors()
    RefreshAllArming(true)
end

function sfui.totembar.GetBoundKey()
    if sfui.keybinds and sfui.keybinds.GetClassUtilityKey then
        return sfui.keybinds.GetClassUtilityKey()
    end
    return nil, ""
end

function sfui.totembar.SetKeybind(newKey)
    if sfui.keybinds and sfui.keybinds.SetClassUtilityKey then
        return sfui.keybinds.SetClassUtilityKey(newKey)
    end
    return false
end

function sfui.totembar.UnbindKey()
    if sfui.keybinds and sfui.keybinds.UnbindClassUtilityKey then
        return sfui.keybinds.UnbindClassUtilityKey()
    end
    return false
end

function sfui.totembar.GetSequenceMacroText()
    return GetSequenceMacroText()
end

function sfui.totembar.GetSequenceSpells()
    return GetSequenceSpells()
end

function sfui.totembar.ToggleUnlock()
    if not bar or not dragOverlay then return false end
    isUnlocked = not isUnlocked
    if isUnlocked then
        dragOverlay:Show()
        if sfui.common and sfui.common.print then
            sfui.common.print("totem bar unlocked (drag to reposition).")
        end
    else
        dragOverlay:Hide()
        if sfui.common and sfui.common.print then
            sfui.common.print("totem bar locked.")
        end
    end
    sfui.totembar.ApplySettings()
    return isUnlocked
end

function sfui.totembar.ResetPosition()
    if not bar then return end
    if InCombatLockdown and InCombatLockdown() then
        if sfui.common and sfui.common.print then
            sfui.common.print("cannot reset totem bar position in combat.")
        end
        return
    end
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 88)
    bar:SetUserPlaced(false)
    SfuiDB = SfuiDB or {}
    SfuiDB.totembar = SfuiDB.totembar or {}
    SfuiDB.totembar.pos = { point = "BOTTOM", relPoint = "BOTTOM", x = 0, y = 88 }
    if sfui.common and sfui.common.print then
        sfui.common.print("totem bar position reset to default.")
    end
end

local _totemDebug = {}
function sfui.totembar.GetDebugInfo()
    local activeCount = 0
    for _, el in ipairs(ELEMENTS) do
        if activeState[el] then activeCount = activeCount + 1 end
    end
    _totemDebug.enabled      = (SfuiDB and SfuiDB.totembar and SfuiDB.totembar.enabled ~= false)
    _totemDebug.activeTotems = activeCount
    _totemDebug.isUnlocked   = isUnlocked
    _totemDebug.frameCreated = bar ~= nil
    return _totemDebug
end
sfui.totembar_debug_info = sfui.totembar.GetDebugInfo

if sfui.RegisterModule then
    sfui.RegisterModule("totembar", sfui.totembar)
end

function sfui.totembar.UpdateActiveColors()
    UpdateActiveColors()
end


-- ---------------------------------------------------------------------------
-- Registration with Central Event Dispatcher
-- ---------------------------------------------------------------------------
if sfui.events then
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", OnPlayerEnteringWorld)
    sfui.events.RegisterEvent("PLAYER_REGEN_DISABLED", OnCombatStart)
    sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED", OnCombatEnd)
    sfui.events.RegisterEvent("PLAYER_TOTEM_UPDATE", OnPlayerTotemUpdate)
    sfui.events.RegisterEvent("SPELLS_CHANGED", function()
        if InCombatLockdown and InCombatLockdown() then
            deferredSettingsUpdate = true
        else
            sfui.totembar.ApplySettings()
        end
    end)
    sfui.events.RegisterEvent("LEARNED_SPELL_IN_TAB", function()
        if InCombatLockdown and InCombatLockdown() then
            deferredSettingsUpdate = true
        else
            sfui.totembar.ApplySettings()
        end
    end)
    sfui.events.RegisterEvent("PLAYER_TALENT_UPDATE", function()
        UpdateActiveColors()
        if InCombatLockdown and InCombatLockdown() then
            deferredSettingsUpdate = true
        else
            sfui.totembar.ApplySettings()
        end
    end)
    sfui.events.RegisterEvent("CHARACTER_POINTS_CHANGED", function()
        if InCombatLockdown and InCombatLockdown() then
            deferredSettingsUpdate = true
        else
            sfui.totembar.ApplySettings()
        end
    end)
    sfui.events.RegisterEvent("UPDATE_MULTI_CAST_ACTIONBAR", function()
        if InCombatLockdown and InCombatLockdown() then
            deferredSettingsUpdate = true
        else
            sfui.totembar.ApplySettings()
        end
    end)
    sfui.events.RegisterEvent("SPELL_UPDATE_COOLDOWN", UpdateSpecialCooldowns)
    sfui.events.RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN", UpdateSpecialCooldowns)
    sfui.events.RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", OnSpellcastSucceeded)
    SyncTotemTicker()
    sfui.events.RegisterEvent("UPDATE_BINDINGS", OnBindingsUpdated)
    if sfui.events.RegisterMessage then
        sfui.events.RegisterMessage("SFUI_SPEC_CHANGED", UpdateActiveColors)
        sfui.events.RegisterMessage("SFUI_SPEC_COLORS_UPDATED", UpdateActiveColors)
    end
end
