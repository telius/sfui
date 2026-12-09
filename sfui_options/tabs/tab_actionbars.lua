local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local common = sfui.common
local _G = _G
local type = _G.type
local ipairs = _G.ipairs
local tostring = _G.tostring
local math_floor = math.floor
local string_format = string.format
local string_lower = string.lower
local table_insert = table.insert
local table_concat = table.concat

local refreshTabUI = nil

sfui.options.RegisterTab({
    id = "actionbars",
    name = "action bars",
    icon = "Interface\\Icons\\Spell_Shadow_ShadowBolt",
    resetDefaults = function()
        if SfuiDB and sfui.config and sfui.config.actionbars then
            local defaults = sfui.config.actionbars
            SfuiDB.actionbars = common.copy and common.copy(defaults) or defaults
            if sfui.actionbars and sfui.actionbars.bars then
                for i = 1, 10 do
                    sfui.actionbars.ApplyBarLayout(i)
                end
                if sfui.actionbars.ApplyPetBarLayout then
                    sfui.actionbars.ApplyPetBarLayout()
                end
                if sfui.actionbars.mouseover and sfui.actionbars.mouseover.UpdateAllBars then
                    sfui.actionbars.mouseover.UpdateAllBars(true)
                end
                if sfui.actionbars.SetButtonsLocked then
                    sfui.actionbars.SetButtonsLocked(defaults.lockButtons ~= false)
                end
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
    build = function(panel)
        local ui = sfui.options.ui

        local selectedBarKey = "bar1"
        local selectedBarIndex = 1
        local presetsMod = sfui.actionbars and sfui.actionbars.presets
        local refreshPresetsUI = nil
        local all_mouseover_cb
        local lock_cb

        local function get_mod_cfg()
            if not SfuiDB then return (sfui.config and sfui.config.actionbars) or {} end
            if not SfuiDB.actionbars then
                SfuiDB.actionbars = (common.copy and common.copy(sfui.config.actionbars)) or sfui.config.actionbars or {}
            end
            return SfuiDB.actionbars
        end

        local function get_bar_cfg(barKeyOrIdx)
            local mod = get_mod_cfg()
            local key = type(barKeyOrIdx) == "number" and ("bar" .. tostring(barKeyOrIdx)) or tostring(barKeyOrIdx)
            if not mod.bars then mod.bars = {} end
            if not mod.bars[key] then
                local def = sfui.config and sfui.config.actionbars and sfui.config.actionbars.bars and sfui.config.actionbars.bars[key]
                if def then
                    mod.bars[key] = (common.copy and common.copy(def)) or def
                elseif key == "pet" then
                    mod.bars[key] = {
                        enabled = true,
                        mouseover = false,
                        buttons = 10,
                        buttonsPerRow = 10,
                        buttonSize = 28,
                        spacing = 4,
                        point = "BOTTOM",
                        relPoint = "BOTTOM",
                        x = 0,
                        y = 168,
                    }
                else
                    mod.bars[key] = {
                        enabled = true,
                        mouseover = false,
                        buttons = 12,
                        buttonsPerRow = 3,
                        buttonSize = 28,
                        spacing = 4,
                        point = "BOTTOM",
                        relPoint = "BOTTOM",
                        x = 0,
                        y = 50,
                    }
                end
            end
            return mod.bars[key]
        end

        -- ─────────────────────────────────────────────────────────────────────
        --  Header & Overview
        -- ─────────────────────────────────────────────────────────────────────
        local header = ui.title(panel, "action bars")

        local desc = ui.desc(panel,
            "modular 3x4 action bars 1-10 with stance paging, smooth mouseover fading, and dynamic proc updates.",
            header, -6)

        -- ─────────────────────────────────────────────────────────────────────
        --  COLUMN 1: General & Visibility Settings
        -- ─────────────────────────────────────────────────────────────────────
        local col1_x = ui.PAD_X
        local col2_x = 285

        local sec1 = ui.section(panel, "general settings", desc, -14)

        local enable_cb = ui.checkbox(panel, "enable action bars", function()
            local cfg = get_mod_cfg()
            return cfg.enabled ~= false
        end, function(val)
            local cfg = get_mod_cfg()
            cfg.enabled = val
            if sfui.actionbars and sfui.actionbars.bars then
                for i = 1, 10 do
                    sfui.actionbars.ApplyBarLayout(i)
                end
            end
        end, "replaces blizzard action bars with modular sfui bars 1-10.")
        enable_cb:SetPoint("TOPLEFT", sec1, "BOTTOMLEFT", 0, ui.GAP_ROW)

        lock_cb = ui.checkbox(panel, "lock actionbars", function()
            local cfg = get_mod_cfg()
            return cfg.lockButtons ~= false
        end, function(val)
            local cfg = get_mod_cfg()
            cfg.lockButtons = val
            if sfui.db and sfui.db.Set then
                sfui.db.Set("actionbars", "lockButtons", val)
            end
            if sfui.actionbars and sfui.actionbars.SetButtonsLocked then
                sfui.actionbars.SetButtonsLocked(val)
            end
        end, "prevents abilities from dragging unless holding shift, preventing accidental casts while moving abilities.")
        lock_cb:SetPoint("TOPLEFT", enable_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local mover_btn = sfui.options.create_movers_toggle_button(panel)
        mover_btn:SetPoint("TOPLEFT", lock_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local keybind_btn = ui.button(panel, "quick keybind mode", "md", function()
            if sfui.options and sfui.options.Toggle then
                sfui.options.Toggle()
            end
            if sfui.actionbars and sfui.actionbars.ActivateBindMode then
                sfui.actionbars.ActivateBindMode()
            end
        end)
        keybind_btn:SetPoint("LEFT", mover_btn, "RIGHT", 6, 0)

        local sec2 = ui.section(panel, "visibility & mouseover", mover_btn, -14)

        local update_pill_highlights

        all_mouseover_cb = ui.checkbox(panel, "enable mouseover on all bars", function()
            local cfg = get_mod_cfg()
            return cfg.allBarsMouseover == true
        end, function(val)
            local cfg = get_mod_cfg()
            cfg.allBarsMouseover = val
            if sfui.db and sfui.db.Set then
                sfui.db.Set("actionbars", "allBarsMouseover", val)
            end
            for i = 1, 10 do
                local b = get_bar_cfg("bar" .. i)
                if b then b.mouseover = val end
                local barObj = sfui.actionbars and sfui.actionbars.barsByKey and sfui.actionbars.barsByKey["bar" .. i]
                if barObj and barObj.barConfig then barObj.barConfig.mouseover = val end
            end
            local petCfg = get_bar_cfg("pet")
            if petCfg then petCfg.mouseover = val end
            local petBar = sfui.actionbars and sfui.actionbars.barsByKey and sfui.actionbars.barsByKey["pet"]
            if petBar and petBar.barConfig then petBar.barConfig.mouseover = val end

            if sfui.actionbars and sfui.actionbars.mouseover and sfui.actionbars.mouseover.UpdateAllBars then
                sfui.actionbars.mouseover.UpdateAllBars(true)
            end
            if update_pill_highlights then
                update_pill_highlights()
            end
        end, "fades out all action bars and the pet bar until hovered.")
        all_mouseover_cb:SetPoint("TOPLEFT", sec2, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local resting_slider = ui.slider(panel, "resting alpha (hidden state)", function()
            local cfg = get_mod_cfg()
            return cfg.restingAlpha or 0.0
        end, 0.0, 1.0, 0.05, function(val)
            local cfg = get_mod_cfg()
            cfg.restingAlpha = val
            if sfui.db and sfui.db.Set then
                sfui.db.Set("actionbars", "restingAlpha", val)
            end
            if sfui.actionbars and sfui.actionbars.mouseover and sfui.actionbars.mouseover.UpdateAllBars then
                sfui.actionbars.mouseover.UpdateAllBars()
            end
        end, "transparency level when mouse is not hovering (0 for completely hidden).", "md")
        resting_slider:SetPoint("TOPLEFT", all_mouseover_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local active_slider = ui.slider(panel, "hover alpha (active state)", function()
            local cfg = get_mod_cfg()
            return cfg.activeAlpha or 1.0
        end, 0.1, 1.0, 0.05, function(val)
            local cfg = get_mod_cfg()
            cfg.activeAlpha = val
            if sfui.db and sfui.db.Set then
                sfui.db.Set("actionbars", "activeAlpha", val)
            end
            if sfui.actionbars and sfui.actionbars.mouseover and sfui.actionbars.mouseover.UpdateAllBars then
                sfui.actionbars.mouseover.UpdateAllBars()
            end
        end, "transparency level when hovering.", "md")
        active_slider:SetPoint("TOPLEFT", resting_slider, "BOTTOMLEFT", 0, -10)

        local sec3 = ui.section(panel, "button display", active_slider, -14)

        local grid_cb = ui.checkbox(panel, "show empty button grid", function()
            local cfg = get_mod_cfg()
            return cfg.showGrid == true
        end, function(val)
            local cfg = get_mod_cfg()
            cfg.showGrid = val
            if sfui.actionbars and sfui.actionbars.bars then
                for i = 1, 10 do
                    sfui.actionbars.ApplyBarLayout(i)
                end
            end
        end, "always shows empty action button backdrops even without actions assigned.")
        grid_cb:SetPoint("TOPLEFT", sec3, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local hotkeys_cb = ui.checkbox(panel, "show keybind labels", function()
            local cfg = get_mod_cfg()
            return cfg.showHotkeys ~= false
        end, function(val)
            local cfg = get_mod_cfg()
            cfg.showHotkeys = val
            if sfui.actionbars and sfui.actionbars.bars then
                for i = 1, 10 do
                    sfui.actionbars.ApplyBarLayout(i)
                end
            end
            if sfui.actionbars and sfui.actionbars.ApplyPetBarLayout then
                sfui.actionbars.ApplyPetBarLayout()
            end
        end, "displays keybind abbreviations in the top-right corner of each button.")
        hotkeys_cb:SetPoint("TOPLEFT", grid_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local hotkey_size_slider = ui.slider(panel, "hotkey font size (pixels)", function()
            local cfg = get_mod_cfg()
            return cfg.hotkeyFontSize or 10
        end, 8, 16, 1, function(val)
            local cfg = get_mod_cfg()
            cfg.hotkeyFontSize = val
            if sfui.actionbars and sfui.actionbars.bars then
                for i = 1, 10 do
                    sfui.actionbars.ApplyBarLayout(i)
                end
            end
            if sfui.actionbars and sfui.actionbars.ApplyPetBarLayout then
                sfui.actionbars.ApplyPetBarLayout()
            end
        end, "font size of hotkey shortcuts (default: 10).", "md")
        hotkey_size_slider:SetPoint("TOPLEFT", hotkeys_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local counts_cb = ui.checkbox(panel, "show stack & charge counts", function()
            local cfg = get_mod_cfg()
            return cfg.showCounts ~= false
        end, function(val)
            local cfg = get_mod_cfg()
            cfg.showCounts = val
            if sfui.actionbars and sfui.actionbars.bars then
                for i = 1, 10 do
                    sfui.actionbars.ApplyBarLayout(i)
                end
            end
            if sfui.actionbars and sfui.actionbars.ApplyPetBarLayout then
                sfui.actionbars.ApplyPetBarLayout()
            end
        end, "displays consumable item stacks and spell charges in the bottom-right corner.")
        counts_cb:SetPoint("TOPLEFT", hotkey_size_slider, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local macros_cb = ui.checkbox(panel, "show macro names", function()
            local cfg = get_mod_cfg()
            return cfg.showMacroNames == true
        end, function(val)
            local cfg = get_mod_cfg()
            cfg.showMacroNames = val
            if sfui.actionbars and sfui.actionbars.bars then
                for i = 1, 10 do
                    sfui.actionbars.ApplyBarLayout(i)
                end
            end
        end, "displays macro title text at the bottom of the button.")
        macros_cb:SetPoint("TOPLEFT", counts_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local range_cb = ui.checkbox(panel, "tint red when out of range", function()
            local cfg = get_mod_cfg()
            return cfg.outOfRangeColoring ~= "none"
        end, function(val)
            local cfg = get_mod_cfg()
            cfg.outOfRangeColoring = val and "button" or "none"
            if sfui.actionbars and sfui.actionbars.bars then
                for i = 1, 10 do
                    sfui.actionbars.ApplyBarLayout(i)
                end
            end
        end, "tints the button red when your target is out of range.")
        range_cb:SetPoint("TOPLEFT", macros_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local lowrank_cb
        if not sfui.isRetail then
            lowrank_cb = ui.checkbox(panel, "mark downranked spells", function()
                local cfg = get_mod_cfg()
                return cfg.showLowRankBadge ~= false
            end, function(val)
                local cfg = get_mod_cfg()
                cfg.showLowRankBadge = val
                if sfui.db and sfui.db.Set then
                    sfui.db.Set("actionbars", "showLowRankBadge", val)
                end
                if sfui.actionbars and sfui.actionbars.UpdateRankBadges then
                    sfui.actionbars.UpdateRankBadges()
                end
            end, "shows a compact amber rank badge (e.g. r1) in the top-left corner of spells when a higher rank is known.")
            lowrank_cb:SetPoint("TOPLEFT", range_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)
        end

        -- ─────────────────────────────────────────────────────────────────────
        --  COLUMN 2: Bar Layout Controls (Bars 1-10 & Pet Bar)
        -- ─────────────────────────────────────────────────────────────────────
        local sec_bar = ui.section(panel, "bar layout (bars 1-10 & pet bar)")
        sec_bar:ClearAllPoints()
        sec_bar:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", col2_x - col1_x, -14)

        -- Bar Selector Pills (5 x 46 + 4 x 3 = 242px)
        local pillButtons = {}
        for b = 1, 10 do
            local pill = ui.button(panel, string_format("bar %d", b), "pill")
            if b == 1 then
                pill:SetPoint("TOPLEFT", sec_bar, "BOTTOMLEFT", 0, ui.GAP_ROW)
            elseif b == 6 then
                pill:SetPoint("TOPLEFT", pillButtons[1], "BOTTOMLEFT", 0, -4)
            else
                pill:SetPoint("LEFT", pillButtons[b - 1], "RIGHT", 3, 0)
            end
            pillButtons[b] = pill
        end

        local petPill = ui.button(panel, "pet bar", "sm")
        petPill:SetPoint("TOPLEFT", pillButtons[6], "BOTTOMLEFT", 0, -6)

        local barStatusText = panel:CreateFontString(nil, "OVERLAY", ui.FONTS.label)
        barStatusText:SetPoint("TOPLEFT", petPill, "BOTTOMLEFT", 0, ui.GAP_ROW)
        ui.apply_color(barStatusText, "warn")

        -- Controls forward declaration for right column sync
        local bar_enabled_cb, bar_mouseover_cb, bar_shared_cb
        local grid_preset_btn
        local buttons_slider, per_row_slider, size_slider, spacing_slider

        local function apply_selected_bar_layout()
            if selectedBarKey == "pet" then
                if sfui.actionbars and sfui.actionbars.ApplyPetBarLayout then
                    sfui.actionbars.ApplyPetBarLayout()
                end
            else
                if sfui.actionbars and sfui.actionbars.ApplyBarLayout and selectedBarIndex then
                    sfui.actionbars.ApplyBarLayout(selectedBarIndex)
                end
            end
        end

        function update_pill_highlights()
            for b = 1, 10 do
                local pill = pillButtons[b]
                local isShared = presetsMod and presetsMod.IsBarShared and presetsMod.IsBarShared(b)
                if pill.SetText then
                    pill:SetText(isShared and string_format("bar %d*", b) or string_format("bar %d", b))
                end
                local fs = pill.GetFontString and pill:GetFontString()
                if fs then
                    if selectedBarKey == ("bar" .. b) then
                        ui.apply_color(fs, "section")
                    elseif isShared then
                        ui.apply_color(fs, "hint")
                    else
                        ui.apply_color(fs, "desc")
                    end
                end
            end
            if selectedBarKey == "pet" then
                ui.apply_color(petPill:GetFontString(), "section")
                barStatusText:SetText("editing: pet bar")
                if bar_shared_cb then
                    if bar_shared_cb.SetEnabled then bar_shared_cb:SetEnabled(false) end
                    if bar_shared_cb.SetAlpha then bar_shared_cb:SetAlpha(0.45) end
                    if bar_shared_cb.SetChecked then bar_shared_cb:SetChecked(false) end
                end
                if grid_preset_btn and grid_preset_btn.SetText then
                    grid_preset_btn:SetText("preset: 1x10 row")
                end
                if buttons_slider and buttons_slider.slider then
                    buttons_slider.slider:SetMinMaxValues(1, 10)
                end
                if per_row_slider and per_row_slider.slider then
                    per_row_slider.slider:SetMinMaxValues(1, 10)
                end
            else
                ui.apply_color(petPill:GetFontString(), "desc")
                local idx = selectedBarIndex or 1
                local isCurShared = presetsMod and presetsMod.IsBarShared and presetsMod.IsBarShared(idx) or false
                if isCurShared then
                    barStatusText:SetText(string_format("editing: bar %d  |cff00cccc(shared)|r", idx))
                else
                    barStatusText:SetText(string_format("editing: bar %d", idx))
                end
                if bar_shared_cb then
                    if bar_shared_cb.SetEnabled then bar_shared_cb:SetEnabled(true) end
                    if bar_shared_cb.SetAlpha then bar_shared_cb:SetAlpha(1.0) end
                    if bar_shared_cb.SetChecked then bar_shared_cb:SetChecked(isCurShared) end
                end
                if grid_preset_btn and grid_preset_btn.SetText then
                    grid_preset_btn:SetText("preset: 3x4 grid")
                end
                if buttons_slider and buttons_slider.slider then
                    buttons_slider.slider:SetMinMaxValues(1, 12)
                end
                if per_row_slider and per_row_slider.slider then
                    per_row_slider.slider:SetMinMaxValues(1, 12)
                end
            end

            local bCfg = get_bar_cfg(selectedBarKey)
            local modCfg = get_mod_cfg()
            if bar_enabled_cb then bar_enabled_cb:SetChecked(bCfg.enabled ~= false) end
            if bar_mouseover_cb then
                local isMo = (modCfg.allBarsMouseover == true) or (bCfg.mouseover == true)
                bar_mouseover_cb:SetChecked(isMo)
            end
            if buttons_slider and buttons_slider.slider then
                buttons_slider.slider:SetValue(bCfg.buttons or (selectedBarKey == "pet" and 10 or 12))
            end
            if per_row_slider and per_row_slider.slider then
                per_row_slider.slider:SetValue(bCfg.buttonsPerRow or (selectedBarKey == "pet" and 10 or 3))
            end
            if size_slider and size_slider.slider then
                size_slider.slider:SetValue(bCfg.buttonSize or 28)
            end
            if spacing_slider and spacing_slider.slider then
                spacing_slider.slider:SetValue(bCfg.spacing or 4)
            end
        end

        for b = 1, 10 do
            pillButtons[b]:SetScript("OnClick", function()
                selectedBarIndex = b
                selectedBarKey = "bar" .. b
                update_pill_highlights()
            end)
        end

        petPill:SetScript("OnClick", function()
            selectedBarIndex = nil
            selectedBarKey = "pet"
            update_pill_highlights()
        end)

        bar_enabled_cb = ui.checkbox(panel, "enable this bar", function()
            local bCfg = get_bar_cfg(selectedBarKey)
            return bCfg.enabled ~= false
        end, function(val)
            local bCfg = get_bar_cfg(selectedBarKey)
            bCfg.enabled = val
            if SfuiDB then
                SfuiDB["_" .. selectedBarKey .. "Customized"] = true
            end
            apply_selected_bar_layout()
        end, "shows or hides this action bar.")
        bar_enabled_cb:SetPoint("TOPLEFT", barStatusText, "BOTTOMLEFT", 0, ui.GAP_ROW)

        bar_mouseover_cb = ui.checkbox(panel, "fade out on mouseover", function()
            local bCfg = get_bar_cfg(selectedBarKey)
            local modCfg = get_mod_cfg()
            return (modCfg.allBarsMouseover == true) or (bCfg.mouseover == true)
        end, function(val)
            local bCfg = get_bar_cfg(selectedBarKey)
            local modCfg = get_mod_cfg()
            bCfg.mouseover = val
            local selectedBar = sfui.actionbars and sfui.actionbars.barsByKey and sfui.actionbars.barsByKey[selectedBarKey]
            if selectedBar and selectedBar.barConfig then
                selectedBar.barConfig.mouseover = val
            end
            if SfuiDB then
                SfuiDB["_" .. selectedBarKey .. "MouseoverCustomized"] = true
            end
            if not val and modCfg.allBarsMouseover == true then
                modCfg.allBarsMouseover = false
                if sfui.db and sfui.db.Set then
                    sfui.db.Set("actionbars", "allBarsMouseover", false)
                end
                for i = 1, 10 do
                    local k = "bar" .. i
                    if k ~= selectedBarKey then
                        local otherCfg = get_bar_cfg(k)
                        if otherCfg then otherCfg.mouseover = true end
                        local otherBar = sfui.actionbars and sfui.actionbars.barsByKey and sfui.actionbars.barsByKey[k]
                        if otherBar and otherBar.barConfig then otherBar.barConfig.mouseover = true end
                    end
                end
                if selectedBarKey ~= "pet" then
                    local petCfg = get_bar_cfg("pet")
                    if petCfg then petCfg.mouseover = true end
                    local petBar = sfui.actionbars and sfui.actionbars.barsByKey and sfui.actionbars.barsByKey["pet"]
                    if petBar and petBar.barConfig then petBar.barConfig.mouseover = true end
                end
                if all_mouseover_cb and all_mouseover_cb.SetChecked then
                    all_mouseover_cb:SetChecked(false)
                end
            end
            if sfui.actionbars and sfui.actionbars.mouseover and sfui.actionbars.mouseover.UpdateAllBars then
                sfui.actionbars.mouseover.UpdateAllBars(true)
            end
            update_pill_highlights()
        end, "keeps this bar hidden until hovered (automatically active when 'enable mouseover on all bars' is checked).")
        bar_mouseover_cb:SetPoint("TOPLEFT", bar_enabled_cb, "BOTTOMLEFT", 0, -6)

        bar_shared_cb = ui.checkbox(panel, "keep buttons shared across specs", function()
            if selectedBarKey == "pet" or not selectedBarIndex or not presetsMod then return false end
            return presetsMod.IsBarShared(selectedBarIndex)
        end, function(val)
            if selectedBarKey == "pet" or not selectedBarIndex or not presetsMod then return end
            presetsMod.SetBarShared(selectedBarIndex, val)
            update_pill_highlights()
            if refreshPresetsUI then refreshPresetsUI() end
        end, "buttons on this bar stay identical when swapping specs or loading presets (great for mounts, hearthstone, and consumables).")
        bar_shared_cb:SetPoint("TOPLEFT", bar_mouseover_cb, "BOTTOMLEFT", 0, -6)

        grid_preset_btn = ui.button(panel, "preset: 3x4 grid", "full", function()
            if selectedBarKey == "pet" then
                local bCfg = get_bar_cfg("pet")
                bCfg.buttons = 10
                bCfg.buttonsPerRow = 10
                bCfg.buttonSize = 28
                bCfg.spacing = 4
                if sfui.actionbars and sfui.actionbars.ApplyPetBarLayout then
                    sfui.actionbars.ApplyPetBarLayout()
                end
                update_pill_highlights()
                if common and common.print then
                    common.print("pet bar reset to 1x10 row (10 buttons, 28px).")
                end
            else
                if sfui.actionbars and sfui.actionbars.Apply3x4Preset and selectedBarIndex then
                    sfui.actionbars.Apply3x4Preset(selectedBarIndex)
                    update_pill_highlights()
                    if common and common.print then
                        common.print(string_format("bar %d reset to 3x4 grid (12 buttons, 3 per row, 28px).", selectedBarIndex))
                    end
                end
            end
        end)
        grid_preset_btn:SetPoint("TOPLEFT", bar_shared_cb, "BOTTOMLEFT", 0, -10)

        buttons_slider = ui.slider(panel, "number of buttons (1-12)", function()
            local bCfg = get_bar_cfg(selectedBarKey)
            return bCfg.buttons or (selectedBarKey == "pet" and 10 or 12)
        end, 1, 12, 1, function(val)
            local bCfg = get_bar_cfg(selectedBarKey)
            bCfg.buttons = val
            apply_selected_bar_layout()
        end, "how many action buttons to show on this bar.", "md")
        buttons_slider:SetPoint("TOPLEFT", grid_preset_btn, "BOTTOMLEFT", 0, -10)

        per_row_slider = ui.slider(panel, "buttons per row (cols: 3 for 3x4)", function()
            local bCfg = get_bar_cfg(selectedBarKey)
            return bCfg.buttonsPerRow or (selectedBarKey == "pet" and 10 or 3)
        end, 1, 12, 1, function(val)
            local bCfg = get_bar_cfg(selectedBarKey)
            bCfg.buttonsPerRow = val
            apply_selected_bar_layout()
        end, "how many buttons wide each row is (set 3 for a 3x4 grid).", "md")
        per_row_slider:SetPoint("TOPLEFT", buttons_slider, "BOTTOMLEFT", 0, -10)

        size_slider = ui.slider(panel, "button size (pixels)", function()
            local bCfg = get_bar_cfg(selectedBarKey)
            return bCfg.buttonSize or 28
        end, 20, 60, 1, function(val)
            local bCfg = get_bar_cfg(selectedBarKey)
            bCfg.buttonSize = val
            apply_selected_bar_layout()
        end, "width and height of each action button.", "md")
        size_slider:SetPoint("TOPLEFT", per_row_slider, "BOTTOMLEFT", 0, -10)

        spacing_slider = ui.slider(panel, "button spacing (pixels)", function()
            local bCfg = get_bar_cfg(selectedBarKey)
            return bCfg.spacing or 4
        end, 0, 16, 1, function(val)
            local bCfg = get_bar_cfg(selectedBarKey)
            bCfg.spacing = val
            apply_selected_bar_layout()
        end, "gap between adjacent action buttons.", "md")
        spacing_slider:SetPoint("TOPLEFT", size_slider, "BOTTOMLEFT", 0, -10)

        local reset_pos_btn = ui.button(panel, "reset bar position", "full", function()
            if sfui.actionbars and sfui.actionbars.ResetPosition then
                if selectedBarKey == "pet" then
                    sfui.actionbars.ResetPosition("pet")
                    if common and common.print then
                        common.print("pet bar position reset to default anchor.")
                    end
                elseif selectedBarIndex then
                    sfui.actionbars.ResetPosition(selectedBarIndex)
                    if common and common.print then
                        common.print(string_format("bar %d position reset to default anchor.", selectedBarIndex))
                    end
                end
            end
        end)
        reset_pos_btn:SetPoint("TOPLEFT", spacing_slider, "BOTTOMLEFT", 0, -10)

        -- ─────────────────────────────────────────────────────────────────────
        --  Actionbar Presets & Spec Swap
        -- ─────────────────────────────────────────────────────────────────────
        local leftColBottom = lowrank_cb or range_cb
        local specRowControls = {}
        local presetRows = {}
        local auto_swap_cb

        local sep_presets = ui.divider(panel, leftColBottom, ui.GAP_SECTION)

        local sec_presets = ui.section(panel, "actionbar presets & spec swap", sep_presets, -12)

        local presetsDesc = ui.desc(panel,
            "auto-saves your buttons per spec, or save named backups for respecs. check 'keep buttons shared across specs' above for utility bars.",
            sec_presets, ui.GAP_TITLE_DESC)

        local presetsSummary = panel:CreateFontString(nil, "OVERLAY", ui.FONTS.body)
        presetsSummary:SetPoint("TOPLEFT", presetsDesc, "BOTTOMLEFT", 0, -6)
        presetsSummary:SetPoint("RIGHT", panel, "RIGHT", -ui.PAD_X, 0)
        presetsSummary:SetJustifyH("LEFT")

        auto_swap_cb = ui.checkbox(panel, "auto-save & restore bars on spec swap", function()
            return not presetsMod or presetsMod.IsEnabled()
        end, function(val)
            if presetsMod then
                presetsMod.SetEnabled(val)
            end
        end, "automatically snapshots slots per spec and diffs/restores missing slots on spec swaps without touching shared bars.")
        auto_swap_cb:SetPoint("TOPLEFT", presetsSummary, "BOTTOMLEFT", 0, ui.GAP_ROW)

        if not sfui.isRetail then
            local rankup_presets_btn = ui.button(panel, "rank-up all bars & presets", "lg", function()
                if sfui.rankup and sfui.rankup.UpgradeAllBarsAndPresets then
                    sfui.rankup.UpgradeAllBarsAndPresets()
                    if refreshPresetsUI then refreshPresetsUI() end
                end
            end)
            rankup_presets_btn:SetPoint("TOPRIGHT", presetsSummary, "BOTTOMRIGHT", 0, ui.GAP_ROW)
            common.attach_tooltip(rankup_presets_btn, "rank-up all bars & presets",
                "upgrades all lower-rank spells across your live action bars, dual-spec auto-snapshots, shared bars, and saved presets.")
        end

        local disable_autopush_cb
        if not sfui.isRetail then
            disable_autopush_cb = ui.checkbox(panel, "disable blizzard auto-add spells to bars", function()
                local cfg = get_mod_cfg()
                return cfg.disableAutoPush ~= false
            end, function(val)
                local cfg = get_mod_cfg()
                cfg.disableAutoPush = val
                if sfui.db and sfui.db.Set then
                    sfui.db.Set("actionbars", "disableAutoPush", val)
                end
                if sfui.actionbars and sfui.actionbars.ApplyAutoPushSetting then
                    sfui.actionbars.ApplyAutoPushSetting()
                end
            end, "prevents blizzard from auto-placing newly learned or dual-spec spells onto your actionbars (disables autopushspelltoactionbar and the fly-in intro animation).")
            disable_autopush_cb:SetPoint("TOPLEFT", auto_swap_cb, "BOTTOMLEFT", 0, -6)
        end

        local function getSpecBindingOptions()
            local opts = {
                { value = "auto", text = "auto (remember spec)" },
                { value = "off", text = "off (game default)" },
            }
            if presetsMod then
                for _, n in ipairs(presetsMod.GetPresetNames()) do
                    opts[#opts + 1] = { value = n, text = "preset: " .. n }
                end
            end
            return opts
        end

        local specList = presetsMod and presetsMod.GetSpecList and presetsMod.GetSpecList() or {
            { index = 1, label = "spec 1" },
            { index = 2, label = "spec 2" },
        }

        local firstColAnchor = disable_autopush_cb or auto_swap_cb
        local lastCol1Anchor = disable_autopush_cb or auto_swap_cb
        for idx, specInfo in ipairs(specList) do
            local col = (idx - 1) % 2
            local rowIdx = math_floor((idx - 1) / 2)
            local row = _G.CreateFrame("Frame", nil, panel)
            row:SetSize(255, 22)
            if col == 0 then
                row:SetPoint("TOPLEFT", firstColAnchor, "BOTTOMLEFT", 0, rowIdx == 0 and -8 or -6)
                firstColAnchor = row
                lastCol1Anchor = row
            else
                row:SetPoint("LEFT", specRowControls[idx - 1].frame, "RIGHT", 15, 0)
            end

            local lbl = row:CreateFontString(nil, "OVERLAY", ui.FONTS.label)
            lbl:SetPoint("LEFT", row, "LEFT", 0, 0)
            lbl:SetWidth(60)
            lbl:SetJustifyH("LEFT")
            lbl:SetWordWrap(false)
            lbl:SetText(specInfo.label .. ":")

            local dd = nil
            if common.create_dropdown then
                local sIdx = specInfo.index
                dd = ui.dropdown(row, getSpecBindingOptions, function(val)
                    if presetsMod then
                        presetsMod.SetSpecBinding(sIdx, val)
                    end
                end, presetsMod and presetsMod.GetSpecBinding(sIdx) or "auto", "md")
                dd:SetPoint("RIGHT", row, "RIGHT", 0, 0)
            end

            specRowControls[#specRowControls + 1] = {
                index     = specInfo.index,
                baseLabel = specInfo.label,
                frame     = row,
                label     = lbl,
                dropdown  = dd,
            }
        end

        -- Full-Width Save Bar
        local saveLbl = ui.label(panel, "save current bars:", lastCol1Anchor, ui.GAP_CTRL)
        saveLbl:SetWidth(115)
        saveLbl:SetJustifyH("LEFT")

        local presetInput
        local function doSavePreset()
            if not presetsMod then return end
            local txt = presetInput:GetText() or ""
            local clean = string_lower((txt:match("^%s*(.-)%s*$") or ""))
            local ok = presetsMod.SavePreset(clean)
            if ok then
                presetInput:SetText("")
                presetInput:ClearFocus()
                if refreshPresetsUI then refreshPresetsUI() end
            end
        end

        presetInput = sfui.widgets.create_editbox(panel, 270, 22, {
            placeholder      = "preset name (e.g. prot, fury, pvp)...",
            font             = "SfuiFontChat",
            fontSize         = 11,
            maxLetters       = 32,
            bgColor          = { 0.03, 0.03, 0.04, 0.95 },
            borderColor      = { 0.25, 0.25, 0.30, 1 },
            placeholderFont  = ui.FONTS.label,
            keepFocusOnEnter = true,
            onEnter          = doSavePreset,
        })
        presetInput:SetPoint("LEFT", saveLbl, "RIGHT", 6, 0)
        if presetInput.placeholder and ui.apply_color then
            ui.apply_color(presetInput.placeholder, "muted")
        end

        local save_preset_btn = ui.button(panel, "save preset", "sm", doSavePreset)
        save_preset_btn:SetPoint("LEFT", presetInput, "RIGHT", 6, 0)

        -- Full-Width Saved Presets List Card
        local presetListBox = _G.CreateFrame("Frame", nil, panel, "BackdropTemplate")
        presetListBox:SetPoint("TOPLEFT", saveLbl, "BOTTOMLEFT", 0, -10)
        presetListBox:SetPoint("RIGHT", panel, "RIGHT", -ui.PAD_X, 0)
        presetListBox:SetHeight(32)
        if common.apply_flat_backdrop then
            common.apply_flat_backdrop(presetListBox, { 0.03, 0.03, 0.05, 0.85 }, { 0.2, 0.2, 0.28, 0.9 })
        end

        local presetEmptyText = presetListBox:CreateFontString(nil, "OVERLAY", ui.FONTS.body)
        presetEmptyText:SetPoint("LEFT", presetListBox, "LEFT", 10, 0)
        presetEmptyText:SetPoint("RIGHT", presetListBox, "RIGHT", -10, 0)
        presetEmptyText:SetJustifyH("LEFT")
        ui.apply_color(presetEmptyText, "muted")
        presetEmptyText:SetText("no named presets saved yet — enter a name above or use /sf bars save <name>")

        local function get_or_create_preset_row(idx)
            if presetRows[idx] then return presetRows[idx] end
            local row = _G.CreateFrame("Frame", nil, presetListBox)
            row:SetHeight(24)

            local bg = row:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints()
            if (idx % 2) == 1 then
                bg:SetColorTexture(0.06, 0.06, 0.09, 0.55)
            else
                bg:SetColorTexture(0.03, 0.03, 0.05, 0.35)
            end

            local delBtn = ui.button(row, "|cffff5555x|r", "icon", function()
                if presetsMod and row._presetName then
                    presetsMod.DeletePreset(row._presetName)
                    if refreshPresetsUI then refreshPresetsUI() end
                end
            end)
            delBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0)

            local updBtn = ui.button(row, "update", "xs", function()
                if presetsMod and row._presetName then
                    presetsMod.SavePreset(row._presetName)
                    if refreshPresetsUI then refreshPresetsUI() end
                end
            end)
            updBtn:SetPoint("RIGHT", delBtn, "LEFT", -4, 0)

            local loadBtn = ui.button(row, "load", "pill", function()
                if presetsMod and row._presetName then
                    presetsMod.LoadPreset(row._presetName, false)
                end
            end)
            loadBtn:SetPoint("RIGHT", updBtn, "LEFT", -4, 0)

            local label = row:CreateFontString(nil, "OVERLAY", ui.FONTS.label)
            label:SetPoint("LEFT", row, "LEFT", ui.GAP_INLINE, 0)
            label:SetPoint("RIGHT", loadBtn, "LEFT", -ui.GAP_INLINE, 0)
            label:SetJustifyH("LEFT")
            label:SetWordWrap(false)

            row.label   = label
            row.loadBtn = loadBtn
            row.updBtn  = updBtn
            row.delBtn  = delBtn
            presetRows[idx] = row
            return row
        end

        ui.muted(panel, sfui.isRetail and "slash: /sf bars save <name>  •  /sf bars load <name>  •  /sf bars list"
            or "slash: /sf bars save <name>  •  /sf bars load <name>  •  /sf bars list  •  /sf bars rankup",
            presetListBox, ui.GAP_ROW)

        refreshPresetsUI = function()
            if not presetsMod then return end
            if auto_swap_cb and auto_swap_cb.SetChecked then
                auto_swap_cb:SetChecked(presetsMod.IsEnabled())
            end

            local activeSpec = presetsMod.GetActiveSpecIndex()
            local activeSpecLabel = "spec " .. tostring(activeSpec)
            local boundSpecsByPreset = {}
            for _, ctrl in ipairs(specRowControls) do
                local isActive = (ctrl.index == activeSpec)
                if isActive then
                    activeSpecLabel = ctrl.baseLabel
                end
                if ctrl.label then
                    ctrl.label:SetText(isActive and (ctrl.baseLabel .. "*:") or (ctrl.baseLabel .. ":"))
                    ui.apply_color(ctrl.label, isActive and "section" or "desc")
                end
                local binding = presetsMod.GetSpecBinding(ctrl.index)
                if ctrl.dropdown and ctrl.dropdown.SetSelectedValue then
                    ctrl.dropdown:SetSelectedValue(binding)
                end
                if binding ~= "auto" and binding ~= "off" then
                    boundSpecsByPreset[binding] = boundSpecsByPreset[binding] or {}
                    table_insert(boundSpecsByPreset[binding], "spec " .. tostring(ctrl.index))
                end
            end

            local sharedList = {}
            for b = 1, 10 do
                if presetsMod.IsBarShared(b) then
                    sharedList[#sharedList + 1] = "bar " .. b
                end
            end
            local sharedSummary = (#sharedList > 0)
                and ("|cff00cccc" .. table_concat(sharedList, ", ") .. "|r")
                or "|cff888888none|r"
            presetsSummary:SetText(string_format("active: |cff00ffff%s|r   •   shared bars: %s", activeSpecLabel, sharedSummary))

            local names = presetsMod.GetPresetNames()
            if #names == 0 then
                presetEmptyText:Show()
                presetListBox:SetHeight(32)
            else
                presetEmptyText:Hide()
                presetListBox:SetHeight(#names * 24 + 10)
            end

            for i, name in ipairs(names) do
                local row = get_or_create_preset_row(i)
                row._presetName = name
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", presetListBox, "TOPLEFT", 5, -5 - (i - 1) * 24)
                row:SetPoint("TOPRIGHT", presetListBox, "TOPRIGHT", -5, -5 - (i - 1) * 24)
                local cnt = presetsMod.GetPresetSlotCount(name)
                local tags = boundSpecsByPreset[name]
                local badge = (tags and #tags > 0)
                    and ("  |cff00cccc[" .. table_concat(tags, ", ") .. "]|r")
                    or ""
                row.label:SetText(string_format("%s  |cff888888(%d buttons)|r%s", name, cnt, badge))
                row:Show()
            end
            for i = #names + 1, #presetRows do
                presetRows[i]._presetName = nil
                presetRows[i]:Hide()
            end

            if panel.update_scroll_height then
                panel.update_scroll_height()
            end
        end

        if sfui.events then
            local function on_presets_or_spec_event()
                if panel:IsVisible() then
                    update_pill_highlights()
                    if refreshPresetsUI then
                        refreshPresetsUI()
                    end
                end
            end
            if sfui.events.RegisterMessage then
                sfui.events.RegisterMessage("SFUI_ACTIONBAR_PRESETS_UPDATED", on_presets_or_spec_event)
            end
            if sfui.events.RegisterEvent then
                sfui.events.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", on_presets_or_spec_event)
                sfui.events.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", on_presets_or_spec_event)
            end
        end

        refreshTabUI = function()
            if enable_cb and enable_cb.SetChecked then
                local cfg = get_mod_cfg()
                enable_cb:SetChecked(cfg.enabled ~= false)
            end
            if lock_cb and lock_cb.SetChecked then
                local cfg = get_mod_cfg()
                lock_cb:SetChecked(cfg.lockButtons ~= false)
            end
            if all_mouseover_cb and all_mouseover_cb.SetChecked then
                local cfg = get_mod_cfg()
                all_mouseover_cb:SetChecked(cfg.allBarsMouseover == true)
            end
            if lowrank_cb and lowrank_cb.SetChecked then
                local cfg = get_mod_cfg()
                lowrank_cb:SetChecked(cfg.showLowRankBadge ~= false)
            end
            if disable_autopush_cb and disable_autopush_cb.SetChecked then
                local cfg = get_mod_cfg()
                disable_autopush_cb:SetChecked(cfg.disableAutoPush ~= false)
            end
            if mover_btn and mover_btn.RefreshMoversText then
                mover_btn:RefreshMoversText()
            end
            update_pill_highlights()
            if refreshPresetsUI then
                refreshPresetsUI()
            end
            if panel.update_scroll_height then
                panel.update_scroll_height()
            end
        end

        update_pill_highlights()
        if refreshPresetsUI then
            refreshPresetsUI()
        end
    end,
})
