local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.crafting = sfui.crafting or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/crafting/tooltips.lua
--  Craft Cost, AH/Vendor Net & Freshness Tooltip Block
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

local _G            = _G
local type          = _G.type
local tonumber      = _G.tonumber
local string_format = string.format

local common        = sfui.common or {}
local issecretvalue = sfui.safety.issecretvalue

local C             = sfui.crafting
local E             = C.engine

local function ResolveRecipeForItem(itemID)
    if not itemID then return nil end
    local db = sfui.recipes_camelot
    if not db then return nil end

    -- Recipe scroll / formula / pattern item
    local scrollSid = db.items and db.items[itemID]
    if type(scrollSid) == "number" and scrollSid > 0 then
        return scrollSid
    end

    -- Crafted output item: prefer a recipe known on roster, else static outputs mapping
    if E and E.GetCraftEntries then
        local entries = E.GetCraftEntries(itemID)
        if entries and entries[1] and entries[1].recipeID then
            return entries[1].recipeID
        end
    end

    local outSid = db.outputs and db.outputs[itemID]
    if type(outSid) == "number" and outSid > 0 then
        return outSid
    end
    return nil
end

local function OnItemTooltip(tooltip, ctx)
    if not tooltip or not tooltip.AddLine then return end
    if tooltip._sfuiInRecipeBrowser or tooltip._sfuiCraftProfitDone then return end
    if not C.IsEnabled() or not C.GetSetting("showTooltip") then return end

    local itemID = (ctx and ctx.itemID) or nil
    if not itemID or issecretvalue(itemID) then return end

    local recipeID = ResolveRecipeForItem(itemID)
    if not recipeID or not E or not E.Get then return end

    local eco = E.Get(recipeID)
    if not eco then return end
    if not eco.costComplete and eco.saleUnit == nil and eco.net == nil then return end

    tooltip._sfuiCraftProfitDone = true
    tooltip:AddLine(" ")

    local costStr = eco.costComplete and C.FormatMoneyCompact(eco.cost) or "|cffff5555?|r"
    local netStr = (eco.net ~= nil) and C.FormatProfitTag(eco.net, eco.margin, eco.isOutlier, "both") or "|cff888888—|r"
    local srcTag = eco.source and string_format(" |cff777788[%s %s]|r", eco.source, C.FormatAge(eco.age)) or ""

    tooltip:AddDoubleLine(
        string_format("|cffffd100craft cost:|r %s", costStr),
        string_format("|cffffd100net:|r %s%s", netStr, srcTag),
        0.9, 0.9, 0.9, 1, 1, 1
    )

    if eco.vendorNet and eco.vendorNet > 0 then
        tooltip:AddLine(string_format("  |cff40e070vendor net:|r %s", C.FormatMoneySigned(eco.vendorNet)), 0.75, 0.95,
            0.75)
    end
    if eco.sellRawBetter and eco.rawMatsAHValue then
        tooltip:AddLine(
        string_format("  |cffffaa33raw mats resell %s (beats craft)|r", C.FormatMoneyCompact(eco.rawMatsAHValue)), 1,
            0.75, 0.3)
    elseif eco.isOutlier and eco.outlierNote then
        tooltip:AddLine("  |cffffaa33! price spike: " .. eco.outlierNote .. "|r", 1, 0.75, 0.3)
    end

    if tooltip:IsShown() then
        tooltip:Show()
    end
end

local function ClearTooltip(tooltip)
    if tooltip then
        tooltip._sfuiCraftProfitDone = nil
    end
end

if sfui.tooltips and sfui.tooltips.RegisterItemProvider then
    sfui.tooltips.RegisterItemProvider("crafting_profit", 45, OnItemTooltip)
end
if sfui.tooltips and sfui.tooltips.RegisterClearCallback then
    sfui.tooltips.RegisterClearCallback("crafting_profit", ClearTooltip)
end
