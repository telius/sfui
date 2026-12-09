local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local C_Timer = _G.C_Timer

sfui.options.RegisterTab({
    id = "minimap",
    name = "minimap",
    icon = "Interface\\Icons\\Spell_Shadow_PsychicScream",
    build = function(minimap_panel, tab_button, options_frame)
        local ui = sfui.options.ui
        local COL2_X = ui.COL2_X

        local minimap_header = ui.section(minimap_panel, "minimap settings")

        local height_slider = nil
        local width_slider = nil
        local square_bronze_cb = nil

        local function update_dim_controls()
            local isSquare = sfui.map and sfui.map.square and sfui.map.square.IsEnabled and sfui.map.square:IsEnabled()
            if square_bronze_cb then
                square_bronze_cb:SetShown(isSquare)
            end
            if isSquare then
                if height_slider then height_slider:Show() end
                if width_slider and width_slider.label then
                    width_slider.label:SetText("minimap width:")
                end
                if width_slider then
                    width_slider.tooltip = "exact width of the minimap in pixels."
                end
            else
                if height_slider then height_slider:Hide() end
                if width_slider and width_slider.label then
                    width_slider.label:SetText("minimap size:")
                end
                if width_slider then
                    width_slider.tooltip = "overall diameter of the circular minimap in pixels."
                end
            end
        end

        local square_cb = ui.checkbox(minimap_panel, "square minimap", "minimap_square", function(checked)
            SfuiDB._minimapSquareCustomized = true
            if sfui.map and sfui.map.square and sfui.map.square.SetEnabled then
                sfui.map.square:SetEnabled(checked)
            end
            update_dim_controls()
        end, "forces the minimap into a sleek, lean square with 1px border.")
        square_cb:SetPoint("TOPLEFT", minimap_header, "BOTTOMLEFT", 0, -10)

        square_bronze_cb = ui.checkbox(minimap_panel, "bronze theme", function()
            if sfui.map and sfui.map.square and sfui.map.square.IsBronzeTheme then
                return sfui.map.square:IsBronzeTheme()
            end
            return false
        end, function(checked)
            SfuiDB._minimapSquareBronzeCustomized = true
            SfuiDB.minimap_square_bronze = checked
            if sfui.map and sfui.map.square and sfui.map.square.SetBronzeTheme then
                sfui.map.square:SetBronzeTheme(checked)
            end
        end, "applies sculpted bronze metal borders and ornate corner brackets to the square minimap.")
        square_bronze_cb:SetPoint("LEFT", square_cb.text, "RIGHT", 25, 0)

        local collect_cb = ui.checkbox(minimap_panel, "collect buttons", "minimap_collect_buttons", function(checked)
            sfui.minimap.enable_button_manager(checked)
        end, "collects minimap buttons into a bar.")
        collect_cb:SetPoint("TOPLEFT", square_cb, "BOTTOMLEFT", 0, -10)

        local mouseover_cb = ui.checkbox(minimap_panel, "mouseover only", "minimap_buttons_mouseover", function()
            if SfuiDB.minimap_collect_buttons then
                C_Timer.After(0.1, function()
                    sfui.minimap.enable_button_manager(false)
                    sfui.minimap.enable_button_manager(true)
                end)
            end
        end, "only show the button bar when hovering the minimap. also moves group finder eye to top left.")
        mouseover_cb:SetPoint("TOPLEFT", collect_cb, "BOTTOMLEFT", 0, -10)

        local dock_mail_cb = ui.checkbox(minimap_panel, "dock mail icon", "minimap_dock_mail", function()
            if sfui.minimap.update_indicator_positions then
                sfui.minimap.update_indicator_positions()
            end
            if sfui.minimap.arrange_buttons then
                sfui.minimap.arrange_buttons()
            end
        end, "docks the mail notification icon into the minimap button collection frame.")
        dock_mail_cb:SetPoint("TOPLEFT", mouseover_cb, "BOTTOMLEFT", 0, -10)

        local system_mode_options = {
            { text = "fps & latency", value = "system" },
            { text = "clock", value = "clock" },
        }

        local cur_system_mode = (SfuiDB and SfuiDB.minimap_system_mode) or "system"
        local system_dropdown, system_mode_label = ui.labeled_dropdown(minimap_panel, "system info display:", system_mode_options, function(val)
            if SfuiDB then
                SfuiDB.minimap_system_mode = val
            end
            if sfui.minimap.update_system_button then
                sfui.minimap.update_system_button()
            end
            if sfui.minimap.arrange_buttons then
                sfui.minimap.arrange_buttons()
            end
        end, cur_system_mode, "md", dock_mail_cb, ui.GAP_CTRL)
        system_dropdown.tooltip = "choose default display for the button collection frame (left-click the text in-game to cycle anytime)."

        local last_anchor = system_mode_label
        if sfui.isCamelot then
            local status_cb = ui.checkbox(minimap_panel, "show status indicators", "minimap_show_status", function()
                sfui.minimap.update_location_bar()
            end, "shows resting (zzz) and pvp tags in the location text.")
            status_cb:SetPoint("TOPLEFT", last_anchor, "BOTTOMLEFT", 0, -14)
            last_anchor = status_cb
        end

        if _G.C_Weather then
            local weather_cb = ui.checkbox(minimap_panel, "show weather indicator", "minimap_show_weather", function()
                sfui.minimap.update_status()
            end, "shows ambient weather icon (rain, snow, sandstorm) beside the day/night indicator.")
            weather_cb:SetPoint("TOPLEFT", last_anchor, "BOTTOMLEFT", 0, -10)
            last_anchor = weather_cb
        end

        local location_cb = ui.checkbox(minimap_panel, "show location text", "minimap_show_location", function()
            sfui.minimap.update_location_bar()
        end, "shows the zone name location text above the minimap.")
        location_cb:SetPoint("TOPLEFT", last_anchor, "BOTTOMLEFT", 0, -10)
        last_anchor = location_cb

        if not sfui.isRetail then
            local zone_levels_cb = ui.checkbox(minimap_panel, "world map zone levels", function()
                return SfuiDB == nil or SfuiDB.mapShowZoneLevels ~= false
            end, function(checked)
                SfuiDB = SfuiDB or {}
                SfuiDB.mapShowZoneLevels = checked
                if sfui.zonelevels and sfui.zonelevels.Refresh then sfui.zonelevels.Refresh() end
            end, "shows zone level ranges under hovered zone names on the continent world map.")
            zone_levels_cb:SetPoint("TOPLEFT", last_anchor, "BOTTOMLEFT", 0, -10)

            local zone_fishing_cb = ui.checkbox(minimap_panel, "world map fishing skill", function()
                return SfuiDB == nil or SfuiDB.mapShowZoneFishing ~= false
            end, function(checked)
                SfuiDB = SfuiDB or {}
                SfuiDB.mapShowZoneFishing = checked
                if sfui.zonelevels and sfui.zonelevels.Refresh then sfui.zonelevels.Refresh() end
            end, "shows required and 0%-getaway fishing skill on world map zone labels.")
            zone_fishing_cb:SetPoint("TOPLEFT", zone_levels_cb, "BOTTOMLEFT", 0, -10)

            local gather_skill_cb = ui.checkbox(minimap_panel, "node tooltip gather skill", function()
                return SfuiDB == nil or SfuiDB.tooltipGatherSkill ~= false
            end, function(checked)
                SfuiDB = SfuiDB or {}
                SfuiDB.tooltipGatherSkill = checked
                if sfui.gatherskill and sfui.gatherskill.Refresh then sfui.gatherskill.Refresh() end
            end, "shows required herbalism/mining skill colored by skill-up odds on world nodes and minimap blips.")
            gather_skill_cb:SetPoint("TOPLEFT", zone_fishing_cb, "BOTTOMLEFT", 0, -10)

            last_anchor = gather_skill_cb
        end

        local autozoom_cb = ui.checkbox(minimap_panel, "enable autozoom", "minimap_auto_zoom", function()
            sfui.minimap.reset_zoom_timer()
        end, "automatically resets minimap zoom after a delay.")
        autozoom_cb:SetPoint("TOPLEFT", last_anchor, "BOTTOMLEFT", 0, -10)

        local autozoom_delay = ui.slider(minimap_panel, "autozoom delay:", "minimap_auto_zoom_delay", 1, 30, 1,
            function()
                sfui.minimap.reset_zoom_timer()
            end, "seconds to wait before automatically zooming out.", "sm")
        autozoom_delay:SetPoint("TOPLEFT", autozoom_cb, "BOTTOMLEFT", 0, -15)

        if SfuiDB then
            local isBronzeCamelot = (sfui.isCamelot or (sfui.compat and sfui.compat.is_camelot))
                and (sfui.theme and sfui.theme.IsCamelotActive and sfui.theme.IsCamelotActive())
            if SfuiDB.minimap_square == nil then
                SfuiDB.minimap_square = not isBronzeCamelot
            elseif isBronzeCamelot and SfuiDB.minimap_square == true and not SfuiDB._minimapSquareCustomized then
                SfuiDB.minimap_square = false
            end
            if SfuiDB.minimap_square_bronze == nil then
                SfuiDB.minimap_square_bronze = (sfui.config and sfui.config.minimap and sfui.config.minimap.square_bronze ~= nil)
                    and sfui.config.minimap.square_bronze
                    or isBronzeCamelot
            end
            if SfuiDB.minimap_show_location == nil then
                SfuiDB.minimap_show_location = true
            end
            if SfuiDB.minimap_dock_mail == nil then
                SfuiDB.minimap_dock_mail = true
            end
            if SfuiDB.minimap_zone_x == nil then
                SfuiDB.minimap_zone_x = (sfui.config.minimap and sfui.config.minimap.zone_x) or 0
            end
            if SfuiDB.minimap_zone_y == nil then
                SfuiDB.minimap_zone_y = (sfui.config.minimap and sfui.config.minimap.zone_y) or 35
            end
            if SfuiDB.minimap_width == nil then
                SfuiDB.minimap_width = (sfui.config.minimap and (sfui.config.minimap.width or sfui.config.minimap.default_size)) or 220
            end
            if SfuiDB.minimap_height == nil then
                SfuiDB.minimap_height = (sfui.config.minimap and (sfui.config.minimap.height or sfui.config.minimap.default_size)) or 220
            end
            if SfuiDB.minimap_x == nil then
                SfuiDB.minimap_x = (sfui.config.minimap and sfui.config.minimap.x) or 0
            end
            if SfuiDB.minimap_y == nil then
                SfuiDB.minimap_y = (sfui.config.minimap and sfui.config.minimap.y) or 35
            end
            if SfuiDB.minimap_point == nil then
                SfuiDB.minimap_point = (sfui.config.minimap and sfui.config.minimap.point) or "BOTTOMRIGHT"
            end
        end

        local dim_header = ui.section(minimap_panel, "minimap dimensions", autozoom_delay, ui.GAP_SECTION)

        width_slider = ui.slider(minimap_panel, "minimap width:", "minimap_width", 100, 600, 1,
            function(val)
                sfui.minimap.update_dimensions(val, nil)
            end, "exact width of the minimap in pixels.", "sm")
        width_slider:SetPoint("TOPLEFT", dim_header, "BOTTOMLEFT", 0, -10)

        height_slider = ui.slider(minimap_panel, "minimap height:", "minimap_height", 100, 600, 1,
            function(val)
                sfui.minimap.update_dimensions(nil, val)
            end, "exact height of the minimap in pixels.", "sm")
        height_slider:SetPoint("TOPLEFT", width_slider, "TOPLEFT", COL2_X, 0)

        update_dim_controls()

        local reset_dim_btn = ui.button(minimap_panel, "reset dimensions", "md", function()
            local defW = (sfui.config.minimap and (sfui.config.minimap.width or sfui.config.minimap.default_size)) or 220
            local defH = (sfui.config.minimap and (sfui.config.minimap.height or sfui.config.minimap.default_size)) or 220
            SfuiDB.minimap_width = defW
            SfuiDB.minimap_height = defH
            width_slider:SetSliderValue(defW)
            height_slider:SetSliderValue(defH)
            sfui.minimap.update_dimensions(defW, defH)
            update_dim_controls()
        end)
        reset_dim_btn:SetPoint("TOPLEFT", width_slider, "BOTTOMLEFT", 0, -10)

        local pos_header = ui.section(minimap_panel, "minimap position", reset_dim_btn, ui.GAP_SECTION)

        local anchor_options = {
            { text = "bottom right (default)", value = "BOTTOMRIGHT" },
            { text = "bottom left", value = "BOTTOMLEFT" },
            { text = "bottom", value = "BOTTOM" },
            { text = "top right", value = "TOPRIGHT" },
            { text = "top left", value = "TOPLEFT" },
            { text = "top", value = "TOP" },
            { text = "center", value = "CENTER" },
        }

        local cur_anchor = (SfuiDB and SfuiDB.minimap_point) or (sfui.config.minimap and sfui.config.minimap.point) or "BOTTOMRIGHT"
        local anchor_dropdown, anchor_label = ui.labeled_dropdown(minimap_panel, "anchor point:", anchor_options, function(val)
            SfuiDB._minimapPositionCustomized = true
            SfuiDB.minimap_point = val
            SfuiDB.minimap_relative_point = val
            sfui.minimap.update_position()
        end, cur_anchor, "md", pos_header, -10)
        anchor_dropdown.tooltip = "screen anchor corner for the minimap."

        local map_x_slider = ui.slider(minimap_panel, "offset x:", "minimap_x", -2500, 2500, 1,
            function(val)
                SfuiDB._minimapPositionCustomized = true
                sfui.minimap.update_position(val, nil)
            end, "horizontal offset of the minimap.", "sm")
        map_x_slider:SetPoint("TOPLEFT", anchor_label, "BOTTOMLEFT", 0, -14)

        local map_y_slider = ui.slider(minimap_panel, "offset y:", "minimap_y", -2500, 2500, 1,
            function(val)
                SfuiDB._minimapPositionCustomized = true
                sfui.minimap.update_position(nil, val)
            end, "vertical offset of the minimap.", "sm")
        map_y_slider:SetPoint("TOPLEFT", map_x_slider, "TOPLEFT", COL2_X, 0)

        local reset_map_pos_btn = ui.button(minimap_panel, "reset position", "md", function()
            local defPoint = (sfui.config.minimap and sfui.config.minimap.point) or "BOTTOMRIGHT"
            local defX = (sfui.config.minimap and sfui.config.minimap.x) or 0
            local defY = (sfui.config.minimap and sfui.config.minimap.y) or 35
            SfuiDB._minimapPositionCustomized = nil
            SfuiDB.minimap_point = defPoint
            SfuiDB.minimap_relative_point = defPoint
            SfuiDB.minimap_x = defX
            SfuiDB.minimap_y = defY
            if anchor_dropdown and anchor_dropdown.SetSelectedValue then
                anchor_dropdown:SetSelectedValue(defPoint)
            end
            map_x_slider:SetSliderValue(defX)
            map_y_slider:SetSliderValue(defY)
            sfui.minimap.update_position(defX, defY, defPoint, defPoint)
        end)
        reset_map_pos_btn:SetPoint("TOPLEFT", map_x_slider, "BOTTOMLEFT", 0, -10)

        local edit_mode_btn = (sfui.options and sfui.options.create_movers_toggle_button)
            and sfui.options.create_movers_toggle_button(minimap_panel, { register_panel_refresh = true })
            or ui.button(minimap_panel, "unlock / move ui", "md")
        edit_mode_btn:SetPoint("LEFT", reset_map_pos_btn, "RIGHT", ui.GAP_INLINE, 0)

        local bar_header = ui.section(minimap_panel, "button collection position", reset_map_pos_btn, ui.GAP_SECTION)

        local pos_x_slider = ui.slider(minimap_panel, "offset x:", "minimap_button_x", -1000, 1000, 1,
            function()
                sfui.minimap.update_button_bar_position()
            end, "horizontal offset of the button collection frame.", "sm")
        pos_x_slider:SetPoint("TOPLEFT", bar_header, "BOTTOMLEFT", 0, -10)

        local pos_y_slider = ui.slider(minimap_panel, "offset y:", "minimap_button_y", -1000, 1000, 1,
            function()
                sfui.minimap.update_button_bar_position()
            end, "vertical offset from bottom of minimap (0 = stacked directly underneath).", "sm")
        pos_y_slider:SetPoint("TOPLEFT", pos_x_slider, "TOPLEFT", COL2_X, 0)

        local reset_pos_btn = ui.button(minimap_panel, "reset position", "md", function()
            local def = sfui.config.minimap and sfui.config.minimap.button_bar
            local defX = (def and def.defaultX) or 0
            local defY = (def and def.defaultY) or 30
            SfuiDB.minimap_button_x = defX
            SfuiDB.minimap_button_y = defY
            pos_x_slider:SetSliderValue(defX)
            pos_y_slider:SetSliderValue(defY)
            sfui.minimap.update_button_bar_position()
        end)
        reset_pos_btn:SetPoint("TOPLEFT", pos_x_slider, "BOTTOMLEFT", 0, -10)

        local loc_header = ui.section(minimap_panel, "location text position", reset_pos_btn, ui.GAP_SECTION)

        local loc_x_slider = ui.slider(minimap_panel, "offset x:", "minimap_zone_x", -500, 500, 1,
            function(val)
                if SfuiDB then SfuiDB._minimapZoneCustomized = true end
                sfui.minimap.update_location_bar(val, nil)
            end, "horizontal offset of the location text.", "sm")
        loc_x_slider:SetPoint("TOPLEFT", loc_header, "BOTTOMLEFT", 0, -10)

        local loc_y_slider = ui.slider(minimap_panel, "offset y:", "minimap_zone_y", -500, 500, 1,
            function(val)
                if SfuiDB then SfuiDB._minimapZoneCustomized = true end
                sfui.minimap.update_location_bar(nil, val)
            end, "vertical offset of the location text from the top of the minimap.", "sm")
        loc_y_slider:SetPoint("TOPLEFT", loc_x_slider, "TOPLEFT", COL2_X, 0)

        local reset_loc_btn = ui.button(minimap_panel, "reset position", "md", function()
            local defX = (sfui.config.minimap and sfui.config.minimap.zone_x) or 0
            local defY = (sfui.config.minimap and sfui.config.minimap.zone_y) or 35
            if SfuiDB then
                SfuiDB._minimapZoneCustomized = nil
                SfuiDB.minimap_zone_x = defX
                SfuiDB.minimap_zone_y = defY
            end
            loc_x_slider:SetSliderValue(defX)
            loc_y_slider:SetSliderValue(defY)
            sfui.minimap.update_location_bar(defX, defY)
        end)
        reset_loc_btn:SetPoint("TOPLEFT", loc_x_slider, "BOTTOMLEFT", 0, -10)

        if not sfui.isRetail then
            if SfuiDB then
                if SfuiDB.overlay_size == nil then SfuiDB.overlay_size = 560 end
                if SfuiDB.overlay_alpha == nil then SfuiDB.overlay_alpha = 0.85 end
                if SfuiDB.overlay_combat_alpha == nil then SfuiDB.overlay_combat_alpha = 0.22 end
                if SfuiDB.overlay_instance_alpha == nil then SfuiDB.overlay_instance_alpha = 0.35 end
                if SfuiDB.overlay_hide_on_panels == nil then SfuiDB.overlay_hide_on_panels = true end
                if SfuiDB.overlay_zoom == nil then SfuiDB.overlay_zoom = 1 end
                if SfuiDB.overlay_pins_mode == nil then SfuiDB.overlay_pins_mode = "auto" end
                if SfuiDB.overlay_alt_interactive == nil then SfuiDB.overlay_alt_interactive = true end
                if SfuiDB.overlay_rotate == nil then SfuiDB.overlay_rotate = true end
                if SfuiDB.overlay_compass == nil then SfuiDB.overlay_compass = true end
            end

            local overlay_header = ui.section(minimap_panel, "minimap overlay", reset_loc_btn, ui.GAP_SECTION)

            local toggle_overlay_btn = ui.button(minimap_panel, "toggle overlay", "md", function()
                if sfui.map and sfui.map.overlay and sfui.map.overlay.Toggle then
                    sfui.map.overlay:Toggle()
                end
            end)
            toggle_overlay_btn:SetPoint("TOPLEFT", overlay_header, "BOTTOMLEFT", 0, -10)

            local alt_hover_cb = ui.checkbox(minimap_panel, "alt-hover & scroll", "overlay_alt_interactive", function()
                if sfui.map and sfui.map.overlay and sfui.map.overlay.RefreshLayout then
                    sfui.map.overlay:RefreshLayout()
                end
            end, "keeps center-screen overlay click-through unless holding alt (alt-hover tooltips, alt+scroll zoom, alt+shift+scroll opacity).")
            alt_hover_cb:SetPoint("LEFT", toggle_overlay_btn, "RIGHT", 14, 0)

            local rotate_overlay_cb = ui.checkbox(minimap_panel, "rotate with player", "overlay_rotate", function()
                if sfui.map and sfui.map.overlay and sfui.map.overlay.RefreshLayout then
                    sfui.map.overlay:RefreshLayout()
                end
            end, "rotates the overlay minimap and pins with your character's facing; restores your normal minimap rotation setting when closed.")
            rotate_overlay_cb:SetPoint("LEFT", alt_hover_cb.text, "RIGHT", 20, 0)

            local hide_panels_cb = ui.checkbox(minimap_panel, "hide on ui panels", "overlay_hide_on_panels", function()
                if sfui.map and sfui.map.overlay and sfui.map.overlay.RefreshLayout then
                    sfui.map.overlay:RefreshLayout()
                end
            end, "temporarily fades the overlay out while the world map or character panels are open.")
            hide_panels_cb:SetPoint("TOPLEFT", toggle_overlay_btn, "BOTTOMLEFT", 0, -10)

            local compass_cb = ui.checkbox(minimap_panel, "show compass", "overlay_compass", function()
                if sfui.map and sfui.map.compass and sfui.map.compass.SyncState then
                    sfui.map.compass:SyncState()
                end
            end, "displays a minimal themed compass above the experience bar while the overlay is active.")
            compass_cb:SetPoint("LEFT", hide_panels_cb.text, "RIGHT", 20, 0)

            local reset_overlay_pos_btn = ui.button(minimap_panel, "reset overlay pos", "md", function()
                if sfui.map and sfui.map.overlay and sfui.map.overlay.HandleSlash then
                    sfui.map.overlay:HandleSlash("resetpos")
                end
            end)
            reset_overlay_pos_btn:SetPoint("LEFT", compass_cb.text, "RIGHT", 20, 0)

            local pin_mode_options = {
                { text = "auto (active quests)", value = "auto" },
                { text = "questiedb (active quests)", value = "questiedb" },
                { text = "blizzard + sfui only", value = "blizzard" },
                { text = "none (off)", value = "off" },
            }
            local cur_pin_mode = (SfuiDB and SfuiDB.overlay_pins_mode) or "auto"
            local pin_mode_dropdown, pin_mode_label = ui.labeled_dropdown(minimap_panel, "pin source:", pin_mode_options, function(val)
                if SfuiDB then
                    SfuiDB.overlay_pins_mode = val
                end
                if sfui.map and sfui.map.overlay and sfui.map.overlay.HandleSlash then
                    sfui.map.overlay:HandleSlash("pins " .. tostring(val))
                end
            end, cur_pin_mode, "md", hide_panels_cb, -14)
            pin_mode_dropdown.tooltip = "choose active quest pins (questie or lean questiedb), blizzard/sfui pins only, or off."

            local overlay_size_slider = ui.slider(minimap_panel, "overlay size:", "overlay_size", 240, 1000, 10,
                function()
                    if sfui.map and sfui.map.overlay and sfui.map.overlay.RefreshLayout then
                        sfui.map.overlay:RefreshLayout()
                    end
                end, "diameter of the center-screen overlay canvas in pixels.", "sm")
            overlay_size_slider:SetPoint("TOPLEFT", pin_mode_label, "BOTTOMLEFT", 0, -14)

            local overlay_zoom_slider = ui.slider(minimap_panel, "overlay zoom:", "overlay_zoom", 0, 5, 1,
                function(val)
                    if sfui.map and sfui.map.overlay and sfui.map.overlay.HandleSlash then
                        sfui.map.overlay:HandleSlash("zoom " .. tostring(val))
                    end
                end, "minimap zoom level used while the arpg overlay is active.", "sm")
            overlay_zoom_slider:SetPoint("TOPLEFT", overlay_size_slider, "TOPLEFT", COL2_X, 0)

            local overlay_alpha_slider = ui.slider(minimap_panel, "contour opacity:", "overlay_alpha", 0.15, 1.0, 0.05,
                function()
                    if sfui.map and sfui.map.overlay and sfui.map.overlay.RefreshLayout then
                        sfui.map.overlay:RefreshLayout()
                    end
                end, "opacity of contour lines and wall hatching over gameplay.", "sm")
            overlay_alpha_slider:SetPoint("TOPLEFT", overlay_size_slider, "BOTTOMLEFT", 0, -10)

            local overlay_combat_alpha_slider = ui.slider(minimap_panel, "combat opacity:", "overlay_combat_alpha", 0.05, 1.0, 0.05,
                function()
                    if sfui.map and sfui.map.overlay and sfui.map.overlay.RefreshLayout then
                        sfui.map.overlay:RefreshLayout()
                    end
                end, "maximum overlay opacity while in combat.", "sm")
            overlay_combat_alpha_slider:SetPoint("TOPLEFT", overlay_alpha_slider, "TOPLEFT", COL2_X, 0)

            local overlay_inst_alpha_slider = ui.slider(minimap_panel, "instance opacity:", "overlay_instance_alpha", 0.10, 1.0, 0.05,
                function()
                    if sfui.map and sfui.map.overlay and sfui.map.overlay.RefreshLayout then
                        sfui.map.overlay:RefreshLayout()
                    end
                end, "opacity of the native minimap fallback inside unmapped zones and dungeons.", "sm")
            overlay_inst_alpha_slider:SetPoint("TOPLEFT", overlay_alpha_slider, "BOTTOMLEFT", 0, -10)
        end
    end,
    onShow = function(minimap_panel)
        if minimap_panel and minimap_panel._refreshMoversBtn then
            minimap_panel._refreshMoversBtn()
        end
    end,
})
