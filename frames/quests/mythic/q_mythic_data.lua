local addonName, addon = ...
sfui                   = sfui or {}
sfui.mythic            = sfui.mythic or {}

-- ─── Non-Retail Hibernation Guard ────────────────────────────
if not (sfui.compat and sfui.compat.has and sfui.compat.has.mythic_plus) then
    function sfui.mythic.IsActive() return false end

    function sfui.mythic.IsMythicMode() return false end

    function sfui.mythic.IsDungeonMode() return false end

    function sfui.mythic.IsEnabled() return false end

    function sfui.mythic.SetEnabled() end

    function sfui.mythic.SetLocked() end

    function sfui.mythic.ResetPosition() end

    function sfui.mythic.ShowPreview() end

    function sfui.mythic.HidePreview() end

    function sfui.mythic_debug_info()
        return {
            spellPool = 0,
            currencyPool = 0,
            deathPool = 0,
            playerList = 0,
            badgePool = 0,
            spellTooltips = 0,
        }
    end

    return
end

-- ─── Config ────────────────────────────────────────────────
local g                                                   = sfui.config
local mcfg                                                = g.mythic or {}

-- ─── Localize C-APIs ──────────────────────────────────────
local CreateFrame                                         = _G.CreateFrame
local UIParent                                            = _G.UIParent
local C_Timer                                             = _G.C_Timer
local C_ChallengeMode                                     = _G.C_ChallengeMode
local C_Scenario                                          = _G.C_Scenario
local C_ScenarioInfo                                      = _G.C_ScenarioInfo
local C_DelvesUI                                          = _G.C_DelvesUI
local C_UIWidgetManager                                   = _G.C_UIWidgetManager
local C_Spell                                             = _G.C_Spell
local C_GossipInfo                                        = _G.C_GossipInfo
local C_Reputation                                        = _G.C_Reputation
local C_MajorFactions                                     = _G.C_MajorFactions
local BreakUpLargeNumbers                                 = _G.BreakUpLargeNumbers or function(n) return tostring(n) end
local GetWorldElapsedTime                                 = _G.GetWorldElapsedTime
local GameTooltip                                         = sfui.common.get_tooltip()
local sfui_api                                            = sfui.api
local common                                              = sfui.common
local issecretvalue                                       = sfui.common.issecretvalue
local math_max, math_min, math_floor, math_ceil, math_abs = math.max, math.min, math.floor, math.ceil, math.abs
local string_format                                       = string.format
local wipe                                                = sfui.safety.wipe
local ipairs, pairs, type, tonumber, tostring             =
    ipairs, pairs, type, tonumber, tostring

-- ─── Layout Constants ─────────────────────────────────────
local HUD_W                                               = mcfg.width or 280
local HUD_PAD                                             = 8
local TICKER_RATE                                         = 0.5 -- 2 Hz relaxed timer ticker

-- ─── Color Table (used only in BuildHUDFrame — unpack is fine there) ─
local COLORS                                              = {
    cyan      = { 0.00, 1.00, 1.00, 1 },
    white     = { 1.00, 1.00, 1.00, 1 },
    dim       = { 0.50, 0.50, 0.50, 1 },
    bg        = { 0.05, 0.05, 0.05, 0.88 },
    bar_fill  = { 0.00, 1.00, 1.00, 0.80 },
    bar_bg    = { 0.10, 0.10, 0.10, 0.90 },
    forces    = { 0.40, 0.00, 1.00, 0.85 },
    companion = { 0.90, 0.65, 0.20, 0.85 }, -- Amber/gold for Delve Companion EXP
}

-- ─── Pre-unpacked Color Scalars ───────────────────────────
-- Avoids unpack() vararg allocation on every hot-path call.
-- Named with a CLR_ prefix to distinguish from the COLORS table.
local CLR_GREEN_R, CLR_GREEN_G, CLR_GREEN_B               = 0.20, 1.00, 0.40
local CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B               = 1.00, 1.00, 1.00
local CLR_DIM_R, CLR_DIM_G, CLR_DIM_B                     = 0.50, 0.50, 0.50
local CLR_ONTIME_R, CLR_ONTIME_G, CLR_ONTIME_B            = 0.00, 1.00, 1.00
local CLR_YELLOW_R, CLR_YELLOW_G, CLR_YELLOW_B            = 1.00, 0.82, 0.00
local CLR_RED_R, CLR_RED_G, CLR_RED_B                     = 1.00, 0.25, 0.25
local CLR_OVTM_R, CLR_OVTM_G, CLR_OVTM_B                  = 1.00, 0.20, 0.20

-- ─── Hoisted Constants ────────────────────────────────────
-- Difficulty abbreviation map — allocated once, reused in InitDungeon.
local DIFF_ABBR                                           = { Mythic = "M", Heroic = "H", Normal = "N", Timewalking =
"TW" }
local EMPTY_TABLE                                         = {}

-- ─── Helpers ──────────────────────────────────────────────
local function DeathSortComparator(a, b)
    if a.count ~= b.count then
        return a.count > b.count
    end
    return (a.name or "") < (b.name or "")
end

local FormatTime = common.format_timer_clock


local function MakeText(parent, fontObj, r, g2, b, a, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", fontObj or "SfuiFontNormal")
    sfui.common.clear_font_shadow(fs)
    if r then fs:SetTextColor(r, g2, b, a or 1) end
    if justify then fs:SetJustifyH(justify) end
    return fs
end

local function MakeStatusBar(parent, fill, bg)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture("Interface/Buttons/WHITE8X8")
    bar:SetStatusBarColor(unpack(fill or COLORS.bar_fill))
    local bgT = bar:CreateTexture(nil, "BACKGROUND")
    bgT:SetTexture("Interface/Buttons/WHITE8X8")
    bgT:SetVertexColor(unpack(bg or COLORS.bar_bg))
    bgT:SetAllPoints(bar)
    bar.bgT = bgT
    return bar
end

local function MakeSep(parent)
    local sep = parent:CreateTexture(nil, "ARTWORK")
    sep:SetTexture("Interface/Buttons/WHITE8X8")
    sep:SetVertexColor(0.3, 0.3, 0.3, 0.6)
    sep:SetHeight(1)
    return sep
end

-- ─── State ────────────────────────────────────────────────
-- _mode: nil = hidden, "mythic" = M+, "dungeon" = dungeon/delve/scenario
sfui.mythic._internal = sfui.mythic._internal or {}
local I = sfui.mythic._internal
local S = {
    _mode            = nil,
    _isPreview       = false,
    _tickerActive    = false,
    _timerID         = nil,
    _timeLimit       = 0,
    _forcesSplitTime = nil,
    _currentMapID    = nil,
    _currentLevel    = nil,
    _currentBestRun  = nil,
    _runCompleted    = false,
    _lastBossCount   = 0,
    _lastTimerPhase  = -1,
    _lastTimerText   = "",
    _lastChestText   = "",
    _lastDeaths      = -1,
    _lastTimeLost    = -1,
    _lastResText     = "",
    _lastResCharges  = -1,
    _lastResSec      = -1,
    _isRaid          = false,
    MF               = nil,
}
I.state = S
local _bossSplits      = {}

-- ─── Objective Description Cleaning ──────────────────────
local function CleanObjectiveName(rawName)
    if not rawName or rawName == "" then return "" end
    if issecretvalue and issecretvalue(rawName) then return rawName end

    -- Strip trailing " defeated", " slain", " killed", " completed"
    local cleaned = rawName:gsub("%s+[Dd]efeated%s*$", "")
    cleaned = cleaned:gsub("%s+[Ss]lain%s*$", "")
    cleaned = cleaned:gsub("%s+[Kk]illed%s*$", "")
    cleaned = cleaned:gsub("%s+[Cc]ompleted%s*$", "")

    -- Strip leading "Defeat ", "Slay ", "Kill ", "Complete "
    cleaned = cleaned:gsub("^[Dd]efeat%s+", "")
    cleaned = cleaned:gsub("^[Ss]lay%s+", "")
    cleaned = cleaned:gsub("^[Kk]ill%s+", "")
    cleaned = cleaned:gsub("^[Cc]omplete%s+", "")

    -- Strip trailing whitespace
    cleaned = cleaned:gsub("%s+$", "")
    return (cleaned ~= "" and cleaned) or rawName
end

-- ─── Personal Best (PB) & Target Time Helpers ────────────
local function GetCurrentSeasonID()
    if C_MythicPlus and C_MythicPlus.GetCurrentSeason then
        local sID = C_MythicPlus.GetCurrentSeason()
        if sID and sID > 0 then return sID end
    end
    return 1
end

local function SyncBlizzardRunHistory()
    if not C_MythicPlus or not C_MythicPlus.GetRunHistory then return end
    local history = C_MythicPlus.GetRunHistory(true, true)
    if not history or #history == 0 then return end

    local seasonID = GetCurrentSeasonID()
    SfuiDB = SfuiDB or {}
    SfuiDB.mythicBestTimes = SfuiDB.mythicBestTimes or {}
    SfuiDB.mythicBestTimes[seasonID] = SfuiDB.mythicBestTimes[seasonID] or {}

    for _, run in ipairs(history) do
        local mapID = run.mapChallengeModeID
        local level = run.level
        local duration = run.durationSec
        local completed = run.completed
        if mapID and level and duration and duration > 0 and completed then
            local mapData = SfuiDB.mythicBestTimes[seasonID][mapID]
            if not mapData then
                mapData = {}
                SfuiDB.mythicBestTimes[seasonID][mapID] = mapData
            end
            local existing = mapData[level]
            if not existing or not existing.duration or (duration < existing.duration) then
                mapData[level] = {
                    duration = duration,
                    level = level,
                    splits = existing and existing.splits or nil,
                    forces = existing and existing.forces or nil,
                }
            end
        end
    end
end

local function SaveCompletedRunRecord()
    if not S._currentMapID or not S._currentLevel then return end
    local seasonID = GetCurrentSeasonID()
    SfuiDB = SfuiDB or {}
    SfuiDB.mythicBestTimes = SfuiDB.mythicBestTimes or {}
    SfuiDB.mythicBestTimes[seasonID] = SfuiDB.mythicBestTimes[seasonID] or {}
    SfuiDB.mythicBestTimes[seasonID][S._currentMapID] = SfuiDB.mythicBestTimes[seasonID][S._currentMapID] or {}

    local mapData = SfuiDB.mythicBestTimes[seasonID][S._currentMapID]
    local existing = mapData[S._currentLevel] or {}

    local savedSplits = {}
    for k, v in pairs(_bossSplits) do
        savedSplits[k] = v
    end

    local curDur = existing.duration
    if not curDur and S._timerID and GetWorldElapsedTime then
        local _, el = GetWorldElapsedTime(S._timerID)
        if el and el > 0 then curDur = el end
    end

    mapData[S._currentLevel] = {
        duration = curDur,
        level = S._currentLevel,
        splits = savedSplits,
        forces = S._forcesSplitTime or existing.forces,
    }
end

local function GetBestRun(mapID, currentLevel)
    if not mapID or mapID <= 0 then return nil end
    local seasonID = GetCurrentSeasonID()
    if not SfuiDB or not SfuiDB.mythicBestTimes or not SfuiDB.mythicBestTimes[seasonID] then
        return nil
    end
    local mapData = SfuiDB.mythicBestTimes[seasonID][mapID]
    if not mapData then return nil end

    -- 1. Exact level match
    if currentLevel and mapData[currentLevel] and mapData[currentLevel].duration then
        return mapData[currentLevel]
    end

    -- 2. Lower key levels (descending from currentLevel - 1 down to 2)
    if currentLevel and currentLevel > 2 then
        for lvl = currentLevel - 1, 2, -1 do
            if mapData[lvl] and mapData[lvl].duration then
                return mapData[lvl]
            end
        end
    end

    -- 3. Any best run for this map (overall fastest in-time)
    local best = nil
    for lvl, data in pairs(mapData) do
        if type(data) == "table" and data.duration then
            if not best or data.duration < best.duration then
                best = data
            end
        end
    end
    return best
end

-- Per-run cached values — reset in InitRun/InitDungeon

local _playerList     = {} -- list of { unit = ..., guid = ..., name = ..., class = ... }
local _playerClasses  = {} -- Name -> Class
local _playerDeaths   = {} -- Name -> deathCount

local function CacheGroupMembers()
    wipe(_playerClasses)
    local idx = 0

    local pGUID = UnitGUID("player")
    local pName = UnitName("player")
    local pClass = sfui.common.get_player_class()
    if pGUID and pName then
        idx = idx + 1
        local entry = _playerList[idx]
        if not entry then
            entry = {}; _playerList[idx] = entry
        end
        entry.unit = "player"; entry.guid = pGUID; entry.name = pName; entry.class = pClass
        _playerClasses[pName] = pClass
    end
    for i = 1, 4 do
        local unit = "party" .. i
        local guid = UnitGUID(unit)
        local name = UnitName(unit)
        local _, class = UnitClass(unit)
        if issecretvalue(guid) then guid = nil end
        if issecretvalue(name) then name = nil end
        if issecretvalue(class) then class = nil end
        if guid and name then
            idx = idx + 1
            local entry = _playerList[idx]
            if not entry then
                entry = {}; _playerList[idx] = entry
            end
            entry.unit = unit; entry.guid = guid; entry.name = name; entry.class = class
            if class then
                _playerClasses[name] = class
            end
        end
    end
    -- Nil out stale entries beyond current count
    for i = idx + 1, #_playerList do
        _playerList[i] = nil
    end
end


-- ─── Public API ───────────────────────────────────────────
function sfui.mythic.IsActive() return S._mode ~= nil end

function sfui.mythic.IsMythicMode() return S._mode == "mythic" end

function sfui.mythic.IsDungeonMode() return S._mode == "dungeon" end

function sfui.mythic.IsEnabled()
    if SfuiDB and SfuiDB.mythicHudEnabled ~= nil then
        return SfuiDB.mythicHudEnabled
    end
    return mcfg.enabled ~= false
end

-- ─── Static Pools for Delve / Nemesis Structures ─────────
local staticDelveInfo      = {
    isDelve = true,
    name = nil,
    tierText = nil,
    isBountiful = false,
    bountyTooltip = nil,
    livesText = nil,
    livesRemaining = nil,
    livesTooltip = nil,
    livesIcon = nil,
    currencies = {},
    spells = {},
}
local staticNemesisInfo    = {
    hasNemesis = false,
    isDone = false,
    text = nil,
    current = nil,
    total = nil,
    tooltip = nil,
    icon = nil,
}
local staticWidgetSetIDs   = {}
local staticWidgetIDs      = {}
local currencyPool         = {}
local spellPool            = {}
local staticDeathBreakdown = {}
local deathBreakdownPool   = {}
local staticForcesInfo     = {}
local MAX_DELVE_POOL_SIZE  = 30

local function ReleaseDelveSubTables(info)
    local currs = info.currencies
    for i = 1, #currs do
        local c = currs[i]
        wipe(c)
        if #currencyPool < MAX_DELVE_POOL_SIZE then
            currencyPool[#currencyPool + 1] = c
        end
    end
    wipe(currs)

    local spells = info.spells
    for i = 1, #spells do
        local s = spells[i]
        wipe(s)
        if #spellPool < MAX_DELVE_POOL_SIZE then
            spellPool[#spellPool + 1] = s
        end
    end
    wipe(spells)
end

-- ─── Delve Info Extraction ────────────────────────────────
local spellTooltipCache = {}

local function GetSpellTooltipText(spellID)
    if not spellID then return "" end
    local cached = spellTooltipCache[spellID]
    if cached ~= nil then return cached end

    local result = ""
    if C_TooltipInfo and C_TooltipInfo.GetSpellByID then
        local data = C_TooltipInfo.GetSpellByID(spellID)
        if data and data.lines then
            local textParts = {}
            for _, line in ipairs(data.lines) do
                if line.leftText and not issecretvalue(line.leftText) and line.leftText ~= "" then
                    textParts[#textParts + 1] = line.leftText
                end
            end
            if #textParts > 0 then
                result = table.concat(textParts, " ")
            end
        end
    end
    if result == "" and C_Spell and C_Spell.GetSpellDescription then
        local desc = C_Spell.GetSpellDescription(spellID)
        if desc and not issecretvalue(desc) and desc ~= "" then
            result = desc
        end
    end
    spellTooltipCache[spellID] = result
    return result
end

local function GetDelveInfo()
    local scenName, scenType = nil, nil
    if C_Scenario and C_Scenario.GetInfo then
        local n, _, _, _, _, _, _, _, _, t = C_Scenario.GetInfo()
        scenName, scenType = n, t
    end

    local isTiered = (C_ScenarioInfo and C_ScenarioInfo.IsTieredEntranceScenario and C_ScenarioInfo.IsTieredEntranceScenario())
    local inDelve = (scenType == 8)
        or (C_DelvesUI and C_DelvesUI.HasActiveDelve and C_DelvesUI.HasActiveDelve())
        or isTiered
    if not inDelve then
        return nil
    end

    local delveInfo = staticDelveInfo
    ReleaseDelveSubTables(delveInfo)
    local isLabyrinth = (scenName and scenName:lower():find("labyrinth"))
        or (C_DelvesUI and C_DelvesUI.GetTieredEntranceType and C_DelvesUI.GetTieredEntranceType() == 4)
    delveInfo.isLabyrinth = isLabyrinth
    delveInfo.name = scenName or (isLabyrinth and "Labyrinth" or "Delve")
    delveInfo.tierText = nil
    delveInfo.isBountiful = false
    delveInfo.bountyTooltip = nil
    delveInfo.livesText = nil
    delveInfo.livesRemaining = nil
    delveInfo.livesTooltip = nil
    delveInfo.livesIcon = nil

    wipe(staticWidgetSetIDs)
    if C_Scenario and C_Scenario.GetStepInfo then
        local _, _, _, _, _, _, _, _, _, _, _, stepWidgetSetID = C_Scenario.GetStepInfo()
        if stepWidgetSetID and stepWidgetSetID > 0 then
            table.insert(staticWidgetSetIDs, stepWidgetSetID)
        end
    end
    table.insert(staticWidgetSetIDs, 252)
    table.insert(staticWidgetSetIDs, 514)
    if C_DelvesUI and C_DelvesUI.GetDelveEntranceBackgroundWidgetSetID then
        local bgSet = C_DelvesUI.GetDelveEntranceBackgroundWidgetSetID()
        if bgSet then table.insert(staticWidgetSetIDs, bgSet) end
    end
    if C_UIWidgetManager then
        if C_UIWidgetManager.GetObjectiveTrackerWidgetSetID then
            local id = C_UIWidgetManager.GetObjectiveTrackerWidgetSetID()
            if id then table.insert(staticWidgetSetIDs, id) end
        end
        if C_UIWidgetManager.GetTopCenterWidgetSetID then
            local id = C_UIWidgetManager.GetTopCenterWidgetSetID()
            if id then table.insert(staticWidgetSetIDs, id) end
        end
        if C_UIWidgetManager.GetBelowMinimapWidgetSetID then
            local id = C_UIWidgetManager.GetBelowMinimapWidgetSetID()
            if id then table.insert(staticWidgetSetIDs, id) end
        end
    end

    wipe(staticWidgetIDs)
    local foundWidget = nil
    if C_UIWidgetManager then
        for _, setID in ipairs(staticWidgetSetIDs) do
            if C_UIWidgetManager.GetAllWidgetsBySetID then
                local widgets = C_UIWidgetManager.GetAllWidgetsBySetID(setID)
                if widgets then
                    for _, w in ipairs(widgets) do
                        local wID = (type(w) == "table" and w.widgetID) or w
                        if wID then
                            table.insert(staticWidgetIDs, wID)
                            if not foundWidget and C_UIWidgetManager.GetScenarioHeaderDelvesWidgetVisualizationInfo then
                                local vis = C_UIWidgetManager.GetScenarioHeaderDelvesWidgetVisualizationInfo(wID)
                                if vis and vis.shownState ~= (_G.Enum and _G.Enum.WidgetShownState and _G.Enum.WidgetShownState.Hidden) then
                                    foundWidget = vis
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    if foundWidget then
        if foundWidget.headerText and not issecretvalue(foundWidget.headerText) and foundWidget.headerText ~= "" then
            delveInfo.name = foundWidget.headerText
        end
        if foundWidget.tierText and not issecretvalue(foundWidget.tierText) then
            delveInfo.tierText = foundWidget.tierText
        end

        if foundWidget.rewardInfo and foundWidget.rewardInfo.shownState ~= (_G.Enum and _G.Enum.UIWidgetRewardShownState and _G.Enum.UIWidgetRewardShownState.Hidden) then
            delveInfo.isBountiful = true
            local rTooltip = (foundWidget.rewardInfo.shownState == 1) and foundWidget.rewardInfo.earnedTooltip or
                foundWidget.rewardInfo.unearnedTooltip
            if rTooltip and not issecretvalue(rTooltip) then
                delveInfo.bountyTooltip = rTooltip
            end
        end

        if foundWidget.currencies then
            for _, c in ipairs(foundWidget.currencies) do
                local cText = (c.text and not issecretvalue(c.text)) and c.text or nil
                local cTooltip = (c.tooltip and not issecretvalue(c.tooltip)) and c.tooltip or ""
                local cLeading = (c.leadingText and not issecretvalue(c.leadingText)) and c.leadingText or ""
                if (cText and cText ~= "") or (c.iconFileID and c.iconFileID > 0) then
                    local isLives = false
                    local tt = cTooltip:lower()
                    if tt:find("reinforcement") or tt:find("live") or tt:find("revive") or tt:find("death") or tt:find("life") then
                        isLives = true
                    elseif cText and tonumber(cText) and not tostring(cText):find("/") and tonumber(cText) <= 5 and not delveInfo.livesText then
                        isLives = true
                    end

                    if isLives then
                        delveInfo.livesText = cText
                        delveInfo.livesRemaining = cText and tonumber(tostring(cText):match("(%d+)")) or nil
                        delveInfo.livesTooltip = cTooltip ~= "" and cTooltip or nil
                        delveInfo.livesIcon = c.iconFileID
                    else
                        local curObj = table.remove(currencyPool) or {}
                        curObj.icon = c.iconFileID
                        curObj.text = cText or ""
                        curObj.leadingText = cLeading
                        curObj.tooltip = cTooltip ~= "" and cTooltip or nil
                        table.insert(delveInfo.currencies, curObj)
                    end
                end
            end
        end

        if foundWidget.spells then
            for _, s in ipairs(foundWidget.spells) do
                if s.spellID and s.shownState ~= (_G.Enum and _G.Enum.WidgetShownState and _G.Enum.WidgetShownState.Hidden) then
                    local spObj = table.remove(spellPool) or {}
                    spObj.spellID = s.spellID
                    spObj.text = (s.text and not issecretvalue(s.text)) and s.text or ""
                    spObj.stack = (s.stackDisplay and s.stackDisplay > 0 and s.stackDisplay) or nil
                    spObj.showAsEarned = s.showAsEarned
                    local sTooltip = (s.tooltip and not issecretvalue(s.tooltip) and s.tooltip ~= "") and s.tooltip or
                    nil
                    local tt = sTooltip or GetSpellTooltipText(s.spellID)
                    spObj.tooltip = (tt and not issecretvalue(tt) and tt ~= "") and tt or nil
                    table.insert(delveInfo.spells, spObj)
                end
            end
        end
    end

    -- Fallbacks for Tier
    if not delveInfo.tierText and C_DelvesUI then
        if C_DelvesUI.GetActiveDelveTier then
            local tierInfo = C_DelvesUI.GetActiveDelveTier()
            if tierInfo and tierInfo.tier then
                delveInfo.tierText = tostring(tierInfo.tier)
            end
        end
        if not delveInfo.tierText and C_DelvesUI.GetWorldTierDifficultyForActivePlayer then
            local tier = C_DelvesUI.GetWorldTierDifficultyForActivePlayer()
            if tier and tier > 0 then
                delveInfo.tierText = tostring(tier)
            end
        end
    end

    -- Fallback active spells
    if #delveInfo.spells == 0 and C_ScenarioInfo and C_ScenarioInfo.GetTieredEntranceActiveSpells then
        local activeSpells = C_ScenarioInfo.GetTieredEntranceActiveSpells()
        if activeSpells then
            for _, sID in ipairs(activeSpells) do
                local spObj = table.remove(spellPool) or {}
                spObj.spellID = sID
                spObj.tooltip = GetSpellTooltipText(sID)
                table.insert(delveInfo.spells, spObj)
            end
        end
    end

    return delveInfo
end

-- ─── Delve Companion Information ──────────────────────────
local staticCompanionInfo = {
    name = "",
    factionID = 0,
    level = 0,
    maxLevel = 0,
    currentXP = 0,
    nextLevelXP = 0,
    isMaxLevel = false,
    pct = 0,
    description = nil,
}

local function GetDelveCompanionInfo()
    if not (C_DelvesUI or C_GossipInfo or C_MajorFactions or C_Reputation) then return nil end

    local companionID = nil
    local companionFactionID = nil

    -- 1. Primary: Delves Season Faction -> playerCompanionID -> GetFactionForCompanion
    if C_DelvesUI and C_DelvesUI.GetDelvesFactionForSeason and C_MajorFactions and C_MajorFactions.GetMajorFactionData then
        local seasonFactionID = C_DelvesUI.GetDelvesFactionForSeason()
        if seasonFactionID and seasonFactionID > 0 then
            local mData = C_MajorFactions.GetMajorFactionData(seasonFactionID)
            if mData and mData.playerCompanionID and mData.playerCompanionID > 0 then
                companionID = mData.playerCompanionID
                if C_DelvesUI.GetFactionForCompanion then
                    local fID = C_DelvesUI.GetFactionForCompanion(companionID)
                    if fID and fID > 0 then
                        companionFactionID = fID
                    end
                end
            end
        end
    end

    -- 2. Secondary: Scan MajorFactions with active Journey Tracks
    if not companionFactionID and C_MajorFactions and C_MajorFactions.GetMajorFactionIDs then
        local fIDs = C_MajorFactions.GetMajorFactionIDs()
        if fIDs then
            for _, mfID in ipairs(fIDs) do
                local isJourney = C_MajorFactions.ShouldUseJourneyRewardTrack and
                C_MajorFactions.ShouldUseJourneyRewardTrack(mfID)
                if isJourney then
                    local data = C_MajorFactions.GetMajorFactionData(mfID)
                    if data and data.playerCompanionID and data.playerCompanionID > 0 then
                        companionID = data.playerCompanionID
                        if C_DelvesUI and C_DelvesUI.GetFactionForCompanion then
                            local fID = C_DelvesUI.GetFactionForCompanion(companionID)
                            if fID and fID > 0 then
                                companionFactionID = fID
                                break
                            end
                        end
                    end
                end
            end
        end
    end

    -- 3. Tertiary: C_DelvesUI.GetCompanionInfoForActivePlayer
    if not companionFactionID and C_DelvesUI and C_DelvesUI.GetCompanionInfoForActivePlayer then
        local cID = C_DelvesUI.GetCompanionInfoForActivePlayer()
        if cID and cID > 0 then
            companionID = cID
            if C_DelvesUI.GetFactionForCompanion then
                local fID = C_DelvesUI.GetFactionForCompanion(cID)
                if fID and fID > 0 then companionFactionID = fID end
            end
        end
    end

    -- 4. Quaternary: Call GetFactionForCompanion with nil (engine defaults to active season companion)
    if not companionFactionID and C_DelvesUI and C_DelvesUI.GetFactionForCompanion then
        local fID = C_DelvesUI.GetFactionForCompanion()
        if fID and fID > 0 then
            companionFactionID = fID
        end
    end

    if not companionFactionID and not companionID then return nil end

    local name, currentLevel, maxLevel, currentXP, nextLevelXP, isMaxLevel, description = "companion", 0, 0, 0, 1, false,
        nil

    -- Check Friendship Reputation
    if companionFactionID and C_GossipInfo and C_GossipInfo.GetFriendshipReputation then
        local repInfo = C_GossipInfo.GetFriendshipReputation(companionFactionID)
        local rankInfo = C_GossipInfo.GetFriendshipReputationRanks and
        C_GossipInfo.GetFriendshipReputationRanks(companionFactionID)
        if repInfo and repInfo.friendshipFactionID and repInfo.friendshipFactionID > 0 then
            currentLevel = rankInfo and rankInfo.currentLevel or (repInfo.reaction or 0)
            maxLevel = rankInfo and rankInfo.maxLevel or 0
            if repInfo.nextThreshold and repInfo.nextThreshold > 0 then
                currentXP = math_max(0, (repInfo.standing or 0) - (repInfo.reactionThreshold or 0))
                nextLevelXP = math_max(1, (repInfo.nextThreshold or 0) - (repInfo.reactionThreshold or 0))
                isMaxLevel = false
            else
                isMaxLevel = true
                currentXP = 1
                nextLevelXP = 1
            end
            if maxLevel > 0 and currentLevel >= maxLevel then
                isMaxLevel = true
            end
            local fData = C_Reputation and C_Reputation.GetFactionDataByID and
            C_Reputation.GetFactionDataByID(companionFactionID)
            name = fData and fData.name or (rankInfo and rankInfo.name) or repInfo.name or name
            description = fData and fData.description or nil
        end
    end

    -- Check Major Faction / Renown if level is still 0
    if currentLevel == 0 and companionFactionID and C_MajorFactions and C_MajorFactions.IsMajorFaction and C_MajorFactions.IsMajorFaction(companionFactionID) then
        local mData = C_MajorFactions.GetMajorFactionData(companionFactionID)
        if mData then
            name = mData.name or name
            currentLevel = mData.renownLevel or 0
            maxLevel = mData.maxLevel or 0
            currentXP = mData.renownReputationEarned or 0
            nextLevelXP = mData.renownLevelThreshold or 2500
            isMaxLevel = (maxLevel > 0 and currentLevel >= maxLevel) or (mData.renownLevel >= mData.maxLevel)
        end
    end

    if currentLevel == 0 and currentXP == 0 and not isMaxLevel then
        return nil
    end

    local c = staticCompanionInfo
    c.name = string.lower(name)
    c.factionID = companionFactionID or 0
    c.level = currentLevel
    c.maxLevel = maxLevel
    c.currentXP = currentXP
    c.nextLevelXP = nextLevelXP
    c.isMaxLevel = isMaxLevel
    c.pct = isMaxLevel and 100 or math_min(100, math_max(0, (currentXP / nextLevelXP) * 100))
    c.description = description

    return c
end

local _criteriaReuseTable = {}

local function GetCriteriaInfoSafe(criteriaIndex, stepID)
    if C_ScenarioInfo and C_ScenarioInfo.GetCriteriaInfo then
        local info = C_ScenarioInfo.GetCriteriaInfo(criteriaIndex)
        if info and (info.description or info.quantity or info.totalQuantity) then
            info.description = info.description or info.criteriaString or info.string
            return info
        end
    end
    if stepID and C_ScenarioInfo and C_ScenarioInfo.GetCriteriaInfoByStep then
        local info = C_ScenarioInfo.GetCriteriaInfoByStep(stepID, criteriaIndex)
        if info and (info.description or info.quantity or info.totalQuantity) then
            info.description = info.description or info.criteriaString or info.string
            return info
        end
    end
    if C_Scenario and C_Scenario.GetCriteriaInfo then
        local desc, cType, comp, quant, totQuant, flags, assetID, quantStr, critID, dur, el, isWeight = C_Scenario
        .GetCriteriaInfo(criteriaIndex)
        if desc and desc ~= "" then
            local t              = _criteriaReuseTable
            t.description        = desc
            t.criteriaType       = cType
            t.completed          = comp
            t.quantity           = quant
            t.totalQuantity      = totQuant
            t.flags              = flags
            t.assetID            = assetID
            t.quantityString     = quantStr
            t.criteriaID         = critID
            t.duration           = dur
            t.elapsed            = el
            t.isWeightedProgress = isWeight
            return t
        end
    end
    if stepID and C_Scenario and C_Scenario.GetCriteriaInfoByStep then
        local desc, cType, comp, quant, totQuant, flags, assetID, quantStr, critID, dur, el, isWeight = C_Scenario
        .GetCriteriaInfoByStep(stepID, criteriaIndex)
        if desc and desc ~= "" then
            local t              = _criteriaReuseTable
            t.description        = desc
            t.criteriaType       = cType
            t.completed          = comp
            t.quantity           = quant
            t.totalQuantity      = totQuant
            t.flags              = flags
            t.assetID            = assetID
            t.quantityString     = quantStr
            t.criteriaID         = critID
            t.duration           = dur
            t.elapsed            = el
            t.isWeightedProgress = isWeight
            return t
        end
    end
    return nil
end

local function GetCriteriaProgress(info)
    if not info then return 0, nil, nil end

    local qStr = info.quantityString
    local q = tonumber(info.quantity) or 0
    local tot = tonumber(info.totalQuantity) or 0

    local percent = nil
    local curCount = nil
    local maxCount = nil

    -- 1. Check for fraction in quantityString: e.g. "108/240", "108 / 240"
    if qStr and not issecretvalue(qStr) then
        local cMatch, tMatch = qStr:match("(%d+)%s*/%s*(%d+)")
        if cMatch and tMatch then
            curCount = tonumber(cMatch)
            maxCount = tonumber(tMatch)
            if maxCount and maxCount > 0 and curCount then
                percent = (curCount / maxCount) * 100
            end
        end
    end

    -- 2. Extract numeric current count from quantityString (strip %) or info.quantity
    local rawCurrent = nil
    if qStr and not issecretvalue(qStr) and not curCount then
        local cleaned = qStr:gsub("%%", "")
        rawCurrent = tonumber(cleaned:match("(%d+%.?%d*)"))
    end
    if not rawCurrent or rawCurrent == 0 then
        if q and q > 0 then
            rawCurrent = q
        else
            rawCurrent = rawCurrent or 0
        end
    end

    -- 3. Calculate percent and counts based on totalQuantity
    if not percent then
        if tot == 1000 and rawCurrent > 0 then
            -- 0.1% widget precision (0 - 1000)
            percent = rawCurrent / 10
        elseif tot == 10000 and rawCurrent > 0 then
            -- 0.01% widget precision (0 - 10000)
            percent = rawCurrent / 100
        elseif tot > 0 then
            -- Standard total: in M+ this is total enemy forces count (e.g. 240, 320, 550)
            -- Or in Delves / Scenarios this is 100.
            maxCount = tot
            curCount = math_min(maxCount, math_max(0, rawCurrent))
            percent = (curCount / maxCount) * 100
        else
            -- No totalQuantity provided: check for % in quantityString
            if qStr and not issecretvalue(qStr) then
                local pMatch = qStr:match("(%d+%.?%d*)%%")
                if pMatch then
                    percent = tonumber(pMatch)
                end
            end
            if not percent then
                percent = rawCurrent
            end
        end
    end

    -- If criteria is completed or reached 100%, lock to 100% and max count
    if info.completed or (percent and percent >= 100) then
        percent = 100
        if maxCount and maxCount > 0 then
            curCount = maxCount
        end
    end

    percent = math_min(100, math_max(0, percent or 0))

    return percent, curCount, maxCount
end

-- ─── Nemesis Info Extraction ──────────────────────────────
local function GetNemesisInfo(delveInfo)
    local nemesis = staticNemesisInfo
    nemesis.hasNemesis = false
    nemesis.isDone = false
    nemesis.text = nil
    nemesis.current = nil
    nemesis.total = nil
    nemesis.tooltip = nil
    nemesis.icon = nil

    -- 1. Check Scenario criteria
    if C_Scenario and C_Scenario.GetStepInfo and C_ScenarioInfo then
        local _, _, numCriteria, _, _, _, _, _, _, _, stepID = C_Scenario.GetStepInfo()
        if (not numCriteria or numCriteria == 0) and C_ScenarioInfo.GetScenarioStepInfo then
            local sInfo = C_ScenarioInfo.GetScenarioStepInfo()
            if sInfo and sInfo.numCriteria and sInfo.numCriteria > 0 then
                numCriteria = sInfo.numCriteria
                stepID = stepID or sInfo.stepID
            end
        end
        if numCriteria and numCriteria > 0 then
            for i = 1, numCriteria do
                local info = GetCriteriaInfoSafe(i, stepID)
                local descText = (info and info.description and not issecretvalue(info.description) and info.description ~= "") and
                info.description or nil
                if descText then
                    local descLower = descText:lower()
                    if descLower:find("nemesis") or descLower:find("zekvir") or descLower:find("influence") or
                        descLower:find("empowered") or descLower:find("underpin") or descLower:find("ky'veza") then
                        nemesis.hasNemesis = true
                        nemesis.tooltip = descText
                        local tot = (info.totalQuantity and info.totalQuantity > 0) and info.totalQuantity or 4
                        nemesis.total = tot
                        if info.completed then
                            nemesis.isDone  = true
                            nemesis.current = tot
                        else
                            local cur       = info.quantity or 0
                            nemesis.current = cur
                            if cur >= tot and tot > 0 then
                                nemesis.isDone = true
                            end
                        end
                        break
                    end
                end
            end
        end
    end

    -- 2. Check Delve Spells / Affixes (Highest dynamic fidelity)
    if delveInfo and delveInfo.spells then
        for _, s in ipairs(delveInfo.spells) do
            local sTooltip = (s.tooltip and not issecretvalue(s.tooltip) and s.tooltip ~= "") and s.tooltip or nil
            local tt = (sTooltip or GetSpellTooltipText(s.spellID) or "")
            if issecretvalue(tt) then tt = "" end
            tt = tt:lower()

            local spellName = ""
            if s.spellID then
                local n = sfui.common.get_spell_name(s.spellID)
                if n and not issecretvalue(n) then spellName = n:lower() end
            end

            if tt:find("nemesis") or tt:find("zekvir") or tt:find("influence") or tt:find("empowered") or
                tt:find("underpin") or tt:find("ky'veza") or spellName:find("nemesis") or spellName:find("zekvir") or
                spellName:find("influence") or spellName:find("empowered") then
                nemesis.hasNemesis = true
                if s.spellID then
                    nemesis.icon = sfui.common.get_spell_icon(s.spellID) or nemesis.icon
                end
                nemesis.tooltip = s.tooltip or nemesis.tooltip

                -- Determine total count (default 4)
                local totMatch = tt:match("(%d+)%s*empowered") or tt:match("(%d+)%s*groups?") or
                    tt:match("(%d+)%s*packs?") or tt:match("defeat (%d+)")
                if totMatch then
                    nemesis.total = tonumber(totMatch)
                end
                local tot = nemesis.total or 4
                nemesis.total = tot

                if s.showAsEarned then
                    nemesis.isDone = true
                    nemesis.current = tot
                end

                -- A. Primary: Tooltip remaining / progress string
                local cM, tM = tt:match("(%d+)%s*/%s*(%d+)")
                if cM and tM then
                    local c = tonumber(cM)
                    local t = tonumber(tM)
                    if c and t then
                        nemesis.current = c
                        nemesis.total   = t
                        if c >= t and t > 0 then nemesis.isDone = true end
                    end
                else
                    local remainMatch = tt:match("(%d+)%s*remain") or tt:match("remain%a*%s*:%s*(%d+)")
                    if remainMatch then
                        local rem = tonumber(remainMatch)
                        if rem and tot then
                            if rem == 0 then
                                nemesis.isDone = true
                                nemesis.current = tot
                            else
                                -- E.g. 3 remaining out of 4 -> 1 defeated!
                                nemesis.current = math_max(0, tot - rem)
                                if nemesis.current >= tot and tot > 0 then
                                    nemesis.isDone = true
                                end
                            end
                        end
                    end
                end

                -- B. Secondary: Dynamic live progress from direct spell text / stack count
                if not nemesis.current then
                    local cText, tText = (s.text or ""):match("(%d+)%s*/%s*(%d+)")
                    if cText and tText then
                        local c = tonumber(cText)
                        local t = tonumber(tText)
                        if c and t then
                            nemesis.current = c
                            nemesis.total   = t
                            if c >= t and t > 0 then nemesis.isDone = true end
                        end
                    elseif s.text and tonumber(s.text) and tonumber(s.text) > 0 then
                        local stNum = tonumber(s.text)
                        nemesis.current = stNum
                        if stNum >= tot and tot > 0 then
                            nemesis.isDone = true
                        end
                    elseif s.stack and tonumber(s.stack) and tonumber(s.stack) > 0 then
                        local st = tonumber(s.stack)
                        nemesis.current = st
                        if st >= tot and tot > 0 then
                            nemesis.isDone = true
                        end
                    end
                end

                -- Check player aura stack count if still nil
                if not nemesis.current and s.spellID and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
                    local aura = C_UnitAuras.GetPlayerAuraBySpellID(s.spellID)
                    if aura then
                        if aura.applications and (issecretvalue and issecretvalue(aura.applications) or aura.applications > 0) then
                            nemesis.current = aura.applications
                        elseif aura.points and aura.points[1] and (issecretvalue and issecretvalue(aura.points[1]) or aura.points[1] > 0) then
                            nemesis.current = aura.points[1]
                        end
                    end
                end
                break
            end
        end
    end

    -- 3. Check Delve Currencies
    if not nemesis.current and delveInfo and delveInfo.currencies then
        for _, c in ipairs(delveInfo.currencies) do
            local cTooltip = (c.tooltip and not issecretvalue(c.tooltip)) and c.tooltip or ""
            local cLeading = (c.leadingText and not issecretvalue(c.leadingText)) and c.leadingText or ""
            local tt = cTooltip:lower()
            local lt = cLeading:lower()
            if tt:find("nemesis") or tt:find("zekvir") or tt:find("influence") or tt:find("empowered") or
                tt:find("underpin") or tt:find("ky'veza") or lt:find("nemesis") or lt:find("zekvir") or lt:find("influence") then
                nemesis.hasNemesis = true
                nemesis.icon = c.icon or nemesis.icon
                nemesis.tooltip = cTooltip ~= "" and cTooltip or nemesis.tooltip

                local valStr = (c.text and not issecretvalue(c.text) and c.text) or
                (c.leadingText and not issecretvalue(c.leadingText) and c.leadingText) or ""
                local cM, tM = valStr:match("(%d+)%s*/%s*(%d+)")
                if cM and tM then
                    nemesis.current = tonumber(cM)
                    nemesis.total   = tonumber(tM)
                elseif tonumber(valStr) then
                    nemesis.current = tonumber(valStr)
                end
                break
            end
        end
    end

    -- 4. Check UI Widgets in active sets
    if not nemesis.current and C_UIWidgetManager then
        for _, wID in ipairs(staticWidgetIDs) do
            if C_UIWidgetManager.GetIconAndTextWidgetVisualizationInfo then
                local vis = C_UIWidgetManager.GetIconAndTextWidgetVisualizationInfo(wID)
                if vis and vis.shownState ~= (_G.Enum and _G.Enum.WidgetShownState and _G.Enum.WidgetShownState.Hidden) then
                    local vTooltip = (vis.tooltip and not issecretvalue(vis.tooltip)) and vis.tooltip or ""
                    local vText = (vis.text and not issecretvalue(vis.text)) and vis.text or ""
                    local tt = vTooltip:lower()
                    local txt = vText:lower()
                    if tt:find("nemesis") or tt:find("zekvir") or tt:find("influence") or txt:find("nemesis") or txt:find("zekvir") then
                        nemesis.hasNemesis = true
                        nemesis.tooltip = vTooltip ~= "" and vTooltip or nemesis.tooltip
                        local cW, tW = vText:match("(%d+)%s*/%s*(%d+)")
                        if cW and tW then
                            nemesis.current = tonumber(cW)
                            nemesis.total   = tonumber(tW)
                        elseif tonumber(vText) then
                            nemesis.current = tonumber(vText)
                        end
                        break
                    end
                end
            end
            if not nemesis.current and C_UIWidgetManager.GetTextWithStateWidgetVisualizationInfo then
                local vis = C_UIWidgetManager.GetTextWithStateWidgetVisualizationInfo(wID)
                if vis and vis.shownState ~= (_G.Enum and _G.Enum.WidgetShownState and _G.Enum.WidgetShownState.Hidden) then
                    local vTooltip = (vis.tooltip and not issecretvalue(vis.tooltip)) and vis.tooltip or ""
                    local vText = (vis.text and not issecretvalue(vis.text)) and vis.text or ""
                    local tt = vTooltip:lower()
                    local txt = vText:lower()
                    if tt:find("nemesis") or tt:find("zekvir") or tt:find("influence") or txt:find("nemesis") or txt:find("zekvir") then
                        nemesis.hasNemesis = true
                        nemesis.tooltip = vTooltip ~= "" and vTooltip or nemesis.tooltip
                        local cW, tW = vText:match("(%d+)%s*/%s*(%d+)")
                        if cW and tW then
                            nemesis.current = tonumber(cW)
                            nemesis.total   = tonumber(tW)
                        elseif tonumber(vText) then
                            nemesis.current = tonumber(vText)
                        end
                        break
                    end
                end
            end
            if nemesis.current and nemesis.total then break end
        end
    end

    -- Ensure final format is always accurate
    if nemesis.hasNemesis then
        local tot = nemesis.total or 4
        local cur = nemesis.current

        if nemesis.isDone or (cur and not issecretvalue(cur) and cur >= tot and tot > 0) then
            nemesis.isDone  = true
            nemesis.current = tot
            nemesis.total   = tot
            nemesis.text    = string_format("%d/%d", tot, tot)
        elseif cur and (issecretvalue(cur) or cur >= 0) then
            nemesis.current = cur
            nemesis.total   = tot
            nemesis.text    = issecretvalue(cur) and cur or string_format("%d/%d", cur, tot)
        else
            nemesis.current = 0
            nemesis.total   = tot
            nemesis.text    = string_format("0/%d", tot)
        end
    end

    return nemesis
end


-- ─── Shared Internal Exports ──────────────────────────────
I.mcfg                 = mcfg
I.HUD_W                = HUD_W
I.HUD_PAD              = HUD_PAD
I.TICKER_RATE          = TICKER_RATE
I.COLORS               = COLORS
I.CLR_GREEN_R          = CLR_GREEN_R
I.CLR_GREEN_G          = CLR_GREEN_G
I.CLR_GREEN_B          = CLR_GREEN_B
I.CLR_WHITE_R          = CLR_WHITE_R
I.CLR_WHITE_G          = CLR_WHITE_G
I.CLR_WHITE_B          = CLR_WHITE_B
I.CLR_DIM_R            = CLR_DIM_R
I.CLR_DIM_G            = CLR_DIM_G
I.CLR_DIM_B            = CLR_DIM_B
I.CLR_ONTIME_R         = CLR_ONTIME_R
I.CLR_ONTIME_G         = CLR_ONTIME_G
I.CLR_ONTIME_B         = CLR_ONTIME_B
I.CLR_YELLOW_R         = CLR_YELLOW_R
I.CLR_YELLOW_G         = CLR_YELLOW_G
I.CLR_YELLOW_B         = CLR_YELLOW_B
I.CLR_RED_R            = CLR_RED_R
I.CLR_RED_G            = CLR_RED_G
I.CLR_RED_B            = CLR_RED_B
I.CLR_OVTM_R           = CLR_OVTM_R
I.CLR_OVTM_G           = CLR_OVTM_G
I.CLR_OVTM_B           = CLR_OVTM_B
I.DIFF_ABBR            = DIFF_ABBR
I.EMPTY_TABLE          = EMPTY_TABLE
I.FormatTime           = FormatTime
I.DeathSortComparator  = DeathSortComparator
I.MakeText             = MakeText
I.MakeStatusBar        = MakeStatusBar
I.MakeSep              = MakeSep
I.CleanObjectiveName   = CleanObjectiveName
I.SyncBlizzardRunHistory = SyncBlizzardRunHistory
I.SaveCompletedRunRecord = SaveCompletedRunRecord
I.GetBestRun           = GetBestRun
I.CacheGroupMembers    = CacheGroupMembers
I.GetDelveInfo         = GetDelveInfo
I.GetDelveCompanionInfo = GetDelveCompanionInfo
I.GetCriteriaInfoSafe  = GetCriteriaInfoSafe
I.GetCriteriaProgress  = GetCriteriaProgress
I.GetNemesisInfo       = GetNemesisInfo
I._bossSplits          = _bossSplits
I._playerList          = _playerList
I._playerClasses       = _playerClasses
I._playerDeaths        = _playerDeaths
I.staticWidgetSetIDs   = staticWidgetSetIDs
I.currencyPool         = currencyPool
I.spellPool            = spellPool
I.staticDeathBreakdown = staticDeathBreakdown
I.deathBreakdownPool   = deathBreakdownPool
I.staticForcesInfo     = staticForcesInfo
I.spellTooltipCache    = spellTooltipCache
