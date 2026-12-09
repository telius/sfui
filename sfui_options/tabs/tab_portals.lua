local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local common = sfui.common

sfui.options.RegisterTab({
    id = "portals",
    name = "portals",
    icon = "Interface\\Icons\\Spell_Shadow_Teleport",
    build = function(p)
        local ui = sfui.options.ui
        local isRetail = sfui.isRetail

        -- ── Header ──────────────────────────────────────────────────────────
        local main_header = ui.title(p, "portals & teleports")

        local main_desc = ui.desc(p,
            isRetail
            and "quick-access travel hub for hearthstones, toys, dungeon portals, and class teleports."
            or "quick-access travel hub for hearthstones, class travel, engineering gadgets, and mage portals.",
            main_header, ui.GAP_TITLE_DESC)

        -- ── Section 1: Dedicated Hardware Keybind ─────────────────────────────
        local keybind_header = ui.section(p, "travel hub keybind", main_desc)

        local keybind_desc = ui.desc(p,
            "dedicated hardware keybind to toggle the quick travel hub without consuming action bar slots.",
            keybind_header, ui.GAP_TITLE_DESC)

        local keybind_bullets = ui.muted(p,
            isRetail
            and "• hearthstones & toys: covenant, dalaran, garrison, and seasonal hearthstones\n• dungeon & raid portals: active seasonal mythic+ teleports and raid shortcuts\n• class travel: mage portals, druid dreamwalk, death knight death gate\n• quick cast: left-click to cast teleport, right-click to cast party portal"
            or "• hearthstone: instant cast with real-time inn bind location display\n• class travel: shaman astral recall and druid teleport: moonglade\n• engineering gadgets: dimensional ripper (everlook) and ultrasafe transporter (gadgetzan)\n• mage travel: left-click for self-teleport, right-click for group portal\n• reagent tracking: live bag counts for rune of teleportation and rune of portals",
            keybind_desc, -6)

        local keybind_widget = common.create_keybind_input(
            p,
            "portals keybind:",
            function() return sfui.keybinds.GetPortalsKey() end,
            function(key) return sfui.keybinds.SetPortalsKey(key) end,
            function() return sfui.keybinds.UnbindPortalsKey() end,
            "portals keybind",
            "toggles the travel hub and portals window."
        )
        keybind_widget:SetPoint("TOPLEFT", keybind_bullets, "BOTTOMLEFT", 0, -10)

        local macro_hint = ui.hint(p,
            "slash commands: /portals, /sfportals, /sfui portals · macro: /click SfuiPortalsBtn",
            keybind_widget, ui.GAP_ROW)

        local portals_toggle_btn = ui.button(p, "toggle travel hub", "md", function()
            if sfui.portals and sfui.portals.Toggle then
                sfui.portals.Toggle()
            end
        end)
        portals_toggle_btn:SetPoint("TOPLEFT", macro_hint, "BOTTOMLEFT", 0, -14)

        local portals_hint = ui.desc(p, "preview or toggle the travel window")
        portals_hint:ClearAllPoints()
        portals_hint:SetPoint("LEFT", portals_toggle_btn, "RIGHT", 10, 0)

        p.customContentHeight = 330
    end,
})
