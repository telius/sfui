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

local I                            = trainerModule._internal
if not I then return end
local S                            = I.state
local COLORS                       = I.COLORS
local EMPTY_PALETTE                = I.EMPTY_PALETTE
local FILTER_KEYS                  = I.FILTER_KEYS
local BOOK_ICON                    = I.BOOK_ICON
local PANEL_WIDTH                  = I.PANEL_WIDTH
local PANEL_HEIGHT                 = I.PANEL_HEIGHT
local DEBOUNCE_KEY                 = I.DEBOUNCE_KEY
local MONEY_DEBOUNCE_KEY           = I.MONEY_DEBOUNCE_KEY
local DEBOUNCE_DELAY               = I.DEBOUNCE_DELAY
local TRAINER_SCAN_DEBOUNCE_KEY    = I.TRAINER_SCAN_DEBOUNCE_KEY
local TRAINER_SCAN_DELAY           = I.TRAINER_SCAN_DELAY
local scratch                      = I.scratch
local summary                      = I.summary
local IsInCombat                   = I.IsInCombat
local ScanOpenClassTrainer         = I.ScanOpenClassTrainer
local RebuildCatalog               = I.RebuildCatalog
local EnsureCatalogFresh           = I.EnsureCatalogFresh
local ResolveDesiredHost           = I.ResolveDesiredHost
local SavePosition                 = I.SavePosition
local RestorePosition              = I.RestorePosition
local GetVisibleClassicEraHost     = I.GetVisibleClassicEraHost
local IsForeverSpellBookVisible    = I.IsForeverSpellBookVisible
local UpdateAllToggleVisuals       = I.UpdateAllToggleVisuals
local SelectFilterMode             = I.SelectFilterMode
local CycleSpecFilter              = I.CycleSpecFilter
local RefreshOpenTrainerViews      = I.RefreshOpenTrainerViews
local UpdateSpellBookTabVisual     = I.UpdateSpellBookTabVisual
local RenderSpellBookTrainerPage   = I.RenderSpellBookTrainerPage
local SetSpellBookTrainerTabActive = I.SetSpellBookTrainerTabActive
local CreateSpellBookTrainerPage   = I.CreateSpellBookTrainerPage
local CreateSpellBookTrainerTab    = I.CreateSpellBookTrainerTab
local RestoreMaskedNativeTabAlpha  = I.RestoreMaskedNativeTabAlpha
local SyncActiveNativeTabMask      = I.SyncActiveNativeTabMask

-- ─────────────────────────────────────────────────────────────────────────────
--  Panel Construction & Theming
-- ─────────────────────────────────────────────────────────────────────────────

local function ApplyTheme(frame, palette)
    if not frame then return end
    palette = palette or (sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()) or EMPTY_PALETTE
    local dim = palette.dimTextColor or COLORS.DIM

    if frame.headerBar and sfui.theme and sfui.theme.ApplyHeaderStyle then
        sfui.theme.ApplyHeaderStyle(frame.headerBar, "class trainer")
    end
    if frame.subTitle and summary.readyCount == 0 then
        frame.subTitle:SetTextColor(dim[1], dim[2], dim[3], 1.0)
    end
    if frame.footerLeft then
        frame.footerLeft:SetTextColor(dim[1], dim[2], dim[3], 1.0)
    end
    if frame.closeBtn and sfui.theme and sfui.theme.ApplyCloseButtonStyle then
        sfui.theme.ApplyCloseButtonStyle(frame.closeBtn)
    end
    if frame.searchBox and sfui.theme and sfui.theme.ApplyInputStyle then
        sfui.theme.ApplyInputStyle(frame.searchBox)
    end
    if frame.content and sfui.theme and sfui.theme.ApplyContainerStyle then
        sfui.theme.ApplyContainerStyle(frame.content)
    end
    if frame.scrollFrame and frame.scrollFrame.ScrollBar and common and common.style_scrollbar then
        common.style_scrollbar(frame.scrollFrame.ScrollBar)
    end
    if sfui.theme and sfui.theme.ElevateWindowContents then
        sfui.theme.ElevateWindowContents(frame)
    end
    UpdateAllToggleVisuals()
    if frame:IsShown() then
        trainerModule.RenderView()
    end
end

function trainerModule.CreatePanel()
    if S.panelFrame then return S.panelFrame end

    S.panelFrame = CreateFrame("Frame", "SfuiTrainerPanel", UIParent, "BackdropTemplate")
    S.panelFrame:Hide()
    S.panelFrame:SetFrameStrata("HIGH")
    S.panelFrame:SetFrameLevel(25)
    S.panelFrame:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    S.panelFrame:SetClampedToScreen(true)
    S.panelFrame:SetMovable(true)
    S.panelFrame:EnableMouse(true)
    S.panelFrame:RegisterForDrag("LeftButton")

    S.panelFrame:SetScript("OnDragStart", function(self)
        if IsInCombat() then return end
        self:StartMoving()
    end)
    S.panelFrame:SetScript("OnDragStop", SavePosition)
    S.panelFrame:SetScript("OnHide", function(self)
        self:StopMovingOrSizing()
        UpdateAllToggleVisuals()
    end)

    -- Header Bar
    local headerBar
    if sfui.theme and sfui.theme.CreateWindowHeader then
        headerBar = sfui.theme.CreateWindowHeader(S.panelFrame, "class trainer", 210)
    else
        headerBar = CreateFrame("Frame", nil, S.panelFrame)
        headerBar:SetSize(210, 24)
        headerBar:SetPoint("TOP", S.panelFrame, "TOP", 0, -8)
    end
    S.panelFrame.headerBar = headerBar

    headerBar:EnableMouse(true)
    headerBar:RegisterForDrag("LeftButton")
    headerBar:SetScript("OnDragStart", function()
        if IsInCombat() then return end
        S.panelFrame:StartMoving()
    end)
    headerBar:SetScript("OnDragStop", function()
        SavePosition(S.panelFrame)
    end)
    headerBar:SetScript("OnMouseUp", function(_, button)
        if button ~= "RightButton" or not (IsShiftKeyDown and IsShiftKeyDown()) or IsInCombat() then return end
        if SfuiDB then
            if S.activeHostKind == "spells" then
                SfuiDB.spellsTrainerPanelPos = nil
            else
                SfuiDB.characterInfoPanelPos = nil
            end
        end
        RestorePosition(S.panelFrame)
        if common and common.print then
            common.print("class trainer panel position reset to default.")
        end
    end)
    headerBar:SetScript("OnEnter", function(self)
        local tip = common and common.get_tooltip and common.get_tooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_TOP")
        tip:ClearLines()
        tip:AddLine("class trainer", 1, 1, 1)
        tip:AddLine("shows ready and upcoming class spells and ranks.", 0.8, 0.8, 0.8, true)
        tip:AddLine("visit any class trainer once to cache exact copper prices.", 0.65, 0.65, 0.68, true)
        tip:AddLine("drag to move | shift+right-click to reset position", 0.7, 0.7, 0.7)
        tip:Show()
    end)
    headerBar:SetScript("OnLeave", function()
        if common and common.hide_tooltip then common.hide_tooltip() end
    end)

    -- Close Button
    local closeBtn = CreateFrame("Button", nil, S.panelFrame, "UIPanelCloseButton")
    S.panelFrame.closeBtn = closeBtn
    closeBtn:SetSize(22, 22)
    closeBtn:SetPoint("TOPRIGHT", S.panelFrame, "TOPRIGHT", -4, -4)
    closeBtn:SetFrameLevel((S.panelFrame:GetFrameLevel() or 25) + 20)
    closeBtn:SetScript("OnClick", function()
        if SfuiDB then
            if S.activeHostKind == "spells" then
                SfuiDB.showSpellBookTrainerPanel = false
            else
                SfuiDB.showTrainerInfoPanel = false
            end
            -- If both hosts happen to be open simultaneously, close cleanly rather than jumping
            if _G.CharacterFrame and _G.CharacterFrame:IsShown() and GetVisibleClassicEraHost() then
                SfuiDB.showTrainerInfoPanel = false
                SfuiDB.showSpellBookTrainerPanel = false
            end
        end
        S.activeHostKind = nil
        S.activeHostFrame = nil
        S.panelFrame:Hide()
        UpdateAllToggleVisuals()
    end)
    if sfui.theme and sfui.theme.ApplyCloseButtonStyle then
        sfui.theme.ApplyCloseButtonStyle(closeBtn)
    end

    -- Overlay Frame for Subtitle & Controls
    local overlay = CreateFrame("Frame", nil, S.panelFrame)
    overlay:SetAllPoints(S.panelFrame)
    overlay:SetFrameLevel((S.panelFrame:GetFrameLevel() or 25) + 4)
    overlay:EnableMouse(false)
    S.panelFrame.overlayFrame = overlay

    local subTitle = overlay:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    S.panelFrame.subTitle = subTitle
    subTitle:SetPoint("TOP", headerBar, "BOTTOM", 0, -2)
    subTitle:SetWidth(270)
    subTitle:SetWordWrap(false)
    subTitle:SetJustifyH("CENTER")

    -- Row 1: Filter Pills (ready / future / all)
    local filterRow = CreateFrame("Frame", nil, S.panelFrame)
    filterRow:SetPoint("TOPLEFT", S.panelFrame, "TOPLEFT", 8, -48)
    filterRow:SetPoint("TOPRIGHT", S.panelFrame, "TOPRIGHT", -8, -48)
    filterRow:SetHeight(20)
    filterRow:SetFrameLevel((S.panelFrame:GetFrameLevel() or 25) + 6)
    S.panelFrame.filterRow = filterRow
    S.panelFrame.filterButtons = {}

    local pillWidth = 88
    local prevPill = nil
    for _, key in ipairs(FILTER_KEYS) do
        local btn = CreateFrame("Button", nil, filterRow, "BackdropTemplate")
        btn:SetSize(pillWidth, 20)
        local fs = btn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
        fs:SetWordWrap(false)
        btn.fs = fs
        if btn.SetFontString then btn:SetFontString(fs) end

        if not prevPill then
            btn:SetPoint("LEFT", filterRow, "LEFT", 0, 0)
        else
            btn:SetPoint("LEFT", prevPill, "RIGHT", 5, 0)
        end
        prevPill = btn
        S.panelFrame.filterButtons[key] = btn

        btn:SetScript("OnClick", function()
            SelectFilterMode(key)
        end)
    end

    -- Row 2: Search Box + Spec Cycle Pill
    local searchRow = CreateFrame("Frame", nil, S.panelFrame)
    searchRow:SetPoint("TOPLEFT", filterRow, "BOTTOMLEFT", 0, -4)
    searchRow:SetPoint("TOPRIGHT", filterRow, "BOTTOMRIGHT", 0, -4)
    searchRow:SetHeight(20)
    searchRow:SetFrameLevel((S.panelFrame:GetFrameLevel() or 25) + 6)
    S.panelFrame.searchRow = searchRow

    local specBtn = CreateFrame("Button", nil, searchRow, "BackdropTemplate")
    specBtn:SetSize(84, 20)
    specBtn:SetPoint("RIGHT", searchRow, "RIGHT", 0, 0)
    specBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local specFs = specBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    specFs:SetPoint("CENTER", specBtn, "CENTER", 0, 0)
    specFs:SetWidth(76)
    specFs:SetWordWrap(false)
    specBtn.fs = specFs
    if specBtn.SetFontString then specBtn:SetFontString(specFs) end
    S.panelFrame.specButton = specBtn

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

    local sb = CreateFrame("EditBox", nil, searchRow, "BackdropTemplate")
    sb:SetHeight(20)
    sb:SetPoint("TOPLEFT", searchRow, "TOPLEFT", 0, 0)
    sb:SetPoint("BOTTOMRIGHT", specBtn, "BOTTOMLEFT", -5, 0)
    sb:SetAutoFocus(false)
    sb:SetFontObject("SfuiFontHighlightSmall")
    sb:SetTextInsets(6, 18, 0, 0)
    if sfui.theme and sfui.theme.ApplyInputStyle then
        sfui.theme.ApplyInputStyle(sb)
    elseif common and common.apply_flat_backdrop then
        common.apply_flat_backdrop(sb, { 0.06, 0.06, 0.08, 0.85 }, { 0.22, 0.22, 0.26, 0.8 })
    end
    S.panelFrame.searchBox = sb

    local placeholder = sb:CreateFontString(nil, "ARTWORK", "SfuiFontDisableSmall")
    placeholder:SetPoint("LEFT", sb, "LEFT", 6, 0)
    placeholder:SetText("search spells, trees...")

    local clearBtn = CreateFrame("Button", nil, sb)
    clearBtn:SetSize(14, 14)
    clearBtn:SetPoint("RIGHT", sb, "RIGHT", -3, 0)
    local clearFs = clearBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    clearFs:SetPoint("CENTER", clearBtn, "CENTER", 0, 0)
    clearFs:SetText("x")
    clearFs:SetTextColor(0.65, 0.65, 0.68, 1)
    clearBtn:Hide()
    clearBtn:SetScript("OnClick", function()
        sb:SetText("")
        sb:ClearFocus()
    end)

    sb:SetScript("OnTextChanged", function(self)
        local txt = (self:GetText() or ""):match("^%s*(.-)%s*$") or ""
        placeholder:SetShown(txt == "")
        clearBtn:SetShown(txt ~= "")
        if S.drawerSearchText ~= txt then
            S.drawerSearchText = txt
            if S.panelFrame.scrollFrame then
                S.panelFrame.scrollFrame:SetVerticalScroll(0)
            end
            if S.panelFrame:IsShown() then
                trainerModule.RenderView()
            end
        end
    end)
    sb:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    sb:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)

    -- Inset Scrollable Content Container
    local content = CreateFrame("Frame", nil, S.panelFrame, "BackdropTemplate")
    S.panelFrame.content = content
    content:SetPoint("TOPLEFT", searchRow, "BOTTOMLEFT", 0, -5)
    content:SetPoint("BOTTOMRIGHT", S.panelFrame, "BOTTOMRIGHT", -8, 22)
    content:SetFrameLevel((S.panelFrame:GetFrameLevel() or 25) + 2)
    if sfui.theme and sfui.theme.ApplyContainerStyle then
        sfui.theme.ApplyContainerStyle(content)
    end

    local emptyText = content:CreateFontString(nil, "OVERLAY", "SfuiFontDisableSmall")
    emptyText:SetPoint("CENTER", content, "CENTER", -6, 0)
    emptyText:SetJustifyH("CENTER")
    emptyText:Hide()
    S.panelFrame.emptyText = emptyText

    local sf = CreateFrame("ScrollFrame", "SfuiTrainerPanelScroll", content, "UIPanelScrollFrameTemplate")
    S.panelFrame.scrollFrame = sf
    sf:SetPoint("TOPLEFT", content, "TOPLEFT", 4, -4)
    sf:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -18, 4)
    sf:SetFrameLevel((content:GetFrameLevel() or 27) + 2)
    sf:EnableMouseWheel(true)
    if sf.ScrollBar and common and common.style_scrollbar then
        common.style_scrollbar(sf.ScrollBar)
    end

    local sc = CreateFrame("Frame", nil, sf)
    sc:SetWidth(244)
    sc:SetHeight(1)
    sc:SetFrameLevel((sf:GetFrameLevel() or 29) + 1)
    sf:SetScrollChild(sc)
    S.panelFrame.scrollChild = sc

    -- Footer Status Line
    local footerLeft = overlay:CreateFontString(nil, "OVERLAY", "SfuiFontDisableSmall")
    footerLeft:SetPoint("BOTTOMLEFT", S.panelFrame, "BOTTOMLEFT", 10, 6)
    footerLeft:SetJustifyH("LEFT")
    S.panelFrame.footerLeft = footerLeft

    local footerRight = overlay:CreateFontString(nil, "OVERLAY", "SfuiFontDisableSmall")
    footerRight:SetPoint("BOTTOMRIGHT", S.panelFrame, "BOTTOMRIGHT", -10, 6)
    footerRight:SetJustifyH("RIGHT")
    S.panelFrame.footerRight = footerRight

    -- Window Theme Registration
    if sfui.theme and sfui.theme.ApplyWindowStyle then
        sfui.theme.ApplyWindowStyle(S.panelFrame, { cornerBrackets = true })
    end
    if sfui.theme and sfui.theme.RegisterWindow then
        sfui.theme.RegisterWindow(S.panelFrame, ApplyTheme, { cornerBrackets = true })
    end

    S.panelFrame:SetScript("OnShow", function(self)
        if IsInCombat() then
            self:Hide()
            return
        end
        RestorePosition(self)
        if sfui.theme and sfui.theme.ElevateWindowContents then
            sfui.theme.ElevateWindowContents(self)
        end
        UpdateAllToggleVisuals()
        trainerModule.RenderView()
    end)

    S.panelFrame:Hide()
    return S.panelFrame
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Visibility & Mutual-Exclusion Orchestration
-- ─────────────────────────────────────────────────────────────────────────────

local function HidePanelOnly()
    S.activeHostKind = nil
    S.activeHostFrame = nil
    if S.panelFrame and S.panelFrame:IsShown() then
        S.panelFrame:Hide()
    end
    UpdateAllToggleVisuals()
end

local function IsAnyHostOrPanelShown()
    if S.panelFrame and S.panelFrame:IsShown() then return true end
    if S.sbPageFrame and S.sbPageFrame:IsShown() then return true end
    if _G.CharacterFrame and _G.CharacterFrame:IsShown() then return true end
    if IsForeverSpellBookVisible() then return true end
    if GetVisibleClassicEraHost() ~= nil then return true end
    return false
end

local function SyncVisibility()
    if IsInCombat() then
        HidePanelOnly()
        return
    end

    if IsAnyHostOrPanelShown() then
        EnsureCatalogFresh()
    end

    local kind, host = ResolveDesiredHost()
    if not kind or not host then
        HidePanelOnly()
        return
    end

    -- Enforce mutual exclusion on CharacterFrame
    if kind == "char" then
        if SfuiDB then SfuiDB.showCombatInfoPanel = false end
        if sfui.character and sfui.character.infopanel and sfui.character.infopanel.HidePanel then
            sfui.character.infopanel.HidePanel()
        end
    end

    if not S.panelFrame then
        trainerModule.CreatePanel()
    end

    local hostChanged = (S.activeHostKind ~= kind) or (S.activeHostFrame ~= host)
    S.activeHostKind = kind
    S.activeHostFrame = host

    if S.panelFrame:IsShown() then
        if hostChanged then
            RestorePosition(S.panelFrame)
        end
        UpdateAllToggleVisuals()
        trainerModule.RenderView()
    else
        S.panelFrame:Show()
    end
end
trainerModule.SyncVisibility = SyncVisibility

--- Called by frames/character/infopanel.lua when SfuiCharacterInfoPanel is toggled ON.
function trainerModule.OnCombatPanelShown()
    if SfuiDB then
        SfuiDB.showTrainerInfoPanel = false
    end
    if S.activeHostKind == "char" then
        S.preferredHost = "spells"
        SyncVisibility()
    else
        UpdateAllToggleVisuals()
    end
end

--- Called by frames/character/infopanel_classic.lua when EngravingFrame toggles on Classic Era.
function trainerModule.OnEngravingToggle()
    if S.panelFrame and S.panelFrame:IsShown() and S.activeHostKind == "char" then
        RestorePosition(S.panelFrame)
    end
end

local function DoRefresh()
    if IsInCombat() or not IsAnyHostOrPanelShown() then return end
    trainerModule.UpdateValues()
end

local function RequestRefresh()
    S.catalogDirty = true
    if IsInCombat() or not IsAnyHostOrPanelShown() then return end
    if common and common.debounce then
        common.debounce(DEBOUNCE_KEY, DEBOUNCE_DELAY, DoRefresh)
    else
        DoRefresh()
    end
end
trainerModule.RequestRefresh = RequestRefresh

local function IsAnyTrainerSurfaceShown()
    return (S.panelFrame and S.panelFrame:IsShown()) or (S.sbPageFrame and S.sbPageFrame:IsShown()) or false
end

local function DoMoneyRefresh()
    if IsInCombat() or not IsAnyTrainerSurfaceShown() then return end
    RefreshOpenTrainerViews()
end

local function OnPlayerMoney()
    if IsInCombat() or not IsAnyTrainerSurfaceShown() then return end
    if common and common.debounce then
        common.debounce(MONEY_DEBOUNCE_KEY, DEBOUNCE_DELAY, DoMoneyRefresh)
    else
        DoMoneyRefresh()
    end
end

local function OnSpellTextUpdate(event, spellID, success)
    if not spellID or issecretvalue(spellID) or not scratch.requestedSpellLoads[spellID] then
        return
    end
    if event == "SPELL_DATA_LOAD_RESULT" and success == false then
        return
    end
    RequestRefresh()
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Header Toggle Buttons (CharacterFrame & Spellbook / Talents)
-- ─────────────────────────────────────────────────────────────────────────────

local function CreateSquareHeaderButton(name, parent, tooltipContext)
    local btn = CreateFrame("Button", name, parent, "BackdropTemplate")
    btn:SetSize(16, 16)
    btn:SetHitRectInsets(-2, -2, -2, -2)
    btn:SetNormalTexture(BOOK_ICON)
    btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    if btn:GetNormalTexture() then
        common.set_square_icon_coords(btn:GetNormalTexture())
    end

    local mult = sfui.pixelScale or 1
    btn:SetBackdrop({
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = mult,
        insets = { left = 0, right = 0, top = 0, bottom = 0 },
    })
    btn:SetBackdropBorderColor(0, 0, 0, 1)

    local badge = btn:CreateFontString(nil, "OVERLAY")
    sfui.common.apply_font(badge, 9)
    badge:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 1, -1)
    badge:SetTextColor(COLORS.READY[1], COLORS.READY[2], COLORS.READY[3], 1.0)
    badge:Hide()
    btn.badge = badge

    btn:SetScript("OnEnter", function(self)
        local tip = common and common.get_tooltip and common.get_tooltip()
        if not tip then return end
        tip:SetOwner(self, "ANCHOR_RIGHT")
        tip:ClearLines()
        tip:AddLine("class trainer", 1, 1, 1)
        if IsInCombat() then
            tip:AddLine("class trainer panel is paused during combat.", 1.0, 0.4, 0.4, true)
        else
            if summary.readyCount > 0 then
                tip:AddLine(string_format("%d %s ready to train now.",
                    summary.readyCount, summary.readyCount == 1 and "spell" or "spells"), 0.3, 1.0, 0.3, true)
            elseif summary.nextLevel then
                tip:AddLine(string_format("next spells unlock at level %d.", summary.nextLevel), 0.8, 0.8, 0.8, true)
            end
            tip:AddLine(tooltipContext, 0.8, 0.8, 0.8, true)
            tip:AddLine("drag to move | shift+right-click to reset.", 0.65, 0.65, 0.65, true)
        end
        tip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if common and common.hide_tooltip then common.hide_tooltip() end
    end)

    return btn
end

local function AlignCharHeaderButtons()
    if sfui.character and sfui.character.AlignHeaderButtons then
        sfui.character.AlignHeaderButtons()
    end
end

function trainerModule.CreateCharacterToggleButton()
    if S.charToggleBtn then return S.charToggleBtn end
    local charFrame = _G.CharacterFrame
    if not charFrame then return nil end

    S.charToggleBtn = CreateSquareHeaderButton(
        "SfuiTrainerToggleBtn",
        charFrame,
        "click to swap with combat telemetry panel."
    )

    local closeBtn = _G.CharacterFrameCloseButton
    if closeBtn and closeBtn.GetFrameLevel then
        S.charToggleBtn:SetFrameLevel((closeBtn:GetFrameLevel() or 500) + 5)
    end

    S.charToggleBtn:SetScript("OnClick", function()
        if IsInCombat() then
            HidePanelOnly()
            if common and common.print then
                common.print("class trainer panel is unavailable during combat.")
            end
            return
        end
        SfuiDB = SfuiDB or {}
        if S.panelFrame and S.panelFrame:IsShown() and S.activeHostKind == "char" then
            SfuiDB.showTrainerInfoPanel = false
            if GetVisibleClassicEraHost() then
                SfuiDB.showSpellBookTrainerPanel = false
            end
            HidePanelOnly()
        else
            S.preferredHost = "char"
            SfuiDB.showTrainerInfoPanel = true
            SfuiDB.showCombatInfoPanel = false
            if sfui.character and sfui.character.infopanel and sfui.character.infopanel.HidePanel then
                sfui.character.infopanel.HidePanel()
            end
            SyncVisibility()
        end
    end)

    S.charToggleBtn:HookScript("OnShow", AlignCharHeaderButtons)
    S.charToggleBtn:HookScript("OnHide", AlignCharHeaderButtons)

    if sfui.character and sfui.character.HookHeaderButtons then
        sfui.character.HookHeaderButtons()
        sfui.character.AlignHeaderButtons()
    end

    return S.charToggleBtn
end

local function ToggleSpellsHostPanel(hostFrame)
    if IsInCombat() then
        HidePanelOnly()
        if common and common.print then
            common.print("class trainer panel is unavailable during combat.")
        end
        return
    end
    SfuiDB = SfuiDB or {}
    if S.panelFrame and S.panelFrame:IsShown() and S.activeHostKind == "spells" and S.activeHostFrame == hostFrame then
        SfuiDB.showSpellBookTrainerPanel = false
        if _G.CharacterFrame and _G.CharacterFrame:IsShown() then
            SfuiDB.showTrainerInfoPanel = false
        end
        HidePanelOnly()
    else
        S.preferredHost = "spells"
        SfuiDB.showSpellBookTrainerPanel = true
        SyncVisibility()
    end
end

local function HookPlayerSpellsFrame()
    if S.playerSpellsHooked then return end
    local psf = _G.PlayerSpellsFrame
    local sbf = psf and psf.SpellBookFrame
    if not psf or not sbf then return end
    S.playerSpellsHooked = true

    CreateSpellBookTrainerPage(sbf)
    CreateSpellBookTrainerTab(sbf)

    local function RefreshSpellBookLayout()
        UpdateSpellBookTabVisual()
        if S.isSpellBookTrainerTabActive and S.sbPageFrame and S.sbPageFrame:IsShown() then
            RenderSpellBookTrainerPage()
        end
    end

    sbf:HookScript("OnShow", function()
        EnsureCatalogFresh()
        UpdateSpellBookTabVisual()

        local inspecting = psf.IsInspecting and psf:IsInspecting()
        if S.isSpellBookTrainerTabActive and not IsInCombat() and not inspecting then
            if S.sbPageFrame then
                S.sbPageFrame:Show()
                RenderSpellBookTrainerPage()
            end
        elseif S.sbPageFrame then
            RestoreMaskedNativeTabAlpha()
            S.sbPageFrame:Hide()
        end

        if C_Timer and C_Timer.After then
            C_Timer.After(0, function()
                UpdateSpellBookTabVisual()
                if S.isSpellBookTrainerTabActive and S.sbPageFrame and S.sbPageFrame:IsShown() then
                    SyncActiveNativeTabMask()
                end
            end)
        end
    end)

    sbf:HookScript("OnHide", function()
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
    end)

    if sbf.CategoryTabSystem then
        if sbf.CategoryTabSystem.SetTab then
            hooksecurefunc(sbf.CategoryTabSystem, "SetTab", function(_, _, isUserAction)
                if isUserAction and S.isSpellBookTrainerTabActive then
                    SetSpellBookTrainerTabActive(false)
                end
            end)
        end
        if sbf.CategoryTabSystem.SetTabVisuallySelected then
            hooksecurefunc(sbf.CategoryTabSystem, "SetTabVisuallySelected", function()
                if S.isSpellBookTrainerTabActive and S.sbPageFrame and S.sbPageFrame:IsShown() then
                    SyncActiveNativeTabMask()
                end
            end)
        end
    end

    if sbf.SetTab then
        hooksecurefunc(sbf, "SetTab", function(_, tabID)
            if not S.isSpellBookTrainerTabActive then return end
            if tabID == nil then
                SetSpellBookTrainerTabActive(false)
            elseif not sbf.isUpdatingAllSpellData and S.maskedNativeTabID and tabID ~= S.maskedNativeTabID then
                SetSpellBookTrainerTabActive(false)
            elseif S.sbPageFrame and S.sbPageFrame:IsShown() then
                SyncActiveNativeTabMask()
            end
        end)
    end

    if sbf.GoToSpellForGlyph then
        hooksecurefunc(sbf, "GoToSpellForGlyph", function()
            if S.isSpellBookTrainerTabActive then
                SetSpellBookTrainerTabActive(false)
            end
        end)
    end

    if sbf.SetMinimized then
        hooksecurefunc(sbf, "SetMinimized", RefreshSpellBookLayout)
    end
    if psf.UpdateSize then
        hooksecurefunc(psf, "UpdateSize", RefreshSpellBookLayout)
    end
    if psf.SetTab then
        hooksecurefunc(psf, "SetTab", UpdateSpellBookTabVisual)
    end
    psf:HookScript("OnShow", UpdateSpellBookTabVisual)

    if sbf:IsShown() then
        EnsureCatalogFresh()
        UpdateSpellBookTabVisual()
    end
end

local function HookClassicEraSpellFrames()
    if _G.PlayerSpellsFrame then return end

    local sbf = _G.SpellBookFrame
    if sbf and not S.eraSpellBookHooked then
        S.eraSpellBookHooked = true
        S.eraSpellBookBtn = CreateSquareHeaderButton(
            "SfuiEraSpellBookTrainerBtn",
            sbf,
            "click to toggle class trainer panel."
        )
        local closeBtn = _G.SpellBookCloseButton
        if closeBtn then
            if closeBtn.GetFrameLevel then
                S.eraSpellBookBtn:SetFrameLevel((closeBtn:GetFrameLevel() or 500) + 5)
            end
            S.eraSpellBookBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
        else
            S.eraSpellBookBtn:SetPoint("TOPRIGHT", sbf, "TOPRIGHT", -64, -18)
        end
        S.eraSpellBookBtn:SetScript("OnClick", function()
            ToggleSpellsHostPanel(sbf)
        end)
        sbf:HookScript("OnShow", function()
            if not IsInCombat() and SfuiDB and SfuiDB.showSpellBookTrainerPanel then
                S.preferredHost = "spells"
            end
            SyncVisibility()
        end)
        sbf:HookScript("OnHide", SyncVisibility)
        UpdateAllToggleVisuals()
    end

    local ptf = _G.PlayerTalentFrame
    if ptf and not S.eraTalentHooked then
        S.eraTalentHooked = true
        S.eraTalentBtn = CreateSquareHeaderButton(
            "SfuiEraTalentTrainerBtn",
            ptf,
            "click to toggle class trainer panel."
        )
        local closeBtn = _G.PlayerTalentFrameCloseButton
        if closeBtn then
            if closeBtn.GetFrameLevel then
                S.eraTalentBtn:SetFrameLevel((closeBtn:GetFrameLevel() or 500) + 5)
            end
            S.eraTalentBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
        else
            S.eraTalentBtn:SetPoint("TOPRIGHT", ptf, "TOPRIGHT", -64, -18)
        end
        S.eraTalentBtn:SetScript("OnClick", function()
            ToggleSpellsHostPanel(ptf)
        end)
        ptf:HookScript("OnShow", function()
            if not IsInCombat() and SfuiDB and SfuiDB.showSpellBookTrainerPanel then
                S.preferredHost = "spells"
            end
            SyncVisibility()
        end)
        ptf:HookScript("OnHide", SyncVisibility)
        UpdateAllToggleVisuals()
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Initialization & Event Wiring
-- ─────────────────────────────────────────────────────────────────────────────

local REFRESH_EVENTS = {
    "SPELLS_CHANGED",
    "LEARNED_SPELL_IN_SKILL_LINE",
    "PLAYER_LEVEL_UP",
    "CHARACTER_POINTS_CHANGED",
}

local function OnCombatStart()
    S.inCombat = true
    if S.isSpellBookTrainerTabActive and SetSpellBookTrainerTabActive then
        SetSpellBookTrainerTabActive(false)
    end
    HidePanelOnly()
end

local function OnCombatEnd()
    S.inCombat = false
    SyncVisibility()
end

local function QueueTrainerScan()
    if IsInCombat() then return end
    if common and common.debounce then
        common.debounce(TRAINER_SCAN_DEBOUNCE_KEY, TRAINER_SCAN_DELAY, ScanOpenClassTrainer)
    else
        ScanOpenClassTrainer()
    end
end

local function Initialize()
    if trainerModule.initialized then return end
    trainerModule.initialized = true

    if SfuiDB and SfuiDB.trainerPanelFilter then
        local saved = SfuiDB.trainerPanelFilter
        if saved == "ready" or saved == "upcoming" or saved == "all" then
            S.filterMode = saved
        end
    end

    trainerModule.CreatePanel()
    trainerModule.CreateCharacterToggleButton()
    HookPlayerSpellsFrame()
    HookClassicEraSpellFrames()

    local charFrame = _G.CharacterFrame
    if charFrame then
        hooksecurefunc(charFrame, "Show", function()
            AlignCharHeaderButtons()
            if not IsInCombat() and SfuiDB and SfuiDB.showTrainerInfoPanel then
                S.preferredHost = "char"
            end
            SyncVisibility()
        end)
        hooksecurefunc(charFrame, "Hide", function()
            SyncVisibility()
        end)
    end

    local events = sfui.events
    if events then
        events.RegisterEvent("PLAYER_REGEN_DISABLED", OnCombatStart)
        events.RegisterEvent("PLAYER_REGEN_ENABLED", OnCombatEnd)
        events.RegisterEvent("TRAINER_SHOW", QueueTrainerScan)
        events.RegisterEvent("TRAINER_UPDATE", QueueTrainerScan)
        events.RegisterEvent("TRAINER_SERVICE_INFO_NAME_UPDATE", QueueTrainerScan)
        events.RegisterEvent("PLAYER_MONEY", OnPlayerMoney)
        events.RegisterEvent("SPELL_TEXT_UPDATE", OnSpellTextUpdate)
        events.RegisterEvent("SPELL_DATA_LOAD_RESULT", OnSpellTextUpdate)
        events.RegisterEvent("ADDON_LOADED", function(_, loadedAddon)
            if loadedAddon == "Blizzard_PlayerSpells" then
                HookPlayerSpellsFrame()
            elseif loadedAddon == "Blizzard_TalentUI" then
                HookClassicEraSpellFrames()
            end
        end)
        for i = 1, #REFRESH_EVENTS do
            events.RegisterEvent(REFRESH_EVENTS[i], RequestRefresh)
        end
        events.RegisterMessage("SFUI_SPEC_CHANGED", RequestRefresh)
    end

    RebuildCatalog()
    UpdateAllToggleVisuals()
    SyncVisibility()
end

if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_LOGIN", Initialize)
end
