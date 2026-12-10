sfui = sfui or {}
sfui.character = sfui.character or {}
sfui.character.trainer = sfui.character.trainer or {}

local trainerModule = sfui.character.trainer

-- Guard: Camelot / Forever and Classic Era
if not (sfui.isCamelot or sfui.isEra) then
    return
end

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/character/trainer.lua
--  Class Trainer Spells (CharacterFrame Swap Drawer + Embedded Spellbook Tab)
--
--  Surfaces:
--    1. CharacterFrame: SfuiTrainerPanel companion drawer (swaps with SfuiCharacterInfoPanel)
--    2. Forever Spellbook (PlayerSpellsFrame.SpellBookFrame): native square category tab
--       next to specialization tabs + embedded two-page parchment trainer view
--    3. Classic Era fallback: header toggle button on SpellBookFrame / PlayerTalentFrame
--
--  Data pipeline:
--    - Live C_SpellBook FutureSpell + GetSpellBookItemLevelLearned scan
--    - C_SpellBook.GetCurrentLevelSpells(1..maxLevel) enrichment
--    - Passive class-trainer cost & rank snapshot on TRAINER_SHOW / TRAINER_UPDATE
-- ══════════════════════════════════════════════════════════════════════════════

local _G = _G
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local InCombatLockdown = _G.InCombatLockdown
local hooksecurefunc = _G.hooksecurefunc
local UnitLevel = _G.UnitLevel
local UnitClass = _G.UnitClass
local UnitRace = _G.UnitRace
local UnitFactionGroup = _G.UnitFactionGroup
local GetMoney = _G.GetMoney
local IsShiftKeyDown = _G.IsShiftKeyDown
local C_SpellBook = _G.C_SpellBook
local C_Spell = _G.C_Spell
local C_Trainer = _G.C_Trainer
local C_Timer = _G.C_Timer
local Enum = _G.Enum or {}

local math_max = math.max
local math_min = math.min
local math_ceil = math.ceil
local math_floor = math.floor
local string_format = string.format
local string_lower = string.lower
local string_match = string.match
local string_find = string.find
local table_insert = table.insert
local table_sort = table.sort
local tonumber = _G.tonumber
local tostring = _G.tostring
local ipairs = _G.ipairs
local pairs = _G.pairs
local wipe = sfui.safety.wipe
local SafeLower = sfui.safety.safe_lower

local common = sfui.common
local issecretvalue = sfui.common.issecretvalue

-- ─────────────────────────────────────────────────────────────────────────────
--  Constants
-- ─────────────────────────────────────────────────────────────────────────────

local PANEL_WIDTH = 290
local PANEL_HEIGHT = 420
local DEBOUNCE_KEY = "sfui_trainer_panel_refresh"
local MONEY_DEBOUNCE_KEY = "sfui_trainer_money_refresh"
local DEBOUNCE_DELAY = 0.2
local TRAINER_SCAN_DEBOUNCE_KEY = "sfui_trainer_npc_scan"
local TRAINER_SCAN_DELAY = 0.15

local BOOK_ICON = "Interface\\Icons\\INV_Misc_Book_09"
local BANK_PLAYER = (Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player ~= nil and Enum.SpellBookSpellBank.Player) or
0
local ITEM_TYPE_SPELL = (Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or 1
local ITEM_TYPE_FUTURE = (Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell) or 2
local ITEM_TYPE_FLYOUT = (Enum.SpellBookItemType and Enum.SpellBookItemType.Flyout) or 4
local SKILL_LINE_GENERAL = (Enum.SpellBookSkillLineIndex and Enum.SpellBookSkillLineIndex.General) or 1
local TRAINER_TYPE_GENERAL = (Enum.TrainerType and Enum.TrainerType.General ~= nil and Enum.TrainerType.General) or 0

local COLORS = {
    READY = { 0.3, 1.0, 0.3 },
    WHITE = { 1.0, 1.0, 1.0 },
    UPCOMING = { 0.85, 0.85, 0.88 },
    DIM = { 0.65, 0.65, 0.68 },
    RED = { 1.0, 0.4, 0.4 },
    GOLD = { 1.0, 0.82, 0.2 },
    ACCENT_FALLBACK = { 0.4, 0.8, 1.0 },
}
local EMPTY_PALETTE = {}

local FILTER_KEYS = { "ready", "upcoming", "all" }

-- ─────────────────────────────────────────────────────────────────────────────
--  State
-- ─────────────────────────────────────────────────────────────────────────────

trainerModule._internal = trainerModule._internal or {}
local I = trainerModule._internal
local S = {
    panelFrame                  = nil,
    charToggleBtn               = nil,
    eraSpellBookBtn             = nil,
    eraTalentBtn                = nil,
    sbTabBtn                    = nil,
    sbPageFrame                 = nil,
    isSpellBookTrainerTabActive = false,
    maskedNativeTabID           = nil,
    maskedNativeTabRef          = nil,
    spellBookCurrentPage        = 1,
    spellBookMaxPages           = 1,
    inCombat                    = false,
    activeHostKind              = nil,
    activeHostFrame             = nil,
    preferredHost               = "char",
    filterMode                  = "all",
    activeSpecFilter            = nil,
    drawerSearchText            = "",
    sbSearchText                = "",
    playerSpellsHooked          = false,
    eraSpellBookHooked          = false,
    eraTalentHooked             = false,
    catalogDirty                = true,
}
I.state = S

local function UpdateSpellBookTabVisual(...)
    if I.UpdateSpellBookTabVisual then return I.UpdateSpellBookTabVisual(...) end
end
local function RenderSpellBookTrainerPage(...)
    if I.RenderSpellBookTrainerPage then return I.RenderSpellBookTrainerPage(...) end
end
local function SetSpellBookTrainerTabActive(...)
    if I.SetSpellBookTrainerTabActive then return I.SetSpellBookTrainerTabActive(...) end
end

-- Reusable data buffers (zero table churn across refreshes)
local scratch = {
    knownSpellIDs = {},
    knownNames = {},
    knownMaxRank = {},
    knownExactKey = {},
    knownPassiveTalents = {},
    seenSpellIDs = {},
    seenExactKeys = {},
    seenRank1OrUnranked = {},
    nameCategoryMap = {},
    hasRank1Trainable = {},
    requestedSpellLoads = {},
    futureTemp = {},
    futureByExactKey = {},
    futureByLowerName = {},
    categorySeen = {},
    classSpecSet = {},
    classAllLinesSet = {},
    trainerSeenKeys = {},
    trainerSeenSpecs = {},
}

local entryPool = sfui.pool.create_table_pool(300)
local activePoolEntries = {}

local catalogEntries = {}
local drawerFilteredEntries = {}
local sbFilteredEntries = {}
local categoryList = {}

local function AcquireEntry()
    local e = entryPool:Acquire()
    activePoolEntries[#activePoolEntries + 1] = e
    return e
end

local summary = {
    className = "class",
    classFile = "WARRIOR",
    playerLevel = 1,
    readyCount = 0,
    upcomingCount = 0,
    totalCount = 0,
    readyCost = 0,
    readyMissingCosts = 0,
    upcomingCost = 0,
    nextLevel = nil,
}

local function IsInCombat()
    return S.inCombat or (InCombatLockdown and InCombatLockdown())
end

local function ParseRank(subtext)
    if not subtext or issecretvalue(subtext) or type(subtext) ~= "string" or subtext == "" then
        return 0
    end
    local r = string_match(subtext, "(%d+)")
    return r and tonumber(r) or 0
end

local function FormatCompactSubtext(subtext, isPassive)
    if subtext and not issecretvalue(subtext) and subtext ~= "" then
        local r = ParseRank(subtext)
        if r > 0 then
            return string_format("r%d", r)
        end
        return string_lower(subtext)
    end
    if isPassive then
        return "passive"
    end
    return nil
end

local function FormatMoney(copper)
    if not copper or copper <= 0 then return nil end
    return common.SafeGetCoinTextureString(copper)
end

local function RequestSpellLoadOnce(spellID)
    if not spellID or issecretvalue(spellID) or scratch.requestedSpellLoads[spellID] then
        return
    end
    scratch.requestedSpellLoads[spellID] = true
    if common and common.request_spell_load then
        common.request_spell_load(spellID)
    elseif C_Spell and C_Spell.RequestLoadSpellData then
        C_Spell.RequestLoadSpellData(spellID)
    end
end

local function GetSpellNameSafe(spellID)
    if not spellID then return nil end
    local n = common.get_spell_name(spellID)
    if n and not issecretvalue(n) and n ~= "" then return n end
    RequestSpellLoadOnce(spellID)
    return nil
end

local function GetSpellIconSafe(spellID)
    if not spellID then return BOOK_ICON end
    if common and common.get_spell_icon then
        local ic = common.get_spell_icon(spellID)
        if ic and not issecretvalue(ic) then return ic end
    end
    if C_Spell and C_Spell.GetSpellTexture then
        local ic = C_Spell.GetSpellTexture(spellID)
        if ic and not issecretvalue(ic) then return ic end
    end
    return BOOK_ICON
end

local function GetSpellSubtextSafe(spellID, rawSubName)
    if rawSubName and not issecretvalue(rawSubName) and rawSubName ~= "" then
        return rawSubName
    end
    if spellID and C_Spell and C_Spell.GetSpellSubtext then
        local sub = C_Spell.GetSpellSubtext(spellID)
        if sub and not issecretvalue(sub) and sub ~= "" then
            return sub
        end
    end
    if spellID and _G.GetSpellSubtext then
        local sub = _G.GetSpellSubtext(spellID)
        if sub and not issecretvalue(sub) and sub ~= "" then
            return sub
        end
    end
    RequestSpellLoadOnce(spellID)
    return ""
end

local function GetMaxPlayerLevel()
    if _G.GetMaxLevelForPlayerExpansion then
        local ml = _G.GetMaxLevelForPlayerExpansion()
        if type(ml) == "number" and ml > 0 then return ml end
    end
    if type(_G.MAX_PLAYER_LEVEL) == "number" and _G.MAX_PLAYER_LEVEL > 0 then
        return _G.MAX_PLAYER_LEVEL
    end
    return 60
end

local function GetProfileCatalogKey()
    local _, classFile = UnitClass("player")
    local _, raceFile = UnitRace("player")
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Neutral"
    return string_format("%s_%s_%s", classFile or "UNKNOWN", raceFile or "UNKNOWN", faction)
end

local function BuildExactKey(lowerName, subName)
    local r = ParseRank(subName)
    if r > 0 then
        return string_format("%s|rank %d", lowerName, r)
    end
    return lowerName .. "|"
end

local function LookupCachedCost(classFile, exactKey, lowerName, rank)
    local db = SfuiDB and SfuiDB.trainerCosts and SfuiDB.trainerCosts[classFile]
    if not db then return nil end
    local cost = db[exactKey]
    if cost and cost > 0 then return cost end
    if (rank or 0) <= 1 then
        cost = db[lowerName .. "|rank 1"]
        if cost and cost > 0 then return cost end
        cost = db[lowerName .. "|"]
        if cost and cost > 0 then return cost end
    end
    return nil
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Class Trainer NPC Passive Scanner (Opportunistic Cost & Catalog Cache)
-- ─────────────────────────────────────────────────────────────────────────────

local function IsClassTrainerOpen()
    if not _G.GetNumTrainerServices then return false end
    if C_Trainer and C_Trainer.GetTrainerType then
        return C_Trainer.GetTrainerType() == TRAINER_TYPE_GENERAL
    end
    if _G.IsTradeskillTrainer and _G.IsTradeskillTrainer() then
        return false
    end
    return true
end

local function CollectClassSkillLines(specSet, allClassSet)
    wipe(specSet)
    wipe(allClassSet)

    local classLocalized, classFile = UnitClass("player")
    local locLower = SafeLower(classLocalized, "")
    local fileLower = SafeLower(classFile, "")
    if locLower ~= "" then allClassSet[locLower] = true end
    if fileLower ~= "" then allClassSet[fileLower] = true end

    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo then
        local classInfo = C_SpellBook.GetClassSkillLineInfo and C_SpellBook.GetClassSkillLineInfo()
        local classInfoLower = classInfo and SafeLower(classInfo.name, "") or ""
        if classInfoLower ~= "" then
            allClassSet[classInfoLower] = true
        end
        local numLines = C_SpellBook.GetNumSpellBookSkillLines() or 0
        for lineIdx = 1, numLines do
            local lineInfo = C_SpellBook.GetSpellBookSkillLineInfo(lineIdx)
            if lineInfo and not lineInfo.shouldHide and not lineInfo.isGuild then
                local cat = SafeLower(lineInfo.name, "")
                if cat ~= "" and lineIdx ~= SKILL_LINE_GENERAL then
                    specSet[cat] = true
                    allClassSet[cat] = true
                end
            end
        end
    end

    if not next(specSet) and _G.GetNumSpellTabs and _G.GetSpellTabInfo then
        local numTabs = _G.GetNumSpellTabs() or 0
        for tab = 2, numTabs do
            local tabName = _G.GetSpellTabInfo(tab)
            local cat = SafeLower(tabName, "")
            if cat ~= "" then
                specSet[cat] = true
                allClassSet[cat] = true
            end
        end
    end
end

local function ResolveTrainerServiceCategory(idx, rawCategory)
    local rawCat = (rawCategory and not issecretvalue(rawCategory) and rawCategory ~= "") and rawCategory
        or (_G.GetTrainerServiceSkillLine and _G.GetTrainerServiceSkillLine(idx))
    if rawCat and not issecretvalue(rawCat) and type(rawCat) == "string" and rawCat ~= "" then
        return string_lower(rawCat)
    end
    return nil
end

local function ResolveTrainerAbilityReq(idx, lowerName)
    if not (_G.GetTrainerServiceNumAbilityReq and _G.GetTrainerServiceAbilityReq) then
        return nil
    end
    local numReq = _G.GetTrainerServiceNumAbilityReq(idx) or 0
    for r = 1, numReq do
        local abil = _G.GetTrainerServiceAbilityReq(idx, r)
        if abil and not issecretvalue(abil) and abil ~= "" then
            local abilLower = string_lower(abil)
            local baseAbil = string_match(abilLower, "^(.-)%s*%(") or abilLower
            if baseAbil ~= lowerName then
                return baseAbil
            end
        end
    end
    return nil
end

local function IsTrainableServiceType(serviceType)
    return serviceType == "available" or serviceType == "unavailable" or serviceType == "used"
end

local function ScanOpenClassTrainer()
    if IsInCombat() or not IsClassTrainerOpen() then return end
    local numServices = _G.GetNumTrainerServices() or 0
    if numServices <= 0 then return end

    local classLocalized, classFile = UnitClass("player")
    if not classFile then return end
    local classCatFallback = SafeLower(classLocalized, SafeLower(classFile, ""))
    if classCatFallback == "" then classCatFallback = nil end

    local stepIndex = _G.GetTrainerServiceStepIndex and _G.GetTrainerServiceStepIndex() or nil
    CollectClassSkillLines(scratch.classSpecSet, scratch.classAllLinesSet)
    wipe(scratch.trainerSeenKeys)
    wipe(scratch.trainerSeenSpecs)

    -- Validation pass: distinguish true class trainers from non-class General trainers (Riding, Weapon Masters)
    local hadPendingNames = false
    local anySkillLineReturned = false
    local matchedClassCount = 0

    for idx = 1, numServices do
        if idx ~= stepIndex then
            local serviceName, serviceType, _, _, _, category = _G.GetTrainerServiceInfo(idx)
            local _, isProfession = _G.GetTrainerServiceCost(idx)
            if not isProfession and IsTrainableServiceType(serviceType) then
                if not serviceName or issecretvalue(serviceName) or serviceName == "" or serviceName == _G.UNKNOWN then
                    hadPendingNames = true
                end
                local catLower = ResolveTrainerServiceCategory(idx, category)
                if catLower then
                    anySkillLineReturned = true
                    if scratch.classAllLinesSet[catLower] then
                        matchedClassCount = matchedClassCount + 1
                    end
                    if scratch.classSpecSet[catLower] then
                        scratch.trainerSeenSpecs[catLower] = true
                    end
                end
            end
        end
    end

    if anySkillLineReturned and next(scratch.classAllLinesSet) and matchedClassCount == 0 then
        return
    end

    SfuiDB = SfuiDB or {}
    SfuiDB.trainerCosts = SfuiDB.trainerCosts or {}
    SfuiDB.trainerCosts[classFile] = SfuiDB.trainerCosts[classFile] or {}
    SfuiDB.trainerCatalog = SfuiDB.trainerCatalog or {}

    local profileKey = GetProfileCatalogKey()
    SfuiDB.trainerCatalog[profileKey] = SfuiDB.trainerCatalog[profileKey] or {}

    local costBucket = SfuiDB.trainerCosts[classFile]
    local catBucket = SfuiDB.trainerCatalog[profileKey]

    local changed = false
    local validServiceCount = 0
    local maxReqLevelSeen = 0

    -- Capture pass: snapshot authoritative server reqLevel, skill-line category, and costs
    for idx = 1, numServices do
        if idx ~= stepIndex then
            local serviceName, serviceType, texture, reqLevel, serviceSubText, category = _G.GetTrainerServiceInfo(idx)
            local moneyCost, isProfession = _G.GetTrainerServiceCost(idx)
            if not isProfession and IsTrainableServiceType(serviceType)
                and serviceName and not issecretvalue(serviceName)
                and serviceName ~= "" and serviceName ~= _G.UNKNOWN then
                local lowerName = string_lower(serviceName)
                local exactKey = BuildExactKey(lowerName, serviceSubText)

                scratch.trainerSeenKeys[exactKey] = true
                validServiceCount = validServiceCount + 1
                if reqLevel and not issecretvalue(reqLevel) and type(reqLevel) == "number" and reqLevel > maxReqLevelSeen then
                    maxReqLevelSeen = reqLevel
                end

                if moneyCost and not issecretvalue(moneyCost) and moneyCost > 0 then
                    if costBucket[exactKey] ~= moneyCost then
                        costBucket[exactKey] = moneyCost
                        changed = true
                    end
                end

                local catLower = ResolveTrainerServiceCategory(idx, category)
                local entryCat = (catLower == "general") and classCatFallback or catLower
                if entryCat and next(scratch.classAllLinesSet) and not scratch.classAllLinesSet[entryCat] then
                    entryCat = classCatFallback
                end

                local reqOther = ResolveTrainerAbilityReq(idx, lowerName)

                if serviceType ~= "used" or not catBucket[exactKey] then
                    local existing = catBucket[exactKey]
                    if not existing then
                        existing = {}
                        catBucket[exactKey] = existing
                    end
                    existing.name = serviceName
                    existing.subName = (serviceSubText and not issecretvalue(serviceSubText)) and serviceSubText or ""
                    existing.icon = (texture and not issecretvalue(texture)) and texture or existing.icon or BOOK_ICON
                    existing.reqLevel = (reqLevel and not issecretvalue(reqLevel) and reqLevel > 0) and reqLevel or
                    existing.reqLevel or 1
                    existing.category = entryCat or existing.category
                    existing.reqOther = reqOther
                    changed = true
                elseif entryCat and catBucket[exactKey] and catBucket[exactKey].category ~= entryCat then
                    catBucket[exactKey].category = entryCat
                    changed = true
                end
            end
        end
    end

    local distinctSpecs = 0
    for _ in pairs(scratch.trainerSeenSpecs) do
        distinctSpecs = distinctSpecs + 1
    end
    local availFilter = not _G.GetTrainerServiceTypeFilter or _G.GetTrainerServiceTypeFilter("available")
    local unavailFilter = not _G.GetTrainerServiceTypeFilter or _G.GetTrainerServiceTypeFilter("unavailable")

    if availFilter and unavailFilter and not hadPendingNames
        and distinctSpecs >= 2 and maxReqLevelSeen >= 50 and validServiceCount >= 20 then
        if not catBucket._fullScan then
            catBucket._fullScan = true
            changed = true
        end
        for k, v in pairs(catBucket) do
            if type(v) == "table" and (v.reqLevel or 0) > 6 and not scratch.trainerSeenKeys[k] then
                catBucket[k] = nil
                changed = true
            end
        end
    end

    if changed and trainerModule.RequestRefresh then
        trainerModule.RequestRefresh()
    elseif (S.panelFrame and S.panelFrame:IsShown()) or (S.sbPageFrame and S.sbPageFrame:IsShown()) then
        trainerModule.RequestRefresh()
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  SpellBook + Catalog Resolution
-- ─────────────────────────────────────────────────────────────────────────────

local function IsSpellEntryAlreadyKnown(lowerName, rank, spellID, exactKey)
    if spellID and scratch.knownSpellIDs[spellID] then
        return true
    end
    if exactKey and scratch.knownExactKey[exactKey] then
        return true
    end
    if rank > 0 then
        local maxKnown = scratch.knownMaxRank[lowerName] or 0
        if maxKnown >= rank then
            return true
        end
    else
        if scratch.knownNames[lowerName] then
            return true
        end
    end
    return false
end

local function RecordKnownSpell(spellID, actionID, spellName, rawSubName, lineCategory, isGeneralLine, isClassTalent,
                                isPassive)
    if spellID and not issecretvalue(spellID) then
        scratch.knownSpellIDs[spellID] = true
    end
    if actionID and not issecretvalue(actionID) then
        scratch.knownSpellIDs[actionID] = true
    end
    if not spellName or issecretvalue(spellName) or spellName == "" then
        return
    end

    local lowerName = string_lower(spellName)
    local subName = GetSpellSubtextSafe(spellID, rawSubName)
    local rank = ParseRank(subName)
    local exactKey = BuildExactKey(lowerName, subName)

    scratch.knownNames[lowerName] = true
    scratch.knownExactKey[exactKey] = true
    -- Unranked/unloaded known spells count as rank >= 1 so trainer catalog rank 1 duplicates are suppressed
    local effRank = rank > 0 and rank or 1
    if effRank > (scratch.knownMaxRank[lowerName] or 0) then
        scratch.knownMaxRank[lowerName] = effRank
    end
    if not isGeneralLine and lineCategory ~= "" then
        scratch.nameCategoryMap[lowerName] = lineCategory
    end
    if isClassTalent and isPassive then
        scratch.knownPassiveTalents[lowerName] = true
    end
end

local function RecordFlyoutKnownSpells(flyoutID, lineCategory, isGeneralLine)
    if not flyoutID or issecretvalue(flyoutID) or not (_G.GetFlyoutInfo and _G.GetFlyoutSlotInfo) then
        return
    end
    local _, _, numSlots, isFlyoutKnown = _G.GetFlyoutInfo(flyoutID)
    if not isFlyoutKnown or type(numSlots) ~= "number" or numSlots <= 0 then
        return
    end
    for fSlot = 1, numSlots do
        local fSpellID, fOverrideID, fIsKnown, fSpellName = _G.GetFlyoutSlotInfo(flyoutID, fSlot)
        if fIsKnown then
            local name = (fSpellName and not issecretvalue(fSpellName) and fSpellName ~= "")
                and fSpellName or GetSpellNameSafe(fSpellID)
            RecordKnownSpell(fSpellID, fOverrideID, name, nil, lineCategory, isGeneralLine, false, false)
        end
    end
end

local function AddFutureTempEntry(spellID, slotIndex, spellBank, spellName, subName, icon, isPassive, lvl, lineCategory,
                                  isGeneralLine)
    local lowerName = string_lower(spellName)
    local rank = ParseRank(subName)
    local exactKey = BuildExactKey(lowerName, subName)

    if not isGeneralLine and lineCategory ~= "" then
        scratch.nameCategoryMap[lowerName] = lineCategory
    end

    local entry = AcquireEntry()
    entry.spellID = spellID
    entry.slotIndex = slotIndex
    entry.spellBank = spellBank
    entry.name = spellName
    entry.lowerName = lowerName
    entry.subName = subName
    entry.rank = rank
    entry.exactKey = exactKey
    entry.icon = icon or GetSpellIconSafe(spellID)
    entry.isPassive = isPassive and true or false
    entry.levelLearned = lvl
    entry.fromGeneralLine = isGeneralLine
    entry.category = isGeneralLine and (scratch.nameCategoryMap[lowerName] or summary.className) or lineCategory
    entry.cost = nil

    table_insert(scratch.futureTemp, entry)
    if not scratch.futureByExactKey[exactKey] then
        scratch.futureByExactKey[exactKey] = entry
    end
    if rank <= 1 then
        scratch.hasRank1Trainable[lowerName] = true
        if not scratch.futureByLowerName[lowerName] then
            scratch.futureByLowerName[lowerName] = entry
        end
    end
end

local function RebuildCatalog()
    S.catalogDirty = false
    for i = 1, #activePoolEntries do
        entryPool:Release(activePoolEntries[i])
    end
    wipe(activePoolEntries)
    local futureTemp = scratch.futureTemp
    local futureByExactKey = scratch.futureByExactKey
    local futureByLowerName = scratch.futureByLowerName
    local knownSpellIDs = scratch.knownSpellIDs
    local knownNames = scratch.knownNames
    local knownMaxRank = scratch.knownMaxRank
    local knownExactKey = scratch.knownExactKey
    local knownPassiveTalents = scratch.knownPassiveTalents
    local seenSpellIDs = scratch.seenSpellIDs
    local seenExactKeys = scratch.seenExactKeys
    local seenRank1OrUnranked = scratch.seenRank1OrUnranked
    local nameCategoryMap = scratch.nameCategoryMap
    local hasRank1Trainable = scratch.hasRank1Trainable
    local categorySeen = scratch.categorySeen
    wipe(futureTemp)
    wipe(futureByExactKey)
    wipe(futureByLowerName)
    wipe(knownSpellIDs)
    wipe(knownNames)
    wipe(knownMaxRank)
    wipe(knownExactKey)
    wipe(knownPassiveTalents)
    wipe(seenSpellIDs)
    wipe(seenExactKeys)
    wipe(seenRank1OrUnranked)
    wipe(nameCategoryMap)
    wipe(hasRank1Trainable)
    wipe(catalogEntries)
    wipe(categoryList)
    wipe(categorySeen)

    local classLocalized, classFile = UnitClass("player")
    local pLevel = UnitLevel("player") or 1
    if issecretvalue(pLevel) or type(pLevel) ~= "number" then pLevel = 1 end

    summary.className = SafeLower(classLocalized, SafeLower(classFile, "class"))
    summary.classFile = classFile or "WARRIOR"
    summary.playerLevel = pLevel
    summary.readyCount = 0
    summary.upcomingCount = 0
    summary.totalCount = 0
    summary.readyCost = 0
    summary.readyMissingCosts = 0
    summary.upcomingCost = 0
    summary.nextLevel = nil

    -- Pass 1: Scan C_SpellBook skill lines across all class trees (known, flyout, and FutureSpell entries)
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookSkillLineInfo then
        local numLines = C_SpellBook.GetNumSpellBookSkillLines() or 0
        for lineIdx = 1, numLines do
            local lineInfo = C_SpellBook.GetSpellBookSkillLineInfo(lineIdx)
            if lineInfo and not lineInfo.shouldHide and not lineInfo.isGuild then
                local lineCategory = SafeLower(lineInfo.name, "general")
                local isGeneralLine = (lineIdx == SKILL_LINE_GENERAL)
                local offset = lineInfo.itemIndexOffset or 0
                local count = lineInfo.numSpellBookItems or 0
                for i = 1, count do
                    local slot = offset + i
                    local itemInfo = C_SpellBook.GetSpellBookItemInfo(slot, BANK_PLAYER)
                    if itemInfo then
                        local spellID = itemInfo.spellID or itemInfo.actionID
                        if itemInfo.itemType == ITEM_TYPE_FLYOUT then
                            RecordFlyoutKnownSpells(itemInfo.actionID, lineCategory, isGeneralLine)
                        elseif itemInfo.itemType == ITEM_TYPE_SPELL then
                            local spellName = itemInfo.name or GetSpellNameSafe(spellID)
                            local isClassTalent = C_SpellBook.IsClassTalentSpellBookItem and
                            C_SpellBook.IsClassTalentSpellBookItem(slot, BANK_PLAYER)
                            local isPassive = (C_SpellBook.IsSpellBookItemPassive and C_SpellBook.IsSpellBookItemPassive(slot, BANK_PLAYER))
                                or itemInfo.isPassive or false
                            RecordKnownSpell(spellID, itemInfo.actionID, spellName, itemInfo.subName, lineCategory,
                                isGeneralLine, isClassTalent, isPassive)
                        elseif itemInfo.itemType == ITEM_TYPE_FUTURE then
                            local spellName = itemInfo.name or GetSpellNameSafe(spellID)
                            if spellName and not issecretvalue(spellName) and spellName ~= "" then
                                local isTalentItem = (C_SpellBook.IsClassTalentSpellBookItem and C_SpellBook.IsClassTalentSpellBookItem(slot, BANK_PLAYER))
                                    or (C_SpellBook.IsPvPTalentSpellBookItem and C_SpellBook.IsPvPTalentSpellBookItem(slot, BANK_PLAYER))
                                local lvl = (C_SpellBook.GetSpellBookItemLevelLearned and C_SpellBook.GetSpellBookItemLevelLearned(slot, BANK_PLAYER)) or
                                0
                                if issecretvalue(lvl) or type(lvl) ~= "number" then lvl = 0 end
                                if not isTalentItem and lvl > 0 then
                                    local subName = GetSpellSubtextSafe(spellID, itemInfo.subName)
                                    local isPassive = (C_SpellBook.IsSpellBookItemPassive and C_SpellBook.IsSpellBookItemPassive(slot, BANK_PLAYER))
                                        or itemInfo.isPassive or false
                                    AddFutureTempEntry(
                                        spellID, slot, BANK_PLAYER, spellName, subName,
                                        itemInfo.iconID, isPassive, lvl, lineCategory, isGeneralLine
                                    )
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Fallback Pass 1b: Classic Era GetNumSpellTabs known spells scan
    if not next(knownNames) and _G.GetNumSpellTabs and _G.GetSpellTabInfo then
        local bookType = _G.BOOKTYPE_SPELL or "spell"
        local numTabs = _G.GetNumSpellTabs() or 0
        for tab = 1, numTabs do
            local tabName, _, offset, numSpells = _G.GetSpellTabInfo(tab)
            if tabName and not issecretvalue(tabName) and tabName ~= "" then
                local tabCat = SafeLower(tabName, "general")
                local isGeneralLine = (tab == 1)
                for s = (offset or 0) + 1, (offset or 0) + (numSpells or 0) do
                    local spellName, subName = _G.GetSpellBookItemName(s, bookType)
                    local slotType, spellID = _G.GetSpellBookItemInfo(s, bookType)
                    if slotType ~= "FUTURESPELL" then
                        local isPassive = (_G.IsPassiveSpell and _G.IsPassiveSpell(s, bookType)) and true or false
                        RecordKnownSpell(spellID, spellID, spellName, subName, tabCat, isGeneralLine, false, isPassive)
                    elseif spellName and not issecretvalue(spellName) and spellName ~= "" then
                        local lvl = (_G.GetSpellAvailableLevel and _G.GetSpellAvailableLevel(s, bookType)) or 0
                        if issecretvalue(lvl) or type(lvl) ~= "number" then lvl = 0 end
                        if lvl > 0 then
                            local safeSub = GetSpellSubtextSafe(spellID, subName)
                            local icon = _G.GetSpellBookItemTexture and _G.GetSpellBookItemTexture(s, bookType)
                            local isPassive = (_G.IsPassiveSpell and _G.IsPassiveSpell(s, bookType)) and true or false
                            AddFutureTempEntry(
                                spellID, s, bookType, spellName, safeSub,
                                icon, isPassive, lvl, tabCat, isGeneralLine
                            )
                        end
                    end
                end
            end
        end
    end

    -- Priority 1: Cached NPC trainer catalog (authoritative server reqLevel + multi-rank roadmap)
    local profileKey = GetProfileCatalogKey()
    local cachedCatalog = SfuiDB and SfuiDB.trainerCatalog and SfuiDB.trainerCatalog[profileKey]
    local hasFullScan = (type(cachedCatalog) == "table" and cachedCatalog._fullScan == true)

    if type(cachedCatalog) == "table" then
        for _, info in pairs(cachedCatalog) do
            if type(info) == "table" and info.name then
                local lowerName = string_lower(info.name)
                local rank = ParseRank(info.subName)
                if rank <= 1 then
                    hasRank1Trainable[lowerName] = true
                end
            end
        end

        for exactKey, info in pairs(cachedCatalog) do
            if type(info) == "table" and info.name and not seenExactKeys[exactKey] then
                local lowerName = string_lower(info.name)
                local rank = ParseRank(info.subName)
                local matchedFuture = futureByExactKey[exactKey] or (rank <= 1 and futureByLowerName[lowerName]) or nil
                local matchedSpellID = matchedFuture and matchedFuture.spellID or nil

                if not IsSpellEntryAlreadyKnown(lowerName, rank, matchedSpellID, exactKey)
                    and not (rank <= 1 and seenRank1OrUnranked[lowerName])
                    and not (matchedSpellID and seenSpellIDs[matchedSpellID]) then
                    -- Guard talent/tome-gated rank 2+ spells (e.g. pyroblast, mortal strike, ice barrier)
                    local prereqMet = true
                    if rank > 1 and not knownNames[lowerName] and not hasRank1Trainable[lowerName] then
                        prereqMet = false
                    end
                    if prereqMet and info.reqOther and not knownNames[info.reqOther] then
                        prereqMet = false
                    end

                    if prereqMet then
                        seenExactKeys[exactKey] = true
                        if matchedSpellID then seenSpellIDs[matchedSpellID] = true end
                        if rank <= 1 then seenRank1OrUnranked[lowerName] = true end

                        local futureCat = nil
                        if matchedFuture then
                            futureCat = matchedFuture.fromGeneralLine and
                            (nameCategoryMap[lowerName] or summary.className) or matchedFuture.category
                        end
                        local cat = info.category or futureCat or nameCategoryMap[lowerName] or summary.className
                        if cat == "" or cat == "general" then
                            cat = nameCategoryMap[lowerName] or summary.className
                        end

                        local entry = AcquireEntry()
                        entry.spellID = matchedSpellID
                        entry.slotIndex = matchedFuture and matchedFuture.slotIndex or nil
                        entry.spellBank = matchedFuture and matchedFuture.spellBank or nil
                        entry.name = info.name
                        entry.lowerName = lowerName
                        entry.subName = info.subName or ""
                        entry.rank = rank
                        entry.exactKey = exactKey
                        entry.icon = (matchedFuture and matchedFuture.icon) or info.icon or BOOK_ICON
                        entry.isPassive = (matchedFuture and matchedFuture.isPassive) or
                        (SafeLower(info.subName, "") == "passive")
                        entry.levelLearned = info.reqLevel or (matchedFuture and matchedFuture.levelLearned) or 1
                        entry.category = cat
                        entry.cost = LookupCachedCost(summary.classFile, exactKey, lowerName, rank)
                        table_insert(catalogEntries, entry)
                    end
                end
            end
        end
    end

    -- Priority 2: Remaining FutureSpell entries from C_SpellBook across all class trees
    for i = 1, #futureTemp do
        local e = futureTemp[i]
        if not (hasFullScan and e.fromGeneralLine)
            and not IsSpellEntryAlreadyKnown(e.lowerName, e.rank, e.spellID, e.exactKey)
            and not seenExactKeys[e.exactKey]
            and not (e.rank <= 1 and seenRank1OrUnranked[e.lowerName])
            and not (e.spellID and seenSpellIDs[e.spellID]) then
            seenExactKeys[e.exactKey] = true
            if e.spellID then seenSpellIDs[e.spellID] = true end
            if e.rank <= 1 then seenRank1OrUnranked[e.lowerName] = true end
            if e.fromGeneralLine or not e.category or e.category == "" or e.category == "general" then
                e.category = nameCategoryMap[e.lowerName] or summary.className
            end
            e.cost = LookupCachedCost(summary.classFile, e.exactKey, e.lowerName, e.rank)
            table_insert(catalogEntries, e)
        end
    end

    -- Priority 3: Restricted GetCurrentLevelSpells Rank 2+ fallback (only before a full city trainer scan exists)
    if not hasFullScan and C_SpellBook and C_SpellBook.GetCurrentLevelSpells then
        local maxLvl = GetMaxPlayerLevel()
        for lvl = 1, maxLvl do
            local levelSpellIDs = C_SpellBook.GetCurrentLevelSpells(lvl)
            if type(levelSpellIDs) == "table" then
                for j = 1, #levelSpellIDs do
                    local spellID = levelSpellIDs[j]
                    if spellID and not issecretvalue(spellID) and not seenSpellIDs[spellID] and not knownSpellIDs[spellID] then
                        local isKnown = C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(spellID, BANK_PLAYER)
                        local isPassive = (C_Spell and C_Spell.IsSpellPassive and C_Spell.IsSpellPassive(spellID)) or
                        false
                        if not isKnown and not isPassive then
                            local spellName = GetSpellNameSafe(spellID)
                            if spellName and not issecretvalue(spellName) and spellName ~= "" then
                                local lowerName = string_lower(spellName)
                                local subName = GetSpellSubtextSafe(spellID, nil)
                                local rank = ParseRank(subName)
                                local prereqRank2Plus = rank > 1
                                    and not knownPassiveTalents[lowerName]
                                    and ((knownNames[lowerName] and rank > (knownMaxRank[lowerName] or 0))
                                        or hasRank1Trainable[lowerName])
                                if prereqRank2Plus then
                                    local exactKey = BuildExactKey(lowerName, subName)
                                    if not seenExactKeys[exactKey]
                                        and not IsSpellEntryAlreadyKnown(lowerName, rank, spellID, exactKey) then
                                        seenSpellIDs[spellID] = true
                                        seenExactKeys[exactKey] = true
                                        local entry = AcquireEntry()
                                        entry.spellID = spellID
                                        entry.slotIndex = nil
                                        entry.spellBank = nil
                                        entry.name = spellName
                                        entry.lowerName = lowerName
                                        entry.subName = subName
                                        entry.rank = rank
                                        entry.exactKey = exactKey
                                        entry.icon = GetSpellIconSafe(spellID)
                                        entry.isPassive = false
                                        entry.levelLearned = lvl
                                        entry.category = nameCategoryMap[lowerName] or summary.className
                                        entry.cost = LookupCachedCost(summary.classFile, exactKey, lowerName, rank)
                                        table_insert(catalogEntries, entry)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Classify, aggregate summary & collect distinct categories
    for i = 1, #catalogEntries do
        local e = catalogEntries[i]
        e.isReady = (e.levelLearned <= pLevel)
        e.compactSub = FormatCompactSubtext(e.subName, e.isPassive)

        if e.category and e.category ~= "" and not categorySeen[e.category] then
            categorySeen[e.category] = true
            table_insert(categoryList, e.category)
        end

        summary.totalCount = summary.totalCount + 1
        if e.isReady then
            summary.readyCount = summary.readyCount + 1
            if e.cost and e.cost > 0 then
                summary.readyCost = summary.readyCost + e.cost
            else
                summary.readyMissingCosts = summary.readyMissingCosts + 1
            end
        else
            summary.upcomingCount = summary.upcomingCount + 1
            if e.cost and e.cost > 0 then
                summary.upcomingCost = summary.upcomingCost + e.cost
            end
            if not summary.nextLevel or e.levelLearned < summary.nextLevel then
                summary.nextLevel = e.levelLearned
            end
        end
    end

    table_sort(categoryList)
    if S.activeSpecFilter and not categorySeen[S.activeSpecFilter] then
        S.activeSpecFilter = nil
    end

    table_sort(catalogEntries, function(a, b)
        if a.isReady ~= b.isReady then
            return a.isReady
        end
        if a.levelLearned ~= b.levelLearned then
            return a.levelLearned < b.levelLearned
        end
        if a.category ~= b.category then
            return (a.category or "") < (b.category or "")
        end
        if a.lowerName ~= b.lowerName then
            return a.lowerName < b.lowerName
        end
        return (a.rank or 0) < (b.rank or 0)
    end)
end

local function RebuildFilteredEntries(queryStr, outList)
    wipe(outList)
    local query = (queryStr and queryStr ~= "") and string_lower(queryStr) or nil

    for i = 1, #catalogEntries do
        local e = catalogEntries[i]
        local modeMatch = (S.filterMode == "all")
            or (S.filterMode == "ready" and e.isReady)
            or (S.filterMode == "upcoming" and not e.isReady)

        if modeMatch and (not S.activeSpecFilter or e.category == S.activeSpecFilter) then
            local searchMatch = true
            if query then
                local inName = string_find(e.lowerName, query, 1, true) ~= nil
                local inCat = e.category and string_find(e.category, query, 1, true) ~= nil
                local inSub = e.compactSub and string_find(e.compactSub, query, 1, true) ~= nil
                local inLvl = string_find(tostring(e.levelLearned), query, 1, true) ~= nil
                searchMatch = inName or inCat or inSub or inLvl
            end
            if searchMatch then
                table_insert(outList, e)
            end
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Host Resolution & Docking Geometry
-- ─────────────────────────────────────────────────────────────────────────────

local function GetVisibleClassicEraHost()
    if _G.PlayerSpellsFrame then
        return nil
    end
    if _G.SpellBookFrame and _G.SpellBookFrame:IsShown() then
        return _G.SpellBookFrame
    end
    if _G.PlayerTalentFrame and _G.PlayerTalentFrame:IsShown() then
        return _G.PlayerTalentFrame
    end
    return nil
end

local function IsForeverSpellBookVisible()
    local psf = _G.PlayerSpellsFrame
    if not psf or not psf:IsShown() then return false end
    if psf.IsInspecting and psf:IsInspecting() then return false end
    local sbf = psf.SpellBookFrame
    return (sbf and sbf:IsShown()) and true or false
end

local function ResolveDesiredHost()
    local charFrame = _G.CharacterFrame
    local charOpen = charFrame and charFrame:IsShown()
    local eraHost = GetVisibleClassicEraHost()

    local charWants = charOpen and (SfuiDB and SfuiDB.showTrainerInfoPanel) and true or false
    local spellsWants = (eraHost ~= nil) and (SfuiDB and SfuiDB.showSpellBookTrainerPanel) and true or false

    if S.preferredHost == "spells" and spellsWants then
        return "spells", eraHost
    elseif S.preferredHost == "char" and charWants then
        return "char", charFrame
    elseif charWants then
        return "char", charFrame
    elseif spellsWants then
        return "spells", eraHost
    end
    return nil, nil
end

local function ApplyDefaultCharAnchor(frame, charFrame)
    if not frame or not charFrame then return end
    if sfui.isEra then
        local engraving = _G.EngravingFrame
        local xOffset = (engraving and engraving.IsShown and engraving:IsShown()) and 172 or -30
        frame:SetPoint("TOPLEFT", charFrame, "TOPRIGHT", xOffset, -13)
        frame:SetPoint("BOTTOMLEFT", charFrame, "BOTTOMRIGHT", xOffset, 73)
    else
        frame:SetPoint("TOPLEFT", charFrame, "TOPRIGHT", 2, -12)
    end
end

local function RestorePosition(frame)
    if not frame or IsInCombat() then return end
    frame:ClearAllPoints()
    frame:SetSize(PANEL_WIDTH, PANEL_HEIGHT)

    if S.activeHostKind == "spells" then
        local pos = SfuiDB and SfuiDB.spellsTrainerPanelPos
        if pos and pos.point and pos.x and pos.y then
            frame:SetPoint(pos.point, UIParent, pos.relPoint or "BOTTOMLEFT", pos.x, pos.y)
        elseif S.activeHostFrame then
            frame:SetPoint("TOPLEFT", S.activeHostFrame, "TOPRIGHT", 2, -12)
        else
            frame:SetPoint("CENTER", UIParent, "CENTER", 260, 0)
        end
    else
        local pos = SfuiDB and SfuiDB.characterInfoPanelPos
        if pos and pos.point and pos.x and pos.y then
            frame:SetPoint(pos.point, UIParent, pos.relPoint or "BOTTOMLEFT", pos.x, pos.y)
        elseif _G.CharacterFrame then
            ApplyDefaultCharAnchor(frame, _G.CharacterFrame)
        else
            frame:SetPoint("CENTER", UIParent, "CENTER", 200, 0)
        end
    end
end
trainerModule.RestorePosition = RestorePosition

local function SavePosition(frame)
    if not frame or IsInCombat() then return end
    frame:StopMovingOrSizing()
    local left, top = frame:GetLeft(), frame:GetTop()
    if not (left and top) then return end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    SfuiDB = SfuiDB or {}
    local saved = {
        point = "TOPLEFT",
        relPoint = "BOTTOMLEFT",
        x = math_floor(left + 0.5),
        y = math_floor(top + 0.5),
    }
    if S.activeHostKind == "spells" then
        SfuiDB.spellsTrainerPanelPos = saved
    else
        SfuiDB.characterInfoPanelPos = saved
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Toggle Button Visuals & Badges
-- ─────────────────────────────────────────────────────────────────────────────

local function StyleSingleToggleBtn(btn, isActive, readyCount)
    if not btn then return end
    if btn.SetBackdropBorderColor then
        if isActive then
            local curPal = (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or EMPTY_PALETTE
            local accent = curPal.accentColor or (sfui.config and sfui.config.spec_color) or COLORS.ACCENT_FALLBACK
            btn:SetBackdropBorderColor(accent[1] or 0.4, accent[2] or 0.8, accent[3] or 1.0, 1)
        else
            btn:SetBackdropBorderColor(0, 0, 0, 1)
        end
    end
    if btn.badge then
        if readyCount and readyCount > 0 then
            btn.badge:SetText(readyCount > 99 and "99+" or tostring(readyCount))
            btn.badge:Show()
        else
            btn.badge:SetText("")
            btn.badge:Hide()
        end
    end
end

local function UpdateAllToggleVisuals()
    local shown = S.panelFrame and S.panelFrame:IsShown()
    local charActive = shown and S.activeHostKind == "char"
    local spellsActive = shown and S.activeHostKind == "spells"
    local ready = summary.readyCount or 0

    StyleSingleToggleBtn(S.charToggleBtn, charActive, ready)
    StyleSingleToggleBtn(S.eraSpellBookBtn, spellsActive and S.activeHostFrame == _G.SpellBookFrame, ready)
    StyleSingleToggleBtn(S.eraTalentBtn, spellsActive and S.activeHostFrame == _G.PlayerTalentFrame, ready)

    if UpdateSpellBookTabVisual then
        UpdateSpellBookTabVisual()
    end

    if sfui.character and sfui.character.infopanel and sfui.character.infopanel.UpdateToggleVisual then
        sfui.character.infopanel.UpdateToggleVisual()
    end
end
trainerModule.UpdateToggleVisuals = UpdateAllToggleVisuals

-- ─────────────────────────────────────────────────────────────────────────────
--  Row Pool & List Rendering
-- ─────────────────────────────────────────────────────────────────────────────

local allRows = {}
local activeRowCount = 0
local cursorY = 0
local scrollChild = nil
local pal = EMPTY_PALETTE

local function RowOnEnter(self)
    if self.highlight then self.highlight:Show() end
    local entry = self.entryData
    if not entry then return end

    local tip = common and common.get_tooltip and common.get_tooltip()
    if not tip then return end
    tip:SetOwner(self, "ANCHOR_RIGHT")
    tip:ClearLines()

    local populated = false
    if entry.slotIndex and entry.spellBank ~= nil and tip.SetSpellBookItem then
        tip:SetSpellBookItem(entry.slotIndex, entry.spellBank)
        populated = (tip:NumLines() or 0) > 0
    end
    if not populated and entry.spellID and tip.SetSpellByID then
        tip:SetSpellByID(entry.spellID)
        populated = (tip:NumLines() or 0) > 0
    end
    if not populated then
        tip:AddLine(entry.lowerName, 1, 1, 1)
        if entry.subName and entry.subName ~= "" then
            tip:AddLine(SafeLower(entry.subName, ""), 0.75, 0.75, 0.75)
        end
    end

    tip:AddLine(" ")
    if entry.category and entry.category ~= "" then
        tip:AddLine(string_format("tree: %s", entry.category), 0.72, 0.72, 0.76)
    end
    if entry.isReady then
        tip:AddLine("status: ready to train now", 0.3, 1.0, 0.3)
    else
        tip:AddLine(string_format("status: unlocks at level %d", entry.levelLearned), 1.0, 0.82, 0.2)
    end
    if entry.cost and entry.cost > 0 then
        local moneyStr = FormatMoney(entry.cost)
        if moneyStr then
            local canAfford = ((GetMoney and GetMoney()) or 0) >= entry.cost
            if entry.isReady and not canAfford then
                tip:AddLine("training cost: " .. moneyStr, 1.0, 0.4, 0.4)
            else
                tip:AddLine("training cost: " .. moneyStr, 0.9, 0.9, 0.9)
            end
        end
    end
    if entry.spellID then
        tip:AddLine("shift+left-click to link spell in chat", 0.55, 0.55, 0.6)
    end
    tip:Show()
end

local function RowOnLeave(self)
    if self.highlight then self.highlight:Hide() end
    if common and common.hide_tooltip then
        common.hide_tooltip()
    end
end

local function RowOnClick(self, button)
    if button ~= "LeftButton" or not (IsShiftKeyDown and IsShiftKeyDown()) then return end
    local entry = self.entryData
    if not entry or not entry.spellID then return end
    local link = nil
    if C_Spell and C_Spell.GetSpellLink then
        link = C_Spell.GetSpellLink(entry.spellID)
    elseif _G.GetSpellLink then
        link = _G.GetSpellLink(entry.spellID)
    end
    if link and not issecretvalue(link) and common and common.insert_link_to_chat then
        common.insert_link_to_chat(link)
    end
end

local function AcquireRow()
    activeRowCount = activeRowCount + 1
    local row = allRows[activeRowCount]
    if not row then
        row = CreateFrame("Button", nil, scrollChild)
        row:SetHeight(20)
        row:RegisterForClicks("LeftButtonUp")
        row:SetFrameLevel((scrollChild:GetFrameLevel() or 1) + 1)

        local highlight = row:CreateTexture(nil, "BACKGROUND")
        highlight:SetAllPoints(row)
        highlight:SetColorTexture(1, 1, 1, 0.06)
        highlight:Hide()
        row.highlight = highlight

        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("LEFT", row, "LEFT", 4, 0)
        common.set_square_icon_coords(icon)
        row.icon = icon

        local value = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        value:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        value:SetJustifyH("RIGHT")
        value:SetWordWrap(false)
        row.value = value

        local label = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        row.label = label

        local sep = row:CreateTexture(nil, "ARTWORK")
        sep:SetHeight(1)
        sep:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 4, 1)
        sep:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 1)
        sep:Hide()
        row.sep = sep

        row:SetScript("OnEnter", RowOnEnter)
        row:SetScript("OnLeave", RowOnLeave)
        row:SetScript("OnClick", RowOnClick)

        allRows[activeRowCount] = row
    elseif row:GetParent() ~= scrollChild then
        row:SetParent(scrollChild)
        row.currentY = nil
    end
    return row
end

local function PlaceRow(row, isHeader, height)
    local targetLevel = (scrollChild:GetFrameLevel() or 1) + 1
    if row:GetFrameLevel() ~= targetLevel then
        row:SetFrameLevel(targetLevel)
    end
    if row.currentY ~= cursorY or row.isHeader ~= isHeader or row:GetHeight() ~= height then
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, cursorY)
        row:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, cursorY)
        row:SetHeight(height)
        row.currentY = cursorY
        row.isHeader = isHeader
    end
    row.label:ClearAllPoints()
    if isHeader then
        row.icon:Hide()
        row.label:SetPoint("LEFT", row, "LEFT", 4, 0)
        row.label:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
    else
        row.icon:Show()
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
        row.label:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
    end
end

local function RenderHeaderRow(titleText, rightText, useReadyColor)
    if activeRowCount > 0 then
        cursorY = cursorY - 4
    end
    local h = AcquireRow()
    PlaceRow(h, true, 21)

    local color
    if useReadyColor then
        color = COLORS.READY
    else
        color = pal.accentColor or (sfui.config and sfui.config.spec_color) or COLORS.ACCENT_FALLBACK
    end
    h.label:SetText(titleText)
    h.label:SetTextColor(color[1] or 0.4, color[2] or 0.8, color[3] or 1.0, 1.0)

    if rightText and rightText ~= "" then
        local dim = pal.dimTextColor or COLORS.DIM
        h.value:SetText(rightText)
        h.value:SetTextColor(dim[1], dim[2], dim[3], 1.0)
    else
        h.value:SetText("")
    end

    local isCamelotTheme = sfui.theme and sfui.theme.IsCamelotActive and sfui.theme.IsCamelotActive()
    local hl = pal.highlightColor
    if isCamelotTheme and hl then
        h.sep:SetColorTexture(hl[1], hl[2], hl[3], 0.35)
    else
        h.sep:SetColorTexture(0.25, 0.25, 0.25, 0.75)
    end
    h.sep:Show()
    h.entryData = nil
    h:EnableMouse(false)
    h:Show()
    cursorY = cursorY - 21
end

local function RenderSpellRow(entry, playerMoney)
    local r = AcquireRow()
    PlaceRow(r, false, 20)
    r.sep:Hide()
    r.entryData = entry
    r:EnableMouse(true)

    r.icon:SetTexture(entry.icon or BOOK_ICON)
    if entry.isReady then
        r.icon:SetDesaturated(false)
        r.icon:SetAlpha(1.0)
    else
        r.icon:SetDesaturated(true)
        r.icon:SetAlpha(0.75)
    end

    local labelText = entry.lowerName
    if entry.compactSub and entry.compactSub ~= "" then
        labelText = string_format("%s |cff808088%s|r", entry.lowerName, entry.compactSub)
    end
    r.label:SetText(labelText)

    if entry.isReady then
        r.label:SetTextColor(COLORS.WHITE[1], COLORS.WHITE[2], COLORS.WHITE[3], 1.0)
    else
        r.label:SetTextColor(COLORS.UPCOMING[1], COLORS.UPCOMING[2], COLORS.UPCOMING[3], 0.9)
    end

    if entry.cost and entry.cost > 0 then
        local coinStr = FormatMoney(entry.cost) or ""
        r.value:SetText(coinStr)
        if entry.isReady and playerMoney < entry.cost then
            r.value:SetTextColor(COLORS.RED[1], COLORS.RED[2], COLORS.RED[3], 1.0)
        else
            r.value:SetTextColor(COLORS.WHITE[1], COLORS.WHITE[2], COLORS.WHITE[3], 1.0)
        end
    elseif entry.isReady then
        r.value:SetText(string_format("lv %d", entry.levelLearned))
        r.value:SetTextColor(COLORS.READY[1], COLORS.READY[2], COLORS.READY[3], 1.0)
    else
        r.value:SetText(entry.category or string_format("lv %d", entry.levelLearned))
        local dim = pal.dimTextColor or COLORS.DIM
        r.value:SetTextColor(dim[1], dim[2], dim[3], 1.0)
    end

    r:Show()
    cursorY = cursorY - 20
end

local function StylePillButton(btn, isSelected, highlightGreen)
    if not btn then return end
    if sfui.theme and sfui.theme.ApplyTabStyle then
        sfui.theme.ApplyTabStyle(btn, isSelected)
        if not isSelected and highlightGreen and btn.fs then
            btn.fs:SetTextColor(COLORS.READY[1], COLORS.READY[2], COLORS.READY[3], 1.0)
        end
    else
        if common and common.apply_flat_backdrop then
            common.apply_flat_backdrop(
                btn,
                isSelected and { 0.22, 0.18, 0.08, 0.9 } or { 0.08, 0.08, 0.10, 0.55 },
                isSelected and { 1.0, 0.82, 0.2, 0.85 } or { 0.22, 0.22, 0.26, 0.6 }
            )
        end
        if btn.fs then
            if isSelected then
                btn.fs:SetTextColor(COLORS.GOLD[1], COLORS.GOLD[2], COLORS.GOLD[3], 1.0)
            elseif highlightGreen then
                btn.fs:SetTextColor(COLORS.READY[1], COLORS.READY[2], COLORS.READY[3], 1.0)
            else
                btn.fs:SetTextColor(0.7, 0.7, 0.72, 1.0)
            end
        end
    end
end

local function UpdateFilterControls()
    if not S.panelFrame then return end

    local buttons = S.panelFrame.filterButtons
    if buttons then
        if buttons.ready and buttons.ready.fs then
            buttons.ready.fs:SetText(string_format("ready (%d)", summary.readyCount))
            StylePillButton(buttons.ready, S.filterMode == "ready", summary.readyCount > 0)
        end
        if buttons.upcoming and buttons.upcoming.fs then
            buttons.upcoming.fs:SetText(string_format("future (%d)", summary.upcomingCount))
            StylePillButton(buttons.upcoming, S.filterMode == "upcoming", false)
        end
        if buttons.all and buttons.all.fs then
            buttons.all.fs:SetText(string_format("all (%d)", summary.totalCount))
            StylePillButton(buttons.all, S.filterMode == "all", false)
        end
    end

    local specBtn = S.panelFrame.specButton
    if specBtn and specBtn.fs then
        if S.activeSpecFilter then
            specBtn.fs:SetText(S.activeSpecFilter)
            StylePillButton(specBtn, true, false)
        else
            specBtn.fs:SetText("spec: all")
            StylePillButton(specBtn, false, false)
        end
    end
end

local function UpdateSubtitleAndFooter(playerMoney)
    if not S.panelFrame then return end
    local dim = pal.dimTextColor or COLORS.DIM

    if S.panelFrame.subTitle then
        if summary.readyCount > 0 then
            if summary.readyCost > 0 and summary.readyMissingCosts == 0 then
                S.panelFrame.subTitle:SetText(string_format("%s - %d ready (%s)",
                    summary.className, summary.readyCount, FormatMoney(summary.readyCost) or ""))
            else
                S.panelFrame.subTitle:SetText(string_format("%s - %d ready to train",
                    summary.className, summary.readyCount))
            end
            S.panelFrame.subTitle:SetTextColor(COLORS.READY[1], COLORS.READY[2], COLORS.READY[3], 1.0)
        elseif summary.nextLevel then
            S.panelFrame.subTitle:SetText(string_format("%s - up to date (next: lv %d)",
                summary.className, summary.nextLevel))
            S.panelFrame.subTitle:SetTextColor(dim[1], dim[2], dim[3], 1.0)
        else
            S.panelFrame.subTitle:SetText(string_format("%s - all class spells learned", summary.className))
            S.panelFrame.subTitle:SetTextColor(dim[1], dim[2], dim[3], 1.0)
        end
    end

    if S.panelFrame.footerLeft then
        S.panelFrame.footerLeft:SetText(string_format("%d shown", #drawerFilteredEntries))
        S.panelFrame.footerLeft:SetTextColor(dim[1], dim[2], dim[3], 1.0)
    end

    if S.panelFrame.footerRight then
        if summary.readyCount > 0 and summary.readyCost > 0 then
            local costStr = FormatMoney(summary.readyCost) or ""
            S.panelFrame.footerRight:SetText("ready: " .. costStr)
            if playerMoney < summary.readyCost then
                S.panelFrame.footerRight:SetTextColor(COLORS.RED[1], COLORS.RED[2], COLORS.RED[3], 1.0)
            else
                S.panelFrame.footerRight:SetTextColor(COLORS.WHITE[1], COLORS.WHITE[2], COLORS.WHITE[3], 1.0)
            end
        elseif summary.readyCount > 0 then
            S.panelFrame.footerRight:SetText("visit class trainer for prices")
            S.panelFrame.footerRight:SetTextColor(dim[1], dim[2], dim[3], 1.0)
        elseif S.filterMode == "upcoming" and summary.upcomingCost > 0 then
            S.panelFrame.footerRight:SetText("total: " .. (FormatMoney(summary.upcomingCost) or ""))
            S.panelFrame.footerRight:SetTextColor(dim[1], dim[2], dim[3], 1.0)
        else
            S.panelFrame.footerRight:SetText("")
        end
    end
end

local function EnsureCatalogFresh()
    if S.catalogDirty then
        RebuildCatalog()
        UpdateAllToggleVisuals()
    end
end

function trainerModule.RenderView()
    EnsureCatalogFresh()

    if IsInCombat() or not S.panelFrame or not S.panelFrame:IsShown() or not S.panelFrame.scrollChild then
        return
    end

    RebuildFilteredEntries(S.drawerSearchText, drawerFilteredEntries)
    pal = (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or EMPTY_PALETTE
    scrollChild = S.panelFrame.scrollChild
    activeRowCount = 0
    cursorY = -4

    local playerMoney = (GetMoney and GetMoney()) or 0
    if issecretvalue(playerMoney) or type(playerMoney) ~= "number" then playerMoney = 0 end

    UpdateFilterControls()
    UpdateSubtitleAndFooter(playerMoney)

    if #drawerFilteredEntries == 0 then
        if S.panelFrame.emptyText then
            if S.drawerSearchText ~= "" or S.activeSpecFilter then
                S.panelFrame.emptyText:SetText("no matching trainer spells")
            elseif S.filterMode == "ready" then
                S.panelFrame.emptyText:SetText("no spells ready to train")
            elseif S.filterMode == "upcoming" then
                S.panelFrame.emptyText:SetText("no upcoming class spells")
            else
                S.panelFrame.emptyText:SetText("all class spells learned")
            end
            S.panelFrame.emptyText:Show()
        end
    else
        if S.panelFrame.emptyText then
            S.panelFrame.emptyText:Hide()
        end

        -- Pre-calculate per-group counts & costs for clean section headers
        local readyShownCount = 0
        local readyShownCost = 0
        local readyMissing = false
        for i = 1, #drawerFilteredEntries do
            local e = drawerFilteredEntries[i]
            if e.isReady then
                readyShownCount = readyShownCount + 1
                if e.cost and e.cost > 0 then
                    readyShownCost = readyShownCost + e.cost
                else
                    readyMissing = true
                end
            end
        end

        local renderedReadyHeader = false
        local currentLevelGroup = nil

        for i = 1, #drawerFilteredEntries do
            local e = drawerFilteredEntries[i]
            if e.isReady then
                if not renderedReadyHeader then
                    renderedReadyHeader = true
                    local rightHdr = (readyShownCost > 0 and not readyMissing) and FormatMoney(readyShownCost) or nil
                    RenderHeaderRow(string_format("ready now (%d)", readyShownCount), rightHdr, true)
                end
                RenderSpellRow(e, playerMoney)
            else
                if currentLevelGroup ~= e.levelLearned then
                    currentLevelGroup = e.levelLearned
                    local lvlCount = 0
                    local lvlCost = 0
                    local lvlMissing = false
                    for k = i, #drawerFilteredEntries do
                        local nextE = drawerFilteredEntries[k]
                        if not nextE.isReady and nextE.levelLearned == currentLevelGroup then
                            lvlCount = lvlCount + 1
                            if nextE.cost and nextE.cost > 0 then
                                lvlCost = lvlCost + nextE.cost
                            else
                                lvlMissing = true
                            end
                        else
                            break
                        end
                    end
                    local rightHdr = (lvlCost > 0 and not lvlMissing) and FormatMoney(lvlCost)
                        or string_format("%d %s", lvlCount, lvlCount == 1 and "spell" or "spells")
                    RenderHeaderRow(string_format("level %d", currentLevelGroup), rightHdr, false)
                end
                RenderSpellRow(e, playerMoney)
            end
        end
    end

    for i = activeRowCount + 1, #allRows do
        allRows[i]:Hide()
    end

    local totalHeight = math_max(1, -cursorY + 8)
    if scrollChild:GetHeight() ~= totalHeight then
        scrollChild:SetHeight(totalHeight)
    end
end

local function RefreshOpenTrainerViews()
    if S.panelFrame and S.panelFrame:IsShown() then
        trainerModule.RenderView()
    end
    if S.sbPageFrame and S.sbPageFrame:IsShown() and RenderSpellBookTrainerPage then
        RenderSpellBookTrainerPage()
    end
end

local function SelectFilterMode(newMode)
    if S.filterMode == newMode then return end
    S.filterMode = newMode
    if SfuiDB then SfuiDB.trainerPanelFilter = newMode end
    if S.panelFrame and S.panelFrame.scrollFrame then
        S.panelFrame.scrollFrame:SetVerticalScroll(0)
    end
    S.spellBookCurrentPage = 1
    RefreshOpenTrainerViews()
end

local function CycleSpecFilter(mouseButton)
    if mouseButton == "RightButton" or #categoryList == 0 then
        S.activeSpecFilter = nil
    else
        if not S.activeSpecFilter then
            S.activeSpecFilter = categoryList[1]
        else
            local nextIdx = nil
            for i = 1, #categoryList do
                if categoryList[i] == S.activeSpecFilter then
                    nextIdx = i + 1
                    break
                end
            end
            S.activeSpecFilter = (nextIdx and nextIdx <= #categoryList) and categoryList[nextIdx] or nil
        end
    end
    if S.panelFrame and S.panelFrame.scrollFrame then
        S.panelFrame.scrollFrame:SetVerticalScroll(0)
    end
    S.spellBookCurrentPage = 1
    RefreshOpenTrainerViews()
end


I.COLORS                     = COLORS
I.EMPTY_PALETTE              = EMPTY_PALETTE
I.FILTER_KEYS                = FILTER_KEYS
I.BOOK_ICON                  = BOOK_ICON
I.PANEL_WIDTH                = PANEL_WIDTH
I.PANEL_HEIGHT               = PANEL_HEIGHT
I.DEBOUNCE_KEY               = DEBOUNCE_KEY
I.MONEY_DEBOUNCE_KEY         = MONEY_DEBOUNCE_KEY
I.DEBOUNCE_DELAY             = DEBOUNCE_DELAY
I.TRAINER_SCAN_DEBOUNCE_KEY  = TRAINER_SCAN_DEBOUNCE_KEY
I.TRAINER_SCAN_DELAY         = TRAINER_SCAN_DELAY
I.scratch                    = scratch
I.summary                    = summary
I.categoryList               = categoryList
I.drawerFilteredEntries      = drawerFilteredEntries
I.sbFilteredEntries          = sbFilteredEntries
I.IsInCombat                 = IsInCombat
I.FormatMoney                = FormatMoney
I.ScanOpenClassTrainer       = ScanOpenClassTrainer
I.RebuildCatalog             = RebuildCatalog
I.RebuildFilteredEntries     = RebuildFilteredEntries
I.EnsureCatalogFresh         = EnsureCatalogFresh
I.ResolveDesiredHost         = ResolveDesiredHost
I.SavePosition               = SavePosition
I.RestorePosition            = RestorePosition
I.GetVisibleClassicEraHost   = GetVisibleClassicEraHost
I.IsForeverSpellBookVisible  = IsForeverSpellBookVisible
I.UpdateAllToggleVisuals     = UpdateAllToggleVisuals
I.StylePillButton            = StylePillButton
I.RowOnEnter                 = RowOnEnter
I.RowOnLeave                 = RowOnLeave
I.RowOnClick                 = RowOnClick
I.SelectFilterMode           = SelectFilterMode
I.CycleSpecFilter            = CycleSpecFilter
I.RefreshOpenTrainerViews    = RefreshOpenTrainerViews
