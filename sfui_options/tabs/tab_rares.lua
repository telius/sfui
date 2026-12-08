local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.options = sfui.options or {}

if not sfui.isCamelot then return end

local g = sfui.config
local common = sfui.common

sfui.options.RegisterTab({
    id = "rares",
    name = "rares",
    icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
    build = function(p)
        local create_checkbox = sfui.widgets and sfui.widgets.create_checkbox or common.create_checkbox
        local create_dropdown = sfui.widgets and sfui.widgets.create_dropdown or common.create_dropdown
        local create_flat_button = sfui.widgets and sfui.widgets.create_flat_button or common.create_flat_button
        local white = sfui.config and sfui.config.colors and sfui.config.colors.white or { 1, 1, 1 }

        local COL2_X = 250

        local main_header = p:CreateFontString(nil, "OVERLAY", g.font_large)
        main_header:SetPoint("TOPLEFT", 15, -15)
        main_header:SetTextColor(white[1], white[2], white[3])
        main_header:SetText("rares, treasures & secrets")

        local main_desc = p:CreateFontString(nil, "OVERLAY", g.font_small or g.font)
        main_desc:SetPoint("TOPLEFT", main_header, "BOTTOMLEFT", 0, -4)
        main_desc:SetTextColor(0.7, 0.7, 0.7)
        main_desc:SetText("world map pins, live rare radar, loot evaluation, secret questlines, and local sightings.")

        -- ── Section 1: Map Pins ──────────────────────────────────────────────
        local pins_header = p:CreateFontString(nil, "OVERLAY", g.font)
        pins_header:SetPoint("TOPLEFT", main_desc, "BOTTOMLEFT", 0, -18)
        pins_header:SetTextColor(0, 1, 1, 1)
        pins_header:SetText("world map & minimap pins")

        local function make_pin_cb(label, key, defaultTrue, tip)
            return create_checkbox(p, label, function()
                local val = sfui.db and sfui.db.Get and sfui.db.Get("rares", key)
                if val == nil then return defaultTrue end
                return val == true
            end, function(checked)
                if sfui.db and sfui.db.Set then
                    sfui.db.Set("rares", key, checked and true or false)
                end
            end, tip)
        end

        local cb_rares = make_pin_cb("show rares", "showRares", true, "display rare and rare elite spawn pins.")
        cb_rares:SetPoint("TOPLEFT", pins_header, "BOTTOMLEFT", 0, -10)

        local cb_treasures = make_pin_cb("show treasures", "showTreasures", false, "display chest and container spawn pins.")
        cb_treasures:SetPoint("LEFT", cb_rares, "LEFT", COL2_X, 0)

        local cb_secrets = make_pin_cb("show secret questlines", "showSecrets", true, "display step pins for forever secret chains.")
        cb_secrets:SetPoint("TOPLEFT", cb_rares, "BOTTOMLEFT", 0, -8)

        local cb_notable = make_pin_cb("notable loot only", "notableOnly", false, "filter map pins to entries with notable loot, upgrades, or wishlist items.")
        cb_notable:SetPoint("LEFT", cb_secrets, "LEFT", COL2_X, 0)

        local cb_all_spawns = make_pin_cb("show all spawn points", "showAllSpawns", false, "render alternate spawn pins for roaming rares.")
        cb_all_spawns:SetPoint("TOPLEFT", cb_secrets, "BOTTOMLEFT", 0, -8)

        local cb_trivial_chest = make_pin_cb("hide trivial treasures", "hideTrivialTreasures", true, "hide treasure chests in zones more than 10 levels below you.")
        cb_trivial_chest:SetPoint("LEFT", cb_all_spawns, "LEFT", COL2_X, 0)

        local cb_done_steps = make_pin_cb("hide completed secret steps", "hideCompletedSteps", true, "hide secret chain pins once completed.")
        cb_done_steps:SetPoint("TOPLEFT", cb_all_spawns, "BOTTOMLEFT", 0, -8)

        local cb_hide_killed = make_pin_cb("hide killed rares", "hideKilledRares", true, "hide rare pins from the world map and minimap once killed by any warband character.")
        cb_hide_killed:SetPoint("LEFT", cb_done_steps, "LEFT", COL2_X, 0)

        local style_label = p:CreateFontString(nil, "OVERLAY", g.font)
        style_label:SetPoint("TOPLEFT", cb_done_steps, "BOTTOMLEFT", 0, -12)
        style_label:SetTextColor(white[1], white[2], white[3])
        style_label:SetText("pin style:")

        local function get_pin_styles()
            return {
                { text = "native map icons (openmap)", value = "atlas" },
                { text = "dark badge plates (onemorequest)", value = "plate" },
                { text = "minimal anti-aliased dots", value = "dots" },
            }
        end

        local curStyle = (sfui.db and sfui.db.Get and sfui.db.Get("rares", "pinStyle")) or "plate"
        local style_dd = create_dropdown(p, 210, get_pin_styles, function(val)
            if sfui.db and sfui.db.Set then
                sfui.db.Set("rares", "pinStyle", val)
            end
        end, curStyle)
        style_dd:SetPoint("LEFT", style_label, "RIGHT", 8, 0)

        local areas_label = p:CreateFontString(nil, "OVERLAY", g.font)
        areas_label:SetPoint("TOPLEFT", style_label, "BOTTOMLEFT", 0, -12)
        areas_label:SetTextColor(white[1], white[2], white[3])
        areas_label:SetText("spawn areas:")

        local function get_area_modes()
            return {
                { text = "always show", value = "always" },
                { text = "on hover / click", value = "hover" },
                { text = "off", value = "off" },
            }
        end

        local curAreaMode = (sfui.db and sfui.db.Get and sfui.db.Get("rares", "spawnAreas")) or "always"
        local areas_dd = create_dropdown(p, 210, get_area_modes, function(val)
            if sfui.db and sfui.db.Set then
                sfui.db.Set("rares", "spawnAreas", val)
            end
        end, curAreaMode)
        areas_dd:SetPoint("LEFT", areas_label, "RIGHT", 8, 0)

        local btn_restore_hidden = create_flat_button(p, "restore hidden pins", 170, 22)
        btn_restore_hidden:SetPoint("TOPLEFT", areas_label, "BOTTOMLEFT", 0, -12)

        local function update_restore_btn()
            local n = (sfui.rares and sfui.rares.GetHiddenCount and sfui.rares.GetHiddenCount()) or 0
            btn_restore_hidden:SetText(n > 0 and ("restore hidden pins (" .. n .. ")") or "restore hidden pins")
        end

        btn_restore_hidden:SetScript("OnShow", update_restore_btn)
        btn_restore_hidden:SetScript("OnClick", function()
            local n = (sfui.rares and sfui.rares.RestoreHiddenPins and sfui.rares.RestoreHiddenPins()) or 0
            update_restore_btn()
            if sfui.common and sfui.common.print then
                if n > 0 then
                    sfui.common.print("restored " .. n .. " hidden pin(s)")
                else
                    sfui.common.print("no hidden pins to restore")
                end
            end
        end)
        update_restore_btn()

        -- ── Section 2: Live Rare Radar ───────────────────────────────────────
        local radar_header = p:CreateFontString(nil, "OVERLAY", g.font)
        radar_header:SetPoint("TOPLEFT", btn_restore_hidden, "BOTTOMLEFT", 0, -18)
        radar_header:SetTextColor(0, 1, 1, 1)
        radar_header:SetText("rare radar alerts")

        local mode_label = p:CreateFontString(nil, "OVERLAY", g.font)
        mode_label:SetPoint("TOPLEFT", radar_header, "BOTTOMLEFT", 0, -12)
        mode_label:SetTextColor(white[1], white[2], white[3])
        mode_label:SetText("alert filter:")

        local function get_alert_modes()
            return {
                { text = "off", value = "off" },
                { text = "notable / upgrade / wishlist", value = "notable" },
                { text = "all rares", value = "all" },
            }
        end

        local curMode = (sfui.db and sfui.db.Get and sfui.db.Get("rares", "alertMode")) or "all"
        local mode_dd = create_dropdown(p, 190, get_alert_modes, function(val)
            if sfui.db and sfui.db.Set then
                sfui.db.Set("rares", "alertMode", val)
            end
        end, curMode)
        mode_dd:SetPoint("LEFT", mode_label, "RIGHT", 8, 0)

        local cb_sound = make_pin_cb("play alert sound", "alertSound", true, "play raid warning chime when a rare is spotted nearby.")
        cb_sound:SetPoint("TOPLEFT", mode_label, "BOTTOMLEFT", 0, -14)

        local cb_chat = make_pin_cb("print chat alert", "alertChat", true, "print a chat line when a rare is spotted nearby.")
        cb_chat:SetPoint("LEFT", cb_sound, "LEFT", COL2_X, 0)

        local cb_toast = make_pin_cb("show rare toast", "alertToast", true, "show a combat-safe clickable rare alert popup.")
        cb_toast:SetPoint("TOPLEFT", cb_sound, "BOTTOMLEFT", 0, -8)

        local btn_test = create_flat_button(p, "test alert", 110, 22)
        btn_test:SetPoint("TOPLEFT", cb_toast, "BOTTOMLEFT", 0, -12)
        btn_test:SetScript("OnClick", function()
            if sfui.rares and sfui.rares.radar and sfui.rares.radar.ShowTest then
                sfui.rares.radar.ShowTest()
            end
        end)

        local btn_reset_pos = create_flat_button(p, "reset alert position", 145, 22)
        btn_reset_pos:SetPoint("LEFT", btn_test, "RIGHT", 10, 0)
        btn_reset_pos:SetScript("OnClick", function()
            if sfui.movers and sfui.movers.ResetPosition then
                sfui.movers.ResetPosition("rares_alert")
            end
        end)

        -- ── Section 3: Sightings Recorder & Browser ──────────────────────────
        local rec_header = p:CreateFontString(nil, "OVERLAY", g.font)
        rec_header:SetPoint("TOPLEFT", btn_test, "BOTTOMLEFT", 0, -18)
        rec_header:SetTextColor(0, 1, 1, 1)
        rec_header:SetText("sightings recorder & browser")

        local cb_rec = make_pin_cb("record unmapped sightings", "recordSightings", true, "remember coordinates and loot of unmapped or newly discovered rares.")
        cb_rec:SetPoint("TOPLEFT", rec_header, "BOTTOMLEFT", 0, -10)

        local cb_ann = make_pin_cb("announce new sightings", "announceSightings", true, "print a chat note the first time a rare sighting is saved.")
        cb_ann:SetPoint("LEFT", cb_rec, "LEFT", COL2_X, 0)

        local btn_export = create_flat_button(p, "export sightings", 130, 22)
        btn_export:SetPoint("TOPLEFT", cb_rec, "BOTTOMLEFT", 0, -14)
        btn_export:SetScript("OnClick", function()
            if sfui.rares and sfui.rares.recorder and sfui.rares.recorder.ShowExport then
                sfui.rares.recorder.ShowExport()
            end
        end)

        local btn_open = create_flat_button(p, "open rares tab", 130, 22)
        btn_open:SetPoint("LEFT", btn_export, "RIGHT", 10, 0)
        btn_open:SetScript("OnClick", function()
            if sfui.dungeonjournal and sfui.dungeonjournal.OpenTab then
                sfui.dungeonjournal.OpenTab("rares")
            end
        end)

        local slash_hint = p:CreateFontString(nil, "OVERLAY", g.font_small or g.font)
        slash_hint:SetPoint("TOPLEFT", btn_export, "BOTTOMLEFT", 0, -10)
        slash_hint:SetTextColor(0.55, 0.75, 0.85)
        slash_hint:SetText("slash: /rares, /rares secrets, /rares export, /rares radar, /rares test")
    end,
})
