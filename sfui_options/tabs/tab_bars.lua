local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local common = sfui.common

sfui.options.RegisterTab({
    id = "bars",
    name = "bars",
    icon = "Interface\\Icons\\Spell_Shadow_ManaBurn",
    build = function(bars_panel)
        local ui = sfui.options.ui

        local bars_header = ui.title(bars_panel, "bar settings")

        -- Bar Toggles
        local toggles_header = ui.section(bars_panel, "active bar modules", bars_header, -14)

        local health_bar_cb = ui.checkbox(bars_panel, "enable health bar", function()
            return (SfuiDB == nil or SfuiDB.enableHealthBar ~= false)
        end, function(checked)
            SfuiDB = SfuiDB or {}
            SfuiDB.enableHealthBar = checked
            sfui.bars:on_state_changed()
        end, "toggles the health bar.")
        health_bar_cb:SetPoint("TOPLEFT", toggles_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local power_bar_cb = ui.checkbox(bars_panel, "enable power bar", function()
            return (SfuiDB == nil or SfuiDB.enablePowerBar ~= false)
        end, function(checked)
            SfuiDB = SfuiDB or {}
            SfuiDB.enablePowerBar = checked
            sfui.bars:on_state_changed()
        end, "toggles the primary power bar.")
        power_bar_cb:SetPoint("TOPLEFT", health_bar_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local secondary_power_cb = ui.checkbox(bars_panel, "enable secondary power bar", function()
            return (SfuiDB == nil or SfuiDB.enableSecondaryPowerBar ~= false)
        end, function(checked)
            SfuiDB = SfuiDB or {}
            SfuiDB.enableSecondaryPowerBar = checked
            sfui.bars:on_state_changed()
        end, "toggles the secondary power bar (e.g., chi, holy power).")
        secondary_power_cb:SetPoint("TOPLEFT", power_bar_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local vigor_bar_cb = ui.checkbox(bars_panel, "enable vigor bar", function()
            return (SfuiDB == nil or SfuiDB.enableVigorBar ~= false)
        end, function(checked)
            SfuiDB = SfuiDB or {}
            SfuiDB.enableVigorBar = checked
            sfui.bars:on_state_changed()
        end, "toggles the vigor bar (skyriding).")
        vigor_bar_cb:SetPoint("TOPLEFT", secondary_power_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local mount_speed_cb = ui.checkbox(bars_panel, "enable mount speed bar", function()
            return (SfuiDB == nil or SfuiDB.enableMountSpeedBar ~= false)
        end, function(checked)
            SfuiDB = SfuiDB or {}
            SfuiDB.enableMountSpeedBar = checked
            sfui.bars:on_state_changed()
        end, "toggles the mount speed bar (skyriding).")
        mount_speed_cb:SetPoint("TOPLEFT", vigor_bar_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local last_toggle_cb = mount_speed_cb
        if not sfui.isRetail and sfui.swing then
            local swing_bar_cb = ui.checkbox(bars_panel, "enable swing timer bars", function()
                return (SfuiDB == nil or SfuiDB.enableSwingBars ~= false)
            end, function(checked)
                SfuiDB = SfuiDB or {}
                SfuiDB.enableSwingBars = checked
                if sfui.swing and sfui.swing.UpdateVisibility then
                    sfui.swing.UpdateVisibility()
                end
                sfui.bars.update_bar_visibility()
            end, "toggles the 3-weapon swing timer bars (classic).")
            swing_bar_cb:SetPoint("TOPLEFT", last_toggle_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)
            last_toggle_cb = swing_bar_cb
        end

        if not sfui.isRetail then
            if sfui.target then
                local target_bar_cb = ui.checkbox(bars_panel, "enable target bar", function()
                    return (SfuiDB == nil or SfuiDB.enableTargetBar ~= false)
                end, function(checked)
                    SfuiDB = SfuiDB or {}
                    SfuiDB.enableTargetBar = checked
                    if sfui.target and sfui.target.UpdateVisibility then
                        sfui.target.UpdateVisibility()
                    end
                end, "toggles the target bar.")
                target_bar_cb:SetPoint("TOPLEFT", last_toggle_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)
                last_toggle_cb = target_bar_cb
            end

            if sfui.threat then
                local threat_bar_cb = ui.checkbox(bars_panel, "enable threat bar", function()
                    return (SfuiDB == nil or SfuiDB.enableThreatBar ~= false)
                end, function(checked)
                    SfuiDB = SfuiDB or {}
                    SfuiDB.enableThreatBar = checked
                    sfui.threat.UpdateVisibility()
                end, "master toggle for the threat bar above the player health bar.")
                threat_bar_cb:SetPoint("TOPLEFT", last_toggle_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)
                last_toggle_cb = threat_bar_cb

                local threat_group_cb = ui.checkbox(bars_panel, "auto enable while grouped", function()
                    return (SfuiDB == nil or SfuiDB.threatBarGroup ~= false)
                end, function(checked)
                    SfuiDB = SfuiDB or {}
                    SfuiDB.threatBarGroup = checked
                    sfui.threat.UpdateVisibility()
                end, "automatically show threat bar when in a party or raid.")
                threat_group_cb:SetPoint("TOPLEFT", last_toggle_cb, "BOTTOMLEFT", 0, -6)
                last_toggle_cb = threat_group_cb

                local threat_pet_cb = ui.checkbox(bars_panel, "auto enable with pet", function()
                    return (SfuiDB == nil or SfuiDB.threatBarPet ~= false)
                end, function(checked)
                    SfuiDB = SfuiDB or {}
                    SfuiDB.threatBarPet = checked
                    sfui.threat.UpdateVisibility()
                end, "automatically show threat bar when you have an active pet.")
                threat_pet_cb:SetPoint("TOPLEFT", last_toggle_cb, "BOTTOMLEFT", 0, -6)
                last_toggle_cb = threat_pet_cb

                local threat_solo_cb = ui.checkbox(bars_panel, "show when solo", function()
                    return (SfuiDB and SfuiDB.threatBarSolo == true)
                end, function(checked)
                    SfuiDB = SfuiDB or {}
                    SfuiDB.threatBarSolo = checked
                    sfui.threat.UpdateVisibility()
                end, "show threat bar even when solo without a pet (disabled by default).")
                threat_solo_cb:SetPoint("TOPLEFT", last_toggle_cb, "BOTTOMLEFT", 0, -6)
                last_toggle_cb = threat_solo_cb
            end

            local _, pClass = UnitClass("player")
            if (pClass == "HUNTER" or pClass == "WARLOCK") and sfui.pet then
                local pet_bar_cb = ui.checkbox(bars_panel, "enable pet frame", function()
                    return (SfuiDB == nil or SfuiDB.enablePetBar ~= false)
                end, function(checked)
                    SfuiDB = SfuiDB or {}
                    SfuiDB.enablePetBar = checked
                    if sfui.pet and sfui.pet.UpdateVisibility then
                        sfui.pet.UpdateVisibility()
                    end
                end, "toggles the hunter & warlock companion pet frame to the right of the healthbar.")
                pet_bar_cb:SetPoint("TOPLEFT", last_toggle_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)
                last_toggle_cb = pet_bar_cb
            end
            if sfui.flighttimer then
                local flight_bar_cb = ui.checkbox(bars_panel, "enable flight timer", function()
                    return (SfuiDB == nil or SfuiDB.enableFlightTimer ~= false)
                end, function(checked)
                    SfuiDB = SfuiDB or {}
                    SfuiDB.enableFlightTimer = checked
                    if sfui.flighttimer and sfui.flighttimer.Apply then
                        sfui.flighttimer.Apply()
                    end
                end, "self-calibrating taxi timer bar with intermediate stops and early landing button.")
                flight_bar_cb:SetPoint("TOPLEFT", last_toggle_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)

                local flight_btns = ui.button_row(bars_panel, {
                    { "test flight timer", "md", function()
                        if sfui.flighttimer and sfui.flighttimer.TogglePreview then
                            sfui.flighttimer.TogglePreview()
                        end
                    end, "toggles a live preview of the flight timer bar." },
                    { "reset flight timer", "md", function()
                        if sfui.flighttimer and sfui.flighttimer.ResetPosition then
                            sfui.flighttimer.ResetPosition()
                        end
                    end, "resets flight timer position back to default." },
                }, flight_bar_cb, -6, 8)

                last_toggle_cb = flight_btns[1]
            end
        end

        -- Out of Combat Visibility
        local ooc_header = ui.section(bars_panel, "out of combat visibility", last_toggle_cb, -20)

        local ooc_always_cb = ui.checkbox(bars_panel, "always show out of combat", function()
            return (SfuiDB and SfuiDB.bars_oocAlways == true)
        end, function(checked)
            SfuiDB = SfuiDB or {}
            SfuiDB.bars_oocAlways = checked
            sfui.bars.update_bar_visibility()
        end, "always keep the health, power, and pet bars visible even when idle out of combat.")
        ooc_always_cb:SetPoint("TOPLEFT", ooc_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local health_missing_cb = ui.checkbox(bars_panel, "show when health missing", function()
            return (SfuiDB == nil or SfuiDB.bars_showHealthMissing ~= false)
        end, function(checked)
            SfuiDB = SfuiDB or {}
            SfuiDB.bars_showHealthMissing = checked
            sfui.bars.update_bar_visibility()
        end, "shows the bars out of combat when your or your pet's health is below maximum.")
        health_missing_cb:SetPoint("TOPLEFT", ooc_always_cb, "BOTTOMLEFT", 0, -6)

        local power_missing_cb = ui.checkbox(bars_panel, "show when power missing", function()
            return (SfuiDB and SfuiDB.bars_showPowerMissing == true)
        end, function(checked)
            SfuiDB = SfuiDB or {}
            SfuiDB.bars_showPowerMissing = checked
            sfui.bars.update_bar_visibility()
        end, "shows the bars out of combat when mana or energy is missing, or when rage or runic power is above zero.")
        power_missing_cb:SetPoint("TOPLEFT", health_missing_cb, "BOTTOMLEFT", 0, -6)

        local casting_cb = ui.checkbox(bars_panel, "show when casting / channeling", function()
            return (SfuiDB and SfuiDB.bars_showCasting == true)
        end, function(checked)
            SfuiDB = SfuiDB or {}
            SfuiDB.bars_showCasting = checked
            sfui.bars.update_bar_visibility()
        end, "shows the bars out of combat while actively casting or channeling a spell.")
        casting_cb:SetPoint("TOPLEFT", power_missing_cb, "BOTTOMLEFT", 0, -6)

        local friendly_cb = ui.checkbox(bars_panel, "show on friendly target", function()
            return (SfuiDB and SfuiDB.bars_showFriendlyTarget == true)
        end, function(checked)
            SfuiDB = SfuiDB or {}
            SfuiDB.bars_showFriendlyTarget = checked
            sfui.bars.update_bar_visibility()
        end, "shows the bars out of combat whenever you have a friendly target selected.")
        friendly_cb:SetPoint("TOPLEFT", casting_cb, "BOTTOMLEFT", 0, -6)

        -- Health Bar Position
        local position_header = ui.section(bars_panel, "health bar position", friendly_cb, -20)

        local health_x_slider = ui.slider(bars_panel, "x:", "healthBarX", -1000, 1000, 1, function()
            sfui.bars:update_health_bar_position()
        end)
        health_x_slider:SetPoint("TOPLEFT", position_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local health_y_slider = ui.slider(bars_panel, "y:", "healthBarY", -1000, 1000, 1, function()
            sfui.bars:update_health_bar_position()
        end)
        health_y_slider:SetPoint("LEFT", health_x_slider, "RIGHT", 10, 0)

        local pos_specs = {
            { "reset position", "md", function()
                local def = sfui.config.healthBar.pos
                SfuiDB.healthBarX = def.x
                SfuiDB.healthBarY = def.y
                health_x_slider:SetSliderValue(def.x)
                health_y_slider:SetSliderValue(def.y)
                sfui.bars:update_health_bar_position()
            end },
        }
        if not sfui.isRetail and sfui.target then
            pos_specs[#pos_specs + 1] = { "reset target position", "lg", function()
                if sfui.target and sfui.target.ResetPosition then
                    sfui.target.ResetPosition()
                end
            end }
        end
        local pos_btns = ui.button_row(bars_panel, pos_specs, health_x_slider, ui.GAP_HEADER, 10)

        -- Health Bar Colors
        local color_header = ui.section(bars_panel, "health bar colors", pos_btns[1], -20)

        local fg_color_label = ui.label(bars_panel, "foreground:", color_header, ui.GAP_HEADER)

        local fg_color_swatch = common.create_color_swatch(bars_panel, SfuiDB.healthBarColor or sfui.config.healthBar.color,
            function(r, green, b)
                SfuiDB.healthBarColor = { r, green, b, 1 }
                sfui.bars:on_state_changed()
            end)
        fg_color_swatch:SetPoint("LEFT", fg_color_label, "RIGHT", 5, 0)

        local bg_color_label = ui.label(bars_panel, "backdrop:")
        bg_color_label:ClearAllPoints()
        bg_color_label:SetPoint("LEFT", fg_color_swatch, "RIGHT", 15, 0)

        local bg_color_swatch = common.create_color_swatch(bars_panel,
            SfuiDB.healthBarBackdropColor or sfui.config.healthBar.backdrop.color, function(r, green, b)
                SfuiDB.healthBarBackdropColor = { r, green, b, 0.5 }
                sfui.bars:on_state_changed()
            end)
        bg_color_swatch:SetPoint("LEFT", bg_color_label, "RIGHT", 5, 0)

        bars_panel.customContentHeight = 765
    end,
    onHide = function()
        local moversOpen = sfui.options and sfui.options.is_movers_unlocked and sfui.options.is_movers_unlocked()
        if not moversOpen and sfui.flighttimer and sfui.flighttimer.StopPreview then
            sfui.flighttimer.StopPreview()
        end
    end,
})
