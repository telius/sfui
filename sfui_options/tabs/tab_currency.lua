local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

local g = sfui.config

local CreateFrame = _G.CreateFrame
local tonumber = _G.tonumber
local GetCursorInfo = _G.GetCursorInfo
local GetItemInfoFromHyperlink = _G.GetItemInfoFromHyperlink
local ClearCursor = _G.ClearCursor

sfui.options.RegisterTab({
    id = "currency",
    name = "currency/items",
    icon = "Interface\\Icons\\Spell_Shadow_SoulGem",
    build = function(currency_items_panel)
        local ui = sfui.options.ui

        local currency_header = ui.title(currency_items_panel, "currency display settings")

        local currency_info_text = ui.desc(currency_items_panel,
            "the currency display is automatic. to add or remove currencies, open the default character panel, go to the currencies tab, and check 'show on backpack' for any currency you wish to track. opening and closing the character panel will also update the display.",
            currency_header, ui.GAP_HEADER, true)

        local item_header = ui.section(currency_items_panel, "item tracking settings", currency_info_text, -20)

        local item_id_label = ui.label(currency_items_panel, "add item by id:", item_header, ui.GAP_HEADER)

        local item_id_input = CreateFrame("EditBox", nil, currency_items_panel, "InputBoxTemplate")
        item_id_input:SetPoint("LEFT", item_id_label, "RIGHT", 10, 0)
        item_id_input:SetSize(100, 32)
        item_id_input:SetAutoFocus(false)

        local add_button = ui.button(currency_items_panel, "add", "xs", function()
            local id = tonumber(item_id_input:GetText())
            if id and sfui.add_item then
                sfui.add_item(id)
                item_id_input:SetText("")
            end
        end)
        add_button:SetPoint("LEFT", item_id_input, "RIGHT", 5, 0)

        local drop_frame = CreateFrame("Frame", "sfui_item_drop_frame", currency_items_panel, "BackdropTemplate")
        drop_frame:SetPoint("TOPLEFT", item_id_label, "BOTTOMLEFT", 0, -20)
        drop_frame:SetSize(250, 50)
        drop_frame:SetBackdrop({
            bgFile = g.textures.tooltip,
            tile = true,
            tileSize = 16,
            edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
            edgeSize = 1,
            insets = { left = 0, right = 0, top = 0, bottom = 0 }
        })
        drop_frame:SetBackdropColor(0.3, 0.3, 0.3, 0.7)
        drop_frame:SetBackdropBorderColor(0, 0, 0, 1)

        local drop_label = ui.label(drop_frame, "drop item here")
        drop_label:ClearAllPoints()
        drop_label:SetAllPoints()
        drop_label:SetJustifyH("CENTER")
        drop_label:EnableMouse(false)

        drop_frame:EnableMouse(true)
        drop_frame:RegisterForDrag("LeftButton")
        local function handle_item_drop()
            local cType, _, link = GetCursorInfo()
            if cType == "item" and link then
                local itemID = GetItemInfoFromHyperlink(link)
                if itemID and sfui.add_item then
                    sfui.add_item(itemID)
                    if ClearCursor then ClearCursor() end
                end
            end
        end
        drop_frame:SetScript("OnReceiveDrag", handle_item_drop)
        drop_frame:SetScript("OnMouseUp", handle_item_drop)
    end,
})
