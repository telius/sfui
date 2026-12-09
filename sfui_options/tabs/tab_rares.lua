local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.options = sfui.options or {}

if not sfui.isCamelot then return end

sfui.options.RegisterTab({
    id = "rares",
    name = "rares",
    icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    build = function(p)
        local ui = sfui.options.ui
        local COL2_X = ui.COL2_X

        local main_header = ui.title(p, "rares, treasures & secrets")
        local main_desc = ui.desc(p, "world map pins, live rare radar, loot evaluation, secret questlines, and local sightings.", main_header)

        -- ── Section 1: Map Pins ──────────────────────────────────────────────
        local pins_header = ui.section(p, "world map & minimap pins", main_desc)

        local function make_pin_cb(label, key, defaultTrue, tip)
            return ui.db_checkbox(p, "rares", key, label, defaultTrue, tip)
        end

        local cb_rares = make_pin_cb("show rares", "showRares", true, "display rare and rare elite spawn pins.")
        cb_rares:SetPoint("TOPLEFT", pins_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local cb_treasures = make_pin_cb("show treasures", "showTreasures", false, "display chest and container spawn pins.")
        cb_treasures:SetPoint("LEFT", cb_rares, "LEFT", COL2_X, 0)

        local cb_secrets = make_pin_cb("show secret questlines", "showSecrets", true, "display step pins for forever secret chains.")
        cb_secrets:SetPoint("TOPLEFT", cb_rares, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local cb_notable = make_pin_cb("notable loot only", "notableOnly", false, "filter map pins to entries with notable loot, upgrades, or wishlist items.")
        cb_notable:SetPoint("LEFT", cb_secrets, "LEFT", COL2_X, 0)

        local cb_all_spawns = make_pin_cb("show all spawn points", "showAllSpawns", false, "render alternate spawn pins for roaming rares.")
        cb_all_spawns:SetPoint("TOPLEFT", cb_secrets, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local cb_trivial_chest = make_pin_cb("hide trivial treasures", "hideTrivialTreasures", true, "hide treasure chests in zones more than 10 levels below you.")
        cb_trivial_chest:SetPoint("LEFT", cb_all_spawns, "LEFT", COL2_X, 0)

        local cb_done_steps = make_pin_cb("hide completed secret steps", "hideCompletedSteps", true, "hide secret chain pins once completed.")
        cb_done_steps:SetPoint("TOPLEFT", cb_all_spawns, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local cb_hide_killed = make_pin_cb("hide killed rares", "hideKilledRares", true, "hide rare pins from the world map and minimap once killed by any warband character.")
        cb_hide_killed:SetPoint("LEFT", cb_done_steps, "LEFT", COL2_X, 0)

        local function get_pin_styles()
            return {
                { text = "native map icons (openmap)", value = "atlas" },
                { text = "dark badge plates (onemorequest)", value = "plate" },
                { text = "minimal anti-aliased dots", value = "dots" },
            }
        end
        local curStyle = (sfui.db and sfui.db.Get and sfui.db.Get("rares", "pinStyle")) or "plate"
        local _, style_label = ui.labeled_dropdown(p, "pin style:", get_pin_styles, function(val)
            if sfui.db and sfui.db.Set then sfui.db.Set("rares", "pinStyle", val) end
        end, curStyle, "lg", cb_done_steps, ui.GAP_CTRL)

        local function get_area_modes()
            return {
                { text = "always show", value = "always" },
                { text = "on hover / click", value = "hover" },
                { text = "off", value = "off" },
            }
        end
        local curAreaMode = (sfui.db and sfui.db.Get and sfui.db.Get("rares", "spawnAreas")) or "always"
        local _, areas_label = ui.labeled_dropdown(p, "spawn areas:", get_area_modes, function(val)
            if sfui.db and sfui.db.Set then sfui.db.Set("rares", "spawnAreas", val) end
        end, curAreaMode, "lg", style_label, ui.GAP_CTRL)

        local btn_restore_hidden = ui.button(p, "restore hidden pins", "lg")
        btn_restore_hidden:SetPoint("TOPLEFT", areas_label, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        local function update_restore_btn()
            local n = (sfui.rares and sfui.rares.GetHiddenCount and sfui.rares.GetHiddenCount()) or 0
            btn_restore_hidden:SetText(n > 0 and ("restore hidden pins (" .. n .. ")") or "restore hidden pins")
        end

        btn_restore_hidden:SetScript("OnShow", update_restore_btn)
        btn_restore_hidden:SetScript("OnClick", function()
            local n = (sfui.rares and sfui.rares.RestoreHiddenPins and sfui.rares.RestoreHiddenPins()) or 0
            update_restore_btn()
            if sfui.common and sfui.common.print then
                sfui.common.print(n > 0 and ("restored " .. n .. " hidden pin(s)") or "no hidden pins to restore")
            end
        end)
        update_restore_btn()

        -- ── Section 2: Live Rare Radar ───────────────────────────────────────
        local radar_header = ui.section(p, "rare radar alerts", btn_restore_hidden)

        local function get_alert_modes()
            return {
                { text = "off", value = "off" },
                { text = "notable / upgrade / wishlist", value = "notable" },
                { text = "all rares", value = "all" },
            }
        end
        local curMode = (sfui.db and sfui.db.Get and sfui.db.Get("rares", "alertMode")) or "all"
        local _, mode_label = ui.labeled_dropdown(p, "alert filter:", get_alert_modes, function(val)
            if sfui.db and sfui.db.Set then sfui.db.Set("rares", "alertMode", val) end
        end, curMode, "md", radar_header, ui.GAP_CTRL)

        local cb_sound = make_pin_cb("play alert sound", "alertSound", true, "play raid warning chime when a rare is spotted nearby.")
        cb_sound:SetPoint("TOPLEFT", mode_label, "BOTTOMLEFT", 0, -14)

        local cb_chat = make_pin_cb("print chat alert", "alertChat", true, "print a chat line when a rare is spotted nearby.")
        cb_chat:SetPoint("LEFT", cb_sound, "LEFT", COL2_X, 0)

        local cb_toast = make_pin_cb("show rare toast", "alertToast", true, "show a combat-safe clickable rare alert popup.")
        cb_toast:SetPoint("TOPLEFT", cb_sound, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local radar_btns = ui.button_row(p, {
            { "test alert", "sm", function()
                if sfui.rares and sfui.rares.radar and sfui.rares.radar.ShowTest then
                    sfui.rares.radar.ShowTest()
                end
            end },
            { "reset alert position", "md", function()
                if sfui.movers and sfui.movers.ResetPosition then
                    sfui.movers.ResetPosition("rares_alert")
                end
            end },
        }, cb_toast, ui.GAP_CTRL, 10)

        -- ── Section 3: Sightings Recorder & Browser ──────────────────────────
        local rec_header = ui.section(p, "sightings recorder & browser", radar_btns[1])

        local cb_rec = make_pin_cb("record unmapped sightings", "recordSightings", true, "remember coordinates and loot of unmapped or newly discovered rares.")
        cb_rec:SetPoint("TOPLEFT", rec_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local cb_ann = make_pin_cb("announce new sightings", "announceSightings", true, "print a chat note the first time a rare sighting is saved.")
        cb_ann:SetPoint("LEFT", cb_rec, "LEFT", COL2_X, 0)

        local rec_btns = ui.button_row(p, {
            { "export sightings", "md", function()
                if sfui.rares and sfui.rares.recorder and sfui.rares.recorder.ShowExport then
                    sfui.rares.recorder.ShowExport()
                end
            end },
            { "open rares tab", "md", function()
                if sfui.dungeonjournal and sfui.dungeonjournal.OpenTab then
                    sfui.dungeonjournal.OpenTab("rares")
                end
            end },
        }, cb_rec, -14, 10)

        ui.hint(p, "slash: /rares, /rares secrets, /rares export, /rares radar, /rares test", rec_btns[1], -10)
    end,
})
