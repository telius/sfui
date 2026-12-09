local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui_options/tabs/tab_hide.lua
--  Options Tab: Blizzard Unitframe & HUD Suppression and Error Filtering
-- ══════════════════════════════════════════════════════════════════════════════

sfui.options.RegisterTab({
    id = "hide",
    name = "hide",
    icon = "Interface\\Icons\\Spell_Shadow_Shadesofdarkness",
    build = function(panel)
        local ui = sfui.options.ui

        local function notify_change(key, val)
            sfui.options.notify_setting_changed("hide", key, val)
        end

        local main_header = ui.title(panel, "frame suppression & error filter")

        local uf_header = ui.section(panel, "blizzard unit & hud frames", main_header, -20)
        local uf_desc = ui.desc(panel, "safely hide default blizzard frames with zero combat taint or errors.", uf_header)

        local ufEntriesCol1 = {
            { key = "hide_player_frame", label = "hide player frame", tooltip = "hides the default blizzard player frame." },
            { key = "hide_target_frame", label = "hide target frame", tooltip = "hides the default blizzard target frame." },
            { key = "hide_totem_bar",    label = "hide totem bar",    tooltip = "hides the default blizzard totem bar and totem frame." },
            { key = "hide_micromenu",    label = "hide game menu",    tooltip = "hides the default blizzard game menu (micro menu)." },
        }

        local ufEntriesCol2 = {
            { key = "hide_pet_frame",    label = "hide pet frame",    tooltip = "hides the default blizzard pet frame." },
            { key = "hide_focus_frame",  label = "hide focus frame",  tooltip = "hides the default blizzard focus frame." },
            { key = "hide_bagsbar",      label = "hide bags bar",     tooltip = "hides the default blizzard bags bar." },
        }

        local prevUFCol1 = uf_desc
        for i, u in ipairs(ufEntriesCol1) do
            local cb = ui.checkbox(panel, u.label, u.key, function(checked)
                notify_change(u.key, checked)
                sfui.hide.ApplyAllUnitFrames()
            end, u.tooltip)
            cb:SetPoint("TOPLEFT", prevUFCol1, "BOTTOMLEFT", 0, (i == 1) and -12 or -10)
            prevUFCol1 = cb
        end

        local prevUFCol2 = nil
        for i, u in ipairs(ufEntriesCol2) do
            local cb = ui.checkbox(panel, u.label, u.key, function(checked)
                notify_change(u.key, checked)
                sfui.hide.ApplyAllUnitFrames()
            end, u.tooltip)
            if i == 1 then
                cb:SetPoint("TOPLEFT", uf_desc, "BOTTOMLEFT", ui.COL2_X, -12)
            else
                cb:SetPoint("TOPLEFT", prevUFCol2, "BOTTOMLEFT", 0, -10)
            end
            prevUFCol2 = cb
        end

        local err_header = ui.section(panel, "ui error messages", prevUFCol1, -25)
        local err_desc = ui.desc(panel, "filter repetitive combat cooldown spam from the error frame.", err_header)

        local function on_error_toggle(key, checked)
            notify_change(key, checked)
            local needsReload = sfui.hide.ApplyErrorFilters()
            if not checked and needsReload and sfui.common and sfui.common.print then
                sfui.common.print("reload ui (/rl) to restore previously suppressed error types.")
            end
        end

        local err_cb = ui.checkbox(
            panel,
            "hide 'spell is not ready yet'",
            "hide_cooldown_errors",
            function(checked) on_error_toggle("hide_cooldown_errors", checked) end,
            "filters out 'spell is not ready yet', resource shortages, and ability cooldown errors."
        )
        err_cb:SetPoint("TOPLEFT", err_desc, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local err_all_cb = ui.checkbox(
            panel,
            "hide all red error spam",
            "hide_all_errors",
            function(checked) on_error_toggle("hide_all_errors", checked) end,
            "suppresses non-critical red combat errors while keeping bag full, player dead, and yellow quest/info messages."
        )
        err_all_cb:SetPoint("TOPLEFT", err_cb, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        panel.customContentHeight = 380
    end,
})
