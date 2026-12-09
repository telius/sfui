sfui = sfui or {}
sfui.options = sfui.options or {}

local _G = _G
local type, pairs = _G.type, _G.pairs

local refreshTabUI = nil

local _, playerClass = _G.UnitClass("player")
local isHunterClass = (playerClass == "HUNTER")
local isCamelotOrClassic = sfui.isClassicClient

sfui.options.RegisterTab({
    id = "experience",
    name = "experience",
    icon = "Interface\\Icons\\Spell_DeathKnight_EmpowerRuneblade",
    resetDefaults = function()
        local defaults = sfui.config and sfui.config.experience
        if defaults then
            for k, v in pairs(defaults) do
                if type(v) == "table" then
                    local copy = {}
                    for subK, subV in pairs(v) do copy[subK] = subV end
                    sfui.db.Set("experience", k, copy)
                else
                    sfui.db.Set("experience", k, v)
                end
            end
            if sfui.experience and sfui.experience.ResetPosition then
                sfui.experience.ResetPosition()
            end
            if sfui.experience and sfui.experience.Update then
                sfui.experience.Update()
            end
            if refreshTabUI then
                refreshTabUI()
            end
        end
    end,
    onShow = function()
        if refreshTabUI then
            refreshTabUI()
        end
    end,
    build = function(exp_panel)
        local ui = sfui.options.ui
        local grp = ui.create_refresh_group(exp_panel, "experience")

        local function reg(ctrl)
            return grp:add(ctrl)
        end

        -- Header & Description
        local header = ui.title(exp_panel, "experience & reputation bar")
        local info = ui.desc(exp_panel,
            "multi-layer flat status bar tracking experience, rested bonus, completed quest turn-ins, and reputation progress.",
            header, -8, true)

        local tips = ui.hint(exp_panel,
            "|cff00ffffhover|r: detailed progress & session analytics card  •  |cff00ffffshift+click|r: share progress to chat\n" ..
            "|cff00ffffright-click|r: open experience settings  •  |cff00ffffunlock button|r: drag to reposition",
            info, -8, true)

        -- ─────────────────────────────────────────────────────────────────────
        -- Quick Action Buttons
        -- ─────────────────────────────────────────────────────────────────────
        local function getModeText()
            local mode = (sfui.experience and sfui.experience.GetBarMode and sfui.experience.GetBarMode()) or "XP"
            if mode == "DUAL" then
                return "bar mode: dual stacked"
            elseif mode == "REP" then
                return "bar mode: single (rep)"
            elseif mode == "LEGACY" then
                return "bar mode: single (legacy)"
            else
                return "bar mode: single (xp)"
            end
        end

        local unlock_btn = sfui.options.create_movers_toggle_button(exp_panel, {
            experience_fallback = true,
            on_toggle = function()
                grp:refresh()
            end,
        })
        unlock_btn:SetPoint("TOPLEFT", tips, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        local reset_pos_btn = ui.button(exp_panel, "reset position", "md", function()
            if sfui.experience and sfui.experience.ResetPosition then
                sfui.experience.ResetPosition()
            end
        end)
        reset_pos_btn:SetPoint("LEFT", unlock_btn, "RIGHT", 10, 0)

        local toggle_mode_btn = ui.button(exp_panel, getModeText(), "lg", function()
            if sfui.experience and sfui.experience.CycleBarMode then
                sfui.experience.CycleBarMode()
                grp:refresh()
            end
        end)
        toggle_mode_btn:SetPoint("LEFT", reset_pos_btn, "RIGHT", 10, 0)

        -- ─────────────────────────────────────────────────────────────────────
        -- Column 1 (Left): General Settings, Leveling & Pet Progress
        -- ─────────────────────────────────────────────────────────────────────
        local general_header = ui.section(exp_panel, "general settings", unlock_btn, ui.GAP_SECTION)

        local enable_cb = reg(ui.checkbox(exp_panel, "enable experience bar", function()
            local showXP = sfui.db.Get("experience", "showXP", nil)
            if showXP ~= nil then return showXP end
            return sfui.db.Get("experience", "enabled", true)
        end, function(checked)
            sfui.db.Set("experience", "showXP", checked)
            if checked then
                sfui.db.Set("experience", "enabled", true)
            end
            grp:refresh()
        end, "show or hide the player experience status bar."))
        enable_cb:SetPoint("TOPLEFT", general_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local blizz_cb = reg(ui.db_checkbox(exp_panel, "experience", "hideBlizzardBar",
            "suppress default blizzard bar", true,
            "safely hides blizzard's native status tracking bar manager without taint."))
        blizz_cb:SetPoint("TOPLEFT", enable_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local combat_cb = reg(ui.db_checkbox(exp_panel, "experience", "hideInCombat",
            "hide bar during combat", false,
            "hides the experience bar completely while in combat to reduce clutter."))
        combat_cb:SetPoint("TOPLEFT", blizz_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local float_cb = reg(ui.db_checkbox(exp_panel, "experience", "showFloatingText",
            "floating combat xp gain text", true,
            "animates smooth floating text (+xp) above the bar whenever experience is gained from kills or quests."))
        float_cb:SetPoint("TOPLEFT", combat_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        -- Section 2: Experience & Leveling Progress
        local exp_prog_header = ui.section(exp_panel, "experience & leveling progress", float_cb, -16)

        local class_col_cb = reg(ui.db_checkbox(exp_panel, "experience", "useClassColor",
            "use class / spec color for active xp", false,
            "colors the main xp bar dynamically using your class or specialization color (disabled by default)."))
        class_col_cb:SetPoint("TOPLEFT", exp_prog_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local rested_cb = reg(ui.db_checkbox(exp_panel, "experience", "showRested",
            "show rested xp bonus layer", true,
            "displays a soft cyan fill extending past your current progress showing banked rested xp."))
        rested_cb:SetPoint("TOPLEFT", class_col_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local quest_cb = reg(ui.db_checkbox(exp_panel, "experience", "showQuestPreview",
            "show completed quest xp preview", true,
            "displays an amber fill showing how much progress you will jump when turning in completed quests in your log."))
        quest_cb:SetPoint("TOPLEFT", rested_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local ticks_cb = reg(ui.checkbox(exp_panel, "show 20-segment tick dividers", function()
            return sfui.db.Get("experience", "showTicks", false)
        end, function(checked)
            if SfuiDB then
                SfuiDB._expCustomizedTicks = true
            end
            sfui.db.Set("experience", "showTicks", checked)
        end, "overlays subtle vertical hash lines every 5% for classic segment orientation."))
        ticks_cb:SetPoint("TOPLEFT", quest_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local rate_cb = reg(ui.db_checkbox(exp_panel, "experience", "showRate",
            "show session rate (xp/hr)", true,
            "displays your current session experience rate on the right side of the bar."))
        rate_cb:SetPoint("TOPLEFT", ticks_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local ttl_cb = reg(ui.db_checkbox(exp_panel, "experience", "showTTL",
            "show estimated time-to-level (ttl)", true,
            "displays estimated time until next level on the left side of the bar."))
        ttl_cb:SetPoint("TOPLEFT", rate_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        if isHunterClass and isCamelotOrClassic then
            local pet_header = ui.section(exp_panel, "hunter pet tracking", ttl_cb, -16)

            local pet_always_cb = reg(ui.db_checkbox(exp_panel, "experience", "petBarAlwaysShow",
                "always show pet experience bar", false,
                "keeps the pet status bar visible even when your pet is at capped xp, max loyalty, and 0 unspent training points."))
            pet_always_cb:SetPoint("TOPLEFT", pet_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)
        end

        -- ─────────────────────────────────────────────────────────────────────
        -- Column 2 (Right): Reputation Tracking & Dimensions
        -- ─────────────────────────────────────────────────────────────────────
        local rep_header = ui.section(exp_panel, "reputation & faction tracking")
        rep_header:ClearAllPoints()
        rep_header:SetPoint("TOPLEFT", general_header, "TOPLEFT", ui.COL2_X, 0)

        local rep_enable_cb = reg(ui.checkbox(exp_panel, "enable reputation bar", function()
            local repEnabled = sfui.db.Get("experience", "repEnabled", nil)
            if repEnabled ~= nil then return repEnabled end
            return not sfui.db.Get("experience", "repDisabled", false)
        end, function(checked)
            sfui.db.Set("experience", "repEnabled", checked)
            sfui.db.Set("experience", "repDisabled", not checked)
            if checked then
                sfui.db.Set("experience", "enabled", true)
                if sfui.db.Get("experience", "repOnlyAtMaxLevel", false) then
                    sfui.db.Set("experience", "repOnlyAtMaxLevel", false)
                    if SfuiDB then SfuiDB._expCustomizedRepMaxLevel = true end
                end
            end
            grp:refresh()
        end, "show or hide the reputation status bar."))
        rep_enable_cb:SetPoint("TOPLEFT", rep_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local rep_max_level_cb = reg(ui.checkbox(exp_panel, "only show reputation bar at max level",
            function()
                return sfui.db.Get("experience", "repOnlyAtMaxLevel", true)
            end, function(checked)
            sfui.db.Set("experience", "repOnlyAtMaxLevel", checked)
            if SfuiDB then SfuiDB._expCustomizedRepMaxLevel = true end
            grp:refresh()
        end,
            "hides the reputation bar while leveling, and only displays it at maximum level or when xp is disabled. tracking a reputation in the faction pane will automatically re-enable this bar."))
        rep_max_level_cb:SetPoint("TOPLEFT", rep_enable_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local rep_auto_cb = reg(ui.db_checkbox(exp_panel, "experience", "autoReputation",
            "auto-switch to reputation at max level", true,
            "automatically switches the bar to tracked reputation or major faction renown when at maximum level."))
        rep_auto_cb:SetPoint("TOPLEFT", rep_max_level_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local dual_cb = reg(ui.checkbox(exp_panel, "enable dual stacked bars (xp & rep together)",
            function()
                return sfui.db.Get("experience", "showDualBars", true)
            end, function(checked)
            sfui.db.Set("experience", "showDualBars", checked)
            grp:refresh()
        end,
            "docks the reputation bar directly with the experience bar so you can track both simultaneously. uncheck to use single-bar mode."))
        dual_cb:SetPoint("TOPLEFT", rep_auto_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local rep_top_cb = reg(ui.db_checkbox(exp_panel, "experience", "repOnTop",
            "dock reputation bar on top (above xp)", true,
            "when checked, the reputation bar stacks directly on top of the xp bar. when unchecked, it stacks below."))
        rep_top_cb:SetPoint("TOPLEFT", dual_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local rep_gain_cb = reg(ui.checkbox(exp_panel, "auto-switch to gained reputation", function()
            return sfui.db.Get("experience", "autoSwitchRepOnGain", true)
        end, function(checked)
            sfui.db.Set("experience", "autoSwitchRepOnGain", checked)
            if SfuiDB then SfuiDB._expCustomizedAutoSwitchRep = true end
            if checked and sfui.db.Get("experience", "repDisabled", false) then
                sfui.db.Set("experience", "repDisabled", false)
                sfui.db.Set("experience", "repEnabled", true)
            end
            grp:refresh()
        end,
            "automatically activates and switches the watched reputation bar to any faction whenever reputation is gained."))
        rep_gain_cb:SetPoint("TOPLEFT", rep_top_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local lastRepAnchor = rep_gain_cb
        local isCamelotClient = sfui.compat.is_camelot_client()
            or (sfui.experience and sfui.experience.challenges and ((sfui.experience.challenges.IsSupported and sfui.experience.challenges.IsSupported()) or (sfui.experience.challenges.IsAvailable and sfui.experience.challenges.IsAvailable())))
        if isCamelotClient then
            local legacy_cb = reg(ui.checkbox(exp_panel, "track legacy challenges progress", function()
                return sfui.db.Get("experience", "trackLegacy", false)
            end, function(checked)
                sfui.db.Set("experience", "trackLegacy", checked)
                if SfuiDB then SfuiDB._expCustomizedTrackLegacy = true end
            end, "camelot only: tracks legacy challenges and points progress on the status bar."))
            legacy_cb:SetPoint("TOPLEFT", rep_gain_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local legacy_bar_cb = reg(ui.checkbox(exp_panel, "show dedicated legacy challenges bar",
                function()
                    return sfui.db.Get("experience", "showChallengesBar", false)
                end, function(checked)
                sfui.db.Set("experience", "showChallengesBar", checked)
                if SfuiDB then SfuiDB._expCustomizedChallengesBar = true end
            end, "camelot only: displays an emerald status bar docked above the experience and reputation bars."))
            legacy_bar_cb:SetPoint("TOPLEFT", legacy_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)
            lastRepAnchor = legacy_bar_cb
        end

        -- Section 4: Dimensions & Text Display
        local dim_header = ui.section(exp_panel, "dimensions & text display", lastRepAnchor, -14)

        local width_slider = reg(ui.slider(exp_panel, "bar width (pixels)", function()
            return sfui.db.Get("experience", "width", 460)
        end, 200, 1200, 10, function(val)
            sfui.db.Set("experience", "width", val)
        end, "width of the experience bar in pixels."))
        width_slider:SetPoint("TOPLEFT", dim_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local height_slider = reg(ui.slider(exp_panel, "xp bar height (pixels)", function()
            return sfui.db.Get("experience", "height", 8)
        end, 6, 32, 1, function(val)
            sfui.db.Set("experience", "height", val)
        end, "thickness / height of the experience status bar in pixels."))
        height_slider:SetPoint("TOPLEFT", width_slider, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        local rep_height_slider = reg(ui.slider(exp_panel, "reputation bar height (pixels)",
            function()
                return sfui.db.Get("experience", "repHeight", 8)
            end, 6, 32, 1, function(val)
            sfui.db.Set("experience", "repHeight", val)
        end, "thickness / height of the stacked reputation status bar in pixels."))
        rep_height_slider:SetPoint("TOPLEFT", height_slider, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        local lastHeightAnchor = rep_height_slider
        if isCamelotClient then
            local challenges_height_slider = reg(ui.slider(exp_panel, "challenges bar height (pixels)", function()
                return sfui.db.Get("experience", "challengesHeight", 12)
            end, 6, 32, 1, function(val)
                sfui.db.Set("experience", "challengesHeight", val)
            end, "thickness / height of the stacked legacy challenges status bar in pixels."))
            challenges_height_slider:SetPoint("TOPLEFT", rep_height_slider, "BOTTOMLEFT", 0, ui.GAP_CTRL)
            lastHeightAnchor = challenges_height_slider
        end

        if isHunterClass and isCamelotOrClassic then
            local pet_height_slider = reg(ui.slider(exp_panel, "pet bar height (pixels)", function()
                return sfui.db.Get("experience", "petHeight", 10)
            end, 6, 32, 1, function(val)
                sfui.db.Set("experience", "petHeight", val)
            end, "thickness / height of the stacked hunter pet status bar in pixels."))
            pet_height_slider:SetPoint("TOPLEFT", lastHeightAnchor, "BOTTOMLEFT", 0, ui.GAP_CTRL)
            lastHeightAnchor = pet_height_slider
        end

        local vis_label = ui.label(exp_panel, "text visibility mode:", lastHeightAnchor, -14)
        local vis_dropdown = ui.dropdown(exp_panel, {
            { text = "always visible", value = "ALWAYS" },
            { text = "mouseover only", value = "MOUSEOVER" },
            { text = "never (hidden)", value = "NEVER" },
        }, function(val)
            sfui.db.Set("experience", "showText", val)
        end, sfui.db.Get("experience", "showText", "MOUSEOVER"), "lg")
        vis_dropdown:SetPoint("TOPLEFT", vis_label, "BOTTOMLEFT", 0, -6)

        local format_label = ui.label(exp_panel, "center text format:", vis_dropdown, -14)
        local format_dropdown = ui.dropdown(exp_panel, {
            { text = "current / max (percentage)",  value = "PERCENT_CURRENT" },
            { text = "percentage only",             value = "PERCENT" },
            { text = "remaining to level",          value = "REMAINING" },
            { text = "raw numbers (current / max)", value = "FRACTION" },
        }, function(val)
            sfui.db.Set("experience", "textFormat", val)
        end, sfui.db.Get("experience", "textFormat", "PERCENT_CURRENT"), "lg")
        format_dropdown:SetPoint("TOPLEFT", format_label, "BOTTOMLEFT", 0, -6)

        grp:add_fn(function()
            if vis_dropdown and vis_dropdown.SetSelectedValue then
                vis_dropdown:SetSelectedValue(sfui.db.Get("experience", "showText", "MOUSEOVER"))
            end
            if format_dropdown and format_dropdown.SetSelectedValue then
                format_dropdown:SetSelectedValue(sfui.db.Get("experience", "textFormat", "PERCENT_CURRENT"))
            end
            if unlock_btn and unlock_btn.RefreshMoversText then
                unlock_btn:RefreshMoversText()
            end
            if toggle_mode_btn and toggle_mode_btn.SetText then
                toggle_mode_btn:SetText(getModeText())
            end
        end)

        refreshTabUI = function()
            grp:refresh()
        end

        if exp_panel.SetContentHeight then
            exp_panel:SetContentHeight(840)
        end
    end,
})
