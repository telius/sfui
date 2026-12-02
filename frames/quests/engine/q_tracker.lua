local addonName, addon         = ...
sfui                           = sfui or {}
sfui.tracker                   = sfui.tracker or {}
sfui.questlog                  = sfui.questlog or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/quests/engine/tracker.lua
--  Master Tracker Container, Refresh Throttle, Raid Auto-Hide & Public Facade
-- ══════════════════════════════════════════════════════════════════════════════

local _G                       = _G
local CreateFrame, UIParent    = _G.CreateFrame, _G.UIParent
local C_Timer                  = _G.C_Timer
local InCombatLockdown         = _G.InCombatLockdown
local ipairs, pairs            = _G.ipairs, _G.pairs
local table_insert, table_sort = _G.table.insert, _G.table.sort
local wipe                     = sfui.common.wipe

local Tracker                  = sfui.tracker
local Layout                   = sfui.tracker.layout
local Blocks                   = sfui.tracker.blocks

local container                = nil
local refreshTimer             = nil
local isRefreshing             = false
local isRaidSuppressed         = false

local allSectionsCache         = {}
local sectionMapCache          = {}

sfui.tracker.OnMouseWheel      = function(self, delta) end
Tracker.OnMouseWheel           = sfui.tracker.OnMouseWheel
local isPetBattleSuppressed    = false
local isMythicSuppressed       = false

local SuppressBlizzardTrackers, RestoreBlizzardTrackers

local SECTION_RANKS            = {
    camelot_dungeon = 1,
    skills          = 5,
    abundance       = 8,
    scenario        = 10,
    events          = 20,
    worldevents     = 20,
    event           = 20,
    important       = 30,
    campaign        = 40,
    meta            = 50,
    world           = 60,
    worldquests     = 60,
    activities      = 70,
    zone            = 80,
    achievements    = 90,
    recipes         = 100,
    collectables    = 110,
}

local function SortSectionsComparator(a, b)
    local rA = SECTION_RANKS[a.id] or 99
    local rB = SECTION_RANKS[b.id] or 99
    return rA < rB
end

-- ─── Forever / Classic Dungeon Objective Filtering ──────────────────────────
local issecretvalue = (sfui.safety and sfui.safety.issecretvalue)
    or (sfui.common and sfui.common.issecretvalue)
    or _G.issecretvalue
    or function() return false end

local QUEST_CAPABLE_SECTIONS = {
    dungeons  = true,
    class     = true,
    quests    = true,
    campaign  = true,
    important = true,
    meta      = true,
}

local function NormalizeDungeonToken(str)
    if str == nil or issecretvalue(str) or type(str) ~= "string" then
        return ""
    end
    return (str:lower():gsub("[^%a%d]", ""))
end

local function DungeonFamily(id)
    if type(id) ~= "string" then return id end
    if id:find("^scarlet_monastery_") then return "scarlet_monastery" end
    if id:find("^dire_maul_") then return "dire_maul" end
    if id:find("^maraudon_") then return "maraudon" end
    if id:find("^stratholme_") then return "stratholme" end
    if id == "lower_blackrock_spire" or id == "upper_blackrock_spire" then
        return "blackrock_spire"
    end
    return id
end

local function IsInDungeonFilterMode()
    if SfuiDB and SfuiDB.questlogDungeonHideNonDungeon == false then
        return false
    end
    if type(_G.IsInInstance) ~= "function" then
        return false
    end
    local inInst, instType = _G.IsInInstance()
    if issecretvalue(inInst) or issecretvalue(instType) or not inInst then
        return false
    end
    return (instType == "party" or instType == "raid")
end

local function GetCurrentDungeonContext()
    local curDungeonID = nil
    local dj = sfui.dj_camelot
    if dj and dj.GetCurrentInstanceDungeon then
        curDungeonID = dj.GetCurrentInstanceDungeon()
    end

    local instName = _G.GetInstanceInfo and (_G.GetInstanceInfo()) or nil
    local realZone = _G.GetRealZoneText and _G.GetRealZoneText() or nil
    if not curDungeonID and dj and dj.GetDungeonByName and instName and not issecretvalue(instName) and instName ~= "" then
        local d = dj.GetDungeonByName(instName)
        curDungeonID = d and d.id or nil
    end

    return curDungeonID, DungeonFamily(curDungeonID), NormalizeDungeonToken(instName), NormalizeDungeonToken(realZone)
end

local function IsBlockInCurrentDungeon(block, sec, curDungeonID, curFamily, instNorm, realZoneNorm)
    if not block or not block.questID or block.questID <= 0 then
        return false
    end

    local dj = sfui.dj_camelot
    local qData = dj and dj.GetQuestDungeon and dj.GetQuestDungeon(block.questID)
    if qData and qData.dungeon and qData.dungeon.id then
        if curFamily then
            return DungeonFamily(qData.dungeon.id) == curFamily
        end
        if curDungeonID then
            return qData.dungeon.id == curDungeonID
        end
        return instNorm ~= "" and NormalizeDungeonToken(qData.dungeon.name) == instNorm
    end

    -- Fallback for dungeon quests not indexed in dj_camelot
    local zNorm = NormalizeDungeonToken(block.zoneName)
    if zNorm ~= "" and ((instNorm ~= "" and zNorm == instNorm) or (realZoneNorm ~= "" and zNorm == realZoneNorm)) then
        return true
    end
    if sec and sec.isCurrentZone then
        return true
    end
    if sec and sec.id == "dungeons" and (zNorm == "" or zNorm == "dungeon" or zNorm == "dungeons" or zNorm == "raid") then
        return true
    end
    return false
end

local function FilterSectionsForDungeon(sections)
    if not sections or not IsInDungeonFilterMode() then
        return sections
    end

    local curDungeonID, curFamily, instNorm, realZoneNorm = GetCurrentDungeonContext()
    local out = {}

    for _, sec in ipairs(sections) do
        if sec.id == "camelot_dungeon" or sec.id == "scenario" then
            table_insert(out, sec)
        elseif sec.blocks and #sec.blocks > 0 and (
                QUEST_CAPABLE_SECTIONS[sec.id]
                or sec.isZoneSection
                or (type(sec.id) == "string" and sec.id:find("^zone_"))
            ) then
            local kept = {}
            for _, b in ipairs(sec.blocks) do
                if IsBlockInCurrentDungeon(b, sec, curDungeonID, curFamily, instNorm, realZoneNorm) then
                    table_insert(kept, b)
                end
            end
            if #kept > 0 then
                local copySec = {}
                for k, v in pairs(sec) do
                    copySec[k] = v
                end
                copySec.blocks = kept
                copySec.count = #kept
                table_insert(out, copySec)
            end
        end
    end

    return out
end
Tracker.FilterSectionsForDungeon = FilterSectionsForDungeon

-- ─── Throttled Update Loop ──────────────────────────────────────────────────
local _activeTrackerErrorMod = nil
local _activeTrackerErrorLabel = "ExecuteLayout"
local function _tracker_err_handler(err)
    local stack = debugstack and debugstack(2) or ""
    if _G.sfuibug and _G.sfuibug.RecordError then
        local label = _activeTrackerErrorMod
            and ("BuildBlocks:" .. tostring(_activeTrackerErrorMod.name or "module"))
            or _activeTrackerErrorLabel
        _G.sfuibug.RecordError({
            module = "quests",
            file = "frames/quests/engine/q_tracker.lua",
            label = label,
        }, err, stack)
    elseif _G.geterrorhandler then
        _G.geterrorhandler()(err)
    end
    return err
end

local function _ExecuteSingleModBuild()
    return _activeTrackerErrorMod:BuildBlocks(container)
end

local function _ExecuteAllModulesLayout()
    -- Collect sections from all enabled modules and merge sections with the same ID
    local allSections = allSectionsCache
    local sectionMap = sectionMapCache
    wipe(allSections)
    wipe(sectionMap)
    for _, mod in ipairs(Tracker.modules or {}) do
        if mod:IsEnabled() and mod.BuildBlocks then
            _activeTrackerErrorMod = mod
            local modOk, modSections = xpcall(_ExecuteSingleModBuild, _tracker_err_handler)
            _activeTrackerErrorMod = nil
            if modOk and modSections then
                for _, s in ipairs(modSections) do
                    if s.id and sectionMap[s.id] then
                        local existing = sectionMap[s.id]
                        if s.blocks then
                            for _, b in ipairs(s.blocks) do
                                table_insert(existing.blocks, b)
                            end
                        end
                        if s.count then
                            existing.count = (existing.count or #existing.blocks) + s.count
                        end
                    else
                        table_insert(allSections, s)
                        if s.id then
                            sectionMap[s.id] = s
                        end
                    end
                end
            end
            mod:ClearDirty()
        end
    end

    -- In Retail, sort sections by canonical hierarchy (scenario -> events -> important -> campaign -> meta -> world -> activities -> zone -> etc.)
    local isCamelot = sfui.isCamelot or
    (sfui.compat and (sfui.compat.is_camelot or sfui.compat.is_classic_era or sfui.compat.is_classic))
    if not isCamelot then
        table_sort(allSections, SortSectionsComparator)
        Layout.BuildLayout(container, allSections)
    else
        Layout.BuildLayout(container, FilterSectionsForDungeon(allSections))
    end
end

local function ExecuteLayout()
    refreshTimer = nil
    if not container or not container:IsShown() then return end
    if SuppressBlizzardTrackers then SuppressBlizzardTrackers() end

    if isRaidSuppressed or isPetBattleSuppressed or isMythicSuppressed then
        container:SetAlpha(0)
        return
    else
        container:SetAlpha(1)
    end

    if isRefreshing then return end
    isRefreshing = true

    _activeTrackerErrorMod = nil
    _activeTrackerErrorLabel = "ExecuteLayout"
    xpcall(_ExecuteAllModulesLayout, _tracker_err_handler)
    _activeTrackerErrorMod = nil

    isRefreshing = false
end

function Tracker.RequestRefresh(delay)
    if delay == 0 then
        if refreshTimer and refreshTimer.Cancel then
            refreshTimer:Cancel()
        end
        refreshTimer = nil
        ExecuteLayout()
        return
    end

    local cfg = (sfui.config and sfui.config.questlog) or {}
    local throttle = delay or cfg.throttle or 0.25

    if refreshTimer then
        if delay and delay <= 0.05 then
            if refreshTimer.Cancel then
                refreshTimer:Cancel()
            end
            refreshTimer = nil
        else
            return
        end
    end

    refreshTimer = C_Timer.NewTimer(throttle, ExecuteLayout)
end

Tracker.ExecuteLayout = ExecuteLayout
Tracker.RefreshImmediate = ExecuteLayout

-- ─── Container Frame Factory ────────────────────────────────────────────────
local function CreateTrackerContainer()
    if container then return container end

    local cfg = (sfui.config and sfui.config.questlog) or {}
    local width = cfg.width or 280

    local f = CreateFrame("Frame", "SfuiQuestTrackerFrame", UIParent)
    f:SetSize(width, 100)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)

    -- Independent tracker positioning and restoration
    local point = SfuiDB and (SfuiDB.questlogPoint or SfuiDB.mythicHudPoint)
    local relPoint = SfuiDB and (SfuiDB.questlogRelativePoint or SfuiDB.mythicHudRelativePoint)
    local x = SfuiDB and (SfuiDB.questlogX or SfuiDB.mythicHudX)
    local y = SfuiDB and (SfuiDB.questlogY or SfuiDB.mythicHudY)

    if not point and x and x > 0 then
        point = "BOTTOMLEFT"
        relPoint = "BOTTOMLEFT"
    end

    f:ClearAllPoints()
    if x and y then
        f:SetPoint(point or "TOPRIGHT", UIParent, relPoint or "TOPRIGHT", x, y)
    else
        f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -4, -4)
    end

    -- Drag handling when unlocked
    local function OnTrackerDragStart()
        if not (SfuiDB and SfuiDB.questlogLocked) then
            f:StartMoving()
        end
    end
    local function OnTrackerDragStop()
        f:StopMovingOrSizing()
        local p, _, relP, posX, posY = f:GetPoint()
        if p and SfuiDB then
            SfuiDB.questlogPoint = p
            SfuiDB.questlogRelativePoint = relP
            SfuiDB.questlogX = math.floor(posX + 0.5)
            SfuiDB.questlogY = math.floor(posY + 0.5)
            SfuiDB.mythicHudPoint = p
            SfuiDB.mythicHudRelativePoint = relP
            SfuiDB.mythicHudX = SfuiDB.questlogX
            SfuiDB.mythicHudY = SfuiDB.questlogY
        end
    end

    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", OnTrackerDragStart)
    f:SetScript("OnDragStop", OnTrackerDragStop)

    -- Register with standalone SFUI Edit Mode
    if sfui.movers and sfui.movers.Register then
        sfui.movers.Register(f, {
            key = "questtracker",
            label = "quest tracker",
            preferredPoint = "TOPRIGHT",
            customSize = function()
                local c = (sfui.config and sfui.config.questlog) or {}
                local w = c.width or 280
                local h = (f and f:GetHeight()) or 300
                if h < 100 then h = 300 end
                return w, h
            end,
            getPoint = function()
                local point = SfuiDB and (SfuiDB.questlogPoint or SfuiDB.mythicHudPoint) or "TOPRIGHT"
                local relPoint = SfuiDB and (SfuiDB.questlogRelativePoint or SfuiDB.mythicHudRelativePoint) or point
                local x = SfuiDB and (SfuiDB.questlogX or SfuiDB.mythicHudX) or -4
                local y = SfuiDB and (SfuiDB.questlogY or SfuiDB.mythicHudY) or -4
                return point, UIParent, relPoint, x, y
            end,
            setPoint = function(point, relTo, relPoint, x, y)
                if SfuiDB then
                    SfuiDB.questlogPoint = point
                    SfuiDB.questlogRelativePoint = relPoint
                    SfuiDB.questlogX = x
                    SfuiDB.questlogY = y
                    SfuiDB.mythicHudPoint = point
                    SfuiDB.mythicHudRelativePoint = relPoint
                    SfuiDB.mythicHudX = x
                    SfuiDB.mythicHudY = y
                end
                Tracker.RestorePosition()
            end,
            resetPosition = function()
                if SfuiDB then
                    SfuiDB.questlogPoint = "TOPRIGHT"
                    SfuiDB.questlogRelativePoint = "TOPRIGHT"
                    SfuiDB.questlogX = -4
                    SfuiDB.questlogY = -4
                    SfuiDB.mythicHudPoint = "TOPRIGHT"
                    SfuiDB.mythicHudRelativePoint = "TOPRIGHT"
                    SfuiDB.mythicHudX = -4
                    SfuiDB.mythicHudY = -4
                end
                Tracker.RestorePosition()
            end,
            isEnabled = function()
                return sfui.questlog and sfui.questlog.is_enabled and sfui.questlog.is_enabled()
            end,
        })
    end

    -- Scrollbar (Slider)
    local scrollBar = CreateFrame("Slider", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    scrollBar:SetOrientation("VERTICAL")
    scrollBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, 0)
    scrollBar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    scrollBar:SetWidth(6)
    if scrollBar.SetBackdrop then
        scrollBar:SetBackdrop(sfui.widgets.BG_ONLY_BACKDROP)
        scrollBar:SetBackdropColor(0, 0, 0, 0.15)
    end
    scrollBar:SetMinMaxValues(0, 0)
    scrollBar:SetValue(0)

    local sbThumb = scrollBar:CreateTexture(nil, "ARTWORK")
    sbThumb:SetSize(3, 36)
    sbThumb:SetColorTexture(0.40, 0.00, 1.00, 1.0) -- SFUI signature purple (#6600ff)
    scrollBar:SetThumbTexture(sbThumb)
    scrollBar:Hide()

    -- Scroll clip (clips children)
    local scrollClip = CreateFrame("Frame", nil, f)
    scrollClip:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    scrollClip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    if scrollClip.SetClipsChildren then
        scrollClip:SetClipsChildren(true)
    end

    -- Content frame (hosts headers, blocks, lines, bars)
    local content = CreateFrame("Frame", nil, scrollClip)
    content:SetPoint("TOPLEFT", scrollClip, "TOPLEFT", 0, 0)
    content:SetWidth(width)
    content:SetHeight(100)

    -- Scrolling logic
    local function OnTrackerMouseWheel(_, delta)
        if not scrollBar:IsShown() then return end
        local cur = scrollBar:GetValue() or 0
        local lo, hi = scrollBar:GetMinMaxValues()
        scrollBar:SetValue(math.max(lo, math.min(hi, cur - delta * 24)))
    end

    scrollClip:EnableMouseWheel(true)
    scrollClip:SetScript("OnMouseWheel", OnTrackerMouseWheel)
    scrollBar:EnableMouseWheel(true)
    scrollBar:SetScript("OnMouseWheel", OnTrackerMouseWheel)
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", OnTrackerMouseWheel)
    content:EnableMouseWheel(true)
    content:SetScript("OnMouseWheel", OnTrackerMouseWheel)

    scrollBar:SetScript("OnValueChanged", function(_, val)
        local rounded = math.floor(val + 0.5)
        content:SetPoint("TOPLEFT", scrollClip, "TOPLEFT", 0, rounded)
    end)

    scrollClip:RegisterForDrag("LeftButton")
    scrollClip:SetScript("OnDragStart", OnTrackerDragStart)
    scrollClip:SetScript("OnDragStop", OnTrackerDragStop)
    content:RegisterForDrag("LeftButton")
    content:SetScript("OnDragStart", OnTrackerDragStart)
    content:SetScript("OnDragStop", OnTrackerDragStop)

    f.scrollBar = scrollBar
    f.scrollClip = scrollClip
    f.content = content
    Tracker.OnMouseWheel = OnTrackerMouseWheel

    container = f
    Tracker.container = f
    return f
end

-- ─── Blizzard Tracker Suppression (Vanilla, Camelot, Classic, Retail) ───────
local hookedTrackers = {}
local questWatchUpdateHooked = false

local function EnsureQuestWatchHook()
    if questWatchUpdateHooked then return end
    if _G.hooksecurefunc and _G.QuestWatch_Update then
        questWatchUpdateHooked = true
        _G.hooksecurefunc("QuestWatch_Update", function()
            if sfui.questlog.is_enabled() then
                local qwf = _G.QuestWatchFrame
                if qwf then
                    if qwf.SetAlpha then qwf:SetAlpha(0) end
                    if qwf.EnableMouse then qwf:EnableMouse(false) end
                    if qwf.Hide then qwf:Hide() end
                end
            end
        end)
    end
end

function SuppressBlizzardTrackers()
    if not sfui.questlog.is_enabled() then
        return
    end

    EnsureQuestWatchHook()

    -- 1. Classic Vanilla / Classic Era / Camelot (QuestWatchFrame & QuestTimerFrame)
    local qwf = _G.QuestWatchFrame
    if qwf then
        if qwf.SetAlpha then qwf:SetAlpha(0) end
        if qwf.EnableMouse then qwf:EnableMouse(false) end
        if qwf.Hide then qwf:Hide() end
        if not hookedTrackers[qwf] and qwf.HookScript then
            hookedTrackers[qwf] = true
            qwf:HookScript("OnShow", function(self)
                if sfui.questlog.is_enabled() then
                    if self.SetAlpha then self:SetAlpha(0) end
                    if self.EnableMouse then self:EnableMouse(false) end
                    if self.Hide then self:Hide() end
                end
            end)
        end
    end

    local qtf = _G.QuestTimerFrame
    if qtf then
        if qtf.SetAlpha then qtf:SetAlpha(0) end
        if qtf.EnableMouse then qtf:EnableMouse(false) end
        if qtf.Hide then qtf:Hide() end
        if not hookedTrackers[qtf] and qtf.HookScript then
            hookedTrackers[qtf] = true
            qtf:HookScript("OnShow", function(self)
                if sfui.questlog.is_enabled() then
                    if self.SetAlpha then self:SetAlpha(0) end
                    if self.EnableMouse then self:EnableMouse(false) end
                    if self.Hide then self:Hide() end
                end
            end)
        end
    end

    -- 2. Classic Expansions (WatchFrame)
    local wf = _G.WatchFrame
    if wf then
        if wf.SetAlpha then wf:SetAlpha(0) end
        if wf.EnableMouse then wf:EnableMouse(false) end
        if wf.Hide then wf:Hide() end
        if not hookedTrackers[wf] and wf.HookScript then
            hookedTrackers[wf] = true
            wf:HookScript("OnShow", function(self)
                if sfui.questlog.is_enabled() then
                    if self.SetAlpha then self:SetAlpha(0) end
                    if self.EnableMouse then self:EnableMouse(false) end
                    if self.Hide then self:Hide() end
                end
            end)
        end
    end

    -- 3. Modern / Retail / Camelot (ObjectiveTrackerFrame)
    -- Cleanly zero-alpha and disable mouse on the root frame without calling Hide() (which invokes
    -- EditModeSystemMixin:HideOverride / OnSystemHide -> ManageFramePositions()) or mutating sub-modules.
    local otf = _G.ObjectiveTrackerFrame
    if otf then
        if otf.SetAlpha and otf:GetAlpha() ~= 0 then otf:SetAlpha(0) end
        if not (InCombatLockdown and InCombatLockdown()) then
            local isProtected = otf.IsProtected and otf:IsProtected()
            if not isProtected then
                if otf.EnableMouse then otf:EnableMouse(false) end
                if otf.EnableMouseClicks then otf:EnableMouseClicks(false) end
                if otf.EnableMouseMotion then otf:EnableMouseMotion(false) end
            end
        end
        if not hookedTrackers[otf] then
            hookedTrackers[otf] = true
            local isClampingAlpha = false
            if _G.hooksecurefunc and otf.SetAlpha then
                _G.hooksecurefunc(otf, "SetAlpha", function(self, alpha)
                    if isClampingAlpha then return end
                    if alpha and alpha > 0 and sfui.questlog.is_enabled() then
                        isClampingAlpha = true
                        self:SetAlpha(0)
                        isClampingAlpha = false
                    end
                end)
            end
            if otf.HookScript then
                otf:HookScript("OnShow", function(self)
                    if sfui.questlog.is_enabled() then
                        if self.SetAlpha and self:GetAlpha() ~= 0 then
                            self:SetAlpha(0)
                        end
                    end
                end)
            end
        end
    end
end

function RestoreBlizzardTrackers()
    local qwf = _G.QuestWatchFrame
    if qwf then
        if qwf.SetAlpha then qwf:SetAlpha(1) end
        if qwf.EnableMouse then qwf:EnableMouse(true) end
        if qwf.Show then qwf:Show() end
    end

    local qtf = _G.QuestTimerFrame
    if qtf then
        if qtf.SetAlpha then qtf:SetAlpha(1) end
        if qtf.EnableMouse then qtf:EnableMouse(true) end
        if qtf.Show then qtf:Show() end
    end

    local wf = _G.WatchFrame
    if wf then
        if wf.SetAlpha then wf:SetAlpha(1) end
        if wf.EnableMouse then wf:EnableMouse(true) end
        if wf.Show then wf:Show() end
    end

    local otf = _G.ObjectiveTrackerFrame
    if otf then
        if otf.SetAlpha and otf:GetAlpha() ~= 1 then otf:SetAlpha(1) end
        if not (InCombatLockdown and InCombatLockdown()) then
            local isProtected = otf.IsProtected and otf:IsProtected()
            if not isProtected then
                if otf.EnableMouse then otf:EnableMouse(true) end
                if otf.EnableMouseClicks then otf:EnableMouseClicks(true) end
                if otf.EnableMouseMotion then otf:EnableMouseMotion(true) end
            end
        end
    end
end

sfui.SuppressBlizzardTracker = SuppressBlizzardTrackers
sfui.questlog.SuppressBlizzardTrackers = SuppressBlizzardTrackers

-- ─── Suppression & Event Routing ────────────────────────────────────────────
local function SetupEventRouting()
    -- Auto-hide in Raid Boss encounters
    sfui.events.RegisterEvent("ENCOUNTER_START", function()
        local inRaid = IsInRaid and IsInRaid()
        if inRaid then
            isRaidSuppressed = true
            if container then container:SetAlpha(0) end
        end
        SuppressBlizzardTrackers()
    end)

    sfui.events.RegisterEvent("ENCOUNTER_END", function()
        isRaidSuppressed = false
        if container then
            container:SetAlpha(1)
            Tracker.RequestRefresh(0.1)
        end
        SuppressBlizzardTrackers()
        C_Timer.After(0.2, SuppressBlizzardTrackers)
        C_Timer.After(1.0, SuppressBlizzardTrackers)
    end)

    -- Raid wipe / release / fade-to-black recovery (ManagedFrameContainerMixin:AnimInManagedFrames & boss mods)
    sfui.events.RegisterEvent("PLAYER_DEAD", SuppressBlizzardTrackers)
    sfui.events.RegisterEvent("PLAYER_ALIVE", SuppressBlizzardTrackers)
    sfui.events.RegisterEvent("PLAYER_UNGHOST", SuppressBlizzardTrackers)
    sfui.events.RegisterEvent("CINEMATIC_STOP", SuppressBlizzardTrackers)
    sfui.events.RegisterEvent("STOP_MOVIE", SuppressBlizzardTrackers)

    -- Encounter / Boss updates in raids & dungeons
    sfui.events.RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT", function()
        SuppressBlizzardTrackers()
    end)
    sfui.events.RegisterEvent("BOSS_KILL", function()
        SuppressBlizzardTrackers()
    end)

    -- Scenario & Delve updates
    sfui.events.RegisterEvent("SCENARIO_UPDATE", function()
        SuppressBlizzardTrackers()
    end)
    sfui.events.RegisterEvent("SCENARIO_CRITERIA_UPDATE", function()
        SuppressBlizzardTrackers()
    end)

    -- Auto-hide in Pet Battles
    sfui.events.RegisterEvent("PET_BATTLE_OPENING_START", function()
        isPetBattleSuppressed = true
        if container then container:SetAlpha(0) end
        SuppressBlizzardTrackers()
    end)

    sfui.events.RegisterEvent("PET_BATTLE_CLOSE", function()
        isPetBattleSuppressed = false
        if container then
            container:SetAlpha(1)
            Tracker.RequestRefresh(0.1)
        end
        SuppressBlizzardTrackers()
    end)

    -- Zone & Map changes
    sfui.events.RegisterEvent("ZONE_CHANGED_NEW_AREA", function()
        SuppressBlizzardTrackers()
        Tracker.RequestRefresh(0.2)
    end)
    sfui.events.RegisterEvent("ZONE_CHANGED", function()
        SuppressBlizzardTrackers()
    end)
    sfui.events.RegisterEvent("ZONE_CHANGED_INDOORS", function()
        SuppressBlizzardTrackers()
    end)
    sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED", function()
        SuppressBlizzardTrackers()
    end)
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", function()
        EnsureQuestWatchHook()
        SuppressBlizzardTrackers()
        C_Timer.After(0.5, SuppressBlizzardTrackers)
        C_Timer.After(1.5, function()
            SuppressBlizzardTrackers()
            Tracker.RequestRefresh(0.1)
        end)
    end)

    sfui.events.RegisterEvent("ADDON_LOADED", function(event, loadedAddon)
        if loadedAddon == "Blizzard_ObjectiveTracker" or loadedAddon == "Blizzard_UIPanels_Game" then
            EnsureQuestWatchHook()
            SuppressBlizzardTrackers()
            Tracker.RestorePosition()
            Tracker.RequestRefresh(0.05)
        end
    end)
end

-- ─── Initialization ─────────────────────────────────────────────────────────
function Tracker.Initialize()
    if Tracker.isInitialized then return end
    Tracker.isInitialized            = true

    SfuiDB                           = SfuiDB or {}
    SfuiDB.questlogEnabled           = (SfuiDB.questlogEnabled ~= false)
    SfuiDB.questlogLocked            = (SfuiDB.questlogLocked ~= false)
    SfuiDB.questlogSectionsCollapsed = SfuiDB.questlogSectionsCollapsed or {}

    CreateTrackerContainer()
    SetupEventRouting()
    Tracker.InitModules()

    if SfuiDB.questlogEnabled then
        container:Show()
        SuppressBlizzardTrackers()
        Tracker.RequestRefresh(0.1)
    else
        container:Hide()
    end
end

-- ─── Public Backward-Compatible Facade (`sfui.questlog`) ────────────────────
sfui.questlog.initialize = Tracker.Initialize
sfui.questlog.RequestRefresh = Tracker.RequestRefresh

function sfui.questlog.toggle()
    if not container then Tracker.Initialize() end
    if container:IsShown() then
        container:Hide()
        SfuiDB.questlogEnabled = false
        if RestoreBlizzardTrackers then RestoreBlizzardTrackers() end
    else
        container:Show()
        SfuiDB.questlogEnabled = true
        if SuppressBlizzardTrackers then SuppressBlizzardTrackers() end
        Tracker.RequestRefresh(0.05)
    end
end

function sfui.questlog.is_enabled()
    return SfuiDB and SfuiDB.questlogEnabled ~= false
end

function sfui.questlog.set_enabled(enabled)
    SfuiDB.questlogEnabled = (enabled ~= false)
    if container then
        if SfuiDB.questlogEnabled then
            container:Show()
            if SuppressBlizzardTrackers then SuppressBlizzardTrackers() end
            Tracker.RequestRefresh(0.05)
        else
            container:Hide()
            if RestoreBlizzardTrackers then RestoreBlizzardTrackers() end
        end
    end
end

function sfui.questlog.set_locked(locked)
    SfuiDB.questlogLocked = (locked ~= false)
    if container then
        container:EnableMouse(not SfuiDB.questlogLocked)
        if container.scrollClip then
            container.scrollClip:EnableMouse(not SfuiDB.questlogLocked)
        end
    end
end

function sfui.questlog.reset_position()
    if container then
        if SfuiDB then
            SfuiDB.questlogPoint = nil
            SfuiDB.questlogRelativePoint = nil
            SfuiDB.questlogX = nil
            SfuiDB.questlogY = nil
            SfuiDB.mythicHudPoint = nil
            SfuiDB.mythicHudRelativePoint = nil
            SfuiDB.mythicHudX = nil
            SfuiDB.mythicHudY = nil
        end
        local otf = _G.ObjectiveTrackerFrame
        if otf then
            if otf.ResetToDefaultPosition then
                pcall(otf.ResetToDefaultPosition, otf)
            end
            local cfg = (sfui.config and sfui.config.questlog) or {}
            local width = cfg.width or 280
            if otf.SetWidth then otf:SetWidth(width) end
            container:ClearAllPoints()
            container:SetPoint("TOPLEFT", otf, "TOPLEFT", 0, 0)
            container:SetPoint("TOPRIGHT", otf, "TOPRIGHT", 0, 0)
        else
            container:ClearAllPoints()
            container:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -4, -4)
        end
    end
end

function Tracker.RestorePosition()
    if not container then return end

    local point = SfuiDB and (SfuiDB.questlogPoint or SfuiDB.mythicHudPoint)
    local relPoint = SfuiDB and (SfuiDB.questlogRelativePoint or SfuiDB.mythicHudRelativePoint)
    local x = SfuiDB and (SfuiDB.questlogX or SfuiDB.mythicHudX)
    local y = SfuiDB and (SfuiDB.questlogY or SfuiDB.mythicHudY)

    if not point and x and x > 0 then
        point = "BOTTOMLEFT"
        relPoint = "BOTTOMLEFT"
    end

    container:ClearAllPoints()
    local finalPt = point or "TOPRIGHT"
    local finalRel = relPoint or "TOPRIGHT"
    local finalX = (x and y) and x or -4
    local finalY = (x and y) and y or -4
    container:SetPoint(finalPt, UIParent, finalRel, finalX, finalY)

    local mf = _G.SfuiMythicHUD
    if mf and mf.ClearAllPoints then
        mf:ClearAllPoints()
        mf:SetPoint(finalPt, UIParent, finalRel, finalX, finalY)
    end

    if sfui.tracker and sfui.tracker.boons and sfui.tracker.boons.UpdateAnchor then
        sfui.tracker.boons.UpdateAnchor()
    end
end

function sfui.questlog.unhide_all()
    if SfuiDB then
        SfuiDB.questlogSectionsCollapsed = {}
        Tracker.RequestRefresh(0.05)
    end
end

-- Refresh and state compatibility
sfui.questlog.Refresh = {
    Request = function(self, delay)
        Tracker.RequestRefresh(delay or 0.05)
    end,
}

function sfui.questlog.GetState()
    if not SfuiDB then SfuiDB = {} end
    local st = SfuiDB.questlog
    if not st then
        st = {}
        SfuiDB.questlog = st
    end
    st.collapsed      = st.collapsed or {}
    st.hiddenQuests   = st.hiddenQuests or {}
    st.expandedBlocks = st.expandedBlocks or {}
    if st.hidden == nil then st.hidden = false end
    -- legacy bloat tables (per-quest expansion state, no longer used)
    st.expandedQuests       = nil
    st.manualExpandedQuests = nil
    return st
end

function sfui.questlog.UpdateAnchor()
    Tracker.RestorePosition()
    Tracker.RequestRefresh(0.05)
end

function sfui.questlog.on_mythic_start()
    isMythicSuppressed = true
    if container then
        container:SetAlpha(0)
    end
end

function sfui.questlog.on_mythic_end()
    isMythicSuppressed = false
    if container then
        container:SetAlpha(1)
        Tracker.RequestRefresh(0.05)
    end
end

local _qlDebug = {}
function sfui.questlog_debug_info()
    local poolStats = Blocks.GetPoolStats()
    local itemsHelper = sfui.tracker.helpers and sfui.tracker.helpers.items
    local itemsStats = itemsHelper and itemsHelper.GetPoolStats and itemsHelper.GetPoolStats()
    local timerHelper = sfui.tracker.helpers and sfui.tracker.helpers.timerbars
    local timerStats = timerHelper and timerHelper.GetPoolStats and timerHelper.GetPoolStats()

    local activeMods = 0
    for _, mod in ipairs(Tracker.modules or {}) do
        if mod:IsEnabled() then
            activeMods = activeMods + 1
        end
    end

    _qlDebug.enabled       = sfui.questlog.is_enabled()
    _qlDebug.modules       = #(Tracker.modules or {})
    _qlDebug.activeModules = activeMods
    _qlDebug.headersActive = poolStats.headersActive
    _qlDebug.headersPooled = poolStats.headersPooled
    _qlDebug.blocksActive  = poolStats.blocksActive
    _qlDebug.blocksPooled  = poolStats.blocksPooled
    _qlDebug.linesActive   = poolStats.linesActive
    _qlDebug.linesPooled   = poolStats.linesPooled
    _qlDebug.barsActive    = poolStats.barsActive
    _qlDebug.barsPooled    = poolStats.barsPooled
    _qlDebug.itemsActive   = itemsStats and itemsStats.activeButtons or 0
    _qlDebug.timersActive  = timerStats and timerStats.activeBars or 0
    _qlDebug.isSuppressed  = isRaidSuppressed or isPetBattleSuppressed or isMythicSuppressed
    _qlDebug.isRefreshing  = isRefreshing
    _qlDebug.activeRows    = poolStats.blocksActive
    _qlDebug.rowPool       = poolStats.blocksPooled
    _qlDebug.activeObjs    = poolStats.linesActive
    _qlDebug.objPool       = poolStats.linesPooled
    return _qlDebug
end

sfui.quests_debug_info = sfui.questlog_debug_info

sfui.questlog.OnEnable = function() Tracker.Initialize() end
sfui.questlog.OnSpecChanged = function()
    sfui.tracker.RequestRefresh(0.01)
end
sfui.questlog.GetDebugInfo = sfui.questlog_debug_info
sfui.RegisterModule("quests", sfui.questlog)
sfui.questlog = sfui.quests
