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

local I                          = sync._internal
local sync_machine_store         = I.sync_machine_store
local normalize_peer_key         = I.normalize_peer_key
local first_token_lower          = I.first_token_lower
local is_self_character          = I.is_self_character
local get_current_realm          = I.get_current_realm
local is_same_wow_project        = I.is_same_wow_project
local is_peer_marked_offline     = I.is_peer_marked_offline
local clear_offline_keys_for     = I.clear_offline_keys_for
local cache_bnet_title_whisper   = I.cache_bnet_title_whisper
local get_whisper_target         = I.get_whisper_target
local build_live_online_map      = I.build_live_online_map
local knownOfflineFriends        = I.knownOfflineFriends
local lastPeerQuestRx            = I.lastPeerQuestRx
local countsState                = I.countsState

-- ── Transport Helpers ─────────────────────────────────────────────────────────
local pendingOutgoingPairs = {}
local PENDING_PAIR_TTL = 180

local function get_active_group_channel(allowDiscovery)
    local ch = codec and codec.ResolveGroupChannel and codec.ResolveGroupChannel()
    if not ch then return nil end
    local mb = sync.multibox
    if mb and mb.HasSyncedPartyMember and mb.HasSyncedPartyMember() then
        return ch
    end
    if allowDiscovery then
        return ch
    end
    local partyTs = pendingOutgoingPairs["*party*"]
    if partyTs then
        local now = (GetServerTime and GetServerTime()) or time()
        if (now - partyTs) <= PENDING_PAIR_TTL then
            return ch
        end
    end
    return nil
end

local function send_to_peer(peerName, msgType, dataTable, replyChannel, bnetIDAccount)
    local s = sync.GetSettings()
    if not s.enabled then return false end

    if replyChannel == "BNET" and bnetIDAccount then
        return codec.SendMessage(PREFIX, msgType, dataTable, "BNET", nil, bnetIDAccount)
    end
    if (replyChannel == "PARTY" or replyChannel == "RAID" or replyChannel == "INSTANCE_CHAT") and s.useParty then
        local ch = get_active_group_channel(msgType == "PAIR_ACK" or msgType == "HELLO")
        if ch then
            return codec.SendMessage(PREFIX, msgType, dataTable, ch)
        end
    end
    if replyChannel == "GUILD" and s.useGuild and IsInGuild and IsInGuild() then
        return codec.SendMessage(PREFIX, msgType, dataTable, "GUILD")
    end
    if peerName and peerName ~= "" and s.useWhisper then
        local peer = sync.FindPeer(peerName)
        local target = get_whisper_target(peerName, peer)
        local now = (GetTime and GetTime()) or 0
        if is_peer_marked_offline(peerName, peer, target, now) then
            return false
        end
        return codec.SendMessage(PREFIX, msgType, dataTable, "WHISPER", target, nil, nil,
            (peer and peer.name) or peerName)
    end
    return false
end

function sync.Broadcast(msgType, dataTable, includeWhisperPeers, forceProbe)
    local s = sync.GetSettings()
    if not s.enabled then return 0 end

    local encodedPayload, encodedCompressed, coalesceSubKey
    local hasEncoded = false
    local sentCount = 0

    local function send_encoded(channel, target, bnetIDAccount, whisperAlias)
        if not hasEncoded then
            hasEncoded = true
            if codec.EncodeEnvelope then
                encodedPayload, encodedCompressed = codec.EncodeEnvelope(msgType, dataTable)
                coalesceSubKey = codec.GetCoalesceSubKey and codec.GetCoalesceSubKey(msgType, dataTable)
            end
        end
        local ok
        if encodedPayload and encodedPayload ~= "" and codec.SendEncoded then
            ok = codec.SendEncoded(PREFIX, msgType, encodedPayload, encodedCompressed, channel, target, bnetIDAccount,
                nil,
                whisperAlias, coalesceSubKey)
        else
            ok = codec.SendMessage(PREFIX, msgType, dataTable, channel, target, bnetIDAccount, nil, whisperAlias)
        end
        if ok then
            sentCount = sentCount + 1
        end
        return ok
    end

    local sentGroup = false
    if s.useParty then
        local allowDiscovery = (msgType == "HELLO") and (s.passcode and s.passcode ~= "")
        local ch = get_active_group_channel(allowDiscovery)
        if ch then
            send_encoded(ch)
            sentGroup = true
        end
    end

    local sentGuild = false
    if s.useGuild and IsInGuild and IsInGuild() then
        send_encoded("GUILD")
        sentGuild = true
    end

    local partyNames = {}
    local partyGUIDs = {}
    if sentGroup and GetNumGroupMembers then
        local n = GetNumGroupMembers()
        local prefixUnit = (IsInRaid and IsInRaid()) and "raid" or "party"
        for i = 1, n do
            local u = prefixUnit .. i
            if UnitExists and UnitExists(u) then
                local g = UnitGUID and UnitGUID(u)
                if g and not (issecretvalue and issecretvalue(g)) and g ~= "" then
                    partyGUIDs[g] = true
                end
                local full = sync.FullName(u)
                if full and full ~= "" then
                    local _, shortName = normalize_peer_key(full)
                    local lf = string_lower(shortName or full)
                    partyNames[lf] = true
                    local ff = first_token_lower(lf)
                    if ff then partyNames[ff] = true end
                end
                local uName = UnitName(u)
                if uName and not (issecretvalue and issecretvalue(uName)) then
                    partyNames[string_lower(uName)] = true
                end
            end
        end
    end

    local bnetSentNames = {}
    local bnetSentAccounts = {}
    if s.useBNet and C_BattleNet and C_BattleNet.GetFriendGameAccountInfo and BNGetNumFriends then
        local _, numOnline = BNGetNumFriends()
        for i = 1, (numOnline or 0) do
            local acct = C_BattleNet.GetFriendAccountInfo and C_BattleNet.GetFriendAccountInfo(i)
            local bnetID = acct and acct.bnetAccountID
            local numGameAccounts = (C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendNumGameAccounts(i)) or
                0
            for j = 1, numGameAccounts do
                local gameInfo = C_BattleNet.GetFriendGameAccountInfo(i, j)
                if is_same_wow_project(gameInfo) and gameInfo.gameAccountID
                    and type(gameInfo.characterName) == "string" and gameInfo.characterName ~= "" then
                    cache_bnet_title_whisper(i, gameInfo.characterName, bnetID)
                    local charName = gameInfo.characterName
                    local peer = not is_self_character(charName) and sync.FindPeer(charName)
                    if peer then
                        local cLow = string_lower(charName)
                        local cFirst = first_token_lower(cLow)
                        local pLow = peer.name and string_lower(peer.name) or nil
                        local pFirst = pLow and first_token_lower(pLow) or nil
                        local inPartyViaGroup = sentGroup and (
                            (peer.guid and partyGUIDs[peer.guid])
                            or partyNames[cLow]
                            or (cFirst and partyNames[cFirst])
                            or (pLow and partyNames[pLow])
                            or (pFirst and partyNames[pFirst])
                        )
                        if not inPartyViaGroup then
                            send_encoded("BNET", nil, gameInfo.gameAccountID)
                        end
                        bnetSentNames[cLow] = true
                        if cFirst then bnetSentNames[cFirst] = true end
                        if pLow then bnetSentNames[pLow] = true end
                        if pFirst then bnetSentNames[pFirst] = true end
                        if peer.accountID and peer.accountID ~= "" and peer.accountID ~= "peer-acct-default" then
                            bnetSentAccounts[peer.accountID] = true
                        end
                    end
                end
            end
        end
    end

    if includeWhisperPeers and s.useWhisper and not sentGuild then
        local liveOnline = build_live_online_map()
        local now = (GetTime and GetTime()) or 0

        -- Group all linked characters by their peer account so we never whisper multiple alts on the same account
        local accounts = {}
        for _, peer in pairs(s.peers) do
            if type(peer) == "table" and peer.trusted and peer.name and not is_self_character(peer.name) then
                local acctKey = (peer.accountID and peer.accountID ~= "" and peer.accountID)
                    or (peer.accountLabel and peer.accountLabel ~= "" and ("label:" .. string_lower(peer.accountLabel)))
                    or "peer-acct-default"
                local group = accounts[acctKey]
                if not group then
                    group = {
                        alreadyReached = bnetSentAccounts[acctKey] == true,
                        onlinePeer     = nil,
                        bestFallback   = nil,
                    }
                    accounts[acctKey] = group
                end

                local peerDisp = sync.GetPeerDisplayName(peer)
                local lowerName = string_lower(peerDisp)
                local firstLower = first_token_lower(lowerName)
                local markedOff = is_peer_marked_offline(peerDisp, peer, nil, now)
                if partyNames[lowerName] or bnetSentNames[lowerName]
                    or (firstLower and (partyNames[firstLower] or bnetSentNames[firstLower])) then
                    group.alreadyReached = true
                elseif (liveOnline[lowerName] or (firstLower and liveOnline[firstLower])) and not markedOff then
                    if not group.onlinePeer or ((tonumber(peer.lastSeen) or 0) > (tonumber(group.onlinePeer.lastSeen) or 0)) then
                        group.onlinePeer = peer
                    end
                elseif forceProbe and not markedOff
                    and not knownOfflineFriends[lowerName]
                    and (not firstLower or not knownOfflineFriends[firstLower])
                    and (tonumber(peer.lastSeen) or 0) > 0 then
                    if not group.bestFallback or ((tonumber(peer.lastSeen) or 0) > (tonumber(group.bestFallback.lastSeen) or 0)) then
                        group.bestFallback = peer
                    end
                end
            end
        end

        for _, group in pairs(accounts) do
            if not group.alreadyReached then
                local chosen = group.onlinePeer or (forceProbe and group.bestFallback) or nil
                if chosen then
                    local target = get_whisper_target(chosen.name, chosen)
                    if not is_peer_marked_offline(chosen.name, chosen, target, now) then
                        send_encoded("WHISPER", target, nil, chosen.name)
                    end
                end
            end
        end
    end

    return sentCount
end

local SHARED_SETTING_KEYS = {
    "syncAlts",
    "syncQuests",
    "syncWaypoints",
    "syncRecipes",
    "syncContacts",
    "syncFishing",
    "syncMail",
    "syncRares",
    "mbAutoFollow",
    "mbAutoInvite",
    "mbAutoQuest",
    "mbAutoQuestReward",
    "mbAutoTaxi",
    "mbAutoTrade",
    "mbCorpseAlert",
    "mbShowHud",
    "mbFollowerPassLoot",
    "autoSyncOnLogin",
    "useParty",
    "useWhisper",
    "useGuild",
    "useBNet",
}

local SHARED_KEY_LOOKUP = {}
for _, k in ipairs(SHARED_SETTING_KEYS) do
    SHARED_KEY_LOOKUP[k] = true
end

function sync.BuildSharedSettingsPayload(s)
    s = s or sync.GetSettings()
    local cfg = {}
    for _, k in ipairs(SHARED_SETTING_KEYS) do
        cfg[k] = (s[k] == true) and 1 or 0
    end
    return {
        rev = tonumber(s.settingsRev) or 0,
        cfg = cfg,
    }
end

function sync.ApplySharedSettings(payload, sender, silent)
    if type(payload) ~= "table" or type(payload.cfg) ~= "table" then return false end
    local s = sync.GetSettings()
    local inRev = tonumber(payload.rev) or 0
    local changed = false

    sync._applyingRemoteSettings = true
    for _, k in ipairs(SHARED_SETTING_KEYS) do
        local raw = payload.cfg[k]
        if raw ~= nil then
            local newVal = (raw == 1 or raw == true)
            if (s[k] == true) ~= newVal then
                s[k] = newVal
                changed = true
            end
        end
    end
    if inRev > (tonumber(s.settingsRev) or 0) then
        s.settingsRev = inRev
    end
    sync._applyingRemoteSettings = false

    if changed then
        if sfui.events and sfui.events.SendMessage then
            sfui.events.SendMessage("SFUI_SYNC_STATUS_UPDATED")
        end
        if not silent and sfui.common and sfui.common.print and sender then
            sfui.common.print("sync: applied shared sync settings from |cff00ffff" ..
                string_lower(tostring(sender)) .. "|r.")
        end
    end
    return changed
end

function sync.BroadcastSettingsNow()
    local s = sync.GetSettings()
    if not s.enabled then return end
    s.settingsRev = (GetServerTime and GetServerTime()) or time()
    local payload = sync.BuildSharedSettingsPayload(s)
    sync_machine_store()
    sync.Broadcast("DELTA_SYNC_SETTINGS", payload, true, false)
end

-- ── Full & Targeted Content Sync Triggers ─────────────────────────────────────
function sync.SendHelloToPeer(peerName, channel, bnetIDAccount)
    local s = sync.GetSettings()
    if not s.enabled then return end
    if sfui.alts and sfui.alts.PerformSync then
        sfui.alts.PerformSync(false)
    end
    clear_offline_keys_for(peerName)
    local manifest = merge.BuildManifest(s)
    send_to_peer(peerName, "HELLO", manifest, channel or "WHISPER", bnetIDAccount)
end

function sync.SyncAllNow()
    local s = sync.GetSettings()
    if not s.enabled then
        sfui.common.print("sync: multi-account sync is currently disabled.")
        return
    end
    if (tonumber(s.settingsRev) or 0) == 0 then
        s.settingsRev = (GetServerTime and GetServerTime()) or time()
    end
    sync_machine_store()
    if sfui.alts and sfui.alts.PerformSync then
        sfui.alts.PerformSync(false)
    end
    local manifest = merge.BuildManifest(s)
    sync.Broadcast("HELLO", manifest, true, true)
    sfui.common.print("sync: broadcasting content manifest to linked accounts...")
end

local hwReloadFrame = nil
local function on_regen_enabled(...)
    if I.on_regen_enabled then
        return I.on_regen_enabled(...)
    end
end

local function schedule_combat_flush(tier)
    if I.on_regen_enabled and _G.InCombatLockdown and _G.InCombatLockdown()
        and sfui.safety and sfui.safety.DeferOutOfCombat then
        sfui.safety.DeferOutOfCombat("sync_combat_flush", tier or sfui.safety.OOC_P2, on_regen_enabled)
    end
end

local function do_raw_reload()
    if _G.C_UI and _G.C_UI.Reload then
        _G.C_UI.Reload()
    elseif _G.ReloadUI then
        _G.ReloadUI()
    end
end

local function arm_hardware_reload_catcher(sender)
    if _G.InCombatLockdown and _G.InCombatLockdown() then
        sync._pendingRemoteReload = tostring(sender or "peer")
        schedule_combat_flush(sfui.safety and sfui.safety.OOC_P1)
        return
    end

    if not hwReloadFrame then
        hwReloadFrame = CreateFrame("Button", "SfuiRemoteReloadCatcher", _G.UIParent, "BackdropTemplate")
        hwReloadFrame:SetAllPoints(_G.UIParent)
        hwReloadFrame:SetFrameStrata("FULLSCREEN_DIALOG")
        hwReloadFrame:SetFrameLevel(9999)
        hwReloadFrame:EnableMouse(true)
        hwReloadFrame:RegisterForClicks("AnyUp")

        local banner = CreateFrame("Frame", nil, hwReloadFrame, "BackdropTemplate")
        banner:SetSize(400, 52)
        banner:SetPoint("TOP", hwReloadFrame, "TOP", 0, -140)
        if sfui.common and sfui.common.apply_flat_backdrop then
            sfui.common.apply_flat_backdrop(banner, { 0.05, 0.05, 0.08, 0.95 }, { 0.0, 0.85, 1.0, 1.0 })
        end

        local line1 = banner:CreateFontString(nil, "OVERLAY", "SfuiFontNormal")
        line1:SetPoint("TOP", banner, "TOP", 0, -10)
        line1:SetTextColor(0.0, 1.0, 1.0)
        hwReloadFrame.line1 = line1

        local line2 = banner:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        line2:SetPoint("TOP", line1, "BOTTOM", 0, -4)
        line2:SetTextColor(0.9, 0.9, 0.95)
        line2:SetText("click anywhere to reload ui")
        hwReloadFrame.line2 = line2

        local function trigger_now()
            if _G.InCombatLockdown and _G.InCombatLockdown() then
                sync._pendingRemoteReload = hwReloadFrame.senderName or "peer"
                schedule_combat_flush(sfui.safety and sfui.safety.OOC_P1)
                hwReloadFrame:Hide()
                return
            end
            sync._pendingRemoteReload = false
            do_raw_reload()
            hwReloadFrame:Hide()
        end

        hwReloadFrame:SetScript("OnClick", trigger_now)
        if sfui.events and sfui.events.RegisterEvent then
            sfui.events.RegisterEvent("PLAYER_REGEN_DISABLED", function()
                if hwReloadFrame and hwReloadFrame:IsShown() then
                    sync._pendingRemoteReload = hwReloadFrame.senderName or "peer"
                    schedule_combat_flush(sfui.safety and sfui.safety.OOC_P1)
                    hwReloadFrame:Hide()
                end
            end)
        end
    end

    local cleanSender = string_lower(tostring(sender or "linked account"))
    hwReloadFrame.senderName = cleanSender
    if hwReloadFrame.line1 then
        hwReloadFrame.line1:SetText("sync: reload requested by " .. cleanSender)
    end
    hwReloadFrame:Show()
end

local function execute_local_reload(isRemote, sender)
    if isRemote then
        arm_hardware_reload_catcher(sender)
        return
    end
    do_raw_reload()
end

function sync.ReloadAllClients()
    local s = sync.GetSettings()
    if s.enabled then
        sync_machine_store()
        local payload = {
            pass = (s.passcode ~= "" and s.passcode) or nil,
            t    = (GetServerTime and GetServerTime()) or time(),
        }
        sync.Broadcast("CMD_RELOAD", payload, true, true)
        if not s.useParty then
            local ch = get_active_group_channel(false)
            if ch then
                codec.SendMessage(PREFIX, "CMD_RELOAD", payload, ch)
            end
        end
        if codec and codec.FlushQueue then
            codec.FlushQueue()
        end
    end
    execute_local_reload(false)
end

local function mark_pending_outgoing_pair(nameOrKey)
    local now = (GetServerTime and GetServerTime()) or time()
    if not nameOrKey or nameOrKey == "" then return end
    local normKey, shortName = normalize_peer_key(nameOrKey)
    if normKey then
        pendingOutgoingPairs[string_lower(normKey)] = now
    end
    if shortName then
        pendingOutgoingPairs[string_lower(shortName)] = now
    end
end

local function is_pending_outgoing_pair(sender)
    local now = (GetServerTime and GetServerTime()) or time()
    local partyTs = pendingOutgoingPairs["*party*"]
    if partyTs and (now - partyTs) <= PENDING_PAIR_TTL then
        return true
    end
    local normKey, shortName = normalize_peer_key(sender)
    if normKey then
        local ts = pendingOutgoingPairs[string_lower(normKey)]
        if ts and (now - ts) <= PENDING_PAIR_TTL then
            return true
        end
    end
    if shortName then
        local ts = pendingOutgoingPairs[string_lower(shortName)]
        if ts and (now - ts) <= PENDING_PAIR_TTL then
            return true
        end
    end
    return false
end

function sync.PairWithCharacter(targetName)
    if not targetName or targetName == "" then
        sfui.common.print("sync: specify a character name to pair with.")
        return false
    end
    if is_self_character(targetName) then
        sfui.common.print("sync: cannot pair with your own character.")
        return false
    end

    local s = sync.GetSettings()
    if (tonumber(s.settingsRev) or 0) == 0 then
        s.settingsRev = (GetServerTime and GetServerTime()) or time()
    end
    if sfui.alts and sfui.alts.PerformSync then
        sfui.alts.PerformSync(false)
    end
    clear_offline_keys_for(targetName)
    mark_pending_outgoing_pair(targetName)
    local existingPeer = sync.FindPeer(targetName)
    local manifest = merge.BuildManifest(s)
    local whisperTarget = get_whisper_target(targetName, existingPeer)
    codec.SendMessage(PREFIX, "PAIR_REQ", {
        passcode     = s.passcode or "",
        accountID    = s.accountID or "",
        accountLabel = s.accountLabel or "",
        roster       = manifest.roster,
        manifest     = manifest,
    }, "WHISPER", whisperTarget, nil, nil, targetName)
    sfui.common.print("sync: sent pair request to |cff00ffff" .. whisperTarget:lower() .. "|r (awaiting confirmation)...")
    return true
end

function sync.PairWithTarget()
    if not (UnitExists and UnitExists("target") and UnitIsPlayer and UnitIsPlayer("target")) then
        sfui.common.print("sync: target a player character on your other account first.")
        return false
    end
    local full = sync.FullName("target")
    if not full or full == "" then return false end
    return sync.PairWithCharacter(full)
end

function sync.PairWithParty()
    local ch = get_active_group_channel(true)
    if not ch then
        sfui.common.print("sync: you are not in a party or raid.")
        return false
    end
    local s = sync.GetSettings()
    if (tonumber(s.settingsRev) or 0) == 0 then
        s.settingsRev = (GetServerTime and GetServerTime()) or time()
    end
    if sfui.alts and sfui.alts.PerformSync then
        sfui.alts.PerformSync(false)
    end

    local now = (GetServerTime and GetServerTime()) or time()
    pendingOutgoingPairs["*party*"] = now
    local count = 0
    local n = (GetNumGroupMembers and GetNumGroupMembers()) or 0
    local prefixUnit = (IsInRaid and IsInRaid()) and "raid" or "party"
    for i = 1, n do
        local u = prefixUnit .. i
        if UnitExists and UnitExists(u) and UnitIsPlayer and UnitIsPlayer(u) then
            local full = sync.FullName(u)
            if full and full ~= "" and not is_self_character(full) then
                mark_pending_outgoing_pair(full)
                count = count + 1
            end
        end
    end

    local manifest = merge.BuildManifest(s)
    codec.SendMessage(PREFIX, "PAIR_REQ", {
        passcode     = s.passcode or "",
        accountID    = s.accountID or "",
        accountLabel = s.accountLabel or "",
        roster       = manifest.roster,
        manifest     = manifest,
    }, ch)
    sfui.common.print(string_format("sync: sent pair request to %d party member(s) (awaiting confirmation)...", count))
    return true
end

-- ── Manifest Reconciliation & Data Exchange ───────────────────────────────────
local function handle_manifest_from_peer(sender, peer, remoteManifest, replyChannel, bnetIDAccount)
    if type(remoteManifest) ~= "table" then return end
    local s = sync.GetSettings()
    local now = (GetServerTime and GetServerTime()) or time()

    if peer then
        if remoteManifest.accountID and remoteManifest.accountID ~= "" then
            peer.accountID = remoteManifest.accountID
        end
        if remoteManifest.accountLabel and remoteManifest.accountLabel ~= "" then
            peer.accountLabel = remoteManifest.accountLabel
        end
    end
    if remoteManifest.roster then
        sync.ImportPeerRoster(remoteManifest.roster, remoteManifest.accountLabel, remoteManifest.accountID, sender)
    end
    if type(remoteManifest.settings) == "table" then
        local remRev = tonumber(remoteManifest.settings.rev) or 0
        local locRev = tonumber(s.settingsRev) or 0
        if remRev > locRev then
            sync.ApplySharedSettings(remoteManifest.settings, sender, true)
        elseif locRev > remRev then
            send_to_peer(sender, "DELTA_SYNC_SETTINGS", sync.BuildSharedSettingsPayload(s), replyChannel, bnetIDAccount)
        end
    end

    local want = {
        manifest    = true,
        alts        = {},
        quests      = {},
        recipes     = {},
        fishing     = {},
        djWishlist  = false,
        contacts    = false,
        mail        = false,
        raresKilled = false,
    }
    local hasWant = false

    -- 1. Reconcile Alts
    if s.syncAlts and type(remoteManifest.alts) == "table" then
        SfuiDB.alts = SfuiDB.alts or {}
        for guid, remTime in pairs(remoteManifest.alts) do
            local locAlt = SfuiDB.alts[guid]
            local locTime = locAlt and (tonumber(locAlt.lastUpdate) or 0) or 0
            local rTime = tonumber(remTime) or 0
            if not locAlt or rTime > locTime then
                table_insert(want.alts, guid)
                hasWant = true
            elseif locTime > rTime then
                local payload = merge.BuildAltPayload(guid)
                if payload then
                    send_to_peer(sender, "DATA_ALT", payload, replyChannel, bnetIDAccount)
                end
            end
        end
        for guid, locAlt in pairs(SfuiDB.alts) do
            if type(locAlt) == "table" and remoteManifest.alts[guid] == nil then
                local payload = merge.BuildAltPayload(guid)
                if payload then
                    send_to_peer(sender, "DATA_ALT", payload, replyChannel, bnetIDAccount)
                end
            end
        end
    end

    -- 1b. Reconcile Quests & Dungeon Journal Quests / Wishlists
    if s.syncQuests then
        SfuiDB.alts = SfuiDB.alts or {}
        if type(remoteManifest.quests) == "table" then
            for guid, remInfo in pairs(remoteManifest.quests) do
                local locAlt = SfuiDB.alts[guid]
                local locRev = locAlt and (tonumber(locAlt.questsRev) or 0) or 0
                local rRev
                local rActive = nil
                local rDone = nil
                if type(remInfo) == "table" then
                    rRev = tonumber(remInfo.r) or 0
                    rActive = tonumber(remInfo.a)
                    rDone = tonumber(remInfo.c)
                else
                    rRev = tonumber(remInfo) or 0
                end

                local locActive = 0
                local locDone = 0
                local hasPartial = false
                if type(locAlt) == "table" then
                    if type(locAlt.activeQuests) == "table" then
                        for _, qv in pairs(locAlt.activeQuests) do
                            if type(qv) == "table" and qv._partial == 1 then
                                hasPartial = true
                            else
                                locActive = locActive + 1
                            end
                        end
                    end
                    if type(locAlt.completedQuests) == "table" then
                        for _, cv in pairs(locAlt.completedQuests) do
                            if cv and cv ~= 0 then
                                locDone = locDone + 1
                            end
                        end
                    end
                end

                local needFullQuests = (not locAlt)
                    or (rDone ~= nil and rDone > locDone)
                    or (rDone == nil and rRev > locRev)
                local needActiveQuests = (not needFullQuests) and (
                    (rRev > locRev)
                    or hasPartial
                    or (rRev == locRev and rActive ~= nil and rActive ~= locActive)
                )
                local pushFullQuests = (not needFullQuests) and (not needActiveQuests) and (
                    (rDone ~= nil and locDone > rDone)
                    or (rDone == nil and locRev > rRev)
                )
                local pushActiveQuests = (not needFullQuests) and (not needActiveQuests) and (not pushFullQuests) and (
                    (locRev > rRev)
                    or (locRev == rRev and not hasPartial and rActive ~= nil and locActive > rActive)
                )

                if needFullQuests then
                    table_insert(want.quests, guid)
                    hasWant = true
                elseif needActiveQuests then
                    want.activeQuests = want.activeQuests or {}
                    table_insert(want.activeQuests, guid)
                    hasWant = true
                elseif pushFullQuests then
                    local payload = merge.BuildQuestsPayload(guid)
                    if payload then
                        send_to_peer(sender, "DATA_QUESTS", payload, replyChannel, bnetIDAccount)
                    end
                elseif pushActiveQuests then
                    local payload = (merge.BuildActiveQuestsPayload and merge.BuildActiveQuestsPayload(guid))
                        or merge.BuildQuestsPayload(guid)
                    if payload then
                        local outType = merge.BuildActiveQuestsPayload and "DATA_ACTIVE_QUESTS" or "DATA_QUESTS"
                        send_to_peer(sender, outType, payload, replyChannel, bnetIDAccount)
                    end
                end
            end
            for guid, locAlt in pairs(SfuiDB.alts) do
                if type(locAlt) == "table" and remoteManifest.quests[guid] == nil
                    and ((locAlt.activeQuests and next(locAlt.activeQuests))
                        or (locAlt.completedQuests and next(locAlt.completedQuests))
                        or (locAlt.djQuests and next(locAlt.djQuests))) then
                    local payload = merge.BuildQuestsPayload(guid)
                    if payload then
                        send_to_peer(sender, "DATA_QUESTS", payload, replyChannel, bnetIDAccount)
                    end
                end
            end
        end

        if type(remoteManifest.djWishlist) == "table" then
            local locRevs = (SfuiDB.dungeonjournal and SfuiDB.dungeonjournal.charWishlistRev) or {}
            local locWishes = (SfuiDB.dungeonjournal and SfuiDB.dungeonjournal.charWishlist) or {}
            local needLocalPush = false
            for guid, remRev in pairs(remoteManifest.djWishlist) do
                local lRev = tonumber(locRevs[guid]) or 0
                local rRev = tonumber(remRev) or 0
                if rRev > lRev then
                    want.djWishlist = true
                    hasWant = true
                elseif lRev > rRev then
                    needLocalPush = true
                end
            end
            for guid, items in pairs(locWishes) do
                if type(items) == "table" and next(items) ~= nil and remoteManifest.djWishlist[guid] == nil then
                    needLocalPush = true
                end
            end
            if needLocalPush then
                local wPayload = merge.BuildDJWishlistPayload()
                if wPayload then
                    send_to_peer(sender, "DATA_DJ_WISHLIST", wPayload, replyChannel, bnetIDAccount)
                end
            end
        end
    end

    -- 2. Reconcile Recipes
    if s.syncRecipes and type(remoteManifest.recipes) == "table" then
        for guid, rInfo in pairs(remoteManifest.recipes) do
            if type(rInfo) == "table" and rInfo.r then
                local locKnown = merge.GetCharKnownRecipes(rInfo.r, guid)
                local remCount = tonumber(rInfo.n) or 0
                if remCount > #locKnown then
                    table_insert(want.recipes, { g = guid, r = rInfo.r })
                    hasWant = true
                elseif #locKnown > remCount then
                    local payload = merge.BuildCharRecipesPayload(rInfo.r, guid)
                    if payload then
                        send_to_peer(sender, "DATA_RECIPES", payload, replyChannel, bnetIDAccount)
                    end
                end
            end
        end
        if SfuiDB.alts then
            for guid, locAlt in pairs(SfuiDB.alts) do
                if type(locAlt) == "table" and remoteManifest.recipes[guid] == nil then
                    local realm = locAlt.realm or get_current_realm()
                    local locKnown = merge.GetCharKnownRecipes(realm, guid)
                    if #locKnown > 0 then
                        send_to_peer(sender, "DATA_RECIPES", {
                            realm = realm,
                            guid  = guid,
                            items = locKnown,
                        }, replyChannel, bnetIDAccount)
                    end
                end
            end
        end
    end

    -- 3. Reconcile Fishing
    if s.syncFishing and type(remoteManifest.fishing) == "table" then
        if sfui.fishing and sfui.fishing.EnsureCharLedger then
            sfui.fishing.EnsureCharLedger()
        end
        local locChars = (SfuiDB.fishing and SfuiDB.fishing.chars) or {}
        for guid, remRev in pairs(remoteManifest.fishing) do
            local locEntry = locChars[guid]
            local locRev = locEntry and (tonumber(locEntry.rev) or 0) or 0
            local rRev = tonumber(remRev) or 0
            if not locEntry or rRev > locRev then
                table_insert(want.fishing, guid)
                hasWant = true
            elseif locRev > rRev then
                local payload = merge.BuildFishingCharPayload(guid)
                if payload then
                    send_to_peer(sender, "DATA_FISHING", payload, replyChannel, bnetIDAccount)
                end
            end
        end
        for guid in pairs(locChars) do
            if remoteManifest.fishing[guid] == nil then
                local payload = merge.BuildFishingCharPayload(guid)
                if payload then
                    send_to_peer(sender, "DATA_FISHING", payload, replyChannel, bnetIDAccount)
                end
            end
        end
    end

    -- 4. Reconcile Contacts & Recipe Finds
    if s.syncContacts and type(remoteManifest.contacts) == "table" then
        local lc = (merge.GetContactsCounts and merge.GetContactsCounts()) or {}
        local rc = remoteManifest.contacts
        if (tonumber(rc.v) or 0) > (lc.v or 0)
            or (tonumber(rc.t) or 0) > (lc.t or 0)
            or (tonumber(rc.d) or 0) > (lc.d or 0)
            or (tonumber(rc.q) or 0) > (lc.q or 0) then
            want.contacts = true
            hasWant = true
        end
        if (lc.v or 0) > (tonumber(rc.v) or 0)
            or (lc.t or 0) > (tonumber(rc.t) or 0)
            or (lc.d or 0) > (tonumber(rc.d or 0))
            or (lc.q or 0) > (tonumber(rc.q or 0)) then
            local payload = merge.BuildContactsPayload()
            if payload then
                send_to_peer(sender, "DATA_CONTACTS", payload, replyChannel, bnetIDAccount)
            end
        end
    end

    -- 5. Reconcile Mail Routes
    if s.syncMail then
        local locMail = (merge.GetMailManifestSummary and merge.GetMailManifestSummary()) or nil
        local shouldPushMail = false
        if type(remoteManifest.mail) == "table" and locMail then
            local remH = tonumber(remoteManifest.mail.h) or 0
            local remN = tonumber(remoteManifest.mail.n) or 0
            if remH ~= (locMail.h or 0) then
                if remN > 0 then
                    want.mail = true
                    hasWant = true
                end
                if (locMail.n or 0) > 0 then
                    shouldPushMail = true
                end
            end
        else
            shouldPushMail = true
        end
        if shouldPushMail then
            local mailPayload = merge.BuildMailPayload()
            if mailPayload and (next(mailPayload.routes or {}) ~= nil
                    or next(mailPayload.ignoredItems or {}) ~= nil
                    or mailPayload.disenchanterGUID) then
                send_to_peer(sender, "DATA_MAIL", mailPayload, replyChannel, bnetIDAccount)
            end
        end
    end

    -- 6. Reconcile Rares Killed
    if s.syncRares ~= false and merge and merge.GetRaresKilledManifestSummary then
        local locRares = merge.GetRaresKilledManifestSummary()
        local shouldPushRares = false
        if type(remoteManifest.raresKilled) == "table" and locRares then
            local remH = tonumber(remoteManifest.raresKilled.h) or 0
            local remN = tonumber(remoteManifest.raresKilled.n) or 0
            if remH ~= (locRares.h or 0) then
                if remN > 0 then
                    want.raresKilled = true
                    hasWant = true
                end
                if (locRares.n or 0) > 0 then
                    shouldPushRares = true
                end
            end
        elseif (locRares and locRares.n or 0) > 0 then
            shouldPushRares = true
        end
        if shouldPushRares and merge.BuildRaresKilledPayload then
            local rPayload = merge.BuildRaresKilledPayload()
            if rPayload then
                send_to_peer(sender, "DATA_RARES_KILLED", rPayload, replyChannel, bnetIDAccount)
            end
        end
    end

    if hasWant then
        send_to_peer(sender, "WANT", want, replyChannel, bnetIDAccount)
    end

    if peer then
        peer.lastSeen = now
        peer.lastSync = now
    end
    sync.stats.lastSyncTime = now
    sync.stats.lastPeer = sender
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_SYNC_STATUS_UPDATED", "MANIFEST")
    end
end

local function handle_want_from_peer(sender, want, replyChannel, bnetIDAccount)
    if type(want) ~= "table" then return end
    local s = sync.GetSettings()

    if s.syncAlts and type(want.alts) == "table" then
        for _, guid in ipairs(want.alts) do
            local payload = merge.BuildAltPayload(guid)
            if payload then
                send_to_peer(sender, "DATA_ALT", payload, replyChannel, bnetIDAccount)
            end
        end
    end

    if s.syncQuests and type(want.quests) == "table" then
        for _, guid in ipairs(want.quests) do
            local payload = merge.BuildQuestsPayload(guid)
            if payload then
                send_to_peer(sender, "DATA_QUESTS", payload, replyChannel, bnetIDAccount)
            end
        end
    end

    if s.syncQuests and type(want.activeQuests) == "table" and merge.BuildActiveQuestsPayload then
        for _, guid in ipairs(want.activeQuests) do
            local payload = merge.BuildActiveQuestsPayload(guid)
            if payload then
                send_to_peer(sender, "DATA_ACTIVE_QUESTS", payload, replyChannel, bnetIDAccount)
            end
        end
    end

    if s.syncQuests and want.djWishlist then
        local wPayload = merge.BuildDJWishlistPayload()
        if wPayload then
            send_to_peer(sender, "DATA_DJ_WISHLIST", wPayload, replyChannel, bnetIDAccount)
        end
    end

    if s.syncRecipes and type(want.recipes) == "table" then
        for _, req in ipairs(want.recipes) do
            if type(req) == "table" and req.r and req.g then
                local payload = merge.BuildCharRecipesPayload(req.r, req.g)
                if payload then
                    send_to_peer(sender, "DATA_RECIPES", payload, replyChannel, bnetIDAccount)
                end
            end
        end
    end

    if s.syncFishing and type(want.fishing) == "table" then
        for _, guid in ipairs(want.fishing) do
            local payload = merge.BuildFishingCharPayload(guid)
            if payload then
                send_to_peer(sender, "DATA_FISHING", payload, replyChannel, bnetIDAccount)
            end
        end
    end

    if s.syncContacts and want.contacts then
        local payload = merge.BuildContactsPayload()
        if payload then
            send_to_peer(sender, "DATA_CONTACTS", payload, replyChannel, bnetIDAccount)
        end
    end

    if s.syncMail and want.mail then
        local payload = merge.BuildMailPayload()
        if payload then
            send_to_peer(sender, "DATA_MAIL", payload, replyChannel, bnetIDAccount)
        end
    end

    if s.syncRares ~= false and want.raresKilled and merge.BuildRaresKilledPayload then
        local payload = merge.BuildRaresKilledPayload()
        if payload then
            send_to_peer(sender, "DATA_RARES_KILLED", payload, replyChannel, bnetIDAccount)
        end
    end

    if want.manifest then
        if sfui.camelot_skills and sfui.camelot_skills.BroadcastTrackedSkills then
            sfui.camelot_skills.BroadcastTrackedSkills(true)
        end
        if sfui.recipes and sfui.recipes.BroadcastPinnedRecipes then
            sfui.recipes.BroadcastPinnedRecipes(true)
        end
    end
end

local pendingIncomingPairReq = nil

local function accept_incoming_pair_request(req)
    if type(req) ~= "table" or not req.sender or type(req.data) ~= "table" then return end
    local s = sync.GetSettings()
    local now = (GetServerTime and GetServerTime()) or time()
    local sender = req.sender
    local data = req.data
    local channel = req.channel
    local bnetIDAccount = req.bnetIDAccount

    sync.MarkPeerOnline(sender, data.accountID)
    local peer = sync.AddOrUpdatePeer(sender, {
        accountID    = data.accountID,
        accountLabel = data.accountLabel,
        lastSeen     = now,
        lastSync     = now,
    })
    local imported = sync.ImportPeerRoster(data.roster, data.accountLabel, data.accountID, sender)
    sync_machine_store()

    local myManifest = merge.BuildManifest(s)
    send_to_peer(sender, "PAIR_ACK", {
        accountID    = s.accountID or "",
        accountLabel = s.accountLabel or "",
        roster       = myManifest.roster,
        manifest     = myManifest,
    }, channel, bnetIDAccount)
    if data.manifest then
        handle_manifest_from_peer(sender, peer, data.manifest, channel, bnetIDAccount)
    end
    sfui.common.print(string_format("sync: linked with |cff00ffff%s|r (%d character(s) registered).",
        sender:lower(), imported + 1))
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_SYNC_STATUS_UPDATED")
    end
end

if _G.StaticPopupDialogs then
    _G.StaticPopupDialogs["SFUI_SYNC_PAIR_CONFIRM"] = {
        text =
        "sfui sync: |cff00ffff%s|r%s wants to link accounts and sync character data with you.\n\ndo you want to accept this pairing request?",
        button1 = "accept & link",
        button2 = "decline",
        OnAccept = function(self, reqData)
            local req = reqData or pendingIncomingPairReq
            pendingIncomingPairReq = nil
            accept_incoming_pair_request(req)
        end,
        OnCancel = function(self, reqData)
            local req = reqData or pendingIncomingPairReq
            pendingIncomingPairReq = nil
            if req and req.sender and sfui.common and sfui.common.print then
                sfui.common.print("sync: declined pairing request from |cff00ffff" ..
                    string_lower(tostring(req.sender)) .. "|r.")
            end
        end,
        timeout = 60,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

-- ── Incoming Message Dispatcher ───────────────────────────────────────────────
local function on_local_quests_updated(...)
    if I.on_local_quests_updated then
        return I.on_local_quests_updated(...)
    end
end
local function notify_peer_quest_completed(...)
    if I.notify_peer_quest_completed then
        return I.notify_peer_quest_completed(...)
    end
end
local lastPeerQuestWant = {}
local lastPeerQuestWantSig = {}

local function invalidate_content_counts()
    countsState.dirty = true
end

local function has_active_quest_sync_target()
    if get_active_group_channel(false) ~= nil then
        return true
    end
    local s = sync.GetSettings()
    if not s.enabled or type(s.peers) ~= "table" or not next(s.peers) then
        return false
    end
    local now = (GetTime and GetTime()) or 0
    local live = build_live_online_map()
    for _, peer in pairs(s.peers) do
        if type(peer) == "table" and peer.trusted and peer.name and not is_self_character(peer.name) then
            local disp = sync.GetPeerDisplayName(peer)
            local lower = string_lower(disp)
            local first = first_token_lower(lower)
            if (live[lower] or (first and live[first])) and not is_peer_marked_offline(disp, peer, nil, now) then
                return true
            end
        end
    end
    return false
end

local function request_peer_quests_throttled(peerName, guid, channel, bnetIDAccount, activeOnly, remoteSig)
    if type(guid) ~= "string" or guid == "" then return false end
    local throttleKey = guid .. (activeOnly and ":a" or ":f")
    local now = (GetTime and GetTime()) or 0
    local lastWant = lastPeerQuestWant[throttleKey]
    local sameSig = (remoteSig ~= nil and lastPeerQuestWantSig[throttleKey] == remoteSig)
    local cooldown = sameSig and 30.0 or 4.0
    if lastWant and (now - lastWant) < cooldown then
        return false
    end
    lastPeerQuestWant[throttleKey] = now
    lastPeerQuestWantSig[throttleKey] = remoteSig
    local wantPayload = activeOnly and { activeQuests = { guid } } or { quests = { guid } }
    return send_to_peer(peerName, "WANT", wantPayload, channel, bnetIDAccount)
end

local function send_quest_digest_to_group()
    local ch = get_active_group_channel(false)
    if not ch or not (merge and merge.BuildQuestDigestPayload) then return false end
    local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
        or (UnitGUID and UnitGUID("player"))
    if not myGUID or issecretvalue(myGUID) then return false end
    local digest = merge.BuildQuestDigestPayload(myGUID)
    if not digest then return false end
    return codec.SendMessage(PREFIX, "QUEST_DIGEST", digest, ch)
end

local function on_decoded_message(sender, msgType, data, channel, bnetIDAccount)
    if not sender or is_self_character(sender) then return end
    local s = sync.GetSettings()
    if not s.enabled then return end

    if msgType == "GOODBYE" then
        sync.MarkPeerOffline(sender)
        if sfui.events and sfui.events.SendMessage then
            sfui.events.SendMessage("SFUI_SYNC_STATUS_UPDATED", "OFFLINE")
        end
        return
    end

    local now = (GetServerTime and GetServerTime()) or time()
    local peer = sync.FindPeer(sender)

    -- Handle pairing handshake (PAIR_REQ / PAIR_ACK)
    if msgType == "PAIR_REQ" and type(data) == "table" then
        if peer and peer.trusted then
            accept_incoming_pair_request({
                sender        = sender,
                data          = data,
                channel       = channel,
                bnetIDAccount = bnetIDAccount,
            })
            return
        end

        local myPass = s.passcode or ""
        local inPass = data.passcode or ""
        if myPass ~= "" and inPass ~= myPass then
            sfui.common.print("sync: ignored pair request from |cff00ffff" .. sender:lower() .. "|r (passcode mismatch).")
            return
        end

        local req = {
            sender        = sender,
            data          = data,
            channel       = channel,
            bnetIDAccount = bnetIDAccount,
        }
        pendingIncomingPairReq = req
        local labelTag = (data.accountLabel and data.accountLabel ~= "")
            and (" |cff888888[" .. string_lower(tostring(data.accountLabel)) .. "]|r")
            or ""
        if _G.StaticPopup_Show then
            local dlg = _G.StaticPopup_Show("SFUI_SYNC_PAIR_CONFIRM", string_lower(tostring(sender)), labelTag)
            if dlg then
                dlg.data = req
            end
        end
        return
    elseif msgType == "PAIR_ACK" and type(data) == "table" then
        if not (peer and peer.trusted) and not is_pending_outgoing_pair(sender) then
            return
        end
        sync.MarkPeerOnline(sender, data.accountID)
        peer = sync.AddOrUpdatePeer(sender, {
            accountID    = data.accountID,
            accountLabel = data.accountLabel,
            lastSeen     = now,
            lastSync     = now,
        })
        local imported = sync.ImportPeerRoster(data.roster, data.accountLabel, data.accountID, sender)
        sync_machine_store()
        if data.manifest then
            handle_manifest_from_peer(sender, peer, data.manifest, channel, bnetIDAccount)
        end
        sfui.common.print(string_format("sync: pairing confirmed by |cff00ffff%s|r (%d character(s) linked).",
            sender:lower(), imported + 1))
        if sfui.events and sfui.events.SendMessage then
            sfui.events.SendMessage("SFUI_SYNC_STATUS_UPDATED")
        end
        return
    end

    if not peer or not peer.trusted then
        return
    end

    sync.MarkPeerOnline(sender, peer.accountID)
    peer.lastSeen = now
    sync.stats.lastSyncTime = now
    sync.stats.lastPeer = sender

    local statusTag = "PACKET"
    if msgType == "HELLO" then
        handle_manifest_from_peer(sender, peer, data, channel, bnetIDAccount)
    elseif msgType == "WANT" then
        handle_want_from_peer(sender, data, channel, bnetIDAccount)
    elseif msgType == "DATA_ALT" and s.syncAlts and type(data) == "table" then
        if merge.MergeAlt(data.guid, data.data, peer.accountLabel, peer.accountID) then
            peer.lastSync = now
            invalidate_content_counts()
            if data.data and data.data.name then
                sync.ImportPeerRoster({
                    {
                        guid         = data.guid,
                        name         = data.data.name,
                        surname      = data.data.surname,
                        realm        = data.data.realm,
                        class        = data.data.class,
                        level        = data.data.level,
                        accountID    = data.data.accountID or peer.accountID,
                        accountLabel = data.data.accountLabel or peer.accountLabel,
                    }
                }, peer.accountLabel, peer.accountID, sender)
            end
        end
    elseif msgType == "DATA_QUESTS" and s.syncQuests and type(data) == "table" then
        local merged, localCompChanged = merge.MergeQuests(data.guid, data)
        if merged then
            peer.lastSync = now
            invalidate_content_counts()
            if type(data.guid) == "string" and data.guid ~= "" then
                lastPeerQuestRx[data.guid] = (GetTime and GetTime()) or 0
            end
            if localCompChanged and on_local_quests_updated then
                on_local_quests_updated("PEER_QUEST_SYNC")
            end
        end
    elseif msgType == "DATA_ACTIVE_QUESTS" and s.syncQuests and type(data) == "table" then
        if merge.MergeActiveQuests then
            local merged, localCompChanged = merge.MergeActiveQuests(data.guid, data)
            if merged then
                peer.lastSync = now
                invalidate_content_counts()
                if type(data.guid) == "string" and data.guid ~= "" then
                    lastPeerQuestRx[data.guid] = (GetTime and GetTime()) or 0
                end
                if localCompChanged and on_local_quests_updated then
                    on_local_quests_updated("PEER_QUEST_SYNC")
                end
            end
        end
    elseif msgType == "DELTA_QUEST_PROG" and s.syncQuests and type(data) == "table" then
        if merge.MergeQuestProgDelta then
            local merged, missingDetails, localCompChanged, completedEvents = merge.MergeQuestProgDelta(data)
            if merged then
                peer.lastSync = now
                if type(data.g) == "string" and data.g ~= "" then
                    lastPeerQuestRx[data.g] = (GetTime and GetTime()) or 0
                end
                if completedEvents and notify_peer_quest_completed then
                    notify_peer_quest_completed(sender, data.g, completedEvents)
                end
                if missingDetails and type(data.g) == "string" and data.g ~= "" then
                    request_peer_quests_throttled(sender, data.g, channel, bnetIDAccount, true)
                end
                if localCompChanged and on_local_quests_updated then
                    on_local_quests_updated("PEER_QUEST_SYNC")
                end
            end
        end
    elseif msgType == "QUEST_DIGEST" and s.syncQuests and type(data) == "table" and type(data.g) == "string" and data.g ~= "" then
        statusTag = nil
        local myGUID = (sfui.alts and sfui.alts.GetCurrentCharacterGUID and sfui.alts.GetCurrentCharacterGUID())
            or (UnitGUID and UnitGUID("player"))
        if data.g ~= myGUID then
            peer.lastSync = now
            local locAlt = SfuiDB and SfuiDB.alts and SfuiDB.alts[data.g]
            local hasPartial = false
            if type(locAlt) == "table" and type(locAlt.activeQuests) == "table" then
                for _, qv in pairs(locAlt.activeQuests) do
                    if type(qv) == "table" and qv._partial == 1 then
                        hasPartial = true
                        break
                    end
                end
            end
            local locRev = (type(locAlt) == "table" and tonumber(locAlt.questsRev)) or 0
            local rRev = tonumber(data.r) or 0
            local rHash = tonumber(data.h)
            local locHash = (locAlt and merge.ComputeActiveQuestsDigest) and merge.ComputeActiveQuestsDigest(locAlt) or
                nil
            local locCC = (locAlt and merge.CountCompletedQuests) and merge.CountCompletedQuests(locAlt) or nil
            local rCC = tonumber(data.cc)
            local remoteSig = tostring(rRev) .. ":" .. tostring(rHash or 0) .. ":" .. tostring(rCC or 0)
            if not locAlt or (rCC ~= nil and locCC ~= nil and rCC > locCC) then
                request_peer_quests_throttled(sender, data.g, channel, bnetIDAccount, false, remoteSig)
            elseif hasPartial or rRev > locRev or (rHash ~= nil and locHash ~= nil and rHash ~= locHash) then
                request_peer_quests_throttled(sender, data.g, channel, bnetIDAccount, true, remoteSig)
            end
        end
    elseif msgType == "DATA_DJ_WISHLIST" and s.syncQuests and type(data) == "table" then
        if merge.MergeDJWishlist(data) then
            peer.lastSync = now
        end
    elseif msgType == "DELTA_WAYPOINT" and s.syncWaypoints and type(data) == "table" then
        local mapID = tonumber(data.m)
        local x = tonumber(data.x)
        local y = tonumber(data.y)
        local title = data.t
        if mapID and x and y then
            peer.lastSync = now
            if sfui.map and sfui.map.SetUserWaypoint then
                sfui.map.SetUserWaypoint(mapID, x, y, nil, true)
            end
            if _G.TomTom and _G.TomTom.AddWaypoint then
                pcall(_G.TomTom.AddWaypoint, _G.TomTom, mapID, x, y, {
                    title      = title or "synced waypoint",
                    persistent = false,
                    minimap    = true,
                    world      = true,
                })
            end
        end
    elseif msgType == "DATA_RECIPES" and s.syncRecipes and type(data) == "table" then
        if merge.MergeCharRecipes(data.realm, data.guid, data.items) > 0 then
            peer.lastSync = now
            invalidate_content_counts()
            statusTag = "RECIPES"
        end
    elseif msgType == "DELTA_RECIPE" and s.syncRecipes and type(data) == "table" then
        if merge.MergeSingleRecipe(data.id, data.r, data.g, data.k) then
            peer.lastSync = now
            invalidate_content_counts()
            statusTag = "RECIPES"
        end
    elseif msgType == "DATA_CONTACTS" and s.syncContacts and type(data) == "table" then
        if merge.MergeContacts(data) > 0 then
            peer.lastSync = now
            invalidate_content_counts()
        end
    elseif msgType == "DELTA_CONTACT" and s.syncContacts and type(data) == "table" then
        if merge.MergeContactDelta and merge.MergeContactDelta(data) > 0 then
            peer.lastSync = now
            invalidate_content_counts()
        end
    elseif msgType == "DATA_FISHING" and s.syncFishing and type(data) == "table" then
        if merge.MergeFishingChar(data.guid, data.data, peer.accountLabel, peer.accountID) then
            peer.lastSync = now
            invalidate_content_counts()
            sync_machine_store()
            statusTag = "FISHING"
        end
    elseif msgType == "DELTA_FISHING_CATCH" and s.syncFishing and type(data) == "table" then
        if merge.MergeFishingCatchDelta and merge.MergeFishingCatchDelta(data, peer.accountLabel, peer.accountID) then
            peer.lastSync = now
            invalidate_content_counts()
            sync_machine_store()
            statusTag = "FISHING"
        end
    elseif msgType == "DATA_MAIL" and s.syncMail and type(data) == "table" then
        if merge.MergeMail(data) then
            peer.lastSync = now
        end
    elseif msgType == "DATA_RARES_KILLED" and s.syncRares ~= false and type(data) == "table" then
        if merge.MergeRaresKilled and merge.MergeRaresKilled(data) then
            peer.lastSync = now
            sync_machine_store()
            statusTag = "RARES"
        end
    elseif msgType == "DELTA_RARE_KILL" and s.syncRares ~= false and type(data) == "table" then
        if merge.MergeRareKillDelta and merge.MergeRareKillDelta(data) then
            peer.lastSync = now
            sync_machine_store()
            statusTag = "RARES"
        end
    elseif msgType == "DELTA_SYNC_SETTINGS" and type(data) == "table" then
        if sync.ApplySharedSettings(data, sender, false) then
            peer.lastSync = now
        end
    elseif msgType == "DATA_LAYOUT_PROFILE" and type(data) == "table" and type(data.payload) == "string" then
        if sfui.movers and sfui.movers.ImportProfileString then
            local ok, importedName = sfui.movers.ImportProfileString(data.payload, data.name, true, true)
            if ok then
                peer.lastSync = now
                if sfui.common and sfui.common.print then
                    sfui.common.print(string_format("sync: applied layout profile '%s' from |cff00ffff%s|r.",
                        tostring(importedName or data.name or "default"):lower(), string_lower(tostring(sender))))
                end
            end
        end
    elseif msgType == "CMD_RELOAD" then
        sync_machine_store()
        if _G.InCombatLockdown and _G.InCombatLockdown() then
            if sfui.common and sfui.common.print then
                sfui.common.print("sync: reload request from |cff00ffff" ..
                    string_lower(tostring(sender)) .. "|r deferred until combat ends.")
            end
            sync._pendingRemoteReload = tostring(sender or "peer")
            schedule_combat_flush(sfui.safety and sfui.safety.OOC_P1)
        else
            execute_local_reload(true, sender)
        end
    elseif sync.multibox and sync.multibox.HandleSyncMessage then
        sync.multibox.HandleSyncMessage(sender, msgType, data)
    end

    if statusTag and sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_SYNC_STATUS_UPDATED", statusTag)
    end
end

-- ── Offline Whisper Error Filter (`ERR_CHAT_PLAYER_NOT_FOUND_S`) ──────────────
local errPlayerNotFoundPattern = nil
local FALLBACK_NOT_FOUND_PATTERN = "^No player named ['\"](.+)['\"] is currently playing%.?$"
local function get_not_found_pattern()
    if errPlayerNotFoundPattern then return errPlayerNotFoundPattern end
    local fmt = _G.ERR_CHAT_PLAYER_NOT_FOUND_S or 'No player named "%s" is currently playing.'
    local escaped = fmt:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    escaped = escaped:gsub("%%%%1%%%$s", "(.+)"):gsub("%%%%s", "(.+)")
    errPlayerNotFoundPattern = "^" .. escaped .. "$"
    return errPlayerNotFoundPattern
end

if AddMessageEventFilter then
    AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, msg)
        if issecretvalue and issecretvalue(msg) then return false end
        if type(msg) ~= "string" then return false end
        local failedName = string_match(msg, get_not_found_pattern()) or string_match(msg, FALLBACK_NOT_FOUND_PATTERN)
        if not failedName then return false end
        failedName = failedName:match("^%s*(.-)%s*$")
        if failedName == "" then return false end
        local recentTarget = codec and codec.WasRecentlyWhispered and codec.WasRecentlyWhispered(failedName, 15)
        local recentPeer = sync.FindPeer(failedName) ~= nil and codec and codec.HadRecentWhisper and
            codec.HadRecentWhisper(15)
        if recentTarget or recentPeer then
            sync.MarkPeerOffline(failedName)
            return true
        end
        return false
    end)
end


I.SHARED_KEY_LOOKUP             = SHARED_KEY_LOOKUP
I.get_active_group_channel      = get_active_group_channel
I.invalidate_content_counts     = invalidate_content_counts
I.has_active_quest_sync_target  = has_active_quest_sync_target
I.send_quest_digest_to_group    = send_quest_digest_to_group
I.request_peer_quests_throttled = request_peer_quests_throttled
I.schedule_combat_flush         = schedule_combat_flush
I.execute_local_reload          = execute_local_reload
I.on_decoded_message            = on_decoded_message
