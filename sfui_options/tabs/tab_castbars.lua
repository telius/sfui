local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local g = sfui.config

sfui.options.RegisterTab({
    id = "castbars",
    name = "castbars",
    icon = "Interface\\Icons\\Spell_Shadow_Haunting",
    build = function(castbar_panel)
        local ui = sfui.options.ui
        local notify_setting_changed = sfui.options.notify_setting_changed

        local castbar_header = ui.title(castbar_panel, "castbar settings")

        local test_all_btn = ui.button(castbar_panel, "test preview (both)", "md", function()
            sfui.castbar.show_test_preview(8)
        end)
        test_all_btn:SetPoint("LEFT", castbar_header, "RIGHT", 25, 0)

        -- Helper to ensure position update is applied immediately to previewed bar
        local function on_pos_changed(unit, key, val)
            notify_setting_changed("castbar", key, val)
            local bar = sfui.castbar and sfui.castbar.bars and sfui.castbar.bars[unit]
            if bar and bar.backdrop and bar.backdrop:IsShown() then
                local cfg = (unit == "player") and (g.castBar or {}) or (g.targetCastBar or {})
                local posX = (unit == "player") and (SfuiDB and SfuiDB.castBarX or cfg.pos.x) or (SfuiDB and SfuiDB.targetCastBarX or cfg.pos.x)
                local posY = (unit == "player") and (SfuiDB and SfuiDB.castBarY or cfg.pos.y) or (SfuiDB and SfuiDB.targetCastBarY or cfg.pos.y)
                bar.backdrop:ClearAllPoints()
                bar.backdrop:SetPoint("BOTTOM", UIParent, "BOTTOM", posX, posY)
            end
        end

        local function build_castbar_section(titleText, anchorTo, unit, enableKey, enableTip, xKey, yKey, cfgKey)
            local hdr = ui.section(castbar_panel, titleText, anchorTo, -20)

            local enable_cb = ui.checkbox(castbar_panel, "enable", enableKey, function(checked)
                notify_setting_changed("castbar", enableKey, checked)
            end, enableTip)
            enable_cb:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", 0, ui.GAP_HEADER)

            local x_slider = ui.slider(castbar_panel, "x:", xKey, -1000, 1000, 1, function(val)
                on_pos_changed(unit, xKey, val)
            end)
            x_slider:SetPoint("TOPLEFT", enable_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)

            local y_slider = ui.slider(castbar_panel, "y:", yKey, -1000, 1000, 1, function(val)
                on_pos_changed(unit, yKey, val)
            end)
            y_slider:SetPoint("LEFT", x_slider, "RIGHT", 10, 0)

            local btns = ui.button_row(castbar_panel, {
                { "reset position", "md", function()
                    local def = sfui.config[cfgKey].pos
                    SfuiDB[xKey] = def.x
                    SfuiDB[yKey] = def.y
                    x_slider:SetSliderValue(def.x)
                    y_slider:SetSliderValue(def.y)
                    on_pos_changed(unit, xKey, def.x)
                    on_pos_changed(unit, yKey, def.y)
                end },
                { "test preview", "sm", function()
                    sfui.castbar.show_test_preview(8)
                end },
            }, x_slider, ui.GAP_HEADER, 10)

            return btns[1]
        end

        local last_player = build_castbar_section(
            "player castbar", castbar_header, "player",
            "castBarEnabled", "toggles the player castbar.",
            "castBarX", "castBarY", "castBar"
        )
        build_castbar_section(
            "target castbar", last_player, "target",
            "targetCastBarEnabled", "toggles the target castbar.",
            "targetCastBarX", "targetCastBarY", "targetCastBar"
        )
    end,
})
