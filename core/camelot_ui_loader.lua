local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/core/camelot_ui_loader.lua
--  Lightweight Load-on-Demand loader & stub registry for sfui_camelot_ui.
--  Keeps Camelot/Forever journal, sets, upgrades, recipe browser, craft radar,
--  fishing atlas, and rares browser frames unloaded until actually opened.
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then
    return
end

local _G                   = _G
local CreateFrame          = _G.CreateFrame
local GameTooltip          = sfui.common.get_tooltip()
local set_square_icon      = sfui.widgets and sfui.widgets.set_square_icon_coords
local type                 = _G.type
local pairs                = _G.pairs
local tostring             = _G.tostring

local _loaded              = false
local _loading             = false
local _warned              = false

function sfui.EnsureCamelotUI()
    if _loaded or sfui._camelotUILoaded then
        _loaded = true
        return true
    end
    if _loading then
        return false
    end
    _loading = true

    if sfui.EnsureCamelotData then
        sfui.EnsureCamelotData()
    end

    local loadFn = (_G.C_AddOns and _G.C_AddOns.LoadAddOn) or _G.LoadAddOn
    if loadFn then
        local ok, reason = loadFn("sfui_camelot_ui")
        if ok then
            _loaded = true
            sfui._camelotUILoaded = true
        elseif not _warned and sfui.print then
            _warned = true
            sfui.print("could not load sfui_camelot_ui (" .. tostring(reason or "unknown") .. ") — ensure sfui_camelot_ui and sfui_camelot_data are installed and enabled.")
        end
    end

    _loading = false
    return _loaded
end

local function make_loader_stub(tbl, methodName)
    local stub
    stub = function(...)
        if sfui.EnsureCamelotUI() then
            local realFn = tbl[methodName]
            if type(realFn) == "function" and realFn ~= stub then
                return realFn(...)
            end
        end
    end
    tbl[methodName] = stub
end

local function noop() end
local function ret_false() return false end
local function ret_nil() return nil end
local function ret_empty() return {} end

-- ── Upgrades LoD Stubs (sfui.upgrades) ────────────────────────────────────────
sfui.upgrades = sfui.upgrades or {}
local U = sfui.upgrades
for _, m in pairs({ "Open", "Toggle", "SetResistFilter", "SetTargetRole", "MountPanel" }) do
    if U[m] == nil then make_loader_stub(U, m) end
end
for _, m in pairs({ "Close", "MarkDirty", "Refresh", "ApplyTheme", "HideItem", "UnhideItem", "ClearHidden" }) do
    if U[m] == nil then U[m] = noop end
end
if U.IsItemHidden == nil then U.IsItemHidden = ret_false end
if U.GetResults == nil then U.GetResults = ret_empty end

-- ── Armor & Dungeon Sets LoD Stubs (sfui.sets) ────────────────────────────────
sfui.sets = sfui.sets or {}
local S = sfui.sets
for _, m in pairs({ "Open", "Toggle", "FocusSet", "MountPanel", "OnPanelShown" }) do
    if S[m] == nil then make_loader_stub(S, m) end
end
for _, m in pairs({ "Close", "Refresh", "ApplyTheme" }) do
    if S[m] == nil then S[m] = noop end
end
if S.IsPanelVisible == nil then S.IsPanelVisible = ret_false end

-- ── Recipe Browser LoD Stubs (sfui.recipes / sfui.recipes.browser) ───────────
sfui.recipes = sfui.recipes or {}
sfui.recipes.browser = sfui.recipes.browser or {}
local R = sfui.recipes
local RB = sfui.recipes.browser
for _, m in pairs({ "OpenBrowser", "ToggleBrowser", "OpenBrowserToRecipe", "OpenBrowserForVendor", "OpenBrowserForReagent" }) do
    if R[m] == nil then make_loader_stub(R, m) end
end
if R.CloseBrowser == nil then R.CloseBrowser = noop end
if R.IsPanelVisible == nil then R.IsPanelVisible = ret_false end
for _, m in pairs({ "MountPanel", "OnPanelShown", "CreateBrowserFrame" }) do
    if RB[m] == nil then make_loader_stub(RB, m) end
end
for _, m in pairs({ "ClearLearnedCache", "UpdateList", "ApplyTheme" }) do
    if RB[m] == nil then RB[m] = noop end
end
if RB.IsPanelVisible == nil then RB.IsPanelVisible = ret_false end

R.GetDebugInfo = function()
    if sfui.recipes_debug_info then
        return sfui.recipes_debug_info()
    end
    return { isOpen = false, isBrowserOpen = false }
end

-- Attach Blizzard TradeSkill/Craft launcher button without loading the UI addon.
local function HookBlizzardTradeSkillButtons()
    local function AttachButton(parentFrame, getProfFunc)
        if not parentFrame or parentFrame._sfuiRecipeBtn then return end
        local closeBtn = parentFrame.CloseButton or (parentFrame:GetName() and _G[parentFrame:GetName() .. "CloseButton"])
        if not closeBtn then return end

        local btn = CreateFrame("Button", nil, parentFrame, "BackdropTemplate")
        parentFrame._sfuiRecipeBtn = btn
        btn:SetSize(20, 20)
        btn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
        btn:SetFrameLevel(closeBtn:GetFrameLevel() + 1)

        if sfui.widgets and sfui.widgets.FLAT_BACKDROP then
            btn:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
        end
        btn:SetBackdropColor(0.10, 0.10, 0.12, 0.85)
        btn:SetBackdropBorderColor(0.25, 0.25, 0.30, 0.85)

        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
        icon:SetSize(14, 14)
        icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
        if set_square_icon then
            set_square_icon(icon)
        end

        btn:SetScript("OnClick", function()
            local prof = getProfFunc and getProfFunc()
            if sfui.recipes and sfui.recipes.OpenBrowser then
                sfui.recipes.OpenBrowser(prof)
            end
        end)

        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("recipe browser", 1, 0.82, 0)
            GameTooltip:AddLine("click to open sfui recipe and source browser.", 0.9, 0.9, 0.9, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
    end

    if _G.TradeSkillFrame then
        AttachButton(_G.TradeSkillFrame, _G.GetTradeSkillLine)
    end
    if _G.CraftFrame then
        AttachButton(_G.CraftFrame, _G.GetCraftSkillLine)
    end
    if _G.ProfessionsFrame then
        AttachButton(_G.ProfessionsFrame, function()
            if _G.C_TradeSkillUI and _G.C_TradeSkillUI.GetBaseProfessionInfo then
                local p = _G.C_TradeSkillUI.GetBaseProfessionInfo()
                return p and p.professionName
            end
        end)
    end
end

if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", HookBlizzardTradeSkillButtons)
    sfui.events.RegisterEvent("TRADE_SKILL_SHOW", HookBlizzardTradeSkillButtons)
    sfui.events.RegisterEvent("CRAFT_SHOW", HookBlizzardTradeSkillButtons)
    sfui.events.RegisterEvent("ADDON_LOADED", function(_, loadedAddon)
        if loadedAddon == "Blizzard_TradeSkillUI" or loadedAddon == "Blizzard_CraftUI" or loadedAddon == "Blizzard_Professions" then
            HookBlizzardTradeSkillButtons()
        end
    end)
end

local recipesModDef = {
    name = "recipes",
    OnInit = function()
        if _G.SfuiDB and _G.SfuiDB.recipes then
            for k in pairs(_G.SfuiDB.recipes) do
                if type(k) ~= "number" then
                    _G.SfuiDB.recipes[k] = nil
                end
            end
        end
        if sfui.db and sfui.db.RegisterDefaults then
            sfui.db.RegisterDefaults("recipe_catalog", {
                showMapPins         = true,
                filterState         = "unlearned",
                showEventRecipes    = false,
                showCurrentZoneOnly = false,
            })
        end
    end,
    OnEnable = function()
        HookBlizzardTradeSkillButtons()
    end,
    OnSettingsChanged = function(_, key)
        if key == "showMapPins" then
            if sfui.recipes.pins and sfui.recipes.pins.UpdatePins then
                sfui.recipes.pins.UpdatePins(true)
            end
        end
    end,
    GetDebugInfo = function()
        return sfui.recipes.GetDebugInfo()
    end,
}

if sfui.RegisterModule then
    sfui.RegisterModule("recipes", recipesModDef)
    sfui.recipe_catalog = sfui.recipes
end

-- ── Craft Radar LoD Stubs (sfui.crafting / sfui.crafting.radar) ───────────────
sfui.crafting = sfui.crafting or {}
sfui.crafting.radar = sfui.crafting.radar or {}
local C = sfui.crafting
local CR = sfui.crafting.radar
for _, m in pairs({ "ShowRadar", "ToggleRadar" }) do
    if C[m] == nil then make_loader_stub(C, m) end
end
if C.HideRadar == nil then C.HideRadar = noop end
for _, m in pairs({ "MountPanel", "OnPanelShown" }) do
    if CR[m] == nil then make_loader_stub(CR, m) end
end
for _, m in pairs({ "StartScan", "StopScan", "ApplyTheme" }) do
    if CR[m] == nil then CR[m] = noop end
end

-- ── Fishing Atlas LoD Stubs (sfui.fishing.atlas) ──────────────────────────────
sfui.fishing = sfui.fishing or {}
sfui.fishing.atlas = sfui.fishing.atlas or {}
local FA = sfui.fishing.atlas
for _, m in pairs({ "Open", "Toggle", "OpenToSpecies", "OpenToZone", "MountPanel", "OnPanelShown", "ShowTab" }) do
    if FA[m] == nil then make_loader_stub(FA, m) end
end
for _, m in pairs({ "Close", "Update", "ApplyTheme" }) do
    if FA[m] == nil then FA[m] = noop end
end
if FA.GetFrame == nil then FA.GetFrame = ret_nil end
if FA.GetPoolStats == nil then FA.GetPoolStats = ret_nil end

-- ── Rares Browser LoD Stubs (sfui.rares.browser) ──────────────────────────────
sfui.rares = sfui.rares or {}
sfui.rares.browser = sfui.rares.browser or {}
local RBR = sfui.rares.browser
for _, m in pairs({ "OpenTo", "MountPanel", "OnPanelShown" }) do
    if RBR[m] == nil then make_loader_stub(RBR, m) end
end
for _, m in pairs({ "Refresh", "ApplyTheme" }) do
    if RBR[m] == nil then RBR[m] = noop end
end
if RBR.IsVisible == nil then RBR.IsVisible = ret_false end
