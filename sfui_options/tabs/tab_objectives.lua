local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local g = sfui.config
local common = sfui.common

sfui.options.RegisterTab({
    id = "objectives",
    name = "objectives",
    icon = "Interface\\Icons\\Spell_Shadow_DarkRitual",
    build = function(p, tab_button, options_frame)
        local CreateFlatButton = common.create_flat_button
        local create_checkbox = common.create_checkbox
        local white = sfui.config.colors.white
        local yOff = -15

        -- Header
        local obj_header = p:CreateFontString(nil, "OVERLAY", g.font_large)
        obj_header:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
        obj_header:SetTextColor(white[1], white[2], white[3])
        obj_header:SetText("objectives & tracker")
        yOff = yOff - 30

        -- ── Section: Quest Log / Objective Tracker ────────────────────────────
        local ql_section = p:CreateFontString(nil, "OVERLAY", g.font)
        ql_section:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
        ql_section:SetTextColor(0, 1, 1, 1)
        ql_section:SetText("quest log / objective tracker")
        yOff = yOff - 22

        local enable_ql_cb = create_checkbox(p, "enable sfui quest log",
            function()
                return sfui.questlog.is_enabled()
            end,
            function(checked)
                SfuiDB.questlogEnabled = checked
                SfuiDB.enableQuestLog = checked
                sfui.questlog.set_enabled(checked)
            end,
            "Enables or disables the SFUI custom quest log and objective tracker. " ..
            "When disabled the default Blizzard tracker is shown.")
        enable_ql_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
        yOff = yOff - 28

        local lock_ql_cb = create_checkbox(p, "lock quest log position",
            function()
                if SfuiDB.questlogLocked ~= nil then
                    return SfuiDB.questlogLocked
                end
                return SfuiDB.questlogUnlocked ~= true
            end,
            function(checked)
                SfuiDB.questlogLocked = checked
                SfuiDB.questlogUnlocked = not checked
                sfui.questlog.set_locked(checked)
            end,
            "When unlocked you can drag the quest log frame to a new position. " ..
            "In modern / Camelot WoW, you can also reposition and configure the objective tracker via Blizzard Edit Mode.")
        lock_ql_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
        yOff = yOff - 28

        local warband_ql_cb = create_checkbox(p, "recolor warbound completed quests",
            function()
                return SfuiDB.questlogRecolorWarband ~= false
            end,
            function(checked)
                SfuiDB.questlogRecolorWarband = checked
                if sfui.tracker then
                    for _, mod in ipairs(sfui.tracker.modules or {}) do
                        if mod.id == "quests" and mod.MarkDirty then
                            mod:MarkDirty()
                        end
                    end
                    if sfui.tracker.RequestRefresh then
                        sfui.tracker.RequestRefresh(0.01)
                    end
                end
            end,
            "tints quest titles in dark red when a quest has already been completed on another character in your warband.")
        warband_ql_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
        yOff = yOff - 28

        local boons_cb = create_checkbox(p, "show boons details (delves & labyrinths)",
            function()
                return SfuiDB.showBoonsDetails ~= false
            end,
            function(checked)
                SfuiDB.showBoonsDetails = checked
                if sfui.tracker and sfui.tracker.boons and sfui.tracker.boons.Update then
                    sfui.tracker.boons.Update()
                end
            end,
            "shows accumulated boons and stat buffs below the objective tracker in delves and labyrinths.")
        boons_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
        yOff = yOff - 28

        local isCamelotClient = sfui.isCamelot or (_G.ToggleLegacyChallenges ~= nil) or
            (_G.LegacySystemFrame_LoadUI ~= nil)
        if isCamelotClient then
            local challenges_ql_cb = create_checkbox(p, "track legacy challenges in quest log",
                function()
                    return SfuiDB.questlogTrackChallenges ~= false and SfuiDB.trackChallenges ~= false
                end,
                function(checked)
                    SfuiDB.questlogTrackChallenges = checked
                    for _, mod in ipairs(sfui.tracker.modules) do
                        if mod.id == "camelot_challenges" then
                            if mod.MarkDirty then mod:MarkDirty() end
                        end
                    end
                    sfui.tracker.RequestRefresh(0.01)
                end,
                "camelot only: tracks active legacy challenges and points progress in the sfui quest log / objective tracker.")
            challenges_ql_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28
        end
        yOff = yOff - 2

        local reset_ql_pos_btn = CreateFlatButton(p, "reset position", 120, 22)
        reset_ql_pos_btn:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
        reset_ql_pos_btn:SetScript("OnClick", function()
            sfui.questlog.reset_position()
        end)

        local toggle_movers_btn = sfui.options.create_movers_toggle_button(p, {
            combat_guard = true,
            register_panel_refresh = true,
        })
        toggle_movers_btn:SetPoint("LEFT", reset_ql_pos_btn, "RIGHT", 10, 0)
        yOff = yOff - 36

        -- ── Section: Dungeon Journal & World Map Pins (Classic & Camelot) ────
        if not sfui.isRetail then
            local dj_section = p:CreateFontString(nil, "OVERLAY", g.font)
            dj_section:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            dj_section:SetTextColor(0, 1, 1, 1)
            dj_section:SetText("adventure guide & map pins")
            yOff = yOff - 22

            local entrance_cb = create_checkbox(p, "show dungeon entrance icons",
                function()
                    if sfui.dungeonjournal and sfui.dungeonjournal.GetOption then
                        return sfui.dungeonjournal.GetOption("showEntrancePins")
                    end
                    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                    return SfuiDB.dungeonjournal.showEntrancePins ~= false
                end,
                function(checked)
                    if sfui.dungeonjournal and sfui.dungeonjournal.SetOption then
                        sfui.dungeonjournal.SetOption("showEntrancePins", checked)
                    else
                        SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                        SfuiDB.dungeonjournal.showEntrancePins = checked
                    end
                end,
                "Displays dungeon and raid entrance icons on the World Map. (Default: enabled / opt-out)")
            entrance_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local quest_cb = create_checkbox(p, "show dungeon quest icons",
                function()
                    if sfui.dungeonjournal and sfui.dungeonjournal.GetOption then
                        return sfui.dungeonjournal.GetOption("showQuestPins")
                    end
                    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                    return SfuiDB.dungeonjournal.showQuestPins ~= false
                end,
                function(checked)
                    if sfui.dungeonjournal and sfui.dungeonjournal.SetOption then
                        sfui.dungeonjournal.SetOption("showQuestPins", checked)
                    else
                        SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                        SfuiDB.dungeonjournal.showQuestPins = checked
                    end
                end,
                "Displays quest pickup locations for dungeons and raids on the World Map. (Default: enabled / opt-out)")
            quest_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local lvl_cb = create_checkbox(p, "only show quest icons when level conditions are met",
                function()
                    if sfui.dungeonjournal and sfui.dungeonjournal.GetOption then
                        return sfui.dungeonjournal.GetOption("questPinsRequireLevel")
                    end
                    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                    return SfuiDB.dungeonjournal.questPinsRequireLevel ~= false
                end,
                function(checked)
                    if sfui.dungeonjournal and sfui.dungeonjournal.SetOption then
                        sfui.dungeonjournal.SetOption("questPinsRequireLevel", checked)
                    else
                        SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                        SfuiDB.dungeonjournal.questPinsRequireLevel = checked
                    end
                end,
                "when enabled (default), hides quests whose minimum pickup level is higher than your character's level. uncheck to show locked higher-level quests as well.")
            lvl_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local range_cb = create_checkbox(p, "only show quest icons for dungeons in level range",
                function()
                    if sfui.dungeonjournal and sfui.dungeonjournal.GetOption then
                        return sfui.dungeonjournal.GetOption("questPinsMatchDungeonLevel")
                    end
                    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                    return SfuiDB.dungeonjournal.questPinsMatchDungeonLevel ~= false
                end,
                function(checked)
                    if sfui.dungeonjournal and sfui.dungeonjournal.SetOption then
                        sfui.dungeonjournal.SetOption("questPinsMatchDungeonLevel", checked)
                    else
                        SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                        SfuiDB.dungeonjournal.questPinsMatchDungeonLevel = checked
                    end
                end,
                "when enabled (default), only shows dungeon quest pins for dungeons within your current level range. uncheck to show quest pins for outleveled and higher-level dungeons as well.")
            range_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local auto_inst_cb = create_checkbox(p, "auto-detect current dungeon on open",
                function()
                    if sfui.dungeonjournal and sfui.dungeonjournal.GetOption then
                        return sfui.dungeonjournal.GetOption("autoDetectInstance")
                    end
                    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                    return SfuiDB.dungeonjournal.autoDetectInstance ~= false
                end,
                function(checked)
                    if sfui.dungeonjournal and sfui.dungeonjournal.SetOption then
                        sfui.dungeonjournal.SetOption("autoDetectInstance", checked)
                    else
                        SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                        SfuiDB.dungeonjournal.autoDetectInstance = checked
                    end
                end,
                "when inside a dungeon or raid, opening the adventure guide automatically jumps directly to your active instance.")
            auto_inst_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local tooltip_cb = create_checkbox(p, "show item drop sources in tooltips",
                function()
                    if sfui.dungeonjournal and sfui.dungeonjournal.GetOption then
                        return sfui.dungeonjournal.GetOption("showItemTooltips")
                    end
                    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                    return SfuiDB.dungeonjournal.showItemTooltips ~= false
                end,
                function(checked)
                    if sfui.dungeonjournal and sfui.dungeonjournal.SetOption then
                        sfui.dungeonjournal.SetOption("showItemTooltips", checked)
                    else
                        SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                        SfuiDB.dungeonjournal.showItemTooltips = checked
                    end
                end,
                "displays the boss encounter and instance name on item tooltips for all recorded loot drops.")
            tooltip_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local show_all_cb = create_checkbox(p, "show all dungeons regardless of level",
                function()
                    if sfui.dungeonjournal and sfui.dungeonjournal.GetOption then
                        return sfui.dungeonjournal.GetOption("showAllDungeons")
                    end
                    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                    return SfuiDB.dungeonjournal.showAllDungeons == true
                end,
                function(checked)
                    if sfui.dungeonjournal and sfui.dungeonjournal.SetOption then
                        sfui.dungeonjournal.SetOption("showAllDungeons", checked)
                    else
                        SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                        SfuiDB.dungeonjournal.showAllDungeons = checked
                    end
                end,
                "when disabled (default), only dungeons within your current level range are shown in the adventure guide. enable to show all dungeons regardless of level.")
            show_all_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 32
        end

        -- ── Section: Mythic+ HUD (Retail only) ────────────────────────────────
        if sfui.isRetail and sfui.mythic then
            local mplus_section = p:CreateFontString(nil, "OVERLAY", g.font)
            mplus_section:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            mplus_section:SetTextColor(0, 1, 1, 1)
            mplus_section:SetText("mythic+ timer hud")
            yOff = yOff - 22

            local enable_mhud_cb = create_checkbox(p, "enable mythic+ hud",
                function()
                    return sfui.mythic.IsEnabled()
                end,
                function(checked)
                    sfui.mythic.SetEnabled(checked)
                end,
                "When enabled, SFUI displays a native Mythic+ HUD with the dungeon timer, " ..
                "death count, boss checkmarks, and enemy forces bar. " ..
                "Disable this if you use an external M+ timer addon.")
            enable_mhud_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local lock_mhud_cb = create_checkbox(p, "lock mythic+ hud position",
                function()
                    return SfuiDB.mythicHudUnlocked ~= true
                end,
                function(checked)
                    SfuiDB.mythicHudUnlocked = not checked
                    sfui.mythic.SetLocked(checked)
                end,
                "When unlocked you can drag the Mythic+ HUD to any position on screen. " ..
                "The position is saved automatically between sessions.")
            lock_mhud_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 30

            local reset_mhud_pos_btn = CreateFlatButton(p, "reset position", 120, 22)
            reset_mhud_pos_btn:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            reset_mhud_pos_btn:SetScript("OnClick", function()
                sfui.mythic.ResetPosition()
            end)
            yOff = yOff - 34

            local preview_hint = p:CreateFontString(nil, "OVERLAY", g.font_small)
            preview_hint:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            preview_hint:SetTextColor(0.6, 0.6, 0.6, 1)
            preview_hint:SetText("preview m+ hud with sample data:")
            yOff = yOff - 20

            local preview_btn = CreateFlatButton(p, "show preview", 110, 22)
            preview_btn:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)

            local hide_preview_btn = CreateFlatButton(p, "hide preview", 110, 22)
            hide_preview_btn:SetPoint("LEFT", preview_btn, "RIGHT", 10, 0)

            preview_btn:SetScript("OnClick", function()
                sfui.mythic.ShowPreview()
            end)
            hide_preview_btn:SetScript("OnClick", function()
                sfui.mythic.HidePreview()
            end)
            yOff = yOff - 34

            local resize_hint = p:CreateFontString(nil, "OVERLAY", g.font_small)
            resize_hint:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            resize_hint:SetTextColor(0.45, 0.45, 0.45, 1)
            resize_hint:SetText("unlock the hud above, then drag the purple handle to reposition it.")
        end

        -- ── Section: Forever / Classic Dungeon Tracker & Onyxia Alert ─────────
        if not sfui.isRetail then
            local dj_section = p:CreateFontString(nil, "OVERLAY", g.font)
            dj_section:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            dj_section:SetTextColor(0.25, 0.85, 1, 1)
            dj_section:SetText("dungeon tracker & onyxia alert")
            yOff = yOff - 22

            local enable_dtracker_cb = create_checkbox(p, "enable dungeon run tracker",
                function()
                    return SfuiDB.questlogTrackDungeon ~= false
                end,
                function(checked)
                    SfuiDB.questlogTrackDungeon = checked
                    if sfui.camelot_dungeon and sfui.camelot_dungeon.SetEnabled then
                        sfui.camelot_dungeon.SetEnabled(checked)
                    end
                end,
                "shows elapsed run timer, boss checklist, xp/hr or rep, and gold earned at the top of the objective tracker while keeping quests visible below.")
            enable_dtracker_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local solo_dtracker_cb = create_checkbox(p, "track solo dungeon runs",
                function()
                    return SfuiDB.questlogDungeonSolo ~= false
                end,
                function(checked)
                    SfuiDB.questlogDungeonSolo = checked
                    if sfui.camelot_dungeon and sfui.camelot_dungeon.SetSoloEnabled then
                        sfui.camelot_dungeon.SetSoloEnabled(checked)
                    end
                end,
                "show the live dungeon tracker even when entering an instance solo without a party.")
            solo_dtracker_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local autohide_dtracker_cb = create_checkbox(p, "auto-hide non-dungeon objectives",
                function()
                    return SfuiDB.questlogDungeonHideNonDungeon ~= false
                end,
                function(checked)
                    SfuiDB.questlogDungeonHideNonDungeon = checked
                    if sfui.tracker and sfui.tracker.RequestRefresh then
                        sfui.tracker.RequestRefresh(0.05)
                    end
                end,
                "automatically hide open-world quests, skills, recipes, challenges, and other non-dungeon objectives while inside a dungeon.")
            autohide_dtracker_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local dpreview_btn = CreateFlatButton(p, "show preview", 110, 22)
            dpreview_btn:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            dpreview_btn:SetScript("OnClick", function()
                if sfui.camelot_dungeon and sfui.camelot_dungeon.ShowPreview then
                    sfui.camelot_dungeon.ShowPreview()
                end
            end)

            local dhide_preview_btn = CreateFlatButton(p, "hide preview", 110, 22)
            dhide_preview_btn:SetPoint("LEFT", dpreview_btn, "RIGHT", 10, 0)
            dhide_preview_btn:SetScript("OnClick", function()
                if sfui.camelot_dungeon and sfui.camelot_dungeon.HidePreview then
                    sfui.camelot_dungeon.HidePreview()
                end
            end)
            yOff = yOff - 32

            local onyxia_cb = create_checkbox(p, "onyxia attunement alert",
                function()
                    return not (SfuiDB.dungeonjournal and SfuiDB.dungeonjournal.onyxiaAlert == false)
                end,
                function(checked)
                    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                    SfuiDB.dungeonjournal.onyxiaAlert = checked
                end,
                "shows a clickable alert when you reach the start level for onyxia attunement (48 alliance, 55 horde) until attuned.")
            onyxia_cb:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            yOff = yOff - 28

            local onyxia_test_btn = CreateFlatButton(p, "test onyxia alert", 130, 22)
            onyxia_test_btn:SetPoint("TOPLEFT", p, "TOPLEFT", 15, yOff)
            onyxia_test_btn:SetScript("OnClick", function()
                if sfui.dungeonjournal and sfui.dungeonjournal.onyxia and sfui.dungeonjournal.onyxia.ShowAlert then
                    sfui.dungeonjournal.onyxia.ShowAlert(true)
                end
            end)
        end
    end,
    onShow = function(p)
        if p and p._refreshMoversBtn then
            p._refreshMoversBtn()
        end
    end,
})
