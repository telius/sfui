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
sync.stats                  = sync.stats or {
    packetsSent     = 0,
    packetsReceived = 0,
    bytesSent       = 0,
    bytesReceived   = 0,
    lastSyncTime    = 0,
    lastPeer        = nil,
}

-- Session-scoped online/offline state for peer characters (keyed by lowercase short name)
local ONLINE_PEER_TTL       = 120 -- expire passive session online state if no packet or live social/group presence
local OFFLINE_COOLDOWN      = 60  -- keep failed whisper targets suppressed even if BNet/Friends lags on logout
local onlinePeers           = {}
local offlinePeers          = {}
local knownOfflineFriends   = {}
local bnetFriendCharByID    = {}
local lastPartyPeerKeys     = {}
local lastBroadcastAltSig   = {}
local contactsSyncState     = {
    pendingDeltas = {},
    deltaCount    = 0,
    needsFull     = false,
}
local rosterSyncState       = {
    lastPartyGUIDs     = {},
    curPartyGUIDs      = {},
    lastGroupHelloTime = 0,
    lastGroupChannel   = nil,
    pendingNewMember   = false,
    pendingNewSynced   = false,
}

local DEFAULT_SETTINGS      = {
    enabled            = true,
    accountLabel       = "",
    passcode           = "",
    accountID          = "",
    syncAlts           = true,
    syncQuests         = true,
    syncWaypoints      = true,
    syncRecipes        = true,
    syncContacts       = true,
    syncFishing        = true,
    syncMail           = true,
    syncRares          = true,
    mbAutoFollow       = true,
    mbAutoInvite       = true,
    mbAutoQuest        = true,
    mbAutoQuestReward  = false,
    mbAutoTaxi         = true,
    mbAutoTrade        = true,
    mbCorpseAlert      = true,
    mbShowHud          = true,
    mbFollowerPassLoot = false,
    useParty           = true,
    useWhisper         = true,
    useGuild           = false,
    useBNet            = true,
    autoSyncOnLogin    = true,
    peers              = {},
}

if sfui.db and sfui.db.RegisterDefaults then
    sfui.db.RegisterDefaults("sync", DEFAULT_SETTINGS)
end

-- ── Settings & Peer Storage ───────────────────────────────────────────────────
local sanitize_and_merge_peers_table

function sync.GetSettings()
    SfuiDB = SfuiDB or {}
    if type(SfuiDB.sync) ~= "table" then
        SfuiDB.sync = {}
    end
    local s = SfuiDB.sync
    if s.enabled == nil then s.enabled = true end
    if s.accountLabel == nil then s.accountLabel = "" end
    if s.passcode == nil then s.passcode = "" end
    if not s.accountID or s.accountID == "" then
        local now = (GetServerTime and GetServerTime()) or time()
        s.accountID = string_format("acct-%x-%04x", now, math_random(1, 65535))
    end

    -- Content module toggles
    if s.syncAlts == nil then s.syncAlts = true end
    if s.syncQuests == nil then s.syncQuests = true end
    if s.syncWaypoints == nil then s.syncWaypoints = true end
    if s.syncRecipes == nil then s.syncRecipes = true end
    if s.syncContacts == nil then s.syncContacts = true end
    if s.syncFishing == nil then s.syncFishing = true end
    if s.syncMail == nil then s.syncMail = true end
    if s.syncRares == nil then s.syncRares = true end

    -- Multibox & levelling helper toggles
    if s.mbAutoFollow == nil then s.mbAutoFollow = true end
    if s.mbAutoInvite == nil then s.mbAutoInvite = true end
    if s.mbAutoQuest == nil then s.mbAutoQuest = true end
    if s.mbAutoQuestReward == nil then s.mbAutoQuestReward = false end
    if s.mbAutoTaxi == nil then s.mbAutoTaxi = true end
    if s.mbAutoTrade == nil then s.mbAutoTrade = true end
    if s.mbCorpseAlert == nil then s.mbCorpseAlert = true end
    if s.mbShowHud == nil then s.mbShowHud = true end
    if s.mbFollowerPassLoot == nil then s.mbFollowerPassLoot = false end

    -- Transport channel toggles
    if s.useParty == nil then s.useParty = true end
    if s.useWhisper == nil then s.useWhisper = true end
    if s.useGuild == nil then s.useGuild = false end
    if s.useBNet == nil then s.useBNet = true end
    if s.autoSyncOnLogin == nil then s.autoSyncOnLogin = true end
    if s.settingsRev == nil then s.settingsRev = 0 end

    if type(s.peers) ~= "table" then
        s.peers = {}
    end

    -- Retroactively group any legacy un-grouped peers so offline alts are never whispered individually
    if not s._peersAccountGrouped then
        s._peersAccountGrouped = true
        local maxSeenKey = nil
        local maxSeenTime = -1
        for k, p in pairs(s.peers) do
            if type(p) == "table" then
                if not p.accountID or p.accountID == "" then
                    p.accountID = (p.accountLabel and p.accountLabel ~= "") and
                        ("label:" .. string_lower(p.accountLabel)) or "peer-acct-default"
                end
                local ls = tonumber(p.lastSync) or tonumber(p.lastSeen) or 0
                if ls > maxSeenTime then
                    maxSeenTime = ls
                    maxSeenKey = k
                end
            end
        end
        -- Clear synthetic bulk timestamps on non-active alts from prior roster import
        for k, p in pairs(s.peers) do
            if type(p) == "table" and k ~= maxSeenKey and not p.lastSync then
                p.lastSeen = 0
            end
        end
    end

    if not sync._peersSanitized and sanitize_and_merge_peers_table then
        sync._peersSanitized = true
        sanitize_and_merge_peers_table(s.peers)
    end

    return s
end

local cachedCurrentRealm = nil
local function get_current_realm()
    if cachedCurrentRealm and cachedCurrentRealm ~= "" then
        return cachedCurrentRealm
    end
    local r = (GetRealmName and GetRealmName()) or ""
    r = r:gsub("%s+", "")
    if r ~= "" then
        cachedCurrentRealm = r
    end
    return r
end

local function is_forever_realm_token(s)
    if type(s) ~= "string" or s == "" then return false end
    if sfui.alts and sfui.alts.IsServerRealmName and sfui.alts.IsServerRealmName(s) then
        return true
    end
    local norm = sfui.safety.normalize_realm(s)
    if norm == "" then return false end
    if norm:find("^camwow") or norm:find("realm") or norm:find("%d") then
        return true
    end
    local cur = string_lower(get_current_realm())
    if cur ~= "" and norm == cur then return true end
    if norm == "forever" or norm == "camelot" or norm == "global" then
        return true
    end
    return false
end

local function resolve_forever_name(rawName, rawSurname, guid)
    if type(rawName) ~= "string" then return nil end
    local trimmed = rawName:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed == "" then return nil end

    if sfui.isRetail then
        return trimmed
    end

    local surname = (type(rawSurname) == "string" and rawSurname ~= "") and rawSurname:gsub("^%s+", ""):gsub("%s+$", "") or
        nil
    if surname and surname:find("-", 1, true) then
        local sLeft, sRight = string_match(surname, "^([^%-]+)%-(.+)$")
        if sLeft and sLeft ~= "" and (not sRight or is_forever_realm_token(sRight)) then
            surname = sLeft:gsub("^%s+", ""):gsub("%s+$", "")
        end
    end
    if surname and (surname == "" or is_forever_realm_token(surname)) then
        surname = nil
    end

    -- Strip any accidental "-Realm" suffix on Forever
    local base, suffix = string_match(trimmed, "^(.+)%-([^%-]+)$")
    if base and suffix then
        trimmed = base:gsub("^%s+", ""):gsub("%s+$", "")
        local cleanSuffix = suffix:gsub("^%s+", ""):gsub("%s+$", "")
        if not surname and cleanSuffix ~= "" and not is_forever_realm_token(cleanSuffix) then
            surname = cleanSuffix
        end
    end

    -- Check alt record by GUID if available
    if guid and SfuiDB and type(SfuiDB.alts) == "table" and type(SfuiDB.alts[guid]) == "table" then
        local alt = SfuiDB.alts[guid]
        if sfui.alts and sfui.alts.GetDisplayName then
            local disp = sfui.alts.GetDisplayName(alt, guid)
            if disp and disp ~= "" and disp ~= "Unknown" then
                local dClean = disp:match("^([^%-]+)") or disp
                dClean = dClean:gsub("^%s+", ""):gsub("%s+$", "")
                if dClean:find(" ", 1, true) or not trimmed:find(" ", 1, true) then
                    trimmed = dClean
                end
            end
        end
        if not surname and alt.surname and alt.surname ~= "" and not is_forever_realm_token(alt.surname) then
            surname = alt.surname
        end
    end

    if not trimmed:find(" ", 1, true) then
        if surname and surname ~= "" and string_lower(surname) ~= string_lower(trimmed) then
            trimmed = trimmed .. " " .. surname
        elseif guid and _G.UnitNameFromGUID then
            local gFirst, gSecond = _G.UnitNameFromGUID(guid)
            if gSecond and gSecond ~= "" and not is_forever_realm_token(gSecond) and string_lower(gSecond) ~= string_lower(trimmed) then
                trimmed = trimmed .. " " .. gSecond
            elseif gFirst and gFirst:find(" ", 1, true) then
                trimmed = gFirst
            end
        end
    end

    return trimmed
end

local function normalize_peer_key(nameOrFull, defaultRealm)
    if type(nameOrFull) ~= "string" then return nil, nil, nil end
    local trimmed = nameOrFull:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed == "" then return nil, nil, nil end

    local shortName, realm
    if not sfui.isRetail then
        local curRealm = get_current_realm()
        shortName = resolve_forever_name(trimmed, nil, nil)
        if not shortName or shortName == "" then return nil, nil, nil end
        realm = curRealm ~= "" and curRealm or (defaultRealm or "")
        local key = string_lower(shortName)
        return key, shortName, realm
    else
        shortName, realm = string_match(trimmed, "^([^%-]+)%-(.+)$")
        if not shortName then
            shortName = trimmed
            realm = defaultRealm or get_current_realm()
        else
            realm = realm:gsub("%s+", "")
        end
        local key = string_lower(shortName) .. "-" .. string_lower(realm or "")
        return key, shortName, realm
    end
end

local function merge_peer_into(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then return end
    if src.name and src.name ~= "" then
        local dstHasSpace = type(dst.name) == "string" and dst.name:find(" ", 1, true) ~= nil
        local srcHasSpace = type(src.name) == "string" and src.name:find(" ", 1, true) ~= nil
        if not dst.name or dst.name == "" or (srcHasSpace and not dstHasSpace) then
            dst.name = src.name
        end
    end
    if src.surname and src.surname ~= "" and (not dst.surname or dst.surname == "") then
        dst.surname = src.surname
    end
    if src.guid and src.guid ~= "" then
        if not dst.guid or dst.guid == "" then
            dst.guid = src.guid
        elseif SfuiDB and type(SfuiDB.alts) == "table" and SfuiDB.alts[src.guid] and not SfuiDB.alts[dst.guid] then
            dst.guid = src.guid
        end
    end
    if src.class and src.class ~= "" and (not dst.class or dst.class == "") then
        dst.class = src.class
    end
    local srcLvl = tonumber(src.level) or 0
    local dstLvl = tonumber(dst.level) or 0
    if srcLvl > dstLvl then
        dst.level = srcLvl
    end
    if src.accountID and src.accountID ~= "" and src.accountID ~= "peer-acct-default" then
        if not dst.accountID or dst.accountID == "" or dst.accountID == "peer-acct-default" then
            dst.accountID = src.accountID
        end
    end
    if src.accountLabel and src.accountLabel ~= "" and (not dst.accountLabel or dst.accountLabel == "") then
        dst.accountLabel = src.accountLabel
    end
    local srcSeen = tonumber(src.lastSeen) or 0
    local dstSeen = tonumber(dst.lastSeen) or 0
    if srcSeen > dstSeen then
        dst.lastSeen = srcSeen
    end
    local srcSync = tonumber(src.lastSync) or 0
    local dstSync = tonumber(dst.lastSync) or 0
    if srcSync > dstSync then
        dst.lastSync = srcSync
    end
    if src.trusted then
        dst.trusted = true
    end
end

local function peers_match_forever(a, b)
    if a.guid and b.guid and a.guid ~= "" and a.guid == b.guid then
        return true
    end
    local na = string_lower(a.name or "")
    local nb = string_lower(b.name or "")
    if na == "" or nb == "" then return false end
    if na == nb then return true end

    local fa = string_match(na, "^(%S+)") or na
    local fb = string_match(nb, "^(%S+)") or nb
    if fa == fb and (na == fa or nb == fb) then
        local la = string_lower(a.accountLabel or "")
        local lb = string_lower(b.accountLabel or "")
        local ida = a.accountID or ""
        local idb = b.accountID or ""
        if (la ~= "" and la == lb)
            or (ida ~= "" and ida ~= "peer-acct-default" and ida == idb)
            or (la == "" or lb == "") then
            return true
        end
    end
    return false
end

sanitize_and_merge_peers_table = function(peersTbl)
    if sfui.isRetail or type(peersTbl) ~= "table" then return end
    local items = {}
    for _, p in pairs(peersTbl) do
        if type(p) == "table" and type(p.name) == "string" and p.name ~= "" then
            p.name = resolve_forever_name(p.name, p.surname, p.guid) or p.name
            if (not p.guid or p.guid == "") and SfuiDB and type(SfuiDB.alts) == "table" then
                local pLower = string_lower(p.name)
                local pFirst = string_match(pLower, "^(%S+)") or pLower
                local matchedGuid, matchedAlt = nil, nil
                local matchCount = 0
                for g, alt in pairs(SfuiDB.alts) do
                    local sameRuleset = not (sfui.alts and sfui.alts.IsSameRuleset) or sfui.alts.IsSameRuleset(alt, g)
                    if type(alt) == "table" and alt.name and sameRuleset then
                        local disp = (sfui.alts and sfui.alts.GetDisplayName and sfui.alts.GetDisplayName(alt, g)) or
                            alt.name
                        local dLower = string_lower(disp)
                        local aFirst = string_lower(string_match(alt.name, "^([^%-]+)") or alt.name)
                        if dLower == pLower then
                            matchedGuid, matchedAlt = g, alt
                            matchCount = 1
                            break
                        elseif aFirst == pFirst then
                            local sameLabel = (p.accountLabel and p.accountLabel ~= "" and alt.accountLabel and string_lower(p.accountLabel) == string_lower(alt.accountLabel))
                            local sameAcct = (p.accountID and p.accountID ~= "" and p.accountID ~= "peer-acct-default" and alt.accountID == p.accountID)
                            if sameLabel or sameAcct then
                                matchedGuid, matchedAlt = g, alt
                                matchCount = matchCount + 1
                            end
                        end
                    end
                end
                if matchCount == 1 and matchedGuid and matchedAlt then
                    p.guid = matchedGuid
                    p.class = p.class or matchedAlt.class
                    p.level = p.level or matchedAlt.level
                    p.name = resolve_forever_name(p.name, matchedAlt.surname, matchedGuid) or p.name
                end
            end
            items[#items + 1] = p
        end
    end

    wipe(peersTbl)
    local merged = {}
    for _, p in ipairs(items) do
        local target = nil
        for _, m in ipairs(merged) do
            if peers_match_forever(m, p) then
                target = m
                break
            end
        end
        if target then
            merge_peer_into(target, p)
        else
            merged[#merged + 1] = p
        end
    end

    local curRealm = get_current_realm()
    for _, m in ipairs(merged) do
        m.name = resolve_forever_name(m.name, m.surname, m.guid) or m.name
        if curRealm ~= "" then
            m.realm = curRealm
        end
        if m.guid and m.name and m.name:find(" ", 1, true) and SfuiDB and type(SfuiDB.alts) == "table" and type(SfuiDB.alts[m.guid]) == "table" then
            local alt = SfuiDB.alts[m.guid]
            local _, sPart = string_match(m.name, "^(%S+)%s+(.+)$")
            if sPart and sPart ~= "" and not is_forever_realm_token(sPart) and (not alt.surname or alt.surname == "") then
                alt.surname = sPart
            end
        end
        local key = normalize_peer_key(m.name, m.realm)
        if key then
            peersTbl[key] = m
        end
    end
end

function sync.SanitizePeers()
    if SfuiDB and type(SfuiDB.sync) == "table" and type(SfuiDB.sync.peers) == "table" then
        sanitize_and_merge_peers_table(SfuiDB.sync.peers)
    end
    local bcs = _G.Blizzard_Console_SavedVars
    if type(bcs) == "table" and type(bcs.sfui_sync) == "table" and type(bcs.sfui_sync.peers) == "table" then
        sanitize_and_merge_peers_table(bcs.sfui_sync.peers)
    end
end

function sync.GetPeerDisplayName(peer)
    if type(peer) ~= "table" then return "unknown" end
    if not sfui.isRetail then
        local resolved = resolve_forever_name(peer.name or "", peer.surname, peer.guid)
        if resolved and resolved ~= "" then
            peer.name = resolved
            return resolved
        end
    end
    return peer.name or "unknown"
end

-- Returns the full player name for a unit token.
-- On Forever/Camelot (`not sfui.isRetail`), resolves the full "First Last" character name with no realm suffix.
function sync.FullName(unit)
    unit = unit or "player"
    local cSecrets = _G.C_Secrets
    if unit ~= "player" and cSecrets and cSecrets.ShouldUnitIdentityBeSecret and cSecrets.ShouldUnitIdentityBeSecret(unit) then
        return nil
    end
    local issecret = (sfui.common and sfui.common.issecretvalue) or _G.issecretvalue
    local isSelf = (unit == "player")
        or (not (cSecrets and cSecrets.ShouldUnitComparisonBeSecret and cSecrets.ShouldUnitComparisonBeSecret(unit, "player"))
            and _G.UnitIsUnit and _G.UnitIsUnit(unit, "player"))
    if not sfui.isRetail then
        if isSelf and sfui.common and sfui.common.get_player_display_name then
            local pName = sfui.common.get_player_display_name()
            if pName and not (issecret and issecret(pName)) and pName ~= "" and pName ~= "Unknown" and pName ~= _G.UNKNOWNOBJECT then
                local pGuid = UnitGUID and UnitGUID("player")
                if issecret and issecret(pGuid) then pGuid = nil end
                return resolve_forever_name(pName, nil, pGuid) or pName
            end
        end
        local uFirst, uSecond
        if UnitName then
            uFirst, uSecond = UnitName(unit)
        end
        if issecret then
            if issecret(uFirst) then uFirst = nil end
            if issecret(uSecond) then uSecond = nil end
        end
        if uFirst and uFirst ~= "" and uFirst ~= _G.UNKNOWNOBJECT then
            local g = UnitGUID and UnitGUID(unit)
            if issecret and issecret(g) then g = nil end
            return resolve_forever_name(uFirst, uSecond, g) or uFirst
        end
    end
    local GetUnitName = _G.GetUnitName
    local n = (GetUnitName and GetUnitName(unit, true)) or (UnitName and UnitName(unit))
    if not n or (issecret and issecret(n)) or n == "" or n == _G.UNKNOWNOBJECT then return nil end
    return n
end

function sync.CommandName(nameOrFull)
    if type(nameOrFull) ~= "string" or nameOrFull == "" then return "" end
    local _, shortName, realm = normalize_peer_key(nameOrFull)
    if not shortName then return nameOrFull end
    if not sfui.isRetail then
        return shortName
    end
    local curRealm = get_current_realm()
    if not realm or realm == "" or string_lower(realm) == string_lower(curRealm) then
        return shortName
    end
    return shortName .. "-" .. realm
end

local bnetWhisperTargets = {}

local function is_same_wow_project(gameInfo)
    if not (gameInfo and gameInfo.isOnline and gameInfo.clientProgram == "WoW") then
        return false
    end
    if gameInfo.isInCurrentRegion == false then
        return false
    end
    local curProject = _G.WOW_PROJECT_ID
    if curProject and gameInfo.wowProjectID and gameInfo.wowProjectID ~= curProject then
        return false
    end
    return true
end

local function is_bnet_friend_whisperable(gameInfo)
    if not (gameInfo and type(gameInfo.characterName) == "string" and gameInfo.characterName ~= "") then
        return false
    end
    if not sfui.isRetail then
        if gameInfo.factionName and gameInfo.factionName ~= "" and _G.UnitFactionGroup then
            local myFaction = _G.UnitFactionGroup("player")
            if myFaction and myFaction ~= "" and string_lower(gameInfo.factionName) ~= string_lower(myFaction) then
                return false
            end
        end
        if gameInfo.hasRealmInfo == false then
            return false
        end
        if C_BattleNet and C_BattleNet.IsGameAccountOnSameRealm
            and type(gameInfo.gameAccountID) == "number"
            and not (issecretvalue and issecretvalue(gameInfo.gameAccountID)) then
            if not C_BattleNet.IsGameAccountOnSameRealm(gameInfo.gameAccountID) then
                return false
            end
        elseif gameInfo.realmID and gameInfo.realmID > 0 and _G.GetRealmID then
            local myRealmID = _G.GetRealmID()
            if myRealmID and myRealmID > 0 and gameInfo.realmID ~= myRealmID then
                return false
            end
        end
    end
    return true
end

local function cache_bnet_title_whisper(friendIndex, charName, knownBnetID)
    if not charName or charName == "" then return end
    if not (C_BattleNet and C_BattleNet.GetDefaultTitleWhisperTarget) then
        return
    end
    local bnetID = knownBnetID
    if not bnetID and C_BattleNet.GetFriendAccountInfo then
        local acct = C_BattleNet.GetFriendAccountInfo(friendIndex)
        bnetID = acct and acct.bnetAccountID
    end
    if not bnetID then return end
    local wt = C_BattleNet.GetDefaultTitleWhisperTarget(bnetID)
    if wt and not (issecretvalue and issecretvalue(wt)) and wt ~= "" then
        bnetWhisperTargets[string_lower(charName)] = wt
        local shortName = string_match(charName, "^([^%-]+)")
        if shortName and shortName ~= "" then
            bnetWhisperTargets[string_lower(shortName)] = wt
        end
    end
end

local function get_whisper_target(nameOrFull, peer)
    local _, shortName, realm = normalize_peer_key(nameOrFull, peer and peer.realm)
    if not shortName then return nameOrFull end
    local mapped = bnetWhisperTargets[string_lower(shortName)]
        or (nameOrFull and bnetWhisperTargets[string_lower(nameOrFull)])
    if mapped and mapped ~= "" then
        return mapped
    end
    local curRealm = get_current_realm()
    if not sfui.isRetail or not realm or realm == "" or string_lower(realm) == string_lower(curRealm) then
        return shortName
    end
    return shortName .. "-" .. realm
end

local function is_self_character(nameOrFull)
    local myName = sync.FullName("player") or (UnitName and UnitName("player"))
    if not myName then return false end
    local key, shortName = normalize_peer_key(nameOrFull)
    local myKey, myShort = normalize_peer_key(myName)
    if (key and myKey and key == myKey) or (shortName and myShort and string_lower(shortName) == string_lower(myShort)) then
        return true
    end
    local s = sync.GetSettings()
    local myAccountID = s.accountID or ""
    local myLabel = s.accountLabel or ""
    if SfuiDB and SfuiDB.alts and shortName then
        local lowerShort = string_lower(shortName)
        for guid, alt in pairs(SfuiDB.alts) do
            local sameRuleset = not (sfui.alts and sfui.alts.IsSameRuleset) or sfui.alts.IsSameRuleset(alt, guid)
            if type(alt) == "table" and alt.name and sameRuleset then
                local disp = (sfui.alts and sfui.alts.GetDisplayName and sfui.alts.GetDisplayName(alt, guid)) or alt
                    .name
                if string_lower(disp) == lowerShort or string_lower(alt.name) == lowerShort then
                    if UnitGUID and guid == UnitGUID("player") then
                        return true
                    end
                    if myAccountID ~= "" and alt.accountID == myAccountID then
                        return true
                    end
                    if myLabel ~= "" and alt.accountLabel == myLabel then
                        return true
                    end
                end
            end
        end
    end
    return false
end

-- Machine-wide shared store via `Blizzard_Console_SavedVars` (`SavedVariablesMachine` per PC)
local function sync_machine_store()
    local bcs = _G.Blizzard_Console_SavedVars
    if type(bcs) ~= "table" then return end
    bcs.sfui_sync = type(bcs.sfui_sync) == "table" and bcs.sfui_sync or {}
    local ms = bcs.sfui_sync
    ms.peers = type(ms.peers) == "table" and ms.peers or {}

    local s = sync.GetSettings()
    sanitize_and_merge_peers_table(ms.peers)
    sanitize_and_merge_peers_table(s.peers)

    local myName = sync.FullName("player")
    local myGUID = UnitGUID and UnitGUID("player")
    local _, myClass
    if _G.UnitClass then
        _, myClass = _G.UnitClass("player")
    end
    local myLevel = _G.UnitLevel and _G.UnitLevel("player")
    local now = (GetServerTime and GetServerTime()) or time()

    if myName and myName ~= "" then
        local myKey, shortName, realm = normalize_peer_key(myName)
        if myKey and shortName then
            ms.peers[myKey] = {
                name         = shortName,
                realm        = realm or get_current_realm(),
                guid         = myGUID,
                class        = myClass,
                level        = myLevel,
                accountID    = s.accountID,
                accountLabel = s.accountLabel,
                lastSeen     = now,
            }
        end
    end

    -- Import any machine-wide characters from other accounts on this PC
    for _, mp in pairs(ms.peers) do
        if type(mp) == "table" and mp.name and mp.accountID ~= s.accountID and not is_self_character(mp.name) then
            local normKey, shortName, realm = normalize_peer_key(mp.name, mp.realm)
            if normKey and shortName then
                local existing = s.peers[normKey]
                if not existing then
                    s.peers[normKey] = {
                        name         = shortName,
                        surname      = mp.surname,
                        realm        = realm or get_current_realm(),
                        guid         = mp.guid,
                        class        = mp.class,
                        level        = mp.level,
                        trusted      = true,
                        addedAt      = now,
                        lastSeen     = tonumber(mp.lastSeen) or 0,
                        accountID    = mp.accountID or "peer-acct-default",
                        accountLabel = mp.accountLabel,
                    }
                else
                    merge_peer_into(existing, mp)
                end
            end
        end
    end

    sanitize_and_merge_peers_table(s.peers)

    -- Export our known peers to the machine store
    for _, lp in pairs(s.peers) do
        if type(lp) == "table" and lp.name then
            local normKey, shortName, realm = normalize_peer_key(lp.name, lp.realm)
            if normKey and shortName then
                if not ms.peers[normKey] then
                    ms.peers[normKey] = {
                        name         = shortName,
                        surname      = lp.surname,
                        realm        = realm or lp.realm,
                        guid         = lp.guid,
                        class        = lp.class,
                        level        = lp.level,
                        accountID    = lp.accountID,
                        accountLabel = lp.accountLabel,
                        lastSeen     = lp.lastSeen,
                    }
                else
                    merge_peer_into(ms.peers[normKey], lp)
                end
            end
        end
    end

    sanitize_and_merge_peers_table(ms.peers)

    -- Reconcile shared settings across accounts on the same PC
    local locRev = tonumber(s.settingsRev) or 0
    local macSettings = ms.settings
    local macRev = (type(macSettings) == "table" and tonumber(macSettings.rev)) or 0
    if macRev > locRev then
        sync.ApplySharedSettings(macSettings, "machine", true)
    elseif locRev > macRev then
        ms.settings = sync.BuildSharedSettingsPayload(s)
    end

    -- Reconcile per-character fishing ledgers across accounts on the same PC
    if s.syncFishing ~= false and merge and merge.MergeFishingChar then
        if sfui.fishing and sfui.fishing.EnsureCharLedger then
            sfui.fishing.EnsureCharLedger()
        end
        ms.fishing_chars = type(ms.fishing_chars) == "table" and ms.fishing_chars or {}
        for fGuid, mData in pairs(ms.fishing_chars) do
            if type(fGuid) == "string" and type(mData) == "table" then
                if (myGUID and fGuid == myGUID) or (SfuiDB and SfuiDB.alts and SfuiDB.alts[fGuid]) then
                    merge.MergeFishingChar(fGuid, mData, mData.accountLabel, mData.accountID)
                end
            end
        end
        local locChars = SfuiDB and SfuiDB.fishing and SfuiDB.fishing.chars
        if type(locChars) == "table" then
            for fGuid, cData in pairs(locChars) do
                if type(fGuid) == "string" and type(cData) == "table" then
                    local ex = ms.fishing_chars[fGuid]
                    local lRev = tonumber(cData.rev) or 0
                    local mRev = (type(ex) == "table" and tonumber(ex.rev)) or 0
                    if not ex or lRev >= mRev then
                        local payload = merge.BuildFishingCharPayload and merge.BuildFishingCharPayload(fGuid, true)
                        if payload and payload.data then
                            ms.fishing_chars[fGuid] = payload.data
                        end
                    end
                end
            end
        end
    end

    -- Reconcile warband rare kills across accounts on the same PC
    if s.syncRares ~= false and merge and merge.MergeRaresKilledInto then
        ms.rares_killed = type(ms.rares_killed) == "table" and ms.rares_killed or {}
        if merge.MergeRaresKilled then
            merge.MergeRaresKilled(ms.rares_killed)
        end
        local locKilled = SfuiDB and SfuiDB.rares and SfuiDB.rares.killed
        if type(locKilled) == "table" then
            merge.MergeRaresKilledInto(ms.rares_killed, locKilled)
        end
    end
end

function sync.FindPeer(sender)
    if not sender then return nil, nil end
    local s = sync.GetSettings()
    local key, shortName = normalize_peer_key(sender)
    if key and s.peers[key] then
        return s.peers[key], key
    end
    if shortName then
        local lowerShort = string_lower(shortName)
        for k, p in pairs(s.peers) do
            if type(p) == "table" and p.name and string_lower(p.name) == lowerShort then
                return p, k
            end
        end
        if not sfui.isRetail then
            local probe = { name = shortName }
            local matchedPeer, matchedKey = nil, nil
            local count = 0
            for k, p in pairs(s.peers) do
                if type(p) == "table" and peers_match_forever(probe, p) then
                    matchedPeer, matchedKey = p, k
                    count = count + 1
                end
            end
            if count == 1 then
                return matchedPeer, matchedKey
            end
        end
    end
    return nil, key
end

local liveOnlineCache = {}
local liveOnlineCacheTime = 0

local function first_token_lower(lowerName)
    if sfui.isRetail or type(lowerName) ~= "string" then return nil end
    local first = string_match(lowerName, "^(%S+)")
    if first and first ~= "" and first ~= lowerName then
        return first
    end
    return nil
end

local function is_key_offline(key, now)
    if not key or key == "" then return false end
    local ts = offlinePeers[key]
    if not ts then return false end
    local cur = now or (GetTime and GetTime()) or 0
    if (cur - ts) < OFFLINE_COOLDOWN then
        return true
    end
    offlinePeers[key] = nil
    return false
end

local function clear_offline_keys_for(nameStr)
    if type(nameStr) ~= "string" or nameStr == "" then return end
    local _, shortName = normalize_peer_key(nameStr)
    local lower = string_lower(shortName or nameStr)
    offlinePeers[lower] = nil
    knownOfflineFriends[lower] = nil
    local first = first_token_lower(lower)
    if first then
        offlinePeers[first] = nil
        knownOfflineFriends[first] = nil
    end
end

local function is_peer_marked_offline(nameOrFull, peer, target, now)
    local cur = now or (GetTime and GetTime()) or 0
    local _, shortName = normalize_peer_key(nameOrFull or "")
    local lowerShort = shortName and string_lower(shortName) or
        (type(nameOrFull) == "string" and string_lower(nameOrFull)) or nil
    if lowerShort and (is_key_offline(lowerShort, cur) or is_key_offline(first_token_lower(lowerShort), cur)) then
        return true
    end
    local peerLower = peer and peer.name and string_lower(peer.name) or nil
    if peerLower and (is_key_offline(peerLower, cur) or is_key_offline(first_token_lower(peerLower), cur)) then
        return true
    end
    if type(target) == "string" and target ~= "" then
        local _, tShort = normalize_peer_key(target)
        local tLower = string_lower(tShort or target)
        if is_key_offline(tLower, cur) or is_key_offline(first_token_lower(tLower), cur) then
            return true
        end
    end
    return false
end

function sync.MarkPeerOnline(nameOrFull, peerAccountID)
    local _, shortName = normalize_peer_key(nameOrFull)
    if not shortName then return end
    local lowerShort = string_lower(shortName)
    local now = (GetTime and GetTime()) or 0

    local peer = sync.FindPeer(nameOrFull)
    local peerLower = (peer and peer.name and string_lower(peer.name)) or nil
    local acctID = peerAccountID or (peer and peer.accountID)

    local wasOnline = (onlinePeers[lowerShort] ~= nil)
        and (not peerLower or onlinePeers[peerLower] ~= nil)
    local firstShort = first_token_lower(lowerShort)
    local firstPeer = peerLower and first_token_lower(peerLower) or nil
    local wasOffline = (offlinePeers[lowerShort] ~= nil)
        or (knownOfflineFriends[lowerShort] ~= nil)
        or (firstShort and (offlinePeers[firstShort] ~= nil or knownOfflineFriends[firstShort] ~= nil))
        or (peerLower and (offlinePeers[peerLower] ~= nil or knownOfflineFriends[peerLower] ~= nil))
        or (firstPeer and (offlinePeers[firstPeer] ~= nil or knownOfflineFriends[firstPeer] ~= nil))
        or false

    local clearedSibling = false
    -- A single WoW account only has one character online at a time:
    -- clear online status of other alts on that same peer account
    if acctID and acctID ~= "" and (not wasOnline or wasOffline) then
        local s = sync.GetSettings()
        for _, p in pairs(s.peers) do
            if type(p) == "table" and p.accountID == acctID and p.name then
                local pShort = string_lower(p.name)
                if pShort ~= lowerShort and pShort ~= peerLower then
                    if onlinePeers[pShort] ~= nil then
                        onlinePeers[pShort] = nil
                        clearedSibling = true
                    end
                    local pFirst = first_token_lower(pShort)
                    if pFirst and onlinePeers[pFirst] ~= nil then
                        onlinePeers[pFirst] = nil
                        clearedSibling = true
                    end
                end
            end
        end
    end

    onlinePeers[lowerShort] = now
    if wasOffline then
        clear_offline_keys_for(lowerShort)
    end
    if peerLower and peerLower ~= lowerShort then
        onlinePeers[peerLower] = now
        if wasOffline then
            clear_offline_keys_for(peerLower)
        end
    end
    if not wasOnline or wasOffline or clearedSibling then
        liveOnlineCacheTime = 0
    end
end

function sync.MarkPeerOffline(nameOrFull)
    if type(nameOrFull) ~= "string" or nameOrFull == "" then return end
    local _, shortName = normalize_peer_key(nameOrFull)
    local lowerShort = string_lower(shortName or nameOrFull)
    local peer = sync.FindPeer(nameOrFull)
    local peerLower = (peer and peer.name and string_lower(peer.name)) or nil
    local now = (GetTime and GetTime()) or 1

    local function stampOffline(k)
        if not k or k == "" then return end
        onlinePeers[k] = nil
        offlinePeers[k] = now
        local first = first_token_lower(k)
        if first then
            onlinePeers[first] = nil
            offlinePeers[first] = now
        end
    end

    stampOffline(lowerShort)
    if peerLower and peerLower ~= lowerShort then
        stampOffline(peerLower)
    end
    if peer and peer.accountID and peer.accountID ~= "" and peer.accountID ~= "peer-acct-default" then
        local s = sync.GetSettings()
        for _, p in pairs(s.peers) do
            if type(p) == "table" and p.accountID == peer.accountID and p.name then
                local pLow = string_lower(p.name)
                onlinePeers[pLow] = nil
                local pFirst = first_token_lower(pLow)
                if pFirst then onlinePeers[pFirst] = nil end
            end
        end
    end

    liveOnlineCacheTime = 0
    if codec and codec.CancelWhispersToTarget then
        codec.CancelWhispersToTarget(shortName or nameOrFull)
        if peer and peer.name and peer.name ~= (shortName or nameOrFull) then
            codec.CancelWhispersToTarget(peer.name)
        end
        local wt = bnetWhisperTargets[lowerShort] or (peerLower and bnetWhisperTargets[peerLower])
        if wt and wt ~= "" then
            codec.CancelWhispersToTarget(wt)
        end
    end
end

-- Check Party/Raid, Friends, BNet, Guild, and session cache to see who is actually online (cached for 2s)
local function build_live_online_map()
    local now = (GetTime and GetTime()) or 0
    if liveOnlineCacheTime > 0 and (now - liveOnlineCacheTime) < 2.0 then
        return liveOnlineCache
    end
    liveOnlineCacheTime = now
    local map = liveOnlineCache
    wipe(map)
    wipe(knownOfflineFriends)

    for k, ts in pairs(onlinePeers) do
        if type(ts) == "number" and (now - ts) <= ONLINE_PEER_TTL and not is_key_offline(k, now) then
            map[k] = ts
        elseif type(ts) == "number" and (now - ts) > ONLINE_PEER_TTL then
            onlinePeers[k] = nil
        end
    end

    -- 1. Party / Raid
    if IsInGroup and IsInGroup() and GetNumGroupMembers then
        local n = GetNumGroupMembers()
        local prefixUnit = (IsInRaid and IsInRaid()) and "raid" or "party"
        for i = 1, n do
            local u = prefixUnit .. i
            if UnitExists and UnitExists(u) then
                local connected = (not UnitIsConnected) or UnitIsConnected(u)
                local full = sync.FullName(u)
                local uName = UnitName(u)
                if connected then
                    if full and full ~= "" then
                        local _, shortName = normalize_peer_key(full)
                        local lowerFull = string_lower(shortName or full)
                        if not is_key_offline(lowerFull, now) then
                            map[lowerFull] = true
                        end
                    end
                    if uName and uName ~= "" then
                        local lower = string_lower(uName)
                        if not is_key_offline(lower, now) then
                            map[lower] = true
                        end
                    end
                else
                    if full and full ~= "" then sync.MarkPeerOffline(full) end
                    if uName and uName ~= "" then sync.MarkPeerOffline(uName) end
                end
            end
        end
    end

    -- 2. WoW Friends List
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        local numFriends = C_FriendList.GetNumFriends() or 0
        for i = 1, numFriends do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info and info.name and info.name ~= "" then
                local _, shortName = normalize_peer_key(info.name)
                local lower = string_lower(shortName or info.name)
                if info.connected then
                    if not is_key_offline(lower, now) and not is_key_offline(first_token_lower(lower), now) then
                        map[lower] = true
                    end
                else
                    knownOfflineFriends[lower] = true
                    local fLower = first_token_lower(lower)
                    if fLower then knownOfflineFriends[fLower] = true end
                    onlinePeers[lower] = nil
                    if fLower then onlinePeers[fLower] = nil end
                end
            end
        end
    end

    -- 3. Battle.net Friends
    if C_BattleNet and C_BattleNet.GetFriendGameAccountInfo and BNGetNumFriends then
        local _, numOnline = BNGetNumFriends()
        for i = 1, (numOnline or 0) do
            local acct = C_BattleNet.GetFriendAccountInfo and C_BattleNet.GetFriendAccountInfo(i)
            local bnetID = acct and acct.bnetAccountID
            local numGameAccounts = (C_BattleNet.GetFriendNumGameAccounts and C_BattleNet.GetFriendNumGameAccounts(i)) or
                0
            for j = 1, numGameAccounts do
                local gameInfo = C_BattleNet.GetFriendGameAccountInfo(i, j)
                if is_same_wow_project(gameInfo) and is_bnet_friend_whisperable(gameInfo) then
                    cache_bnet_title_whisper(i, gameInfo.characterName, bnetID)
                    if bnetID then
                        bnetFriendCharByID[bnetID] = gameInfo.characterName
                    end
                    local _, shortName = normalize_peer_key(gameInfo.characterName)
                    local lower = string_lower(shortName or gameInfo.characterName)
                    if not is_key_offline(lower, now) and not is_key_offline(first_token_lower(lower), now) then
                        map[lower] = true
                    end
                end
            end
        end
    end

    -- 4. Guild Roster (only when guild sync is enabled)
    local s = sync.GetSettings()
    if s.useGuild and IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        local numGuild = GetNumGuildMembers() or 0
        for i = 1, numGuild do
            local fullName, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
            if online and fullName then
                local _, shortName = normalize_peer_key(fullName)
                local lower = string_lower(shortName or fullName)
                if not is_key_offline(lower, now) and not is_key_offline(first_token_lower(lower), now) then
                    map[lower] = true
                end
            end
        end
    end

    -- On Forever, if a source reported only the 1st name (e.g. "lilith"), also mark the full "first last" peer online
    if not sfui.isRetail and type(s.peers) == "table" then
        for _, p in pairs(s.peers) do
            if type(p) == "table" and p.name then
                local pLower = string_lower(p.name)
                local fLower = first_token_lower(pLower)
                if fLower and not map[pLower] and not is_key_offline(pLower, now) and not is_key_offline(fLower, now) then
                    if map[fLower] then
                        map[pLower] = map[fLower]
                    end
                end
            end
        end
    end

    return map
end

function sync.IsPeerOnline(nameOrFull)
    if type(nameOrFull) ~= "string" or nameOrFull == "" then return false end
    local now = (GetTime and GetTime()) or 0
    local _, shortName = normalize_peer_key(nameOrFull)
    local key = string_lower(shortName or nameOrFull)
    if is_key_offline(key, now) or is_key_offline(first_token_lower(key), now) then
        return false
    end
    local map = build_live_online_map()
    if map[key] ~= nil then return true end
    if not sfui.isRetail then
        local peer = sync.FindPeer(nameOrFull)
        if peer and peer.name then
            local pKey = string_lower(peer.name)
            if not is_key_offline(pKey, now) and not is_key_offline(first_token_lower(pKey), now) and map[pKey] ~= nil then
                return true
            end
        end
    end
    return false
end

function sync.AddOrUpdatePeer(nameOrFull, meta)
    if not sfui.isRetail then
        nameOrFull = resolve_forever_name(nameOrFull, meta and meta.surname, meta and meta.guid) or nameOrFull
    end
    if is_self_character(nameOrFull) then return nil end
    local s = sync.GetSettings()
    local key, shortName, realm = normalize_peer_key(nameOrFull, meta and meta.realm)
    if not key or not shortName then return nil end

    local existing = s.peers[key]
    local existingKey = existing and key or nil
    if not existing then
        local lowerShort = string_lower(shortName)
        local mGuid = type(meta) == "table" and meta.guid or nil
        for k, p in pairs(s.peers) do
            if type(p) == "table" then
                if (mGuid and mGuid ~= "" and p.guid == mGuid)
                    or (p.name and string_lower(p.name) == lowerShort) then
                    existing = p
                    existingKey = k
                    break
                end
            end
        end
        if not existing and not sfui.isRetail then
            local probe = {
                name         = shortName,
                guid         = mGuid,
                accountID    = type(meta) == "table" and meta.accountID or nil,
                accountLabel = type(meta) == "table" and meta.accountLabel or nil,
            }
            for k, p in pairs(s.peers) do
                if type(p) == "table" and peers_match_forever(probe, p) then
                    existing = p
                    existingKey = k
                    break
                end
            end
        end
    end

    local now = (GetServerTime and GetServerTime()) or time()
    if not existing then
        existing = {
            name      = shortName,
            realm     = realm or get_current_realm(),
            trusted   = true,
            addedAt   = now,
            lastSeen  = 0,
            accountID = "peer-acct-default",
        }
        s.peers[key] = existing
    else
        if not sfui.isRetail then
            local curHasSpace = type(existing.name) == "string" and existing.name:find(" ", 1, true) ~= nil
            local newHasSpace = shortName:find(" ", 1, true) ~= nil
            if newHasSpace and not curHasSpace then
                existing.name = shortName
                if existingKey and existingKey ~= key then
                    s.peers[existingKey] = nil
                    s.peers[key] = existing
                end
            else
                key = existingKey or key
            end
        else
            key = existingKey or key
        end
    end

    if type(meta) == "table" then
        if meta.surname and meta.surname ~= "" and not is_forever_realm_token(meta.surname) then
            existing.surname = meta.surname
        end
        if meta.guid then existing.guid = meta.guid end
        if meta.class then existing.class = meta.class end
        if meta.level then existing.level = meta.level end
        if meta.accountID and meta.accountID ~= "" then
            existing.accountID = meta.accountID
        end
        if meta.accountLabel and meta.accountLabel ~= "" then
            existing.accountLabel = meta.accountLabel
        end
        if meta.lastSeen ~= nil then existing.lastSeen = meta.lastSeen end
        if meta.lastSync ~= nil then existing.lastSync = meta.lastSync end
        if not sfui.isRetail then
            local upgraded = resolve_forever_name(existing.name, existing.surname, existing.guid)
            if upgraded and upgraded ~= "" and upgraded ~= existing.name then
                local newKey = normalize_peer_key(upgraded, existing.realm)
                existing.name = upgraded
                if newKey and newKey ~= key then
                    s.peers[key] = nil
                    s.peers[newKey] = existing
                    key = newKey
                end
            end
        end
    end

    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_SYNC_PEERS_UPDATED")
    end
    return existing, key
end

function sync.RemovePeer(keyOrName)
    local s = sync.GetSettings()
    if s.peers[keyOrName] then
        s.peers[keyOrName] = nil
    else
        local _, foundKey = sync.FindPeer(keyOrName)
        if foundKey then
            s.peers[foundKey] = nil
        end
    end
    local bcs = _G.Blizzard_Console_SavedVars
    if type(bcs) == "table" and type(bcs.sfui_sync) == "table" and type(bcs.sfui_sync.peers) == "table" then
        local mp = bcs.sfui_sync.peers
        if mp[keyOrName] then
            mp[keyOrName] = nil
        else
            local normKey = normalize_peer_key(keyOrName)
            if normKey and mp[normKey] then
                mp[normKey] = nil
            end
        end
    end
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_SYNC_PEERS_UPDATED")
    end
end

function sync.ImportPeerRoster(roster, peerAccountLabel, peerAccountID, activeSender)
    if type(roster) ~= "table" then return 0 end
    local added = 0
    local now = (GetServerTime and GetServerTime()) or time()
    local _, activeShort = normalize_peer_key(activeSender or "")
    local activeLower = activeShort and string_lower(activeShort) or nil
    local activeFirst = activeLower and string_match(activeLower, "^(%S+)") or nil
    local acctID = (peerAccountID and peerAccountID ~= "") and peerAccountID
        or ((peerAccountLabel and peerAccountLabel ~= "") and ("label:" .. string_lower(peerAccountLabel)))
        or (activeLower and ("acct:" .. activeLower))
        or "peer-acct-default"

    for _, entry in ipairs(roster) do
        if type(entry) == "table" and entry.name and entry.name ~= "" then
            local fullName
            if not sfui.isRetail then
                fullName = resolve_forever_name(entry.name, entry.surname, entry.guid) or entry.name
            else
                fullName = entry.realm and entry.realm ~= "" and (entry.name .. "-" .. entry.realm:gsub("%s+", "")) or
                    entry.name
            end
            if not is_self_character(fullName) then
                local existing = sync.FindPeer(fullName)
                local entryLower = string_lower(fullName)
                local entryFirst = string_match(entryLower, "^(%S+)") or entryLower
                local isSender = activeLower and (entryLower == activeLower
                    or string_lower(entry.name) == activeLower
                    or (not sfui.isRetail and activeFirst and entryFirst == activeFirst and (entryLower == entryFirst or activeLower == activeFirst)))
                sync.AddOrUpdatePeer(fullName, {
                    guid         = entry.guid,
                    surname      = entry.surname,
                    realm        = entry.realm,
                    class        = entry.class,
                    level        = entry.level,
                    accountID    = (entry.accountID and entry.accountID ~= "") and entry.accountID or acctID,
                    accountLabel = (entry.accountLabel and entry.accountLabel ~= "") and entry.accountLabel or
                        peerAccountLabel,
                    -- Only stamp lastSeen = now on the active online sender; keep offline roster alts at 0!
                    lastSeen     = isSender and now or (existing and existing.lastSeen or 0),
                })
                if not existing then
                    added = added + 1
                end
            end
        end
    end
    return added
end


sync._internal = sync._internal or {}
local I = sync._internal
I.onlinePeers                = onlinePeers
I.knownOfflineFriends        = knownOfflineFriends
I.bnetFriendCharByID         = bnetFriendCharByID
I.lastPartyPeerKeys          = lastPartyPeerKeys
I.lastBroadcastAltSig        = lastBroadcastAltSig
I.contactsSyncState          = contactsSyncState
I.rosterSyncState            = rosterSyncState
I.sync_machine_store         = sync_machine_store
I.normalize_peer_key         = normalize_peer_key
I.first_token_lower          = first_token_lower
I.is_self_character          = is_self_character
I.get_current_realm          = get_current_realm
I.is_same_wow_project        = is_same_wow_project
I.is_peer_marked_offline     = is_peer_marked_offline
I.clear_offline_keys_for     = clear_offline_keys_for
I.cache_bnet_title_whisper   = cache_bnet_title_whisper
I.is_bnet_friend_whisperable = is_bnet_friend_whisperable
I.get_whisper_target         = get_whisper_target
I.resolve_forever_name       = resolve_forever_name
I.build_live_online_map      = build_live_online_map
I.InvalidateLiveOnlineCache  = function()
    liveOnlineCacheTime = 0
end
I.GetCachedLiveOnlineMap     = function(maxAgeSec, now)
    if liveOnlineCacheTime > 0 and (now - liveOnlineCacheTime) < (maxAgeSec or 10.0) then
        return liveOnlineCache
    end
    return nil
end
I.lastPeerQuestRx            = {}
I.countsState                = {
    dirty = true,
    at    = 0,
    cache = {
        alts       = 0,
        remoteAlts = 0,
        recipes    = 0,
        contacts   = 0,
        fish       = 0,
        peers      = 0,
    },
}
