local addonName, addon = ...
sfui.highest = sfui.highest or {}

local _G = _G
local common = sfui.common
local GetItemInfo = sfui.common.get_item_info
local C_TooltipInfo = _G.C_TooltipInfo
local tonumber = _G.tonumber
local tostring = _G.tostring
local pairs = _G.pairs
local ipairs = _G.ipairs
local string = _G.string
local table = _G.table
local math = _G.math
local wipe = _G.wipe
local issecretvalue = sfui.common.issecretvalue

local FROSTBANE_TALENT_ID = 455993
local BREATH_OF_SINDRAGOSA_ID_1 = 1249658
local BREATH_OF_SINDRAGOSA_ID_2 = 152279

local function sfprint(msg)
    sfui.common.print(msg)
end

local function dbgSlotPrint(msg)
    sfprint("|cffffff00[debug]|r " .. tostring(msg))
end

local GetInventoryItemLink = sfui.common.get_inventory_item_link

-- ══════════════════════════════════════════════════════════════════════════════
-- Rich Stat-Weighted Item Upgrade Evaluator (Tooltips / DJ / Lootfeed / Quests)
-- ══════════════════════════════════════════════════════════════════════════════
sfui.gear = sfui.gear or {}

local UPGRADE_EVAL_CACHE_MAX = 3000
local _upgradeEvalBounded = sfui.pool.create_bounded_cache(UPGRADE_EVAL_CACHE_MAX)
local _upgradeEvalCache = _upgradeEvalBounded.data
local _ownedRoleBaselines = {}
local _ownedResistBaselines = {}
local _multiUpgradeEvalBounded = sfui.pool.create_bounded_cache(UPGRADE_EVAL_CACHE_MAX)
local _multiUpgradeEvalCache = _multiUpgradeEvalBounded.data
local _evalTargetSlots = {}
local CAMELOT_EXEMPT_UPGRADE_ITEMS = {
    [264908] = true, -- Ancient heirloom
}

local function InvalidateOwnedBaselineCache()
    wipe(_ownedRoleBaselines)
    wipe(_ownedResistBaselines)
    _multiUpgradeEvalBounded:Wipe()
end
sfui.highest.InvalidateOwnedBaselineCache = InvalidateOwnedBaselineCache

local function InvalidateUpgradeEvalCache()
    _upgradeEvalBounded:Wipe()
    _multiUpgradeEvalBounded:Wipe()
end
sfui.highest.InvalidateUpgradeEvalCache = InvalidateUpgradeEvalCache

local function ResolveEffectiveSpecContext(specID, isPvP, roleOverride, freshWeights)
    if not specID or specID == 0 then return nil end
    local rule = (sfui.highest.GetRule and sfui.highest.GetRule(specID)) or
    (sfui.highest.rules and sfui.highest.rules[specID])
    if not rule then return nil end

    local isClassicSpec = sfui.highest.isClassicOrVanilla()
    local playerClass, pClassID = sfui.talents.get_player_class()
    local classID = isClassicSpec and
    ((sfui.gear and sfui.gear.GetClassicClassID and sfui.gear.GetClassicClassID(specID)) or (specID >= 1482 and specID <= 1491 and specID)) or
    pClassID

    local cf = sfui.highest.ResolveClassFlags(specID, playerClass, classID)
    local isHunter = cf.isHunter

    if not isClassicSpec and specID == 251 then
        if common.is_talent_known(FROSTBANE_TALENT_ID) or common.is_talent_known(BREATH_OF_SINDRAGOSA_ID_1) or common.is_talent_known(BREATH_OF_SINDRAGOSA_ID_2) then
            rule = { armor = rule.armor, stat = rule.stat, weaps = { ["1H_Dual"] = true, ["2H"] = false }, allowedWeapons =
            rule.allowedWeapons }
        end
    elseif not isClassicSpec and specID == 70 then
        rule = { armor = rule.armor, stat = rule.stat, weaps = { ["2H"] = true }, allowedWeapons = rule.allowedWeapons }
    end

    local specDB, classicRole, cRoleLower, isTank, isHeal
    local hasRoleOverride = isClassicSpec and type(roleOverride) == "string" and roleOverride ~= ""
    if hasRoleOverride then
        cRoleLower = roleOverride:lower()
        classicRole = cRoleLower
        isTank = (cRoleLower == "tank" or cRoleLower == "bear" or cRoleLower == "prot")
        isHeal = (cRoleLower == "heal" or cRoleLower == "resto" or cRoleLower == "holy" or cRoleLower == "disc")
        local roleCfg = sfui.gear and sfui.gear.GetRoleConfig and sfui.gear.GetRoleConfig(cRoleLower, false)
        specDB = {
            classic_role    = cRoleLower,
            role            = isTank and "TANK" or (isHeal and "HEALER" or "DAMAGER"),
            is_tank         = isTank,
            is_healer       = isHeal,
            armor_ilvl_prio = (roleCfg and roleCfg.armor_ilvl_prio ~= nil) and roleCfg.armor_ilvl_prio or isTank,
            force_ilvl      = roleCfg and roleCfg.force_ilvl,
            stat_order      = roleCfg and roleCfg.stat_order,
            stat_equals     = roleCfg and roleCfg.stat_equals,
            stat_disabled   = roleCfg and roleCfg.stat_disabled,
            pawn_weights    = roleCfg and roleCfg.pawn_weights,
        }
    else
        local b = sfui.talents and sfui.talents.SPEC_BRIDGE and sfui.talents.SPEC_BRIDGE[specID]
        if isClassicSpec then
            specDB = SfuiDB and SfuiDB.gear and
            (SfuiDB.gear[specID] or (b and b.camelotID and SfuiDB.gear[b.camelotID]) or (b and b.classID and SfuiDB.gear[b.classID]))
        else
            specDB = SfuiDB and SfuiDB.gear and SfuiDB.gear[specID]
        end
        classicRole = (specDB and specDB.classic_role) or
        (sfui.gear and sfui.gear.GetClassicRole and sfui.gear.GetClassicRole(specID, specDB))
        cRoleLower = classicRole and classicRole:lower()
        isTank = (specDB and (specDB.is_tank or specDB.armor_ilvl_prio))
            or (cRoleLower == "tank" or cRoleLower == "bear" or cRoleLower == "prot")
            or (sfui.gear and sfui.gear.IsTankSpec and sfui.gear.IsTankSpec(specID, specDB)) or false
        isHeal = (specDB and specDB.is_healer)
            or (cRoleLower == "heal" or cRoleLower == "resto" or cRoleLower == "holy" or cRoleLower == "disc")
            or (sfui.gear and sfui.gear.IsHealerSpec and sfui.gear.IsHealerSpec(specID, specDB)) or false
    end
    local isRetPaladin = isClassicSpec and (cf.isPaladin or classID == 1486) and not isTank and not isHeal

    if isClassicSpec then
        rule = sfui.highest.ResolveClassicRoleRule(specID, rule, cRoleLower, isTank, isHeal, cf, false)
    end

    local useFresh = (freshWeights == true) or hasRoleOverride
    local pweights, statWeights = sfui.highest.ResolveStatWeights(specID, rule, specDB, useFresh)
    local forceIlvl = specDB and (specDB.force_ilvl == true)
    local armorIlvlPrio = (specDB and specDB.armor_ilvl_prio)
    if armorIlvlPrio == nil then armorIlvlPrio = isTank end
    local usesAmmo = sfui.api and sfui.api.UnitUsesAmmo and sfui.api.UnitUsesAmmo("player")

    local roleLabel = cRoleLower
    if not roleLabel or roleLabel == "" then
        local spName = common.get_spec_name and common.get_spec_name(specID)
        if spName and spName ~= "" then
            roleLabel = spName:lower()
        elseif isTank then
            roleLabel = "tank"
        elseif isHeal then
            roleLabel = "heal"
        else
            roleLabel = "dps"
        end
    end

    return {
        rule = rule,
        specDB = specDB,
        pweights = pweights,
        statWeights = statWeights,
        forceIlvl = forceIlvl,
        armorIlvlPrio = armorIlvlPrio,
        roleLabel = roleLabel,
        context = {
            isClassicSpec = isClassicSpec,
            isPvP = isPvP == true,
            forceIlvl = forceIlvl,
            isTank = isTank,
            isHeal = isHeal,
            isHunter = isHunter,
            isRetPaladin = isRetPaladin,
            classicRole = cRoleLower,
            classID = classID,
            playerClass = playerClass,
            usesAmmo = usesAmmo,
            prioritizeIlvl = false,
        },
    }
end

local function BuildScoredItemObj(link, slotID, specID, st, isEquipped)
    local _, _, itemQuality, baseIlvl, minLvl, _, _, _, instEquipLoc = GetItemInfo(link)
    if not instEquipLoc or instEquipLoc == "" then
        local _, _, _, eqLoc = common.get_item_instant_info(link)
        instEquipLoc = eqLoc
    end
    if not instEquipLoc or instEquipLoc == "" then return nil end

    local ilvl = common.get_item_level(link)
    if not ilvl or ilvl <= 0 then ilvl = baseIlvl or 1 end

    local rule = st.rule
    local isClassicSpec = st.context.isClassicSpec
    local primaryStatKey = common.get_stat_key(rule.stat)
    local statVal = sfui.highest.GetPrimaryStatValue and sfui.highest.GetPrimaryStatValue(link, primaryStatKey) or 0
    local obj = {
        link = link,
        itemID = common.get_item_id(link),
        setID = select(16, GetItemInfo(link)),
        ilvl = ilvl,
        minLevel = minLvl or 0,
        quality = itemQuality or common.get_item_quality(link) or 1,
        statVal = statVal,
        is2H = ((instEquipLoc == "INVTYPE_2HWEAPON" and not rule.weaps["2H_Dual"]) or ((not isClassicSpec) and (instEquipLoc == "INVTYPE_RANGED" or instEquipLoc == "INVTYPE_RANGEDRIGHT"))),
        isEquipped = isEquipped == true,
        equippedSlot = isEquipped and slotID or nil,
        itemEquipLoc = instEquipLoc,
        score = 0,
        statScore = 0,
        isEmbellished = sfui.highest.HasEmbellishment and
        sfui.highest.HasEmbellishment({ link = link, equippedSlot = isEquipped and slotID or nil }) or false,
        isLockedItem = false,
    }
    local ARMOR_SLOTS = sfui.highest.ARMOR_SLOTS
    local isArmor = ARMOR_SLOTS and ARMOR_SLOTS[slotID] == true
    local isWeaponSlot = (slotID == 16 or slotID == 17 or (isClassicSpec and slotID == 18))
    st.context.prioritizeIlvl = st.forceIlvl or (isArmor and st.armorIlvlPrio) or isWeaponSlot
    sfui.highest.ScoreItem(obj, slotID, specID, rule, st.pweights, st.statWeights, st.context)
    return obj
end

local function GetEquippedSlotLink(slotID)
    if sfui.inventory then
        if sfui.inventory.GetEquippedLink then
            local link = sfui.inventory.GetEquippedLink(slotID)
            if link and link ~= "" then
                return link
            end
        elseif sfui.inventory.GetEquipped then
            local eq = sfui.inventory.GetEquipped(slotID)
            if type(eq) == "table" and eq.link and eq.link ~= "" then
                return eq.link
            elseif type(eq) == "string" and eq ~= "" then
                return eq
            end
        end
    end
    return GetInventoryItemLink("player", slotID)
end

local function resolveBaselineLink(baselineBySlot, slotID)
    if baselineBySlot then
        local entry = baselineBySlot[slotID]
        return entry and entry.link or nil
    end
    return GetEquippedSlotLink(slotID)
end

local function resolveBaselineObj(baselineBySlot, slotID, specID, st)
    if baselineBySlot then
        local entry = baselineBySlot[slotID]
        if not entry then return nil end
        if type(entry) == "table" and entry.score ~= nil then
            return entry
        end
        local l = type(entry) == "table" and entry.link or entry
        return l and BuildScoredItemObj(l, slotID, specID, st, false) or nil
    end
    local eqLink = GetEquippedSlotLink(slotID)
    return eqLink and BuildScoredItemObj(eqLink, slotID, specID, st, true) or nil
end

local function EvaluateCandidateAgainstSpec(itemLink, specID, ignorePlayerLevel, isOffSpec, roleOverride, baselineBySlot)
    local isValid, _, _, itemEquipLoc = sfui.highest.IsItemValidForSpec(itemLink, specID, ignorePlayerLevel, nil,
        roleOverride)
    if not isValid or not itemEquipLoc or itemEquipLoc == "" then
        return nil
    end

    local st = ResolveEffectiveSpecContext(specID, false, roleOverride, roleOverride ~= nil)
    if not st or not st.rule then return nil end

    local numSlots = common.populate_slots_for_invtype(_evalTargetSlots, itemEquipLoc, st.rule.weaps["1H_Dual"],
        st.rule.weaps["2H_Dual"])
    if not numSlots or numSlots <= 0 then return nil end

    local candID = common.get_item_id(itemLink)
    local isUnique = select(17, GetItemInfo(itemLink))
    local lockedSlotMatch = nil
    if candID and isUnique then
        for i = 1, numSlots do
            local s = _evalTargetSlots[i]
            local eqLink = resolveBaselineLink(baselineBySlot, s)
            if eqLink and common.get_item_id(eqLink) == candID then
                lockedSlotMatch = s
                break
            end
        end
    end

    local bestGainPct = nil
    local bestScoreDelta = 0
    local bestIlvlDelta = 0
    local bestSlot = nil
    local requiresHigherLevel = false
    local playerLvl = _G.UnitLevel and _G.UnitLevel("player") or 1
    local isClassicCaster = sfui.highest.IsClassicCasterContext and
    sfui.highest.IsClassicCasterContext(st.rule, st.context) or false
    local isBareIDLink = itemLink:match("^item:%d+$") ~= nil

    for i = 1, numSlots do
        local slotID = _evalTargetSlots[i]
        if not lockedSlotMatch or lockedSlotMatch == slotID then
            local candObj = BuildScoredItemObj(itemLink, slotID, specID, st, false)
            local candValidScore = candObj and (candObj.score or 0) > 0
            if candValidScore and st.context.isClassicSpec then
                local eqLoc = candObj.itemEquipLoc
                local isCombatCoreCand = (((slotID == 16 or slotID == 17) and not isClassicCaster)
                    or slotID == 18 or (eqLoc == "INVTYPE_SHIELD" and st.context.isTank) or eqLoc == "INVTYPE_TRINKET"
                    or eqLoc == "INVTYPE_RELIC" or eqLoc == "INVTYPE_AMMO")
                if not isCombatCoreCand then
                    if common.is_random_enchant_item and common.is_random_enchant_item(itemLink) and (candObj.statScore or 0) <= 0 then
                        candValidScore = false
                    elseif (eqLoc == "INVTYPE_CLOAK" or eqLoc == "INVTYPE_NECK" or eqLoc == "INVTYPE_FINGER")
                        and (candObj.statScore or 0) <= 0 and playerLvl >= 15
                    then
                        candValidScore = false
                    end
                end
            end
            if candValidScore then
                if (candObj.minLevel or 0) > playerLvl then
                    requiresHigherLevel = true
                end

                local eqLink = resolveBaselineLink(baselineBySlot, slotID)
                local sameBaselineItem = (eqLink == itemLink)
                    or (baselineBySlot ~= nil and isBareIDLink and candID and eqLink and common.get_item_id(eqLink) == candID)
                if not sameBaselineItem then
                    local candEff = candObj.score or 0
                    local eqEff = 0
                    local eqIlvl = 0

                    if slotID == 16 and candObj.is2H then
                        local eq16 = resolveBaselineObj(baselineBySlot, 16, specID, st)
                        local eq17 = resolveBaselineObj(baselineBySlot, 17, specID, st)
                        if eq16 and eq17 and not eq16.is2H then
                            candEff, eqEff = sfui.highest.ComputeWeaponPairComparison(candObj, eq16, eq17, st.rule,
                                st.context)
                            eqIlvl = ((eq16.ilvl or 0) + (eq17.ilvl or 0)) * 0.5
                        elseif eq16 then
                            eqEff = eq16.score or 0
                            eqIlvl = eq16.ilvl or 0
                        elseif eq17 then
                            eqEff = sfui.highest.GetOffhandPairScore(eq17, st.rule, st.context)
                            eqIlvl = eq17.ilvl or 0
                        end
                    elseif (slotID == 16 or slotID == 17) and not candObj.is2H then
                        local eq16 = resolveBaselineObj(baselineBySlot, 16, specID, st)
                        if eq16 and eq16.is2H then
                            if st.context.isClassicSpec and not isClassicCaster then
                                if st.rule.weaps["1H_Dual"] then
                                    local total2H = (eq16.score or 0) +
                                    sfui.highest.GetTwoHandPairBonus(eq16, true, false, false)
                                    eqEff = total2H * ((slotID == 16) and 0.62 or 0.38)
                                else
                                    eqEff = eq16.score or 0
                                end
                            else
                                eqEff = ((eq16.score or 0) + sfui.highest.GetTwoHandPairBonus(eq16, st.context.isClassicSpec, false, isClassicCaster)) *
                                0.5
                            end
                            eqIlvl = eq16.ilvl or 0
                        elseif eqLink then
                            local eqObj = resolveBaselineObj(baselineBySlot, slotID, specID, st)
                            eqEff = eqObj and eqObj.score or 0
                            eqIlvl = eqObj and eqObj.ilvl or 0
                        end
                    elseif eqLink then
                        local eqObj = resolveBaselineObj(baselineBySlot, slotID, specID, st)
                        eqEff = eqObj and eqObj.score or 0
                        eqIlvl = eqObj and eqObj.ilvl or 0
                    end

                    local delta = candEff - eqEff
                    if delta > 0.5 then
                        local pct = (eqEff > 0) and ((delta / eqEff) * 100) or 100
                        if pct >= 0.2 and (not bestGainPct or pct > bestGainPct) then
                            bestGainPct = pct
                            bestScoreDelta = delta
                            bestIlvlDelta = (candObj.ilvl or 0) - eqIlvl
                            bestSlot = slotID
                        end
                    end
                end
            end
        end
    end

    if bestGainPct and bestSlot then
        return {
            isUpgrade = true,
            pctGain = bestGainPct,
            scoreDelta = bestScoreDelta,
            ilvlDelta = bestIlvlDelta,
            isOffSpec = isOffSpec == true,
            slotID = bestSlot,
            specID = specID,
            roleLabel = st.roleLabel,
            requiresHigherLevel = requiresHigherLevel,
        }
    end
    return nil
end

local function normalizeEvaluatedItemLink(itemLinkOrID)
    if not itemLinkOrID then return nil end
    if issecretvalue and issecretvalue(itemLinkOrID) then return nil end

    local itemLink = itemLinkOrID
    if type(itemLinkOrID) == "number" then
        if itemLinkOrID <= 0 or itemLinkOrID ~= itemLinkOrID then
            return nil
        end
        local _, resolved = GetItemInfo(itemLinkOrID)
        itemLink = resolved or ("item:" .. tostring(itemLinkOrID))
    elseif type(itemLinkOrID) ~= "string" or itemLinkOrID == "" then
        return nil
    end

    local checkID = type(itemLinkOrID) == "number" and itemLinkOrID or common.get_item_id(itemLink)
    if sfui.isCamelot and checkID and CAMELOT_EXEMPT_UPGRADE_ITEMS[checkID] then
        return nil
    end

    local name = GetItemInfo(itemLink)
    if not name then
        local id = checkID or common.get_item_id(itemLink)
        if id and common.request_item_load then
            common.request_item_load(id)
        end
        return nil
    end
    return itemLink, checkID
end

function sfui.gear.EvaluateItemUpgrade(itemLinkOrID, explicitSpecID, ignorePlayerLevel)
    local itemLink = normalizeEvaluatedItemLink(itemLinkOrID)
    if not itemLink then return nil end

    local ignoreLvl = (ignorePlayerLevel ~= false)
    local activeSpecID = explicitSpecID or sfui.common.get_current_spec_id()
    if not activeSpecID or activeSpecID == 0 then return nil end

    local cacheKey = itemLink ..
    ":" .. tostring(activeSpecID) .. ":" .. (explicitSpecID and "x" or "a") .. ":" .. (ignoreLvl and "1" or "0")
    local cached = _upgradeEvalCache[cacheKey]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end

    local res = EvaluateCandidateAgainstSpec(itemLink, activeSpecID, ignoreLvl, false)
    if not res and not explicitSpecID then
        local _, specIDs = sfui.common.get_player_specs()
        if specIDs and #specIDs > 1 then
            for _, offSpecID in ipairs(specIDs) do
                if offSpecID ~= activeSpecID then
                    local offRes = EvaluateCandidateAgainstSpec(itemLink, offSpecID, ignoreLvl, true)
                    if offRes then
                        res = offRes
                        break
                    end
                end
            end
        end
    end

    _upgradeEvalBounded:Set(cacheKey, res or false)
    return res
end

sfui.highest.EvaluateDetailedUpgrade = sfui.gear.EvaluateItemUpgrade

function sfui.highest.EvaluateItemUpgrade(itemLink, overrideIlvl, currentEquippedIlvl)
    if type(currentEquippedIlvl) == "number" then
        if not itemLink then return false, false end
        local activeSpecID = sfui.common.get_current_spec_id()
        if not activeSpecID or activeSpecID == 0 then return false, false end
        local function CheckSpecUpgrade(specID)
            local isValid, baseIlvl = sfui.highest.IsItemValidForSpec(itemLink, specID)
            if not isValid then return false end
            local itemLevel = overrideIlvl or baseIlvl or 1
            local _, _, _, itemEquipLoc = common.get_item_instant_info(itemLink)
            if itemEquipLoc == "INVTYPE_TRINKET" then
                local mult = common.get_trinket_value_multiplier(itemLink, specID)
                if mult and mult < 1.0 then itemLevel = itemLevel * mult end
            end
            return itemLevel and itemLevel > currentEquippedIlvl or false
        end
        if CheckSpecUpgrade(activeSpecID) then return true, false end
        local _, specIDs = sfui.common.get_player_specs()
        if specIDs and #specIDs > 1 then
            for _, offSpecID in ipairs(specIDs) do
                if offSpecID ~= activeSpecID and CheckSpecUpgrade(offSpecID) then
                    return true, true
                end
            end
        end
        return false, false
    end

    local res = sfui.gear.EvaluateItemUpgrade(itemLink, nil, false)
    if res and res.isUpgrade then
        return true, res.isOffSpec == true, res
    end
    return false, false, nil
end

if sfui.events then
    local function onGearContextChanged()
        InvalidateUpgradeEvalCache()
        InvalidateOwnedBaselineCache()
        if sfui.highest.InvalidateResistSummaryCache then
            sfui.highest.InvalidateResistSummaryCache()
        end
    end
    local function onOwnedInventoryChanged()
        InvalidateOwnedBaselineCache()
        if sfui.highest.InvalidateResistSummaryCache then
            sfui.highest.InvalidateResistSummaryCache()
        end
    end
    local function onValidityContextChanged()
        InvalidateOwnedBaselineCache()
        if sfui.highest.ClearValidationCache then
            sfui.highest.ClearValidationCache()
        else
            onGearContextChanged()
        end
    end
    if sfui.events.RegisterMessage then
        sfui.events.RegisterMessage("SFUI_EQUIPMENT_DELTA", onGearContextChanged)
        sfui.events.RegisterMessage("SFUI_INVENTORY_DELTA", onOwnedInventoryChanged)
        sfui.events.RegisterMessage("SFUI_BANK_GEAR_UPDATED", onOwnedInventoryChanged)
        sfui.events.RegisterMessage("SFUI_GEAR_TRACKED_CHANGED", onOwnedInventoryChanged)
        sfui.events.RegisterMessage("SFUI_ROLE_CONTEXT_CHANGED", onValidityContextChanged)
    end
    if sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", onGearContextChanged)
        sfui.events.RegisterEvent("PLAYER_LEVEL_UP", onValidityContextChanged)
        if sfui.isRetail then
            sfui.events.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", onValidityContextChanged)
            sfui.events.RegisterEvent("TRAIT_CONFIG_UPDATED", onValidityContextChanged)
        else
            sfui.events.RegisterEvent("CHARACTER_POINTS_CHANGED", onValidityContextChanged)
            sfui.events.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", onValidityContextChanged)
            sfui.events.RegisterEvent("SKILL_LINES_CHANGED", onValidityContextChanged)
            sfui.events.RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE", onValidityContextChanged)
        end
    end
end

local function getSchoolColorHex(schoolKey)
    local def = common and common.RESIST_SCHOOL_BY_KEY and schoolKey and common.RESIST_SCHOOL_BY_KEY[schoolKey]
    local c = def and def.color
    if not c then return "66ccff" end
    return sfui.colors.rgb_to_hex(c, 0.4, 0.8, 1.0)
end
sfui.highest.GetSchoolColorHex = getSchoolColorHex

if sfui.tooltips and sfui.tooltips.RegisterItemProvider then
    sfui.tooltips.RegisterItemProvider("gear_upgrade", 10, function(tooltip, ctx)
        if SfuiDB and SfuiDB.enableUpgradeTooltips == false then return end
        if not ctx.itemLink and not ctx.itemID then return end
        if not ctx.equipLoc or ctx.equipLoc == "" or ctx.equipLoc == "INVTYPE_NON_EQUIP" or ctx.equipLoc == "INVTYPE_BAG" then
            return
        end

        -- Skip when hovering currently equipped CharacterFrame slots so Ring 1 never claims to upgrade Ring 2
        local owner = tooltip.GetOwner and tooltip:GetOwner()
        if owner and owner.GetParent and _G.PaperDollItemsFrame and owner:GetParent() == _G.PaperDollItemsFrame then
            return
        end

        if sfui.isRetail or not (sfui.gear and sfui.gear.EvaluateItemUpgradeMulti) then
            local eval = sfui.gear.EvaluateItemUpgrade(ctx.itemLink or ctx.itemID, nil, true)
            if not eval or not eval.isUpgrade then return end

            local pctStr = (eval.pctGain >= 99.5) and "empty slot" or string.format("+%.1f%%", eval.pctGain)
            local roleSuffix = (eval.roleLabel and eval.roleLabel ~= "") and (" (" .. eval.roleLabel .. ")") or ""
            local lvlNote = eval.requiresHigherLevel and " · higher lvl" or ""

            if eval.isOffSpec then
                tooltip:AddLine(string.format("|cff66ccffoff-spec upgrade:|r %s%s%s", pctStr, roleSuffix, lvlNote))
            else
                tooltip:AddLine(string.format("|cff33ff88upgrade:|r %s%s%s", pctStr, roleSuffix, lvlNote))
            end
            return
        end

        local multi = sfui.gear.EvaluateItemUpgradeMulti(ctx.itemLink or ctx.itemID, true)
        if not multi then return end

        local prim = multi.primary
        if prim and prim.isUpgrade then
            local pctStr = (prim.pctGain >= 99.5) and "empty slot" or string.format("+%.1f%%", prim.pctGain)
            local roleSuffix = (prim.roleLabel and prim.roleLabel ~= "") and (" (" .. prim.roleLabel .. ")") or ""
            local lvlNote = prim.requiresHigherLevel and " · higher lvl" or ""
            if prim.isOffSpec then
                tooltip:AddLine(string.format("|cff66ccffoff-spec upgrade:|r %s%s%s", pctStr, roleSuffix, lvlNote))
            else
                tooltip:AddLine(string.format("|cff33ff88upgrade:|r %s%s%s", pctStr, roleSuffix, lvlNote))
            end
        end

        local hasOffRoles = multi.offRoles and #multi.offRoles > 0
        local hasResists = multi.resists and #multi.resists > 0
        if hasOffRoles or hasResists then
            local tokens = {}
            local anyHigherLvl = false
            if hasOffRoles then
                for _, e in ipairs(multi.offRoles) do
                    local pctStr = (e.pctGain >= 99.5) and "empty" or string.format("+%.0f%%", e.pctGain)
                    tokens[#tokens + 1] = pctStr .. " " .. tostring(e.roleLabel or "")
                    if e.requiresHigherLevel then anyHigherLvl = true end
                end
            end
            if hasResists then
                for _, e in ipairs(multi.resists) do
                    local hex = getSchoolColorHex(e.schoolKey)
                    local deltaNote = (e.ownedResist and e.ownedResist > 0) and
                    string.format(" (+%d)", e.resistDelta or 0) or ""
                    tokens[#tokens + 1] = string.format("|cff%s+%d %s|r%s", hex, e.resistVal or 0,
                        tostring(e.schoolKey or ""), deltaNote)
                    if e.requiresHigherLevel then anyHigherLvl = true end
                end
            end
            local lvlNote = anyHigherLvl and " · higher lvl" or ""
            tooltip:AddLine("|cff66ccffoff-set:|r " .. table.concat(tokens, " · ") .. lvlNote)
        end

        if multi.ownedInSets and #multi.ownedInSets > 0 then
            tooltip:AddLine("|cffe6cc80best owned:|r " .. table.concat(multi.ownedInSets, ", "))
        end
    end)
end

local function compare_slot_candidates(a, b)
    if a.score ~= b.score then return a.score > b.score end
    if a.isEquipped ~= b.isEquipped then return a.isEquipped == true end
    return (a.physId or 0) < (b.physId or 0)
end

-- ══════════════════════════════════════════════════════════════════════════════
-- Best Items Engine Coordinator
-- ══════════════════════════════════════════════════════════════════════════════
function sfui.highest.GetBestItems(isPvP)
    local specID = sfui.common.get_current_spec_id()
    if not specID or specID == 0 then return nil end
    local rule = (sfui.highest.GetRule and sfui.highest.GetRule(specID)) or sfui.highest.rules[specID]
    if not rule then return nil end

    local isClassicSpec         = sfui.highest.isClassicOrVanilla()
    local playerClass, pClassID = sfui.talents.get_player_class()
    local classID               = isClassicSpec and
    ((sfui.gear and sfui.gear.GetClassicClassID and sfui.gear.GetClassicClassID(specID)) or (specID and specID >= 1482 and specID <= 1491 and specID)) or
    pClassID

    local cf                    = sfui.highest.ResolveClassFlags(specID, playerClass, classID)
    local isPaladin             = cf.isPaladin
    local isShaman              = cf.isShaman
    local isDruid               = cf.isDruid
    local isDK                  = cf.isDK
    local isHunter              = cf.isHunter

    -- Dynamic Frost DK Talent Overrides
    if not isClassicSpec and specID == 251 then
        if common.is_talent_known(FROSTBANE_TALENT_ID) or common.is_talent_known(BREATH_OF_SINDRAGOSA_ID_1) or common.is_talent_known(BREATH_OF_SINDRAGOSA_ID_2) then
            rule = { armor = rule.armor, stat = rule.stat, weaps = { ["1H_Dual"] = true, ["2H"] = false }, allowedWeapons =
            rule.allowedWeapons }
        end
    end

    -- Retail Retribution Paladin (70): ALWAYS use 2H weapons exclusively
    if not isClassicSpec and specID == 70 then
        rule = { armor = rule.armor, stat = rule.stat, weaps = { ["2H"] = true }, allowedWeapons = rule.allowedWeapons }
    end

    local b = sfui.talents.SPEC_BRIDGE[specID]
    local specDB
    if isClassicSpec then
        specDB = SfuiDB and SfuiDB.gear and
        (SfuiDB.gear[specID] or (b and b.camelotID and SfuiDB.gear[b.camelotID]) or (b and b.classID and SfuiDB.gear[b.classID]))
    else
        specDB = SfuiDB and SfuiDB.gear and SfuiDB.gear[specID]
    end
    local classicRole = (specDB and specDB.classic_role) or
    (sfui.gear and sfui.gear.GetClassicRole and sfui.gear.GetClassicRole(specID, specDB))
    local cRoleLower = classicRole and classicRole:lower()
    local isTank = (specDB and (specDB.is_tank or specDB.armor_ilvl_prio))
        or (cRoleLower == "tank" or cRoleLower == "bear" or cRoleLower == "prot")
        or (sfui.gear and sfui.gear.IsTankSpec and sfui.gear.IsTankSpec(specID, specDB)) or false
    local isHeal = (specDB and specDB.is_healer)
        or (cRoleLower == "heal" or cRoleLower == "resto" or cRoleLower == "holy" or cRoleLower == "disc")
        or (sfui.gear and sfui.gear.IsHealerSpec and sfui.gear.IsHealerSpec(specID, specDB)) or false
    local isRetPaladin = isClassicSpec and (isPaladin or classID == 1486) and not isTank and not isHeal

    -- Classic Role Weapon & Stat Override
    if isClassicSpec then
        rule = sfui.highest.ResolveClassicRoleRule(specID, rule, cRoleLower, isTank, isHeal, cf, false)
    end

    -- Persistent GC Table Pooling
    sfui.highest.itemDataPool = sfui.highest.itemDataPool or {}
    sfui.highest.pooledBest = sfui.highest.pooledBest or {}
    local itemDataPool = sfui.highest.itemDataPool
    local poolIndex = 0

    local best = sfui.highest.pooledBest
    local usesAmmo = sfui.api.UnitUsesAmmo and sfui.api.UnitUsesAmmo("player")
    local startSlot = (isClassicSpec and usesAmmo) and 0 or 1
    for i = startSlot, 19 do
        best[i] = best[i] or {}
        wipe(best[i])
    end

    local pooledTargetSlots = {}
    local evaluateIndex = 0

    local function evaluate(itemLink, isEquipped, slotOverride, bag, slot)
        evaluateIndex = evaluateIndex + 1
        local isValid, baseIlvl, statVal, itemEquipLoc, itemQuality = sfui.highest.IsItemValidForSpec(itemLink, specID)
        if not isValid then return end

        -- Slot lock evaluation
        local isLockedItem = false
        do
            local itemID = common.get_item_id(itemLink)
            local specGear = itemID and SfuiDB and SfuiDB.gear and SfuiDB.gear[specID]
            local lockTable = specGear and (isPvP and specGear.locked_items_pvp or specGear.locked_items_pve)
            if not lockTable and specGear then lockTable = specGear.locked_items end
            if lockTable and lockTable[itemID] then
                if isEquipped then
                    return
                else
                    isLockedItem = true
                end
            end
        end

        local itemLevel = baseIlvl or 1

        -- PvP Tooltip parsing for scaled ilvls
        if isPvP then
            local cachedIlvl = sfui.highest.pvpIlvlCache[itemLink]
            if cachedIlvl then
                if cachedIlvl > 0 and cachedIlvl > itemLevel then
                    itemLevel = cachedIlvl
                end
            else
                local foundScaling = false
                local tooltipData = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(itemLink)
                if tooltipData then
                    for _, line in ipairs(tooltipData.lines) do
                        local leftText = line.leftText
                        if leftText then
                            local cleanText = sfui.common.strip_colors(leftText)
                            local ltext = cleanText:lower()
                            if ltext:find("level") and (ltext:find("pvp") or ltext:find("arena") or ltext:find("battleground")) then
                                local pvpMatch = cleanText:match("(%d%d%d)")
                                if pvpMatch then
                                    local scaledIlvl = tonumber(pvpMatch)
                                    local maxScaled = (sfui.config and sfui.config.gear and sfui.config.gear.maxScaledILvl) or
                                    1000
                                    if scaledIlvl and scaledIlvl > itemLevel and scaledIlvl < maxScaled then
                                        itemLevel = scaledIlvl
                                        sfui.highest.pvpCacheSet(itemLink, scaledIlvl)
                                        foundScaling = true
                                    end
                                end
                            end
                        end
                    end
                end

                if not foundScaling and tooltipData and tooltipData.lines and #tooltipData.lines > 1 then
                    sfui.highest.pvpCacheSet(itemLink, -1)
                end
            end
        end

        local numSlots
        if slotOverride then
            numSlots = 1
            pooledTargetSlots[1] = slotOverride
        else
            numSlots = common.populate_slots_for_invtype(pooledTargetSlots, itemEquipLoc, rule.weaps["1H_Dual"],
                rule.weaps["2H_Dual"])
        end

        local itemID = common.get_item_id(itemLink)
        local setID = select(16, GetItemInfo(itemLink))
        local quality = itemQuality or common.get_item_quality(itemLink) or 1
        local is2H = ((itemEquipLoc == "INVTYPE_2HWEAPON" and not rule.weaps["2H_Dual"])
            or ((not isClassicSpec) and (itemEquipLoc == "INVTYPE_RANGED" or itemEquipLoc == "INVTYPE_RANGEDRIGHT")))
        local equippedSlot = isEquipped and slotOverride or nil
        local physId = isEquipped and (-(slotOverride + 1000)) or evaluateIndex
        local equipReason = nil
        if isLockedItem then
            if itemEquipLoc == "INVTYPE_TRINKET" then
                equipReason = "Locked Trinket"
            elseif itemEquipLoc == "INVTYPE_FINGER" then
                equipReason = "Locked Ring"
            elseif itemEquipLoc == "INVTYPE_NECK" then
                equipReason = "Locked Neck"
            elseif itemEquipLoc == "INVTYPE_AMMO" then
                equipReason = "Locked Ammo"
            elseif itemEquipLoc == "INVTYPE_RELIC" then
                if isShaman then
                    equipReason = "Locked Totem"
                elseif isPaladin then
                    equipReason = "Locked Libram"
                elseif isDruid then
                    equipReason = "Locked Idol"
                elseif isDK then
                    equipReason = "Locked Sigil"
                else
                    equipReason = "Locked Relic"
                end
            elseif itemEquipLoc == "INVTYPE_WEAPON" or itemEquipLoc == "INVTYPE_2HWEAPON" or itemEquipLoc == "INVTYPE_WEAPONMAINHAND" or itemEquipLoc == "INVTYPE_WEAPONOFFHAND" or itemEquipLoc == "INVTYPE_SHIELD" or itemEquipLoc == "INVTYPE_HOLDABLE" or itemEquipLoc == "INVTYPE_RANGED" or itemEquipLoc == "INVTYPE_RANGEDRIGHT" or itemEquipLoc == "INVTYPE_THROWN" then
                equipReason = "Locked Weapon"
            else
                equipReason = "Locked Item"
            end
        end
        local isEmbellished = nil

        for i = 1, numSlots do
            local s                 = pooledTargetSlots[i]
            poolIndex               = poolIndex + 1
            itemDataPool[poolIndex] = itemDataPool[poolIndex] or {}
            local itemData          = itemDataPool[poolIndex]

            itemData.link           = itemLink
            itemData.itemID         = itemID
            itemData.setID          = setID
            itemData.ilvl           = itemLevel
            itemData.quality        = quality
            itemData.statVal        = statVal
            itemData.is2H           = is2H
            itemData.isEquipped     = isEquipped
            itemData.equippedSlot   = equippedSlot
            itemData.physId         = physId
            itemData.itemEquipLoc   = itemEquipLoc
            itemData.bag            = bag
            itemData.slot           = slot
            itemData.score          = nil
            itemData.statScore      = 0
            if isEmbellished == nil then
                isEmbellished = sfui.highest.HasEmbellishment(itemData)
            end
            itemData.isEmbellished = isEmbellished
            itemData.isLockedItem  = isLockedItem
            itemData.isTier        = nil
            itemData.equipReason   = equipReason

            table.insert(best[s], itemData)
            if _G.SFUI_DEBUG_SLOT and s == _G.SFUI_DEBUG_SLOT then
                local nameStr = GetItemInfo(itemLink) or itemLink
                dbgSlotPrint(string.format("[slot%d] ADDED %s | ilvl=%.0f | emb=%s | equipped=%s | bag=%s,slot=%s",
                    s, tostring(nameStr), itemLevel, tostring(itemData.isEmbellished), tostring(isEquipped),
                    tostring(bag), tostring(slot)))
            end
        end
    end

    -- 1. Scan equipped
    local maxEquippedSlot = isClassicSpec and 18 or 17
    local minEquippedSlot = (isClassicSpec and usesAmmo) and 0 or 1
    for slotID = minEquippedSlot, maxEquippedSlot do
        if slotID ~= 4 then -- skip shirt
            local link = GetInventoryItemLink("player", slotID)
            if link then
                if slotID == 0 then
                    local count = _G.GetInventoryItemCount and _G.GetInventoryItemCount("player", 0) or 0
                    if issecretvalue and issecretvalue(count) then count = 0 end
                    if type(count) == "number" and count > 0 then
                        evaluate(link, true, slotID)
                    end
                else
                    evaluate(link, true, slotID)
                end
            end
        end
    end

    -- 2. Scan bags
    sfui.common.for_each_bag_item(function(bag, slot, itemID, link)
        if link then evaluate(link, false, nil, bag, slot) end
    end, true, true, false)

    -- Resolve Stat Weights
    local pweights, statWeights = sfui.highest.ResolveStatWeights(specID, rule, specDB, false)

    local forceIlvl = specDB and (specDB.force_ilvl == true)
    local armorIlvlPrio = (specDB and specDB.armor_ilvl_prio)
    if armorIlvlPrio == nil then
        armorIlvlPrio = isTank
    end

    local context = {
        isClassicSpec = isClassicSpec,
        isPvP = isPvP,
        forceIlvl = forceIlvl,
        isTank = isTank,
        isHeal = isHeal,
        isHunter = isHunter,
        isRetPaladin = isRetPaladin,
        classicRole = cRoleLower,
        classID = classID,
        playerClass = playerClass,
        usesAmmo = usesAmmo,
        prioritizeIlvl = false,
    }

    -- Score all items
    local ARMOR_SLOTS = sfui.highest.ARMOR_SLOTS
    for slotID, items in pairs(best) do
        local isArmor = ARMOR_SLOTS[slotID] == true
        local isWeaponSlot = (slotID == 16 or slotID == 17 or (isClassicSpec and slotID == 18))
        context.prioritizeIlvl = forceIlvl or (isArmor and armorIlvlPrio) or isWeaponSlot

        for _, itm in ipairs(items) do
            sfui.highest.ScoreItem(itm, slotID, specID, rule, pweights, statWeights, context)
        end
    end

    -- Sort candidates per slot
    for slotID, items in pairs(best) do
        table.sort(items, compare_slot_candidates)
        if _G.SFUI_DEBUG_SLOT and slotID == _G.SFUI_DEBUG_SLOT then
            dbgSlotPrint("=== Slot " .. slotID .. " candidates after scoring ===")
            for rank, itm in ipairs(items) do
                local nm = GetItemInfo(itm.link) or itm.link
                dbgSlotPrint(string.format("  #%d %s | ilvl=%.0f | emb=%s | score=%.1f | equipped=%s",
                    rank, tostring(nm), itm.ilvl, tostring(itm.isEmbellished), itm.score, tostring(itm.isEquipped)))
            end
            _G.SFUI_DEBUG_SLOT = nil
        end
    end

    local finalPick = {}

    -- Protect locked slots: retain equipped locked items directly in finalPick
    local lockedSlotIDs = isClassicSpec and
    (usesAmmo and { 2, 11, 12, 13, 14, 16, 17, 18, 0 } or { 2, 11, 12, 13, 14, 16, 17, 18 }) or
    { 2, 11, 12, 13, 14, 16, 17 }
    for _, slotID in ipairs(lockedSlotIDs) do
        local link = GetInventoryItemLink("player", slotID)
        local count = (slotID == 0) and (_G.GetInventoryItemCount and _G.GetInventoryItemCount("player", 0) or 0) or 1
        if issecretvalue and issecretvalue(count) then count = 0 end
        if link and (slotID ~= 0 or (type(count) == "number" and count > 0)) then
            local itemID = common.get_item_id(link)
            local specGear = itemID and SfuiDB and SfuiDB.gear and SfuiDB.gear[specID]
            local lockTable = specGear and (isPvP and specGear.locked_items_pvp or specGear.locked_items_pve)
            if not lockTable and specGear then lockTable = specGear.locked_items end
            if lockTable and lockTable[itemID] then
                local _, _, _, itemEquipLoc = common.get_item_instant_info(link)
                local effectiveILvl = common.get_item_level(link)
                local itmObj = {
                    link = link,
                    itemID = itemID,
                    setID = select(16, GetItemInfo(link)),
                    ilvl = effectiveILvl,
                    statVal = 0,
                    is2H = ((itemEquipLoc == "INVTYPE_2HWEAPON" and not rule.weaps["2H_Dual"]) or ((not isClassicSpec) and (itemEquipLoc == "INVTYPE_RANGED" or itemEquipLoc == "INVTYPE_RANGEDRIGHT"))),
                    isEquipped = true,
                    equippedSlot = slotID,
                    physId = -(slotID + 1000),
                    itemEquipLoc = itemEquipLoc,
                    score = 9999999,
                    isLockedItem = true,
                    equipReason = (slotID == 13 or slotID == 14) and "Locked Trinket"
                        or (slotID == 11 or slotID == 12) and "Locked Ring"
                        or (slotID == 2) and "Locked Neck"
                        or (slotID == 18 and itemEquipLoc == "INVTYPE_RELIC") and (
                            isShaman and "Locked Totem"
                            or isPaladin and "Locked Libram"
                            or isDruid and "Locked Idol"
                            or isDK and "Locked Sigil"
                            or "Locked Relic"
                        )
                        or (slotID == 16 or slotID == 17 or slotID == 18) and "Locked Weapon"
                        or (slotID == 0) and "Locked Ammo"
                        or "Locked Item",
                }
                itmObj.isEmbellished = sfui.highest.HasEmbellishment(itmObj)
                finalPick[slotID] = itmObj
                best[slotID] = nil
            end
        end
    end

    -- Run Solver Pipeline
    sfui.highest.SolveTierSets(best, finalPick, specDB)
    sfui.highest.SolveWeapons(best, finalPick, specID, rule, context)
    sfui.highest.SolveEmbellishments(best, finalPick, specDB)
    sfui.highest.SolveRemainingSlots(best, finalPick, isClassicSpec, usesAmmo)

    return finalPick
end

-- ══════════════════════════════════════════════════════════════════════════════
-- Max-Resistance Solver & Summary Engine (Classic / Camelot)
-- ══════════════════════════════════════════════════════════════════════════════
local resistSummaryCache = {}

function sfui.highest.InvalidateResistSummaryCache()
    wipe(resistSummaryCache)
end

local function clonePickEntry(itm)
    if type(itm) ~= "table" then return nil end
    local copy = {}
    for k, v in pairs(itm) do
        copy[k] = v
    end
    return copy
end

local function getItemUniqueMeta(itemID, link)
    local isUnique, _, limitCount, limitCat
    local ci = _G.C_Item
    if ci and ci.GetItemUniquenessByID and (itemID or link) then
        isUnique, _, limitCount, limitCat = ci.GetItemUniquenessByID(itemID or link)
    end
    if isUnique == nil and GetItemInfo and link then
        isUnique = select(17, GetItemInfo(link)) and true or false
    end
    return isUnique == true, limitCount, limitCat
end

local function getPhysicalItemKey(itm)
    if not itm then return nil end
    if itm.isEquipped and itm.equippedSlot then
        return "eq:" .. tostring(itm.equippedSlot)
    elseif itm.bag ~= nil and itm.slot ~= nil then
        return "bag:" .. tostring(itm.bag) .. ":" .. tostring(itm.slot)
    elseif itm.physId ~= nil then
        return "phys:" .. tostring(itm.physId)
    end
    return itm.link
end

local function isItemUniqueConflict(cand, picked)
    if not cand or not picked then return false end
    local keyA = getPhysicalItemKey(cand)
    local keyB = getPhysicalItemKey(picked)
    if keyA and keyB and keyA == keyB then
        return true
    end
    if picked.physId and cand.physId and picked.physId == cand.physId then
        return true
    end
    if cand.itemID and picked.itemID and cand.itemID == picked.itemID then
        if cand.isUnique or picked.isUnique then
            return true
        end
    end
    if cand.limitCategoryID and cand.limitCategoryCount == 1 and picked.limitCategoryID
        and picked.limitCategoryID == cand.limitCategoryID
    then
        return true
    end
    return false
end

local function compareResistCandidates(a, b)
    local ra, rb = a.resistVal or 0, b.resistVal or 0
    if ra ~= rb then return ra > rb end
    if (a.isProperArmor == true) ~= (b.isProperArmor == true) then
        return a.isProperArmor == true
    end
    local sa, sb = a.baselineScore or 0, b.baselineScore or 0
    if sa ~= sb then return sa > sb end
    local ia, ib = a.ilvl or 0, b.ilvl or 0
    if ia ~= ib then return ia > ib end
    local ba = (a.isBound == true or a.isEquipped == true)
    local bb = (b.isBound == true or b.isEquipped == true)
    if ba ~= bb then return ba end
    if (a.isEquipped == true) ~= (b.isEquipped == true) then
        return a.isEquipped == true
    end
    return (a.physId or 0) < (b.physId or 0)
end

local function getSchoolResistForItem(itemID, link, schoolKey)
    local fn = common.get_item_resistances
    if not fn then return 0 end
    local tbl = fn(itemID, link)
    local v = tbl and tbl[schoolKey]
    return (type(v) == "number" and v > 0) and v or 0
end

local function buildResistCandidate(link, itemID, isEquipped, slotOverride, bag, slot, schoolKey, evalIdx,
                                    baselineScoreByLink, isProperArmor, itemLevel, itemEquipLoc, is2H, isBound)
    local resistVal = getSchoolResistForItem(itemID, link, schoolKey)
    local isUnique, limitCount, limitCat = getItemUniqueMeta(itemID, link)
    return {
        link               = link,
        itemID             = itemID,
        ilvl               = itemLevel or (link and common.get_item_level(link)) or 0,
        is2H               = is2H == true,
        isEquipped         = isEquipped == true,
        equippedSlot       = isEquipped and slotOverride or nil,
        physId             = isEquipped and (-(slotOverride + 1000)) or evalIdx,
        itemEquipLoc       = itemEquipLoc or (link and common.get_item_equip_loc(link)) or "",
        bag                = bag,
        slot               = slot,
        resistVal          = resistVal,
        isProperArmor      = isProperArmor ~= false,
        baselineScore      = (link and baselineScoreByLink[link]) or 0,
        isBound            = (isEquipped == true) or (isBound == true),
        isUnique           = isUnique,
        limitCategoryCount = limitCount,
        limitCategoryID    = limitCat,
        equipReason        = (resistVal > 0) and ("+" .. resistVal .. " " .. schoolKey .. " resist") or nil,
    }
end

local function enrichBaselineEntry(entry, schoolKey, baselineScoreByLink)
    if not entry or not entry.link then return nil end
    local copy = clonePickEntry(entry)
    copy.resistVal = getSchoolResistForItem(copy.itemID, copy.link, schoolKey)
    copy.baselineScore = copy.score or baselineScoreByLink[copy.link] or 0
    if copy.isProperArmor == nil then copy.isProperArmor = true end
    if copy.isBound == nil then copy.isBound = true end
    local isUnique, limitCount, limitCat = getItemUniqueMeta(copy.itemID, copy.link)
    copy.isUnique = isUnique
    copy.limitCategoryCount = limitCount
    copy.limitCategoryID = limitCat
    if copy.resistVal > 0 then
        copy.equipReason = "+" .. copy.resistVal .. " " .. schoolKey .. " resist"
    else
        copy.equipReason = nil
    end
    return copy
end

local function appendUniquePoolItem(pool, seenKeys, item)
    if not item then return end
    local key = getPhysicalItemKey(item)
    if not key then return end
    if not seenKeys[key] then
        seenKeys[key] = true
        pool[#pool + 1] = item
    end
end

local function solveResistPairedSlots(slotA, slotB, candA, candB, baseA, baseB, finalPick)
    local pool = {}
    local seen = {}
    appendUniquePoolItem(pool, seen, baseA)
    appendUniquePoolItem(pool, seen, baseB)
    if candA then
        for _, itm in ipairs(candA) do appendUniquePoolItem(pool, seen, itm) end
    end
    if candB then
        for _, itm in ipairs(candB) do appendUniquePoolItem(pool, seen, itm) end
    end
    if #pool == 0 then return end

    table.sort(pool, compareResistCandidates)

    local first = pool[1]
    local second = nil
    for i = 2, #pool do
        if not isItemUniqueConflict(pool[i], first) then
            second = pool[i]
            break
        end
    end

    if first and second then
        if first.equippedSlot == slotB and second.equippedSlot ~= slotB then
            finalPick[slotB] = first
            finalPick[slotA] = second
        elseif second.equippedSlot == slotA and first.equippedSlot ~= slotA then
            finalPick[slotA] = second
            finalPick[slotB] = first
        elseif second.equippedSlot == slotB and first.equippedSlot ~= slotB then
            finalPick[slotA] = first
            finalPick[slotB] = second
        else
            finalPick[slotA] = first
            finalPick[slotB] = second
        end
    elseif first then
        if first.equippedSlot == slotB then
            finalPick[slotB] = first
        else
            finalPick[slotA] = first
        end
    end
end

local function solveResistWeapons(cand16, cand17, base16, base17, base1H, baseOH1, baseOH2, canDualWield, finalPick)
    local pool16 = {}
    local seen16 = {}
    appendUniquePoolItem(pool16, seen16, base16)
    appendUniquePoolItem(pool16, seen16, base1H)
    if cand16 then
        for _, itm in ipairs(cand16) do appendUniquePoolItem(pool16, seen16, itm) end
    end

    local pool17 = {}
    local seen17 = {}
    appendUniquePoolItem(pool17, seen17, base17)
    appendUniquePoolItem(pool17, seen17, baseOH1)
    appendUniquePoolItem(pool17, seen17, baseOH2)
    if cand17 then
        for _, itm in ipairs(cand17) do appendUniquePoolItem(pool17, seen17, itm) end
    end

    table.sort(pool16, compareResistCandidates)
    table.sort(pool17, compareResistCandidates)

    local best2H = nil
    for _, itm in ipairs(pool16) do
        if itm.is2H then
            best2H = itm
            break
        end
    end

    local bestPairMH, bestPairOH, bestPairRes, bestPairHands, bestPairScore, bestPairIlvl = nil, nil, -1, 0, -1, -1
    local mhCandidates = {}
    for _, itm in ipairs(pool16) do
        if not itm.is2H then
            mhCandidates[#mhCandidates + 1] = itm
        end
    end
    local ohCandidates = {}
    for _, itm in ipairs(pool17) do
        if not itm.is2H and itm.itemEquipLoc ~= "INVTYPE_WEAPONMAINHAND" then
            if itm.itemEquipLoc == "INVTYPE_SHIELD" or itm.itemEquipLoc == "INVTYPE_HOLDABLE" or canDualWield then
                ohCandidates[#ohCandidates + 1] = itm
            end
        end
    end

    for _, mh in ipairs(mhCandidates) do
        local foundOH = nil
        for _, oh in ipairs(ohCandidates) do
            if not isItemUniqueConflict(mh, oh) then
                foundOH = oh
                break
            end
        end
        local pairRes = (mh.resistVal or 0) + (foundOH and foundOH.resistVal or 0)
        local pairHands = foundOH and 2 or 1
        local pairScore = (mh.baselineScore or 0) + (foundOH and foundOH.baselineScore or 0)
        local pairIlvl = (mh.ilvl or 0) + (foundOH and foundOH.ilvl or 0)
        local isBetter = (pairRes > bestPairRes)
            or (pairRes == bestPairRes and pairHands > bestPairHands)
            or (pairRes == bestPairRes and pairHands == bestPairHands and pairScore > bestPairScore)
            or (pairRes == bestPairRes and pairHands == bestPairHands and pairScore == bestPairScore and pairIlvl > bestPairIlvl)
        if isBetter then
            bestPairRes = pairRes
            bestPairHands = pairHands
            bestPairScore = pairScore
            bestPairIlvl = pairIlvl
            bestPairMH = mh
            bestPairOH = foundOH
        end
    end

    if not bestPairMH and #ohCandidates > 0 then
        bestPairOH = ohCandidates[1]
        bestPairRes = bestPairOH.resistVal or 0
    end

    local res2H = best2H and (best2H.resistVal or 0) or 0
    local resDual = (bestPairRes >= 0) and bestPairRes or 0

    if res2H <= 0 and resDual <= 0 then
        finalPick[16] = base16
        finalPick[17] = base17
        return
    end

    if best2H and (res2H > resDual or (res2H == resDual and (not bestPairMH or (base16 and base16.is2H and (best2H.baselineScore or 0) >= ((bestPairMH.baselineScore or 0) + (bestPairOH and bestPairOH.baselineScore or 0)))))) then
        finalPick[16] = best2H
        finalPick[17] = nil
    else
        if bestPairMH and bestPairOH and bestPairMH.itemEquipLoc == "INVTYPE_WEAPON" and bestPairOH.itemEquipLoc == "INVTYPE_WEAPON" then
            if (bestPairMH.equippedSlot == 17 or bestPairOH.equippedSlot == 16)
                and bestPairMH.equippedSlot ~= 16 and bestPairOH.equippedSlot ~= 17
            then
                local tmp = bestPairMH
                bestPairMH = bestPairOH
                bestPairOH = tmp
            end
        end
        finalPick[16] = bestPairMH
        finalPick[17] = bestPairOH
    end
end

function sfui.highest.GetBestResistItems(schoolKey, opts)
    if type(schoolKey) ~= "string" then return nil, nil end
    local lowerKey = schoolKey:lower()
    local schoolByKey = common.RESIST_SCHOOL_BY_KEY
    local schoolDef = schoolByKey and schoolByKey[lowerKey]
    if not schoolDef then return nil, nil end

    local allowOffArmor
    if opts and opts.allowOffArmor ~= nil then
        allowOffArmor = (opts.allowOffArmor == true)
    elseif sfui.gear and sfui.gear.IsResistOffArmorEnabled then
        allowOffArmor = sfui.gear.IsResistOffArmorEnabled()
    else
        allowOffArmor = true
    end

    local specID = common.get_current_spec_id()
    local rule = (specID and specID ~= 0 and sfui.highest.GetRule and sfui.highest.GetRule(specID))
        or (specID and sfui.highest.rules and sfui.highest.rules[specID])
    local isPvP = (opts and opts.isPvP ~= nil) and (opts.isPvP == true)
        or (sfui.gear and sfui.gear.isCurrentlyPvP and sfui.gear.isCurrentlyPvP())
        or false

    -- 1. Snapshot baseline normal gear BEFORE touching pooledBest/itemDataPool
    local rawBaseline = sfui.highest.GetBestItems(isPvP)
    local baselineScoreByLink = {}
    local rawBase1H, rawBaseOH1, rawBaseOH2 = nil, nil, nil
    local pooled = sfui.highest.pooledBest
    if pooled then
        for sID, list in pairs(pooled) do
            if type(list) == "table" then
                for _, itm in ipairs(list) do
                    if itm and itm.link then
                        local prev = baselineScoreByLink[itm.link] or 0
                        if (itm.score or 0) > prev then
                            baselineScoreByLink[itm.link] = itm.score or 0
                        end
                        if sID == 16 and not itm.is2H and not rawBase1H then
                            rawBase1H = clonePickEntry(itm)
                        elseif sID == 17 and not itm.is2H and itm.itemEquipLoc ~= "INVTYPE_WEAPONMAINHAND" then
                            if not rawBaseOH1 then
                                rawBaseOH1 = clonePickEntry(itm)
                            elseif not rawBaseOH2 then
                                rawBaseOH2 = clonePickEntry(itm)
                            end
                        end
                    end
                end
            end
        end
    end

    local baselinePick = {}
    if rawBaseline then
        for sID, itm in pairs(rawBaseline) do
            if type(itm) == "table" and sID ~= 0 and sID ~= 4 and sID ~= 19 then
                baselinePick[sID] = enrichBaselineEntry(itm, lowerKey, baselineScoreByLink)
            end
        end
    end
    local base1H         = enrichBaselineEntry(rawBase1H, lowerKey, baselineScoreByLink)
    local baseOH1        = enrichBaselineEntry(rawBaseOH1, lowerKey, baselineScoreByLink)
    local baseOH2        = enrichBaselineEntry(rawBaseOH2, lowerKey, baselineScoreByLink)

    -- 2. Scan equipped items (even 0 resist) and bag resist items
    local candidates     = {}
    local equippedBySlot = {}
    for s = 1, 18 do
        if s ~= 4 then
            candidates[s] = {}
        end
    end

    local canDualWield = false
    local evalIndex = 0
    local currentResist = 0

    for slotID = 1, 18 do
        if slotID ~= 4 then
            local link = GetInventoryItemLink("player", slotID)
            if link and link ~= "" then
                evalIndex = evalIndex + 1
                local itemID, _, _, itemEquipLoc = common.get_item_instant_info(link)
                local itemLevel = common.get_item_level(link)
                local isValidEq, eqIlvl, eqLoc, _, eqProperArmor, eqDualWield =
                    sfui.highest.IsItemValidForResist(link, specID, allowOffArmor)
                if eqDualWield then canDualWield = true end
                itemEquipLoc = eqLoc or itemEquipLoc
                itemLevel = eqIlvl or itemLevel
                local is2H = (itemEquipLoc == "INVTYPE_2HWEAPON" and not (rule and rule.weaps and rule.weaps["2H_Dual"]))
                    or
                    ((not sfui.highest.isClassicOrVanilla()) and (itemEquipLoc == "INVTYPE_RANGED" or itemEquipLoc == "INVTYPE_RANGEDRIGHT"))
                local cand = buildResistCandidate(
                    link, itemID, true, slotID, nil, nil, lowerKey, evalIndex,
                    baselineScoreByLink, (eqProperArmor ~= false), itemLevel, itemEquipLoc, is2H, true
                )
                currentResist = currentResist + (cand.resistVal or 0)
                equippedBySlot[slotID] = cand
                if isValidEq then
                    table.insert(candidates[slotID], cand)
                end
            end
        end
    end

    common.for_each_bag_item(function(bag, slot, itemID, link)
        if not link or link == "" then return end
        local rVal = getSchoolResistForItem(itemID, link, lowerKey)
        if rVal <= 0 then return end
        local isValid, itemLevel, itemEquipLoc, _, isProperArmor, itemDualWield =
            sfui.highest.IsItemValidForResist(link, specID, allowOffArmor)
        if not isValid then return end
        if itemDualWield then canDualWield = true end

        local can2H = (rule and rule.weaps and rule.weaps["2H_Dual"] == true) or false
        local nSlots, s1, s2 = common.get_slots_for_invtype(itemEquipLoc, itemDualWield, can2H)
        if not nSlots or nSlots <= 0 then return end

        evalIndex = evalIndex + 1
        local isBound = sfui.highest.IsBagItemBound and sfui.highest.IsBagItemBound(bag, slot) or false
        local is2H = (itemEquipLoc == "INVTYPE_2HWEAPON" and not can2H)
            or
            ((not sfui.highest.isClassicOrVanilla()) and (itemEquipLoc == "INVTYPE_RANGED" or itemEquipLoc == "INVTYPE_RANGEDRIGHT"))
        local cand = buildResistCandidate(
            link, itemID, false, nil, bag, slot, lowerKey, evalIndex,
            baselineScoreByLink, isProperArmor, itemLevel, itemEquipLoc, is2H, isBound
        )
        if s1 and candidates[s1] then table.insert(candidates[s1], cand) end
        if nSlots >= 2 and s2 and s2 ~= s1 and candidates[s2] then table.insert(candidates[s2], cand) end
    end, true, true, false)

    -- 3. Sort non-paired/non-weapon slots and solve picks
    local finalPick = {}
    for slotID = 1, 18 do
        if slotID ~= 4 and slotID ~= 11 and slotID ~= 12 and slotID ~= 13 and slotID ~= 14 and slotID ~= 16 and slotID ~= 17 then
            local list = candidates[slotID]
            table.sort(list, compareResistCandidates)
            local top = list[1]
            if top and (top.resistVal or 0) > 0 then
                finalPick[slotID] = top
            else
                finalPick[slotID] = baselinePick[slotID] or equippedBySlot[slotID]
            end
        end
    end

    solveResistPairedSlots(11, 12, candidates[11], candidates[12], baselinePick[11], baselinePick[12], finalPick)
    solveResistPairedSlots(13, 14, candidates[13], candidates[14], baselinePick[13], baselinePick[14], finalPick)
    solveResistWeapons(candidates[16], candidates[17], baselinePick[16], baselinePick[17], base1H, baseOH1, baseOH2,
        canDualWield, finalPick)

    -- 4. Compute summary metrics & swap diff
    local targetResist = 0
    local swaps = {}
    for slotID = 1, 18 do
        if slotID ~= 4 then
            local picked = finalPick[slotID]
            local eq = equippedBySlot[slotID]
            if picked then
                targetResist = targetResist + (picked.resistVal or 0)
                if not (picked.isEquipped and picked.equippedSlot == slotID) then
                    swaps[#swaps + 1] = {
                        slotID    = slotID,
                        oldLink   = eq and eq.link or nil,
                        newLink   = picked.link,
                        oldResist = eq and eq.resistVal or 0,
                        newResist = picked.resistVal or 0,
                    }
                end
            elseif slotID == 17 and finalPick[16] and finalPick[16].is2H and eq then
                swaps[#swaps + 1] = {
                    slotID    = 17,
                    oldLink   = eq.link,
                    newLink   = nil,
                    oldResist = eq.resistVal or 0,
                    newResist = 0,
                }
            end
        end
    end

    local liveUnitResist = nil
    if _G.UnitResistance and schoolDef.damageClass ~= nil then
        local _, _, effective = _G.UnitResistance("player", schoolDef.damageClass)
        if effective ~= nil and not (issecretvalue and issecretvalue(effective)) and type(effective) == "number" then
            liveUnitResist = effective
        end
    end

    local summary = {
        school         = lowerKey,
        currentResist  = currentResist,
        targetResist   = targetResist,
        delta          = targetResist - currentResist,
        liveUnitResist = liveUnitResist,
        swaps          = swaps,
        swapCount      = #swaps,
        allowOffArmor  = allowOffArmor,
    }

    return finalPick, summary
end

function sfui.highest.GetResistSummary(schoolKey, opts)
    if type(schoolKey) ~= "string" then return nil end
    local lowerKey = schoolKey:lower()
    if not (common.RESIST_SCHOOL_BY_KEY and common.RESIST_SCHOOL_BY_KEY[lowerKey]) then
        return nil
    end
    local allowOffArmor
    if opts and opts.allowOffArmor ~= nil then
        allowOffArmor = (opts.allowOffArmor == true)
    elseif sfui.gear and sfui.gear.IsResistOffArmorEnabled then
        allowOffArmor = sfui.gear.IsResistOffArmorEnabled()
    else
        allowOffArmor = true
    end
    local isPvP = (opts and opts.isPvP ~= nil) and (opts.isPvP == true)
        or (sfui.gear and sfui.gear.isCurrentlyPvP and sfui.gear.isCurrentlyPvP())
        or false
    local cacheKey = lowerKey .. ":" .. (allowOffArmor and "1" or "0") .. ":" .. (isPvP and "pvp" or "pve")
    local cached = resistSummaryCache[cacheKey]
    if cached then
        return cached
    end
    local _, summary = sfui.highest.GetBestResistItems(lowerKey, {
        allowOffArmor = allowOffArmor,
        isPvP         = isPvP,
    })
    if summary then
        resistSummaryCache[cacheKey] = summary
    end
    return summary
end

-- ══════════════════════════════════════════════════════════════════════════════
-- Best-Owned Virtual Baselines & Multi-Set Evaluator (Classic / Camelot)
-- ══════════════════════════════════════════════════════════════════════════════
local function CollectOwnedEquippableItems()
    local items = {}
    local idx = 0

    for slotID = 1, 18 do
        if slotID ~= 4 then
            local link = GetInventoryItemLink("player", slotID)
            if link and link ~= "" then
                local itemID = common.get_item_id(link)
                local name = GetItemInfo(link)
                if name and itemID then
                    idx = idx + 1
                    items[#items + 1] = {
                        source       = "equipped",
                        equippedSlot = slotID,
                        physId       = -(slotID + 1000),
                        itemID       = itemID,
                        link         = link,
                        isBound      = true,
                    }
                end
            end
        end
    end

    if common.for_each_bag_item then
        common.for_each_bag_item(function(bag, slot, itemID, link)
            if not link or link == "" then return end
            local _, _, _, _, _, classID = common.get_item_instant_info(link or itemID)
            if classID ~= 2 and classID ~= 4 then return end
            local name = GetItemInfo(link)
            if not name then
                if itemID and common.request_item_load then common.request_item_load(itemID) end
                return
            end
            idx = idx + 1
            items[#items + 1] = {
                source  = "bag",
                bag     = bag,
                slot    = slot,
                physId  = idx,
                itemID  = itemID or common.get_item_id(link),
                link    = link,
                isBound = sfui.highest.IsBagItemBound and sfui.highest.IsBagItemBound(bag, slot) or false,
            }
        end, true, true, false)
    end

    local bankLinks = sfui.alts and sfui.alts.GetCurrentCharBankGearLinks and sfui.alts.GetCurrentCharBankGearLinks()
    if type(bankLinks) == "table" then
        for bIdx, rawLink in ipairs(bankLinks) do
            if type(rawLink) == "string" and rawLink ~= "" then
                local name, resolvedLink = GetItemInfo(rawLink)
                local useLink = resolvedLink or rawLink
                local itemID = common.get_item_id(useLink)
                if not name then
                    if itemID and common.request_item_load then common.request_item_load(itemID) end
                elseif itemID then
                    local _, _, _, _, _, classID = common.get_item_instant_info(useLink)
                    if classID == 2 or classID == 4 then
                        items[#items + 1] = {
                            source  = "bank",
                            physId  = 100000 + bIdx,
                            itemID  = itemID,
                            link    = useLink,
                            isBound = true,
                        }
                    end
                end
            end
        end
    end

    return items
end

local function compareOwnedRoleCandidates(a, b)
    if (a.score or 0) ~= (b.score or 0) then
        return (a.score or 0) > (b.score or 0)
    end
    if (a.isEquipped == true) ~= (b.isEquipped == true) then
        return a.isEquipped == true
    end
    return (a.physId or 0) < (b.physId or 0)
end

local function solveOwnedPairedRoleSlots(slotA, slotB, candA, candB, bySlot)
    local pool = {}
    local seen = {}
    if candA then
        for _, itm in ipairs(candA) do appendUniquePoolItem(pool, seen, itm) end
    end
    if candB then
        for _, itm in ipairs(candB) do appendUniquePoolItem(pool, seen, itm) end
    end
    if #pool == 0 then return end

    table.sort(pool, compareOwnedRoleCandidates)
    local first = pool[1]
    local second = nil
    for i = 2, #pool do
        if not isItemUniqueConflict(pool[i], first) then
            second = pool[i]
            break
        end
    end
    if first and second then
        if first.equippedSlot == slotB and second.equippedSlot ~= slotB then
            bySlot[slotB] = first
            bySlot[slotA] = second
        elseif second.equippedSlot == slotA and first.equippedSlot ~= slotA then
            bySlot[slotA] = second
            bySlot[slotB] = first
        elseif second.equippedSlot == slotB and first.equippedSlot ~= slotB then
            bySlot[slotA] = first
            bySlot[slotB] = second
        else
            bySlot[slotA] = first
            bySlot[slotB] = second
        end
    elseif first then
        if first.equippedSlot == slotB then
            bySlot[slotB] = first
        else
            bySlot[slotA] = first
        end
    end
end

local function solveOwnedRoleWeapons(cand16, cand17, st, bySlot)
    table.sort(cand16, compareOwnedRoleCandidates)
    table.sort(cand17, compareOwnedRoleCandidates)

    local best2H = nil
    for _, itm in ipairs(cand16) do
        if itm.is2H then
            best2H = itm
            break
        end
    end

    local bestPairMH, bestPairOH, bestPairEff = nil, nil, -1
    local mhList = {}
    for _, itm in ipairs(cand16) do
        if not itm.is2H then
            mhList[#mhList + 1] = itm
        end
    end
    local ohList = {}
    for _, itm in ipairs(cand17) do
        if not itm.is2H and itm.itemEquipLoc ~= "INVTYPE_WEAPONMAINHAND" then
            ohList[#ohList + 1] = itm
        end
    end

    for _, mh in ipairs(mhList) do
        local bestOH = nil
        local bestOHEff = 0
        for _, oh in ipairs(ohList) do
            if not isItemUniqueConflict(mh, oh) then
                local ohEff = sfui.highest.GetOffhandPairScore(oh, st.rule, st.context)
                if not bestOH or ohEff > bestOHEff then
                    bestOH = oh
                    bestOHEff = ohEff
                end
            end
        end
        local pairEff = (mh.score or 0) + bestOHEff
        if pairEff > bestPairEff then
            bestPairEff = pairEff
            bestPairMH = mh
            bestPairOH = bestOH
        end
    end

    if not bestPairMH and #ohList > 0 then
        local soloOH = ohList[1]
        local ohEff = sfui.highest.GetOffhandPairScore(soloOH, st.rule, st.context)
        if ohEff > bestPairEff then
            bestPairOH = soloOH
            bestPairEff = ohEff
        end
    end

    local score2H, scoreDual = sfui.highest.ComputeWeaponPairComparison(best2H, bestPairMH, bestPairOH, st.rule,
        st.context)
    if best2H and score2H >= scoreDual then
        bySlot[16] = best2H
        bySlot[17] = nil
    else
        bySlot[16] = bestPairMH
        bySlot[17] = bestPairOH
    end
end

local function recordBaselineWinners(bySlot)
    local winnersByLink = {}
    local winnersByItemID = {}
    for _, entry in pairs(bySlot) do
        if type(entry) == "table" then
            if entry.link then winnersByLink[entry.link] = true end
            if entry.itemID then winnersByItemID[entry.itemID] = true end
        end
    end
    return winnersByLink, winnersByItemID
end

function sfui.highest.GetOwnedRoleBaseline(roleKey)
    if type(roleKey) ~= "string" or roleKey == "" then return nil end
    local rLower = roleKey:lower()
    local activeSpecID = sfui.common and sfui.common.get_current_spec_id and sfui.common.get_current_spec_id()
    if not activeSpecID or activeSpecID == 0 then return nil end

    local cacheKey = tostring(activeSpecID) .. ":" .. rLower
    if _ownedRoleBaselines[cacheKey] then
        return _ownedRoleBaselines[cacheKey]
    end

    local st = ResolveEffectiveSpecContext(activeSpecID, false, rLower, true)
    if not st or not st.rule then return nil end

    local candidates = {}
    for s = 1, 18 do
        if s ~= 4 then candidates[s] = {} end
    end

    local owned = CollectOwnedEquippableItems()
    local slotBuf = {}
    for _, ownedItem in ipairs(owned) do
        local isValid, _, _, itemEquipLoc = sfui.highest.IsItemValidForSpec(ownedItem.link, activeSpecID, true, false,
            rLower)
        if isValid and itemEquipLoc and itemEquipLoc ~= "" then
            local numSlots = common.populate_slots_for_invtype(slotBuf, itemEquipLoc, st.rule.weaps["1H_Dual"],
                st.rule.weaps["2H_Dual"])
            if numSlots and numSlots > 0 then
                local isUnique, limitCount, limitCat = getItemUniqueMeta(ownedItem.itemID, ownedItem.link)
                for i = 1, numSlots do
                    local slotID = slotBuf[i]
                    local obj = BuildScoredItemObj(ownedItem.link, slotID, activeSpecID, st,
                        ownedItem.source == "equipped")
                    if obj and (obj.score or 0) > 0 then
                        obj.source = ownedItem.source
                        obj.bag = ownedItem.bag
                        obj.slot = ownedItem.slot
                        obj.equippedSlot = ownedItem.equippedSlot
                        obj.physId = ownedItem.physId
                        obj.isUnique = isUnique
                        obj.limitCategoryCount = limitCount
                        obj.limitCategoryID = limitCat
                        candidates[slotID][#candidates[slotID] + 1] = obj
                    end
                end
            end
        end
    end

    local bySlot = {}
    for slotID = 1, 18 do
        if slotID ~= 4 and slotID ~= 11 and slotID ~= 12 and slotID ~= 13 and slotID ~= 14 and slotID ~= 16 and slotID ~= 17 then
            local list = candidates[slotID]
            if #list > 0 then
                table.sort(list, compareOwnedRoleCandidates)
                bySlot[slotID] = list[1]
            end
        end
    end

    solveOwnedPairedRoleSlots(11, 12, candidates[11], candidates[12], bySlot)
    solveOwnedPairedRoleSlots(13, 14, candidates[13], candidates[14], bySlot)
    solveOwnedRoleWeapons(candidates[16], candidates[17], st, bySlot)

    local winnersByLink, winnersByItemID = recordBaselineWinners(bySlot)
    local result = {
        roleKey         = rLower,
        st              = st,
        bySlot          = bySlot,
        winnersByLink   = winnersByLink,
        winnersByItemID = winnersByItemID,
    }
    _ownedRoleBaselines[cacheKey] = result
    return result
end

function sfui.highest.GetOwnedResistBaseline(schoolKey, allowOffArmorOverride)
    if type(schoolKey) ~= "string" or schoolKey == "" then return nil end
    local lowerKey = schoolKey:lower()
    local schoolDef = common and common.RESIST_SCHOOL_BY_KEY and common.RESIST_SCHOOL_BY_KEY[lowerKey]
    if not schoolDef then return nil end

    local allowOffArmor
    if allowOffArmorOverride ~= nil then
        allowOffArmor = (allowOffArmorOverride == true)
    elseif sfui.gear and sfui.gear.IsResistOffArmorEnabled then
        allowOffArmor = sfui.gear.IsResistOffArmorEnabled()
    else
        allowOffArmor = true
    end

    local cacheKey = lowerKey .. ":" .. (allowOffArmor and "1" or "0")
    if _ownedResistBaselines[cacheKey] then
        return _ownedResistBaselines[cacheKey]
    end

    local activeSpecID = common and common.get_current_spec_id and common.get_current_spec_id()
    local rule = (activeSpecID and activeSpecID ~= 0 and sfui.highest.GetRule and sfui.highest.GetRule(activeSpecID))
        or (activeSpecID and sfui.highest.rules and sfui.highest.rules[activeSpecID])
    local isClassic = sfui.highest.isClassicOrVanilla()

    local candidates = {}
    for s = 1, 18 do
        if s ~= 4 then candidates[s] = {} end
    end

    local canDualWield = false
    local evalIdx = 0
    local baselineScoreByLink = {}
    local owned = CollectOwnedEquippableItems()
    local isPvPCtx = sfui.gear and sfui.gear.isCurrentlyPvP and sfui.gear.isCurrentlyPvP() or false
    local st = activeSpecID and activeSpecID ~= 0 and ResolveEffectiveSpecContext(activeSpecID, isPvPCtx, nil, true) or
    nil

    for _, ownedItem in ipairs(owned) do
        local rVal = getSchoolResistForItem(ownedItem.itemID, ownedItem.link, lowerKey)
        if rVal > 0 then
            local isValid, itemLevel, itemEquipLoc, _, isProperArmor, itemDualWield =
                sfui.highest.IsItemValidForResist(ownedItem.link, activeSpecID, allowOffArmor, true)
            if isValid then
                if itemDualWield then canDualWield = true end
                local can2H = (rule and rule.weaps and rule.weaps["2H_Dual"] == true) or false
                local nSlots, s1, s2 = common.get_slots_for_invtype(itemEquipLoc, itemDualWield, can2H)
                if nSlots and nSlots > 0 then
                    evalIdx = evalIdx + 1
                    local is2H = (itemEquipLoc == "INVTYPE_2HWEAPON" and not can2H)
                        or ((not isClassic) and (itemEquipLoc == "INVTYPE_RANGED" or itemEquipLoc == "INVTYPE_RANGEDRIGHT"))
                    if st and s1 then
                        local bObj = BuildScoredItemObj(ownedItem.link, s1, activeSpecID, st,
                            ownedItem.source == "equipped")
                        if bObj and (bObj.score or 0) > (baselineScoreByLink[ownedItem.link] or 0) then
                            baselineScoreByLink[ownedItem.link] = bObj.score or 0
                        end
                    end
                    local cand = buildResistCandidate(
                        ownedItem.link, ownedItem.itemID, ownedItem.source == "equipped", ownedItem.equippedSlot,
                        ownedItem.bag, ownedItem.slot, lowerKey, ownedItem.physId or evalIdx,
                        baselineScoreByLink, isProperArmor, itemLevel, itemEquipLoc, is2H, ownedItem.isBound
                    )
                    if s1 and candidates[s1] then candidates[s1][#candidates[s1] + 1] = cand end
                    if nSlots >= 2 and s2 and s2 ~= s1 and candidates[s2] then candidates[s2][#candidates[s2] + 1] = cand end
                end
            end
        end
    end

    local bySlot = {}
    for slotID = 1, 18 do
        if slotID ~= 4 and slotID ~= 11 and slotID ~= 12 and slotID ~= 13 and slotID ~= 14 and slotID ~= 16 and slotID ~= 17 then
            local list = candidates[slotID]
            if #list > 0 then
                table.sort(list, compareResistCandidates)
                if (list[1].resistVal or 0) > 0 then
                    bySlot[slotID] = list[1]
                end
            end
        end
    end

    solveResistPairedSlots(11, 12, candidates[11], candidates[12], nil, nil, bySlot)
    solveResistPairedSlots(13, 14, candidates[13], candidates[14], nil, nil, bySlot)
    solveResistWeapons(candidates[16], candidates[17], nil, nil, nil, nil, nil, canDualWield, bySlot)

    local totalResist = 0
    for slotID = 1, 18 do
        if bySlot[slotID] and (bySlot[slotID].resistVal or 0) > 0 then
            totalResist = totalResist + bySlot[slotID].resistVal
        elseif slotID == 16 or slotID == 17 then
            if bySlot[slotID] and (bySlot[slotID].resistVal or 0) <= 0 then
                bySlot[slotID] = nil
            end
        end
    end

    local winnersByLink, winnersByItemID = recordBaselineWinners(bySlot)
    local result = {
        schoolKey       = lowerKey,
        allowOffArmor   = allowOffArmor,
        bySlot          = bySlot,
        totalResist     = totalResist,
        winnersByLink   = winnersByLink,
        winnersByItemID = winnersByItemID,
    }
    _ownedResistBaselines[cacheKey] = result
    return result
end

function sfui.gear.EvaluateItemUpgradeForRole(itemLinkOrID, roleKey, ignorePlayerLevel, useOwnedBaseline)
    if type(roleKey) ~= "string" or roleKey == "" then return nil end
    local itemLink = normalizeEvaluatedItemLink(itemLinkOrID)
    if not itemLink then return nil end

    local activeSpecID = sfui.common and sfui.common.get_current_spec_id and sfui.common.get_current_spec_id()
    if not activeSpecID or activeSpecID == 0 then return nil end

    local rLower = roleKey:lower()
    local ignoreLvl = (ignorePlayerLevel ~= false)
    local baselineBySlot = nil
    if useOwnedBaseline then
        local baseline = sfui.highest.GetOwnedRoleBaseline(rLower)
        baselineBySlot = baseline and baseline.bySlot or {}
    end

    return EvaluateCandidateAgainstSpec(itemLink, activeSpecID, ignoreLvl, true, rLower, baselineBySlot)
end

function sfui.gear.EvaluateItemResistUpgrade(itemLinkOrID, schoolKey, ignorePlayerLevel, allowOffArmorOverride)
    if type(schoolKey) ~= "string" or schoolKey == "" then return nil end
    local kLower = schoolKey:lower()
    if not (common and common.RESIST_SCHOOL_BY_KEY and common.RESIST_SCHOOL_BY_KEY[kLower]) then
        return nil
    end

    local itemLink, candID = normalizeEvaluatedItemLink(itemLinkOrID)
    if not itemLink then return nil end
    candID = candID or common.get_item_id(itemLink)

    local resistVal = getSchoolResistForItem(candID, itemLink, kLower)
    if resistVal <= 0 then return nil end

    local activeSpecID = sfui.common and sfui.common.get_current_spec_id and sfui.common.get_current_spec_id()
    local allowOffArmor
    if allowOffArmorOverride ~= nil then
        allowOffArmor = (allowOffArmorOverride == true)
    elseif sfui.gear and sfui.gear.IsResistOffArmorEnabled then
        allowOffArmor = sfui.gear.IsResistOffArmorEnabled()
    else
        allowOffArmor = true
    end

    local ignoreLvl = (ignorePlayerLevel ~= false)
    local isValid, _, itemEquipLoc, _, _, itemDualWield = sfui.highest.IsItemValidForResist(itemLink, activeSpecID,
        allowOffArmor, ignoreLvl)
    if not isValid or not itemEquipLoc or itemEquipLoc == "" then return nil end

    local rule = (activeSpecID and activeSpecID ~= 0 and sfui.highest.GetRule and sfui.highest.GetRule(activeSpecID))
        or (activeSpecID and sfui.highest.rules and sfui.highest.rules[activeSpecID])
    local can2H = (rule and rule.weaps and rule.weaps["2H_Dual"] == true) or false
    local numSlots = common.populate_slots_for_invtype(_evalTargetSlots, itemEquipLoc, itemDualWield, can2H)
    if not numSlots or numSlots <= 0 then return nil end

    local baseline = sfui.highest.GetOwnedResistBaseline(kLower, allowOffArmor)
    local bySlot = baseline and baseline.bySlot or {}
    local isUnique = select(17, GetItemInfo(itemLink))
    local lockedSlotMatch = nil
    if candID and isUnique then
        for i = 1, numSlots do
            local s = _evalTargetSlots[i]
            local base = bySlot[s]
            if base and base.itemID == candID then
                lockedSlotMatch = s
                break
            end
        end
    end

    local _, _, _, _, minLvl = GetItemInfo(itemLink)
    local playerLvl = _G.UnitLevel and _G.UnitLevel("player") or 1
    local requiresHigherLevel = (minLvl or 0) > playerLvl
    local isBareIDLink = itemLink:match("^item:%d+$") ~= nil
    local is2H = (itemEquipLoc == "INVTYPE_2HWEAPON" and not can2H)
        or
        ((not sfui.highest.isClassicOrVanilla()) and (itemEquipLoc == "INVTYPE_RANGED" or itemEquipLoc == "INVTYPE_RANGEDRIGHT"))

    local bestDelta, bestOwnedRes, bestSlot = 0, 0, nil
    for i = 1, numSlots do
        local slotID = _evalTargetSlots[i]
        if not lockedSlotMatch or lockedSlotMatch == slotID then
            local base = bySlot[slotID]
            local sameItem = base and (
                (base.link == itemLink)
                or (isBareIDLink and candID and base.itemID == candID)
            )
            if not sameItem then
                local baseRes = 0
                if slotID == 16 and is2H then
                    local b16 = bySlot[16]
                    local b17 = bySlot[17]
                    if b16 and b17 and not b16.is2H then
                        baseRes = (b16.resistVal or 0) + (b17.resistVal or 0)
                    elseif b16 then
                        baseRes = b16.resistVal or 0
                    end
                elseif (slotID == 16 or slotID == 17) and not is2H then
                    local b16 = bySlot[16]
                    if b16 and b16.is2H then
                        baseRes = (b16.resistVal or 0) * 0.5
                    elseif base then
                        baseRes = base.resistVal or 0
                    end
                elseif base then
                    baseRes = base.resistVal or 0
                end
                local delta = resistVal - baseRes
                if delta > 0 and delta > bestDelta then
                    bestDelta = delta
                    bestOwnedRes = baseRes
                    bestSlot = slotID
                end
            end
        end
    end

    if bestSlot and bestDelta > 0 then
        return {
            isUpgrade           = true,
            isResist            = true,
            schoolKey           = kLower,
            resistVal           = resistVal,
            ownedResist         = bestOwnedRes,
            resistDelta         = bestDelta,
            slotID              = bestSlot,
            requiresHigherLevel = requiresHigherLevel,
        }
    end
    return nil
end

local function isOwnedBaselineWinner(baseline, itemLink, itemID)
    if not baseline then return false end
    if itemLink and baseline.winnersByLink and baseline.winnersByLink[itemLink] then
        return true
    end
    local id = itemID or (itemLink and common.get_item_id(itemLink))
    if not id or not baseline.winnersByItemID or not baseline.winnersByItemID[id] then
        return false
    end
    if not itemLink or itemLink:match("^item:%d+$") then
        return true
    end
    if common.is_random_enchant_item and common.is_random_enchant_item(itemLink) then
        return false
    end
    return true
end

function sfui.highest.IsItemProtectedByTrackedSets(itemLink, itemID)
    if sfui.isRetail then return false end
    if sfui.gear and sfui.gear.GetTrackedRoles then
        local roles = sfui.gear.GetTrackedRoles(true)
        for _, rKey in ipairs(roles) do
            local bl = sfui.highest.GetOwnedRoleBaseline(rKey)
            if isOwnedBaselineWinner(bl, itemLink, itemID) then
                return true
            end
        end
    end
    if sfui.gear and sfui.gear.GetTrackedResists then
        local resists = sfui.gear.GetTrackedResists()
        for _, sKey in ipairs(resists) do
            local bl = sfui.highest.GetOwnedResistBaseline(sKey)
            if isOwnedBaselineWinner(bl, itemLink, itemID) then
                return true
            end
        end
    end
    return false
end

function sfui.gear.EvaluateItemUpgradeMulti(itemLinkOrID, ignorePlayerLevel)
    local itemLink, candID = normalizeEvaluatedItemLink(itemLinkOrID)
    if not itemLink then return nil end
    candID = candID or common.get_item_id(itemLink)

    local ignoreLvl = (ignorePlayerLevel ~= false)
    local activeSpecID = sfui.common and sfui.common.get_current_spec_id and sfui.common.get_current_spec_id()
    if not activeSpecID or activeSpecID == 0 then return nil end

    local activeRole = ""
    if not sfui.isRetail and sfui.gear and sfui.gear.GetClassicRole then
        local sdb = SfuiDB and SfuiDB.gear and SfuiDB.gear[activeSpecID]
        activeRole = sfui.gear.GetClassicRole(activeSpecID, sdb) or ""
    end

    local cacheKey = itemLink ..
    ":" .. tostring(activeSpecID) .. ":" .. tostring(activeRole) .. ":" .. (ignoreLvl and "1" or "0")
    local cached = _multiUpgradeEvalCache[cacheKey]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end

    local primary = sfui.gear.EvaluateItemUpgrade(itemLink, nil, ignoreLvl)
    local offRoles = {}
    local resists = {}
    local ownedInSets = {}

    if not sfui.isRetail and sfui.gear then
        local trackedOff = sfui.gear.GetTrackedRoles and sfui.gear.GetTrackedRoles(false)
        if trackedOff then
            for _, rKey in ipairs(trackedOff) do
                local ev = sfui.gear.EvaluateItemUpgradeForRole(itemLink, rKey, ignoreLvl, true)
                if ev and ev.isUpgrade then
                    offRoles[#offRoles + 1] = ev
                end
            end
        end

        local trackedRes = sfui.gear.GetTrackedResists and sfui.gear.GetTrackedResists()
        if trackedRes then
            for _, sKey in ipairs(trackedRes) do
                local rev = sfui.gear.EvaluateItemResistUpgrade(itemLink, sKey, ignoreLvl)
                if rev and rev.isUpgrade then
                    resists[#resists + 1] = rev
                end
            end
        end

        local trackedAllRoles = sfui.gear.GetTrackedRoles and sfui.gear.GetTrackedRoles(true)
        if trackedAllRoles then
            for _, rKey in ipairs(trackedAllRoles) do
                local bl = sfui.highest.GetOwnedRoleBaseline(rKey)
                if isOwnedBaselineWinner(bl, itemLink, candID) then
                    ownedInSets[#ownedInSets + 1] = rKey
                end
            end
        end
        if trackedRes then
            for _, sKey in ipairs(trackedRes) do
                local bl = sfui.highest.GetOwnedResistBaseline(sKey)
                if isOwnedBaselineWinner(bl, itemLink, candID) then
                    ownedInSets[#ownedInSets + 1] = sKey
                end
            end
        end
    end

    local res = nil
    if primary or #offRoles > 0 or #resists > 0 or #ownedInSets > 0 then
        res = {
            primary     = primary,
            offRoles    = offRoles,
            resists     = resists,
            ownedInSets = ownedInSets,
        }
    end

    _multiUpgradeEvalBounded:Set(cacheKey, res or false)
    return res
end
