--[[
    SFUI Tracker Module: Forever / Classic Live Dungeon Run Tracker
    frames/quests/modules/q_camelot_dungeon.lua

    Pluggable objective tracker module tailored for Warcraft Forever (Camelot) & Classic.
    - Stacks at the very top of the objective tracker (priority 0) without hiding quests.
    - 0% idle CPU outside dungeons: dynamic event listeners and 1 Hz clock unhook cleanly
      whenever the player is outside an instance (or preview is off).
    - Tracks elapsed run timer (in-place 1 Hz header update), boss kills & wishlist indicators,
      XP + XP/hr (auto-switching to Reputation at level cap), gold earned (coin + looted items),
      and deaths.
]]

local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
local sfui = _G.sfui or {}
sfui.tracker = sfui.tracker or {}
sfui.questlog = sfui.questlog or {}
sfui.camelot_dungeon = sfui.camelot_dungeon or {}

-- Guard: Non-Retail (Camelot / Forever / Classic) only
if sfui.isRetail then
    return
end

local _G                                       = _G
local CreateFrame                              = _G.CreateFrame
local GetTime                                  = _G.GetTime
local IsInInstance                             = _G.IsInInstance
local IsInGroup                                = _G.IsInGroup
local IsInRaid                                 = _G.IsInRaid
local GetInstanceInfo                          = _G.GetInstanceInfo
local UnitLevel                                = _G.UnitLevel
local UnitXP                                   = _G.UnitXP
local UnitXPMax                                = _G.UnitXPMax
local UnitFactionGroup                         = _G.UnitFactionGroup
local IsXPUserDisabled                         = _G.IsXPUserDisabled
local GetMoney                                 = _G.GetMoney
local C_Item                                   = _G.C_Item

local ipairs, pairs, type, tonumber, tostring  = _G.ipairs, _G.pairs, _G.type, _G.tonumber, _G.tostring
local math_floor, math_max                     = math.floor, math.max
local string_format, string_match, string_gsub = string.format, string.match, string.gsub
local table_insert, table_concat               = table.insert, table.concat

local issecretvalue                            = (sfui.safety and sfui.safety.issecretvalue)
    or (sfui.common and sfui.common.issecretvalue)
    or _G.issecretvalue
    or function() return false end

-- ─── Colors & Constants ───────────────────────────────────────────────────────
local COLOR_ACTIVE_SECTION                     = { 0.25, 0.85, 1.00 }
local COLOR_CLEAR_SECTION                      = { 0.25, 1.00, 0.45 }
local COLOR_HEADER_DIM                         = { 0.80, 0.88, 0.96 }
local COLOR_BOSS_ALIVE                         = { 0.92, 0.92, 0.95 }
local COLOR_BOSS_KILLED                        = { 0.45, 0.85, 0.50 }
local COLOR_BAR_ACTIVE                         = { 0.22, 0.72, 0.96, 0.90 }
local COLOR_BAR_CLEAR                          = { 0.25, 0.92, 0.45, 0.90 }
local COLOR_META_LINE                          = { 0.82, 0.86, 0.92 }

local WISHLIST_ICON_TAG                        = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:11:11:0:0|t "

local RUN_EVENTS                               = {
    "PLAYER_XP_UPDATE",
    "PLAYER_LEVEL_UP",
    "PLAYER_DEAD",
    "PLAYER_MONEY",
    "MERCHANT_SHOW",
    "MERCHANT_CLOSED",
    "MAIL_SHOW",
    "MAIL_CLOSED",
    "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED",
    "BANKFRAME_OPENED",
    "BANKFRAME_CLOSED",
    "CHAT_MSG_LOOT",
    "CHAT_MSG_COMBAT_FACTION_CHANGE",
    "CHAT_MSG_COMBAT_HOSTILE_DEATH",
    "CHAT_MSG_SYSTEM",
    "ENCOUNTER_END",
    "BOSS_KILL",
    "UNIT_DIED",
}

-- ─── Runtime State ────────────────────────────────────────────────────────────
local activeRun                                = nil
local listenersHooked                          = false
local timerFrame                               = nil
local timerActive                              = false
local usingFallbackTimer                       = false
local timerAccum                               = 0
local headerCountFS                            = nil
local activeSectionRef                         = nil
local suppressMoneySources                     = {
    merchant = false,
    mail     = false,
    ah       = false,
    bank     = false,
}

local hostModule                               = nil
local compiledPatterns                         = nil

-- ─── Safe Value & Formatting Helpers ──────────────────────────────────────────
local SafeNum                                  = sfui.safety.safe_num
local SafeStr                                  = sfui.safety.safe_str

local function NormalizeName(str)
    local s = SafeStr(str)
    if not s then return "" end
    return string_gsub(s:lower(), "[^%a%d]", "")
end

local FormatClock = sfui.common.format_timer_clock

local function FormatCompactNumber(n)
    return sfui.safety.format_number_short(tonumber(n) or 0, 1):lower()
end

local FormatGoldCompact = sfui.common.format_money_short

local function GetSafeItemInfo(itemOrLink)
    if sfui.common and sfui.common.get_item_info then
        return sfui.common.get_item_info(itemOrLink)
    elseif C_Item and C_Item.GetItemInfo then
        return C_Item.GetItemInfo(itemOrLink)
    elseif _G.GetItemInfo then
        return _G.GetItemInfo(itemOrLink)
    end
    return nil
end

local function GetSafeItemID(link)
    if sfui.items and sfui.items.get_item_id then
        local id = sfui.items.get_item_id(link)
        if id then return id end
    end
    return tonumber(string_match(link or "", "item:(%d+)"))
end

local function GlobalFmtToPattern(globalName, defaultPattern)
    local fmt = SafeStr(_G[globalName])
    if not fmt then return defaultPattern end
    local pat = fmt
    pat = string_gsub(pat, "|HlootHistory:[^|]*|h.-|h:?%s*", "")
    pat = string_gsub(pat, "%%(%d+)%$([sd])", function(_, kind)
        return (kind == "d") and "__SFUI_NUM__" or "__SFUI_STR__"
    end)
    pat = string_gsub(pat, "%%([sd])", function(kind)
        return (kind == "d") and "__SFUI_NUM__" or "__SFUI_STR__"
    end)
    pat = string_gsub(pat, "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    pat = string_gsub(pat, "__SFUI_STR__", "(.+)")
    pat = string_gsub(pat, "__SFUI_NUM__", "(%%d+)")
    return "^" .. pat .. "$"
end

local function EnsurePatterns()
    if compiledPatterns then return compiledPatterns end
    compiledPatterns = {
        dies      = GlobalFmtToPattern("UNITDIESOTHER", "^(.+) dies%.$"),
        slain     = GlobalFmtToPattern("SELFKILLOTHER", "^You have slain (.+)%!$"),
        rep       = GlobalFmtToPattern("FACTION_STANDING_INCREASED", "^Reputation with (.+) increased by (%d+)%.$"),
        lootSelf  = GlobalFmtToPattern("LOOT_ITEM_SELF", "^You receive loot: (.+)%.$"),
        lootSelfN = GlobalFmtToPattern("LOOT_ITEM_SELF_MULTIPLE", "^You receive loot: (.+)x(%d+)%.$"),
        lootPush  = GlobalFmtToPattern("LOOT_ITEM_PUSHED_SELF", "^You receive item: (.+)%.$"),
        lootPushN = GlobalFmtToPattern("LOOT_ITEM_PUSHED_SELF_MULTIPLE", "^You receive item: (.+)x(%d+)%.$"),
        reset     = GlobalFmtToPattern("INSTANCE_RESET_SUCCESS", "^(.+) has been reset%.$"),
    }
    return compiledPatterns
end

-- ─── Options & Eligibility ────────────────────────────────────────────────────
local function IsEnabled()
    return not _G.SfuiDB or _G.SfuiDB.questlogTrackDungeon ~= false
end

local function IsSoloAllowed()
    return not _G.SfuiDB or _G.SfuiDB.questlogDungeonSolo ~= false
end

local function IsInPartyOrRaid()
    if IsInRaid and SafeNum(IsInRaid() and 1 or 0) == 1 then return true end
    if IsInGroup and IsInGroup() then return true end
    return false
end

local function IsAtLevelCap()
    if IsXPUserDisabled and IsXPUserDisabled() == true then
        return true
    end
    local lvl = UnitLevel and SafeNum(UnitLevel("player"))
    local maxLvl = (_G.GetMaxPlayerLevel and SafeNum(_G.GetMaxPlayerLevel())) or 60
    return lvl ~= nil and maxLvl > 0 and lvl >= maxLvl
end

-- ─── Dungeon Data Lookups (sfui.dj_camelot) ───────────────────────────────────
local function FindDungeonByID(id)
    local dj = sfui.dj_camelot
    if not dj or not id then return nil end
    for _, list in ipairs({ dj.dungeons or {}, dj.raids or {} }) do
        for _, d in ipairs(list) do
            if d.id == id then
                return d
            end
        end
    end
    return nil
end

local function DetectCurrentDungeon()
    if type(IsInInstance) == "function" then
        local inInst, instType = IsInInstance()
        if issecretvalue(inInst) or issecretvalue(instType) or not inInst then
            return nil
        end
        if instType ~= "party" and instType ~= "raid" then
            return nil
        end
    else
        return nil
    end

    if not IsSoloAllowed() and not IsInPartyOrRaid() then
        return nil
    end

    local dj = sfui.dj_camelot
    if not dj then return nil end

    if dj.GetCurrentInstanceDungeon then
        local dID = dj.GetCurrentInstanceDungeon()
        if dID then
            local found = FindDungeonByID(dID) or (dj.GetDungeonByName and dj.GetDungeonByName(dID))
            if found then return found end
        end
    end

    if GetInstanceInfo and dj.GetDungeonByName then
        local name = SafeStr((GetInstanceInfo()))
        if name then
            local found = dj.GetDungeonByName(name)
            if found then return found end
        end
    end
    return nil
end

local function BuildBossEntries(dungeon)
    local entries = {}
    local byNpc = {}
    local byNormName = {}
    local playerFaction = UnitFactionGroup and SafeStr((UnitFactionGroup("player"))) or nil

    for idx, b in ipairs((dungeon and dungeon.bosses) or {}) do
        if type(b) == "table" and not b.trash and not b.isTrash and not b.recipeTab and not b.rare and type(b.name) == "string" then
            local allowed = true
            local fac = b.factionOnly or b.faction
            if fac and fac ~= "Both" and playerFaction and fac ~= playerFaction then
                allowed = false
            end
            if allowed then
                local entry = {
                    index  = idx,
                    boss   = b,
                    name   = b.name,
                    npcID  = tonumber(b.npcID),
                    killed = false,
                    killAt = nil,
                }
                entries[#entries + 1] = entry
                if entry.npcID and not byNpc[entry.npcID] then
                    byNpc[entry.npcID] = entry
                end
                local norm = NormalizeName(b.name)
                if norm ~= "" and not byNormName[norm] then
                    byNormName[norm] = entry
                end
                if type(b.aliases) == "table" then
                    for _, alias in ipairs(b.aliases) do
                        local aNorm = NormalizeName(alias)
                        if aNorm ~= "" and not byNormName[aNorm] then
                            byNormName[aNorm] = entry
                        end
                    end
                end
            end
        end
    end

    return entries, byNpc, byNormName
end

local function CountKilledBosses(run)
    if not run or not run.bosses then return 0, 0 end
    local killed = 0
    local total = #run.bosses
    for i = 1, total do
        if run.bosses[i].killed then
            killed = killed + 1
        end
    end
    return killed, total
end

local function HasWishlistDrop(boss)
    local djDB = _G.SfuiDB and _G.SfuiDB.dungeonjournal
    local wish = djDB and djDB.wishlist
    if type(wish) ~= "table" or not boss or not boss.items then
        return false, nil
    end
    for _, raw in ipairs(boss.items) do
        local id = type(raw) == "table" and (raw.id or raw[1]) or raw
        id = tonumber(id)
        if id and wish[id] then
            return true, id
        end
    end
    return false, nil
end

local function ResolveItemValueCopper(itemLink, itemID)
    local _, _, _, _, _, _, _, _, _, _, sp, _, _, bindType = GetSafeItemInfo(itemLink or itemID)
    local sellPrice = SafeNum(sp) or 0

    local pricesMod = (sfui.prices and sfui.prices) or (sfui.crafting and sfui.crafting.prices)
    local isTradeable = true
    local safeBind = SafeNum(bindType)
    if safeBind ~= nil then
        isTradeable = (safeBind ~= 1 and safeBind ~= 4)
    elseif pricesMod and pricesMod.IsTradeable and itemID then
        isTradeable = pricesMod.IsTradeable(itemID) ~= false
    end

    if isTradeable and pricesMod and itemID then
        local ahPrice = pricesMod.GetAHPrice and SafeNum((pricesMod.GetAHPrice(itemID)))
        if ahPrice and ahPrice > sellPrice then
            return ahPrice, "ah"
        end
        if pricesMod.GetItemValue then
            local p, src = pricesMod.GetItemValue(itemID)
            local pNum = SafeNum(p)
            if pNum and pNum > sellPrice and src ~= "vendor" then
                return pNum, "ah"
            end
        end
    end

    if sellPrice > 0 then
        return sellPrice, "vendor"
    end
    return 0, "vendor"
end

-- ─── Elapsed Clock & Header In-Place Update ───────────────────────────────────
local function GetRunElapsed(run)
    if not run then return 0 end
    if run.completed and run.endTime then
        return math_max(0, run.endTime - run.startTime)
    end
    return math_max(0, GetTime() - run.startTime)
end

local function IsCollapsed()
    return _G.SfuiDB
        and _G.SfuiDB.questlogSectionsCollapsed
        and _G.SfuiDB.questlogSectionsCollapsed.camelot_dungeon == true
end

local function FormatHeaderClock(run)
    local killed, total = CountKilledBosses(run)
    local clock = FormatClock(GetRunElapsed(run))
    if total > 0 then
        return string_format("%d/%d  %s", killed, total, clock)
    end
    return clock
end

local function OnTimerTick(arg1, arg2)
    local elapsed = (type(arg1) == "number" and arg1) or (type(arg2) == "number" and arg2) or 1.0
    if usingFallbackTimer then
        timerAccum = timerAccum + elapsed
        if timerAccum < 1.0 then return end
        timerAccum = 0
    end
    if not activeRun or activeRun.completed then return end

    if headerCountFS and activeSectionRef and headerCountFS._sec == activeSectionRef then
        local txt = FormatHeaderClock(activeRun)
        if IsCollapsed() then
            txt = txt .. "  +"
        end
        headerCountFS:SetText(txt)
    end
end

local function SyncRunListeners(active)
    local wantTimer = (active == true and activeRun ~= nil and not activeRun.completed)
    if sfui.events and sfui.events.RegisterUpdate and sfui.events.UnregisterUpdate then
        usingFallbackTimer = false
        if wantTimer and not timerActive then
            timerActive = true
            sfui.events.RegisterUpdate("CamelotDungeonTimer", 1.0, OnTimerTick)
        elseif not wantTimer and timerActive then
            timerActive = false
            sfui.events.UnregisterUpdate("CamelotDungeonTimer")
        end
    else
        usingFallbackTimer = true
        if not timerFrame then
            timerFrame = CreateFrame("Frame")
        end
        if wantTimer then
            timerAccum = 0
            timerActive = true
            timerFrame:SetScript("OnUpdate", OnTimerTick)
        else
            timerActive = false
            timerFrame:SetScript("OnUpdate", nil)
        end
    end

    if sfui.events and sfui.events.RegisterEvent then
        if active and not listenersHooked then
            listenersHooked = true
            for _, ev in ipairs(RUN_EVENTS) do
                sfui.events.RegisterEvent(ev, hostModule._onRunEvent)
            end
        elseif not active and listenersHooked and sfui.events.UnregisterEvent then
            listenersHooked = false
            for _, ev in ipairs(RUN_EVENTS) do
                sfui.events.UnregisterEvent(ev, hostModule._onRunEvent)
            end
        end
    end
end

-- ─── Run Lifecycle ────────────────────────────────────────────────────────────
local function SnapshotCurrencyAndXP(run)
    run.lastLevel = (UnitLevel and SafeNum(UnitLevel("player"))) or 1
    run.lastXP    = (UnitXP and SafeNum(UnitXP("player"))) or 0
    run.lastXPMax = math_max(1, (UnitXPMax and SafeNum(UnitXPMax("player"))) or 1)
    run.lastMoney = (GetMoney and SafeNum(GetMoney())) or 0
end

local function StartRun(dungeon, isPreview)
    local bosses, byNpc, byNormName = BuildBossEntries(dungeon)
    local now = GetTime()
    activeRun = {
        id           = dungeon.id,
        dungeon      = dungeon,
        startTime    = isPreview and (now - 754) or now,
        endTime      = nil,
        completed    = false,
        xp           = isPreview and 18450 or 0,
        repTotal     = 0,
        repMap       = {},
        coinCopper   = isPreview and 42500 or 0,
        vendorCopper = isPreview and 19000 or 0,
        ahCopper     = isPreview and 42500 or 0,
        lootCopper   = isPreview and 61500 or 0,
        deaths       = 0,
        bosses       = bosses,
        byNpc        = byNpc,
        byNormName   = byNormName,
        isPreview    = isPreview and true or false,
    }
    SnapshotCurrencyAndXP(activeRun)

    if isPreview then
        for i = 1, math.min(2, #activeRun.bosses) do
            activeRun.bosses[i].killed = true
            activeRun.bosses[i].killAt = now - (400 - i * 150)
        end
    end

    suppressMoneySources.merchant = false
    suppressMoneySources.mail     = false
    suppressMoneySources.ah       = false
    suppressMoneySources.bank     = false

    SyncRunListeners(true)
    if hostModule then
        hostModule:MarkDirty(0.02)
    end
end

local function EndRun()
    if not activeRun then return end
    activeRun = nil
    headerCountFS = nil
    activeSectionRef = nil
    SyncRunListeners(false)
    if hostModule then
        hostModule:MarkDirty(0.02)
    end
end

local function MarkBossKilled(bossEntry)
    if not activeRun or not bossEntry or bossEntry.killed then return false end
    bossEntry.killed = true
    bossEntry.killAt = GetTime()

    local killed, total = CountKilledBosses(activeRun)
    if total > 0 and killed >= total and not activeRun.completed then
        activeRun.completed = true
        activeRun.endTime = GetTime()
        SyncRunListeners(true) -- keeps listeners alive inside instance while stopping timer OnUpdate
    end

    if hostModule then
        hostModule:MarkDirty(0.05)
    end
    return true
end

local function MatchAndMarkBoss(npcID, rawName)
    if not activeRun then return false end
    if npcID and activeRun.byNpc[npcID] then
        return MarkBossKilled(activeRun.byNpc[npcID])
    end
    local norm = NormalizeName(rawName)
    if norm == "" then return false end
    if activeRun.byNormName[norm] then
        return MarkBossKilled(activeRun.byNormName[norm])
    end
    for _, entry in ipairs(activeRun.bosses) do
        if not entry.killed then
            local bNorm = NormalizeName(entry.name)
            if bNorm ~= "" and (#norm >= 5 and (norm:find(bNorm, 1, true) or bNorm:find(norm, 1, true))) then
                return MarkBossKilled(entry)
            end
        end
    end
    return false
end

local function ExtractNpcIDFromGUID(guid)
    local s = SafeStr(guid)
    if not s then return nil end
    local npcID = string_match(s, "^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
        or string_match(s, "^Vehicle%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    return tonumber(npcID)
end

-- ─── Dynamic In-Instance Event Handling ───────────────────────────────────────
local function HandleRunEvent(event, ...)
    if not activeRun or activeRun.isPreview then return end

    if event == "MERCHANT_SHOW" then
        suppressMoneySources.merchant = true
    elseif event == "MERCHANT_CLOSED" then
        suppressMoneySources.merchant = false
        activeRun.lastMoney = (GetMoney and SafeNum(GetMoney())) or activeRun.lastMoney
    elseif event == "MAIL_SHOW" then
        suppressMoneySources.mail = true
    elseif event == "MAIL_CLOSED" then
        suppressMoneySources.mail = false
        activeRun.lastMoney = (GetMoney and SafeNum(GetMoney())) or activeRun.lastMoney
    elseif event == "AUCTION_HOUSE_SHOW" then
        suppressMoneySources.ah = true
    elseif event == "AUCTION_HOUSE_CLOSED" then
        suppressMoneySources.ah = false
        activeRun.lastMoney = (GetMoney and SafeNum(GetMoney())) or activeRun.lastMoney
    elseif event == "BANKFRAME_OPENED" then
        suppressMoneySources.bank = true
    elseif event == "BANKFRAME_CLOSED" then
        suppressMoneySources.bank = false
        activeRun.lastMoney = (GetMoney and SafeNum(GetMoney())) or activeRun.lastMoney
    elseif event == "PLAYER_MONEY" then
        local cur = GetMoney and SafeNum(GetMoney())
        if cur then
            local blocked = suppressMoneySources.merchant or suppressMoneySources.mail
                or suppressMoneySources.ah or suppressMoneySources.bank
            if not blocked and activeRun.lastMoney and cur > activeRun.lastMoney then
                activeRun.coinCopper = activeRun.coinCopper + (cur - activeRun.lastMoney)
                if hostModule then hostModule:MarkDirty(0.2) end
            end
            activeRun.lastMoney = cur
        end
    elseif event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" then
        local curLvl = (UnitLevel and SafeNum(UnitLevel("player"))) or activeRun.lastLevel
        local curXP  = (UnitXP and SafeNum(UnitXP("player"))) or 0
        local curMax = math_max(1, (UnitXPMax and SafeNum(UnitXPMax("player"))) or activeRun.lastXPMax or 1)
        local delta  = 0
        if curLvl > (activeRun.lastLevel or curLvl) then
            delta = math_max(0, (activeRun.lastXPMax or 0) - (activeRun.lastXP or 0)) + curXP
        elseif curXP > (activeRun.lastXP or 0) then
            delta = curXP - (activeRun.lastXP or 0)
        end
        activeRun.lastLevel = curLvl
        activeRun.lastXP    = curXP
        activeRun.lastXPMax = curMax
        if delta > 0 then
            activeRun.xp = activeRun.xp + delta
            if hostModule then hostModule:MarkDirty(0.2) end
        end
    elseif event == "PLAYER_DEAD" then
        activeRun.deaths = (activeRun.deaths or 0) + 1
        if hostModule then hostModule:MarkDirty(0.1) end
    elseif event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
        local msg = SafeStr((...))
        if msg then
            local pats = EnsurePatterns()
            local faction, amt = string_match(msg, pats.rep)
            local num = tonumber(amt)
            if faction and num and num > 0 then
                activeRun.repTotal = (activeRun.repTotal or 0) + num
                activeRun.repMap[faction] = (activeRun.repMap[faction] or 0) + num
                if hostModule then hostModule:MarkDirty(0.2) end
            end
        end
    elseif event == "CHAT_MSG_LOOT" then
        local msg = SafeStr((...))
        if msg and msg:find("|Hitem:", 1, true) then
            local clean = string_gsub(msg, "|HlootHistory:[^|]*|h.-|h:?%s*", "")
            local pats = EnsurePatterns()
            local link, countStr = string_match(clean, pats.lootSelfN)
            if not link then link, countStr = string_match(clean, pats.lootPushN) end
            if not link then link = string_match(clean, pats.lootSelf) or string_match(clean, pats.lootPush) end
            if link then
                local itemID = GetSafeItemID(link)
                local qty = tonumber(countStr) or 1
                local unitVal, kind = ResolveItemValueCopper(link, itemID)
                local val = (unitVal or 0) * qty
                if val > 0 then
                    if kind == "ah" then
                        activeRun.ahCopper = (activeRun.ahCopper or 0) + val
                    else
                        activeRun.vendorCopper = (activeRun.vendorCopper or 0) + val
                    end
                    activeRun.lootCopper = (activeRun.vendorCopper or 0) + (activeRun.ahCopper or 0)
                    if hostModule then hostModule:MarkDirty(0.25) end
                end
            end
        end
    elseif event == "BOSS_KILL" then
        local encID, encName = ...
        local idNum = SafeNum(encID)
        local map = sfui.dj_camelot and sfui.dj_camelot.encounterBosses
        local mapped = idNum and map and map[idNum]
        MatchAndMarkBoss(nil, (mapped and mapped[2]) or encName)
    elseif event == "ENCOUNTER_END" then
        local encID, encName, _, _, success = ...
        local okSuccess = (SafeNum(success) == 1) or (success == true and not issecretvalue(success))
        if okSuccess then
            local idNum = SafeNum(encID)
            local map = sfui.dj_camelot and sfui.dj_camelot.encounterBosses
            local mapped = idNum and map and map[idNum]
            MatchAndMarkBoss(nil, (mapped and mapped[2]) or encName)
        end
    elseif event == "UNIT_DIED" then
        local guid = ...
        local npcID = ExtractNpcIDFromGUID(guid)
        if npcID then
            MatchAndMarkBoss(npcID, nil)
        end
    elseif event == "CHAT_MSG_COMBAT_HOSTILE_DEATH" then
        local msg = SafeStr((...))
        if msg then
            local pats = EnsurePatterns()
            local deadName = string_match(msg, pats.slain) or string_match(msg, pats.dies)
            if deadName then
                MatchAndMarkBoss(nil, deadName)
            end
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        local msg = SafeStr((...))
        if msg and activeRun.dungeon then
            local resetName = string_match(msg, EnsurePatterns().reset)
            if resetName and NormalizeName(resetName) == NormalizeName(activeRun.dungeon.name) then
                StartRun(activeRun.dungeon, false)
            end
        end
    end
end

local function SyncInstanceState()
    if activeRun and activeRun.isPreview then
        return
    end
    if not IsEnabled() then
        if activeRun then EndRun() end
        return
    end

    local dungeon = DetectCurrentDungeon()
    if not dungeon then
        if activeRun then EndRun() end
        return
    end

    if not activeRun or activeRun.id ~= dungeon.id then
        StartRun(dungeon, false)
    end
end

-- ─── Section & Tooltip Builders ───────────────────────────────────────────────
local function ShowSummaryTooltip(tip, _, _)
    if not activeRun then return end
    local d = activeRun.dungeon
    tip:AddLine((d.name or "dungeon"):lower(), 0.25, 0.85, 1.0)
    local killed, total = CountKilledBosses(activeRun)
    local elapsed = GetRunElapsed(activeRun)
    tip:AddLine(
    string_format("elapsed: %s (%s)", FormatClock(elapsed), activeRun.completed and "cleared" or "in progress"), 0.85,
        0.85, 0.90)
    tip:AddLine(string_format("bosses: %d / %d", killed, total), 0.85, 0.92, 0.85)
    if (activeRun.xp or 0) > 0 then
        local xpHr = elapsed > 5 and math_floor((activeRun.xp * 3600) / elapsed) or 0
        tip:AddLine(string_format("xp gained: %s (%s/hr)", FormatCompactNumber(activeRun.xp), FormatCompactNumber(xpHr)),
            0.72, 0.56, 1.0)
    end
    if (activeRun.repTotal or 0) > 0 then
        tip:AddLine(" ", 1, 1, 1)
        tip:AddLine(string_format("reputation gained: +%s", FormatCompactNumber(activeRun.repTotal)), 0.35, 0.90, 0.55)
        for faction, amt in pairs(activeRun.repMap) do
            tip:AddLine(string_format("  %s: +%d", faction:lower(), amt), 0.75, 0.90, 0.78)
        end
    end
    local vendorCopper = activeRun.vendorCopper or 0
    local ahCopper = activeRun.ahCopper or 0
    local coinCopper = activeRun.coinCopper or 0
    local totalCopper = coinCopper + vendorCopper + ahCopper
    tip:AddLine(" ", 1, 1, 1)
    tip:AddLine(string_format("gold earned: %s", FormatGoldCompact(totalCopper)), 1.0, 0.84, 0.25)
    tip:AddLine(string_format("  coin: %s", FormatGoldCompact(coinCopper)), 0.85, 0.88, 0.92)
    tip:AddLine(string_format("  vendor loot: %s", FormatGoldCompact(vendorCopper)), 0.85, 0.88, 0.92)
    tip:AddLine(string_format("  ah loot: %s", FormatGoldCompact(ahCopper)), 0.35, 0.85, 1.0)
    if (activeRun.deaths or 0) > 0 then
        tip:AddLine(string_format("deaths: %d", activeRun.deaths), 1.0, 0.35, 0.35)
    end
    tip:AddLine(" ")
    tip:AddLine("|cff888888right-click header: open in adventure guide|r", 0.7, 0.7, 0.7)
    tip:AddLine("|cff888888shift-click header: reset timer & stats|r", 0.7, 0.7, 0.7)
end

local function MakeBossTooltipFn(bossEntry)
    return function(tip)
        local b = bossEntry.boss
        local statusCol = bossEntry.killed and COLOR_BOSS_KILLED or COLOR_BOSS_ALIVE
        tip:AddLine(b.name:lower(), statusCol[1], statusCol[2], statusCol[3])
        local statusLine = bossEntry.killed and "defeated" or
        ("alive" .. (b.level and (" (lvl " .. tostring(b.level) .. ")") or ""))
        tip:AddLine(statusLine, statusCol[1], statusCol[2], statusCol[3])

        local items = b.items or {}
        if #items > 0 then
            local djDB = _G.SfuiDB and _G.SfuiDB.dungeonjournal
            local wish = djDB and djDB.wishlist or {}
            tip:AddLine(" ")
            tip:AddLine("notable drops:", 0.85, 0.85, 0.90)
            local shown = 0
            for _, raw in ipairs(items) do
                if shown >= 8 then
                    tip:AddLine(string_format("  ...and %d more", #items - shown), 0.6, 0.6, 0.65)
                    break
                end
                local id = type(raw) == "table" and (raw.id or raw[1]) or raw
                id = tonumber(id)
                if id then
                    shown = shown + 1
                    local name, _, quality = GetSafeItemInfo(id)
                    local itemName = SafeStr(name) or ("item #" .. tostring(id))
                    local qCol = quality and _G.ITEM_QUALITY_COLORS and _G.ITEM_QUALITY_COLORS[quality]
                    local rate = b.dropRates and b.dropRates[id]
                    local rateStr = rate and string_format(" (%d%%)", rate) or ""
                    local wishTag = wish[id] and (" " .. WISHLIST_ICON_TAG .. "|cffffd100wishlist|r") or ""
                    if qCol then
                        tip:AddLine(
                        string_format("  |c%s%s|r%s%s", qCol.hex:gsub("^|c", ""), itemName:lower(), rateStr, wishTag), 1,
                            1, 1)
                    else
                        tip:AddLine(string_format("  %s%s%s", itemName:lower(), rateStr, wishTag), 0.85, 0.85, 0.85)
                    end
                end
            end
        end

        tip:AddLine(" ")
        tip:AddLine("|cff888888left-click: view boss loot in adventure guide|r", 0.7, 0.7, 0.7)
    end
end

local function BuildProgressTitle(run)
    local elapsed = GetRunElapsed(run)
    local parts = {}
    local showRep = IsAtLevelCap() and ((run.repTotal or 0) > 0 or (run.xp or 0) == 0)

    if showRep then
        parts[#parts + 1] = string_format("|cff59e68crep +%s|r", FormatCompactNumber(run.repTotal or 0))
    else
        local xp = run.xp or 0
        if xp > 0 and elapsed >= 10 then
            local xpHr = math_floor((xp * 3600) / elapsed)
            parts[#parts + 1] = string_format("|cffb890ffxp +%s|r |cff8e99a8(%s/h)|r", FormatCompactNumber(xp),
                FormatCompactNumber(xpHr))
        else
            parts[#parts + 1] = string_format("|cffb890ffxp +%s|r", FormatCompactNumber(xp))
        end
    end

    if (run.deaths or 0) > 0 then
        parts[#parts + 1] = string_format("|cffff5555%dd|r", run.deaths)
    end
    return table_concat(parts, "  ·  ")
end

local function BuildEconomyLines(run)
    local coinCopper = run.coinCopper or 0
    local vendorCopper = run.vendorCopper or 0
    local ahCopper = run.ahCopper or 0
    local totalCopper = coinCopper + vendorCopper + ahCopper
    return {
        {
            text  = string_format("|cffffd100gold %s|r  ·  |cffb8c2cccoin %s|r",
                FormatGoldCompact(totalCopper), FormatGoldCompact(coinCopper)),
            color = COLOR_META_LINE,
        },
        {
            text  = string_format("|cffb8c2ccvend %s|r  ·  |cff55d4ffah %s|r",
                FormatGoldCompact(vendorCopper), FormatGoldCompact(ahCopper)),
            color = COLOR_META_LINE,
        },
    }
end

-- ─── Tracker Module Definition ────────────────────────────────────────────────
local CamelotDungeonModule = {
    id          = "camelot_dungeon",
    priority    = 0, -- Top of objective tracker above skills (1), class (10), quests (20)
    events      = {
        "PLAYER_ENTERING_WORLD",
        "ZONE_CHANGED_NEW_AREA",
        "ZONE_CHANGED",
        "ZONE_CHANGED_INDOORS",
        "GROUP_ROSTER_UPDATE",
    },
    _onRunEvent = function(ev, ...)
        HandleRunEvent(ev, ...)
    end,
}
hostModule = CamelotDungeonModule

function CamelotDungeonModule:Init()
    SyncInstanceState()
end

function CamelotDungeonModule:IsEnabled()
    if activeRun and activeRun.isPreview then
        return true
    end
    return IsEnabled()
end

function CamelotDungeonModule:OnEvent()
    SyncInstanceState()
end

function CamelotDungeonModule:BuildBlocks()
    if not IsEnabled() and not (activeRun and activeRun.isPreview) then
        return {}
    end
    if not activeRun then
        SyncInstanceState()
    end
    if not activeRun then
        return {}
    end

    local run = activeRun
    local killed, total = CountKilledBosses(run)
    local isClear = run.completed == true

    local section = {
        id             = "camelot_dungeon",
        title          = ((run.dungeon and run.dungeon.name or "dungeon"):lower()) ..
        (run.isPreview and " [preview]" or ""),
        color          = isClear and COLOR_CLEAR_SECTION or COLOR_ACTIVE_SECTION,
        count          = killed,
        countText      = FormatHeaderClock(run),
        countColor     = isClear and COLOR_CLEAR_SECTION or COLOR_HEADER_DIM,
        rightClickHint = "open in adventure guide",
        shiftClickHint = "reset run timer & stats",
        OnRightClick   = function()
            if sfui.dungeonjournal and sfui.dungeonjournal.OpenToDungeon and run.dungeon then
                sfui.dungeonjournal.OpenToDungeon(run.dungeon.id, "bosses")
            end
        end,
        OnShiftClick   = function()
            if run.dungeon then
                StartRun(run.dungeon, run.isPreview)
            end
        end,
        blocks         = {},
    }

    section.onHeaderReady = function(header)
        headerCountFS = header.count
        if header.count then
            header.count._sec = section
        end
        activeSectionRef = section
    end

    local summaryBlock = {
        title      = BuildProgressTitle(run),
        titleColor = COLOR_META_LINE,
        tooltip    = ShowSummaryTooltip,
        lines      = BuildEconomyLines(run),
    }
    if total > 0 then
        summaryBlock.progressBar = {
            min   = 0,
            max   = total,
            value = killed,
            color = isClear and COLOR_BAR_CLEAR or COLOR_BAR_ACTIVE,
            text  = isClear
                and string_format("cleared %d / %d bosses", killed, total)
                or string_format("bosses %d / %d", killed, total),
        }
    end
    table_insert(section.blocks, summaryBlock)

    for _, bEntry in ipairs(run.bosses or {}) do
        local hasWish = (not bEntry.killed) and HasWishlistDrop(bEntry.boss)
        local prefix = bEntry.killed and "|cff45e066✓ |r" or (hasWish and WISHLIST_ICON_TAG or "|cff778899• |r")
        local bName = (bEntry.name or "boss"):lower()
        local col = bEntry.killed and COLOR_BOSS_KILLED or (hasWish and { 1.0, 0.86, 0.25 } or COLOR_BOSS_ALIVE)

        table_insert(section.blocks, {
            title      = prefix .. bName,
            titleColor = col,
            tooltip    = MakeBossTooltipFn(bEntry),
            lines      = {},
            OnClick    = function(_, button)
                if button == "LeftButton" and sfui.dungeonjournal and sfui.dungeonjournal.OpenToBoss then
                    sfui.dungeonjournal.OpenToBoss(bEntry.name, run.dungeon and run.dungeon.id)
                end
            end,
        })
    end

    return { section }
end

sfui.tracker.RegisterModule(CamelotDungeonModule)

-- ─── Public Facade (Options, Preview & Debugging) ─────────────────────────────
function sfui.camelot_dungeon.IsEnabled()
    return IsEnabled()
end

function sfui.camelot_dungeon.SetEnabled(enabled)
    _G.SfuiDB = _G.SfuiDB or {}
    _G.SfuiDB.questlogTrackDungeon = (enabled ~= false)
    if _G.SfuiDB.questlogTrackDungeon then
        SyncInstanceState()
    elseif activeRun and not activeRun.isPreview then
        EndRun()
    end
    if CamelotDungeonModule then
        CamelotDungeonModule:MarkDirty(0.01)
    end
end

function sfui.camelot_dungeon.SetSoloEnabled(enabled)
    _G.SfuiDB = _G.SfuiDB or {}
    _G.SfuiDB.questlogDungeonSolo = (enabled ~= false)
    SyncInstanceState()
    if CamelotDungeonModule then
        CamelotDungeonModule:MarkDirty(0.01)
    end
end

function sfui.camelot_dungeon.ResetRun()
    if activeRun and activeRun.dungeon then
        StartRun(activeRun.dungeon, activeRun.isPreview)
    else
        SyncInstanceState()
    end
end

function sfui.camelot_dungeon.ShowPreview()
    local dj = sfui.dj_camelot
    local sample = (dj and dj.dungeons and dj.dungeons[1]) or {
        id     = "preview_dungeon",
        name   = "hall of thanes",
        bosses = {
            { name = "Faldrim Anvilmar",   npcID = 261306, items = { 270227 } },
            { name = "Magmatus",           npcID = 261316, items = { 270230 } },
            { name = "Plunder",            npcID = 261311, items = { 270228 } },
            { name = "Durgen Dirgehammer", npcID = 261319, items = { 270256 } },
        },
    }
    StartRun(sample, true)
end

function sfui.camelot_dungeon.HidePreview()
    if activeRun and activeRun.isPreview then
        EndRun()
        SyncInstanceState()
    end
end

function sfui.camelot_dungeon.IsPreview()
    return activeRun ~= nil and activeRun.isPreview == true
end

local _debugInfo = {}
function sfui.camelot_dungeon.GetDebugInfo()
    local killed, total  = CountKilledBosses(activeRun)
    _debugInfo.enabled   = IsEnabled()
    _debugInfo.active    = (activeRun ~= nil)
    _debugInfo.preview   = (activeRun ~= nil and activeRun.isPreview == true)
    _debugInfo.dungeonID = activeRun and activeRun.id or nil
    _debugInfo.killed    = killed
    _debugInfo.total     = total
    _debugInfo.xp        = activeRun and activeRun.xp or 0
    _debugInfo.coin      = activeRun and activeRun.coinCopper or 0
    _debugInfo.vendor    = activeRun and activeRun.vendorCopper or 0
    _debugInfo.ah        = activeRun and activeRun.ahCopper or 0
    _debugInfo.gold      = activeRun and
    ((activeRun.coinCopper or 0) + (activeRun.vendorCopper or 0) + (activeRun.ahCopper or 0)) or 0
    _debugInfo.listeners = listenersHooked
    _debugInfo.timerOn   = timerActive
    return _debugInfo
end

sfui.camelot_dungeon_debug_info = sfui.camelot_dungeon.GetDebugInfo
