local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.sync = sfui.sync or {}
sfui.sync.merge = sfui.sync.merge or {}

local merge = sfui.sync.merge

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/sync/merge.lua
--  Content-Only CRDT / Timestamp Merger for Multi-Account Synchronization
--
--  Strictly syncs content modules only:
--    1. SfuiDB.alts[guid]
--    2. SfuiDB.recipes[itemID][realm][guid]
--    3. SfuiDB.contacts & SfuiDB.recipe_finds
--    4. SfuiDB.fishing.chars[guid] (+ aggregate rebuild)
--    5. SfuiDB.altMailRouting.routes[guid]
--  Never touches UI layout, frame positions, or visual settings.
-- ══════════════════════════════════════════════════════════════════════════════

local type = _G.type
local pairs = _G.pairs
local ipairs = _G.ipairs
local tonumber = _G.tonumber
local tostring = _G.tostring
local wipe = _G.wipe
local string_byte = string.byte
local table_insert = table.insert
local table_sort = table.sort
local math_max = math.max
local UnitGUID = _G.UnitGUID
local GetRealmName = _G.GetRealmName
local GetServerTime = _G.GetServerTime
local time = _G.time
local setmetatable = _G.setmetatable

local normalizedQuestTables = setmetatable({}, { __mode = "k" })
local digestQIDsScratch = {}

local cachedDigestGUID = nil
local cachedDigestRev = nil
local cachedDigestActiveRef = nil
local cachedDigestCompletedRef = nil
local cachedDigestHash = nil
local cachedDigestCompCount = nil

local function invalidate_quest_digest_cache()
    cachedDigestGUID = nil
    cachedDigestRev = nil
    cachedDigestActiveRef = nil
    cachedDigestCompletedRef = nil
    cachedDigestHash = nil
    cachedDigestCompCount = nil
end

local function table_wipe_safe(t)
    if wipe then
        wipe(t)
    else
        for k in pairs(t) do
            t[k] = nil
        end
    end
end

local function deep_copy(orig)
    return sfui.common.copy(orig)
end

local HASH_MOD = 2147483647
local function mix_byte(h, b)
    return (h * 131 + b) % HASH_MOD
end

local function mix_str(h, s)
    for i = 1, #s do
        h = (h * 131 + string_byte(s, i)) % HASH_MOD
    end
    return (h * 131 + 17) % HASH_MOD
end

local function compare_hash_keys(a, b)
    local ta, tb = type(a), type(b)
    if ta ~= tb then return ta < tb end
    return tostring(a) < tostring(b)
end

local function mix_value(h, val, omitKeys, depth)
    local t = type(val)
    if t == "string" then
        return mix_str(mix_byte(h, 83), val)
    elseif t == "number" then
        return mix_str(mix_byte(h, 78), tostring(val))
    elseif t == "boolean" then
        return mix_byte(h, val and 84 or 70)
    elseif t == "table" then
        if (depth or 0) >= 8 then
            return mix_byte(h, 68)
        end
        h = mix_byte(h, 123)
        local keys = {}
        for k in pairs(val) do
            if not (omitKeys and omitKeys[k]) then
                keys[#keys + 1] = k
            end
        end
        table_sort(keys, compare_hash_keys)
        for i = 1, #keys do
            local k = keys[i]
            h = mix_value(h, k, nil, (depth or 0) + 1)
            h = mix_value(h, val[k], nil, (depth or 0) + 1)
        end
        return mix_byte(h, 125)
    end
    return mix_byte(h, 90)
end

local ALT_OMIT_KEYS = {
    activeQuests            = true,
    completedQuests         = true,
    djQuests                = true,
    questsRev               = true,
    questCap                = true,
    _questsDirtyForFullSync = true,
}

local ALT_SIG_OMIT_BASE = {
    activeQuests            = true,
    completedQuests         = true,
    djQuests                = true,
    questsRev               = true,
    questCap                = true,
    _questsDirtyForFullSync = true,
    lastUpdate              = true,
    lastSeen                = true,
}

local ALT_SIG_OMIT_HUD = {
    activeQuests            = true,
    completedQuests         = true,
    djQuests                = true,
    questsRev               = true,
    questCap                = true,
    _questsDirtyForFullSync = true,
    lastUpdate              = true,
    lastSeen                = true,
    money                   = true,
    bagsFree                = true,
    bagsTotal               = true,
    durability              = true,
}

-- ── 1. Alts Snapshot (`SfuiDB.alts[guid]`) ────────────────────────────────────
local function is_active_quests_clean(tbl)
    if normalizedQuestTables[tbl] then return true end
    for k, v in pairs(tbl) do
        if type(k) ~= "number" or type(v) ~= "table" then
            return false
        end
    end
    normalizedQuestTables[tbl] = true
    return true
end

local function is_completed_quests_clean(tbl)
    if normalizedQuestTables[tbl] then return true end
    for k, v in pairs(tbl) do
        if type(k) ~= "number" or v ~= 1 then
            return false
        end
    end
    normalizedQuestTables[tbl] = true
    return true
end

local function is_dj_quests_clean(tbl)
    if normalizedQuestTables[tbl] then return true end
    for k, v in pairs(tbl) do
        if type(k) ~= "number" or type(v) ~= "number" then
            return false
        end
    end
    normalizedQuestTables[tbl] = true
    return true
end

local function normalize_alt_quest_tables(alt)
    if type(alt) ~= "table" then return end
    if type(alt.activeQuests) == "table" and not is_active_quests_clean(alt.activeQuests) then
        local norm = {}
        for k, v in pairs(alt.activeQuests) do
            local qid = tonumber(k)
            if qid and type(v) == "table" then
                norm[qid] = v
            end
        end
        normalizedQuestTables[norm] = true
        alt.activeQuests = norm
    end
    if type(alt.completedQuests) == "table" and not is_completed_quests_clean(alt.completedQuests) then
        local norm = {}
        for k, v in pairs(alt.completedQuests) do
            local qid = tonumber(k)
            if qid and v and v ~= 0 then
                norm[qid] = 1
            end
        end
        normalizedQuestTables[norm] = true
        alt.completedQuests = norm
    end
    if type(alt.djQuests) == "table" and not is_dj_quests_clean(alt.djQuests) then
        local norm = {}
        for k, v in pairs(alt.djQuests) do
            local qid = tonumber(k)
            local st = tonumber(v)
            if qid and st then
                norm[qid] = st
            end
        end
        normalizedQuestTables[norm] = true
        alt.djQuests = norm
    end
end

function merge.BuildAltPayload(guid)
    if not guid or not SfuiDB or not SfuiDB.alts or type(SfuiDB.alts[guid]) ~= "table" then
        return nil
    end
    local d = {}
    for k, v in pairs(SfuiDB.alts[guid]) do
        if not ALT_OMIT_KEYS[k] then
            d[k] = v
        end
    end
    if SfuiDB.sync then
        if SfuiDB.sync.accountLabel and SfuiDB.sync.accountLabel ~= "" then
            d.accountLabel = d.accountLabel or SfuiDB.sync.accountLabel
        end
        if SfuiDB.sync.accountID and SfuiDB.sync.accountID ~= "" then
            d.accountID = d.accountID or SfuiDB.sync.accountID
        end
    end
    return {
        guid = guid,
        data = d,
    }
end

function merge.ComputeAltSyncSignature(guid, skipLiveHudFields)
    local alt = guid and SfuiDB and SfuiDB.alts and SfuiDB.alts[guid]
    if type(alt) ~= "table" then return nil end
    local omit = skipLiveHudFields and ALT_SIG_OMIT_HUD or ALT_SIG_OMIT_BASE
    return mix_value(5381, alt, omit, 0)
end

function merge.MergeAlt(guid, incomingData, peerAccountLabel, peerAccountID)
    if type(guid) ~= "string" or type(incomingData) ~= "table" then
        return false
    end
    -- Never overwrite active player's live record with older remote data
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    SfuiDB = SfuiDB or {}
    SfuiDB.alts = SfuiDB.alts or {}

    local existing = SfuiDB.alts[guid]
    local inTime = tonumber(incomingData.lastUpdate) or 0
    local exTime = existing and (tonumber(existing.lastUpdate) or 0) or 0

    if guid == myGUID and existing then
        return false
    end

    if not existing or inTime >= exTime then
        local merged = deep_copy(incomingData)
        merged._questsDirtyForFullSync = nil

        local incomingHasQuests = (incomingData.questsRev ~= nil)
            or (type(incomingData.activeQuests) == "table")
            or (type(incomingData.completedQuests) == "table")
            or (type(incomingData.djQuests) == "table")

        if not incomingHasQuests then
            if existing then
                normalize_alt_quest_tables(existing)
                merged.questsRev       = existing.questsRev
                merged.activeQuests    = existing.activeQuests
                merged.completedQuests = existing.completedQuests
                merged.djQuests        = existing.djQuests
                merged.questCap        = existing.questCap
            end
        else
            normalize_alt_quest_tables(merged)
            if existing then
                normalize_alt_quest_tables(existing)
                local exQRev = tonumber(existing.questsRev) or 0
                local inQRev = tonumber(merged.questsRev) or 0
                local exHasActive = type(existing.activeQuests) == "table" and next(existing.activeQuests) ~= nil
                local inHasActive = type(merged.activeQuests) == "table" and next(merged.activeQuests) ~= nil
                if exQRev > inQRev or (exQRev == inQRev and exHasActive and not inHasActive) then
                    merged.questsRev = existing.questsRev
                    if existing.activeQuests then
                        merged.activeQuests = deep_copy(existing.activeQuests)
                    end
                    if existing.questCap then
                        merged.questCap = deep_copy(existing.questCap)
                    end
                    if existing.djQuests then
                        merged.djQuests = deep_copy(existing.djQuests)
                    end
                elseif type(merged.questCap) ~= "table" and type(existing.questCap) == "table" then
                    merged.questCap = existing.questCap
                end
                if type(existing.completedQuests) == "table" then
                    merged.completedQuests = merged.completedQuests or {}
                    for qid, v in pairs(existing.completedQuests) do
                        if v and v ~= 0 then
                            merged.completedQuests[qid] = 1
                        end
                    end
                end
                if type(existing.djQuests) == "table" then
                    merged.djQuests = merged.djQuests or {}
                    for qid, st in pairs(existing.djQuests) do
                        if st == 2 or not merged.djQuests[qid] then
                            merged.djQuests[qid] = st
                        end
                    end
                end
            end
        end

        if peerAccountLabel and peerAccountLabel ~= "" and (not merged.accountLabel or merged.accountLabel == "") then
            merged.accountLabel = peerAccountLabel
        elseif existing and existing.accountLabel and (not merged.accountLabel or merged.accountLabel == "") then
            merged.accountLabel = existing.accountLabel
        end
        if peerAccountID and peerAccountID ~= "" then
            merged.accountID = peerAccountID
        elseif existing and existing.accountID then
            merged.accountID = existing.accountID
        end
        if (not merged.ruleset or merged.ruleset == "") and existing and existing.ruleset then
            merged.ruleset = existing.ruleset
        end
        if sfui.alts and sfui.alts.RepairAltEntry then
            sfui.alts.RepairAltEntry(merged, guid, false)
        end
        local shouldRefreshTracker = incomingHasQuests
            or not existing
            or existing.name ~= merged.name
            or existing.surname ~= merged.surname
            or existing.class ~= merged.class
            or existing.level ~= merged.level
        SfuiDB.alts[guid] = merged
        if sfui.sync and sfui.sync.SanitizePeers then
            sfui.sync.SanitizePeers()
        end
        if sfui.sync and sfui.sync.multibox and sfui.sync.multibox.InvalidatePeerCache then
            sfui.sync.multibox.InvalidatePeerCache()
        end
        if sfui.alts and sfui.alts.UpdateUI then
            sfui.alts.UpdateUI(true)
        end
        if shouldRefreshTracker and sfui.tracker and sfui.tracker.RequestRefresh then
            sfui.tracker.RequestRefresh(0.05)
        end
        return true
    end

    return false
end

-- ── 2. Recipes Known Matrix (`SfuiDB.recipes[itemID][realm][guid]`) ───────────
local function InvalidateAllRecipeCaches()
    if sfui.recipes then
        if sfui.recipes.InvalidateCache then
            sfui.recipes.InvalidateCache()
        end
        if sfui.recipes.InvalidateLiveIndices then
            sfui.recipes.InvalidateLiveIndices()
        end
        local B = sfui.recipes.browser
        if B then
            if B.ClearLearnedCache then
                B.ClearLearnedCache()
            end
            if B.ui and B.ui.frame and B.ui.frame:IsShown() then
                if B.RebuildFilteredList then B.RebuildFilteredList() end
                if B.UpdateList then B.UpdateList() end
            end
        end
    end
end

function merge.GetCharKnownRecipes(realm, guid)
    local list = {}
    if not guid or not SfuiDB then
        return list
    end
    local seen = {}
    if type(SfuiDB.recipes) == "table" then
        for itemID, realmMap in pairs(SfuiDB.recipes) do
            if type(itemID) == "number" and type(realmMap) == "table" then
                for _, guidMap in pairs(realmMap) do
                    if type(guidMap) == "table" and guidMap[guid] then
                        if not seen[itemID] then
                            seen[itemID] = true
                            table_insert(list, itemID)
                        end
                        break
                    end
                end
            end
        end
    end
    if type(SfuiDB.crafts) == "table" and sfui.recipes_camelot and sfui.recipes_camelot.outputs then
        local outputs = sfui.recipes_camelot.outputs
        local recipes = sfui.recipes_camelot.recipes
        for outID, crafters in pairs(SfuiDB.crafts) do
            if type(crafters) == "table" and crafters[guid] then
                local sID = outputs[outID]
                if sID then
                    if not seen[sID] then
                        seen[sID] = true
                        table_insert(list, sID)
                    end
                    local r = recipes and recipes[sID]
                    if r and r.recipeItemID and not seen[r.recipeItemID] then
                        seen[r.recipeItemID] = true
                        table_insert(list, r.recipeItemID)
                    end
                end
            end
        end
    end
    return list
end

function merge.BuildCharRecipesPayload(realm, guid)
    if not realm or not guid then return nil end
    local items = merge.GetCharKnownRecipes(realm, guid)
    return {
        realm = realm,
        guid  = guid,
        items = items,
    }
end

local function MarkSingleKnownRecipeWithCrossLinks(id, realm, guid)
    SfuiDB.recipes[id] = SfuiDB.recipes[id] or {}
    SfuiDB.recipes[id][realm] = SfuiDB.recipes[id][realm] or {}
    local changed = false
    if not SfuiDB.recipes[id][realm][guid] then
        SfuiDB.recipes[id][realm][guid] = true
        changed = true
    end

    local db = sfui.recipes_camelot
    if db then
        local r = db.recipes and db.recipes[id]
        if not r and db.items and db.items[id] then
            local sID = db.items[id]
            r = sID and db.recipes and db.recipes[sID]
        end
        if r then
            if r.id and r.id ~= id then
                SfuiDB.recipes[r.id] = SfuiDB.recipes[r.id] or {}
                SfuiDB.recipes[r.id][realm] = SfuiDB.recipes[r.id][realm] or {}
                if not SfuiDB.recipes[r.id][realm][guid] then
                    SfuiDB.recipes[r.id][realm][guid] = true
                    changed = true
                end
            end
            if r.recipeItemID and r.recipeItemID ~= id then
                SfuiDB.recipes[r.recipeItemID] = SfuiDB.recipes[r.recipeItemID] or {}
                SfuiDB.recipes[r.recipeItemID][realm] = SfuiDB.recipes[r.recipeItemID][realm] or {}
                if not SfuiDB.recipes[r.recipeItemID][realm][guid] then
                    SfuiDB.recipes[r.recipeItemID][realm][guid] = true
                    changed = true
                end
            end
            if r.output then
                SfuiDB.crafts = SfuiDB.crafts or {}
                SfuiDB.crafts[r.output] = SfuiDB.crafts[r.output] or {}
                if not SfuiDB.crafts[r.output][guid] then
                    SfuiDB.crafts[r.output][guid] = true
                    changed = true
                end
            end
        end
    end
    return changed
end

function merge.MergeCharRecipes(realm, guid, items)
    if type(realm) ~= "string" or type(guid) ~= "string" or type(items) ~= "table" then
        return 0
    end
    SfuiDB = SfuiDB or {}
    SfuiDB.recipes = SfuiDB.recipes or {}
    SfuiDB.crafts = SfuiDB.crafts or {}

    local added = 0
    for _, itemID in ipairs(items) do
        local id = tonumber(itemID)
        if id and MarkSingleKnownRecipeWithCrossLinks(id, realm, guid) then
            added = added + 1
        end
    end

    if added > 0 then
        InvalidateAllRecipeCaches()
    end
    return added
end

function merge.MergeSingleRecipe(itemID, realm, guid, isKnown)
    local id = tonumber(itemID)
    if not id or type(realm) ~= "string" or type(guid) ~= "string" then
        return false
    end
    SfuiDB = SfuiDB or {}
    SfuiDB.recipes = SfuiDB.recipes or {}
    SfuiDB.crafts = SfuiDB.crafts or {}

    if isKnown then
        local changed = MarkSingleKnownRecipeWithCrossLinks(id, realm, guid)
        if changed then
            InvalidateAllRecipeCaches()
        end
        return changed
    else
        if type(SfuiDB.recipes[id]) == "table" and type(SfuiDB.recipes[id][realm]) == "table" and SfuiDB.recipes[id][realm][guid] then
            SfuiDB.recipes[id][realm][guid] = nil
            InvalidateAllRecipeCaches()
            return true
        end
        return false
    end
end

-- ── 3. Profession Contacts & Recipe Finds (`SfuiDB.contacts`, `recipe_finds`) ─
function merge.BuildContactsPayload()
    if not SfuiDB then return nil end
    return {
        vendors  = (SfuiDB.contacts and SfuiDB.contacts.vendors) or {},
        trainers = (SfuiDB.contacts and SfuiDB.contacts.trainers) or {},
        drops    = (SfuiDB.recipe_finds and SfuiDB.recipe_finds.drops) or {},
        quests   = (SfuiDB.recipe_finds and SfuiDB.recipe_finds.quests) or {},
    }
end

function merge.BuildContactDeltaPayload(kind, key)
    if not SfuiDB or type(kind) ~= "string" or key == nil then return nil end
    if kind == "vendor" or kind == "v" then
        local id = tonumber(key) or key
        local entry = SfuiDB.contacts and SfuiDB.contacts.vendors and SfuiDB.contacts.vendors[id]
        if type(entry) ~= "table" then return nil end
        return { k = "v", id = id, e = entry }
    elseif kind == "trainer" or kind == "t" then
        local id = tonumber(key) or key
        local entry = SfuiDB.contacts and SfuiDB.contacts.trainers and SfuiDB.contacts.trainers[id]
        if type(entry) ~= "table" then return nil end
        return { k = "t", id = id, e = entry }
    elseif kind == "drop" or kind == "d" then
        local entry = SfuiDB.recipe_finds and SfuiDB.recipe_finds.drops and SfuiDB.recipe_finds.drops[key]
        if type(entry) ~= "table" then return nil end
        return { k = "d", id = key, e = entry }
    elseif kind == "quest" or kind == "q" then
        local entry = SfuiDB.recipe_finds and SfuiDB.recipe_finds.quests and SfuiDB.recipe_finds.quests[key]
        if type(entry) ~= "table" then return nil end
        return { k = "q", id = key, e = entry }
    end
    return nil
end

function merge.MergeContactDelta(delta)
    if type(delta) ~= "table" or delta.id == nil or type(delta.e) ~= "table" then
        return 0
    end
    local k = delta.k
    if k == "v" or k == "vendor" then
        return merge.MergeContacts({ vendors = { [delta.id] = delta.e } })
    elseif k == "t" or k == "trainer" then
        return merge.MergeContacts({ trainers = { [delta.id] = delta.e } })
    elseif k == "d" or k == "drop" then
        return merge.MergeContacts({ drops = { [delta.id] = delta.e } })
    elseif k == "q" or k == "quest" then
        return merge.MergeContacts({ quests = { [delta.id] = delta.e } })
    end
    return 0
end

function merge.MergeContacts(payload)
    if type(payload) ~= "table" then return 0 end
    SfuiDB = SfuiDB or {}
    SfuiDB.contacts = SfuiDB.contacts or {}
    SfuiDB.contacts.vendors = SfuiDB.contacts.vendors or {}
    SfuiDB.contacts.trainers = SfuiDB.contacts.trainers or {}
    SfuiDB.recipe_finds = SfuiDB.recipe_finds or {}
    SfuiDB.recipe_finds.drops = SfuiDB.recipe_finds.drops or {}
    SfuiDB.recipe_finds.quests = SfuiDB.recipe_finds.quests or {}

    local changes = 0

    -- Merge vendors
    if type(payload.vendors) == "table" then
        for npcID, vEntry in pairs(payload.vendors) do
            local id = tonumber(npcID) or npcID
            if type(vEntry) == "table" then
                local loc = SfuiDB.contacts.vendors[id]
                if not loc then
                    SfuiDB.contacts.vendors[id] = deep_copy(vEntry)
                    changes = changes + 1
                else
                    loc.name = loc.name or vEntry.name
                    loc.mapID = loc.mapID or vEntry.mapID
                    loc.zone = loc.zone or vEntry.zone
                    loc.subzone = loc.subzone or vEntry.subzone
                    loc.x = loc.x or vEntry.x
                    loc.y = loc.y or vEntry.y
                    loc.items = loc.items or {}
                    if type(vEntry.items) == "table" then
                        for itemID, itemData in pairs(vEntry.items) do
                            local iid = tonumber(itemID) or itemID
                            local curItem = loc.items[iid]
                            if not curItem or ((tonumber(itemData.lastSeen) or 0) > (tonumber(curItem.lastSeen) or 0)) then
                                loc.items[iid] = deep_copy(itemData)
                                changes = changes + 1
                            end
                        end
                    end
                end
            end
        end
    end

    -- Merge trainers
    if type(payload.trainers) == "table" then
        for npcID, tEntry in pairs(payload.trainers) do
            local id = tonumber(npcID) or npcID
            if type(tEntry) == "table" then
                local loc = SfuiDB.contacts.trainers[id]
                if not loc then
                    SfuiDB.contacts.trainers[id] = deep_copy(tEntry)
                    changes = changes + 1
                else
                    loc.name = loc.name or tEntry.name
                    loc.mapID = loc.mapID or tEntry.mapID
                    loc.zone = loc.zone or tEntry.zone
                    loc.subzone = loc.subzone or tEntry.subzone
                    loc.x = loc.x or tEntry.x
                    loc.y = loc.y or tEntry.y
                    loc.spells = loc.spells or {}
                    if type(tEntry.spells) == "table" then
                        for spellKey, sData in pairs(tEntry.spells) do
                            local curSpell = loc.spells[spellKey]
                            if not curSpell or ((tonumber(sData.lastSeen) or 0) > (tonumber(curSpell.lastSeen) or 0)) then
                                loc.spells[spellKey] = deep_copy(sData)
                                changes = changes + 1
                            end
                        end
                    end
                end
            end
        end
    end

    -- Merge drops
    if type(payload.drops) == "table" then
        for cleanName, dropList in pairs(payload.drops) do
            if type(cleanName) == "string" and type(dropList) == "table" then
                SfuiDB.recipe_finds.drops[cleanName] = SfuiDB.recipe_finds.drops[cleanName] or {}
                local locList = SfuiDB.recipe_finds.drops[cleanName]
                for _, inEntry in ipairs(dropList) do
                    if type(inEntry) == "table" then
                        local found = false
                        for _, exEntry in ipairs(locList) do
                            if exEntry.mob == inEntry.mob and exEntry.zone == inEntry.zone then
                                found = true
                                local newCnt = math_max(tonumber(exEntry.count) or 1, tonumber(inEntry.count) or 1)
                                if newCnt > (tonumber(exEntry.count) or 1) then
                                    exEntry.count = newCnt
                                    changes = changes + 1
                                end
                                exEntry.lastSeen = math_max(tonumber(exEntry.lastSeen) or 0,
                                    tonumber(inEntry.lastSeen) or 0)
                                exEntry.mapID = exEntry.mapID or inEntry.mapID
                                exEntry.x = exEntry.x or inEntry.x
                                exEntry.y = exEntry.y or inEntry.y
                                break
                            end
                        end
                        if not found then
                            table_insert(locList, deep_copy(inEntry))
                            changes = changes + 1
                        end
                    end
                end
            end
        end
    end

    -- Merge quests
    if type(payload.quests) == "table" then
        for cleanName, questList in pairs(payload.quests) do
            if type(cleanName) == "string" and type(questList) == "table" then
                SfuiDB.recipe_finds.quests[cleanName] = SfuiDB.recipe_finds.quests[cleanName] or {}
                local locList = SfuiDB.recipe_finds.quests[cleanName]
                for _, inEntry in ipairs(questList) do
                    if type(inEntry) == "table" and inEntry.title then
                        local found = false
                        for _, exEntry in ipairs(locList) do
                            if exEntry.title == inEntry.title then
                                found = true
                                exEntry.giver = exEntry.giver or inEntry.giver
                                exEntry.zone = exEntry.zone or inEntry.zone
                                exEntry.lastSeen = math_max(tonumber(exEntry.lastSeen) or 0,
                                    tonumber(inEntry.lastSeen) or 0)
                                break
                            end
                        end
                        if not found then
                            table_insert(locList, deep_copy(inEntry))
                            changes = changes + 1
                        end
                    end
                end
            end
        end
    end

    if changes > 0 and sfui.recipes and sfui.recipes.InvalidateLiveIndices then
        sfui.recipes.InvalidateLiveIndices()
    end
    return changes
end

-- ── 4. Fishing Per-Character Ledger (`SfuiDB.fishing.chars[guid]`) ────────────
function merge.BuildFishingCharPayload(guid, forStorage)
    if sfui.fishing and sfui.fishing.EnsureCharLedger then
        sfui.fishing.EnsureCharLedger()
    end
    if not guid or not SfuiDB or not SfuiDB.fishing or not SfuiDB.fishing.chars then
        return nil
    end
    local cData = SfuiDB.fishing.chars[guid]
    if not cData then return nil end
    local copy
    if forStorage then
        copy = deep_copy(cData)
    else
        copy = {}
        for k, v in pairs(cData) do
            copy[k] = v
        end
    end
    local alt = SfuiDB.alts and SfuiDB.alts[guid]
    if alt then
        local dispName = (sfui.alts and sfui.alts.GetDisplayName and sfui.alts.GetDisplayName(alt, guid)) or alt.name
        if not sfui.isRetail and dispName and dispName ~= "" then
            copy.name = dispName
        else
            copy.name = copy.name or dispName
        end
        copy.realm = copy.realm or alt.realm
        copy.class = copy.class or alt.class
        copy.accountID = copy.accountID or alt.accountID
        copy.accountLabel = copy.accountLabel or alt.accountLabel
    end
    if SfuiDB.sync then
        local myGUID = UnitGUID and UnitGUID("player")
        if myGUID and guid == myGUID then
            if SfuiDB.sync.accountID and SfuiDB.sync.accountID ~= "" then
                copy.accountID = copy.accountID or SfuiDB.sync.accountID
            end
            if SfuiDB.sync.accountLabel and SfuiDB.sync.accountLabel ~= "" then
                copy.accountLabel = copy.accountLabel or SfuiDB.sync.accountLabel
            end
        end
    end
    return {
        guid = guid,
        data = copy,
    }
end

function merge.MergeFishingChar(guid, incomingData, peerAccountLabel, peerAccountID)
    if type(guid) ~= "string" or type(incomingData) ~= "table" then
        return false
    end
    if sfui.fishing and sfui.fishing.EnsureCharLedger then
        sfui.fishing.EnsureCharLedger()
    end
    SfuiDB = SfuiDB or {}
    SfuiDB.fishing = SfuiDB.fishing or {}
    SfuiDB.fishing.chars = SfuiDB.fishing.chars or {}

    local cur = SfuiDB.fishing.chars[guid]
    local changed = false

    if not cur then
        cur = {
            rev           = tonumber(incomingData.rev) or 0,
            longestStreak = tonumber(incomingData.longestStreak) or 0,
            bestRate      = tonumber(incomingData.bestRate) or 0,
            zones         = {},
            species       = {},
        }
        SfuiDB.fishing.chars[guid] = cur
        changed = true
    end

    local inRev = tonumber(incomingData.rev) or 0
    local curRev = tonumber(cur.rev) or 0
    if inRev > curRev then
        cur.rev = inRev
        changed = true
    end

    if incomingData.name and incomingData.name ~= "" and cur.name ~= incomingData.name then
        cur.name = incomingData.name
        changed = true
    end
    if incomingData.realm and incomingData.realm ~= "" and cur.realm ~= incomingData.realm then
        cur.realm = incomingData.realm
        changed = true
    end
    if incomingData.class and incomingData.class ~= "" and cur.class ~= incomingData.class then
        cur.class = incomingData.class
        changed = true
    end
    local effAcctID = (incomingData.accountID and incomingData.accountID ~= "" and incomingData.accountID) or
    peerAccountID
    if effAcctID and effAcctID ~= "" and cur.accountID ~= effAcctID then
        cur.accountID = effAcctID
        changed = true
    end
    local effLabel = (incomingData.accountLabel and incomingData.accountLabel ~= "" and incomingData.accountLabel) or
    peerAccountLabel
    if effLabel and effLabel ~= "" and cur.accountLabel ~= effLabel then
        cur.accountLabel = effLabel
        changed = true
    end
    if (tonumber(incomingData.skill) or 0) > (tonumber(cur.skill) or 0) then
        cur.skill = tonumber(incomingData.skill)
        changed = true
    end
    if (tonumber(incomingData.maxSkill) or 0) > (tonumber(cur.maxSkill) or 0) then
        cur.maxSkill = tonumber(incomingData.maxSkill)
        changed = true
    end

    if (tonumber(incomingData.longestStreak) or 0) > (tonumber(cur.longestStreak) or 0) then
        cur.longestStreak = tonumber(incomingData.longestStreak)
        changed = true
    end
    if (tonumber(incomingData.bestRate) or 0) > (tonumber(cur.bestRate) or 0) then
        cur.bestRate = tonumber(incomingData.bestRate)
        changed = true
    end

    -- Merge zones (max counters per character GUID)
    cur.zones = cur.zones or {}
    if type(incomingData.zones) == "table" then
        for mapID, inZ in pairs(incomingData.zones) do
            local mid = tonumber(mapID) or mapID
            if type(inZ) == "table" then
                local cz = cur.zones[mid]
                if not cz then
                    cz = { casts = 0, catches = 0, getaways = 0, fish = {} }
                    cur.zones[mid] = cz
                    changed = true
                end
                local newCasts = math_max(tonumber(cz.casts) or 0, tonumber(inZ.casts) or 0)
                local newCatches = math_max(tonumber(cz.catches) or 0, tonumber(inZ.catches) or 0)
                local newGetaways = math_max(tonumber(cz.getaways) or 0, tonumber(inZ.getaways) or 0)
                if newCasts ~= (cz.casts or 0) or newCatches ~= (cz.catches or 0) or newGetaways ~= (cz.getaways or 0) then
                    cz.casts = newCasts
                    cz.catches = newCatches
                    cz.getaways = newGetaways
                    changed = true
                end
                cz.fish = cz.fish or {}
                if type(inZ.fish) == "table" then
                    for itemID, cnt in pairs(inZ.fish) do
                        local iid = tonumber(itemID) or itemID
                        local nCnt = tonumber(cnt) or 0
                        if nCnt > (tonumber(cz.fish[iid]) or 0) then
                            cz.fish[iid] = nCnt
                            changed = true
                        end
                    end
                end
            end
        end
    end

    -- Merge species (max count per character GUID)
    cur.species = cur.species or {}
    if type(incomingData.species) == "table" then
        for itemID, inSp in pairs(incomingData.species) do
            local iid = tonumber(itemID) or itemID
            if type(inSp) == "table" then
                local csp = cur.species[iid]
                if not csp then
                    cur.species[iid] = deep_copy(inSp)
                    changed = true
                else
                    local nCnt = tonumber(inSp.n) or 0
                    if nCnt > (tonumber(csp.n) or 0) then
                        csp.n = nCnt
                        changed = true
                    end
                    if inSp.first and (not csp.first or inSp.first < csp.first) then
                        csp.first = inSp.first
                        csp.fz = inSp.fz or csp.fz
                        changed = true
                    end
                    if inSp.last and (not csp.last or inSp.last > csp.last) then
                        csp.last = inSp.last
                        csp.lz = inSp.lz or csp.lz
                        changed = true
                    end
                end
            end
        end
    end

    if changed and sfui.fishing and sfui.fishing.RebuildAggregates then
        sfui.fishing.RebuildAggregates()
    end
    return changed
end

function merge.BuildFishingCatchDelta(guid, itemID, mapID)
    if sfui.fishing and sfui.fishing.EnsureCharLedger then
        sfui.fishing.EnsureCharLedger(guid)
    end
    guid = guid or (UnitGUID and UnitGUID("player"))
    itemID = tonumber(itemID) or itemID
    mapID = tonumber(mapID) or mapID
    if not guid or not itemID or not SfuiDB or not SfuiDB.fishing or not SfuiDB.fishing.chars then
        return nil
    end
    local cData = SfuiDB.fishing.chars[guid]
    if not cData then return nil end

    local sp = cData.species and cData.species[itemID]
    local cz = mapID and cData.zones and cData.zones[mapID]

    return {
        g    = guid,
        nm   = cData.name,
        cl   = cData.class,
        al   = cData.accountLabel,
        aid  = cData.accountID,
        sk   = cData.skill,
        msk  = cData.maxSkill,
        rev  = cData.rev,
        str  = cData.longestStreak,
        id   = itemID,
        spN  = sp and sp.n or 1,
        spF  = sp and sp.first,
        spFZ = sp and sp.fz,
        spL  = sp and sp.last,
        spLZ = sp and sp.lz,
        m    = mapID,
        zC   = cz and cz.casts,
        zK   = cz and cz.catches,
        zG   = cz and cz.getaways,
        zF   = cz and cz.fish and cz.fish[itemID],
    }
end

function merge.MergeFishingCatchDelta(delta, peerAccountLabel, peerAccountID)
    if type(delta) ~= "table" or type(delta.g) ~= "string" or not delta.id then
        return false
    end
    local itemID = tonumber(delta.id) or delta.id
    local mapID = tonumber(delta.m) or delta.m

    local synth = {
        rev           = tonumber(delta.rev) or ((GetServerTime and GetServerTime()) or time()),
        name          = delta.nm,
        class         = delta.cl,
        accountLabel  = delta.al,
        accountID     = delta.aid,
        skill         = tonumber(delta.sk),
        maxSkill      = tonumber(delta.msk),
        longestStreak = tonumber(delta.str),
        species       = {
            [itemID] = {
                n     = tonumber(delta.spN) or 1,
                first = delta.spF,
                fz    = delta.spFZ,
                last  = delta.spL,
                lz    = delta.spLZ,
            },
        },
        zones         = {},
    }
    if mapID and mapID > 0 then
        synth.zones[mapID] = {
            casts    = tonumber(delta.zC) or 0,
            catches  = tonumber(delta.zK) or 0,
            getaways = tonumber(delta.zG) or 0,
            fish     = {
                [itemID] = tonumber(delta.zF) or 1,
            },
        }
    end
    return merge.MergeFishingChar(delta.g, synth, peerAccountLabel, peerAccountID)
end

-- ── 5. Auto-Mail Routing Rules (`SfuiDB.altMailRouting`) ──────────────────────
function merge.GetMailManifestSummary()
    local m = SfuiDB and SfuiDB.altMailRouting
    if type(m) ~= "table" then
        return { h = 0, n = 0 }
    end

    local h = 5381
    local count = 0

    if type(m.disenchanterGUID) == "string" and m.disenchanterGUID ~= "" then
        h = mix_str(mix_byte(h, 68), m.disenchanterGUID)
        count = count + 1
    end

    if type(m.ignoredItems) == "table" then
        local igKeys = {}
        for itemID, val in pairs(m.ignoredItems) do
            if val then
                igKeys[#igKeys + 1] = tonumber(itemID) or itemID
            end
        end
        table_sort(igKeys, compare_hash_keys)
        for i = 1, #igKeys do
            h = mix_value(mix_byte(h, 73), igKeys[i], nil, 0)
            count = count + 1
        end
    end

    if type(m.routes) == "table" then
        local rGuids = {}
        for guid, route in pairs(m.routes) do
            if type(guid) == "string" and type(route) == "table" then
                rGuids[#rGuids + 1] = guid
            end
        end
        table_sort(rGuids)
        for i = 1, #rGuids do
            local guid = rGuids[i]
            local route = m.routes[guid]
            local flagKeys = {}
            local itemKeys = {}
            for k, v in pairs(route) do
                if k == "items" and type(v) == "table" then
                    for itemID, flag in pairs(v) do
                        if flag then
                            itemKeys[#itemKeys + 1] = tonumber(itemID) or itemID
                        end
                    end
                elseif type(v) == "boolean" and v == true then
                    flagKeys[#flagKeys + 1] = k
                end
            end
            if #flagKeys > 0 or #itemKeys > 0 then
                h = mix_str(mix_byte(h, 82), guid)
                table_sort(flagKeys)
                for j = 1, #flagKeys do
                    h = mix_str(mix_byte(h, 66), flagKeys[j])
                    count = count + 1
                end
                table_sort(itemKeys, compare_hash_keys)
                for j = 1, #itemKeys do
                    local iid = itemKeys[j]
                    local rawFlag = route.items[iid]
                    if rawFlag == nil then
                        rawFlag = route.items[tostring(iid)]
                    end
                    h = mix_value(mix_byte(h, 77), iid, nil, 0)
                    h = mix_value(h, rawFlag, nil, 0)
                    count = count + 1
                end
            end
        end
    end

    return {
        h = (count > 0) and h or 0,
        n = count,
    }
end

function merge.BuildMailPayload()
    if not SfuiDB or type(SfuiDB.altMailRouting) ~= "table" then
        return nil
    end
    return {
        routes           = SfuiDB.altMailRouting.routes or {},
        ignoredItems     = SfuiDB.altMailRouting.ignoredItems or {},
        disenchanterGUID = SfuiDB.altMailRouting.disenchanterGUID,
    }
end

function merge.MergeMail(payload)
    if type(payload) ~= "table" then return false end
    SfuiDB = SfuiDB or {}
    if sfui.alts and sfui.alts.mail and sfui.alts.mail.GetSettings then
        sfui.alts.mail.GetSettings()
    else
        SfuiDB.altMailRouting = SfuiDB.altMailRouting or { routes = {}, ignoredItems = {} }
    end

    local s = SfuiDB.altMailRouting
    s.routes = s.routes or {}
    s.ignoredItems = s.ignoredItems or {}
    local changed = false

    if payload.disenchanterGUID and not s.disenchanterGUID then
        s.disenchanterGUID = payload.disenchanterGUID
        changed = true
    end

    if type(payload.ignoredItems) == "table" then
        for itemID, val in pairs(payload.ignoredItems) do
            local iid = tonumber(itemID) or itemID
            if val and not s.ignoredItems[iid] then
                s.ignoredItems[iid] = true
                changed = true
            end
        end
    end

    if type(payload.routes) == "table" then
        for guid, inRoute in pairs(payload.routes) do
            if type(guid) == "string" and type(inRoute) == "table" then
                local curRoute = s.routes[guid]
                if not curRoute then
                    s.routes[guid] = deep_copy(inRoute)
                    changed = true
                else
                    for k, v in pairs(inRoute) do
                        if k == "items" and type(v) == "table" then
                            curRoute.items = curRoute.items or {}
                            for itemID, flag in pairs(v) do
                                local iid = tonumber(itemID) or itemID
                                if flag and not curRoute.items[iid] then
                                    curRoute.items[iid] = flag
                                    changed = true
                                end
                            end
                        elseif type(v) == "boolean" and v == true and not curRoute[k] then
                            curRoute[k] = true
                            changed = true
                        end
                    end
                end
            end
        end
    end

    return changed
end

-- ── 5b. Rares Killed Ledger (`SfuiDB.rares.killed[npcID]`) ───────────────────
function merge.GetRaresKilledManifestSummary()
    local tbl = SfuiDB and SfuiDB.rares and SfuiDB.rares.killed
    if type(tbl) ~= "table" then
        return { h = 0, n = 0 }
    end

    local h = 5381
    local count = 0
    local npcIDs = {}
    for k, rec in pairs(tbl) do
        local nid = tonumber(k)
        if nid and type(rec) == "table" then
            npcIDs[#npcIDs + 1] = nid
        end
    end
    table_sort(npcIDs)

    for i = 1, #npcIDs do
        local nid = npcIDs[i]
        local rec = tbl[nid] or tbl[tostring(nid)]
        if type(rec) == "table" then
            if type(rec.by) == "table" and next(rec.by) ~= nil then
                local guids = {}
                for g, b in pairs(rec.by) do
                    if type(g) == "string" and type(b) == "table" then
                        guids[#guids + 1] = g
                    end
                end
                table_sort(guids)
                if #guids > 0 then
                    h = mix_value(mix_byte(h, 75), nid, nil, 0)
                    for j = 1, #guids do
                        local g = guids[j]
                        local b = rec.by[g]
                        h = mix_str(mix_byte(h, 71), g)
                        h = mix_value(mix_byte(h, 78), tonumber(b.n) or 1, nil, 0)
                        h = mix_value(mix_byte(h, 84), tonumber(b.t) or 0, nil, 0)
                    end
                    count = count + 1
                end
            elseif (tonumber(rec.n) or 0) > 0 then
                h = mix_value(mix_byte(h, 75), nid, nil, 0)
                h = mix_value(mix_byte(h, 78), tonumber(rec.n) or 1, nil, 0)
                h = mix_value(mix_byte(h, 84), tonumber(rec.t) or 0, nil, 0)
                count = count + 1
            end
        end
    end

    return {
        h = (count > 0) and h or 0,
        n = count,
    }
end

function merge.BuildRaresKilledPayload()
    local tbl = SfuiDB and SfuiDB.rares and SfuiDB.rares.killed
    if type(tbl) ~= "table" or next(tbl) == nil then
        return nil
    end
    return {
        killed = deep_copy(tbl),
    }
end

function merge.BuildRareKillDelta(npcID, guid)
    npcID = tonumber(npcID)
    if not npcID or type(guid) ~= "string" or guid == "" then return nil end
    local tbl = SfuiDB and SfuiDB.rares and SfuiDB.rares.killed
    local rec = type(tbl) == "table" and (tbl[npcID] or tbl[tostring(npcID)])
    local b = type(rec) == "table" and type(rec.by) == "table" and rec.by[guid]
    if type(b) ~= "table" then return nil end

    return {
        id = npcID,
        g  = guid,
        nm = b.nm,
        cl = b.cl,
        t  = tonumber(b.t) or tonumber(rec.t) or 0,
        n  = tonumber(b.n) or 1,
        f  = tonumber(rec.first) or tonumber(b.t) or 0,
    }
end

function merge.MergeRaresKilledInto(targetTbl, incoming)
    if type(targetTbl) ~= "table" or type(incoming) ~= "table" then return false end
    local inMap = (type(incoming.killed) == "table") and incoming.killed or incoming
    if type(inMap) ~= "table" then return false end

    local changed = false
    for k, inRec in pairs(inMap) do
        local nid = tonumber(k)
        if nid and type(inRec) == "table" then
            local strKey = tostring(nid)
            local cur = targetTbl[nid] or targetTbl[strKey]
            if type(cur) ~= "table" then
                cur = { n = 0, t = 0, by = {} }
                targetTbl[nid] = cur
                changed = true
            elseif targetTbl[strKey] and not targetTbl[nid] then
                targetTbl[nid] = cur
                targetTbl[strKey] = nil
                changed = true
            end
            if type(cur.by) ~= "table" then cur.by = {} end

            local inFirst = tonumber(inRec.first)
            if inFirst and inFirst > 0 and (not cur.first or inFirst < cur.first) then
                cur.first = inFirst
                changed = true
            end

            if type(inRec.by) == "table" then
                for g, inB in pairs(inRec.by) do
                    if type(g) == "string" and g ~= "" and type(inB) == "table" then
                        local inN = tonumber(inB.n) or 1
                        local inT = tonumber(inB.t) or tonumber(inRec.t) or 0
                        local curB = cur.by[g]
                        if type(curB) ~= "table" then
                            cur.by[g] = {
                                nm = inB.nm,
                                cl = inB.cl,
                                t  = inT,
                                n  = inN,
                            }
                            changed = true
                        else
                            if inN > (tonumber(curB.n) or 0) then
                                curB.n = inN
                                changed = true
                            end
                            if inT > (tonumber(curB.t) or 0) then
                                curB.t = inT
                                if inB.nm and inB.nm ~= "" then curB.nm = inB.nm end
                                if inB.cl and inB.cl ~= "" then curB.cl = inB.cl end
                                changed = true
                            else
                                if (not curB.nm or curB.nm == "") and inB.nm and inB.nm ~= "" then
                                    curB.nm = inB.nm
                                    changed = true
                                end
                                if (not curB.cl or curB.cl == "") and inB.cl and inB.cl ~= "" then
                                    curB.cl = inB.cl
                                    changed = true
                                end
                            end
                        end
                    end
                end
            end

            local totalN, maxT, minT = 0, 0, nil
            for _, b in pairs(cur.by) do
                if type(b) == "table" then
                    totalN = totalN + (tonumber(b.n) or 1)
                    local bt = tonumber(b.t) or 0
                    if bt > maxT then maxT = bt end
                    if bt > 0 and (not minT or bt < minT) then minT = bt end
                end
            end
            local recN = math_max(totalN, tonumber(inRec.n) or 0, tonumber(cur.n) or 0)
            local recT = math_max(maxT, tonumber(inRec.t) or 0, tonumber(cur.t) or 0)
            if recN ~= cur.n then
                cur.n = recN
                changed = true
            end
            if recT ~= cur.t then
                cur.t = recT
                changed = true
            end
            if minT and (not cur.first or minT < cur.first) then
                cur.first = minT
                changed = true
            end
        end
    end

    return changed
end

function merge.MergeRaresKilled(payload)
    if type(payload) ~= "table" then return false end
    SfuiDB = SfuiDB or {}
    SfuiDB.rares = SfuiDB.rares or {}
    if type(SfuiDB.rares.killed) ~= "table" then
        SfuiDB.rares.killed = {}
    end

    local changed = merge.MergeRaresKilledInto(SfuiDB.rares.killed, payload)
    if changed and sfui.rares and sfui.rares.Bump then
        sfui.rares.Bump("sync_kill")
    end
    return changed
end

function merge.MergeRareKillDelta(delta)
    if type(delta) ~= "table" or type(delta.g) ~= "string" or delta.g == "" then
        return false
    end
    local nid = tonumber(delta.id)
    if not nid then return false end

    return merge.MergeRaresKilled({
        killed = {
            [nid] = {
                first = tonumber(delta.f) or tonumber(delta.t) or 0,
                t     = tonumber(delta.t) or 0,
                n     = tonumber(delta.n) or 1,
                by    = {
                    [delta.g] = {
                        nm = delta.nm,
                        cl = delta.cl,
                        t  = tonumber(delta.t) or 0,
                        n  = tonumber(delta.n) or 1,
                    },
                },
            },
        },
    })
end

-- ── 6. Active Quests & Dungeon Journal Quests (`SfuiDB.alts[guid]`) ──────────
local djQuestIDSet = nil
local function get_dj_quest_id_set()
    if djQuestIDSet then return djQuestIDSet end
    local db = sfui.dj_camelot or (sfui.data and sfui.data.dj_camelot)
    if not db then return nil end
    djQuestIDSet = {}
    local function add_list(list)
        if type(list) ~= "table" then return end
        for _, inst in ipairs(list) do
            if type(inst) == "table" and type(inst.quests) == "table" then
                for _, q in ipairs(inst.quests) do
                    if type(q) == "table" and q.id then
                        djQuestIDSet[q.id] = true
                        if type(q.chain) == "table" then
                            for _, s in ipairs(q.chain) do
                                if type(s) == "table" and s.id then
                                    djQuestIDSet[s.id] = true
                                end
                            end
                        elseif type(q.chainStart) == "table" and q.chainStart.id then
                            djQuestIDSet[q.chainStart.id] = true
                        end
                    end
                end
            end
        end
    end
    add_list(db.dungeons)
    add_list(db.raids)
    return djQuestIDSet
end

local function quest_entry_equal(qa, qb)
    if type(qa) ~= "table" or type(qb) ~= "table" then return false end
    if qa.t ~= qb.t or qa.c ~= qb.c or qa.p ~= qb.p or qa.cl ~= qb.cl or qa.l ~= qb.l or qa.g ~= qb.g then
        return false
    end
    local oa, ob = qa.o, qb.o
    if (oa == nil) ~= (ob == nil) then return false end
    if type(oa) == "table" and type(ob) == "table" then
        if #oa ~= #ob then return false end
        for i = 1, #oa do
            if oa[i] ~= ob[i] then return false end
        end
    end
    local fa, fb = qa.f, qb.f
    if (fa == nil) ~= (fb == nil) then return false end
    if type(fa) == "table" and type(fb) == "table" then
        if #fa ~= #fb then return false end
        for i = 1, #fa do
            if fa[i] ~= fb[i] then return false end
        end
    end
    return true
end

local function active_quests_equal(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for qID, qa in pairs(a) do
        if not quest_entry_equal(qa, b[qID]) then
            return false
        end
    end
    for qID in pairs(b) do
        if a[qID] == nil then return false end
    end
    return true
end

local function is_quest_log_class_quest(questID, questLogIndex, headerTitle)
    local qHelper = sfui.tracker and sfui.tracker.helpers and sfui.tracker.helpers.quest
    if qHelper and qHelper.IsClassQuest then
        return qHelper.IsClassQuest(questID, questLogIndex, headerTitle)
    end
    if sfui.questlog and sfui.questlog.IsClassQuest then
        return sfui.questlog.IsClassQuest(questID, questLogIndex, headerTitle)
    end
    if type(headerTitle) == "string" and headerTitle ~= "" and _G.UnitClass then
        local pClass = _G.UnitClass("player")
        if pClass and headerTitle:lower() == pClass:lower() then
            return true
        end
    end
    return false
end

local function is_local_quest_completed(questID)
    questID = tonumber(questID)
    if not questID or questID <= 0 then return false end
    return (sfui.common and sfui.common.is_quest_completed and sfui.common.is_quest_completed(questID)) == true
end

local function build_quest_entry(questID, questLogIndex, title, level, suggestedGroup, isComplete, headerTitle,
                                 fallbackEntry)
    local C_QuestLog = _G.C_QuestLog
    if (not title or title == "") and C_QuestLog and C_QuestLog.GetTitleForQuestID then
        title = C_QuestLog.GetTitleForQuestID(questID)
    end
    if (not title or title == "") and type(fallbackEntry) == "table" and fallbackEntry.t then
        title = fallbackEntry.t
    end
    if (not level or level <= 0) and C_QuestLog and C_QuestLog.GetQuestDifficultyLevel then
        level = tonumber(C_QuestLog.GetQuestDifficultyLevel(questID)) or 0
    end
    if (not level or level <= 0) and type(fallbackEntry) == "table" and fallbackEntry.l then
        level = tonumber(fallbackEntry.l) or 0
    end
    if (not suggestedGroup or suggestedGroup <= 1) and C_QuestLog and C_QuestLog.GetSuggestedGroupSize then
        suggestedGroup = tonumber(C_QuestLog.GetSuggestedGroupSize(questID)) or 1
    end
    if (not suggestedGroup or suggestedGroup <= 1) and type(fallbackEntry) == "table" and fallbackEntry.g then
        suggestedGroup = tonumber(fallbackEntry.g) or 1
    end
    if C_QuestLog and C_QuestLog.IsComplete then
        isComplete = C_QuestLog.IsComplete(questID) or isComplete
    end
    if not isComplete and questLogIndex and _G.GetQuestLogTitle then
        local _, _, _, _, _, qComp = _G.GetQuestLogTitle(questLogIndex)
        if qComp == 1 or qComp == true then
            isComplete = true
        end
    end
    local isClassQuest = is_quest_log_class_quest(questID, questLogIndex, headerTitle)
        or (type(fallbackEntry) == "table" and fallbackEntry.cl == 1)

    local objList = {}
    local finList = {}
    local hasAnyFinished = false
    local allObjectivesFinished = false
    local progSummary = nil
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
        local objs = C_QuestLog.GetQuestObjectives(questID)
        if type(objs) == "table" and #objs > 0 then
            local allFin = true
            local sawObj = false
            for _, obj in ipairs(objs) do
                if type(obj) == "table" and obj.text and obj.text ~= "" then
                    sawObj = true
                    local clean = tostring(obj.text):gsub(" / ", "/")
                    table_insert(objList, clean)
                    local isFin = (obj.finished == true or obj.finished == 1)
                    table_insert(finList, isFin and 1 or 0)
                    if isFin then
                        hasAnyFinished = true
                    else
                        allFin = false
                    end
                    if not progSummary and obj.numRequired and obj.numRequired > 0 and obj.numFulfilled then
                        progSummary = tostring(obj.numFulfilled) .. "/" .. tostring(obj.numRequired)
                    end
                end
            end
            if sawObj and allFin then
                allObjectivesFinished = true
            end
        end
    end
    if #objList == 0 and questLogIndex and _G.GetNumQuestLeaderBoards and _G.GetQuestLogLeaderBoard then
        local numLB = _G.GetNumQuestLeaderBoards(questLogIndex) or 0
        if numLB > 0 then
            local allFin = true
            local sawObj = false
            for objIdx = 1, numLB do
                local desc, _, isFinished = _G.GetQuestLogLeaderBoard(objIdx, questLogIndex)
                if desc and desc ~= "" then
                    sawObj = true
                    local clean = tostring(desc):gsub(" / ", "/")
                    table_insert(objList, clean)
                    local isFin = (isFinished == true or isFinished == 1)
                    table_insert(finList, isFin and 1 or 0)
                    if isFin then
                        hasAnyFinished = true
                    else
                        allFin = false
                    end
                    if not progSummary then
                        progSummary = clean:match("(%d+/%d+)")
                    end
                end
            end
            if sawObj and allFin then
                allObjectivesFinished = true
            end
        end
    end

    if not isComplete and allObjectivesFinished then
        isComplete = true
    end

    return {
        t  = title,
        c  = isComplete and 1 or 0,
        p  = progSummary,
        o  = #objList > 0 and objList or nil,
        f  = hasAnyFinished and finList or nil,
        l  = (level and level > 0) and level or nil,
        g  = (suggestedGroup and suggestedGroup > 1) and suggestedGroup or nil,
        cl = isClassQuest and 1 or nil,
    }
end

local function scan_current_active_quests(prevActive, extraQuestIDs)
    local activeQuests = {}
    local C_QuestLog = _G.C_QuestLog
    local GetNumQuestLogEntries = _G.GetNumQuestLogEntries
    local GetQuestLogTitle = _G.GetQuestLogTitle

    local numEntries, totalQuests = 0, 0
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
        numEntries, totalQuests = C_QuestLog.GetNumQuestLogEntries()
    elseif GetNumQuestLogEntries then
        numEntries, totalQuests = GetNumQuestLogEntries()
    end
    numEntries = tonumber(numEntries) or 0
    totalQuests = tonumber(totalQuests) or 0

    local numQuests = 0
    local currentHeaderTitle = nil

    for i = 1, numEntries do
        local questID, title, isHeader, isComplete = nil, nil, false, false
        local level, suggestedGroup = 0, 1
        if C_QuestLog and C_QuestLog.GetInfo then
            local info = C_QuestLog.GetInfo(i)
            if info then
                isHeader = info.isHeader
                questID = tonumber(info.questID)
                title = info.title
                level = tonumber(info.level) or 0
                suggestedGroup = tonumber(info.suggestedGroup) or 1
            end
        elseif GetQuestLogTitle then
            local qTitle, qLevel, qGroup, qHeader, _, qComp, _, qID = GetQuestLogTitle(i)
            title = qTitle
            level = tonumber(qLevel) or 0
            suggestedGroup = tonumber(qGroup) or 1
            isHeader = qHeader
            isComplete = (qComp == 1)
            questID = tonumber(qID)
        end

        if isHeader then
            currentHeaderTitle = title
        elseif questID and questID > 0 then
            if not activeQuests[questID] then
                numQuests = numQuests + 1
            end
            activeQuests[questID] = build_quest_entry(
                questID,
                i,
                title,
                level,
                suggestedGroup,
                isComplete,
                currentHeaderTitle,
                prevActive and prevActive[questID] or nil
            )
        end
    end

    -- Recover any active quests hidden under collapsed Quest Log headers or accepted this frame
    if C_QuestLog and C_QuestLog.IsOnQuest then
        local candidates = nil
        if C_QuestLog.GetNumQuestWatches and C_QuestLog.GetQuestIDForQuestWatchIndex then
            local numWatches = tonumber(C_QuestLog.GetNumQuestWatches()) or 0
            for wIdx = 1, numWatches do
                local wQID = tonumber(C_QuestLog.GetQuestIDForQuestWatchIndex(wIdx))
                if wQID and wQID > 0 and not activeQuests[wQID] then
                    candidates = candidates or {}
                    candidates[wQID] = true
                end
            end
        end
        if type(prevActive) == "table" then
            for rawQID in pairs(prevActive) do
                local qID = tonumber(rawQID)
                if qID and qID > 0 and not activeQuests[qID] then
                    candidates = candidates or {}
                    candidates[qID] = true
                end
            end
        end
        if type(extraQuestIDs) == "table" then
            for rawQID in pairs(extraQuestIDs) do
                local qID = tonumber(rawQID)
                if qID and qID > 0 and not activeQuests[qID] then
                    candidates = candidates or {}
                    candidates[qID] = true
                end
            end
        end
        if candidates then
            for qID in pairs(candidates) do
                if not activeQuests[qID] and C_QuestLog.IsOnQuest(qID) then
                    local qLogIdx = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(qID)
                    local info = qLogIdx and C_QuestLog.GetInfo and C_QuestLog.GetInfo(qLogIdx) or nil
                    local hdrTitle = nil
                    if C_QuestLog.GetHeaderIndexForQuest and C_QuestLog.GetInfo then
                        local hIdx = C_QuestLog.GetHeaderIndexForQuest(qID)
                        local hInfo = hIdx and C_QuestLog.GetInfo(hIdx)
                        if hInfo and hInfo.title then
                            hdrTitle = hInfo.title
                        end
                    end
                    numQuests = numQuests + 1
                    activeQuests[qID] = build_quest_entry(
                        qID,
                        qLogIdx,
                        info and info.title or nil,
                        info and tonumber(info.level) or 0,
                        info and tonumber(info.suggestedGroup) or 1,
                        false,
                        hdrTitle,
                        prevActive and prevActive[qID] or nil
                    )
                end
            end
        end
    end

    numQuests = math_max(numQuests, totalQuests)

    local maxQuests = (_G.Constants and _G.Constants.QuestLogConsts and _G.Constants.QuestLogConsts.MAXIMUM_NUM_QUESTS_LOG_CAN_ACCEPT)
        or (C_QuestLog and C_QuestLog.GetMaxNumQuestsCanAccept and C_QuestLog.GetMaxNumQuestsCanAccept())
        or (C_QuestLog and C_QuestLog.GetMaxNumQuests and C_QuestLog.GetMaxNumQuests())
        or 20

    return activeQuests, numQuests, maxQuests
end

local function sync_completed_for_peer_quests(myAlt, myGUID, activeQuests, completedOut)
    if type(myAlt) ~= "table" or not SfuiDB or type(SfuiDB.alts) ~= "table" then
        return false
    end
    myAlt.completedQuests = myAlt.completedQuests or {}
    local anyAdded = false
    for peerGUID, peerAlt in pairs(SfuiDB.alts) do
        local sameRuleset = not (sfui.alts and sfui.alts.IsSameRuleset) or sfui.alts.IsSameRuleset(peerAlt, peerGUID)
        if peerGUID ~= myGUID and sameRuleset and type(peerAlt) == "table" and type(peerAlt.activeQuests) == "table" then
            for rawQID in pairs(peerAlt.activeQuests) do
                local qID = tonumber(rawQID)
                if qID and qID > 0 and not (activeQuests and activeQuests[qID]) and myAlt.completedQuests[qID] ~= 1 then
                    if is_local_quest_completed(qID) then
                        myAlt.completedQuests[qID] = 1
                        anyAdded = true
                        if completedOut then
                            completedOut[#completedOut + 1] = qID
                        end
                    end
                end
            end
        end
    end
    return anyAdded
end

function merge.CheckLocalCompletedForPeerQuests()
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    if not myGUID or not SfuiDB or type(SfuiDB.alts) ~= "table" then
        return false
    end
    local myAlt = SfuiDB.alts[myGUID]
    if type(myAlt) ~= "table" then
        return false
    end
    local added = sync_completed_for_peer_quests(myAlt, myGUID, myAlt.activeQuests, nil)
    if added then
        local now = (GetServerTime and GetServerTime()) or time()
        myAlt.questsRev = math_max((tonumber(myAlt.questsRev) or 0) + 1, now)
        myAlt._questsDirtyForFullSync = true
        invalidate_quest_digest_cache()
    end
    return added
end

local function hash_digest_string(h, str)
    for i = 1, #str do
        h = (h * 33 + string_byte(str, i)) % 4294967296
    end
    return (h * 33 + 124) % 4294967296
end

function merge.CountCompletedQuests(alt)
    if type(alt) ~= "table" or type(alt.completedQuests) ~= "table" then
        return 0
    end
    local compCount = 0
    for _, cv in pairs(alt.completedQuests) do
        if cv and cv ~= 0 then
            compCount = compCount + 1
        end
    end
    return compCount
end

function merge.ComputeActiveQuestsDigest(alt)
    if type(alt) ~= "table" then return 0 end
    local h = 5381

    local capN = type(alt.questCap) == "table" and (tonumber(alt.questCap.n) or 0) or 0
    local capM = type(alt.questCap) == "table" and (tonumber(alt.questCap.m) or 0) or 0
    h = hash_digest_string(h, tostring(capN) .. "/" .. tostring(capM))

    if type(alt.activeQuests) == "table" then
        table_wipe_safe(digestQIDsScratch)
        for rawID in pairs(alt.activeQuests) do
            local nID = tonumber(rawID)
            if nID and nID > 0 then
                digestQIDsScratch[#digestQIDsScratch + 1] = nID
            end
        end
        table_sort(digestQIDsScratch)
        for _, qID in ipairs(digestQIDsScratch) do
            local q = alt.activeQuests[qID] or alt.activeQuests[tostring(qID)]
            if type(q) == "table" then
                if q._partial == 1 then
                    h = hash_digest_string(h, tostring(qID) .. ":P")
                else
                    h = hash_digest_string(h, tostring(qID) .. ":" .. tostring(tonumber(q.c) or 0))
                    if type(q.o) == "table" then
                        for i = 1, #q.o do
                            local flag = type(q.f) == "table" and (tonumber(q.f[i]) or 0) or 0
                            h = hash_digest_string(h, tostring(q.o[i] or "") .. "#" .. tostring(flag))
                        end
                    end
                end
            end
        end
        table_wipe_safe(digestQIDsScratch)
    end

    return h
end

local function resolve_delta_quest_title(prevActive, cID)
    local prev = prevActive and prevActive[cID]
    if type(prev) == "table" and type(prev.t) == "string" and prev.t ~= "" then
        return prev.t
    end
    local C_QuestLog = _G.C_QuestLog
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local t = C_QuestLog.GetTitleForQuestID(cID)
        if type(t) == "string" and t ~= "" then
            return t
        end
    end
    return nil
end

local deltaAllActiveScratch = {}
local deltaCompletedSeenScratch = {}
local deltaPeerCompletedScratch = {}

function merge.ScanActiveQuestsDelta(turnedInMap, acceptedMap)
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    if not myGUID then return nil end

    SfuiDB = SfuiDB or {}
    SfuiDB.alts = SfuiDB.alts or {}
    local alt = SfuiDB.alts[myGUID]
    if type(alt) ~= "table" then
        local uName, uArg2
        if _G.UnitName then
            uName, uArg2 = _G.UnitName("player")
        end
        alt = {
            name    = uName or nil,
            surname = (sfui.isCamelot and uArg2 and uArg2 ~= "") and uArg2 or nil,
            realm   = (GetRealmName and GetRealmName()) or "",
            class   = _G.UnitClass and select(2, _G.UnitClass("player")) or nil,
            level   = _G.UnitLevel and _G.UnitLevel("player") or nil,
        }
        if sfui.alts and sfui.alts.RepairAltEntry then
            sfui.alts.RepairAltEntry(alt, myGUID, true)
        end
        SfuiDB.alts[myGUID] = alt
    end

    normalize_alt_quest_tables(alt)
    local prevActive = alt.activeQuests or {}
    local hadPrevScan = (alt.questsRev ~= nil) or (next(prevActive) ~= nil)
    local justAccepted = nil
    if type(acceptedMap) == "table" then
        for qid in pairs(acceptedMap) do
            local nID = tonumber(qid)
            if nID and nID > 0 then
                justAccepted = justAccepted or {}
                justAccepted[nID] = true
            end
        end
    end
    local activeQuests, numQuests, maxQuests = scan_current_active_quests(prevActive, acceptedMap)
    if type(acceptedMap) == "table" then
        for qid in pairs(acceptedMap) do
            acceptedMap[qid] = nil
        end
    end

    local updated = nil
    local hasUpdated = false
    local removed = nil
    local completed = nil
    local newlyReady = nil
    local hasNewlyReady = false
    local newlyTurnedIn = nil
    local hasNewlyTurnedIn = false
    local metaChanged = false

    alt.completedQuests = alt.completedQuests or {}
    normalizedQuestTables[alt.completedQuests] = true
    alt.djQuests = alt.djQuests or {}
    normalizedQuestTables[alt.djQuests] = true
    local djSet = get_dj_quest_id_set()

    table_wipe_safe(deltaAllActiveScratch)
    table_wipe_safe(deltaCompletedSeenScratch)

    local function record_completed_entry(cID, isLiveTurnIn)
        cID = tonumber(cID)
        if not cID or cID <= 0 then return end
        if alt.completedQuests[cID] ~= 1 then
            alt.completedQuests[cID] = 1
            metaChanged = true
        end
        if djSet and djSet[cID] and alt.djQuests[cID] ~= 2 then
            alt.djQuests[cID] = 2
            metaChanged = true
        end
        if not deltaCompletedSeenScratch[cID] then
            deltaCompletedSeenScratch[cID] = true
            completed = completed or {}
            completed[#completed + 1] = cID
        end
        if isLiveTurnIn then
            local t = resolve_delta_quest_title(prevActive, cID)
            if t and t ~= "" then
                newlyTurnedIn = newlyTurnedIn or {}
                newlyTurnedIn[cID] = t
                hasNewlyTurnedIn = true
            end
        end
    end

    if type(turnedInMap) == "table" then
        for qid in pairs(turnedInMap) do
            record_completed_entry(qid, true)
            turnedInMap[qid] = nil
        end
    end

    for qID, qEntry in pairs(activeQuests) do
        deltaAllActiveScratch[#deltaAllActiveScratch + 1] = qID
        local prev = prevActive[qID]
        if not quest_entry_equal(prev, qEntry) then
            updated = updated or {}
            updated[qID] = deep_copy(qEntry)
            hasUpdated = true
        end
        if qEntry.c == 1 then
            local wasIncomplete = (type(prev) == "table" and prev._partial ~= 1 and prev.c ~= 1)
                or (prev == nil and ((justAccepted and justAccepted[qID]) or hadPrevScan))
            if wasIncomplete then
                local t = (type(qEntry.t) == "string" and qEntry.t ~= "" and qEntry.t)
                    or resolve_delta_quest_title(prevActive, qID)
                if t and t ~= "" then
                    newlyReady = newlyReady or {}
                    newlyReady[qID] = t
                    hasNewlyReady = true
                end
            end
        end
        if djSet and djSet[qID] and alt.djQuests[qID] ~= 1 then
            alt.djQuests[qID] = 1
            metaChanged = true
        end
    end

    for qID in pairs(prevActive) do
        if activeQuests[qID] == nil then
            if is_local_quest_completed(qID) then
                record_completed_entry(qID, true)
            else
                removed = removed or {}
                removed[#removed + 1] = qID
                if djSet and djSet[qID] and alt.djQuests[qID] == 1 and alt.completedQuests[qID] ~= 1 then
                    alt.djQuests[qID] = nil
                    metaChanged = true
                end
            end
        end
    end

    table_wipe_safe(deltaPeerCompletedScratch)
    if sync_completed_for_peer_quests(alt, myGUID, activeQuests, completed or deltaPeerCompletedScratch) then
        metaChanged = true
        if not completed and #deltaPeerCompletedScratch > 0 then
            local peerCompleted = {}
            for i = 1, #deltaPeerCompletedScratch do
                peerCompleted[i] = deltaPeerCompletedScratch[i]
            end
            completed = peerCompleted
        end
    end
    table_wipe_safe(deltaPeerCompletedScratch)
    if completed and #completed > 0 then
        metaChanged = true
    end

    local prevCap = alt.questCap
    local capChanged = (type(prevCap) ~= "table" or prevCap.n ~= numQuests or prevCap.m ~= maxQuests)
    local hasRemoved = removed ~= nil and #removed > 0
    local hasCompleted = completed ~= nil and #completed > 0

    if not hasUpdated and not hasRemoved and not hasCompleted and not capChanged then
        table_wipe_safe(deltaAllActiveScratch)
        table_wipe_safe(deltaCompletedSeenScratch)
        if metaChanged then
            alt._questsDirtyForFullSync = true
            invalidate_quest_digest_cache()
        end
        return nil
    end

    normalizedQuestTables[activeQuests] = true
    alt.activeQuests = activeQuests
    if type(prevCap) == "table" then
        prevCap.n = numQuests
        prevCap.m = maxQuests
    else
        alt.questCap = { n = numQuests, m = maxQuests }
    end

    local allActive = {}
    for i = 1, #deltaAllActiveScratch do
        allActive[i] = deltaAllActiveScratch[i]
    end
    table_sort(allActive)
    table_wipe_safe(deltaAllActiveScratch)
    table_wipe_safe(deltaCompletedSeenScratch)

    local now = (GetServerTime and GetServerTime()) or time()
    alt.questsRev = math_max((tonumber(alt.questsRev) or 0) + 1, now)
    if metaChanged then
        alt._questsDirtyForFullSync = true
    end
    invalidate_quest_digest_cache()

    return {
        g   = myGUID,
        n   = alt.name,
        sn  = alt.surname,
        r   = alt.realm,
        c   = alt.class,
        l   = alt.level,
        rev = alt.questsRev,
        h   = merge.ComputeActiveQuestsDigest(alt),
        cap = deep_copy(alt.questCap),
        all = allActive,
        u   = hasUpdated and updated or nil,
        rem = hasRemoved and removed or nil,
        d   = hasCompleted and completed or nil,
        rdy = hasNewlyReady and newlyReady or nil,
        ti  = hasNewlyTurnedIn and newlyTurnedIn or nil,
    }
end

local notifiedReadyByPeer = {}

function merge.MergeQuestProgDelta(delta)
    if type(delta) ~= "table" or type(delta.g) ~= "string" then return false, false, false, nil end
    local guid = delta.g
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    if guid == myGUID then return false, false, false, nil end

    SfuiDB = SfuiDB or {}
    SfuiDB.alts = SfuiDB.alts or {}
    local alt = SfuiDB.alts[guid]
    if type(alt) ~= "table" then
        alt = {
            name    = delta.n,
            surname = delta.sn,
            realm   = delta.r,
            class   = delta.c,
            level   = delta.l,
        }
        SfuiDB.alts[guid] = alt
    else
        if delta.n and not alt.name then alt.name = delta.n end
        if delta.sn and not alt.surname then alt.surname = delta.sn end
        if delta.c and not alt.class then alt.class = delta.c end
        if delta.l then alt.level = delta.l end
    end
    if sfui.alts and sfui.alts.RepairAltEntry then
        sfui.alts.RepairAltEntry(alt, guid, false)
    end

    normalize_alt_quest_tables(alt)

    local inRev = tonumber(delta.rev) or 0
    local curRev = tonumber(alt.questsRev) or 0
    if inRev > 0 and curRev > 0 and inRev <= curRev then
        return false, false, false, nil
    end

    if type(delta.cap) == "table" then
        alt.questCap = deep_copy(delta.cap)
    end

    alt.activeQuests = alt.activeQuests or {}
    alt.completedQuests = alt.completedQuests or {}
    alt.djQuests = alt.djQuests or {}
    local djSet = get_dj_quest_id_set()
    local C_QuestLog = _G.C_QuestLog
    local peerReadySeen = notifiedReadyByPeer[guid]
    if not peerReadySeen then
        peerReadySeen = {}
        notifiedReadyByPeer[guid] = peerReadySeen
    end
    local completedEvents = nil
    local eventSeen = nil

    local function push_event(qID, rawTitle, kind)
        qID = tonumber(qID)
        if not qID or qID <= 0 then return end
        if eventSeen and eventSeen[qID] then return end
        local title = (type(rawTitle) == "string" and rawTitle ~= "") and rawTitle or nil
        if not title and type(alt.activeQuests[qID]) == "table" and type(alt.activeQuests[qID].t) == "string" and alt.activeQuests[qID].t ~= "" then
            title = alt.activeQuests[qID].t
        end
        if not title and C_QuestLog and C_QuestLog.GetTitleForQuestID then
            local t = C_QuestLog.GetTitleForQuestID(qID)
            if type(t) == "string" and t ~= "" then
                title = t
            end
        end
        if not title or title == "" then return end
        eventSeen = eventSeen or {}
        eventSeen[qID] = true
        completedEvents = completedEvents or {}
        completedEvents[#completedEvents + 1] = {
            id    = qID,
            title = title,
            kind  = kind,
        }
    end

    if type(delta.rdy) == "table" then
        for rawID, title in pairs(delta.rdy) do
            local nID = tonumber(rawID)
            if nID and not peerReadySeen[nID] then
                peerReadySeen[nID] = true
                push_event(nID, title, "complete")
            end
        end
    end

    if type(delta.rem) == "table" then
        for _, qid in ipairs(delta.rem) do
            local nID = tonumber(qid)
            if nID then
                alt.activeQuests[nID] = nil
                peerReadySeen[nID] = nil
                if alt.djQuests[nID] == 1 and alt.completedQuests[nID] ~= 1 then
                    alt.djQuests[nID] = nil
                end
            end
        end
    end

    if type(delta.u) == "table" then
        for k, v in pairs(delta.u) do
            local nID = tonumber(k)
            if nID and type(v) == "table" then
                local prev = alt.activeQuests[nID]
                if v.c == 1 and type(prev) == "table" and prev._partial ~= 1 and prev.c ~= 1 and not peerReadySeen[nID] then
                    peerReadySeen[nID] = true
                    push_event(nID, v.t or prev.t, "complete")
                elseif v.c ~= 1 then
                    peerReadySeen[nID] = nil
                end
                alt.activeQuests[nID] = deep_copy(v)
                if djSet and djSet[nID] then
                    alt.djQuests[nID] = 1
                end
            end
        end
    end

    if type(delta.ti) == "table" then
        for rawID, title in pairs(delta.ti) do
            local nID = tonumber(rawID)
            if nID and not peerReadySeen[nID] then
                push_event(nID, title, "turnin")
            end
        end
    end

    if type(delta.d) == "table" then
        for _, qid in ipairs(delta.d) do
            local nID = tonumber(qid)
            if nID then
                local prev = alt.activeQuests[nID]
                if not peerReadySeen[nID] and type(prev) == "table" and prev._partial ~= 1 and prev.c ~= 1 and prev.t then
                    push_event(nID, prev.t, "turnin")
                end
                alt.activeQuests[nID] = nil
                peerReadySeen[nID] = nil
                alt.completedQuests[nID] = 1
                if djSet and djSet[nID] then
                    alt.djQuests[nID] = 2
                end
            end
        end
    end

    local missingDetails = false
    if type(delta.all) == "table" then
        local allSet = {}
        for _, qid in ipairs(delta.all) do
            local nID = tonumber(qid)
            if nID and nID > 0 then
                allSet[nID] = true
                if alt.activeQuests[nID] == nil then
                    alt.activeQuests[nID] = {
                        c        = 0,
                        _partial = 1,
                    }
                    if djSet and djSet[nID] and alt.djQuests[nID] ~= 2 then
                        alt.djQuests[nID] = 1
                    end
                    missingDetails = true
                elseif alt.activeQuests[nID]._partial == 1 then
                    missingDetails = true
                end
            end
        end
        for qID in pairs(alt.activeQuests) do
            if not allSet[qID] then
                alt.activeQuests[qID] = nil
                if alt.djQuests[qID] == 1 and alt.completedQuests[qID] ~= 1 then
                    alt.djQuests[qID] = nil
                end
            end
        end
    end

    local expectedHash = tonumber(delta.h)
    if expectedHash and not missingDetails then
        local postHash = merge.ComputeActiveQuestsDigest(alt)
        if postHash ~= expectedHash then
            missingDetails = true
        end
    end

    if inRev > 0 and not missingDetails then
        alt.questsRev = math_max(curRev, inRev)
    end

    local localCompChanged = merge.CheckLocalCompletedForPeerQuests()

    if sfui.tracker and sfui.tracker.RequestRefresh then
        sfui.tracker.RequestRefresh(0.05)
    end
    if sfui.dungeonjournal and sfui.dungeonjournal.Rebuild then
        local djFrame = sfui.dungeonjournal.GetFrame and sfui.dungeonjournal.GetFrame()
        if djFrame and djFrame:IsShown() then
            sfui.dungeonjournal.Rebuild()
        end
    end
    return true, missingDetails, localCompChanged, completedEvents
end

function merge.ScanLocalQuestsAndDJ(justCompletedQuestID, acceptedMap)
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    if not myGUID then return nil, false, false end

    SfuiDB = SfuiDB or {}
    SfuiDB.alts = SfuiDB.alts or {}
    local alt = SfuiDB.alts[myGUID]
    if type(alt) ~= "table" then
        local uName, uArg2
        if _G.UnitName then
            uName, uArg2 = _G.UnitName("player")
        end
        alt = {
            name    = uName or nil,
            surname = (sfui.isCamelot and uArg2 and uArg2 ~= "") and uArg2 or nil,
            realm   = (GetRealmName and GetRealmName()) or "",
            class   = _G.UnitClass and select(2, _G.UnitClass("player")) or nil,
            level   = _G.UnitLevel and _G.UnitLevel("player") or nil,
        }
        if sfui.alts and sfui.alts.RepairAltEntry then
            sfui.alts.RepairAltEntry(alt, myGUID, true)
        end
        SfuiDB.alts[myGUID] = alt
    end

    normalize_alt_quest_tables(alt)
    local fullSyncNeeded = (alt._questsDirtyForFullSync == true)
    local changed = fullSyncNeeded
    alt._questsDirtyForFullSync = nil

    alt.completedQuests = alt.completedQuests or {}
    if justCompletedQuestID and tonumber(justCompletedQuestID) then
        local cID = tonumber(justCompletedQuestID)
        if alt.completedQuests[cID] ~= 1 then
            alt.completedQuests[cID] = 1
            changed = true
            fullSyncNeeded = true
        end
    end

    local prevActive = alt.activeQuests or {}
    local activeQuests, numQuests, maxQuests = scan_current_active_quests(prevActive, acceptedMap)
    if type(acceptedMap) == "table" then
        for qid in pairs(acceptedMap) do
            acceptedMap[qid] = nil
        end
    end

    for qID in pairs(prevActive) do
        if activeQuests[qID] == nil and alt.completedQuests[qID] ~= 1 and is_local_quest_completed(qID) then
            alt.completedQuests[qID] = 1
            changed = true
            fullSyncNeeded = true
        end
    end

    if sync_completed_for_peer_quests(alt, myGUID, activeQuests, nil) then
        changed = true
        fullSyncNeeded = true
    end

    local prevCap = alt.questCap
    if type(prevCap) ~= "table" or prevCap.n ~= numQuests or prevCap.m ~= maxQuests then
        changed = true
    end
    if not changed and not active_quests_equal(alt.activeQuests, activeQuests) then
        changed = true
    end

    alt.activeQuests = activeQuests
    alt.questCap = { n = numQuests, m = maxQuests }

    -- Scan Camelot / Classic Dungeon Journal quests & chain steps
    local djSet = get_dj_quest_id_set()
    if djSet then
        local djQuests = alt.djQuests or {}
        local isDoneFn = (sfui.dungeonjournal and sfui.dungeonjournal.IsQuestCompleted)
            or (sfui.common and sfui.common.is_quest_completed)
        for qID in pairs(djSet) do
            local newState = nil
            if activeQuests[qID] then
                newState = 1
            elseif (isDoneFn and isDoneFn(qID)) or alt.completedQuests[qID] then
                newState = 2
                if alt.completedQuests[qID] ~= 1 then
                    alt.completedQuests[qID] = 1
                    changed = true
                    fullSyncNeeded = true
                end
            end
            if djQuests[qID] ~= newState then
                djQuests[qID] = newState
                changed = true
                fullSyncNeeded = true
            end
        end
        alt.djQuests = djQuests
    end

    if changed or not alt.questsRev then
        local now = (GetServerTime and GetServerTime()) or time()
        alt.questsRev = math_max((tonumber(alt.questsRev) or 0) + 1, now)
        invalidate_quest_digest_cache()
    end
    return myGUID, changed, fullSyncNeeded
end

local function build_alt_quest_header(guid, alt)
    return {
        guid     = guid,
        name     = alt.name,
        surname  = alt.surname,
        realm    = alt.realm,
        class    = alt.class,
        level    = alt.level,
        rev      = tonumber(alt.questsRev) or tonumber(alt.lastUpdate) or 1,
        questCap = alt.questCap or {},
    }
end

function merge.BuildQuestsPayload(guid)
    if not guid or not SfuiDB or not SfuiDB.alts or type(SfuiDB.alts[guid]) ~= "table" then
        return nil
    end
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    if guid == myGUID and merge.ScanLocalQuestsAndDJ then
        merge.ScanLocalQuestsAndDJ()
    end
    local alt = SfuiDB.alts[guid]
    normalize_alt_quest_tables(alt)
    local payload           = build_alt_quest_header(guid, alt)
    payload.activeQuests    = alt.activeQuests or {}
    payload.completedQuests = alt.completedQuests or {}
    payload.djQuests        = alt.djQuests or {}
    return payload
end

function merge.BuildActiveQuestsPayload(guid)
    if not guid or not SfuiDB or not SfuiDB.alts or type(SfuiDB.alts[guid]) ~= "table" then
        return nil
    end
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    if guid == myGUID and merge.ScanActiveQuestsDelta then
        merge.ScanActiveQuestsDelta()
    end
    local alt = SfuiDB.alts[guid]
    normalize_alt_quest_tables(alt)
    local payload = build_alt_quest_header(guid, alt)
    payload.activeQuests = alt.activeQuests or {}
    return payload
end

function merge.BuildQuestDigestPayload(guid)
    if not guid or not SfuiDB or not SfuiDB.alts or type(SfuiDB.alts[guid]) ~= "table" then
        return nil
    end
    local alt = SfuiDB.alts[guid]
    normalize_alt_quest_tables(alt)
    local rev = tonumber(alt.questsRev) or tonumber(alt.lastUpdate) or 0
    if cachedDigestGUID == guid
        and cachedDigestRev == rev
        and cachedDigestActiveRef == alt.activeQuests
        and cachedDigestCompletedRef == alt.completedQuests
        and cachedDigestHash ~= nil
        and cachedDigestCompCount ~= nil then
        return {
            g  = guid,
            r  = rev,
            h  = cachedDigestHash,
            cc = cachedDigestCompCount,
        }
    end
    local h = merge.ComputeActiveQuestsDigest(alt)
    local cc = merge.CountCompletedQuests(alt)
    cachedDigestGUID = guid
    cachedDigestRev = rev
    cachedDigestActiveRef = alt.activeQuests
    cachedDigestCompletedRef = alt.completedQuests
    cachedDigestHash = h
    cachedDigestCompCount = cc
    return {
        g  = guid,
        r  = rev,
        h  = h,
        cc = cc,
    }
end

local function count_incoming_completed_quests(incomingData)
    if type(incomingData.completedQuests) ~= "table" then return nil end
    local n = 0
    for k, v in pairs(incomingData.completedQuests) do
        local qid = tonumber(k)
        if qid and v and v ~= 0 then
            n = n + 1
        end
    end
    return n
end

local function prepare_peer_quest_merge(guid, incomingData)
    if type(guid) ~= "string" or type(incomingData) ~= "table" then return nil end
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    if guid == myGUID then return nil end

    SfuiDB = SfuiDB or {}
    SfuiDB.alts = SfuiDB.alts or {}
    local alt = SfuiDB.alts[guid]
    if type(alt) ~= "table" then
        alt = {
            name    = incomingData.name,
            surname = incomingData.surname,
            realm   = incomingData.realm,
            class   = incomingData.class,
            level   = incomingData.level,
        }
        SfuiDB.alts[guid] = alt
    else
        if incomingData.name and not alt.name then alt.name = incomingData.name end
        if incomingData.surname and not alt.surname then alt.surname = incomingData.surname end
        if incomingData.class and not alt.class then alt.class = incomingData.class end
        if incomingData.level then alt.level = incomingData.level end
    end
    if sfui.alts and sfui.alts.RepairAltEntry then
        sfui.alts.RepairAltEntry(alt, guid, false)
    end

    normalize_alt_quest_tables(alt)
    local inRev = tonumber(incomingData.rev) or 0
    local curRev = tonumber(alt.questsRev) or 0
    local hasPartial = false
    if type(alt.activeQuests) == "table" then
        for _, v in pairs(alt.activeQuests) do
            if type(v) == "table" and v._partial == 1 then
                hasPartial = true
                break
            end
        end
    end
    if inRev < curRev and not hasPartial then
        local inCC = count_incoming_completed_quests(incomingData)
        local curCC = merge.CountCompletedQuests(alt)
        local hasNewerComp = (inCC ~= nil and inCC > curCC)
        local hasDiffActive = false
        if not hasNewerComp and type(incomingData.activeQuests) == "table" then
            local inDigest = merge.ComputeActiveQuestsDigest({
                questCap     = incomingData.questCap or alt.questCap,
                activeQuests = incomingData.activeQuests,
            })
            local curDigest = merge.ComputeActiveQuestsDigest(alt)
            hasDiffActive = (inDigest ~= curDigest)
        end
        if not hasNewerComp and not hasDiffActive then
            return nil
        end
    end

    alt.questsRev = math_max(curRev, inRev)
    if type(incomingData.questCap) == "table" then
        alt.questCap = deep_copy(incomingData.questCap)
    end
    if type(incomingData.activeQuests) == "table" then
        local normActive = {}
        local peerReadySeen = notifiedReadyByPeer[guid]
        if not peerReadySeen then
            peerReadySeen = {}
            notifiedReadyByPeer[guid] = peerReadySeen
        end
        for k, v in pairs(incomingData.activeQuests) do
            local qid = tonumber(k)
            if qid and type(v) == "table" then
                normActive[qid] = deep_copy(v)
                if v.c == 1 then
                    peerReadySeen[qid] = true
                end
            end
        end
        normalizedQuestTables[normActive] = true
        alt.activeQuests = normActive
    end
    alt.completedQuests = alt.completedQuests or {}
    normalizedQuestTables[alt.completedQuests] = true
    alt.djQuests = alt.djQuests or {}
    normalizedQuestTables[alt.djQuests] = true
    return alt
end

local function finalize_peer_quest_merge()
    local localCompChanged = merge.CheckLocalCompletedForPeerQuests()

    if sfui.tracker and sfui.tracker.RequestRefresh then
        sfui.tracker.RequestRefresh(0.05)
    end
    if sfui.dungeonjournal and sfui.dungeonjournal.Rebuild then
        local djFrame = sfui.dungeonjournal.GetFrame and sfui.dungeonjournal.GetFrame()
        if djFrame and djFrame:IsShown() then
            sfui.dungeonjournal.Rebuild()
        end
    end
    return true, localCompChanged
end

function merge.MergeQuests(guid, incomingData)
    local alt = prepare_peer_quest_merge(guid, incomingData)
    if not alt then return false, false end

    if type(incomingData.completedQuests) == "table" then
        for k, v in pairs(incomingData.completedQuests) do
            local qid = tonumber(k)
            if qid and v and v ~= 0 then
                alt.completedQuests[qid] = 1
            end
        end
    end
    if type(incomingData.djQuests) == "table" then
        for k, v in pairs(incomingData.djQuests) do
            local qid = tonumber(k)
            local st = tonumber(v)
            if qid and st then
                if st == 2 or (alt.djQuests[qid] ~= 2) then
                    alt.djQuests[qid] = st
                end
            end
        end
        -- Clear any djQuests that were previously 1 (in log) if no longer in activeQuests and not 2 (completed)
        for qid, st in pairs(alt.djQuests) do
            if st == 1 and (not alt.activeQuests or not alt.activeQuests[qid]) then
                alt.djQuests[qid] = nil
            end
        end
    end

    return finalize_peer_quest_merge()
end

function merge.MergeActiveQuests(guid, incomingData)
    local alt = prepare_peer_quest_merge(guid, incomingData)
    if not alt then return false, false end

    local djSet = get_dj_quest_id_set()
    if type(alt.activeQuests) == "table" and djSet then
        for qid in pairs(alt.activeQuests) do
            if djSet[qid] and alt.djQuests[qid] ~= 2 then
                alt.djQuests[qid] = 1
            end
        end
    end
    for qid, st in pairs(alt.djQuests) do
        if st == 1 and (not alt.activeQuests or not alt.activeQuests[qid]) then
            alt.djQuests[qid] = nil
        end
    end

    return finalize_peer_quest_merge()
end

-- ── 7. Dungeon Journal Per-Character Wishlist (`SfuiDB.dungeonjournal`) ──────
function merge.BuildDJWishlistPayload()
    if not SfuiDB or type(SfuiDB.dungeonjournal) ~= "table" then return nil end
    local dj = SfuiDB.dungeonjournal
    if type(dj.charWishlist) ~= "table" and type(dj.wishlist) ~= "table" then
        return nil
    end

    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    dj.charWishlist = dj.charWishlist or {}
    dj.charWishlistRev = dj.charWishlistRev or {}

    if myGUID and type(dj.wishlist) == "table" and not dj.charWishlist[myGUID] then
        dj.charWishlist[myGUID] = deep_copy(dj.wishlist)
        dj.charWishlistRev[myGUID] = (GetServerTime and GetServerTime()) or time()
    end

    return {
        charWishlist = dj.charWishlist,
        revs         = dj.charWishlistRev,
    }
end

function merge.MergeDJWishlist(payload)
    if type(payload) ~= "table" or type(payload.charWishlist) ~= "table" then return false end
    SfuiDB = SfuiDB or {}
    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
    local dj = SfuiDB.dungeonjournal
    dj.charWishlist = dj.charWishlist or {}
    dj.charWishlistRev = dj.charWishlistRev or {}
    dj.wishlist = dj.wishlist or {}

    local inRevs = type(payload.revs) == "table" and payload.revs or {}
    local changed = false

    for guid, items in pairs(payload.charWishlist) do
        if type(guid) == "string" and type(items) == "table" then
            local inRev = tonumber(inRevs[guid]) or 1
            local curRev = tonumber(dj.charWishlistRev[guid]) or 0
            if inRev >= curRev then
                dj.charWishlistRev[guid] = inRev
                local normItems = {}
                for k, v in pairs(items) do
                    local iid = tonumber(k)
                    if iid and v then
                        normItems[iid] = true
                        dj.wishlist[iid] = true
                    end
                end
                dj.charWishlist[guid] = normItems
                changed = true
            end
        end
    end

    if changed and sfui.dungeonjournal and sfui.dungeonjournal.Rebuild then
        local djFrame = sfui.dungeonjournal.GetFrame and sfui.dungeonjournal.GetFrame()
        if djFrame and djFrame:IsShown() then
            sfui.dungeonjournal.Rebuild()
        end
    end
    return changed
end

-- ── 8. Manifest / Digest Builder ──────────────────────────────────────────────
local function count_all_char_known_recipes()
    local seenByGuid = {}
    local counts = {}
    local function mark(guid, id)
        local s = seenByGuid[guid]
        if not s then
            s = {}
            seenByGuid[guid] = s
        end
        if not s[id] then
            s[id] = true
            counts[guid] = (counts[guid] or 0) + 1
        end
    end

    if type(SfuiDB.recipes) == "table" then
        for itemID, realmMap in pairs(SfuiDB.recipes) do
            if type(itemID) == "number" and type(realmMap) == "table" then
                for _, guidMap in pairs(realmMap) do
                    if type(guidMap) == "table" then
                        for guid, known in pairs(guidMap) do
                            if known then mark(guid, itemID) end
                        end
                    end
                end
            end
        end
    end

    if type(SfuiDB.crafts) == "table" and sfui.recipes_camelot and sfui.recipes_camelot.outputs then
        local outputs = sfui.recipes_camelot.outputs
        local recipes = sfui.recipes_camelot.recipes
        for outID, crafters in pairs(SfuiDB.crafts) do
            if type(crafters) == "table" then
                local sID = outputs[outID]
                if sID then
                    local r = recipes and recipes[sID]
                    local rItemID = r and r.recipeItemID
                    for guid, known in pairs(crafters) do
                        if known then
                            mark(guid, sID)
                            if rItemID then mark(guid, rItemID) end
                        end
                    end
                end
            end
        end
    end

    return counts
end

function merge.GetContactsCounts()
    SfuiDB = SfuiDB or {}
    local vCount, tCount, dCount, qCount = 0, 0, 0, 0
    if SfuiDB.contacts then
        if type(SfuiDB.contacts.vendors) == "table" then
            for _ in pairs(SfuiDB.contacts.vendors) do vCount = vCount + 1 end
        end
        if type(SfuiDB.contacts.trainers) == "table" then
            for _ in pairs(SfuiDB.contacts.trainers) do tCount = tCount + 1 end
        end
    end
    if SfuiDB.recipe_finds then
        if type(SfuiDB.recipe_finds.drops) == "table" then
            for _ in pairs(SfuiDB.recipe_finds.drops) do dCount = dCount + 1 end
        end
        if type(SfuiDB.recipe_finds.quests) == "table" then
            for _ in pairs(SfuiDB.recipe_finds.quests) do qCount = qCount + 1 end
        end
    end
    return { v = vCount, t = tCount, d = dCount, q = qCount }
end

function merge.BuildManifest(syncCfg)
    SfuiDB = SfuiDB or {}
    syncCfg = syncCfg or (SfuiDB.sync or {})
    local myAccountID = syncCfg.accountID or ""

    if sfui.fishing and sfui.fishing.EnsureCharLedger then
        sfui.fishing.EnsureCharLedger()
    end
    merge.ScanLocalQuestsAndDJ()

    local manifest = {
        accountID    = myAccountID,
        accountLabel = syncCfg.accountLabel or "",
        settings     = (sfui.sync and sfui.sync.BuildSharedSettingsPayload and sfui.sync.BuildSharedSettingsPayload(syncCfg)) or
        nil,
        alts         = {},
        quests       = {},
        djWishlist   = {},
        recipes      = {},
        fishing      = {},
        roster       = {},
    }

    local recipeCountsByGuid = (syncCfg.syncRecipes ~= false) and count_all_char_known_recipes() or nil
    local defaultRealm = (GetRealmName and GetRealmName()) or ""

    if SfuiDB.alts then
        for guid, d in pairs(SfuiDB.alts) do
            if type(d) == "table" then
                manifest.alts[guid] = tonumber(d.lastUpdate) or 0
                if d.questsRev or (d.activeQuests and next(d.activeQuests)) or (d.completedQuests and next(d.completedQuests)) or (d.djQuests and next(d.djQuests)) then
                    local aCount = 0
                    if type(d.activeQuests) == "table" then
                        for _, qv in pairs(d.activeQuests) do
                            if type(qv) ~= "table" or qv._partial ~= 1 then
                                aCount = aCount + 1
                            end
                        end
                    end
                    local cCount = 0
                    if type(d.completedQuests) == "table" then
                        for _, cv in pairs(d.completedQuests) do
                            if cv and cv ~= 0 then
                                cCount = cCount + 1
                            end
                        end
                    end
                    manifest.quests[guid] = {
                        r = tonumber(d.questsRev) or tonumber(d.lastUpdate) or 1,
                        a = aCount,
                        c = cCount,
                    }
                end
                local isOwnAlt = (not d.accountID or d.accountID == "" or d.accountID == myAccountID)
                if isOwnAlt and d.name and d.name ~= "" then
                    local rosterName = (not sfui.isRetail and sfui.alts and sfui.alts.GetDisplayName and sfui.alts.GetDisplayName(d, guid)) or
                    d.name
                    table_insert(manifest.roster, {
                        guid         = guid,
                        name         = rosterName,
                        surname      = d.surname,
                        realm        = d.realm or defaultRealm,
                        ruleset      = d.ruleset,
                        class        = d.class,
                        level        = d.level,
                        accountID    = myAccountID,
                        accountLabel = d.accountLabel or syncCfg.accountLabel or "",
                    })
                end
                local realm = d.realm or defaultRealm
                local rCount = recipeCountsByGuid and recipeCountsByGuid[guid] or 0
                if realm ~= "" and rCount > 0 then
                    manifest.recipes[guid] = {
                        r = realm,
                        n = rCount,
                    }
                end
            end
        end
    end

    if SfuiDB.dungeonjournal and type(SfuiDB.dungeonjournal.charWishlist) == "table" then
        local revs = SfuiDB.dungeonjournal.charWishlistRev or {}
        for guid, items in pairs(SfuiDB.dungeonjournal.charWishlist) do
            if type(items) == "table" and next(items) ~= nil then
                manifest.djWishlist[guid] = tonumber(revs[guid]) or 1
            end
        end
    end

    if SfuiDB.fishing and type(SfuiDB.fishing.chars) == "table" then
        for guid, cData in pairs(SfuiDB.fishing.chars) do
            if type(cData) == "table" then
                manifest.fishing[guid] = tonumber(cData.rev) or 1
            end
        end
    end

    manifest.contacts = merge.GetContactsCounts()
    manifest.mail = (syncCfg.syncMail ~= false) and merge.GetMailManifestSummary() or nil
    manifest.raresKilled = (syncCfg.syncRares ~= false) and merge.GetRaresKilledManifestSummary() or nil

    return manifest
end
