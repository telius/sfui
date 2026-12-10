sfui = sfui or {}
sfui.character = sfui.character or {}
sfui.character.trainer = sfui.character.trainer or {}

local trainerModule = sfui.character.trainer

-- Guard: Camelot / Forever and Classic Era
if not (sfui.isCamelot or sfui.isEra) then
    return
end

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/character/trainer.lua
--  Class Trainer Spells (CharacterFrame Swap Drawer + Embedded Spellbook Tab)
--
--  Surfaces:
--    1. CharacterFrame: SfuiTrainerPanel companion drawer (swaps with SfuiCharacterInfoPanel)
--    2. Forever Spellbook (PlayerSpellsFrame.SpellBookFrame): native square category tab
--       next to specialization tabs + embedded two-page parchment trainer view
--    3. Classic Era fallback: header toggle button on SpellBookFrame / PlayerTalentFrame
--
--  Data pipeline:
--    - Live C_SpellBook FutureSpell + GetSpellBookItemLevelLearned scan
--    - C_SpellBook.GetCurrentLevelSpells(1..maxLevel) enrichment
--    - Passive class-trainer cost & rank snapshot on TRAINER_SHOW / TRAINER_UPDATE
-- ══════════════════════════════════════════════════════════════════════════════

local _G = _G
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local InCombatLockdown = _G.InCombatLockdown
local hooksecurefunc = _G.hooksecurefunc
local UnitLevel = _G.UnitLevel
local UnitClass = _G.UnitClass
local UnitRace = _G.UnitRace
local UnitFactionGroup = _G.UnitFactionGroup
local GetMoney = _G.GetMoney
local IsShiftKeyDown = _G.IsShiftKeyDown
local C_SpellBook = _G.C_SpellBook
local C_Spell = _G.C_Spell
local C_Trainer = _G.C_Trainer
local C_Timer = _G.C_Timer
local Enum = _G.Enum or {}

local math_max = math.max
local math_min = math.min
local math_ceil = math.ceil
local math_floor = math.floor
local string_format = string.format
local string_lower = string.lower
local string_match = string.match
local string_find = string.find
local table_insert = table.insert
local table_sort = table.sort
local tonumber = _G.tonumber
local tostring = _G.tostring
local ipairs = _G.ipairs
local pairs = _G.pairs
local wipe = sfui.safety.wipe
local SafeLower = sfui.safety.safe_lower

local common = sfui.common
local issecretvalue = sfui.common.issecretvalue

-- ─────────────────────────────────────────────────────────────────────────────
--  Constants
-- ─────────────────────────────────────────────────────────────────────────────

local PANEL_WIDTH = 290
local PANEL_HEIGHT = 420
local DEBOUNCE_KEY = "sfui_trainer_panel_refresh"
local MONEY_DEBOUNCE_KEY = "sfui_trainer_money_refresh"
local DEBOUNCE_DELAY = 0.2
local TRAINER_SCAN_DEBOUNCE_KEY = "sfui_trainer_npc_scan"
local TRAINER_SCAN_DELAY = 0.15

local BOOK_ICON = "Interface\\Icons\\INV_Misc_Book_09"
local BANK_PLAYER = (Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player ~= nil and Enum.SpellBookSpellBank.Player) or
0
local ITEM_TYPE_SPELL = (Enum.SpellBookItemType and Enum.SpellBookItemType.Spell) or 1
local ITEM_TYPE_FUTURE = (Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell) or 2
local ITEM_TYPE_FLYOUT = (Enum.SpellBookItemType and Enum.SpellBookItemType.Flyout) or 4
local SKILL_LINE_GENERAL = (Enum.SpellBookSkillLineIndex and Enum.SpellBookSkillLineIndex.General) or 1
local TRAINER_TYPE_GENERAL = (Enum.TrainerType and Enum.TrainerType.General ~= nil and Enum.TrainerType.General) or 0

local COLORS = {
    READY = { 0.3, 1.0, 0.3 },
    WHITE = { 1.0, 1.0, 1.0 },
    UPCOMING = { 0.85, 0.85, 0.88 },
    DIM = { 0.65, 0.65, 0.68 },
    RED = { 1.0, 0.4, 0.4 },
    GOLD = { 1.0, 0.82, 0.2 },
    ACCENT_FALLBACK = { 0.4, 0.8, 1.0 },
}
local EMPTY_PALETTE = {}

local FILTER_KEYS = { "ready", "upcoming", "all" }

local I                         = trainerModule._internal
if not I then return end
local S                         = I.state
local COLORS                    = I.COLORS
local EMPTY_PALETTE             = I.EMPTY_PALETTE
local FILTER_KEYS               = I.FILTER_KEYS
local BOOK_ICON                 = I.BOOK_ICON
local summary                   = I.summary
local sbFilteredEntries         = I.sbFilteredEntries
local IsInCombat                = I.IsInCombat
local FormatMoney               = I.FormatMoney
local RebuildFilteredEntries    = I.RebuildFilteredEntries
local EnsureCatalogFresh        = I.EnsureCatalogFresh
local IsForeverSpellBookVisible = I.IsForeverSpellBookVisible
local UpdateAllToggleVisuals    = I.UpdateAllToggleVisuals
local StylePillButton           = I.StylePillButton
local RowOnEnter                = I.RowOnEnter
local RowOnLeave                = I.RowOnLeave
local RowOnClick                = I.RowOnClick
local SelectFilterMode          = I.SelectFilterMode
local CycleSpecFilter           = I.CycleSpecFilter
local RefreshOpenTrainerViews   = I.RefreshOpenTrainerViews

local UpdateSpellBookTabVisual
local RenderSpellBookTrainerPage
local SetSpellBookTrainerTabActive

-- ─────────────────────────────────────────────────────────────────────────────
--  Forever Embedded Spellbook Category Tab & Two-Page Parchment View
-- ─────────────────────────────────────────────────────────────────────────────

local SB_LAYOUT = {
    VIEW_WIDTH = 448,
    VIEW_HEIGHT = 510,
    CARD_WIDTH = 218,
    CARD_HEIGHT = 46,
    CARD_ROW_STEP = 50,
    COL2_X = 230,
    HEADER_HEIGHT = 26,
    HEADER_STEP = 28,
}

local PARCHMENT = {
    INK = { 0.20, 0.12, 0.06 },
    INK_UPCOMING = { 0.34, 0.24, 0.16 },
    INK_DIM = { 0.44, 0.32, 0.21 },
    READY = { 0.08, 0.44, 0.10 },
    RED = { 0.72, 0.12, 0.12 },
}

local sbPools = {
    headers = {},
    activeHeaders = 0,
    cards = {},
    activeCards = 0,
    buckets = {},
    usedBuckets = 0,
    nodes = {},
    usedNodes = 0,
}

local function PlaySoundSafe(soundID)
    if _G.PlaySound and soundID then
        _G.PlaySound(soundID)
    end
end

local function HasAtlas(atlasName)
    if not atlasName then return false end
    if sfui.theme and sfui.theme.HasAtlas then
        return sfui.theme.HasAtlas(atlasName)
    end
    return (_G.C_Texture and _G.C_Texture.GetAtlasInfo and _G.C_Texture.GetAtlasInfo(atlasName) ~= nil) or false
end

local function GetSpellBookInkRGB()
    local c = _G.SPELLBOOK_FONT_COLOR
    if c and c.GetRGB then
        local r, g, b = c:GetRGB()
        if r and g and b then
            return r, g, b
        end
    end
    return PARCHMENT.INK[1], PARCHMENT.INK[2], PARCHMENT.INK[3]
end

local function IsSpellBookParchmentVisible(sbf)
    if not sbf then return false end
    local halved = sbf.BookBGHalved
    local left = sbf.BookBGLeft
    -- Require > 0.5 alpha so dark window skins that dim parchment to ~0.10 watermark fall back to dark mode
    local halvedVis = halved and halved:IsShown() and (halved:GetAlpha() or 1) > 0.5
    local leftVis = left and left:IsShown() and (left:GetAlpha() or 1) > 0.5
    return (halvedVis or leftVis) and true or false
end

local function StyleSpellBookPill(btn, isSelected, highlightReady, useParchment)
    if not btn then return end
    if not useParchment then
        StylePillButton(btn, isSelected, highlightReady)
        return
    end
    if common and common.apply_flat_backdrop then
        common.apply_flat_backdrop(
            btn,
            isSelected and { 0.30, 0.19, 0.09, 0.28 } or { 0.22, 0.14, 0.07, 0.10 },
            isSelected and { 0.44, 0.27, 0.11, 0.85 } or { 0.36, 0.24, 0.13, 0.40 }
        )
    end
    if btn.fs then
        if isSelected then
            btn.fs:SetTextColor(0.14, 0.08, 0.03, 1.0)
        elseif highlightReady then
            btn.fs:SetTextColor(PARCHMENT.READY[1], PARCHMENT.READY[2], PARCHMENT.READY[3], 1.0)
        else
            btn.fs:SetTextColor(PARCHMENT.INK_DIM[1], PARCHMENT.INK_DIM[2], PARCHMENT.INK_DIM[3], 1.0)
        end
    end
end

local function AcquireSbBucket()
    sbPools.usedBuckets = sbPools.usedBuckets + 1
    local b = sbPools.buckets[sbPools.usedBuckets]
    if not b then
        b = { items = {}, height = 0 }
        sbPools.buckets[sbPools.usedBuckets] = b
    else
        wipe(b.items)
        b.height = 0
    end
    return b
end

local function AcquireSbNode()
    sbPools.usedNodes = sbPools.usedNodes + 1
    local n = sbPools.nodes[sbPools.usedNodes]
    if not n then
        n = {}
        sbPools.nodes[sbPools.usedNodes] = n
    end
    return n
end

local function AcquireSbHeader(parentView)
    sbPools.activeHeaders = sbPools.activeHeaders + 1
    local hdr = sbPools.headers[sbPools.activeHeaders]
    if not hdr then
        hdr = CreateFrame("Frame", nil, parentView)
        hdr:SetSize(SB_LAYOUT.VIEW_WIDTH, SB_LAYOUT.HEADER_HEIGHT)

        local titleFs = hdr:CreateFontString(nil, "ARTWORK", "SfuiFontNormal")
        titleFs:SetPoint("LEFT", hdr, "LEFT", 2, 2)
        titleFs:SetJustifyH("LEFT")
        titleFs:SetWordWrap(false)
        hdr.titleFs = titleFs

        local rightFs = hdr:CreateFontString(nil, "ARTWORK", "SfuiFontHighlightSmall")
        rightFs:SetPoint("RIGHT", hdr, "RIGHT", -4, 2)
        rightFs:SetJustifyH("RIGHT")
        rightFs:SetWordWrap(false)
        hdr.rightFs = rightFs

        titleFs:SetPoint("RIGHT", rightFs, "LEFT", -8, 0)

        local divider = hdr:CreateTexture(nil, "ARTWORK")
        hdr.divider = divider

        sbPools.headers[sbPools.activeHeaders] = hdr
    elseif hdr:GetParent() ~= parentView then
        hdr:SetParent(parentView)
    end
    hdr:SetFrameLevel((parentView:GetFrameLevel() or 120) + 1)
    return hdr
end

local function CardOnEnter(self)
    if self.backplate then
        self.backplate:SetAlpha(self.hoverBackplateAlpha or 0.72)
    end
    RowOnEnter(self)
end

local function CardOnLeave(self)
    if self.backplate then
        self.backplate:SetAlpha(self.defaultBackplateAlpha or 0.26)
    end
    RowOnLeave(self)
end

local function AcquireSbCard(parentView)
    sbPools.activeCards = sbPools.activeCards + 1
    local card = sbPools.cards[sbPools.activeCards]
    if not card then
        card = CreateFrame("Button", nil, parentView)
        card:SetSize(SB_LAYOUT.CARD_WIDTH, SB_LAYOUT.CARD_HEIGHT)
        card:RegisterForClicks("LeftButtonUp")

        local backplate = card:CreateTexture(nil, "BACKGROUND")
        backplate:SetPoint("TOPLEFT", card, "TOPLEFT", -2, 2)
        backplate:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", 2, -2)
        card.backplate = backplate

        local iconHolder = CreateFrame("Frame", nil, card)
        iconHolder:SetSize(36, 36)
        iconHolder:SetPoint("LEFT", card, "LEFT", 4, 0)
        iconHolder:EnableMouse(false)
        card.iconHolder = iconHolder

        local trainableShadow = iconHolder:CreateTexture(nil, "BACKGROUND", nil, -1)
        trainableShadow:SetSize(48, 48)
        trainableShadow:SetPoint("CENTER", iconHolder, "CENTER", 0, 0)
        if HasAtlas("spellbook-item-needtrainer-shadow") then
            trainableShadow:SetAtlas("spellbook-item-needtrainer-shadow", false)
        else
            trainableShadow:SetColorTexture(0.2, 0.9, 0.2, 0.18)
        end
        trainableShadow:Hide()
        card.trainableShadow = trainableShadow

        local icon = iconHolder:CreateTexture(nil, "ARTWORK")
        icon:SetSize(34, 34)
        icon:SetPoint("CENTER", iconHolder, "CENTER", 0, 0)
        card.icon = icon

        if iconHolder.CreateMaskTexture and HasAtlas("spellbook-item-spellicon-mask") then
            local mask = iconHolder:CreateMaskTexture(nil, "ARTWORK")
            mask:SetAllPoints(icon)
            mask:SetAtlas("spellbook-item-spellicon-mask", false)
            icon:AddMaskTexture(mask)
            card.iconMask = mask
        else
            common.set_square_icon_coords(icon)
        end

        local border = iconHolder:CreateTexture(nil, "OVERLAY")
        card.iconBorder = border

        local nameFs = card:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        nameFs:SetPoint("TOPLEFT", iconHolder, "TOPRIGHT", 8, -3)
        nameFs:SetPoint("TOPRIGHT", card, "TOPRIGHT", -6, -3)
        nameFs:SetJustifyH("LEFT")
        nameFs:SetWordWrap(false)
        card.nameFs = nameFs

        local costFs = card:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        costFs:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -6, 5)
        costFs:SetJustifyH("RIGHT")
        costFs:SetWordWrap(false)
        card.costFs = costFs

        local metaFs = card:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        metaFs:SetPoint("BOTTOMLEFT", iconHolder, "BOTTOMRIGHT", 8, 5)
        metaFs:SetPoint("BOTTOMRIGHT", costFs, "BOTTOMLEFT", -4, 0)
        metaFs:SetJustifyH("LEFT")
        metaFs:SetWordWrap(false)
        card.metaFs = metaFs

        card:SetScript("OnEnter", CardOnEnter)
        card:SetScript("OnLeave", CardOnLeave)
        card:SetScript("OnClick", RowOnClick)

        sbPools.cards[sbPools.activeCards] = card
    elseif card:GetParent() ~= parentView then
        card:SetParent(parentView)
    end
    card:SetFrameLevel((parentView:GetFrameLevel() or 120) + 2)
    return card
end

local function RestoreMaskedNativeTabAlpha()
    if S.maskedNativeTabRef then
        if S.maskedNativeTabRef.SquareBackgroundActive then
            S.maskedNativeTabRef.SquareBackgroundActive:SetAlpha(1)
        end
        if S.maskedNativeTabRef.SquareBackgroundActiveGlow then
            S.maskedNativeTabRef.SquareBackgroundActiveGlow:SetAlpha(1)
        end
        S.maskedNativeTabRef = nil
    end
end

local function SyncActiveNativeTabMask()
    RestoreMaskedNativeTabAlpha()
    if not S.sbPageFrame or not S.sbPageFrame.activeTabMaskBtn then return end
    local maskBtn = S.sbPageFrame.activeTabMaskBtn
    local psf = _G.PlayerSpellsFrame
    local sbf = psf and psf.SpellBookFrame
    if not S.isSpellBookTrainerTabActive or not sbf or not sbf.CategoryTabSystem then
        maskBtn:Hide()
        return
    end

    local tabID = sbf.GetTab and sbf:GetTab()
    S.maskedNativeTabID = tabID
    local nativeTab = tabID and sbf.CategoryTabSystem.GetTabButton and sbf.CategoryTabSystem:GetTabButton(tabID)
    if not nativeTab or not nativeTab:IsShown() then
        maskBtn:Hide()
        return
    end

    S.maskedNativeTabRef = nativeTab
    if nativeTab.SquareBackgroundActive then
        nativeTab.SquareBackgroundActive:SetAlpha(0)
    end
    if nativeTab.SquareBackgroundActiveGlow then
        nativeTab.SquareBackgroundActiveGlow:SetAlpha(0)
    end

    maskBtn:ClearAllPoints()
    maskBtn:SetAllPoints(nativeTab)
    maskBtn:SetFrameLevel((nativeTab:GetFrameLevel() or 102) + 6)
    if maskBtn.icon then
        maskBtn.icon:SetTexture(nativeTab.tabIcon or BOOK_ICON)
    end
    maskBtn.nativeTooltipText = SafeLower(nativeTab.GetTooltipText and nativeTab:GetTooltipText(), "")
    maskBtn:Show()
end

local function SyncSpellBookPageArt()
    if not S.sbPageFrame then return end
    local psf = _G.PlayerSpellsFrame
    local sbf = psf and psf.SpellBookFrame
    if not sbf then return end

    local isMinimized = sbf.isMinimized and true or false
    local useParchment = IsSpellBookParchmentVisible(sbf)
    S.sbPageFrame.useParchment = useParchment
    S.sbPageFrame.isMinimized = isMinimized

    if S.sbPageFrame.bgHalved then
        S.sbPageFrame.bgHalved:SetShown(useParchment and isMinimized)
    end
    if S.sbPageFrame.bgLeft then
        S.sbPageFrame.bgLeft:SetShown(useParchment and not isMinimized)
    end
    if S.sbPageFrame.bgRight then
        S.sbPageFrame.bgRight:SetShown(useParchment and not isMinimized)
    end
    if S.sbPageFrame.darkFallbackBg then
        S.sbPageFrame.darkFallbackBg:SetShown(not useParchment)
    end
    if S.sbPageFrame.view2 then
        S.sbPageFrame.view2:SetShown(not isMinimized)
    end

    -- Reposition search bar & status label smoothly between 1-page (574px) and 2-page (1148px) spreads
    local sbSearch = S.sbPageFrame.searchBox
    local specBtn = S.sbPageFrame.specButton
    if sbSearch and specBtn then
        sbSearch:ClearAllPoints()
        if isMinimized then
            sbSearch:SetPoint("LEFT", specBtn, "RIGHT", 6, 0)
            sbSearch:SetPoint("RIGHT", S.sbPageFrame, "TOPLEFT", 533, -16)
        else
            sbSearch:SetPoint("TOPRIGHT", S.sbPageFrame, "TOPRIGHT", -50, -6)
            sbSearch:SetWidth(230)
        end
        if useParchment and common and common.apply_flat_backdrop then
            common.apply_flat_backdrop(sbSearch, { 0.18, 0.12, 0.06, 0.14 }, { 0.38, 0.25, 0.13, 0.55 })
            sbSearch:SetTextColor(0.16, 0.10, 0.04, 1.0)
            if S.sbPageFrame.searchPlaceholder then
                S.sbPageFrame.searchPlaceholder:SetTextColor(0.45, 0.34, 0.22, 0.85)
            end
        elseif sfui.theme and sfui.theme.ApplyInputStyle then
            sfui.theme.ApplyInputStyle(sbSearch)
            sbSearch:SetTextColor(1, 1, 1, 1)
            if S.sbPageFrame.searchPlaceholder then
                S.sbPageFrame.searchPlaceholder:SetTextColor(0.55, 0.55, 0.58, 1)
            end
        end
    end

    if S.sbPageFrame.statusTopRight then
        S.sbPageFrame.statusTopRight:SetShown(not isMinimized)
    end
end

local function BuildSpellBookViewBuckets()
    sbPools.usedBuckets = 0
    sbPools.usedNodes = 0

    if #sbFilteredEntries == 0 then
        return 0
    end

    local currentBucket = AcquireSbBucket()

    local function EnsureSpace(neededHeight)
        if currentBucket.height > 0 and (currentBucket.height + neededHeight > SB_LAYOUT.VIEW_HEIGHT) then
            currentBucket = AcquireSbBucket()
            return true
        end
        return false
    end

    local function AppendGroup(baseTitle, rightText, useReadyColor, startIdx, endIdx)
        local topGap = (currentBucket.height > 0) and 6 or 0
        if currentBucket.height > 0 and (currentBucket.height + topGap + SB_LAYOUT.HEADER_STEP + SB_LAYOUT.CARD_ROW_STEP > SB_LAYOUT.VIEW_HEIGHT) then
            currentBucket = AcquireSbBucket()
            topGap = 0
        end

        currentBucket.height = currentBucket.height + topGap
        local hdrNode = AcquireSbNode()
        hdrNode.isHeader = true
        hdrNode.y = -currentBucket.height
        hdrNode.title = baseTitle
        hdrNode.rightText = rightText
        hdrNode.useReadyColor = useReadyColor
        table_insert(currentBucket.items, hdrNode)
        currentBucket.height = currentBucket.height + SB_LAYOUT.HEADER_STEP

        local col = 0
        local rowTopY = -currentBucket.height
        for idx = startIdx, endIdx do
            if col == 0 and idx > startIdx then
                if currentBucket.height + SB_LAYOUT.CARD_ROW_STEP > SB_LAYOUT.VIEW_HEIGHT then
                    currentBucket = AcquireSbBucket()
                    local contHdr = AcquireSbNode()
                    contHdr.isHeader = true
                    contHdr.y = 0
                    contHdr.title = baseTitle .. " (cont.)"
                    contHdr.rightText = nil
                    contHdr.useReadyColor = useReadyColor
                    table_insert(currentBucket.items, contHdr)
                    currentBucket.height = SB_LAYOUT.HEADER_STEP
                end
                rowTopY = -currentBucket.height
            end

            local cardNode = AcquireSbNode()
            cardNode.isHeader = false
            cardNode.entry = sbFilteredEntries[idx]
            cardNode.x = (col == 0) and 0 or SB_LAYOUT.COL2_X
            cardNode.y = rowTopY
            table_insert(currentBucket.items, cardNode)

            if col == 0 then
                col = 1
                if idx == endIdx then
                    currentBucket.height = currentBucket.height + SB_LAYOUT.CARD_ROW_STEP
                end
            else
                col = 0
                currentBucket.height = currentBucket.height + SB_LAYOUT.CARD_ROW_STEP
            end
        end
    end

    -- Group 1: Ready spells
    local readyEnd = 0
    local readyCost = 0
    local readyMissing = false
    for i = 1, #sbFilteredEntries do
        local e = sbFilteredEntries[i]
        if e.isReady then
            readyEnd = i
            if e.cost and e.cost > 0 then
                readyCost = readyCost + e.cost
            else
                readyMissing = true
            end
        else
            break
        end
    end
    if readyEnd > 0 then
        local rightHdr = (readyCost > 0 and not readyMissing) and FormatMoney(readyCost) or nil
        AppendGroup(string_format("ready now (%d)", readyEnd), rightHdr, true, 1, readyEnd)
    end

    -- Remaining groups: Level buckets
    local idx = readyEnd + 1
    while idx <= #sbFilteredEntries do
        local lvl = sbFilteredEntries[idx].levelLearned
        local groupEnd = idx
        local lvlCost = 0
        local lvlMissing = false
        while groupEnd <= #sbFilteredEntries and sbFilteredEntries[groupEnd].levelLearned == lvl do
            local e = sbFilteredEntries[groupEnd]
            if e.cost and e.cost > 0 then
                lvlCost = lvlCost + e.cost
            else
                lvlMissing = true
            end
            groupEnd = groupEnd + 1
        end
        local lastInGroup = groupEnd - 1
        local count = lastInGroup - idx + 1
        local rightHdr = (lvlCost > 0 and not lvlMissing) and FormatMoney(lvlCost)
            or string_format("%d %s", count, count == 1 and "spell" or "spells")
        EnsureSpace(0)
        AppendGroup(string_format("level %d", lvl), rightHdr, false, idx, lastInGroup)
        idx = groupEnd
    end

    return sbPools.usedBuckets
end

local function RenderSingleSbBucket(parentView, bucket, useParchment, themePal, playerMoney)
    if not parentView or not bucket then return end
    local inkR, inkG, inkB = GetSpellBookInkRGB()
    local dim = themePal.dimTextColor or COLORS.DIM
    local accent = themePal.accentColor or (sfui.config and sfui.config.spec_color) or COLORS.ACCENT_FALLBACK

    for i = 1, #bucket.items do
        local item = bucket.items[i]
        if item.isHeader then
            local hdr = AcquireSbHeader(parentView)
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", parentView, "TOPLEFT", 0, item.y)
            hdr:SetPoint("TOPRIGHT", parentView, "TOPRIGHT", 0, item.y)
            hdr.titleFs:SetText(item.title)

            if useParchment then
                if item.useReadyColor then
                    hdr.titleFs:SetTextColor(PARCHMENT.READY[1], PARCHMENT.READY[2], PARCHMENT.READY[3], 1.0)
                else
                    hdr.titleFs:SetTextColor(inkR, inkG, inkB, 1.0)
                end
                hdr.rightFs:SetTextColor(PARCHMENT.INK_DIM[1], PARCHMENT.INK_DIM[2], PARCHMENT.INK_DIM[3], 1.0)
                if HasAtlas("spellbook-divider") then
                    hdr.divider:SetAtlas("spellbook-divider", false)
                    hdr.divider:ClearAllPoints()
                    hdr.divider:SetHeight(8)
                    hdr.divider:SetPoint("BOTTOMLEFT", hdr, "BOTTOMLEFT", 0, -2)
                    hdr.divider:SetPoint("BOTTOMRIGHT", hdr, "BOTTOMRIGHT", 0, -2)
                    hdr.divider:SetAlpha(0.8)
                else
                    hdr.divider:SetColorTexture(0.38, 0.25, 0.13, 0.45)
                    hdr.divider:ClearAllPoints()
                    hdr.divider:SetHeight(1)
                    hdr.divider:SetPoint("BOTTOMLEFT", hdr, "BOTTOMLEFT", 0, 0)
                    hdr.divider:SetPoint("BOTTOMRIGHT", hdr, "BOTTOMRIGHT", 0, 0)
                end
            else
                if item.useReadyColor then
                    hdr.titleFs:SetTextColor(COLORS.READY[1], COLORS.READY[2], COLORS.READY[3], 1.0)
                else
                    hdr.titleFs:SetTextColor(accent[1] or 0.4, accent[2] or 0.8, accent[3] or 1.0, 1.0)
                end
                hdr.rightFs:SetTextColor(dim[1], dim[2], dim[3], 1.0)
                hdr.divider:SetColorTexture(0.28, 0.28, 0.32, 0.75)
                hdr.divider:ClearAllPoints()
                hdr.divider:SetHeight(1)
                hdr.divider:SetPoint("BOTTOMLEFT", hdr, "BOTTOMLEFT", 0, 0)
                hdr.divider:SetPoint("BOTTOMRIGHT", hdr, "BOTTOMRIGHT", 0, 0)
            end

            hdr.rightFs:SetText(item.rightText or "")
            hdr:Show()
        else
            local entry = item.entry
            local card = AcquireSbCard(parentView)
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", parentView, "TOPLEFT", item.x, item.y)
            card.entryData = entry

            if useParchment and HasAtlas("spellbook-item-backplate") then
                card.backplate:SetAtlas("spellbook-item-backplate", false)
                card.defaultBackplateAlpha = entry.isReady and 0.34 or 0.22
                card.hoverBackplateAlpha = 0.82
                card.backplate:SetAlpha(card.defaultBackplateAlpha)
            elseif useParchment then
                card.backplate:SetColorTexture(0.26, 0.16, 0.08, 1.0)
                card.defaultBackplateAlpha = 0.10
                card.hoverBackplateAlpha = 0.24
                card.backplate:SetAlpha(card.defaultBackplateAlpha)
            else
                card.backplate:SetColorTexture(1, 1, 1, 1)
                card.defaultBackplateAlpha = 0.04
                card.hoverBackplateAlpha = 0.12
                card.backplate:SetAlpha(card.defaultBackplateAlpha)
            end

            card.icon:SetTexture(entry.icon or BOOK_ICON)
            if card.iconMask then
                local maskAtlas = entry.isPassive and "talents-node-circle-mask" or "spellbook-item-spellicon-mask"
                if HasAtlas(maskAtlas) then
                    card.iconMask:SetAtlas(maskAtlas, false)
                end
            end

            card.trainableShadow:SetShown(entry.isReady)
            if entry.isReady then
                card.icon:SetDesaturated(false)
                card.icon:SetVertexColor(1, 1, 1)
                card.icon:SetAlpha(1.0)
            else
                card.icon:SetDesaturated(true)
                card.icon:SetVertexColor(0.88, 0.84, 0.78)
                card.icon:SetAlpha(0.72)
            end

            local bdr = card.iconBorder
            bdr:ClearAllPoints()
            if entry.isPassive then
                local pAtlas = entry.isReady and "talents-node-circle-gray" or
                "spellbook-item-iconframe-passive-inactive"
                if HasAtlas(pAtlas) then
                    bdr:SetAtlas(pAtlas, false)
                    bdr:SetPoint("TOPLEFT", card.iconHolder, "TOPLEFT", 0, 0)
                    bdr:SetPoint("BOTTOMRIGHT", card.iconHolder, "BOTTOMRIGHT", 0, 0)
                    bdr:Show()
                else
                    bdr:Hide()
                end
            else
                local sAtlas = entry.isReady and "spellbook-item-iconframe" or "spellbook-item-iconframe-inactive"
                if HasAtlas(sAtlas) then
                    bdr:SetAtlas(sAtlas, false)
                    if entry.isReady then
                        bdr:SetPoint("TOPLEFT", card.iconHolder, "TOPLEFT", -9, 1)
                        bdr:SetPoint("BOTTOMRIGHT", card.iconHolder, "BOTTOMRIGHT", 1, -6)
                    else
                        bdr:SetPoint("TOPLEFT", card.iconHolder, "TOPLEFT", -8, 1)
                        bdr:SetPoint("BOTTOMRIGHT", card.iconHolder, "BOTTOMRIGHT", 2, -4)
                    end
                    bdr:Show()
                else
                    bdr:Hide()
                end
            end

            local subColorHex = useParchment and "6e563f" or "808088"
            local titleStr = entry.lowerName
            if entry.compactSub and entry.compactSub ~= "" then
                titleStr = string_format("%s |cff%s%s|r", entry.lowerName, subColorHex, entry.compactSub)
            end
            card.nameFs:SetText(titleStr)

            if useParchment then
                if entry.isReady then
                    card.nameFs:SetTextColor(0.15, 0.09, 0.04, 1.0)
                else
                    card.nameFs:SetTextColor(PARCHMENT.INK_UPCOMING[1], PARCHMENT.INK_UPCOMING[2],
                        PARCHMENT.INK_UPCOMING[3], 1.0)
                end
            else
                if entry.isReady then
                    card.nameFs:SetTextColor(1.0, 1.0, 1.0, 1.0)
                else
                    card.nameFs:SetTextColor(COLORS.UPCOMING[1], COLORS.UPCOMING[2], COLORS.UPCOMING[3], 0.92)
                end
            end

            if entry.cost and entry.cost > 0 then
                card.costFs:SetText(FormatMoney(entry.cost) or "")
                local unaffordable = entry.isReady and (playerMoney < entry.cost)
                if unaffordable then
                    local rc = useParchment and PARCHMENT.RED or COLORS.RED
                    card.costFs:SetTextColor(rc[1], rc[2], rc[3], 1.0)
                elseif useParchment then
                    card.costFs:SetTextColor(inkR, inkG, inkB, 1.0)
                else
                    card.costFs:SetTextColor(1.0, 1.0, 1.0, 1.0)
                end
            else
                card.costFs:SetText("")
            end

            local catSuffix = (entry.category and entry.category ~= "") and (" - " .. entry.category) or ""
            if entry.isReady then
                card.metaFs:SetText("ready" .. catSuffix)
                local gc = useParchment and PARCHMENT.READY or COLORS.READY
                card.metaFs:SetTextColor(gc[1], gc[2], gc[3], 1.0)
            else
                card.metaFs:SetText(string_format("lv %d%s", entry.levelLearned, catSuffix))
                local dc = useParchment and PARCHMENT.INK_DIM or dim
                card.metaFs:SetTextColor(dc[1], dc[2], dc[3], 1.0)
            end

            card:Show()
        end
    end
end

RenderSpellBookTrainerPage = function()
    if not S.sbPageFrame or not S.sbPageFrame:IsShown() then return end

    EnsureCatalogFresh()
    SyncSpellBookPageArt()
    SyncActiveNativeTabMask()

    local useParchment = S.sbPageFrame.useParchment
    local isMinimized = S.sbPageFrame.isMinimized
    local themePal = (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or EMPTY_PALETTE
    local playerMoney = (GetMoney and GetMoney()) or 0
    if issecretvalue(playerMoney) or type(playerMoney) ~= "number" then playerMoney = 0 end

    RebuildFilteredEntries(S.sbSearchText, sbFilteredEntries)

    -- Update filter pills & spec pill
    local pills = S.sbPageFrame.filterButtons
    if pills then
        if pills.ready and pills.ready.fs then
            pills.ready.fs:SetText(string_format("ready (%d)", summary.readyCount))
            StyleSpellBookPill(pills.ready, S.filterMode == "ready", summary.readyCount > 0, useParchment)
        end
        if pills.upcoming and pills.upcoming.fs then
            pills.upcoming.fs:SetText(string_format("future (%d)", summary.upcomingCount))
            StyleSpellBookPill(pills.upcoming, S.filterMode == "upcoming", false, useParchment)
        end
        if pills.all and pills.all.fs then
            pills.all.fs:SetText(string_format("all (%d)", summary.totalCount))
            StyleSpellBookPill(pills.all, S.filterMode == "all", false, useParchment)
        end
    end
    local specBtn = S.sbPageFrame.specButton
    if specBtn and specBtn.fs then
        if S.activeSpecFilter then
            specBtn.fs:SetText(S.activeSpecFilter)
            StyleSpellBookPill(specBtn, true, false, useParchment)
        else
            specBtn.fs:SetText("spec: all")
            StyleSpellBookPill(specBtn, false, false, useParchment)
        end
    end

    local inkR, inkG, inkB = GetSpellBookInkRGB()
    local dim = themePal.dimTextColor or COLORS.DIM

    if S.sbPageFrame.statusTopRight then
        if summary.readyCount > 0 then
            S.sbPageFrame.statusTopRight:SetText(string_format("%s - %d ready to train", summary.className,
                summary.readyCount))
            local gc = useParchment and PARCHMENT.READY or COLORS.READY
            S.sbPageFrame.statusTopRight:SetTextColor(gc[1], gc[2], gc[3], 1.0)
        elseif summary.nextLevel then
            S.sbPageFrame.statusTopRight:SetText(string_format("%s - next unlock lv %d", summary.className,
                summary.nextLevel))
            local dc = useParchment and PARCHMENT.INK_DIM or dim
            S.sbPageFrame.statusTopRight:SetTextColor(dc[1], dc[2], dc[3], 1.0)
        else
            S.sbPageFrame.statusTopRight:SetText(string_format("%s - all class spells learned", summary.className))
            local dc = useParchment and PARCHMENT.INK_DIM or dim
            S.sbPageFrame.statusTopRight:SetTextColor(dc[1], dc[2], dc[3], 1.0)
        end
    end

    sbPools.activeHeaders = 0
    sbPools.activeCards = 0

    local numBuckets = BuildSpellBookViewBuckets()
    local viewsPerSpread = isMinimized and 1 or 2
    S.spellBookMaxPages = math_max(1, math_ceil(numBuckets / viewsPerSpread))
    if S.spellBookCurrentPage > S.spellBookMaxPages then
        S.spellBookCurrentPage = S.spellBookMaxPages
    elseif S.spellBookCurrentPage < 1 then
        S.spellBookCurrentPage = 1
    end

    if numBuckets == 0 then
        if S.sbPageFrame.emptyText then
            if S.sbSearchText ~= "" or S.activeSpecFilter then
                S.sbPageFrame.emptyText:SetText("no matching trainer spells")
            elseif S.filterMode == "ready" then
                S.sbPageFrame.emptyText:SetText("no spells ready to train")
            elseif S.filterMode == "upcoming" then
                S.sbPageFrame.emptyText:SetText("no upcoming class spells")
            else
                S.sbPageFrame.emptyText:SetText("all class spells learned")
            end
            local dc = useParchment and PARCHMENT.INK_DIM or dim
            S.sbPageFrame.emptyText:SetTextColor(dc[1], dc[2], dc[3], 1.0)
            S.sbPageFrame.emptyText:ClearAllPoints()
            S.sbPageFrame.emptyText:SetPoint("CENTER", S.sbPageFrame.view1, "CENTER", 0, 10)
            S.sbPageFrame.emptyText:Show()
        end
    else
        if S.sbPageFrame.emptyText then
            S.sbPageFrame.emptyText:Hide()
        end
        local firstBucketIdx = (S.spellBookCurrentPage - 1) * viewsPerSpread + 1
        RenderSingleSbBucket(S.sbPageFrame.view1, sbPools.buckets[firstBucketIdx], useParchment, themePal, playerMoney)
        if not isMinimized and sbPools.buckets[firstBucketIdx + 1] then
            RenderSingleSbBucket(S.sbPageFrame.view2, sbPools.buckets[firstBucketIdx + 1], useParchment, themePal,
                playerMoney)
        end
    end

    for i = sbPools.activeHeaders + 1, #sbPools.headers do
        sbPools.headers[i]:Hide()
    end
    for i = sbPools.activeCards + 1, #sbPools.cards do
        sbPools.cards[i]:Hide()
    end

    -- Footer summary & paging controls
    if S.sbPageFrame.footerLeft then
        local footerParts = string_format("%d shown", #sbFilteredEntries)
        if summary.readyCount > 0 and summary.readyCost > 0 then
            footerParts = string_format("%s   |   ready: %s", footerParts, FormatMoney(summary.readyCost) or "")
            if playerMoney < summary.readyCost then
                local rc = useParchment and PARCHMENT.RED or COLORS.RED
                S.sbPageFrame.footerLeft:SetTextColor(rc[1], rc[2], rc[3], 1.0)
            elseif useParchment then
                S.sbPageFrame.footerLeft:SetTextColor(inkR, inkG, inkB, 1.0)
            else
                S.sbPageFrame.footerLeft:SetTextColor(1, 1, 1, 1)
            end
        else
            if summary.readyCount > 0 then
                footerParts = footerParts .. "   |   visit class trainer for prices"
            elseif S.filterMode == "upcoming" and summary.upcomingCost > 0 then
                footerParts = string_format("%s   |   total: %s", footerParts, FormatMoney(summary.upcomingCost) or "")
            end
            local dc = useParchment and PARCHMENT.INK_DIM or dim
            S.sbPageFrame.footerLeft:SetTextColor(dc[1], dc[2], dc[3], 1.0)
        end
        S.sbPageFrame.footerLeft:SetText(footerParts)
    end

    if S.sbPageFrame.pageText then
        S.sbPageFrame.pageText:SetText(string_format("page %d / %d", S.spellBookCurrentPage, S.spellBookMaxPages))
        if useParchment then
            S.sbPageFrame.pageText:SetTextColor(inkR, inkG, inkB, 1.0)
        else
            S.sbPageFrame.pageText:SetTextColor(dim[1], dim[2], dim[3], 1.0)
        end
    end
    if S.sbPageFrame.prevBtn then
        S.sbPageFrame.prevBtn:SetEnabled(S.spellBookCurrentPage > 1)
    end
    if S.sbPageFrame.nextBtn then
        S.sbPageFrame.nextBtn:SetEnabled(S.spellBookCurrentPage < S.spellBookMaxPages)
    end
    if S.sbPageFrame.pagingFrame then
        S.sbPageFrame.pagingFrame:SetShown(S.spellBookMaxPages > 1 or #sbFilteredEntries > 0)
    end
end

UpdateSpellBookTabVisual = function()
    if not S.sbTabBtn then return end
    local psf = _G.PlayerSpellsFrame
    local inspecting = psf and psf.IsInspecting and psf:IsInspecting()
    if inspecting then
        S.sbTabBtn:Hide()
        return
    end

    local sbf = psf and psf.SpellBookFrame
    if sbf and sbf.CategoryTabSystem then
        local anchorTarget = (sbf.NextCategoryIcon and sbf.NextCategoryIcon:IsShown()) and sbf.NextCategoryIcon or
        sbf.CategoryTabSystem
        if S.sbTabBtn.currentAnchor ~= anchorTarget then
            S.sbTabBtn.currentAnchor = anchorTarget
            S.sbTabBtn:ClearAllPoints()
            S.sbTabBtn:SetPoint("LEFT", anchorTarget, "RIGHT", 1, 0)
        end
    end
    S.sbTabBtn:Show()

    local selected = S.isSpellBookTrainerTabActive and true or false
    if S.sbTabBtn.squareBg then
        S.sbTabBtn.squareBg:SetShown(not selected)
    end
    if S.sbTabBtn.squareBgActive then
        S.sbTabBtn.squareBgActive:SetShown(selected)
    end
    if S.sbTabBtn.squareBgActiveGlow then
        S.sbTabBtn.squareBgActiveGlow:SetShown(selected)
    end

    local ready = summary.readyCount or 0
    if S.sbTabBtn.badge then
        if ready > 0 then
            S.sbTabBtn.badge:SetText(ready > 99 and "99+" or tostring(ready))
            S.sbTabBtn.badge:Show()
        else
            S.sbTabBtn.badge:SetText("")
            S.sbTabBtn.badge:Hide()
        end
    end
end

SetSpellBookTrainerTabActive = function(active)
    if active and IsInCombat() then
        active = false
    end
    S.isSpellBookTrainerTabActive = active and true or false

    if S.isSpellBookTrainerTabActive then
        if IsForeverSpellBookVisible() and S.sbPageFrame then
            S.sbPageFrame:Show()
            RenderSpellBookTrainerPage()
        end
    else
        S.maskedNativeTabID = nil
        RestoreMaskedNativeTabAlpha()
        if S.sbPageFrame then
            if S.sbPageFrame.searchBox and S.sbPageFrame.searchBox:HasFocus() then
                S.sbPageFrame.searchBox:ClearFocus()
            end
            if S.sbPageFrame.activeTabMaskBtn then
                S.sbPageFrame.activeTabMaskBtn:Hide()
            end
            S.sbPageFrame:Hide()
        end
    end

    UpdateSpellBookTabVisual()
end

local function ChangeSpellBookTrainerPage(delta)
    local newPage = math_min(S.spellBookMaxPages, math_max(1, S.spellBookCurrentPage + delta))
    if newPage ~= S.spellBookCurrentPage then
        S.spellBookCurrentPage = newPage
        PlaySoundSafe(_G.SOUNDKIT and _G.SOUNDKIT.IG_ABILITY_PAGE_TURN)
        RenderSpellBookTrainerPage()
    end
end

local function CreateSpellBookTrainerPage(sbf)
    if S.sbPageFrame or not sbf then return S.sbPageFrame end

    local baseLevel = (sbf.PagedSpellsFrame and sbf.PagedSpellsFrame.GetFrameLevel and sbf.PagedSpellsFrame:GetFrameLevel()) or
    101
    local page = CreateFrame("Frame", "SfuiSpellBookTrainerPage", sbf)
    page:Hide()
    page:SetPoint("TOPLEFT", sbf, "TOPLEFT", 0, -60)
    page:SetPoint("BOTTOMRIGHT", sbf, "BOTTOMRIGHT", 0, 0)
    page:SetFrameLevel(baseLevel + 25)
    page:EnableMouse(true)
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 then
            ChangeSpellBookTrainerPage(-1)
        elseif delta < 0 then
            ChangeSpellBookTrainerPage(1)
        end
    end)
    S.sbPageFrame = page

    -- Clipped background matching SpellBookFrame's exact parchment atlases & anchors
    local bgClip = CreateFrame("Frame", nil, page)
    bgClip:SetAllPoints(page)
    bgClip:SetFrameLevel(page:GetFrameLevel())
    if bgClip.SetClipsChildren then
        bgClip:SetClipsChildren(true)
    end
    page.bgClip = bgClip

    local darkFallback = bgClip:CreateTexture(nil, "BACKGROUND", nil, 0)
    darkFallback:SetAllPoints(page)
    darkFallback:SetColorTexture(0.06, 0.06, 0.08, 0.97)
    darkFallback:Hide()
    page.darkFallbackBg = darkFallback

    if HasAtlas("spellbook-Page-Right-C60") then
        local bgHalved = bgClip:CreateTexture(nil, "BACKGROUND", nil, 1)
        bgHalved:SetAtlas("spellbook-Page-Right-C60", false)
        bgHalved:SetPoint("TOPLEFT", sbf, "TOPLEFT", 0, 0)
        bgHalved:SetPoint("BOTTOMRIGHT", sbf, "BOTTOMRIGHT", 0, 0)
        page.bgHalved = bgHalved

        local bgRight = bgClip:CreateTexture(nil, "BACKGROUND", nil, 1)
        bgRight:SetAtlas("spellbook-Page-Right-C60", false)
        bgRight:SetPoint("TOPLEFT", sbf, "TOP", 0, 0)
        bgRight:SetPoint("BOTTOMRIGHT", sbf, "BOTTOMRIGHT", 0, 0)
        page.bgRight = bgRight
    end
    if HasAtlas("spellbook-Page-Left-C60") then
        local bgLeft = bgClip:CreateTexture(nil, "BACKGROUND", nil, 1)
        bgLeft:SetAtlas("spellbook-Page-Left-C60", false)
        bgLeft:SetPoint("TOPLEFT", sbf, "TOPLEFT", 0, 0)
        bgLeft:SetPoint("BOTTOMRIGHT", sbf, "BOTTOM", 0, 0)
        page.bgLeft = bgLeft
    end

    -- Non-tainting click/visual mask over whichever native CategoryTabSystem tab was selected
    local maskBtn = CreateFrame("Button", nil, page)
    maskBtn:Hide()
    maskBtn:RegisterForClicks("LeftButtonUp")

    local maskBack = maskBtn:CreateTexture(nil, "BACKGROUND")
    maskBack:SetSize(36, 35)
    maskBack:SetPoint("BOTTOM", maskBtn, "BOTTOM", 0, 0)
    maskBack:SetPoint("CENTER", maskBtn, "CENTER", 0, 0)
    maskBack:SetColorTexture(0.08, 0.06, 0.05, 1)

    local maskIcon = maskBtn:CreateTexture(nil, "ARTWORK", nil, 0)
    maskIcon:SetSize(36, 35)
    maskIcon:SetPoint("BOTTOM", maskBtn, "BOTTOM", 0, 0)
    maskIcon:SetPoint("CENTER", maskBtn, "CENTER", 0, 0)
    maskBtn.icon = maskIcon

    local maskHl = maskBtn:CreateTexture(nil, "HIGHLIGHT")
    maskHl:SetAllPoints(maskIcon)
    maskHl:SetColorTexture(1, 1, 1, 0.16)
    maskHl:SetBlendMode("ADD")

    if maskBtn.CreateMaskTexture and HasAtlas("SquareMask") then
        local sqMask = maskBtn:CreateMaskTexture(nil, "ARTWORK")
        sqMask:SetAtlas("SquareMask", false)
        sqMask:SetPoint("TOPLEFT", maskIcon, "TOPLEFT", 0, -2)
        sqMask:SetPoint("BOTTOMRIGHT", maskIcon, "BOTTOMRIGHT", -2, 0)
        maskBack:AddMaskTexture(sqMask)
        maskIcon:AddMaskTexture(sqMask)
        maskHl:AddMaskTexture(sqMask)
    else
        common.set_square_icon_coords(maskIcon)
    end

    if HasAtlas("spellbook-Tab-Frame-C60") then
        local maskFrame = maskBtn:CreateTexture(nil, "ARTWORK", nil, 1)
        maskFrame:SetAtlas("spellbook-Tab-Frame-C60", true)
        maskFrame:SetPoint("BOTTOM", maskBtn, "BOTTOM", 0, 1)
    end

    maskBtn:SetScript("OnClick", function()
        PlaySoundSafe(_G.SOUNDKIT and _G.SOUNDKIT.IG_SPELLBOOK_OPEN)
        SetSpellBookTrainerTabActive(false)
    end)
    maskBtn:SetScript("OnEnter", function(self)
        if not self.nativeTooltipText or self.nativeTooltipText == "" then return end
        local tip = common and common.get_tooltip and common.get_tooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_RIGHT", -12, -6)
        tip:ClearLines()
        tip:AddLine(self.nativeTooltipText, 1, 0.82, 0)
        tip:Show()
    end)
    maskBtn:SetScript("OnLeave", function()
        if common and common.hide_tooltip then common.hide_tooltip() end
    end)
    page.activeTabMaskBtn = maskBtn

    -- Top Filter Strip (Left Page Margin: x = 85..533, y = -6)
    page.filterButtons = {}
    local pillWidths = { ready = 72, upcoming = 76, all = 64 }
    local prevPill = nil
    for _, key in ipairs(FILTER_KEYS) do
        local btn = CreateFrame("Button", nil, page, "BackdropTemplate")
        btn:SetSize(pillWidths[key] or 70, 20)
        btn:SetFrameLevel(page:GetFrameLevel() + 4)
        local fs = btn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
        fs:SetWordWrap(false)
        btn.fs = fs
        if btn.SetFontString then btn:SetFontString(fs) end

        if not prevPill then
            btn:SetPoint("TOPLEFT", page, "TOPLEFT", 85, -6)
        else
            btn:SetPoint("LEFT", prevPill, "RIGHT", 4, 0)
        end
        prevPill = btn
        page.filterButtons[key] = btn

        btn:SetScript("OnClick", function()
            SelectFilterMode(key)
        end)
    end

    local specBtn = CreateFrame("Button", nil, page, "BackdropTemplate")
    specBtn:SetSize(84, 20)
    specBtn:SetPoint("LEFT", prevPill, "RIGHT", 4, 0)
    specBtn:SetFrameLevel(page:GetFrameLevel() + 4)
    specBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local specFs = specBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    specFs:SetPoint("CENTER", specBtn, "CENTER", 0, 0)
    specFs:SetWidth(76)
    specFs:SetWordWrap(false)
    specBtn.fs = specFs
    if specBtn.SetFontString then specBtn:SetFontString(specFs) end
    page.specButton = specBtn

    specBtn:SetScript("OnClick", function(_, button)
        CycleSpecFilter(button)
    end)
    specBtn:SetScript("OnEnter", function(self)
        local tip = common and common.get_tooltip and common.get_tooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_TOP")
        tip:ClearLines()
        tip:AddLine("tree filter", 1, 1, 1)
        tip:AddLine("left-click to cycle specialization trees.", 0.8, 0.8, 0.8, true)
        tip:AddLine("right-click to reset to all trees.", 0.65, 0.65, 0.68, true)
        tip:Show()
    end)
    specBtn:SetScript("OnLeave", function()
        if common and common.hide_tooltip then common.hide_tooltip() end
    end)

    local statusTopRight = page:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    statusTopRight:SetPoint("TOPLEFT", page, "TOPLEFT", 650, -10)
    statusTopRight:SetJustifyH("LEFT")
    statusTopRight:SetWordWrap(false)
    page.statusTopRight = statusTopRight

    local sbSearch = CreateFrame("EditBox", nil, page, "BackdropTemplate")
    sbSearch:SetHeight(20)
    sbSearch:SetFrameLevel(page:GetFrameLevel() + 4)
    sbSearch:SetAutoFocus(false)
    sbSearch:SetFontObject("SfuiFontHighlightSmall")
    sbSearch:SetTextInsets(6, 18, 0, 0)
    page.searchBox = sbSearch

    local placeholder = sbSearch:CreateFontString(nil, "ARTWORK", "SfuiFontDisableSmall")
    placeholder:SetPoint("LEFT", sbSearch, "LEFT", 6, 0)
    placeholder:SetText("search trainer...")
    page.searchPlaceholder = placeholder

    local clearBtn = CreateFrame("Button", nil, sbSearch)
    clearBtn:SetSize(14, 14)
    clearBtn:SetPoint("RIGHT", sbSearch, "RIGHT", -3, 0)
    local clearFs = clearBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    clearFs:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
    clearFs:SetText("x")
    clearFs:SetTextColor(0.55, 0.45, 0.35, 1)
    clearBtn:Hide()
    clearBtn:SetScript("OnClick", function()
        sbSearch:SetText("")
        sbSearch:ClearFocus()
    end)

    sbSearch:SetScript("OnTextChanged", function(self)
        local txt = (self:GetText() or ""):match("^%s*(.-)%s*$") or ""
        placeholder:SetShown(txt == "")
        clearBtn:SetShown(txt ~= "")
        if S.sbSearchText ~= txt then
            S.sbSearchText = txt
            S.spellBookCurrentPage = 1
            if page:IsShown() then
                RenderSpellBookTrainerPage()
            end
        end
    end)
    sbSearch:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    sbSearch:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)

    -- Left & Right Spellbook Page Views (matching Blizzard PagedSpellsView1/2Template coordinates)
    local view1 = CreateFrame("Frame", nil, page)
    view1:SetSize(SB_LAYOUT.VIEW_WIDTH, SB_LAYOUT.VIEW_HEIGHT)
    view1:SetPoint("TOPLEFT", page, "TOPLEFT", 85, -34)
    view1:SetFrameLevel(page:GetFrameLevel() + 2)
    page.view1 = view1

    local view2 = CreateFrame("Frame", nil, page)
    view2:SetSize(SB_LAYOUT.VIEW_WIDTH, SB_LAYOUT.VIEW_HEIGHT)
    view2:SetPoint("TOPRIGHT", page, "TOPRIGHT", -50, -34)
    view2:SetFrameLevel(page:GetFrameLevel() + 2)
    page.view2 = view2

    statusTopRight:ClearAllPoints()
    statusTopRight:SetPoint("BOTTOMLEFT", view2, "TOPLEFT", 0, 10)

    local emptyText = page:CreateFontString(nil, "OVERLAY", "SfuiFontNormal")
    emptyText:SetPoint("CENTER", view1, "CENTER", 0, 10)
    emptyText:SetJustifyH("CENTER")
    emptyText:Hide()
    page.emptyText = emptyText

    -- Bottom Footer & Native Spellbook Paging Controls
    local footerLeft = page:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    footerLeft:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 85, 42)
    footerLeft:SetJustifyH("LEFT")
    footerLeft:SetWordWrap(false)
    page.footerLeft = footerLeft

    local pagingFrame = CreateFrame("Frame", nil, page)
    pagingFrame:SetSize(160, 32)
    pagingFrame:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -68, 30)
    pagingFrame:SetFrameLevel(page:GetFrameLevel() + 4)
    page.pagingFrame = pagingFrame

    local nextBtn = CreateFrame("Button", nil, pagingFrame)
    nextBtn:SetSize(28, 28)
    nextBtn:SetPoint("RIGHT", pagingFrame, "RIGHT", 0, 0)
    nextBtn:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
    nextBtn:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Down")
    nextBtn:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Disabled")
    nextBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    nextBtn:SetScript("OnClick", function()
        ChangeSpellBookTrainerPage(1)
    end)
    page.nextBtn = nextBtn

    local prevBtn = CreateFrame("Button", nil, pagingFrame)
    prevBtn:SetSize(28, 28)
    prevBtn:SetPoint("RIGHT", nextBtn, "LEFT", -4, 0)
    prevBtn:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up")
    prevBtn:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Down")
    prevBtn:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Disabled")
    prevBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    prevBtn:SetScript("OnClick", function()
        ChangeSpellBookTrainerPage(-1)
    end)
    page.prevBtn = prevBtn

    local pageText = pagingFrame:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    pageText:SetPoint("RIGHT", prevBtn, "LEFT", -8, 0)
    pageText:SetJustifyH("RIGHT")
    pageText:SetWordWrap(false)
    page.pageText = pageText

    return page
end

local function CreateSpellBookTrainerTab(sbf)
    if S.sbTabBtn or not sbf or not sbf.CategoryTabSystem then return S.sbTabBtn end

    local tabBtn = CreateFrame("Button", "SfuiSpellBookTrainerTab", sbf)
    tabBtn:SetSize(44, 32)
    tabBtn:SetFrameLevel((sbf.CategoryTabSystem:GetFrameLevel() or 101) + 2)
    tabBtn:RegisterForClicks("LeftButtonUp")
    tabBtn:SetPoint("LEFT", sbf.CategoryTabSystem, "RIGHT", 1, 0)
    tabBtn.currentAnchor = sbf.CategoryTabSystem

    local icon = tabBtn:CreateTexture(nil, "ARTWORK", nil, 0)
    icon:SetSize(36, 35)
    icon:SetPoint("BOTTOM", tabBtn, "BOTTOM", 0, 0)
    icon:SetPoint("CENTER", tabBtn, "CENTER", 0, 0)
    icon:SetTexture(BOOK_ICON)
    tabBtn.icon = icon

    local hl = tabBtn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(icon)
    hl:SetColorTexture(1, 1, 1, 0.16)
    hl:SetBlendMode("ADD")

    if tabBtn.CreateMaskTexture and HasAtlas("SquareMask") then
        local iconMask = tabBtn:CreateMaskTexture(nil, "ARTWORK")
        iconMask:SetAtlas("SquareMask", false)
        iconMask:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, -2)
        iconMask:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 0)
        icon:AddMaskTexture(iconMask)
        hl:AddMaskTexture(iconMask)
        tabBtn.iconMask = iconMask
    else
        common.set_square_icon_coords(icon)
    end

    if HasAtlas("spellbook-Tab-Frame-C60") then
        local sqBg = tabBtn:CreateTexture(nil, "ARTWORK", nil, 1)
        sqBg:SetAtlas("spellbook-Tab-Frame-C60", true)
        sqBg:SetPoint("BOTTOM", tabBtn, "BOTTOM", 0, 1)
        tabBtn.squareBg = sqBg
    end
    if HasAtlas("spellbook-Tab-Frame-Glow-C60") then
        local sqActive = tabBtn:CreateTexture(nil, "ARTWORK", nil, 1)
        sqActive:SetAtlas("spellbook-Tab-Frame-Glow-C60", true)
        sqActive:SetPoint("BOTTOM", tabBtn, "BOTTOM", 0, 1)
        sqActive:Hide()
        tabBtn.squareBgActive = sqActive
    end
    if HasAtlas("spellbook-Tab-Frame-glow-gradient-C60") then
        local sqGlow = tabBtn:CreateTexture(nil, "ARTWORK", nil, 1)
        sqGlow:SetAtlas("spellbook-Tab-Frame-glow-gradient-C60", true)
        sqGlow:SetPoint("BOTTOM", tabBtn, "BOTTOM", 0, 0)
        sqGlow:Hide()
        tabBtn.squareBgActiveGlow = sqGlow
    end

    local badge = tabBtn:CreateFontString(nil, "OVERLAY")
    sfui.common.apply_font(badge, 10)
    badge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 2)
    badge:SetTextColor(COLORS.READY[1], COLORS.READY[2], COLORS.READY[3], 1.0)
    badge:Hide()
    tabBtn.badge = badge

    tabBtn:SetScript("OnClick", function()
        if IsInCombat() then
            if common and common.print then
                common.print("class trainer tab is unavailable during combat.")
            end
            return
        end
        if not S.isSpellBookTrainerTabActive then
            PlaySoundSafe(_G.SOUNDKIT and _G.SOUNDKIT.IG_SPELLBOOK_OPEN)
            SetSpellBookTrainerTabActive(true)
        end
    end)

    tabBtn:SetScript("OnEnter", function(self)
        local tip = common and common.get_tooltip and common.get_tooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_RIGHT", -12, -6)
        tip:ClearLines()
        tip:AddLine("class trainer", 1, 1, 1)
        if IsInCombat() then
            tip:AddLine("paused during combat.", 1.0, 0.4, 0.4, true)
        elseif summary.readyCount > 0 then
            tip:AddLine(string_format("%d %s ready to train now.",
                summary.readyCount, summary.readyCount == 1 and "spell" or "spells"), 0.3, 1.0, 0.3, true)
        elseif summary.nextLevel then
            tip:AddLine(string_format("next spells unlock at level %d.", summary.nextLevel), 0.8, 0.8, 0.8, true)
        else
            tip:AddLine("all class spells learned.", 0.8, 0.8, 0.8, true)
        end
        tip:Show()
    end)
    tabBtn:SetScript("OnLeave", function()
        if common and common.hide_tooltip then common.hide_tooltip() end
    end)

    S.sbTabBtn = tabBtn
    UpdateSpellBookTabVisual()
    return tabBtn
end

function trainerModule.UpdateValues()
    S.catalogDirty = true
    EnsureCatalogFresh()
    UpdateAllToggleVisuals()
    RefreshOpenTrainerViews()
end


I.UpdateSpellBookTabVisual     = UpdateSpellBookTabVisual
I.RenderSpellBookTrainerPage   = RenderSpellBookTrainerPage
I.SetSpellBookTrainerTabActive = SetSpellBookTrainerTabActive
I.CreateSpellBookTrainerPage   = CreateSpellBookTrainerPage
I.CreateSpellBookTrainerTab    = CreateSpellBookTrainerTab
I.RestoreMaskedNativeTabAlpha  = RestoreMaskedNativeTabAlpha
I.SyncActiveNativeTabMask      = SyncActiveNativeTabMask
