sfui = sfui or {}
sfui.options = sfui.options or {}

local common = sfui.common
local _G = _G
local tonumber, tostring, pairs, ipairs = _G.tonumber, _G.tostring, _G.pairs, _G.ipairs
local GetCVar = _G.GetCVar
local SetCVar = _G.SetCVar
local C_CVar = _G.C_CVar

local defaultCVars = {
    enableFloatingCombatText = "1",
    floatingCombatTextCombatDamage = "1",
    floatingCombatTextCombatLogPeriodicSpells = "1",
    floatingCombatTextCombatHealing = "1",
    floatingCombatTextPetMeleeDamage = "1",
    floatingCombatTextPetSpellDamage = "1",
    floatingCombatTextDodgeParryMiss_v2 = "1",
    floatingCombatTextDamageReduction_v2 = "0",
    floatingCombatTextEnergyGains_v2 = "0",
    floatingCombatTextAuras_v2 = "1",
    floatingCombatTextCombatState_v2 = "0",
    floatingCombatTextReactives_v2 = "1",
    floatingCombatTextLowManaHealth_v2 = "1",
    floatingCombatTextRepChanges_v2 = "0",
    floatingCombatTextHonorGains_v2 = "0",
    floatingCombatTextComboPoints_v2 = "0",
    floatingCombatTextFloatMode_v2 = "1",
    WorldTextScale = "1",
}

local cvar_counterparts = {
    ["floatingCombatTextCombatDamage"] = "floatingCombatTextCombatDamage_v2",
    ["floatingCombatTextCombatDamage_v2"] = "floatingCombatTextCombatDamage",
    ["floatingCombatTextCombatLogPeriodicSpells"] = "floatingCombatTextCombatLogPeriodicSpells_v2",
    ["floatingCombatTextCombatLogPeriodicSpells_v2"] = "floatingCombatTextCombatLogPeriodicSpells",
    ["floatingCombatTextCombatHealing"] = "floatingCombatTextCombatHealing_v2",
    ["floatingCombatTextCombatHealing_v2"] = "floatingCombatTextCombatHealing",
    ["floatingCombatTextDodgeParryMiss"] = "floatingCombatTextDodgeParryMiss_v2",
    ["floatingCombatTextDodgeParryMiss_v2"] = "floatingCombatTextDodgeParryMiss",
    ["floatingCombatTextDamageReduction"] = "floatingCombatTextDamageReduction_v2",
    ["floatingCombatTextDamageReduction_v2"] = "floatingCombatTextDamageReduction",
    ["floatingCombatTextEnergyGains"] = "floatingCombatTextEnergyGains_v2",
    ["floatingCombatTextEnergyGains_v2"] = "floatingCombatTextEnergyGains",
    ["floatingCombatTextAuras"] = "floatingCombatTextAuras_v2",
    ["floatingCombatTextAuras_v2"] = "floatingCombatTextAuras",
    ["floatingCombatTextCombatState"] = "floatingCombatTextCombatState_v2",
    ["floatingCombatTextCombatState_v2"] = "floatingCombatTextCombatState",
}

local function set_cvar(cvar, val)
    local counterpart = cvar_counterparts[cvar]
    local valStr = tostring(val)
    if sfui.common and sfui.common.set_cvar then
        sfui.common.set_cvar(cvar, valStr)
        if counterpart then
            sfui.common.set_cvar(counterpart, valStr)
        end
    elseif (not InCombatLockdown or not InCombatLockdown()) then
        local set = (C_CVar and C_CVar.SetCVar) or SetCVar
        if set then
            set(cvar, valStr)
            if counterpart then pcall(set, counterpart, valStr) end
        end
    end
    if SfuiDB then
        local dbVal = (val == "1" or val == "0") and (val == "1") or val
        SfuiDB[cvar] = dbVal
        if counterpart then
            SfuiDB[counterpart] = dbVal
        end
    end
end

local function get_cvar(cvar)
    local val
    if sfui.common and sfui.common.get_cvar then
        val = sfui.common.get_cvar(cvar)
    else
        local get = (C_CVar and C_CVar.GetCVar) or GetCVar
        val = get and get(cvar)
    end
    if (val == nil or val == "") and cvar_counterparts[cvar] then
        local alt = cvar_counterparts[cvar]
        if sfui.common and sfui.common.get_cvar then
            val = sfui.common.get_cvar(alt)
        else
            local get = (C_CVar and C_CVar.GetCVar) or GetCVar
            val = get and get(alt)
        end
    end
    return val
end

local refreshTabUI = nil

sfui.options.RegisterTab({
    id = "combattext",
    name = "combat text",
    icon = "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
    resetDefaults = function()
        for cvar, val in pairs(defaultCVars) do
            set_cvar(cvar, val)
        end
        if refreshTabUI then
            refreshTabUI()
        end
    end,
    onShow = function()
        if refreshTabUI then
            refreshTabUI()
        end
    end,
    build = function(sct_panel)
        local ui = sfui.options.ui
        local create_cvar_checkbox = common.create_cvar_checkbox

        local SECTION_GAP = 22
        local ITEM_GAP = 6

        local childControls = {}
        local allCheckboxes = {}

        local function registerChild(ctrl)
            childControls[#childControls + 1] = ctrl
            return ctrl
        end

        local function registerCheckbox(cb)
            allCheckboxes[#allCheckboxes + 1] = cb
            return cb
        end

        -- ── Column 1: Damage, Healing & Pets ─────────────────────────────────
        local dmg_header = ui.section(sct_panel, "damage, healing & pets")

        local master_cb = ui.checkbox(sct_panel, "enable floating combat text", function()
            return get_cvar("enableFloatingCombatText") == "1"
        end, function(checked)
            set_cvar("enableFloatingCombatText", checked and "1" or "0")
            if refreshTabUI then refreshTabUI() end
        end, "master toggle for blizzard's floating combat text engine.")
        master_cb:SetPoint("TOPLEFT", dmg_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)
        registerCheckbox(master_cb)

        local damage_cb = registerChild(registerCheckbox(create_cvar_checkbox(sct_panel, "show damage",
            "floatingCombatTextCombatDamage", "toggles display of damage numbers over targets.")))
        damage_cb:SetPoint("TOPLEFT", master_cb, "BOTTOMLEFT", 0, -ITEM_GAP)

        local periodic_cb = registerChild(registerCheckbox(create_cvar_checkbox(sct_panel, "show periodic damage (dots)",
            "floatingCombatTextCombatLogPeriodicSpells", "toggles display of periodic damage (dots) numbers.")))
        periodic_cb:SetPoint("TOPLEFT", damage_cb, "BOTTOMLEFT", 0, -ITEM_GAP)

        local healing_cb = registerChild(registerCheckbox(create_cvar_checkbox(sct_panel, "show healing",
            "floatingCombatTextCombatHealing", "toggles display of healing numbers over targets.")))
        healing_cb:SetPoint("TOPLEFT", periodic_cb, "BOTTOMLEFT", 0, -ITEM_GAP)

        local pet_melee_cb = registerChild(registerCheckbox(create_cvar_checkbox(sct_panel, "show pet melee damage",
            "floatingCombatTextPetMeleeDamage", "toggles display of pet melee damage numbers.")))
        pet_melee_cb:SetPoint("TOPLEFT", healing_cb, "BOTTOMLEFT", 0, -ITEM_GAP)

        local pet_spell_cb = registerChild(registerCheckbox(create_cvar_checkbox(sct_panel, "show pet spell damage",
            "floatingCombatTextPetSpellDamage", "toggles display of pet spell damage numbers.")))
        pet_spell_cb:SetPoint("TOPLEFT", pet_melee_cb, "BOTTOMLEFT", 0, -ITEM_GAP)

        -- ── Column 1 (Bottom): Display & Animation ───────────────────────────
        local display_header = ui.section(sct_panel, "display & animation", pet_spell_cb, -SECTION_GAP)

        local float_label = ui.desc(sct_panel, "scroll style", display_header, ui.GAP_HEADER)

        local floatModeOptions = {
            { text = "scroll up", value = "1" },
            { text = "scroll down", value = "2" },
            { text = "arc / fountain", value = "3" },
        }
        local float_dd = ui.dropdown(sct_panel, floatModeOptions, function(val)
            set_cvar("floatingCombatTextFloatMode_v2", val)
        end, get_cvar("floatingCombatTextFloatMode_v2") or "1", "md")
        float_dd:SetPoint("TOPLEFT", float_label, "BOTTOMLEFT", 0, -4)
        float_dd.tooltip = "direction and trajectory of floating combat text numbers."
        registerChild(float_dd)

        local scale_slider = ui.slider(sct_panel, "world combat text scale", function()
            return tonumber(get_cvar("WorldTextScale")) or 1.0
        end, 0.5, 2.5, 0.1, function(val)
            set_cvar("WorldTextScale", string.format("%.1f", val))
        end, "adjusts the font size and scale of combat text numbers floating in the 3d world.")
        scale_slider:SetPoint("TOPLEFT", float_dd, "BOTTOMLEFT", 0, -14)
        registerChild(scale_slider)

        -- ── Column 2: Combat Events & Auras ──────────────────────────────────
        local events_header = ui.section(sct_panel, "combat events & auras")
        events_header:ClearAllPoints()
        events_header:SetPoint("LEFT", dmg_header, "LEFT", ui.COL2_X, 0)

        local eventSpecs = {
            { "show dodge/parry/miss",      "floatingCombatTextDodgeParryMiss_v2",   "toggles display of avoidances." },
            { "show resist/block/absorb",   "floatingCombatTextDamageReduction_v2",  "toggles display of damage reduction." },
            { "show energy gains/runes",    "floatingCombatTextEnergyGains_v2",      "toggles display of energy gains and runes." },
            { "show auras",                 "floatingCombatTextAuras_v2",            "toggles display of aura gains/losses." },
            { "show spell procs / reactive","floatingCombatTextReactives_v2",        "toggles display of spell procs and reactive ability alerts." },
            { "show low health/mana alerts","floatingCombatTextLowManaHealth_v2",    "toggles alerts when your health or mana falls to critical levels." },
            { "show combat state",          "floatingCombatTextCombatState_v2",      "toggles display of entering/leaving combat notifications." },
            { "show combo points",          "floatingCombatTextComboPoints_v2",      "toggles display of combo point gains." },
            { "show reputation changes",    "floatingCombatTextRepChanges_v2",       "toggles display of reputation gains and losses." },
            { "show honor gains",           "floatingCombatTextHonorGains_v2",       "toggles display of honor earned in pvp." },
        }
        local prevEvt = events_header
        for i = 1, #eventSpecs do
            local sp = eventSpecs[i]
            local cb = registerChild(registerCheckbox(create_cvar_checkbox(sct_panel, sp[1], sp[2], sp[3])))
            cb:SetPoint("TOPLEFT", prevEvt, "BOTTOMLEFT", 0, (i == 1) and ui.GAP_HEADER or -ITEM_GAP)
            prevEvt = cb
        end

        -- ── Master Toggle State Synchronization ──────────────────────────────
        local function UpdateChildStates()
            local masterEnabled = (get_cvar("enableFloatingCombatText") == "1")
            local alpha = masterEnabled and 1.0 or 0.35

            float_label:SetAlpha(alpha)

            for _, ctrl in ipairs(childControls) do
                ctrl:SetAlpha(alpha)
                if ctrl.EnableMouse then
                    ctrl:EnableMouse(masterEnabled)
                end
                if ctrl.slider and ctrl.slider.EnableMouse then
                    ctrl.slider:EnableMouse(masterEnabled)
                end
                if ctrl.editbox and ctrl.editbox.EnableMouse then
                    ctrl.editbox:EnableMouse(masterEnabled)
                end
            end
        end

        refreshTabUI = function()
            for _, cb in ipairs(allCheckboxes) do
                local onShow = cb:GetScript("OnShow")
                if onShow then
                    pcall(onShow, cb)
                end
            end

            local mode = get_cvar("floatingCombatTextFloatMode_v2") or "1"
            if float_dd.SetSelectedValue then
                float_dd:SetSelectedValue(mode)
            end

            local scaleVal = tonumber(get_cvar("WorldTextScale")) or 1.0
            if scale_slider.slider then
                scale_slider.slider:SetValue(scaleVal)
            end
            if scale_slider.editbox then
                scale_slider.editbox:SetText(string.format("%.1f", scaleVal))
            end

            UpdateChildStates()
        end

        refreshTabUI()
    end,
})
