local _, sfui = ...
if not (sfui.compat and sfui.compat.has and sfui.compat.has.mythic_plus) then return end

local I                    = sfui.mythic._internal
local S                    = I.state

local CreateFrame          = _G.CreateFrame
local UIParent             = _G.UIParent
local C_ChallengeMode      = _G.C_ChallengeMode
local BreakUpLargeNumbers  = _G.BreakUpLargeNumbers or function(n) return tostring(n) end
local GameTooltip          = sfui.common.get_tooltip()
local sfui_api             = sfui.api
local issecretvalue        = sfui.common.issecretvalue
local math_max             = math.max
local string_format        = string.format
local wipe                 = sfui.safety.wipe
local ipairs, pairs, tostring = ipairs, pairs, tostring

local mcfg                 = I.mcfg
local HUD_W                = I.HUD_W
local HUD_PAD              = I.HUD_PAD
local COLORS               = I.COLORS
local CLR_WHITE_R          = I.CLR_WHITE_R
local CLR_WHITE_G          = I.CLR_WHITE_G
local CLR_WHITE_B          = I.CLR_WHITE_B
local CLR_DIM_R            = I.CLR_DIM_R
local CLR_DIM_G            = I.CLR_DIM_G
local CLR_DIM_B            = I.CLR_DIM_B
local FormatTime           = I.FormatTime
local DeathSortComparator  = I.DeathSortComparator
local MakeText             = I.MakeText
local MakeStatusBar        = I.MakeStatusBar
local MakeSep              = I.MakeSep
local GetDelveCompanionInfo = I.GetDelveCompanionInfo
local _playerClasses       = I._playerClasses
local _playerDeaths        = I._playerDeaths
local staticDeathBreakdown = I.staticDeathBreakdown
local deathBreakdownPool   = I.deathBreakdownPool

-- ─── Frame Construction ───────────────────────────────────
local function BuildHUDFrame()
    if S.MF then return end

    S.MF = CreateFrame("Frame", "SfuiMythicHUD", UIParent, "BackdropTemplate")
    S.MF:SetSize(HUD_W, 10)
    S.MF:SetClampedToScreen(true)
    S.MF:SetMovable(true)
    S.MF:EnableMouse(false)
    local posX = (SfuiDB and (SfuiDB.mythicHudX or SfuiDB.questlogX)) or mcfg.posX or -10
    local posY = (SfuiDB and (SfuiDB.mythicHudY or SfuiDB.questlogY)) or mcfg.posY or -10
    S.MF:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", posX, posY)

    S.MF:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
    S.MF:SetBackdropColor(0.06, 0.06, 0.08, 0.88)
    S.MF:SetBackdropBorderColor(0, 0, 0, 0.9)

    -- Header: dungeon name + key/diff label
    local hdr = CreateFrame("Frame", nil, S.MF)
    hdr:SetPoint("TOPLEFT", S.MF, "TOPLEFT", HUD_PAD, -HUD_PAD)
    hdr:SetPoint("TOPRIGHT", S.MF, "TOPRIGHT", -HUD_PAD, -HUD_PAD)
    hdr:SetHeight(24)
    S.MF.header = hdr

    S.MF.levelText = MakeText(hdr, "SfuiFontNormalLarge", 1, 0.82, 0, 1)
    S.MF.levelText:SetPoint("TOPRIGHT", hdr, "TOPRIGHT", 0, 2)
    S.MF.levelText:SetJustifyH("RIGHT")
    S.MF.levelText:SetText("+?")

    S.MF.dungeonText = MakeText(hdr, "SfuiFontNormal", unpack(COLORS.cyan))
    S.MF.dungeonText:SetPoint("TOPLEFT", hdr, "TOPLEFT", 0, 0)
    S.MF.dungeonText:SetPoint("RIGHT", S.MF.levelText, "LEFT", -6)
    S.MF.dungeonText:SetJustifyH("LEFT")
    S.MF.dungeonText:SetText("mythic+")

    S.MF.pbText = MakeText(hdr, "SfuiFontNormalSmall", CLR_DIM_R, CLR_DIM_G, CLR_DIM_B, 1, "LEFT")
    S.MF.pbText:SetPoint("BOTTOMLEFT", hdr, "BOTTOMLEFT", 0, 0)
    S.MF.pbText:SetText("")
    S.MF.pbText:Hide()

    -- Delve badges row (Currencies: Nemesis 3/4, Keys 1, Bountiful, Spells + Lives on Far Right)
    local delveRow = CreateFrame("Frame", nil, S.MF)
    delveRow:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -2)
    delveRow:SetPoint("TOPRIGHT", hdr, "BOTTOMRIGHT", 0, -2)
    delveRow:SetHeight(18)
    delveRow:EnableMouse(false)
    S.MF.delveRow = delveRow
    S.MF.delveBadges = {}

    -- Dedicated Lives counter anchored all the way to the right
    local delveLivesFrame = CreateFrame("Frame", nil, delveRow)
    delveLivesFrame:SetPoint("TOPRIGHT", delveRow, "TOPRIGHT", 0, 0)
    delveLivesFrame:SetHeight(18)
    delveLivesFrame:EnableMouse(true)
    S.MF.delveLivesFrame = delveLivesFrame

    S.MF.delveLivesText = MakeText(delveLivesFrame, "SfuiFontNormalSmall", 0.3, 1, 0.3, 1, "RIGHT")
    S.MF.delveLivesText:SetPoint("RIGHT", delveLivesFrame, "RIGHT", 0, 0)
    S.MF.delveLivesText:SetJustifyH("RIGHT")
    S.MF.delveLivesText:SetText("")

    delveLivesFrame:SetScript("OnEnter", function(self)
        if GameTooltip and self.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("delve lives remaining", 0.4, 1, 0.4)
            GameTooltip:AddLine(self.tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    delveLivesFrame:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    -- Dedicated Nemesis counter next to Lives
    local delveNemesisFrame = CreateFrame("Frame", nil, delveRow)
    delveNemesisFrame:SetHeight(18)
    delveNemesisFrame:EnableMouse(true)
    S.MF.delveNemesisFrame = delveNemesisFrame

    S.MF.delveNemesisText = MakeText(delveNemesisFrame, "SfuiFontNormalSmall", 0.75, 0.40, 1.00, 1, "RIGHT")
    S.MF.delveNemesisText:SetPoint("RIGHT", delveNemesisFrame, "RIGHT", 0, 0)
    S.MF.delveNemesisText:SetJustifyH("RIGHT")
    S.MF.delveNemesisText:SetText("")

    delveNemesisFrame:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("nemesis progress", 0.75, 0.35, 1)
            GameTooltip:AddLine(self.tooltip or "Nemesis Influence: Defeat empowered enemies to draw out the Nemesis.", 1,
                1, 1, true)
            GameTooltip:Show()
        end
    end)
    delveNemesisFrame:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    delveRow:Hide()

    -- Affix icon row (M+ only)
    S.MF.affixRow = CreateFrame("Frame", nil, S.MF)
    S.MF.affixRow:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, -4)
    S.MF.affixRow:SetPoint("TOPRIGHT", hdr, "BOTTOMRIGHT", 0, -4)
    S.MF.affixRow:SetHeight(22)
    S.MF.affixes = {} -- pooled affix entries: { frame, icon, stackText }

    -- Death counter frame (anchored to the far right of affixRow)
    local deathFrame = CreateFrame("Frame", nil, S.MF.affixRow)
    deathFrame:SetPoint("RIGHT", S.MF.affixRow, "RIGHT", 0, 0)
    deathFrame:SetHeight(20)
    deathFrame:EnableMouse(true)
    deathFrame:SetFrameLevel(S.MF.affixRow:GetFrameLevel() + 2)
    S.MF.deathFrame = deathFrame

    S.MF.deathText = MakeText(deathFrame, "SfuiFontHighlightSmall", 1, 0.25, 0.25, 1, "RIGHT")
    S.MF.deathText:SetPoint("RIGHT", deathFrame, "RIGHT", 0, 0)
    S.MF.deathText:SetJustifyH("RIGHT")
    S.MF.deathText:SetText("")

    deathFrame:SetScript("OnEnter", function(self)
        local tip = sfui.common.get_tooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_TOPRIGHT")
        tip:ClearLines()
        local deaths, timeLostSec = sfui_api.GetDeathCount()
        if deaths and deaths > 0 then
            local tl = timeLostSec or (deaths * 5)
            tip:AddLine(string_format("Deaths: %d", deaths), 1, 0.3, 0.3)
            tip:AddLine(string_format("Time lost: %s", FormatTime(tl)), 0.8, 0.8, 0.8)

            if _playerDeaths and next(_playerDeaths) then
                tip:AddLine(" ")
                tip:AddLine("player breakdown:", 1, 0.82, 0)
                for i = 1, #staticDeathBreakdown do
                    local obj = staticDeathBreakdown[i]
                    wipe(obj)
                    if #deathBreakdownPool < 20 then
                        deathBreakdownPool[#deathBreakdownPool + 1] = obj
                    end
                end
                wipe(staticDeathBreakdown)
                for name, count in pairs(_playerDeaths) do
                    local obj = table.remove(deathBreakdownPool) or {}
                    obj.name = name
                    obj.count = count
                    obj.class = _playerClasses[name]
                    table.insert(staticDeathBreakdown, obj)
                end
                table.sort(staticDeathBreakdown, DeathSortComparator)
                for _, p in ipairs(staticDeathBreakdown) do
                    local coloredName = (p.class and sfui.colors and sfui.colors.class_color_name)
                        and sfui.colors.class_color_name(p.name, p.class)
                        or p.name
                    tip:AddDoubleLine(coloredName,
                        string_format("%d death%s", p.count, p.count > 1 and "s" or ""), 1, 1, 1, 0.7, 0.7, 0.7)
                end
            end
        else
            tip:AddLine("deaths: 0", 0.3, 1, 0.3)
            tip:AddLine("no time lost to player deaths.", 0.7, 0.7, 0.7)
        end
        tip:Show()
    end)
    deathFrame:SetScript("OnLeave", function()
        local tip = sfui.common.get_tooltip()
        if tip then tip:Hide() end
    end)

    -- Combat Resurrection frame (anchored to the left of deathFrame)
    local resFrame = CreateFrame("Frame", nil, S.MF.affixRow)
    resFrame:SetPoint("RIGHT", deathFrame, "LEFT", -8, 0)
    resFrame:SetHeight(20)
    resFrame:EnableMouse(true)
    resFrame:SetFrameLevel(S.MF.affixRow:GetFrameLevel() + 2)
    S.MF.resFrame = resFrame

    S.MF.resText = MakeText(resFrame, "SfuiFontHighlightSmall", 0.20, 1.00, 0.40, 1, "RIGHT")
    S.MF.resText:SetPoint("RIGHT", resFrame, "RIGHT", 0, 0)
    S.MF.resText:SetJustifyH("RIGHT")
    S.MF.resText:SetText("")

    resFrame:SetScript("OnEnter", function(self)
        local tip = sfui.common.get_tooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_TOPRIGHT")
        tip:ClearLines()
        tip:AddLine("combat resurrections", 0.00, 1.00, 1.00)
        local info = sfui_api.GetCombatResInfo()
        if info and (info.currentCharges or info.maxCharges) then
            local cur = info.currentCharges or 0
            local max = info.maxCharges or 0
            if (issecretvalue and issecretvalue(cur)) or (issecretvalue and issecretvalue(max)) then
                tip:AddLine("available charges: |cffffffffrestricted in combat|r", 1, 1, 1)
            else
                local color = cur > 0 and "|cff00ff88" or "|cffff4444"
                tip:AddLine(string_format("available charges: %s%s|r / %s", color, tostring(cur), tostring(max)), 1, 1, 1)
                if info.timeRemaining and info.timeRemaining > 0 then
                    tip:AddLine(string_format("next charge in: |cffffffff%s|r", FormatTime(info.timeRemaining)), 0.8, 0.8,
                        0.8)
                elseif max > 0 and cur >= max then
                    tip:AddLine("maximum charges reached.", 0.6, 0.6, 0.6)
                end
            end
        else
            tip:AddLine("no combat resurrection charges active.", 0.6, 0.6, 0.6)
        end
        tip:AddLine("shared group combat resurrection pool.", 0.5, 0.5, 0.5)
        tip:Show()
    end)
    resFrame:SetScript("OnLeave", function()
        local tip = sfui.common.get_tooltip()
        if tip then tip:Hide() end
    end)

    -- Timer bar (M+ only)
    local timerSection = CreateFrame("Frame", nil, S.MF)
    timerSection:SetPoint("TOPLEFT", S.MF.affixRow, "BOTTOMLEFT", 0, -6)
    timerSection:SetPoint("TOPRIGHT", S.MF.affixRow, "BOTTOMRIGHT", 0, -6)
    timerSection:SetHeight(16)
    timerSection:Hide()
    S.MF.timerSection = timerSection

    S.MF.timerBar = MakeStatusBar(timerSection, COLORS.bar_fill, COLORS.bar_bg)
    S.MF.timerBar:SetAllPoints(timerSection)
    S.MF.timerBar:SetMinMaxValues(0, 1)
    S.MF.timerBar:SetValue(0)

    -- Dedicated overlay frame above StatusBar fill
    local timerOverlay = CreateFrame("Frame", nil, S.MF.timerBar)
    timerOverlay:SetAllPoints(S.MF.timerBar)
    timerOverlay:SetFrameLevel(S.MF.timerBar:GetFrameLevel() + 5)
    S.MF.timerOverlay = timerOverlay

    S.MF.timerText = MakeText(timerOverlay, "SfuiFontHighlightSmall", 1, 1, 1, 1, "LEFT")
    S.MF.timerText:SetPoint("LEFT", timerOverlay, "LEFT", 4, 0)
    S.MF.timerText:SetJustifyH("LEFT")
    S.MF.timerText:SetText("--:-- / --:--")

    S.MF.chestText = MakeText(timerOverlay, "SfuiFontHighlightSmall", 0.20, 1.00, 0.40, 1, "RIGHT")
    S.MF.chestText:SetPoint("RIGHT", timerOverlay, "RIGHT", -4, 0)
    S.MF.chestText:SetJustifyH("RIGHT")
    S.MF.chestText:SetText("+3 --:--")

    -- Chest tick marks (+3 green, +2 yellow)
    S.MF.tick3 = timerOverlay:CreateTexture(nil, "OVERLAY")
    S.MF.tick3:SetTexture("Interface/Buttons/WHITE8X8")
    S.MF.tick3:SetVertexColor(0.20, 1.00, 0.40, 1)
    S.MF.tick3:SetSize(2, 16)
    S.MF.tick3:Hide()

    S.MF.tick2 = timerOverlay:CreateTexture(nil, "OVERLAY")
    S.MF.tick2:SetTexture("Interface/Buttons/WHITE8X8")
    S.MF.tick2:SetVertexColor(0.80, 0.80, 0.00, 1)
    S.MF.tick2:SetSize(2, 16)
    S.MF.tick2:Hide()


    -- Separator 1 (between header/delve/timer and bosses)
    local sep1 = MakeSep(S.MF)
    sep1:SetPoint("TOPLEFT", timerSection, "BOTTOMLEFT", 0, -4)
    sep1:SetPoint("TOPRIGHT", timerSection, "BOTTOMRIGHT", 0, -4)
    S.MF.sep1 = sep1

    -- Boss / objectives container
    S.MF.bossContainer = CreateFrame("Frame", nil, S.MF)
    S.MF.bossContainer:SetPoint("TOPLEFT", sep1, "BOTTOMLEFT", 0, -4)
    S.MF.bossContainer:SetPoint("TOPRIGHT", sep1, "BOTTOMRIGHT", 0, -4)
    S.MF.bossContainer:SetHeight(10)
    S.MF.bossRows = {}

    -- Separator 2 (between bosses and forces)
    local sep2 = MakeSep(S.MF)
    sep2:SetPoint("TOPLEFT", S.MF.bossContainer, "BOTTOMLEFT", 0, -4)
    sep2:SetPoint("TOPRIGHT", S.MF.bossContainer, "BOTTOMRIGHT", 0, -4)
    S.MF.sep2 = sep2

    -- Enemy Forces bar
    local forcesSection = CreateFrame("Frame", nil, S.MF)
    forcesSection:SetPoint("TOPLEFT", sep2, "BOTTOMLEFT", 0, -4)
    forcesSection:SetPoint("TOPRIGHT", sep2, "BOTTOMRIGHT", 0, -4)
    forcesSection:SetHeight(14)
    S.MF.forcesSection = forcesSection

    S.MF.forcesBar = MakeStatusBar(forcesSection, COLORS.forces, COLORS.bar_bg)
    S.MF.forcesBar:SetAllPoints(forcesSection)
    S.MF.forcesBar:SetMinMaxValues(0, 1)
    S.MF.forcesBar:SetValue(0)

    -- Dedicated overlay frame above Forces StatusBar fill
    local forcesOverlay = CreateFrame("Frame", nil, S.MF.forcesBar)
    forcesOverlay:SetAllPoints(S.MF.forcesBar)
    forcesOverlay:SetFrameLevel(S.MF.forcesBar:GetFrameLevel() + 5)
    S.MF.forcesOverlay = forcesOverlay

    S.MF.forcesText = MakeText(forcesOverlay, "SfuiFontHighlightSmall", 1, 1, 1, 1, "LEFT")
    S.MF.forcesText:SetPoint("LEFT", forcesOverlay, "LEFT", 4, 0)
    S.MF.forcesText:SetJustifyH("LEFT")
    S.MF.forcesText:SetText("0.00%")

    S.MF.forcesCountText = MakeText(forcesOverlay, "SfuiFontHighlightSmall", 0.95, 0.95, 0.95, 1, "RIGHT")
    S.MF.forcesCountText:SetPoint("RIGHT", forcesOverlay, "RIGHT", -4, 0)
    S.MF.forcesCountText:SetText("")

    -- Separator 3 (between forces/objectives and companion bar)
    local sep3 = MakeSep(S.MF)
    sep3:SetPoint("TOPLEFT", forcesSection, "BOTTOMLEFT", 0, -4)
    sep3:SetPoint("TOPRIGHT", forcesSection, "BOTTOMRIGHT", 0, -4)
    S.MF.sep3 = sep3

    -- Delve Companion Experience Bar
    local companionSection = CreateFrame("Frame", nil, S.MF)
    companionSection:SetPoint("TOPLEFT", sep3, "BOTTOMLEFT", 0, -4)
    companionSection:SetPoint("TOPRIGHT", sep3, "BOTTOMRIGHT", 0, -4)
    companionSection:SetHeight(14)
    S.MF.companionSection = companionSection

    S.MF.companionBar = MakeStatusBar(companionSection, COLORS.companion, COLORS.bar_bg)
    S.MF.companionBar:SetAllPoints(companionSection)
    S.MF.companionBar:SetMinMaxValues(0, 100)
    S.MF.companionBar:SetValue(0)

    local companionOverlay = CreateFrame("Frame", nil, S.MF.companionBar)
    companionOverlay:SetAllPoints(S.MF.companionBar)
    companionOverlay:SetFrameLevel(S.MF.companionBar:GetFrameLevel() + 5)
    companionOverlay:EnableMouse(true)
    S.MF.companionOverlay = companionOverlay

    S.MF.companionLeftText = MakeText(companionOverlay, "SfuiFontHighlightSmall", 1, 1, 1, 1, "LEFT")
    S.MF.companionLeftText:SetPoint("LEFT", companionOverlay, "LEFT", 4, 0)
    S.MF.companionLeftText:SetJustifyH("LEFT")
    S.MF.companionLeftText:SetText("")

    S.MF.companionRightText = MakeText(companionOverlay, "SfuiFontHighlightSmall", 0.95, 0.95, 0.95, 1, "RIGHT")
    S.MF.companionRightText:SetPoint("RIGHT", companionOverlay, "RIGHT", -4, 0)
    S.MF.companionRightText:SetText("")

    companionOverlay:SetScript("OnEnter", function(self)
        local info = GetDelveCompanionInfo()
        if info and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(info.name or "companion", 1, 0.82, 0)
            if info.isMaxLevel then
                GameTooltip:AddLine(string_format("level %d (max level)", info.level), 0.20, 1.00, 0.40)
            else
                GameTooltip:AddLine(string_format("level %d", info.level), 1, 1, 1)
                local curFmt = BreakUpLargeNumbers(info.currentXP)
                local maxFmt = BreakUpLargeNumbers(info.nextLevelXP)
                GameTooltip:AddDoubleLine("experience:", string_format("%s / %s (%.1f%%)", curFmt, maxFmt, info.pct), 0.7,
                    0.7, 0.7, 1, 1, 1)
            end
            if info.description and info.description ~= "" then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(info.description, 0.6, 0.6, 0.6, true)
            end
            GameTooltip:Show()
        end
    end)
    companionOverlay:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    -- Drag handle (shown only when unlocked)
    S.MF.dragBar = CreateFrame("Frame", nil, S.MF, "BackdropTemplate")
    S.MF.dragBar:SetPoint("TOPLEFT", S.MF, "TOPLEFT", 0, 0)
    S.MF.dragBar:SetPoint("TOPRIGHT", S.MF, "TOPRIGHT", 0, 0)
    S.MF.dragBar:SetHeight(4)
    S.MF.dragBar:SetBackdrop(sfui.widgets.BG_ONLY_BACKDROP)
    S.MF.dragBar:SetBackdropColor(0.4, 0.0, 1.0, 0.6)
    S.MF.dragBar:SetScript("OnMouseDown", function() S.MF:StartMoving() end)
    S.MF.dragBar:SetScript("OnMouseUp", function()
        S.MF:StopMovingOrSizing()
        if SfuiDB then
            local point, _, relativePoint, x, y = S.MF:GetPoint()
            if point then
                SfuiDB.mythicHudPoint         = point
                SfuiDB.mythicHudRelativePoint = relativePoint
                SfuiDB.mythicHudX             = x
                SfuiDB.mythicHudY             = y
                SfuiDB.questlogPoint          = point
                SfuiDB.questlogRelativePoint  = relativePoint
                SfuiDB.questlogX              = x
                SfuiDB.questlogY              = y
            end
        end
        if sfui.questlog and sfui.questlog.UpdateAnchor then
            sfui.questlog.UpdateAnchor()
        end
        if sfui.tracker and sfui.tracker.boons and sfui.tracker.boons.UpdateAnchor then
            sfui.tracker.boons.UpdateAnchor()
        end
    end)
    S.MF.dragBar:Hide()

    S.MF:Hide()

    if sfui.tracker and sfui.tracker.boons and sfui.tracker.boons.EnsureDelveHUDHooked then
        sfui.tracker.boons.EnsureDelveHUDHooked()
    end
end

-- ─── Delve Badge Pool ─────────────────────────────────────
-- Renders badges for Delve currencies (Nemesis 3/4, Lives 4, Keys 1),
-- Bountiful status, and active Delve spells.
local function GetOrCreateDelveBadge(idx)
    local badges = S.MF.delveBadges
    if badges[idx] then
        badges[idx].frame:Show()
        return badges[idx]
    end

    local frame = CreateFrame("Frame", nil, S.MF.delveRow)
    frame:SetHeight(18)
    frame:EnableMouse(true)

    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", frame, "LEFT", 0, 0)

    local text = MakeText(frame, "SfuiFontNormalSmall", 1, 1, 1, 1, "LEFT")
    text:SetPoint("LEFT", icon, "RIGHT", 4, 0)

    local stackText = MakeText(frame, "SfuiFontNormalSmall", 1, 1, 1, 1, "RIGHT")
    stackText:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -1)

    frame:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:ClearLines()
        if self.title then
            GameTooltip:AddLine(self.title, 1, 0.82, 0)
        end
        if self.customTooltip and self.customTooltip ~= "" then
            GameTooltip:AddLine(self.customTooltip, 1, 1, 1, true)
        elseif self.spellID then
            if GameTooltip.SetSpellByID then
                GameTooltip:SetSpellByID(self.spellID)
            else
                local spellName = sfui.common.get_spell_name(self.spellID)
                if spellName then GameTooltip:AddLine(spellName, 1, 1, 1) end
            end
        end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    badges[idx] = { frame = frame, icon = icon, text = text, stackText = stackText }
    return badges[idx]
end

local function HideExtraDelveBadges(count)
    for i = count + 1, #S.MF.delveBadges do
        S.MF.delveBadges[i].frame:Hide()
    end
end

-- ─── Boss Row Pool ────────────────────────────────────────
local bossRowH = 18

local function GetOrCreateBossRow(idx)
    local rows = S.MF.bossRows
    if rows[idx] then
        rows[idx].row:Show()
        return rows[idx]
    end

    local row = CreateFrame("Frame", nil, S.MF.bossContainer)
    row:SetHeight(bossRowH)
    row:Show()

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(12, 12)
    icon:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -2)
    if not pcall(icon.SetAtlas, icon, "ui-questtracker-objective-nub", false) then
        icon:SetTexture("Interface/QuestFrame/UI-Quest-BulletPoint")
    end

    local checkTex = row:CreateTexture(nil, "OVERLAY")
    checkTex:SetSize(14, 14)
    checkTex:SetTexture("Interface/RaidFrame/ReadyCheck-Ready")
    checkTex:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -1)
    checkTex:Hide()

    local nameText = MakeText(row, "SfuiFontNormalSmall", CLR_WHITE_R, CLR_WHITE_G, CLR_WHITE_B)
    nameText:SetPoint("TOPLEFT", icon, "TOPRIGHT", 4, 0)
    nameText:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(true)

    local splitText = MakeText(row, "SfuiFontNormalSmall", CLR_DIM_R, CLR_DIM_G, CLR_DIM_B)
    splitText:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    splitText:SetJustifyH("RIGHT")
    splitText:SetText("")

    rows[idx] = { row = row, icon = icon, check = checkTex, name = nameText, split = splitText }
    return rows[idx]
end

-- Only iterate from count+1 to _lastBossCount — not a hard-coded 20.
local function HideExtraBossRows(count)
    for i = count + 1, S._lastBossCount do
        if S.MF.bossRows[i] then
            S.MF.bossRows[i].row:Hide()
        end
    end
    S._lastBossCount = count
end

-- ─── Affix Frame Pool (M+ only) ───────────────────────────
local function BuildAffixRow(affixes)
    local n    = affixes and #affixes or 0
    local size = 20
    local gap  = 4

    for i = n + 1, #S.MF.affixes do
        S.MF.affixes[i].frame:Hide()
    end

    if n == 0 then
        if S._mode ~= "mythic" then
            S.MF.affixRow:Hide()
            S.MF.affixRow:SetHeight(0)
        else
            S.MF.affixRow:Show()
            S.MF.affixRow:SetHeight(22)
        end
        return
    end

    S.MF.affixRow:Show()
    local xOff = 0
    for i = 1, n do
        local affixID = affixes[i]
        local af = S.MF.affixes[i]

        if not af then
            local frame = CreateFrame("Frame", nil, S.MF.affixRow)
            frame:SetSize(size, size)
            frame:EnableMouse(true)
            local icon = frame:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints(frame)
            sfui.common.set_square_icon_coords(icon)

            local border = frame:CreateTexture(nil, "OVERLAY")
            border:SetTexture("Interface/Buttons/WHITE8X8")
            border:SetVertexColor(0, 0, 0, 0.8)
            border:SetPoint("TOPLEFT", frame, "TOPLEFT", -1, 1)
            border:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 1, -1)
            icon:SetDrawLayer("ARTWORK", 1)

            frame:SetScript("OnEnter", function(self)
                if GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    if self.affixName then GameTooltip:SetText(self.affixName) end
                    if self.affixDesc then GameTooltip:AddLine(self.affixDesc, nil, nil, nil, true) end
                    GameTooltip:Show()
                end
            end)
            frame:SetScript("OnLeave", function()
                if GameTooltip then GameTooltip:Hide() end
            end)
            af = { frame = frame, icon = icon }
            S.MF.affixes[i] = af
        end

        af.frame:SetSize(size, size)
        af.frame:ClearAllPoints()
        af.frame:SetPoint("LEFT", S.MF.affixRow, "LEFT", xOff, 0)
        af.frame:Show()

        local name, desc, fileDataID
        if C_ChallengeMode and C_ChallengeMode.GetAffixInfo then
            name, desc, fileDataID = C_ChallengeMode.GetAffixInfo(affixID)
        end
        af.icon:SetTexture(fileDataID or nil)
        af.frame.affixName = name or nil
        af.frame.affixDesc = desc or nil

        xOff = xOff + size + gap
    end

    S.MF.affixRow:SetHeight(22)
end

-- ─── Chest Tick Placement ─────────────────────────────────
local function PlaceChestTicks()
    if S._timeLimit <= 0 or not S.MF or not S.MF.timerOverlay then return end
    local barW = S.MF.timerSection:GetWidth()
    if barW <= 0 then barW = (HUD_W or 280) - (HUD_PAD * 2) end
    -- +3 chest = 60% of time limit, +2 chest = 80% of time limit
    S.MF.tick3:ClearAllPoints()
    S.MF.tick3:SetPoint("LEFT", S.MF.timerOverlay, "LEFT", barW * 0.60, 0)
    S.MF.tick2:ClearAllPoints()
    S.MF.tick2:SetPoint("LEFT", S.MF.timerOverlay, "LEFT", barW * 0.80, 0)
end

-- ─── Layout ───────────────────────────────────────────────
local function RelayoutHUD(numBoss, isDelve, delveRowH, hasForces, hasCompanion)
    local isMythic = (S._mode == "mythic")
    local totalBossH = 0

    for i = 1, numBoss do
        local r = S.MF.bossRows[i]
        if r then
            r.row:Show()
            local rH = r.row:GetHeight()
            if not rH or rH <= 0 then rH = bossRowH or 18 end
            r.row:ClearAllPoints()
            r.row:SetPoint("LEFT", S.MF.bossContainer, "LEFT", 0, 0)
            r.row:SetPoint("RIGHT", S.MF.bossContainer, "RIGHT", 0, 0)
            r.row:SetPoint("TOP", S.MF.bossContainer, "TOP", 0, -totalBossH)
            totalBossH = totalBossH + rH + 3
        end
    end
    if totalBossH > 0 then
        totalBossH = totalBossH - 3
    end
    local bossH = totalBossH
    S.MF.bossContainer:SetHeight(bossH)

    if isMythic then
        S.MF.delveRow:Hide()
        S.MF.affixRow:ClearAllPoints()
        S.MF.affixRow:SetPoint("TOPLEFT", S.MF.header, "BOTTOMLEFT", 0, -4)
        S.MF.affixRow:SetPoint("TOPRIGHT", S.MF.header, "BOTTOMRIGHT", 0, -4)
        S.MF.affixRow:Show()
        S.MF.affixRow:SetHeight(22)

        S.MF.timerSection:Show()
        S.MF.timerSection:SetHeight(16)
        PlaceChestTicks()
        if S.MF.deathFrame then S.MF.deathFrame:Show() end
        if S.MF.resFrame then S.MF.resFrame:Show() end
        S.MF.sep1:SetShown(bossH > 0)
        S.MF.sep1:ClearAllPoints()
        S.MF.sep1:SetPoint("TOPLEFT", S.MF.timerSection, "BOTTOMLEFT", 0, -4)
        S.MF.sep1:SetPoint("TOPRIGHT", S.MF.timerSection, "BOTTOMRIGHT", 0, -4)

        S.MF.bossContainer:ClearAllPoints()
        S.MF.bossContainer:SetPoint("TOPLEFT", S.MF.sep1, "BOTTOMLEFT", 0, -4)
        S.MF.bossContainer:SetPoint("TOPRIGHT", S.MF.sep1, "BOTTOMRIGHT", 0, -4)

        S.MF.sep2:ClearAllPoints()
        S.MF.sep2:SetPoint("TOPLEFT", S.MF.bossContainer, "BOTTOMLEFT", 0, -4)
        S.MF.sep2:SetPoint("TOPRIGHT", S.MF.bossContainer, "BOTTOMRIGHT", 0, -4)
        S.MF.sep2:Show()

        S.MF.forcesSection:ClearAllPoints()
        S.MF.forcesSection:SetPoint("TOPLEFT", S.MF.sep2, "BOTTOMLEFT", 0, -4)
        S.MF.forcesSection:SetPoint("TOPRIGHT", S.MF.sep2, "BOTTOMRIGHT", 0, -4)
        S.MF.forcesSection:Show()

        S.MF.sep3:Hide()
        S.MF.companionSection:Hide()

        local hdrH = (S.MF.header and S.MF.header:GetHeight()) or 24
        local affixH = 4 + 22
        local totalH = HUD_PAD + hdrH + affixH + (6 + 16) + (bossH > 0 and (4 + 1 + 4 + bossH) or 0) + (4 + 1 + 4 + 14) +
            HUD_PAD
        S.MF:SetHeight(math_max(60, totalH))
    elseif isDelve then
        S.MF.delveRow:SetShown(delveRowH > 0)
        S.MF.affixRow:Hide()
        S.MF.timerSection:Hide()
        S.MF.timerSection:SetHeight(0)
        S.MF.tick2:Hide()
        S.MF.tick3:Hide()
        if S.MF.deathFrame then S.MF.deathFrame:Hide() end
        if S.MF.resFrame then S.MF.resFrame:Hide() end

        local topAnchor = (delveRowH > 0) and S.MF.delveRow or S.MF.header

        S.MF.sep1:SetShown(bossH > 0)
        S.MF.sep1:ClearAllPoints()
        S.MF.sep1:SetPoint("TOPLEFT", topAnchor, "BOTTOMLEFT", 0, -4)
        S.MF.sep1:SetPoint("TOPRIGHT", topAnchor, "BOTTOMRIGHT", 0, -4)

        S.MF.bossContainer:ClearAllPoints()
        if bossH > 0 then
            S.MF.bossContainer:SetPoint("TOPLEFT", S.MF.sep1, "BOTTOMLEFT", 0, -4)
            S.MF.bossContainer:SetPoint("TOPRIGHT", S.MF.sep1, "BOTTOMRIGHT", 0, -4)
        else
            S.MF.bossContainer:SetPoint("TOPLEFT", topAnchor, "BOTTOMLEFT", 0, -2)
            S.MF.bossContainer:SetPoint("TOPRIGHT", topAnchor, "BOTTOMRIGHT", 0, -2)
        end

        S.MF.sep2:ClearAllPoints()
        S.MF.sep2:SetPoint("TOPLEFT", S.MF.bossContainer, "BOTTOMLEFT", 0, -4)
        S.MF.sep2:SetPoint("TOPRIGHT", S.MF.bossContainer, "BOTTOMRIGHT", 0, -4)
        S.MF.sep2:SetShown(hasForces)

        S.MF.forcesSection:ClearAllPoints()
        S.MF.forcesSection:SetPoint("TOPLEFT", S.MF.sep2, "BOTTOMLEFT", 0, -4)
        S.MF.forcesSection:SetPoint("TOPRIGHT", S.MF.sep2, "BOTTOMRIGHT", 0, -4)
        S.MF.forcesSection:SetShown(hasForces)

        local prevSec = hasForces and S.MF.forcesSection or (bossH > 0 and S.MF.bossContainer or topAnchor)
        if hasCompanion then
            S.MF.sep3:ClearAllPoints()
            S.MF.sep3:SetPoint("TOPLEFT", prevSec, "BOTTOMLEFT", 0, -4)
            S.MF.sep3:SetPoint("TOPRIGHT", prevSec, "BOTTOMRIGHT", 0, -4)
            S.MF.sep3:Show()

            S.MF.companionSection:ClearAllPoints()
            S.MF.companionSection:SetPoint("TOPLEFT", S.MF.sep3, "BOTTOMLEFT", 0, -4)
            S.MF.companionSection:SetPoint("TOPRIGHT", S.MF.sep3, "BOTTOMRIGHT", 0, -4)
            S.MF.companionSection:Show()
        else
            S.MF.sep3:Hide()
            S.MF.companionSection:Hide()
        end

        local dRowGap = delveRowH > 0 and (4 + delveRowH) or 0
        local sep1H   = bossH > 0 and (4 + 1 + 4) or 0
        local bossGap = bossH > 0 and bossH or 0
        local forcesH = hasForces and (4 + 1 + 4 + 14) or 0
        local compH   = hasCompanion and (4 + 1 + 4 + 14) or 0
        local totalH  = HUD_PAD + 24 + dRowGap + sep1H + bossGap + forcesH + compH + HUD_PAD
        S.MF:SetHeight(math_max(50, totalH))
    else
        -- Regular Dungeon / Scenario
        S.MF.delveRow:Hide()
        S.MF.affixRow:Hide()
        S.MF.timerSection:Hide()
        S.MF.timerSection:SetHeight(0)
        S.MF.tick2:Hide()
        S.MF.tick3:Hide()
        if S.MF.deathFrame then S.MF.deathFrame:Hide() end
        if S.MF.resFrame then S.MF.resFrame:Hide() end

        S.MF.sep1:SetShown(bossH > 0)
        S.MF.sep1:ClearAllPoints()
        S.MF.sep1:SetPoint("TOPLEFT", S.MF.header, "BOTTOMLEFT", 0, -4)
        S.MF.sep1:SetPoint("TOPRIGHT", S.MF.header, "BOTTOMRIGHT", 0, -4)

        S.MF.bossContainer:ClearAllPoints()
        if bossH > 0 then
            S.MF.bossContainer:SetPoint("TOPLEFT", S.MF.sep1, "BOTTOMLEFT", 0, -4)
            S.MF.bossContainer:SetPoint("TOPRIGHT", S.MF.sep1, "BOTTOMRIGHT", 0, -4)
        else
            S.MF.bossContainer:SetPoint("TOPLEFT", S.MF.header, "BOTTOMLEFT", 0, -6)
            S.MF.bossContainer:SetPoint("TOPRIGHT", S.MF.header, "BOTTOMRIGHT", 0, -6)
        end

        S.MF.sep2:ClearAllPoints()
        S.MF.sep2:SetPoint("TOPLEFT", S.MF.bossContainer, "BOTTOMLEFT", 0, -4)
        S.MF.sep2:SetPoint("TOPRIGHT", S.MF.bossContainer, "BOTTOMRIGHT", 0, -4)
        S.MF.sep2:SetShown(hasForces)

        S.MF.forcesSection:ClearAllPoints()
        S.MF.forcesSection:SetPoint("TOPLEFT", S.MF.sep2, "BOTTOMLEFT", 0, -4)
        S.MF.forcesSection:SetPoint("TOPRIGHT", S.MF.sep2, "BOTTOMRIGHT", 0, -4)
        S.MF.forcesSection:SetShown(hasForces)

        S.MF.sep3:Hide()
        S.MF.companionSection:Hide()

        local sep1H   = bossH > 0 and (4 + 1 + 4) or 0
        local bossGap = bossH > 0 and bossH or 0
        local forcesH = hasForces and (4 + 1 + 4 + 14) or 0
        local totalH  = HUD_PAD + 24 + sep1H + bossGap + forcesH + HUD_PAD
        S.MF:SetHeight(math_max(50, totalH))
    end
end


I.BuildHUDFrame        = BuildHUDFrame
I.GetOrCreateDelveBadge = GetOrCreateDelveBadge
I.HideExtraDelveBadges = HideExtraDelveBadges
I.GetOrCreateBossRow   = GetOrCreateBossRow
I.HideExtraBossRows    = HideExtraBossRows
I.BuildAffixRow        = BuildAffixRow
I.PlaceChestTicks      = PlaceChestTicks
I.RelayoutHUD          = RelayoutHUD
