local addonName, addon      = ...
---@diagnostic disable: undefined-global, undefined-field
sfui                        = sfui or {}
sfui.sync                   = sfui.sync or {}

local sync                  = sfui.sync
local codec                 = sfui.sync.codec
local merge                 = sfui.sync.merge

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/sync/sync.lua
--  In-Game Multi-Account Content Synchronization Engine (SFUI_SYNC)
--
--  Synchronizes content databases across multiboxed WoW accounts via
--  PARTY/RAID, WHISPER, GUILD, and Battle.net GameData channels.
--  Strictly syncs content modules only (Alts, Recipes, Contacts, Fishing, Mail).
-- ══════════════════════════════════════════════════════════════════════════════

local PREFIX                = "SFUI_SYNC"

local type                  = _G.type
local pairs                 = _G.pairs
local ipairs                = _G.ipairs
local tonumber              = _G.tonumber
local tostring              = _G.tostring
local wipe                  = _G.wipe
local table_insert          = table.insert
local string_lower          = string.lower
local string_match          = string.match
local string_format         = string.format
local math_random           = math.random
local UnitName              = _G.UnitName
local UnitGUID              = _G.UnitGUID
local UnitExists            = _G.UnitExists
local UnitIsPlayer          = _G.UnitIsPlayer
local UnitIsConnected       = _G.UnitIsConnected
local GetRealmName          = _G.GetRealmName
local GetServerTime         = _G.GetServerTime
local GetTime               = _G.GetTime
local time                  = _G.time
local IsInGroup             = _G.IsInGroup
local IsInRaid              = _G.IsInRaid
local IsInGuild             = _G.IsInGuild
local GetNumGroupMembers    = _G.GetNumGroupMembers
local GetNumGuildMembers    = _G.GetNumGuildMembers
local GetGuildRosterInfo    = _G.GetGuildRosterInfo
local C_ChatInfo            = _G.C_ChatInfo
local C_Timer               = _G.C_Timer
local C_FriendList          = _G.C_FriendList
local BNGetNumFriends       = _G.BNGetNumFriends
local C_BattleNet           = _G.C_BattleNet
local AddMessageEventFilter = (_G.ChatFrameUtil and _G.ChatFrameUtil.AddMessageEventFilter) or
    _G.ChatFrame_AddMessageEventFilter
local issecretvalue         = sfui.common.issecretvalue

local InCombatLockdown = _G.InCombatLockdown

local I                             = sync._internal
local onlinePeers                   = I.onlinePeers
local knownOfflineFriends           = I.knownOfflineFriends
local bnetFriendCharByID            = I.bnetFriendCharByID
local lastPartyPeerKeys             = I.lastPartyPeerKeys
local lastBroadcastAltSig           = I.lastBroadcastAltSig
local contactsSyncState             = I.contactsSyncState
local rosterSyncState               = I.rosterSyncState
local sync_machine_store            = I.sync_machine_store
local normalize_peer_key            = I.normalize_peer_key
local first_token_lower             = I.first_token_lower
local is_self_character             = I.is_self_character
local is_same_wow_project           = I.is_same_wow_project
local is_bnet_friend_whisperable    = I.is_bnet_friend_whisperable
local resolve_forever_name          = I.resolve_forever_name
local build_live_online_map         = I.build_live_online_map
local lastPeerQuestRx               = I.lastPeerQuestRx
local countsState                   = I.countsState
local SHARED_KEY_LOOKUP             = I.SHARED_KEY_LOOKUP
local get_active_group_channel      = I.get_active_group_channel
local invalidate_content_counts     = I.invalidate_content_counts
local has_active_quest_sync_target  = I.has_active_quest_sync_target
local send_quest_digest_to_group    = I.send_quest_digest_to_group
local request_peer_quests_throttled = I.request_peer_quests_throttled
local schedule_combat_flush         = I.schedule_combat_flush
local execute_local_reload          = I.execute_local_reload
local on_decoded_message            = I.on_decoded_message

local on_local_quests_updated
local notify_peer_quest_completed
local on_regen_enabled

local questDeltaPending             = false
local questDeltaDirty               = false
local zoneResyncPending             = false
local questSyncActive               = false
local questSyncTickCount            = 0
local localQuestDirty               = true
local pendingPartyPull              = {}

-- ── Event Handlers & Debounced Live Broadcasts ────────────────────────────────
local function on_chat_msg_addon(event, prefix, text, channel, sender)
    if prefix ~= PREFIX then return end
    if not sender or is_self_character(sender) then return end
    local msgType, data = codec.FeedChunk(sender, text, channel)
    if msgType then
        on_decoded_message(sender, msgType, data, channel, nil)
    elseif not sync.IsPeerOnline(sender) then
        sync.MarkPeerOnline(sender)
    end
end

local function on_bn_chat_msg_addon(event, prefix, text, channel, senderBnetID)
    if prefix ~= PREFIX then return end
    local senderName = "bnet:" .. tostring(senderBnetID)
    local resolvedName = nil
    if C_BattleNet and C_BattleNet.GetGameAccountInfoByID then
        local info = C_BattleNet.GetGameAccountInfoByID(senderBnetID)
        if info and info.characterName then
            senderName = info.characterName
            resolvedName = senderName
        end
    end
    local msgType, data = codec.FeedChunk(senderName, text, "BNET")
    if msgType then
        on_decoded_message(senderName, msgType, data, "BNET", senderBnetID)
    elseif resolvedName and not sync.IsPeerOnline(resolvedName) then
        sync.MarkPeerOnline(resolvedName)
    end
end

local deferredAfterCombat = {
    alt         = false,
    recipes     = false,
    contacts    = false,
    fishing     = false,
    quests      = false,
    djWishlist  = false,
    raresKilled = false,
}

local altBroadcastPending = false
local function on_local_alt_synced(event, guid, isLogout)
    if isLogout then return end
    local s = sync.GetSettings()
    if not s.enabled or not s.syncAlts then return end
    if InCombatLockdown and InCombatLockdown() then
        deferredAfterCombat.alt = true
        schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
        return
    end
    if altBroadcastPending then return end
    altBroadcastPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(30.0, function()
            altBroadcastPending = false
            if InCombatLockdown and InCombatLockdown() then
                deferredAfterCombat.alt = true
                schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
                return
            end
            local myGUID = guid
                or (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
                or (UnitGUID and UnitGUID("player"))
            if not myGUID then return end
            local inSyncParty = (sync.multibox and sync.multibox.IsActiveSyncParty and sync.multibox.IsActiveSyncParty())
                and true or false
            local sig = merge.ComputeAltSyncSignature and merge.ComputeAltSyncSignature(myGUID, inSyncParty) or nil
            if sig ~= nil and lastBroadcastAltSig[myGUID] == sig then
                return
            end
            local payload = merge.BuildAltPayload(myGUID)
            if payload then
                local sent = sync.Broadcast("DATA_ALT", payload, true, false)
                if sig ~= nil and (sent == nil or sent > 0) then
                    lastBroadcastAltSig[myGUID] = sig
                end
            end
        end)
    else
        altBroadcastPending = false
    end
end

local function on_local_recipe_updated(event, itemID, realm, guid, isKnown)
    local s = sync.GetSettings()
    if not s.enabled or not s.syncRecipes then return end
    if InCombatLockdown and InCombatLockdown() then
        deferredAfterCombat.recipes = true
        schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
        return
    end
    sync.Broadcast("DELTA_RECIPE", {
        id = itemID,
        r  = realm,
        g  = guid,
        k  = isKnown and true or false,
    }, true, false)
end

local recipeBatchBroadcastPending = false
local function on_local_recipe_batch_updated(event, realm, guid)
    local s = sync.GetSettings()
    if not s.enabled or not s.syncRecipes then return end
    if InCombatLockdown and InCombatLockdown() then
        deferredAfterCombat.recipes = true
        schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
        return
    end
    if recipeBatchBroadcastPending then return end
    recipeBatchBroadcastPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(5.0, function()
            recipeBatchBroadcastPending = false
            if InCombatLockdown and InCombatLockdown() then
                deferredAfterCombat.recipes = true
                schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
                return
            end
            local myGUID = guid or (UnitGUID and UnitGUID("player"))
            local myRealm = realm or (GetRealmName and GetRealmName()) or ""
            local payload = merge.BuildCharRecipesPayload(myRealm, myGUID)
            if payload and payload.items and #payload.items > 0 then
                sync.Broadcast("DATA_RECIPES", payload, true, false)
            end
        end)
    else
        recipeBatchBroadcastPending = false
    end
end

local contactsBroadcastPending = false
local function flush_pending_contacts()
    if contactsSyncState.needsFull or not merge.BuildContactDeltaPayload then
        contactsSyncState.needsFull  = false
        contactsSyncState.deltaCount = 0
        wipe(contactsSyncState.pendingDeltas)
        local payload = merge.BuildContactsPayload()
        if payload then
            sync.Broadcast("DATA_CONTACTS", payload, true, false)
        end
        return
    end

    if contactsSyncState.deltaCount <= 0 then
        return
    end

    local toSend = {}
    for dk, item in pairs(contactsSyncState.pendingDeltas) do
        toSend[#toSend + 1] = item
        contactsSyncState.pendingDeltas[dk] = nil
    end
    contactsSyncState.deltaCount = 0
    contactsSyncState.needsFull  = false

    for i = 1, #toSend do
        local item = toSend[i]
        local delta = merge.BuildContactDeltaPayload(item.kind, item.key)
        if delta then
            sync.Broadcast("DELTA_CONTACT", delta, true, false)
        end
    end
end

local function on_local_contacts_updated(_, kind, key)
    if type(kind) == "string" and key ~= nil then
        local dk = kind .. ":" .. tostring(key)
        if not contactsSyncState.pendingDeltas[dk] then
            contactsSyncState.pendingDeltas[dk] = { kind = kind, key = key }
            contactsSyncState.deltaCount = contactsSyncState.deltaCount + 1
            if contactsSyncState.deltaCount > 8 then
                contactsSyncState.needsFull = true
            end
        end
    elseif contactsSyncState.deltaCount == 0 then
        contactsSyncState.needsFull = true
    end

    local s = sync.GetSettings()
    if not s.enabled or not s.syncContacts then return end
    if InCombatLockdown and InCombatLockdown() then
        deferredAfterCombat.contacts = true
        schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
        return
    end
    if contactsBroadcastPending then return end
    contactsBroadcastPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(1.5, function()
            contactsBroadcastPending = false
            if InCombatLockdown and InCombatLockdown() then
                deferredAfterCombat.contacts = true
                schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
                return
            end
            flush_pending_contacts()
        end)
    else
        contactsBroadcastPending = false
        flush_pending_contacts()
    end
end

local fishingBroadcastPending = false
local function on_local_fishing_updated()
    local s = sync.GetSettings()
    if not s.enabled or not s.syncFishing then return end
    sync_machine_store()
    if InCombatLockdown and InCombatLockdown() then
        deferredAfterCombat.fishing = true
        schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
        return
    end
    if fishingBroadcastPending then return end
    fishingBroadcastPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(10.0, function()
            fishingBroadcastPending = false
            if InCombatLockdown and InCombatLockdown() then
                deferredAfterCombat.fishing = true
                schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
                return
            end
            local myGUID = UnitGUID and UnitGUID("player")
            local payload = merge.BuildFishingCharPayload(myGUID)
            if payload then
                sync.Broadcast("DATA_FISHING", payload, true, false)
            end
        end)
    else
        fishingBroadcastPending = false
    end
end

local function on_local_fishing_catch_recorded(_, itemID, quantity, quality, mapID)
    local s = sync.GetSettings()
    if not s.enabled or not s.syncFishing then return end
    sync_machine_store()
    if InCombatLockdown and InCombatLockdown() then
        deferredAfterCombat.fishing = true
        schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
        return
    end
    local myGUID = UnitGUID and UnitGUID("player")
    if merge.BuildFishingCatchDelta then
        local delta = merge.BuildFishingCatchDelta(myGUID, itemID, mapID)
        if delta then
            sync.Broadcast("DELTA_FISHING_CATCH", delta, true, false)
            return
        end
    end
    on_local_fishing_updated()
end

local function on_local_rare_killed(_, npcID, guid)
    local s = sync.GetSettings()
    if not s.enabled or s.syncRares == false then return end
    sync_machine_store()
    if InCombatLockdown and InCombatLockdown() then
        deferredAfterCombat.raresKilled = true
        schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
        return
    end
    if npcID and guid and merge and merge.BuildRareKillDelta then
        local delta = merge.BuildRareKillDelta(npcID, guid)
        if delta then
            sync.Broadcast("DELTA_RARE_KILL", delta, true, false)
            return
        end
    end
    if merge and merge.BuildRaresKilledPayload then
        local payload = merge.BuildRaresKilledPayload()
        if payload then
            sync.Broadcast("DATA_RARES_KILLED", payload, true, false)
        end
    end
end

local questsBroadcastPending = false
local pendingTurnedInQuests = {}
local pendingAcceptedQuests = {}

local function run_fast_quest_delta_scan()
    localQuestDirty = false
    if merge.ScanActiveQuestsDelta then
        local delta = merge.ScanActiveQuestsDelta(pendingTurnedInQuests, pendingAcceptedQuests)
        if delta then
            sync.Broadcast("DELTA_QUEST_PROG", delta, true, false)
            if sfui.tracker and sfui.tracker.RequestRefresh then
                sfui.tracker.RequestRefresh(0.05)
            end
            return true
        end
    end
    return false
end

local function schedule_fast_quest_delta(delaySeconds)
    if questDeltaPending then
        questDeltaDirty = true
        return
    end
    local delay = delaySeconds or 0.15
    if C_Timer and C_Timer.After then
        questDeltaPending = true
        C_Timer.After(delay, function()
            questDeltaPending = false
            run_fast_quest_delta_scan()
            if questDeltaDirty then
                questDeltaDirty = false
                schedule_fast_quest_delta(0.20)
            end
        end)
    else
        run_fast_quest_delta_scan()
    end
end

on_local_quests_updated = function(event, arg1, arg2)
    if event == "UNIT_QUEST_LOG_CHANGED" then
        if not issecretvalue(arg1) and arg1 ~= "player" then
            if sfui.tracker and sfui.tracker.RequestRefresh then
                sfui.tracker.RequestRefresh(0.05)
            end
            local s = sync.GetSettings()
            if s.enabled and s.syncQuests ~= false and type(arg1) == "string" and UnitGUID and C_Timer and C_Timer.After then
                local rawGUID = UnitGUID(arg1)
                if not issecretvalue(rawGUID) and type(rawGUID) == "string" and rawGUID ~= "" then
                    local alts = SfuiDB and SfuiDB.alts
                    local hasAltRec = (type(alts) == "table" and alts[rawGUID] ~= nil)
                    local isSyncedAlt = hasAltRec
                        or (sync.multibox and sync.multibox.IsSyncedCharacter and sync.multibox.IsSyncedCharacter(rawGUID))
                    if isSyncedAlt and not pendingPartyPull[rawGUID] then
                        pendingPartyPull[rawGUID] = true
                        local triggeredAt = (GetTime and GetTime()) or 0
                        local unitToken = arg1
                        C_Timer.After(1.0, function()
                            pendingPartyPull[rawGUID] = nil
                            if UnitExists and not UnitExists(unitToken) then return end
                            if UnitIsConnected and not UnitIsConnected(unitToken) then return end
                            local lastRx = lastPeerQuestRx[rawGUID]
                            if not lastRx or lastRx < triggeredAt then
                                local rawName = UnitName and UnitName(unitToken)
                                local peerName = (not issecretvalue(rawName) and type(rawName) == "string") and rawName or
                                    nil
                                local ch = get_active_group_channel(false)
                                if ch or (peerName and sync.IsPeerOnline(peerName)) then
                                    request_peer_quests_throttled(peerName, rawGUID, ch, nil, hasAltRec)
                                end
                            end
                        end)
                    end
                end
            end
            return
        end
    elseif event == "QUEST_TURNED_IN" and not issecretvalue(arg1) and tonumber(arg1) then
        pendingTurnedInQuests[tonumber(arg1)] = true
    elseif event == "QUEST_ACCEPTED" then
        local qID = (not issecretvalue(arg2) and tonumber(arg2))
            or (not issecretvalue(arg1) and tonumber(arg1))
        if qID and qID > 0 then
            pendingAcceptedQuests[qID] = true
        end
    end
    local s = sync.GetSettings()
    if not s.enabled or s.syncQuests == false then return end
    localQuestDirty = true

    -- 1. Fast active-quest objective delta (runs even in combat so party members see live objective progress)
    schedule_fast_quest_delta(0.15)

    -- 2. Full DJ / completed-quest scan (deferred until out of combat)
    if InCombatLockdown and InCombatLockdown() then
        deferredAfterCombat.quests = true
        schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
        return
    end
    if questsBroadcastPending then return end
    questsBroadcastPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(1.0, function()
            questsBroadcastPending = false
            if InCombatLockdown and InCombatLockdown() then
                deferredAfterCombat.quests = true
                schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
                return
            end
            local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
                or (UnitGUID and UnitGUID("player"))
            if not myGUID or issecretvalue(myGUID) then return end
            local anyChanged = false
            local anyFullNeeded = false
            if merge.ScanLocalQuestsAndDJ then
                local scanned = false
                for qid in pairs(pendingTurnedInQuests) do
                    local _, chg, needFull = merge.ScanLocalQuestsAndDJ(qid, pendingAcceptedQuests)
                    if chg then anyChanged = true end
                    if needFull then anyFullNeeded = true end
                    pendingTurnedInQuests[qid] = nil
                    scanned = true
                end
                if not scanned then
                    local _, chg, needFull = merge.ScanLocalQuestsAndDJ(nil, pendingAcceptedQuests)
                    if chg then anyChanged = true end
                    if needFull then anyFullNeeded = true end
                end
            end
            if not anyChanged then return end
            if anyFullNeeded then
                local payload = merge.BuildQuestsPayload and merge.BuildQuestsPayload(myGUID)
                if payload then
                    sync.Broadcast("DATA_QUESTS", payload, true, false)
                end
            elseif merge.BuildActiveQuestsPayload then
                local payload = merge.BuildActiveQuestsPayload(myGUID)
                if payload then
                    sync.Broadcast("DATA_ACTIVE_QUESTS", payload, true, false)
                end
            end
        end)
    else
        questsBroadcastPending = false
    end
end

local function on_local_bags_updated()
    local s = sync.GetSettings()
    if not s.enabled or s.syncQuests == false then return end
    localQuestDirty = true
    if not has_active_quest_sync_target() then return end
    schedule_fast_quest_delta(0.20)
end

local djWishlistBroadcastPending = false
local function on_local_dj_wishlist_updated()
    local s = sync.GetSettings()
    if not s.enabled or s.syncQuests == false then return end
    if InCombatLockdown and InCombatLockdown() then
        deferredAfterCombat.djWishlist = true
        schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
        return
    end
    if djWishlistBroadcastPending then return end
    djWishlistBroadcastPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(2.0, function()
            djWishlistBroadcastPending = false
            if InCombatLockdown and InCombatLockdown() then
                deferredAfterCombat.djWishlist = true
                schedule_combat_flush(sfui.safety and sfui.safety.OOC_P2)
                return
            end
            local payload = merge.BuildDJWishlistPayload and merge.BuildDJWishlistPayload()
            if payload then
                sync.Broadcast("DATA_DJ_WISHLIST", payload, true, false)
            end
        end)
    else
        djWishlistBroadcastPending = false
    end
end

local function on_local_waypoint_set(_, mapID, x, y, label)
    local s = sync.GetSettings()
    if not s.enabled or s.syncWaypoints == false then return end
    if not mapID or not x or not y then return end
    sync.Broadcast("DELTA_WAYPOINT", {
        m = tonumber(mapID),
        x = tonumber(x),
        y = tonumber(y),
        t = label and tostring(label) or nil,
    }, true, false)
end

-- ── Cross-Account Quest & Party Helpers ───────────────────────────────────────
local short_name = sfui.common.short_name

local function alt_display_name(alt, guid)
    if type(alt) ~= "table" then return "" end
    if not sfui.isRetail then
        local disp = (sfui.alts and sfui.alts.GetDisplayName and sfui.alts.GetDisplayName(alt, guid)) or alt.name or ""
        local resolved = resolve_forever_name(disp, alt.surname, guid)
        if resolved and resolved ~= "" then
            return resolved
        end
    end
    return short_name(alt.name or "")
end

local function format_colored_char_name(alt, fallbackName, guid)
    local rawName = alt_display_name(alt, guid)
    if rawName == "" then
        rawName = fallbackName or "?"
    end
    local cleanName = short_name(rawName):lower()
    local classToken = alt and alt.class
    if classToken and sfui.colors and sfui.colors.class_color_name then
        return sfui.colors.class_color_name(cleanName, classToken)
    end
    return cleanName
end

notify_peer_quest_completed = function(sender, guid, completedEvents)
    if type(completedEvents) ~= "table" or #completedEvents == 0 then return end
    local s = sync.GetSettings()
    if not s or not s.enabled or s.mbAutoQuest == false then return end
    if sync.IsAway and sync.IsAway() then return end

    local alt = (SfuiDB and type(SfuiDB.alts) == "table" and guid) and SfuiDB.alts[guid] or nil
    local coloredPeer = format_colored_char_name(alt, sender, guid)
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    local myAlt = (SfuiDB and type(SfuiDB.alts) == "table" and myGUID and not issecretvalue(myGUID)) and
        SfuiDB.alts[myGUID] or nil
    local anyNotified = false

    for _, ev in ipairs(completedEvents) do
        local qID = tonumber(ev and ev.id)
        local title = ev and ev.title
        if qID and type(title) == "string" and title ~= "" then
            local suppress = false
            if ev.kind == "turnin" then
                if pendingTurnedInQuests[qID]
                    or (myAlt and myAlt.completedQuests and myAlt.completedQuests[qID] == 1)
                    or (sfui.common and sfui.common.is_quest_completed and sfui.common.is_quest_completed(qID)) then
                    suppress = true
                end
            end
            if not suppress then
                local action = (ev.kind == "turnin") and "turned in quest" or "completed quest"
                local msg = string_format("%s %s: |cffffd100%s|r", coloredPeer, action, string_lower(title))
                if _G.UIErrorsFrame and _G.UIErrorsFrame.AddMessage then
                    _G.UIErrorsFrame:AddMessage(msg, 0.25, 1.0, 0.45, 1.0)
                end
                if sfui.common and sfui.common.print then
                    sfui.common.print("sync: " .. msg)
                end
                anyNotified = true
            end
        end
    end

    if anyNotified and (not sync.IsLead or sync.IsLead()) and _G.PlaySound then
        _G.PlaySound((_G.SOUNDKIT and _G.SOUNDKIT.UI_QUEST_ROLLING_FORWARD_01) or 6199, "Master")
    end
end

local cachedPartyGuidMap = {}
local cachedPartyNameMap = {}
local partyMapCacheTime = 0

local function build_party_guid_and_name_maps()
    local now = (GetTime and GetTime()) or 0
    if partyMapCacheTime > 0 and (now - partyMapCacheTime) < 1.0 then
        return cachedPartyGuidMap, cachedPartyNameMap
    end
    partyMapCacheTime = now
    wipe(cachedPartyGuidMap)
    wipe(cachedPartyNameMap)
    if not (IsInGroup and IsInGroup()) then
        return cachedPartyGuidMap, cachedPartyNameMap
    end
    local safeUnitIsUnit = sfui.safety and sfui.safety.SafeUnitIsUnit
    local isRaid = IsInRaid and IsInRaid()
    local count = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    local prefix = isRaid and "raid" or "party"
    local maxIdx = isRaid and count or math.min(4, count)
    for i = 1, maxIdx do
        local u = prefix .. i
        local isSelf = (safeUnitIsUnit and safeUnitIsUnit(u, "player"))
            or
            (not (_G.C_Secrets and _G.C_Secrets.ShouldUnitComparisonBeSecret and _G.C_Secrets.ShouldUnitComparisonBeSecret(u, "player")) and _G.UnitIsUnit and _G.UnitIsUnit(u, "player"))
        if UnitExists and UnitExists(u) and not isSelf then
            local g = UnitGUID and UnitGUID(u)
            local full = sync.FullName(u)
            local n = UnitName and UnitName(u)
            if g and not issecretvalue(g) then
                cachedPartyGuidMap[g] = u
            end
            if full and not issecretvalue(full) and full ~= "" then
                cachedPartyNameMap[short_name(full):lower()] = u
            end
            if n and not issecretvalue(n) and n ~= "" then
                cachedPartyNameMap[short_name(n):lower()] = u
            end
        end
    end
    return cachedPartyGuidMap, cachedPartyNameMap
end

local function is_alt_quest_done(alt, questID)
    if not alt then return false end
    local cq = alt.completedQuests and alt.completedQuests[questID]
    if cq ~= nil and cq ~= false and cq ~= 0 then
        return true
    end
    return (alt.djQuests and alt.djQuests[questID] == 2) or false
end

local function is_party_unit_on_quest(partyUnit, questID)
    if type(partyUnit) ~= "string" or partyUnit == "" or not questID then
        return false
    end
    local C_QuestLog = _G.C_QuestLog
    if UnitExists and UnitExists(partyUnit) and C_QuestLog and C_QuestLog.IsUnitOnQuest then
        local onQ = C_QuestLog.IsUnitOnQuest(partyUnit, questID)
        if not issecretvalue(onQ) and onQ == true then
            return true
        end
    end
    return false
end

local function is_objective_text_finished(txt, isFinFlag)
    if isFinFlag == 1 or isFinFlag == true then return true end
    if type(txt) ~= "string" then return false end
    local cur, max = string_match(txt, "(%d[%d,]*)%s*/%s*(%d[%d,]*)")
    if cur and max then
        local nCur, nMax = tonumber((cur:gsub(",", ""))), tonumber((max:gsub(",", "")))
        if nCur and nMax and nMax > 0 and nCur >= nMax then
            return true
        end
    end
    return false
end

local function has_objective_text_progress(txt, isFinFlag)
    if is_objective_text_finished(txt, isFinFlag) then return true end
    if type(txt) ~= "string" then return false end
    local cur = string_match(txt, "(%d[%d,]*)%s*/%s*%d[%d,]*")
    if cur and (tonumber((cur:gsub(",", ""))) or 0) > 0 then
        return true
    end
    local pct = string_match(txt, "(%d+)%%")
    if pct and (tonumber(pct) or 0) > 0 then
        return true
    end
    return false
end

local function is_synced_alt_party_or_online(guid, alt, s, partyGUIDs, partyNames, liveMap, firstNameCounts)
    if type(alt) ~= "table" then return false, false, "", nil end
    -- Another alt on the local account cannot be online/in-party while we are logged into myGUID
    if s and s.accountID and s.accountID ~= "" and alt.accountID and alt.accountID == s.accountID then
        local cleanName = alt_display_name(alt, guid):lower()
        return false, false, cleanName, nil
    end
    local cleanName = alt_display_name(alt, guid):lower()
    if cleanName == "" then return false, false, "", nil end
    local firstOnly = short_name(alt.name or ""):lower()
    if firstOnly == "" then
        firstOnly = string_match(cleanName, "^(%S+)") or cleanName
    end
    local allowFirstFallback = (firstOnly ~= "") and (
        cleanName == firstOnly
        or not firstNameCounts
        or (firstNameCounts[firstOnly] or 0) <= 1
    )
    local partyUnit = (type(partyGUIDs[guid]) == "string" and partyGUIDs[guid])
        or (type(partyNames[cleanName]) == "string" and partyNames[cleanName])
        or (allowFirstFallback and type(partyNames[firstOnly]) == "string" and partyNames[firstOnly])
        or nil
    local inParty = (partyUnit ~= nil)
        or (partyGUIDs[guid] ~= nil)
        or (partyNames[cleanName] ~= nil)
        or (allowFirstFallback and partyNames[firstOnly] ~= nil)
    local isOnline = inParty
        or (liveMap[cleanName] ~= nil)
        or (allowFirstFallback and liveMap[firstOnly] ~= nil)
    return inParty, isOnline, cleanName, partyUnit
end

local function is_better_alt_candidate(cand, existing, partyGUIDs)
    local candExact = (partyGUIDs and partyGUIDs[cand.guid] ~= nil) and true or false
    local exExact = (partyGUIDs and partyGUIDs[existing.guid] ~= nil) and true or false
    if candExact ~= exExact then return candExact end
    if cand.inParty ~= existing.inParty then return cand.inParty end
    if cand.isOnline ~= existing.isOnline then return cand.isOnline end
    local candQRev = tonumber(cand.alt.questsRev) or 0
    local exQRev = tonumber(existing.alt.questsRev) or 0
    if candQRev ~= exQRev then return candQRev > exQRev end
    local candUpd = tonumber(cand.alt.lastUpdate) or 0
    local exUpd = tonumber(existing.alt.lastUpdate) or 0
    if candUpd ~= exUpd then return candUpd > exUpd end
    local candHasQ = (type(cand.alt.activeQuests) == "table" and next(cand.alt.activeQuests) ~= nil)
    local exHasQ = (type(existing.alt.activeQuests) == "table" and next(existing.alt.activeQuests) ~= nil)
    if candHasQ ~= exHasQ then return candHasQ end
    return false
end

local function collect_deduped_synced_alts(s, partyGUIDs, partyNames, liveMap, requireActiveOnly)
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    if issecretvalue(myGUID) then myGUID = nil end

    local firstNameCounts = {}
    local seenCleanByFirst = {}
    for guid, alt in pairs(SfuiDB.alts) do
        if guid ~= myGUID and type(alt) == "table" then
            if not (s and s.accountID and s.accountID ~= "" and alt.accountID and alt.accountID == s.accountID) then
                local cleanName = alt_display_name(alt, guid):lower()
                if cleanName ~= "" then
                    local firstOnly = short_name(alt.name or ""):lower()
                    if firstOnly == "" then
                        firstOnly = string_match(cleanName, "^(%S+)") or cleanName
                    end
                    if firstOnly ~= "" then
                        local byClean = seenCleanByFirst[firstOnly]
                        if not byClean then
                            byClean = {}
                            seenCleanByFirst[firstOnly] = byClean
                        end
                        if not byClean[cleanName] then
                            byClean[cleanName] = true
                            firstNameCounts[firstOnly] = (firstNameCounts[firstOnly] or 0) + 1
                        end
                    end
                end
            end
        end
    end

    local byName = {}
    for guid, alt in pairs(SfuiDB.alts) do
        if guid ~= myGUID and type(alt) == "table" then
            local hasQuestTables
            if requireActiveOnly then
                hasQuestTables = (type(alt.activeQuests) == "table" or type(alt.completedQuests) == "table")
            else
                hasQuestTables = (type(alt.activeQuests) == "table" or type(alt.completedQuests) == "table" or type(alt.djQuests) == "table")
            end
            if hasQuestTables then
                local inParty, isOnline, cleanName, partyUnit = is_synced_alt_party_or_online(
                    guid, alt, s, partyGUIDs, partyNames, liveMap, firstNameCounts
                )
                if cleanName ~= "" then
                    local cand = {
                        guid      = guid,
                        alt       = alt,
                        cleanName = cleanName,
                        inParty   = inParty,
                        isOnline  = isOnline,
                        partyUnit = partyUnit,
                    }
                    local prev = byName[cleanName]
                    if not prev or is_better_alt_candidate(cand, prev, partyGUIDs) then
                        byName[cleanName] = cand
                    end
                end
            end
        end
    end

    return byName
end

local function compare_quest_peer_results(a, b)
    if a.inParty ~= b.inParty then return a.inParty end
    if a.isOnline ~= b.isOnline then return a.isOnline end
    return (a.name or "") < (b.name or "")
end

-- Builds a reusable snapshot of synced/party quest peers for multi-quest panel refreshes.
function sync.CreateQuestPeerSnapshot()
    local s = sync.GetSettings()
    if not s.enabled or s.syncQuests == false then return nil end
    if not SfuiDB or type(SfuiDB.alts) ~= "table" then return nil end
    local partyGUIDs, partyNames = build_party_guid_and_name_maps()
    local liveMap = build_live_online_map()
    local byName = collect_deduped_synced_alts(s, partyGUIDs, partyNames, liveMap, false)
    return {
        inGroup = (IsInGroup and IsInGroup()) and true or false,
        byName  = byName,
    }
end

-- Returns an array of class-colored lowercase character names for synced party
-- members who do NOT have `questID` in their active quest log and have not completed it.
function sync.GetPartyMissingQuestPeersFromSnapshot(snapshot, questID)
    questID = tonumber(questID)
    if not questID or not snapshot or not snapshot.inGroup or type(snapshot.byName) ~= "table" then return nil end
    local missing = nil

    for cleanName, entry in pairs(snapshot.byName) do
        if entry.inParty then
            local alt = entry.alt
            local guid = entry.guid
            local hasActive = (type(alt.activeQuests) == "table" and alt.activeQuests[questID] ~= nil)
                or (type(alt.djQuests) == "table" and alt.djQuests[questID] == 1)
                or is_party_unit_on_quest(entry.partyUnit, questID)
            local hasCompleted = is_alt_quest_done(alt, questID)
            if not hasActive and not hasCompleted then
                local colored = format_colored_char_name(alt, cleanName, guid)
                missing = missing or {}
                missing[#missing + 1] = colored
            end
        end
    end

    return missing
end

function sync.GetPartyMissingQuestPeers(questID)
    questID = tonumber(questID)
    if not questID then return nil end
    if not (IsInGroup and IsInGroup()) then return nil end
    local snapshot = sync.CreateQuestPeerSnapshot()
    return sync.GetPartyMissingQuestPeersFromSnapshot(snapshot, questID)
end

-- Returns an array of status tables for synced peers/alts:
-- { guid, name, coloredName, class, inParty, isOnline, status = "missing"|"active"|"ready"|"completed",
--   objs = { "4/10 ...", ... }, objFinished = { 0, 1, ... }, unfinishedObjs = { ... }, hasProgress = bool }
function sync.GetQuestPeerStatusesFromSnapshot(snapshot, questID, includeAllAlts)
    questID = tonumber(questID)
    if not questID or not snapshot or type(snapshot.byName) ~= "table" then return nil end
    local results = nil

    for cleanName, entry in pairs(snapshot.byName) do
        local inParty = entry.inParty
        local isOnline = entry.isOnline
        if includeAllAlts or inParty or isOnline then
            local alt = entry.alt
            local guid = entry.guid
            local status = "missing"
            local objs = nil
            local objFinished = nil
            local unfinishedObjs = nil
            local hasProgress = false

            if is_alt_quest_done(alt, questID) then
                status = "completed"
                hasProgress = true
            elseif alt.activeQuests and alt.activeQuests[questID] then
                local qEntry = alt.activeQuests[questID]
                objs = qEntry.o
                objFinished = qEntry.f
                if qEntry.c == 1 then
                    status = "ready"
                    hasProgress = true
                else
                    status = "active"
                    if type(objs) == "table" and #objs > 0 then
                        for idx, oTxt in ipairs(objs) do
                            local finFlag = type(objFinished) == "table" and objFinished[idx] or nil
                            local isFin = is_objective_text_finished(oTxt, finFlag)
                            if has_objective_text_progress(oTxt, finFlag) then
                                hasProgress = true
                            end
                            if not isFin then
                                unfinishedObjs = unfinishedObjs or {}
                                unfinishedObjs[#unfinishedObjs + 1] = oTxt
                            end
                        end
                        if not unfinishedObjs or #unfinishedObjs == 0 then
                            status = "ready"
                            hasProgress = true
                        end
                    end
                end
            elseif (alt.djQuests and alt.djQuests[questID] == 1) or is_party_unit_on_quest(entry.partyUnit, questID) then
                status = "active"
            end

            local colored = format_colored_char_name(alt, cleanName, guid)
            results = results or {}
            results[#results + 1] = {
                guid           = guid,
                name           = cleanName,
                coloredName    = colored,
                class          = alt.class,
                inParty        = inParty,
                isOnline       = isOnline,
                status         = status,
                objs           = objs,
                objFinished    = objFinished,
                unfinishedObjs = unfinishedObjs,
                hasProgress    = hasProgress,
            }
        end
    end

    if results and #results > 1 then
        table.sort(results, compare_quest_peer_results)
    end

    return results
end

function sync.GetQuestPeerStatuses(questID, includeAllAlts)
    questID = tonumber(questID)
    if not questID then return nil end
    local snapshot = sync.CreateQuestPeerSnapshot()
    return sync.GetQuestPeerStatusesFromSnapshot(snapshot, questID, includeAllAlts)
end

-- Returns active class quests (`qEntry.cl == 1`) held by online or in-party synced characters.
function sync.GetSyncedPeerClassQuests()
    local s = sync.GetSettings()
    if not s.enabled or s.syncQuests == false then return nil end
    if not SfuiDB or type(SfuiDB.alts) ~= "table" then return nil end

    local partyGUIDs, partyNames = build_party_guid_and_name_maps()
    local liveMap = build_live_online_map()
    local byName = collect_deduped_synced_alts(s, partyGUIDs, partyNames, liveMap, true)

    local activePeers = {}
    for cleanName, entry in pairs(byName) do
        if (entry.inParty or entry.isOnline) and type(entry.alt.activeQuests) == "table" then
            activePeers[#activePeers + 1] = {
                guid        = entry.guid,
                alt         = entry.alt,
                name        = cleanName,
                coloredName = format_colored_char_name(entry.alt, cleanName, entry.guid),
                class       = entry.alt.class,
                inParty     = entry.inParty,
                isOnline    = entry.isOnline,
                partyUnit   = entry.partyUnit,
            }
        end
    end

    if #activePeers == 0 then return nil end
    table.sort(activePeers, function(a, b)
        if a.inParty ~= b.inParty then return a.inParty end
        return (a.name or "") < (b.name or "")
    end)

    local questsByKey = {}
    local questOrder = {}

    for _, p in ipairs(activePeers) do
        local classToken = p.class or "UNKNOWN"
        for rawQID, qEntry in pairs(p.alt.activeQuests) do
            local qID = tonumber(rawQID)
            if qID and type(qEntry) == "table" and qEntry.cl == 1 then
                local mapKey = classToken .. ":" .. tostring(qID)
                local qGroup = questsByKey[mapKey]
                if not qGroup then
                    qGroup = {
                        questID            = qID,
                        title              = qEntry.t or ("Quest " .. tostring(qID)),
                        level              = tonumber(qEntry.l) or 0,
                        suggestedGroup     = tonumber(qEntry.g) or 1,
                        classToken         = classToken,
                        hasProgress        = false,
                        hasIncompletePeers = false,
                        peerObjLines       = nil,
                        objByKey           = nil,
                        readyPeers         = nil,
                    }
                    questsByKey[mapKey] = qGroup
                    questOrder[#questOrder + 1] = qGroup
                else
                    if (not qGroup.title or qGroup.title == "") and qEntry.t then
                        qGroup.title = qEntry.t
                    end
                    if qGroup.level == 0 and tonumber(qEntry.l) and tonumber(qEntry.l) > 0 then
                        qGroup.level = tonumber(qEntry.l)
                    end
                    if qGroup.suggestedGroup <= 1 and tonumber(qEntry.g) and tonumber(qEntry.g) > 1 then
                        qGroup.suggestedGroup = tonumber(qEntry.g)
                    end
                end

                local pLabel = p.coloredName or p.name or "?"
                if qEntry.c == 1 then
                    qGroup.hasProgress = true
                    qGroup.readyPeers = qGroup.readyPeers or {}
                    qGroup.readyPeers[#qGroup.readyPeers + 1] = pLabel
                else
                    qGroup.hasIncompletePeers = true
                    local objs = qEntry.o
                    local objFin = qEntry.f
                    local addedAnyObj = false
                    if type(objs) == "table" and #objs > 0 then
                        for idx, oTxt in ipairs(objs) do
                            local finFlag = type(objFin) == "table" and objFin[idx] or nil
                            local isFin = is_objective_text_finished(oTxt, finFlag)
                            if has_objective_text_progress(oTxt, finFlag) then
                                qGroup.hasProgress = true
                            end
                            if not isFin then
                                local clean = tostring(oTxt or ""):gsub(" / ", "/")
                                if clean ~= "" then
                                    addedAnyObj = true
                                    local oKey = clean:lower()
                                    qGroup.peerObjLines = qGroup.peerObjLines or {}
                                    qGroup.objByKey = qGroup.objByKey or {}
                                    local entry = qGroup.objByKey[oKey]
                                    if not entry then
                                        entry = {
                                            text  = clean,
                                            names = { pLabel },
                                        }
                                        qGroup.objByKey[oKey] = entry
                                        qGroup.peerObjLines[#qGroup.peerObjLines + 1] = entry
                                    else
                                        entry.names[#entry.names + 1] = pLabel
                                    end
                                end
                            end
                        end
                    end
                    if not addedAnyObj then
                        local oKey = "in progress"
                        qGroup.peerObjLines = qGroup.peerObjLines or {}
                        qGroup.objByKey = qGroup.objByKey or {}
                        local entry = qGroup.objByKey[oKey]
                        if not entry then
                            entry = {
                                text  = "in progress",
                                names = { pLabel },
                            }
                            qGroup.objByKey[oKey] = entry
                            qGroup.peerObjLines[#qGroup.peerObjLines + 1] = entry
                        else
                            entry.names[#entry.names + 1] = pLabel
                        end
                    end
                end
            end
        end
    end

    if #questOrder == 0 then return nil end

    -- Check if any same-class synced party peer is missing a class quest held by another peer of that class
    for _, qGroup in ipairs(questOrder) do
        qGroup.objByKey = nil
        local missingPeers = nil
        for _, p in ipairs(activePeers) do
            if p.inParty and p.class == qGroup.classToken then
                local hasActive = (p.alt.activeQuests and p.alt.activeQuests[qGroup.questID] ~= nil)
                    or is_party_unit_on_quest(p.partyUnit, qGroup.questID)
                local hasCompleted = is_alt_quest_done(p.alt, qGroup.questID)
                if not hasActive and not hasCompleted then
                    missingPeers = missingPeers or {}
                    missingPeers[#missingPeers + 1] = p.coloredName or p.name
                end
            end
        end
        qGroup.missingPeers = missingPeers
        qGroup.hasMissingParty = (missingPeers ~= nil and #missingPeers > 0)
    end

    table.sort(questOrder, function(a, b)
        if a.classToken ~= b.classToken then
            return (a.classToken or "") < (b.classToken or "")
        end
        if a.level ~= b.level then
            return (a.level or 0) < (b.level or 0)
        end
        return (a.title or "") < (b.title or "")
    end)

    return questOrder
end

on_regen_enabled = function()
    if sync._pendingRemoteReload then
        local pendingSender = sync._pendingRemoteReload
        sync._pendingRemoteReload = false
        execute_local_reload(true, pendingSender)
        return
    end
    if deferredAfterCombat.alt then
        deferredAfterCombat.alt = false
        on_local_alt_synced()
    end
    if deferredAfterCombat.recipes then
        deferredAfterCombat.recipes = false
        on_local_recipe_batch_updated()
    end
    if deferredAfterCombat.contacts then
        deferredAfterCombat.contacts = false
        on_local_contacts_updated()
    end
    if deferredAfterCombat.fishing then
        deferredAfterCombat.fishing = false
        on_local_fishing_updated()
    end
    if deferredAfterCombat.quests then
        deferredAfterCombat.quests = false
        on_local_quests_updated()
    end
    if deferredAfterCombat.djWishlist then
        deferredAfterCombat.djWishlist = false
        on_local_dj_wishlist_updated()
    end
    if deferredAfterCombat.raresKilled then
        deferredAfterCombat.raresKilled = false
        on_local_rare_killed()
    end
end
I.on_local_quests_updated     = on_local_quests_updated
I.notify_peer_quest_completed = notify_peer_quest_completed
I.on_regen_enabled            = on_regen_enabled

local function on_quest_sync_tick()
    local s = sync.GetSettings()
    if not s.enabled or s.syncQuests == false then
        return
    end
    questSyncTickCount = questSyncTickCount + 1
    if get_active_group_channel(false) ~= nil then
        if localQuestDirty or (questSyncTickCount % 12) == 0 then
            run_fast_quest_delta_scan()
        end
        if (questSyncTickCount % 6) == 0 then
            send_quest_digest_to_group()
        end
    elseif localQuestDirty and (questSyncTickCount % 4) == 0 and has_active_quest_sync_target() then
        run_fast_quest_delta_scan()
    end
end

local function start_quest_sync_ticker()
    if questSyncActive or not (sfui.events and sfui.events.RegisterUpdate) then return end
    questSyncActive = true
    sfui.events.RegisterUpdate("SfuiQuestSyncTicker", 5.0, on_quest_sync_tick)
end

local loginSynced = false
local function on_entering_world()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    elseif _G.RegisterAddonMessagePrefix then
        _G.RegisterAddonMessagePrefix(PREFIX)
    end

    if sfui.fishing and sfui.fishing.EnsureCharLedger then
        sfui.fishing.EnsureCharLedger()
    end

    localQuestDirty = true
    invalidate_content_counts()
    sync_machine_store()
    start_quest_sync_ticker()

    if not loginSynced then
        loginSynced = true
        if C_Timer and C_Timer.After then
            C_Timer.After(2.5, function()
                local s = sync.GetSettings()
                if s.enabled then
                    sync_machine_store()
                    if s.syncQuests ~= false and merge.ScanLocalQuestsAndDJ then
                        merge.ScanLocalQuestsAndDJ()
                    end
                    if s.autoSyncOnLogin then
                        local manifest = merge.BuildManifest(s)
                        sync.Broadcast("HELLO", manifest, true, false)
                    end
                    if sfui.tracker and sfui.tracker.RequestRefresh then
                        sfui.tracker.RequestRefresh(0.1)
                    end
                end
            end)
        end
    elseif not zoneResyncPending and C_Timer and C_Timer.After then
        local s = sync.GetSettings()
        if s.enabled and s.syncQuests ~= false then
            zoneResyncPending = true
            C_Timer.After(1.5, function()
                zoneResyncPending = false
                local curS = sync.GetSettings()
                if not curS.enabled or curS.syncQuests == false then return end
                run_fast_quest_delta_scan()
                send_quest_digest_to_group()
            end)
        end
    end
end

local curPartyKeysScratch = {}
local activeBnetIDsScratch = {}

local function on_player_logout()
    local s = sync.GetSettings()
    if not s.enabled then return end
    local payload = { accountID = s.accountID }
    sync.Broadcast("GOODBYE", payload, true, false)
    if codec and codec.FlushQueue then
        codec.FlushQueue()
    end
end

local function on_bnet_friend_offline(_, friendId)
    I.InvalidateLiveOnlineCache()
    local prevChar = friendId and bnetFriendCharByID[friendId]
    if prevChar and prevChar ~= "" then
        bnetFriendCharByID[friendId] = nil
        sync.MarkPeerOffline(prevChar)
    end
end

local function scan_bnet_friend_info()
    if not (C_BattleNet and C_BattleNet.GetFriendGameAccountInfo and BNGetNumFriends) then
        return
    end
    wipe(activeBnetIDsScratch)
    local _, numOnline = BNGetNumFriends()
    for i = 1, (numOnline or 0) do
        local acct = C_BattleNet.GetFriendAccountInfo and C_BattleNet.GetFriendAccountInfo(i)
        local bnetID = acct and acct.bnetAccountID
        if bnetID then
            local numGameAccounts = (C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendNumGameAccounts(i)) or
                0
            for j = 1, numGameAccounts do
                local gameInfo = C_BattleNet.GetFriendGameAccountInfo(i, j)
                if is_same_wow_project(gameInfo) and is_bnet_friend_whisperable(gameInfo) then
                    activeBnetIDsScratch[bnetID] = gameInfo.characterName
                    break
                end
            end
        end
    end
    for bnetID, prevChar in pairs(bnetFriendCharByID) do
        local curChar = activeBnetIDsScratch[bnetID]
        if not curChar or string_lower(curChar) ~= string_lower(prevChar) then
            bnetFriendCharByID[bnetID] = curChar
            sync.MarkPeerOffline(prevChar)
        end
    end
    for bnetID, curChar in pairs(activeBnetIDsScratch) do
        bnetFriendCharByID[bnetID] = curChar
    end
    wipe(activeBnetIDsScratch)
end

local function on_bnet_friend_info_changed()
    I.InvalidateLiveOnlineCache()
    if sfui.common and sfui.common.debounce then
        sfui.common.debounce("sync_bnet_friend_info", 1.5, scan_bnet_friend_info)
    else
        scan_bnet_friend_info()
    end
end

local function on_friendlist_update()
    I.InvalidateLiveOnlineCache()
    if not (C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex) then
        return
    end
    local numFriends = C_FriendList.GetNumFriends() or 0
    for i = 1, numFriends do
        local info = C_FriendList.GetFriendInfoByIndex(i)
        if info and info.name and info.name ~= "" and not info.connected then
            local _, shortName = normalize_peer_key(info.name)
            local lower = string_lower(shortName or info.name)
            knownOfflineFriends[lower] = true
            local fLower = first_token_lower(lower)
            if fLower then knownOfflineFriends[fLower] = true end
            local peer = sync.FindPeer(info.name)
            local peerLower = peer and peer.name and string_lower(peer.name) or nil
            if onlinePeers[lower] or (fLower and onlinePeers[fLower]) or (peerLower and onlinePeers[peerLower]) then
                sync.MarkPeerOffline(info.name)
            end
        end
    end
end

local groupRosterPending = false
local function on_group_roster_update()
    partyMapCacheTime = 0
    I.InvalidateLiveOnlineCache()
    wipe(curPartyKeysScratch)
    wipe(rosterSyncState.curPartyGUIDs)
    local hasNewMember = false
    local hasNewSyncedPeer = false
    if IsInGroup and IsInGroup() and GetNumGroupMembers then
        local n = GetNumGroupMembers()
        local prefixUnit = (IsInRaid and IsInRaid()) and "raid" or "party"
        for i = 1, n do
            local u = prefixUnit .. i
            if UnitExists and UnitExists(u) then
                local connected = (not UnitIsConnected) or UnitIsConnected(u)
                local full = sync.FullName(u)
                local uName = UnitName(u)
                if uName and issecretvalue and issecretvalue(uName) then
                    uName = nil
                end
                if not connected then
                    if full and full ~= "" then sync.MarkPeerOffline(full) end
                    if uName and uName ~= "" then sync.MarkPeerOffline(uName) end
                else
                    local isSelf = (UnitIsUnit and UnitIsUnit(u, "player")) and true or false
                    local lf = nil
                    if full and full ~= "" then
                        local _, shortName = normalize_peer_key(full)
                        lf = string_lower(shortName or full)
                        curPartyKeysScratch[lf] = true
                        local ff = first_token_lower(lf)
                        if ff then curPartyKeysScratch[ff] = true end
                    end
                    if uName and uName ~= "" then
                        curPartyKeysScratch[string_lower(uName)] = true
                    end
                    if not isSelf then
                        local rawG = UnitGUID and UnitGUID(u)
                        local g = (rawG and not (issecretvalue and issecretvalue(rawG))
                            and type(rawG) == "string" and rawG ~= "") and rawG or nil
                        local isNew = false
                        if g then
                            rosterSyncState.curPartyGUIDs[g] = true
                            isNew = (rosterSyncState.lastPartyGUIDs[g] == nil)
                        elseif lf then
                            isNew = (lastPartyPeerKeys[lf] == nil)
                        end
                        if isNew then
                            hasNewMember = true
                            local matchedPeer = (full and sync.FindPeer(full)) or (uName and sync.FindPeer(uName))
                            local isKnownSynced = (matchedPeer and matchedPeer.trusted == true)
                                or (g and SfuiDB and SfuiDB.alts and SfuiDB.alts[g] ~= nil)
                                or (g and sync.multibox and sync.multibox.IsSyncedCharacter
                                    and sync.multibox.IsSyncedCharacter(g))
                            if isKnownSynced then
                                hasNewSyncedPeer = true
                            end
                        end
                    end
                end
            end
        end
    end
    for k in pairs(lastPartyPeerKeys) do
        if not curPartyKeysScratch[k] then
            onlinePeers[k] = nil
        end
    end
    wipe(lastPartyPeerKeys)
    for k in pairs(curPartyKeysScratch) do
        lastPartyPeerKeys[k] = true
    end
    wipe(curPartyKeysScratch)

    wipe(rosterSyncState.lastPartyGUIDs)
    for g in pairs(rosterSyncState.curPartyGUIDs) do
        rosterSyncState.lastPartyGUIDs[g] = true
    end
    wipe(rosterSyncState.curPartyGUIDs)

    if sfui.tracker and sfui.tracker.RequestRefresh then
        sfui.tracker.RequestRefresh(0.1)
    end
    if not (codec and codec.ResolveGroupChannel and codec.ResolveGroupChannel()) then
        rosterSyncState.lastGroupChannel = nil
        rosterSyncState.pendingNewMember = false
        rosterSyncState.pendingNewSynced = false
        if codec and codec.PurgeGroupQueue then
            codec.PurgeGroupQueue()
        end
        return
    end
    local s = sync.GetSettings()
    if not s.enabled or not s.useParty then return end
    local allowDiscovery = (s.passcode and s.passcode ~= "")
    local ch = get_active_group_channel(allowDiscovery)
    if not ch then return end
    local channelChanged = (ch ~= rosterSyncState.lastGroupChannel)
    if not hasNewMember and not channelChanged then
        return
    end
    rosterSyncState.pendingNewMember = rosterSyncState.pendingNewMember or hasNewMember or channelChanged
    rosterSyncState.pendingNewSynced = rosterSyncState.pendingNewSynced or hasNewSyncedPeer
    if groupRosterPending then return end
    groupRosterPending = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.6, function()
            groupRosterPending = false
            local doHello = rosterSyncState.pendingNewMember
            local pushLive = rosterSyncState.pendingNewSynced
            rosterSyncState.pendingNewMember = false
            rosterSyncState.pendingNewSynced = false

            local curS = sync.GetSettings()
            if not curS.enabled or not curS.useParty then return end
            local curAllowDiscovery = (curS.passcode and curS.passcode ~= "")
            local liveCh = get_active_group_channel(curAllowDiscovery)
            local syncedCh = get_active_group_channel(false)
            local liveChannelChanged = (liveCh ~= nil and liveCh ~= rosterSyncState.lastGroupChannel)
            local didQuestScan = false

            if syncedCh and (pushLive or liveChannelChanged) then
                if curS.syncQuests ~= false then
                    if merge.ScanLocalQuestsAndDJ then
                        merge.ScanLocalQuestsAndDJ()
                        didQuestScan = true
                    end
                    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID
                            and sfui.alts.GetCurrentCharacterGUID())
                        or (UnitGUID and UnitGUID("player"))
                    if myGUID and merge.BuildActiveQuestsPayload then
                        local activePayload = merge.BuildActiveQuestsPayload(myGUID)
                        if activePayload then
                            codec.SendMessage(PREFIX, "DATA_ACTIVE_QUESTS", activePayload, syncedCh)
                        end
                    end
                end
                if sync.hud and sync.hud.BroadcastStatsNow then
                    sync.hud.BroadcastStatsNow(true)
                end
            end

            if liveCh and doHello then
                local nowGt = (GetTime and GetTime()) or 0
                if rosterSyncState.lastGroupHelloTime == 0
                    or liveChannelChanged
                    or (nowGt - rosterSyncState.lastGroupHelloTime) >= 8.0
                    or pushLive then
                    rosterSyncState.lastGroupHelloTime = nowGt
                    rosterSyncState.lastGroupChannel   = liveCh
                    if not didQuestScan and curS.syncQuests ~= false and merge.ScanLocalQuestsAndDJ then
                        merge.ScanLocalQuestsAndDJ()
                    end
                    local manifest = merge.BuildManifest(curS)
                    codec.SendMessage(PREFIX, "HELLO", manifest, liveCh)
                end
            elseif liveCh then
                rosterSyncState.lastGroupChannel = liveCh
            end

            if sfui.tracker and sfui.tracker.RequestRefresh then
                sfui.tracker.RequestRefresh(0.1)
            end
        end)
    else
        groupRosterPending = false
    end
end

-- ── Summary / Diagnostics Helper for UI ───────────────────────────────────────
function sync.GetContentCounts(force)
    local now = (GetTime and GetTime()) or 0
    if not force and not countsState.dirty and countsState.at > 0 and (now - countsState.at) < 10.0 then
        return countsState.cache
    end
    SfuiDB = SfuiDB or {}
    local altsCount = 0
    local remoteAltsCount = 0
    local s = sync.GetSettings()
    local myLabel = s.accountLabel or ""
    local myAcctID = s.accountID or ""
    if type(SfuiDB.alts) == "table" then
        for _, alt in pairs(SfuiDB.alts) do
            altsCount = altsCount + 1
            if type(alt) == "table" then
                if (alt.accountID and alt.accountID ~= "" and alt.accountID ~= myAcctID)
                    or (alt.accountLabel and alt.accountLabel ~= "" and alt.accountLabel ~= myLabel) then
                    remoteAltsCount = remoteAltsCount + 1
                end
            end
        end
    end

    local recipesCount = 0
    if type(SfuiDB.recipes) == "table" then
        for _ in pairs(SfuiDB.recipes) do
            recipesCount = recipesCount + 1
        end
    end

    local contactsCount = (merge and merge.GetContactsCounts and merge.GetContactsCounts()) or 0

    local fishSpeciesCount = 0
    if SfuiDB.fishing and type(SfuiDB.fishing.species) == "table" then
        for _ in pairs(SfuiDB.fishing.species) do
            fishSpeciesCount = fishSpeciesCount + 1
        end
    end

    local peersCount = 0
    if SfuiDB.sync and type(SfuiDB.sync.peers) == "table" then
        for _ in pairs(SfuiDB.sync.peers) do
            peersCount = peersCount + 1
        end
    end

    countsState.cache.alts       = altsCount
    countsState.cache.remoteAlts = remoteAltsCount
    countsState.cache.recipes    = recipesCount
    countsState.cache.contacts   = contactsCount
    countsState.cache.fish       = fishSpeciesCount
    countsState.cache.peers      = peersCount
    countsState.dirty            = false
    countsState.at               = now
    return countsState.cache
end

-- ── Telemetry & Module Lifecycle (`core/module.lua` & `frames/mem.lua`) ──────
local _syncDebug = {}
function sfui.sync_debug_info()
    local s = sync.GetSettings()
    local counts = sync.GetContentCounts()
    local qLen, tickerActive, reassemblyCount = 0, false, 0
    if codec and codec.GetQueueStats then
        qLen, tickerActive, reassemblyCount = codec.GetQueueStats()
    elseif codec and codec.GetQueueLength then
        qLen = codec.GetQueueLength()
    end

    local now = (GetTime and GetTime()) or 0
    local liveMap = I.GetCachedLiveOnlineMap(10.0, now)
        or build_live_online_map()
    local onlineCount = 0
    for _ in pairs(liveMap) do
        onlineCount = onlineCount + 1
    end

    _syncDebug.enabled         = s.enabled == true
    _syncDebug.accountLabel    = s.accountLabel or ""
    _syncDebug.peersCount      = counts.peers or 0
    _syncDebug.onlinePeers     = onlineCount
    _syncDebug.altsCount       = counts.alts or 0
    _syncDebug.remoteAltsCount = counts.remoteAlts or 0
    _syncDebug.recipesCount    = counts.recipes or 0
    _syncDebug.contactsCount   = counts.contacts or 0
    _syncDebug.fishCount       = counts.fish or 0
    _syncDebug.queueSize       = qLen
    _syncDebug.tickerActive    = tickerActive
    _syncDebug.reassemblyCount = reassemblyCount
    _syncDebug.packetsSent     = (sync.stats and sync.stats.packetsSent) or 0
    _syncDebug.packetsReceived = (sync.stats and sync.stats.packetsReceived) or 0
    _syncDebug.bytesSent       = (sync.stats and sync.stats.bytesSent) or 0
    _syncDebug.bytesReceived   = (sync.stats and sync.stats.bytesReceived) or 0
    _syncDebug.lastSyncTime    = (sync.stats and sync.stats.lastSyncTime) or 0
    _syncDebug.lastPeer        = (sync.stats and sync.stats.lastPeer) or nil
    return _syncDebug
end

function sync:OnInit()
    sync.GetSettings()
end

function sync:OnEnable()
    on_entering_world()
end

function sync:OnSettingsChanged(key, value)
    if SHARED_KEY_LOOKUP[key] and not sync._applyingRemoteSettings then
        sync.BroadcastSettingsNow()
    end
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_SYNC_STATUS_UPDATED", key, value)
    end
end

sync.GetDebugInfo = sfui.sync_debug_info

function sync.GetPeerWishlistOwners(itemID)
    local id = tonumber(itemID)
    if not id or not SfuiDB or not SfuiDB.dungeonjournal then return nil end
    local cw = SfuiDB.dungeonjournal.charWishlist
    if type(cw) ~= "table" or not next(cw) then return nil end
    local peersTbl = SfuiDB.sync and SfuiDB.sync.peers
    if type(peersTbl) ~= "table" or not next(peersTbl) then return nil end
    local myGUID = _G.UnitGUID and _G.UnitGUID("player")
    local out, seen
    local alts = SfuiDB.alts
    for guid, charMap in pairs(cw) do
        if guid ~= myGUID and type(charMap) == "table" and charMap[id] == true then
            local alt = alts and alts[guid]
            -- Only return peers NOT already surfaced by local SfuiDB.alts (or surface peer entries)
            if not alt then
                for peerKey, p in pairs(peersTbl) do
                    if type(p) == "table" and p.guid == guid then
                        local raw = p.name or peerKey
                        local clean = (tostring(raw):match("^([^%-]+)") or tostring(raw)):lower()
                        if clean ~= "" then
                            seen = seen or {}
                            if not seen[clean] then
                                seen[clean] = true
                                local colored = (common and common.class_color_name and p.class and common.class_color_name(clean, p.class)) or
                                    clean
                                out = out or {}
                                out[#out + 1] = colored
                            end
                        end
                        break
                    end
                end
            end
        end
    end
    return out
end

function sync.IsItemWishlistedByChar(itemID, targetGUID, targetName)
    local id = tonumber(itemID)
    if not id or not SfuiDB or not SfuiDB.dungeonjournal or type(SfuiDB.dungeonjournal.charWishlist) ~= "table" then
        return false
    end
    local cw = SfuiDB.dungeonjournal.charWishlist
    if targetGUID and cw[targetGUID] and cw[targetGUID][id] == true then
        return true
    end
    if targetName and targetName ~= "" then
        local shortTarget = (tostring(targetName):match("^([^%-]+)") or tostring(targetName)):lower()
        for guid, charMap in pairs(cw) do
            if type(charMap) == "table" and charMap[id] == true then
                local alt = SfuiDB.alts and SfuiDB.alts[guid]
                local sameRuleset = not alt or not (sfui.alts and sfui.alts.IsSameRuleset) or
                    sfui.alts.IsSameRuleset(alt, guid)
                if sameRuleset then
                    local aName = alt and alt.name and
                        (tostring(alt.name):match("^([^%-]+)") or tostring(alt.name)):lower()
                    if aName and aName == shortTarget then
                        return true
                    end
                end
            end
        end
    end
    return false
end

if sfui.RegisterModule then
    sfui.RegisterModule("sync", sync)
end

-- ── Register Events ───────────────────────────────────────────────────────────
if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", on_entering_world)
    sfui.events.RegisterEvent("PLAYER_LOGOUT", on_player_logout)
    sfui.events.RegisterEvent("CHAT_MSG_ADDON", on_chat_msg_addon)
    sfui.events.RegisterEvent("BN_CHAT_MSG_ADDON", on_bn_chat_msg_addon)
    sfui.events.RegisterEvent("BN_FRIEND_ACCOUNT_OFFLINE", on_bnet_friend_offline)
    sfui.events.RegisterEvent("BN_FRIEND_INFO_CHANGED", on_bnet_friend_info_changed)
    sfui.events.RegisterEvent("FRIENDLIST_UPDATE", on_friendlist_update)
    sfui.events.RegisterEvent("GROUP_ROSTER_UPDATE", on_group_roster_update)
    sfui.events.RegisterEvent("QUEST_ACCEPTED", on_local_quests_updated)
    sfui.events.RegisterEvent("QUEST_TURNED_IN", on_local_quests_updated)
    sfui.events.RegisterEvent("QUEST_REMOVED", on_local_quests_updated)
    sfui.events.RegisterEvent("QUEST_WATCH_UPDATE", on_local_quests_updated)
    sfui.events.RegisterEvent("QUEST_WATCH_LIST_CHANGED", on_local_quests_updated)
    sfui.events.RegisterEvent("QUEST_LOG_CRITERIA_UPDATE", on_local_quests_updated)
    sfui.events.RegisterEvent("QUEST_CRITERIA_UPDATE", on_local_quests_updated)
    sfui.events.RegisterEvent("UNIT_QUEST_LOG_CHANGED", on_local_quests_updated)
    sfui.events.RegisterEvent("QUEST_LOG_UPDATE", on_local_quests_updated)
    if not sfui.events.RegisterMessage then
        sfui.events.RegisterEvent("BAG_UPDATE_DELAYED", on_local_bags_updated)
    end
end

if sfui.events and sfui.events.RegisterMessage then
    sfui.events.RegisterMessage("SFUI_INVENTORY_DELTA", on_local_bags_updated)
    sfui.events.RegisterMessage("SFUI_ALT_SYNCED", on_local_alt_synced)
    sfui.events.RegisterMessage("SFUI_RECIPE_KNOWN_UPDATED", on_local_recipe_updated)
    sfui.events.RegisterMessage("SFUI_RECIPE_BATCH_UPDATED", on_local_recipe_batch_updated)
    sfui.events.RegisterMessage("SFUI_CONTACTS_UPDATED", on_local_contacts_updated)
    sfui.events.RegisterMessage("SFUI_FISHING_CATCH_RECORDED", on_local_fishing_catch_recorded)
    sfui.events.RegisterMessage("SFUI_FISHING_GETAWAY_RECORDED", on_local_fishing_updated)
    sfui.events.RegisterMessage("SFUI_DJ_WISHLIST_UPDATED", on_local_dj_wishlist_updated)
    sfui.events.RegisterMessage("SFUI_RARE_KILLED", on_local_rare_killed)
    sfui.events.RegisterMessage("SFUI_WAYPOINT_SET", on_local_waypoint_set)
end
