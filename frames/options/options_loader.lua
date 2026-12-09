local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

-- Lightweight Load-on-Demand loader for sfui_options companion addon.
-- Keeps runtime event notifications, tab icon lookups, and the Blizzard Settings
-- launcher active at login without compiling the 26 options UI files until needed.

local _G = _G
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local table_insert = table.insert

local DEFAULT_TAB_ICONS = {
    ["main"]         = "Interface\\Icons\\Spell_Shadow_Shadowform",
    ["actionbars"]   = "Interface\\Icons\\Spell_Shadow_ShadowBolt",
    ["automation"]   = "Interface\\Icons\\Spell_Shadow_SoulLeech_3",
    ["bars"]         = "Interface\\Icons\\Spell_Shadow_ManaBurn",
    ["buffs"]        = "Interface\\Icons\\Spell_Shadow_AbyssalProtection",
    ["castbars"]     = "Interface\\Icons\\Spell_Shadow_Haunting",
    ["chat"]         = "Interface\\Icons\\Spell_Shadow_MindSteal",
    ["classutility"] = "Interface\\Icons\\Spell_Shadow_GhostKey",
    ["combattext"]   = "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
    ["currency"]     = "Interface\\Icons\\Spell_Shadow_SoulGem",
    ["debug"]        = "Interface\\Icons\\Spell_Shadow_EvilEye",
    ["experience"]   = "Interface\\Icons\\Spell_DeathKnight_EmpowerRuneblade",
    ["fishing"]      = "Interface\\Icons\\Spell_Shadow_ChillTouch",
    ["gear"]         = "Interface\\Icons\\Spell_Shadow_Twilight",
    ["hide"]         = "Interface\\Icons\\Spell_Shadow_Shadesofdarkness",
    ["lootfeed"]     = "Interface\\Icons\\Spell_Shadow_GatherShadows",
    ["merchant"]     = "Interface\\Icons\\Spell_Shadow_GrimWard",
    ["minimap"]      = "Interface\\Icons\\Spell_Shadow_PsychicScream",
    ["objectives"]   = "Interface\\Icons\\Spell_Shadow_DarkRitual",
    ["pets"]         = "Interface\\Icons\\Spell_Shadow_SummonVoidWalker",
    ["portals"]      = "Interface\\Icons\\Spell_Shadow_Teleport",
    ["rares"]        = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    ["recipes"]      = "Interface\\Icons\\INV_Scroll_03",
    ["research"]     = "Interface\\Icons\\Spell_Shadow_TomeOfSacrifice",
    ["ring"]         = "Interface\\Icons\\Spell_Shadow_DeathPact",
    ["sync"]         = "Interface\\Icons\\Spell_Shadow_MindTwisting",
    ["theme"]        = "Interface\\Icons\\Spell_Shadow_AntiShadow",
}

sfui.options.DEFAULT_TAB_ICONS = DEFAULT_TAB_ICONS

local _loaded = false
sfui.options._pendingTabs = sfui.options._pendingTabs or {}

local function EnsureOptionsLoaded()
    if _loaded or sfui.options._realLoaded then
        _loaded = true
        return true
    end
    local loadFn = (_G.C_AddOns and _G.C_AddOns.LoadAddOn) or _G.LoadAddOn
    if loadFn then
        local ok = loadFn("sfui_options")
        if ok and sfui.options._realLoaded then
            _loaded = true
            return true
        end
    end
    return sfui.options._realLoaded == true
end
sfui.options.EnsureLoaded = EnsureOptionsLoaded

function sfui.options.RegisterTab(tabDef)
    if not tabDef or not tabDef.id then return end
    table_insert(sfui.options._pendingTabs, tabDef)
end

local function stub_get_tabs()
    if EnsureOptionsLoaded() and sfui.options._realLoaded and sfui.options.GetRegisteredTabs ~= stub_get_tabs then
        return sfui.options.GetRegisteredTabs()
    end
    return {}
end
sfui.options.GetRegisteredTabs = stub_get_tabs

function sfui.options.GetTabIcon(tabID)
    if not tabID then return nil end
    for i = 1, #sfui.options._pendingTabs do
        local t = sfui.options._pendingTabs[i]
        if t.id == tabID and t.icon then
            return t.icon
        end
    end
    return DEFAULT_TAB_ICONS[tabID]
end

function sfui.options.notify_setting_changed(moduleName, key, value)
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_SETTING_CHANGED", moduleName, key, value)
    end
end

function sfui.options.notify_spec_colors_updated()
    if sfui.colors and sfui.colors.invalidate_spec_color_cache then
        sfui.colors.invalidate_spec_color_cache()
    end
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_SPEC_COLORS_UPDATED")
    end
end

local function stub_open(tabName)
    if EnsureOptionsLoaded() and sfui.options._realOpen then
        return sfui.options._realOpen(tabName)
    end
end

local function stub_toggle(tabName)
    if EnsureOptionsLoaded() and sfui.options._realToggle then
        return sfui.options._realToggle(tabName)
    end
end

sfui.open_options_panel = stub_open
sfui.toggle_options_panel = stub_toggle
sfui.options.Open = stub_open
sfui.options.Toggle = stub_toggle
sfui.options.OpenTab = stub_open

local function register_blizzard_settings()
    if _G.Settings and _G.Settings.RegisterCanvasLayoutCategory and _G.Settings.RegisterAddOnCategory then
        local canvas = CreateFrame("Frame", "SFUIOptionsBlizzardCanvas", UIParent)
        canvas:Hide()

        local title = canvas:CreateFontString(nil, "ARTWORK", "SfuiFontNormalLarge")
        title:SetPoint("TOPLEFT", 16, -16)
        title:SetText("|cff6600ffsf|rui")

        local desc = canvas:CreateFontString(nil, "ARTWORK", "SfuiFontHighlight")
        desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
        desc:SetText("modular and dynamic ui for world of warcraft.")

        local openBtn = CreateFrame("Button", nil, canvas, "UIPanelButtonTemplate")
        openBtn:SetSize(180, 26)
        openBtn:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -20)
        openBtn:SetText("open sfui options")
        openBtn:SetScript("OnClick", function()
            if _G.SettingsPanel and _G.SettingsPanel:IsShown() then
                _G.SettingsPanel:Hide()
            end
            if sfui.open_options_panel then
                sfui.open_options_panel()
            end
        end)

        local category = _G.Settings.RegisterCanvasLayoutCategory(canvas, "SFUI")
        _G.Settings.RegisterAddOnCategory(category)
    end
end

if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_LOGIN", register_blizzard_settings)
end
