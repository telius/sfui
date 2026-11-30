local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui                   = sfui or {}
sfui.recipes           = sfui.recipes or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/professions/tooltips.lua
--  Recipe Source Tooltip & Waypoint Integration (Camelot / Classic Forever)
--
--  Renders "where to get it" source annotations (trainers, vendors, drops, quests)
--  on recipe scrolls, crafted items, and inside Blizzard's ProfessionsFrame.
--  Provides click-to-pin and Ctrl-click map waypoint navigation.
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

-- Localized APIs
local GameTooltip          = sfui.common.get_tooltip()
local ItemRefTooltip       = _G.ItemRefTooltip
local TooltipDataProcessor = _G.TooltipDataProcessor
local Enum                 = _G.Enum or {}
local hooksecurefunc       = _G.hooksecurefunc
local IsControlKeyDown     = _G.IsControlKeyDown
local tonumber = _G.tonumber
local ipairs = _G.ipairs
local min                  = math.min

local MAX_SOURCE_LINES     = 3

local function ShouldSuppressSourceTooltip(itemID, res)
    local recMod = sfui.recipes
    if not recMod or not res then return false end

    local recipe = res._recipe
    local isDynamic = recipe and recipe.isDynamic
    local spellID = (recipe and recipe.id) or (not isDynamic and res.recipeID) or nil
    local recipeItemID = res.recipeItemID
    local outputItemID = res.output
    local skillID = res.skillID or (recipe and recipe.skillID)
    local B = recMod.browser
    local playerGUID = _G.UnitGUID and _G.UnitGUID("player")

    local isRecipeScroll = (recMod.IsRecipe and recMod.IsRecipe(itemID))
        or (sfui.recipes_camelot and sfui.recipes_camelot.items and sfui.recipes_camelot.items[itemID] ~= nil)
        or false
    local scrollID = recipeItemID or (isRecipeScroll and itemID) or nil
    local scrollStatus = nil
    if scrollID and recMod.GetRecipeStatus and recMod.IsRecipe and recMod.IsRecipe(scrollID) then
        scrollStatus = recMod.GetRecipeStatus(scrollID)
    end

    -- 1. Active character already knows this recipe
    if B and B.IsRecipeLearned and (spellID or (recipe and not isDynamic)) then
        if B.IsRecipeLearned(spellID or recipe, recipe) then
            return true
        end
    end
    if scrollStatus == "KNOWN_CURRENT" then
        return true
    end
    if spellID and recMod.IsSpellKnownByActivePlayer and recMod.IsSpellKnownByActivePlayer(spellID, true) then
        return true
    end
    if playerGUID and recMod.IsRecipeKnownInDB then
        if (spellID and recMod.IsRecipeKnownInDB(spellID, playerGUID))
        or (recipeItemID and recMod.IsRecipeKnownInDB(recipeItemID, playerGUID))
        or (isRecipeScroll and itemID and recMod.IsRecipeKnownInDB(itemID, playerGUID)) then
            return true
        end
    end
    local craftID = outputItemID or (not isRecipeScroll and itemID) or nil
    if playerGUID and craftID and _G.SfuiDB and _G.SfuiDB.crafts
        and _G.SfuiDB.crafts[craftID] and _G.SfuiDB.crafts[craftID][playerGUID] then
        return true
    end

    -- 2. Active character lacks this profession, an alt already knows it, and no other alt needs it
    if skillID and B and B.PlayerHasProfession and not B.PlayerHasProfession(skillID) then
        local altKnows = (scrollStatus == "KNOWN_ALT") or false
        if not altKnows and recMod.IsRecipeKnownByAnyAltInDB then
            altKnows = (spellID and recMod.IsRecipeKnownByAnyAltInDB(spellID, playerGUID))
                or (recipeItemID and recMod.IsRecipeKnownByAnyAltInDB(recipeItemID, playerGUID))
                or (isRecipeScroll and itemID and recMod.IsRecipeKnownByAnyAltInDB(itemID, playerGUID))
                or false
        end
        if not altKnows and craftID and recMod.IsCraftKnownByAnyAlt then
            altKnows = recMod.IsCraftKnownByAnyAlt(craftID)
        end
        if altKnows then
            local altNeeds = recMod.IsAltNeeded and recMod.IsAltNeeded(recipe or spellID or itemID)
            if not altNeeds then
                return true
            end
        end
    end

    return false
end

--- Check if an item is a recipe scroll or recipe-related item
local function OnItemTooltip(tooltip, ctxOrData)
    if not tooltip or not tooltip.AddLine then return end
    if tooltip._sfuiInRecipeBrowser then return end
    if SfuiDB and SfuiDB.recipesShowSources == false then return end
    if tooltip.sfuiRecipeSourceDone then return end

    local itemID = (ctxOrData and (ctxOrData.itemID or ctxOrData.id)) or nil
    if not itemID and tooltip.GetItem then
        local _, link = tooltip:GetItem()
        if link then
            itemID = sfui.items.get_item_id(link)
        end
    end

    if not itemID then return end

    local db = sfui.recipes_camelot
    local isKnown = db and ((db.items and db.items[itemID]) or (db.outputs and db.outputs[itemID]) or (db.recipes and db.recipes[itemID]))
    if not isKnown then
        local hasLive = sfui.recipes.HasLiveVendorItem and sfui.recipes.HasLiveVendorItem(itemID)
        if not hasLive then
            local classID = _G.C_Item and _G.C_Item.GetItemInfoInstant and select(6, _G.C_Item.GetItemInfoInstant(itemID))
            if classID ~= 9 then return end
        end
    end

    local res = sfui.recipes.GetSource(itemID)
    if not res or not res.sources or #res.sources == 0 then return end
    if ShouldSuppressSourceTooltip(itemID, res) then return end

    -- Mark to avoid duplicate runs on the same tooltip display cycle
    tooltip.sfuiRecipeSourceDone = true

    tooltip:AddLine(" ")
    tooltip:AddLine("|cffffd100where to get it:|r", 1, 1, 1)

    if res.spec then
        tooltip:AddLine(string.format("  |cffffa500requires:|r %s", res.spec), 1, 0.8, 0)
    end
    if res.faction and res.standing then
        local repStr = string.format("  |cff80c0ffreputation:|r %s with %s", res.standing, res.faction)
        if res.tokens then
            repStr = repStr .. string.format(" (%s)", res.tokens)
        end
        tooltip:AddLine(repStr, 0.5, 0.8, 1)
    end

    local bestWaypoint = nil
    local count = min(#res.sources, MAX_SOURCE_LINES)

    for i = 1, count do
        local s = res.sources[i]
        local line, hasCoords = sfui.recipes.FormatSourceLine(s, res)
        if line ~= "" then
            tooltip:AddLine("  " .. line, 0.85, 0.85, 0.85, true)
        end
        if hasCoords and not bestWaypoint then
            bestWaypoint = s
        end
    end

    if #res.sources > MAX_SOURCE_LINES then
        tooltip:AddLine(string.format("  |cff888888+%d more locations|r", #res.sources - MAX_SOURCE_LINES), 0.6, 0.6, 0.6)
    end

    local isRecipeScroll = sfui.recipes_camelot and sfui.recipes_camelot.items and sfui.recipes_camelot.items[itemID] ~= nil
    local isDressable = (_G.C_Item and _G.C_Item.IsDressableItemByID and _G.C_Item.IsDressableItemByID(itemID)) or false
    if isRecipeScroll or not isDressable then
        tooltip:AddLine("|cff80c0ffctrl-click to open recipe browser|r", 0.5, 0.8, 1)
    end
    if bestWaypoint then
        tooltip._sfuiRecipeWaypoint = bestWaypoint
    end

    tooltip:Show()
end

local function ClearTooltip(tooltip)
    if tooltip then
        tooltip.sfuiRecipeSourceDone = nil
        tooltip._sfuiRecipeWaypoint = nil
        tooltip._sfuiInRecipeBrowser = nil
    end
end

-- ── Tooltip Registration (Unified Pipeline) ──────────────────────────────────
sfui.tooltips.RegisterItemProvider("professions", 40, OnItemTooltip)
sfui.tooltips.RegisterClearCallback("professions_tooltips", ClearTooltip)

local function OnSchematicSourceEnter(btn)
    local res = btn._res
    if not res then return end
    local bestSource = btn._bestSource
    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
    GameTooltip:SetCustomWordWrapMinWidth(320)
    GameTooltip:AddLine("|cffffd100where to get it:|r", 1, 1, 1)

    if res.spec then
        GameTooltip:AddLine(string.format("  |cffffa500requires:|r %s", res.spec), 1, 0.8, 0)
    end
    if res.faction and res.standing then
        local repStr = string.format("  |cff80c0ffreputation:|r %s with %s", res.standing, res.faction)
        if res.tokens then
            repStr = repStr .. string.format(" (%s)", res.tokens)
        end
        GameTooltip:AddLine(repStr, 0.5, 0.8, 1)
    end

    local count = min(#res.sources, 4)
    for idx = 1, count do
        local s = res.sources[idx]
        local line = sfui.recipes.FormatSourceLine(s, res)
        if line ~= "" then
            GameTooltip:AddLine("  " .. line, 0.9, 0.9, 0.9, true)
        end
    end

    if #res.sources > 4 then
        GameTooltip:AddLine(string.format("  |cff888888+%d more locations|r", #res.sources - 4), 0.6, 0.6, 0.6)
    end

    if bestSource and bestSource.mapID and bestSource.x and bestSource.y then
        GameTooltip:AddLine("|cff80c0ffclick to set map waypoint|r", 0.5, 0.8, 1)
    end
    GameTooltip:AddLine("|cff80c0ffctrl-click to open recipe browser|r", 0.5, 0.8, 1)
    GameTooltip:Show()
end

local function OnSchematicSourceLeave()
    GameTooltip:Hide()
end

local function OnSchematicSourceClick(btn)
    if IsControlKeyDown and IsControlKeyDown() and sfui.recipes and sfui.recipes.OpenBrowserToRecipe then
        if btn._recipeID then
            sfui.recipes.OpenBrowserToRecipe(btn._recipeID)
        end
        return
    end
    if btn._bestSource then
        sfui.recipes.SetWaypoint(btn._bestSource)
    end
end

-- ── ProfessionsFrame / SchematicForm Integration (Camelot) ───────────────────
local function HookSchematicForm()
    local Mixin = _G.ProfessionsRecipeSchematicFormMixin
    if not Mixin or Mixin._sfuiHooked then return end
    Mixin._sfuiHooked = true

    hooksecurefunc(Mixin, "Init", function(self, recipeInfo)
        if SfuiDB and SfuiDB.recipesShowSources == false then return end
        if not recipeInfo or recipeInfo.learned then
            local btn = self.RecipeSourceButton
            if btn then
                btn._res = nil
                btn._bestSource = nil
                btn._recipeID = nil
            end
            return
        end
        local recipeID = recipeInfo.recipeID
        if not recipeID then return end

        local res = sfui.recipes.GetSource(recipeID)
        if not res or not res.sources or #res.sources == 0 then return end

        local btn = self.RecipeSourceButton
        if btn then
            if btn.Text then
                btn.Text:SetText("unlearned recipe")
            end
            btn:Show()

            local bestSource = nil
            for _, s in ipairs(res.sources) do
                if s.mapID and s.x and s.y then
                    bestSource = s
                    break
                end
            end
            bestSource = bestSource or res.sources[1]

            btn._res = res
            btn._bestSource = bestSource
            btn._recipeID = recipeID
            if not btn._sfuiHandlersBound then
                btn._sfuiHandlersBound = true
                btn:SetScript("OnEnter", OnSchematicSourceEnter)
                btn:SetScript("OnLeave", OnSchematicSourceLeave)
                btn:SetScript("OnClick", OnSchematicSourceClick)
            end
        end
    end)
end

-- Try immediately if Blizzard_Professions is already loaded
HookSchematicForm()

-- Also hook on ADDON_LOADED via sfui.events
if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("ADDON_LOADED", function(event, loadedAddon)
        if loadedAddon == "Blizzard_Professions" or loadedAddon == "Blizzard_ProfessionsTemplates" then
            HookSchematicForm()
        end
    end)
end
