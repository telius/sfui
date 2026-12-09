local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui_options/tabs/tab_chat.lua
--  Options Tab: Lean Flat Chat Chrome, Tabs, Copy, Links, Fade & Movers
-- ══════════════════════════════════════════════════════════════════════════════

local _G = _G
local pairs = _G.pairs
local type = _G.type
local math_floor = math.floor

local refreshTabUI = nil

sfui.options.RegisterTab({
    id = "chat",
    name = "chat",
    icon = "Interface\\Icons\\Spell_Shadow_MindSteal",
    resetDefaults = function()
        local defs = sfui.chat and sfui.chat.DEFAULTS
        if defs and sfui.db and sfui.db.Set then
            for k, v in pairs(defs) do
                if type(v) == "table" then
                    local copy = {}
                    for sk, sv in pairs(v) do copy[sk] = sv end
                    sfui.db.Set("chat", k, copy)
                else
                    sfui.db.Set("chat", k, v)
                end
            end
            sfui.db.Set("chat", "position", nil)
            sfui.db.Set("chat", "frame_font_sizes", nil)
        end
        if sfui.chat and sfui.chat.ApplyFonts then
            sfui.chat.ApplyFonts()
        end
        if sfui.chat and sfui.chat.ResetChatPosition and not (_G.InCombatLockdown and _G.InCombatLockdown()) then
            sfui.chat.ResetChatPosition()
        elseif sfui.chat and sfui.chat.ScheduleRefresh then
            sfui.chat.ScheduleRefresh()
        end
        if refreshTabUI then
            refreshTabUI()
        end
    end,
    onShow = function()
        if refreshTabUI then
            refreshTabUI()
        end
    end,
    build = function(panel)
        local ui = sfui.options.ui
        local grp = ui.create_refresh_group(panel, "chat")

        local function get_chat(key, fallback)
            if sfui.db and sfui.db.Get then
                return sfui.db.Get("chat", key, fallback)
            end
            return fallback
        end

        local function set_chat(key, val)
            if sfui.db and sfui.db.Set then
                sfui.db.Set("chat", key, val)
            end
        end

        local function reg(ctrl)
            return grp:add(ctrl)
        end

        -- ─────────────────────────────────────────────────────────────────────
        -- Header & Quick Action Controls
        -- ─────────────────────────────────────────────────────────────────────
        local header = ui.title(panel, "chat settings")
        local desc = ui.desc(panel, "flat, lean chat chrome with zero-taint ghost tabs, chat copy, url links, and movers support.", header, -6)

        local enable_cb = reg(ui.checkbox(panel, "enable chat module", function()
            return sfui.IsModuleEnabled("chat")
        end, function(checked)
            if sfui.SetModuleEnabled then
                sfui.SetModuleEnabled("chat", checked)
            end
            grp:refresh()
        end, "enables or disables the lean flat chat module at runtime."))
        enable_cb:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local action_btns = ui.button_row(panel, {
            { "reset position", "md", function()
                if sfui.chat and sfui.chat.ResetChatPosition then
                    sfui.chat.ResetChatPosition()
                end
                grp:refresh()
            end },
            { "copy chat", "sm", function()
                if sfui.chat and sfui.chat.OpenCopyWindow then
                    sfui.chat.OpenCopyWindow()
                end
            end },
        }, enable_cb, ui.GAP_HEADER, 10)

        -- ─────────────────────────────────────────────────────────────────────
        -- Column 1 (Left): Appearance & Typography
        -- ─────────────────────────────────────────────────────────────────────
        local app_header = ui.section(panel, "appearance", action_btns[1], ui.GAP_SECTION)

        local theme_cb = reg(ui.checkbox(panel, "use sfui theme", function()
            return get_chat("use_theme", true) == true
        end, function(checked)
            set_chat("use_theme", checked and true or false)
        end, "sync chat colors and chrome with the active sfui theme. enabled by default."))
        theme_cb:SetPoint("TOPLEFT", app_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local tabs_cb = reg(ui.checkbox(panel, "flat ghost tabs", function()
            return get_chat("ghost_tabs", true) == true
        end, function(checked)
            set_chat("ghost_tabs", checked and true or false)
        end, "renders crisp flat tabs over blizzard tabs while preserving click, drag, and right-click menus."))
        tabs_cb:SetPoint("TOPLEFT", theme_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local tab_fade_cb = reg(ui.checkbox(panel, "auto-fade tabs", function()
            return get_chat("tab_autofade", true) == true
        end, function(checked)
            set_chat("tab_autofade", checked and true or false)
        end, "fades chat tabs when not hovered, typing, or alerting."))
        tab_fade_cb:SetPoint("TOPLEFT", tabs_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local sb_cb = reg(ui.checkbox(panel, "slim scrollbar", function()
            return get_chat("custom_scrollbar", true) == true
        end, function(checked)
            set_chat("custom_scrollbar", checked and true or false)
        end, "replaces blizzard's chunky scrollbar with a minimal 3px thumb that appears only when scrolled up."))
        sb_cb:SetPoint("TOPLEFT", tab_fade_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local bg_alpha_slider = reg(ui.slider(panel, "backdrop opacity (%):", function()
            return math_floor((get_chat("bg_alpha", 0.0) * 100) + 0.5)
        end, 0, 100, 5, function(val)
            set_chat("bg_alpha", val / 100)
        end, "opacity of the chat backdrop.", "md"))
        bg_alpha_slider:SetPoint("TOPLEFT", sb_cb, "BOTTOMLEFT", 0, -14)

        local bd_alpha_slider = reg(ui.slider(panel, "border opacity (%):", function()
            return math_floor((get_chat("border_alpha", 0.0) * 100) + 0.5)
        end, 0, 100, 5, function(val)
            set_chat("border_alpha", val / 100)
        end, "opacity of the chat panel border.", "md"))
        bd_alpha_slider:SetPoint("TOPLEFT", bg_alpha_slider, "BOTTOMLEFT", 0, -10)

        local eb_label = ui.label(panel, "editbox position:", bd_alpha_slider, ui.GAP_CTRL)
        local eb_dropdown = ui.dropdown(panel, {
            { text = "bottom", value = "bottom" },
            { text = "top",    value = "top" },
        }, function(val)
            set_chat("editbox_pos", val)
        end, get_chat("editbox_pos", "bottom"), "md")
        eb_dropdown:SetPoint("TOPLEFT", eb_label, "BOTTOMLEFT", 0, -6)

        local typo_header = ui.section(panel, "typography", eb_dropdown, -16)

        local font_cb = reg(ui.checkbox(panel, "override chat font", function()
            return get_chat("font_override", false) == true
        end, function(checked)
            set_chat("font_override", checked and true or false)
        end, "applies sfui font and size to chat frames. off by default to preserve native fonts."))
        font_cb:SetPoint("TOPLEFT", typo_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local font_size_slider = reg(ui.slider(panel, "font size:", function()
            return get_chat("font_size", 13)
        end, 8, 28, 1, function(val)
            if sfui.chat and sfui.chat.SetFontSize then
                sfui.chat.SetFontSize(val)
            else
                set_chat("font_size", val)
            end
        end, "chat text size. also syncs with blizzard's chat tab font size menu.", "md"))
        font_size_slider:SetPoint("TOPLEFT", font_cb, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        local combatlog_size_slider = reg(ui.slider(panel, "combatlog font size:", function()
            return get_chat("combatlog_font_size", 14)
        end, 8, 28, 1, function(val)
            set_chat("combatlog_font_size", val)
        end, "font size for the combat log tab (default 14). syncs with blizzard's tab font size menu.", "md"))
        combatlog_size_slider:SetPoint("TOPLEFT", font_size_slider, "BOTTOMLEFT", 0, -10)

        -- ─────────────────────────────────────────────────────────────────────
        -- Column 2 (Right): Size, Copy/Links & Idle Fade
        -- ─────────────────────────────────────────────────────────────────────
        local size_header = ui.section(panel, "layout & size")
        size_header:ClearAllPoints()
        size_header:SetPoint("TOPLEFT", app_header, "TOPLEFT", ui.COL2_X, 0)

        local width_slider = reg(ui.slider(panel, "custom width (0 = default):", function()
            return get_chat("width", 0)
        end, 0, 800, 10, function(val)
            set_chat("width", val)
        end, "panel width in pixels (0 keeps blizzard edit mode size).", "md"))
        width_slider:SetPoint("TOPLEFT", size_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)

        local height_slider = reg(ui.slider(panel, "custom height (0 = default):", function()
            return get_chat("height", 0)
        end, 0, 500, 10, function(val)
            set_chat("height", val)
        end, "panel height in pixels (0 keeps blizzard edit mode size).", "md"))
        height_slider:SetPoint("TOPLEFT", width_slider, "BOTTOMLEFT", 0, -10)

        local copy_header = ui.section(panel, "copy, links & fade", height_slider, -16)

        local copy_btn_label = ui.label(panel, "copy button:", copy_header, ui.GAP_HEADER)
        local copy_btn_dropdown = ui.dropdown(panel, {
            { text = "on hover", value = "hover" },
            { text = "always",   value = "always" },
            { text = "hidden",   value = "hidden" },
        }, function(val)
            set_chat("copy_button", val)
        end, get_chat("copy_button", "hover"), "md")
        copy_btn_dropdown:SetPoint("TOPLEFT", copy_btn_label, "BOTTOMLEFT", 0, -6)

        local url_cb = reg(ui.checkbox(panel, "clickable url links", function()
            return get_chat("url_links", true) == true
        end, function(checked)
            set_chat("url_links", checked and true or false)
        end, "turns web links in chat into clickable copy links."))
        url_cb:SetPoint("TOPLEFT", copy_btn_dropdown, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        local hover_cb = reg(ui.checkbox(panel, "hyperlink hover tooltips", function()
            return get_chat("hover_tooltips", true) == true
        end, function(checked)
            set_chat("hover_tooltips", checked and true or false)
        end, "shows tooltips when hovering item, spell, quest, and achievement links."))
        hover_cb:SetPoint("TOPLEFT", url_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local fade_cb = reg(ui.checkbox(panel, "idle chrome fade", function()
            return get_chat("idle_fade", false) == true
        end, function(checked)
            set_chat("idle_fade", checked and true or false)
        end, "gently fades chat backdrop after inactivity, waking on hover or typing."))
        fade_cb:SetPoint("TOPLEFT", hover_cb, "BOTTOMLEFT", 0, ui.GAP_ROW)

        local fade_delay_slider = reg(ui.slider(panel, "fade delay (s):", function()
            return get_chat("idle_fade_delay", 15)
        end, 5, 60, 1, function(val)
            set_chat("idle_fade_delay", val)
        end, "seconds before idle chrome fades.", "md"))
        fade_delay_slider:SetPoint("TOPLEFT", fade_cb, "BOTTOMLEFT", 0, ui.GAP_CTRL)

        local fade_alpha_slider = reg(ui.slider(panel, "faded opacity (%):", function()
            return math_floor((get_chat("idle_fade_alpha", 0.0) * 100) + 0.5)
        end, 0, 50, 5, function(val)
            set_chat("idle_fade_alpha", val / 100)
        end, "chrome opacity while faded.", "md"))
        fade_alpha_slider:SetPoint("TOPLEFT", fade_delay_slider, "BOTTOMLEFT", 0, -10)

        grp:add_fn(function()
            if eb_dropdown and eb_dropdown.SetSelectedValue then
                eb_dropdown:SetSelectedValue(get_chat("editbox_pos", "bottom"))
            end
            if copy_btn_dropdown and copy_btn_dropdown.SetSelectedValue then
                copy_btn_dropdown:SetSelectedValue(get_chat("copy_button", "hover"))
            end
        end)

        refreshTabUI = function()
            grp:refresh()
        end

        panel:SetContentHeight(660)
    end,
})
