local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local common = sfui.common

local CreateFrame = _G.CreateFrame
local isClassic = (sfui.compat and sfui.compat.is_classic)

sfui.options.RegisterTab({
    id = "automation",
    name = "automation",
    icon = "Interface\\Icons\\Spell_Shadow_SoulLeech_3",
    build = function(automation_panel, tab_button, options_frame)
        local ui = sfui.options.ui
        local COL2_X = ui.COL2_X

        -- ── 1. General Automation ─────────────────────────────────────────────
        local general_header = ui.section(automation_panel, "general automation")

        local auto_role_cb = ui.checkbox(automation_panel, "auto confirm role checks", "auto_role_check", nil,
            "automatically selects and accepts the role check when a group leader signs up.")
        auto_role_cb:SetPoint("TOPLEFT", general_header, "BOTTOMLEFT", 0, -10)

        local auto_sell_cb = ui.checkbox(automation_panel, "auto-sell greys", "autoSellGreys", nil,
            "automatically sells all grey items when opening a merchant.")
        auto_sell_cb:SetPoint("LEFT", auto_role_cb, "LEFT", COL2_X, 0)

        local auto_sign_cb = ui.checkbox(automation_panel, "auto sign lfg", "auto_sign_lfg", nil,
            "enables double-click signing for premade groups in the lfg tool. hold shift to bypass.")
        auto_sign_cb:SetPoint("TOPLEFT", auto_role_cb, "BOTTOMLEFT", 0, -10)

        local auto_repair_cb = ui.checkbox(automation_panel, "auto-repair", "autoRepair", nil,
            "automatically repairs gear (guild first, skips if blacksmith hammer available). aborted if cost exceeds 5,000g to protect against item scaling bugs.")
        auto_repair_cb:SetPoint("LEFT", auto_sign_cb, "LEFT", COL2_X, 0)

        local last_general_anchor

        if SfuiDB.tooltipAltIDs == nil then SfuiDB.tooltipAltIDs = true end
        local auto_alt_ids_cb = ui.checkbox(automation_panel, "hold alt for item / spell / quest id", "tooltipAltIDs", nil,
            "shows item id, spell id, or quest id at the bottom of tooltips while holding the alt key.")

        if SfuiDB.trainAllButton == nil then SfuiDB.trainAllButton = true end
        local train_all_cb = ui.checkbox(automation_panel, "train all button", "trainAllButton", function()
            if sfui.automation and sfui.automation.apply_train_all_button then
                sfui.automation.apply_train_all_button()
            end
        end, "adds a train all button to class and profession trainer windows to learn all affordable skills in one click.")

        if sfui.isCamelot or sfui.isClassic or isClassic then
            if SfuiDB.autoRankUp == nil then SfuiDB.autoRankUp = true end
            local auto_rankup_cb = ui.checkbox(automation_panel, "auto spell rank-up", "autoRankUp", function(checked)
                if sfui.rankup and sfui.rankup.OnSettingsChanged then
                    sfui.rankup.OnSettingsChanged()
                end
                if checked and sfui.rankup and sfui.rankup.ScanAndUpgrade then
                    sfui.rankup.ScanAndUpgrade(true)
                end
            end, "automatically replaces lower-rank player and pet spells on live, dual-spec, and saved preset bars when learning new ranks.")
            auto_rankup_cb:SetPoint("TOPLEFT", auto_sign_cb, "BOTTOMLEFT", 0, -10)
            auto_alt_ids_cb:SetPoint("LEFT", auto_rankup_cb, "LEFT", COL2_X, 0)
            train_all_cb:SetPoint("TOPLEFT", auto_rankup_cb, "BOTTOMLEFT", 0, -10)

            local rankup_all_btn = ui.button(automation_panel, "rank-up all bars & presets", "lg", function()
                if sfui.rankup and sfui.rankup.UpgradeAllBarsAndPresets then
                    sfui.rankup.UpgradeAllBarsAndPresets()
                end
            end)
            rankup_all_btn:SetPoint("LEFT", train_all_cb, "LEFT", COL2_X, 0)
            common.attach_tooltip(rankup_all_btn, "rank-up all bars & presets",
                "upgrades all lower-rank spells on your live action bars, dual-spec snapshots, shared bars, and saved presets to your highest known ranks.")
            last_general_anchor = train_all_cb
        else
            auto_alt_ids_cb:SetPoint("TOPLEFT", auto_sign_cb, "BOTTOMLEFT", 0, -10)
            train_all_cb:SetPoint("LEFT", auto_alt_ids_cb, "LEFT", COL2_X, 0)
            last_general_anchor = auto_alt_ids_cb
        end

        -- ── 2. Quest Automation ───────────────────────────────────────────────
        if SfuiDB.autoQuest == nil then SfuiDB.autoQuest = false end
        if SfuiDB.autoQuestReward == nil then SfuiDB.autoQuestReward = false end
        if SfuiDB.questRewardAdvisor == nil then SfuiDB.questRewardAdvisor = true end

        local quest_header = ui.section(automation_panel, "quest automation (hold shift to bypass)", last_general_anchor, -22)

        local auto_quest_cb = ui.checkbox(automation_panel, "auto-accept & turn-in quests", "autoQuest", function()
            if sfui.autoquest and sfui.autoquest.OnSettingsChanged then
                sfui.autoquest.OnSettingsChanged()
            end
        end, "automatically accepts quests, turns in quests without item rewards (or all quests when smart reward picking is enabled), and selects safe single-option gossip. works solo and in any group. hold shift to bypass.")
        auto_quest_cb:SetPoint("TOPLEFT", quest_header, "BOTTOMLEFT", 0, -10)

        local auto_quest_reward_cb = ui.checkbox(automation_panel, "auto-complete & pick best reward", "autoQuestReward", function()
            if sfui.autoquest and sfui.autoquest.OnSettingsChanged then
                sfui.autoquest.OnSettingsChanged()
            end
        end, "automatically completes quests with item rewards: grabs the highest equippable upgrade for your current spec, or the best gold reward if none upgrade. works solo and in any group. hold shift to cancel and choose manually.")
        auto_quest_reward_cb:SetPoint("LEFT", auto_quest_cb, "LEFT", COL2_X, 0)

        local quest_advisor_cb = ui.checkbox(automation_panel, "quest reward advisor badges", "questRewardAdvisor", function()
            if sfui.autoquest and sfui.autoquest.RefreshBadges then
                sfui.autoquest.RefreshBadges()
            end
        end, "shows upgrade (+x% upg / +x% off) and best gold badges on quest rewards in blizzard quest frames and dialogueui.")
        quest_advisor_cb:SetPoint("TOPLEFT", auto_quest_cb, "BOTTOMLEFT", 0, -10)

        -- ── 3. Bag Triage (Inventory Overflow) ────────────────────────────────
        local triage_header = ui.section(automation_panel, "bag triage & inventory overflow", quest_advisor_cb, -22)

        local triage_cb = ui.db_checkbox(automation_panel, "triage", "enabled", "enable bag triage", true,
            "prompts to delete lowest-value grey junk, food without well fed, and safe-to-delete white gear when regular inventory space reaches the free slot threshold.")
        triage_cb:SetPoint("TOPLEFT", triage_header, "BOTTOMLEFT", 0, -10)

        local triage_consumable_cb = ui.db_checkbox(automation_panel, "triage", "checkConsumables", "include food/water", true,
            "includes food items without well fed and outdated food/drink in the mixed vendor-value triage table.")
        triage_consumable_cb:SetPoint("LEFT", triage_cb, "LEFT", COL2_X, 0)

        local function GetTriageThresholdOptions()
            return {
                { text = "0 (bags full)", value = 0 },
                { text = "1 free slot", value = 1 },
                { text = "2 free slots", value = 2 },
            }
        end

        local defThresh = (sfui.config and sfui.config.triage and sfui.config.triage.threshold ~= nil) and sfui.config.triage.threshold or 1
        local curThreshold = sfui.db.Get("triage", "threshold", defThresh)
        if curThreshold == nil then curThreshold = defThresh end
        local initialVal = tonumber(curThreshold)
        if initialVal == nil then initialVal = defThresh end

        local _, triage_thresh_label = ui.labeled_dropdown(automation_panel, "trigger threshold:", GetTriageThresholdOptions, function(val)
            sfui.db.Set("triage", "threshold", tonumber(val) or 1)
            if sfui.triage and sfui.triage.EvaluateTriage then
                sfui.triage.EvaluateTriage()
            end
        end, initialVal, "sm", triage_cb, ui.GAP_CTRL)

        local triage_sound_cb = ui.db_checkbox(automation_panel, "triage", "soundAlert", "sound alert on prompt", true,
            "plays a subtle audio alert when a triage prompt is displayed.")
        triage_sound_cb:SetPoint("LEFT", triage_thresh_label, "LEFT", COL2_X, 0)

        local test_triage_btn = ui.button(automation_panel, "test preview", "sm", function(self)
            if sfui.triage and sfui.triage.ToggleTestMode then
                local active = sfui.triage.ToggleTestMode()
                self:SetText(active and "|cff00ff00hide test|r" or "test preview")
            end
        end)
        test_triage_btn:SetPoint("TOPLEFT", triage_thresh_label, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        -- ── 4. Dungeons, Raids & Grouping ─────────────────────────────────────
        local dungeon_header = ui.section(automation_panel, "dungeons, raids & grouping", test_triage_btn, -28)

        local auto_log_cb = ui.checkbox(automation_panel, "auto combat log", "autoCombatLog", function(checked)
            sfui.logs.set_enabled(checked)
        end, isClassic and "automatically start/stop advanced combat logging in selected instances." or "automatically start/stop advanced combat logging in mythic+, current raids, and rated pvp.")
        auto_log_cb:SetPoint("TOPLEFT", dungeon_header, "BOTTOMLEFT", 0, -10)

        local last_log_anchor
        if isClassic or sfui.isCamelot then
            local log_raid_cb = ui.checkbox(automation_panel, "log raids", function()
                return sfui.logs and sfui.logs.get_setting and sfui.logs.get_setting("logRaid")
            end, function(checked)
                if sfui.logs and sfui.logs.set_setting then sfui.logs.set_setting("logRaid", checked) end
            end, "enable auto combat logging inside raid instances.")
            log_raid_cb:SetPoint("TOPLEFT", auto_log_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local log_dungeon_cb = ui.checkbox(automation_panel, "log 5-man dungeons", function()
                return sfui.logs and sfui.logs.get_setting and sfui.logs.get_setting("logDungeon")
            end, function(checked)
                if sfui.logs and sfui.logs.set_setting then sfui.logs.set_setting("logDungeon", checked) end
            end, "enable auto combat logging inside 5-player party dungeons.")
            log_dungeon_cb:SetPoint("LEFT", log_raid_cb, "LEFT", COL2_X, 0)

            local log_delay_cb = ui.checkbox(automation_panel, "30s zone-out grace delay", function()
                return sfui.logs and sfui.logs.get_setting and sfui.logs.get_setting("delayStop")
            end, function(checked)
                if sfui.logs and sfui.logs.set_setting then sfui.logs.set_setting("delayStop", checked) end
            end, "waits 30 seconds after leaving an instance before stopping the log so corpse runs do not split logs.")
            log_delay_cb:SetPoint("TOPLEFT", log_raid_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)
            last_log_anchor = log_delay_cb
        else
            local log_mplus_cb = ui.checkbox(automation_panel, "log mythic+ & m0", function()
                return sfui.logs and sfui.logs.get_setting and sfui.logs.get_setting("log5pp")
            end, function(checked)
                if sfui.logs and sfui.logs.set_setting then sfui.logs.set_setting("log5pp", checked) end
            end, "enable auto combat logging in mythic+ keystones and seasonal mythic0 dungeons.")
            log_mplus_cb:SetPoint("TOPLEFT", auto_log_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local log_mythic_heroic_cb = ui.checkbox(automation_panel, "log heroic & mythic raids", function()
                return sfui.logs and sfui.logs.get_setting and (sfui.logs.get_setting("logMythic") or sfui.logs.get_setting("logHeroic"))
            end, function(checked)
                if sfui.logs and sfui.logs.set_setting then
                    sfui.logs.set_setting("logMythic", checked)
                    sfui.logs.set_setting("logHeroic", checked)
                end
            end, "enable auto combat logging in current-tier heroic and mythic raids (legacy transmog raids are skipped).")
            log_mythic_heroic_cb:SetPoint("LEFT", log_mplus_cb, "LEFT", COL2_X, 0)

            local log_normal_lfr_cb = ui.checkbox(automation_panel, "log normal & lfr raids", function()
                return sfui.logs and sfui.logs.get_setting and (sfui.logs.get_setting("logNormal") or sfui.logs.get_setting("logLFR"))
            end, function(checked)
                if sfui.logs and sfui.logs.set_setting then
                    sfui.logs.set_setting("logNormal", checked)
                    sfui.logs.set_setting("logLFR", checked)
                end
            end, "enable auto combat logging in current-tier normal and lfr raids.")
            log_normal_lfr_cb:SetPoint("TOPLEFT", log_mplus_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

            local log_delay_cb = ui.checkbox(automation_panel, "30s zone-out grace delay", function()
                return sfui.logs and sfui.logs.get_setting and sfui.logs.get_setting("delayStop")
            end, function(checked)
                if sfui.logs and sfui.logs.set_setting then sfui.logs.set_setting("delayStop", checked) end
            end, "waits 30 seconds after leaving an instance before stopping the log so corpse runs do not split logs.")
            log_delay_cb:SetPoint("LEFT", log_normal_lfr_cb, "LEFT", COL2_X, 0)
            last_log_anchor = log_normal_lfr_cb
        end

        local last_dungeon_anchor = last_log_anchor

        if not isClassic then
            if SfuiDB.keystoneReminder == nil then SfuiDB.keystoneReminder = true end
            local keystone_cb = ui.checkbox(automation_panel, "keystone location reminder", "keystoneReminder", nil,
                "prints the dungeon name and key level to chat when a mythic+ invite is accepted, and again when the group fills.")
            keystone_cb:SetPoint("LEFT", auto_log_cb, "LEFT", COL2_X, 0)

            if SfuiDB.autoLfgDungeonDefaults == nil then SfuiDB.autoLfgDungeonDefaults = true end
            local lfg_dungeon_cb = ui.checkbox(automation_panel, "lfg: auto m+ & competitive", "autoLfgDungeonDefaults", nil,
                "automatically selects mythic+ keystone difficulty and competitive playstyle when creating a dungeon group in group finder.")
            lfg_dungeon_cb:SetPoint("TOPLEFT", last_log_anchor, "BOTTOMLEFT", 0, -10)

            if SfuiDB.ahCurrentExpansionFilter == nil then SfuiDB.ahCurrentExpansionFilter = true end
            local ah_expansion_cb = ui.checkbox(automation_panel, "ah: current expansion only", "ahCurrentExpansionFilter", nil,
                "automatically enables the \"current expansion only\" filter every time you open the auction house.")
            ah_expansion_cb:SetPoint("LEFT", lfg_dungeon_cb, "LEFT", COL2_X, 0)

            if SfuiDB.autoDungeonPortalPopup == nil then SfuiDB.autoDungeonPortalPopup = true end
            local portal_popup_cb = ui.checkbox(automation_panel, "dungeon teleport popup", "autoDungeonPortalPopup", nil,
                "shows a clickable dungeon teleport popup when a mythic+ group is formed.")
            portal_popup_cb:SetPoint("TOPLEFT", lfg_dungeon_cb, "BOTTOMLEFT", 0, -10)

            local test_portal_btn = ui.button(automation_panel, "test preview", "sm", function()
                if sfui.portals then
                    sfui.portals.TestPortalPopup()
                end
            end)
            test_portal_btn:SetPoint("LEFT", portal_popup_cb, "LEFT", COL2_X, 0)

            if SfuiDB.portalPopupOnlyWhenFull == nil then SfuiDB.portalPopupOnlyWhenFull = true end
            local portal_full_cb = ui.checkbox(automation_panel, "only when group is full (5/5)", "portalPopupOnlyWhenFull", nil,
                "when enabled, the teleport popup only appears when the 5th member joins; otherwise it also shows immediately upon accepting an invite.")
            portal_full_cb:SetPoint("TOPLEFT", portal_popup_cb, "BOTTOMLEFT", 0, -10)

            local portal_x_slider = ui.slider(automation_panel, "teleport popup x:", "portalPopupX", -1000, 1000, 1, function()
                local portals = sfui.portals
                if portals and portals.UpdatePortalPopupPosition then
                    portals.UpdatePortalPopupPosition()
                end
            end, "horizontal offset from screen center", "md")
            portal_x_slider:SetPoint("TOPLEFT", portal_full_cb, "BOTTOMLEFT", 0, ui.GAP_CTRL)

            local portal_y_slider = ui.slider(automation_panel, "teleport popup y:", "portalPopupY", -1000, 1000, 1, function()
                local portals = sfui.portals
                if portals and portals.UpdatePortalPopupPosition then
                    portals.UpdatePortalPopupPosition()
                end
            end, "vertical offset from screen center", "md")
            portal_y_slider:SetPoint("LEFT", portal_x_slider, "LEFT", COL2_X, 0)

            local reset_portal_pos_btn = ui.button(automation_panel, "reset position", "md", function()
                local def = (sfui.config.portalPopup and sfui.config.portalPopup.defaultPosition) or { x = 0, y = 180 }
                SfuiDB.portalPopupX = def.x
                SfuiDB.portalPopupY = def.y
                portal_x_slider:SetSliderValue(def.x)
                portal_y_slider:SetSliderValue(def.y)
                local portals = sfui.portals
                if portals and portals.UpdatePortalPopupPosition then
                    portals.UpdatePortalPopupPosition()
                end
            end)
            reset_portal_pos_btn:SetPoint("TOPLEFT", portal_x_slider, "BOTTOMLEFT", 0, ui.GAP_CTRL)

            sfui.options = sfui.options or {}
            sfui.options.sync_portal_sliders = function(x, y)
                if portal_x_slider and portal_x_slider.SetSliderValue then
                    portal_x_slider:SetSliderValue(x)
                end
                if portal_y_slider and portal_y_slider.SetSliderValue then
                    portal_y_slider:SetSliderValue(y)
                end
            end

            last_dungeon_anchor = reset_portal_pos_btn
        end

        -- ── 5. Master's Hammer Settings (Retail Only) ─────────────────────────
        if not isClassic then
            local hammer_header = ui.section(automation_panel, "master's hammer settings", last_dungeon_anchor, -22)

            local enable_hammer_cb = ui.checkbox(automation_panel, "enable master's hammer", "enableMasterHammer", function()
                local hammer = sfui.hammer or sfui.automation
                if hammer and hammer.update_hammer_popup then
                    hammer.update_hammer_popup()
                end
            end, "enables master's hammer prompt when durability drops below threshold.")
            enable_hammer_cb:SetPoint("TOPLEFT", hammer_header, "BOTTOMLEFT", 0, -10)

            local function GetHammerModeOptions()
                return {
                    { text = "popup button only", value = "popup" },
                    { text = "automatic use", value = "auto" },
                    { text = "popup + auto fallback", value = "both" },
                }
            end

            local mode_label = ui.label(automation_panel, "hammer mode:")
            mode_label:ClearAllPoints()
            mode_label:SetPoint("LEFT", enable_hammer_cb, "LEFT", COL2_X, 0)

            local mode_dropdown = ui.dropdown(automation_panel, GetHammerModeOptions, function(val)
                SfuiDB.hammerMode = val
                local hammer = sfui.hammer or sfui.automation
                if hammer and hammer.update_hammer_popup then
                    hammer.update_hammer_popup()
                end
            end, SfuiDB.hammerMode or "popup", "sm")
            mode_dropdown:SetPoint("LEFT", mode_label, "RIGHT", ui.GAP_INLINE, 0)

            local threshold_slider = ui.slider(automation_panel, "durability threshold:", "hammerThreshold", 10, 80, 5, function()
                local hammer = sfui.hammer or sfui.automation
                if hammer and hammer.update_hammer_popup then
                    hammer.update_hammer_popup()
                end
            end, "prompt or auto-use hammer when durability falls below this percentage", "md")
            threshold_slider:SetPoint("TOPLEFT", enable_hammer_cb, "BOTTOMLEFT", 0, ui.GAP_CTRL)

            local icon_size_slider = ui.slider(automation_panel, "repair icon size:", "repairIconSize", 20, 64, 2, function()
                local hammer = sfui.hammer or sfui.automation
                if hammer and hammer.update_popup_style then
                    hammer.update_popup_style()
                end
            end, "size of the repair button in pixels", "md")
            icon_size_slider:SetPoint("LEFT", threshold_slider, "LEFT", COL2_X, 0)

            local icon_x_slider = ui.slider(automation_panel, "icon x:", "repairIconX", -1000, 1000, 1, function()
                local hammer = sfui.hammer or sfui.automation
                if hammer and hammer.update_popup_style then
                    hammer.update_popup_style()
                end
            end, "horizontal offset of the repair icon", "md")
            icon_x_slider:SetPoint("TOPLEFT", threshold_slider, "BOTTOMLEFT", 0, ui.GAP_CTRL)

            local icon_y_slider = ui.slider(automation_panel, "icon y:", "repairIconY", -1000, 1000, 1, function()
                local hammer = sfui.hammer or sfui.automation
                if hammer and hammer.update_popup_style then
                    hammer.update_popup_style()
                end
            end, "vertical offset of the repair icon", "md")
            icon_y_slider:SetPoint("LEFT", icon_x_slider, "LEFT", COL2_X, 0)

            local hammer_btns = ui.button_row(automation_panel, {
                {
                    "reset position",
                    "md",
                    function()
                        local def = (sfui.config.masterHammer and sfui.config.masterHammer.defaultPosition) or { x = 0, y = 0 }
                        SfuiDB.repairIconX = def.x
                        SfuiDB.repairIconY = def.y
                        icon_x_slider:SetSliderValue(def.x)
                        icon_y_slider:SetSliderValue(def.y)
                        local hammer = sfui.hammer or sfui.automation
                        if hammer and hammer.update_popup_style then
                            hammer.update_popup_style()
                        end
                        common.print("repair button position reset to center (" .. def.x .. ", " .. def.y .. ").")
                    end,
                },
                {
                    "test preview",
                    "md",
                    function(self)
                        local hammer = sfui.hammer or sfui.automation
                        if hammer and hammer.toggle_test_popup then
                            local active = hammer.toggle_test_popup()
                            self:SetText(active and "hide preview" or "test preview")
                        end
                    end,
                },
            }, icon_x_slider, ui.GAP_CTRL)

            local reset_hammer_pos_btn = hammer_btns[1]
            local test_hammer_btn = hammer_btns[2]
            test_hammer_btn:SetScript("OnShow", function(self)
                local hammer = sfui.hammer or sfui.automation
                local active = hammer and hammer.is_test_mode and hammer.is_test_mode()
                self:SetText(active and "hide preview" or "test preview")
            end)

            sfui.options = sfui.options or {}
            sfui.options.sync_hammer_sliders = function(x, y)
                if icon_x_slider and icon_x_slider.SetSliderValue then
                    icon_x_slider:SetSliderValue(x)
                end
                if icon_y_slider and icon_y_slider.SetSliderValue then
                    icon_y_slider:SetSliderValue(y)
                end
            end

            local color_label = ui.label(automation_panel, "color (#hex):", reset_hammer_pos_btn, -14)

            local color_input = CreateFrame("EditBox", nil, automation_panel, "InputBoxTemplate")
            color_input:SetPoint("LEFT", color_label, "RIGHT", ui.GAP_INLINE, 0)
            color_input:SetSize(75, 20)
            color_input:SetAutoFocus(false)
            color_input:SetScript("OnShow", function(self) self:SetText(SfuiDB.repairIconColor or "00FFFF") end)
            color_input:SetScript("OnEnterPressed", function(self)
                local val = self:GetText()
                SfuiDB.repairIconColor = val
                local hammer = sfui.hammer or sfui.automation
                if hammer and hammer.update_popup_style then
                    hammer.update_popup_style()
                end
                self:ClearFocus()
            end)
        end

        automation_panel.customContentHeight = isClassic and 580 or 960
    end,
})
