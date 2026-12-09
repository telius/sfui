local addonName, addon = ...
sfui = sfui or {}
sfui.buffs = sfui.buffs or {}
sfui.buffs.data = {}

local _G = _G
local pairs = _G.pairs
local issecretvalue = sfui.safety.issecretvalue

local playerClass = sfui.common.get_player_class()
sfui.buffs.playerClass = playerClass

-- Helper to safely get spell name across WoW versions and engines
local function ResolveSpellName(spellID, fallback)
    if spellID then
        local name = sfui.common.get_spell_name(spellID)
        if name and name ~= "" then return name end
    end
    return fallback
end
sfui.buffs.data.ResolveSpellName = ResolveSpellName

-- Helper to safely get spell texture
local function ResolveTexture(spellID, fallback)
    if spellID then
        local tex = sfui.common.get_spell_icon(spellID)
        if tex ~= nil and tex ~= "" and tex ~= 0 then return tex end
    end
    return fallback or "Interface\\Icons\\INV_Misc_QuestionMark"
end
sfui.buffs.data.ResolveTexture = ResolveTexture

local function CheckFlyoutSlot(flyoutID, targetSpellID)
    local fn = sfui.common and sfui.common.check_flyout_slot
    if fn then
        return fn(flyoutID, targetSpellID)
    end
    return false
end

-- Helper to check if player knows a specific spell ID across all WoW clients and engines
local function IsSpellActuallyKnown(targetSpellID)
    if not targetSpellID or targetSpellID <= 0 then return false end

    -- Verify player level requirement first if available from spell APIs
    local minLevel = nil
    if _G.C_Spell and _G.C_Spell.GetSpellLevelLearned then
        minLevel = _G.C_Spell.GetSpellLevelLearned(targetSpellID)
    elseif _G.GetSpellLevelLearned then
        minLevel = _G.GetSpellLevelLearned(targetSpellID)
    end
    if minLevel and minLevel > 0 then
        local pLevel = (_G.UnitLevel and _G.UnitLevel("player")) or 1
        if pLevel < minLevel then
            return false
        end
    end

    local talents = sfui.talents
    if talents and talents._talentKnownResolver then
        if talents._talentKnownResolver(targetSpellID) then return true end
    end

    if sfui.common and sfui.common.is_spell_known then
        if sfui.common.is_spell_known(targetSpellID) then return true end
    end

    local cBook = _G.C_SpellBook
    local bank = (_G.Enum and _G.Enum.SpellBookSpellBank and _G.Enum.SpellBookSpellBank.Player) or 1
    if cBook then
        if cBook.IsSpellKnown and cBook.IsSpellKnown(targetSpellID, bank) then return true end
        if cBook.FindSpellBookSlotForSpell then
            local slotIndex, spellBank = cBook.FindSpellBookSlotForSpell(targetSpellID, false, true, false, false)
            if slotIndex and spellBank then
                local itemType, actionID
                if cBook.GetSpellBookItemType then
                    itemType, actionID = cBook.GetSpellBookItemType(slotIndex, spellBank)
                end
                local futureType = _G.Enum and _G.Enum.SpellBookItemType and _G.Enum.SpellBookItemType.FutureSpell
                local flyoutType = _G.Enum and _G.Enum.SpellBookItemType and _G.Enum.SpellBookItemType.Flyout
                local isOffSpec = cBook.IsSpellBookItemOffSpec and cBook.IsSpellBookItemOffSpec(slotIndex, spellBank)
                if not isOffSpec then
                    if futureType and itemType == futureType then
                        return false
                    elseif flyoutType and itemType == flyoutType then
                        if CheckFlyoutSlot(actionID, targetSpellID) then
                            return true
                        end
                    elseif not futureType or itemType ~= futureType then
                        return true
                    end
                end
            end
        end
    end

    local cSpell = _G.C_Spell
    if cSpell then
        if cSpell.IsSpellLearned and cSpell.IsSpellLearned(targetSpellID) then return true end
        if cSpell.IsSpellKnown and cSpell.IsSpellKnown(targetSpellID) then return true end
        if cSpell.IsSpellKnownOrOverridesKnown and cSpell.IsSpellKnownOrOverridesKnown(targetSpellID) then return true end
    end

    if _G.IsPlayerSpell and _G.IsPlayerSpell(targetSpellID) then return true end

    -- Never call legacy IsSpellKnown / IsSpellKnownOrOverridesKnown if C_SpellBook is present,
    -- because in 11.0+ Blizzard maps them to C_SpellBook.IsSpellInSpellBook which returns true for unlearned future spells.
    if not cBook then
        local isKnownOrOverrides = _G.IsSpellKnownOrOverridesKnown
        if isKnownOrOverrides and isKnownOrOverrides(targetSpellID) then return true end
        if _G.IsSpellKnown and _G.IsSpellKnown(targetSpellID) then return true end
    end

    return false
end
sfui.buffs.data.IsSpellActuallyKnown = IsSpellActuallyKnown

-- Helper to check if player knows any of the provided spell IDs
local function IsAnySpellKnown(spellIDs)
    if not spellIDs then return false end
    for i = 1, #spellIDs do
        local id = spellIDs[i]
        if IsSpellActuallyKnown(id) then
            return true, id
        end
    end
    return false, nil
end
sfui.buffs.data.IsAnySpellKnown = IsAnySpellKnown

local PALADIN_GEAR_IDS = { 1486, 14862, 14861, 14863, 66, 65, 70, 2 }

--- Checks whether the Protection gearset is currently active for a Paladin.
--- Evaluates only the Gear Manager role / equipped gearset, ignoring talent spec.
local function IsProtectionPaladin()
    if playerClass ~= "PALADIN" then return false end

    if sfui.gear and sfui.gear.isNakedPaused and sfui.gear.isNakedPaused() then
        return false
    end

    local talents = sfui.talents
    if talents and talents.is_protection_paladin then
        return talents.is_protection_paladin()
    end

    local SfuiDB = _G.SfuiDB
    local gDB = SfuiDB and SfuiDB.gear
    if gDB then
        local activeSpec = (_G.SfuiGearManagerFrame and _G.SfuiGearManagerFrame.activeSpecID)
            or (talents and talents.get_current_spec_id and talents.get_current_spec_id())
        local primaryDB = (activeSpec and gDB[activeSpec]) or gDB[1486]
        if primaryDB and primaryDB.classic_role then
            local cRole = primaryDB.classic_role:lower()
            return cRole == "prot" or cRole == "tank"
        end

        for i = 1, #PALADIN_GEAR_IDS do
            local db = gDB[PALADIN_GEAR_IDS[i]]
            if db and db.classic_role then
                local cRole = db.classic_role:lower()
                return cRole == "prot" or cRole == "tank"
            end
        end
    end

    local C_EquipmentSet = _G.C_EquipmentSet
    if C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs and C_EquipmentSet.GetEquipmentSetInfo then
        local protPvE, protPvP
        if gDB then
            local protDB = gDB[14862] or gDB[66] or gDB[1486]
            if protDB then
                protPvE = protDB.pve_set and protDB.pve_set ~= "" and protDB.pve_set:lower() or nil
                protPvP = protDB.pvp_set and protDB.pvp_set ~= "" and protDB.pvp_set:lower() or nil
            end
        end

        local setIDs = C_EquipmentSet.GetEquipmentSetIDs()
        if setIDs then
            for i = 1, #setIDs do
                local name, _, _, isEquipped = C_EquipmentSet.GetEquipmentSetInfo(setIDs[i])
                if isEquipped and type(name) == "string" and name ~= "" then
                    local lowerName = name:lower()
                    if lowerName == "prot" or lowerName == "protection" or lowerName == "tank"
                        or lowerName:find("^prot", 1, false) or lowerName:find("^tank", 1, false)
                        or (protPvE and lowerName == protPvE)
                        or (protPvP and lowerName == protPvP) then
                        return true
                    end
                end
            end
        end
    end

    return false
end
sfui.buffs.data.IsProtectionPaladin = IsProtectionPaladin

local GetInventoryItemLink = _G.GetInventoryItemLink
local select = _G.select

local function GetItemEquipLoc(itemLink)
    if not itemLink then return nil end
    local common = sfui.common
    if common and common.get_item_equip_loc then
        local loc = common.get_item_equip_loc(itemLink)
        if loc and loc ~= "" then return loc end
    end
    if common and common.get_item_instant_info then
        local loc = select(4, common.get_item_instant_info(itemLink))
        if loc and loc ~= "" then return loc end
    end
    if common and common.get_item_info then
        local loc = select(9, common.get_item_info(itemLink))
        if loc and loc ~= "" then return loc end
    end
    local cItem = _G.C_Item
    local getInstant = (cItem and cItem.GetItemInfoInstant) or _G.GetItemInfoInstant
    if getInstant then
        local loc = select(4, getInstant(itemLink))
        if loc and loc ~= "" then return loc end
    end
    local getInfo = (cItem and cItem.GetItemInfo) or _G.GetItemInfo
    if getInfo then
        local loc = select(9, getInfo(itemLink))
        if loc and loc ~= "" then return loc end
    end
    return nil
end
sfui.buffs.data.GetItemEquipLoc = GetItemEquipLoc

local SHAMAN_IMBUE_DATA = {
    rockbiter = {
        key = "rockbiter",
        name = "Rockbiter Weapon",
        displayName = "rockbiter",
        ids = { 8017, 8018, 8019, 10399, 16314, 16315, 16316, 25479, 25485 },
        icon = "Interface\\Icons\\Spell_Nature_RockBiter",
    },
    flametongue = {
        key = "flametongue",
        name = "Flametongue Weapon",
        displayName = "flametongue",
        ids = { 8024, 8027, 8030, 16339, 16341, 16342, 25489, 58785, 58789, 58790, 318038 },
        icon = "Interface\\Icons\\Spell_Fire_FlameTounge",
    },
    frostbrand = {
        key = "frostbrand",
        name = "Frostbrand Weapon",
        displayName = "frostbrand",
        ids = { 8033, 8038, 10459, 16355, 16356, 25500, 58794, 58795, 58796, 196834 },
        icon = "Interface\\Icons\\Spell_Frost_FrostBrand",
    },
    windfury = {
        key = "windfury",
        name = "Windfury Weapon",
        displayName = "windfury",
        ids = { 8232, 8235, 10486, 16362, 25505, 58801, 58803, 58804, 33757 },
        icon = "Interface\\Icons\\Spell_Nature_Windfury",
    },
    earthliving = {
        key = "earthliving",
        name = "Earthliving Weapon",
        displayName = "earthliving",
        ids = { 51730, 51988, 51991, 51992, 51993, 51994, 382021 },
        icon = "Interface\\Icons\\Spell_Shaman_EarthlivingWeapon",
    },
}
sfui.buffs.data.SHAMAN_IMBUE_DATA = SHAMAN_IMBUE_DATA
sfui.buffs.data.SHAMAN_IMBUE_KEYS = { "auto", "rockbiter", "flametongue", "frostbrand", "windfury", "earthliving" }

local function GetHighestKnownRank(spellInfoTable)
    if not spellInfoTable or not spellInfoTable.ids then return nil end
    local ids = spellInfoTable.ids
    for i = #ids, 1, -1 do
        local id = ids[i]
        if IsSpellActuallyKnown(id) then
            local name = ResolveSpellName(id, spellInfoTable.name)
            local icon = ResolveTexture(id, spellInfoTable.icon)
            return name, icon, id
        end
    end
    return nil
end
sfui.buffs.data.GetHighestKnownRank = GetHighestKnownRank

function sfui.buffs.data.GetBestShamanImbue(slot, activeEnchantName)
    local cfg = SfuiDB and SfuiDB.buffReminders
    local pref = (slot == 17) and (cfg and cfg.shamanImbueOH) or (cfg and cfg.shamanImbueMH)

    -- 1. Explicit user preference
    if pref and pref ~= "auto" and SHAMAN_IMBUE_DATA[pref] then
        local name, icon, id = GetHighestKnownRank(SHAMAN_IMBUE_DATA[pref])
        if name then return name, icon, id end
    end

    -- 2. If an enchant is currently active/expiring on the weapon, match it!
    if not activeEnchantName and sfui.buffs.scan and sfui.buffs.scan.GetActiveWeaponEnchantName then
        activeEnchantName = sfui.buffs.scan.GetActiveWeaponEnchantName(slot or 16)
    end

    if activeEnchantName then
        local lowerActive = activeEnchantName:lower()
        for key, info in pairs(SHAMAN_IMBUE_DATA) do
            if lowerActive:find(key, 1, true) then
                local name, icon, id = GetHighestKnownRank(info)
                if name then
                    return name, icon, id
                else
                    return info.name, info.icon, info.ids[1]
                end
            end
        end
    end

    -- 3. Automatic detection:
    -- If 2-Handed weapon equipped in MH: prefer Windfury > Rockbiter
    local itemLink = GetInventoryItemLink and GetInventoryItemLink("player", slot or 16)
    local equipLoc = itemLink and GetItemEquipLoc(itemLink)
    if equipLoc == "INVTYPE_2HWEAPON" then
        local wfName, wfIcon, wfId = GetHighestKnownRank(SHAMAN_IMBUE_DATA.windfury)
        if wfName then return wfName, wfIcon, wfId end
        local rbName, rbIcon, rbId = GetHighestKnownRank(SHAMAN_IMBUE_DATA.rockbiter)
        if rbName then return rbName, rbIcon, rbId end
    end

    -- 4. General priority: Windfury > Flametongue > Rockbiter > Frostbrand > Earthliving
    -- Low-level characters who only know Rockbiter will cleanly resolve Rockbiter!
    local order = { "windfury", "flametongue", "rockbiter", "frostbrand", "earthliving" }
    for i = 1, #order do
        local key = order[i]
        local name, icon, id = GetHighestKnownRank(SHAMAN_IMBUE_DATA[key])
        if name then return name, icon, id end
    end

    return "Rockbiter Weapon", "Interface\\Icons\\Spell_Nature_RockBiter", 8017
end

local cachedShamanImbues = {}
function sfui.buffs.data.GetAvailableShamanImbues()
    _G.wipe(cachedShamanImbues)
    if playerClass ~= "SHAMAN" then return cachedShamanImbues end
    local order = { "rockbiter", "flametongue", "frostbrand", "windfury", "earthliving" }
    for i = 1, #order do
        local key = order[i]
        local def = SHAMAN_IMBUE_DATA[key]
        local name, icon, id = GetHighestKnownRank(def)
        if name and id then
            cachedShamanImbues[#cachedShamanImbues + 1] = {
                key = key,
                id = id,
                spellName = name,
                displayName = def.displayName or name:lower(),
                icon = icon or def.icon,
            }
        end
    end
    return cachedShamanImbues
end

function sfui.buffs.data.CycleShamanImbue(slot, delta)
    local all = sfui.buffs.data.GetAvailableShamanImbues()
    if not all or #all <= 1 then return nil end

    local cfg = SfuiDB and SfuiDB.buffReminders
    local pref = (slot == 17) and (cfg and cfg.shamanImbueOH) or (cfg and cfg.shamanImbueMH)
    local curName = sfui.buffs.data.GetBestShamanImbue(slot or 16)
    local curIdx = 1
    for i = 1, #all do
        if (pref and all[i].key == pref) or (curName and all[i].spellName == curName) then
            curIdx = i
            break
        end
    end

    local nextIdx = curIdx + (delta > 0 and 1 or -1)
    if nextIdx > #all then
        nextIdx = 1
    elseif nextIdx < 1 then
        nextIdx = #all
    end

    local chosen = all[nextIdx]
    if chosen then
        SfuiDB = SfuiDB or {}
        SfuiDB.buffReminders = SfuiDB.buffReminders or {}
        local targetKey = (slot == 17) and "weapon_oh" or "weapon_mh"
        if slot == 17 then
            SfuiDB.buffReminders.shamanImbueOH = chosen.key
        else
            SfuiDB.buffReminders.shamanImbueMH = chosen.key
        end
        if sfui.buffs.scan and sfui.buffs.scan.GetResults then
            local results = sfui.buffs.scan.GetResults()
            if results then
                for i = 1, #results do
                    local rec = results[i]
                    if rec and rec.entry and rec.entry.key == targetKey then
                        rec.icon = chosen.icon
                    end
                end
            end
        end
        if sfui.buffs.UpdateDisplay then
            sfui.buffs.UpdateDisplay()
        end
        if sfui.ring and sfui.ring.request_rebuild then
            sfui.ring.request_rebuild("specs")
        end
        return chosen
    end
    return nil
end

-- ─────────────────────────────────────────────────────────────
--  SHAMAN SHIELD PRIORITY & CYCLING (WATER / LIGHTNING)
-- ─────────────────────────────────────────────────────────────

local SHAMAN_SHIELD_DATA = {
    lightning = {
        key = "lightning",
        name = "Lightning Shield",
        displayName = "lightning shield",
        ids = { 324, 325, 905, 945, 8134, 10431, 10432, 25469, 25472 },
        icon = "Interface\\Icons\\Spell_Nature_LightningShield",
    },
    water = {
        key = "water",
        name = "Water Shield",
        displayName = "water shield",
        ids = { 24398, 33736, 33737, 52127, 408510 },
        icon = "Interface\\Icons\\Ability_Shaman_WaterShield",
    },
}
sfui.buffs.data.SHAMAN_SHIELD_DATA = SHAMAN_SHIELD_DATA
sfui.buffs.data.SHAMAN_SHIELD_KEYS = { "auto", "lightning", "water" }

local function HasActiveShamanShieldAura(ids)
    local cAuras = _G.C_UnitAuras
    if not (cAuras and cAuras.GetPlayerAuraBySpellID and ids) then return false end
    local checkSecret = _G.C_Secrets and _G.C_Secrets.ShouldSpellAuraBeSecret
    for i = 1, #ids do
        local sID = ids[i]
        if not (checkSecret and checkSecret(sID)) then
            local aura = cAuras.GetPlayerAuraBySpellID(sID)
            if aura and not issecretvalue(aura) then
                return true
            end
        end
    end
    return false
end

function sfui.buffs.data.GetBestShamanShield()
    local cfg = SfuiDB and SfuiDB.buffReminders
    local pref = cfg and cfg.shamanShield

    if pref and pref ~= "auto" and SHAMAN_SHIELD_DATA[pref] then
        local name, icon, id = GetHighestKnownRank(SHAMAN_SHIELD_DATA[pref])
        if name then return name, icon, id end
    end

    local activeOrder = { "water", "lightning" }
    for i = 1, #activeOrder do
        local info = SHAMAN_SHIELD_DATA[activeOrder[i]]
        if HasActiveShamanShieldAura(info.ids) then
            local name, icon, id = GetHighestKnownRank(info)
            if name then
                return name, icon, id
            end
            return ResolveSpellName(info.ids[#info.ids], info.name), ResolveTexture(info.ids[#info.ids], info.icon),
                info.ids[#info.ids]
        end
    end

    local defaultOrder = { "water", "lightning" }
    for i = 1, #defaultOrder do
        local name, icon, id = GetHighestKnownRank(SHAMAN_SHIELD_DATA[defaultOrder[i]])
        if name then return name, icon, id end
    end

    return "Lightning Shield", "Interface\\Icons\\Spell_Nature_LightningShield", 324
end

local cachedShamanShields = {}
function sfui.buffs.data.GetAvailableShamanShields()
    _G.wipe(cachedShamanShields)
    if playerClass ~= "SHAMAN" then return cachedShamanShields end
    local order = { "lightning", "water" }
    for i = 1, #order do
        local key = order[i]
        local def = SHAMAN_SHIELD_DATA[key]
        local name, icon, id = GetHighestKnownRank(def)
        if name and id then
            cachedShamanShields[#cachedShamanShields + 1] = {
                key = key,
                id = id,
                spellName = name,
                displayName = def.displayName or name:lower(),
                icon = icon or def.icon,
            }
        end
    end
    return cachedShamanShields
end

function sfui.buffs.data.CycleShamanShield(delta)
    local all = sfui.buffs.data.GetAvailableShamanShields()
    if not all or #all <= 1 then return nil end

    local cfg = SfuiDB and SfuiDB.buffReminders
    local pref = cfg and cfg.shamanShield
    local curName = sfui.buffs.data.GetBestShamanShield()
    local curIdx = 1
    for i = 1, #all do
        if (pref and all[i].key == pref) or (curName and all[i].spellName == curName) then
            curIdx = i
            break
        end
    end

    local nextIdx = curIdx + (delta > 0 and 1 or -1)
    if nextIdx > #all then
        nextIdx = 1
    elseif nextIdx < 1 then
        nextIdx = #all
    end

    local chosen = all[nextIdx]
    if chosen then
        SfuiDB = SfuiDB or {}
        SfuiDB.buffReminders = SfuiDB.buffReminders or {}
        SfuiDB.buffReminders.shamanShield = chosen.key
        if sfui.buffs.scan and sfui.buffs.scan.GetResults then
            local results = sfui.buffs.scan.GetResults()
            if results then
                for i = 1, #results do
                    local rec = results[i]
                    if rec and rec.entry and rec.entry.key == "shield" then
                        rec.icon = chosen.icon
                    end
                end
            end
        end
        if sfui.buffs.UpdateDisplay then
            sfui.buffs.UpdateDisplay()
        end
        return chosen
    end
    return nil
end

-- ─────────────────────────────────────────────────────────────
--  PET REMINDER MANAGEMENT (HUNTER & WARLOCK)
-- ─────────────────────────────────────────────────────────────
sfui.buffs.pets = sfui.buffs.pets or {}

local HUNTER_PET_SPELLS = {
    { id = 883,   fallbackName = "call pet",   fallbackIcon = "Interface\\Icons\\Ability_Hunter_Pet_Cat", index = 1, minLevel = 10 },
    { id = 83242, fallbackName = "call pet 2", fallbackIcon = "Interface\\Icons\\Ability_Hunter_Pet_Cat", index = 2, minLevel = 18 },
    { id = 83243, fallbackName = "call pet 3", fallbackIcon = "Interface\\Icons\\Ability_Hunter_Pet_Cat", index = 3, minLevel = 42 },
    { id = 83244, fallbackName = "call pet 4", fallbackIcon = "Interface\\Icons\\Ability_Hunter_Pet_Cat", index = 4, minLevel = 62 },
    { id = 83245, fallbackName = "call pet 5", fallbackIcon = "Interface\\Icons\\Ability_Hunter_Pet_Cat", index = 5, minLevel = 82 },
}

local WARLOCK_PET_SPELLS = {
    { id = 688,   fallbackName = "summon imp",        cleanName = "imp",        fallbackIcon = "Interface\\Icons\\Spell_Shadow_SummonImp",        minLevel = 1 },
    { id = 697,   fallbackName = "summon voidwalker", cleanName = "voidwalker", fallbackIcon = "Interface\\Icons\\Spell_Shadow_SummonVoidWalker", minLevel = 8 },
    { id = 712,   fallbackName = "summon succubus",   cleanName = "succubus",   fallbackIcon = "Interface\\Icons\\Spell_Shadow_SummonSuccubus",   minLevel = 20 },
    { id = 691,   fallbackName = "summon felhunter",  cleanName = "felhunter",  fallbackIcon = "Interface\\Icons\\Spell_Shadow_SummonFelHunter",  minLevel = 30 },
    { id = 30146, fallbackName = "summon felguard",   cleanName = "felguard",   fallbackIcon = "Interface\\Icons\\Spell_Shadow_SummonFelGuard",   minLevel = 10, demonologyOnly = true },
}

local function IsDemonologyWarlock()
    if playerClass ~= "WARLOCK" then return false end
    local talents = sfui.talents
    if talents then
        local specID = (talents.get_current_spec_id and talents.get_current_spec_id())
            or (talents._specResolver and talents._specResolver())
        if specID == 266 or specID == 14902 then
            return true
        end
        local specIdx = talents.get_current_spec_index and talents.get_current_spec_index()
        if specIdx == 2 then
            return true
        end
    end
    return false
end

local function GetHunterPetInfo(spellDef)
    local id = spellDef.id
    local name = ResolveSpellName(id, spellDef.fallbackName)
    local icon = ResolveTexture(id, spellDef.fallbackIcon)
    local petName = nil
    if _G.GetCallPetSpellInfo then
        local _, pName = _G.GetCallPetSpellInfo(id)
        if (not pName or pName == "") and spellDef.index then
            local _, pName2 = _G.GetCallPetSpellInfo(spellDef.index)
            if pName2 and pName2 ~= "" then
                pName = pName2
            end
        end
        if pName and pName ~= "" then
            petName = pName
        end
    end
    local displayName = name:lower()
    if petName then
        displayName = string.format("%s (%s)", petName:lower(), name:lower())
    end
    return {
        id = id,
        spellName = name,
        displayName = displayName,
        petName = petName,
        icon = icon,
    }
end

local function GetWarlockPetInfo(spellDef)
    local id = spellDef.id
    local name = ResolveSpellName(id, spellDef.fallbackName)
    if not name or name == "" then
        name = spellDef.fallbackName
    end
    local icon = ResolveTexture(id, spellDef.fallbackIcon)
    local clean = spellDef.cleanName
    if not clean or clean == "" then
        clean = name:gsub("^[Ss][Uu][Mm][Mm][Oo][Nn]%s+", "")
    end
    clean = clean:lower()
    return {
        id = id,
        spellName = name,
        cleanName = clean,
        displayName = clean,
        icon = icon,
    }
end

local petsDirty = true
local cachedAvailablePets = {}
local cachedSelectedPet = nil

local sacTargetDirty = true
local cachedSacTarget = nil

local warlockStoneDirty = true
local cachedWarlockStoneAutoKey = nil

function sfui.buffs.data.InvalidateWarlockStoneCache()
    warlockStoneDirty = true
    cachedWarlockStoneAutoKey = nil
end

function sfui.buffs.data.InvalidateDemonicSacrificeCache()
    sacTargetDirty = true
    cachedSacTarget = nil
end

function sfui.buffs.pets.InvalidatePetCache()
    petsDirty = true
    cachedSelectedPet = nil
    sacTargetDirty = true
    cachedSacTarget = nil
    warlockStoneDirty = true
    cachedWarlockStoneAutoKey = nil
end

function sfui.buffs.pets.GetAvailablePets()
    if not petsDirty and #cachedAvailablePets > 0 then
        return cachedAvailablePets
    end

    _G.wipe(cachedAvailablePets)
    local playerLevel = (_G.UnitLevel and _G.UnitLevel("player")) or 1
    if playerClass == "HUNTER" then
        for i = 1, #HUNTER_PET_SPELLS do
            local spellDef = HUNTER_PET_SPELLS[i]
            local minLvl = spellDef.minLevel or 0
            if playerLevel >= minLvl and IsSpellActuallyKnown(spellDef.id) then
                cachedAvailablePets[#cachedAvailablePets + 1] = GetHunterPetInfo(spellDef)
            end
        end
    elseif playerClass == "WARLOCK" then
        local isDemonology = IsDemonologyWarlock()
        for i = 1, #WARLOCK_PET_SPELLS do
            local spellDef = WARLOCK_PET_SPELLS[i]
            local allow = true
            if spellDef.demonologyOnly and not isDemonology then
                allow = false
            end
            local minLvl = spellDef.minLevel or 0
            if allow and playerLevel >= minLvl and IsSpellActuallyKnown(spellDef.id) then
                cachedAvailablePets[#cachedAvailablePets + 1] = GetWarlockPetInfo(spellDef)
            end
        end
    end
    petsDirty = false
    return cachedAvailablePets
end

local function GetWarlockPetSelectionKey()
    local sacTarget = (playerClass == "WARLOCK")
        and sfui.buffs.data
        and sfui.buffs.data.GetDemonicSacrificeTarget
        and sfui.buffs.data.GetDemonicSacrificeTarget()
    if sacTarget then
        return "WARLOCK_" .. sacTarget.key, sacTarget
    end
    return playerClass, nil
end

function sfui.buffs.pets.GetSelectedPet()
    local all = sfui.buffs.pets.GetAvailablePets()
    if not all or #all == 0 then
        cachedSelectedPet = nil
        return nil, all
    end

    if cachedSelectedPet and not petsDirty then
        return cachedSelectedPet, all
    end

    local db = SfuiDB and SfuiDB.buffReminders
    local petKey, sacTarget = GetWarlockPetSelectionKey()
    local savedID = nil
    if db and db.selectedPet then
        if type(db.selectedPet) == "table" then
            savedID = db.selectedPet[petKey]
            if savedID == nil and not sacTarget then
                savedID = db.selectedPet[playerClass]
            end
        elseif not sacTarget and (type(db.selectedPet) == "number" or type(db.selectedPet) == "string") then
            savedID = db.selectedPet
        end
    end

    if savedID then
        for i = 1, #all do
            if all[i].id == savedID or all[i].spellName == savedID then
                cachedSelectedPet = all[i]
                return cachedSelectedPet, all
            end
        end
    end

    if sacTarget and sacTarget.activePetSpellID then
        for i = 1, #all do
            if all[i].id == sacTarget.activePetSpellID then
                cachedSelectedPet = all[i]
                return cachedSelectedPet, all
            end
        end
    end

    cachedSelectedPet = all[1]
    return cachedSelectedPet, all
end

function sfui.buffs.pets.CyclePet(delta)
    local cur, all = sfui.buffs.pets.GetSelectedPet()
    if not all or #all <= 1 then
        sfui.buffs.pets.InvalidatePetCache()
        cur, all = sfui.buffs.pets.GetSelectedPet()
    end
    if not all or #all <= 1 then
        return cur
    end

    local curIndex = 1
    if cur then
        for i = 1, #all do
            if all[i].id == cur.id then
                curIndex = i
                break
            end
        end
    end

    local nextIndex = curIndex + (delta > 0 and 1 or -1)
    if nextIndex > #all then
        nextIndex = 1
    elseif nextIndex < 1 then
        nextIndex = #all
    end

    local chosen = all[nextIndex]
    if chosen then
        cachedSelectedPet = chosen
        SfuiDB = SfuiDB or {}
        SfuiDB.buffReminders = SfuiDB.buffReminders or {}
        if type(SfuiDB.buffReminders.selectedPet) ~= "table" then
            SfuiDB.buffReminders.selectedPet = {}
        end
        local petKey = GetWarlockPetSelectionKey()
        SfuiDB.buffReminders.selectedPet[petKey] = chosen.id

        if sfui.buffs.scan and sfui.buffs.scan.GetResults then
            local results = sfui.buffs.scan.GetResults()
            if results then
                for i = 1, #results do
                    local rec = results[i]
                    if rec and rec.entry and rec.entry.type == "pet" then
                        rec.icon = chosen.icon
                    end
                end
            end
        end
        if sfui.buffs and sfui.buffs.UpdateDisplay then
            sfui.buffs.UpdateDisplay()
        end
        if sfui.ring and sfui.ring.request_rebuild then
            sfui.ring.request_rebuild("specs")
        end
        return chosen
    end
    return cur
end

-- ─────────────────────────────────────────────────────────────
--  PALADIN AURA & BLESSING SELECTION (SCROLLABLE)
-- ─────────────────────────────────────────────────────────────
sfui.buffs.paladin = sfui.buffs.paladin or {}

local PALADIN_AURA_SPELLS = {
    {
        key = "devotion",
        name = "Devotion Aura",
        displayName = "devotion aura",
        icon = "Interface\\Icons\\Spell_Holy_DevotionAura",
        ids = { 465, 10290, 643, 10291, 10292, 10293, 27149 },
    },
    {
        key = "retribution",
        name = "Retribution Aura",
        displayName = "retribution aura",
        icon = "Interface\\Icons\\Spell_Holy_AuraOfLight",
        ids = { 7294, 10298, 10299, 10300, 10301, 27150 },
    },
    {
        key = "concentration",
        name = "Concentration Aura",
        displayName = "concentration aura",
        icon = "Interface\\Icons\\Spell_Holy_MindSooth",
        ids = { 19746 },
    },
    {
        key = "shadow_res",
        name = "Shadow Resistance Aura",
        displayName = "shadow resistance aura",
        icon = "Interface\\Icons\\Spell_Shadow_SealOfKings",
        ids = { 19876, 19895, 19896, 27151 },
    },
    {
        key = "frost_res",
        name = "Frost Resistance Aura",
        displayName = "frost resistance aura",
        icon = "Interface\\Icons\\Spell_Frost_WizardMark",
        ids = { 19888, 19897, 19898, 27152 },
    },
    {
        key = "fire_res",
        name = "Fire Resistance Aura",
        displayName = "fire resistance aura",
        icon = "Interface\\Icons\\Spell_Fire_SealOfFire",
        ids = { 19891, 19899, 19900, 27153 },
    },
    {
        key = "sanctity",
        name = "Sanctity Aura",
        displayName = "sanctity aura",
        icon = "Interface\\Icons\\Spell_Holy_MindVision",
        ids = { 20218 },
    },
    {
        key = "crusader",
        name = "Crusader Aura",
        displayName = "crusader aura",
        icon = "Interface\\Icons\\Spell_Holy_CrusaderAura",
        ids = { 32223 },
    },
}

local PALADIN_BLESSING_SPELLS = {
    {
        key = "might",
        name = "Blessing of Might",
        displayName = "blessing of might",
        icon = "Interface\\Icons\\Spell_Holy_FistOfJustice",
        ids = { 19740, 19834, 19835, 19836, 19837, 19838, 25291, 27140 },
    },
    {
        key = "wisdom",
        name = "Blessing of Wisdom",
        displayName = "blessing of wisdom",
        icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom",
        ids = { 19742, 19850, 19852, 19853, 19854, 25290, 27142 },
    },
    {
        key = "kings",
        name = "Blessing of Kings",
        displayName = "blessing of kings",
        icon = "Interface\\Icons\\Spell_Magic_MageArmor",
        ids = { 20217 },
    },
    {
        key = "sanctuary",
        name = "Blessing of Sanctuary",
        displayName = "blessing of sanctuary",
        icon = "Interface\\Icons\\Spell_Nature_LightningShield",
        ids = { 20911, 20912, 20913, 20914, 27168 },
    },
    {
        key = "light",
        name = "Blessing of Light",
        displayName = "blessing of light",
        icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02",
        ids = { 19977, 19978, 19979, 27144 },
    },
    {
        key = "salvation",
        name = "Blessing of Salvation",
        displayName = "blessing of salvation",
        icon = "Interface\\Icons\\Spell_Holy_SealOfSalvation",
        ids = { 1038 },
    },
}

local aurasDirty = true
local blessingsDirty = true
local cachedAvailableAuras = {}
local cachedAvailableBlessings = {}
local cachedSelectedAura = nil
local cachedSelectedBlessing = nil

function sfui.buffs.paladin.InvalidateCache()
    aurasDirty = true
    blessingsDirty = true
    cachedSelectedAura = nil
    cachedSelectedBlessing = nil
end

local function BuildAvailablePaladinList(defs, out)
    _G.wipe(out)
    if playerClass ~= "PALADIN" then
        return out
    end
    for i = 1, #defs do
        local def = defs[i]
        local spellName, spellIcon, spellID = GetHighestKnownRank(def)
        if spellName and spellID then
            out[#out + 1] = {
                key = def.key,
                id = spellID,
                spellName = spellName,
                displayName = def.displayName or spellName:lower(),
                icon = spellIcon or def.icon,
            }
        end
    end
    return out
end

function sfui.buffs.paladin.GetAvailableAuras()
    if not aurasDirty and #cachedAvailableAuras > 0 then
        return cachedAvailableAuras
    end
    BuildAvailablePaladinList(PALADIN_AURA_SPELLS, cachedAvailableAuras)
    aurasDirty = false
    return cachedAvailableAuras
end

function sfui.buffs.paladin.GetAvailableBlessings()
    if not blessingsDirty and #cachedAvailableBlessings > 0 then
        return cachedAvailableBlessings
    end
    BuildAvailablePaladinList(PALADIN_BLESSING_SPELLS, cachedAvailableBlessings)
    blessingsDirty = false
    return cachedAvailableBlessings
end

local _paladinSortScratch = {}
function sfui.buffs.paladin.GetPartyPaladinRank()
    if not _G.IsInGroup or not _G.IsInGroup() or (_G.IsInRaid and _G.IsInRaid()) then
        return 1, 1
    end
    wipe(_paladinSortScratch)
    local issecret = _G.issecretvalue
    local function addUnit(u)
        if not (_G.UnitExists and _G.UnitExists(u)) then return end
        if _G.UnitIsConnected and not _G.UnitIsConnected(u) then return end
        local _, cls = _G.UnitClass(u)
        if issecret and issecret(cls) then return end
        if cls ~= "PALADIN" then return end
        local guid = _G.UnitGUID and _G.UnitGUID(u)
        if issecret and issecret(guid) then guid = nil end
        local nm = _G.UnitName and _G.UnitName(u)
        if issecret and issecret(nm) then nm = nil end
        local key = (type(guid) == "string" and guid ~= "" and guid) or (type(nm) == "string" and nm:lower()) or u
        _paladinSortScratch[#_paladinSortScratch + 1] = {
            key      = key,
            isPlayer = (u == "player") or
            (sfui.safety and sfui.safety.SafeUnitIsUnit and sfui.safety.SafeUnitIsUnit(u, "player")) or false,
        }
    end
    addUnit("player")
    for i = 1, 4 do
        local pu = "party" .. i
        local isSelf = (sfui.safety and sfui.safety.SafeUnitIsUnit and sfui.safety.SafeUnitIsUnit(pu, "player")) or false
        if not isSelf then
            addUnit(pu)
        end
    end
    local total = #_paladinSortScratch
    if total <= 1 then
        return 1, 1
    end
    table.sort(_paladinSortScratch, function(a, b)
        return a.key < b.key
    end)
    for idx = 1, total do
        if _paladinSortScratch[idx].isPlayer then
            return idx, total
        end
    end
    return 1, total
end

function sfui.buffs.paladin.GetSelectedAura()
    local all = sfui.buffs.paladin.GetAvailableAuras()
    if not all or #all == 0 then
        cachedSelectedAura = nil
        return nil, all
    end
    local db = SfuiDB and SfuiDB.buffReminders
    local saved = db and db.selectedPaladinAura
    if saved then
        for i = 1, #all do
            if all[i].key == saved or all[i].id == saved or all[i].spellName == saved then
                cachedSelectedAura = all[i]
                return cachedSelectedAura, all
            end
        end
    end
    local pRank, pTotal = sfui.buffs.paladin.GetPartyPaladinRank()
    if pTotal > 1 and #all > 1 then
        local idx = ((pRank - 1) % #all) + 1
        cachedSelectedAura = all[idx]
        return cachedSelectedAura, all
    end
    cachedSelectedAura = all[1]
    return cachedSelectedAura, all
end

function sfui.buffs.paladin.GetSelectedBlessing()
    local all = sfui.buffs.paladin.GetAvailableBlessings()
    if not all or #all == 0 then
        cachedSelectedBlessing = nil
        return nil, all
    end
    local db = SfuiDB and SfuiDB.buffReminders
    local saved = db and db.selectedPaladinBlessing
    if saved then
        for i = 1, #all do
            if all[i].key == saved or all[i].id == saved or all[i].spellName == saved then
                cachedSelectedBlessing = all[i]
                return cachedSelectedBlessing, all
            end
        end
    end
    local pRank, pTotal = sfui.buffs.paladin.GetPartyPaladinRank()
    if pTotal > 1 and #all > 1 then
        local idx = ((pRank - 1) % #all) + 1
        cachedSelectedBlessing = all[idx]
        return cachedSelectedBlessing, all
    end
    cachedSelectedBlessing = all[1]
    return cachedSelectedBlessing, all
end

local function CyclePaladinOption(cur, all, delta)
    if not all or #all <= 1 then
        return cur
    end
    local curIndex = 1
    if cur then
        for i = 1, #all do
            if all[i].key == cur.key then
                curIndex = i
                break
            end
        end
    end
    local nextIndex = curIndex + (delta > 0 and 1 or -1)
    if nextIndex > #all then
        nextIndex = 1
    elseif nextIndex < 1 then
        nextIndex = #all
    end
    return all[nextIndex]
end

function sfui.buffs.paladin.CycleAura(delta)
    local cur, all = sfui.buffs.paladin.GetSelectedAura()
    if not all or #all <= 1 then
        aurasDirty = true
        cachedSelectedAura = nil
        cur, all = sfui.buffs.paladin.GetSelectedAura()
    end
    local chosen = CyclePaladinOption(cur, all, delta)
    if chosen then
        cachedSelectedAura = chosen
        SfuiDB = SfuiDB or {}
        SfuiDB.buffReminders = SfuiDB.buffReminders or {}
        SfuiDB.buffReminders.selectedPaladinAura = chosen.key
        if sfui.buffs.scan and sfui.buffs.scan.GetResults then
            local results = sfui.buffs.scan.GetResults()
            if results then
                for i = 1, #results do
                    local rec = results[i]
                    if rec and rec.entry and rec.entry.key == "aura" then
                        rec.icon = chosen.icon
                    end
                end
            end
        end
        if sfui.buffs and sfui.buffs.UpdateDisplay then
            sfui.buffs.UpdateDisplay()
        end
        if sfui.ring and sfui.ring.request_rebuild then
            sfui.ring.request_rebuild("specs")
        end
        return chosen
    end
    return cur
end

function sfui.buffs.paladin.CycleBlessing(delta)
    local cur, all = sfui.buffs.paladin.GetSelectedBlessing()
    if not all or #all <= 1 then
        blessingsDirty = true
        cachedSelectedBlessing = nil
        cur, all = sfui.buffs.paladin.GetSelectedBlessing()
    end
    local chosen = CyclePaladinOption(cur, all, delta)
    if chosen then
        cachedSelectedBlessing = chosen
        SfuiDB = SfuiDB or {}
        SfuiDB.buffReminders = SfuiDB.buffReminders or {}
        SfuiDB.buffReminders.selectedPaladinBlessing = chosen.key
        if sfui.buffs.scan and sfui.buffs.scan.GetResults then
            local results = sfui.buffs.scan.GetResults()
            if results then
                for i = 1, #results do
                    local rec = results[i]
                    if rec and rec.entry and rec.entry.key == "blessing" then
                        rec.icon = chosen.icon
                    end
                end
            end
        end
        if sfui.buffs and sfui.buffs.UpdateDisplay then
            sfui.buffs.UpdateDisplay()
        end
        if sfui.ring and sfui.ring.request_rebuild then
            sfui.ring.request_rebuild("specs")
        end
        return chosen
    end
    return cur
end

--- Determines the best spell name to cast for click-to-cast
--- @param entry table
--- @param activeEnchantName string|nil
--- @return string|nil, string|nil, number|nil
local function GetBestCastSpell(entry, activeEnchantName)
    if not entry then return nil end
    if entry.type == "party_blessing" or entry.type == "party_aura" then
        return entry.castSpellName, entry.castIcon, entry.castSpellID
    end
    if entry.castSpell then
        if type(entry.castSpell) == "function" then
            return entry.castSpell(entry, activeEnchantName)
        elseif type(entry.castSpell) == "string" then
            return entry.castSpell, entry.fallbackIcon, nil
        end
    end

    if playerClass == "SHAMAN" and entry.key == "shield" then
        local spellName, spellIcon, spellID = sfui.buffs.data.GetBestShamanShield()
        if spellName then
            return spellName, spellIcon, spellID
        end
    elseif playerClass == "SHAMAN" and (entry.key == "weapon_mh" or entry.key == "weapon_oh") then
        local spellName, spellIcon, spellID = sfui.buffs.data.GetBestShamanImbue(entry.slot or 16, activeEnchantName)
        if spellName then
            return spellName, spellIcon, spellID
        end
    end

    if playerClass == "PALADIN" and sfui.buffs.paladin then
        if entry.key == "aura" and sfui.buffs.paladin.GetSelectedAura then
            local selectedAura = sfui.buffs.paladin.GetSelectedAura()
            if selectedAura then
                return selectedAura.spellName, selectedAura.icon, selectedAura.id
            end
        elseif entry.key == "blessing" and sfui.buffs.paladin.GetSelectedBlessing then
            local selectedBlessing = sfui.buffs.paladin.GetSelectedBlessing()
            if selectedBlessing then
                return selectedBlessing.spellName, selectedBlessing.icon, selectedBlessing.id
            end
        end
    end

    if (entry.key == "consumable_weapon_mh" or entry.key == "consumable_weapon_oh" or entry.key == "poison_mh" or entry.key == "poison_oh")
        and sfui.buffs.consumables and sfui.buffs.consumables.GetSelectedWeaponOil then
        local selectedOil = sfui.buffs.consumables.GetSelectedWeaponOil(entry.slot or 16)
        if selectedOil then
            return selectedOil.name, selectedOil.icon or entry.fallbackIcon, selectedOil.itemID
        end
    end

    if entry.isFishingLure then
        local skillRank = (sfui.fishing and sfui.fishing.GetSkill and sfui.fishing.GetSkill()) or 0
        local bestLure = sfui.fishing_data and sfui.fishing_data.FindBestLureInBags and
        sfui.fishing_data.FindBestLureInBags(skillRank)
        if bestLure then
            local icon = (sfui.common and sfui.common.get_item_instant_info and select(5, sfui.common.get_item_instant_info(bestLure.itemID)))
                or (_G.C_Item and _G.C_Item.GetItemIconByID and _G.C_Item.GetItemIconByID(bestLure.itemID))
                or (_G.GetItemIcon and _G.GetItemIcon(bestLure.itemID))
                or entry.fallbackIcon
            return bestLure.name, icon, bestLure.itemID
        end
        return nil, entry.fallbackIcon, nil
    end

    if entry.type == "pet" and (playerClass == "HUNTER" or playerClass == "WARLOCK") then
        if sfui.buffs.pets and sfui.buffs.pets.GetSelectedPet then
            local selectedPet = sfui.buffs.pets.GetSelectedPet()
            if selectedPet then
                return selectedPet.spellName, selectedPet.icon, selectedPet.id
            end
        end
    end

    if entry.key == "weapon_stone" and playerClass == "WARLOCK" then
        local _, _, _, icon, stoneDef, bagItemID, _, itemName, createSpellName, createID = sfui.buffs.data.GetWarlockStoneAction()
        return itemName or createSpellName, icon, bagItemID or createID
    end

    if entry.key == "demonic_sacrifice" and playerClass == "WARLOCK" then
        local target = sfui.buffs.data.GetDemonicSacrificeTarget and sfui.buffs.data.GetDemonicSacrificeTarget()
        if target and not (sfui.buffs.data.IsActivePetSacrificeTarget and sfui.buffs.data.IsActivePetSacrificeTarget(target)) then
            if IsSpellActuallyKnown(target.summonSpellID) then
                return ResolveSpellName(target.summonSpellID, target.summonFallbackName),
                    ResolveTexture(target.summonSpellID, target.summonIcon),
                    target.summonSpellID
            end
        end
    end

    local candidateSpellIDs = ((sfui.isCamelot or sfui.isClassic) and entry.castSpellIDs) or entry.spellIDs
    if candidateSpellIDs then
        -- Search in reverse to find highest known rank
        for i = #candidateSpellIDs, 1, -1 do
            local id = candidateSpellIDs[i]
            if IsSpellActuallyKnown(id) then
                local name = ResolveSpellName(id, entry.castFallbackName)
                if name and name ~= "" then
                    local icon = ResolveTexture(id, entry.fallbackIcon)
                    return name, icon, id
                end
            end
        end
    end
    if candidateSpellIDs ~= entry.spellIDs and entry.spellIDs then
        for i = #entry.spellIDs, 1, -1 do
            local id = entry.spellIDs[i]
            if IsSpellActuallyKnown(id) then
                local name = ResolveSpellName(id, entry.castFallbackName)
                if name and name ~= "" then
                    local icon = ResolveTexture(id, entry.fallbackIcon)
                    return name, icon, id
                end
            end
        end
    end

    if entry.castFallbackName then
        return entry.castFallbackName, entry.fallbackIcon, (entry.castSpellIDs and entry.castSpellIDs[1]) or nil
    end

    if entry.names and #entry.names > 0 then
        return entry.names[1], entry.fallbackIcon, nil
    end

    return nil
end
sfui.buffs.data.GetBestCastSpell = GetBestCastSpell

-- ─────────────────────────────────────────────────────────────
--  CLASS REMINDER DEFINITIONS (CAMELOT / CLASSIC FOREVER)
-- ─────────────────────────────────────────────────────────────
sfui.buffs.data.DEMONIC_SACRIFICE_SPELL_ID = 18788
sfui.buffs.data.DEMONIC_PACT_TALENT_ID = 425464
sfui.buffs.data.IMPROVED_IMP_TALENT_IDS = { 18694, 18695, 18696 }
sfui.buffs.data.IMPROVED_SUCCUBUS_TALENT_IDS = { 18754, 18755, 18756 }
sfui.buffs.data.WARLOCK_FIRE_TALENT_IDS = { 18694, 18695, 18696, 412758 }
sfui.buffs.data.WARLOCK_SHADOW_TALENT_IDS = { 18754, 18755, 18756, 17793, 17794, 17795, 17796, 17797 }
sfui.buffs.data.DEMONIC_SACRIFICE_BUFF_IDS = { 18789, 18790, 18791, 18792 }
sfui.buffs.data.DEMONIC_SACRIFICE_BUFF_LOWER_NAMES = {
    "burning wish",
    "fel stamina",
    "touch of shadow",
    "fel energy",
}

local WARLOCK_STONE_DATA = {
    firestone = {
        key = "firestone",
        name = "Firestone",
        displayName = "firestone",
        createFallbackName = "Create Firestone",
        createSpellIDs = { 6366, 17951, 17952, 17953 },
        itemIDs = { 1254, 13699, 13700, 13701 },
        icon = "Interface\\Icons\\INV_Misc_Gem_Bloodstone_02",
    },
    spellstone = {
        key = "spellstone",
        name = "Spellstone",
        displayName = "spellstone",
        createFallbackName = "Create Spellstone",
        createSpellIDs = { 2362, 17727, 17728 },
        itemIDs = { 5522, 13602, 13603 },
        icon = "Interface\\Icons\\INV_Misc_Gem_Sapphire_01",
    },
}
sfui.buffs.data.WARLOCK_STONE_DATA = WARLOCK_STONE_DATA

local cachedWarlockStones = {}

local function IsWarlockDestroSpec()
    local talents = sfui.talents
    if not talents then return false end
    local domSpec = talents.get_dominant_spec_id and talents.get_dominant_spec_id()
    local curSpec = talents.get_current_spec_id and talents.get_current_spec_id()
    for _, sid in ipairs({ domSpec, curSpec }) do
        if sid == 267 or sid == 14903 then
            return true
        end
        if sid and talents.get_spec_name then
            local sName = talents.get_spec_name(sid)
            if type(sName) == "string" and sName:lower() == "destruction" then
                return true
            end
        end
    end
    return false
end

local function ResolvePreferredWarlockStoneKey()
    if playerClass ~= "WARLOCK" then
        return nil
    end
    if not warlockStoneDirty then
        return cachedWarlockStoneAutoKey
    end

    warlockStoneDirty = false
    cachedWarlockStoneAutoKey = nil

    local hasFirestone = IsAnySpellKnown(WARLOCK_STONE_DATA.firestone.createSpellIDs)
    local hasSpellstone = IsAnySpellKnown(WARLOCK_STONE_DATA.spellstone.createSpellIDs)
    if not hasFirestone and not hasSpellstone then
        return nil
    end

    local isFire = IsAnySpellKnown(sfui.buffs.data.WARLOCK_FIRE_TALENT_IDS) or IsWarlockDestroSpec()
    if isFire then
        cachedWarlockStoneAutoKey = hasFirestone and "firestone" or "spellstone"
    else
        cachedWarlockStoneAutoKey = hasSpellstone and "spellstone" or "firestone"
    end

    return cachedWarlockStoneAutoKey
end

local function GetHighestKnownWarlockStoneSpell(stoneDef)
    if not stoneDef then return nil, nil, nil end
    for i = #stoneDef.createSpellIDs, 1, -1 do
        local id = stoneDef.createSpellIDs[i]
        if IsSpellActuallyKnown(id) then
            return ResolveSpellName(id, stoneDef.createFallbackName), ResolveTexture(id, stoneDef.icon), id
        end
    end
    return nil, nil, nil
end

local function FindBestWarlockStoneInBags(stoneDef)
    if not stoneDef or not stoneDef.itemIDs then
        return nil, 0, nil, nil
    end
    local cItem = _G.C_Item
    for i = #stoneDef.itemIDs, 1, -1 do
        local itemID = stoneDef.itemIDs[i]
        local count = (sfui.items and sfui.items.get_item_count and sfui.items.get_item_count(itemID, false, false))
            or (cItem and cItem.GetItemCount and cItem.GetItemCount(itemID, false, false))
            or (_G.GetItemCount and _G.GetItemCount(itemID, false, false))
            or 0
        if count and count > 0 then
            local itemName = (cItem and cItem.GetItemNameByID and cItem.GetItemNameByID(itemID))
                or (sfui.common and sfui.common.get_item_info and sfui.common.get_item_info(itemID))
                or stoneDef.name
            local itemIcon = (sfui.common and sfui.common.get_item_instant_info and select(5, sfui.common.get_item_instant_info(itemID)))
                or (cItem and cItem.GetItemIconByID and cItem.GetItemIconByID(itemID))
                or (_G.GetItemIcon and _G.GetItemIcon(itemID))
                or stoneDef.icon
            return itemID, count, itemName, itemIcon
        end
    end
    return nil, 0, nil, nil
end

function sfui.buffs.data.GetAvailableWarlockStones()
    _G.wipe(cachedWarlockStones)
    local autoKey = ResolvePreferredWarlockStoneKey()
    if not autoKey then
        return cachedWarlockStones
    end

    local order = (autoKey == "firestone") and { "firestone", "spellstone" } or { "spellstone", "firestone" }
    for i = 1, #order do
        local def = WARLOCK_STONE_DATA[order[i]]
        local spellName, icon, spellID = GetHighestKnownWarlockStoneSpell(def)
        if spellName and spellID then
            cachedWarlockStones[#cachedWarlockStones + 1] = {
                key = def.key,
                displayName = def.displayName,
                spellName = spellName,
                spellID = spellID,
                icon = icon or def.icon,
            }
        end
    end
    return cachedWarlockStones
end

function sfui.buffs.data.GetSelectedWarlockStone()
    local autoKey = ResolvePreferredWarlockStoneKey()
    local available = sfui.buffs.data.GetAvailableWarlockStones()
    if not autoKey then
        return nil, available
    end

    local cfg = SfuiDB and SfuiDB.buffReminders
    local pref = cfg and cfg.warlockStone
    if type(pref) == "table" then
        if pref.specDefault == autoKey and pref.key and WARLOCK_STONE_DATA[pref.key] then
            local chosenDef = WARLOCK_STONE_DATA[pref.key]
            if IsAnySpellKnown(chosenDef.createSpellIDs) then
                return chosenDef, available
            end
        elseif pref.specDefault ~= autoKey then
            cfg.warlockStone = nil
        end
    end

    return WARLOCK_STONE_DATA[autoKey], available
end

function sfui.buffs.data.CycleWarlockStone(delta)
    local curDef, available = sfui.buffs.data.GetSelectedWarlockStone()
    if not available or #available <= 1 then
        return nil
    end

    local curIdx = 1
    if curDef then
        for i = 1, #available do
            if available[i].key == curDef.key then
                curIdx = i
                break
            end
        end
    end

    local nextIdx = curIdx + (delta > 0 and 1 or -1)
    if nextIdx > #available then
        nextIdx = 1
    elseif nextIdx < 1 then
        nextIdx = #available
    end

    local chosen = available[nextIdx]
    if chosen then
        local autoKey = ResolvePreferredWarlockStoneKey()
        SfuiDB = SfuiDB or {}
        SfuiDB.buffReminders = SfuiDB.buffReminders or {}
        SfuiDB.buffReminders.warlockStone = {
            specDefault = autoKey,
            key = chosen.key,
        }
        if sfui.buffs.scan and sfui.buffs.scan.GetResults then
            local results = sfui.buffs.scan.GetResults()
            if results then
                for i = 1, #results do
                    local rec = results[i]
                    if rec and rec.entry and rec.entry.key == "weapon_stone" then
                        rec.icon = chosen.icon
                    end
                end
            end
        end
        if sfui.buffs.UpdateDisplay then
            sfui.buffs.UpdateDisplay()
        end
        if sfui.ring and sfui.ring.request_rebuild then
            sfui.ring.request_rebuild("specs")
        end
        return chosen
    end
    return nil
end

function sfui.buffs.data.GetWarlockStoneAction()
    local stoneDef = sfui.buffs.data.GetSelectedWarlockStone()
    if not stoneDef then
        return nil, nil, nil, nil, nil, nil, 0, nil, nil, nil
    end

    local createSpellName, createIcon, createID = GetHighestKnownWarlockStoneSpell(stoneDef)
    local bagItemID, bagCount, itemName, itemIcon = FindBestWarlockStoneInBags(stoneDef)
    if bagItemID then
        return "item", "item:" .. bagItemID, 16, itemIcon or createIcon or stoneDef.icon, stoneDef, bagItemID, bagCount or 1, itemName, createSpellName, createID
    end

    return "spell", createSpellName or createID, nil, createIcon or stoneDef.icon, stoneDef, nil, 0, nil, createSpellName, createID
end

local SACRIFICE_TARGETS = {
    succubus = {
        key = "succubus",
        label = "succubus",
        buffID = 18791,
        buffName = "Touch of Shadow",
        buffLowerName = "touch of shadow",
        summonSpellID = 712,
        summonFallbackName = "Summon Succubus",
        summonIcon = "Interface\\Icons\\Spell_Shadow_SummonSuccubus",
        activePetSpellID = 688,
        familyID = 17,
        familyNames = { succubus = true, incubus = true },
    },
    imp = {
        key = "imp",
        label = "imp",
        buffID = 18789,
        buffName = "Burning Wish",
        buffLowerName = "burning wish",
        summonSpellID = 688,
        summonFallbackName = "Summon Imp",
        summonIcon = "Interface\\Icons\\Spell_Shadow_SummonImp",
        activePetSpellID = 712,
        familyID = 23,
        familyNames = { imp = true },
    },
}

function sfui.buffs.data.GetDemonicSacrificeTarget()
    if playerClass ~= "WARLOCK" then
        return nil
    end
    if not sacTargetDirty then
        return cachedSacTarget
    end

    sacTargetDirty = false
    cachedSacTarget = nil

    if not IsSpellActuallyKnown(sfui.buffs.data.DEMONIC_PACT_TALENT_ID) then
        return nil
    end

    local hasImpTalent = IsAnySpellKnown(sfui.buffs.data.IMPROVED_IMP_TALENT_IDS)
    local hasSuccTalent = IsAnySpellKnown(sfui.buffs.data.IMPROVED_SUCCUBUS_TALENT_IDS)

    if hasImpTalent and not hasSuccTalent then
        cachedSacTarget = SACRIFICE_TARGETS.succubus
    elseif hasSuccTalent and not hasImpTalent then
        cachedSacTarget = SACRIFICE_TARGETS.imp
    end

    return cachedSacTarget
end

function sfui.buffs.data.IsActivePetSacrificeTarget(target)
    if not target then return false end
    if not (_G.UnitExists and _G.UnitExists("pet")) then return false end
    if _G.UnitIsDead and _G.UnitIsDead("pet") then return false end

    local familyName, familyID = nil, nil
    if _G.UnitCreatureFamily then
        familyName, familyID = _G.UnitCreatureFamily("pet")
    end
    if issecretvalue then
        if issecretvalue(familyName) then familyName = nil end
        if issecretvalue(familyID) then familyID = nil end
    end

    if familyID and familyID == target.familyID then
        return true
    end
    if type(familyName) == "string" and familyName ~= "" and target.familyNames[familyName:lower()] then
        return true
    end
    return false
end

-- Entry fields:
--   key: unique string identifier
--   name: display label for tooltips
--   type: "aura" | "stance" | "weapon_enchant" | "pet"
--   spellIDs: array of rank spell IDs to check
--   names: array of localized spell names to match active buffs
--   threshold: seconds remaining before warning (e.g. 300 for 5 min)
--   slot: 16 (MH) or 17 (OH) for weapon enchants
--   fallbackIcon: texture path if spell info lookup fails
--   isKnownCheck: custom function(entry) returning bool (optional)

local CLASS_BUFFS = {
    WARRIOR = {
        {
            key = "stance",
            name = "stance",
            type = "stance",
            spellIDs = { 2457, 71, 2458 }, -- Battle, Defensive, Berserker
            fallbackIcon = "Interface\\Icons\\Ability_Warrior_OffensiveStance",
        },
    },

    PALADIN = {
        {
            key = "aura",
            name = "paladin aura",
            type = "aura_group",
            -- Devotion, Retribution, Concentration, Shadow, Frost, Fire, Sanctity, Crusader
            spellIDs = {
                465, 10290, 643, 10291, 10292, 10293, 27149, -- Devotion
                7294, 10298, 10299, 10300, 10301, 27150,     -- Retribution
                19746,                                       -- Concentration
                19876, 19895, 19896, 27151,                  -- Shadow Res
                19888, 19897, 19898, 27152,                  -- Frost Res
                19891, 19899, 19900, 27153,                  -- Fire Res
                20218,                                       -- Sanctity
                32223,                                       -- Crusader
            },
            names = {
                "Devotion Aura", "Retribution Aura", "Concentration Aura",
                "Shadow Resistance Aura", "Frost Resistance Aura", "Fire Resistance Aura",
                "Sanctity Aura", "Crusader Aura"
            },
            fallbackIcon = "Interface\\Icons\\Spell_Holy_DevotionAura",
        },
        {
            key = "blessing",
            name = "blessing",
            type = "aura_group",
            -- Might, Wisdom, Kings, Sanctuary, Light, Salvation
            spellIDs = {
                19740, 19834, 19835, 19836, 19837, 19838, 25291, 27140, 25782, 25916, -- Might
                19742, 19850, 19852, 19853, 19854, 25290, 27142, 25894, 25918, 27143, -- Wisdom
                20217, 25898,                                                         -- Kings
                20911, 20912, 20913, 20914, 27168, 25899, 27169,                      -- Sanctuary
                19977, 19978, 19979, 27144, 25890, 27145,                             -- Light
                1038, 25895,                                                          -- Salvation
            },
            names = {
                "Blessing of Might", "Greater Blessing of Might",
                "Blessing of Wisdom", "Greater Blessing of Wisdom",
                "Blessing of Kings", "Greater Blessing of Kings",
                "Blessing of Sanctuary", "Greater Blessing of Sanctuary",
                "Blessing of Light", "Greater Blessing of Light",
                "Blessing of Salvation", "Greater Blessing of Salvation",
            },
            threshold = 60,
            fallbackIcon = "Interface\\Icons\\Spell_Holy_FistOfJustice",
        },
        {
            key = "righteous_fury",
            name = "righteous fury",
            type = "aura",
            spellIDs = { 25780 },
            names = { "Righteous Fury" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Holy_SealOfFury",
            isKnownCheck = function(entry)
                if not IsAnySpellKnown(entry.spellIDs) then
                    return false
                end
                return IsProtectionPaladin()
            end,
        },
    },

    HUNTER = {
        {
            key = "aspect",
            name = "aspect",
            type = "aura_group",
            spellIDs = {
                13165, 14318, 14319, 14320, 14321, 14322, 25296, 27044, -- Hawk
                13163,                                                  -- Monkey
                13159,                                                  -- Pack
                5118,                                                   -- Cheetah
                13161,                                                  -- Beast
                20043, 20190, 27045,                                    -- Wild
                34074,                                                  -- Viper
            },
            names = {
                "Aspect of the Hawk", "Aspect of the Monkey", "Aspect of the Pack",
                "Aspect of the Cheetah", "Aspect of the Beast", "Aspect of the Wild", "Aspect of the Viper"
            },
            fallbackIcon = "Interface\\Icons\\Spell_Nature_RavenForm",
        },
        {
            key = "pet",
            name = "pet missing",
            type = "pet",
            spellIDs = { 883, 83242, 83243, 83244, 83245 }, -- Call Pet 1-5
            fallbackIcon = "Interface\\Icons\\Ability_Hunter_Pet_Cat",
            isKnownCheck = function(entry)
                return sfui.buffs.pets and sfui.buffs.pets.GetAvailablePets and #sfui.buffs.pets.GetAvailablePets() > 0
            end,
        },
        {
            key = "trueshot_aura",
            name = "trueshot aura",
            type = "aura",
            spellIDs = { 19506, 20905, 20906, 27066 },
            names = { "Trueshot Aura" },
            fallbackIcon = "Interface\\Icons\\Ability_TrueShot",
        },
    },

    ROGUE = {
        {
            key = "poison_mh",
            name = "main hand poison",
            type = "weapon_enchant",
            slot = 16,
            threshold = 300,
            spellIDs = { 2842 }, -- Poisons skill
            fallbackIcon = "Interface\\Icons\\Trade_BrewPoison",
        },
        {
            key = "poison_oh",
            name = "off hand poison",
            type = "weapon_enchant",
            slot = 17,
            threshold = 300,
            spellIDs = { 2842 }, -- Poisons skill
            fallbackIcon = "Interface\\Icons\\Trade_BrewPoison",
        },
    },

    PRIEST = {
        {
            key = "inner_fire",
            name = "inner fire",
            type = "aura",
            spellIDs = { 588, 7128, 602, 1006, 10951, 10952, 25431 },
            names = { "Inner Fire" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Holy_InnerFire",
        },
        {
            key = "fortitude",
            name = "power word: fortitude",
            type = "aura",
            partyBuff = true,
            castSpellIDs = { 1243, 1244, 1245, 2791, 10937, 10938, 25389 },
            spellIDs = { 1243, 1244, 1245, 2791, 10937, 10938, 25389, 21562, 21564, 25392 },
            names = { "Power Word: Fortitude", "Prayer of Fortitude" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Holy_WordFortitude",
        },
        {
            key = "shadowform",
            name = "shadowform",
            type = "aura",
            spellIDs = { 15473 },
            names = { "Shadowform" },
            fallbackIcon = "Interface\\Icons\\Spell_Shadow_Shadowform",
        },
        {
            key = "divine_spirit",
            name = "divine spirit",
            type = "aura",
            partyBuff = true,
            partyManaOnly = true,
            castSpellIDs = { 14752, 14818, 14819, 27841, 25312 },
            spellIDs = { 14752, 14818, 14819, 27841, 25312, 32999, 27681, 32998 },
            names = { "Divine Spirit", "Prayer of Spirit" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Holy_DivineSpirit",
        },
        {
            key = "shadow_protection",
            name = "shadow protection",
            type = "aura",
            partyBuff = true,
            castSpellIDs = { 976, 10957, 10958, 25433 },
            spellIDs = { 976, 10957, 10958, 25433, 27683, 39374 },
            names = { "Shadow Protection", "Prayer of Shadow Protection" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Shadow_AntiShadow",
            isDefaultDisabled = true,
        },
    },

    SHAMAN = {
        {
            key = "shield",
            name = "shaman shield",
            type = "aura_group",
            spellIDs = {
                324, 325, 905, 945, 8134, 10431, 10432, 25469, 25472, -- Lightning Shield
                24398, 33736, 33737, 52127, 408510,                   -- Water Shield
            },
            names = { "Lightning Shield", "Water Shield" },
            threshold = 60,
            fallbackIcon = "Interface\\Icons\\Spell_Nature_LightningShield",
        },
        {
            key = "weapon_mh",
            name = "main hand weapon imbue",
            type = "weapon_enchant",
            slot = 16,
            enchantFilter = "imbue",
            threshold = 300,
            spellIDs = {
                -- Rockbiter Weapon (Ranks 1 - 9)
                8017, 8018, 8019, 10399, 16314, 16315, 16316, 25479, 25485,
                -- Flametongue Weapon (Ranks 1 - 10 + Retail)
                8024, 8027, 8030, 16339, 16341, 16342, 25489, 58785, 58789, 58790, 318038,
                -- Frostbrand Weapon (Ranks 1 - 9 + Retail)
                8033, 8038, 10459, 16355, 16356, 25500, 58794, 58795, 58796, 196834,
                -- Windfury Weapon (Ranks 1 - 8 + Retail)
                8232, 8235, 10486, 16362, 25505, 58801, 58803, 58804, 33757,
                -- Earthliving Weapon (Ranks 1 - 6 + Retail)
                51730, 51988, 51991, 51992, 51993, 51994, 382021,
            },
            names = {
                "Rockbiter Weapon", "Flametongue Weapon", "Frostbrand Weapon", "Windfury Weapon", "Earthliving Weapon"
            },
            fallbackIcon = "Interface\\Icons\\Spell_Nature_RockBiter",
            isKnownCheck = function(entry)
                if playerClass == "SHAMAN" and (sfui.isCamelot or sfui.isClassic) then
                    return true
                end
                return IsAnySpellKnown(entry.spellIDs)
            end,
        },
        {
            key = "weapon_oh",
            name = "off hand weapon imbue",
            type = "weapon_enchant",
            slot = 17,
            enchantFilter = "imbue",
            threshold = 300,
            spellIDs = {
                -- Rockbiter Weapon (Ranks 1 - 9)
                8017, 8018, 8019, 10399, 16314, 16315, 16316, 25479, 25485,
                -- Flametongue Weapon (Ranks 1 - 10 + Retail)
                8024, 8027, 8030, 16339, 16341, 16342, 25489, 58785, 58789, 58790, 318038,
                -- Frostbrand Weapon (Ranks 1 - 9 + Retail)
                8033, 8038, 10459, 16355, 16356, 25500, 58794, 58795, 58796, 196834,
                -- Windfury Weapon (Ranks 1 - 8 + Retail)
                8232, 8235, 10486, 16362, 25505, 58801, 58803, 58804, 33757,
                -- Earthliving Weapon (Ranks 1 - 6 + Retail)
                51730, 51988, 51991, 51992, 51993, 51994, 382021,
            },
            names = {
                "Rockbiter Weapon", "Flametongue Weapon", "Frostbrand Weapon", "Windfury Weapon", "Earthliving Weapon"
            },
            fallbackIcon = "Interface\\Icons\\Spell_Nature_RockBiter",
            isKnownCheck = function(entry)
                if sfui.isCamelot or sfui.isClassic then
                    return false
                end
                return IsAnySpellKnown(entry.spellIDs)
            end,
        },
    },

    MAGE = {
        {
            key = "armor",
            name = "mage armor",
            type = "aura_group",
            spellIDs = {
                168, 7300, 7301, 7320, 10219, 10220, -- Frost/Ice Armor
                6117, 22782, 22783, 27125,           -- Mage Armor
                30482,                               -- Molten Armor
            },
            names = { "Frost Armor", "Ice Armor", "Mage Armor", "Molten Armor" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Frost_FrostArmor02",
        },
        {
            key = "intellect",
            name = "arcane intellect",
            type = "aura",
            partyBuff = true,
            partyManaOnly = true,
            castSpellIDs = { 1459, 1460, 1461, 10156, 10157, 27126 },
            spellIDs = { 1459, 1460, 1461, 10156, 10157, 27126, 23028, 27127 },
            names = { "Arcane Intellect", "Arcane Brilliance" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Holy_MagicalSentry",
        },
    },

    WARLOCK = {
        {
            key = "armor",
            name = "warlock armor",
            type = "aura_group",
            spellIDs = {
                687, 696, 706, 1086, 11733, 11734, 11735, 27260, -- Demon Skin / Demon Armor
                28176, 28189,                                    -- Fel Armor
            },
            names = { "Demon Skin", "Demon Armor", "Fel Armor" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Shadow_RagingScream",
        },
        {
            key = "pet",
            name = "pet missing",
            type = "pet",
            spellIDs = { 688, 697, 712, 691, 30146 }, -- Summon Imp, Voidwalker, Succubus, Felhunter, Felguard
            fallbackIcon = "Interface\\Icons\\Spell_Shadow_SummonImp",
            isKnownCheck = function(entry)
                return sfui.buffs.pets and sfui.buffs.pets.GetAvailablePets and #sfui.buffs.pets.GetAvailablePets() > 0
            end,
        },
        {
            key = "demonic_sacrifice",
            name = "demonic sacrifice",
            type = "aura",
            castSpellIDs = { 18788 },
            castFallbackName = "Demonic Sacrifice",
            spellIDs = { 18789, 18790, 18791, 18792 }, -- Burning Wish, Fel Stamina, Touch of Shadow, Fel Energy
            names = { "Burning Wish", "Fel Stamina", "Touch of Shadow", "Fel Energy" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Shadow_PsychicScream",
            isKnownCheck = function()
                return IsSpellActuallyKnown(18788)
            end,
        },
        {
            key = "soul_link",
            name = "soul link",
            type = "aura",
            spellIDs = { 19028 },
            names = { "Soul Link" },
            fallbackIcon = "Interface\\Icons\\Spell_Shadow_SoulLeech_3",
        },
        {
            key = "weapon_stone",
            name = "firestone / spellstone",
            type = "weapon_enchant",
            slot = 16,
            enchantFilter = "imbue",
            spellIDs = {
                6366, 17951, 17952, 17953, -- Create Firestone
                2362, 17727, 17728,        -- Create Spellstone
            },
            names = { "Firestone", "Spellstone" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\INV_Misc_Gem_Bloodstone_02",
            isKnownCheck = function(entry)
                if not (sfui.isCamelot or sfui.isClassic) then
                    return false
                end
                return IsAnySpellKnown(entry.spellIDs)
            end,
        },
    },

    DRUID = {
        {
            key = "mark_of_the_wild",
            name = "mark of the wild",
            type = "aura",
            partyBuff = true,
            castSpellIDs = { 1126, 5232, 6756, 5234, 8907, 9884, 9885, 26990 },
            spellIDs = { 1126, 5232, 6756, 5234, 8907, 9884, 9885, 26990, 21849, 21850, 26991 },
            names = { "Mark of the Wild", "Gift of the Wild" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Nature_Regeneration",
        },
        {
            key = "thorns",
            name = "thorns",
            type = "aura",
            spellIDs = { 467, 782, 1075, 8914, 9756, 9910, 26992 },
            names = { "Thorns" },
            threshold = 300,
            fallbackIcon = "Interface\\Icons\\Spell_Nature_Thorns",
        },
        {
            key = "omen_of_clarity",
            name = "omen of clarity",
            type = "aura",
            spellIDs = { 16864 },
            names = { "Omen of Clarity" },
            threshold = 60,
            fallbackIcon = "Interface\\Icons\\Spell_Nature_CrystalBall",
        },
    },
}

sfui.buffs.data.CLASS_BUFFS = CLASS_BUFFS

local function IsTrackingLearned(spellID, spellName)
    if IsSpellActuallyKnown(spellID) then
        return true
    end
    local targetLower = spellName and string.lower(spellName)
    local cMinimap = _G.C_Minimap
    if cMinimap and cMinimap.GetNumTrackingTypes and cMinimap.GetTrackingInfo then
        local count = cMinimap.GetNumTrackingTypes() or 0
        for i = 1, count do
            local info = cMinimap.GetTrackingInfo(i)
            if info then
                if spellID and info.spellID and info.spellID == spellID then
                    return true
                end
                if targetLower and info.name and string.lower(info.name) == targetLower then
                    return true
                end
            end
        end
    elseif _G.GetNumTrackingTypes and _G.GetTrackingInfo then
        local count = _G.GetNumTrackingTypes() or 0
        for i = 1, count do
            local tName = _G.GetTrackingInfo(i)
            if targetLower and tName and string.lower(tName) == targetLower then
                return true
            end
        end
    end
    return false
end
sfui.buffs.data.IsTrackingLearned = IsTrackingLearned

local TRACKING_SPELLS = {
    minerals = {
        key = "tracking_minerals",
        name = "find minerals",
        displayName = "minerals",
        type = "tracking",
        spellIDs = { 2580 },
        names = { "Find Minerals" },
        fallbackIcon = "Interface\\Icons\\Spell_Nature_Earthquake",
        isTracking = true,
        isKnownCheck = function()
            return IsTrackingLearned(2580, "Find Minerals")
        end,
    },
    herbs = {
        key = "tracking_herbs",
        name = "find herbs",
        displayName = "herbs",
        type = "tracking",
        spellIDs = { 2383 },
        names = { "Find Herbs" },
        fallbackIcon = "Interface\\Icons\\Spell_Nature_NatureTouchGrow",
        isTracking = true,
        isKnownCheck = function()
            return IsTrackingLearned(2383, "Find Herbs")
        end,
    },
}
sfui.buffs.data.TRACKING_SPELLS = TRACKING_SPELLS

function sfui.buffs.data.GetActiveTrackingEntries()
    local cfg = SfuiDB and SfuiDB.buffReminders
    local entries = {}
    local trackMin = not cfg or (cfg.trackMinerals ~= false)
    local trackHerb = not cfg or (cfg.trackHerbs ~= false)

    if trackMin and IsTrackingLearned(2580, "Find Minerals") then
        entries[#entries + 1] = TRACKING_SPELLS.minerals
    end
    if trackHerb and IsTrackingLearned(2383, "Find Herbs") then
        entries[#entries + 1] = TRACKING_SPELLS.herbs
    end
    return entries
end

--- Returns the buff entries configured for the active player's class
--- @return table
function sfui.buffs.data.GetClassEntries()
    return CLASS_BUFFS[playerClass] or {}
end

--- Returns combined list of class buffs, enabled consumables, and tracking spells
--- @return table
function sfui.buffs.data.GetAllEntries()
    local result = {}
    local classList = CLASS_BUFFS[playerClass] or {}
    for i = 1, #classList do
        result[#result + 1] = classList[i]
    end

    if sfui.buffs.consumables and sfui.buffs.consumables.GetActiveConsumableEntries then
        local consumablesList = sfui.buffs.consumables.GetActiveConsumableEntries()
        for i = 1, #consumablesList do
            result[#result + 1] = consumablesList[i]
        end
    end

    local trackingList = sfui.buffs.data.GetActiveTrackingEntries()
    for i = 1, #trackingList do
        result[#result + 1] = trackingList[i]
    end

    return result
end

--- Returns whether a reminder entry is disabled via user DB or default flag
--- @param entry table
--- @param disabledBuffs table|nil
--- @return boolean
function sfui.buffs.data.IsEntryDisabled(entry, disabledBuffs)
    if not entry then return true end
    if disabledBuffs and disabledBuffs[entry.key] ~= nil then
        return disabledBuffs[entry.key] == true
    end
    return entry.isDefaultDisabled == true
end

--- Returns whether the current player class has party buff reminders
--- @return boolean
function sfui.buffs.data.ClassHasPartyBuffs()
    if playerClass == "PALADIN" then
        return true
    end
    local classList = CLASS_BUFFS[playerClass]
    if classList then
        for i = 1, #classList do
            if classList[i].partyBuff then
                return true
            end
        end
    end
    return false
end

-- ─────────────────────────────────────────────────────────────
--  REMINDER PROVIDER REGISTRATIONS (CLASS / SPELL / PET / LURE)
-- ─────────────────────────────────────────────────────────────
local P = sfui.buffs.providers
if P and P.Register then
    local string_format = string.format

    local function PopulateStandardSpellTooltip(tip, rec, subtitle, isTestMode)
        P.AddStatusHeader(tip, rec)
        if subtitle then
            tip:AddLine(subtitle, 0.6, 0.6, 0.6)
        end
        local castSpell = GetBestCastSpell(rec and rec.entry, rec and rec.activeEnchant)
        P.AddClickPrompt(tip, "cast", castSpell and castSpell:lower(), isTestMode)
    end

    P.Register("aura", {
        scanType = "aura",
        populateTooltip = function(tip, rec, _, isTestMode)
            PopulateStandardSpellTooltip(tip, rec, nil, isTestMode)
        end,
    })

    P.Register("stance", {
        scanType = "stance",
        populateTooltip = function(tip, rec, _, isTestMode)
            PopulateStandardSpellTooltip(tip, rec, "activate your combat stance", isTestMode)
        end,
    })

    P.Register("weapon_enchant", {
        scanType = "weapon_enchant",
        populateTooltip = function(tip, rec, _, isTestMode)
            PopulateStandardSpellTooltip(tip, rec, "apply weapon temporary enchant / poison", isTestMode)
        end,
    })

    P.Register("tracking", {
        scanType = "tracking",
        populateTooltip = function(tip, rec, _, isTestMode)
            PopulateStandardSpellTooltip(tip, rec, "activate resource tracking", isTestMode)
        end,
    })

    P.Register("fishing_lure", {
        scanType = "weapon_enchant",
        resolveAction = function()
            local skillRank = (sfui.fishing and sfui.fishing.GetSkill and sfui.fishing.GetSkill()) or 0
            local bestLure = sfui.fishing_data and sfui.fishing_data.FindBestLureInBags and
            sfui.fishing_data.FindBestLureInBags(skillRank)
            if bestLure and bestLure.itemID then
                return "item", "item:" .. bestLure.itemID, 16, nil
            end
            return nil
        end,
        populateTooltip = function(tip, rec)
            P.AddStatusHeader(tip, rec)
            local skillRank = (sfui.fishing and sfui.fishing.GetSkill and sfui.fishing.GetSkill()) or 0
            local bestLure = sfui.fishing_data and sfui.fishing_data.FindBestLureInBags and
            sfui.fishing_data.FindBestLureInBags(skillRank)
            if bestLure then
                local lureName = (bestLure.name or "lure"):lower()
                tip:AddLine(
                string_format("best lure: |cff00ffff%s|r (+%d skill, %d in bags)", lureName, bestLure.bonus or 0,
                    bestLure.count or 1), 0.8, 0.8, 0.8)
                if _G.InCombatLockdown and _G.InCombatLockdown() then
                    tip:AddLine("|cff888888[combat locked]|r", 0.6, 0.6, 0.6)
                else
                    tip:AddLine("|cff55ff55[click to apply lure]|r", 0.3, 1, 0.3)
                end
            else
                tip:AddLine("|cffff5555no compatible lures in bags|r", 0.9, 0.4, 0.4)
            end
        end,
    })

    P.Register("shaman_imbue", {
        scanType = "weapon_enchant",
        resolveScanIcon = function(entry, icon)
            local slot = (entry and entry.slot) or 16
            local _, imbIcon = sfui.buffs.data.GetBestShamanImbue(slot)
            return (P.IsValidTexture(imbIcon) and imbIcon) or (P.IsValidTexture(icon) and icon) or nil
        end,
        resolveVisual = function(rec)
            local slot = (rec.entry and rec.entry.slot) or 16
            local _, imbIcon = sfui.buffs.data.GetBestShamanImbue(slot, rec.activeEnchant)
            local tex = (P.IsValidTexture(imbIcon) and imbIcon)
                or (P.IsValidTexture(rec.icon) and rec.icon)
                or P.QUESTION_MARK_ICON
            return tex, P.DefaultCountText(rec)
        end,
        cycle = function(rec, delta)
            local slot = (rec.entry and rec.entry.slot) or 16
            return sfui.buffs.data.CycleShamanImbue(slot, delta) ~= nil
        end,
        populateTooltip = function(tip, rec, _, isTestMode)
            P.AddStatusHeader(tip, rec)
            tip:AddLine("apply weapon temporary enchant / poison", 0.6, 0.6, 0.6)
            local slot = (rec.entry and rec.entry.slot) or 16
            local castSpell = sfui.buffs.data.GetBestShamanImbue(slot, rec.activeEnchant)
            P.AddClickPrompt(tip, "cast", castSpell and castSpell:lower(), isTestMode)
            local allImbues = sfui.buffs.data.GetAvailableShamanImbues()
            P.AddSpellChoiceList(tip, "scroll wheel to select weapon imbue:", allImbues, "spellName", castSpell)
        end,
    })

    P.Register("shaman_shield", {
        scanType = "aura",
        resolveScanIcon = function(_, icon)
            local _, shieldIcon = sfui.buffs.data.GetBestShamanShield()
            return (P.IsValidTexture(shieldIcon) and shieldIcon) or (P.IsValidTexture(icon) and icon) or nil
        end,
        resolveVisual = function(rec)
            local _, shieldIcon = sfui.buffs.data.GetBestShamanShield()
            local tex = (P.IsValidTexture(shieldIcon) and shieldIcon)
                or (P.IsValidTexture(rec.icon) and rec.icon)
                or P.QUESTION_MARK_ICON
            return tex, P.DefaultCountText(rec)
        end,
        cycle = function(_, delta)
            return sfui.buffs.data.CycleShamanShield(delta) ~= nil
        end,
        populateTooltip = function(tip, rec, _, isTestMode)
            P.AddStatusHeader(tip, rec)
            local castSpell = sfui.buffs.data.GetBestShamanShield()
            P.AddClickPrompt(tip, "cast", castSpell and castSpell:lower(), isTestMode)
            local allShields = sfui.buffs.data.GetAvailableShamanShields()
            P.AddSpellChoiceList(tip, "scroll wheel to select shield:", allShields, "spellName", castSpell)
        end,
    })

    P.Register("pet", {
        scanType = "pet",
        resolveScanIcon = function(_, icon)
            local selectedPet = sfui.buffs.pets.GetSelectedPet()
            local petIcon = selectedPet and selectedPet.icon
            return (P.IsValidTexture(petIcon) and petIcon) or (P.IsValidTexture(icon) and icon) or nil
        end,
        resolveVisual = function(rec)
            local selectedPet = sfui.buffs.pets.GetSelectedPet()
            local petIcon = selectedPet and selectedPet.icon
            local tex = (P.IsValidTexture(petIcon) and petIcon)
                or (P.IsValidTexture(rec.icon) and rec.icon)
                or P.QUESTION_MARK_ICON
            return tex, P.DefaultCountText(rec)
        end,
        cycle = function(_, delta)
            return sfui.buffs.pets.CyclePet(delta) ~= nil
        end,
        populateTooltip = function(tip, rec, _, isTestMode)
            local selectedPet, allPets = sfui.buffs.pets.GetSelectedPet()
            if selectedPet then
                P.AddStatusHeader(tip, rec, selectedPet.displayName)
                tip:AddLine("summon your active pet", 0.6, 0.6, 0.6)
                local castLabel = (selectedPet.cleanName or selectedPet.displayName or selectedPet.spellName:gsub("^[Ss][Uu][Mm][Mm][Oo][Nn]%s+", ""))
                :lower()
                P.AddClickPrompt(tip, "summon", castLabel, isTestMode)
                P.AddSpellChoiceList(tip, "scroll wheel to select pet:", allPets, "id", selectedPet.id)
            else
                PopulateStandardSpellTooltip(tip, rec, "summon your active pet", isTestMode)
            end
        end,
    })

    local function RegisterPaladinChoiceProvider(id, getSelectedFn, cycleFn, scrollPrompt)
        P.Register(id, {
            scanType = "aura",
            resolveScanIcon = function(_, icon)
                local selected = getSelectedFn()
                local selIcon = selected and selected.icon
                return (P.IsValidTexture(selIcon) and selIcon) or (P.IsValidTexture(icon) and icon) or nil
            end,
            resolveVisual = function(rec)
                local selected = getSelectedFn()
                local selIcon = selected and selected.icon
                local tex = (P.IsValidTexture(selIcon) and selIcon)
                    or (P.IsValidTexture(rec.icon) and rec.icon)
                    or P.QUESTION_MARK_ICON
                return tex, P.DefaultCountText(rec)
            end,
            cycle = function(_, delta, btn)
                local chosen = cycleFn(delta)
                if chosen and btn then
                    btn._needsScanOnLeave = true
                end
                return chosen ~= nil
            end,
            populateTooltip = function(tip, rec, _, isTestMode)
                local selectedChoice, allChoices = getSelectedFn()
                if selectedChoice then
                    local label = selectedChoice.displayName or (rec.entry and rec.entry.name) or "buff"
                    P.AddStatusHeader(tip, rec, label)
                    P.AddClickPrompt(tip, "cast", label, isTestMode)
                    P.AddSpellChoiceList(tip, scrollPrompt, allChoices, "key", selectedChoice.key)
                else
                    PopulateStandardSpellTooltip(tip, rec, nil, isTestMode)
                end
            end,
        })
    end

    RegisterPaladinChoiceProvider(
        "paladin_aura",
        sfui.buffs.paladin.GetSelectedAura,
        sfui.buffs.paladin.CycleAura,
        "scroll wheel to select aura:"
    )
    RegisterPaladinChoiceProvider(
        "paladin_blessing",
        sfui.buffs.paladin.GetSelectedBlessing,
        sfui.buffs.paladin.CycleBlessing,
        "scroll wheel to select blessing:"
    )

    P.Register("demonic_sacrifice", {
        scanType = "aura",
        resolveScanIcon = function(entry, icon)
            if P.IsValidTexture(icon) then
                return icon
            end
            local _, castIcon = GetBestCastSpell(entry)
            return (P.IsValidTexture(castIcon) and castIcon) or nil
        end,
        resolveVisual = function(rec)
            local icon = rec and rec.icon
            if rec and rec.isMissing then
                local _, castIcon = GetBestCastSpell(rec.entry)
                if P.IsValidTexture(castIcon) then
                    icon = castIcon
                end
            end
            local tex = (P.IsValidTexture(icon) and icon) or P.QUESTION_MARK_ICON
            return tex, P.DefaultCountText(rec)
        end,
        resolveAction = function(rec)
            local entry = rec and rec.entry
            if not entry then return nil end
            local castSpell, _, castSpellID = GetBestCastSpell(entry, rec.activeEnchant)
            if castSpellID == 688 or castSpellID == 712 then
                return "spell", castSpellID, nil, nil
            end
            local spellToCast = castSpell or castSpellID
            if spellToCast then
                return "spell", spellToCast, nil, "player"
            end
            return nil
        end,
        populateTooltip = function(tip, rec, _, isTestMode)
            local target = sfui.buffs.data.GetDemonicSacrificeTarget and sfui.buffs.data.GetDemonicSacrificeTarget()
            if target then
                P.AddStatusHeader(tip, rec, "demonic sacrifice (" .. target.label .. ")")
                local readyToSac = sfui.buffs.data.IsActivePetSacrificeTarget and
                sfui.buffs.data.IsActivePetSacrificeTarget(target)
                if readyToSac then
                    tip:AddLine("sacrifice " .. target.label .. " for " .. target.buffLowerName, 0.6, 0.6, 0.6)
                else
                    tip:AddLine("summon " .. target.label .. " first to sacrifice for " .. target.buffLowerName, 0.6, 0.6,
                        0.6)
                end
                local castSpell = GetBestCastSpell(rec and rec.entry, rec and rec.activeEnchant)
                P.AddClickPrompt(tip, "cast", castSpell and castSpell:lower(), isTestMode)
            else
                PopulateStandardSpellTooltip(tip, rec, nil, isTestMode)
            end
        end,
    })

    P.Register("warlock_stone", {
        scanType = "weapon_enchant",
        resolveScanIcon = function(_, icon)
            local _, _, _, actionIcon = sfui.buffs.data.GetWarlockStoneAction()
            return (P.IsValidTexture(actionIcon) and actionIcon) or (P.IsValidTexture(icon) and icon) or nil
        end,
        resolveVisual = function(rec)
            local _, _, _, actionIcon, stoneDef, _, bagCount = sfui.buffs.data.GetWarlockStoneAction()
            local icon = (P.IsValidTexture(actionIcon) and actionIcon)
                or (rec and rec.icon)
                or (stoneDef and stoneDef.icon)
                or P.QUESTION_MARK_ICON
            local tex = (P.IsValidTexture(icon) and icon) or P.QUESTION_MARK_ICON
            local countText = (bagCount and bagCount > 1 and tostring(bagCount)) or P.DefaultCountText(rec)
            return tex, countText
        end,
        resolveAction = function()
            local actionType, actionVal, targetSlot = sfui.buffs.data.GetWarlockStoneAction()
            if actionType and actionVal then
                return actionType, actionVal, targetSlot, nil
            end
            return nil
        end,
        cycle = function(_, delta)
            return sfui.buffs.data.CycleWarlockStone(delta) ~= nil
        end,
        populateTooltip = function(tip, rec, _, isTestMode)
            local actionType, _, _, _, stoneDef, bagItemID, bagCount, itemName, createSpellName = sfui.buffs.data.GetWarlockStoneAction()
            local label = (stoneDef and stoneDef.displayName) or (rec.entry and rec.entry.name) or "weapon stone"
            P.AddStatusHeader(tip, rec, label)
            if actionType == "item" and bagItemID then
                local qtyLabel = (bagCount and bagCount > 1) and (" (" .. bagCount .. " in bags)") or " (in bags)"
                tip:AddLine("apply " .. ((itemName or label):lower()) .. qtyLabel, 0.6, 0.6, 0.6)
                P.AddClickPrompt(tip, "apply", (itemName or label):lower(), isTestMode)
            else
                tip:AddLine("conjure " .. label .. " (none in bags)", 0.6, 0.6, 0.6)
                P.AddClickPrompt(tip, "cast", (createSpellName or label):lower(), isTestMode)
            end
            local allStones = sfui.buffs.data.GetAvailableWarlockStones()
            if allStones and #allStones > 1 and stoneDef then
                P.AddSpellChoiceList(tip, "scroll wheel to select stone:", allStones, "key", stoneDef.key)
            end
        end,
    })
end
