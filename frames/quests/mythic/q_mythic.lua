local _, sfui = ...
if not (sfui.compat and sfui.compat.has and sfui.compat.has.mythic_plus) then return end

local I                    = sfui.mythic._internal
local S                    = I.state

local UIParent             = _G.UIParent
local C_Timer              = _G.C_Timer
local C_ChallengeMode      = _G.C_ChallengeMode
local C_Scenario           = _G.C_Scenario
local C_ScenarioInfo       = _G.C_ScenarioInfo
local C_DelvesUI           = _G.C_DelvesUI
local C_UIWidgetManager    = _G.C_UIWidgetManager
local GetWorldElapsedTime  = _G.GetWorldElapsedTime
local sfui_api             = sfui.api
local common               = sfui.common
local issecretvalue        = sfui.common.issecretvalue
local math_max, math_min, math_floor, math_ceil, math_abs = math.max, math.min, math.floor, math.ceil, math.abs
local string_format        = string.format
local wipe                 = sfui.safety.wipe
local ipairs, pairs, type, tostring = ipairs, pairs, type, tostring

local mcfg                 = I.mcfg
local HUD_W                = I.HUD_W
local HUD_PAD              = I.HUD_PAD
local TICKER_RATE          = I.TICKER_RATE
local COLORS               = I.COLORS
local CLR_GREEN_R, CLR_GREEN_G, CLR_GREEN_B    = I.CLR_GREEN_R, I.CLR_GREEN_G, I.CLR_GREEN_B
local CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B    = I.CLR_WHITE_R, I.CLR_WHITE_G, I.CLR_WHITE_B
local CLR_DIM_R, CLR_DIM_G, CLR_DIM_B          = I.CLR_DIM_R, I.CLR_DIM_G, I.CLR_DIM_B
local CLR_ONTIME_R, CLR_ONTIME_G, CLR_ONTIME_B = I.CLR_ONTIME_R, I.CLR_ONTIME_G, I.CLR_ONTIME_B
local CLR_YELLOW_R, CLR_YELLOW_G, CLR_YELLOW_B = I.CLR_YELLOW_R, I.CLR_YELLOW_G, I.CLR_YELLOW_B
local CLR_RED_R, CLR_RED_G, CLR_RED_B          = I.CLR_RED_R, I.CLR_RED_G, I.CLR_RED_B
local CLR_OVTM_R, CLR_OVTM_G, CLR_OVTM_B       = I.CLR_OVTM_R, I.CLR_OVTM_G, I.CLR_OVTM_B
local DIFF_ABBR            = I.DIFF_ABBR
local EMPTY_TABLE          = I.EMPTY_TABLE
local FormatTime           = I.FormatTime
local CleanObjectiveName   = I.CleanObjectiveName
local SyncBlizzardRunHistory = I.SyncBlizzardRunHistory
local SaveCompletedRunRecord = I.SaveCompletedRunRecord
local GetBestRun           = I.GetBestRun
local CacheGroupMembers    = I.CacheGroupMembers
local GetDelveInfo         = I.GetDelveInfo
local GetDelveCompanionInfo = I.GetDelveCompanionInfo
local GetCriteriaInfoSafe  = I.GetCriteriaInfoSafe
local GetCriteriaProgress  = I.GetCriteriaProgress
local GetNemesisInfo       = I.GetNemesisInfo
local _bossSplits          = I._bossSplits
local _playerList          = I._playerList
local _playerDeaths        = I._playerDeaths
local staticWidgetSetIDs   = I.staticWidgetSetIDs
local currencyPool         = I.currencyPool
local spellPool            = I.spellPool
local staticDeathBreakdown = I.staticDeathBreakdown
local deathBreakdownPool   = I.deathBreakdownPool
local staticForcesInfo     = I.staticForcesInfo
local spellTooltipCache    = I.spellTooltipCache

local BuildHUDFrame        = I.BuildHUDFrame
local GetOrCreateDelveBadge = I.GetOrCreateDelveBadge
local HideExtraDelveBadges = I.HideExtraDelveBadges
local GetOrCreateBossRow   = I.GetOrCreateBossRow
local HideExtraBossRows    = I.HideExtraBossRows
local BuildAffixRow        = I.BuildAffixRow
local PlaceChestTicks      = I.PlaceChestTicks
local RelayoutHUD          = I.RelayoutHUD

-- ─── Core Update: merged boss + forces in one GetStepInfo call ───
local function UpdateInstanceState()
    if not (C_Scenario or C_ScenarioInfo) then return end
    local stepName, stepDesc, numCriteria, stepID, stepWidgetSetID, isWorldEvent, _
    if C_ScenarioInfo and C_ScenarioInfo.GetScenarioStepInfo then
        local sInfo = C_ScenarioInfo.GetScenarioStepInfo()
        if sInfo then
            numCriteria = (sInfo.numCriteria and sInfo.numCriteria > 0) and sInfo.numCriteria or 0
            stepID = sInfo.stepID
            stepName = sInfo.title
            stepDesc = sInfo.description
            stepWidgetSetID = sInfo.widgetSetID or sInfo.stepWidgetSetID
            if sInfo.isWorldEvent ~= nil then isWorldEvent = sInfo.isWorldEvent end
        end
    end
    if (not numCriteria or numCriteria == 0) and C_Scenario and C_Scenario.GetStepInfo then
        local n, d, num, _, _, _, _, _, _, _, sID, wSetID, _, isWE = C_Scenario.GetStepInfo()
        numCriteria = num or numCriteria or 0
        stepName = stepName or n
        stepDesc = stepDesc or d
        stepID = stepID or sID
        stepWidgetSetID = stepWidgetSetID or wSetID
        if isWorldEvent == nil then isWorldEvent = isWE end
    end
    numCriteria = numCriteria or 0

    -- Delve state update
    local delveInfo = GetDelveInfo()
    local delveRowH = 0
    if delveInfo then
        S.MF.dungeonText:SetText(delveInfo.name or (delveInfo.isLabyrinth and "Labyrinth" or "Delve"))
        local tStr = delveInfo.tierText
        if tStr and not tostring(tStr):lower():find("tier") then
            tStr = "Tier " .. tostring(tStr)
        end
        local defaultLabel = delveInfo.isLabyrinth and "|cffa864ffLabyrinth|r" or "|cffa864ffDelve|r"
        S.MF.levelText:SetText(tStr and string_format("|cffa864ff%s|r", tStr) or defaultLabel)
        S.MF.levelText:Show()
        S.MF.dungeonText:ClearAllPoints()
        S.MF.dungeonText:SetPoint("TOPLEFT", S.MF.header, "TOPLEFT", 0, 0)
        S.MF.dungeonText:SetPoint("RIGHT", S.MF.levelText, "LEFT", -6)

        -- 1. Lives remaining pinned all the way to the right
        local livesW = 0
        if delveInfo.livesText and delveInfo.livesText ~= "" then
            if delveInfo.livesRemaining == 0 then
                S.MF.delveLivesText:SetText("|cffff44440 lives|r")
            else
                S.MF.delveLivesText:SetText(string_format("|cff44ff44%s Lives|r", delveInfo.livesText))
            end
            livesW = S.MF.delveLivesText:GetStringWidth() + 4
            S.MF.delveLivesFrame:SetWidth(livesW)
            S.MF.delveLivesFrame:Show()

            S.MF.delveLivesFrame.tooltip = delveInfo.livesTooltip or
                ("Reinforcements remaining: " .. delveInfo.livesText .. " lives.\nRunning out forfeits the Heavy Bountiful Coffer.")
        else
            S.MF.delveLivesText:SetText("")
            S.MF.delveLivesFrame.tooltip = nil
            S.MF.delveLivesFrame:Hide()
        end

        -- 1b. Standalone Nemesis text is disabled (progress is displayed directly on the Nemesis affix icon badge)
        if S.MF.delveNemesisFrame then
            S.MF.delveNemesisText:SetText("")
            S.MF.delveNemesisFrame.tooltip = nil
            S.MF.delveNemesisFrame:Hide()
        end
        local nemesis = GetNemesisInfo(delveInfo)

        local badgeIdx = 0

        -- 2. Bountiful Badge
        if delveInfo.isBountiful then
            badgeIdx = badgeIdx + 1
            local b = GetOrCreateDelveBadge(badgeIdx)
            b.icon:SetTexture(413571)
            b.icon:SetSize(16, 16)
            b.stackText:Hide()
            b.text:SetText("|cffffd100bountiful|r")
            b.text:Show()
            local w = 16 + 4 + b.text:GetStringWidth()
            b.frame:SetSize(w, 18)
            b.frame.title = "Bountiful Delve"
            b.frame.customTooltip = delveInfo.bountyTooltip or
                "Heavy Bountiful Coffer available upon delve completion with a Restored Coffer Key."
            b.frame.spellID = nil
        end

        -- 3. Currencies (Nemesis 3/4, Keys 1, etc. — matching default UI)
        if delveInfo.currencies then
            for _, c in ipairs(delveInfo.currencies) do
                badgeIdx = badgeIdx + 1
                local b = GetOrCreateDelveBadge(badgeIdx)
                b.icon:SetTexture(c.icon or 134400)
                b.icon:SetSize(16, 16)
                b.stackText:Hide()

                local cText = c.text or ""
                local cLeading = (c.leadingText and not issecretvalue(c.leadingText)) and c.leadingText or ""
                local cTooltip = (c.tooltip and not issecretvalue(c.tooltip)) and c.tooltip or ""
                local valStr = cText
                if not issecretvalue(valStr) then
                    if valStr == "" and cLeading ~= "" then
                        valStr = cLeading
                    end
                    if valStr == "" and cTooltip ~= "" then
                        valStr = cTooltip:match("(%d+/%d+)") or cTooltip:match("(%d+ of %d+)") or
                            cTooltip:match("(%d+ remaining)") or ""
                    end

                    local isNemCurr = (cTooltip ~= "" and cTooltip:lower():find("nemesis")) or
                        (cLeading ~= "" and cLeading:lower():find("nemesis"))
                    if valStr == "" and isNemCurr and nemesis.text and not issecretvalue(nemesis.text) then
                        valStr = nemesis.text
                    end
                end

                if issecretvalue(valStr) then
                    b.text:SetText(valStr)
                    b.text:Show()
                elseif valStr ~= "" then
                    local isNemCurr = (cTooltip ~= "" and cTooltip:lower():find("nemesis")) or
                        (cLeading ~= "" and cLeading:lower():find("nemesis"))
                    if isNemCurr then
                        b.text:SetText(string_format("|cffa335ee%s|r", valStr))
                    elseif valStr:find("/") then
                        b.text:SetText(string_format("|cffffcc00%s|r", valStr))
                    else
                        b.text:SetText(string_format("|cffffffff%s|r", valStr))
                    end
                    b.text:Show()
                else
                    b.text:Hide()
                    b.text:SetText("")
                end

                local w = 16 + (b.text:IsShown() and (4 + b.text:GetStringWidth()) or 0)
                b.frame:SetSize(w, 18)
                b.frame.title = nil
                b.frame.customTooltip = (c.tooltip and c.tooltip ~= "") and c.tooltip or nil
                b.frame.spellID = nil
            end
        end

        -- 4. Active Delve Spells / Affixes (matching default UI with stack / count display)
        if delveInfo.spells then
            for _, s in ipairs(delveInfo.spells) do
                badgeIdx = badgeIdx + 1
                local b = GetOrCreateDelveBadge(badgeIdx)
                local tex = sfui.common.get_spell_icon(s.spellID) or 134400
                b.icon:SetTexture(tex)
                b.icon:SetSize(16, 16)
                b.stackText:Hide()

                local sText = s.text or ""
                local sTooltip = (s.tooltip and not issecretvalue(s.tooltip)) and s.tooltip or ""
                local displayNum = nil
                if s.stack and not issecretvalue(s.stack) and tostring(s.stack) ~= "" and tostring(s.stack) ~= "0" then
                    displayNum = tostring(s.stack)
                elseif issecretvalue(sText) then
                    displayNum = sText
                elseif sText ~= "" then
                    displayNum = sText:match("(%d+/%d+)") or sText:match("(%d+)") or sText
                end

                if not displayNum and s.spellID and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
                    local aura = C_UnitAuras.GetPlayerAuraBySpellID(s.spellID)
                    if aura then
                        if aura.applications and not issecretvalue(aura.applications) and aura.applications > 0 then
                            displayNum = tostring(aura.applications)
                        elseif aura.points and aura.points[1] and not issecretvalue(aura.points[1]) and aura.points[1] > 0 then
                            displayNum = tostring(aura.points[1])
                        end
                    end
                end

                if not displayNum and sTooltip ~= "" then
                    local match = sTooltip:match("(%d+/%d+)") or sTooltip:match("(%d+ of %d+)") or
                        sTooltip:match("(%d+ remaining)") or sTooltip:match("(%d+) groups?") or
                        sTooltip:match("(%d+) packs?")
                    if match then displayNum = match end
                end

                if not issecretvalue(displayNum) then
                    local isNemSpell = (sTooltip ~= "" and (sTooltip:lower():find("nemesis") or sTooltip:lower():find("zekvir") or sTooltip:lower():find("influence")))
                    if (not displayNum or displayNum == "") and isNemSpell and nemesis.text and not issecretvalue(nemesis.text) then
                        displayNum = nemesis.text
                    end
                end

                if issecretvalue(displayNum) then
                    b.text:SetText(displayNum)
                    b.text:Show()
                    local w = 16 + 4 + b.text:GetStringWidth()
                    b.frame:SetSize(w, 18)
                elseif displayNum and displayNum ~= "" then
                    local isNemSpell = (sTooltip ~= "" and (sTooltip:lower():find("nemesis") or sTooltip:lower():find("zekvir") or sTooltip:lower():find("influence")))
                    if isNemSpell then
                        b.text:SetText(string_format("|cffa335ee%s|r", displayNum))
                    elseif displayNum:find("/") then
                        b.text:SetText(string_format("|cffffcc00%s|r", displayNum))
                    else
                        b.text:SetText(string_format("|cffffffff%s|r", displayNum))
                    end
                    b.text:Show()
                    local w = 16 + 4 + b.text:GetStringWidth()
                    b.frame:SetSize(w, 18)
                else
                    b.text:Hide()
                    b.text:SetText("")
                    b.frame:SetSize(16, 18)
                end

                b.frame.title = nil
                b.frame.customTooltip = s.tooltip
                b.frame.spellID = s.spellID
            end
        end

        HideExtraDelveBadges(badgeIdx)

        -- 5. Flow Layout for Left-side Badges
        local xOff = 0
        local yOff = 0
        local gap = 6
        local rowH = 18
        local totalW = HUD_W - (HUD_PAD * 2)
        local rightPinnedW = (livesW > 0 and livesW + 6 or 0)
        local firstRowMaxW = (rightPinnedW > 0) and (totalW - rightPinnedW) or totalW

        for i = 1, badgeIdx do
            local b = S.MF.delveBadges[i]
            local bW = b.frame:GetWidth()
            local allowedW = (yOff == 0) and firstRowMaxW or totalW

            if xOff + bW > allowedW and xOff > 0 then
                xOff = 0
                yOff = yOff + rowH + 2
            end
            b.frame:ClearAllPoints()
            b.frame:SetPoint("TOPLEFT", S.MF.delveRow, "TOPLEFT", xOff, -yOff)
            xOff = xOff + bW + gap
        end

        delveRowH = (badgeIdx > 0 or livesW > 0) and (yOff + rowH) or 0
        S.MF.delveRow:SetHeight(delveRowH)
        S.MF.delveRow:SetShown(delveRowH > 0)
    else
        HideExtraDelveBadges(0)
        S.MF.delveLivesText:SetText("")
        S.MF.delveLivesFrame:Hide()
        S.MF.delveNemesisText:SetText("")
        S.MF.delveNemesisFrame:Hide()
        S.MF.delveRow:Hide()
        S.MF.delveRow:SetHeight(0)

        -- For non-delve scenarios and world events, update stage progression if multi-stage (skip in raids)
        if not S._isRaid and S._mode == "dungeon" and C_Scenario and C_Scenario.GetInfo then
            local sName, curStage, numStages = C_Scenario.GetInfo()
            if sName and sName ~= "" then
                S.MF.dungeonText:SetText(sName)
                if numStages and numStages > 1 and curStage and curStage > 0 then
                    S.MF.levelText:SetText(string_format("|cff00ffccStage %d/%d|r", curStage, numStages))
                    S.MF.levelText:Show()
                    S.MF.dungeonText:ClearAllPoints()
                    S.MF.dungeonText:SetPoint("TOPLEFT", S.MF.header, "TOPLEFT", 0, 0)
                    S.MF.dungeonText:SetPoint("RIGHT", S.MF.levelText, "LEFT", -6)
                end
            end
        end
    end

    local isMythic = (S._mode == "mythic")

    -- Helper to test if a criteria is a progress/percentage bar objective.
    local function IsProgressCriteria(info)
        if not info then return false end
        -- Weighted progress flag (authoritative Blizzard criteria flag)
        if info.isWeightedProgress or info.weightedProgress then return true end
        -- CriteriaType 8 = scenario progress bar
        if info.criteriaType == 8 then return true end
        local total = info.totalQuantity
        -- Standard progress scales (but NOT generic > 0 which matches boss criteria)
        if total and not issecretvalue(total) and (total == 100 or total == 1000 or total == 10000) then return true end
        local qStr = info.quantityString
        -- quantityString containing '%' is a strong indicator of percentage progress
        if qStr and not issecretvalue(qStr) and qStr:find("%%") then return true end
        local desc = info.description or info.criteriaString or info.string
        if desc and not issecretvalue(desc) then
            local lower = desc:lower()
            if lower:find("%%") or lower:find("forces") or lower:find("enemy forces") or
                lower:find("streitkräfte") or lower:find("troupes") or lower:find("fuerzas") or
                lower:find("tropas") or lower:find("сила") then
                return true
            end
        end
        return false
    end

    -- Find forces / progress bar criteria.
    local forcesIdx  = nil
    local forcesInfo = nil
    if numCriteria and numCriteria > 0 then
        -- 1. Check for weighted progress / scenario progress bar criteria first
        for i = 1, numCriteria do
            local info = GetCriteriaInfoSafe(i, stepID)
            if info and (info.isWeightedProgress or info.weightedProgress or info.criteriaType == 8) then
                forcesIdx = i
                wipe(staticForcesInfo)
                for k, v in pairs(info) do staticForcesInfo[k] = v end
                forcesInfo = staticForcesInfo
                break
            end
        end
        -- 2. Check by progress description, percentage, or scale
        if not forcesInfo then
            for i = 1, numCriteria do
                local info = GetCriteriaInfoSafe(i, stepID)
                if info and IsProgressCriteria(info) and not info.completed then
                    forcesIdx = i
                    wipe(staticForcesInfo)
                    for k, v in pairs(info) do staticForcesInfo[k] = v end
                    forcesInfo = staticForcesInfo
                    break
                end
            end
        end
        -- 3. Fallback: if completed, check by IsProgressCriteria in reverse
        if not forcesInfo then
            for i = numCriteria, 1, -1 do
                local info = GetCriteriaInfoSafe(i, stepID)
                if info and IsProgressCriteria(info) then
                    forcesIdx = i
                    wipe(staticForcesInfo)
                    for k, v in pairs(info) do staticForcesInfo[k] = v end
                    forcesInfo = staticForcesInfo
                    break
                end
            end
        end
        -- 4. Fallback for M+: if still not resolved, check last criteria only if it is not a single boss criteria
        if not forcesInfo and isMythic then
            local lastInfo = GetCriteriaInfoSafe(numCriteria, stepID)
            if lastInfo and (not lastInfo.totalQuantity or lastInfo.totalQuantity > 1 or lastInfo.isWeightedProgress) then
                forcesIdx = numCriteria
                wipe(staticForcesInfo)
                for k, v in pairs(lastInfo) do staticForcesInfo[k] = v end
                forcesInfo = staticForcesInfo
            end
        end
    end
    -- Fallback 2: scenario step level weightedProgress (some Delves / instanced scenarios attach progress to the step)
    if not forcesInfo then
        local wp = nil
        if C_Scenario and C_Scenario.GetStepInfo then
            local rawWp = select(10, C_Scenario.GetStepInfo())
            if type(rawWp) == "number" and rawWp > 0 then
                wp = rawWp
            end
        end
        if not wp and C_ScenarioInfo and C_ScenarioInfo.GetScenarioStepInfo then
            local sInfo = C_ScenarioInfo.GetScenarioStepInfo()
            if sInfo and type(sInfo.weightedProgress) == "number" and sInfo.weightedProgress > 0 then
                wp = sInfo.weightedProgress
            end
        end
        if wp and wp > 0 then
            wipe(staticForcesInfo)
            staticForcesInfo.quantity = wp
            staticForcesInfo.totalQuantity = 100
            staticForcesInfo.quantityString = string_format("%d%%", wp)
            staticForcesInfo.completed = false
            staticForcesInfo.isWeightedProgress = true
            staticForcesInfo.description = stepDesc
            forcesInfo = staticForcesInfo
        end
    end
    if forcesInfo and (not forcesInfo.description or forcesInfo.description == "") and stepDesc and stepDesc ~= "" then
        forcesInfo.description = stepDesc
    end

    -- Forward scan: populate boss rows.
    local bossCount = 0
    if numCriteria and numCriteria > 0 then
        for i = 1, numCriteria do
            -- In Mythic+, Enemy Forces has a dedicated progress bar at the bottom and is not a boss row.
            -- In Delves, Scenarios, and standard dungeons, progress criteria represent named objectives
            -- (e.g. "Disrupt the Vilebranch") and must appear as an objective row.
            local skipForForces = isMythic and (i == forcesIdx)
            if not skipForForces then
                local info = GetCriteriaInfoSafe(i, stepID)
                local rawDesc = info and (info.description or info.criteriaString or info.string)
                if (not rawDesc or rawDesc == "") and i == forcesIdx and stepDesc and stepDesc ~= "" then
                    rawDesc = stepDesc
                end
                if rawDesc and rawDesc ~= "" then
                    bossCount = bossCount + 1
                    local r   = GetOrCreateBossRow(bossCount)
                    r.row:Show()
                    local isComplete = info.completed == true
                    local elapsedAt  = info.elapsed

                    if isComplete then
                        r.icon:Hide()
                        r.check:Show()
                        r.name:SetTextColor(CLR_GREEN_R, CLR_GREEN_G, CLR_GREEN_B)
                    else
                        r.check:Hide()
                        r.icon:Show()
                        r.name:SetTextColor(CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B)
                    end

                    -- Split timer (M+ only)
                    local splitStr = ""
                    local rightOffset = 0
                    if isMythic then
                        local pbSplit = (S._currentBestRun and S._currentBestRun.splits) and
                        S._currentBestRun.splits[bossCount] or nil
                        if isComplete then
                            if not _bossSplits[bossCount] then
                                local currentRunElapsed = 0
                                if S._timerID and GetWorldElapsedTime then
                                    local _, el = GetWorldElapsedTime(S._timerID)
                                    if el and el > 0 then currentRunElapsed = el end
                                end
                                if currentRunElapsed == 0 and GetWorldElapsedTime then
                                    for t = 1, 5 do
                                        local _, el = GetWorldElapsedTime(t)
                                        if el and el > 0 then
                                            currentRunElapsed = el
                                            break
                                        end
                                    end
                                end
                                local elapsedSinceKill = elapsedAt or 0
                                local killTime = math_max(0, currentRunElapsed - elapsedSinceKill)
                                if killTime > 0 then
                                    _bossSplits[bossCount] = killTime
                                end
                            end

                            local actualKillTime = _bossSplits[bossCount]
                            if actualKillTime and actualKillTime > 0 then
                                if pbSplit and pbSplit > 0 then
                                    local delta = actualKillTime - pbSplit
                                    if delta < 0 then
                                        splitStr = string_format("[%s] |cff00ff88-%s|r", FormatTime(actualKillTime),
                                            FormatTime(math_abs(delta)))
                                    elseif delta > 0 then
                                        splitStr = string_format("[%s] |cffff4444+%s|r", FormatTime(actualKillTime),
                                            FormatTime(delta))
                                    else
                                        splitStr = string_format("[%s] |cffffffaa±0|r", FormatTime(actualKillTime))
                                    end
                                    rightOffset = -95
                                else
                                    splitStr = string_format("[%s]", FormatTime(actualKillTime))
                                    rightOffset = -55
                                end
                            end
                        else
                            -- Boss is alive: show target milestone from PB in dim text
                            if pbSplit and pbSplit > 0 then
                                splitStr = string_format("|cff555555[%s]|r", FormatTime(pbSplit))
                                rightOffset = -55
                            end
                        end
                    end

                    if splitStr ~= "" then
                        r.split:SetTextColor(CLR_DIM_R, CLR_DIM_G, CLR_DIM_B)
                        r.split:SetText(splitStr)
                        r.split:Show()
                        r.name:ClearAllPoints()
                        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 0)
                        r.name:SetPoint("RIGHT", r.row, "RIGHT", rightOffset, 0)
                    else
                        r.split:SetText("")
                        r.split:Hide()
                        r.name:ClearAllPoints()
                        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 0)
                        r.name:SetPoint("RIGHT", r.row, "RIGHT", 0, 0)
                    end

                    local nameStr = CleanObjectiveName(rawDesc)
                    if not isComplete and info.quantity and info.totalQuantity and info.totalQuantity > 1 then
                        if IsProgressCriteria(info) then
                            -- Only append percent if this criteria is not already driving the forcesBar
                            if not forcesInfo or i ~= forcesIdx then
                                local pct = GetCriteriaProgress(info)
                                nameStr = nameStr .. " " .. string_format("|cff777777(%d%%)|r", math_floor(pct))
                            end
                        else
                            nameStr = nameStr ..
                            " " ..
                            string_format("|cff777777(%s/%s)|r", tostring(info.quantity), tostring(info.totalQuantity))
                        end
                    end
                    r.name:SetText(nameStr)

                    local textH = r.name:GetStringHeight() or 14
                    local rowH = math_max(16, math_ceil(textH + 2))
                    r.row:SetHeight(rowH)
                end
            end
        end
    end

    -- Check Bonus Steps for additional scenario / world event objectives
    if C_Scenario and C_Scenario.GetBonusSteps then
        local bonusSteps = C_Scenario.GetBonusSteps()
        if bonusSteps and #bonusSteps > 0 then
            for _, bStepID in ipairs(bonusSteps) do
                local _, _, bNum = C_Scenario.GetStepInfo(bStepID)
                if bNum and bNum > 0 then
                    for bi = 1, bNum do
                        local bInfo = GetCriteriaInfoSafe(bi, bStepID)
                        local bDesc = bInfo and (bInfo.description or bInfo.criteriaString or bInfo.string)
                        if bDesc and bDesc ~= "" and not IsProgressCriteria(bInfo) then
                            bossCount        = bossCount + 1
                            local r          = GetOrCreateBossRow(bossCount)
                            local isComplete = bInfo.completed == true
                            if isComplete then
                                r.icon:Hide()
                                r.check:Show()
                                r.name:SetTextColor(CLR_GREEN_R, CLR_GREEN_G, CLR_GREEN_B)
                            else
                                r.check:Hide()
                                r.icon:Show()
                                r.name:SetTextColor(CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B)
                            end
                            r.split:SetText("")
                            r.split:Hide()
                            r.name:ClearAllPoints()
                            r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 0)
                            r.name:SetPoint("RIGHT", r.row, "RIGHT", 0, 0)

                            local nameStr = CleanObjectiveName(bDesc)
                            if not isComplete and bInfo.quantity and bInfo.totalQuantity and bInfo.totalQuantity > 1 then
                                if IsProgressCriteria(bInfo) then
                                    local pct = GetCriteriaProgress(bInfo)
                                    nameStr = nameStr .. " " .. string_format("|cff777777(%d%%)|r", math_floor(pct))
                                else
                                    nameStr = nameStr ..
                                    " " ..
                                    string_format("|cff777777(%s/%s)|r", tostring(bInfo.quantity),
                                        tostring(bInfo.totalQuantity))
                                end
                            end
                            r.name:SetText(nameStr)
                            local textH = r.name:GetStringHeight() or 14
                            r.row:SetHeight(math_max(16, math_ceil(textH + 2)))
                        end
                    end
                end
            end
        end
    end

    -- Fallback 1: If no criteria rows were found, display the stage description or forces description
    if bossCount == 0 then
        local fallbackText = (stepDesc and stepDesc ~= "" and stepDesc) or (forcesInfo and forcesInfo.description)
        if fallbackText and fallbackText ~= "" then
            bossCount = bossCount + 1
            local r = GetOrCreateBossRow(bossCount)
            local isComplete = (forcesInfo and forcesInfo.completed == true)
            if isComplete then
                r.icon:Hide()
                r.check:Show()
                r.name:SetTextColor(CLR_GREEN_R, CLR_GREEN_G, CLR_GREEN_B)
            else
                r.check:Hide()
                r.icon:Show()
                r.name:SetTextColor(CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B)
            end
            r.split:SetText("")
            r.split:Hide()
            r.name:ClearAllPoints()
            r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 0)
            r.name:SetPoint("RIGHT", r.row, "RIGHT", 0, 0)
            r.name:SetText(CleanObjectiveName(fallbackText))
            local textH = r.name:GetStringHeight() or 14
            r.row:SetHeight(math_max(16, math_ceil(textH + 2)))
        end
    end

    -- Fallback 2: Instanced Scenario UI Widgets extraction (TextWithState, StatusBar)
    if not delveInfo and C_UIWidgetManager then
        wipe(staticWidgetSetIDs)
        if stepWidgetSetID and stepWidgetSetID > 0 then
            table.insert(staticWidgetSetIDs, stepWidgetSetID)
        end
        if C_UIWidgetManager.GetObjectiveTrackerWidgetSetID then
            local id = C_UIWidgetManager.GetObjectiveTrackerWidgetSetID()
            if id and id > 0 then table.insert(staticWidgetSetIDs, id) end
        end

        for _, setID in ipairs(staticWidgetSetIDs) do
            if C_UIWidgetManager.GetAllWidgetsBySetID then
                local widgets = C_UIWidgetManager.GetAllWidgetsBySetID(setID)
                if widgets then
                    for _, w in ipairs(widgets) do
                        local wID = (type(w) == "table" and w.widgetID) or w
                        if wID then
                            -- TextWithState
                            if C_UIWidgetManager.GetTextWithStateWidgetVisualizationInfo then
                                local vis = C_UIWidgetManager.GetTextWithStateWidgetVisualizationInfo(wID)
                                if vis and vis.shownState ~= 0 and vis.text and vis.text ~= "" and not issecretvalue(vis.text) then
                                    bossCount = bossCount + 1
                                    local r = GetOrCreateBossRow(bossCount)
                                    r.check:Hide()
                                    r.icon:Show()
                                    r.name:SetTextColor(CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B)
                                    r.split:SetText("")
                                    r.split:Hide()
                                    r.name:ClearAllPoints()
                                    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 0)
                                    r.name:SetPoint("RIGHT", r.row, "RIGHT", 0, 0)
                                    r.name:SetText(vis.text)
                                    local textH = r.name:GetStringHeight() or 14
                                    r.row:SetHeight(math_max(16, math_ceil(textH + 2)))
                                end
                            end
                            -- StatusBar
                            if not forcesInfo and C_UIWidgetManager.GetStatusBarWidgetVisualizationInfo then
                                local bar = C_UIWidgetManager.GetStatusBarWidgetVisualizationInfo(wID)
                                if bar and bar.shownState ~= 0 and bar.barValue and not issecretvalue(bar.barValue) then
                                    wipe(staticForcesInfo)
                                    staticForcesInfo.quantity = bar.barValue
                                    staticForcesInfo.totalQuantity = (bar.barMax and bar.barMax > 0) and bar.barMax or
                                    100
                                    staticForcesInfo.quantityString = bar.overrideBarText or
                                    string_format("%d%%", bar.barValue)
                                    staticForcesInfo.completed = false
                                    staticForcesInfo.isWeightedProgress = true
                                    forcesInfo = staticForcesInfo
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    HideExtraBossRows(bossCount)

    -- Forces bar (Accurate progress and mob count derivation)
    if forcesInfo then
        local percent, curCount, maxCount = GetCriteriaProgress(forcesInfo)
        local isCompleted = (forcesInfo.completed == true) or (percent >= 100)

        S.MF.forcesBar:SetMinMaxValues(0, 100)
        S.MF.forcesBar:SetValue(isCompleted and 100 or percent)

        if isCompleted then
            S.MF.forcesBar:SetStatusBarColor(0.20, 1.00, 0.40, 0.90)

            local splitStr = ""
            local forcesElapsed = forcesInfo.elapsed
            if isMythic and isCompleted and not S._forcesSplitTime then
                local currentRunElapsed = 0
                if S._timerID then
                    local _, curRunElapsed = GetWorldElapsedTime(S._timerID)
                    if curRunElapsed and curRunElapsed > 0 then
                        currentRunElapsed = curRunElapsed
                    end
                end
                local elapsedSinceForces = forcesElapsed or 0
                if currentRunElapsed > 0 then
                    S._forcesSplitTime = math_max(0, currentRunElapsed - elapsedSinceForces)
                end
            end

            if isMythic and S._forcesSplitTime and S._forcesSplitTime > 0 then
                local pbForces = S._currentBestRun and S._currentBestRun.forces or nil
                if pbForces and pbForces > 0 then
                    local fDelta = S._forcesSplitTime - pbForces
                    if fDelta < 0 then
                        splitStr = string_format(" [%s] |cff00ff88-%s|r", FormatTime(S._forcesSplitTime),
                            FormatTime(math_abs(fDelta)))
                    elseif fDelta > 0 then
                        splitStr = string_format(" [%s] |cffff4444+%s|r", FormatTime(S._forcesSplitTime),
                            FormatTime(fDelta))
                    else
                        splitStr = string_format(" [%s] |cffffffaa±0|r", FormatTime(S._forcesSplitTime))
                    end
                else
                    splitStr = string_format(" [%s]", FormatTime(S._forcesSplitTime))
                end
            end

            if isMythic then
                S.MF.forcesText:SetText("100.00%" .. splitStr)
            else
                S.MF.forcesText:SetText("100%")
            end
            if maxCount and maxCount > 0 and maxCount ~= 100 then
                S.MF.forcesCountText:SetText(string_format("%d/%d", maxCount, maxCount))
            else
                S.MF.forcesCountText:SetText("")
            end
        else
            S.MF.forcesBar:SetStatusBarColor(0.40, 0.00, 1.00, 0.85)
            if not isMythic and math_abs(percent - math_floor(percent)) < 0.05 then
                S.MF.forcesText:SetText(string_format("%d%%", math_floor(percent + 0.5)))
            else
                S.MF.forcesText:SetText(string_format("%.2f%%", percent))
            end
            if maxCount and maxCount > 0 and maxCount ~= 100 and curCount then
                S.MF.forcesCountText:SetText(string_format("%d/%d", curCount, maxCount))
            else
                S.MF.forcesCountText:SetText("")
            end
        end
    else
        S.MF.forcesText:SetText("—")
        S.MF.forcesCountText:SetText("")
    end

    -- Companion Bar update (Delve only: hide when max level)
    local compInfo = (delveInfo ~= nil) and GetDelveCompanionInfo() or nil
    local showCompanion = compInfo ~= nil and not compInfo.isMaxLevel
    if showCompanion then
        S.MF.companionBar:SetMinMaxValues(0, 100)
        S.MF.companionBar:SetValue(compInfo.pct)
        S.MF.companionLeftText:SetText(string_format("lvl %d", compInfo.level))
        S.MF.companionRightText:SetText(string_format("%.1f%%", compInfo.pct))
    else
        S.MF.companionLeftText:SetText("")
        S.MF.companionRightText:SetText("")
    end

    RelayoutHUD(bossCount, delveInfo ~= nil, delveRowH, forcesInfo ~= nil, showCompanion)
end

-- ─── Combat Resurrection Tracker ──────────────────────────
local function UpdateCombatRes()
    if not S.MF or not S.MF.resFrame or not S.MF.resText then return end
    if S._mode ~= "mythic" and not S._isPreview then
        S.MF.resFrame:Hide()
        return
    end

    local info = sfui_api.GetCombatResInfo()
    if not info or (not info.currentCharges and not info.maxCharges) then
        if S._lastResText ~= "" then
            S._lastResCharges = -1
            S._lastResSec = -1
            S._lastResText = ""
            S.MF.resText:SetText("")
            S.MF.resFrame:Hide()
        end
        return
    end

    local charges = info.currentCharges or 0
    local timeRem = math_floor(info.timeRemaining or 0)

    if issecretvalue and issecretvalue(charges) then
        S._lastResCharges = -1
        S._lastResSec = -1
        S._lastResText = "<secret>"
        S.MF.resText:SetText(charges)
        S.MF.resFrame:SetWidth(28)
        S.MF.resFrame:Show()
        return
    end

    if charges ~= S._lastResCharges or timeRem ~= S._lastResSec then
        S._lastResCharges = charges
        S._lastResSec = timeRem

        local resIcon = sfui_api.GetSpellTexture(20484) or 136080
        local iconStr = string_format("|T%s:13:13:0:0:64:64:4:60:4:60|t", tostring(resIcon))
        local textStr

        if charges > 0 then
            if timeRem > 0 then
                textStr = string_format("%s |cff00ff88%d|r |cff888888(%s)|r", iconStr, charges, FormatTime(timeRem))
            else
                textStr = string_format("%s |cff00ff88%d|r", iconStr, charges)
            end
        else
            if timeRem > 0 then
                textStr = string_format("%s |cffff44440|r |cffffaa00(%s)|r", iconStr, FormatTime(timeRem))
            else
                textStr = string_format("%s |cffff44440|r", iconStr)
            end
        end

        S._lastResText = textStr
        S.MF.resText:SetText(textStr)
        S.MF.resFrame:SetWidth(S.MF.resText:GetStringWidth() + 4)
        S.MF.resFrame:Show()
    end
end

-- ─── Timer Update (10 Hz ticker — optimized) ──────────────
local function UpdateTimer()
    local elapsed = 0
    if S._timerID and GetWorldElapsedTime then
        local _, el = GetWorldElapsedTime(S._timerID)
        if el and el > 0 then elapsed = el end
    end
    if elapsed == 0 and GetWorldElapsedTime then
        for i = 1, 5 do
            local _, el = GetWorldElapsedTime(i)
            if el and el > 0 then
                S._timerID = i
                elapsed = el
                break
            end
        end
    end

    if S._timeLimit <= 0 and C_ChallengeMode then
        local mapID = C_ChallengeMode.GetActiveChallengeMapID and C_ChallengeMode.GetActiveChallengeMapID()
        if mapID and mapID > 0 and C_ChallengeMode.GetMapUIInfo then
            local name, _, timeLimit = C_ChallengeMode.GetMapUIInfo(mapID)
            if timeLimit and timeLimit > 0 then
                S._timeLimit = timeLimit
                S.MF.dungeonText:SetText(name or "Mythic+")
                S.MF.timerBar:SetMinMaxValues(0, S._timeLimit)
                PlaceChestTicks()
            end
        end
    end

    if S._timeLimit <= 0 then return end

    local time3 = S._timeLimit * 0.60
    local time2 = S._timeLimit * 0.80

    -- Bar fills from 0 to _timeLimit
    S.MF.timerBar:SetValue(math_min(S._timeLimit, elapsed))

    -- Calculate chest countdown & phase
    local chestTier, chestRem, phase
    if elapsed < time3 then
        chestTier = 3
        chestRem = time3 - elapsed
        phase = 0 -- +3 on time (Green)
    elseif elapsed < time2 then
        chestTier = 2
        chestRem = time2 - elapsed
        phase = 1 -- +2 on time (Yellow)
    elseif elapsed < S._timeLimit then
        chestTier = 1
        chestRem = S._timeLimit - elapsed
        phase = 2 -- +1 on time (Cyan)
    else
        chestTier = 0
        chestRem = elapsed - S._timeLimit
        phase = 3 -- Overtime (Red)
    end

    if S.MF.tick3 then S.MF.tick3:SetShown(chestTier >= 3) end
    if S.MF.tick2 then S.MF.tick2:SetShown(chestTier >= 2) end

    if phase ~= S._lastTimerPhase then
        S._lastTimerPhase = phase
        if phase == 0 then
            S.MF.timerBar:SetStatusBarColor(CLR_GREEN_R, CLR_GREEN_G, CLR_GREEN_B, 0.85)
            S.MF.timerText:SetTextColor(CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B)
            if S.MF.chestText then S.MF.chestText:SetTextColor(CLR_GREEN_R, CLR_GREEN_G, CLR_GREEN_B) end
        elseif phase == 1 then
            S.MF.timerBar:SetStatusBarColor(CLR_YELLOW_R, CLR_YELLOW_G, CLR_YELLOW_B, 0.85)
            S.MF.timerText:SetTextColor(CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B)
            if S.MF.chestText then S.MF.chestText:SetTextColor(CLR_YELLOW_R, CLR_YELLOW_G, CLR_YELLOW_B) end
        elseif phase == 2 then
            S.MF.timerBar:SetStatusBarColor(CLR_ONTIME_R, CLR_ONTIME_G, CLR_ONTIME_B, 0.85)
            S.MF.timerText:SetTextColor(CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B)
            if S.MF.chestText then S.MF.chestText:SetTextColor(CLR_ONTIME_R, CLR_ONTIME_G, CLR_ONTIME_B) end
        else -- overtime
            S.MF.timerBar:SetStatusBarColor(CLR_OVTM_R, CLR_OVTM_G, CLR_OVTM_B, 0.90)
            S.MF.timerText:SetTextColor(CLR_RED_R, CLR_RED_G, CLR_RED_B)
            if S.MF.chestText then S.MF.chestText:SetTextColor(CLR_RED_R, CLR_RED_G, CLR_RED_B) end
        end
    end

    -- Timer text: Elapsed / Total
    local newTimerStr = string_format("%s / %s", FormatTime(elapsed), FormatTime(S._timeLimit))
    if newTimerStr ~= S._lastTimerText then
        S._lastTimerText = newTimerStr
        S.MF.timerText:SetText(newTimerStr)
    end

    -- Chest countdown text
    if S.MF.chestText then
        local newChestStr
        if chestTier == 3 then
            newChestStr = string_format("+3 %s", FormatTime(chestRem))
        elseif chestTier == 2 then
            newChestStr = string_format("+2 %s", FormatTime(chestRem))
        elseif chestTier == 1 then
            newChestStr = string_format("+1 %s", FormatTime(chestRem))
        else
            newChestStr = string_format("+%s", FormatTime(chestRem))
        end
        if newChestStr ~= S._lastChestText then
            S._lastChestText = newChestStr
            S.MF.chestText:SetText(newChestStr)
        end
    end

    -- Death counter (always clear and legible during M+)
    local deaths, timeLost = sfui_api.GetDeathCount()
    if deaths ~= S._lastDeaths or timeLost ~= S._lastTimeLost then
        S._lastDeaths = deaths
        S._lastTimeLost = timeLost
        local newDeathStr
        if deaths > 0 then
            local tl = timeLost or (deaths * 5)
            local lostMin = math_floor(tl / 60)
            local lostSec = tl % 60
            local lostStr = (lostMin > 0 and (lostSec > 0 and string_format("+%dm %ds", lostMin, lostSec) or string_format("+%dm", lostMin))) or
                string_format("+%ds", lostSec)
            newDeathStr = string_format(
                "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:13:13:0:0|t |cffff4444%d|r |cffff8888(%s)|r", deaths,
                lostStr)
        else
            newDeathStr = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:13:13:0:0|t |cff8888880|r"
        end
        S.MF.deathText:SetText(newDeathStr)
        if S.MF.deathFrame then
            S.MF.deathFrame:SetWidth(S.MF.deathText:GetStringWidth() + 4)
            S.MF.deathFrame:Show()
        end
    end

    -- Combat resurrection charges and recharge countdown
    UpdateCombatRes()
end

-- ─── ReinitTimer ──────────────────────────────────────────
local function ReinitTimer()
    S._timerID = nil
    if GetWorldElapsedTime then
        for i = 1, 10 do
            local _, _, timerType = GetWorldElapsedTime(i)
            if timerType == (_G.Enum and _G.Enum.WorldElapsedTimerTypes
                    and _G.Enum.WorldElapsedTimerTypes.ChallengeMode) then
                S._timerID = i
                break
            end
        end
    end
    if not S._timerID then S._timerID = 1 end
    UpdateTimer()
end

-- ─── Initialize M+ Run ───────────────────────────────────
local function InitRun()
    if not S.MF then BuildHUDFrame() end
    wipe(_bossSplits)
    S._lastBossCount  = 0
    S._lastTimerPhase = -1
    S._lastTimerText  = ""
    S._lastChestText  = ""
    S._lastDeaths     = -1
    S._lastTimeLost   = -1
    CacheGroupMembers()

    local mapID = C_ChallengeMode and C_ChallengeMode.GetActiveChallengeMapID and
    C_ChallengeMode.GetActiveChallengeMapID()
    local level, affixes
    if C_ChallengeMode and C_ChallengeMode.GetActiveKeystoneInfo then
        level, affixes = C_ChallengeMode.GetActiveKeystoneInfo()
    end
    if (not level or level <= 0) and C_ChallengeMode and C_ChallengeMode.GetSlottedKeystoneInfo then
        local sMapID, sAffixes, sLevel = C_ChallengeMode.GetSlottedKeystoneInfo()
        if sLevel and sLevel > 0 then
            level = sLevel
            affixes = affixes or sAffixes
            mapID = (mapID and mapID > 0) and mapID or sMapID
        end
    end

    if mapID and mapID > 0 and C_ChallengeMode and C_ChallengeMode.GetMapUIInfo then
        local name, _, timeLimit = C_ChallengeMode.GetMapUIInfo(mapID)
        S.MF.dungeonText:SetText(name or "Mythic+")
        S._timeLimit = timeLimit or 0
    else
        S.MF.dungeonText:SetText("mythic+")
        S._timeLimit = 0
    end

    S._isRaid = false
    S.MF.levelText:SetTextColor(1, 0.82, 0, 1)
    if level and level > 0 then
        S.MF.levelText:SetText(string_format("+%d", level))
        BuildAffixRow(affixes or EMPTY_TABLE)
    else
        S.MF.levelText:SetText("+?")
        BuildAffixRow(EMPTY_TABLE)
    end
    S.MF.levelText:Show()
    S.MF.dungeonText:ClearAllPoints()
    S.MF.dungeonText:SetPoint("TOPLEFT", S.MF.header, "TOPLEFT", 0, 0)
    S.MF.dungeonText:SetPoint("RIGHT", S.MF.levelText, "LEFT", -6)

    S._forcesSplitTime = nil
    S._runCompleted    = false
    S._currentMapID    = (mapID and mapID > 0) and mapID or nil
    S._currentLevel    = (level and level > 0) and level or nil
    S._currentBestRun  = GetBestRun(S._currentMapID, S._currentLevel)

    if S._currentBestRun and S._currentBestRun.duration and S._currentBestRun.duration > 0 then
        local pbLvl = S._currentBestRun.level or S._currentLevel
        if pbLvl and pbLvl > 0 then
            S.MF.pbText:SetText(string_format("best: %s (+%d)", FormatTime(S._currentBestRun.duration), pbLvl))
        else
            S.MF.pbText:SetText(string_format("best: %s", FormatTime(S._currentBestRun.duration)))
        end
        S.MF.pbText:Show()
        S.MF.header:SetHeight(28)
    else
        S.MF.pbText:SetText("")
        S.MF.pbText:Hide()
        S.MF.header:SetHeight(24)
    end

    -- Detect active timer ID
    S._timerID = nil
    if GetWorldElapsedTime then
        for i = 1, 10 do
            local _, _, timerType = GetWorldElapsedTime(i)
            if timerType == (_G.Enum and _G.Enum.WorldElapsedTimerTypes
                    and _G.Enum.WorldElapsedTimerTypes.ChallengeMode) then
                S._timerID = i
                break
            end
        end
    end
    if not S._timerID then S._timerID = 1 end

    S.MF.timerBar:SetMinMaxValues(0, math_max(1, S._timeLimit))
    S.MF.timerBar:SetValue(0)

    UpdateInstanceState()
    UpdateTimer()
    C_Timer.After(0.05, PlaceChestTicks)
end

-- ─── Initialize Dungeon/Delve/Scenario ────────────────────
local function InitDungeon()
    if not S.MF then BuildHUDFrame() end
    wipe(_bossSplits)
    S._forcesSplitTime = nil
    S._runCompleted    = false
    S._currentMapID    = nil
    S._currentLevel    = nil
    S._currentBestRun  = nil
    if S.MF.pbText then
        S.MF.pbText:SetText("")
        S.MF.pbText:Hide()
    end
    S.MF.header:SetHeight(24)
    S._lastBossCount  = 0
    S._lastTimerPhase = -1
    S._lastTimerText  = ""
    S._lastDeaths     = -1
    S._lastTimeLost   = -1

    -- Instance info
    local instName, instType, diffID, diffName
    if _G.GetInstanceInfo then
        instName, instType, diffID, diffName = _G.GetInstanceInfo()
    end

    -- Scenario info (overrides raw instance name if available)
    local scenName, scenType
    if C_Scenario and C_Scenario.GetInfo then
        local n, _, _, _, _, _, _, _, _, t = C_Scenario.GetInfo()
        scenName, scenType = n, t
    end

    local displayName = scenName or instName or "Dungeon"

    local instanceType
    if _G.IsInInstance then
        _, instanceType = _G.IsInInstance()
    end

    S._isRaid = (instType == "raid")
        or (instanceType == "raid")
        or (_G.IsInRaid and _G.IsInRaid())
        or (diffName and diffName:lower():find("raid", 1, true) ~= nil)
        or
        (diffID and ((diffID >= 3 and diffID <= 7) or diffID == 9 or (diffID >= 14 and diffID <= 17) or diffID == 33 or diffID == 220 or diffID == 233 or diffID == 250))

    -- Determine difficulty label using hoisted DIFF_ABBR table (no per-call allocation)
    local isDelveOrTiered = (scenType == 8)
        or (C_DelvesUI and C_DelvesUI.HasActiveDelve and C_DelvesUI.HasActiveDelve())
        or (C_ScenarioInfo and C_ScenarioInfo.IsTieredEntranceScenario and C_ScenarioInfo.IsTieredEntranceScenario())
    local isLabyrinth = isDelveOrTiered and ((displayName and displayName:lower():find("labyrinth"))
        or (C_DelvesUI and C_DelvesUI.GetTieredEntranceType and C_DelvesUI.GetTieredEntranceType() == 4))

    local typeLabel
    if S._isRaid then
        typeLabel = ""
    elseif scenType == 1 then
        typeLabel = "|cffff7700M+|r" -- safety net; should be caught by CHALLENGE_MODE_START
    elseif isLabyrinth then
        typeLabel = "|cffa864ffLabyrinth|r"
    elseif isDelveOrTiered then
        typeLabel = "|cffa864ffDelve|r"
    elseif diffName and diffName ~= "" then
        typeLabel = DIFF_ABBR[diffName] or diffName
    else
        typeLabel = ""
    end

    S.MF.dungeonText:SetText(displayName)
    if typeLabel and typeLabel ~= "" then
        S.MF.levelText:SetText(typeLabel)
        S.MF.levelText:SetTextColor(1, 0.82, 0, 1)
        S.MF.levelText:Show()
        S.MF.dungeonText:ClearAllPoints()
        S.MF.dungeonText:SetPoint("TOPLEFT", S.MF.header, "TOPLEFT", 0, 0)
        S.MF.dungeonText:SetPoint("RIGHT", S.MF.levelText, "LEFT", -6)
    else
        S.MF.levelText:SetText("")
        S.MF.levelText:Hide()
        S.MF.dungeonText:ClearAllPoints()
        S.MF.dungeonText:SetPoint("TOPLEFT", S.MF.header, "TOPLEFT", 0, 0)
        S.MF.dungeonText:SetPoint("TOPRIGHT", S.MF.header, "TOPRIGHT", 0, 0)
    end

    S._timerID   = nil
    S._timeLimit = 0

    UpdateInstanceState()
end

-- ─── Ticker ───────────────────────────────────────────────
local function StopTicker()
    if S._tickerActive then
        if sfui.events and sfui.events.UnregisterUpdate then
            sfui.events.UnregisterUpdate("SfuiMythicTicker")
        end
        S._tickerActive = false
    end
end

local function _OnMythicTicker()
    if S._mode == nil or not S.MF or not S.MF:IsShown() then
        StopTicker()
        return
    end
    if S._mode == "mythic" then UpdateTimer() end
end

local function StartTicker()
    if S._tickerActive then return end
    if sfui.events and sfui.events.RegisterUpdate then
        S._tickerActive = true
        sfui.events.RegisterUpdate("SfuiMythicTicker", TICKER_RATE, _OnMythicTicker)
    end
end

-- ─── Show / Hide ──────────────────────────────────────────
local function ShowHUD(forceDungeon)
    if not sfui.mythic.IsEnabled() then return end
    if not S.MF then BuildHUDFrame() end

    -- Restore saved position (matches objective tracker position)
    local pt = (SfuiDB and SfuiDB.mythicHudPoint) or "TOPRIGHT"
    local relPt = (SfuiDB and SfuiDB.mythicHudRelPoint) or pt
    local posX = (SfuiDB and (SfuiDB.mythicHudX or SfuiDB.questlogX)) or mcfg.posX or -10
    local posY = (SfuiDB and (SfuiDB.mythicHudY or SfuiDB.questlogY)) or mcfg.posY or -10
    S.MF:ClearAllPoints()
    S.MF:SetPoint(pt, UIParent, relPt, posX, posY)

    if sfui.SuppressBlizzardTracker then
        sfui.SuppressBlizzardTracker()
    end

    -- Apply lock state
    local isLocked = not (SfuiDB and SfuiDB.mythicHudUnlocked)
    S.MF.dragBar:SetShown(not isLocked)
    S.MF:EnableMouse(not isLocked)

    local isMPlus = false
    if C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive then
        isMPlus = C_ChallengeMode.IsChallengeModeActive()
    end

    if isMPlus and not forceDungeon then
        S._mode = "mythic"
        InitRun()
        StartTicker()
    else
        S._mode = "dungeon"
        InitDungeon()
    end
    S.MF:Show()
    if sfui.tracker and sfui.tracker.boons and sfui.tracker.boons.UpdateAnchor then
        sfui.tracker.boons.UpdateAnchor()
    end
end

local function HideHUD()
    StopTicker()
    S._mode = nil
    S._isRaid = false
    S._lastDeaths = -1
    S._lastTimeLost = -1
    S._lastResText = ""
    S._lastResCharges = -1
    S._lastResSec = -1
    if S.MF then S.MF:Hide() end
    if sfui.tracker and sfui.tracker.boons and sfui.tracker.boons.UpdateAnchor then
        sfui.tracker.boons.UpdateAnchor()
    end
end

-- ─── Public Helpers for Options Tab ───────────────────────
function sfui.mythic.SetEnabled(val)
    SfuiDB = SfuiDB or {}
    SfuiDB.mythicHudEnabled = val
    if not val then
        HideHUD() -- HideHUD already sets _mode = nil
    end
end

function sfui.mythic.SetLocked(locked)
    SfuiDB = SfuiDB or {}
    SfuiDB.mythicHudUnlocked = not locked
    if S.MF then
        S.MF.dragBar:SetShown(not locked)
        S.MF:EnableMouse(not locked)
    end
end

function sfui.mythic.ResetPosition()
    if SfuiDB then
        SfuiDB.mythicHudPoint    = nil
        SfuiDB.mythicHudRelPoint = nil
        SfuiDB.mythicHudX        = nil
        SfuiDB.mythicHudY        = nil
        SfuiDB.questlogX         = nil
        SfuiDB.questlogY         = nil
    end
    if S.MF then
        S.MF:ClearAllPoints()
        S.MF:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", mcfg.posX or -4, mcfg.posY or -4)
    end
    if sfui.questlog and sfui.questlog.reset_position then
        sfui.questlog.reset_position()
    end
end

local function _OnInitRunDeferred()
    if S._mode == "mythic" and S.MF and S.MF:IsShown() then
        InitRun()
    end
end

local function CheckScenarioState()
    if S._isPreview then return end

    if sfui.common and sfui.common.is_housing_zone and sfui.common.is_housing_zone() then
        if S._mode ~= nil then
            S._mode = nil
            HideHUD()
            if sfui.questlog and sfui.questlog.on_mythic_end then
                sfui.questlog.on_mythic_end()
            end
        end
        return
    end

    local isMPlus = false
    if C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive then
        isMPlus = C_ChallengeMode.IsChallengeModeActive()
    end

    local inInst = false
    if _G.IsInInstance then
        inInst = _G.IsInInstance()
    end

    if isMPlus or (S._runCompleted and S._mode == "mythic" and inInst) then
        if S._mode ~= "mythic" then
            S._mode = "mythic"
            if C_MythicPlus and C_MythicPlus.RequestMapInfo then
                C_MythicPlus.RequestMapInfo()
            end
            if sfui.questlog and sfui.questlog.on_mythic_start then
                sfui.questlog.on_mythic_start()
            end
            ShowHUD()
            C_Timer.After(0.4, _OnInitRunDeferred)
        else
            UpdateInstanceState()
        end
        return
    end

    -- If run was completed but player is no longer inside the instance, clean up and hide
    if S._runCompleted and not inInst then
        S._runCompleted = false
        S._mode = nil
        HideHUD()
        if sfui.questlog and sfui.questlog.on_mythic_end then
            sfui.questlog.on_mythic_end()
        end
        return
    end

    local inScenario = false
    if inInst or (C_ScenarioInfo and C_ScenarioInfo.IsTieredEntranceScenario and C_ScenarioInfo.IsTieredEntranceScenario()) then
        if C_Scenario and C_Scenario.IsInScenario then
            inScenario = C_Scenario.IsInScenario()
        end
        if not inScenario and C_DelvesUI and C_DelvesUI.HasActiveDelve then
            inScenario = C_DelvesUI.HasActiveDelve()
        end
        if not inScenario and C_ScenarioInfo and C_ScenarioInfo.IsTieredEntranceScenario then
            inScenario = C_ScenarioInfo.IsTieredEntranceScenario()
        end
        if not inScenario and _G.IsInInstance then
            local _, instType = _G.IsInInstance()
            if instType == "scenario" then inScenario = true end
        end
    end

    if inScenario then
        if S._mode ~= "dungeon" then
            S._mode = "dungeon"
            if sfui.questlog and sfui.questlog.on_mythic_start then
                sfui.questlog.on_mythic_start()
            end
            ShowHUD(true)
        else
            UpdateInstanceState()
        end
    else
        if S._mode ~= nil then
            S._mode = nil
            HideHUD()
            if sfui.questlog and sfui.questlog.on_mythic_end then
                sfui.questlog.on_mythic_end()
            end
        end
    end
end

function sfui.mythic.ShowPreview()
    if not S.MF then BuildHUDFrame() end

    S._isPreview = true

    if sfui.questlog and sfui.questlog.on_mythic_start then
        sfui.questlog.on_mythic_start()
    end

    -- Restore saved position (matches objective tracker position)
    local pt = (SfuiDB and SfuiDB.mythicHudPoint) or "TOPRIGHT"
    local relPt = (SfuiDB and SfuiDB.mythicHudRelPoint) or pt
    local posX = (SfuiDB and (SfuiDB.mythicHudX or SfuiDB.questlogX)) or mcfg.posX or -10
    local posY = (SfuiDB and (SfuiDB.mythicHudY or SfuiDB.questlogY)) or mcfg.posY or -10
    S.MF:ClearAllPoints()
    S.MF:SetPoint(pt, UIParent, relPt, posX, posY)

    -- Set mode to mythic for preview rendering
    S._mode = "mythic"

    S.MF.dungeonText:SetText("burial grounds")
    S.MF.levelText:SetText("+12")
    S.MF.levelText:SetTextColor(1, 0.82, 0, 1)

    if S.MF.pbText then
        S.MF.pbText:SetText("best: 18:20 (+12)")
        S.MF.pbText:Show()
        S.MF.header:SetHeight(28)
    end

    BuildAffixRow({ 9, 10, 135 })

    S._timeLimit      = 1980
    S._lastTimerPhase = -1
    S._lastTimerText  = ""
    S._lastChestText  = ""
    S.MF.timerBar:SetMinMaxValues(0, S._timeLimit)
    S.MF.timerBar:SetValue(1100)
    S.MF.timerBar:SetStatusBarColor(CLR_GREEN_R, CLR_GREEN_G, CLR_GREEN_B, 0.85)
    S.MF.timerText:SetTextColor(CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B)
    S.MF.timerText:SetText("18:20 / 33:00")
    if S.MF.chestText then
        S.MF.chestText:SetTextColor(CLR_GREEN_R, CLR_GREEN_G, CLR_GREEN_B)
        S.MF.chestText:SetText("+3 01:28")
        S.MF.chestText:Show()
    end
    if S.MF.deathFrame then
        local deathStr =
        "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:13:13:0:0|t |cffff44441|r |cffff8888(+5s)|r"
        S.MF.deathText:SetText(deathStr)
        S.MF.deathFrame:SetWidth(S.MF.deathText:GetStringWidth() + 4)
        S.MF.deathFrame:Show()
    end
    if S.MF.resFrame then
        local resIcon = sfui_api.GetSpellTexture(20484) or 136080
        local resStr = string_format("|T%s:13:13:0:0:64:64:4:60:4:60|t |cff00ff881|r |cff888888(1:20)|r",
            tostring(resIcon))
        S.MF.resText:SetText(resStr)
        S.MF.resFrame:SetWidth(S.MF.resText:GetStringWidth() + 4)
        S.MF.resFrame:Show()
    end

    PlaceChestTicks()

    local fakes = {
        { name = "Corpsefire",  done = true,  split = "[04:12] |cff00ff88-0:28|r", offset = -95 },
        { name = "Bishibosh",   done = true,  split = "[08:55] |cffff4444+0:15|r", offset = -95 },
        { name = "Coldcrow",    done = false, split = "|cff555555[12:40]|r",       offset = -55 },
        { name = "Blood Raven", done = false, split = "|cff555555[18:20]|r",       offset = -55 },
    }
    for i, f in ipairs(fakes) do
        local r = GetOrCreateBossRow(i)
        r.row:Show()
        if f.done then
            r.icon:Hide(); r.check:Show()
            r.name:SetTextColor(CLR_GREEN_R, CLR_GREEN_G, CLR_GREEN_B)
            r.split:SetTextColor(CLR_DIM_R, CLR_DIM_G, CLR_DIM_B)
            r.split:SetText(f.split)
            r.name:ClearAllPoints()
            r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 0)
            r.name:SetPoint("RIGHT", r.row, "RIGHT", f.offset, 0)
        else
            r.check:Hide(); r.icon:Show()
            r.name:SetTextColor(CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B)
            r.split:SetTextColor(CLR_DIM_R, CLR_DIM_G, CLR_DIM_B)
            r.split:SetText(f.split)
            r.name:ClearAllPoints()
            r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 4, 0)
            r.name:SetPoint("RIGHT", r.row, "RIGHT", f.offset, 0)
        end
        r.name:SetText(f.name)
    end
    HideExtraBossRows(#fakes)
    RelayoutHUD(#fakes)

    S.MF.forcesBar:SetMinMaxValues(0, 100)
    S.MF.forcesBar:SetValue(61.79)
    S.MF.forcesBar:SetStatusBarColor(0.40, 0.00, 1.00, 0.85)
    S.MF.forcesText:SetText("61.79%")
    S.MF.forcesCountText:SetText("148/240")

    local isLocked = not (SfuiDB and SfuiDB.mythicHudUnlocked)
    S.MF.dragBar:SetShown(not isLocked)
    S.MF:EnableMouse(not isLocked)
    S.MF:Show()
    S.MF:SetAlpha(1)
end

function sfui.mythic.HidePreview()
    S._isPreview = false
    S._mode = nil
    if S.MF and S.MF.pbText then
        S.MF.pbText:SetText("")
        S.MF.pbText:Hide()
        S.MF.header:SetHeight(24)
    end
    HideHUD()
    if sfui.questlog and sfui.questlog.on_mythic_end then
        sfui.questlog.on_mythic_end()
    end
    CheckScenarioState()
end

-- ─── Event-Driven State Update (Coalesced & Throttled) ────
local _stateUpdatePending = false
-- Named callback to avoid closure allocation on every C_Timer.After call.
-- UPDATE_UI_WIDGET fires very frequently (even in cities), so each expiry
-- would otherwise create a new closure.
local function _OnStateUpdateTimer()
    _stateUpdatePending = false
    CheckScenarioState()
end
local function RequestStateUpdate(delay)
    if _stateUpdatePending then return end
    _stateUpdatePending = true
    C_Timer.After(delay or 0.4, _OnStateUpdateTimer)
end

-- ─────────────────────────────────────────────────────────
--  EVENTS (Central Dispatcher)
-- ─────────────────────────────────────────────────────────
local function on_mythic_event(event, ...)
    if event == "CHALLENGE_MODE_START" then
        S._mode = "mythic"
        S._runCompleted = false
        wipe(_playerDeaths)
        CacheGroupMembers()
        SyncBlizzardRunHistory()
        if sfui.questlog and sfui.questlog.on_mythic_start then
            sfui.questlog.on_mythic_start()
        end
        ShowHUD()
    elseif event == "CHALLENGE_MODE_COMPLETED" then
        StopTicker()
        if S._mode == "mythic" then
            S._runCompleted = true
            UpdateTimer()
            UpdateInstanceState()
            SaveCompletedRunRecord()
            SyncBlizzardRunHistory()
        end
    elseif event == "CHALLENGE_MODE_RESET" then
        S._runCompleted = false
        S._mode = nil
        HideHUD()
        if sfui.questlog and sfui.questlog.on_mythic_end then
            sfui.questlog.on_mythic_end()
        end
    elseif event == "SCENARIO_CRITERIA_UPDATE" or event == "SCENARIO_POI_UPDATE" then
        if sfui.SuppressBlizzardTracker then
            sfui.SuppressBlizzardTracker()
        end
        if S._mode == "mythic" then
            UpdateInstanceState()
        else
            if S._mode == nil then
                local inInst = _G.IsInInstance and _G.IsInInstance()
                if not inInst then return end
                CheckScenarioState()
            end
            RequestStateUpdate(0.1)
        end
    elseif event == "SCENARIO_UPDATE" or
        event == "ACTIVE_DELVE_DATA_UPDATE" or
        event == "SCENARIO_COMPLETED" or
        event == "SCENARIO_SPELL_UPDATE" then
        if sfui.SuppressBlizzardTracker then
            sfui.SuppressBlizzardTracker()
        end
        if S._mode == nil then
            local inInst = _G.IsInInstance and _G.IsInInstance()
            if not inInst then return end
            CheckScenarioState()
        end
        RequestStateUpdate(0.4)
    elseif event == "CHALLENGE_MODE_DEATH_COUNT_UPDATED" then
        if S._mode == "mythic" then UpdateTimer() end
    elseif event == "SPELL_UPDATE_CHARGES" then
        if S._mode == "mythic" then UpdateCombatRes() end
    elseif event == "GROUP_ROSTER_UPDATE" then
        CacheGroupMembers()
    elseif event == "CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN" then
        if C_Item and C_Item.IsItemKeystoneByID and common and common.for_each_bag_item then
            common.for_each_bag_item(function(bagID, invID, itemID)
                if itemID and C_Item.IsItemKeystoneByID(itemID) then
                    C_Container.UseContainerItem(bagID, invID)
                    return true
                end
            end, true, true, false)
        end
    elseif event == "CHALLENGE_MODE_KEYSTONE_SLOTTED" then
        if S._mode == "mythic" then
            InitRun()
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        CacheGroupMembers()
        SyncBlizzardRunHistory()
        CheckScenarioState()
        RequestStateUpdate(0.6)
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        local inInst = _G.IsInInstance and _G.IsInInstance()
        if inInst or S._mode ~= nil then
            RequestStateUpdate(0.4)
        end
    elseif event == "UPDATE_FACTION" then
        if S._mode == "dungeon" then RequestStateUpdate(0.2) end
    elseif event == "WORLD_STATE_TIMER_START" or event == "WORLD_STATE_TIMER_STOP" then
        if S._mode == "mythic" then ReinitTimer() end
    end
end

local function Reg(e) sfui.events.RegisterEvent(e, on_mythic_event) end
Reg("CHALLENGE_MODE_START")
Reg("CHALLENGE_MODE_COMPLETED")
Reg("CHALLENGE_MODE_RESET")
Reg("CHALLENGE_MODE_DEATH_COUNT_UPDATED")
Reg("CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN")
Reg("CHALLENGE_MODE_KEYSTONE_SLOTTED")
Reg("SPELL_UPDATE_CHARGES")
Reg("GROUP_ROSTER_UPDATE")
Reg("SCENARIO_UPDATE")
Reg("SCENARIO_CRITERIA_UPDATE")
Reg("SCENARIO_POI_UPDATE")
Reg("SCENARIO_COMPLETED")
Reg("SCENARIO_SPELL_UPDATE")
Reg("ACTIVE_DELVE_DATA_UPDATE")
Reg("UPDATE_FACTION")
Reg("PLAYER_ENTERING_WORLD")
Reg("ZONE_CHANGED_NEW_AREA")
Reg("WORLD_STATE_TIMER_START")
Reg("WORLD_STATE_TIMER_STOP")

-- UPDATE_UI_WIDGET: throttled at 0.2s via the central dispatcher.
-- Replaces Reg("UPDATE_UI_WIDGET") which would fire 10-20x/sec in city hubs.
do
    local function _on_widget_update()
        if sfui.SuppressBlizzardTracker then
            sfui.SuppressBlizzardTracker()
        end
        if S._mode == nil then
            local inInst = _G.IsInInstance and _G.IsInInstance()
            if not inInst then return end
            CheckScenarioState()
        end
        RequestStateUpdate(0.4)
    end
    sfui.events.RegisterThrottledEvent("UPDATE_UI_WIDGET", 0.2, _on_widget_update)
end

local _mythicDebug = {}
function sfui.mythic_debug_info()
    local deathCount = 0
    for _ in pairs(_playerDeaths) do deathCount = deathCount + 1 end
    local tooltipCount = 0
    for _ in pairs(spellTooltipCache) do tooltipCount = tooltipCount + 1 end

    _mythicDebug.spellPool     = #spellPool
    _mythicDebug.currencyPool  = #currencyPool
    _mythicDebug.deathPool     = #deathBreakdownPool
    _mythicDebug.playerList    = #_playerList
    _mythicDebug.playerDeaths  = deathCount
    _mythicDebug.spellTooltips = tooltipCount
    _mythicDebug.badgePool     = (S.MF and S.MF.delveBadges and #S.MF.delveBadges) or 0
    _mythicDebug.bossRowPool   = (S.MF and S.MF.bossRows and #S.MF.bossRows) or 0
    return _mythicDebug
end

if sfui.RegisterModule then
    sfui.mythic = sfui.mythic or {}
    sfui.mythic.GetDebugInfo = sfui.mythic_debug_info
    sfui.RegisterModule("mythic", sfui.mythic)
end

local function RegisterMythicMover()
    if not (sfui.movers and sfui.movers.Register) then return end
    if not S.MF then BuildHUDFrame() end
    if not S.MF or S.MF._moverRegistered then return end
    S.MF._moverRegistered = true

    sfui.movers.Register(S.MF, {
        key = "mythic_hud",
        label = "mythic+ hud",
        preferredPoint = "TOPRIGHT",
        customSize = function()
            local h = (S.MF and S.MF:GetHeight()) or 0
            return HUD_W or 280, (h > 40 and h) or 140
        end,
        getPoint = function()
            local pt = (SfuiDB and SfuiDB.mythicHudPoint) or "TOPRIGHT"
            local relPt = (SfuiDB and SfuiDB.mythicHudRelPoint) or pt
            local x = (SfuiDB and (SfuiDB.mythicHudX or SfuiDB.questlogX)) or mcfg.posX or -10
            local y = (SfuiDB and (SfuiDB.mythicHudY or SfuiDB.questlogY)) or mcfg.posY or -10
            return pt, UIParent, relPt, x, y
        end,
        setPoint = function(point, _, relPoint, x, y)
            local pt                 = point or "TOPRIGHT"
            local rPt                = relPoint or pt
            local sx                 = math_floor((x or -10) + 0.5)
            local sy                 = math_floor((y or -10) + 0.5)
            SfuiDB                   = SfuiDB or {}
            SfuiDB.mythicHudPoint    = pt
            SfuiDB.mythicHudRelPoint = rPt
            SfuiDB.mythicHudX        = sx
            SfuiDB.mythicHudY        = sy
            if S.MF then
                S.MF:ClearAllPoints()
                S.MF:SetPoint(pt, UIParent, rPt, sx, sy)
            end
        end,
        resetPosition = function()
            sfui.mythic.ResetPosition()
        end,
        isEnabled = function()
            return sfui.mythic.IsEnabled()
        end,
        onEnterEditMode = function()
            if S.MF and not S.MF:IsShown() and sfui.mythic.ShowPreview then
                S.MF._editModePreview = true
                sfui.mythic.ShowPreview()
            end
        end,
        onExitEditMode = function()
            if S.MF and S.MF._editModePreview then
                S.MF._editModePreview = nil
                if sfui.mythic.HidePreview then
                    sfui.mythic.HidePreview()
                end
            end
        end,
    })
end

sfui.events.RegisterEvent("PLAYER_LOGIN", RegisterMythicMover)
