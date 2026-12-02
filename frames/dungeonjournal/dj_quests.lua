local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
local GameTooltip = sfui.common.get_tooltip() -- private addon tooltip (methods.md §3.7.2)
sfui.dungeonjournal = sfui.dungeonjournal or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/dungeonjournal/dj_quests.lua
--  Quest selection list + detail/reward panel for the Camelot Dungeon Journal.
--  Uses frame pooling for quest buttons and reward item rows.
--  Supports faction filtering (Alliance / Horde / Both), completion checks,
--  and interactive item reward tooltips/links.
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

-- ─── Constants ────────────────────────────────────────────────────────────────
local QUEST_BTN_H        = 46
local QUEST_BTN_PAD      = 4
local REWARD_ROW_H       = 46
local REWARD_ROW_PAD     = 4
local ICON_SZ            = 34
local QUEST_LIST_W       = 200

local _G                 = _G
local CreateFrame        = _G.CreateFrame
local UnitLevel          = _G.UnitLevel
local ipairs             = _G.ipairs
local pcall              = _G.pcall
local tostring           = _G.tostring
local type               = _G.type
local wipe               = sfui.common.wipe
local math_ceil          = _G.math.ceil
local math_max           = _G.math.max
local string_format      = _G.string.format
local table_concat       = _G.table.concat

local issecretvalue      = sfui.safety.issecretvalue

local theme              = sfui.theme
local common             = sfui.common

-- ─── Locals & State ───────────────────────────────────────────────────────────
local questPanel         = nil
local questListScroll    = nil
local questListContent   = nil
local detailScroll       = nil
local detailContent      = nil
local questHeaderFrame   = nil

local questButtons       = {}
local rewardButtons      = {}

local selectedQuestIndex   = 1
local lastSelectedQuestBtn = nil
local currentPeerSnapshot  = nil
local currentQuestRewardSet = {}

-- ─── Shared Dungeon Journal & Status Aliases ─────────────────────────────────
local dj                 = sfui.dungeonjournal
local GetPlayerFaction   = dj.GetPlayerFaction
local DJ_DB              = dj.GetDB
local GetCurrentDungeon  = dj.GetCurrentDungeon
local GetQualityColor    = dj.GetQualityColor
local IsQuestCompleted   = dj.IsQuestCompleted
local IsQuestInLog       = dj.IsQuestActive

local function IsQuestShareable(questID, quest)
    if quest and quest.shareable ~= nil then
        return quest.shareable
    end
    if questID and IsQuestInLog(questID) then
        if sfui.api and sfui.api.IsQuestPushable then
            return sfui.api.IsQuestPushable(questID)
        elseif _G.C_QuestLog and _G.C_QuestLog.IsPushableQuest then
            return _G.C_QuestLog.IsPushableQuest(questID)
        end
    end
    return nil
end

local function CanShareQuestNow(questID, quest)
    if not IsQuestInLog(questID) then return false end
    if sfui.api and sfui.api.IsQuestPushable then
        local ok = sfui.api.IsQuestPushable(questID)
        if quest and quest.shareable == false then return false end
        return ok
    end
    return false
end

local function ShareQuest(questID)
    if questID and sfui.api and sfui.api.ShareQuest then
        sfui.api.ShareQuest(questID)
    end
end

local reusedObjectiveLines = {}
local function GetLiveQuestObjectives(questID)
    if not questID then return nil end
    if _G.C_QuestLog and _G.C_QuestLog.GetQuestObjectives then
        local objectives = _G.C_QuestLog.GetQuestObjectives(questID)
        if type(objectives) == "table" and #objectives > 0 then
            wipe(reusedObjectiveLines)
            for _, obj in ipairs(objectives) do
                if type(obj) == "table" and obj.text and obj.text ~= "" then
                    local isFinished = obj.finished or
                    (obj.numRequired and obj.numRequired > 0 and obj.numFulfilled and obj.numFulfilled >= obj.numRequired)
                    if isFinished then
                        reusedObjectiveLines[#reusedObjectiveLines + 1] = "|cff00ff00[done]|r " .. obj.text
                    else
                        reusedObjectiveLines[#reusedObjectiveLines + 1] = "|cffffd100[ ]|r " .. obj.text
                    end
                end
            end
            if #reusedObjectiveLines > 0 then
                return table_concat(reusedObjectiveLines, "\n")
            end
        end
    end
    return nil
end

local function GetQuestObjectiveText(quest)
    if not quest then return nil end
    if quest.id and IsQuestInLog(quest.id) then
        local live = GetLiveQuestObjectives(quest.id)
        if live and live ~= "" then return live end
    end
    return quest.objective or quest.objectives or nil
end


local RenderQuestDetail

local function ApplyQuestButtonSelectedStyle(btn, isSelected, accent)
    if not btn then return end
    if btn._isDone then
        if isSelected then
            btn.nameText:SetTextColor(0.40, 0.95, 0.40, 1)
            btn:SetBackdropColor(0.06, 0.18, 0.08, 0.95)
            btn:SetBackdropBorderColor(0.25, 0.85, 0.35, 0.9)
        else
            btn.nameText:SetTextColor(0.55, 0.80, 0.55, 1)
            btn:SetBackdropColor(0.04, 0.11, 0.05, 0.60)
            btn:SetBackdropBorderColor(0.15, 0.45, 0.20, 0.70)
        end
    else
        if isSelected then
            btn.nameText:SetTextColor(accent[1], accent[2], accent[3], 1)
            btn:SetBackdropColor(0.14, 0.14, 0.18, 0.95)
            btn:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.6)
        else
            if btn._isActive then
                btn.nameText:SetTextColor(1, 1, 1, 1)
            else
                btn.nameText:SetTextColor(0.85, 0.85, 0.85, 1)
            end
            btn:SetBackdropColor(0.08, 0.08, 0.10, 0.0)
            btn:SetBackdropBorderColor(0, 0, 0, 0)
        end
    end
end

local function OnQuestButtonClick(btn)
    local idx = btn._questIdx
    if not idx then return end
    selectedQuestIndex = idx
    DJ_DB().lastQuest = idx
    local pal = theme and theme.GetPalette and theme.GetPalette()
    local accent = (pal and pal.accentColor) or { 1, 0.78, 0.2, 1 }
    if lastSelectedQuestBtn and lastSelectedQuestBtn ~= btn and lastSelectedQuestBtn:IsShown() then
        ApplyQuestButtonSelectedStyle(lastSelectedQuestBtn, false, accent)
    end
    ApplyQuestButtonSelectedStyle(btn, true, accent)
    lastSelectedQuestBtn = btn
    if RenderQuestDetail then
        RenderQuestDetail(btn._questData, GetCurrentDungeon(), currentPeerSnapshot)
    end
end

local function OnRewardEnter(self)
    local itemID = self.itemID
    if not itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local itemLink = sfui.dungeonjournal and sfui.dungeonjournal.ResolveItemLink and sfui.dungeonjournal.ResolveItemLink(self, itemID)
    if itemLink then
        GameTooltip:SetHyperlink(itemLink)
    else
        GameTooltip:SetItemByID(itemID)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cff888888<shift-click to link · ctrl-click to view>|r", 0.6, 0.6, 0.6)
    GameTooltip:Show()
    if sfui.dungeonjournal and sfui.dungeonjournal.ShowCompareTooltip then
        sfui.dungeonjournal.ShowCompareTooltip(GameTooltip, false)
    end
end

local function OnRewardLeave()
    if sfui.dungeonjournal and sfui.dungeonjournal.HideCompareTooltip then
        sfui.dungeonjournal.HideCompareTooltip(GameTooltip)
    else
        GameTooltip:Hide()
    end
end

local function OnRewardClick(self, mouseBtn)
    if self.itemID and sfui.dungeonjournal and sfui.dungeonjournal.HandleItemClick then
        sfui.dungeonjournal.HandleItemClick(self, mouseBtn, self.itemID)
    end
end

local function OnSummaryBarEnter(self)
    local inProg = self._inProg or 0
    local completed = self._completed or 0
    local total = self._total or 0
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("dungeon quest progress", 1, 0.82, 0)
    GameTooltip:AddLine(string_format("in progress (picked up): %d / %d", inProg, total), 0, 0.9, 1)
    GameTooltip:AddLine(string_format("completed: %d / %d", completed, total), 0, 1, 0)
    GameTooltip:AddLine(string_format("not picked up: %d / %d", total - inProg - completed, total), 0.75, 0.75, 0.75)
    GameTooltip:Show()
end

-- ─── Quest Button Pool ────────────────────────────────────────────────────────
local function AcquireQuestButton(pool, parent)
    for _, btn in ipairs(pool) do
        if not btn:IsShown() then return btn end
    end

    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetHeight(QUEST_BTN_H)
    common.apply_flat_backdrop(btn, { 0.08, 0.08, 0.10, 0.0 }, { 0, 0, 0, 0 })

    -- Faction / Status Icon
    local ico = btn:CreateTexture(nil, "ARTWORK")
    btn.icon = ico
    ico:SetSize(20, 20)
    ico:SetPoint("LEFT", btn, "LEFT", 6, 0)

    -- Quest Title (anchored to top of button)
    local name = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    btn.nameText = name
    name:SetPoint("TOPLEFT", btn, "TOPLEFT", 30, -6)
    name:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -26, -6)
    name:SetHeight(14)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)

    -- Status & Level subtext (anchored to bottom of button)
    local statusText = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btn.statusText = statusText
    statusText:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 30, 6)
    statusText:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -26, 6)
    statusText:SetHeight(12)
    statusText:SetJustifyH("LEFT")
    statusText:SetWordWrap(false)

    -- Checkmark icon on right for completed quests
    local checkIcon = btn:CreateTexture(nil, "OVERLAY")
    btn.checkIcon = checkIcon
    checkIcon:SetSize(16, 16)
    checkIcon:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    checkIcon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    checkIcon:Hide()

    -- Highlight
    local hi = btn:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints()
    hi:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hi:SetBlendMode("ADD")
    hi:SetAlpha(0.25)

    btn:SetScript("OnClick", OnQuestButtonClick)
    pool[#pool + 1] = btn
    return btn
end

-- ─── Reward Button Pool ───────────────────────────────────────────────────────
local function AcquireRewardButton(pool, parent)
    for _, btn in ipairs(pool) do
        if not btn:IsShown() then return btn end
    end

    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetHeight(REWARD_ROW_H)
    common.apply_flat_backdrop(btn, { 0.06, 0.06, 0.08, 0.7 }, { 0.15, 0.15, 0.18, 0.8 })

    -- Icon frame
    local iconBtn = CreateFrame("Frame", nil, btn, "BackdropTemplate")
    btn.iconBtn = iconBtn
    iconBtn:SetSize(ICON_SZ, ICON_SZ)
    iconBtn:SetPoint("LEFT", btn, "LEFT", 6, 0)
    iconBtn:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })

    local iconTex = iconBtn:CreateTexture(nil, "ARTWORK")
    btn.iconTex = iconTex
    iconTex:SetAllPoints()
    sfui.common.set_square_icon_coords(iconTex)

    -- Item Name
    local nameText = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    btn.nameText = nameText
    nameText:SetPoint("TOPLEFT", iconBtn, "TOPRIGHT", 8, -2)
    nameText:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -8, -2)
    nameText:SetHeight(14)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)

    -- Subtext (Slot · Subclass)
    local subText = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btn.subText = subText
    subText:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -3)
    subText:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -8, 0)
    subText:SetHeight(12)
    subText:SetJustifyH("LEFT")
    subText:SetWordWrap(false)
    subText:SetTextColor(0.65, 0.65, 0.65, 1)

    -- Highlight
    local hi = btn:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints()
    hi:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    hi:SetBlendMode("ADD")
    hi:SetAlpha(0.2)

    btn:SetScript("OnEnter", OnRewardEnter)
    btn:SetScript("OnLeave", OnRewardLeave)
    btn:SetScript("OnClick", OnRewardClick)
    pool[#pool + 1] = btn
    return btn
end

local ReleaseAll = dj.ReleaseAll

-- ─── Render Quest Detail ──────────────────────────────────────────────────────
RenderQuestDetail = function(quest, dungeon, peerSnapshot)
    if not detailScroll or not detailContent then return end
    ReleaseAll(rewardButtons)
    wipe(currentQuestRewardSet)

    local pal    = theme.GetPalette()
    local accent = pal and pal.accentColor or { 1, 0.78, 0.2, 1 }

    if not quest then
        if questHeaderFrame then
            questHeaderFrame.title:SetText("no quest selected")
            questHeaderFrame.sub:SetText("choose a quest from the list on the left")
        end
        if detailContent.infoFrame then detailContent.infoFrame:Hide() end
        detailContent:SetHeight(10)
        if detailScroll and detailScroll.SetVerticalScroll then
            detailScroll:SetVerticalScroll(0)
        end
        if detailScroll and detailScroll.ScrollBar and detailScroll.ScrollBar.UpdateVisibility then
            detailScroll.ScrollBar:UpdateVisibility()
        end
        return
    end

    -- Update Header
    if questHeaderFrame then
        local isDone   = IsQuestCompleted(quest.id)
        local isActive = not isDone and IsQuestInLog(quest.id)
        local qTitle   = quest.name or ("quest #" .. (quest.id or "?"))

        if isDone then
            questHeaderFrame.title:SetText(qTitle .. "  |cff00ff00[completed]|r")
            questHeaderFrame.title:SetTextColor(0.45, 0.95, 0.45, 1)
        elseif isActive then
            questHeaderFrame.title:SetText(qTitle .. "  |cff00e5ff[in quest log]|r")
            questHeaderFrame.title:SetTextColor(accent[1], accent[2], accent[3], 1)
        else
            questHeaderFrame.title:SetText(qTitle)
            questHeaderFrame.title:SetTextColor(accent[1], accent[2], accent[3], 1)
        end

        local fColor = "|cffffd100"
        local fLower = quest.faction and quest.faction:lower() or "both"
        if fLower == "alliance" then
            fColor = "|cff00aaff"
        elseif fLower == "horde" then
            fColor = "|cffff4444"
        end

        local tagsLine1 = {}
        if dungeon and dungeon.name then
            tagsLine1[#tagsLine1 + 1] = dungeon.name
        end
        local minLvl = quest.minLevel or
        (sfui.dj_camelot and sfui.dj_camelot.questMinLevels and sfui.dj_camelot.questMinLevels[quest.id])
        if minLvl and quest.level then
            tagsLine1[#tagsLine1 + 1] = "req lvl " .. minLvl .. "  ·  rec lvl " .. quest.level
        elseif quest.level then
            tagsLine1[#tagsLine1 + 1] = "level " .. quest.level
        end
        if quest.xp and quest.xp > 0 then
            tagsLine1[#tagsLine1 + 1] = "|cffffd166~" .. tostring(quest.xp) .. " xp|r"
        end

        local tagsLine2 = {}
        if isDone then
            tagsLine2[#tagsLine2 + 1] = "|cff00ff00completed|r"
        elseif isActive then
            tagsLine2[#tagsLine2 + 1] = "|cff00e5ffpicked up (in log)|r"
        elseif minLvl and (UnitLevel("player") or 1) < minLvl then
            tagsLine2[#tagsLine2 + 1] = "|cffff4444locked (req lvl " .. minLvl .. ")|r"
        else
            tagsLine2[#tagsLine2 + 1] = "|cffffaa00not picked up|r"
        end
        if quest.faction then
            tagsLine2[#tagsLine2 + 1] = fColor .. fLower .. "|r"
        end
        if quest.pickedUpInDungeon then
            tagsLine2[#tagsLine2 + 1] = "|cff00e5ffinside dungeon|r"
        end
        if quest.hasPrereq or quest.prereq or (quest.prerequisites and #quest.prerequisites > 0) then
            tagsLine2[#tagsLine2 + 1] = "|cffffaa00quest chain|r"
        end
        local shareable = IsQuestShareable(quest.id, quest)
        if shareable == true then
            tagsLine2[#tagsLine2 + 1] = "|cff00ff00shareable|r"
        elseif shareable == false then
            tagsLine2[#tagsLine2 + 1] = "|cff888888not shareable|r"
        end

        local str1 = table_concat(tagsLine1, "  ·  ")
        local str2 = table_concat(tagsLine2, "  ·  ")
        if str2 ~= "" then
            questHeaderFrame.sub:SetText(str1 .. "\n" .. str2)
        else
            questHeaderFrame.sub:SetText(str1)
        end
    end

    -- Details Info Container
    local info = detailContent.infoFrame
    if not info then
        info = CreateFrame("Frame", nil, detailContent)
        detailContent.infoFrame = info
        info:SetPoint("TOPLEFT", detailContent, "TOPLEFT", 8, -6)
        info:SetPoint("TOPRIGHT", detailContent, "TOPRIGHT", -8, -6)

        local FONT_DESC  = _G.GameFontNormalMed2 and "GameFontNormalMed2" or "GameFontNormal"
        local FONT_LABEL = _G.GameFontHighlightMed2 and "GameFontHighlightMed2" or
        (_G.GameFontHighlight and "GameFontHighlight" or "GameFontNormal")

        local oLabel     = info:CreateFontString(nil, "OVERLAY", FONT_LABEL)
        info.oLabel      = oLabel
        oLabel:SetText("objectives:")
        oLabel:SetTextColor(accent[1], accent[2], accent[3], 1)

        local oText = info:CreateFontString(nil, "OVERLAY", FONT_DESC)
        info.oText = oText
        oText:SetJustifyH("LEFT")
        oText:SetWordWrap(true)

        local pLabel = info:CreateFontString(nil, "OVERLAY", FONT_LABEL)
        info.pLabel = pLabel
        pLabel:SetText("starts from:")
        pLabel:SetTextColor(accent[1], accent[2], accent[3], 1)

        local pText = info:CreateFontString(nil, "OVERLAY", FONT_DESC)
        info.pText = pText
        pText:SetJustifyH("LEFT")
        pText:SetWordWrap(true)

        local tLabel = info:CreateFontString(nil, "OVERLAY", FONT_LABEL)
        info.tLabel = tLabel
        tLabel:SetText("turns in to:")
        tLabel:SetTextColor(accent[1], accent[2], accent[3], 1)

        local tText = info:CreateFontString(nil, "OVERLAY", FONT_DESC)
        info.tText = tText
        tText:SetJustifyH("LEFT")
        tText:SetWordWrap(true)

        local cLabel = info:CreateFontString(nil, "OVERLAY", FONT_LABEL)
        info.cLabel = cLabel
        cLabel:SetText("prerequisite:")
        cLabel:SetTextColor(accent[1], accent[2], accent[3], 1)

        local cText = info:CreateFontString(nil, "OVERLAY", FONT_DESC)
        info.cText = cText
        cText:SetJustifyH("LEFT")
        cText:SetWordWrap(true)

        local rLabel = detailContent:CreateFontString(nil, "OVERLAY", FONT_LABEL)
        info.rLabel = rLabel
        rLabel:SetText("rewards:")
        rLabel:SetTextColor(accent[1], accent[2], accent[3], 1)

        -- Share button
        local shareBtn = CreateFrame("Button", nil, info, "BackdropTemplate")
        info.shareBtn = shareBtn
        shareBtn:SetSize(130, 22)
        local sfs = shareBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        shareBtn.fs = sfs
        sfs:SetPoint("CENTER")
        sfs:SetText("share quest")

        if sfui.theme and sfui.theme.ApplyButtonStyle then
            sfui.theme.ApplyButtonStyle(shareBtn, false)
            sfui.theme.RegisterButton(shareBtn, false)
        else
            common.apply_flat_backdrop(shareBtn, { 0.10, 0.10, 0.14, 0.9 })
            shareBtn:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.6)
            sfs:SetTextColor(accent[1], accent[2], accent[3], 1)
        end

        shareBtn:SetScript("OnEnter", function(self)
            if not self._sfuiCamelotBg then
                self:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
            end
        end)
        shareBtn:SetScript("OnLeave", function(self)
            if not self._sfuiCamelotBg then
                self:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.6)
            end
        end)

        shareBtn:SetScript("OnClick", function()
            local q = detailContent.activeQuest
            if q and q.id then
                ShareQuest(q.id)
            end
        end)

        local function NormalizeCoordPair(x, y)
            if x and x > 1 then x = x / 100 end
            if y and y > 1 then y = y / 100 end
            return x, y
        end

        -- Helper to resolve mapID and coordinates for any quest
        local function ResolveQuestMapCoords(q)
            if not q or not q.id then return nil end
            local db = sfui.dj_camelot or (sfui.data and sfui.data.dj_camelot)

            -- 0. Prerequisite chain step: point to the current step the player is on
            if sfui.dungeonjournal and sfui.dungeonjournal.GetQuestChainInfo then
                local steps, currentStep = sfui.dungeonjournal.GetQuestChainInfo(q)
                if steps and currentStep then
                    if currentStep.pickedUpInDungeon then
                        local ec = currentStep.entranceCoords
                        if ec and ec.mapID then
                            local x, y = NormalizeCoordPair(ec.x, ec.y)
                            return ec.mapID, x, y, "entrance", currentStep, ec.detail
                        end
                        local curDungeon = GetCurrentDungeon()
                        if curDungeon and curDungeon.entrance and curDungeon.entrance.mapID then
                            local ent = curDungeon.entrance
                            local x, y = NormalizeCoordPair(ent.x, ent.y)
                            return ent.mapID, x, y, "entrance", currentStep
                        end
                        return nil
                    end
                    local c = currentStep.coords or
                    (db and ((db.GetQuestCoords and db.GetQuestCoords(currentStep.id)) or (db.questCoords and db.questCoords[currentStep.id])))
                    if c and c.mapID then
                        local x, y = NormalizeCoordPair(c.x, c.y)
                        return c.mapID, x, y, "chain_step", currentStep, c.detail
                    end
                end
            end

            -- 1. Explicit quest coordinates from database (skip outdoor coords if quest starts inside dungeon)
            local c = (not q.pickedUpInDungeon) and db and
            ((db.GetQuestCoords and db.GetQuestCoords(q.id)) or (db.questCoords and db.questCoords[q.id])) or nil
            if c and c.mapID then
                local x, y = NormalizeCoordPair(c.x, c.y)
                return c.mapID, x, y, "quest", nil, c.detail
            end

            -- 2. Quest log API map (if quest is in log)
            if C_QuestLog and C_QuestLog.GetQuestUiMapID then
                local qMap = C_QuestLog.GetQuestUiMapID(q.id)
                if not issecretvalue(qMap) and type(qMap) == "number" and qMap > 0 then
                    return qMap, nil, nil, "questlog"
                end
            end

            -- 3. Dungeon entrance coordinates
            local curDungeon = GetCurrentDungeon()
            if curDungeon and curDungeon.entrance and curDungeon.entrance.mapID then
                local ent = curDungeon.entrance
                local x, y = NormalizeCoordPair(ent.x, ent.y)
                return ent.mapID, x, y, "entrance"
            end

            -- 4. Dungeon zoneMapID or mapID
            if curDungeon and (curDungeon.zoneMapID or curDungeon.mapID) then
                return curDungeon.zoneMapID or curDungeon.mapID, nil, nil, "dungeon"
            end

            return nil
        end
        info.ResolveQuestMapCoords = ResolveQuestMapCoords

        local function FindTurninSpot(q)
            if not q then return nil end
            local spots = sfui.dj_camelot and sfui.dj_camelot.turninSpots
            if not spots then return nil end
            if q.id and spots[q.id] then return spots[q.id] end
            local turninLower = q.turnin and q.turnin:lower() or ""
            if turninLower ~= "" then
                for _, sp in ipairs(spots) do
                    if sp.targetName and turninLower:find(sp.targetName:lower(), 1, true) then
                        return sp
                    end
                    if sp.label then
                        local npcPrefix = sp.label:lower():match("^([^—]+)")
                        if npcPrefix then
                            npcPrefix = npcPrefix:gsub("%s+$", "")
                            if npcPrefix ~= "" and turninLower:find(npcPrefix, 1, true) then
                                return sp
                            end
                        end
                    end
                end
            end
            return nil
        end

        -- Show on Map button
        local mapBtn = CreateFrame("Button", nil, info, "BackdropTemplate")
        info.mapBtn = mapBtn
        mapBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        mapBtn:SetSize(124, 22)
        local mfs = mapBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        mapBtn.fs = mfs
        mfs:SetPoint("CENTER")
        mfs:SetText("show on map")

        if sfui.theme and sfui.theme.ApplyButtonStyle then
            sfui.theme.ApplyButtonStyle(mapBtn, false)
            sfui.theme.RegisterButton(mapBtn, false)
        else
            common.apply_flat_backdrop(mapBtn, { 0.10, 0.10, 0.14, 0.9 })
            mapBtn:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.6)
            mfs:SetTextColor(accent[1], accent[2], accent[3], 1)
        end

        mapBtn:SetScript("OnEnter", function(self)
            if not self._sfuiCamelotBg then
                self:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            GameTooltip:AddLine("show on map", accent[1], accent[2], accent[3])
            local q = detailContent.activeQuest
            local mapID, _, _, src, step, detail = ResolveQuestMapCoords(q)
            if src == "chain_step" and step then
                GameTooltip:AddLine(
                string_format("opens map and places a waypoint at current step: %s (%s).",
                    tostring(step.name or "chain step"):lower(), tostring(step.pickup or ""):lower()), 1, 1, 1, true)
            elseif src == "quest" then
                GameTooltip:AddLine("opens map and places a waypoint at the quest pickup location.", 1, 1, 1, true)
            elseif src == "entrance" then
                GameTooltip:AddLine("opens map and places a waypoint at the dungeon entrance.", 1, 1, 1, true)
            else
                GameTooltip:AddLine("opens the world map for this dungeon's zone.", 1, 1, 1, true)
            end
            if detail and detail ~= "" then
                GameTooltip:AddLine("location: " .. tostring(detail):lower(), 0.75, 0.85, 1.0, true)
            end
            if mapID and C_Map and C_Map.GetMapInfo then
                local minfo = C_Map.GetMapInfo(mapID)
                if minfo and minfo.name then
                    GameTooltip:AddLine(string_format("|cff888888zone: %s|r", tostring(minfo.name):lower()))
                end
            end
            local turninSpot = FindTurninSpot(q)
            if turninSpot then
                GameTooltip:AddLine("right-click: mark turn-in npc on world map", 0.55, 0.95, 0.65, true)
            end
            GameTooltip:Show()
        end)

        mapBtn:SetScript("OnLeave", function(self)
            self:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.6)
            GameTooltip:Hide()
        end)

        mapBtn:SetScript("OnClick", function(_, mouseBtn)
            local q = detailContent.activeQuest
            if not q or not q.id then return end

            if mouseBtn == "RightButton" then
                local turninSpot = FindTurninSpot(q)
                if turninSpot and sfui.dj_map and sfui.dj_map.OpenWorldMapSpot then
                    sfui.dj_map.OpenWorldMapSpot(turninSpot, q.turnin or q.name or "turn-in")
                    return
                end
            end

            local mapID, x, y, src, step = ResolveQuestMapCoords(q)
            if not mapID then return end

            local waypointSet = false
            if x and y and sfui.map and sfui.map.SetUserWaypoint then
                waypointSet = sfui.map.SetUserWaypoint(mapID, x, y)
            end

            -- TomTom integration if present
            if x and y and _G.TomTom and _G.TomTom.AddWaypoint then
                local wpTitle = (src == "chain_step" and step and step.name) or q.name or "dungeon quest"
                pcall(_G.TomTom.AddWaypoint, _G.TomTom, mapID, x, y, {
                    title = wpTitle,
                    persistent = false,
                    minimap = true,
                    world = true,
                })
            end


            -- Open the World Map to this mapID
            if sfui.map and sfui.map.OpenWorldMap then
                sfui.map.OpenWorldMap(mapID, waypointSet)
            end

            -- Ensure Dungeon Journal remains open, visible, and elevated above the WorldMap
            local djFrame = (sfui.dungeonjournal and sfui.dungeonjournal.GetFrame and sfui.dungeonjournal.GetFrame())
                or (sfui.dungeonjournal and sfui.dungeonjournal.frame)
            if djFrame then
                if not djFrame:IsShown() then
                    djFrame:Show()
                end
                if djFrame.Raise then
                    djFrame:Raise()
                end
            end
        end)

        -- Show on Dungeon Map button (for quests with in-dungeon pins)
        local djMapBtn = CreateFrame("Button", nil, info, "BackdropTemplate")
        info.djMapBtn = djMapBtn
        djMapBtn:SetSize(124, 22)
        local dmfs = djMapBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        djMapBtn.fs = dmfs
        dmfs:SetPoint("CENTER")
        dmfs:SetText("dungeon map")

        if sfui.theme and sfui.theme.ApplyButtonStyle then
            sfui.theme.ApplyButtonStyle(djMapBtn, false)
            sfui.theme.RegisterButton(djMapBtn, false)
        else
            common.apply_flat_backdrop(djMapBtn, { 0.10, 0.10, 0.14, 0.9 })
            djMapBtn:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.6)
            dmfs:SetTextColor(accent[1], accent[2], accent[3], 1)
        end

        djMapBtn:SetScript("OnEnter", function(self)
            if not self._sfuiCamelotBg then
                self:SetBackdropBorderColor(accent[1], accent[2], accent[3], 1)
            end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("show on dungeon map", accent[1], accent[2], accent[3])
            GameTooltip:AddLine("switch to the dungeon map tab and highlight this quest's objective or npc location.", 0.85, 0.85, 0.85, true)
            GameTooltip:Show()
        end)
        djMapBtn:SetScript("OnLeave", function(self)
            if not self._sfuiCamelotBg then
                self:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.6)
            end
            GameTooltip:Hide()
        end)
        djMapBtn:SetScript("OnClick", function()
            GameTooltip:Hide()
            local q = detailContent.activeQuest
            local d = GetCurrentDungeon()
            if q and d and sfui.dj_map and sfui.dj_map.FocusQuest then
                sfui.dj_map.FocusQuest(nil, d, q.id, q.name)
            end
        end)
        djMapBtn:Hide()

        -- Divider between text details and item rewards
        local div = info:CreateTexture(nil, "ARTWORK")
        info.div = div
        div:SetHeight(1)
        div:SetColorTexture(0.2, 0.2, 0.24, 0.8)
    end

    detailContent.activeQuest = quest
    info:Show()

    local currY = 0

    -- 1. Objectives (live or static)
    local isDone = IsQuestCompleted(quest.id)
    local isActive = IsQuestInLog(quest.id)
    local objText = GetQuestObjectiveText(quest)
    if objText and objText ~= "" then
        info.oLabel:Show()
        info.oText:Show()

        if isDone then
            info.oLabel:SetText("objectives:  |cff00ff00[completed]|r")
            info.oLabel:SetTextColor(0.45, 0.95, 0.45, 1)
        else
            info.oLabel:SetText("objectives:")
            info.oLabel:SetTextColor(accent[1], accent[2], accent[3], 1)
        end

        info.oLabel:ClearAllPoints()
        info.oLabel:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        local oLabelH = math_max(14, math_ceil(info.oLabel:GetStringHeight() or 14))
        currY = currY + oLabelH + 3

        info.oText:ClearAllPoints()
        info.oText:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        info.oText:SetPoint("TOPRIGHT", info, "TOPRIGHT", 0, -currY)
        info.oText:SetText(objText)
        local oH = math_max(16, math_ceil(info.oText:GetStringHeight() or 16))
        currY = currY + oH + 10
    else
        info.oLabel:Hide()
        info.oText:Hide()
    end

    -- 2. Starts from
    info.pLabel:ClearAllPoints()
    info.pLabel:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
    local pLabelH = math_max(14, math_ceil(info.pLabel:GetStringHeight() or 14))
    currY = currY + pLabelH + 3

    info.pText:ClearAllPoints()
    info.pText:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
    info.pText:SetPoint("TOPRIGHT", info, "TOPRIGHT", 0, -currY)
    local pickupStatusStr
    if isDone then
        pickupStatusStr = "  |cff00ff00[completed]|r"
    elseif isActive then
        pickupStatusStr = "  |cff00e5ff[picked up]|r"
    else
        pickupStatusStr = "  |cffffaa00[not picked up]|r"
    end
    local pickupStr = (quest.pickup or "unknown quest giver") .. pickupStatusStr
    if quest.pickedUpInDungeon then
        pickupStr = pickupStr .. "  |cff00e5ff(inside dungeon)|r"
    end
    info.pText:SetText(pickupStr)
    local pH = math_max(16, math_ceil(info.pText:GetStringHeight() or 16))
    currY = currY + pH + 10

    -- 3. Turns in to
    info.tLabel:ClearAllPoints()
    info.tLabel:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
    local tLabelH = math_max(14, math_ceil(info.tLabel:GetStringHeight() or 14))
    currY = currY + tLabelH + 3

    info.tText:ClearAllPoints()
    info.tText:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
    info.tText:SetPoint("TOPRIGHT", info, "TOPRIGHT", 0, -currY)
    info.tText:SetText(quest.turnin or "unknown turn-in npc")
    local tH = math_max(16, math_ceil(info.tText:GetStringHeight() or 16))
    currY = currY + tH + 10

    -- 4. Prerequisite / Chain (if applicable)
    local steps, currentStepIndex = nil, nil
    if sfui.dungeonjournal and sfui.dungeonjournal.GetQuestChainInfo then
        steps, _, currentStepIndex = sfui.dungeonjournal.GetQuestChainInfo(quest)
    end

    local hasPrereq = quest.hasPrereq or quest.prereq or (quest.prerequisites and #quest.prerequisites > 0)
    local prereqDesc = quest.prereqText
    if (steps and #steps > 0) or hasPrereq or prereqDesc then
        info.cLabel:Show()
        info.cText:Show()

        if steps and #steps > 0 then
            info.cLabel:SetText(string_format("quest chain (%d steps):", #steps))
            info.cLabel:SetTextColor(accent[1], accent[2], accent[3], 1)

            local lines = {}
            if prereqDesc then
                lines[#lines + 1] = "|cffaaaaaa" .. prereqDesc .. "|r"
            end

            for i, s in ipairs(steps) do
                local sDone = s.id and IsQuestCompleted(s.id)
                local sActive = s.id and IsQuestInLog(s.id)
                local statusBadge
                local titleColor
                local numColor = "|cff888888"

                if sDone then
                    statusBadge = "  |cff00ff00[completed]|r"
                    titleColor = "|cff888888"
                elseif sActive then
                    statusBadge = "  |cff00e5ff[in progress]|r"
                    titleColor = "|cff00e5ff"
                    numColor = "|cff00e5ff"
                elseif i == currentStepIndex then
                    statusBadge = "  |cffffd100[current step]|r"
                    titleColor = "|cffffd100"
                    numColor = "|cffffd100"
                else
                    statusBadge = "  |cff666666[locked]|r"
                    titleColor = "|cff777777"
                end

                local dTag = s.pickedUpInDungeon and " |cff00bfff(inside dungeon)|r"
                    or (s.isDungeonQuest and " |cff00bfff(dungeon quest)|r" or "")
                local aTag = s.acceptOnly and " |cffaaaaaa(accept only)|r" or ""
                local sName = s.name or ("quest #" .. tostring(s.id))
                local stepHeader = string_format("%s%d.|r %s%s|r%s%s%s", numColor, i, titleColor, sName, dTag, aTag, statusBadge)
                if s.pickup and s.pickup ~= "" then
                    local locStr = string_format("     |cff888888starts from: %s|r", s.pickup)
                    lines[#lines + 1] = stepHeader .. "\n" .. locStr
                else
                    lines[#lines + 1] = stepHeader
                end
            end
            info.cText:SetText(table_concat(lines, "\n\n"))
        else
            info.cLabel:SetText("prerequisite:")
            info.cLabel:SetTextColor(accent[1], accent[2], accent[3], 1)
            info.cText:SetText(prereqDesc or "part of a quest chain (requires prerequisite quests)")
        end

        info.cLabel:ClearAllPoints()
        info.cLabel:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        local cLabelH = math_max(14, math_ceil(info.cLabel:GetStringHeight() or 14))
        currY = currY + cLabelH + 4

        info.cText:ClearAllPoints()
        info.cText:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        info.cText:SetPoint("TOPRIGHT", info, "TOPRIGHT", 0, -currY)
        local cH = math_max(16, math_ceil(info.cText:GetStringHeight() or 16))
        currY = currY + cH + 12
    else
        info.cLabel:Hide()
        info.cText:Hide()
    end

    -- 4a2. Walkthrough Note Callout
    if quest.note and quest.note ~= "" then
        if not info.noteLabel then
            info.noteLabel = info:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            info.noteLabel:SetJustifyH("LEFT")
            info.noteText = info:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            info.noteText:SetJustifyH("LEFT")
            info.noteText:SetWordWrap(true)
            if info.noteText.SetSpacing then info.noteText:SetSpacing(3) end
            info.noteText:SetTextColor(0.88, 0.88, 0.94, 1)
        end
        info.noteLabel:SetText("walkthrough note:")
        info.noteLabel:SetTextColor(accent[1], accent[2], accent[3], 1)
        info.noteLabel:ClearAllPoints()
        info.noteLabel:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        info.noteLabel:Show()
        currY = currY + math_max(14, math_ceil(info.noteLabel:GetStringHeight() or 14)) + 3

        info.noteText:SetText(quest.note:lower())
        info.noteText:ClearAllPoints()
        info.noteText:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        info.noteText:SetPoint("TOPRIGHT", info, "TOPRIGHT", 0, -currY)
        info.noteText:Show()
        currY = currY + math_max(14, math_ceil(info.noteText:GetStringHeight() or 14)) + 10
    else
        if info.noteLabel then info.noteLabel:Hide() end
        if info.noteText then info.noteText:Hide() end
    end

    -- 4a3. Breadcrumb Quests
    local firstBcWithCoords = nil
    if type(quest.breadcrumbs) == "table" and #quest.breadcrumbs > 0 then
        if not info.bcLabel then
            info.bcLabel = info:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            info.bcLabel:SetJustifyH("LEFT")
            info.bcText = info:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            info.bcText:SetJustifyH("LEFT")
            info.bcText:SetWordWrap(true)
            if info.bcText.SetSpacing then info.bcText:SetSpacing(3) end
        end
        local bcLines = {}
        local db = sfui.dj_camelot
        for _, bc in ipairs(quest.breadcrumbs) do
            local bcID = bc[1]
            local bcName = (bc[2] and bc[2]:lower()) or ("quest #" .. tostring(bcID))
            local bcDone = bcID and IsQuestCompleted(bcID)
            local bcInLog = (not bcDone) and bcID and IsQuestInLog(bcID)
            local tick = bcDone and "|cff00ff00✓|r" or (bcInLog and "|cff00e5ff•|r" or "|cff888888•|r")
            bcLines[#bcLines + 1] = string_format("  %s %s", tick, bcName)
            if not firstBcWithCoords and not bcDone and bcID and db and db.GetQuestCoords and db.GetQuestCoords(bcID) then
                firstBcWithCoords = { id = bcID, name = bcName, coords = db.GetQuestCoords(bcID) }
            end
        end
        info.bcLabel:SetText("breadcrumb quests:")
        info.bcLabel:SetTextColor(accent[1], accent[2], accent[3], 1)
        info.bcLabel:ClearAllPoints()
        info.bcLabel:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        info.bcLabel:Show()
        currY = currY + math_max(14, math_ceil(info.bcLabel:GetStringHeight() or 14)) + 3

        info.bcText:SetText(table_concat(bcLines, "\n"))
        info.bcText:ClearAllPoints()
        info.bcText:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        info.bcText:SetPoint("TOPRIGHT", info, "TOPRIGHT", 0, -currY)
        info.bcText:Show()
        currY = currY + math_max(14, math_ceil(info.bcText:GetStringHeight() or 14)) + 10
    else
        if info.bcLabel then info.bcLabel:Hide() end
        if info.bcText then info.bcText:Hide() end
    end

    -- 4a4. Inline Minimap Preview (e.g. Uldaman excavation/common hall)
    if quest.minimapTex and quest.minimapTex ~= "" then
        if _G.C_AddOns and _G.C_AddOns.LoadAddOn and not sfui.dungeon_maps_pack then
            pcall(_G.C_AddOns.LoadAddOn, "sfui_dungeon_maps")
        elseif _G.LoadAddOn and not sfui.dungeon_maps_pack then
            pcall(_G.LoadAddOn, "sfui_dungeon_maps")
        end
        local texEntry = sfui.dungeon_maps_pack and sfui.dungeon_maps_pack.extraTex and sfui.dungeon_maps_pack.extraTex[quest.minimapTex]
        local texPath = type(texEntry) == "table" and texEntry.tex or texEntry
        if texPath then
            if not info.minimapFrame then
                local mf = CreateFrame("Frame", nil, info, "BackdropTemplate")
                mf:SetSize(220, 220)
                common.apply_flat_backdrop(mf, { 0.03, 0.03, 0.04, 0.95 }, { 0.24, 0.24, 0.30, 1 })
                mf.tex = mf:CreateTexture(nil, "ARTWORK")
                mf.tex:SetPoint("TOPLEFT", 2, -2)
                mf.tex:SetPoint("BOTTOMRIGHT", -2, 2)
                info.minimapFrame = mf
            end
            info.minimapFrame.tex:SetTexture(texPath)
            if type(texEntry) == "table" and texEntry.texRight and texEntry.texBottom then
                info.minimapFrame.tex:SetTexCoord(0, texEntry.texRight, 0, texEntry.texBottom)
            else
                info.minimapFrame.tex:SetTexCoord(0, 1, 0, 1)
            end
            info.minimapFrame:ClearAllPoints()
            info.minimapFrame:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
            info.minimapFrame:Show()
            currY = currY + 220 + 10
        elseif info.minimapFrame then
            info.minimapFrame:Hide()
        end
    elseif info.minimapFrame then
        info.minimapFrame:Hide()
    end

    -- 4b. Synced Characters Status (Party & Cross-Account Alts)
    local peerStatuses
    if quest.id and sfui.sync then
        if peerSnapshot and sfui.sync.GetQuestPeerStatusesFromSnapshot then
            peerStatuses = sfui.sync.GetQuestPeerStatusesFromSnapshot(peerSnapshot, quest.id, true)
        elseif sfui.sync.GetQuestPeerStatuses then
            peerStatuses = sfui.sync.GetQuestPeerStatuses(quest.id, true)
        end
    end
    if peerStatuses and #peerStatuses > 0 then
        if not info.syncLabel then
            info.syncLabel = info:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            info.syncLabel:SetJustifyH("LEFT")
        end
        if not info.syncText then
            info.syncText = info:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            info.syncText:SetJustifyH("LEFT")
            info.syncText:SetWordWrap(true)
            if info.syncText.SetSpacing then info.syncText:SetSpacing(3) end
        end
        local pReady, pTotal = 0, 0
        for _, peer in ipairs(peerStatuses) do
            if peer.inParty then
                pTotal = pTotal + 1
                if peer.status == "active" or peer.status == "ready" or peer.status == "completed" then
                    pReady = pReady + 1
                end
            end
        end
        if pTotal > 0 then
            local meReady = (IsQuestCompleted(quest.id) or IsQuestInLog(quest.id)) and 1 or 0
            info.syncLabel:SetText(string_format("synced characters (party %d/%d ready):", pReady + meReady, pTotal + 1))
        else
            info.syncLabel:SetText("synced characters:")
        end
        info.syncLabel:SetTextColor(accent[1], accent[2], accent[3], 1)
        info.syncLabel:ClearAllPoints()
        info.syncLabel:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        info.syncLabel:Show()
        local sLabelH = math_max(14, math_ceil(info.syncLabel:GetStringHeight() or 14))
        currY = currY + sLabelH + 4

        local sLines = {}
        for _, peer in ipairs(peerStatuses) do
            local pTag = peer.inParty and " |cff88ccff(party)|r" or ""
            local stBadge
            if peer.status == "completed" then
                stBadge = "|cff00ff00[completed]|r"
            elseif peer.status == "ready" then
                stBadge = "|cff44ff44[ready for turn-in]|r"
            elseif peer.status == "active" then
                stBadge = "|cff00e5ff[picked up]|r"
            else
                local chainHint = nil
                if steps and #steps > 0 and SfuiDB and SfuiDB.alts and SfuiDB.alts[peer.guid] then
                    local alt = SfuiDB.alts[peer.guid]
                    for sIdx = #steps, 1, -1 do
                        local stId = steps[sIdx] and steps[sIdx].id
                        if stId then
                            if (alt.activeQuests and alt.activeQuests[stId]) or (alt.djQuests and alt.djQuests[stId] == 1) then
                                chainHint = string_format("on step %d/%d", sIdx, #steps)
                                break
                            elseif (alt.completedQuests and alt.completedQuests[stId]) or (alt.djQuests and alt.djQuests[stId] == 2) then
                                chainHint = string_format("done step %d/%d", sIdx, #steps)
                                break
                            end
                        end
                    end
                end
                if chainHint then
                    stBadge = "|cffffaa00[missing · " .. chainHint .. "]|r"
                else
                    stBadge = "|cffff5555[not picked up]|r"
                end
            end
            sLines[#sLines + 1] = string_format("• %s%s  %s", peer.coloredName or peer.name or "?", pTag, stBadge)
            if peer.status == "active" and type(peer.objs) == "table" and #peer.objs > 0 then
                for _, oTxt in ipairs(peer.objs) do
                    sLines[#sLines + 1] = "    |cffb0b8c8- " .. tostring(oTxt):lower() .. "|r"
                end
            end
        end
        info.syncText:SetText(table_concat(sLines, "\n"))
        info.syncText:ClearAllPoints()
        info.syncText:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        info.syncText:SetPoint("TOPRIGHT", info, "TOPRIGHT", 0, -currY)
        info.syncText:Show()
        local sTextH = math_max(16, math_ceil(info.syncText:GetStringHeight() or 16))
        currY = currY + sTextH + 12
    else
        if info.syncLabel then info.syncLabel:Hide() end
        if info.syncText then info.syncText:Hide() end
    end

    -- 5. Action Buttons (Share Quest, Show on Map, Dungeon Map)
    local hasShare = CanShareQuestNow(quest.id, quest)
    local resolveFn = info.ResolveQuestMapCoords
    local hasMap = resolveFn and (resolveFn(quest) ~= nil)
    if hasMap == nil then
        local db = sfui.dj_camelot or (sfui.data and sfui.data.dj_camelot)
        local qcoords = db and
        ((db.GetQuestCoords and db.GetQuestCoords(quest.id)) or (db.questCoords and db.questCoords[quest.id]))
        hasMap = (qcoords ~= nil) or (GetCurrentDungeon() ~= nil)
    end
    local hasDjMap = (dungeon and sfui.dj_map and sfui.dj_map.FindQuestMapSpot
        and sfui.dj_map.FindQuestMapSpot(dungeon, quest.id, quest.name)) ~= nil

    local prevBtn = nil
    if info.shareBtn then
        if hasShare then
            info.shareBtn:ClearAllPoints()
            info.shareBtn:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
            info.shareBtn:Show()
            prevBtn = info.shareBtn
        else
            info.shareBtn:Hide()
        end
    end

    if info.mapBtn then
        if hasMap then
            info.mapBtn:ClearAllPoints()
            if prevBtn then
                info.mapBtn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
            else
                info.mapBtn:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
            end
            info.mapBtn:Show()
            prevBtn = info.mapBtn
        else
            info.mapBtn:Hide()
        end
    end

    if info.djMapBtn then
        if hasDjMap then
            info.djMapBtn:ClearAllPoints()
            if prevBtn then
                info.djMapBtn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
            else
                info.djMapBtn:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
            end
            info.djMapBtn:Show()
            prevBtn = info.djMapBtn
        else
            info.djMapBtn:Hide()
        end
    end

    local turninSpot = FindTurninSpot(quest)
    if not info.turninBtn then
        local tb = CreateFrame("Button", nil, info, "BackdropTemplate")
        tb:SetSize(96, 22)
        local tfs = tb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        tb.fs = tfs
        tfs:SetPoint("CENTER")
        tfs:SetText("turn-in map")
        if sfui.theme and sfui.theme.ApplyButtonStyle then
            sfui.theme.ApplyButtonStyle(tb, false)
            sfui.theme.RegisterButton(tb, false)
        else
            common.apply_flat_backdrop(tb, { 0.10, 0.10, 0.14, 0.9 }, { 0.24, 0.24, 0.28, 1 })
        end
        tb:SetScript("OnClick", function(self)
            local sp = self._spot
            if sp and sfui.dj_map and sfui.dj_map.OpenWorldMapSpot then
                sfui.dj_map.OpenWorldMapSpot(sp, sp.label or "turn-in")
            end
        end)
        info.turninBtn = tb
    end
    if turninSpot then
        info.turninBtn._spot = turninSpot
        info.turninBtn:ClearAllPoints()
        if prevBtn then
            info.turninBtn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
        else
            info.turninBtn:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        end
        info.turninBtn:Show()
        prevBtn = info.turninBtn
    else
        info.turninBtn:Hide()
    end

    if not info.bcMapBtn then
        local bmb = CreateFrame("Button", nil, info, "BackdropTemplate")
        bmb:SetSize(116, 22)
        local bfs = bmb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        bmb.fs = bfs
        bfs:SetPoint("CENTER")
        bfs:SetText("breadcrumb map")
        if sfui.theme and sfui.theme.ApplyButtonStyle then
            sfui.theme.ApplyButtonStyle(bmb, false)
            sfui.theme.RegisterButton(bmb, false)
        else
            common.apply_flat_backdrop(bmb, { 0.10, 0.10, 0.14, 0.9 }, { 0.24, 0.24, 0.28, 1 })
        end
        bmb:SetScript("OnClick", function(self)
            local bc = self._bc
            if bc and bc.coords and sfui.dj_map and sfui.dj_map.OpenWorldMapSpot then
                sfui.dj_map.OpenWorldMapSpot(bc.coords, bc.name)
            end
        end)
        info.bcMapBtn = bmb
    end
    if firstBcWithCoords then
        info.bcMapBtn._bc = firstBcWithCoords
        info.bcMapBtn:ClearAllPoints()
        if prevBtn then
            info.bcMapBtn:SetPoint("LEFT", prevBtn, "RIGHT", 6, 0)
        else
            info.bcMapBtn:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -currY)
        end
        info.bcMapBtn:Show()
        prevBtn = info.bcMapBtn
    else
        info.bcMapBtn:Hide()
    end

    if not info.routeBtn then
        local rb = CreateFrame("Button", nil, info, "BackdropTemplate")
        rb:SetSize(82, 22)
        local rfs = rb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rb.fs = rfs
        rfs:SetPoint("CENTER")
        rfs:SetText("route")
        if sfui.theme and sfui.theme.ApplyButtonStyle then
            sfui.theme.ApplyButtonStyle(rb, false)
            sfui.theme.RegisterButton(rb, false)
        else
            common.apply_flat_backdrop(rb, { 0.10, 0.10, 0.14, 0.9 }, { 0.24, 0.24, 0.28, 1 })
        end
        rb:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText("travel route", 1, 0.82, 0)
            GameTooltip:AddLine("draws a walknet path & waypoint to this quest location.", 0.85, 0.85, 0.90, true)
            GameTooltip:Show()
        end)
        rb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rb:SetScript("OnClick", function()
            local q = detailContent.activeQuest
            if not q then return end
            local mapID, x, y, _, step = ResolveQuestMapCoords(q)
            if mapID and x and y and sfui.dj_travel and sfui.dj_travel.RouteTo then
                local lbl = (step and step.name) or q.name or "quest"
                sfui.dj_travel.RouteTo(mapID, x, y, lbl)
            end
        end)
        info.routeBtn = rb
    end
    local rMapID, rX, rY = ResolveQuestMapCoords(quest)
    if rMapID and rX and rY and sfui.dj_travel and sfui.dj_travel.RouteTo then
        info.routeBtn:Show()
    else
        info.routeBtn:Hide()
    end

    if not info.markBtn and sfui.dj_travel and sfui.dj_travel.CreateMarkButton then
        info.markBtn = sfui.dj_travel.CreateMarkButton(info, 102, 22)
    end
    if info.markBtn and sfui.dj_travel and sfui.dj_travel.ConfigureMarkButton then
        local db = sfui.dj_camelot
        local qc = db and db.GetQuestCoords and db.GetQuestCoords(quest.id)
        local targetNpc = (qc and qc.targetName) or (turninSpot and turninSpot.targetName)
        if targetNpc and targetNpc ~= "" then
            sfui.dj_travel.ConfigureMarkButton(info.markBtn, targetNpc)
            info.markBtn:Show()
        else
            sfui.dj_travel.ConfigureMarkButton(info.markBtn, nil)
            info.markBtn:Hide()
        end
    end

    -- Wrap action buttons neatly across rows so nothing clips horizontally
    local maxRowW = math_max(320, (info:GetWidth() or 460))
    local rowButtons = {
        info.shareBtn,
        info.mapBtn,
        info.routeBtn,
        info.djMapBtn,
        info.turninBtn,
        info.bcMapBtn,
        info.markBtn,
    }
    local rowX, rowY = 0, currY
    local anyBtnShown = false
    for _, b in ipairs(rowButtons) do
        if b and b:IsShown() then
            local bw = b:GetWidth() or 90
            if anyBtnShown and (rowX + bw > maxRowW) then
                rowX = 0
                rowY = rowY + 26
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", info, "TOPLEFT", rowX, -rowY)
            rowX = rowX + bw + 6
            anyBtnShown = true
        end
    end
    if anyBtnShown then
        currY = rowY + 22 + 10
    end

    -- Divider & Item Rewards
    local rewardItems = quest.rewardItems or {}
    local textBlockHeight = currY + 4
    info:SetHeight(textBlockHeight)

    if #rewardItems > 0 then
        info.div:ClearAllPoints()
        info.div:SetPoint("TOPLEFT", info, "TOPLEFT", 0, -textBlockHeight)
        info.div:SetPoint("TOPRIGHT", info, "TOPRIGHT", 0, -textBlockHeight)
        info.div:Show()

        local startY = textBlockHeight + 14

        info.rLabel:Show()
        info.rLabel:ClearAllPoints()
        info.rLabel:SetPoint("TOPLEFT", detailContent, "TOPLEFT", 8, -startY)
        local rLabelH = math_max(14, math_ceil(info.rLabel:GetStringHeight() or 14))
        startY = startY + rLabelH + 6

        for _, itemID in ipairs(rewardItems) do
            currentQuestRewardSet[itemID] = true
            local btn = AcquireRewardButton(rewardButtons, detailContent)
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", detailContent, "TOPLEFT", 8, -startY)
            btn:SetPoint("TOPRIGHT", detailContent, "TOPRIGHT", -8, -startY)
            btn:SetHeight(REWARD_ROW_H)

            local name, link, quality, _, _, class, subclass, _, equipSlot, icon = common.get_item_info(
            itemID)

            if not name or not icon then
                local _, instType, instSubType, instEquipLoc, instIcon = common.get_item_instant_info(itemID)
                local instName = (_G.C_Item and _G.C_Item.GetItemNameByID and _G.C_Item.GetItemNameByID(itemID))
                name       = instName or ("item #" .. itemID)
                quality    = common.get_item_quality(itemID) or 1
                icon       = instIcon or (_G.C_Item and _G.C_Item.GetItemIconByID and _G.C_Item.GetItemIconByID(itemID)) or 134400
                equipSlot  = equipSlot or instEquipLoc
                class      = class or instType
                subclass   = subclass or instSubType
                if common and common.request_item_load then
                    common.request_item_load(itemID)
                elseif _G.C_Item and _G.C_Item.RequestLoadItemDataByID then
                    _G.C_Item.RequestLoadItemDataByID(itemID)
                end
            end

            btn.itemID    = itemID
            btn.link      = link

            local r, g, b = GetQualityColor(quality)

            btn.iconTex:SetTexture(icon or 134400)
            btn.iconBtn:SetBackdropBorderColor(r, g, b, 0.8)

            btn.nameText:SetText(name or ("item #" .. itemID))
            btn.nameText:SetTextColor(r, g, b, 1)

            local slotText = equipSlot and _G[equipSlot] or equipSlot
            local subLabel = ""
            if slotText and subclass and subclass ~= "" then
                subLabel = tostring(slotText):lower() .. "  ·  " .. tostring(subclass):lower()
            elseif slotText then
                subLabel = tostring(slotText):lower()
            elseif subclass then
                subLabel = tostring(subclass):lower()
            elseif class then
                subLabel = tostring(class):lower()
            end

            local upgEval = sfui.gear and sfui.gear.EvaluateItemUpgrade and sfui.gear.EvaluateItemUpgrade(link or itemID, nil, true)
            if upgEval and upgEval.isUpgrade then
                local pctTag = (upgEval.pctGain >= 99.5) and "+upgrade" or string.format("+%.0f%%", upgEval.pctGain)
                local clr = upgEval.isOffSpec and "|cff66ccff" or "|cff33ff88"
                local sep = (subLabel ~= "") and "  ·  " or ""
                subLabel = subLabel .. sep .. clr .. "[" .. pctTag .. "]|r"
                btn:SetBackdropBorderColor(0.20, 0.75, 0.45, 0.65)
            else
                btn:SetBackdropBorderColor(0.15, 0.15, 0.18, 0.8)
            end

            if subLabel and subLabel ~= "" then
                btn.subText:SetText(subLabel)
                btn.subText:Show()
                btn.nameText:ClearAllPoints()
                btn.nameText:SetPoint("TOPLEFT", btn.iconBtn, "TOPRIGHT", 8, -2)
                btn.nameText:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -8, -2)
                btn.subText:ClearAllPoints()
                btn.subText:SetPoint("TOPLEFT", btn.nameText, "BOTTOMLEFT", 0, -3)
                btn.subText:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -8, 0)
            else
                btn.subText:SetText("")
                btn.subText:Hide()
                btn.nameText:ClearAllPoints()
                btn.nameText:SetPoint("LEFT", btn.iconBtn, "RIGHT", 8, 0)
                btn.nameText:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
            end

            btn:Show()
            startY = startY + REWARD_ROW_H + REWARD_ROW_PAD
        end
        detailContent:SetHeight(math_max(1, startY + 10))
    else
        info.div:Hide()
        info.rLabel:Hide()
        detailContent:SetHeight(math_max(1, textBlockHeight + 14))
    end
    if detailScroll and detailScroll.ScrollBar and detailScroll.ScrollBar.UpdateVisibility then
        detailScroll.ScrollBar:UpdateVisibility()
    end
end

-- ─── Filter Quests by Player Faction, Class & Race ──────────────────────────
local filteredQuests = {}
local function GetFilteredQuests(allQuests)
    wipe(filteredQuests)
    if not allQuests or #allQuests == 0 then return filteredQuests end

    local playerFaction = GetPlayerFaction()
    local checkClassRace = sfui.dungeonjournal and sfui.dungeonjournal.IsQuestClassRaceEligible
    for _, q in ipairs(allQuests) do
        local f = q.faction and q.faction:lower() or "both"
        local classRaceOk = (not checkClassRace) or checkClassRace(q)
        if (f == "both" or f == playerFaction) and classRaceOk then
            filteredQuests[#filteredQuests + 1] = q
        end
    end
    return filteredQuests
end

-- ─── Render Quest List ────────────────────────────────────────────────────────
local function RefreshQuestView()
    if not questPanel or not questPanel:IsShown() then return end

    local dungeon   = GetCurrentDungeon()
    local allQuests = dungeon and dungeon.quests or {}
    local quests    = GetFilteredQuests(allQuests)

    ReleaseAll(questButtons)
    lastSelectedQuestBtn = nil

    local pal        = theme.GetPalette()
    local accent     = pal and pal.accentColor or { 1, 0.78, 0.2, 1 }
    local pLvl       = UnitLevel("player") or 1

    local savedQuest = DJ_DB().lastQuest or 1
    if savedQuest > #quests then savedQuest = 1 end
    selectedQuestIndex = savedQuest

    local peerSnapshot = (sfui.sync and sfui.sync.CreateQuestPeerSnapshot and sfui.sync.CreateQuestPeerSnapshot()) or nil
    currentPeerSnapshot = peerSnapshot

    local inProg = 0
    local completed = 0
    local total = #quests
    local y = 0
    for idx, q in ipairs(quests) do
        local btn = AcquireQuestButton(questButtons, questListContent)
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", questListContent, "TOPLEFT", 0, -y)
        btn:SetPoint("TOPRIGHT", questListContent, "TOPRIGHT", 0, -y)
        btn:SetHeight(QUEST_BTN_H)

        -- Status check
        local isDone     = IsQuestCompleted(q.id)
        local isActive   = not isDone and IsQuestInLog(q.id)
        local isSelected = (idx == selectedQuestIndex)
        if isDone then
            completed = completed + 1
        elseif isActive then
            inProg = inProg + 1
        end

        btn._questIdx  = idx
        btn._questData = q
        btn._isDone    = isDone
        btn._isActive  = isActive

        -- Icon & Checkmark
        if isDone then
            btn.checkIcon:Show()
            btn.icon:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
            btn.icon:SetTexCoord(0, 1, 0, 1)
            btn.icon:SetVertexColor(1, 1, 1, 1)
        elseif isActive then
            btn.checkIcon:Hide()
            btn.icon:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
            btn.icon:SetTexCoord(0, 1, 0, 1)
            btn.icon:SetVertexColor(1, 1, 1, 1)
        else
            btn.checkIcon:Hide()
            local f = q.faction and q.faction:lower() or "both"
            if f == "alliance" then
                btn.icon:SetTexture("Interface\\TargetingFrame\\UI-PVP-Alliance")
                btn.icon:SetTexCoord(0.04, 0.60, 0.04, 0.60)
            elseif f == "horde" then
                btn.icon:SetTexture("Interface\\TargetingFrame\\UI-PVP-Horde")
                btn.icon:SetTexCoord(0.04, 0.60, 0.04, 0.60)
            else
                btn.icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
                btn.icon:SetTexCoord(0, 1, 0, 1)
            end
            btn.icon:SetVertexColor(1, 1, 1, 1)
        end

        -- Title & Background Styling
        local qTitle = q.name or ("quest #" .. (q.id or idx))
        btn.nameText:SetText(qTitle)
        ApplyQuestButtonSelectedStyle(btn, isSelected, accent)
        if isSelected then
            lastSelectedQuestBtn = btn
        end

        local minLvl = q.minLevel or
        (sfui.dj_camelot and sfui.dj_camelot.questMinLevels and sfui.dj_camelot.questMinLevels[q.id])
        local lvlStr = q.level and ("[" .. q.level .. "] ") or ""
        local statusStr
        if isDone then
            statusStr = lvlStr .. "|cff00ff00completed|r"
        elseif isActive then
            statusStr = lvlStr .. "|cff00e5ffpicked up|r"
        elseif minLvl and pLvl < minLvl then
            statusStr = lvlStr .. "|cffff4444req lvl " .. minLvl .. "|r"
        else
            statusStr = lvlStr .. "|cffffaa00not picked up|r"
        end

        -- Badges
        local badges = {}
        if q.pickedUpInDungeon then
            badges[#badges + 1] = "|cff00e5ffinside|r"
        end
        if q.hasPrereq or q.prereq or (q.prerequisites and #q.prerequisites > 0) then
            badges[#badges + 1] = "|cffffaa00chain|r"
        end
        local shareable = IsQuestShareable(q.id, q)
        if shareable == false then
            badges[#badges + 1] = "|cff888888no share|r"
        end
        local rowPeers
        if q.id and sfui.sync then
            if peerSnapshot and sfui.sync.GetQuestPeerStatusesFromSnapshot then
                rowPeers = sfui.sync.GetQuestPeerStatusesFromSnapshot(peerSnapshot, q.id, true)
            elseif sfui.sync.GetQuestPeerStatuses then
                rowPeers = sfui.sync.GetQuestPeerStatuses(q.id, true)
            end
        end
        if rowPeers and #rowPeers > 0 then
            local pCount, pHave = 0, 0
            for _, rp in ipairs(rowPeers) do
                if rp.inParty then
                    pCount = pCount + 1
                    if rp.status == "active" or rp.status == "ready" or rp.status == "completed" then
                        pHave = pHave + 1
                    end
                end
            end
            if pCount > 0 then
                local tot = pCount + 1
                local rdy = pHave + ((isDone or isActive) and 1 or 0)
                local clr = (rdy == tot) and "|cff33ff88" or (rdy > 0 and "|cff88ccff" or "|cffff5555")
                badges[#badges + 1] = string_format("%sparty %d/%d|r", clr, rdy, tot)
            end
        else
            local missingParty
            if q.id and sfui.sync then
                if peerSnapshot and sfui.sync.GetPartyMissingQuestPeersFromSnapshot then
                    missingParty = sfui.sync.GetPartyMissingQuestPeersFromSnapshot(peerSnapshot, q.id)
                elseif sfui.sync.GetPartyMissingQuestPeers then
                    missingParty = sfui.sync.GetPartyMissingQuestPeers(q.id)
                end
            end
            if missingParty and #missingParty > 0 then
                badges[#badges + 1] = "|cffff5555[!party]|r"
            end
        end

        if #badges > 0 then
            btn.statusText:SetText(statusStr .. "  ·  " .. table_concat(badges, " · "))
        else
            btn.statusText:SetText(statusStr)
        end

        btn:Show()
        y = y + QUEST_BTN_H + QUEST_BTN_PAD
    end

    questListContent:SetHeight(math_max(1, y))
    if questListScroll and questListScroll.ScrollBar and questListScroll.ScrollBar.UpdateVisibility then
        questListScroll.ScrollBar:UpdateVisibility()
    end

    -- Update Top Notifier Bar (e.g. "(p 1/6 - c 3/6)")
    if questPanel and questPanel.questSummaryBar then
        questPanel.questSummaryBar._inProg    = inProg
        questPanel.questSummaryBar._completed = completed
        questPanel.questSummaryBar._total     = total

        local hasVisibleProgress = (total > 0) and (completed < total) and (inProg > 0 or completed > 0)

        if hasVisibleProgress then
            local pStr = (inProg > 0) and string_format("|cff00e5ffp %d/%d|r", inProg, total) or
            string_format("|cff777777p %d/%d|r", inProg, total)
            local cStr = (completed > 0) and string_format("|cff00ff00c %d/%d|r", completed, total) or
            string_format("|cff777777c %d/%d|r", completed, total)
            questPanel.questSummaryBar.text:SetText(string_format("|cff888888(|r%s |cff666666-|r %s|cff888888)|r", pStr,
                cStr))
            questPanel.questSummaryBar:Show()
            if questListScroll and questPanel.questListContainer then
                questListScroll:ClearAllPoints()
                questListScroll:SetPoint("TOPLEFT", questPanel.questSummaryBar, "BOTTOMLEFT", 0, -3)
                questListScroll:SetPoint("BOTTOMRIGHT", questPanel.questListContainer, "BOTTOMRIGHT", -22, 4)
            end
        else
            questPanel.questSummaryBar.text:SetText("")
            questPanel.questSummaryBar:Hide()
            if questListScroll and questPanel.questListContainer then
                questListScroll:ClearAllPoints()
                questListScroll:SetPoint("TOPLEFT", questPanel.questListContainer, "TOPLEFT", 4, -4)
                questListScroll:SetPoint("BOTTOMRIGHT", questPanel.questListContainer, "BOTTOMRIGHT", -22, 4)
            end
        end
    end

    -- Render the currently selected quest details
    local currentQuest = quests[selectedQuestIndex]
    RenderQuestDetail(currentQuest, dungeon, peerSnapshot)
end

-- ─── Debounced Item Load Refresh ──────────────────────────────────────────────
local isQuestRefreshQueued = false

local function QueueQuestRefresh(itemID)
    if not questPanel or not questPanel:IsShown() then return end
    if isQuestRefreshQueued then return end
    if itemID and not currentQuestRewardSet[itemID] then return end

    isQuestRefreshQueued = true
    if _G.C_Timer and _G.C_Timer.After then
        _G.C_Timer.After(0.15, function()
            isQuestRefreshQueued = false
            if questPanel and questPanel:IsShown() then
                local dungeon      = GetCurrentDungeon()
                local allQuests    = dungeon and dungeon.quests or {}
                local quests       = GetFilteredQuests(allQuests)
                local currentQuest = quests[selectedQuestIndex]
                if currentQuest then
                    RenderQuestDetail(currentQuest, dungeon, currentPeerSnapshot)
                end
            end
        end)
    else
        isQuestRefreshQueued = false
    end
end

-- ─── Build UI Structure ───────────────────────────────────────────────────────
local function OnFrameCreated(arg1, arg2)
    local payload = (type(arg1) == "table" and arg1) or arg2
    if not payload or not payload.questPanel then return end
    if detailScroll then return end -- already initialized
    questPanel = payload.questPanel

    -- ── Left Sub-Panel: Quest List Container ──────────────────────────────────
    local questListContainer = CreateFrame("Frame", nil, questPanel, "BackdropTemplate")
    questListContainer:SetPoint("TOPLEFT", questPanel, "TOPLEFT", 0, 0)
    questListContainer:SetPoint("BOTTOMLEFT", questPanel, "BOTTOMLEFT", 0, 0)
    questListContainer:SetWidth(QUEST_LIST_W)
    theme.ApplyContainerStyle(questListContainer)

    -- Top Notifier Bar (e.g. "(p 1/6 - c 3/6)")
    local questSummaryBar = CreateFrame("Frame", nil, questListContainer, "BackdropTemplate")
    questPanel.questSummaryBar = questSummaryBar
    questSummaryBar:SetPoint("TOPLEFT", questListContainer, "TOPLEFT", 4, -4)
    questSummaryBar:SetPoint("TOPRIGHT", questListContainer, "TOPRIGHT", -4, -4)
    questSummaryBar:SetHeight(22)
    common.apply_flat_backdrop(questSummaryBar, { 0.06, 0.06, 0.08, 0.85 }, { 0.18, 0.18, 0.22, 0.8 })
    questSummaryBar:SetScript("OnEnter", OnSummaryBarEnter)
    questSummaryBar:SetScript("OnLeave", OnRewardLeave)

    local sumText = questSummaryBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    questSummaryBar.text = sumText
    sumText:SetPoint("CENTER")
    sumText:SetText("")

    -- ScrollFrame below summary bar (width: 200 - 6 - 22 = 172)
    questListScroll = CreateFrame("ScrollFrame", "SfuiDJQuestListScroll", questListContainer,
        "UIPanelScrollFrameTemplate")
    questListScroll:SetPoint("TOPLEFT", questSummaryBar, "BOTTOMLEFT", 0, -3)
    questListScroll:SetPoint("BOTTOMRIGHT", questListContainer, "BOTTOMRIGHT", -22, 4)

    local QUEST_SCROLL_W = 172
    questListContent = CreateFrame("Frame", nil, questListScroll)
    questListContent:SetSize(QUEST_SCROLL_W, 1)
    questListScroll:SetScrollChild(questListContent)

    if questListScroll.ScrollBar and common.style_scrollbar then
        common.style_scrollbar(questListScroll.ScrollBar)
    end

    -- ── Right Sub-Panel: Quest Detail Container ───────────────────────────────
    local detailContainer = CreateFrame("Frame", nil, questPanel, "BackdropTemplate")
    detailContainer:SetPoint("TOPLEFT", questListContainer, "TOPRIGHT", 8, 0)
    detailContainer:SetPoint("BOTTOMRIGHT", questPanel, "BOTTOMRIGHT", 0, 0)
    theme.ApplyContainerStyle(detailContainer)

    -- Header in Detail Container
    questHeaderFrame = CreateFrame("Frame", nil, detailContainer)
    questHeaderFrame:SetPoint("TOPLEFT", detailContainer, "TOPLEFT", 10, -8)
    questHeaderFrame:SetPoint("TOPRIGHT", detailContainer, "TOPRIGHT", -10, -8)
    questHeaderFrame:SetHeight(58)

    local qTitle = questHeaderFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    questHeaderFrame.title = qTitle
    qTitle:SetPoint("TOPLEFT", questHeaderFrame, "TOPLEFT", 0, 0)
    qTitle:SetPoint("TOPRIGHT", questHeaderFrame, "TOPRIGHT", 0, 0)
    qTitle:SetJustifyH("LEFT")

    local qSub = questHeaderFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    questHeaderFrame.sub = qSub
    qSub:SetPoint("TOPLEFT", qTitle, "BOTTOMLEFT", 0, -4)
    qSub:SetPoint("TOPRIGHT", questHeaderFrame, "TOPRIGHT", 0, -4)
    qSub:SetJustifyH("LEFT")
    qSub:SetSpacing(2)
    qSub:SetTextColor(0.7, 0.7, 0.7, 1)

    -- Divider under header
    local div = detailContainer:CreateTexture(nil, "ARTWORK")
    div:SetPoint("TOPLEFT", questHeaderFrame, "BOTTOMLEFT", 0, -2)
    div:SetPoint("TOPRIGHT", questHeaderFrame, "BOTTOMRIGHT", 0, -2)
    div:SetHeight(1)
    div:SetColorTexture(0.2, 0.2, 0.24, 0.8)

    -- Details ScrollFrame (width: 428 - 10 - 22 = 396)
    detailScroll = CreateFrame("ScrollFrame", "SfuiDJQuestDetailScroll", detailContainer, "UIPanelScrollFrameTemplate")
    detailScroll:SetPoint("TOPLEFT", questHeaderFrame, "BOTTOMLEFT", 0, -8)
    detailScroll:SetPoint("BOTTOMRIGHT", detailContainer, "BOTTOMRIGHT", -22, 8)

    local DETAIL_SCROLL_W = 396
    detailContent = CreateFrame("Frame", nil, detailScroll)
    detailContent:SetSize(DETAIL_SCROLL_W, 1)
    detailScroll:SetScrollChild(detailContent)

    if detailScroll.ScrollBar and common.style_scrollbar then
        common.style_scrollbar(detailScroll.ScrollBar)
    end

    local function OnItemInfoReceived(_, itemID, success)
        if success ~= false then
            QueueQuestRefresh(itemID)
        end
    end

    questPanel:HookScript("OnShow", function()
        if sfui.events and sfui.events.RegisterEvent then
            sfui.events.RegisterEvent("ITEM_DATA_LOAD_RESULT", OnItemInfoReceived)
            sfui.events.RegisterEvent("GET_ITEM_INFO_RECEIVED", OnItemInfoReceived)
        end
    end)
    questPanel:HookScript("OnHide", function()
        if sfui.events and sfui.events.UnregisterEvent then
            sfui.events.UnregisterEvent("ITEM_DATA_LOAD_RESULT", OnItemInfoReceived)
            sfui.events.UnregisterEvent("GET_ITEM_INFO_RECEIVED", OnItemInfoReceived)
        end
    end)
    if questPanel:IsShown() and sfui.events and sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("ITEM_DATA_LOAD_RESULT", OnItemInfoReceived)
        sfui.events.RegisterEvent("GET_ITEM_INFO_RECEIVED", OnItemInfoReceived)
    end

    -- Register with orchestrator
    if sfui.dungeonjournal and sfui.dungeonjournal._registerQuests then
        sfui.dungeonjournal._registerQuests(RefreshQuestView)
    end

    RefreshQuestView()
end

sfui.dungeonjournal._initQuests = OnFrameCreated

-- ─── Message & Event Hooks ───────────────────────────────────────────────────
if sfui.events and sfui.events.RegisterMessage then
    sfui.events.RegisterMessage("SFUI_DJ_CLEAR_CACHE", function()
        ReleaseAll(questButtons)
        ReleaseAll(rewardButtons)
        RefreshQuestView()
    end)
end

if sfui.events and sfui.events.RegisterEvent then
    -- Live quest updates when completing or picking up quests (debounced)
    local function DebouncedRefresh()
        if questPanel and questPanel:IsShown() then
            RefreshQuestView()
        end
    end
    local function OnQuestLogChanged()
        if questPanel and questPanel:IsShown() then
            common.debounce("dj_quests_log", 0.15, DebouncedRefresh)
        end
    end
    if sfui.events.RegisterMessage and sfui.queststate then
        sfui.events.RegisterMessage("SFUI_QUEST_STATE_UPDATED", OnQuestLogChanged)
    else
        sfui.events.RegisterEvent("QUEST_LOG_UPDATE", OnQuestLogChanged)
        sfui.events.RegisterEvent("QUEST_TURNED_IN", OnQuestLogChanged)
    end
end

-- ─── Focus / Select Quest Programmatically ──────────────────────────────────
function sfui.dungeonjournal.FocusQuest(questID)
    if not questID then return end
    local dungeon   = GetCurrentDungeon()
    local allQuests = dungeon and dungeon.quests or {}
    local quests    = GetFilteredQuests(allQuests)
    local foundIdx  = nil
    for idx, q in ipairs(quests) do
        if q.id == questID or (q.chainStart and q.chainStart.id == questID) then
            foundIdx = idx
            break
        end
        if q.chain then
            for _, s in ipairs(q.chain) do
                if s.id == questID then
                    foundIdx = idx
                    break
                end
            end
            if foundIdx then break end
        end
    end
    if foundIdx then
        selectedQuestIndex = foundIdx
        DJ_DB().lastQuest = foundIdx
        RefreshQuestView()
    end
end
