local addonName, addon = ...
sfui = sfui or {}
sfui.pets = sfui.pets or {}

local function print_message(msg)
    sfui.common.print(msg)
end

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/automation/pets.lua
--  Zero-Allocation Companion Pet Automation & Rotation Manager
--  Auto-resummons lost companions, supports timed rotation, per-character
--  favorites, and intelligent competitive/combat suppression.
-- ══════════════════════════════════════════════════════════════════════════════

-- Guard against game clients without Pet Journal API (e.g. Classic Era / Vanilla / older Camelot)
local C_PetJournal = _G.C_PetJournal
if not C_PetJournal or not C_PetJournal.GetNumPets then
    sfui.pets.disabled = true
    return
end

local C_UnitAuras             = _G.C_UnitAuras
local C_PlayerInfo            = _G.C_PlayerInfo
local C_PetBattles            = _G.C_PetBattles
local InCombatLockdown        = _G.InCombatLockdown
local IsFlying                = _G.IsFlying
local IsFalling               = _G.IsFalling
local IsMounted               = _G.IsMounted
local UnitOnTaxi              = _G.UnitOnTaxi
local UnitHasVehicleUI        = _G.UnitHasVehicleUI
local IsPossessBarVisible     = _G.IsPossessBarVisible
local HasVehicleActionBar     = _G.HasVehicleActionBar
local UnitIsGhost             = _G.UnitIsGhost
local UnitIsDead              = _G.UnitIsDead
local UnitChannelInfo         = _G.UnitChannelInfo
local UnitCastingInfo         = _G.UnitCastingInfo
local IsStealthed             = _G.IsStealthed
local GetTime                 = _G.GetTime
local C_Timer                 = _G.C_Timer
local math_random             = math.random
local table_insert            = table.insert
local table_remove            = table.remove
local table_sort              = table.sort
local wipe                    = sfui.common.wipe
local pairs                   = _G.pairs

-- ─── Configuration & Defaults ───────────────────────────────────────────────

local defaults = {
    enabled = true,
    autoResummon = true,
    rotationTimer = 720, -- Seconds (12 mins, 0 to disable)
    historySize = 4,
}
sfui.db.RegisterDefaults("pets", defaults)

local optionsKeyMap = {
    enabled             = "petsEnabled",
    autoResummon        = "petsAutoResummon",
    rotationTimer       = "petsRotationTimer",
    historySize         = "petsHistorySize",
}

local function get_setting(key, fallback)
    local optKey = optionsKeyMap[key]
    if optKey and SfuiDB and SfuiDB[optKey] ~= nil then
        return SfuiDB[optKey]
    end
    return sfui.db.Get("pets", key, fallback)
end

-- ─── Static Exclusion Lists ──────────────────────────────────────────────────

local ExcludedSpecies = {
    [280]  = true, -- Guild Page (Alliance)
    [281]  = true, -- Guild Page (Horde)
    [282]  = true, -- Guild Herald (Alliance)
    [283]  = true, -- Guild Herald (Horde)
    [1349] = true, -- Rotten Little Helper
    [117]  = true, -- Tiny Snowman
    [119]  = true, -- Father Winter's Helper
    [120]  = true, -- Winter's Little Helper
    [3247] = true, -- Pocopoc
}

local SpecialAuras = { 311796, 302954, 232871, 286268, 43880, 43883, 312993 }

-- ─── Zero-Allocation Memory Pools ────────────────────────────────────────────

local _poolFavs = {}
local _poolDirty = true
local _recentHistory = {}
local _lastSummonTime = 0
local _lastRotationTime = 0
local _isDebouncePending = false
local _userDismissed = false

local _charDB = nil
local _charKey = nil

local function get_character_key()
    local name, realm = _G.UnitFullName("player")
    local getRealm = _G.GetNormalizedRealmName or _G.GetRealmName
    local r = realm or (getRealm and getRealm())
    if (not r or r == "") and _G.GetCVar then
        r = _G.GetCVar("realmName")
    end
    if name and name ~= "" and r and r ~= "" then
        _charKey = name .. "-" .. r
        return _charKey
    end
    if _charKey and not _charKey:find("%-$") and not _charKey:find("%-unknown$") then
        return _charKey
    end
    return (name and name ~= "") and (name .. "-unknown") or "default"
end

local function get_char_db()
    local key = get_character_key()
    SfuiDB = SfuiDB or {}
    SfuiDB.pets_per_char = SfuiDB.pets_per_char or {}

    local isValidKey = key and key ~= "default" and not key:find("%-unknown$") and not key:find("%-$")
    if isValidKey then
        -- Clean up/migrate any bogus "Name-" or plain "Name" entry if the real "Name-Realm" entry exists
        local prefix = key:match("^(.-)%-")
        if prefix and SfuiDB.pets_per_char[prefix .. "-"] then
            local badEntry = SfuiDB.pets_per_char[prefix .. "-"]
            if not SfuiDB.pets_per_char[key] then
                if badEntry.charFavs and next(badEntry.charFavs) then
                    SfuiDB.pets_per_char[key] = badEntry
                end
            end
            SfuiDB.pets_per_char[prefix .. "-"] = nil
        end
        if prefix and SfuiDB.pets_per_char[prefix] then
            local badEntry = SfuiDB.pets_per_char[prefix]
            if not SfuiDB.pets_per_char[key] then
                if badEntry.charFavs and next(badEntry.charFavs) then
                    SfuiDB.pets_per_char[key] = badEntry
                end
            end
            SfuiDB.pets_per_char[prefix] = nil
        end

        if not SfuiDB.pets_per_char[key] then
            SfuiDB.pets_per_char[key] = { charFavsEnabled = false, charFavs = {} }
        end
        _charDB = SfuiDB.pets_per_char[key]
        _charDB.charFavs = _charDB.charFavs or {}
        return _charDB
    end

    if _charDB then return _charDB end
    if not SfuiDB.pets_per_char[key] then
        SfuiDB.pets_per_char[key] = { charFavsEnabled = false, charFavs = {} }
    end
    return SfuiDB.pets_per_char[key]
end

local function get_pet_name(petID)
    return (petID and C_PetJournal and C_PetJournal.GetPetInfoByPetID and select(8, C_PetJournal.GetPetInfoByPetID(petID))) or "companion"
end

-- ─── Environmental & Safety Heuristics ──────────────────────────────────────

local function is_in_air()
    return (IsFlying and IsFlying())
        or (IsFalling and IsFalling())
        or (UnitOnTaxi and UnitOnTaxi("player"))
        or (C_PlayerInfo and C_PlayerInfo.GetGlidingInfo and C_PlayerInfo.GetGlidingInfo())
end

local function has_special_companion_aura()
    if not C_UnitAuras or not C_UnitAuras.GetPlayerAuraBySpellID then return false end
    for i = 1, #SpecialAuras do
        if C_UnitAuras.GetPlayerAuraBySpellID(SpecialAuras[i]) then return true end
    end
    return false
end

local function can_summon_pet(isAuto)
    if isAuto and (not get_setting("enabled", true) or _userDismissed) then
        return false
    end
    if (InCombatLockdown and InCombatLockdown())
        or (IsMounted and IsMounted())
        or (UnitIsDead and UnitIsDead("player"))
        or (UnitIsGhost and UnitIsGhost("player"))
        or (UnitChannelInfo and UnitChannelInfo("player"))
        or (UnitCastingInfo and UnitCastingInfo("player"))
        or (IsStealthed and IsStealthed())
        or is_in_air()
        or (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and (C_UnitAuras.GetPlayerAuraBySpellID(32612) or C_UnitAuras.GetPlayerAuraBySpellID(110960)))
        or (UnitHasVehicleUI and UnitHasVehicleUI("player"))
        or (IsPossessBarVisible and IsPossessBarVisible())
        or (HasVehicleActionBar and HasVehicleActionBar())
        or (C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle())
        or has_special_companion_aura()
    then
        return false
    end

    if isAuto and (GetTime() - _lastSummonTime < 4.0) then
        return false
    end

    return true
end

-- ─── Pet Pool Building (Zero GC Churn) ───────────────────────────────────────

local function is_species_excluded(speciesID)
    return (speciesID and ExcludedSpecies[speciesID]) and true or false
end

local function is_pet_usable(petID, speciesID)
    if not petID then return false end
    if not speciesID and C_PetJournal and C_PetJournal.GetPetInfoByPetID then
        speciesID = C_PetJournal.GetPetInfoByPetID(petID)
    end
    if is_species_excluded(speciesID) then return false end
    if C_PetJournal and C_PetJournal.GetPetSummonInfo then
        local isSummonable, err = C_PetJournal.GetPetSummonInfo(petID)
        if isSummonable == false then
            return false
        end
        if err and Enum and Enum.PetJournalError and err == Enum.PetJournalError.InvalidFaction then
            return false
        end
    end
    return true
end

local function rebuild_pet_pools()
    wipe(_poolFavs)
    _poolDirty = false

    local charDB = get_char_db()
    if charDB.charFavsEnabled and charDB.charFavs and next(charDB.charFavs) then
        for petID in pairs(charDB.charFavs) do
            local speciesID = C_PetJournal.GetPetInfoByPetID and C_PetJournal.GetPetInfoByPetID(petID)
            if is_pet_usable(petID, speciesID) then
                _poolFavs[#_poolFavs + 1] = petID
            end
        end
        if #_poolFavs > 1 then
            table_sort(_poolFavs)
        end
        return
    end

    -- Fast-path: C_PetJournal.GetOwnedPetIDs() is completely immune to UI search/filters
    if C_PetJournal and C_PetJournal.GetOwnedPetIDs then
        local owned = C_PetJournal.GetOwnedPetIDs()
        if owned and #owned > 0 then
            for i = 1, #owned do
                local petID = owned[i]
                if petID and (C_PetJournal.PetIsFavorite and C_PetJournal.PetIsFavorite(petID)) then
                    local speciesID = C_PetJournal.GetPetInfoByPetID and C_PetJournal.GetPetInfoByPetID(petID)
                    if is_pet_usable(petID, speciesID) then
                        _poolFavs[#_poolFavs + 1] = petID
                    end
                end
            end
            if #_poolFavs > 1 then
                table_sort(_poolFavs)
            end
            return
        end
    end

    local numPets = C_PetJournal.GetNumPets and C_PetJournal.GetNumPets()
    if not numPets or numPets == 0 then return end

    for i = 1, numPets do
        local petID, speciesID, isOwned, _, _, isFav = C_PetJournal.GetPetInfoByIndex(i)
        if petID and isOwned and is_pet_usable(petID, speciesID) then
            if isFav or (C_PetJournal.PetIsFavorite and C_PetJournal.PetIsFavorite(petID)) then
                _poolFavs[#_poolFavs + 1] = petID
            end
        end
    end

    if #_poolFavs > 1 then
        table_sort(_poolFavs)
    end
end

local function is_in_recent_history(petID)
    for i = 1, #_recentHistory do
        if _recentHistory[i] == petID then return true end
    end
    return false
end

local function record_recent_pet(petID)
    if not petID then return end
    table_insert(_recentHistory, 1, petID)
    local maxHistory = get_setting("historySize", 4) or 4
    while #_recentHistory > maxHistory do
        table_remove(_recentHistory)
    end
end

-- ─── Summon Execution ────────────────────────────────────────────────────────

local function select_candidate_pet()
    if _poolDirty or #_poolFavs == 0 then
        rebuild_pet_pools()
    end
    local count = #_poolFavs
    if count == 0 then return nil end

    local currentGUID = C_PetJournal and C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetSummonedPetGUID()

    if count == 1 then
        if currentGUID and currentGUID == _poolFavs[1] then
            return nil, true -- already active; do not re-summon or dismiss
        end
        return _poolFavs[1]
    end

    -- Sequential cycle: if a companion is currently active, cycle to the NEXT pet in the pool!
    if currentGUID then
        for i = 1, count do
            if _poolFavs[i] == currentGUID then
                local nextIdx = (i % count) + 1
                return _poolFavs[nextIdx]
            end
        end
    end

    -- If current pet isn't in pool or no pet is summoned, pick one not in recent history
    local candidate = nil
    local attempts = 0
    while attempts < 10 do
        attempts = attempts + 1
        local idx = math_random(1, count)
        local picked = _poolFavs[idx]
        if picked ~= currentGUID and (not is_in_recent_history(picked) or attempts >= 8) then
            candidate = picked
            break
        end
    end

    -- Guarantee candidate is never currentGUID if count > 1
    if not candidate or candidate == currentGUID then
        for i = 1, count do
            if _poolFavs[i] ~= currentGUID then
                candidate = _poolFavs[i]
                break
            end
        end
    end

    return candidate or _poolFavs[1]
end

local function summon_pet(petID)
    if not petID or not can_summon_pet(false) then return false end
    if not (C_PetJournal and C_PetJournal.SummonPetByGUID) then return false end

    local current = C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetSummonedPetGUID()
    if current and current == petID then
        -- Already summoned; calling SummonPetByGUID would dismiss it!
        return false
    end

    _lastSummonTime = GetTime()
    _lastRotationTime = _lastSummonTime
    record_recent_pet(petID)
    C_PetJournal.SummonPetByGUID(petID)
    return true
end

function sfui.pets.SummonNext(force)
    if force then
        _userDismissed = false
    end
    if not can_summon_pet(not force) then return end
    local pet, alreadyActive = select_candidate_pet()
    if alreadyActive then
        local current = C_PetJournal and C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetSummonedPetGUID()
        print_message(string.format("|cff00ffff%s|r is already active (only 1 favorite companion available).", get_pet_name(current)))
        return
    end
    if pet then
        summon_pet(pet)
        print_message(string.format("summoned companion |cff00ffff%s|r.", get_pet_name(pet)))
    elseif #_poolFavs == 0 then
        if C_PetJournal and C_PetJournal.SummonRandomPet then
            local hasFavs = C_PetJournal.HasFavoritePets and C_PetJournal.HasFavoritePets()
            C_PetJournal.SummonRandomPet(hasFavs and true or false)
        else
            print_message("no favorite companion pets available to summon.")
        end
    end
end

function sfui.pets.RestoreIfMissing()
    if not get_setting("autoResummon", true) then return end
    if not can_summon_pet(true) then return end

    local current = C_PetJournal and C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetSummonedPetGUID()
    if not current then
        -- Prefer last summoned pet if still summonable, otherwise pick candidate
        local lastPet = _recentHistory[1]
        local isSummonable = lastPet and is_pet_usable(lastPet)
        if isSummonable then
            summon_pet(lastPet)
        else
            sfui.pets.SummonNext(false)
        end
    end
end

local function on_deferred_restore()
    _isDebouncePending = false
    sfui.pets.RestoreIfMissing()
end

local function request_deferred_restore(delay)
    if _isDebouncePending then return end
    _isDebouncePending = true
    C_Timer.After(delay or 2.0, on_deferred_restore)
end

-- ─── Periodic Rotation Loop ──────────────────────────────────────────────────

local function on_update_tick(elapsed)
    if not get_setting("enabled", true) then return end

    -- Keep companion summoned when missing (e.g. standing still in town or after dismiss)
    if get_setting("autoResummon", true) then
        local current = C_PetJournal and C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetSummonedPetGUID()
        if not current then
            if can_summon_pet(true) then
                sfui.pets.RestoreIfMissing()
            end
            return
        end
    end

    if #_poolFavs <= 1 then return end

    local rotSecs = get_setting("rotationTimer", 720) or 720
    if rotSecs <= 0 then return end

    local now = GetTime()
    if (now - _lastRotationTime) >= rotSecs then
        if can_summon_pet(true) then
            sfui.pets.SummonNext(false)
        end
    end
end

-- ─── Collections Journal Integration ─────────────────────────────────────────

local _cfavsCheckbox = nil

local function hook_collections_journal()
    if _cfavsCheckbox or not _G.CollectionsJournal then return end

    local cb = CreateFrame("CheckButton", "SfuiCharFavsCheckbox", _G.CollectionsJournal, "UICheckButtonTemplate")
    cb:SetSize(22, 22)
    cb:SetPoint("BOTTOMLEFT", _G.CollectionsJournal, "BOTTOMLEFT", 20, 14)
    if cb.text then
        cb.text:SetFontObject("SfuiFontNormalSmall")
        cb.text:SetText("char favs (sfui)")
    end

    cb:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        local charDB = get_char_db()
        charDB.charFavsEnabled = checked
        print_message("character-specific companion favorites " .. (checked and "|cff00ff00enabled|r." or "|cffff0000disabled|r."))
        rebuild_pet_pools()
    end)

    local function update_cb_visibility()
        if not _G.CollectionsJournal then return end
        local selected = _G.PanelTemplates_GetSelectedTab(_G.CollectionsJournal)
        if selected == 2 then -- Pet Journal Tab
            local charDB = get_char_db()
            cb:SetChecked(charDB.charFavsEnabled)
            cb:Show()
        else
            cb:Hide()
        end
    end

    if _G.CollectionsJournal_UpdateSelectedTab then
        hooksecurefunc("CollectionsJournal_UpdateSelectedTab", update_cb_visibility)
    end
    update_cb_visibility()

    _cfavsCheckbox = cb
end

-- ─── Module Lifecycle Registration ──────────────────────────────────────────

local function on_mount_changed()
    _userDismissed = false
    request_deferred_restore(0.5)
end

local function on_zone_changed()
    _userDismissed = false
    request_deferred_restore(2.0)
end

local function on_combat_leave()
    request_deferred_restore(1.5)
end

local function on_companion_update(event, what)
    if what == "CRITTER" or not what then
        local act = C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetSummonedPetGUID()
        if act then
            record_recent_pet(act)
        end
    end
end

local function on_journal_update()
    _poolDirty = true
end

sfui.RegisterModule("pets", {
    OnInit = function(self)
        _lastRotationTime = GetTime()
        _poolDirty = true
        _charDB = nil
        _charKey = nil
        _userDismissed = false
    end,

    OnEnable = function(self)
        _poolDirty = true
        _charDB = nil
        _charKey = nil
        _userDismissed = false
        rebuild_pet_pools()

        -- Transition & Life Event Listeners
        sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", function()
            _poolDirty = true
            _charDB = nil
            _charKey = nil
            _userDismissed = false
            rebuild_pet_pools()
            request_deferred_restore(2.0)
        end)
        sfui.events.RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED", on_mount_changed)
        sfui.events.RegisterEvent("PLAYER_MAP_CHANGED", on_zone_changed)
        sfui.events.RegisterEvent("LOADING_SCREEN_DISABLED", on_zone_changed)
        sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED", on_combat_leave)
        sfui.events.RegisterEvent("UPDATE_STEALTH", function()
            if not (IsStealthed and IsStealthed()) then
                request_deferred_restore(0.5)
            end
        end)
        sfui.events.RegisterEvent("PLAYER_UNGHOST", function()
            request_deferred_restore(1.0)
        end)
        sfui.events.RegisterEvent("PLAYER_ALIVE", function()
            request_deferred_restore(1.0)
        end)

        -- Pet Status & Journal Updates
        sfui.events.RegisterEvent("COMPANION_UPDATE", on_companion_update)
        sfui.events.RegisterEvent("PET_JOURNAL_LIST_UPDATE", on_journal_update)

        -- Collections UI Integration
        if _G.CollectionsJournal then
            hook_collections_journal()
        else
            sfui.events.RegisterEvent("ADDON_LOADED", function(event, loadedAddon)
                if loadedAddon == "Blizzard_Collections" then
                    hook_collections_journal()
                end
            end)
        end

        -- Periodic 5.0s update loop for rotation checking and missing pet restoration
        sfui.events.RegisterUpdate("sfui.pets", 5.0, on_update_tick)

        -- Initial restore on startup
        request_deferred_restore(1.0)
    end,

    OnDisable = function(self)
        sfui.events.UnregisterUpdate("sfui.pets")
    end,

    OnSettingsChanged = function(self, key, value)
        if key == "charFavsEnabled" or key == "enabled" or key == "autoResummon" then
            _poolDirty = true
            rebuild_pet_pools()
            if value then
                request_deferred_restore(0.5)
            end
        end
    end,

    GetDebugInfo = function(self)
        return sfui.pets_debug_info()
    end,
})

function sfui.pets.AddCurrentPetToCharFavs()
    local current = C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetSummonedPetGUID()
    if not current then
        print_message("no companion pet currently summoned. summon a pet first, then type /sfpet add.")
        return
    end
    _userDismissed = false
    local charDB = get_char_db()
    charDB.charFavs[current] = true
    charDB.charFavsEnabled = true
    rebuild_pet_pools()
    print_message(string.format("added |cff00ffff%s|r to character favorites (total: %d).", get_pet_name(current), #_poolFavs))
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_PET_FAVORITES_UPDATED")
    end
end

function sfui.pets.RemoveCurrentPetFromCharFavs()
    local current = C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetSummonedPetGUID()
    if not current then return end
    local charDB = get_char_db()
    charDB.charFavs[current] = nil
    rebuild_pet_pools()
    print_message(string.format("removed |cff00ffff%s|r from character favorites.", get_pet_name(current)))
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_PET_FAVORITES_UPDATED")
    end
end

function sfui.pets.ListCharFavs()
    local charDB = get_char_db()
    local count = 0
    print_message("character favorites for " .. get_character_key() .. ":")
    for guid in pairs(charDB.charFavs) do
        print_message(" - |cff00ffff" .. tostring(get_pet_name(guid)) .. "|r")
        count = count + 1
    end
    if count == 0 then
        print_message(" (no character favorites set. using account pet journal favorites.)")
    end
end

function sfui.pets.RemovePetFromCharFavs(petID)
    if not petID then return end
    local charDB = get_char_db()
    charDB.charFavs[petID] = nil
    rebuild_pet_pools()
    print_message(string.format("removed |cff00ffff%s|r from character favorites.", get_pet_name(petID)))
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_PET_FAVORITES_UPDATED")
    end
end

function sfui.pets.SummonPetByGUID(petID)
    if not petID then return end
    _userDismissed = false
    return summon_pet(petID)
end

function sfui.pets.ClearCharFavs()
    local charDB = get_char_db()
    wipe(charDB.charFavs)
    rebuild_pet_pools()
    print_message("cleared all character favorites.")
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_PET_FAVORITES_UPDATED")
    end
end

function sfui.pets.Dismiss()
    local current = C_PetJournal and C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetSummonedPetGUID()
    if current and C_PetJournal and C_PetJournal.SummonPetByGUID then
        _userDismissed = true
        C_PetJournal.SummonPetByGUID(current)
        print_message(string.format("dismissed companion |cff00ffff%s|r.", get_pet_name(current)))
        return true
    end
    return false
end

function sfui.pets.FindPetByName(searchName)
    if not searchName or searchName == "" then return nil end
    local query = searchName:match("^%s*(.-)%s*$"):lower()
    if query == "" then return nil end

    -- Ensure collections UI is loaded so pet journal data is populated
    if not _G.CollectionsJournal and _G.CollectionsJournal_LoadUI then
        pcall(_G.CollectionsJournal_LoadUI)
    end

    -- 1. Check currently summoned pet
    if C_PetJournal and C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetPetInfoByPetID then
        local currentGUID = C_PetJournal.GetSummonedPetGUID()
        if currentGUID then
            local _, customName, _, _, _, _, _, speciesName = C_PetJournal.GetPetInfoByPetID(currentGUID)
            local n1 = customName and customName:lower()
            local n2 = speciesName and speciesName:lower()
            if (n1 and n1:find(query, 1, true)) or (n2 and n2:find(query, 1, true)) then
                return currentGUID
            end
        end
    end

    -- 2. Scan owned pet IDs directly (completely immune to UI search/category filters)
    if C_PetJournal and C_PetJournal.GetOwnedPetIDs and C_PetJournal.GetPetInfoByPetID then
        local owned = C_PetJournal.GetOwnedPetIDs()
        if owned and #owned > 0 then
            local partialMatch = nil
            for i = 1, #owned do
                local petID = owned[i]
                local _, customName, _, _, _, _, _, speciesName = C_PetJournal.GetPetInfoByPetID(petID)
                local n1 = customName and customName:lower()
                local n2 = speciesName and speciesName:lower()
                if (n1 and n1 == query) or (n2 and n2 == query) then
                    return petID
                end
                if not partialMatch and ((n1 and n1:find(query, 1, true)) or (n2 and n2:find(query, 1, true))) then
                    partialMatch = petID
                end
            end
            if partialMatch then return partialMatch end
        end
    end

    -- 3. Try Blizzard API FindPetIDByName
    if C_PetJournal and C_PetJournal.FindPetIDByName then
        local _, petID = C_PetJournal.FindPetIDByName(searchName:match("^%s*(.-)%s*$"))
        if petID then return petID end
    end

    -- 4. Scan owned pets by journal index
    if C_PetJournal and C_PetJournal.GetNumPets and C_PetJournal.GetPetInfoByIndex then
        local numPets = C_PetJournal.GetNumPets()
        local partialMatch = nil
        for i = 1, numPets do
            local petID, _, isOwned, customName, _, _, _, speciesName = C_PetJournal.GetPetInfoByIndex(i)
            if isOwned and petID then
                local n1 = customName and customName:lower()
                local n2 = speciesName and speciesName:lower()
                if (n1 and n1 == query) or (n2 and n2 == query) then
                    return petID
                end
                if not partialMatch and ((n1 and n1:find(query, 1, true)) or (n2 and n2:find(query, 1, true))) then
                    partialMatch = petID
                end
            end
        end
        if partialMatch then return partialMatch end
    end
    return nil
end

function sfui.pets.SummonByName(petName)
    local petID = sfui.pets.FindPetByName(petName)
    if not petID then
        print_message(string.format("could not find a collected pet matching '|cff00ffff%s|r'.", tostring(petName)))
        return false
    end
    _userDismissed = false
    local res = summon_pet(petID)
    if res then
        print_message(string.format("summoning |cff00ffff%s|r.", get_pet_name(petID)))
    end
    return res
end

function sfui.pets.AddPetByName(petName)
    local petID = sfui.pets.FindPetByName(petName)
    if not petID then
        print_message(string.format("could not find a collected pet matching '|cff00ffff%s|r'.", tostring(petName)))
        return false
    end
    local charDB = get_char_db()
    charDB.charFavs[petID] = true
    charDB.charFavsEnabled = true
    rebuild_pet_pools()
    print_message(string.format("added |cff00ffff%s|r to character favorites (total: %d).", get_pet_name(petID), #_poolFavs))
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_PET_FAVORITES_UPDATED")
    end
    return true
end

_G["SLASH_SFPET1"] = "/sfpet"
_G.SlashCmdList["SFPET"] = function(msg)
    msg = (msg or ""):match("^%s*(.-)%s*$")
    local cmd, arg = msg:match("^(%S+)%s*(.*)$")
    cmd = cmd and cmd:lower() or ""
    arg = arg and arg:match("^%s*(.-)%s*$") or ""

    if cmd == "add" then
        if arg ~= "" then
            sfui.pets.AddPetByName(arg)
        else
            sfui.pets.AddCurrentPetToCharFavs()
        end
    elseif cmd == "summon" then
        if arg ~= "" then
            sfui.pets.SummonByName(arg)
        else
            sfui.pets.SummonNext(true)
        end
    elseif cmd == "remove" or cmd == "delete" then
        if arg ~= "" then
            local petID = sfui.pets.FindPetByName(arg)
            if petID then
                sfui.pets.RemovePetFromCharFavs(petID)
            else
                print_message(string.format("could not find pet '|cff00ffff%s|r' in favorites.", arg))
            end
        else
            sfui.pets.RemoveCurrentPetFromCharFavs()
        end
    elseif cmd == "list" then
        sfui.pets.ListCharFavs()
    elseif cmd == "dismiss" then
        sfui.pets.Dismiss()
    elseif cmd == "next" or cmd == "random" then
        sfui.pets.SummonNext(true)
    elseif cmd == "clear" then
        sfui.pets.ClearCharFavs()
    else
        print_message("sfui pet commands:")
        print_message("  /sfpet summon <name> - summon a specific pet")
        print_message("  /sfpet add <name>    - add pet to character favorites")
        print_message("  /sfpet add           - add currently summoned pet to favorites")
        print_message("  /sfpet remove <name> - remove pet from favorites")
        print_message("  /sfpet list          - list character favorites")
        print_message("  /sfpet next          - summon next random favorite pet")
        print_message("  /sfpet dismiss       - dismiss current pet")
    end
end

_G["SFUI_PET_SUMMON"] = function() sfui.pets.SummonNext(true) end

local _petsDebug = {}
function sfui.pets_debug_info()
    local charDB = get_char_db()
    local charCount = 0
    if charDB.charFavs then
        for _ in pairs(charDB.charFavs) do charCount = charCount + 1 end
    end
    local useCharFavs = charDB.charFavsEnabled and charCount > 0
    _petsDebug.enabled       = get_setting("enabled", true)
    _petsDebug.rotationTimer = get_setting("rotationTimer", 720)
    _petsDebug.poolFavsCount = #_poolFavs
    _petsDebug.historyCount  = #_recentHistory
    _petsDebug.charFavsCount = charCount
    _petsDebug.isCharFavs    = useCharFavs and true or false
    _petsDebug.currentPet    = C_PetJournal and C_PetJournal.GetSummonedPetGUID and C_PetJournal.GetSummonedPetGUID()
    return _petsDebug
end
sfui.pets.GetDebugInfo   = sfui.pets_debug_info
sfui.pets.GetCharDB      = get_char_db
sfui.pets.GetCharacterKey = get_character_key
sfui.pets.RebuildPools   = rebuild_pet_pools

function sfui.pets.Show()
    if sfui.open_options_panel then
        sfui.open_options_panel("pets")
    end
end

function sfui.pets.Hide()
    local f = sfui.options and sfui.options.GetFrame and sfui.options.GetFrame()
    if f and f:IsShown() and f.selected_tab and f.selected_tab.tabID == "pets" then
        f:Hide()
    end
end

function sfui.pets.Toggle()
    if sfui.toggle_options_panel then
        sfui.toggle_options_panel("pets")
    end
end

sfui.pets.Open = sfui.pets.Show

sfui.pets_ui = sfui.pets_ui or {}
sfui.pets_ui.CreateFrame = function()
    if sfui.options and sfui.options.EnsureLoaded then
        sfui.options.EnsureLoaded()
    end
    if sfui.options and sfui.options.GetFrame and not sfui.options.GetFrame() and sfui.create_options_panel then
        sfui.create_options_panel()
    end
    return sfui.options and sfui.options.GetFrame and sfui.options.GetFrame()
end
sfui.pets_ui.Toggle = sfui.pets.Toggle
sfui.pets_ui.Show   = sfui.pets.Show
sfui.pets_ui.Hide   = sfui.pets.Hide
sfui.pets_ui.Open   = sfui.pets.Show

_G["SFUI_PET_MANAGER"] = function() sfui.pets.Toggle() end
