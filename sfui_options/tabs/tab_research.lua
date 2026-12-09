local addonName, addon = ...
if not sfui.isRetail then return end

sfui = sfui or {}
sfui.options = sfui.options or {}

local CreateFrame = _G.CreateFrame
local tonumber = _G.tonumber

sfui.options.RegisterTab({
    id = "research",
    name = "research",
    icon = "Interface\\Icons\\Spell_Shadow_TomeOfSacrifice",
    condition = function()
        return sfui.isRetail
    end,
    build = function(research_panel, tab_button, options_frame)
        local ui = sfui.options.ui

        local research_header = ui.title(research_panel, "research viewer settings")

        local research_info = ui.desc(research_panel,
            "the research viewer allows you to view various talent and research trees (skyriding, delves, etc.) from anywhere. you can also open it by middle-clicking the sfui minimap icon.",
            research_header, ui.GAP_HEADER, true)

        local toggle_research_button = ui.button(research_panel, "open research viewer", "lg", function()
            sfui.research.toggle_selection()
            if options_frame then options_frame:Hide() end
        end)
        toggle_research_button:SetPoint("TOPLEFT", research_info, "BOTTOMLEFT", 0, -20)

        local custom_header = ui.section(research_panel, "manual tree entry", toggle_research_button, -30)

        local custom_id_label = ui.label(research_panel, "enter tree id:", custom_header, ui.GAP_HEADER)

        local custom_id_input = CreateFrame("EditBox", nil, research_panel, "InputBoxTemplate")
        custom_id_input:SetPoint("LEFT", custom_id_label, "RIGHT", 10, 0)
        custom_id_input:SetSize(80, 32)
        custom_id_input:SetAutoFocus(false)

        local add_trait_button = ui.button(research_panel, "trait", "xs", function()
            local id = tonumber(custom_id_input:GetText())
            if id then
                sfui.research.open_tree({ id = id, isTraitTree = true, name = "Custom " .. id })
                if options_frame then options_frame:Hide() end
            end
        end, "trait tree (skyriding, delves, etc.)")
        add_trait_button:SetPoint("LEFT", custom_id_input, "RIGHT", 5, 0)

        local add_garr_button = ui.button(research_panel, "garr", "xs", function()
            local id = tonumber(custom_id_input:GetText())
            if id then
                sfui.research.open_tree({ id = id, isTraitTree = false, type = 111, name = "Custom " .. id })
                if options_frame then options_frame:Hide() end
            end
        end, "garrison / order hall / covenant tree")
        add_garr_button:SetPoint("LEFT", add_trait_button, "RIGHT", 5, 0)
    end,
})
