local addonName, addon = ...
sfui.highest = sfui.highest or {}

local _G = _G
local common = sfui.common
local C_ClassTalents = _G.C_ClassTalents
local UnitLevel = _G.UnitLevel
local pairs = _G.pairs
local math = _G.math

local TANK_SPECS = (sfui.gear and sfui.gear.TANK_SPECS) or {
    [250]  = true, -- Blood DK
    [581]  = true, -- Vengeance DH
    [104]  = true, -- Guardian Druid
    [268]  = true, -- Brewmaster Monk
    [66]   = true, -- Protection Paladin
    [73]   = true, -- Protection Warrior
}
sfui.highest.TANK_SPECS = TANK_SPECS

local STATIC_CLASSIC_FALLBACK_ORDER = { "AP", "SP", "Hit", "Crit", "Str", "Agi", "Int", "Stam" }
local STATIC_RETAIL_FALLBACK_ORDER  = { "H", "M", "V", "C" }
local STATIC_DEFAULT_EQUALS         = { true, false, false }
local CLASSIC_DEFAULT_EQUALS        = {}
local CLASSIC_CASTER_RANK_WEIGHTS   = { 10.0, 9.5, 8.5, 3.5, 2.5, 1.2, 1.0, 0.5 }

local ARMOR_SLOTS = {
    [1]  = true, -- Head
    [3]  = true, -- Shoulder
    [5]  = true, -- Chest
    [6]  = true, -- Waist
    [7]  = true, -- Legs
    [8]  = true, -- Feet
    [9]  = true, -- Wrist
    [10] = true, -- Hands
}
sfui.highest.ARMOR_SLOTS = ARMOR_SLOTS

-- ══════════════════════════════════════════════════════════════════════════════
-- Stat Weights Resolution
-- ══════════════════════════════════════════════════════════════════════════════
function sfui.highest.ResolveStatWeights(specID, rule, specDB, freshTables)
    local hd = nil
    if specDB and C_ClassTalents and C_ClassTalents.GetActiveHeroTalentSpec then
        local activeHero = C_ClassTalents.GetActiveHeroTalentSpec()
        if activeHero and specDB.hero and specDB.hero[activeHero] then
            hd = specDB.hero[activeHero]
        end
    end

    local pweights = (hd and hd.pawn_weights) or (specDB and specDB.pawn_weights)
    local statWeights = nil

    if pweights then
        -- Auto-inject main stats equal to highest secondary stat if missing
        local maxW = 0
        for _, w in pairs(pweights) do
            if w > maxW then maxW = w end
        end
        local isClassicForPawn = sfui.highest.isClassicOrVanilla and sfui.highest.isClassicOrVanilla()
        if maxW > 0 then
            local activePWeights
            if freshTables then
                activePWeights = {}
            else
                activePWeights = sfui.highest.activePWeights or {}
                sfui.highest.activePWeights = activePWeights
                for k in pairs(activePWeights) do activePWeights[k] = nil end
            end
            for k, v in pairs(pweights) do activePWeights[k] = v end

            if not isClassicForPawn then
                activePWeights["Intellect"] = activePWeights["Intellect"] or (maxW * 2.0)
                activePWeights["Agility"]   = activePWeights["Agility"] or (maxW * 2.0)
                activePWeights["Strength"]  = activePWeights["Strength"] or (maxW * 2.0)
            end
            pweights = activePWeights
        end
    else
        -- P1 fallback hierarchy: pawn weights > explicitly saved manual stats > stats.lua default dictionary stats > hardcoded generic fallback failover
        local isClassicSpec = sfui.highest.isClassicOrVanilla()
        local classicRole = isClassicSpec and ((specDB and specDB.classic_role)
            or (sfui.gear and sfui.gear.GetClassicRole and sfui.gear.GetClassicRole(specID, specDB))) or nil
        local cRoleLower = classicRole and classicRole:lower()
        local isHealRole = (cRoleLower == "heal" or cRoleLower == "resto" or cRoleLower == "holy" or cRoleLower == "disc")
        local isTankRole = (cRoleLower == "tank" or cRoleLower == "bear" or cRoleLower == "prot")
        local isCasterDps = (cRoleLower == "moon" or cRoleLower == "ele" or cRoleLower == "shad" or cRoleLower == "shadow"
            or cRoleLower == "arc" or cRoleLower == "fire" or cRoleLower == "frost"
            or cRoleLower == "aff" or cRoleLower == "demo" or cRoleLower == "destro")
        local isMeleeDps = (cRoleLower == "cat" or cRoleLower == "arms" or cRoleLower == "fury" or cRoleLower == "ret" or cRoleLower == "enh")
        local isClassicHealer = isClassicSpec and (isHealRole or (rule.stat == 4 and not isTankRole and not isCasterDps and not isMeleeDps and cRoleLower ~= "dps"))
        local isClassicCasterDps = isClassicSpec and not isClassicHealer and not isTankRole and not isMeleeDps and (rule.stat == 4 or isCasterDps)

        local order = (hd and hd.stat_order) or (specDB and specDB.stat_order) or
            (sfui.gear and sfui.gear.GetDefaultStats and sfui.gear.GetDefaultStats(specID, classicRole)) or
            (sfui.default_stats and sfui.default_stats[specID]) or
            (isClassicSpec and STATIC_CLASSIC_FALLBACK_ORDER or STATIC_RETAIL_FALLBACK_ORDER)
        local equals = (hd and hd.stat_equals) or (specDB and specDB.stat_equals)
            or (isClassicSpec and CLASSIC_DEFAULT_EQUALS or STATIC_DEFAULT_EQUALS)
        local disabled = (hd and hd.stat_disabled) or (specDB and specDB.stat_disabled)
        local function isStatDisabled(st)
            return disabled ~= nil and st ~= nil and disabled[st] == true
        end

        local statKeys = sfui.highest.statKeys or sfui.stat_keys or (sfui.data and sfui.data.STAT_KEYS)
        sfui.highest.statKeys = statKeys

        if freshTables then
            statWeights = {}
        else
            statWeights = sfui.highest.statWeights or {}
            sfui.highest.statWeights = statWeights
            for k in pairs(statWeights) do statWeights[k] = nil end
        end

        local isCamelot = sfui.isCamelot or (sfui.compat and (sfui.compat.has.camelot or sfui.compat.is_camelot))
            or (sfui.version and sfui.version.camelot)
        local classID = isClassicSpec and ((sfui.gear and sfui.gear.GetClassicClassID and sfui.gear.GetClassicClassID(specID)) or (specID and specID >= 1482 and specID <= 1491 and specID)) or nil

        local isTankForWeights
        if isClassicSpec then
            isTankForWeights = isTankRole
                or (sfui.gear and sfui.gear.IsTankSpec and sfui.gear.IsTankSpec(specID, specDB))
                or ((specDB and (specDB.is_tank or specDB.armor_ilvl_prio)) and true or false)
        else
            isTankForWeights = TANK_SPECS[specID] == true
        end
        local isProtPaladin = isClassicSpec and (classID == 1486) and isTankForWeights

        if isClassicSpec then
            if isClassicHealer then
                statWeights["ITEM_MOD_INTELLECT_SHORT"] = 2.0
                statWeights["ITEM_MOD_SPELL_POWER_SHORT"] = 2.5
                statWeights["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] = 2.5
                statWeights["ITEM_MOD_SPIRIT_SHORT"] = 1.0
                statWeights["ITEM_MOD_MANA_REGENERATION_SHORT"] = 2.0
                statWeights["ITEM_MOD_STAMINA_SHORT"] = 1.0
            elseif isProtPaladin then -- Protection Paladin (Spell Power / Holy Damage threat tank)
                statWeights["ITEM_MOD_SPELL_POWER_SHORT"] = 4.0
                statWeights["ITEM_MOD_STAMINA_SHORT"] = 2.0
                statWeights["ITEM_MOD_INTELLECT_SHORT"] = 1.5
                statWeights["ITEM_MOD_STRENGTH_SHORT"] = 1.0
            elseif rule.stat == 1 or (isTankRole and classID == 1484) or isMeleeDps then -- Strength / Melee
                if rule.stat == 2 or (cRoleLower == "cat" and classID == 1484) then
                    statWeights["ITEM_MOD_AGILITY_SHORT"] = 2.0
                    statWeights["ITEM_MOD_ATTACK_POWER_SHORT"] = 1.0
                    statWeights["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"] = 1.0
                    statWeights["ITEM_MOD_STRENGTH_SHORT"] = 1.0
                    statWeights["ITEM_MOD_STAMINA_SHORT"] = 1.0
                else
                    statWeights["ITEM_MOD_STRENGTH_SHORT"] = 2.0
                    statWeights["ITEM_MOD_ATTACK_POWER_SHORT"] = 1.0
                    statWeights["ITEM_MOD_AGILITY_SHORT"] = 1.5
                    statWeights["ITEM_MOD_STAMINA_SHORT"] = 1.0
                end
            elseif rule.stat == 2 then -- Agility (Rogue, Hunter)
                statWeights["ITEM_MOD_AGILITY_SHORT"] = 2.0
                statWeights["ITEM_MOD_ATTACK_POWER_SHORT"] = 1.0
                statWeights["ITEM_MOD_RANGED_ATTACK_POWER_SHORT"] = 1.0
                statWeights["ITEM_MOD_STRENGTH_SHORT"] = 1.0
                statWeights["ITEM_MOD_STAMINA_SHORT"] = 1.0
            elseif rule.stat == 4 or isCasterDps then -- Intellect / Caster (Mage, Priest, Warlock, Shaman, Moonkin)
                statWeights["ITEM_MOD_INTELLECT_SHORT"] = 2.0
                statWeights["ITEM_MOD_SPELL_POWER_SHORT"] = 2.5
                -- In Camelot, bonus healing converts 1/3 to spell damage.
                -- In Classic Era (Vanilla), bonus healing gives 0 spell damage.
                statWeights["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] = isCamelot and (2.5 / 3) or 0
                statWeights["ITEM_MOD_SPIRIT_SHORT"] = 1.0
                statWeights["ITEM_MOD_MANA_REGENERATION_SHORT"] = 1.0
                statWeights["ITEM_MOD_STAMINA_SHORT"] = 1.0
            end
        else
            statWeights["ITEM_MOD_INTELLECT_SHORT"] = 6.0
            statWeights["ITEM_MOD_AGILITY_SHORT"] = 6.0
            statWeights["ITEM_MOD_STRENGTH_SHORT"] = 6.0
        end

        local numStats = isClassicSpec and #order or 4
        local curWeight = isClassicSpec and (numStats * 1.0) or 4.0
        local step = 1.0

        if isClassicCasterDps then
            local prevWeight = CLASSIC_CASTER_RANK_WEIGHTS[1]
            local activeRank = 0
            local groupHasActive = false
            for i = 1, numStats do
                local stat = order[i]
                if isStatDisabled(stat) then
                    if stat and statKeys[stat] then
                        statWeights[statKeys[stat]] = 0
                    end
                    if i < numStats and not equals[i] then
                        groupHasActive = false
                    end
                else
                    local rankWeight
                    if groupHasActive then
                        rankWeight = prevWeight
                    else
                        activeRank = activeRank + 1
                        rankWeight = CLASSIC_CASTER_RANK_WEIGHTS[activeRank] or 0.5
                    end
                    prevWeight = rankWeight
                    groupHasActive = true
                    if stat and statKeys[stat] then
                        if not isTankForWeights and (stat == "Def" or stat == "Defense" or stat == "Dodge" or stat == "Parry" or stat == "Block" or stat == "BlockVal" or stat == "BlockValue" or stat == "Arm" or stat == "Armor") then
                            statWeights[statKeys[stat]] = 0
                        else
                            statWeights[statKeys[stat]] = rankWeight
                        end
                    end
                    if i < numStats and not equals[i] then
                        groupHasActive = false
                    end
                end
            end
        else
            local groupHasActive = false
            for i = 1, numStats do
                local stat = order[i]
                if isStatDisabled(stat) then
                    if stat and statKeys[stat] then
                        statWeights[statKeys[stat]] = 0
                    end
                else
                    groupHasActive = true
                    if stat and statKeys[stat] then
                        if not isTankForWeights and (stat == "Def" or stat == "Defense" or stat == "Dodge" or stat == "Parry" or stat == "Block" or stat == "BlockVal" or stat == "BlockValue" or stat == "Arm" or stat == "Armor") then
                            statWeights[statKeys[stat]] = 0
                        else
                            statWeights[statKeys[stat]] = (statWeights[statKeys[stat]] or 0) + curWeight
                        end
                    end
                end
                if i < numStats and not equals[i] then
                    if groupHasActive then
                        curWeight = math.max(0.5, curWeight - step)
                    end
                    groupHasActive = false
                end
            end
        end

        -- Spell Power parity, healing conversion & school affinity reconciliation
        if isClassicSpec then
            local schoolModKeys = sfui.data and sfui.data.SPELL_SCHOOL_MOD_KEYS
            local affinities = sfui.data and sfui.data.GetSpellSchoolAffinities
                and sfui.data.GetSpellSchoolAffinities(classID, cRoleLower or (isProtPaladin and "prot") or nil, isClassicHealer)

            if isClassicHealer then
                if isStatDisabled("Heal") and isStatDisabled("SP") then
                    statWeights["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] = 0
                    statWeights["ITEM_MOD_SPELL_POWER_SHORT"] = 0
                    statWeights["ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"] = 0
                    if schoolModKeys then
                        for _, modKey in pairs(schoolModKeys) do
                            statWeights[modKey] = 0
                        end
                    end
                else
                    -- Healers: 1 Spell Power (+damage & healing) = 1 Healing
                    local healW = isStatDisabled("Heal") and 0 or (statWeights["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] or 0)
                    local spW = isStatDisabled("SP") and 0 or (statWeights["ITEM_MOD_SPELL_POWER_SHORT"] or 0)
                    local powerBase = math.max(healW, spW)
                    if not isStatDisabled("SP") and healW > spW then
                        statWeights["ITEM_MOD_SPELL_POWER_SHORT"] = healW
                    end
                    -- Pure damage-only & school-damage stats benefit healers at affinity (default 0.5x vs 1x healing)
                    statWeights["ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"] = powerBase * ((affinities and affinities.all_damage) or 0.5)
                    if schoolModKeys then
                        for school, modKey in pairs(schoolModKeys) do
                            local mult = affinities and affinities[school] or 0
                            statWeights[modKey] = (mult > 0) and (powerBase * mult) or 0
                        end
                    end
                end
            elseif (rule.stat == 4 or isCasterDps or affinities) and not isHealRole then
                if isStatDisabled("SP") then
                    statWeights["ITEM_MOD_SPELL_POWER_SHORT"] = 0
                    statWeights["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] = 0
                    statWeights["ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"] = 0
                    if schoolModKeys then
                        for _, modKey in pairs(schoolModKeys) do
                            statWeights[modKey] = 0
                        end
                    end
                else
                    -- Caster DPS & hybrids: bonus healing converts at 1/3 on Camelot, or 0 on Classic Era
                    local spW = statWeights["ITEM_MOD_SPELL_POWER_SHORT"] or (isCasterDps and 2.5 or 0)
                    statWeights["ITEM_MOD_SPELL_HEALING_DONE_SHORT"] = isCamelot and (spW / 3) or 0
                    statWeights["ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"] = spW * ((affinities and affinities.all_damage) or 1.0)
                    if schoolModKeys then
                        for school, modKey in pairs(schoolModKeys) do
                            local mult = affinities and affinities[school] or 0
                            statWeights[modKey] = (spW > 0 and mult > 0) and (spW * mult) or 0
                        end
                    end
                end
            end
        end
    end

    return pweights, statWeights
end

local SCHOOL_KEY_TO_NAME = {
    SFUI_MOD_SPELL_DAMAGE_ARCANE = "arcane",
    SFUI_MOD_SPELL_DAMAGE_FIRE   = "fire",
    SFUI_MOD_SPELL_DAMAGE_FROST  = "frost",
    SFUI_MOD_SPELL_DAMAGE_HOLY   = "holy",
    SFUI_MOD_SPELL_DAMAGE_NATURE = "nature",
    SFUI_MOD_SPELL_DAMAGE_SHADOW = "shadow",
}

local SCHOOL_KEY_TO_PAWN = {
    SFUI_MOD_SPELL_DAMAGE_ARCANE = "ArcaneSpellDamage",
    SFUI_MOD_SPELL_DAMAGE_FIRE   = "FireSpellDamage",
    SFUI_MOD_SPELL_DAMAGE_FROST  = "FrostSpellDamage",
    SFUI_MOD_SPELL_DAMAGE_HOLY   = "HolySpellDamage",
    SFUI_MOD_SPELL_DAMAGE_NATURE = "NatureSpellDamage",
    SFUI_MOD_SPELL_DAMAGE_SHADOW = "ShadowSpellDamage",
}

-- ══════════════════════════════════════════════════════════════════════════════
-- Item Scoring Logic
-- ══════════════════════════════════════════════════════════════════════════════
function sfui.highest.GetClassicQualityBonus(q)
    if q == 5 then return 400
    elseif q == 4 then return 150
    elseif q == 3 then return 75
    elseif q == 2 then return 30
    elseif q == 1 then return 10
    end
    return 0
end

function sfui.highest.IsClassicCasterContext(rule, context)
    if not (context and context.isClassicSpec and rule and rule.stat == 4) then
        return false
    end
    local classID = context.classID
    if not context.isHeal and (classID == 1489 or classID == 1484 or classID == 1486) then
        local playerLvl = (UnitLevel and UnitLevel("player")) or 1
        if playerLvl < 20 then
            return false
        end
    end
    return true
end

function sfui.highest.ScoreItem(itm, slotID, specID, rule, pweights, statWeights, context)
    if itm.isLockedItem then
        itm.score = 9000000 + (itm.ilvl or 0)
        return
    end

    local isClassicSpec = context.isClassicSpec
    local isPvP = context.isPvP
    local forceIlvl = context.forceIlvl
    local isTank = context.isTank
    local isHeal = context.isHeal
    local isHunter = context.isHunter
    local classID = context.classID
    local playerClass = context.playerClass
    local usesAmmo = context.usesAmmo
    local prioritizeIlvl = context.prioritizeIlvl

    local isWeapon = (slotID == 16 or slotID == 17 or (isClassicSpec and slotID == 18 and (itm.itemEquipLoc == "INVTYPE_RANGED" or itm.itemEquipLoc == "INVTYPE_RANGEDRIGHT" or itm.itemEquipLoc == "INVTYPE_THROWN")))
    local equipLoc = itm.itemEquipLoc
    local isAccessory = (equipLoc == "INVTYPE_CLOAK" or equipLoc == "INVTYPE_NECK" or equipLoc == "INVTYPE_FINGER")
    local isCombatCore = isWeapon or equipLoc == "INVTYPE_SHIELD" or equipLoc == "INVTYPE_TRINKET" or equipLoc == "INVTYPE_RELIC" or equipLoc == "INVTYPE_AMMO"
    local isClassicCaster = sfui.highest.IsClassicCasterContext(rule, context)
    local isClassicCasterStatSlot = isClassicCaster and (slotID == 16 or slotID == 17)

    local baseMultiplier
    if isClassicSpec then
        if isClassicCasterStatSlot then
            baseMultiplier = 0.05
        elseif isAccessory then
            baseMultiplier = 1
        elseif isCombatCore then
            baseMultiplier = isPvP and 20 or 10
        else
            baseMultiplier = isPvP and 2 or 1
        end
    else
        baseMultiplier = forceIlvl and 100000 or (isPvP and 100 or (prioritizeIlvl and 1000 or 10))
    end
    local score = itm.ilvl * baseMultiplier

    -- Feature 0: Classic / Vanilla Weapon DPS, Shields & Armor Evaluation
    if isClassicSpec then

        -- Feature 0b: Weapon DPS & Speed Evaluation for Classic
        if isWeapon then
            local wDps, wSpeed = common.get_weapon_stats(itm.link)
            if wDps and wDps > 0 then
                local isHunterSpec = isHunter or (classID == 1485) or usesAmmo or (playerClass == "HUNTER")
                local isPhysical = (rule.stat == 1 or rule.stat == 2)
                local isCaster = (rule.stat == 4)

                local dpsWeight
                if isHeal then
                    dpsWeight = (slotID == 18 and 25) or 0 -- Wand DPS for wand users, 0 weapon melee damage for healers
                elseif isHunterSpec then
                    if slotID == 18 then
                        dpsWeight = 35 -- Main damage weapon for Hunter
                    elseif slotID == 17 and equipLoc ~= "INVTYPE_SHIELD" and equipLoc ~= "INVTYPE_HOLDABLE" then
                        dpsWeight = isClassicSpec and 12.5 or 5 -- Off-hand deals 50% base weapon damage in Classic
                    else
                        dpsWeight = isClassicSpec and 25 or 10 -- Melee weapon (Classic: melee combat / Raptor Strike / stat stick)
                    end
                elseif isTank and classID == 1486 then
                    -- Protection Paladin: threat scales heavily with Spell Power / Holy Damage;
                    -- keep 1H melee DPS weight modest so SP tanking weapons beat pure melee swords,
                    -- while still upgrading low-DPS leveling weapons when no SP weapon is available.
                    dpsWeight = (slotID == 16 and 20) or 0
                elseif isPhysical then
                    if slotID == 18 then
                        dpsWeight = 5 -- Ranged stat stick for Warrior/Rogue
                    elseif slotID == 17 and equipLoc ~= "INVTYPE_SHIELD" and equipLoc ~= "INVTYPE_HOLDABLE" then
                        dpsWeight = isClassicSpec and 30 or 15 -- Off-hand deals 50% base weapon damage in Classic
                    else
                        dpsWeight = isClassicSpec and 60 or 30 -- Main/2H weapon for melee physical (Classic: 1 DPS = 14 AP = 7 Str)
                    end
                elseif isCaster then
                    if slotID == 18 then
                        dpsWeight = 25 -- Wand DPS is very valuable for leveling casters
                    elseif not isClassicCaster then
                        dpsWeight = 40 -- In Classic, wandless hybrid casters (Shaman/Druid/Paladin) melee aggressively at low level
                    else
                        dpsWeight = 0 -- Caster weapons are stat sticks; melee DPS does not scale spell output
                    end
                else
                    dpsWeight = 15
                end

                if dpsWeight > 0 then
                    score = score + (wDps * dpsWeight)
                end

                -- Protection Paladin prefers faster 1H weapons for Seal of Righteousness / Seal of Wisdom procs
                if isTank and classID == 1486 and slotID == 16 and wSpeed and wSpeed > 0 and wSpeed < 2.6 then
                    score = score + ((2.6 - wSpeed) * 40)
                end

                -- Slower 2H weapons hit much harder for Ret Paladin, Arms Warrior & Shaman (Windfury, Rockbiter, Seal of Command, Mortal Strike)
                if not isHeal and not isClassicCaster and itm.is2H and wSpeed and wSpeed > 2.0 and (classID == 1486 or classID == 1491 or classID == 1489) then
                    score = score + (wSpeed * 15)
                end

                -- Classic Rogue Weapon Optimization:
                -- Main Hand (slot 16): Slowest, highest-damage-per-hit weapon (Sinister Strike / Backstab scaling).
                -- If Backstab is used: Main Hand MUST be a Dagger (subclassID == 15).
                -- Off Hand (slot 17): Fast one-handed weapon for poison procs (50% reduced base auto-attack damage).
                local isRogue = (classID == 1488 or specID == 1488 or (specID and specID >= 14881 and specID <= 14883))
                if isClassicSpec and isRogue then
                    local _, _, _, _, _, _, subclassID = common.get_item_instant_info(itm.link)
                    local isDagger = (subclassID == 15)
                    local _, rwSpeed, minDmg, maxDmg = common.get_weapon_stats(itm.link)
                    local avgDmg = (minDmg > 0 and maxDmg > 0) and ((minDmg + maxDmg) / 2) or (wDps * (rwSpeed or 2.0))
                    local usesBackstab = sfui.highest.DoesRogueUseBackstab(specID)

                    if slotID == 16 then
                        if usesBackstab then
                            if isDagger then
                                score = score + 50000 -- Backstab requires a dagger in Main Hand
                            else
                                score = score - 50000
                            end
                        end
                        -- Main Hand scales heavily on damage-per-hit & slower speed (Sinister Strike / Backstab)
                        if avgDmg and avgDmg > 0 then
                            score = score + (avgDmg * 20)
                        end
                        if rwSpeed and rwSpeed > 0 then
                            score = score + (rwSpeed * 80)
                        end
                    elseif slotID == 17 then
                        -- Off Hand: Fast secondary weapon generates poison procs faster
                        if rwSpeed and rwSpeed > 0 then
                            score = score + ((3.5 - rwSpeed) * 40)
                        end
                    end
                end
            end
        end

        -- Shield Evaluation (Armor and Block Value strictly for tanks; tiny armor tiebreaker for healers/casters):
        if itm.itemEquipLoc == "INVTYPE_SHIELD" then
            local sArmor, sBlock = common.get_shield_stats(itm.link)
            local itemStats = common.get_item_stats(itm.link)
            if (not sArmor or sArmor == 0) and itemStats then sArmor = itemStats["ITEM_MOD_ARMOR_SHORT"] or 0 end
            if (not sBlock or sBlock == 0) and itemStats then sBlock = itemStats["ITEM_MOD_BLOCK_VALUE_SHORT"] or 0 end

            if isTank then
                if isClassicSpec then
                    -- Armor on shields: In Classic, base armor on shields is a primary defensive attribute
                    if sArmor and sArmor > 0 then
                        score = score + (sArmor * 3.0)
                    end
                    -- Block on shields: 1 Block absorbs 1 physical damage per blocked attack
                    if sBlock and sBlock > 0 then
                        score = score + (sBlock * 25.0)
                    end
                else
                    if sArmor and sArmor > 0 then
                        score = score + sArmor
                    end
                    if sBlock and sBlock > 0 then
                        score = score + (sBlock * 10.0)
                    end
                end
                score = score + 500
            elseif isHeal or isClassicCaster then
                if sArmor and sArmor > 0 then
                    score = score + math.min(sArmor * 0.002, 5.0)
                end
            end
        end

        -- Subclass preference for starting/leveling armor (Plate 4 > Mail 3 > Leather 2 > Cloth 1)
        if ARMOR_SLOTS[slotID] and itm.itemEquipLoc ~= "INVTYPE_SHIELD" and itm.itemEquipLoc ~= "INVTYPE_CLOAK" then
            local _, _, _, _, _, _, subclassID = common.get_item_instant_info(itm.link)
            local optimalArmor = rule.armor
            if subclassID and optimalArmor then
                if optimalArmor == 4 then
                    if isHeal or isClassicCaster then
                        -- Holy Paladin (no armor restrictions): pure tiebreaker so healing/spell stats win
                        score = score + (subclassID * 2)
                    elseif isTank then
                        -- Tanks already score real Armor (ITEM_MOD_ARMOR_SHORT); small tiebreaker avoids double-dipping
                        score = score + (subclassID * 10)
                    else
                        -- Melee DPS (Ret / Arms / Fury): modest bias (~2.5 Str) favors Plate on near-equal items
                        -- while letting genuine Mail upgrades win cleanly during the 40-50 overlap
                        score = score + (subclassID * 25)
                    end
                elseif optimalArmor == 3 then
                    if isHeal or isClassicCaster then
                        score = score + (subclassID * 2)
                    else
                        score = score + (subclassID * 25)
                    end
                elseif optimalArmor == 2 then
                    if isHeal or isClassicCaster then
                        score = score + (subclassID * 2)
                    else
                        score = score + ((subclassID == 2 and 50) or 25)
                    end
                end
            end
        end
    end

    -- Feature 1: Tier Set Protection
    if itm.isEquipped then
        local setID = itm.setID
        if setID and setID > 0 then
            score = score + 150 -- +150 score protection for equipped tier sets to dissuade breaking sets
        end
    end

    -- Feature 2: Socket Valuation & Stat Priority
    local itemStats = common.get_item_stats(itm.link)
    local statScore = 0
    if itemStats then
        local isHybridHealDmg = (itemStats["_SFUI_HYBRID_HEAL_DMG"] == true)

        -- Prismatic socket bonus
        if itemStats["EMPTY_SOCKET_PRISMATIC"] then
            score = score + (prioritizeIlvl and 500 or 150)
        end

        -- Secondary stat weights derived directly from Pawn string parsing, or fallback to relative Tier weights
        if pweights then
            local affinities = isClassicSpec and sfui.data and sfui.data.GetSpellSchoolAffinities
                and sfui.data.GetSpellSchoolAffinities(classID, context.classicRole, isHeal)
            local isCamelot = isClassicSpec and (
                sfui.isCamelot or (sfui.compat and (sfui.compat.has.camelot or sfui.compat.is_camelot))
                or (sfui.version and sfui.version.camelot)
            )

            for statName, statAmount in pairs(itemStats) do
                -- Shields already evaluate base armor and block value above with exact shield coefficients
                if type(statAmount) == "number" and not (itm.itemEquipLoc == "INVTYPE_SHIELD" and (statName == "ITEM_MOD_ARMOR_SHORT" or statName == "ITEM_MOD_EXTRA_ARMOR_SHORT" or statName == "ITEM_MOD_BLOCK_VALUE_SHORT")) then
                    local simName = "None"
                    if isHybridHealDmg and ((isHeal and statName == "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT") or ((not isHeal) and statName == "ITEM_MOD_SPELL_HEALING_DONE_SHORT")) then
                        simName = "None"
                    elseif statName == "ITEM_MOD_CRIT_RATING_SHORT" or statName == "ITEM_MOD_CRIT_SPELL_RATING_SHORT" or statName == "ITEM_MOD_CRIT_MELEE_RATING_SHORT" or statName == "ITEM_MOD_CRIT_RANGED_RATING_SHORT" then
                        simName = "Crit"
                    elseif statName == "ITEM_MOD_HASTE_RATING_SHORT" or statName == "ITEM_MOD_HASTE_SPELL_RATING_SHORT" or statName == "ITEM_MOD_HASTE_MELEE_RATING_SHORT" then
                        simName = "Haste"
                    elseif statName == "ITEM_MOD_MASTERY_RATING_SHORT" then
                        simName = "Mastery"
                    elseif statName == "ITEM_MOD_VERSATILITY" then
                        simName = "Versatility"
                    elseif statName == "ITEM_MOD_SPELL_POWER_SHORT" then
                        simName = "SpellPower"
                    elseif statName == "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT" then
                        simName = "SpellDamage"
                    elseif SCHOOL_KEY_TO_PAWN[statName] then
                        simName = SCHOOL_KEY_TO_PAWN[statName]
                    elseif statName == "ITEM_MOD_SPELL_HEALING_DONE_SHORT" then
                        simName = "Healing"
                    elseif statName == "ITEM_MOD_HIT_RATING_SHORT" or statName == "ITEM_MOD_HIT_SPELL_RATING_SHORT" or statName == "ITEM_MOD_HIT_MELEE_RATING_SHORT" or statName == "ITEM_MOD_HIT_RANGED_RATING_SHORT" then
                        simName = "Hit"
                    elseif statName == "ITEM_MOD_ATTACK_POWER_SHORT" then
                        simName = "AttackPower"
                    elseif statName == "ITEM_MOD_RANGED_ATTACK_POWER_SHORT" then
                        simName = "RangedAP"
                    elseif statName == "ITEM_MOD_MANA_REGENERATION_SHORT" then
                        simName = "ManaRegen"
                    elseif statName == "ITEM_MOD_SPIRIT_SHORT" then
                        simName = "Spirit"
                    elseif statName == "ITEM_MOD_STAMINA_SHORT" then
                        simName = "Stamina"
                    elseif statName == "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT" then
                        simName = isTank and "Defense" or "None"
                    elseif statName == "ITEM_MOD_DODGE_RATING_SHORT" then
                        simName = isTank and "Dodge" or "None"
                    elseif statName == "ITEM_MOD_PARRY_RATING_SHORT" then
                        simName = isTank and "Parry" or "None"
                    elseif statName == "ITEM_MOD_BLOCK_RATING_SHORT" then
                        simName = isTank and "Block" or "None"
                    elseif statName == "ITEM_MOD_BLOCK_VALUE_SHORT" then
                        simName = isTank and "BlockValue" or "None"
                    elseif statName == "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT" then
                        simName = "ArmorPenetration"
                    elseif statName == "ITEM_MOD_EXPERTISE_RATING_SHORT" then
                        simName = "Expertise"
                    elseif statName == "ITEM_MOD_ARMOR_SHORT" or statName == "ITEM_MOD_EXTRA_ARMOR_SHORT" then
                        simName = (isTank or (isClassicSpec and pweights["Armor"] and pweights["Armor"] > 0)) and "Armor" or "None"
                    elseif statName == "ITEM_MOD_INTELLECT_SHORT" or statName == "ITEM_MOD_AGILITY_SHORT" or statName == "ITEM_MOD_STRENGTH_SHORT" then
                        if isClassicSpec then
                            if statName == "ITEM_MOD_INTELLECT_SHORT" then
                                simName = "Intellect"
                            elseif statName == "ITEM_MOD_AGILITY_SHORT" then
                                simName = "Agility"
                            elseif statName == "ITEM_MOD_STRENGTH_SHORT" then
                                simName = "Strength"
                            end
                        else
                            if rule.stat == 4 then
                                simName = "Intellect"
                            elseif rule.stat == 2 then
                                simName = "Agility"
                            elseif rule.stat == 1 then
                                simName = "Strength"
                            end
                        end
                    end

                    if simName ~= "None" then
                        local weight = pweights[simName]
                        if not weight and isClassicSpec then
                            if isCamelot and simName == "Healing" and not isHeal and not isHybridHealDmg then
                                -- On Camelot, pure bonus healing converts 1/3 to spell damage
                                weight = (pweights["SpellPower"] or pweights["SpellDamage"] or 0) / 3
                            elseif simName == "SpellPower" and isHeal then
                                -- Spell Power converts 1:1 to healing for healers
                                weight = pweights["Healing"]
                            elseif simName == "SpellDamage" then
                                if isHeal then
                                    local baseW = pweights["Healing"] or pweights["SpellPower"] or 0
                                    weight = baseW * ((affinities and affinities.all_damage) or 0.5)
                                else
                                    weight = pweights["SpellPower"]
                                end
                            elseif SCHOOL_KEY_TO_NAME[statName] then
                                local school = SCHOOL_KEY_TO_NAME[statName]
                                local baseW = isHeal and (pweights["Healing"] or pweights["SpellPower"] or 0)
                                    or (pweights["SpellPower"] or pweights["SpellDamage"] or 0)
                                weight = baseW * ((affinities and affinities[school]) or 0)
                            end
                        elseif weight and isClassicSpec and simName == "SpellPower" and isHeal and pweights["Healing"] and pweights["Healing"] > weight then
                            -- Ensure Spell Power is worth at least full Healing for healers
                            weight = pweights["Healing"]
                        end
                        if weight and weight > 0 then
                            local add = (statAmount * weight)
                            score = score + add
                            statScore = statScore + add
                        end
                    end

                    -- Tertiary stat modifiers
                    if statName == "ITEM_MOD_CR_LIFESTEAL_SHORT" or statName == "ITEM_MOD_CR_SPEED_SHORT" then
                        score = score + statAmount
                        statScore = statScore + statAmount
                    end
                end
            end
        elseif statWeights then
            for statName, statAmount in pairs(itemStats) do
                if type(statAmount) == "number" and not (itm.itemEquipLoc == "INVTYPE_SHIELD" and (statName == "ITEM_MOD_ARMOR_SHORT" or statName == "ITEM_MOD_EXTRA_ARMOR_SHORT" or statName == "ITEM_MOD_BLOCK_VALUE_SHORT")) then
                    -- Strictly exclude defensive stats if not a tank, and avoid double-counting hybrid heal+dmg lines
                    local isDefensive = (statName == "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT" or
                                         statName == "ITEM_MOD_DODGE_RATING_SHORT" or
                                         statName == "ITEM_MOD_PARRY_RATING_SHORT" or
                                         statName == "ITEM_MOD_BLOCK_RATING_SHORT" or
                                         statName == "ITEM_MOD_BLOCK_VALUE_SHORT")
                    local skipHybrid = isHybridHealDmg and (
                        (isHeal and statName == "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT")
                        or ((not isHeal) and statName == "ITEM_MOD_SPELL_HEALING_DONE_SHORT")
                    )
                    if not skipHybrid and not (not isTank and isDefensive) then
                        local mappedStatName = statName
                        if statName == "ITEM_MOD_CRIT_SPELL_RATING_SHORT" or statName == "ITEM_MOD_CRIT_MELEE_RATING_SHORT" or statName == "ITEM_MOD_CRIT_RANGED_RATING_SHORT" then
                            mappedStatName = "ITEM_MOD_CRIT_RATING_SHORT"
                        elseif statName == "ITEM_MOD_HIT_SPELL_RATING_SHORT" or statName == "ITEM_MOD_HIT_MELEE_RATING_SHORT" or statName == "ITEM_MOD_HIT_RANGED_RATING_SHORT" then
                            mappedStatName = "ITEM_MOD_HIT_RATING_SHORT"
                        elseif statName == "ITEM_MOD_EXTRA_ARMOR_SHORT" then
                            mappedStatName = "ITEM_MOD_ARMOR_SHORT"
                        elseif statName == "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT" then
                            mappedStatName = "ITEM_MOD_ARMOR_PENETRATION_RATING_SHORT"
                        elseif statName == "ITEM_MOD_EXPERTISE_RATING_SHORT" then
                            mappedStatName = "ITEM_MOD_EXPERTISE_RATING_SHORT"
                        elseif statName == "ITEM_MOD_BLOCK_VALUE_SHORT" then
                            mappedStatName = "ITEM_MOD_BLOCK_RATING_SHORT"
                        elseif not isClassicSpec and (statName == "ITEM_MOD_INTELLECT_SHORT" or statName == "ITEM_MOD_AGILITY_SHORT" or statName == "ITEM_MOD_STRENGTH_SHORT") then
                            mappedStatName = common.get_stat_key(rule.stat) or statName
                        end

                        if statWeights[mappedStatName] then
                            local add = (statAmount * statWeights[mappedStatName])
                            if isClassicSpec and mappedStatName == "ITEM_MOD_ARMOR_SHORT" then
                                -- Bear Druids multiply leather armor heavily via Dire Bear Form; Plate/Mail tanks value ~25-35 Armor per Stamina
                                local armorScale = (isTank and classID == 1484) and 0.06 or 0.045
                                add = add * armorScale
                            end
                            score = score + add
                            statScore = statScore + add
                        end
                    end

                    -- Tertiary stat modifiers
                    if statName == "ITEM_MOD_CR_LIFESTEAL_SHORT" or statName == "ITEM_MOD_CR_SPEED_SHORT" then
                        score = score + statAmount
                        statScore = statScore + statAmount
                    end
                end
            end
        end
    end
    if isClassicSpec and not isClassicCasterStatSlot then
        local qBonus = sfui.highest.GetClassicQualityBonus(itm.quality or 1)
        if isCombatCore or statScore > 0 then
            score = score + qBonus
        end
    end
    if itm.itemEquipLoc == "INVTYPE_TRINKET" then
        local mult = common.get_trinket_value_multiplier(itm.link, specID)
        if mult and mult ~= 1.0 then
            score = score * mult
            statScore = statScore * mult
        end
    end
    itm.statScore = statScore
    itm.score = score
end

-- ══════════════════════════════════════════════════════════════════════════════
-- Shared Weapon Pair Scoring Helpers (Solvers / Owned Baselines / Upgrade Eval)
-- ══════════════════════════════════════════════════════════════════════════════
function sfui.highest.GetTwoHandPairBonus(itm, isClassicSpec, isPvP, isClassicCaster)
    if isClassicCaster then
        return (itm.ilvl or 1) * 0.05
    end
    local mult = isClassicSpec and 10 or (isPvP and 100 or 1000)
    local bonus = (itm.ilvl or 1) * mult
    if isClassicSpec then
        bonus = bonus + sfui.highest.GetClassicQualityBonus(itm.quality or 1)
    end
    return bonus
end

function sfui.highest.IsDualWieldOffhand(oh, rule)
    return oh ~= nil and (
        oh.itemEquipLoc == "INVTYPE_WEAPON"
        or oh.itemEquipLoc == "INVTYPE_WEAPONOFFHAND"
        or (oh.itemEquipLoc == "INVTYPE_2HWEAPON" and rule and rule.weaps and rule.weaps["2H_Dual"] == true)
    )
end

function sfui.highest.GetOffhandPairScore(oh, rule, context)
    if not oh then return 0 end
    local isClassicSpec = context and context.isClassicSpec
    local isTank = context and context.isTank
    local isHeal = context and context.isHeal
    local isClassicCaster = sfui.highest.IsClassicCasterContext(rule, context)
    local isDualWield = sfui.highest.IsDualWieldOffhand(oh, rule)
    if isClassicSpec and not isTank and not isHeal and not isClassicCaster and not isDualWield then
        return oh.statScore or 0
    end
    return oh.score or 0
end

function sfui.highest.ComputeWeaponPairComparison(best2H, best1H, bestOH, rule, context)
    local isClassicSpec = context and context.isClassicSpec
    local isPvP = context and context.isPvP
    local isTank = context and context.isTank
    local isHeal = context and context.isHeal
    local isClassicCaster = sfui.highest.IsClassicCasterContext(rule, context)
    local isDualWield = sfui.highest.IsDualWieldOffhand(bestOH, rule)
    local score2H = best2H and best2H.score or 0
    local ohEff = sfui.highest.GetOffhandPairScore(bestOH, rule, context)
    local scoreDual = (best1H and best1H.score or 0) + ohEff
    local isNonDWPhysicalOH = isClassicSpec and not isTank and not isHeal and not isClassicCaster and not isDualWield
    if best2H and bestOH and not isNonDWPhysicalOH then
        score2H = score2H + sfui.highest.GetTwoHandPairBonus(best2H, isClassicSpec, isPvP, isClassicCaster)
    end
    return score2H, scoreDual
end
