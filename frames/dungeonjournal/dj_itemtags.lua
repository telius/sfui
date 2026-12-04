local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.dungeonjournal = sfui.dungeonjournal or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/dungeonjournal/dj_itemtags.lua
--  Shared item status badge builder (recipe, upgrade, wishlist, ah price)
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

local tostring      = _G.tostring
local string_format = _G.string.format
local table_concat  = _G.table.concat

--- Build shared badge suffix and border hint for an item row.
--- @param itemID number
--- @param link string|nil
--- @param opts table|nil { isWish = boolean }
--- @return string tagText, string|nil borderHint ("upgrade" | "offspec" | nil)
function sfui.dungeonjournal.BuildItemTags(itemID, link, opts)
    if not itemID then return "", nil end

    local pieces = {}
    local borderHint = nil
    local isWish = opts and opts.isWish == true

    if sfui.recipes and sfui.recipes.IsRecipe and sfui.recipes.IsRecipe(itemID) then
        local status = sfui.recipes.GetRecipeStatus and sfui.recipes.GetRecipeStatus(itemID)
        local isAlt = sfui.recipes.IsAltNeeded and sfui.recipes.IsAltNeeded(itemID)
        local badge
        if status == "KNOWN_CURRENT" or status == "known" then
            badge = "|cff40c040[known]|r"
        elseif status == "CAN_LEARN_CURRENT" or status == "learnable" then
            badge = "|cff00ff88[learnable]|r"
        elseif status == "CAN_LEARN_ALT" or isAlt then
            badge = "|cff80c0ff[alt needs]|r"
        elseif status == "KNOWN_ALT" or status == "alt_known" then
            badge = "|cff80c0ff[alt known]|r"
        else
            badge = "|cffffa500[recipe]|r"
        end
        pieces[#pieces + 1] = badge
    end

    if not sfui.isRetail and sfui.gear and sfui.gear.EvaluateItemUpgradeMulti then
        local multi = sfui.gear.EvaluateItemUpgradeMulti(link or itemID, true)
        if multi then
            local tags = {}
            local prim = multi.primary
            if prim and prim.isUpgrade then
                local pctTag = (prim.pctGain >= 99.5) and "+upgrade" or string_format("+%.0f%%", prim.pctGain)
                local clr = prim.isOffSpec and "|cff66ccff" or "|cff33ff88"
                tags[#tags + 1] = clr .. "[" .. pctTag .. "]|r"
            end
            if multi.offRoles and multi.offRoles[1] then
                local offEv = multi.offRoles[1]
                local pctTag = (offEv.pctGain >= 99.5) and "+upg" or string_format("+%.0f%%", offEv.pctGain)
                tags[#tags + 1] = "|cff66ccff[" .. pctTag .. " " .. tostring(offEv.roleLabel or "") .. "]|r"
            elseif multi.resists and multi.resists[1] then
                local rEv = multi.resists[1]
                local hex = sfui.highest and sfui.highest.GetSchoolColorHex and
                    sfui.highest.GetSchoolColorHex(rEv.schoolKey) or "66ccff"
                tags[#tags + 1] = string_format("|cff%s[+%d %s]|r", hex, rEv.resistVal or 0,
                    tostring(rEv.schoolKey or ""))
            end
            if #tags > 0 then
                pieces[#pieces + 1] = table_concat(tags, " ")
                if prim and prim.isUpgrade and not prim.isOffSpec then
                    borderHint = "upgrade"
                else
                    borderHint = "offspec"
                end
            end
        end
    else
        local upgEval = sfui.gear and sfui.gear.EvaluateItemUpgrade and
            sfui.gear.EvaluateItemUpgrade(link or itemID, nil, true)
        if upgEval and upgEval.isUpgrade then
            local pctTag = (upgEval.pctGain >= 99.5) and "+upgrade" or string_format("+%.0f%%", upgEval.pctGain)
            local clr = upgEval.isOffSpec and "|cff66ccff" or "|cff33ff88"
            pieces[#pieces + 1] = clr .. "[" .. pctTag .. "]|r"
            borderHint = "upgrade"
        end
    end

    if isWish and sfui.dungeonjournal.GetWishlistCharacters then
        local wishChars = sfui.dungeonjournal.GetWishlistCharacters(itemID)
        if wishChars and #wishChars > 0 then
            pieces[#pieces + 1] = "|cffcc44ff[" .. table_concat(wishChars, ", ") .. "]|r"
        end
    end

    if sfui.prices and sfui.prices.GetAHPrice and sfui.prices.FormatCompact then
        local isRecipeDrop = sfui.recipes and sfui.recipes.IsRecipe and sfui.recipes.IsRecipe(itemID)
        if isRecipeDrop or not sfui.prices.IsTradeable or sfui.prices.IsTradeable(itemID) then
            local ahPrice = sfui.prices.GetAHPrice(itemID)
            if ahPrice and ahPrice >= 100 then
                pieces[#pieces + 1] = "|cffffd100ah " .. sfui.prices.FormatCompact(ahPrice) .. "|r"
            end
        end
    end

    return table_concat(pieces, "  ·  "), borderHint
end
