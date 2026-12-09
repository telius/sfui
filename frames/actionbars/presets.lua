local addonName, addon       = ...
---@diagnostic disable: undefined-global, undefined-field
sfui                         = sfui or {}
sfui.actionbars              = sfui.actionbars or {}
sfui.actionbars.presets      = sfui.actionbars.presets or {}

local presets                = sfui.actionbars.presets

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/actionbars/presets.lua
--  Action Bar Presets, Per-Spec Auto-Save/Restore & Shared Utility Bars
--  Compatible with Retail (12.1.0+) and Camelot / Classic Forever (1.60.1+)
-- ══════════════════════════════════════════════════════════════════════════════

local _G                     = _G
local type                   = _G.type
local pairs                  = _G.pairs
local next                   = _G.next
local tostring               = _G.tostring
local tonumber               = _G.tonumber
local string_byte            = string.byte
local string_format          = string.format
local string_lower           = string.lower
local table_insert           = table.insert
local table_sort             = table.sort
local math_floor             = math.floor
local InCombatLockdown       = _G.InCombatLockdown
local ClearCursor            = _G.ClearCursor
local GetCursorInfo          = _G.GetCursorInfo
local GetActionInfo          = _G.GetActionInfo
local PickupAction           = _G.PickupAction
local PlaceAction            = _G.PlaceAction
local GetTime                = _G.GetTime
local time                   = _G.time
local UnitGUID               = _G.UnitGUID
local UnitName               = _G.UnitName
local GetRealmName           = _G.GetRealmName
local C_Timer                = _G.C_Timer
local C_Spell                = _G.C_Spell
local C_SpellBook            = _G.C_SpellBook
local C_Item                 = _G.C_Item
local C_EquipmentSet         = _G.C_EquipmentSet
local C_MountJournal         = _G.C_MountJournal
local C_PetJournal           = _G.C_PetJournal
local C_SpecializationInfo   = _G.C_SpecializationInfo
local Enum                   = _G.Enum
local hooksecurefunc         = _G.hooksecurefunc

local MAX_ACTION_SLOT        = 120
local SLOTS_PER_BAR          = 12
local AUTO_SAVE_DEBOUNCE     = 1.0
local SPEC_SWAP_SETTLE_DELAY = 0.35
local SPEC_SWAP_BUMP_DELAY   = 0.25
local SPEC_SWAP_MAX_WAIT     = 1.0
local SPEC_RETRY_DELAY       = 0.8
local RESTORE_ECHO_COOLDOWN  = 0.6

local BANK_PLAYER            = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 1
local SPELL_ITEM_TYPE        = (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or 1
local FLYOUT_ITEM_TYPE       = (Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Flyout) or 3
local COMP_BOOK_TYPE         = _G.BOOKTYPE_SPELL or "spell"

local isRestoring            = false
local specSwapInProgress     = false
local restoreCooldownUntil   = 0
local swapStartedAt          = 0
local autoSaveGen            = 0
local specRestoreGen         = 0
local lastSeenSpec           = nil
local pendingRestore         = nil
local cursorWatchActive      = false
local retryPending           = false
local retryGen               = 0

local function is_secret(v)
    if sfui.common and sfui.common.issecretvalue then
        return sfui.common.issecretvalue(v)
    end
    if _G.issecretvalue then
        return _G.issecretvalue(v)
    end
    return false
end

local trim_str = sfui.common.trim

local function normalize_name(name)
    local clean = string_lower(trim_str(name))
    if clean == "" then return nil, "empty" end
    if clean == "auto" or clean == "off" then return nil, "reserved" end
    return clean, nil
end

local function print_msg(text)
    if sfui.common and sfui.common.print then
        sfui.common.print(text)
    end
end

local function notify_ui_updated()
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_ACTIONBAR_PRESETS_UPDATED")
    end
end

-- ── Character Storage & Spec Helpers ──────────────────────────────────────────
local function get_char_key()
    if sfui.alts and sfui.alts.GetCurrentCharacterGUID then
        local g = sfui.alts.GetCurrentCharacterGUID()
        if type(g) == "string" and not is_secret(g) and g ~= "" then
            return g
        end
    end
    local guid = UnitGUID and UnitGUID("player")
    if type(guid) == "string" and not is_secret(guid) and guid ~= "" then
        return guid
    end
    local name = UnitName and UnitName("player")
    local realm = GetRealmName and GetRealmName()
    local safeName = (type(name) == "string" and not is_secret(name) and name ~= "") and name or "player"
    local safeRealm = (type(realm) == "string" and not is_secret(realm) and realm ~= "") and realm or "realm"
    return safeName .. "-" .. safeRealm
end

function presets.GetCharDB()
    _G.SfuiDB = _G.SfuiDB or {}
    _G.SfuiDB.actionbarPresets = _G.SfuiDB.actionbarPresets or {}
    local key = get_char_key()
    local db = _G.SfuiDB.actionbarPresets[key]
    if type(db) ~= "table" then
        db = {
            enabled       = true,
            specBindings  = { [1] = "auto", [2] = "auto" },
            sharedBars    = {},
            sharedSlots   = {},
            autoSnapshots = {},
            presets       = {},
        }
        _G.SfuiDB.actionbarPresets[key] = db
    end
    if db.enabled == nil then db.enabled = true end
    db.specBindings  = db.specBindings or { [1] = "auto", [2] = "auto" }
    db.sharedBars    = db.sharedBars or {}
    db.sharedSlots   = db.sharedSlots or {}
    db.autoSnapshots = db.autoSnapshots or {}
    db.presets       = db.presets or {}
    return db
end

function presets.GetActiveSpecIndex()
    if sfui.isRetail then
        local idx = sfui.talents and sfui.talents.get_current_spec_index and sfui.talents.get_current_spec_index()
        if type(idx) == "number" and idx >= 1 then
            return idx
        end
        return 1
    end
    local idx = (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup
            and C_SpecializationInfo.GetActiveSpecGroup())
        or (_G.GetActiveSpecGroup and _G.GetActiveSpecGroup())
        or (_G.GetActiveTalentGroup and _G.GetActiveTalentGroup())
    if type(idx) == "number" and idx >= 1 then
        return idx
    end
    return 1
end

local function resolve_spec_index(event, arg1)
    if not sfui.isRetail then
        if event == "ACTIVE_TALENT_GROUP_CHANGED" and type(arg1) == "number" and arg1 >= 1 then
            return arg1
        end
        if event == "ACTIVE_COMBAT_CONFIG_CHANGED" and type(arg1) == "number"
            and C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
            local numGroups = (_G.GetNumSpecGroups and _G.GetNumSpecGroups()) or 2
            if numGroups < 2 then numGroups = 2 end
            for i = 1, numGroups do
                if C_SpecializationInfo.GetCombatConfigIDForSpecGroup(i) == arg1 then
                    return i
                end
            end
        end
    end
    return presets.GetActiveSpecIndex()
end

function presets.GetSpecList()
    if sfui.isRetail and _G.GetNumSpecializations and _G.GetSpecializationInfo then
        local out = {}
        local n = _G.GetNumSpecializations() or 0
        for i = 1, n do
            local _, name = _G.GetSpecializationInfo(i)
            out[#out + 1] = {
                index = i,
                label = (type(name) == "string" and name ~= "") and string_lower(name) or ("spec " .. i),
            }
        end
        if #out > 0 then return out end
    end
    return {
        { index = 1, label = "spec 1" },
        { index = 2, label = "spec 2" },
    }
end

local function slot_to_bar(slot)
    return math_floor((slot - 1) / SLOTS_PER_BAR) + 1
end

local function is_slot_shared(charDB, slot)
    return charDB and charDB.sharedBars and charDB.sharedBars[slot_to_bar(slot)] == true
end

-- ── Slot Capture, Matching & Pickup ───────────────────────────────────────────
local function get_spell_name(spellID)
    if not spellID then return nil end
    local n = sfui.common.get_spell_name(spellID)
    if type(n) == "string" and not is_secret(n) and n ~= "" then return n end
    return nil
end

local function get_spell_subtext(spellID)
    if not spellID then return nil end
    if C_Spell and C_Spell.GetSpellSubtext then
        local sub = C_Spell.GetSpellSubtext(spellID)
        if type(sub) == "string" and not is_secret(sub) and sub ~= "" then return sub end
    end
    if _G.GetSpellSubtext then
        local sub = _G.GetSpellSubtext(spellID)
        if type(sub) == "string" and not is_secret(sub) and sub ~= "" then return sub end
    end
    return nil
end

local function is_spell_known(spellID)
    if not spellID then return false end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        if C_SpellBook.IsSpellKnown(spellID) then return true end
    end
    if _G.IsPlayerSpell and _G.IsPlayerSpell(spellID) then
        return true
    end
    if _G.IsSpellKnown and _G.IsSpellKnown(spellID) then
        return true
    end
    return false
end

local function hash_macro_body(body)
    if type(body) ~= "string" then return 0 end
    local trimmed = trim_str(body)
    local h = 5381
    for i = 1, #trimmed do
        h = (h * 131 + string_byte(trimmed, i)) % 2147483647
    end
    return h
end

local function capture_slot(slot)
    if not GetActionInfo then return nil end
    local actionType, id, subType = GetActionInfo(slot)
    if is_secret(actionType) or is_secret(id) or is_secret(subType) then
        return nil
    end
    if not actionType or not id then
        return nil
    end

    if actionType == "spell" then
        return {
            t   = "spell",
            id  = id,
            n   = get_spell_name(id),
            sub = get_spell_subtext(id),
        }
    elseif actionType == "macro" then
        local mName, _, mBody
        if _G.GetMacroInfo then
            mName, _, mBody = _G.GetMacroInfo(id)
        end
        if type(mName) == "string" and not is_secret(mName) and mName ~= "" then
            return {
                t = "macro",
                n = mName,
                b = hash_macro_body(mBody),
            }
        end
        return nil
    elseif actionType == "item" then
        return { t = "item", id = id }
    elseif actionType == "equipmentset" then
        local setName = nil
        if type(id) == "string" and id ~= "" then
            setName = id
        elseif C_EquipmentSet and C_EquipmentSet.GetEquipmentSetInfo then
            setName = C_EquipmentSet.GetEquipmentSetInfo(id)
        end
        if type(setName) == "string" and not is_secret(setName) and setName ~= "" then
            return { t = "equipmentset", n = setName }
        end
        return nil
    elseif actionType == "summonmount" then
        return { t = "summonmount", id = id }
    elseif actionType == "summonpet" then
        return { t = "summonpet", id = id }
    elseif actionType == "companion" then
        return { t = "companion", id = id, sub = subType }
    elseif actionType == "flyout" then
        return { t = "flyout", id = id }
    end

    return nil
end

local function slots_equal(cur, desired)
    if cur == nil and desired == nil then return true end
    if cur == nil or desired == nil then return false end
    if cur.t ~= desired.t then return false end

    local kind = desired.t
    if kind == "spell" then
        if cur.id == desired.id then return true end
        if not is_spell_known(desired.id) and desired.n and cur.n and cur.n == desired.n then
            if not desired.sub or desired.sub == "" or cur.sub == desired.sub then
                return true
            end
        end
        return false
    elseif kind == "macro" then
        return cur.n == desired.n and (not desired.b or not cur.b or cur.b == desired.b)
    elseif kind == "equipmentset" then
        return cur.n == desired.n
    else
        return cur.id == desired.id
    end
end

local function pickup_spell_by_id(spellID)
    if not spellID then return false end
    if C_Spell and C_Spell.PickupSpell then
        C_Spell.PickupSpell(spellID)
        if GetCursorInfo and GetCursorInfo() then return true end
    end
    if _G.PickupSpell then
        _G.PickupSpell(spellID)
        if GetCursorInfo and GetCursorInfo() then return true end
    end
    return false
end

local function pickup_spellbook_slot(slotIndex)
    if C_SpellBook and C_SpellBook.PickupSpellBookItem then
        C_SpellBook.PickupSpellBookItem(slotIndex, BANK_PLAYER)
        if GetCursorInfo and GetCursorInfo() then return true end
    end
    if _G.PickupSpellBookItem then
        _G.PickupSpellBookItem(slotIndex, COMP_BOOK_TYPE)
        if GetCursorInfo and GetCursorInfo() then return true end
    end
    return false
end

local function pickup_spell_from_book(spellName, wantedSubtext)
    if type(spellName) ~= "string" or spellName == "" then return false end

    local exactSlot, highestSlot = nil, nil
    local highestSpellID = nil

    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines
        and C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookItemInfo then
        local numLines = C_SpellBook.GetNumSpellBookSkillLines() or 0
        for tab = 1, numLines do
            local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
            if line and not line.shouldHide and not line.isGuild then
                local offset = line.itemIndexOffset or 0
                local numItems = line.numSpellBookItems or 0
                for i = 1, numItems do
                    local slot = offset + i
                    local info = C_SpellBook.GetSpellBookItemInfo(slot, BANK_PLAYER)
                    if info and not info.isPassive and info.itemType == SPELL_ITEM_TYPE
                        and info.name == spellName and info.spellID then
                        if wantedSubtext and wantedSubtext ~= "" and info.subName == wantedSubtext then
                            exactSlot = slot
                            break
                        end
                        local isLow = C_SpellBook.IsSpellBookItemLowRank
                            and C_SpellBook.IsSpellBookItemLowRank(slot, BANK_PLAYER)
                        if not isLow or not highestSlot then
                            highestSlot = slot
                            highestSpellID = info.spellID
                        end
                    end
                end
            end
            if exactSlot then break end
        end
    elseif _G.GetNumSpellTabs and _G.GetSpellTabInfo and _G.GetSpellBookItemInfo then
        local numTabs = _G.GetNumSpellTabs() or 0
        for tab = 1, numTabs do
            local _, _, offset, numSlots = _G.GetSpellTabInfo(tab)
            for i = 1, (numSlots or 0) do
                local slot = (offset or 0) + i
                local itemType, spellID = _G.GetSpellBookItemInfo(slot, COMP_BOOK_TYPE)
                if itemType == "SPELL" and spellID and _G.GetSpellBookItemName then
                    local sName, sSub = _G.GetSpellBookItemName(slot, COMP_BOOK_TYPE)
                    if sName == spellName then
                        if wantedSubtext and wantedSubtext ~= "" and sSub == wantedSubtext then
                            exactSlot = slot
                            break
                        end
                        highestSlot = slot
                        highestSpellID = spellID
                    end
                end
            end
            if exactSlot then break end
        end
    end

    local chosenSlot = exactSlot or highestSlot
    if chosenSlot and pickup_spellbook_slot(chosenSlot) then
        return true
    end
    if highestSpellID and pickup_spell_by_id(highestSpellID) then
        return true
    end
    return false
end

local function find_macro_index(macroName, bodyHash)
    if type(macroName) ~= "string" or macroName == "" then return nil end
    local numGlobal, numChar = 0, 0
    if _G.GetNumMacros then
        numGlobal, numChar = _G.GetNumMacros()
    end

    local nameFallback = nil
    local function check_range(startIdx, endIdx)
        if not _G.GetMacroInfo then return nil end
        for i = startIdx, endIdx do
            local mName, _, mBody = _G.GetMacroInfo(i)
            if mName == macroName then
                if not nameFallback then nameFallback = i end
                if not bodyHash or hash_macro_body(mBody) == bodyHash then
                    return i
                end
            end
        end
        return nil
    end

    local hit = check_range(1, numGlobal or 0) or check_range(121, 120 + (numChar or 0))
    if hit then return hit end
    if nameFallback then return nameFallback end

    if _G.GetMacroIndexByName then
        local idx = _G.GetMacroIndexByName(macroName)
        if idx and idx > 0 then return idx end
    end
    return nil
end

local function pickup_flyout(flyoutID)
    if not flyoutID then return false end
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines
        and C_SpellBook.GetSpellBookSkillLineInfo and C_SpellBook.GetSpellBookItemInfo then
        local numLines = C_SpellBook.GetNumSpellBookSkillLines() or 0
        for tab = 1, numLines do
            local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
            if line and not line.shouldHide and not line.isGuild then
                local offset = line.itemIndexOffset or 0
                local numItems = line.numSpellBookItems or 0
                for i = 1, numItems do
                    local slot = offset + i
                    local info = C_SpellBook.GetSpellBookItemInfo(slot, BANK_PLAYER)
                    if info and info.itemType == FLYOUT_ITEM_TYPE and info.actionID == flyoutID then
                        if pickup_spellbook_slot(slot) then return true end
                    end
                end
            end
        end
    elseif _G.GetNumSpellTabs and _G.GetSpellTabInfo and _G.GetSpellBookItemInfo then
        local numTabs = _G.GetNumSpellTabs() or 0
        for tab = 1, numTabs do
            local _, _, offset, numSlots = _G.GetSpellTabInfo(tab)
            for i = 1, (numSlots or 0) do
                local slot = (offset or 0) + i
                local itemType, actionID = _G.GetSpellBookItemInfo(slot, COMP_BOOK_TYPE)
                if itemType == "FLYOUT" and actionID == flyoutID then
                    if pickup_spellbook_slot(slot) then return true end
                end
            end
        end
    end
    return false
end

local function pickup_entry(entry)
    if type(entry) ~= "table" then return false end
    local kind = entry.t

    if kind == "spell" then
        if entry.id and is_spell_known(entry.id) then
            if pickup_spell_by_id(entry.id) then return true end
        end
        if entry.n and pickup_spell_from_book(entry.n, entry.sub) then
            return true
        end
        return false
    elseif kind == "macro" then
        local idx = find_macro_index(entry.n, entry.b)
        if idx and _G.PickupMacro then
            _G.PickupMacro(idx)
            return GetCursorInfo and (GetCursorInfo() ~= nil) or false
        end
        return false
    elseif kind == "item" then
        if C_Item and C_Item.PickupItem then
            C_Item.PickupItem(entry.id)
        elseif _G.PickupItem then
            _G.PickupItem(entry.id)
        end
        return GetCursorInfo and (GetCursorInfo() ~= nil) or false
    elseif kind == "equipmentset" then
        if C_EquipmentSet and C_EquipmentSet.GetEquipmentSetID and C_EquipmentSet.PickupEquipmentSet then
            local setID = C_EquipmentSet.GetEquipmentSetID(entry.n)
            if setID then
                C_EquipmentSet.PickupEquipmentSet(setID)
                return GetCursorInfo and (GetCursorInfo() ~= nil) or false
            end
        end
        return false
    elseif kind == "summonmount" then
        if C_MountJournal and C_MountJournal.Pickup then
            if entry.id == 268435455 then
                C_MountJournal.Pickup(0)
                if GetCursorInfo and GetCursorInfo() then return true end
            elseif C_MountJournal.GetNumDisplayedMounts and C_MountJournal.GetDisplayedMountInfo then
                local n = C_MountJournal.GetNumDisplayedMounts() or 0
                for i = 1, n do
                    local _, _, _, _, _, _, _, _, _, _, _, mountID = C_MountJournal.GetDisplayedMountInfo(i)
                    if mountID == entry.id then
                        C_MountJournal.Pickup(i)
                        if GetCursorInfo and GetCursorInfo() then return true end
                        break
                    end
                end
            end
            if C_MountJournal.GetMountInfoByID then
                local _, spellID = C_MountJournal.GetMountInfoByID(entry.id)
                if spellID and pickup_spell_by_id(spellID) then return true end
            end
        end
        return false
    elseif kind == "summonpet" then
        if C_PetJournal and C_PetJournal.PickupPet and entry.id then
            C_PetJournal.PickupPet(entry.id)
            return GetCursorInfo and (GetCursorInfo() ~= nil) or false
        end
        return false
    elseif kind == "companion" then
        local sub = entry.sub or "MOUNT"
        if _G.GetNumCompanions and _G.GetCompanionInfo and _G.PickupCompanion then
            local n = _G.GetNumCompanions(sub) or 0
            for i = 1, n do
                local _, _, spellID = _G.GetCompanionInfo(sub, i)
                if spellID == entry.id then
                    _G.PickupCompanion(sub, i)
                    if GetCursorInfo and GetCursorInfo() then return true end
                    break
                end
            end
        end
        if entry.id and pickup_spell_by_id(entry.id) then
            return true
        end
        return false
    elseif kind == "flyout" then
        return pickup_flyout(entry.id)
    end

    return false
end

-- ── Snapshot Builders & Diff-Only Restore Engine ──────────────────────────────
local function capture_shared_bars(charDB)
    if not charDB or not next(charDB.sharedBars) then return end
    for slot = 1, MAX_ACTION_SLOT do
        if is_slot_shared(charDB, slot) then
            charDB.sharedSlots[slot] = capture_slot(slot) or false
        end
    end
end

function presets.SnapshotAllSlots()
    local slots = {}
    for slot = 1, MAX_ACTION_SLOT do
        local e = capture_slot(slot)
        if e then
            slots[slot] = e
        end
    end
    return {
        updatedAt = (time and time()) or 0,
        slots     = slots,
    }
end

local apply_snapshot_diff
local flush_pending_restore

local function on_cursor_changed_for_restore()
    if not pendingRestore then
        if cursorWatchActive and sfui.events and sfui.events.UnregisterEvent then
            sfui.events.UnregisterEvent("CURSOR_CHANGED", on_cursor_changed_for_restore)
        end
        cursorWatchActive = false
        return
    end
    if GetCursorInfo and GetCursorInfo() == nil then
        flush_pending_restore()
    end
end

flush_pending_restore = function()
    if not pendingRestore then return end
    if InCombatLockdown and InCombatLockdown() then
        if sfui.safety and sfui.safety.DeferOutOfCombat then
            sfui.safety.DeferOutOfCombat("actionbars_preset_restore", sfui.safety.OOC_P1, flush_pending_restore)
        end
        return
    end
    if GetCursorInfo and GetCursorInfo() ~= nil then
        if not cursorWatchActive and sfui.events and sfui.events.RegisterEvent then
            cursorWatchActive = true
            sfui.events.RegisterEvent("CURSOR_CHANGED", on_cursor_changed_for_restore)
        end
        return
    end
    if cursorWatchActive and sfui.events and sfui.events.UnregisterEvent then
        sfui.events.UnregisterEvent("CURSOR_CHANGED", on_cursor_changed_for_restore)
    end
    cursorWatchActive = false

    local job = pendingRestore
    pendingRestore = nil
    apply_snapshot_diff(job.targetSlots, job.opts)
end

apply_snapshot_diff = function(targetSlots, opts)
    opts = opts or {}
    if InCombatLockdown and InCombatLockdown() then
        pendingRestore = { targetSlots = targetSlots, opts = opts }
        if sfui.safety and sfui.safety.DeferOutOfCombat then
            sfui.safety.DeferOutOfCombat("actionbars_preset_restore", sfui.safety.OOC_P1, flush_pending_restore)
        end
        return false, "combat"
    end
    if GetCursorInfo and GetCursorInfo() ~= nil then
        pendingRestore = { targetSlots = targetSlots, opts = opts }
        if not cursorWatchActive and sfui.events and sfui.events.RegisterEvent then
            cursorWatchActive = true
            sfui.events.RegisterEvent("CURSOR_CHANGED", on_cursor_changed_for_restore)
        end
        return false, "cursor"
    end

    local charDB = presets.GetCharDB()
    local slotList = opts.onlySlots
    local restored, skipped = 0, 0
    local retrySlots = {}

    isRestoring = true
    for slot = 1, MAX_ACTION_SLOT do
        local inScope = (not slotList) or (slotList[slot] ~= nil)
        if inScope then
            local desired
            local skipSlot = false
            if not opts.includeShared and is_slot_shared(charDB, slot) then
                if opts.sharedOverlay and charDB.sharedSlots[slot] ~= nil then
                    desired = (charDB.sharedSlots[slot] ~= false) and charDB.sharedSlots[slot] or nil
                else
                    skipSlot = true
                end
            elseif slotList then
                desired = slotList[slot] ~= false and slotList[slot] or nil
            else
                desired = targetSlots and targetSlots[slot] or nil
            end

            if not skipSlot then
                local cur = capture_slot(slot)
                if not slots_equal(cur, desired) then
                    if desired == nil then
                        if ClearCursor then ClearCursor() end
                        if PickupAction then PickupAction(slot) end
                        if ClearCursor then ClearCursor() end
                        restored = restored + 1
                    else
                        if ClearCursor then ClearCursor() end
                        if pickup_entry(desired) then
                            if PlaceAction then PlaceAction(slot) end
                            if ClearCursor then ClearCursor() end
                            restored = restored + 1
                        else
                            if ClearCursor then ClearCursor() end
                            skipped = skipped + 1
                            if desired.t == "spell" then
                                retrySlots[slot] = desired
                            end
                        end
                    end
                end
            end
        end
    end
    isRestoring = false
    restoreCooldownUntil = (GetTime and GetTime() or 0) + RESTORE_ECHO_COOLDOWN
    if opts.fromSpecSwap then
        specSwapInProgress = false
    end

    if restored > 0 and sfui.actionbars and sfui.actionbars.UpdateRankBadges then
        sfui.actionbars.UpdateRankBadges()
    end
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_ACTIONBAR_PRESETS_RESTORED", opts.label, restored)
    end

    if opts.allowRetry and next(retrySlots) ~= nil and C_Timer and C_Timer.After then
        retryPending = true
        retryGen = retryGen + 1
        local rGen = retryGen
        C_Timer.After(SPEC_RETRY_DELAY, function()
            if rGen ~= retryGen then return end
            retryPending = false
            apply_snapshot_diff(nil, {
                onlySlots     = retrySlots,
                includeShared = opts.includeShared,
                sharedOverlay = opts.sharedOverlay,
                silent        = true,
                allowRetry    = false,
            })
        end)
    end

    if not opts.silent and (restored > 0 or opts.alwaysReport) then
        local label = opts.label or "preset"
        local suffix = (skipped > 0 and not opts.allowRetry)
            and string_format(" (%d skipped)", skipped)
            or ""
        print_msg(string_format("actionbars: restored '%s' (%d slot(s) updated)%s.", label, restored, suffix))
    end

    return true, restored, skipped
end

-- ── Public Presets & Settings API ─────────────────────────────────────────────
function presets.SavePreset(name, silent)
    local clean, err = normalize_name(name)
    if not clean then
        if not silent then
            if err == "reserved" then
                print_msg("actionbars: 'auto' and 'off' are reserved preset names.")
            else
                print_msg("actionbars: enter a preset name first.")
            end
        end
        return false, err
    end

    local charDB = presets.GetCharDB()
    local snap = presets.SnapshotAllSlots()
    charDB.presets[clean] = snap

    local count = 0
    for _ in pairs(snap.slots) do count = count + 1 end
    if not silent then
        print_msg(string_format("actionbars: saved preset '%s' (%d button(s)).", clean, count))
    end
    notify_ui_updated()
    return true, count
end

function presets.LoadPreset(name, includeShared, silent)
    local clean = normalize_name(name)
    if not clean then
        if not silent then print_msg("actionbars: enter a valid preset name.") end
        return false, "invalid"
    end

    local charDB = presets.GetCharDB()
    local snap = charDB.presets[clean]
    if not snap or type(snap.slots) ~= "table" then
        if not silent then
            print_msg(string_format("actionbars: preset '%s' not found.", clean))
        end
        return false, "missing"
    end

    return apply_snapshot_diff(snap.slots, {
        label         = clean,
        includeShared = includeShared == true,
        silent        = silent == true,
        alwaysReport  = true,
        allowRetry    = false,
        sharedOverlay = false,
    })
end

function presets.DeletePreset(name, silent)
    local clean = normalize_name(name)
    if not clean then return false end

    local charDB = presets.GetCharDB()
    if not charDB.presets[clean] then
        if not silent then
            print_msg(string_format("actionbars: preset '%s' not found.", clean))
        end
        return false
    end

    charDB.presets[clean] = nil
    for specIdx, binding in pairs(charDB.specBindings) do
        if binding == clean then
            charDB.specBindings[specIdx] = "auto"
        end
    end

    if not silent then
        print_msg(string_format("actionbars: deleted preset '%s'.", clean))
    end
    notify_ui_updated()
    return true
end

function presets.GetPresetNames()
    local charDB = presets.GetCharDB()
    local names = {}
    for k, v in pairs(charDB.presets) do
        if type(k) == "string" and type(v) == "table" then
            table_insert(names, k)
        end
    end
    table_sort(names)
    return names
end

function presets.GetPresetSlotCount(name)
    local clean = normalize_name(name)
    if not clean then return 0 end
    local charDB = presets.GetCharDB()
    local snap = charDB.presets[clean]
    if not snap or type(snap.slots) ~= "table" then return 0 end
    local count = 0
    for _ in pairs(snap.slots) do count = count + 1 end
    return count
end

function presets.SetSpecBinding(specIndex, value)
    specIndex = tonumber(specIndex)
    if not specIndex or specIndex < 1 then return false end
    local charDB = presets.GetCharDB()
    local target = string_lower(trim_str(tostring(value or "auto")))
    if target == "" then target = "auto" end
    if target ~= "auto" and target ~= "off" and not charDB.presets[target] then
        return false
    end
    charDB.specBindings[specIndex] = target
    notify_ui_updated()
    return true
end

function presets.GetSpecBinding(specIndex)
    specIndex = tonumber(specIndex) or 1
    local charDB = presets.GetCharDB()
    local val = charDB.specBindings[specIndex]
    if val == nil then return "auto" end
    if val ~= "auto" and val ~= "off" and not charDB.presets[val] then
        return "auto"
    end
    return val
end

function presets.IsBarShared(barIdx)
    barIdx = tonumber(barIdx)
    if not barIdx then return false end
    local charDB = presets.GetCharDB()
    return charDB.sharedBars[barIdx] == true
end

function presets.SetBarShared(barIdx, isShared)
    barIdx = tonumber(barIdx)
    if not barIdx or barIdx < 1 or barIdx > 10 then return false end
    local charDB = presets.GetCharDB()
    if isShared then
        charDB.sharedBars[barIdx] = true
        local startSlot = (barIdx - 1) * SLOTS_PER_BAR + 1
        local endSlot = barIdx * SLOTS_PER_BAR
        for slot = startSlot, endSlot do
            charDB.sharedSlots[slot] = capture_slot(slot) or false
        end
    else
        charDB.sharedBars[barIdx] = nil
    end
    notify_ui_updated()
    return true
end

function presets.IsSwapInProgress()
    return (specSwapInProgress or isRestoring or pendingRestore ~= nil or retryPending) == true
end

local function parse_rank_num(sub)
    if type(sub) ~= "string" or sub == "" then return 0 end
    return tonumber(sub:match("(%d+)")) or 0
end

local function upgrade_slot_table(slotMap, upgradeByID, highestByName)
    if type(slotMap) ~= "table" then return 0 end
    local upgraded = 0
    for _, entry in pairs(slotMap) do
        if type(entry) == "table" and entry.t == "spell" then
            local newID = entry.id and upgradeByID and upgradeByID[entry.id]
            if not newID and highestByName and entry.n then
                local bestID = highestByName[entry.n]
                if bestID and bestID ~= entry.id then
                    local isLow = (sfui.rankup and sfui.rankup.IsLowRankSpell and sfui.rankup.IsLowRankSpell(entry.id))
                        or (parse_rank_num(entry.sub) > 0 and parse_rank_num(get_spell_subtext(bestID)) > parse_rank_num(entry.sub))
                    if isLow then
                        newID = bestID
                    end
                end
            end
            if newID and newID ~= entry.id and is_spell_known(newID) then
                entry.id  = newID
                entry.n   = get_spell_name(newID) or entry.n
                entry.sub = get_spell_subtext(newID) or entry.sub
                upgraded  = upgraded + 1
            end
        end
    end
    return upgraded
end

function presets.ApplyRankUpgrades(upgradeByID, highestByName)
    local charDB = presets.GetCharDB()
    local totalSlots = 0
    local touchedLayouts = 0

    for _, snap in pairs(charDB.autoSnapshots) do
        if type(snap) == "table" and type(snap.slots) == "table" then
            local n = upgrade_slot_table(snap.slots, upgradeByID, highestByName)
            if n > 0 then
                totalSlots = totalSlots + n
                touchedLayouts = touchedLayouts + 1
            end
        end
    end

    for _, snap in pairs(charDB.presets) do
        if type(snap) == "table" and type(snap.slots) == "table" then
            local n = upgrade_slot_table(snap.slots, upgradeByID, highestByName)
            if n > 0 then
                totalSlots = totalSlots + n
                touchedLayouts = touchedLayouts + 1
            end
        end
    end

    local sharedUpgraded = upgrade_slot_table(charDB.sharedSlots, upgradeByID, highestByName)
    if sharedUpgraded > 0 then
        totalSlots = totalSlots + sharedUpgraded
        touchedLayouts = touchedLayouts + 1
    end

    if totalSlots > 0 then
        notify_ui_updated()
    end
    return totalSlots, touchedLayouts
end

function presets.IsEnabled()
    return presets.GetCharDB().enabled ~= false
end

function presets.SetEnabled(val)
    local charDB = presets.GetCharDB()
    charDB.enabled = (val ~= false)
    notify_ui_updated()
end

-- ── Spec-Swap & Auto-Save Lifecycle ───────────────────────────────────────────
local function save_auto_snapshot(specIndex)
    local charDB = presets.GetCharDB()
    if not charDB.enabled then return end
    if presets.GetSpecBinding(specIndex) ~= "auto" then return end
    charDB.autoSnapshots[specIndex] = presets.SnapshotAllSlots()
end

local function schedule_auto_save(delaySec)
    if specSwapInProgress or isRestoring or pendingRestore ~= nil or retryPending then return end
    local charDB = presets.GetCharDB()
    if not charDB.enabled then return end
    autoSaveGen = autoSaveGen + 1
    local gen = autoSaveGen
    local scheduledSpec = lastSeenSpec or presets.GetActiveSpecIndex()
    local function commit()
        if gen ~= autoSaveGen or specSwapInProgress or isRestoring or pendingRestore ~= nil or retryPending then return end
        local activeSpec = presets.GetActiveSpecIndex()
        if activeSpec ~= scheduledSpec or (lastSeenSpec and activeSpec ~= lastSeenSpec) then return end
        save_auto_snapshot(activeSpec)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(delaySec or AUTO_SAVE_DEBOUNCE, commit)
    else
        commit()
    end
end

local function run_spec_restore(targetSpec)
    local charDB = presets.GetCharDB()
    if not charDB.enabled then
        specSwapInProgress = false
        return
    end

    local binding = presets.GetSpecBinding(targetSpec)
    if binding == "off" then
        if next(charDB.sharedBars) ~= nil then
            local ok = apply_snapshot_diff(nil, {
                label         = "shared bars",
                onlySlots     = charDB.sharedSlots,
                includeShared = false,
                silent        = true,
                allowRetry    = false,
                sharedOverlay = true,
                fromSpecSwap  = true,
            })
            if ok == false then return end
        end
        specSwapInProgress = false
        return
    elseif binding == "auto" then
        local snap = charDB.autoSnapshots[targetSpec]
        if snap and type(snap.slots) == "table" then
            apply_snapshot_diff(snap.slots, {
                label         = "spec " .. tostring(targetSpec),
                includeShared = false,
                silent        = false,
                allowRetry    = true,
                sharedOverlay = true,
                fromSpecSwap  = true,
            })
        else
            if next(charDB.sharedBars) ~= nil then
                apply_snapshot_diff(nil, {
                    label         = "shared bars",
                    onlySlots     = charDB.sharedSlots,
                    includeShared = false,
                    silent        = true,
                    allowRetry    = false,
                    sharedOverlay = true,
                    fromSpecSwap  = true,
                })
            else
                specSwapInProgress = false
            end
            charDB.autoSnapshots[targetSpec] = presets.SnapshotAllSlots()
        end
        return
    else
        local snap = charDB.presets[binding]
        if snap and type(snap.slots) == "table" then
            apply_snapshot_diff(snap.slots, {
                label         = binding,
                includeShared = false,
                silent        = false,
                allowRetry    = true,
                sharedOverlay = true,
                fromSpecSwap  = true,
            })
        else
            specSwapInProgress = false
        end
    end
end

local function schedule_spec_restore(targetSpec, delaySec)
    specRestoreGen = specRestoreGen + 1
    local gen = specRestoreGen
    local function exec()
        if gen ~= specRestoreGen then return end
        run_spec_restore(targetSpec)
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(delaySec or SPEC_SWAP_SETTLE_DELAY, exec)
    else
        exec()
    end
end

local function on_entering_world()
    lastSeenSpec = presets.GetActiveSpecIndex()
    local function init_baseline()
        if specSwapInProgress or isRestoring or pendingRestore ~= nil or retryPending then return end
        local charDB = presets.GetCharDB()
        if not charDB.enabled then return end
        local activeSpec = presets.GetActiveSpecIndex()
        lastSeenSpec = activeSpec
        if not charDB.autoSnapshots[activeSpec] then
            save_auto_snapshot(activeSpec)
        end
        if next(charDB.sharedBars) ~= nil and next(charDB.sharedSlots) == nil then
            capture_shared_bars(charDB)
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(1.5, init_baseline)
    else
        init_baseline()
    end
end

local on_spec_changed

local function on_actionbar_slot_changed(_, slot)
    if isRestoring or specSwapInProgress or pendingRestore ~= nil or retryPending then return end

    local activeSpec = presets.GetActiveSpecIndex()
    if lastSeenSpec and activeSpec ~= lastSeenSpec then
        on_spec_changed("ACTIONBAR_SLOT_CHANGED", activeSpec)
        return
    end

    local now = (GetTime and GetTime()) or 0
    if now < restoreCooldownUntil then return end

    local charDB = presets.GetCharDB()
    if not charDB.enabled then return end

    slot = tonumber(slot)
    if slot and slot >= 1 and slot <= MAX_ACTION_SLOT then
        if is_slot_shared(charDB, slot) then
            charDB.sharedSlots[slot] = capture_slot(slot) or false
        end
    elseif (slot == 0 or slot == nil) and next(charDB.sharedBars) ~= nil then
        capture_shared_bars(charDB)
    end

    schedule_auto_save(AUTO_SAVE_DEBOUNCE)
end

on_spec_changed = function(event, arg1, arg2)
    local newSpec = resolve_spec_index(event, arg1)
    local explicitSwap = (event == "ACTIVE_TALENT_GROUP_CHANGED" and type(arg1) == "number" and type(arg2) == "number" and arg1 ~= arg2)
    if newSpec == lastSeenSpec and not specSwapInProgress and not explicitSwap then
        return
    end
    local isNewTarget = (newSpec ~= lastSeenSpec) or (not specSwapInProgress)
    lastSeenSpec = newSpec

    if sfui.actionbars and sfui.actionbars.ApplyAutoPushSetting then
        sfui.actionbars.ApplyAutoPushSetting()
    end

    local charDB = presets.GetCharDB()
    if not charDB.enabled then
        specSwapInProgress = false
        return
    end

    -- Cancel any pending debounced auto-save so incoming slot changes never overwrite the previous spec
    autoSaveGen = autoSaveGen + 1
    if isNewTarget then
        pendingRestore = nil
        retryPending = false
        retryGen = retryGen + 1
        if cursorWatchActive and sfui.events and sfui.events.UnregisterEvent then
            sfui.events.UnregisterEvent("CURSOR_CHANGED", on_cursor_changed_for_restore)
        end
        cursorWatchActive = false

        specSwapInProgress = true
        swapStartedAt = (GetTime and GetTime()) or 0
        schedule_spec_restore(newSpec, SPEC_SWAP_SETTLE_DELAY)
    else
        local now = (GetTime and GetTime()) or 0
        if pendingRestore == nil and (now - swapStartedAt) < SPEC_SWAP_MAX_WAIT then
            schedule_spec_restore(newSpec, SPEC_SWAP_BUMP_DELAY)
        end
    end
end

local function on_pre_spec_group_switch(targetGroup)
    if specSwapInProgress or isRestoring or pendingRestore ~= nil or retryPending then return end
    local charDB = presets.GetCharDB()
    if not charDB.enabled then return end
    local curSpec = presets.GetActiveSpecIndex()
    if type(targetGroup) == "number" and targetGroup >= 1 and targetGroup ~= curSpec
        and (not lastSeenSpec or curSpec == lastSeenSpec) then
        save_auto_snapshot(curSpec)
        if next(charDB.sharedBars) ~= nil then
            capture_shared_bars(charDB)
        end
        autoSaveGen = autoSaveGen + 1
    end
end

local function on_spells_changed()
    if not specSwapInProgress then return end
    local now = (GetTime and GetTime()) or 0
    if (now - swapStartedAt) < SPEC_SWAP_MAX_WAIT then
        schedule_spec_restore(lastSeenSpec or presets.GetActiveSpecIndex(), SPEC_SWAP_BUMP_DELAY)
    end
end

-- ── Slash Command Handler (`/sf bars ...`) ───────────────────────────────────
function presets.HandleSlash(argStr)
    local raw = string_lower(trim_str(argStr or ""))
    local sub, rest = raw:match("^(%S+)%s*(.*)$")
    sub = sub or raw
    rest = trim_str(rest or "")

    if sub == "save" then
        presets.SavePreset(rest)
    elseif sub == "load" or sub == "use" then
        presets.LoadPreset(rest, false)
    elseif sub == "delete" or sub == "del" or sub == "rm" then
        presets.DeletePreset(rest)
    elseif sub == "list" then
        local list = presets.GetPresetNames()
        local b1 = presets.GetSpecBinding(1)
        local b2 = presets.GetSpecBinding(2)
        local charDB = presets.GetCharDB()
        local function fmt_binding(idx, b)
            if b == "auto" then
                local snap = charDB.autoSnapshots[idx]
                local cnt = 0
                if snap and type(snap.slots) == "table" then
                    for _ in pairs(snap.slots) do cnt = cnt + 1 end
                end
                return string_format("auto(%d)", cnt)
            end
            return tostring(b)
        end
        local shared = {}
        for i = 1, 10 do
            if charDB.sharedBars[i] then
                shared[#shared + 1] = "bar " .. i
            end
        end
        print_msg(string_format(
            "actionbars presets: %s | bindings: spec1=%s, spec2=%s | shared: %s",
            (#list > 0 and table.concat(list, ", ") or "none"),
            fmt_binding(1, b1), fmt_binding(2, b2),
            (#shared > 0 and table.concat(shared, ", ") or "none")
        ))
    elseif sub == "bind" then
        local sp, tgt = rest:match("^(%d+)%s+(%S+)$")
        if sp and tgt then
            if presets.SetSpecBinding(tonumber(sp), tgt) then
                print_msg(string_format("actionbars: bound spec %s to '%s'.", sp, tgt))
            else
                print_msg(string_format("actionbars: preset '%s' not found (use 'auto', 'off', or a saved preset).", tgt))
            end
        else
            print_msg("usage: /sf bars bind <1|2> <auto|off|preset>")
        end
    elseif sub == "shared" then
        local bIdx = tonumber(rest)
        if bIdx and bIdx >= 1 and bIdx <= 10 then
            local newState = not presets.IsBarShared(bIdx)
            presets.SetBarShared(bIdx, newState)
            print_msg(string_format("actionbars: bar %d shared across specs = %s.", bIdx, newState and "on" or "off"))
        else
            print_msg("usage: /sf bars shared <1-10>")
        end
    elseif sub == "rankup" or sub == "uprank" then
        if sfui.rankup and sfui.rankup.UpgradeAllBarsAndPresets then
            sfui.rankup.UpgradeAllBarsAndPresets()
        else
            print_msg("actionbars: rank-up is only available on classic / camelot.")
        end
    else
        print_msg("usage: /sf bars <save|load|delete|list|bind|shared|rankup> ...")
    end
end

if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", on_entering_world)
    sfui.events.RegisterEvent("ACTIONBAR_SLOT_CHANGED", on_actionbar_slot_changed)
    sfui.events.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", on_spec_changed)
    sfui.events.RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED", on_spec_changed)
    sfui.events.RegisterEvent("PLAYER_TALENT_UPDATE", on_spec_changed)
    sfui.events.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", on_spec_changed)
    sfui.events.RegisterEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED", on_spec_changed)
    sfui.events.RegisterEvent("SPELLS_CHANGED", on_spells_changed)
    sfui.events.RegisterEvent("SPELL_PUSHED_TO_ACTIONBAR", on_spells_changed)
    sfui.events.RegisterEvent("SPELL_PUSHED_TO_FLYOUT_ON_ACTIONBAR", on_spells_changed)
end

if not sfui.isRetail and hooksecurefunc then
    if C_SpecializationInfo and C_SpecializationInfo.SetActiveSpecGroup then
        hooksecurefunc(C_SpecializationInfo, "SetActiveSpecGroup", on_pre_spec_group_switch)
    elseif _G.SetActiveSpecGroup then
        hooksecurefunc("SetActiveSpecGroup", on_pre_spec_group_switch)
    end
end
