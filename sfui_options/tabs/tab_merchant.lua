local addonName, addon = ...
sfui = sfui or {}
sfui.options = sfui.options or {}

sfui.options.RegisterTab({
    id = "merchant",
    name = "merchant",
    icon = "Interface\\Icons\\Spell_Shadow_GrimWard",
    build = function(merchant_panel)
        local ui = sfui.options.ui

        local merchant_header = ui.title(merchant_panel, "merchant settings")

        local enable_merchant_cb = ui.checkbox(merchant_panel, "enable merchant frame", "enableMerchant", nil,
            "enables the custom merchant frame.")
        enable_merchant_cb:SetPoint("TOPLEFT", merchant_header, "BOTTOMLEFT", 0, ui.GAP_HEADER)
    end,
})
