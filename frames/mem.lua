local addonName, addon = ...
sfui = sfui or {}
sfui.mem = {}


local _G = _G
local print = print
local pairs = pairs
local ipairs = ipairs
local type = type
local tostring = tostring
local tonumber = tonumber
local string_format = string.format
local string_sub = string.sub
local table_sort = table.sort
local table_insert = table.insert
local math_max = math.max
local math_min = math.min
local math_floor = math.floor
local math_ceil = math.ceil
local GetTime = GetTime
local collectgarbage = collectgarbage
local UpdateAddOnMemoryUsage = UpdateAddOnMemoryUsage
local GetAddOnMemoryUsage = GetAddOnMemoryUsage
local CreateFrame = CreateFrame
local UIParent = UIParent
local C_Timer = C_Timer
local wipe = (sfui.common and sfui.common.wipe) or _G.wipe or table.wipe

local PREFIX = "|cff6600ff[sfui memory]|r "

-- Helper: Format memory size in lowercase
local function FormatKB(kb)
    if not kb then return "0 kb" end
    if kb >= 1024 then
        return string_format("%.2f mb", kb / 1024)
    else
        return string_format("%.1f kb", kb)
    end
end

-- Helper: Memory color coding (< 20mb green, 20-30mb yellow, 30-50mb orange, 50mb+ red)
local function GetMemColor(kb)
    if not kb or kb < 20480 then
        return "|cff00ff88"
    elseif kb < 30720 then
        return "|cffffd100"
    elseif kb < 51200 then
        return "|cffff8800"
    else
        return "|cffff4444"
    end
end
sfui.mem.GetMemColor = GetMemColor

-- ---------------------------------------------------------------------------
-- ---------------------------------------------------------------------------
-- 1. COMPREHENSIVE MODULE POOL & CACHE INSPECTOR (All Lowercase)
-- ---------------------------------------------------------------------------
local function GetDebug(globalName, modName)
    local fn = sfui[globalName]
    if fn and type(fn) == "function" then
        local ok, res = pcall(fn)
        if ok and type(res) == "table" then
            return res
        end
    end
    if modName and sfui.modules and sfui.modules[modName] and type(sfui.modules[modName].GetDebugInfo) == "function" then
        local m = sfui.modules[modName]
        local ok, res = pcall(m.GetDebugInfo, m)
        if ok and type(res) == "table" then
            return res
        end
    end
    if modName and sfui[modName] and type(sfui[modName].GetDebugInfo) == "function" then
        local m = sfui[modName]
        local ok, res = pcall(m.GetDebugInfo, m)
        if ok and type(res) == "table" then
            return res
        end
    end
    return nil
end

function sfui.mem.GetModuleStats()
    local stats = {}

    -- Quests Module (Unified Tracker Engine)
    local qStats = {
        name = "quests tracker",
        status = "|cff888888idle|r",
        line1 = "blocks: 0 act / 0 pool • lines: 0 act / 0 pool",
        line2 = "headers: 0 act / 0 pool • bars: 0 act • 0 mods",
    }
    local q = GetDebug("questlog_debug_info", "quests") or GetDebug("questlog_debug_info", "questlog")
    if q then
        local bAct   = tonumber(q.blocksActive  or q.activeRows) or 0
        local bPool  = tonumber(q.blocksPooled  or q.rowPool) or 0
        local lAct   = tonumber(q.linesActive   or q.activeObjs) or 0
        local lPool  = tonumber(q.linesPooled   or q.objPool) or 0
        local hAct   = tonumber(q.headersActive) or 0
        local hPool  = tonumber(q.headersPooled) or 0
        local barAct = tonumber(q.barsActive) or 0
        local barPool= tonumber(q.barsPooled) or 0
        local items  = tonumber(q.itemsActive) or 0
        local numMods= tonumber(q.activeModules or q.modules) or 0

        if q.isSuppressed then
            qStats.status = "|cffff9900suppressed|r"
        elseif bAct > 0 then
            qStats.status = "|cff00ff88active|r"
        else
            qStats.status = "|cff888888idle|r"
        end

        qStats.line1 = string_format("blocks: %d act / %d pool • lines: %d act / %d pool", bAct, bPool, lAct, lPool)
        qStats.line2 = string_format("headers: %d/%d • bars: %d/%d • items: %d • %d mods", hAct, hPool, barAct, barPool, items, numMods)
    end
    stats["quests"] = qStats

    -- Mythic & Delves Module
    local mythicStats = {
        name = "mythic+ & delves",
        status = "|cff888888idle|r",
        line1 = "pools: spell=0, curr=0, death=0",
        line2 = "roster: 0 tracked • badges: 0 pool",
    }
    local m = GetDebug("mythic_debug_info", "mythic")
    if m then
        local inDungeon = (tonumber(m.playerList) or 0) > 0
        mythicStats.status = inDungeon and "|cff00ff88in instance|r" or "|cff888888idle|r"
        mythicStats.line1 = string_format("pools: spell=%d, curr=%d, death=%d", tonumber(m.spellPool) or 0, tonumber(m.currencyPool) or 0, tonumber(m.deathPool) or 0)
        mythicStats.line2 = string_format("roster: %d • badges: %d • spells: %d", tonumber(m.playerList) or 0, tonumber(m.badgePool) or 0, tonumber(m.spellTooltips) or 0)
    end
    stats["mythic"] = mythicStats

    -- Tracked Bars Module
    local tbStats = {
        name = "tracked bars",
        status = "|cff888888idle|r",
        line1 = "bars: 0 active / 0 shown",
        line2 = "pools: 0 frames, 0 configs",
    }
    local tb = GetDebug("trackedbars_debug_info", "trackedbars")
    if tb then
        tbStats.status = tb.loopActive and "|cff00ff88combat loop|r" or "|cff888888paused (ooc)|r"
        tbStats.line1 = string_format("bars: %d active / %d shown", tonumber(tb.activeBars) or 0, tonumber(tb.shownBars) or 0)
        tbStats.line2 = string_format("pools: frames=%d, cfg=%d • dirty=%s", tonumber(tb.barPool) or 0, tonumber(tb.configPool) or 0, tb.isDirty and "yes" or "no")
    end
    stats["trackedbars"] = tbStats

    -- Tracked Icons Module
    local tiStats = {
        name = "tracked icons",
        status = "|cff888888idle|r",
        line1 = "panels: 0 • icons: 0",
        line2 = "glows: 0 • cd cache: 0",
    }
    local ti = GetDebug("trackedicons_debug_info", "trackedicons")
    if ti then
        tiStats.status = (tonumber(ti.icons) or 0) > 0 and "|cff00ff88active|r" or "|cff888888idle|r"
        tiStats.line1 = string_format("panels: %d • total icons: %d", tonumber(ti.panels) or 0, tonumber(ti.icons) or 0)
        tiStats.line2 = string_format("glows: %d • cd cache: %d • dirty=%s", tonumber(ti.activeGlows) or 0, tonumber(ti.cdCache) or 0, (ti.needsState or ti.needsLayout) and "yes" or "no")
    end
    stats["trackedicons"] = tiStats

    if sfui.isRetail or sfui.isCamelot then
        -- Tracked Buffs Module (Blizzard CDM Buff Icons)
        local tbuffStats = {
            name = "tracked buffs",
            status = "|cff888888idle|r",
            line1 = "buffs: 0 active / 0 slots",
            line2 = "preview: off • blizzard cdm: hooked",
        }
        local tbuff = GetDebug("trackedbuffs_debug_info", "trackedbuffs")
        if tbuff then
            if tbuff.previewActive then
                tbuffStats.status = "|cffff9900preview|r"
            elseif tbuff.containerShown then
                tbuffStats.status = "|cff00ff88active|r"
            elseif tbuff.enabled then
                tbuffStats.status = "|cff888888idle|r"
            else
                tbuffStats.status = "|cffff4444disabled|r"
            end
            tbuffStats.line1 = string_format("buffs: %d active / %d slots", tonumber(tbuff.activeCount) or 0, tonumber(tbuff.slotCount) or 0)
            tbuffStats.line2 = string_format("preview: %s • cdm hooked: %s", tbuff.previewActive and "yes" or "no", tbuff.isHooked and "yes" or "no")
        end
        stats["trackedbuffs"] = tbuffStats
    end

    -- World Events Module
    local weStats = {
        name = "world events",
        status = "|cff888888idle|r",
        line1 = "events: 0 active • reminders: 0",
        line2 = "pois: 0 on map • abundance: idle",
    }
    local w = GetDebug("worldevents_debug_info", "worldevents")
    if w then
        weStats.status = ((w.activeEvents or 0) > 0 or w.abundanceActive) and "|cff00ff88active|r" or "|cff888888idle|r"
        weStats.line1 = string_format("events: %d active • reminders: %d", w.activeEvents or 0, w.reminders or 0)
        weStats.line2 = string_format("pois: %d on map • abundance: %s", w.poiCount or 0, w.abundanceActive and "|cff00ff88active|r" or "idle")
    end
    stats["worldevents"] = weStats

    -- Unit Bars Module
    local barsStats = {
        name = "unit health & power",
        status = "|cff00ff88active|r",
        line1 = "health: shown • power: shown",
        line2 = "mount ticker: idle • events: filtered",
    }
    local b = GetDebug("bars_debug_info", "bars")
    if b then
        barsStats.line1 = string_format("bar0: %s • bar1: %s • runes: %s", b.bar0Shown and "shown" or "off", b.bar1Shown and "shown" or "off", b.runeBarCreated and "ready" or "off")
        barsStats.line2 = string_format("mount ticker: %s • unit filtered", b.mountSpeedActive and "|cff00ff88gliding|r" or "sleeping")
    end
    stats["bars"] = barsStats


    -- Gear Manager Module
    local gearStats = {
        name = "gear manager",
        status = "|cff00ff88active|r",
        line1 = "equipped cache: 18 slots",
        line2 = "tracked items: 18 • zero churn",
    }
    local gInfo = GetDebug("gear_debug_info", "gear")
    if gInfo then
        gearStats.line1 = string_format("equipped cache: %d slots", tonumber(gInfo.equippedCache) or 0)
        gearStats.line2 = string_format("tracked items: %d • static closures", tonumber(gInfo.lastEquipped) or 0)
    end
    stats["gear"] = gearStats

    -- Stats Module
    local statsMod = {
        name = "stat summary",
        status = "|cff00ff88ready|r",
        line1 = "spec priority caches: 0",
        line2 = "stat bridge: 0 mapped",
    }
    local s = GetDebug("stats_debug_info", "stats")
    if s then
        statsMod.line1 = string_format("spec priority caches: %d", tonumber(s.cachedSpecOrders) or 0)
        statsMod.line2 = string_format("camelot->retail: %d • retail->camelot: %d", tonumber(s.camelotMapped) or 0, tonumber(s.retailMapped) or 0)
    end
    stats["stats"] = statsMod

    -- Alts Manager Module
    local altsMod = {
        name = "alts & vault",
        status = "|cff888888closed|r",
        line1 = "tracked characters: 0",
        line2 = "pools: col=0, cell=0, tab=0",
    }
    local a = GetDebug("alts_debug_info", "alts")
    if a then
        altsMod.status = a.frameShown and "|cff00ff88open|r" or "|cff888888closed|r"
        altsMod.line1 = string_format("tracked characters: %d", tonumber(a.trackedAlts) or 0)
        altsMod.line2 = string_format("pools: col=%d, cell=%d, tab=%d", tonumber(a.columnPool) or 0, tonumber(a.cellPool) or 0, tonumber(a.tablePool) or 0)
    end
    stats["alts"] = altsMod

    -- Merchant & Junk Module
    local merchMod = {
        name = "merchant 4x7 grid",
        status = "|cff888888closed|r",
        line1 = "frame: ready",
        line2 = "table pool: 0",
    }
    local merch = GetDebug("merchant_debug_info", "merchant")
    if merch then
        merchMod.status = merch.frameShown and "|cff00ff88open|r" or "|cff888888closed|r"
        merchMod.line1 = string_format("frame: %s", merch.frameCreated and "ready" or "none")
        merchMod.line2 = string_format("table pool: %d tables", tonumber(merch.tablePool) or 0)
    end
    stats["merchant"] = merchMod

    -- Portals Module
    local portMod = {
        name = "portals & flyouts",
        status = "|cff888888closed|r",
        line1 = "panel: ready",
        line2 = "action overlays: static",
    }
    local p = GetDebug("portals_debug_info", "portals")
    if p then
        portMod.status = p.frameShown and "|cff00ff88open|r" or "|cff888888closed|r"
        portMod.line1 = string_format("panel: %s", p.frameCreated and "ready" or "none")
        portMod.line2 = "overlays: static shared frame"
    end
    stats["portals"] = portMod

    -- Castbars Module
    local cbMod = {
        name = "castbars",
        status = "|cff00ff88ready|r",
        line1 = "player: idle • target: idle",
        line2 = "engine: curve animation",
    }
    local cb = GetDebug("castbars_debug_info", "castbars") or GetDebug("castbar_debug_info", "castbar")
    if cb then
        cbMod.line1 = string_format("player: %s • target: %s", cb.playerBarShown and "|cff00ff88casting|r" or "idle", cb.targetBarShown and "|cff00ff88casting|r" or "idle")
        cbMod.line2 = "haste cache: secret-safe"
    end
    stats["castbars"] = cbMod

    -- Minimap Module
    local miniMod = {
        name = "minimap collector",
        status = "|cff00ff88active|r",
        line1 = "buttons collected: 0",
        line2 = "auto-zoom: idle",
    }
    local mm = GetDebug("minimap_debug_info", "minimap")
    if mm then
        miniMod.line1 = string_format("buttons collected: %d", tonumber(mm.buttonCount) or 0)
        miniMod.line2 = string_format("auto-zoom: %s", mm.autoZoomActive and "|cff00ff88running|r" or "idle")
    end
    stats["minimap"] = miniMod

    -- Glow Effects Module
    local glowMod = {
        name = "glow engine",
        status = "|cff00ff88ready|r",
        line1 = "libcustomglow: ready",
        line2 = "active glow tracker: gated",
    }
    local glowInfo = GetDebug("glows_debug_info", "glows")
    if glowInfo then
        glowMod.line1 = string_format("libcustomglow-1.0: %s", glowInfo.lcgAvailable and "|cff00ff88ok|r" or "|cffff0000missing|r")
        glowMod.line2 = "idle loop gating: enabled"
    end
    stats["glows"] = glowMod

    -- Automation Module
    local autoMod = {
        name = "automation",
        status = "|cff00ff88active|r",
        line1 = "auto-role: off • auto-sign: off",
        line2 = "auto-repair: off • sell-greys: off",
    }
    local autoInfo = GetDebug("automation_debug_info", "automation")
    if autoInfo then
        autoMod.line1 = string_format("auto-role: %s • auto-sign: %s", autoInfo.autoRoleCheck and "|cff00ff88on|r" or "off", autoInfo.autoSignLfg and "|cff00ff88on|r" or "off")
        autoMod.line2 = string_format("auto-repair: %s • sell-greys: %s", autoInfo.autoRepair and "|cff00ff88on|r" or "off", autoInfo.autoSellGreys and "|cff00ff88on|r" or "off")
    end
    stats["automation"] = autoMod

    -- Cursor Ring Module
    local curMod = {
        name = "cursor ring",
        status = "|cff888888disabled|r",
        line1 = "frame: none",
        line2 = "scale: 1.0",
    }
    local cur = GetDebug("cursor_debug_info", "cursor")
    if cur then
        curMod.status = cur.enabled and "|cff00ff88enabled|r" or "|cff888888disabled|r"
        curMod.line1 = string_format("frame: %s (shown: %s)", cur.frameCreated and "ready" or "none", cur.frameShown and "yes" or "no")
        curMod.line2 = string_format("mode: %s • scale: %.2fx", cur.highRefresh and "144hz" or "60hz", (SfuiDB and SfuiDB.cursorRingScale) or 1.0)
    end
    stats["cursor"] = curMod

    -- Vehicle Module
    local vehMod = {
        name = "vehicle action bar",
        status = "|cff888888idle|r",
        line1 = "frame: ready • btns: 0",
        line2 = "health: off • power: off • cast: off",
    }
    local veh = GetDebug("vehicle_debug_info", "vehicle")
    if veh then
        vehMod.status = veh.frameShown and "|cff00ff88active|r" or "|cff888888idle|r"
        vehMod.line1 = string_format("frame: %s • btns: %d • unit: %s", veh.frameCreated and "ready" or "none", tonumber(veh.visibleButtons) or 0, tostring(veh.currentUnit or "none"))
        vehMod.line2 = string_format("health: %s • power: %s • cast: %s", veh.healthShown and "|cff00ff88on|r" or "off", veh.powerShown and "|cff00ff88on|r" or "off", veh.castShown and "|cff00ff88on|r" or "off")
    end
    stats["vehicle"] = vehMod

    -- Currency Transfer Module (Retail only)
    if sfui.isRetail then
        local transMod = {
            name = "currency transfer",
            status = "|cff888888idle|r",
            line1 = "queue: 0 tasks",
            line2 = "ticker: inactive",
        }
        local t = GetDebug("transfer_debug_info", "transfer")
        if t then
            transMod.status = t.active and "|cff00ff88active|r" or "|cff888888idle|r"
            transMod.line1 = string_format("scan queue: %d tasks", tonumber(t.queueSize) or 0)
            transMod.line2 = string_format("ticker: %s", t.active and "|cff00ff88processing|r" or "inactive")
        end
        stats["transfer"] = transMod
    end

    -- Soul Fragments (Demon Hunter) Module
    local sfStats = {
        name = "soul fragments",
        status = "|cff888888idle|r",
        line1 = "bar: none • binder: none",
        line2 = "stacks: 0 • cap: 0",
    }
    local sf = GetDebug("soulfragments_debug_info", "soulfragments")
    if sf then
        sfStats.status = sf.frameShown and "|cff00ff88active|r" or (sf.frameCreated and "|cff888888hidden|r" or "|cff888888disabled|r")
        sfStats.line1 = string_format("bar: %s • binder: %s", sf.frameShown and "shown" or (sf.frameCreated and "ready" or "off"), sf.engineBound and "|cff00ff88c++ engine|r" or (sf.cdmCached and "cdm cached" or "lua multi-tier"))
        sfStats.line2 = string_format("stacks: %s • cap: %d • dividers: %d", tostring(sf.lastStacks or 0), tonumber(sf.maxCap) or 0, tonumber(sf.dividers) or 0)
    end
    stats["soulfragments"] = sfStats

    -- Experience & Reputation Bar Module
    local expStats = {
        name = "bar & rep",
        status = "|cff888888idle|r",
        line1 = "xp: none • rep: none",
        line2 = "floating text: 0 act / 0 pool",
    }
    local ep = GetDebug("experience_debug_info", "experience")
    if ep then
        if not ep.isEnabled then
            expStats.status = "|cff888888disabled|r"
        elseif ep.barShown or ep.repBarShown then
            expStats.status = "|cff00ff88active|r"
        else
            expStats.status = "|cff888888hidden|r"
        end

        local xpText
        if ep.isMaxLevel then
            xpText = string_format("lvl %d (max)", tonumber(ep.level) or 0)
        else
            xpText = string_format("lvl %d: %.1f%%", tonumber(ep.level) or 0, tonumber(ep.xpPercent) or 0)
        end

        local repText
        if ep.hasRep and ep.repName then
            local repName = ep.repName:lower()
            if #repName > 14 then
                repName = string_sub(repName, 1, 12) .. ".."
            end
            repText = string_format("%s (%.0f%%)", repName, tonumber(ep.repPercent) or 0)
        else
            repText = "none"
        end

        local barStatus = (ep.barShown and "xp shown") or (ep.repBarShown and "rep shown") or (ep.petBarShown and "pet shown") or "hidden"
        expStats.line1 = string_format("%s • %s • rep: %s", xpText, barStatus, repText)
        local ticksStr = ep.showTicks and string_format("%d ticks", tonumber(ep.tickCount) or 20) or "no ticks"
        local petStr = ep.petBarShown and string_format(" • pet: %s (lv %d)", tostring(ep.petName or "pet"), tonumber(ep.petLevel) or 0) or ""
        expStats.line2 = string_format("float text: %d act / %d pool • %s%s", tonumber(ep.floatingActive) or 0, tonumber(ep.floatingPool) or 0, ticksStr, petStr)
    end
    stats["experience"] = expStats

    -- Event Dispatcher Module
    local dispMod = {
        name = "event dispatcher",
        status = "|cff00ff88active|r",
        line1 = "events: 0 global • 0 unit",
        line2 = "update tickers: 0 loops • zero churn",
    }
    local d = GetDebug("dispatcher_debug_info", "dispatcher")
    if d then
        dispMod.line1 = string_format("events: %d global (%d cbs) • %d unit (%d cbs)", tonumber(d.globalEvents) or 0, tonumber(d.globalCallbacks) or 0, tonumber(d.unitEvents) or 0, tonumber(d.unitCallbacks) or 0)
        dispMod.line2 = string_format("update tickers: %d loops • unit frames: %d", tonumber(d.updateLoops) or 0, tonumber(d.units) or 0)
    end
    stats["dispatcher"] = dispMod

    -- Currency & Item Trackers Module
    local currMod = {
        name = "currency & item bars",
        status = "|cff888888idle|r",
        line1 = "currency: none • item: none",
        line2 = "backpack anchor: character frame",
    }
    local cInfo = GetDebug("currency_debug_info", "currency")
    if cInfo then
        local ready = cInfo.currencyFrameCreated or cInfo.itemFrameCreated
        currMod.status = ready and "|cff00ff88ready|r" or "|cff888888idle|r"
        currMod.line1 = string_format("currency bar: %s • item bar: %s", cInfo.currencyFrameCreated and "ready" or "none", cInfo.itemFrameCreated and "ready" or "none")
    end
    stats["currency"] = currMod

    if sfui.isRetail then
        -- Loot Spec & Browser Module
        local lootMod = {
            name = "loot spec & browser",
            status = "|cff888888idle|r",
            line1 = "auto-swap: off • default: current",
            line2 = "browser: none • cards: 0 • icons: 0",
        }
        local l = GetDebug("lootspec_debug_info", "lootspec")
        if l then
            lootMod.status = l.enabled and "|cff00ff88enabled|r" or "|cff888888disabled|r"
            local defName = "current"
            if l.defaultSpec and l.defaultSpec ~= 0 then
                local n = sfui.common.get_spec_name(l.defaultSpec)
                if n then defName = n end
            end
            lootMod.line1 = string_format("auto-swap: %s • default: %s", l.enabled and "|cff00ff88on|r" or "|cff888888off|r", defName)
            lootMod.line2 = string_format("browser: %s • cards: %d • icons: %d", l.frameShown and "|cff00ff88open|r" or (l.frameCreated and "ready" or "none"), tonumber(l.cardPoolCount) or 0, tonumber(l.iconPoolCount) or 0)
        end
        stats["lootspec"] = lootMod
    end

    -- Location & Keystone Reminder Module
    local locMod = {
        name = "keystone reminder",
        status = "|cff888888idle|r",
        line1 = "roster watcher: idle",
        line2 = "dungeon status: ready",
    }
    local loc = GetDebug("location_debug_info", "location")
    if loc then
        locMod.status = loc.enabled and (loc.watchingRoster and "|cff00ff88watching|r" or "|cff888888idle|r") or "|cff888888disabled|r"
        locMod.line1 = string_format("roster watcher: %s", loc.watchingRoster and "|cff00ff88active|r" or "idle")
        locMod.line2 = string_format("pending group: %s • reminder: %s", loc.pendingDungeon and "yes" or "none", loc.enabled and "on" or "off")
    end
    stats["location"] = locMod

    -- Cooldown Manager (CDM) Drag-Drop Module
    local cdmMod = {
        name = "cdm layout manager",
        status = "|cff888888idle|r",
        line1 = "editor: closed",
        line2 = "active drop zones: 0",
    }
    local cdm = GetDebug("cdm_debug_info", "cdm")
    if cdm then
        cdmMod.status = cdm.frameShown and "|cff00ff88editor open|r" or (cdm.frameCreated and "|cff888888ready|r" or "|cff888888idle|r")
        cdmMod.line1 = string_format("editor frame: %s (shown: %s)", cdm.frameCreated and "ready" or "none", cdm.frameShown and "yes" or "no")
        local blizzHidden = sfui.common.are_blizzard_cooldown_viewers_hidden()
        cdmMod.line2 = string_format("active zones: %d • blizz hidden: %s", tonumber(cdm.activeZones) or 0, blizzHidden and "|cff00ff88yes|r" or "|cffff4444no|r")
    end
    stats["cdm"] = cdmMod

    -- Research & Talent Trees Module (Retail only)
    if sfui.isRetail then
        local resMod = {
            name = "research tree browser",
            status = "|cff888888closed|r",
            line1 = "side frame: none",
            line2 = "trees: 4 expansions",
        }
        local r = GetDebug("research_debug_info", "research")
        if r then
            resMod.status = r.frameShown and "|cff00ff88open|r" or "|cff888888closed|r"
            resMod.line1 = string_format("side frame: %s", r.frameCreated and "ready" or "none")
        end
        stats["research"] = resMod
    end

    -- Fishing Automation & Atlas Module
    local fishStats = {
        name = "fishing suite",
        status = "|cff888888idle|r",
        line1 = "keys: unarm • pole: no",
        line2 = "hud: none • atlas: none • pools: 0",
    }
    local f = GetDebug("fishing_debug_info", "fishing")
    if f then
        if f.isFishing then
            fishStats.status = "|cff00ff88casting / reeling|r"
        elseif f.poleEquipped then
            fishStats.status = "|cff00ffffpole equipped|r"
        elseif f.enabled then
            fishStats.status = "|cff00ff88armed|r"
        else
            fishStats.status = "|cff888888disabled|r"
        end

        local keyList = {}
        if type(f.boundKeys) == "table" then
            for _, k in ipairs(f.boundKeys) do
                if type(k) == "string" or type(k) == "number" then
                    keyList[#keyList + 1] = tostring(k)
                end
            end
        end
        local keysStr = #keyList > 0 and table.concat(keyList, ",") or "none"
        local poleStr = f.poleEquipped and "|cff00ff88yes|r" or "no"
        local catchMetric = string_format("%d/%d (%d getaway)", tonumber(f.sessionCatches) or 0, tonumber(f.sessionCasts) or 0, tonumber(f.sessionGetaways) or 0)
        fishStats.line1 = string_format("keys: %s • pole: %s • catches: %s", keysStr, poleStr, catchMetric)

        local hudState = f.hudShown and "|cff00ff88open|r" or (f.hudCreated and "hidden" or "none")
        local atlasState = f.atlasShown and "|cff00ff88open|r" or (f.atlasCreated and "closed" or "ready")
        local poolTotal = (f.atlasPools and f.atlasPools.total) or 0
        fishStats.line2 = string_format("hud: %s • atlas: %s • pooled: %d frames", hudState, atlasState, poolTotal)
    end
    stats["fishing"] = fishStats

    -- Companion Pet Manager Module
    local petStats = {
        name = "companion pet manager",
        status = "|cff888888idle|r",
        line1 = "favs: 0 • hist: 0",
        line2 = "rot: 720s • summoned: none",
    }
    local petInfo = GetDebug("pets_debug_info", "pets")
    if petInfo then
        petStats.status = petInfo.enabled and "|cff00ff88active|r" or "|cff888888disabled|r"
        local poolType = petInfo.isCharFavs and "char (" .. (petInfo.charFavsCount or 0) .. ")" or "account"
        petStats.line1 = string_format("favs: %d [%s] • hist: %d", tonumber(petInfo.poolFavsCount) or 0, poolType, tonumber(petInfo.historyCount) or 0)
        petStats.line2 = string_format("rot: %ds • summoned: %s", tonumber(petInfo.rotationTimer) or 720, petInfo.currentPet and "|cff00ff88yes|r" or "none")
    end
    stats["pets"] = petStats

    -- Auto Combat Log Module
    local logStats = {
        name = "combat logging",
        status = "|cff888888idle|r",
        line1 = "auto log: off • current: no",
        line2 = "instance: none • engine: loggingcombat",
    }
    local l = GetDebug("logs_debug_info", "logs")
    if l then
        logStats.status = l.isLogging and "|cff00ff88logging active|r" or (l.enabled and "|cff00ff88monitoring|r" or "|cff888888disabled|r")
        logStats.line1 = string_format("auto log: %s • current: %s", l.enabled and "on" or "off", l.isLogging and "|cff00ff88yes|r" or "no")
        logStats.line2 = string_format("instance: %s • sfui started: %s", tostring(l.instanceType or "none"), l.sfuiStarted and "yes" or "no")
    end
    stats["logs"] = logStats

    -- Master's Hammer Module
    local hamStats = {
        name = "master's hammer",
        status = "|cff888888idle|r",
        line1 = "hammer: none",
        line2 = "carried: 0 hammers",
    }
    local h = GetDebug("hammer_debug_info", "hammer")
    if h then
        hamStats.status = h.hasHammer and "|cff00ff88ready|r" or "|cff888888not found|r"
        hamStats.line1 = string_format("hammer: %s (id: %s)", h.hasHammer and "|cff00ff88found|r" or "none", tostring(h.hammerItemID or "none"))
        hamStats.line2 = string_format("carried: %d • popup: %s", tonumber(h.carriedCount) or 0, h.popupShown and "|cff00ff88open|r" or "closed")
    end
    stats["hammer"] = hamStats

    if sfui.isRetail then
        -- Bonus Roll & Vault Module
        local brStats = {
            name = "bonus roll & vault",
            status = "|cff888888idle|r",
            line1 = "pending rolls: 0",
            line2 = "engine: keystone/loot mappings",
        }
        local br = GetDebug("bonusroll_debug_info", "bonusroll")
        if br then
            brStats.status = "|cff00ff88ready|r"
            brStats.line1 = string_format("pending rolls: %d • checked: %s", tonumber(br.pendingRolls) or 0, br.checked and "yes" or "no")
        end
        stats["bonusroll"] = brStats
    end

    -- Loot Feed Module (Zero-GC Toast & Currency Queue)
    local lfStats = {
        name = "loot & currency feed",
        status = "|cff888888idle|r",
        line1 = "rows: 0 act / 0 pool",
        line2 = "queue: 0 tasks • node pool: 0",
    }
    local lf = GetDebug("lootfeed_debug_info", "lootfeed")
    if lf then
        lfStats.status = (tonumber(lf.activeRows) or 0) > 0 and "|cff00ff88active|r" or (lf.enabled and "|cff888888idle|r" or "|cff888888disabled|r")
        lfStats.line1 = string_format("rows: %d act / %d pool • %s", tonumber(lf.activeRows) or 0, tonumber(lf.rowPool) or 0, lf.containerShown and "shown" or "hidden")
        lfStats.line2 = string_format("queue: %d tasks • node pool: %d", tonumber(lf.queueSize) or 0, tonumber(lf.nodePool) or 0)
    end
    stats["lootfeed"] = lfStats

    -- Loot Rolls Module
    local lrStats = {
        name = "loot rolls",
        status = "|cff888888idle|r",
        line1 = "rolls: 0 act / 0 pool",
        line2 = "chat: idle • loop: off",
    }
    local lr = GetDebug("lootrolls_debug_info", "lootrolls")
    if lr then
        local actR = tonumber(lr.activeRolls) or 0
        lrStats.status = (actR > 0 and "|cff00ff88active|r") or (lr.enabled and "|cff888888idle|r") or "|cffff4444disabled|r"
        lrStats.line1 = string_format("rolls: %d act / %d pool • rollers: %d", actR, tonumber(lr.rowPool) or 0, tonumber(lr.rollerPool) or 0)
        lrStats.line2 = string_format("chat: %s • loop: %s", lr.chatHooked and "listening" or "idle", lr.updateLoop and "|cff00ff88on|r" or "off")
    end
    stats["lootrolls"] = lrStats

    -- Frame Hider Module
    local hideMod = {
        name = "frame hider",
        status = "|cff00ff88active|r",
        line1 = "hidden frames: 0",
        line2 = "error filter: off",
    }
    local hd = GetDebug("hide_debug_info", "hide")
    if hd then
        hideMod.status = (tonumber(hd.hiddenUnitFrames) or 0) > 0 and "|cff00ff88active|r" or "|cff888888idle|r"
        hideMod.line1 = string_format("hidden frames: %d", tonumber(hd.hiddenUnitFrames) or 0)
        hideMod.line2 = string_format("error filter: %s", hd.errorFilter and "|cff00ff88active|r" or "off")
    end
    stats["hide"] = hideMod

    if not sfui.isRetail then
        -- Buff Reminders Module (Camelot / Classic)
        local buffsMod = {
            name = "buff reminders",
            status = "|cff888888idle|r",
            line1 = "icons: 0 act / 0 pool",
            line2 = "results: 0 • aura pool: 0",
        }
        local bf = GetDebug("buffs_debug_info", "buffs")
        if bf then
            buffsMod.status = bf.isTestMode and "|cffff9900test preview|r" or (bf.containerShown and "|cff00ff88active|r" or (bf.enabled and "|cff888888idle|r" or "|cff888888disabled|r"))
            buffsMod.line1 = string_format("icons: %d act / %d pool • %s", tonumber(bf.activeIcons) or 0, tonumber(bf.iconPool) or 0, bf.containerShown and "shown" or "hidden")
            buffsMod.line2 = string_format("results: %d • aura pool: %d • move: %s", tonumber(bf.activeResults) or 0, tonumber(bf.auraPool) or 0, bf.isUnlocked and "unlocked" or "locked")
        end
        stats["buffs"] = buffsMod

        -- Dungeon Journal Module (Camelot / Classic)
        local djStats = {
            name = "adventure guide",
            status = "|cff888888closed|r",
            line1 = "journal: none",
            line2 = "selected: none",
        }
        local dj = GetDebug("dungeonjournal_debug_info", "dungeonjournal")
        if dj then
            djStats.status = dj.isShown and "|cff00ff88open|r" or (dj.isCreated and "|cff888888ready|r" or "|cff888888idle|r")
            djStats.line1 = string_format("frame: %s • mode: %s", dj.isCreated and "ready" or "none", tostring(dj.selectedMode or "dungeons"))
            local onyStr = dj.onyxiaAttuned and "attuned" or (dj.onyxiaEligible and "ready" or "locked")
            djStats.line2 = string_format("dungeon: %s • tab: %s • onyxia: %s", tostring(dj.selectedDungeon or "none"), tostring(dj.selectedTab or "loot"), onyStr)
        end
        stats["dungeonjournal"] = djStats

        -- Forever / Classic Dungeon Run Tracker Module
        local cdStats = {
            name = "dungeon run tracker",
            status = "|cff888888idle|r",
            line1 = "run: none",
            line2 = "listeners: idle • timer: off",
        }
        local cd = GetDebug("camelot_dungeon_debug_info", "camelot_dungeon")
        if cd then
            if cd.preview then
                cdStats.status = "|cffff9900preview|r"
            elseif cd.active then
                cdStats.status = "|cff00ff88in instance|r"
            elseif cd.enabled then
                cdStats.status = "|cff888888idle|r"
            else
                cdStats.status = "|cffff4444disabled|r"
            end
            cdStats.line1 = string_format("run: %s • bosses: %d/%d", tostring(cd.dungeonID or "none"), tonumber(cd.killed) or 0, tonumber(cd.total) or 0)
            cdStats.line2 = string_format("listeners: %s • timer: %s", cd.listeners and "hooked" or "idle", cd.timerOn and "|cff00ff881hz|r" or "off")
        end
        stats["camelot_dungeon"] = cdStats

        -- Recipe Catalogue Module (Camelot / Classic)
        local recStats = {
            name = "recipe catalogue",
            status = "|cff888888idle|r",
            line1 = "catalogue: 0 recipes • 0 sources",
            line2 = "filter: all • 0 shown • 0 pinned",
        }
        local rec = GetDebug("recipes_debug_info", "recipes")
        if rec then
            recStats.status = rec.isOpen and "|cff00ff88open|r" or "|cff888888idle|r"
            recStats.line1 = string_format("catalogue: %d recipes • %d sources", tonumber(rec.totalRecipes) or 0, tonumber(rec.totalSources) or 0)
            recStats.line2 = string_format("filter: %s • %d shown • %d pinned • %d map pins", tostring(rec.activeFilter or "all"):lower(), tonumber(rec.shownCount) or 0, tonumber(rec.pinnedCount) or 0, tonumber(rec.mapPins) or 0)
        end
        stats["recipes"] = recStats

        -- Rares, Treasures & Secrets Module (Camelot)
        local rarStats = {
            name = "rares & secrets",
            status = "|cff888888idle|r",
            line1 = "catalogue: 0 rares • 0 treasures • 0 zones",
            line2 = "secrets: 0/0 • pins: 0 • alerts: 0 • sightings: 0",
        }
        local rar = GetDebug("rares_debug_info", "rares")
        if rar then
            rarStats.status = rar.panelOpen and "|cff00ff88open|r" or "|cff888888idle|r"
            rarStats.line1 = string_format(
                "catalogue: %d rares • %d treasures • %d zones",
                tonumber(rar.rares) or 0,
                tonumber(rar.treasures) or 0,
                tonumber(rar.zones) or 0
            )
            rarStats.line2 = string_format(
                "secrets: %d/%d • pins: %d • alerts: %d • sightings: %d",
                tonumber(rar.chainsDone) or 0,
                tonumber(rar.chainsTotal) or 0,
                (tonumber(rar.mapPins) or 0) + (tonumber(rar.secretPins) or 0),
                tonumber(rar.alerts) or 0,
                tonumber(rar.sightings) or 0
            )
        end
        stats["rares"] = rarStats

        -- Crafting Profit & Radar Module (Camelot / Classic)
        local crStats = {
            name = "craft profit & radar",
            status = "|cff888888idle|r",
            line1 = "prices: none",
            line2 = "cached: 0 • radar: closed",
        }
        local cr = GetDebug("crafting_debug_info", "crafting")
        if cr then
            crStats.status = cr.radarScan and "|cff00ffffscanning|r" or (cr.radarShown and "|cff00ff88radar open|r" or (cr.hasPrice and "|cff00ff88ready|r" or "|cff888888no prices|r"))
            crStats.line1 = string_format("prices: %s", tostring(cr.priceSource or "none"):lower())
            crStats.line2 = string_format("eco cache: %d • roster: %d • radar: %s", tonumber(cr.cachedEco) or 0, tonumber(cr.rosterCount) or 0, cr.radarShown and "open" or "closed")
        end
        stats["crafting"] = crStats

        -- Spell Rank-Up Automation (Camelot / Classic)
        local rankMod = {
            name = "spell rankup",
            status = "|cff888888idle|r",
            line1 = "auto-upgrade: off",
            line2 = "scanner: idle",
        }
        local rk = GetDebug("rankup_debug_info", "rankup")
        if rk then
            rankMod.status = rk.enabled and "|cff00ff88active|r" or "|cff888888disabled|r"
            rankMod.line1 = string_format("auto-upgrade: %s", rk.enabled and "|cff00ff88on|r" or "off")
            rankMod.line2 = string_format("scanner: %s", rk.isScanning and "|cff00ff88running|r" or "idle")
        end
        stats["rankup"] = rankMod

        -- Swing Timer Module (Camelot / Classic)
        local swingMod = {
            name = "swing timer",
            status = "|cff888888idle|r",
            line1 = "bars: 0 active",
            line2 = "weapons: none",
        }
        local sw = GetDebug("swing_debug_info", "swing")
        if sw then
            swingMod.status = sw.isAttacking and "|cff00ff88swinging|r" or "|cff888888idle|r"
            swingMod.line1 = string_format("bars: %d active / %d shown", tonumber(sw.barCount) or 0, tonumber(sw.shownCount) or 0)
            local wepStr = "mh" .. (sw.hasOffHand and "+oh" or "") .. (sw.hasRanged and "+ranged" or "")
            swingMod.line2 = string_format("equipped: %s • state: %s", wepStr, sw.isAttacking and "attacking" or "idle")
        end
        stats["swing"] = swingMod

        -- Threat Bar Module (Camelot / Classic)
        local threatMod = {
            name = "threat bar",
            status = "|cff888888idle|r",
            line1 = "bar: none",
            line2 = "threat status: 0",
        }
        local th = GetDebug("threat_debug_info", "threat")
        if th then
            threatMod.status = th.shown and "|cff00ff88active|r" or (th.created and "|cff888888hidden|r" or "|cff888888none|r")
            threatMod.line1 = string_format("bar: %s", th.created and (th.shown and "shown" or "ready") or "none")
            threatMod.line2 = string_format("threat pct: %.0f%% • status: %d", tonumber(th.pct) or 0, tonumber(th.status) or 0)
        end
        stats["threat"] = threatMod

        -- Target Bar Module (Camelot / Classic)
        local targetMod = {
            name = "target health & power",
            status = "|cff888888no target|r",
            line1 = "frame: none",
            line2 = "target: none",
        }
        local tg = GetDebug("target_debug_info", "target")
        if tg then
            targetMod.status = tg.hasTarget and "|cff00ff88target active|r" or "|cff888888no target|r"
            targetMod.line1 = string_format("frame: %s • shown: %s", tg.created and "ready" or "none", tg.shown and "yes" or "no")
            local dimStr = tg.dimmed and "out-of-range (55%)" or "in-range"
            targetMod.line2 = string_format("target exists: %s • %s", tg.hasTarget and "yes" or "no", dimStr)
        end
        stats["target"] = targetMod

        -- Pet Bar Module (Camelot / Classic)
        local petMod = {
            name = "pet health & power",
            status = "|cff888888no pet|r",
            line1 = "frame: none",
            line2 = "pet: none",
        }
        local pt = GetDebug("pet_debug_info", "pet")
        if pt then
            if not pt.supportedClass then
                petMod.status = "|cff888888inactive (class)|r"
                petMod.line1 = "frame: hunter / warlock only"
                petMod.line2 = "status: bypassed"
            else
                petMod.status = pt.hasPet and "|cff00ff88pet active|r" or "|cff888888no pet|r"
                petMod.line1 = string_format("frame: %s • shown: %s", pt.created and "ready" or "none", pt.shown and "yes" or "no")
                petMod.line2 = string_format("pet exists: %s • state: %s", pt.hasPet and "yes" or "no", pt.isDead and "dead" or "alive")
            end
        end
        stats["pet"] = petMod

        -- Totem Bar Module (Camelot / Classic)
        local totemMod = {
            name = "totem bar",
            status = "|cff888888idle|r",
            line1 = "active totems: 0",
            line2 = "state: locked",
        }
        local tot = GetDebug("totembar_debug_info", "totembar")
        if tot then
            totemMod.status = (tot.activeTotems and tot.activeTotems > 0) and "|cff00ff88active|r" or (tot.enabled and "|cff888888idle|r" or "|cffff4444disabled|r")
            totemMod.line1 = string_format("active totems: %d", tonumber(tot.activeTotems) or 0)
            totemMod.line2 = string_format("frame: %s • state: %s", tot.frameCreated and "ready" or "none", tot.isUnlocked and "unlocked" or "locked")
        end
        stats["totembar"] = totemMod
    end

    -- Action Bars Module (In-House Engine)
    local abMod = {
        name = "action bars",
        status = "|cff888888idle|r",
        line1 = "bars: 0 active • buttons: 0",
        line2 = "movers: locked",
    }
    local ab = GetDebug("actionbars_debug_info", "actionbars")
    if ab then
        local actBars = tonumber(ab.activeBars) or 0
        abMod.status = actBars > 0 and "|cff00ff88active|r" or "|cff888888idle|r"
        abMod.line1 = string_format("bars: %d active • buttons: %d", actBars, tonumber(ab.totalButtons) or 0)
        local moverStr = ab.unlocked and "|cffffaa00unlocked|r" or "locked"
        local petStr = ab.petActive and "|cff00ff88active|r" or "none"
        abMod.line2 = string_format("movers: %s • pet: %s • fade: %s", moverStr, petStr, ab.mouseover and "mouseover" or "normal")
    end
    stats["actionbars"] = abMod

    -- Bag Triage Module
    local triMod = {
        name = "bag triage",
        status = "|cff888888idle|r",
        line1 = "free slots: 0 • candidates: 0",
        line2 = "prompt: closed",
    }
    local tri = GetDebug("triage_debug_info", "triage")
    if tri then
        triMod.status = tri.promptShown and "|cff00ff88prompt open|r" or (tri.enabled and "|cff888888monitoring|r" or "|cffff4444disabled|r")
        triMod.line1 = string_format("free slots: %d (thresh %d) • cand: %d", tonumber(tri.freeSlots) or 0, tonumber(tri.threshold) or 1, tonumber(tri.candidates) or 0)
        triMod.line2 = string_format("prompt: %s • warlock: %s", tri.promptShown and "shown" or "idle", tri.isWarlock and "yes" or "no")
    end
    stats["triage"] = triMod

    -- Map Pins Coordinator
    local pinMod = {
        name = "world map pins",
        status = "|cff888888idle|r",
        line1 = "active pins: 0",
        line2 = "engine: pooled allocator",
    }
    local pInfo = GetDebug("pins_debug_info", "pins")
    if pInfo then
        pinMod.status = pInfo.mapShown and "|cff00ff88map open|r" or "|cff888888idle|r"
        pinMod.line1 = string_format("canvas: %d active (%d pool) • minimap: %d", tonumber(pInfo.activeCount) or 0, tonumber(pInfo.poolSize) or 0, tonumber(pInfo.minimapActive) or 0)
        pinMod.line2 = string_format("providers: %d registered • pooled frames", tonumber(pInfo.providersCount) or 0)
    elseif sfui.pins and sfui.pins.GetActiveCount then
        local count = sfui.pins.GetActiveCount()
        local wmf = _G.WorldMapFrame
        local mapShown = wmf and wmf:IsShown()
        pinMod.status = mapShown and "|cff00ff88map open|r" or "|cff888888idle|r"
        pinMod.line1 = string_format("active canvas pins: %d", count or 0)
        pinMod.line2 = "coordinator: pooled button frames"
    end
    stats["pins"] = pinMod

    -- ARPG Minimap Overlay (Camelot / Classic)
    if not sfui.isRetail then
        local ovMod = {
            name = "minimap overlay",
            status = "|cff888888standby|r",
            line1 = "mode: off • pack: unloaded",
            line2 = "tiles: 0/0 • pins: 0 • skips: 0",
        }
        local ovInfo = GetDebug("overlay_debug_info", "overlay")
        if ovInfo then
            if ovInfo.active then
                if ovInfo.panelHidden then
                    ovMod.status = "|cffffd200panel hidden|r"
                elseif ovInfo.combatDimmed then
                    ovMod.status = "|cffff9900combat dim|r"
                else
                    ovMod.status = "|cff00ff88active|r"
                end
            else
                ovMod.status = "|cff888888standby|r"
            end
            ovMod.line1 = string_format("mode: %s • pack: %s",
                tostring(ovInfo.mode or "off"),
                ovInfo.packLoaded and "|cff00ff88loaded|r" or "unloaded")
            ovMod.line2 = string_format("tiles: %d/%d • pins: %d • skips: %d",
                tonumber(ovInfo.activeTiles) or 0,
                tonumber(ovInfo.pooledTiles) or 0,
                tonumber(ovInfo.activePins) or 0,
                tonumber(ovInfo.idleSkips) or 0)
        end
        stats["overlay"] = ovMod
    end

    -- Alt Mail Routing System
    local mailMod = {
        name = "alt mail routing",
        status = "|cff888888idle|r",
        line1 = "dispatch: idle",
        line2 = "inbox open-all: idle",
    }
    local mInfo = GetDebug("mail_debug_info", "mail")
    if mInfo then
        local isDisp = mInfo.isDispatching
        local isColl = mInfo.isCollectingInbox
        if isDisp then
            mailMod.status = "|cff00ff88dispatching|r"
        elseif isColl then
            mailMod.status = "|cff00ff88collecting|r"
        else
            mailMod.status = "|cff888888idle|r"
        end
        mailMod.line1 = string_format("dispatch engine: %s • queue: %d", isDisp and "running" or "idle", tonumber(mInfo.queueCount) or 0)
        mailMod.line2 = string_format("inbox collector: %s", isColl and "running" or "idle")
    elseif sfui.alts and sfui.alts.mail then
        local isDisp = sfui.alts.mail.IsDispatching and sfui.alts.mail.IsDispatching()
        local isColl = sfui.alts.mail.IsCollectingInbox and sfui.alts.mail.IsCollectingInbox()
        if isDisp then
            mailMod.status = "|cff00ff88dispatching|r"
        elseif isColl then
            mailMod.status = "|cff00ff88collecting|r"
        else
            mailMod.status = "|cff888888idle|r"
        end
        mailMod.line1 = string_format("dispatch engine: %s", isDisp and "running" or "idle")
        mailMod.line2 = string_format("inbox collector: %s", isColl and "running" or "idle")
    end
    stats["mail"] = mailMod

    -- Quickdraw Radial Ring Module
    local ringMod = {
        name = "radial action rings",
        status = "|cff888888idle|r",
        line1 = "rings: 0 • bindings: 0",
        line2 = "view: closed • slots: 0",
    }
    local rInfo = GetDebug("ring_debug_info", "ring")
    if rInfo then
        ringMod.status = rInfo.isShown and "|cff00ff88open|r" or (rInfo.enabled and "|cff888888ready|r" or "|cffff4444disabled|r")
        ringMod.line1 = string_format("rings: %d providers • bindings: %d", tonumber(rInfo.providersCount) or 0, tonumber(rInfo.boundCount) or 0)
        ringMod.line2 = string_format("active: %s • slots: %d • pending: %d", tostring(rInfo.currentRing or "none"), tonumber(rInfo.activeSlotsCount) or 0, tonumber(rInfo.pendingCount) or 0)
    end
    stats["ring"] = ringMod

    -- Multi-Account Content Sync Module
    local syncMod = {
        name = "multi-account sync",
        status = "|cff888888idle|r",
        line1 = "peers: 0 • pkts: 0 tx / 0 rx",
        line2 = "queue: 0 • remote alts: 0 • recipes: 0",
    }
    local syInfo = GetDebug("sync_debug_info", "sync")
    if syInfo then
        if not syInfo.enabled then
            syncMod.status = "|cffff4444disabled|r"
        elseif syInfo.tickerActive or (tonumber(syInfo.queueSize) or 0) > 0 then
            syncMod.status = "|cff00ffffsyncing|r"
        elseif (tonumber(syInfo.onlinePeers) or 0) > 0 then
            syncMod.status = "|cff00ff88active|r"
        else
            syncMod.status = "|cff888888ready|r"
        end
        syncMod.line1 = string_format(
            "peers: %d (%d online) • pkts: %d tx / %d rx",
            tonumber(syInfo.peersCount) or 0,
            tonumber(syInfo.onlinePeers) or 0,
            tonumber(syInfo.packetsSent) or 0,
            tonumber(syInfo.packetsReceived) or 0
        )
        syncMod.line2 = string_format(
            "queue: %d • remote alts: %d • recipes: %d",
            tonumber(syInfo.queueSize) or 0,
            tonumber(syInfo.remoteAltsCount) or 0,
            tonumber(syInfo.recipesCount) or 0
        )
    end
    stats["sync"] = syncMod

    -- Declarative auto-discovery for any registered module providing GetDebugInfo()
    if type(sfui.modules) == "table" then
        for modKey, mod in pairs(sfui.modules) do
            if not stats[modKey] and type(mod) == "table" and type(mod.GetDebugInfo) == "function" then
                local ok, info = pcall(mod.GetDebugInfo, mod)
                if ok and type(info) == "table" then
                    local statusStr = "|cff888888ready|r"
                    if sfui.IsModuleEnabled and not sfui.IsModuleEnabled(modKey) then
                        statusStr = "|cffff4444disabled|r"
                    elseif info.enabled == false then
                        statusStr = "|cffff4444disabled|r"
                    elseif info.active or info.shown or info.isShown or info.inCombat then
                        statusStr = "|cff00ff88active|r"
                    end

                    local keys = {}
                    for k, v in pairs(info) do
                        local tv = type(v)
                        if k ~= "enabled" and (tv == "number" or tv == "string" or tv == "boolean") then
                            keys[#keys + 1] = tostring(k)
                        end
                    end
                    table.sort(keys)

                    local p1, p2 = {}, {}
                    for idx = 1, #keys do
                        local k = keys[idx]
                        local v = info[k]
                        local formatted = (type(v) == "boolean") and (v and "yes" or "no") or tostring(v)
                        local pairStr = string_format("%s: %s", k:lower(), formatted:lower())
                        if idx <= 2 then
                            p1[#p1 + 1] = pairStr
                        elseif idx <= 4 then
                            p2[#p2 + 1] = pairStr
                        end
                    end

                    stats[modKey] = {
                        name   = tostring(mod.displayName or modKey):lower(),
                        status = statusStr,
                        line1  = (#p1 > 0) and table.concat(p1, " • ") or "registered module",
                        line2  = (#p2 > 0) and table.concat(p2, " • ") or (mod._file and tostring(mod._file):lower() or "active"),
                    }
                end
            end
        end
    end

    return stats
end

-- ---------------------------------------------------------------------------
-- 2. REAL-TIME ALLOCATION WATCHER BACKEND & MEMORY SCAN THROTTLER
-- ---------------------------------------------------------------------------
local watcherActive = false
local watcherTimer = nil
local watcherData = {}
local watcherStartTime = 0
local watcherDuration = 10
local watcherStartAddonMem = 0
local watcherStartLuaMem = 0
local watcherLastReport = nil

local lastMemoryScanTime = 0
local cachedAddonMem = 0
local cachedAddonIndex = nil

local function GetAddonUsageKB()
    local getMem = _G.GetAddOnMemoryUsage or GetAddOnMemoryUsage
    if not getMem then return 0 end

    local function SafeGet(id)
        if not id then return 0 end
        local ok, val = pcall(getMem, id)
        if ok and type(val) == "number" and val > 0 then
            return val
        end
        return 0
    end

    if cachedAddonIndex then
        local mem = SafeGet(cachedAddonIndex)
        if mem > 0 then return mem end
    end

    -- 1. Search by index across installed addons (safest and authoritative in Blizzard API)
    local cAddOns = _G.C_AddOns
    local num = (cAddOns and cAddOns.GetNumAddOns and cAddOns.GetNumAddOns())
        or (_G.GetNumAddOns and _G.GetNumAddOns())
        or 0
    for i = 1, num do
        local name = (cAddOns and cAddOns.GetAddOnInfo and cAddOns.GetAddOnInfo(i))
            or (_G.GetAddOnInfo and _G.GetAddOnInfo(i))
        if name and (name:lower() == "sfui" or (addonName and name:lower() == addonName:lower())) then
            cachedAddonIndex = i
            local mem = SafeGet(i)
            if mem > 0 then return mem end
        end
    end

    -- 2. Try folder / addon name from file chunk vararg
    if addonName then
        local mem = SafeGet(addonName)
        if mem > 0 then return mem end
    end

    -- 3. Try lowercase "sfui"
    local mem = SafeGet("sfui")
    if mem > 0 then return mem end

    return 0
end

local function RefreshAddonMemory(force)
    local now = GetTime()
    local shouldUpdate = false

    if cachedAddonMem <= 0 or lastMemoryScanTime == 0 then
        -- Initial scan: always run heap traversal so memory is never 0.0 kb
        shouldUpdate = true
    elseif force and (now - lastMemoryScanTime >= 1) then
        -- Explicit user refresh or action (throttled to 1s to prevent UI stutter)
        shouldUpdate = true
    elseif (now - lastMemoryScanTime >= 15) then
        -- Automatic periodic refresh (15s cadence, matching Blizzard's AddonList)
        shouldUpdate = true
    end

    if shouldUpdate then
        local updateMem = _G.UpdateAddOnMemoryUsage or UpdateAddOnMemoryUsage
        if updateMem then
            pcall(updateMem)
        end
        lastMemoryScanTime = now
    end

    local mem = GetAddonUsageKB()
    if mem and mem > 0 then
        cachedAddonMem = mem
    end
    return cachedAddonMem
end
sfui.mem.RefreshAddonMemory = RefreshAddonMemory
sfui.mem.GetAddonUsageKB = GetAddonUsageKB

local function RecordAllocation(sourceName, kbDelta)
    if not watcherActive then return end
    if not sourceName or sourceName == "MemGUI" or sourceName == "memgui" then return end
    local rec = watcherData[sourceName]
    if not rec then
        rec = { count = 0, totalKB = 0, maxKB = 0 }
        watcherData[sourceName] = rec
    end
    rec.count = rec.count + 1
    if kbDelta and kbDelta > 0 then
        rec.totalKB = rec.totalKB + kbDelta
        if kbDelta > rec.maxKB then
            rec.maxKB = kbDelta
        end
    end
end
sfui.mem.RecordAllocation = RecordAllocation

local function StopWatcher()
    if not watcherActive then return end
    watcherActive = false
    sfui.events.SetMemProfiling(false)
    if watcherTimer then
        watcherTimer:Cancel()
        watcherTimer = nil
    end

    local duration = GetTime() - watcherStartTime
    local endAddonMem = RefreshAddonMemory(true)
    local endLuaMem = collectgarbage("count")

    local addonDelta = endAddonMem - watcherStartAddonMem
    local luaDelta = endLuaMem - watcherStartLuaMem
    local addonRate = duration > 0 and (addonDelta / duration) or 0

    local list = {}
    for name, data in pairs(watcherData) do
        table_insert(list, { name = name, count = data.count, totalKB = data.totalKB, maxKB = data.maxKB })
    end

    table_sort(list, function(a, b)
        if a.totalKB ~= b.totalKB then
            return a.totalKB > b.totalKB
        end
        return a.count > b.count
    end)

    watcherLastReport = {
        duration = duration,
        addonDelta = addonDelta,
        luaDelta = luaDelta,
        addonRate = addonRate,
        list = list,
        timestamp = GetTime()
    }

    if sfui.mem.gui and sfui.mem.gui:IsShown() then
        sfui.mem.UpdateGUI(false)
        if sfui.mem.SelectTab then
            sfui.mem.SelectTab("profiler")
        end
    end

    print(" ")
    print(PREFIX .. "|cffffffff========================================|r")
    print(PREFIX .. string_format("|cff00ffffallocation profiling report (%d seconds)|r", math_floor(duration + 0.5)))
    print(PREFIX .. string_format("addon delta: |cffffffff%s|r (rate: |cff%s%.2f kb/s|r)",
        FormatKB(addonDelta),
        addonRate > 10 and "ff4444" or (addonRate > 1 and "ffaa00" or "00ff88"),
        addonRate
    ))
    print(PREFIX .. string_format("lua memory delta: |cffffffff%s|r", FormatKB(luaDelta)))
    print(PREFIX .. "|cffffffff----------------------------------------|r")

    if #list == 0 then
        print(PREFIX .. "|cff00ff88zero events / updates recorded during sample! perfectly idle.|r")
    else
        print(PREFIX .. "|cff00fffftop dispatched events & allocation leaderboard:|r")
        local count = 0
        for _, item in ipairs(list) do
            count = count + 1
            if count <= 10 then
                local color = "00ff88"
                if item.totalKB > 50 then color = "ff4444"
                elseif item.totalKB > 5 then color = "ffaa00"
                elseif item.totalKB > 0 then color = "ffffaa" end

                print(string_format("  #%d |cffffffff%s|r: |cff%s%s|r (|cffaaaaaa%d calls|r, max: %.1f kb)",
                    count, item.name:lower(), color, FormatKB(item.totalKB), item.count, item.maxKB
                ))
            end
        end
    end
    print(PREFIX .. "|cffffffff========================================|r")
    print(" ")
end
sfui.mem.StopWatcher = StopWatcher

function sfui.mem.StartWatcher(duration)
    if watcherActive then
        StopWatcher()
        return
    end

    duration = tonumber(duration) or 10
    if duration < 3 then duration = 3 end
    if duration > 120 then duration = 120 end
    watcherDuration = duration

    wipe(watcherData)
    local startMem = RefreshAddonMemory(true)
    watcherStartAddonMem = startMem
    watcherStartLuaMem = collectgarbage("count")
    watcherStartTime = GetTime()
    watcherActive = true
    sfui.events.SetMemProfiling(true)

    print(PREFIX .. string_format("|cff00ff88starting memory allocation watcher for %d seconds...|r", duration))

    watcherTimer = C_Timer.NewTimer(duration, StopWatcher)

    if sfui.mem.gui and sfui.mem.gui:IsShown() then
        sfui.mem.UpdateGUI(false)
    end
end

function sfui.mem.IsWatcherActive()
    return watcherActive
end

local cpuWatcherActive = false

function sfui.mem.StartCPUWatcher(duration)
    if cpuWatcherActive then
        print(PREFIX .. "cpu watcher is already running.")
        return
    end

    local scriptProfile = GetCVar and GetCVar("scriptProfile")
    if scriptProfile ~= "1" then
        print(PREFIX .. "|cffff4444cpu profiling requires scriptprofile enabled!|r")
        print(PREFIX .. "type |cff00ffff/console scriptProfile 1|r and then |cff00ffff/reload|r to enable.")
        return
    end

    duration = tonumber(duration) or 5
    if duration < 1 then duration = 1 end
    if duration > 60 then duration = 60 end

    local UpdateAddOnCPUUsage = _G.UpdateAddOnCPUUsage
    local GetAddOnCPUUsage = _G.GetAddOnCPUUsage
    local GetFunctionCPUUsage = _G.GetFunctionCPUUsage
    local GetFrameCPUUsage = _G.GetFrameCPUUsage
    local EnumerateFrames = _G.EnumerateFrames

    if UpdateAddOnCPUUsage then UpdateAddOnCPUUsage() end
    local startAddonCPU = (GetAddOnCPUUsage and GetAddOnCPUUsage("sfui")) or 0

    -- 1. Snapshot all update loops from dispatcher
    local snapUpdates = {}
    if sfui.events and sfui.events.GetUpdateCallbacks then
        local updates = sfui.events.GetUpdateCallbacks()
        for i = 1, #updates do
            local d = updates[i]
            if d and d.callback and GetFunctionCPUUsage then
                snapUpdates[#snapUpdates + 1] = {
                    name = d.name or "UpdateLoop",
                    cb   = d.callback,
                    cpu  = GetFunctionCPUUsage(d.callback, true) or 0,
                }
            end
        end
    end

    -- 2. Snapshot event callbacks from dispatcher
    local snapEvents = {}
    if sfui.events and sfui.events.GetEventCallbacks then
        local events = sfui.events.GetEventCallbacks()
        for evtName, cbs in pairs(events) do
            local totalEvtCpu = 0
            for i = 1, #cbs do
                local cb = cbs[i]
                if cb and GetFunctionCPUUsage then
                    totalEvtCpu = totalEvtCpu + (GetFunctionCPUUsage(cb, true) or 0)
                end
            end
            snapEvents[#snapEvents + 1] = {
                name = "Event: " .. evtName,
                cbs  = cbs,
                cpu  = totalEvtCpu,
            }
        end
    end

    -- 3. Comprehensive recursive function scan of sfui & libraries
    local snapFuncs = {}
    local seenFuncs = {}
    local function scanTable(t, prefix, depth)
        if depth > 4 then return end
        for k, v in pairs(t) do
            local tName = prefix .. "." .. tostring(k)
            if type(v) == "function" and not seenFuncs[v] then
                seenFuncs[v] = true
                if GetFunctionCPUUsage then
                    local cpu = GetFunctionCPUUsage(v, true)
                    if cpu then
                        snapFuncs[#snapFuncs + 1] = { name = tName, fn = v, cpu = cpu }
                    end
                end
            elseif type(v) == "table" and v ~= _G and v ~= t and not seenFuncs[v] then
                seenFuncs[v] = true
                scanTable(v, tName, depth + 1)
            end
        end
    end

    seenFuncs[sfui] = true
    scanTable(sfui, "sfui", 1)

    local LibStub = _G.LibStub
    if LibStub and LibStub.libs then
        for libName, libTable in pairs(LibStub.libs) do
            if type(libTable) == "table" and not seenFuncs[libTable] then
                seenFuncs[libTable] = true
                scanTable(libTable, "Lib:" .. tostring(libName), 1)
            end
        end
    end

    -- 4. Comprehensive frame scan across ALL UI frames
    local snapAllFrames = {}
    if EnumerateFrames and GetFrameCPUUsage then
        local f = EnumerateFrames()
        while f do
            snapAllFrames[f] = GetFrameCPUUsage(f, false) or 0
            f = EnumerateFrames(f)
        end
    end

    cpuWatcherActive = true
    print(PREFIX .. string_format("|cff00ff88measuring sfui cpu usage for %d seconds...|r (stay still / normal gameplay)", duration))

    C_Timer.After(duration, function()
        cpuWatcherActive = false

        if UpdateAddOnCPUUsage then UpdateAddOnCPUUsage() end
        local endAddonCPU = (GetAddOnCPUUsage and GetAddOnCPUUsage("sfui")) or 0
        local deltaAddonCPU = math_max(0, endAddonCPU - startAddonCPU)

        local results = {}

        -- Diff all scanned functions (excluding the profiler itself)
        for i = 1, #snapFuncs do
            local item = snapFuncs[i]
            if not item.name:find("StartCPUWatcher") then
                local cur = (GetFunctionCPUUsage and GetFunctionCPUUsage(item.fn, true)) or 0
                local diff = math_max(0, cur - item.cpu)
                if diff > 0.05 then
                    results[#results + 1] = { name = "[fn] " .. item.name, diff = diff }
                end
            end
        end

        -- Diff sfui frames
        if EnumerateFrames and GetFrameCPUUsage then
            local f = EnumerateFrames()
            while f do
                local startCpu = snapAllFrames[f] or 0
                local cur = GetFrameCPUUsage(f, false) or 0
                local diff = math_max(0, cur - startCpu)
                if diff > 0.05 then
                    local name = f.GetName and f:GetName()
                    if not name or name == "" then
                        name = f.GetDebugName and f:GetDebugName()
                    end
                    if not name or name == "" then
                        name = tostring(f)
                    end
                    local lowerName = name and name:lower() or ""
                    local isSfui = false
                    if lowerName:find("sfui", 1, true) or lowerName:find("tracked", 1, true) then
                        isSfui = true
                    elseif f._sfui or f.sfui or f.moduleName or f.barType or f.pinType then
                        isSfui = true
                    else
                        local p = f.GetParent and f:GetParent()
                        while p do
                            local pName = p.GetName and p:GetName()
                            local lpName = pName and pName:lower() or ""
                            if lpName:find("sfui", 1, true) or lpName:find("tracked", 1, true) or p._sfui or p.sfui then
                                isSfui = true
                                break
                            end
                            p = p.GetParent and p:GetParent()
                        end
                    end

                    if isSfui then
                        results[#results + 1] = { name = "[frame] " .. name, diff = diff }
                    end
                end
                f = EnumerateFrames(f)
            end
        end

        -- Diff updates
        for _, u in ipairs(snapUpdates) do
            local cur = (GetFunctionCPUUsage and GetFunctionCPUUsage(u.cb, true)) or 0
            local diff = math_max(0, cur - u.cpu)
            if diff > 0.05 then
                results[#results + 1] = { name = "[loop] " .. u.name, diff = diff }
            end
        end

        -- Diff events
        for _, ev in ipairs(snapEvents) do
            local curTotal = 0
            for _, cb in ipairs(ev.cbs) do
                if cb and GetFunctionCPUUsage then
                    curTotal = curTotal + (GetFunctionCPUUsage(cb, true) or 0)
                end
            end
            local diff = math_max(0, curTotal - ev.cpu)
            if diff > 0.05 then
                results[#results + 1] = { name = "[event] " .. ev.name, diff = diff }
            end
        end

        table_sort(results, function(a, b) return a.diff > b.diff end)

        print(" ")
        print(PREFIX .. "|cffffffff========================================|r")
        print(PREFIX .. string_format("|cff00ffffcpu usage sample (%ds):|r |cffffffff%.2f ms total|r (%.2f ms/sec)", duration, deltaAddonCPU, deltaAddonCPU / duration))
        print(PREFIX .. "|cffffffff----------------------------------------|r")

        if #results == 0 then
            print(PREFIX .. "|cff888888no measurable cpu activity recorded (idle/sleeping).|r")
        else
            local topN = math_min(#results, 15)
            for i = 1, topN do
                local r = results[i]
                local pct = deltaAddonCPU > 0 and (r.diff / deltaAddonCPU * 100) or 0
                print(string_format(PREFIX .. "|cff6600ff#%d|r |cffffffff%-35s|r : |cff00ff88%.2f ms|r (|cffffd100%.1f%%|r)", i, r.name, r.diff, pct))
            end
        end
        print(PREFIX .. "|cffffffff========================================|r")
        print(" ")
    end)
end

-- ---------------------------------------------------------------------------
-- 3. FORCED GARBAGE COLLECTION
-- ---------------------------------------------------------------------------
function sfui.mem.RunGC()
    RefreshAddonMemory(true)
    local beforeLua = collectgarbage("count")

    collectgarbage("collect")

    local afterLua = collectgarbage("count")
    RefreshAddonMemory(true)

    local freedLua = math_max(0, beforeLua - afterLua)

    local msg = string_format("gc collected: freed %s lua memory", FormatKB(freedLua))
    print(PREFIX .. "|cff00ff88" .. msg .. "|r")

    if sfui.mem.gui and sfui.mem.gui:IsShown() then
        if sfui.mem.gui.actionStatusText then
            sfui.mem.gui.actionStatusText:SetText("|cff00ff88" .. msg .. "|r")
        end
        sfui.mem.UpdateGUI(false)
    end
end

-- ---------------------------------------------------------------------------
-- 4. SLEEK, FLAT & MINIMALIST MEMORY GUI (All Lowercase)
-- ---------------------------------------------------------------------------
local frame
local moduleCards = {}
local leaderboardRows = {}
local activeTab = "modules"

local MODULE_SECTIONS = (sfui.GetModuleSections and sfui.GetModuleSections()) or {}
local MODULE_ORDER = (sfui.GetModuleOrder and sfui.GetModuleOrder()) or {}
sfui.mem.MODULE_SECTIONS = MODULE_SECTIONS
sfui.mem.MODULE_ORDER = MODULE_ORDER

function sfui.mem.create_mem_panel()
    if frame then return frame end

    MODULE_SECTIONS = (sfui.GetModuleSections and sfui.GetModuleSections()) or MODULE_SECTIONS
    MODULE_ORDER = (sfui.GetModuleOrder and sfui.GetModuleOrder()) or MODULE_ORDER
    sfui.mem.MODULE_SECTIONS = MODULE_SECTIONS
    sfui.mem.MODULE_ORDER = MODULE_ORDER

    local CreateFlatButton = sfui.common.create_flat_button
    local CreateCloseButton = sfui.common.create_close_button
    local StyleScrollBar = sfui.common.style_scrollbar
    local FRAME_W, FRAME_H = 650, 460

    frame = CreateFrame("Frame", "sfui_mem_frame", UIParent, "BackdropTemplate")
    frame:SetSize(FRAME_W, FRAME_H)
    frame:SetPoint("CENTER")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    if sfui.common and sfui.common.register_special_frame then
        sfui.common.register_special_frame(frame)
    end

    -- Header Frame & Title (Elevated above theme layers)
    local headerFrame = CreateFrame("Frame", nil, frame)
    headerFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    headerFrame:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    headerFrame:SetHeight(30)
    headerFrame:SetFrameLevel((frame:GetFrameLevel() or 1) + 15)
    headerFrame:EnableMouse(false)
    frame.headerFrame = headerFrame
    frame.header = headerFrame

    -- Header Title (Lowercase)
    local title = headerFrame:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightMedium")
    title:SetPoint("TOPLEFT", 12, -8)
    title:SetText("|cff6600ffsfui|r  |cffffffffmemory & diagnostics|r")
    frame.title = title

    -- Close Button
    local close_btn = CreateCloseButton(frame, function() frame:Hide() end, 20)
    close_btn:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    frame.close_btn = close_btn
    frame.closeBtn = close_btn
    frame.close_button = close_btn

    -- -----------------------------------------------------------------------
    -- Row 1: 3 Flat Metric KPI Cards (Lowercase)
    -- -----------------------------------------------------------------------
    local cardW = (FRAME_W - 20 - 12) / 3
    local cardH = 42

    local function CreateKPICard(xOffset, titleText)
        local card = CreateFrame("Frame", nil, frame, "BackdropTemplate")
        card:SetSize(cardW, cardH)
        card:SetPoint("TOPLEFT", 10 + xOffset, -32)
        card:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
        card:SetBackdropColor(0.08, 0.08, 0.11, 0.8)
        card:SetBackdropBorderColor(0, 0, 0, 1)

        local lbl = card:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
        lbl:SetPoint("TOPLEFT", 8, -5)
        lbl:SetText(titleText:lower())
        lbl:SetTextColor(0.55, 0.55, 0.62, 1)

        local val = card:CreateFontString(nil, "OVERLAY", "SfuiFontHighlight")
        val:SetPoint("BOTTOMLEFT", 8, 5)
        val:SetText("--")

        card.valText = val
        return card
    end

    local cardAddon = CreateKPICard(0, "addon memory")
    local cardLua = CreateKPICard(cardW + 6, "lua environment")
    local cardRate = CreateKPICard((cardW + 6) * 2, "allocation rate")
    frame.val_addon = cardAddon.valText
    frame.val_lua = cardLua.valText
    frame.val_rate = cardRate.valText

    -- -----------------------------------------------------------------------
    -- Row 2: Dedicated Button Action Bar (All Lowercase)
    -- -----------------------------------------------------------------------
    local tab_modules = CreateFlatButton(frame, "modules & pools (" .. #MODULE_ORDER .. ")", 135, 22)
    tab_modules:SetPoint("TOPLEFT", 10, -78)

    local tab_profiler = CreateFlatButton(frame, "allocation leaderboard", 135, 22)
    tab_profiler:SetPoint("LEFT", tab_modules, "RIGHT", 4, 0)

    local btn_refresh = CreateFlatButton(frame, "refresh", 60, 22)
    btn_refresh:SetPoint("TOPRIGHT", -10, -78)
    btn_refresh:SetScript("OnClick", function() sfui.mem.UpdateGUI(true) end)


    local btn_gc = CreateFlatButton(frame, "collect gc", 76, 22)
    btn_gc:SetPoint("RIGHT", btn_refresh, "LEFT", -4, 0)
    btn_gc:SetScript("OnClick", function() sfui.mem.RunGC() end)

    local btn_watch30 = CreateFlatButton(frame, "watch 30s", 70, 22)
    btn_watch30:SetPoint("RIGHT", btn_gc, "LEFT", -4, 0)
    btn_watch30:SetScript("OnClick", function() sfui.mem.StartWatcher(30) end)

    local btn_watch10 = CreateFlatButton(frame, "watch 10s", 70, 22)
    btn_watch10:SetPoint("RIGHT", btn_watch30, "LEFT", -4, 0)
    btn_watch10:SetScript("OnClick", function() sfui.mem.StartWatcher(10) end)

    -- -----------------------------------------------------------------------
    -- Row 3: Dedicated Full-Width Status Bar (Unobstructed Room for GC & Profiler Logs)
    -- -----------------------------------------------------------------------
    local statusBar = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    statusBar:SetPoint("TOPLEFT", 10, -104)
    statusBar:SetPoint("TOPRIGHT", -10, -104)
    statusBar:SetHeight(20)
    statusBar:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
    statusBar:SetBackdropColor(0.06, 0.06, 0.09, 0.85)
    statusBar:SetBackdropBorderColor(0, 0, 0, 1)

    local statusPrefix = statusBar:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    statusPrefix:SetPoint("LEFT", 8, 0)
    statusPrefix:SetText("status:")
    statusPrefix:SetTextColor(0.55, 0.55, 0.62, 1)

    local actionStatus = statusBar:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    actionStatus:SetPoint("LEFT", statusPrefix, "RIGHT", 6, 0)
    actionStatus:SetPoint("RIGHT", -8, 0)
    actionStatus:SetJustifyH("LEFT")
    actionStatus:SetText("|cff00ff88ready|r")
    frame.actionStatusText = actionStatus

    -- -----------------------------------------------------------------------
    -- Row 4: Main Content Area (Flat Cards Grid & Flat Table)
    -- -----------------------------------------------------------------------
    local contentBox = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    contentBox:SetPoint("TOPLEFT", 10, -128)
    contentBox:SetPoint("BOTTOMRIGHT", -10, 10)
    contentBox:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
    contentBox:SetBackdropColor(0.06, 0.06, 0.08, 0.85)
    contentBox:SetBackdropBorderColor(0, 0, 0, 1)

    -- -----------------------------------------------------------------------
    -- View 1: Modules Grid (2 Columns, Clean Compact Cards)
    -- -----------------------------------------------------------------------
    local modScroll = CreateFrame("ScrollFrame", "SfuiMemScroll", contentBox, "UIPanelScrollFrameTemplate")
    modScroll:SetPoint("TOPLEFT", 4, -4)
    modScroll:SetPoint("BOTTOMRIGHT", -22, 4)
    modScroll:EnableMouseWheel(true)
    local scrollBar = modScroll.ScrollBar or _G["SfuiMemScrollScrollBar"]
    if scrollBar and StyleScrollBar then
        StyleScrollBar(scrollBar)
    end
    modScroll:SetScript("OnMouseWheel", function(self, delta)
        local sb = self.ScrollBar
        if sb then
            local minVal, maxVal = sb:GetMinMaxValues()
            if maxVal and maxVal > (minVal or 0) then
                local cur = sb:GetValue()
                sb:SetValue(math_max(minVal, math_min(maxVal, cur - delta * 30)))
            end
        end
    end)

    local modChild = CreateFrame("Frame", nil, modScroll)
    local cardGridW = FRAME_W - 48
    local modCardW = (cardGridW - 6) / 2
    local modCardH = 58
    local currentY = 0

    for _, sec in ipairs(MODULE_SECTIONS) do
        local secHeader = CreateFrame("Frame", nil, modChild, "BackdropTemplate")
        secHeader:SetSize(cardGridW, 20)
        secHeader:SetPoint("TOPLEFT", 0, -currentY)
        secHeader:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
        secHeader:SetBackdropColor(0.06, 0.06, 0.09, 0.75)
        secHeader:SetBackdropBorderColor(0.18, 0.12, 0.28, 0.8)

        local secTitle = secHeader:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        secTitle:SetPoint("LEFT", 8, 0)
        secTitle:SetText("|cff6600ff•|r |cffffffff" .. sec.title:lower() .. "|r")

        local secLine = secHeader:CreateTexture(nil, "ARTWORK")
        secLine:SetHeight(1)
        secLine:SetPoint("LEFT", secTitle, "RIGHT", 8, 0)
        secLine:SetPoint("RIGHT", secHeader, "RIGHT", -8, 0)
        secLine:SetColorTexture(0.3, 0.2, 0.45, 0.4)

        currentY = currentY + 24

        for secIdx, key in ipairs(sec.modules) do
            local card = CreateFrame("Frame", nil, modChild, "BackdropTemplate")
            local col = (secIdx - 1) % 2
            local row = math_floor((secIdx - 1) / 2)
            card:SetSize(modCardW, modCardH)
            card:SetPoint("TOPLEFT", col * (modCardW + 6), -(currentY + row * (modCardH + 4)))
            card:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
            card:SetBackdropColor(0.09, 0.09, 0.12, 0.7)
            card:SetBackdropBorderColor(0, 0, 0, 1)

            card.status = card:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
            card.status:SetPoint("TOPRIGHT", -6, -4)
            card.status:SetJustifyH("RIGHT")
            card.status:SetText("|cff888888idle|r")

            card.title = card:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
            card.title:SetPoint("TOPLEFT", 6, -4)
            card.title:SetPoint("RIGHT", card.status, "LEFT", -4)
            card.title:SetJustifyH("LEFT")
            card.title:SetText("|cff00ffff" .. key .. "|r")

            card.line1 = card:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
            card.line1:SetPoint("TOPLEFT", 6, -20)
            card.line1:SetPoint("RIGHT", -6, 0)
            card.line1:SetJustifyH("LEFT")
            card.line1:SetTextColor(0.8, 0.8, 0.85, 1)
            card.line1:SetText("telemetry active")

            card.line2 = card:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
            card.line2:SetPoint("TOPLEFT", 6, -36)
            card.line2:SetPoint("RIGHT", -6, 0)
            card.line2:SetJustifyH("LEFT")
            card.line2:SetTextColor(0.55, 0.55, 0.6, 1)
            card.line2:SetText("pools: ready")

            card:Show()
            moduleCards[key] = card
        end

        local numSecRows = math_ceil(#sec.modules / 2)
        currentY = currentY + numSecRows * (modCardH + 4) + 6
    end

    modChild:SetSize(cardGridW, currentY + 10)
    modChild:SetPoint("TOPLEFT", 0, 0)
    modScroll:SetScrollChild(modChild)
    contentBox.modView = modScroll

    -- -----------------------------------------------------------------------
    -- View 2: Leaderboard View (Lowercase Headers)
    -- -----------------------------------------------------------------------
    local lbFrame = CreateFrame("Frame", nil, contentBox)
    lbFrame:SetAllPoints(contentBox)
    lbFrame:Hide()
    contentBox.lbView = lbFrame

    -- Table Header
    local th = CreateFrame("Frame", nil, lbFrame, "BackdropTemplate")
    th:SetPoint("TOPLEFT", 4, -4)
    th:SetPoint("TOPRIGHT", -4, -4)
    th:SetHeight(22)
    th:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    th:SetBackdropColor(0.12, 0.12, 0.16, 0.9)

    local hRank = th:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    hRank:SetPoint("LEFT", 8, 0)
    hRank:SetText("#")
    hRank:SetTextColor(0.6, 0.6, 0.65, 1)

    local hSource = th:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    hSource:SetPoint("LEFT", 36, 0)
    hSource:SetText("event / update loop")
    hSource:SetTextColor(0.6, 0.6, 0.65, 1)

    local hCalls = th:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    hCalls:SetPoint("LEFT", 260, 0)
    hCalls:SetText("calls")
    hCalls:SetTextColor(0.6, 0.6, 0.65, 1)

    local hTotal = th:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    hTotal:SetPoint("LEFT", 380, 0)
    hTotal:SetText("total allocated")
    hTotal:SetTextColor(0.6, 0.6, 0.65, 1)

    local hMax = th:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    hMax:SetPoint("LEFT", 510, 0)
    hMax:SetText("max spike")
    hMax:SetTextColor(0.6, 0.6, 0.65, 1)

    for i = 1, 12 do
        local row = CreateFrame("Frame", nil, lbFrame, "BackdropTemplate")
        row:SetPoint("TOPLEFT", 4, -28 - ((i - 1) * 22))
        row:SetPoint("TOPRIGHT", -4, -28 - ((i - 1) * 22))
        row:SetHeight(20)
        row:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        row:SetBackdropColor(i % 2 == 0 and 0.08 or 0.06, i % 2 == 0 and 0.08 or 0.06, i % 2 == 0 and 0.1 or 0.08, 0.7)

        row.rank = row:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
        row.rank:SetPoint("LEFT", 8, 0)

        row.name = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        row.name:SetPoint("LEFT", 36, 0)

        row.calls = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        row.calls:SetPoint("LEFT", 260, 0)

        row.total = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        row.total:SetPoint("LEFT", 380, 0)

        row.max = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        row.max:SetPoint("LEFT", 510, 0)

        row:Hide()
        leaderboardRows[i] = row
    end

    local emptyHint = lbFrame:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    emptyHint:SetPoint("CENTER", 0, 0)
    emptyHint:SetTextColor(0.55, 0.55, 0.62, 1)
    emptyHint:SetText("click 'watch 10s' or 'watch 30s' above to profile memory allocations")
    lbFrame.emptyHint = emptyHint
    frame.emptyHint = emptyHint

    -- Tab Switching
    local function SelectTab(tabName, noUpdate)
        activeTab = tabName
        local isMod = (tabName == "modules")
        if isMod then
            contentBox.modView:Show()
            contentBox.lbView:Hide()
        else
            contentBox.modView:Hide()
            contentBox.lbView:Show()
        end

        if sfui.theme and sfui.theme.SetButtonSelected then
            sfui.theme.SetButtonSelected(tab_modules, isMod)
            sfui.theme.SetButtonSelected(tab_profiler, not isMod)
        else
            if tab_modules.SetBackdropColor then
                tab_modules:SetBackdropColor(isMod and 0.4 or 0.12, isMod and 0.0 or 0.12, isMod and 1.0 or 0.16, 0.9)
            end
            if tab_profiler.SetBackdropColor then
                tab_profiler:SetBackdropColor(not isMod and 0.4 or 0.12, not isMod and 0.0 or 0.12, not isMod and 1.0 or 0.16, 0.9)
            end
        end

        if not noUpdate and frame and frame:IsShown() then
            sfui.mem.UpdateGUI(false)
        end
    end
    sfui.mem.SelectTab = SelectTab

    tab_modules:SetScript("OnClick", function() SelectTab("modules") end)
    tab_profiler:SetScript("OnClick", function() SelectTab("profiler") end)
    SelectTab("modules", true)

    frame:SetScript("OnShow", function()
        -- Ensure modules tab is active unless profiler is currently watching
        if not watcherActive and sfui.mem.SelectTab then
            sfui.mem.SelectTab("modules", true)
        end
        sfui.mem.UpdateGUI(true)

        -- Register lightweight 1.0s periodic update (non-blocking, force=false)
        if sfui.events and sfui.events.RegisterUpdate then
            sfui.events.RegisterUpdate("MemGUI", 1.0, function()
                sfui.mem.UpdateGUI(false)
            end)
        end
    end)

    frame:SetScript("OnHide", function()
        if sfui.events and sfui.events.UnregisterUpdate then
            sfui.events.UnregisterUpdate("MemGUI")
        end
    end)

    -- Apply theme styling & register with theme engine AFTER all children and scripts are configured
    if sfui.theme and sfui.theme.ApplyWindowStyle then
        sfui.theme.ApplyWindowStyle(frame)
    end
    if sfui.theme and sfui.theme.RegisterWindow then
        sfui.theme.RegisterWindow(frame, function(f, curPal)
            if f.headerFrame and f.title and curPal and curPal.headerColor then
                f.title:SetTextColor(curPal.headerColor[1], curPal.headerColor[2], curPal.headerColor[3], 1)
            end
        end)
    end

    sfui.mem.gui = frame
    return frame
end

function sfui.mem.UpdateGUI(force)
    if not frame or not frame:IsShown() then return end

    local addonMem = RefreshAddonMemory(force)
    local totalLua = collectgarbage("count")

    local memColor = GetMemColor(addonMem)
    if frame.val_addon then
        frame.val_addon:SetText(memColor .. FormatKB(addonMem) .. "|r")
    end
    if frame.val_lua then
        frame.val_lua:SetText("|cffffffff" .. FormatKB(totalLua) .. "|r")
    end

    if watcherActive then
        local elapsed = GetTime() - watcherStartTime
        local remain = math_max(0, watcherDuration - elapsed)
        if frame.val_rate then frame.val_rate:SetText(string_format("|cff00ffffprofiling (%ds)...|r", math_ceil(remain))) end
        if frame.actionStatusText then frame.actionStatusText:SetText(string_format("|cff00ffffprofiling in progress (%ds left)...|r", math_ceil(remain))) end
        -- While actively profiling, return early to avoid observer effect table allocations
        return
    elseif watcherLastReport then
        local rate = watcherLastReport.addonRate
        local rateColor = rate > 10 and "ff4444" or (rate > 1 and "ffaa00" or "00ff88")
        if frame.val_rate then frame.val_rate:SetText(string_format("|cff%s%.2f kb/s|r", rateColor, rate)) end
        if frame.actionStatusText then frame.actionStatusText:SetText(string_format("|cffaaaaaalast sample: %ds duration|r", math_floor(watcherLastReport.duration + 0.5))) end
    else
        if frame.val_rate then frame.val_rate:SetText("|cff00ff880.00 kb/s|r") end
    end

    -- Update Modules Grid only when modules tab is active
    if activeTab == "modules" then
        local ok, modStats = pcall(sfui.mem.GetModuleStats)
        if ok and type(modStats) == "table" then
            for _, key in ipairs(MODULE_ORDER) do
                local card = moduleCards[key]
                local data = modStats[key]
                if card and data then
                    card.title:SetText("|cff00ffff" .. key .. "|r " .. (data.name and data.name:lower() or ""))
                    card.status:SetText(data.status or "")
                    card.line1:SetText(data.line1 or "")
                    card.line2:SetText(data.line2 or "")
                end
            end
        elseif not ok and frame and frame.actionStatusText then
            frame.actionStatusText:SetText("|cffff4444error scanning modules: " .. tostring(modStats):lower() .. "|r")
        end
    end

    -- Update Leaderboard only when profiler tab is active
    if activeTab == "profiler" then
        local list = watcherLastReport and watcherLastReport.list or {}
        local hasItems = #list > 0
        if frame and frame.emptyHint then
            local hint = frame.emptyHint
            if hasItems then
                hint:SetText("")
                if hint.Hide then hint:Hide() end
            else
                hint:SetText(watcherLastReport and "|cff00ff88zero allocations recorded during sample (system idle)|r" or "click 'watch 10s' or 'watch 30s' above to profile memory allocations")
                if hint.Show then hint:Show() end
            end
        end

        for i = 1, 12 do
            local row = leaderboardRows[i]
            local item = list[i]
            if item then
                row.rank:SetText("#" .. i)
                row.name:SetText(item.name and item.name:lower() or "")
                row.calls:SetText(string_format("%d", item.count))

                local color = "00ff88"
                if item.totalKB > 50 then color = "ff4444"
                elseif item.totalKB > 5 then color = "ffaa00"
                elseif item.totalKB > 0 then color = "ffffaa" end

                row.total:SetText(string_format("|cff%s%s|r", color, FormatKB(item.totalKB)))
                row.max:SetText(string_format("%.1f kb", item.maxKB))
                row:Show()
            else
                row:Hide()
            end
        end
    end
end


function sfui.mem.ToggleGUI()
    local f = sfui.mem.create_mem_panel()
    if not f then return end
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
    end
end

-- ---------------------------------------------------------------------------
-- 5. SLASH COMMAND HANDLER
-- ---------------------------------------------------------------------------
function sfui.mem.HandleSlash(msg)
    local clean = msg and _G.strtrim and _G.strtrim(msg):lower() or (msg and msg:lower() or "")
    local cmd, arg = clean:match("^(%S+)%s*(.*)$")
    cmd = cmd or clean

    if cmd == "gc" or cmd == "clean" or cmd == "collect" then
        sfui.mem.RunGC()
    elseif cmd == "cpu" then
        sfui.mem.StartCPUWatcher(arg)
    elseif cmd == "watch" or cmd == "profile" or cmd == "trace" then
        sfui.mem.StartWatcher(arg)
        local f = sfui.mem.create_mem_panel()
        f:Show()
        if sfui.mem.SelectTab then sfui.mem.SelectTab("profiler") end
    elseif cmd == "stop" then
        if watcherActive then StopWatcher() else print(PREFIX .. "watcher is not running.") end
    elseif cmd == "print" or cmd == "dump" then
        local addonMem = RefreshAddonMemory(true)
        local totalLuaMem = collectgarbage("count")
        local memColor = GetMemColor(addonMem)
        print(" ")
        print(PREFIX .. "|cffffffff========================================|r")
        print(PREFIX .. string_format("|cff00ffffaddon total memory:|r %s%s|r", memColor, FormatKB(addonMem)))
        print(PREFIX .. string_format("|cffaaaaaatotal lua environment:|r |cffffffff%s|r", FormatKB(totalLuaMem)))
        print(PREFIX .. "|cffffffff----------------------------------------|r")
        local modStats = sfui.mem.GetModuleStats()
        for _, sec in ipairs(MODULE_SECTIONS) do
            print(string_format(PREFIX .. "|cff6600ff──|r |cffffffff%s|r |cff444455──────────|r", sec.title))
            for _, key in ipairs(sec.modules) do
                local info = modStats[key]
                if info then
                    print(string_format("|cff6600ff[%s]|r |cffffffff%s|r (%s)", key, info.name and info.name:lower() or "", info.status or ""))
                    if info.line1 then print("   |cff888888•|r " .. info.line1) end
                    if info.line2 then print("   |cff888888•|r " .. info.line2) end
                end
            end
        end
        print(PREFIX .. "|cffffffff========================================|r")
        print(" ")
    else
        sfui.mem.ToggleGUI()
    end
end

local _memDebug = {}
function sfui.mem_debug_info()
    _memDebug.guiCreated    = sfui.mem.gui ~= nil
    _memDebug.guiShown      = (sfui.mem.gui and sfui.mem.gui:IsShown()) and true or false
    _memDebug.watcherActive = watcherActive
    _memDebug.cachedMemKB   = cachedAddonMem
    return _memDebug
end
sfui.mem.GetDebugInfo = sfui.mem_debug_info
sfui.mem.hidden = true

if sfui.RegisterModule then
    sfui.mem.OnSettingsChanged = function()
        if sfui.mem.gui and sfui.mem.gui:IsShown() then
            sfui.mem.UpdateGUI()
        end
    end
    sfui.RegisterModule("mem", sfui.mem)
end

