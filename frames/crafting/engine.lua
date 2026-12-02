local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.crafting = sfui.crafting or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/crafting/engine.lua
--  Recipe Economics, Break-Even & Cross-Alt Sub-Craft Arbitrage Engine
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

local _G             = _G
local pairs          = _G.pairs
local ipairs         = _G.ipairs
local type           = _G.type
local tonumber       = _G.tonumber
local tostring       = _G.tostring
local select         = _G.select
local wipe           = sfui.safety.wipe
local table_sort     = table.sort
local math_max       = math.max
local string_format  = string.format

local common         = sfui.common or {}
local issecretvalue  = sfui.safety.issecretvalue

local C              = sfui.crafting
local P              = C.prices
local E              = {}
C.engine             = E

local MAX_DEPTH      = 3

local ecoCache       = {} -- [recipeID] = eco (computed at depth 0)
local subEcoCache    = {} -- [depth][recipeID] = eco (for depth > 0 sub-crafts)
local computing      = {} -- [recipeID] = true cycle guard
local craftIndex     = nil -- [outputItemID] = { { recipeID, isMe, crafterName, crafterClass, guid }, ... }
local rosterCache    = nil -- array of learned roster recipe entries for radar
local craftsDebounce = false

function E.InvalidateCache()
    wipe(ecoCache)
    for _, tbl in pairs(subEcoCache) do
        wipe(tbl)
    end
end

function E.InvalidateCrafts()
    craftIndex = nil
    rosterCache = nil
    E.InvalidateCache()
end

local function EvictVendorPending()
    for id, eco in pairs(ecoCache) do
        if eco and eco.vendorPending then
            ecoCache[id] = nil
        end
    end
    for _, depthMap in pairs(subEcoCache) do
        for id, eco in pairs(depthMap) do
            if eco and eco.vendorPending then
                depthMap[id] = nil
            end
        end
    end
end

local function InvalidateCraftsDebounced()
    if not craftIndex and not rosterCache then return end
    if craftsDebounce then return end
    craftsDebounce = true
    local function Run()
        craftsDebounce = false
        E.InvalidateCrafts()
    end
    if _G.C_Timer and _G.C_Timer.After then
        _G.C_Timer.After(0.2, Run)
    else
        Run()
    end
end

-- ── Schematic Resolution (Live C_TradeSkillUI -> Offline recipes_camelot) ────

local function GetLiveSchematic(recipeID)
    local ts = _G.C_TradeSkillUI
    local hasNoCost = ts and type(ts.HasNoReagentCost) == "function" and ts.HasNoReagentCost(recipeID) == true
    local live = nil
    if ts and type(ts.GetRecipeSchematic) == "function" then
        local sch = ts.GetRecipeSchematic(recipeID, false)
        if type(sch) == "table" and not issecretvalue(sch) then
            local schSlots = sch.reagentSlotSchematics
            local outID = sch.outputItemID
            if (type(schSlots) == "table" and #schSlots > 0) or (type(outID) == "number" and outID > 0) then
                live = sch
            end
        end
    end
    return live, hasNoCost, ts
end

--- Resolves a recipe's output item, yield quantity, and basic required reagents.
--- @param recipeID number
--- @return table|nil layout { outputItemID, quantity, noReagentCost, slots = { { qty, items = { id, ... } }, ... } }
function E.GetRecipeLayout(recipeID)
    recipeID = tonumber(recipeID)
    if not recipeID then return nil end

    local liveSchematic, hasNoCost, ts = GetLiveSchematic(recipeID)
    if liveSchematic then
        local basic = C.BasicReagentType()
        local slots = {}
        for _, slot in ipairs(liveSchematic.reagentSlotSchematics or {}) do
            if slot.reagentType == basic and slot.required ~= false then
                local items = {}
                for _, r in ipairs(slot.reagents or {}) do
                    if type(r.itemID) == "number" and r.itemID > 0 then
                        items[#items + 1] = r.itemID
                    end
                end
                if #items > 0 then
                    slots[#slots + 1] = {
                        qty   = (type(slot.quantityRequired) == "number" and slot.quantityRequired > 0) and
                        slot.quantityRequired or 1,
                        items = items,
                    }
                end
            end
        end

        local outID = (type(liveSchematic.outputItemID) == "number" and liveSchematic.outputItemID > 0) and
        liveSchematic.outputItemID or nil
        if not outID and type(ts.GetRecipeItemLink) == "function" then
            outID = P.ItemIDFromLink(ts.GetRecipeItemLink(recipeID))
        end

        local qMin = (type(liveSchematic.quantityMin) == "number" and liveSchematic.quantityMin > 0) and
        liveSchematic.quantityMin or 1
        local qMax = (type(liveSchematic.quantityMax) == "number" and liveSchematic.quantityMax >= qMin) and
        liveSchematic.quantityMax or qMin
        local qty = (qMin + qMax) / 2

        if outID or #slots > 0 or hasNoCost then
            return {
                outputItemID  = outID,
                quantity      = (qty > 0) and qty or 1,
                noReagentCost = hasNoCost,
                slots         = slots,
            }
        end
    end

    -- Offline fallback: sfui.recipes_camelot
    local db = sfui.recipes_camelot
    local rec = db and db.recipes and db.recipes[recipeID]
    if type(rec) ~= "table" then
        return nil
    end

    local slots = {}
    if type(rec.reagents) == "table" then
        local matIDs = {}
        for matID in pairs(rec.reagents) do
            matIDs[#matIDs + 1] = matID
        end
        table_sort(matIDs)
        for i = 1, #matIDs do
            local matID = matIDs[i]
            local count = tonumber(rec.reagents[matID]) or 1
            if count > 0 then
                slots[#slots + 1] = {
                    qty   = count,
                    items = { matID },
                }
            end
        end
    end

    local qty = tonumber(rec.qty or rec.quantity) or 1
    if type(rec.quantityMin) == "number" and rec.quantityMin > 0 then
        local qMax = (type(rec.quantityMax) == "number" and rec.quantityMax >= rec.quantityMin) and rec.quantityMax or
        rec.quantityMin
        qty = (rec.quantityMin + qMax) / 2
    end

    return {
        outputItemID  = (type(rec.output) == "number" and rec.output > 0) and rec.output or nil,
        quantity      = (qty > 0) and qty or 1,
        noReagentCost = hasNoCost,
        slots         = slots,
        skillID       = rec.skillID,
        name          = rec.name,
    }
end

-- ── Cross-Alt Craftable Index ────────────────────────────────────────────────

local function BuildAltRoster()
    local holders = {}
    local alts = SfuiDB and SfuiDB.alts
    if type(alts) ~= "table" then return holders end

    local myGUID = _G.UnitGUID and _G.UnitGUID("player")
    if issecretvalue(myGUID) then myGUID = nil end

    local myRealm = (_G.GetNormalizedRealmName and _G.GetNormalizedRealmName())
        or (_G.GetRealmName and _G.GetRealmName())
        or ""
    if issecretvalue(myRealm) then myRealm = "" end

    local isSameRuleset = sfui.alts and sfui.alts.IsSameRuleset
    for guid, alt in pairs(alts) do
        if type(alt) == "table" and not alt.isHidden then
            local same = (guid == myGUID) or (not isSameRuleset) or isSameRuleset(alt, guid)
            if same and type(alt.professions) == "table" and next(alt.professions) ~= nil then
                holders[#holders + 1] = {
                    guid  = guid,
                    alt   = alt,
                    realm = alt.realm or myRealm,
                    name  = (alt.name and alt.name:lower()) or "alt",
                    class = alt.class,
                    isMe  = (guid == myGUID),
                }
            end
        end
    end

    -- Fallback: ensure active character is present even before alts DB flush
    if myGUID then
        local foundMe = false
        for i = 1, #holders do
            if holders[i].guid == myGUID then
                foundMe = true
                break
            end
        end
        if not foundMe then
            local myName = _G.UnitName and _G.UnitName("player")
            local myClass = _G.UnitClass and select(2, _G.UnitClass("player"))
            holders[#holders + 1] = {
                guid  = myGUID,
                alt   = { professions = {} },
                realm = myRealm,
                name  = (myName and not issecretvalue(myName)) and myName:lower() or "player",
                class = myClass,
                isMe  = true,
            }
        end
    end

    table_sort(holders, function(a, b)
        if a.isMe ~= b.isMe then return a.isMe end
        return (a.name or "") < (b.name or "")
    end)
    return holders
end

local function HolderKnowsRecipe(holder, spellID, recipeItemID, minSkill, skillID)
    local isMe = holder.isMe
    if isMe then
        local B = sfui.recipes and sfui.recipes.browser
        if B and type(B.IsRecipeLearned) == "function" then
            if B.IsRecipeLearned(spellID) then return true end
        elseif _G.C_Spell and type(_G.C_Spell.IsSpellKnown) == "function" then
            if _G.C_Spell.IsSpellKnown(spellID) then return true end
        elseif type(_G.IsSpellKnown) == "function" then
            if _G.IsSpellKnown(spellID) then return true end
        end
    end

    -- Check SfuiDB.recipes[id][realm][guid]
    local rdb = SfuiDB and SfuiDB.recipes
    if type(rdb) == "table" then
        local sMap = rdb[spellID]
        if type(sMap) == "table" then
            local rMap = sMap[holder.realm]
            if type(rMap) == "table" and rMap[holder.guid] then
                return true
            end
            for _, gMap in pairs(sMap) do
                if type(gMap) == "table" and gMap[holder.guid] then
                    return true
                end
            end
        end
        if recipeItemID then
            local iMap = rdb[recipeItemID]
            if type(iMap) == "table" then
                for _, gMap in pairs(iMap) do
                    if type(gMap) == "table" and gMap[holder.guid] then
                        return true
                    end
                end
            end
        end
    end

    -- Starter recipes (minSkill <= 0) belong to everyone who holds the profession
    if minSkill <= 0 and skillID then
        local checkAlt = sfui.recipes and sfui.recipes.CheckAltEligibility
        if checkAlt and holder.alt then
            local hasProf = checkAlt(holder.alt, nil, nil, nil, skillID)
            if hasProf then return true end
        end
    end

    return false
end

local function CompareCraftEntries(a, b)
    if a.isMe ~= b.isMe then return a.isMe end
    return (a.crafterName or "") < (b.crafterName or "")
end

local function BuildCraftIndex()
    craftIndex = {}
    rosterCache = {}

    local holders = BuildAltRoster()
    local db = sfui.recipes_camelot
    if not db or type(db._raw) ~= "table" or #holders == 0 then
        return
    end

    local B = sfui.recipes and sfui.recipes.browser
    local raw = db._raw

    -- Hoist active character professions set once before iterating by_skill
    local playerSkillSet = {}
    if B and type(B.GetPlayerProfessionsList) == "function" then
        for _, p in ipairs(B.GetPlayerProfessionsList()) do
            if p.skillID then playerSkillSet[p.skillID] = true end
        end
    end

    -- Build skill filter so we only inspect professions present on at least one alt in holders
    local activeSkills = {}
    local checkAlt = sfui.recipes and sfui.recipes.CheckAltEligibility
    local bySkill = db.by_skill
    if type(bySkill) == "table" and checkAlt then
        for skillID in pairs(bySkill) do
            if playerSkillSet[skillID] then
                activeSkills[skillID] = true
            else
                for _, h in ipairs(holders) do
                    if h.alt and checkAlt(h.alt, nil, nil, nil, skillID) then
                        activeSkills[skillID] = true
                        break
                    end
                end
            end
        end
    end

    for sid, entry in pairs(raw) do
        local skillID = entry[2]
        if next(activeSkills) == nil or activeSkills[skillID] then
            local minSkill = (entry[3] and entry[3] >= 0) and entry[3] or 0
            local outputID = (entry[5] and entry[5] > 0) and entry[5] or nil
            local recipeItemID = (entry[6] and entry[6] > 0) and entry[6] or nil

            local crafters = nil
            local hasMe = false
            for _, h in ipairs(holders) do
                if HolderKnowsRecipe(h, sid, recipeItemID, minSkill, skillID) then
                    if not crafters then crafters = {} end
                    crafters[#crafters + 1] = {
                        guid         = h.guid,
                        crafterName  = h.name,
                        crafterClass = h.class,
                        isMe         = h.isMe,
                    }
                    if h.isMe then hasMe = true end
                end
            end

            if crafters and #crafters > 0 then
                table_sort(crafters, CompareCraftEntries)

                rosterCache[#rosterCache + 1] = {
                    recipeID     = sid,
                    skillID      = skillID,
                    name         = entry[1] or ("#" .. sid),
                    outputItemID = outputID,
                    recipeItemID = recipeItemID,
                    crafters     = crafters,
                    hasMe        = hasMe,
                }

                if outputID then
                    local list = craftIndex[outputID]
                    if not list then
                        list = {}
                        craftIndex[outputID] = list
                    end
                    for i = 1, #crafters do
                        local c = crafters[i]
                        list[#list + 1] = {
                            recipeID     = sid,
                            guid         = c.guid,
                            crafterName  = c.crafterName,
                            crafterClass = c.crafterClass,
                            isMe         = c.isMe,
                        }
                    end
                end
            end
        end
    end

    -- Sort outputIndex lists so player's own crafts come before alts
    for _, list in pairs(craftIndex) do
        table_sort(list, CompareCraftEntries)
    end
end

function E.GetCraftEntries(outputItemID)
    if not outputItemID then return nil end
    if not craftIndex then BuildCraftIndex() end
    return craftIndex[outputItemID]
end

function E.GetCraftableRecipesForRoster()
    if not rosterCache then BuildCraftIndex() end
    return rosterCache
end

-- ── Reagent Cost & Recursive Sub-Craft Arbitrage ─────────────────────────────

function E.GetReagentCost(itemID, depth)
    if not itemID then return nil end
    depth = depth or 0

    local buyUnit, buyKind, buySource, buyAge, buyOutlier, buyNote = P.GetReagentBuyPrice(itemID)

    local settings = C.GetSettings()
    if settings.craftIntermediates ~= false and depth < MAX_DEPTH then
        local entries = E.GetCraftEntries(itemID)
        if entries then
            local nEntries = #entries
            local allowCrossAlt = (settings.crossAltCraft ~= false)
            local bestUnit, bestRecipe, bestCrafter = nil, nil, nil

            if nEntries == 1 then
                local entry = entries[1]
                if (entry.isMe or allowCrossAlt) and not computing[entry.recipeID] then
                    local sub = E.Get(entry.recipeID, depth + 1)
                    if sub and sub.costComplete and (sub.quantity or 0) > 0 then
                        bestUnit = sub.cost / sub.quantity
                        bestRecipe = entry.recipeID
                        bestCrafter = entry.isMe and "self" or entry.crafterName
                    end
                end
            elseif nEntries > 1 then
                local seenRecipe = {}
                for i = 1, nEntries do
                    local entry = entries[i]
                    if (entry.isMe or allowCrossAlt) and not seenRecipe[entry.recipeID] then
                        seenRecipe[entry.recipeID] = true
                        if not computing[entry.recipeID] then
                            local sub = E.Get(entry.recipeID, depth + 1)
                            if sub and sub.costComplete and (sub.quantity or 0) > 0 then
                                local craftUnit = sub.cost / sub.quantity
                                if not bestUnit or craftUnit < bestUnit then
                                    bestUnit = craftUnit
                                    bestRecipe = entry.recipeID
                                    bestCrafter = entry.isMe and "self" or entry.crafterName
                                end
                            end
                        end
                    end
                end
            end

            if bestUnit and (not buyUnit or bestUnit < buyUnit) then
                return bestUnit, "craft", "craft", nil, false, nil, bestRecipe, bestCrafter, buyUnit
            end
        end
    end

    if buyUnit then
        return buyUnit, buyKind, buySource, buyAge, buyOutlier, buyNote, nil, nil, nil
    end
    return nil
end

-- ── Recipe Economics Computation ─────────────────────────────────────────────

local function AppendReagentLine(eco, qty, bestID, bestUnit, bestKind, bestSource, bestAge, bestOutlier, bestNote,
                                 bestSubRecipe, bestCrafter, bestBuy)
    local rEntry = {
        itemID        = bestID,
        qty           = qty,
        unit          = bestUnit,
        kind          = bestKind,
        source        = bestSource,
        age           = bestAge,
        isOutlier     = bestOutlier and true or false,
        outlierNote   = bestNote,
        total         = bestUnit and (bestUnit * qty) or nil,
        craftRecipeID = bestSubRecipe,
        crafterName   = bestCrafter,
        buyUnit       = bestBuy,
    }
    eco.reagents[#eco.reagents + 1] = rEntry

    if bestUnit then
        eco.cost = eco.cost + bestUnit * qty
        if bestKind == "craft" then
            eco.craftedCount = eco.craftedCount + 1
        end
        if bestOutlier then
            eco.isOutlier = true
            eco.outlierNote = eco.outlierNote or bestNote
        end
    else
        eco.costComplete = false
        eco.missing = eco.missing + 1
    end

    if bestID then
        local rawAH = P.GetAHPrice(bestID)
        if rawAH then
            eco.rawMatsAH = eco.rawMatsAH + (rawAH * qty)
        else
            eco.rawMatsValid = false
        end
    else
        eco.rawMatsValid = false
    end
end

local function CompareReagentEntries(a, b)
    return (a.itemID or 0) < (b.itemID or 0)
end

local function ComputeInternal(recipeID, depth)
    local eco = {
        recipeID     = recipeID,
        reagents     = {},
        cost         = 0,
        costComplete = true,
        missing      = 0,
        quantity     = 1,
        craftedCount = 0,
        rawMatsAH    = 0,
        rawMatsValid = true,
        isOutlier    = false,
    }

    local liveSchematic, hasNoCost, ts = GetLiveSchematic(recipeID)
    local ahCut = C.GetAHCut()

    if liveSchematic then
        local outID = (type(liveSchematic.outputItemID) == "number" and liveSchematic.outputItemID > 0) and
        liveSchematic.outputItemID or nil
        if not outID and type(ts.GetRecipeItemLink) == "function" then
            outID = P.ItemIDFromLink(ts.GetRecipeItemLink(recipeID))
        end
        local qMin        = (type(liveSchematic.quantityMin) == "number" and liveSchematic.quantityMin > 0) and
        liveSchematic.quantityMin or 1
        local qMax        = (type(liveSchematic.quantityMax) == "number" and liveSchematic.quantityMax >= qMin) and
        liveSchematic.quantityMax or qMin
        local qAvg        = (qMin + qMax) / 2
        eco.outputItemID  = outID
        eco.quantity      = (qAvg > 0) and qAvg or 1
        eco.noReagentCost = hasNoCost

        if not hasNoCost then
            local basic = C.BasicReagentType()
            for _, slot in ipairs(liveSchematic.reagentSlotSchematics or {}) do
                if slot.reagentType == basic and slot.required ~= false then
                    local qty = (type(slot.quantityRequired) == "number" and slot.quantityRequired > 0) and
                    slot.quantityRequired or 1
                    local firstID = nil
                    local bestUnit, bestKind, bestSource, bestAge, bestOutlier, bestNote, bestSubRecipe, bestCrafter, bestBuy, bestID
                    for _, reagent in ipairs(slot.reagents or {}) do
                        if type(reagent.itemID) == "number" and reagent.itemID > 0 then
                            firstID = firstID or reagent.itemID
                            local u, k, s, a, o, n, sr, cr, bu = E.GetReagentCost(reagent.itemID, depth)
                            if u and (not bestUnit or u < bestUnit) then
                                bestUnit, bestKind, bestSource, bestAge, bestOutlier, bestNote, bestSubRecipe, bestCrafter, bestBuy, bestID =
                                    u, k, s, a, o, n, sr, cr, bu, reagent.itemID
                            end
                        end
                    end
                    if firstID then
                        AppendReagentLine(eco, qty, bestID or firstID, bestUnit, bestKind, bestSource, bestAge,
                            bestOutlier, bestNote, bestSubRecipe, bestCrafter, bestBuy)
                    end
                end
            end
        end
    else
        -- Direct offline path: zero wrapper tables
        local db = sfui.recipes_camelot
        local rec = db and db.recipes and db.recipes[recipeID]
        if type(rec) ~= "table" then
            eco.costComplete = false
            eco.rawMatsValid = false
            eco.error = "no schematic"
            return eco
        end

        eco.outputItemID  = (type(rec.output) == "number" and rec.output > 0) and rec.output or nil
        eco.noReagentCost = hasNoCost

        local qAvg        = tonumber(rec.qty or rec.quantity) or 1
        if type(rec.quantityMin) == "number" and rec.quantityMin > 0 then
            local qMax = (type(rec.quantityMax) == "number" and rec.quantityMax >= rec.quantityMin) and rec.quantityMax or
            rec.quantityMin
            qAvg = (rec.quantityMin + qMax) / 2
        end
        eco.quantity = (qAvg > 0) and qAvg or 1

        if not hasNoCost and type(rec.reagents) == "table" then
            for matID, rawCount in pairs(rec.reagents) do
                local count = tonumber(rawCount) or 1
                if count > 0 then
                    local u, k, s, a, o, n, sr, cr, bu = E.GetReagentCost(matID, depth)
                    AppendReagentLine(eco, count, matID, u, k, s, a, o, n, sr, cr, bu)
                end
            end
            if #eco.reagents > 1 then
                table_sort(eco.reagents, CompareReagentEntries)
            end
        end
    end

    if #eco.reagents == 0 and not eco.noReagentCost then
        eco.costComplete = false
    end

    if eco.outputItemID then
        local saleUnit, saleSource, saleAge, saleOutlier, saleNote = P.GetAHPrice(eco.outputItemID)
        eco.saleUnit                                               = saleUnit
        eco.source                                                 = saleSource
        eco.age                                                    = saleAge
        if saleOutlier then
            eco.isOutlier = true
            eco.outlierNote = saleNote or eco.outlierNote
        end
        if saleUnit then
            eco.sale = saleUnit * eco.quantity
            eco.cut  = eco.sale * ahCut
        end

        eco.soldPerDay = P.GetSoldPerDay(eco.outputItemID)

        if eco.sale and eco.costComplete then
            eco.net = (eco.sale - eco.cut) - eco.cost
            if eco.cost > 0 then
                eco.margin = eco.net / eco.cost
            end
        end

        -- Vendor sell price
        local sellUnit, sellState = P.GetVendorSellPrice(eco.outputItemID)
        eco.vendorPending = (sellState == "pending") or nil
        if sellUnit then
            eco.vendorUnit = sellUnit
            eco.vendorSale = sellUnit * eco.quantity
            if eco.costComplete then
                eco.vendorNet = eco.vendorSale - eco.cost
                if eco.cost > 0 then
                    eco.vendorMargin = eco.vendorNet / eco.cost
                end
            end
        end
    end

    -- Per-reagent break-even price ceiling (max unit price before AH craft turns negative)
    if eco.net and #eco.reagents > 0 then
        for _, rEntry in ipairs(eco.reagents) do
            if rEntry.unit and rEntry.qty > 0 then
                local be = rEntry.unit + (eco.net / rEntry.qty)
                if be > 0 then
                    rEntry.breakEven = be
                end
            end
        end
    end

    -- Sell raw check: compares net AH sale of crafted output against net AH resale of raw mats
    if eco.rawMatsValid and eco.rawMatsAH > 0 and eco.sale then
        eco.rawMatsAHValue = eco.rawMatsAH * (1 - ahCut)
        local outputNetSale = eco.sale - (eco.cut or 0)
        if eco.rawMatsAHValue > outputNetSale then
            eco.sellRawBetter = true
        end
    end

    return eco
end

function E.Get(recipeID, depth)
    recipeID = tonumber(recipeID)
    if not recipeID then return nil end
    depth = depth or 0

    if depth == 0 then
        local cached = ecoCache[recipeID]
        if cached then return cached end
    else
        local depthMap = subEcoCache[depth]
        if depthMap and depthMap[recipeID] then
            return depthMap[recipeID]
        end
    end

    if computing[recipeID] then
        return { recipeID = recipeID, reagents = {}, cost = 0, costComplete = false, missing = 0, quantity = 1, cycle = true }
    end

    computing[recipeID] = true
    local eco = ComputeInternal(recipeID, depth)
    computing[recipeID] = nil

    if depth == 0 then
        ecoCache[recipeID] = eco
    else
        local depthMap = subEcoCache[depth]
        if not depthMap then
            depthMap = {}
            subEcoCache[depth] = depthMap
        end
        depthMap[recipeID] = eco
    end
    return eco
end

function E.PickNet(eco, basis)
    if not eco then return nil, nil, nil end
    basis = basis or C.GetSetting("netBasis") or "ah"
    if basis == "vendor" then
        if eco.vendorNet ~= nil then
            return eco.vendorNet, eco.vendorMargin, "vendor"
        end
        return nil, nil, "vendor"
    end
    if eco.net ~= nil then
        return eco.net, eco.margin, "ah"
    end
    return nil, nil, "ah"
end

function E.GetBestCraftForReagent(itemID)
    if not itemID or not (sfui.recipes and sfui.recipes.GetRecipesUsingReagent) then
        return nil
    end
    local sids = sfui.recipes.GetRecipesUsingReagent(itemID)
    if type(sids) ~= "table" or #sids == 0 then return nil end

    local recipesDB = sfui.recipes_camelot and sfui.recipes_camelot.recipes
    local best = nil
    for _, sid in ipairs(sids) do
        local eco = E.Get(sid)
        local net, margin = E.PickNet(eco)
        if type(net) == "number" and (not best or net > best.net) then
            local rec = recipesDB and recipesDB[sid]
            local qty = (rec and rec.reagents and rec.reagents[itemID]) or 1
            best = {
                recipeID  = sid,
                name      = (rec and rec.name and rec.name:lower()) or ("recipe #" .. sid),
                net       = net,
                margin    = margin,
                qty       = qty,
                isOutlier = eco and eco.isOutlier or false,
            }
        end
    end
    return best
end

-- ── Cache Invalidation Hooks ─────────────────────────────────────────────────

if sfui.events then
    if sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("NEW_RECIPE_LEARNED", E.InvalidateCrafts)
        sfui.events.RegisterEvent("TRADE_SKILL_LIST_UPDATE", InvalidateCraftsDebounced)
        sfui.events.RegisterEvent("SKILL_LINES_CHANGED", E.InvalidateCrafts)
        sfui.events.RegisterEvent("PLAYER_LOGIN", E.InvalidateCrafts)
    end
    if sfui.events.RegisterMessage then
        sfui.events.RegisterMessage("SFUI_CRAFTING_PRICES_UPDATED", E.InvalidateCache)
        sfui.events.RegisterMessage("SFUI_CRAFTING_SETTINGS_CHANGED", E.InvalidateCache)
        sfui.events.RegisterMessage("SFUI_CRAFTING_ITEMS_CACHED", EvictVendorPending)
        sfui.events.RegisterMessage("SFUI_ALT_SYNCED", E.InvalidateCrafts)
        sfui.events.RegisterMessage("SFUI_RECIPE_KNOWN_UPDATED", E.InvalidateCrafts)
        sfui.events.RegisterMessage("SFUI_RECIPE_BATCH_UPDATED", E.InvalidateCrafts)
    end
end

-- ── Diagnostics Helper ────────────────────────────────────────────────────────
local _craftingDebug = {}
function C.GetDebugInfo()
    local cachedRecipes = 0
    for _ in pairs(ecoCache) do cachedRecipes = cachedRecipes + 1 end
    local rosterCount          = (type(rosterCache) == "table") and #rosterCache or 0
    _craftingDebug.enabled     = true
    _craftingDebug.priceSource = (P and P.GetSourceSummary) and P.GetSourceSummary() or "none"
    _craftingDebug.hasPrice    = (P and P.HasAnyPriceSource) and P.HasAnyPriceSource() or false
    _craftingDebug.cachedEco   = cachedRecipes
    _craftingDebug.rosterCount = rosterCount
    _craftingDebug.radarShown  = (C.radar and C.radar.IsShown) and C.radar.IsShown() or false
    _craftingDebug.radarScan   = (C.radar and C.radar.IsScanning) and C.radar.IsScanning() or false
    return _craftingDebug
end

sfui.crafting_debug_info = C.GetDebugInfo
