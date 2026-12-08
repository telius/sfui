local addonName, addon = ...
sfui.highest = sfui.highest or {}

local _G = _G
local common = sfui.common
local GetItemInfo = sfui.common.get_item_info
local C_TooltipInfo = _G.C_TooltipInfo
local UnitLevel = _G.UnitLevel
local tonumber = _G.tonumber
local tostring = _G.tostring
local type = _G.type
local pairs = _G.pairs
local ipairs = _G.ipairs
local rawget = _G.rawget
local setmetatable = _G.setmetatable
local wipe = _G.wipe

local FROSTBANE_TALENT_ID = 455993
local BREATH_OF_SINDRAGOSA_ID_1 = 1249658
local BREATH_OF_SINDRAGOSA_ID_2 = 152279

local function isClassicOrVanilla()
    return not sfui.isRetail
end
sfui.highest.isClassicOrVanilla = isClassicOrVanilla

-- ══════════════════════════════════════════════════════════════════════════════
-- Authoritative Spec Equipment Scoring Rules & Engine Initialization
-- ══════════════════════════════════════════════════════════════════════════════
if sfui.highest.rules then
    if isClassicOrVanilla() then
        if sfui.highest.classic_rules then
            for sID, cRule in pairs(sfui.highest.classic_rules) do
                sfui.highest.rules[sID] = cRule
            end
        end
    end

    setmetatable(sfui.highest.rules, {
        __index = function(t, k)
            if isClassicOrVanilla() then
                local b = sfui.talents.SPEC_BRIDGE[k]
                if b and sfui.highest.classic_rules then
                    if b.camelotID and sfui.highest.classic_rules[b.camelotID] then return sfui.highest.classic_rules
                        [b.camelotID] end
                    if b.retailID and sfui.highest.classic_rules[b.retailID] then return sfui.highest.classic_rules
                        [b.retailID] end
                    if b.classID and sfui.highest.classic_rules[b.classID] then return sfui.highest.classic_rules
                        [b.classID] end
                end
            end
            local nk = tonumber(k)
            if nk and rawget(t, nk) then return rawget(t, nk) end
            return nil
        end,
    })
end

--- Resolves the authoritative equipment scoring rule for a spec - Instant O(1)
--- @param specID number|string
--- @return table|nil
function sfui.highest.GetRule(specID)
    if not specID or not sfui.highest.rules then return nil end
    local r = sfui.highest.rules[specID]
    if r then return r end
    if isClassicOrVanilla() then
        local b = sfui.talents.SPEC_BRIDGE[specID]
        if b then
            if b.camelotID and sfui.highest.rules[b.camelotID] then return sfui.highest.rules[b.camelotID] end
            if b.retailID and sfui.highest.rules[b.retailID] then return sfui.highest.rules[b.retailID] end
            if b.classID and sfui.highest.rules[b.classID] then return sfui.highest.rules[b.classID] end
        end
    end
    local num = tonumber(specID)
    if num and num ~= specID then return sfui.highest.rules[num] end
    return nil
end

-- ══════════════════════════════════════════════════════════════════════════════
-- Primary Stat Validation
-- ══════════════════════════════════════════════════════════════════════════════
local function resolveClassicRoleState(specID, roleOverride)
    if type(roleOverride) == "string" and roleOverride ~= "" then
        local cRole = roleOverride:lower()
        local isHeal = (cRole == "heal" or cRole == "resto" or cRole == "holy" or cRole == "disc")
        local isTank = (cRole == "tank" or cRole == "bear" or cRole == "prot")
        return cRole, isTank, isHeal
    end
    local b = sfui.talents and sfui.talents.SPEC_BRIDGE and sfui.talents.SPEC_BRIDGE[specID]
    local specDB = SfuiDB and SfuiDB.gear and
    (SfuiDB.gear[specID] or (b and b.camelotID and SfuiDB.gear[b.camelotID]) or (b and b.classID and SfuiDB.gear[b.classID]))
    local rawRole = (specDB and specDB.classic_role) or
    (sfui.gear and sfui.gear.GetClassicRole and sfui.gear.GetClassicRole(specID, specDB))
    local cRole = rawRole and rawRole:lower() or nil
    local isTank = (specDB and (specDB.is_tank or specDB.armor_ilvl_prio))
        or (cRole == "tank" or cRole == "bear" or cRole == "prot")
        or (sfui.gear and sfui.gear.IsTankSpec and sfui.gear.IsTankSpec(specID, specDB)) or false
    local isHeal = (specDB and specDB.is_healer)
        or (cRole == "heal" or cRole == "resto" or cRole == "holy" or cRole == "disc")
        or (sfui.gear and sfui.gear.IsHealerSpec and sfui.gear.IsHealerSpec(specID, specDB)) or false
    return cRole, isTank, isHeal
end

local function getSpellDamageTotals(stats, classID, cRole, isHeal)
    if not stats then return 0, 0 end
    local affinities = sfui.data and sfui.data.GetSpellSchoolAffinities
        and sfui.data.GetSpellSchoolAffinities(classID, cRole, isHeal)
    local modKeys = sfui.data and sfui.data.SPELL_SCHOOL_MOD_KEYS
    local generic = stats["ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"] or 0
    local relevant = 0
    local total = generic
    if affinities and (affinities.all_damage or 0) > 0 then
        relevant = generic
    elseif not affinities then
        relevant = generic
    end
    if modKeys then
        for school, modKey in pairs(modKeys) do
            local val = stats[modKey] or 0
            if val > 0 then
                total = total + val
                if (not affinities) or (affinities[school] or 0) > 0 then
                    relevant = relevant + val
                end
            end
        end
    end
    return relevant, total
end

local function resolveClassicSpecDB(specID, roleOverride)
    if type(roleOverride) == "string" and roleOverride ~= "" then
        local roleCfg = sfui.gear and sfui.gear.GetRoleConfig
            and sfui.gear.GetRoleConfig(roleOverride:lower(), false, specID)
        if type(roleCfg) == "table" then return roleCfg end
    end
    local b = sfui.talents and sfui.talents.SPEC_BRIDGE and sfui.talents.SPEC_BRIDGE[specID]
    return SfuiDB and SfuiDB.gear and
        (SfuiDB.gear[specID] or (b and b.camelotID and SfuiDB.gear[b.camelotID]) or (b and b.classID and SfuiDB.gear[b.classID]))
end

local function isWarriorSpiritPrioritized(specID, roleOverride)
    local specDB = resolveClassicSpecDB(specID, roleOverride)
    if type(specDB) ~= "table" then return false end
    if type(specDB.pawn_weights) == "table" and next(specDB.pawn_weights) then
        return (tonumber(specDB.pawn_weights["Spirit"]) or 0) > 0
    end
    local order = specDB.stat_order
    if type(order) == "table" then
        local disabled = specDB.stat_disabled
        for i = 1, 4 do
            local st = order[i]
            if (st == "Spi" or st == "Spirit") and not (disabled and disabled[st]) then
                return true
            end
        end
    end
    return false
end

local function HasPrimaryStat(itemLink, primaryStatName, specID, roleOverride)
    local isClassic = isClassicOrVanilla()
    local classID = isClassic and
    ((sfui.gear and sfui.gear.GetClassicClassID and sfui.gear.GetClassicClassID(specID)) or (specID and specID >= 1482 and specID <= 1491 and specID)) or
    nil
    if isClassic and (specID == nil or specID == 0) then
        local curSpecID = sfui.common.get_current_spec_id()
        if curSpecID then
            local curClassID = (sfui.gear and sfui.gear.GetClassicClassID and sfui.gear.GetClassicClassID(curSpecID)) or
            (curSpecID >= 1482 and curSpecID <= 1491 and curSpecID)
            if curClassID then
                specID = curSpecID
                classID = curClassID
            end
        end
    end
    local cRole, isTank, isHeal
    if isClassic and classID then
        cRole, isTank, isHeal = resolveClassicRoleState(specID, roleOverride)
    end

    local _, _, _, equipLoc = common.get_item_instant_info(itemLink)
    -- Relics and Ammo never require primary stats in Classic; Shields require caster/healer stats for Int specs at lvl >= 15
    if equipLoc == "INVTYPE_RELIC" or equipLoc == "INVTYPE_AMMO" then return true end
    if equipLoc == "INVTYPE_SHIELD" then
        if not isClassic or primaryStatName ~= "ITEM_MOD_INTELLECT_SHORT" or ((UnitLevel and UnitLevel("player")) or 1) < 15 then
            return true
        end
        local shieldStats = common.get_item_stats(itemLink)
        if not shieldStats then return false end
        local relevantShieldSd = getSpellDamageTotals(shieldStats, classID, cRole, isHeal)
        return (shieldStats["ITEM_MOD_INTELLECT_SHORT"] or 0) > 0
            or (shieldStats["ITEM_MOD_SPELL_POWER_SHORT"] or 0) > 0
            or (shieldStats["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] or 0) > 0
            or relevantShieldSd > 0
            or (shieldStats["ITEM_MOD_MANA_REGENERATION_SHORT"] or 0) > 0
            or (shieldStats["ITEM_MOD_SPIRIT_SHORT"] or 0) > 0
            or (shieldStats["ITEM_MOD_CRIT_SPELL_RATING_SHORT"] or 0) > 0
            or (shieldStats["ITEM_MOD_HIT_SPELL_RATING_SHORT"] or 0) > 0
    end

    local stats = common.get_item_stats(itemLink)
    -- Fast-path mathematically sound API match
    if stats and stats[primaryStatName] then return true end

    -- Caster / Healer spell stat allowance (Classic / Camelot only):
    -- If Intellect is the primary stat, items with Spell Power, Healing, MP5, or relevant school damage satisfy the primary stat check
    if isClassic and primaryStatName == "ITEM_MOD_INTELLECT_SHORT" and stats then
        local relevantSd = getSpellDamageTotals(stats, classID, cRole, isHeal)
        if (stats["ITEM_MOD_SPELL_POWER_SHORT"] or 0) > 0 or
            (stats["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] or 0) > 0 or
            relevantSd > 0 or
            (stats["ITEM_MOD_MANA_REGENERATION_SHORT"] or 0) > 0 then
            return true
        end
    end

    if isClassic and classID then
        if stats then
            local isCasterDps           = (cRole == "moon" or cRole == "ele")

            local strVal                = stats["ITEM_MOD_STRENGTH_SHORT"] or 0
            local agiVal                = stats["ITEM_MOD_AGILITY_SHORT"] or 0
            local apVal                 = stats["ITEM_MOD_ATTACK_POWER_SHORT"] or 0
            local rapVal                = stats["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"] or 0
            local intVal                = stats["ITEM_MOD_INTELLECT_SHORT"] or 0
            local spVal                 = stats["ITEM_MOD_SPELL_POWER_SHORT"] or 0
            local sdVal, totalSdVal     = getSpellDamageTotals(stats, classID, cRole or (isTank and classID == 1486 and "prot") or nil, isHeal)
            local healVal               = stats["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] or 0
            local mp5Val                = stats["ITEM_MOD_MANA_REGENERATION_SHORT"] or 0
            local spiVal                = stats["ITEM_MOD_SPIRIT_SHORT"] or 0

            local hasPhys               = (strVal > 0 or agiVal > 0 or apVal > 0 or rapVal > 0)
            local hasPhysCombat         = hasPhys
                or (stats["ITEM_MOD_HIT_RATING_SHORT"] or 0) > 0
                or (stats["ITEM_MOD_CRIT_RATING_SHORT"] or 0) > 0
                or (stats["ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"] or 0) > 0
                or (stats["ITEM_MOD_DODGE_RATING_SHORT"] or 0) > 0
                or (stats["ITEM_MOD_PARRY_RATING_SHORT"] or 0) > 0
                or (stats["ITEM_MOD_BLOCK_RATING_SHORT"] or 0) > 0
            local hasSpell              = (intVal > 0 or spVal > 0 or sdVal > 0 or healVal > 0 or mp5Val > 0
                or (stats["ITEM_MOD_CRIT_SPELL_RATING_SHORT"] or 0) > 0
                or (stats["ITEM_MOD_HIT_SPELL_RATING_SHORT"] or 0) > 0)
            local hasPureSpellOrSpi     = hasSpell or spiVal > 0

            if totalSdVal > 0 and not hasSpell and not hasPhysCombat then
                return false
            end

            if classID == 1491 then -- Warrior (allows Spirit/Stam pieces when Spirit is prioritized)
                local wantsSpirit = isWarriorSpiritPrioritized(specID, roleOverride)
                if (hasSpell or totalSdVal > 0 or (spiVal > 0 and not wantsSpirit)) and not hasPhysCombat then
                    return false
                end
            elseif classID == 1488 or classID == 1485 then -- Rogue, Hunter
                if (hasPureSpellOrSpi or totalSdVal > 0) and not hasPhysCombat then
                    return false
                end
            elseif classID == 1482 or classID == 1487 or classID == 1490 or isCasterDps then -- Mage, Priest, Warlock, Moonkin, Elemental
                if hasPhys and not hasSpell then
                    return false
                end
            elseif isHeal and (classID == 1486 or classID == 1489 or classID == 1484) then -- Paladin, Shaman, Druid in heal mode
                if hasPhys and not hasPureSpellOrSpi then
                    return false
                end
            elseif isTank and classID == 1486 then -- Protection Paladin (allows SP/SpellDmg + physical/tank stats)
                if (healVal > 0 or mp5Val > 0 or intVal > 0 or spiVal > 0) and not hasPhysCombat and (spVal == 0 and sdVal == 0) then
                    return false
                end
            elseif classID == 1486 or classID == 1489 or classID == 1484 then -- Ret Paladin, Enhancement Shaman, Cat/Bear Druid
                if (hasPureSpellOrSpi or totalSdVal > 0) and not hasPhysCombat then
                    return false
                end
            end
        end
        return true
    end

    -- Tooltip Fallback Check for Deceptive Base Items or un-cached stat structures
    local tooltipData = C_TooltipInfo and C_TooltipInfo.GetHyperlink(itemLink)
    if tooltipData and tooltipData.lines then
        local primaryString = _G[primaryStatName] or ""
        if primaryStatName == "ITEM_MOD_INTELLECT_SHORT" then
            primaryString = primaryString ~= "" and primaryString or "Intellect"
        elseif primaryStatName == "ITEM_MOD_AGILITY_SHORT" then
            primaryString = primaryString ~= "" and primaryString or "Agility"
        elseif primaryStatName == "ITEM_MOD_STRENGTH_SHORT" then
            primaryString = primaryString ~= "" and primaryString or "Strength"
        end

        if primaryString ~= "" then
            for _, line in ipairs(tooltipData.lines) do
                local text = line.leftText
                if text and type(text) == "string" then
                    -- If the dynamic tooltip clearly broadcasts the primary stat or main stat, we know it's there
                    if text:find(primaryString, 1, true) or text:find("Primary Stat", 1, true) or text:find("Main Stat", 1, true) then
                        return true
                    end
                end
            end
        end
    end

    -- If there's literally NO primary stats on the item, we allow it for genuine statless slots (generic trinkets/rings/necks/cloaks)
    -- and for starting area / low-level items (where items have no stats yet)
    local isStatlessSlot = (equipLoc == "INVTYPE_FINGER" or equipLoc == "INVTYPE_NECK" or equipLoc == "INVTYPE_CLOAK" or equipLoc == "INVTYPE_TRINKET")
    local hasAnyPrimary = stats and
    ((stats["ITEM_MOD_STRENGTH_SHORT"] or 0) > 0 or (stats["ITEM_MOD_AGILITY_SHORT"] or 0) > 0 or (stats["ITEM_MOD_INTELLECT_SHORT"] or 0) > 0)
    if not hasAnyPrimary then
        if isStatlessSlot or isClassic or (UnitLevel and UnitLevel("player") and UnitLevel("player") <= 15) then
            return true
        end
    end

    return false
end
sfui.highest.HasPrimaryStat = HasPrimaryStat

local function GetPrimaryStatValue(itemLink, primaryStatName)
    local stats = common.get_item_stats(itemLink)
    if not stats then return 0 end
    return stats[primaryStatName] or 0
end
sfui.highest.GetPrimaryStatValue = GetPrimaryStatValue

-- ══════════════════════════════════════════════════════════════════════════════
-- Item Validation Engine
-- ══════════════════════════════════════════════════════════════════════════════
local VALIDATION_CACHE_MAX = 3000
local validationBoundedCache = sfui.pool.create_bounded_cache(VALIDATION_CACHE_MAX)
sfui.highest.validationCache = validationBoundedCache.data
local validationCache = validationBoundedCache.data
sfui.highest.validationCacheCount = 0

function sfui.highest.ClearValidationCache()
    validationBoundedCache:Wipe()
    sfui.highest.validationCacheCount = 0
end

local function resolveClassFlags(specID, playerClass, classID)
    return {
        isPaladin = (playerClass == "PALADIN" or classID == 1486 or specID == 1486 or specID == 65 or specID == 66 or specID == 70 or (specID and specID >= 14861 and specID <= 14863)),
        isWarrior = (playerClass == "WARRIOR" or classID == 1491 or specID == 1491 or specID == 71 or specID == 72 or specID == 73 or (specID and specID >= 14911 and specID <= 14913)),
        isShaman  = (playerClass == "SHAMAN" or classID == 1489 or specID == 1489 or specID == 262 or specID == 263 or specID == 264 or (specID and specID >= 14891 and specID <= 14893)),
        isDruid   = (playerClass == "DRUID" or classID == 1484 or specID == 1484 or specID == 102 or specID == 103 or specID == 104 or specID == 105 or (specID and specID >= 14841 and specID <= 14844)),
        isPriest  = (playerClass == "PRIEST" or classID == 1487 or specID == 1487 or specID == 256 or specID == 257 or specID == 258 or (specID and specID >= 14871 and specID <= 14873)),
        isRogue   = (playerClass == "ROGUE" or classID == 1488 or specID == 1488 or specID == 259 or specID == 260 or specID == 261 or (specID and specID >= 14881 and specID <= 14883)),
        isDK      = (playerClass == "DEATHKNIGHT" or classID == 1483 or specID == 1483 or specID == 250 or specID == 251 or specID == 252 or (specID and specID >= 14831 and specID <= 14833)),
        isHunter  = (playerClass == "HUNTER" or classID == 1485 or specID == 1485 or specID == 253 or specID == 254 or specID == 255 or (specID and specID >= 14851 and specID <= 14853)),
    }
end
sfui.highest.ResolveClassFlags = resolveClassFlags

function sfui.highest.ResolveClassicRoleRule(specID, rule, cRoleLower, isTank, isHeal, cf, ignoreTalents)
    if cf.isRogue then
        local hasDualWield = (ignoreTalents == true)
            or (sfui.common.is_rogue_dual_wield_known and sfui.common.is_rogue_dual_wield_known() or false)
        if not hasDualWield then
            rule = {
                armor = rule.armor,
                stat = rule.stat,
                weaps = { ["1H_Main"] = true, ["1H_Dual"] = false, ["Ranged"] = true },
                allowedWeapons = rule.allowedWeapons,
            }
        end
    end

    if isTank and (cf.isWarrior or cf.isPaladin) then
        return {
            armor = rule.armor,
            stat = rule.stat,
            weaps = { ["1H_Shield"] = true, ["Ranged"] = cf.isWarrior },
            allowedWeapons = rule.allowedWeapons,
        }
    elseif isHeal then
        if cf.isPaladin or cf.isShaman then
            return {
                armor = rule.armor,
                stat = 4,
                weaps = { ["1H_Shield"] = true, ["1H_Off"] = true, ["2H"] = true },
                allowedWeapons = rule.allowedWeapons,
            }
        elseif cf.isDruid then
            return {
                armor = rule.armor,
                stat = 4,
                weaps = { ["1H_Off"] = true, ["2H"] = true },
                allowedWeapons = rule.allowedWeapons,
            }
        elseif cf.isPriest then
            return {
                armor = rule.armor,
                stat = 4,
                weaps = { ["1H_Off"] = true, ["2H"] = true, ["Ranged"] = true },
                allowedWeapons = rule.allowedWeapons,
            }
        end
    else
        if cf.isPaladin then
            return {
                armor = rule.armor,
                stat = 1,
                weaps = { ["2H"] = true },
                allowedWeapons = rule.allowedWeapons,
            }
        elseif cf.isWarrior then
            local isArms = (cRoleLower == "arms") or (not cRoleLower and (specID == 14911 or specID == 71))
            if isArms then
                return {
                    armor = rule.armor,
                    stat = 1,
                    weaps = { ["2H"] = true, ["Ranged"] = true },
                    allowedWeapons = rule.allowedWeapons,
                }
            end
            return {
                armor = rule.armor,
                stat = 1,
                weaps = { ["2H"] = true, ["1H_Dual"] = true, ["Ranged"] = true },
                allowedWeapons = rule.allowedWeapons,
            }
        elseif cf.isDruid then
            local isMoon = (cRoleLower == "moon" or (not cRoleLower and (specID == 14841 or specID == 102)))
            return {
                armor = rule.armor,
                stat = isMoon and 4 or (cRoleLower == "cat" and 2 or 1),
                weaps = { ["2H"] = true, ["1H_Off"] = true },
                allowedWeapons = rule.allowedWeapons,
            }
        elseif cf.isShaman then
            local isEle = (cRoleLower == "ele" or (not cRoleLower and (specID == 14891 or specID == 262)))
            if isEle then
                return {
                    armor = rule.armor,
                    stat = 4,
                    weaps = { ["2H"] = true, ["1H_Shield"] = true, ["1H_Off"] = true },
                    allowedWeapons = rule.allowedWeapons,
                }
            end
            return {
                armor = rule.armor,
                stat = 1,
                weaps = { ["2H"] = true },
                allowedWeapons = rule.allowedWeapons,
            }
        end
    end

    return rule
end

local function isRelicValidForClass(subclassID, flags)
    if flags.isDruid then
        return subclassID == 8 or subclassID == 11 or subclassID == 0
    elseif flags.isPaladin then
        return subclassID == 7 or subclassID == 11 or subclassID == 0
    elseif flags.isShaman then
        return subclassID == 9 or subclassID == 11 or subclassID == 0
    elseif flags.isDK then
        return subclassID == 10 or subclassID == 11 or subclassID == 0
    end
    return false
end

local function canPlayerDualWield(flags, rule)
    if flags.isRogue then
        return (sfui.common.is_rogue_dual_wield_known and sfui.common.is_rogue_dual_wield_known()) or false
    elseif flags.isWarrior or flags.isHunter or flags.isShaman then
        return (sfui.talents and sfui.talents.is_talent_known and sfui.talents.is_talent_known(674))
            or (rule and rule.weaps and rule.weaps["1H_Dual"] == true)
            or false
    end
    return false
end

-- Returns true, itemLevel, statVal, itemEquipLoc if the item is valid for the spec rules
local function IsItemValidForSpec_Internal(itemLink, specID, ignorePlayerLevel, ignoreTalents, roleOverride)
    local rule = (sfui.highest.GetRule and sfui.highest.GetRule(specID)) or sfui.highest.rules[specID]
    if not rule then return false end

    local isClassic = isClassicOrVanilla()
    local playerClass, pClassID = sfui.talents.get_player_class()
    local playerClassID = isClassic and
    ((sfui.gear and sfui.gear.GetClassicClassID and sfui.gear.GetClassicClassID(specID)) or (specID and specID >= 1482 and specID <= 1491 and specID)) or
    pClassID

    local cf = resolveClassFlags(specID, playerClass, playerClassID)
    local isPaladin = cf.isPaladin

    -- Dynamic Frost DK Talent Overrides (ignored for general loot eligibility)
    if not ignoreTalents and specID == 251 and not isClassic then
        if common.is_talent_known(FROSTBANE_TALENT_ID) or common.is_talent_known(BREATH_OF_SINDRAGOSA_ID_1) or common.is_talent_known(BREATH_OF_SINDRAGOSA_ID_2) then
            rule = { armor = rule.armor, stat = rule.stat, weaps = { ["1H_Dual"] = true, ["2H"] = false }, allowedWeapons =
            rule.allowedWeapons }
        end
    end

    -- Retail Retribution Paladin (70): ALWAYS use 2H weapons exclusively
    if not isClassic and specID == 70 then
        rule = { armor = rule.armor, stat = rule.stat, weaps = { ["2H"] = true }, allowedWeapons = rule.allowedWeapons }
    end

    -- Classic Role Weapon & Stat Override
    local isTank = false
    local isHeal = false
    local cRoleLower = nil
    if isClassic then
        cRoleLower, isTank, isHeal = resolveClassicRoleState(specID, roleOverride)
        rule = sfui.highest.ResolveClassicRoleRule(specID, rule, cRoleLower, isTank, isHeal, cf, ignoreTalents)
    end

    local primaryStatName = common.get_stat_key(rule.stat)
    local optimalArmor = rule.armor

    local itemID, _, _, itemEquipLoc, _, itemClassID, subclassID = common.get_item_instant_info(itemLink)
    if not itemEquipLoc or itemEquipLoc == "" then return false end

    -- Check if player can actually use/equip the item (unlearned weapon skills, unmet class, unmet level, etc.)
    if not sfui.highest.CanPlayerUseItem(itemLink, itemID, ignorePlayerLevel) then
        return false
    end

    local _, _, itemQuality, baseLevel, itemMinLevel = GetItemInfo(itemLink)
    local itemLevel = common.get_item_level(itemLink)
    if itemLevel == 0 then itemLevel = baseLevel or 1 end

    -- Tooltip override for heavily scaled Event/Timewalking items (cached inside validationCache)
    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local tooltipData = C_TooltipInfo.GetHyperlink(itemLink)
        if tooltipData and tooltipData.lines then
            for _, line in ipairs(tooltipData.lines) do
                local text = line.leftText
                if text and type(text) == "string" then
                    local tMatch = text:match("Item Level (%d[%d,]*)")
                    local tVal = tMatch and tonumber((tMatch:gsub(",", ""))) or nil
                    if tVal and tVal > itemLevel then
                        itemLevel = tVal
                    end
                    if tVal then break end
                end
            end
        end
    end

    -- Never auto-equip grey (0) or white (1) quality items in Retail — these are cosmetic,
    -- transmog pieces, or vendor junk and should never beat real gear in scoring.
    -- In Vanilla / Classic Forever, white items are valid starting/leveling pieces, while grey (0) vendor trash is rejected from level 10+.
    if itemQuality then
        if not isClassic and itemQuality < 2 then return false end
        if isClassic and itemQuality == 0 and itemClassID ~= 6 and ((UnitLevel and UnitLevel("player")) or 1) >= 10 then
            return false
        end
    end

    -- Check if the player meets the required level for the item
    if not ignorePlayerLevel and itemMinLevel and itemMinLevel > UnitLevel("player") then return false end

    -- Use robust numeric ID checks instead of localized strings. itemClassID 4 = Armor
    if itemClassID == 4 then
        if itemEquipLoc ~= "INVTYPE_CLOAK" and itemEquipLoc ~= "INVTYPE_FINGER" and itemEquipLoc ~= "INVTYPE_TRINKET" and itemEquipLoc ~= "INVTYPE_NECK" and itemEquipLoc ~= "INVTYPE_HOLDABLE" and itemEquipLoc ~= "INVTYPE_SHIELD" and itemEquipLoc ~= "INVTYPE_RELIC" then
            if isClassic then
                local playerLvl = UnitLevel("player") or 1
                if subclassID ~= 5 then
                    if optimalArmor == 4 then
                        -- Paladins/Warriors in Vanilla:
                        -- Holy Paladin: no armor restrictions (Cloth/Leather/Mail/Plate up to maxSubclass).
                        -- Ret/Prot Paladin & Warrior:
                        -- Level < 20: Cloth/Leather/Mail; 20-39: Leather/Mail (or Plate if lookahead);
                        -- Level >= 40: floored to Mail/Plate (no hard level-50 Plate-only cliff).
                        local maxSubclass = (playerLvl < 40 and not ignorePlayerLevel) and 3 or 4
                        local minSubclass
                        if isPaladin and isHeal then
                            minSubclass = 1
                        elseif playerLvl >= 40 then
                            minSubclass = 3
                        elseif playerLvl >= 20 then
                            minSubclass = 2
                        else
                            minSubclass = 1
                        end
                        if subclassID > maxSubclass or subclassID < minSubclass then return false end
                    elseif optimalArmor == 3 then
                        -- Hunters/Shamans in Vanilla:
                        -- Level < 40: Wear Leather, and at low levels (<20) starting Cloth.
                        -- Level >= 40: Mail and Leather
                        local maxSubclass = (playerLvl < 40 and not ignorePlayerLevel) and 2 or 3
                        local minSubclass = (playerLvl < 20) and 1 or 2
                        if subclassID > maxSubclass or subclassID < minSubclass then return false end
                    elseif optimalArmor == 2 then
                        -- Rogues/Druids in Vanilla: Leather (and starting Cloth at low levels)
                        if playerLvl < 20 then
                            if subclassID > 2 or subclassID < 1 then return false end
                        else
                            if subclassID ~= 2 then return false end
                        end
                    elseif optimalArmor == 1 then
                        -- Mages/Priests/Warlocks in Vanilla: strictly Cloth only
                        if subclassID ~= 1 then return false end
                    end
                end
            else
                if subclassID ~= optimalArmor and subclassID ~= 5 then return false end -- subclassID 5 is Cosmetic
            end
        end
    end

    -- Weapon restriction rules
    if itemClassID == 2 then
        -- Enforce class/spec weapon proficiencies (e.g. Demon Hunters cannot use Daggers [15] or 1H Maces [4])
        if rule.allowedWeapons and subclassID and not rule.allowedWeapons[subclassID] then
            return false
        end

        if itemEquipLoc == "INVTYPE_RANGED" or itemEquipLoc == "INVTYPE_RANGEDRIGHT" or itemEquipLoc == "INVTYPE_THROWN" then
            if not rule.weaps["Ranged"] then return false end
        elseif itemEquipLoc == "INVTYPE_2HWEAPON" then
            if not rule.weaps["2H"] and not rule.weaps["2H_Dual"] then return false end
        elseif itemEquipLoc == "INVTYPE_WEAPON" or itemEquipLoc == "INVTYPE_WEAPONMAINHAND" then
            if not rule.weaps["1H_Dual"] and not rule.weaps["1H_Off"] and not rule.weaps["1H_Shield"] and not rule.weaps["1H_Main"] then return false end
        elseif itemEquipLoc == "INVTYPE_WEAPONOFFHAND" then
            if not rule.weaps["1H_Dual"] and not rule.weaps["1H_Off"] then return false end
        else
            return false
        end
    elseif itemClassID == 4 then
        if itemEquipLoc == "INVTYPE_SHIELD" then
            if not rule.weaps["1H_Shield"] then return false end
        elseif itemEquipLoc == "INVTYPE_HOLDABLE" then
            if not rule.weaps["1H_Off"] then return false end
        elseif itemEquipLoc == "INVTYPE_WEAPONOFFHAND" then
            if not rule.weaps["1H_Dual"] and not rule.weaps["1H_Off"] then return false end
        elseif itemEquipLoc == "INVTYPE_RELIC" then
            -- In Classic / Vanilla / Camelot, Relics occupy slot 18:
            -- Druid: Idols (8/11/0), Paladin: Librams (7/11/0), Shaman: Totems (9/11/0), DK: Sigils (10/11/0)
            if not isRelicValidForClass(subclassID, cf) then return false end
        end
    elseif itemClassID == 6 then
        -- Projectile / Ammo (Vanilla / Classic only)
        if not isClassic then return false end
        local usesAmmo = sfui.api.UnitUsesAmmo and sfui.api.UnitUsesAmmo("player")
        if not usesAmmo then return false end
        -- Subclass 2 = Arrow, Subclass 3 = Bullet
        if subclassID ~= 2 and subclassID ~= 3 then return false end
    end

    local isNonDynamicStatPiece = isClassic or
    (itemClassID == 2 or itemEquipLoc == "INVTYPE_TRINKET" or itemEquipLoc == "INVTYPE_CLOAK" or itemEquipLoc == "INVTYPE_NECK" or itemEquipLoc == "INVTYPE_FINGER" or itemEquipLoc == "INVTYPE_HOLDABLE" or itemEquipLoc == "INVTYPE_SHIELD" or itemEquipLoc == "INVTYPE_RELIC" or itemEquipLoc == "INVTYPE_AMMO")

    if isNonDynamicStatPiece then
        if not HasPrimaryStat(itemLink, primaryStatName, specID, roleOverride) then return false end
    end

    -- Role and spec eligibility check for trinkets (prevents tank trinkets on DPS/Healers, healer trinkets on DPS/Tanks)
    if itemEquipLoc == "INVTYPE_TRINKET" then
        local targetRoleOverride = nil
        if isClassic and type(roleOverride) == "string" and roleOverride ~= "" then
            targetRoleOverride = isTank and "TANK" or (isHeal and "HEALER" or "DAMAGER")
        end
        if not common.is_trinket_valid_for_spec(itemLink, specID, targetRoleOverride) then
            return false
        end
    end

    local statVal = GetPrimaryStatValue(itemLink, primaryStatName)
    return true, itemLevel, statVal, itemEquipLoc, itemQuality
end

function sfui.highest.IsItemValidForSpec(itemLink, specID, ignorePlayerLevel, ignoreTalents, roleOverride)
    local curLvl = tostring(UnitLevel("player") or 1)
    local playerLvlKey = ignorePlayerLevel and ("ign:" .. curLvl) or curLvl
    local isClassic = isClassicOrVanilla()
    local roleKey = ""
    if isClassic then
        if type(roleOverride) == "string" and roleOverride ~= "" then
            roleKey = roleOverride:lower()
        else
            local b = sfui.talents.SPEC_BRIDGE[specID]
            local specDB = SfuiDB and SfuiDB.gear and
            (SfuiDB.gear[specID] or (b and b.camelotID and SfuiDB.gear[b.camelotID]) or (b and b.classID and SfuiDB.gear[b.classID]))
            roleKey = (specDB and (specDB.classic_role or specDB.role)) or ""
        end
    end
    local cacheKey = itemLink ..
    ":" .. tostring(specID) .. ":" .. playerLvlKey .. ":" .. roleKey .. (ignoreTalents and ":igntal" or "")
    if validationCache[cacheKey] ~= nil then
        local c = validationCache[cacheKey]
        return c[1], c[2], c[3], c[4], c[5]
    end
    local isValid, itemLevel, statVal, itemEquipLoc, itemQuality = IsItemValidForSpec_Internal(itemLink, specID,
        ignorePlayerLevel, ignoreTalents, roleOverride)
    validationBoundedCache:Set(cacheKey, { isValid, itemLevel, statVal, itemEquipLoc, itemQuality })
    sfui.highest.validationCacheCount = validationBoundedCache:Count()
    return isValid, itemLevel, statVal, itemEquipLoc, itemQuality
end

local RESIST_EXCLUDED_LOCS = {
    INVTYPE_NON_EQUIP = true,
    INVTYPE_BAG       = true,
    INVTYPE_BODY      = true,
    INVTYPE_TABARD    = true,
    INVTYPE_AMMO      = true,
    INVTYPE_QUIVER    = true,
}

local RESIST_NON_ARMOR_LOCS = {
    INVTYPE_CLOAK    = true,
    INVTYPE_FINGER   = true,
    INVTYPE_TRINKET  = true,
    INVTYPE_NECK     = true,
    INVTYPE_HOLDABLE = true,
    INVTYPE_SHIELD   = true,
    INVTYPE_RELIC    = true,
}

function sfui.highest.IsItemValidForResist(itemLink, specID, allowOffArmor, ignorePlayerLevel)
    if not itemLink or itemLink == "" then return false end
    local itemID, _, _, itemEquipLoc, _, itemClassID, subclassID = common.get_item_instant_info(itemLink)
    if not itemEquipLoc or itemEquipLoc == "" or RESIST_EXCLUDED_LOCS[itemEquipLoc] then
        return false
    end
    if sfui.highest.IsFishingPoleItem and sfui.highest.IsFishingPoleItem(itemID, itemLink) then
        return false
    end
    local ignoreLvl = ignorePlayerLevel == true
    if not sfui.highest.CanPlayerUseItem(itemLink, itemID, ignoreLvl) then
        return false
    end

    local _, _, itemQuality, baseLevel, itemMinLevel = GetItemInfo(itemLink)
    local playerLvl = (UnitLevel and UnitLevel("player")) or 1
    if not ignoreLvl and itemMinLevel and itemMinLevel > playerLvl then
        return false
    end

    local itemLevel = common.get_item_level(itemLink)
    if not itemLevel or itemLevel == 0 then
        itemLevel = baseLevel or 1
    end

    local spec = specID or common.get_current_spec_id()
    local rule = (sfui.highest.GetRule and sfui.highest.GetRule(spec))
        or (sfui.highest.rules and spec and sfui.highest.rules[spec])
    local isClassic = isClassicOrVanilla()
    local playerClass, pClassID = sfui.talents.get_player_class()
    local classID = isClassic
        and ((sfui.gear and sfui.gear.GetClassicClassID and sfui.gear.GetClassicClassID(spec))
            or (spec and spec >= 1482 and spec <= 1491 and spec))
        or pClassID
    local cf = resolveClassFlags(spec, playerClass, classID)
    local optimalArmor = (rule and rule.armor) or 1
    local maxWearable = optimalArmor
    if isClassic then
        if optimalArmor == 4 and playerLvl < 40 then
            maxWearable = 3
        elseif optimalArmor == 3 and playerLvl < 40 then
            maxWearable = 2
        end
    end

    local isProperArmor = true
    local dualWield = canPlayerDualWield(cf, rule)

    if itemClassID == 4 and not RESIST_NON_ARMOR_LOCS[itemEquipLoc] then
        if subclassID ~= 5 then
            if not subclassID or subclassID < 1 or subclassID > maxWearable then
                return false
            end
            isProperArmor = (subclassID == maxWearable) or (isClassic and playerLvl < 20)
            if not allowOffArmor and not isProperArmor then
                return false
            end
        end
    elseif itemClassID == 4 then
        if itemEquipLoc == "INVTYPE_SHIELD" then
            if not (cf.isWarrior or cf.isPaladin or cf.isShaman) then
                return false
            end
        elseif itemEquipLoc == "INVTYPE_RELIC" then
            if not isRelicValidForClass(subclassID, cf) then
                return false
            end
        end
    elseif itemClassID == 2 then
        if rule and rule.allowedWeapons and subclassID and not rule.allowedWeapons[subclassID] then
            return false
        end
        if itemEquipLoc == "INVTYPE_WEAPONOFFHAND" and not dualWield then
            return false
        end
    end

    return true, itemLevel, itemEquipLoc, itemQuality, isProperArmor, dualWield
end
