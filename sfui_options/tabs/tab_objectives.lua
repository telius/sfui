local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

sfui.options.RegisterTab({
    id = "objectives",
    name = "objectives",
    icon = "Interface\\Icons\\Spell_Shadow_DarkRitual",
    build = function(p)
        local ui = sfui.options.ui
        local yOff = -15

        local function place(ctrl, stepY)
            ctrl:SetPoint("TOPLEFT", p, "TOPLEFT", ui.PAD_X, yOff)
            yOff = yOff - stepY
            return ctrl
        end

        local function place_section(text)
            local hdr = ui.section(p, text)
            hdr:ClearAllPoints()
            return place(hdr, 22)
        end

        -- Header
        local obj_header = ui.title(p, "objectives & tracker")
        obj_header:ClearAllPoints()
        place(obj_header, 30)

        -- ── Section: Quest Log / Objective Tracker ────────────────────────────
        place_section("quest log / objective tracker")

        place(ui.checkbox(p, "enable sfui quest log",
            function()
                return sfui.questlog.is_enabled()
            end,
            function(checked)
                SfuiDB.questlogEnabled = checked
                SfuiDB.enableQuestLog = checked
                sfui.questlog.set_enabled(checked)
            end,
            "enables or disables the sfui custom quest log and objective tracker. when disabled the default blizzard tracker is shown."),
            28)

        place(ui.checkbox(p, "lock quest log position",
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
            "when unlocked you can drag the quest log frame to a new position. in modern / camelot wow, you can also reposition and configure the objective tracker via blizzard edit mode."),
            28)

        place(ui.checkbox(p, "recolor warbound completed quests",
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
            "tints quest titles in dark red when a quest has already been completed on another character in your warband."),
            28)

        place(ui.checkbox(p, "show boons details (delves & labyrinths)",
            function()
                return SfuiDB.showBoonsDetails ~= false
            end,
            function(checked)
                SfuiDB.showBoonsDetails = checked
                if sfui.tracker and sfui.tracker.boons and sfui.tracker.boons.Update then
                    sfui.tracker.boons.Update()
                end
            end,
            "shows accumulated boons and stat buffs below the objective tracker in delves and labyrinths."),
            28)

        if ui.is_camelot_client() then
            place(ui.checkbox(p, "track legacy challenges in quest log",
                function()
                    return SfuiDB.questlogTrackChallenges ~= false and SfuiDB.trackChallenges ~= false
                end,
                function(checked)
                    SfuiDB.questlogTrackChallenges = checked
                    if sfui.tracker then
                        for _, mod in ipairs(sfui.tracker.modules or {}) do
                            if mod.id == "camelot_challenges" then
                                if mod.MarkDirty then mod:MarkDirty() end
                            end
                        end
                        if sfui.tracker.RequestRefresh then
                            sfui.tracker.RequestRefresh(0.01)
                        end
                    end
                end,
                "camelot only: tracks active legacy challenges and points progress in the sfui quest log / objective tracker."),
                28)
        end
        yOff = yOff - 2

        local reset_ql_pos_btn = place(ui.button(p, "reset position", "md", function()
            sfui.questlog.reset_position()
        end), 36)

        local toggle_movers_btn = sfui.options.create_movers_toggle_button(p, {
            combat_guard = true,
            register_panel_refresh = true,
        })
        toggle_movers_btn:SetPoint("LEFT", reset_ql_pos_btn, "RIGHT", 10, 0)

        -- ── Section: Dungeon Journal & World Map Pins (Classic & Camelot) ────
        if not sfui.isRetail then
            place_section("adventure guide & map pins")

            local function make_dj_cb(label, key, defaultTrue, tip)
                return place(ui.checkbox(p, label,
                    function()
                        if sfui.dungeonjournal and sfui.dungeonjournal.GetOption then
                            return sfui.dungeonjournal.GetOption(key)
                        end
                        SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                        if defaultTrue then
                            return SfuiDB.dungeonjournal[key] ~= false
                        end
                        return SfuiDB.dungeonjournal[key] == true
                    end,
                    function(checked)
                        if sfui.dungeonjournal and sfui.dungeonjournal.SetOption then
                            sfui.dungeonjournal.SetOption(key, checked)
                        else
                            SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                            SfuiDB.dungeonjournal[key] = checked
                        end
                    end,
                    tip), 28)
            end

            make_dj_cb("show dungeon entrance icons", "showEntrancePins", true,
                "displays dungeon and raid entrance icons on the world map. (default: enabled / opt-out)")
            make_dj_cb("show dungeon quest icons", "showQuestPins", true,
                "displays quest pickup locations for dungeons and raids on the world map. (default: enabled / opt-out)")
            make_dj_cb("only show quest icons when level conditions are met", "questPinsRequireLevel", true,
                "when enabled (default), hides quests whose minimum pickup level is higher than your character's level. uncheck to show locked higher-level quests as well.")
            make_dj_cb("only show quest icons for dungeons in level range", "questPinsMatchDungeonLevel", true,
                "when enabled (default), only shows dungeon quest pins for dungeons within your current level range. uncheck to show quest pins for outleveled and higher-level dungeons as well.")
            make_dj_cb("auto-detect current dungeon on open", "autoDetectInstance", true,
                "when inside a dungeon or raid, opening the adventure guide automatically jumps directly to your active instance.")
            make_dj_cb("show item drop sources in tooltips", "showItemTooltips", true,
                "displays the boss encounter and instance name on item tooltips for all recorded loot drops.")
            make_dj_cb("show all dungeons regardless of level", "showAllDungeons", false,
                "when disabled (default), only dungeons within your current level range are shown in the adventure guide. enable to show all dungeons regardless of level.")
            yOff = yOff - 4
        end

        -- ── Section: Mythic+ HUD (Retail only) ────────────────────────────────
        if sfui.isRetail and sfui.mythic then
            place_section("mythic+ timer hud")

            place(ui.checkbox(p, "enable mythic+ hud",
                function() return sfui.mythic.IsEnabled() end,
                function(checked) sfui.mythic.SetEnabled(checked) end,
                "when enabled, sfui displays a native mythic+ hud with the dungeon timer, death count, boss checkmarks, and enemy forces bar. disable this if you use an external m+ timer addon."),
                28)

            place(ui.checkbox(p, "lock mythic+ hud position",
                function() return SfuiDB.mythicHudUnlocked ~= true end,
                function(checked)
                    SfuiDB.mythicHudUnlocked = not checked
                    sfui.mythic.SetLocked(checked)
                end,
                "when unlocked you can drag the mythic+ hud to any position on screen. the position is saved automatically between sessions."),
                30)

            place(ui.button(p, "reset position", "md", function()
                sfui.mythic.ResetPosition()
            end), 34)

            local preview_hint = ui.muted(p, "preview m+ hud with sample data:")
            preview_hint:ClearAllPoints()
            place(preview_hint, 20)

            local preview_btn = place(ui.button(p, "show preview", "sm", function()
                sfui.mythic.ShowPreview()
            end), 34)

            local hide_preview_btn = ui.button(p, "hide preview", "sm", function()
                sfui.mythic.HidePreview()
            end)
            hide_preview_btn:SetPoint("LEFT", preview_btn, "RIGHT", 10, 0)

            local resize_hint = ui.muted(p, "unlock the hud above, then drag the purple handle to reposition it.")
            resize_hint:ClearAllPoints()
            place(resize_hint, 20)
        end

        -- ── Section: Forever / Classic Dungeon Tracker & Onyxia Alert ─────────
        if not sfui.isRetail then
            place_section("dungeon tracker & onyxia alert")

            place(ui.checkbox(p, "enable dungeon run tracker",
                function() return SfuiDB.questlogTrackDungeon ~= false end,
                function(checked)
                    SfuiDB.questlogTrackDungeon = checked
                    if sfui.camelot_dungeon and sfui.camelot_dungeon.SetEnabled then
                        sfui.camelot_dungeon.SetEnabled(checked)
                    end
                end,
                "shows elapsed run timer, boss checklist, xp/hr or rep, and gold earned at the top of the objective tracker while keeping quests visible below."),
                28)

            place(ui.checkbox(p, "track solo dungeon runs",
                function() return SfuiDB.questlogDungeonSolo ~= false end,
                function(checked)
                    SfuiDB.questlogDungeonSolo = checked
                    if sfui.camelot_dungeon and sfui.camelot_dungeon.SetSoloEnabled then
                        sfui.camelot_dungeon.SetSoloEnabled(checked)
                    end
                end,
                "show the live dungeon tracker even when entering an instance solo without a party."),
                28)

            place(ui.checkbox(p, "auto-hide non-dungeon objectives",
                function() return SfuiDB.questlogDungeonHideNonDungeon ~= false end,
                function(checked)
                    SfuiDB.questlogDungeonHideNonDungeon = checked
                    if sfui.tracker and sfui.tracker.RequestRefresh then
                        sfui.tracker.RequestRefresh(0.05)
                    end
                end,
                "automatically hide open-world quests, skills, recipes, challenges, and other non-dungeon objectives while inside a dungeon."),
                28)

            local dpreview_btn = place(ui.button(p, "show preview", "sm", function()
                if sfui.camelot_dungeon and sfui.camelot_dungeon.ShowPreview then
                    sfui.camelot_dungeon.ShowPreview()
                end
            end), 32)

            local dhide_preview_btn = ui.button(p, "hide preview", "sm", function()
                if sfui.camelot_dungeon and sfui.camelot_dungeon.HidePreview then
                    sfui.camelot_dungeon.HidePreview()
                end
            end)
            dhide_preview_btn:SetPoint("LEFT", dpreview_btn, "RIGHT", 10, 0)

            place(ui.checkbox(p, "onyxia attunement alert",
                function() return not (SfuiDB.dungeonjournal and SfuiDB.dungeonjournal.onyxiaAlert == false) end,
                function(checked)
                    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
                    SfuiDB.dungeonjournal.onyxiaAlert = checked
                end,
                "shows a clickable alert when you reach the start level for onyxia attunement (48 alliance, 55 horde) until attuned."),
                28)

            place(ui.button(p, "test onyxia alert", "md", function()
                if sfui.dungeonjournal and sfui.dungeonjournal.onyxia and sfui.dungeonjournal.onyxia.ShowAlert then
                    sfui.dungeonjournal.onyxia.ShowAlert(true)
                end
            end), 28)
        end
    end,
    onShow = function(p)
        if p and p._refreshMoversBtn then
            p._refreshMoversBtn()
        end
    end,
})
