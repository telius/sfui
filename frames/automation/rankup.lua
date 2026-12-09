local addonName, addon = ...
sfui = sfui or {}
sfui.rankup = {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/automation/rankup.lua
--  Automatic Spell & Pet Spell Rank Upgrade on Action Bars (Camelot / Classic)
--
--  * Scans slots 1-180 (player + stance/bonus/page bars), skipping macros.
--  * Uses C_SpellBook.IsSpellBookItemLowRank when available (Camelot 16001)
--    with a rank-subtext parser fallback for Classic Era (11509).
--  * Tracks highest seen spellID per character GUID and per pet (family:name)
--    in SfuiDB.spellUprankKnown so intentional downranks stay untouched across
--    reloads and sessions.
--  * Defers bar swaps until out of combat and cursor is empty.
-- ══════════════════════════════════════════════════════════════════════════════

if not (sfui.isCamelot or sfui.isClassic) then return end

local _G                    = _G
local InCombatLockdown      = _G.InCombatLockdown
local ClearCursor           = _G.ClearCursor
local PlaceAction           = _G.PlaceAction
local GetActionInfo         = _G.GetActionInfo
local GetCursorInfo         = _G.GetCursorInfo
local UnitGUID              = _G.UnitGUID
local UnitCreatureFamily    = _G.UnitCreatureFamily
local UnitName              = _G.UnitName
local C_Spell               = _G.C_Spell
local C_SpellBook           = _G.C_SpellBook
local C_ActionBar           = _G.C_ActionBar
local C_SpecializationInfo  = _G.C_SpecializationInfo
local Enum                  = _G.Enum
local tonumber              = _G.tonumber
local string_format         = _G.string.format
local string_lower          = _G.string.lower
local string_match          = _G.string.match
local next, pairs           = _G.next, _G.pairs

local MAX_ACTION_SLOT       = 180
local SCAN_DEBOUNCE         = 0.15

local BANK_PLAYER           = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 1
local BANK_PET              = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet) or 2
local SPELL_ITEM_TYPE       = (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or 1

local hasModernLowRank      = (C_SpellBook
    and C_SpellBook.IsSpellBookItemLowRank
    and C_SpellBook.GetNumSpellBookSkillLines
    and C_SpellBook.GetSpellBookSkillLineInfo
    and C_SpellBook.GetSpellBookItemInfo) and true or false
local hasIsHighestSpellRank = (C_ActionBar and _G.type(C_ActionBar.IsHighestSpellRank) == "function") and true or false

local pendingPlayer         = {} -- oldSpellID -> newSpellID
local pendingPet            = {} -- oldSpellID -> newSpellID
local petSlots              = {} -- petSpellID -> pet spellbook slotIndex
local isScanning            = false
local petDirty              = false
local active                = false
local cursorRegistered      = false
local OnRankupEvent

local function GetAccentPrefix()
    local cyan = (sfui.config and sfui.config.colors and sfui.config.colors.cyan) or { 0, 1, 1 }
    return "|cff" .. sfui.colors.rgb_to_hex(cyan[1] or 0, cyan[2] or 1, cyan[3] or 1)
end

local GetSpellNameSafe = sfui.common.get_spell_name

local function GetSpellSubtextSafe(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellSubtext then
        local sub = C_Spell.GetSpellSubtext(spellID)
        if sub and sub ~= "" then return sub end
    end
    if _G.GetSpellSubtext then
        local sub = _G.GetSpellSubtext(spellID)
        if sub and sub ~= "" then return sub end
    end
    return nil
end

local function ParseRankNumber(subtext)
    if not subtext or subtext == "" then return 0 end
    local r = string_match(subtext, "(%d+)")
    return tonumber(r) or 0
end

local function get_active_spec_group()
    local idx = (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup
            and C_SpecializationInfo.GetActiveSpecGroup())
        or (_G.GetActiveSpecGroup and _G.GetActiveSpecGroup())
        or (_G.GetActiveTalentGroup and _G.GetActiveTalentGroup())
    if _G.type(idx) == "number" and idx >= 1 then
        return idx
    end
    return 1
end

local function GetCharStore()
    local guid = UnitGUID and UnitGUID("player")
    if not guid or not _G.SfuiDB then return nil end
    local root = _G.SfuiDB.spellUprankKnown
    if not root then
        root = {}
        _G.SfuiDB.spellUprankKnown = root
    end
    local charStore = root[guid]
    if not charStore then
        charStore = { player = {}, pets = {}, specs = { [1] = {}, [2] = {} } }
        root[guid] = charStore
    else
        if not charStore.player then charStore.player = {} end
        if not charStore.pets then charStore.pets = {} end
        if not charStore.specs then
            local specs = { [1] = {}, [2] = {} }
            for spellName, bestID in pairs(charStore.player) do
                specs[1][spellName] = bestID
                specs[2][spellName] = bestID
            end
            charStore.specs = specs
        end
    end
    return charStore
end

local function GetSpecKnown(store, specIdx)
    if not store then return nil end
    store.specs = store.specs or {}
    local s = store.specs[specIdx]
    if not s then
        s = {}
        store.specs[specIdx] = s
    end
    return s
end

local function GetPetKey()
    local family = UnitCreatureFamily and UnitCreatureFamily("pet")
    local name = UnitName and UnitName("pet")
    local unknown = _G.UNKNOWNOBJECT or "Unknown"
    if not family or family == "" or family == unknown then return nil end
    if not name or name == "" or name == unknown then return nil end
    return family .. ":" .. name
end

local function IsPlayerSpellKnown(spellID)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        return C_SpellBook.IsSpellKnown(spellID)
    end
    if _G.IsPlayerSpell then
        return _G.IsPlayerSpell(spellID)
    end
    if _G.IsSpellKnown then
        return _G.IsSpellKnown(spellID)
    end
    return false
end

local function CollectPlayerBook(highestByName, lowRanksByName)
    if hasModernLowRank then
        local numLines = C_SpellBook.GetNumSpellBookSkillLines()
        for tab = 1, numLines do
            local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
            if line and not line.shouldHide and not line.isGuild then
                local offset = line.itemIndexOffset or 0
                local numItems = line.numSpellBookItems or 0
                for i = 1, numItems do
                    local slot = offset + i
                    local info = C_SpellBook.GetSpellBookItemInfo(slot, BANK_PLAYER)
                    if info and not info.isPassive
                        and info.itemType == SPELL_ITEM_TYPE and info.spellID and info.name then
                        local isLow = C_SpellBook.IsSpellBookItemLowRank(slot, BANK_PLAYER)
                            or (hasIsHighestSpellRank and not C_ActionBar.IsHighestSpellRank(info.spellID))
                        if isLow then
                            local list = lowRanksByName[info.name]
                            if not list then
                                list = {}
                                lowRanksByName[info.name] = list
                            end
                            list[info.spellID] = true
                        else
                            highestByName[info.name] = info.spellID
                        end
                    end
                end
            end
        end
        return
    end

    if _G.GetNumSpellTabs then
        local bestRankByName = {}
        local allByName = {}
        local bookType = _G.BOOKTYPE_SPELL or "spell"
        local numTabs = _G.GetNumSpellTabs()
        for tab = 1, numTabs do
            local _, _, offset, numSpells = _G.GetSpellTabInfo(tab)
            for slot = (offset or 0) + 1, (offset or 0) + (numSpells or 0) do
                local slotType, spellID = _G.GetSpellBookItemInfo(slot, bookType)
                local spellName, subName = _G.GetSpellBookItemName(slot, bookType)
                if slotType == "SPELL" and spellID and spellName then
                    if hasIsHighestSpellRank then
                        if C_ActionBar.IsHighestSpellRank(spellID) then
                            highestByName[spellName] = spellID
                        else
                            local list = lowRanksByName[spellName]
                            if not list then
                                list = {}
                                lowRanksByName[spellName] = list
                            end
                            list[spellID] = true
                        end
                    else
                        local rank = ParseRankNumber(subName or GetSpellSubtextSafe(spellID))
                        if rank > 0 then
                            local list = allByName[spellName]
                            if not list then
                                list = {}
                                allByName[spellName] = list
                            end
                            list[spellID] = true
                            if not bestRankByName[spellName] or rank > bestRankByName[spellName] then
                                bestRankByName[spellName] = rank
                                highestByName[spellName] = spellID
                            end
                        end
                    end
                end
            end
        end
        if not hasIsHighestSpellRank then
            for name, bestID in pairs(highestByName) do
                local allIDs = allByName[name]
                if allIDs then
                    local lowList = {}
                    for sid in pairs(allIDs) do
                        if sid ~= bestID then
                            lowList[sid] = true
                        end
                    end
                    if next(lowList) then
                        lowRanksByName[name] = lowList
                    end
                end
            end
        end
    end
end

local function CollectPetBook(highestByName, lowRanksByName)
    for k in pairs(petSlots) do petSlots[k] = nil end

    local numPet = (C_SpellBook and C_SpellBook.HasPetSpells and C_SpellBook.HasPetSpells())
        or (_G.HasPetSpells and _G.HasPetSpells())
    if not numPet or numPet <= 0 then return false end

    if hasModernLowRank then
        for slot = 1, numPet do
            local info = C_SpellBook.GetSpellBookItemInfo(slot, BANK_PET)
            if info and not info.isPassive and info.spellID and info.name then
                petSlots[info.spellID] = slot
                if C_SpellBook.IsSpellBookItemLowRank(slot, BANK_PET) then
                    local list = lowRanksByName[info.name]
                    if not list then
                        list = {}
                        lowRanksByName[info.name] = list
                    end
                    list[info.spellID] = true
                else
                    highestByName[info.name] = info.spellID
                end
            end
        end
        return true
    end

    if _G.GetSpellBookItemInfo and _G.GetSpellBookItemName then
        local bookType = _G.BOOKTYPE_PET or "pet"
        local bestRankByName = {}
        local allByName = {}
        for slot = 1, numPet do
            local slotType, spellID = _G.GetSpellBookItemInfo(slot, bookType)
            local spellName, subName = _G.GetSpellBookItemName(slot, bookType)
            if (slotType == "PETACTION" or slotType == "SPELL") and spellID and spellName then
                petSlots[spellID] = slot
                local rank = ParseRankNumber(subName or GetSpellSubtextSafe(spellID))
                if rank > 0 then
                    local list = allByName[spellName]
                    if not list then
                        list = {}
                        allByName[spellName] = list
                    end
                    list[spellID] = true
                    if not bestRankByName[spellName] or rank > bestRankByName[spellName] then
                        bestRankByName[spellName] = rank
                        highestByName[spellName] = spellID
                    end
                end
            end
        end
        for name, bestID in pairs(highestByName) do
            local allIDs = allByName[name]
            if allIDs then
                local lowList = {}
                for sid in pairs(allIDs) do
                    if sid ~= bestID then
                        lowList[sid] = true
                    end
                end
                if next(lowList) then
                    lowRanksByName[name] = lowList
                end
            end
        end
        return true
    end

    return false
end

local function ReconcileBook(known, highestByName, lowRanksByName, pending, forceAll, incrementalOut)
    local isFirstScan = (next(known) == nil)
    for spellName, bestID in pairs(highestByName) do
        local prevID = known[spellName]
        if isFirstScan or forceAll then
            local lows = lowRanksByName[spellName]
            if lows then
                for lowID in pairs(lows) do
                    pending[lowID] = bestID
                end
            end
        elseif prevID and prevID ~= bestID then
            for oldID, targetID in pairs(pending) do
                if targetID == prevID then
                    pending[oldID] = bestID
                end
            end
            pending[prevID] = bestID
            if incrementalOut then
                for oldID, targetID in pairs(incrementalOut) do
                    if targetID == prevID then
                        incrementalOut[oldID] = bestID
                    end
                end
                incrementalOut[prevID] = bestID
            end
        end
        known[spellName] = bestID
    end
end

local function BuildFullRankUpgradeMap(highestByName, lowRanksByName)
    local out = {}
    for spellName, bestID in pairs(highestByName) do
        local lows = lowRanksByName[spellName]
        if lows then
            for lowID in pairs(lows) do
                if lowID ~= bestID then
                    out[lowID] = bestID
                end
            end
        end
    end
    return out
end

local function ScanBooks(forceAll)
    local store = GetCharStore()
    if not store then return end

    local specKnown = GetSpecKnown(store, get_active_spec_group()) or store.player
    local pHighest, pLows, incremental = {}, {}, {}
    CollectPlayerBook(pHighest, pLows)
    ReconcileBook(specKnown, pHighest, pLows, pendingPlayer, forceAll, incremental)
    for k, v in pairs(pHighest) do
        store.player[k] = v
    end

    if next(incremental) ~= nil and sfui.actionbars and sfui.actionbars.presets
        and sfui.actionbars.presets.ApplyRankUpgrades then
        sfui.actionbars.presets.ApplyRankUpgrades(incremental, nil)
    end

    local petKey = GetPetKey()
    if petKey then
        local petHighest, petLows = {}, {}
        if CollectPetBook(petHighest, petLows) then
            local petStore = store.pets[petKey]
            if not petStore then
                petStore = {}
                store.pets[petKey] = petStore
            end
            ReconcileBook(petStore, petHighest, petLows, pendingPet, forceAll)
            petDirty = false
        end
    else
        for k in pairs(pendingPet) do pendingPet[k] = nil end
    end
end

local function PickupPlayerSpell(spellID)
    if C_Spell and C_Spell.PickupSpell then
        C_Spell.PickupSpell(spellID)
        return
    end
    if _G.PickupSpell then
        _G.PickupSpell(spellID)
    end
end

local function PickupPetSpell(spellID)
    local slot = petSlots[spellID]
    if not slot then return false end
    if C_SpellBook and C_SpellBook.PickupSpellBookItem then
        C_SpellBook.PickupSpellBookItem(slot, BANK_PET)
        return true
    end
    if _G.PickupSpellBookItem then
        _G.PickupSpellBookItem(slot, _G.BOOKTYPE_PET or "pet")
        return true
    end
    return false
end

local function ReportUpgrade(spellName, slot)
    if sfui.common and sfui.common.print then
        local cc = GetAccentPrefix()
        local label = spellName and string_lower(spellName) or "spell"
        sfui.common.print(string_format("upgraded %s%s|r on action slot %d.", cc, label, slot))
    end
end

local function UnregisterCursorWatch()
    if cursorRegistered and sfui.events and sfui.events.UnregisterEvent then
        sfui.events.UnregisterEvent("CURSOR_CHANGED", OnRankupEvent)
    end
    cursorRegistered = false
end

local function UpgradeBars()
    if not (next(pendingPlayer) or next(pendingPet)) then
        UnregisterCursorWatch()
        return 0, nil
    end

    if InCombatLockdown and InCombatLockdown() then
        if sfui.safety and sfui.safety.DeferOutOfCombat then
            sfui.safety.DeferOutOfCombat("rankup_upgrade", sfui.safety.OOC_P1, UpgradeBars)
        end
        return 0, "combat"
    end

    if GetCursorInfo and GetCursorInfo() then
        if not cursorRegistered and sfui.events and sfui.events.RegisterEvent then
            cursorRegistered = true
            sfui.events.RegisterEvent("CURSOR_CHANGED", OnRankupEvent)
        end
        return 0, "cursor"
    end

    UnregisterCursorWatch()

    local hasPet = (C_SpellBook and C_SpellBook.HasPetSpells and C_SpellBook.HasPetSpells())
        or (_G.HasPetSpells and _G.HasPetSpells())

    local upgradedCount = 0
    for action = 1, MAX_ACTION_SLOT do
        local actionType, id = GetActionInfo(action)
        if actionType == "spell" and id and id > 0 then
            local newID = pendingPlayer[id]
            local canUpgradePlayer = newID and newID ~= id and IsPlayerSpellKnown(newID)
                and ((not hasIsHighestSpellRank) or (not C_ActionBar.IsHighestSpellRank(id) and C_ActionBar.IsHighestSpellRank(newID)))
            if canUpgradePlayer then
                ClearCursor()
                PickupPlayerSpell(newID)
                if GetCursorInfo and GetCursorInfo() == "spell" then
                    PlaceAction(action)
                    ClearCursor()
                    ReportUpgrade(GetSpellNameSafe(newID), action)
                    upgradedCount = upgradedCount + 1
                else
                    ClearCursor()
                end
            else
                local petNew = pendingPet[id]
                if petNew and petNew ~= id and not IsPlayerSpellKnown(id) and petSlots[petNew] then
                    ClearCursor()
                    if PickupPetSpell(petNew) then
                        PlaceAction(action)
                        ClearCursor()
                        ReportUpgrade(GetSpellNameSafe(petNew), action)
                        upgradedCount = upgradedCount + 1
                    else
                        ClearCursor()
                    end
                end
            end
        end
    end

    for k in pairs(pendingPlayer) do pendingPlayer[k] = nil end
    if not hasPet or not petDirty then
        for k in pairs(pendingPet) do pendingPet[k] = nil end
    end

    if upgradedCount > 0 and sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_SPELLS_RANK_UPDATED")
    end
    return upgradedCount, nil
end

function sfui.rankup.ScanAndUpgrade(forceAll)
    if _G.SfuiDB and _G.SfuiDB.autoRankUp == false then return end
    if not _G.SfuiDB then return end
    ScanBooks(forceAll == true)
    UpgradeBars()
end

function sfui.rankup.UpgradeAllBarsAndPresets()
    if not _G.SfuiDB then return 0, 0, 0 end

    local pHighest, pLows = {}, {}
    CollectPlayerBook(pHighest, pLows)
    local allLowToHigh = BuildFullRankUpgradeMap(pHighest, pLows)

    ScanBooks(true)
    local liveCount, deferred = UpgradeBars()

    local savedSlots, savedLayouts = 0, 0
    if sfui.actionbars and sfui.actionbars.presets
        and sfui.actionbars.presets.ApplyRankUpgrades then
        savedSlots, savedLayouts = sfui.actionbars.presets.ApplyRankUpgrades(allLowToHigh, pHighest)
    end

    local store = GetCharStore()
    if store and store.specs then
        for _, specKnown in pairs(store.specs) do
            if _G.type(specKnown) == "table" then
                for k, v in pairs(pHighest) do
                    specKnown[k] = v
                end
            end
        end
    end

    if (liveCount > 0 or savedSlots > 0) and sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_SPELLS_RANK_UPDATED")
    end

    if sfui.common and sfui.common.print then
        if deferred == "combat" or deferred == "cursor" then
            local msg = (savedSlots > 0)
                and string_format("rank-up: upgraded %d saved/dual-spec slot(s) across %d layout(s); live bars queued (%s).", savedSlots, savedLayouts, deferred)
                or string_format("rank-up: live bars queued (%s); no saved preset changes needed.", deferred)
            sfui.common.print(msg)
        elseif liveCount > 0 or savedSlots > 0 then
            sfui.common.print(string_format("rank-up: upgraded %d live slot(s) and %d saved/dual-spec slot(s) across %d layout(s).", liveCount, savedSlots, savedLayouts))
        else
            sfui.common.print("rank-up: all live and saved/dual-spec bars are already max rank.")
        end
    end

    return liveCount, savedSlots, savedLayouts
end

local function RequestScan(forceAll, delayOverride)
    if _G.SfuiDB and _G.SfuiDB.autoRankUp == false then return end
    isScanning = true
    sfui.common.debounce("rankup_scan", delayOverride or SCAN_DEBOUNCE, function()
        isScanning = false
        if not forceAll and sfui.actionbars and sfui.actionbars.presets
            and sfui.actionbars.presets.IsSwapInProgress
            and sfui.actionbars.presets.IsSwapInProgress() then
            return
        end
        sfui.rankup.ScanAndUpgrade(forceAll)
    end)
end

local function SetActive(enable)
    if enable == active then return end
    active = enable
    if enable then
        if sfui.events and sfui.events.RegisterEvent then
            sfui.events.RegisterEvent("SPELLS_CHANGED", OnRankupEvent)
            sfui.events.RegisterEvent("UNIT_PET", OnRankupEvent)
            sfui.events.RegisterEvent("PET_BAR_UPDATE", OnRankupEvent)
            sfui.events.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", OnRankupEvent)
            sfui.events.RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED", OnRankupEvent)
        end
        if sfui.events and sfui.events.RegisterMessage then
            sfui.events.RegisterMessage("SFUI_ACTIONBAR_PRESETS_RESTORED", OnRankupEvent)
        end
        RequestScan(false)
    else
        if sfui.events and sfui.events.UnregisterEvent then
            sfui.events.UnregisterEvent("SPELLS_CHANGED", OnRankupEvent)
            sfui.events.UnregisterEvent("UNIT_PET", OnRankupEvent)
            sfui.events.UnregisterEvent("PET_BAR_UPDATE", OnRankupEvent)
            sfui.events.UnregisterEvent("ACTIVE_TALENT_GROUP_CHANGED", OnRankupEvent)
            sfui.events.UnregisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED", OnRankupEvent)
        end
        if sfui.events and sfui.events.UnregisterMessage then
            sfui.events.UnregisterMessage("SFUI_ACTIONBAR_PRESETS_RESTORED", OnRankupEvent)
        end
        UnregisterCursorWatch()
        isScanning = false
        sfui.common.cancel_debounce("rankup_scan")
        for k in pairs(pendingPlayer) do pendingPlayer[k] = nil end
        for k in pairs(pendingPet) do pendingPet[k] = nil end
        petDirty = false
    end
end

OnRankupEvent = function(event, arg1)
    if event == "PLAYER_ENTERING_WORLD" then
        SetActive(not (_G.SfuiDB and _G.SfuiDB.autoRankUp == false))
        if active then RequestScan(false) end
        return
    elseif event == "CURSOR_CHANGED" then
        UpgradeBars()
        return
    elseif event == "UNIT_PET" then
        if arg1 == "player" then
            petDirty = true
            RequestScan(false)
        end
        return
    elseif event == "PET_BAR_UPDATE" then
        if petDirty then RequestScan(false) end
        return
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "ACTIVE_COMBAT_CONFIG_CHANGED" then
        RequestScan(false, 0.45)
        return
    elseif event == "SFUI_ACTIONBAR_PRESETS_RESTORED" then
        RequestScan(false, 0.10)
        return
    elseif event == "SPELLS_CHANGED" then
        RequestScan(false)
    end
end
if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", OnRankupEvent)
end

sfui.rankup.OnInit = function()
    if _G.SfuiDB and _G.SfuiDB.autoRankUp == nil then
        _G.SfuiDB.autoRankUp = true
    end
end

sfui.rankup.OnEnable = function()
    sfui.rankup.OnInit()
    SetActive(not (_G.SfuiDB and _G.SfuiDB.autoRankUp == false))
end

sfui.rankup.OnSettingsChanged = function()
    SetActive(not (_G.SfuiDB and _G.SfuiDB.autoRankUp == false))
end

function sfui.rankup.IsLowRankSpell(spellID)
    if not hasIsHighestSpellRank or _G.type(spellID) ~= "number" or spellID <= 0 then
        return false
    end
    return not C_ActionBar.IsHighestSpellRank(spellID)
end

local _rankDebug = {}
function sfui.rankup_debug_info()
    _rankDebug.enabled = (_G.SfuiDB and _G.SfuiDB.autoRankUp ~= false) or false
    _rankDebug.isScanning = isScanning
    _rankDebug.modernAPI = hasModernLowRank
    _rankDebug.hasIsHighestSpellRank = hasIsHighestSpellRank
    return _rankDebug
end

sfui.rankup.GetDebugInfo = sfui.rankup_debug_info

sfui.RegisterModule("rankup", sfui.rankup)
