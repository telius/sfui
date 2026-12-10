local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
local GameTooltip = sfui.common.get_tooltip() -- private addon tooltip (methods.md §3.7.2)
sfui.dungeonjournal = sfui.dungeonjournal or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui_camelot_ui/dungeonjournal/dungeonjournal.lua
--  Classic Forever / Camelot Dungeon Journal — Load-on-Demand main window UI.
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then
    return
end

local dj                        = sfui.dungeonjournal
local state                     = dj._state
local DJ_DB                     = dj.GetDB
local GetCharHidden             = dj.GetCharHidden
local PersistCharOption         = dj._PersistCharOption
local FindDungeon               = dj.FindDungeon
local GetCurrentDungeon         = dj.GetCurrentDungeon
local GetCurrentInstanceDungeon = dj.GetCurrentInstanceDungeon

-- ─── Constants ────────────────────────────────────────────────────────────────
local FRAME_W                   = 860
local FRAME_H                   = 600
local SIDEBAR_W                 = 200
local HEADER_H                  = 46
local TAB_H                     = 28

-- ─── Locals ───────────────────────────────────────────────────────────────────
local _G                        = _G
local CreateFrame               = _G.CreateFrame
local UIParent                  = _G.UIParent
local GetTime                   = _G.GetTime
local InCombatLockdown          = _G.InCombatLockdown
local pairs, ipairs             = _G.pairs, _G.ipairs
local set_square_icon_coords    = sfui.widgets.set_square_icon_coords
local type, tostring            = _G.type, _G.tostring
local math_floor, math_max      = math.floor, math.max
local string_format             = string.format

local common                    = sfui.common
local theme                     = sfui.theme

local frame                     = nil
local sidebarFrame              = nil
local mapPanel                  = nil
local bossPanel                 = nil
local questPanel                = nil
local externalPanels            = {}
local externalMounted           = {}
local externalThemeDirty        = {}
local bossesInitialized         = false
local questsInitialized         = false
local initPayload               = nil
local journalThemeDirty         = false

local EXTERNAL_TAB_ORDER        = { "upgrades", "sets", "recipes", "radar", "fishing", "rares" }
local EXTERNAL_TAB_DEFS         = {
    upgrades = {
        label      = "upgrades",
        btnField   = "upgradesTabBtn",
        panelField = "upgradesPanel",
        getModule  = function() return sfui.upgrades end,
        onRebuild  = function(mod)
            if mod.MarkDirty then mod.MarkDirty() end
        end,
    },
    sets = {
        label      = "sets",
        btnField   = "setsTabBtn",
        panelField = "setsPanel",
        getModule  = function() return sfui.sets end,
        onRebuild  = function(mod)
            if mod.OnPanelShown then mod.OnPanelShown() end
        end,
    },
    recipes = {
        label      = "recipes",
        btnField   = "recipesTabBtn",
        panelField = "recipesPanel",
        getModule  = function() return sfui.recipes and sfui.recipes.browser end,
        onRebuild  = function(mod)
            if mod.OnPanelShown then mod.OnPanelShown() end
        end,
    },
    radar = {
        label      = "craft radar",
        btnField   = "radarTabBtn",
        panelField = "radarPanel",
        getModule  = function() return sfui.crafting and sfui.crafting.radar end,
        onRebuild  = function(mod)
            if mod.OnPanelShown then mod.OnPanelShown() end
        end,
    },
    fishing = {
        label      = "fishing",
        btnField   = "fishingTabBtn",
        panelField = "fishingPanel",
        getModule  = function() return sfui.fishing and sfui.fishing.atlas end,
        onRebuild  = function(mod)
            if mod.Update then mod.Update() end
        end,
    },
    rares = {
        label      = "rares",
        btnField   = "raresTabBtn",
        panelField = "raresPanel",
        getModule  = function() return sfui.rares and sfui.rares.browser end,
        onRebuild  = function(mod)
            if mod.OnPanelShown then mod.OnPanelShown() end
        end,
    },
}

local function HasExternalTab(tabKey)
    local def = EXTERNAL_TAB_DEFS[tabKey]
    if not def then return false end
    local mod = def.getModule()
    return mod ~= nil and type(mod.MountPanel) == "function"
end

local function IsExternalTab(tabKey)
    local key = tabKey or state.selectedTab
    return EXTERNAL_TAB_DEFS[key] ~= nil and HasExternalTab(key)
end

local function IsValidTab(tabKey)
    return tabKey == "dungeons" or tabKey == "raids" or IsExternalTab(tabKey)
end

-- ─── Centralized Hidden Manager Frame ─────────────────────────────────────────
local hiddenManagerFrame = nil

local function OpenHiddenManager()
    if not hiddenManagerFrame then
        local dlg = CreateFrame("Frame", "SFUI_DJ_HiddenManager", frame or UIParent, "BackdropTemplate")
        hiddenManagerFrame = dlg
        dlg:SetFrameStrata("DIALOG")
        dlg:SetFrameLevel((frame and frame:GetFrameLevel() or 50) + 30)
        dlg:SetSize(360, 420)
        if frame then
            dlg:SetPoint("CENTER", frame, "CENTER", 0, 0)
        else
            dlg:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        end
        dlg:SetMovable(true)
        dlg:EnableMouse(true)
        dlg:RegisterForDrag("LeftButton")
        dlg:SetScript("OnDragStart", dlg.StartMoving)
        dlg:SetScript("OnDragStop", dlg.StopMovingOrSizing)

        common.apply_flat_backdrop(dlg, { 0.06, 0.06, 0.08, 0.98 }, { 1, 0.78, 0.2, 0.8 })

        local title = dlg:CreateFontString(nil, "OVERLAY", "SfuiFontNormal")
        title:SetPoint("TOPLEFT", dlg, "TOPLEFT", 14, -12)
        title:SetText("hidden dungeons & pins")
        title:SetTextColor(1, 0.82, 0, 1)

        local closeBtn = CreateFrame("Button", nil, dlg, "UIPanelCloseButton")
        closeBtn:SetPoint("TOPRIGHT", dlg, "TOPRIGHT", -4, -4)
        closeBtn:SetScript("OnClick", function() dlg:Hide() end)

        local sub = dlg:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
        sub:SetText("manage hidden dungeons, entrance pins, and quest pins.")
        sub:SetTextColor(0.65, 0.65, 0.65, 1)

        local scroll = CreateFrame("ScrollFrame", nil, dlg, "UIPanelScrollFrameTemplate")
        dlg.scroll = scroll
        scroll:SetPoint("TOPLEFT", dlg, "TOPLEFT", 12, -48)
        scroll:SetPoint("BOTTOMRIGHT", dlg, "BOTTOMRIGHT", -30, 44)

        local content = CreateFrame("Frame", nil, scroll)
        content:SetSize(318, 1)
        scroll:SetScrollChild(content)
        dlg.content = content

        dlg.rows = {}

        local restoreBtn = CreateFrame("Button", nil, dlg, "BackdropTemplate")
        dlg.restoreBtn = restoreBtn
        restoreBtn:SetSize(130, 24)
        restoreBtn:SetPoint("BOTTOMLEFT", dlg, "BOTTOMLEFT", 12, 10)
        common.apply_flat_backdrop(restoreBtn, { 0.12, 0.12, 0.16, 0.95 }, { 0.24, 0.24, 0.28, 1 })
        local rText = restoreBtn:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
        rText:SetPoint("CENTER")
        rText:SetText("restore all")
        rText:SetTextColor(0.4, 1.0, 0.4, 1)
        restoreBtn:SetScript("OnClick", function()
            dj.RestoreAllHidden()
            dlg.Refresh()
        end)

        local bClose = CreateFrame("Button", nil, dlg, "BackdropTemplate")
        bClose:SetSize(80, 24)
        bClose:SetPoint("BOTTOMRIGHT", dlg, "BOTTOMRIGHT", -12, 10)
        common.apply_flat_backdrop(bClose, { 0.12, 0.12, 0.16, 0.95 }, { 0.24, 0.24, 0.28, 1 })
        local cText = bClose:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        cText:SetPoint("CENTER")
        cText:SetText("close")
        bClose:SetScript("OnClick", function() dlg:Hide() end)

        local emptyMsg = dlg:CreateFontString(nil, "OVERLAY", "SfuiFontDisableSmall")
        dlg.emptyMsg = emptyMsg
        emptyMsg:SetPoint("CENTER", scroll, "CENTER", 0, 0)
        emptyMsg:SetText("no dungeons or pins are currently hidden.")

        local function RefreshDialog()
            local charData = GetCharHidden()
            for _, r in ipairs(dlg.rows) do r:Hide() end

            local y = 0
            local rowIndex = 0

            local function AddHeader(text)
                rowIndex = rowIndex + 1
                local row = dlg.rows[rowIndex]
                if not row then
                    row = CreateFrame("Frame", nil, content)
                    row:SetSize(318, 20)
                    local fs = row:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
                    row.label = fs
                    fs:SetPoint("LEFT", row, "LEFT", 4, 0)
                    dlg.rows[rowIndex] = row
                end
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
                row.label:SetText(text)
                row.label:SetTextColor(1, 0.82, 0, 1)
                if row.actionBtn then row.actionBtn:Hide() end
                row:Show()
                y = y + 22
            end

            local function AddItemRow(labelText, subText, onUnhide)
                rowIndex = rowIndex + 1
                local row = dlg.rows[rowIndex]
                if not row then
                    row = CreateFrame("Frame", nil, content, "BackdropTemplate")
                    row:SetSize(318, 24)
                    common.apply_flat_backdrop(row, { 0.08, 0.08, 0.10, 0.6 }, { 0.2, 0.2, 0.24, 0.6 })

                    local fs = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
                    row.label = fs
                    fs:SetPoint("LEFT", row, "LEFT", 6, 0)
                    fs:SetPoint("RIGHT", row, "RIGHT", -74, 0)
                    fs:SetJustifyH("LEFT")

                    local btn = CreateFrame("Button", nil, row, "BackdropTemplate")
                    row.actionBtn = btn
                    btn:SetSize(66, 18)
                    btn:SetPoint("RIGHT", row, "RIGHT", -4, 0)
                    common.apply_flat_backdrop(btn, { 0.14, 0.14, 0.18, 0.95 }, { 0.3, 0.3, 0.35, 1 })
                    local bt = btn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
                    btn.text = bt
                    bt:SetPoint("CENTER")
                    bt:SetText("unhide")
                    bt:SetTextColor(0.4, 1.0, 0.4, 1)

                    local hi = btn:CreateTexture(nil, "HIGHLIGHT")
                    hi:SetAllPoints()
                    hi:SetColorTexture(1, 1, 1, 0.15)

                    dlg.rows[rowIndex] = row
                end

                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
                local fullText = labelText
                if subText and subText ~= "" then
                    fullText = fullText .. "  |cff777777(" .. subText .. ")|r"
                end
                row.label:SetText(fullText)
                row.label:SetTextColor(0.9, 0.9, 0.9, 1)

                row.actionBtn:Show()
                row.actionBtn:SetScript("OnClick", function()
                    if onUnhide then onUnhide() end
                    RefreshDialog()
                end)

                row:Show()
                y = y + 26
            end

            local hasDungeons = false
            for dID in pairs(charData.hiddenDungeons or {}) do
                if not hasDungeons then
                    AddHeader("hidden dungeons (journal & pins):")
                    hasDungeons = true
                end
                local d = FindDungeon(dID)
                local dName = d and d.name or dID
                local dLvl = d and d.level or ""
                AddItemRow(dName, dLvl, function()
                    dj.SetDungeonHidden(dID, false)
                end)
            end

            local hasPins = false
            for dID in pairs(charData.hiddenPins or {}) do
                if not hasPins then
                    if y > 0 then y = y + 6 end
                    AddHeader("hidden map pins (dungeon visible):")
                    hasPins = true
                end
                local d = FindDungeon(dID)
                local dName = d and d.name or dID
                AddItemRow(dName, "pins only", function()
                    dj.SetDungeonPinsHidden(dID, false)
                end)
            end

            local hasQuestPins = false
            for qID in pairs(charData.hiddenQuestPins or {}) do
                if not hasQuestPins then
                    if y > 0 then y = y + 6 end
                    AddHeader("hidden quest pins:")
                    hasQuestPins = true
                end
                local qName = "quest #" .. tostring(qID)
                local cData = sfui.dj_camelot or (sfui.data and sfui.data.dj_camelot)
                if cData and cData.GetQuestDungeon then
                    local qData = cData.GetQuestDungeon(qID)
                    if qData and qData.quest and qData.quest.name then
                        qName = qData.quest.name
                    end
                elseif cData then
                    for _, d in ipairs(cData.dungeons or {}) do
                        for _, q in ipairs(d.quests or {}) do
                            if q.id == qID or (q.chain and q.chainStart and q.chainStart.id == qID) then
                                qName = q.name
                                break
                            end
                            if q.chain then
                                for _, step in ipairs(q.chain) do
                                    if step.id == qID then
                                        qName = step.name
                                        break
                                    end
                                end
                            end
                        end
                    end
                end
                AddItemRow(qName, "quest pin", function()
                    dj.SetQuestPinHidden(qID, false)
                end)
            end

            content:SetHeight(math_max(1, y))
            local total = (hasDungeons or hasPins or hasQuestPins) and y > 0
            if total then
                dlg.emptyMsg:Hide()
                dlg.restoreBtn:Enable()
                dlg.restoreBtn:SetAlpha(1.0)
            else
                dlg.emptyMsg:Show()
                dlg.restoreBtn:Disable()
                dlg.restoreBtn:SetAlpha(0.4)
            end
        end

        dlg.Refresh = RefreshDialog
        dlg:SetScript("OnShow", RefreshDialog)
    end

    hiddenManagerFrame.Refresh()
    hiddenManagerFrame:Show()
end
dj.OpenHiddenManager = OpenHiddenManager

local function SetTabButtonTextColor(btn, color)
    if not btn or not color then return end
    local fs = btn.fs or (btn.GetFontString and btn:GetFontString())
    if fs and fs.SetTextColor then
        fs:SetTextColor(color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1)
    end
end

local function HasDungeonMap(dungeon)
    local d = dungeon or GetCurrentDungeon()
    return (d and sfui.dj_map and sfui.dj_map.HasMap and sfui.dj_map.HasMap(d)) == true
end

local function GetEffectiveMode()
    if state.selectedMode == "map" and not HasDungeonMap() then
        return "bosses"
    end
    return state.selectedMode
end

local function RefreshMapView(forcedFloor)
    if not mapPanel or not mapPanel:IsShown() then return end
    if sfui.dj_map and sfui.dj_map.Render then
        sfui.dj_map.Render(frame, GetCurrentDungeon(), forcedFloor)
    end
end

local EnsureExternalTabButtons
local EnsureExternalPanelMounted
local EnsureBossesInitialized
local EnsureQuestsInitialized

local function UpdateTabHighlights()
    if not frame then return end
    local effMode = GetEffectiveMode()
    local hasMap  = HasDungeonMap()
    if frame.mapTab then
        frame.mapTab:SetAlpha(hasMap and 1.0 or 0.35)
        if hasMap then
            frame.mapTab:Enable()
        else
            frame.mapTab:Disable()
        end
    end
    if theme.ApplyTabStyle then
        theme.ApplyTabStyle(frame.dungeonTabBtn, state.selectedTab == "dungeons")
        theme.ApplyTabStyle(frame.raidTabBtn, state.selectedTab == "raids")
        for _, key in ipairs(EXTERNAL_TAB_ORDER) do
            local btn = frame[EXTERNAL_TAB_DEFS[key].btnField]
            if btn then
                theme.ApplyTabStyle(btn, state.selectedTab == key)
            end
        end
        if frame.mapTab then
            theme.ApplyTabStyle(frame.mapTab, effMode == "map")
        end
        theme.ApplyTabStyle(frame.bossesTab, effMode == "bosses")
        theme.ApplyTabStyle(frame.questsTab, effMode == "quests")
    else
        local pal    = theme.GetPalette()
        local accent = pal and pal.accentColor or { 1, 0.78, 0.2, 1 }
        local dim    = pal and pal.tabNormal or { 0.6, 0.6, 0.6, 1 }

        if frame.dungeonTabBtn then
            local da = (state.selectedTab == "dungeons") and accent or dim
            SetTabButtonTextColor(frame.dungeonTabBtn, da)
        end
        if frame.raidTabBtn then
            local ra = (state.selectedTab == "raids") and accent or dim
            SetTabButtonTextColor(frame.raidTabBtn, ra)
        end
        for _, key in ipairs(EXTERNAL_TAB_ORDER) do
            local btn = frame[EXTERNAL_TAB_DEFS[key].btnField]
            if btn then
                local ea = (state.selectedTab == key) and accent or dim
                SetTabButtonTextColor(btn, ea)
            end
        end
        if frame.mapTab then
            local ma = (effMode == "map") and accent or dim
            SetTabButtonTextColor(frame.mapTab, ma)
        end
        if frame.bossesTab then
            local ba = (effMode == "bosses") and accent or dim
            SetTabButtonTextColor(frame.bossesTab, ba)
        end
        if frame.questsTab then
            local qa = (effMode == "quests") and accent or dim
            SetTabButtonTextColor(frame.questsTab, qa)
        end
    end
end

local function SyncActivePanel(forcedFloor)
    if not frame then return end
    local onExternal = IsExternalTab()

    if sidebarFrame then sidebarFrame:SetShown(not onExternal) end
    if frame.contentArea then frame.contentArea:SetShown(not onExternal) end
    if frame.mapTab then frame.mapTab:SetShown(not onExternal) end
    if frame.bossesTab then frame.bossesTab:SetShown(not onExternal) end
    if frame.questsTab then frame.questsTab:SetShown(not onExternal) end
    if frame.showMapBtn then frame.showMapBtn:SetShown(not onExternal) end
    if frame.navWpBtn then frame.navWpBtn:SetShown(not onExternal) end
    if frame.mapOptBtn then frame.mapOptBtn:SetShown(not onExternal) end

    for _, key in ipairs(EXTERNAL_TAB_ORDER) do
        local p = externalPanels[key]
        if p and (not onExternal or key ~= state.selectedTab) and p:IsShown() then
            p:Hide()
        end
    end

    if onExternal then
        if EnsureExternalTabButtons then EnsureExternalTabButtons() end
        if EnsureExternalPanelMounted then EnsureExternalPanelMounted(state.selectedTab) end
        if frame.mapMenu and frame.mapMenu:IsShown() then frame.mapMenu:Hide() end
        if mapPanel then mapPanel:Hide() end
        if bossPanel then bossPanel:Hide() end
        if questPanel then questPanel:Hide() end

        local activePanel = externalPanels[state.selectedTab]
        if activePanel and not activePanel:IsShown() then
            activePanel:Show()
        end

        UpdateTabHighlights()

        local def = EXTERNAL_TAB_DEFS[state.selectedTab]
        local mod = def and def.getModule()
        if mod and mod.OnPanelShown then
            mod.OnPanelShown()
        end
        return
    end

    local effMode = GetEffectiveMode()
    if mapPanel then mapPanel:SetShown(effMode == "map") end
    if bossPanel then bossPanel:SetShown(effMode == "bosses") end
    if questPanel then questPanel:SetShown(effMode == "quests") end

    UpdateTabHighlights()

    if effMode == "bosses" and EnsureBossesInitialized then
        EnsureBossesInitialized()
    elseif effMode == "quests" and EnsureQuestsInitialized then
        EnsureQuestsInitialized()
    end

    if effMode == "map" then
        RefreshMapView(forcedFloor)
    elseif effMode == "bosses" and state.RefreshBossView then
        state.RefreshBossView()
    elseif effMode == "quests" and state.RefreshQuestView then
        state.RefreshQuestView()
    end
end

-- ─── Mode switching ──────────────────────────────────────────────────────────
local function SetMode(mode)
    if IsExternalTab() then
        state.selectedTab = (state.lastJournalTab == "raids") and "raids" or "dungeons"
        PersistCharOption("lastTab", state.selectedTab)
        if state.RefreshSidebar then state.RefreshSidebar() end
    end
    state.selectedMode = mode or "map"
    PersistCharOption("lastMode", state.selectedMode)
    SyncActivePanel()
end
dj.SetMode = SetMode

local function EnsureValidDungeonSelection(db)
    local currentEntry, currentTab
    if state.selectedDungeonID then
        currentEntry, currentTab = FindDungeon(state.selectedDungeonID)
    end
    local list = dj.GetList()
    local showAll = db.showAllDungeons == true
    local isValidInTab = (currentEntry ~= nil) and (currentTab == state.selectedTab)
        and (showAll or dj.IsDungeonInLevelRange(currentEntry))
    if not isValidInTab then
        local fallbackID = nil
        if not showAll and list then
            for _, entry in ipairs(list) do
                if dj.IsDungeonInLevelRange(entry) then
                    fallbackID = entry.id
                    break
                end
            end
        end
        state.selectedDungeonID = fallbackID or (list and list[1] and list[1].id) or nil
        db.lastDungeon = state.selectedDungeonID
    end
end

local function SetTab(tab)
    local db = DJ_DB()
    if EXTERNAL_TAB_DEFS[tab] then
        if HasExternalTab(tab) then
            if EnsureExternalTabButtons and frame then
                EnsureExternalTabButtons()
            end
            if EnsureExternalPanelMounted and frame then
                EnsureExternalPanelMounted(tab)
            end
            state.selectedTab = tab
            db.lastTab = tab
            SyncActivePanel()
            return
        end
        tab = "dungeons"
    end

    state.selectedTab = (tab == "raids") and "raids" or "dungeons"
    state.lastJournalTab = state.selectedTab
    db.lastTab = state.selectedTab

    EnsureValidDungeonSelection(db)

    if state.RefreshSidebar then state.RefreshSidebar() end
    SyncActivePanel()
end
dj.SetTab = SetTab

local function MakeTopTab(parent, text, anchorRef, width)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    local fs = btn:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    fs:SetPoint("CENTER")
    fs:SetText(text)
    btn:SetSize(width or math_max(48, math_floor((fs:GetStringWidth() or 0) + 0.5) + 20), TAB_H)
    if anchorRef then
        btn:SetPoint("LEFT", anchorRef, "RIGHT", 4, 0)
    else
        btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, -(HEADER_H + 4))
    end
    btn.fs = fs
    if btn.SetFontString then btn:SetFontString(fs) end
    if theme.ApplyTabStyle then
        theme.ApplyTabStyle(btn, false)
    else
        common.apply_flat_backdrop(btn, { 0.08, 0.08, 0.10, 0.9 }, { 0.18, 0.18, 0.20, 1 })
        fs:SetTextColor(0.6, 0.6, 0.6, 1)
    end
    return btn
end

EnsureExternalTabButtons = function()
    if not frame or not frame.raidTabBtn then return end
    local sidebarY = -(HEADER_H + TAB_H + 8)
    local prevBtn = frame.raidTabBtn
    for _, key in ipairs(EXTERNAL_TAB_ORDER) do
        local def = EXTERNAL_TAB_DEFS[key]
        if HasExternalTab(key) then
            local btn = frame[def.btnField]
            if not btn then
                btn = MakeTopTab(frame, def.label, prevBtn)
                btn:SetScript("OnClick", function() SetTab(key) end)
                frame[def.btnField] = btn
            else
                btn:ClearAllPoints()
                btn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
            end
            prevBtn = btn

            local panel = externalPanels[key]
            if not panel then
                panel = CreateFrame("Frame", nil, frame)
                panel:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, sidebarY)
                panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 8)
                panel:Hide()
                externalPanels[key] = panel
                frame[def.panelField] = panel
            end
        end
    end
end

EnsureExternalPanelMounted = function(key)
    if not frame or externalMounted[key] then return end
    local def = EXTERNAL_TAB_DEFS[key]
    if not def then return end
    if not externalPanels[key] then
        EnsureExternalTabButtons()
    end
    local panel = externalPanels[key]
    local mod = def.getModule()
    if panel and mod and mod.MountPanel then
        externalMounted[key] = true
        mod.MountPanel(panel, frame)
        if externalThemeDirty[key] and mod.ApplyTheme then
            local pal = externalThemeDirty[key]
            externalThemeDirty[key] = nil
            mod.ApplyTheme(pal)
        end
    end
end

EnsureBossesInitialized = function()
    if bossesInitialized or not frame then return end
    if dj._initBosses and initPayload then
        dj._initBosses(initPayload)
    end
    bossesInitialized = true
end

EnsureQuestsInitialized = function()
    if questsInitialized or not frame then return end
    if dj._initQuests and initPayload then
        dj._initQuests(initPayload)
    end
    questsInitialized = true
end

-- ─── Public SelectDungeon & Navigation ───────────────────────────────────────
function dj.SelectDungeon(dungeonID, mode, forceShowAll)
    local db = DJ_DB()
    local entry, tab = FindDungeon(dungeonID)
    if tab and tab ~= state.selectedTab then
        state.selectedTab = tab
        state.lastJournalTab = tab
        db.lastTab = tab
    elseif IsExternalTab() then
        state.selectedTab = (state.lastJournalTab == "raids") and "raids" or "dungeons"
        db.lastTab = state.selectedTab
    end

    if mode and (mode == "map" or mode == "bosses" or mode == "quests") then
        state.selectedMode = mode
        db.lastMode = mode
    end

    state.selectedDungeonID = dungeonID
    db.lastDungeon          = dungeonID
    db.lastBoss             = 1
    db.lastQuest            = 1

    if forceShowAll and entry and dj.IsDungeonInLevelRange and not dj.IsDungeonInLevelRange(entry) then
        dj.SetOption("showAllDungeons", true)
    end

    if not frame then dj.CreateFrame() end
    if not frame:IsShown() then frame:Show() end

    if state.RefreshSidebar then state.RefreshSidebar() end
    SyncActivePanel()
end

function dj.OpenToDungeon(dungeonID, mode)
    dj.SelectDungeon(dungeonID, mode, true)
end

function dj.OpenToQuest(questID)
    local qData = sfui.dj_camelot and sfui.dj_camelot.GetQuestDungeon and sfui.dj_camelot.GetQuestDungeon(questID)
    if qData and qData.dungeon then
        dj.SelectDungeon(qData.dungeon.id, "quests", true)
    end
end

function dj.OpenToBoss(bossNameOrID, dungeonID)
    if not bossNameOrID and not dungeonID then return false end
    local djc = sfui.dj_camelot
    if not djc then return false end

    local targetBossName = bossNameOrID and tostring(bossNameOrID):lower()
    local targetDungeon, targetBossIdx

    if dungeonID then
        local d = djc.GetDungeonByName and djc.GetDungeonByName(dungeonID)
        if d and d.bosses and targetBossName then
            for idx, b in ipairs(d.bosses) do
                if b.name and (b.name:lower() == targetBossName or b.name:lower():find(targetBossName, 1, true)) then
                    targetDungeon = d
                    targetBossIdx = idx
                    break
                end
            end
        end
        targetDungeon = targetDungeon or d
    end

    if not targetDungeon and targetBossName then
        local allLists = { djc.dungeons or {}, djc.raids or {} }
        for _, list in ipairs(allLists) do
            for _, d in ipairs(list) do
                for idx, b in ipairs(d.bosses or {}) do
                    if b.name and (b.name:lower() == targetBossName or b.name:lower():find(targetBossName, 1, true)
                            or targetBossName:find(b.name:lower(), 1, true)) then
                        targetDungeon = d
                        targetBossIdx = idx
                        break
                    end
                end
                if targetDungeon then break end
            end
            if targetDungeon then break end
        end
    end

    if not targetDungeon then return false end

    dj.SelectDungeon(targetDungeon.id, "bosses", true)
    if targetBossIdx and dj.SelectBoss then
        dj.SelectBoss(targetBossIdx)
    end
    if frame and not frame:IsShown() then
        frame:Show()
    end
    return true
end

function dj.SetSelectedDungeonID(dungeonID)
    local db                = DJ_DB()
    state.selectedDungeonID = dungeonID
    db.lastDungeon          = dungeonID
    db.lastBoss             = 1
    db.lastQuest            = 1
    SyncActivePanel()
end

function dj.SelectQuest(dungeonID, questID)
    if not dungeonID and questID then
        local djc = sfui.dj_camelot or (sfui.data and sfui.data.dj_camelot)
        if djc and djc.GetQuestDungeon then
            local qData = djc.GetQuestDungeon(questID)
            if qData and qData.dungeon then
                dungeonID = qData.dungeon.id
            end
        end
    end

    if not dungeonID and not questID then return false end

    if dungeonID then
        dj.SelectDungeon(dungeonID, "quests", true)
    else
        if not frame then dj.CreateFrame() end
        if not frame:IsShown() then frame:Show() end
        SetMode("quests")
    end

    if dj.FocusQuest and questID then
        dj.FocusQuest(questID)
    end
    return true
end

-- ─── Frame Creation ──────────────────────────────────────────────────────────
function dj.CreateFrame()
    if frame then return frame end

    local saved = DJ_DB()
    if not saved.mapTabMigrated then
        saved.mapTabMigrated = true
        saved.lastMode = "map"
    end
    state.selectedDungeonID = saved.lastDungeon or nil
    state.selectedMode      = saved.lastMode or "map"
    state.selectedTab       = saved.lastTab or "dungeons"
    if not IsValidTab(state.selectedTab) then
        state.selectedTab = "dungeons"
    end
    if state.selectedTab == "dungeons" or state.selectedTab == "raids" then
        state.lastJournalTab = state.selectedTab
    else
        state.lastJournalTab = "dungeons"
    end

    -- ── Main window ───────────────────────────────────────────────────────────
    frame = CreateFrame("Frame", "SfuiDungeonJournalFrame", UIParent, "BackdropTemplate")
    state.frame = frame
    frame:SetSize(FRAME_W, FRAME_H)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

    if sfui.common and sfui.common.register_special_frame then
        sfui.common.register_special_frame(frame)
    end

    common.apply_flat_backdrop(frame, { 0.05, 0.05, 0.07, 0.97 }, { 0.12, 0.12, 0.14, 1 })

    -- ── Header bar ────────────────────────────────────────────────────────────
    local createHeader = (theme and theme.CreateWindowHeader) or (sfui.theme and sfui.theme.CreateWindowHeader)
    if createHeader then
        frame.headerBar = createHeader(frame, "adventure guide")
    end

    local closeBtn = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    frame.closeBtn = closeBtn
    closeBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 2, 2)
    closeBtn:SetSize(28, 28)
    closeBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    closeBtn:SetScript("OnClick", function() frame:Hide() end)
    theme.ApplyCloseButtonStyle(closeBtn)

    -- ── Map Pin Options Button & Dropdown Menu ────────────────────────────────
    local mapOptBtn = CreateFrame("Button", nil, frame, "BackdropTemplate")
    frame.mapOptBtn = mapOptBtn
    mapOptBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
    mapOptBtn:SetSize(22, 22)
    mapOptBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    common.apply_flat_backdrop(mapOptBtn, { 0.08, 0.08, 0.10, 0.9 }, { 0.2, 0.2, 0.24, 1 })

    local mapIco = mapOptBtn:CreateTexture(nil, "ARTWORK")
    mapIco:SetSize(14, 14)
    mapIco:SetPoint("CENTER")
    mapIco:SetTexture("Interface\\Icons\\INV_Misc_Map02")
    set_square_icon_coords(mapIco)

    local mapHi = mapOptBtn:CreateTexture(nil, "HIGHLIGHT")
    mapHi:SetAllPoints()
    mapHi:SetColorTexture(1, 1, 1, 0.2)

    mapOptBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine("map pin options", 1, 0.82, 0)
        GameTooltip:AddLine("configure dungeon entrance and quest icons on the world map.", 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff00ff00<click to toggle pin options>|r", 0, 1, 0)
        GameTooltip:Show()
    end)
    mapOptBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- ── Navigation: Set Waypoint Button ───────────────────────────────────────
    local navWpBtn = CreateFrame("Button", nil, frame, "BackdropTemplate")
    frame.navWpBtn = navWpBtn
    navWpBtn:SetPoint("RIGHT", mapOptBtn, "LEFT", -4, 0)
    navWpBtn:SetSize(22, 22)
    navWpBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    common.apply_flat_backdrop(navWpBtn, { 0.08, 0.08, 0.10, 0.9 }, { 0.2, 0.2, 0.24, 1 })

    local navWpIco = navWpBtn:CreateTexture(nil, "ARTWORK")
    navWpIco:SetSize(14, 14)
    navWpIco:SetPoint("CENTER")
    navWpIco:SetTexture("Interface\\Minimap\\TRACKING\\FlightMaster")
    navWpIco:SetTexCoord(0.1, 0.9, 0.1, 0.9)

    local navWpHi = navWpBtn:CreateTexture(nil, "HIGHLIGHT")
    navWpHi:SetAllPoints()
    navWpHi:SetColorTexture(1, 1, 1, 0.2)

    navWpBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine("set waypoint", 1, 0.82, 0)
        GameTooltip:AddLine("set an in-game navigation waypoint and supertrack the entrance to this dungeon.", 0.8, 0.8,
            0.8, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff00ff00<click to set navigation waypoint>|r", 0, 1, 0)
        GameTooltip:Show()
    end)
    navWpBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    navWpBtn:SetScript("OnClick", function()
        local dungeon = FindDungeon(state.selectedDungeonID)
        if not dungeon or not dungeon.entrance or not dungeon.entrance.mapID or not dungeon.entrance.x or not dungeon.entrance.y then
            if common and common.print then common.print("no waypoint coordinates found for this dungeon.") end
            return
        end
        local dungeonName = dungeon.name or "dungeon entrance"
        if sfui.map and sfui.map.SetUserWaypoint then
            sfui.map.SetUserWaypoint(dungeon.entrance.mapID, dungeon.entrance.x,
                dungeon.entrance.y, dungeonName)
        end
    end)

    -- ── Navigation: Show on World Map Button ──────────────────────────────────
    local showMapBtn = CreateFrame("Button", nil, frame, "BackdropTemplate")
    frame.showMapBtn = showMapBtn
    showMapBtn:SetPoint("RIGHT", navWpBtn, "LEFT", -4, 0)
    showMapBtn:SetSize(22, 22)
    showMapBtn:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    common.apply_flat_backdrop(showMapBtn, { 0.08, 0.08, 0.10, 0.9 }, { 0.2, 0.2, 0.24, 1 })

    local showMapIco = showMapBtn:CreateTexture(nil, "ARTWORK")
    showMapIco:SetSize(14, 14)
    showMapIco:SetPoint("CENTER")
    showMapIco:SetTexture("Interface\\Icons\\INV_Misc_Map08")
    set_square_icon_coords(showMapIco)

    local showMapHi = showMapBtn:CreateTexture(nil, "HIGHLIGHT")
    showMapHi:SetAllPoints()
    showMapHi:SetColorTexture(1, 1, 1, 0.2)

    showMapBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:AddLine("show on world map", 1, 0.82, 0)
        GameTooltip:AddLine("open the world map centered on this dungeon's entrance pin and zone.", 0.8, 0.8, 0.8, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("|cff00ff00<click to view map>|r", 0, 1, 0)
        GameTooltip:Show()
    end)
    showMapBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    showMapBtn:SetScript("OnClick", function()
        if InCombatLockdown and InCombatLockdown() then return end
        local dungeon = FindDungeon(state.selectedDungeonID)
        local mapID = dungeon and dungeon.entrance and dungeon.entrance.mapID
        if not mapID then
            if common and common.print then common.print("no map zone registered for this dungeon.") end
            return
        end
        if sfui.map and sfui.map.OpenWorldMap then
            sfui.map.OpenWorldMap(mapID, false, function()
                if dj and dj.HighlightEntrancePin then
                    dj.HighlightEntrancePin(dungeon.id)
                end
            end)
        end
    end)

    if dj.onyxia and dj.onyxia.AttachHeaderButton then
        dj.onyxia.AttachHeaderButton(frame, showMapBtn)
    end
    if sfui.dj_chains and sfui.dj_chains.AttachHeaderButton then
        sfui.dj_chains.AttachHeaderButton(frame, showMapBtn)
    end
    frame.showMapBtn = showMapBtn

    local mapMenu = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    frame.mapMenu = mapMenu
    mapMenu:SetFrameStrata("DIALOG")
    mapMenu:SetFrameLevel(frame:GetFrameLevel() + 20)
    mapMenu:SetSize(230, 102)
    mapMenu:SetPoint("TOPRIGHT", mapOptBtn, "BOTTOMRIGHT", 2, -4)
    common.apply_flat_backdrop(mapMenu, { 0.06, 0.06, 0.08, 0.98 }, { 0.24, 0.24, 0.28, 1 })
    mapMenu:Hide()

    local menuDismiss = CreateFrame("Button", nil, UIParent)
    menuDismiss:SetFrameStrata("DIALOG")
    menuDismiss:SetFrameLevel(mapMenu:GetFrameLevel() - 1)
    menuDismiss:SetAllPoints()
    menuDismiss:Hide()
    menuDismiss:SetScript("OnClick", function()
        mapMenu:Hide()
        menuDismiss:Hide()
    end)
    mapMenu:SetScript("OnHide", function()
        menuDismiss:Hide()
    end)

    local mTitle = mapMenu:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    mTitle:SetPoint("TOPLEFT", mapMenu, "TOPLEFT", 10, -8)
    mTitle:SetText("world map pin options")
    mTitle:SetTextColor(1, 0.82, 0, 1)

    local function MakeMenuCheckbox(label, key, tipText, yOffset)
        local row = CreateFrame("Button", nil, mapMenu)
        row:SetSize(210, 22)
        row:SetPoint("TOPLEFT", mapMenu, "TOPLEFT", 10, yOffset)

        local check = row:CreateTexture(nil, "ARTWORK")
        check:SetSize(14, 14)
        check:SetPoint("LEFT", row, "LEFT", 0, 0)
        check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")

        local text = row:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        text:SetPoint("LEFT", check, "RIGHT", 6, 0)
        text:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        text:SetJustifyH("LEFT")
        text:SetText(label)

        local hi = row:CreateTexture(nil, "HIGHLIGHT")
        hi:SetAllPoints()
        hi:SetColorTexture(1, 1, 1, 0.08)

        local function RefreshState()
            local enabled = dj.GetOption(key)
            if enabled then
                check:Show()
                text:SetTextColor(0.95, 0.95, 0.95, 1)
            else
                check:Hide()
                text:SetTextColor(0.5, 0.5, 0.5, 1)
            end
        end
        row.RefreshState = RefreshState

        row:SetScript("OnClick", function()
            local cur = dj.GetOption(key)
            dj.SetOption(key, not cur)
            RefreshState()
        end)

        row:SetScript("OnEnter", function(self)
            if tipText then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(label, 1, 0.82, 0)
                GameTooltip:AddLine(tipText, 0.8, 0.8, 0.8, true)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)

        return row
    end

    local rowEnt   = MakeMenuCheckbox("dungeon entrances", "showEntrancePins",
        "show dungeon and raid entrance icons on the world map.", -28)
    local rowQ     = MakeMenuCheckbox("dungeon quests", "showQuestPins", "show quest pickup icons on the world map.",
        -50)
    local rowLvl   = MakeMenuCheckbox("filter quests by level", "questPinsRequireLevel",
        "hides quests whose required pickup level is higher than your character's level. uncheck to show locked higher-level quests as well.",
        -72)
    local rowRange = MakeMenuCheckbox("only dungeons in level range", "questPinsMatchDungeonLevel",
        "when enabled (default), only shows quest pins for dungeons matching your current level range. uncheck to show quest pins for outleveled or higher-level dungeons as well.",
        -94)
    local rowTriv  = MakeMenuCheckbox("hide outleveled entrances", "autoHideTrivialPins",
        "automatically hides map pins for dungeon entrances whose recommended level is gray/trivial for your character.",
        -116)

    mapMenu:SetSize(230, 202)

    local mDiv = mapMenu:CreateTexture(nil, "ARTWORK")
    mDiv:SetHeight(1)
    mDiv:SetPoint("TOPLEFT", mapMenu, "TOPLEFT", 10, -140)
    mDiv:SetPoint("TOPRIGHT", mapMenu, "TOPRIGHT", -10, -140)
    mDiv:SetColorTexture(0.24, 0.24, 0.28, 1)

    local manageBtn = CreateFrame("Button", nil, mapMenu, "BackdropTemplate")
    manageBtn:SetSize(210, 22)
    manageBtn:SetPoint("TOPLEFT", mapMenu, "TOPLEFT", 10, -146)
    common.apply_flat_backdrop(manageBtn, { 0.10, 0.10, 0.14, 0.9 }, { 0.24, 0.24, 0.28, 1 })

    local manageText = manageBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    manageText:SetPoint("LEFT", manageBtn, "LEFT", 8, 0)
    manageText:SetJustifyH("LEFT")

    local manageCount = manageBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    manageCount:SetPoint("RIGHT", manageBtn, "RIGHT", -8, 0)
    manageCount:SetJustifyH("RIGHT")

    local mHi = manageBtn:CreateTexture(nil, "HIGHLIGHT")
    mHi:SetAllPoints()
    mHi:SetColorTexture(1, 1, 1, 0.08)

    local function RefreshManageState()
        local _, _, _, total = dj.GetHiddenCounts()
        if total > 0 then
            manageText:SetText("manage hidden items...")
            manageText:SetTextColor(1, 0.82, 0, 1)
            manageCount:SetText(string_format("(%d)", total))
            manageCount:SetTextColor(0.4, 1.0, 0.4, 1)
            manageBtn:Enable()
        else
            manageText:SetText("no hidden items")
            manageText:SetTextColor(0.5, 0.5, 0.5, 1)
            manageCount:SetText("")
            manageBtn:Disable()
        end
    end
    manageBtn.RefreshState = RefreshManageState

    manageBtn:SetScript("OnClick", function()
        mapMenu:Hide()
        menuDismiss:Hide()
        dj.OpenHiddenManager()
    end)

    local restoreBtn = CreateFrame("Button", nil, mapMenu, "BackdropTemplate")
    restoreBtn:SetSize(210, 22)
    restoreBtn:SetPoint("TOPLEFT", mapMenu, "TOPLEFT", 10, -172)
    common.apply_flat_backdrop(restoreBtn, { 0.10, 0.10, 0.14, 0.9 }, { 0.24, 0.24, 0.28, 1 })

    local rText = restoreBtn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
    rText:SetPoint("CENTER")
    rText:SetText("restore all hidden")

    local rHi = restoreBtn:CreateTexture(nil, "HIGHLIGHT")
    rHi:SetAllPoints()
    rHi:SetColorTexture(1, 1, 1, 0.08)

    local function RefreshRestoreState()
        local _, _, _, total = dj.GetHiddenCounts()
        if total > 0 then
            rText:SetTextColor(0.4, 1.0, 0.4, 1)
            restoreBtn:Enable()
            restoreBtn:Show()
        else
            restoreBtn:Hide()
        end
    end
    restoreBtn.RefreshState = RefreshRestoreState

    restoreBtn:SetScript("OnClick", function()
        mapMenu:Hide()
        menuDismiss:Hide()
        dj.RestoreAllHidden()
    end)

    mapOptBtn:SetScript("OnClick", function()
        if mapMenu:IsShown() then
            mapMenu:Hide()
            menuDismiss:Hide()
        else
            rowEnt:RefreshState()
            rowQ:RefreshState()
            rowLvl:RefreshState()
            rowRange:RefreshState()
            rowTriv:RefreshState()
            manageBtn:RefreshState()
            restoreBtn:RefreshState()
            mapMenu:Show()
            menuDismiss:Show()
        end
    end)

    -- ── Dungeons / Raids / External top-level tabs (left group) ──────────────
    frame.dungeonTabBtn = MakeTopTab(frame, "dungeons", nil)
    frame.raidTabBtn    = MakeTopTab(frame, "raids", frame.dungeonTabBtn)

    frame.dungeonTabBtn:SetScript("OnClick", function() SetTab("dungeons") end)
    frame.raidTabBtn:SetScript("OnClick", function() SetTab("raids") end)

    -- ── Map / Boss / Quest mode tabs (right group, top aligned with top tabs)
    local function MakeModeTab(text, anchorRef, width, rightAligned)
        local btn = CreateFrame("Button", nil, frame, "BackdropTemplate")
        local fs = btn:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
        fs:SetPoint("CENTER")
        fs:SetText(text)
        btn:SetSize(width or math_max(48, math_floor((fs:GetStringWidth() or 0) + 0.5) + 20), TAB_H)
        if rightAligned then
            if anchorRef then
                btn:SetPoint("RIGHT", anchorRef, "LEFT", -4, 0)
            else
                btn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -12, -(HEADER_H + 4))
            end
        elseif anchorRef then
            btn:SetPoint("LEFT", anchorRef, "RIGHT", 4, 0)
        else
            btn:SetPoint("TOPLEFT", frame, "TOPLEFT", SIDEBAR_W + 16, -(HEADER_H + 4))
        end
        btn.fs = fs
        if btn.SetFontString then btn:SetFontString(fs) end
        if theme.ApplyTabStyle then
            theme.ApplyTabStyle(btn, false)
        else
            common.apply_flat_backdrop(btn, { 0.08, 0.08, 0.10, 0.9 }, { 0.18, 0.18, 0.20, 1 })
            fs:SetTextColor(0.6, 0.6, 0.6, 1)
        end
        return btn
    end

    frame.questsTab = MakeModeTab("quests", nil, nil, true)
    frame.bossesTab = MakeModeTab("bosses & loot", frame.questsTab, nil, true)
    frame.mapTab    = MakeModeTab("map", frame.bossesTab, nil, true)

    frame.mapTab:SetScript("OnClick", function()
        if HasDungeonMap() then
            SetMode("map")
        end
    end)
    frame.bossesTab:SetScript("OnClick", function() SetMode("bosses") end)
    frame.questsTab:SetScript("OnClick", function() SetMode("quests") end)

    -- ── Sidebar (dungeon list) ─────────────────────────────────────────────────
    local sidebarY = -(HEADER_H + TAB_H + 8)
    sidebarFrame = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    frame.sidebarFrame = sidebarFrame
    sidebarFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", 8, sidebarY)
    sidebarFrame:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 8, 8)
    sidebarFrame:SetWidth(SIDEBAR_W)
    theme.ApplyContainerStyle(sidebarFrame)

    -- ── Content area ──────────────────────────────────────────────────────────
    local contentArea = CreateFrame("Frame", nil, frame)
    frame.contentArea = contentArea
    contentArea:SetPoint("TOPLEFT", frame, "TOPLEFT", SIDEBAR_W + 16, sidebarY)
    contentArea:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -8, 8)

    -- ── Map panel container ────────────────────────────────────────────────────
    mapPanel = CreateFrame("Frame", nil, contentArea)
    frame.mapPanel = mapPanel
    mapPanel:SetAllPoints(contentArea)
    mapPanel:Hide()

    -- ── Boss panel container ───────────────────────────────────────────────────
    bossPanel = CreateFrame("Frame", nil, contentArea)
    frame.bossPanel = bossPanel
    bossPanel:SetAllPoints(contentArea)
    bossPanel:Hide()

    -- ── Quest panel container ──────────────────────────────────────────────────
    questPanel = CreateFrame("Frame", nil, contentArea)
    frame.questPanel = questPanel
    questPanel:SetAllPoints(contentArea)
    questPanel:Hide()

    -- ── External full-body tabs ───────────────────────────────────────────────
    EnsureExternalTabButtons()

    frame:HookScript("OnShow", function()
        if dj.onyxia and dj.onyxia.RefreshHeaderButton then
            dj.onyxia.RefreshHeaderButton()
        end
        if sfui.dj_chains and sfui.dj_chains.RefreshHeaderAnchor then
            sfui.dj_chains.RefreshHeaderAnchor(frame, frame.showMapBtn)
        end
        if journalThemeDirty then
            journalThemeDirty = false
            if not IsExternalTab() then
                if state.RefreshSidebar then state.RefreshSidebar() end
                SyncActivePanel()
            end
        end
    end)

    frame:HookScript("OnHide", function()
        if mapMenu and mapMenu:IsShown() then
            mapMenu:Hide()
        end
        for _, key in ipairs(EXTERNAL_TAB_ORDER) do
            local p = externalPanels[key]
            if p and p:IsShown() then
                p:Hide()
            end
        end
    end)

    -- ── Theme registration ─────────────────────────────────────────────────────
    theme.ApplyWindowStyle(frame)
    theme.RegisterWindow(frame, function(f, pal)
        if not pal then pal = theme.GetPalette() end
        if f.headerBar then
            theme.ApplyHeaderStyle(f.headerBar, "adventure guide")
        end
        if f.sidebarFrame then
            theme.ApplyContainerStyle(f.sidebarFrame)
        end
        for _, key in ipairs(EXTERNAL_TAB_ORDER) do
            if externalMounted[key] then
                local def = EXTERNAL_TAB_DEFS[key]
                local mod = def and def.getModule()
                if mod and mod.ApplyTheme then
                    mod.ApplyTheme(pal)
                end
            elseif externalPanels[key] then
                externalThemeDirty[key] = pal
            end
        end
        UpdateTabHighlights()
        if not IsExternalTab() then
            if f:IsShown() then
                if state.RefreshSidebar then state.RefreshSidebar() end
                SyncActivePanel()
            else
                journalThemeDirty = true
            end
        end
    end)

    frame:Hide()
    dj.frame = frame

    initPayload = {
        frame         = frame,
        sidebarFrame  = sidebarFrame,
        bossPanel     = bossPanel,
        questPanel    = questPanel,
        upgradesPanel = externalPanels.upgrades,
        setsPanel     = externalPanels.sets,
        recipesPanel  = externalPanels.recipes,
        radarPanel    = externalPanels.radar,
        fishingPanel  = externalPanels.fishing,
    }

    if dj._initSidebar then dj._initSidebar(initPayload) end

    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_FRAME_CREATED", initPayload)
    end

    return frame
end

local lastDJToggleTime = 0

local function EnsureSubmodulesInitialized()
    if not frame then return end
    EnsureExternalTabButtons()
    if not state.RefreshSidebar and initPayload then
        initPayload.upgradesPanel = frame.upgradesPanel or externalPanels.upgrades
        initPayload.setsPanel     = frame.setsPanel or externalPanels.sets
        initPayload.recipesPanel  = frame.recipesPanel or externalPanels.recipes
        initPayload.radarPanel    = frame.radarPanel or externalPanels.radar
        initPayload.fishingPanel  = frame.fishingPanel or externalPanels.fishing
        if dj._initSidebar then dj._initSidebar(initPayload) end
    end
end

local function OpenJournalFromHidden()
    frame:Show()

    local db = DJ_DB()
    local activeFloor = nil
    local autoDetected = false
    if db.autoDetectInstance ~= false then
        local activeDungeon, flIdx = GetCurrentInstanceDungeon()
        if activeDungeon then
            autoDetected            = true
            state.selectedDungeonID = activeDungeon.id
            activeFloor             = flIdx
            state.selectedTab       = (activeDungeon.category == "camelot_raid" or activeDungeon.category == "classic_raid")
                and "raids" or "dungeons"
            state.lastJournalTab    = state.selectedTab
            db.lastDungeon          = state.selectedDungeonID
            db.lastTab              = state.selectedTab
        end
    end

    if not autoDetected and IsExternalTab() then
        SyncActivePanel()
        return
    end

    if not IsValidTab(state.selectedTab) then
        state.selectedTab = "dungeons"
        state.lastJournalTab = "dungeons"
        db.lastTab = "dungeons"
    end

    EnsureValidDungeonSelection(db)

    state.selectedMode = "map"
    db.lastMode = "map"

    if state.RefreshSidebar then state.RefreshSidebar() end
    SyncActivePanel(activeFloor)
end

-- ─── Public UI API (Overrides LoD stubs in dj_core.lua) ───────────────────────
function dj.Toggle()
    local now = GetTime()
    if (now - lastDJToggleTime) < 0.15 then return end
    lastDJToggleTime = now

    if not frame then dj.CreateFrame() end
    if not frame then return end

    EnsureSubmodulesInitialized()

    if frame:IsShown() then
        frame:Hide()
    else
        OpenJournalFromHidden()
    end
end

function dj.Open()
    if not frame then dj.CreateFrame() end
    if not frame then return end

    EnsureSubmodulesInitialized()

    if not frame:IsShown() then
        OpenJournalFromHidden()
    end
end

function dj.OpenTab(tab)
    if not frame then dj.CreateFrame() end
    if not frame then return end

    EnsureSubmodulesInitialized()

    if not frame:IsShown() then
        frame:Show()
    end
    SetTab(tab or "dungeons")
end

function dj.GetFrame()
    return frame
end

function dj.Close()
    if frame and frame:IsShown() then
        frame:Hide()
    end
end

function dj.Rebuild()
    if IsExternalTab() then
        local def = EXTERNAL_TAB_DEFS[state.selectedTab]
        local mod = def and def.getModule()
        if mod and def.onRebuild then
            def.onRebuild(mod)
        end
        return
    end
    if state.RefreshSidebar then state.RefreshSidebar() end
    SyncActivePanel()
end
