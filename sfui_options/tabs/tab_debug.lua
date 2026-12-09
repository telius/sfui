local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local common = sfui.common

local tostring = _G.tostring
local tonumber = _G.tonumber
local type = _G.type
local pairs = _G.pairs
local string_format = _G.string.format
local string_match = _G.string.match
local Enum = _G.Enum
local GetShapeshiftFormID = _G.GetShapeshiftFormID
local GetShapeshiftForm = _G.GetShapeshiftForm
local IsStealthed = _G.IsStealthed

sfui.options.RegisterTab({
    id = "debug",
    name = "debug",
    icon = "Interface\\Icons\\Spell_Shadow_EvilEye",
    build = function(debug_panel, tab_button, options_frame)
        local ui = sfui.options.ui
        local COL2_LEFT = ui.PAD_X + ui.COL2_X

        local function get_power_type_name(power_enum)
            if not power_enum then return "none" end
            if type(power_enum) ~= "number" then return tostring(power_enum):lower() end
            if Enum and Enum.PowerType then
                for name, value in pairs(Enum.PowerType) do
                    if value == power_enum then return name:lower() end
                end
            end
            return tostring(power_enum)
        end

        local function add_kv(label_text, anchor_to, offset_y)
            local lbl = ui.label(debug_panel, label_text, anchor_to, offset_y or -10)
            local val = debug_panel:CreateFontString(nil, "OVERLAY", ui.FONTS.label)
            val:SetPoint("LEFT", lbl, "RIGHT", 5, 0)
            return lbl, val
        end

        local debug_header = ui.title(debug_panel, "diagnostics & debug")

        local top_btns = ui.button_row(debug_panel, {
            { "refresh", "sm", nil },
            { "memory profiler", "md", function() sfui.mem.ToggleGUI() end },
        }, debug_header, -10, 10)
        local debug_refresh_button = top_btns[1]

        -- ── Column 1 Top: Character & Spec ────────────────────────────────────
        local col1_header = ui.section(debug_panel, "character & spec", debug_refresh_button, ui.GAP_SECTION)

        local spec_id_label, spec_id_value = add_kv("spec id:", col1_header, -10)

        local color_swatch = debug_panel:CreateTexture(nil, "ARTWORK")
        color_swatch:SetSize(16, 16)
        color_swatch:SetPoint("LEFT", spec_id_value, "RIGHT", ui.GAP_INLINE, 0)
        color_swatch:SetTexture("Interface/Buttons/WHITE8X8")

        local primary_power_label, primary_power_value = add_kv("primary power:", spec_id_label, -10)
        local secondary_power_label, secondary_power_value = add_kv("secondary power:", primary_power_label, -10)
        local _, form_id_value = add_kv("current form id:", secondary_power_label, -10)

        -- ── Column 2 Top: Modules & Automation ────────────────────────────────
        local col2_header = ui.section(debug_panel, "modules & automation")
        col2_header:ClearAllPoints()
        col2_header:SetPoint("TOPLEFT", debug_panel, "TOPLEFT", COL2_LEFT, -75)

        local pet_warning_label, pet_warning_value = add_kv("pet warning status:", col2_header, -10)
        local hammer_label, hammer_value = add_kv("master's hammer:", pet_warning_label, -10)
        local _, hammer_id_value = add_kv("hammer item id:", hammer_label, -10)

        -- ── Column 1 Bottom: Spec Resolver (talents_camelot) ──────────────────
        local resolver_header = ui.section(debug_panel, "spec resolver (talents_camelot)")
        resolver_header:ClearAllPoints()
        resolver_header:SetPoint("TOPLEFT", debug_panel, "TOPLEFT", ui.PAD_X, -195)

        local res_status_label, res_status_value = add_kv("resolver status:", resolver_header, -10)
        local res_id_label, res_id_value = add_kv("camelot spec id:", res_status_label, -10)
        local res_tree_label, res_tree_value = add_kv("dominant tree:", res_id_label, -10)
        local res_role_label, res_role_value = add_kv("predicted role:", res_tree_label, -10)
        local res_points_label, res_points_value = add_kv("talent points:", res_role_label, -10)
        local _, res_equiv_value = add_kv("retail equiv id:", res_points_label, -10)

        -- ── Column 2 Bottom: Available Swing Bars ─────────────────────────────
        local swing_header = ui.section(debug_panel, "available swing bars")
        swing_header:ClearAllPoints()
        swing_header:SetPoint("TOPLEFT", debug_panel, "TOPLEFT", COL2_LEFT, -195)

        local swing_status_label, swing_status_value = add_kv("swing engine:", swing_header, -10)
        local swing_main_label, swing_main_value = add_kv("main-hand bar:", swing_status_label, -10)
        local swing_off_label, swing_off_value = add_kv("off-hand bar:", swing_main_label, -10)
        local swing_ranged_label, swing_ranged_value = add_kv("ranged / wand bar:", swing_off_label, -10)
        local swing_state_label, swing_state_value = add_kv("combat state:", swing_ranged_label, -10)
        local _, swing_bars_value = add_kv("active bars:", swing_state_label, -10)

        -- ── Row 3: sfuibug (inhouse bugtracker) ──────────────────────────────
        local sfuibug_header = ui.section(debug_panel, "sfuibug (inhouse bugtracker)")
        sfuibug_header:ClearAllPoints()
        sfuibug_header:SetPoint("TOPLEFT", debug_panel, "TOPLEFT", ui.PAD_X, -450)

        local bug_btns = ui.button_row(debug_panel, {
            {
                "list errors",
                "sm",
                function()
                    if _G.sfuibug and _G.sfuibug.List then
                        _G.sfuibug.List()
                    end
                end,
            },
            {
                "inspect last",
                "sm",
                function()
                    if _G.sfuibug and _G.sfuibug.Inspect then
                        _G.sfuibug.Inspect("last")
                    end
                end,
            },
            {
                "clear errors",
                "sm",
                function()
                    if _G.sfuibug and _G.sfuibug.Clear then
                        _G.sfuibug.Clear()
                    end
                    if debug_panel.update_debug_info then
                        debug_panel.update_debug_info()
                    end
                end,
            },
        }, sfuibug_header, ui.GAP_ROW)
        local sfuibug_list_btn = bug_btns[1]
        local sfuibug_inspect_btn = bug_btns[2]
        local sfuibug_clear_btn = bug_btns[3]

        local sfuibug_minimap_cb = ui.checkbox(
            debug_panel,
            "show minimap icon",
            function()
                return _G.SfuiBugDB and _G.SfuiBugDB.minimap and not _G.SfuiBugDB.minimap.hide
            end,
            function()
                if _G.sfuibug and _G.sfuibug.ToggleMinimap then
                    _G.sfuibug.ToggleMinimap()
                end
                if debug_panel.update_debug_info then
                    debug_panel.update_debug_info()
                end
            end
        )
        sfuibug_minimap_cb:SetPoint("LEFT", sfuibug_clear_btn, "RIGHT", 14, 0)

        -- Column 1
        local bug_status_label, bug_status_value = add_kv("hook status:", sfuibug_list_btn, ui.GAP_CTRL)
        local bug_active_label, bug_active_value = add_kv("active errors:", bug_status_label, -10)
        local bug_total_label, bug_total_value = add_kv("total recorded:", bug_active_label, -10)

        -- Column 2
        local bug_file_label = ui.label(debug_panel, "savedvariables:")
        bug_file_label:ClearAllPoints()
        bug_file_label:SetPoint("LEFT", debug_panel, "LEFT", COL2_LEFT, 0)
        bug_file_label:SetPoint("TOP", bug_status_label, "TOP", 0, 0)
        local bug_file_value = debug_panel:CreateFontString(nil, "OVERLAY", ui.FONTS.label)
        bug_file_value:SetPoint("LEFT", bug_file_label, "RIGHT", 5, 0)

        local bug_minimap_label, bug_minimap_value = add_kv("minimap button:", bug_file_label, -10)
        local bug_recent_label, bug_recent_value = add_kv("latest error:", bug_minimap_label, -10)

        local function update_debug_info()
            local specID = common.get_current_spec_id()
            spec_id_value:SetText(specID > 0 and tostring(specID) or "n/a")

            local color = common.get_class_or_spec_color()
            if color then color_swatch:SetColorTexture(color[1], color[2], color[3]) end

            primary_power_value:SetText(get_power_type_name(common.get_primary_resource()))
            secondary_power_value:SetText(get_power_type_name(common.get_secondary_resource()))

            pet_warning_value:SetText("n/a")

            if sfui.isRetail and sfui.hammer then
                local found, name, _, itemID = sfui.hammer.has_repair_hammer(true)
                if found then
                    local nameStr = (name and name:lower()) or "unknown"
                    hammer_value:SetText("|cff00ff88found|r (" .. nameStr .. ")")
                    hammer_id_value:SetText(tostring(itemID))
                else
                    hammer_value:SetText("|cffff4444not found|r")
                    hammer_id_value:SetText("none")
                end
            else
                hammer_value:SetText("n/a")
                hammer_id_value:SetText("n/a")
            end

            local formID = (GetShapeshiftFormID and GetShapeshiftFormID()) or (GetShapeshiftForm and GetShapeshiftForm()) or 0
            local isStealthed = (IsStealthed and IsStealthed()) or false
            form_id_value:SetText(tostring(formID) .. (isStealthed and " |cff00ffff(stealthed)|r" or ""))

            -- ── Spec Resolver Details (talents_camelot) ───────────────────────
            if not sfui.isRetail and sfui.talents and sfui.talents.get_classic_talent_spec_info then
                local specInfo = sfui.talents.get_classic_talent_spec_info()
                local camelotID, domTree, role = 0, 1, "DAMAGER"
                if sfui.talents._specResolver then
                    camelotID, domTree, role = sfui.talents._specResolver()
                end

                res_status_value:SetText("|cff00ff88active (camelot / classic)|r")
                res_id_value:SetText(camelotID > 0 and tostring(camelotID) or "n/a")

                local treeName = specInfo and specInfo.name or "unknown"
                local treeIdx = domTree or (specInfo and specInfo.dominantTree) or 1
                res_tree_value:SetText(string_format("tree %d (%s)", treeIdx, treeName:lower()))
                res_role_value:SetText(string_format("%s (classic: %s)", tostring(role):lower(), tostring(specInfo and specInfo.classicRole or "dps"):lower()))
                res_points_value:SetText(string_format("%d spent", tonumber(specInfo and specInfo.totalPoints) or 0))

                local eqID = specInfo and specInfo.equivSpecID
                local eqName = eqID and sfui.common and sfui.common.get_spec_name and sfui.common.get_spec_name(eqID)
                if eqID and eqID > 0 then
                    res_equiv_value:SetText(string_format("%d%s", eqID, eqName and (" (" .. eqName:lower() .. ")") or ""))
                else
                    res_equiv_value:SetText("n/a")
                end
            else
                res_status_value:SetText("|cff888888inactive (retail engine)|r")
                res_id_value:SetText(specID > 0 and tostring(specID) or "n/a")
                res_tree_value:SetText("n/a (standard specs)")
                res_role_value:SetText("n/a (retail roles)")
                res_points_value:SetText("n/a (dragonflight/tww)")
                res_equiv_value:SetText(specID > 0 and tostring(specID) or "n/a")
            end

            -- ── Available Swing Bars Details ──────────────────────────────────
            if sfui.isRetail or not _G.C_SwingTimer then
                swing_status_value:SetText("|cff888888unsupported (retail client)|r")
                swing_main_value:SetText("n/a")
                swing_off_value:SetText("n/a")
                swing_ranged_value:SetText("n/a")
                swing_state_value:SetText("n/a")
                swing_bars_value:SetText("n/a")
            else
                local sw = sfui.swing_debug_info and sfui.swing_debug_info()
                local isEnabled = SfuiDB and (SfuiDB.enableSwingBars ~= false)
                if isEnabled then
                    swing_status_value:SetText("|cff00ff88ready (c_swingtimer)|r")
                else
                    swing_status_value:SetText("|cffff4444disabled in settings|r")
                end

                if sw then
                    if sw.hasMainHand then
                        local shownStr = sw.mainShown and "|cff00ff88shown|r" or "|cff888888hidden|r"
                        swing_main_value:SetText(string_format("|cff00ff88equipped|r (%.2fs) • %s", sw.mainHandSpeed or 0, shownStr))
                    else
                        swing_main_value:SetText("|cff888888none|r")
                    end

                    if sw.hasOffHand then
                        local shownStr = sw.offShown and "|cff00ff88shown|r" or "|cff888888hidden|r"
                        swing_off_value:SetText(string_format("|cff00ff88equipped|r (%.2fs) • %s", sw.offHandSpeed or 0, shownStr))
                    else
                        swing_off_value:SetText("|cff888888none|r")
                    end

                    if sw.hasRanged then
                        local shownStr = sw.rangedShown and "|cff00ff88shown|r" or "|cff888888hidden|r"
                        local rSpeedStr = (sw.rangedSpeed and sw.rangedSpeed > 0) and string_format("(%.2fs) • ", sw.rangedSpeed) or ""
                        swing_ranged_value:SetText(string_format("|cff00ff88equipped|r %s%s", rSpeedStr, shownStr))
                    else
                        swing_ranged_value:SetText("|cff888888none|r")
                    end

                    local stateStr = sw.isAttacking and "|cff00ff88attacking|r" or "|cff888888idle (not attacking)|r"
                    if sw.isAutoRepeating then stateStr = "|cff00ffffauto-shooting|r" end
                    swing_state_value:SetText(stateStr)

                    swing_bars_value:SetText(string_format("%d created • %d visible", tonumber(sw.barCount) or 0, tonumber(sw.shownCount) or 0))
                else
                    swing_main_value:SetText("n/a")
                    swing_off_value:SetText("n/a")
                    swing_ranged_value:SetText("n/a")
                    swing_state_value:SetText("idle")
                    swing_bars_value:SetText("none")
                end
            end

            -- ── sfuibug Details & Options ─────────────────────────────────────
            local has_sfuibug = (_G.sfuibug ~= nil)
                or (_G.C_AddOns and _G.C_AddOns.IsAddOnLoaded and _G.C_AddOns.IsAddOnLoaded("sfuibug"))
                or (_G.IsAddOnLoaded and _G.IsAddOnLoaded("sfuibug"))

            if has_sfuibug then
                sfuibug_header:Show()
                sfuibug_list_btn:Show()
                sfuibug_inspect_btn:Show()
                sfuibug_clear_btn:Show()
                if sfuibug_minimap_cb then sfuibug_minimap_cb:Show() end
                bug_status_label:Show()
                bug_status_value:Show()
                bug_active_label:Show()
                bug_active_value:Show()
                bug_total_label:Show()
                bug_total_value:Show()
                bug_file_label:Show()
                bug_file_value:Show()
                bug_minimap_label:Show()
                bug_minimap_value:Show()
                bug_recent_label:Show()
                bug_recent_value:Show()
                local mode = _G.sfuibug and _G.sfuibug.captureMode or "active"
                local sunk = _G.sfuibug and _G.sfuibug.GetSunkCount and _G.sfuibug.GetSunkCount() or 0
                local statusText = string_format("|cff00ff88active (%s sink)|r", mode)
                if sunk > 0 then
                    statusText = statusText .. string_format(" |cff888888(%d sunk)|r", sunk)
                end
                bug_status_value:SetText(statusText)

                local db = _G.SfuiBugDB or {}
                local activeCount = db.order and #db.order or 0
                local totalCount = db.total_recorded or activeCount
                if activeCount > 0 then
                    bug_active_value:SetText(string_format("|cffff4444%d unique error%s|r", activeCount, activeCount == 1 and "" or "s"))
                else
                    bug_active_value:SetText("|cff00ff880 errors (clean)|r")
                end
                bug_total_value:SetText(string_format("%d occurrences", totalCount))
                bug_file_value:SetText("|cffaaaaaasfuibug.lua (~2-5kb)|r")

                local isMinimapHidden = db.minimap and db.minimap.hide
                bug_minimap_value:SetText(isMinimapHidden and "|cff888888hidden|r" or "|cff00ff88visible (curse of doom)|r")

                if sfuibug_minimap_cb and sfuibug_minimap_cb.SetChecked then
                    sfuibug_minimap_cb:SetChecked(not isMinimapHidden)
                end

                if activeCount > 0 then
                    local latestFp = db.order[activeCount]
                    local latestErr = db.errors and db.errors[latestFp]
                    if latestErr then
                        local shortFile = string_match(latestErr.file or "", "([^/]+%.lua)$") or latestErr.file or "unknown"
                        local evSuffix = (latestErr.event and latestErr.event ~= "none") and (" [" .. latestErr.event .. "]") or ""
                        bug_recent_value:SetText(string_format("[%s] %s:%d%s (x%d)", latestErr.module or "core", shortFile, latestErr.line or 0, evSuffix, latestErr.count or 1))
                    else
                        bug_recent_value:SetText("none")
                    end
                else
                    bug_recent_value:SetText("|cff888888none|r")
                end
            else
                sfuibug_header:Hide()
                sfuibug_list_btn:Hide()
                sfuibug_inspect_btn:Hide()
                sfuibug_clear_btn:Hide()
                if sfuibug_minimap_cb then sfuibug_minimap_cb:Hide() end
                bug_status_label:Hide()
                bug_status_value:Hide()
                bug_active_label:Hide()
                bug_active_value:Hide()
                bug_total_label:Hide()
                bug_total_value:Hide()
                bug_file_label:Hide()
                bug_file_value:Hide()
                bug_minimap_label:Hide()
                bug_minimap_value:Hide()
                bug_recent_label:Hide()
                bug_recent_value:Hide()
            end
        end

        debug_refresh_button:SetScript("OnClick", update_debug_info)

        debug_panel.update_debug_info = update_debug_info
        update_debug_info()
    end,
    onShow = function(debug_panel)
        if debug_panel and debug_panel.update_debug_info then
            debug_panel.update_debug_info()
        end
    end,
})
