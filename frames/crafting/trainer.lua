local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.crafting = sfui.crafting or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/crafting/trainer.lua
--  Profession Trainer Profit & Payback ROI Annotations (ClassTrainerFrame)
--
--  Instant O(1) lookup against sfui.recipes_camelot (zero spell brute-force).
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

local _G               = _G
local pairs            = _G.pairs
local ipairs           = _G.ipairs
local type             = _G.type
local tonumber         = _G.tonumber
local tostring         = _G.tostring
local math_ceil        = math.ceil
local math_min         = math.min
local string_format    = string.format

local common           = sfui.common or {}
local issecretvalue    = sfui.safety.issecretvalue

local C                = sfui.crafting
local E                = C.engine
local T                = {}
C.trainer              = T

local NAME_TO_SKILL_ID = {
    ["alchemy"]        = 171,
    ["blacksmithing"]  = 164,
    ["cooking"]        = 185,
    ["enchanting"]     = 333,
    ["engineering"]    = 202,
    ["first aid"]      = 129,
    ["leatherworking"] = 165,
    ["tailoring"]      = 197,
}

local byName           = nil -- [lowerName] = { { sid = n, skillID = n, output = n }, ... }
local byOutput         = nil -- [outputItemID] = sid

local function NormalizeServiceName(name)
    if type(name) ~= "string" then return nil end
    local s = name:lower()
    s = s:gsub("^formula:%s*", "")
        :gsub("^plans:%s*", "")
        :gsub("^pattern:%s*", "")
        :gsub("^recipe:%s*", "")
        :gsub("^schematic:%s*", "")
        :gsub("^design:%s*", "")
        :gsub("^manual:%s*", "")
    return s
end

local function BuildLookup()
    if byName then return end
    byName = {}
    byOutput = {}

    local db = sfui.recipes_camelot
    if not db or type(db._raw) ~= "table" then return end

    for sid, entry in pairs(db._raw) do
        local name = entry[1]
        local skillID = entry[2]
        local outputID = (entry[5] and entry[5] > 0) and entry[5] or nil
        if type(name) == "string" and name ~= "" then
            local key = name:lower()
            local list = byName[key]
            if not list then
                list = {}
                byName[key] = list
            end
            list[#list + 1] = {
                sid     = sid,
                skillID = skillID,
                output  = outputID,
            }
        end
        if outputID and not byOutput[outputID] then
            byOutput[outputID] = sid
        end
    end

    if type(db.outputs) == "table" then
        for outID, sid in pairs(db.outputs) do
            if type(sid) == "number" and not byOutput[outID] then
                byOutput[outID] = sid
            end
        end
    end
end

function T.ResolveServiceRecipe(serviceName, link, skillLine)
    BuildLookup()

    if type(link) == "string" and not issecretvalue(link) then
        local spellID = tonumber(link:match("spell:(%d+)") or link:match("enchant:(%d+)") or "")
        if spellID and spellID > 0 then
            local raw = sfui.recipes_camelot and sfui.recipes_camelot._raw
            if raw and raw[spellID] then
                return spellID
            end
            if _G.C_TradeSkillUI and type(_G.C_TradeSkillUI.GetRecipeSchematic) == "function" then
                local sch = _G.C_TradeSkillUI.GetRecipeSchematic(spellID, false)
                if type(sch) == "table" and ((sch.outputItemID and sch.outputItemID > 0) or #(sch.reagentSlotSchematics or {}) > 0) then
                    return spellID
                end
            end
        end
        local itemID = tonumber(link:match("item:(%d+)") or "")
        if itemID and byOutput[itemID] then
            return byOutput[itemID]
        end
    end

    if type(serviceName) == "string" and not issecretvalue(serviceName) and serviceName ~= "" then
        local norm = NormalizeServiceName(serviceName)
        local matches = byName[norm] or byName[serviceName:lower()]
        if matches and #matches > 0 then
            local wantSkillID = (type(skillLine) == "string" and not issecretvalue(skillLine)) and
            NAME_TO_SKILL_ID[skillLine:lower()] or nil
            if wantSkillID then
                for _, m in ipairs(matches) do
                    if m.skillID == wantSkillID then
                        return m.sid
                    end
                end
            end
            return matches[1].sid
        end
    end

    return nil
end

function T.ComputePaybackCrafts(net, trainCost)
    if type(net) ~= "number" or net <= 0 then return nil end
    if type(trainCost) ~= "number" or trainCost <= 0 then return 0 end
    return math_ceil(trainCost / net)
end

local function HookButtonTooltip(skillButton)
    if skillButton._sfuiCraftTooltipHooked then return end
    skillButton._sfuiCraftTooltipHooked = true

    skillButton:HookScript("OnEnter", function(btn)
        if not C.IsEnabled() or not C.GetSetting("showTrainer") then return end
        local recipeID = btn._sfuiCraftRecipeID
        if not recipeID then return end
        local eco = E and E.Get(recipeID)
        if not eco then return end

        local tt = _G.GameTooltip
        if not tt or not tt:IsShown() then return end

        tt:AddLine(" ")
        if eco.costComplete then
            tt:AddDoubleLine("craft cost:", C.FormatMoneyCompact(eco.cost), 0.75, 0.75, 0.8, 1, 1, 1)
        else
            tt:AddDoubleLine("craft cost:", "missing reagent price", 0.75, 0.75, 0.8, 1, 0.35, 0.35)
        end
        if eco.net ~= nil then
            local hex = (eco.net >= 0) and "40e070" or "ff5555"
            local mStr = eco.margin and (" (" .. C.FormatMargin(eco.margin) .. ")") or ""
            tt:AddDoubleLine("ah net:", string_format("|cff%s%s%s|r", hex, C.FormatMoneySigned(eco.net), mStr), 0.75,
                0.75, 0.8, 1, 1, 1)
        end
        if eco.vendorNet ~= nil then
            local vHex = (eco.vendorNet >= 0) and "40e070" or "888888"
            tt:AddDoubleLine("vendor net:", string_format("|cff%s%s|r", vHex, C.FormatMoneySigned(eco.vendorNet)), 0.75,
                0.75, 0.8, 1, 1, 1)
        end

        local net = E.PickNet(eco)
        local payback = T.ComputePaybackCrafts(net, btn._sfuiCraftTrainCost)
        if payback and payback > 0 then
            tt:AddLine(
            string_format("|cff80c0ffpays back training cost in %d %s|r", payback, (payback == 1) and "craft" or "crafts"),
                0.5, 0.8, 1)
        end
        if eco.isOutlier and eco.outlierNote then
            tt:AddLine("|cffffaa33! price outlier: " .. eco.outlierNote .. "|r", 1, 0.7, 0.25)
        end
        tt:Show()
    end)
end

local function EnsureTag(skillButton)
    if skillButton.sfuiCraftTag then return skillButton.sfuiCraftTag end
    local tag = skillButton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tag:SetJustifyH("RIGHT")
    if tag.SetWordWrap then tag:SetWordWrap(false) end
    skillButton.sfuiCraftTag = tag
    return tag
end

function T.UpdateServiceButton(skillButton, elementData)
    if not skillButton then return end
    local tag = EnsureTag(skillButton)

    if not C.IsEnabled() or not C.GetSetting("showTrainer") then
        skillButton._sfuiCraftRecipeID = nil
        skillButton._sfuiCraftTrainCost = nil
        tag:Hide()
        return
    end

    if _G.IsTradeskillTrainer and not _G.IsTradeskillTrainer() then
        skillButton._sfuiCraftRecipeID = nil
        skillButton._sfuiCraftTrainCost = nil
        tag:Hide()
        return
    end

    local data = elementData and (elementData.data or elementData)
    local skillIndex = (type(data) == "table" and data.skillIndex) or skillButton.skillIndex or skillButton:GetID()
    if type(skillIndex) ~= "number" or issecretvalue(skillIndex) or skillIndex <= 0 then
        skillButton._sfuiCraftRecipeID = nil
        tag:Hide()
        return
    end

    local serviceName = _G.GetTrainerServiceInfo and _G.GetTrainerServiceInfo(skillIndex)
    local link = _G.GetTrainerServiceItemLink and _G.GetTrainerServiceItemLink(skillIndex)
    local skillLine = _G.GetTrainerServiceSkillLine and _G.GetTrainerServiceSkillLine(skillIndex)
    local trainCost = _G.GetTrainerServiceCost and _G.GetTrainerServiceCost(skillIndex)
    if issecretvalue(trainCost) or type(trainCost) ~= "number" then trainCost = nil end

    local recipeID = T.ResolveServiceRecipe(serviceName, link, skillLine)
    if not recipeID then
        skillButton._sfuiCraftRecipeID = nil
        skillButton._sfuiCraftTrainCost = nil
        tag:Hide()
        return
    end

    local eco = E and E.Get(recipeID)
    local net, margin
    if E then
        net, margin = E.PickNet(eco)
    end
    if eco and not eco.outputItemID and net == nil then
        skillButton._sfuiCraftRecipeID = nil
        tag:Hide()
        return
    end

    skillButton._sfuiCraftRecipeID = recipeID
    skillButton._sfuiCraftTrainCost = trainCost
    HookButtonTooltip(skillButton)

    local mode = C.GetSetting("tagMode") or "profit"
    tag:SetText(C.FormatProfitTag(net, margin, eco and eco.isOutlier, mode))
    tag:ClearAllPoints()

    local rightReserved = 8
    if skillButton.money and skillButton.money:IsShown() then
        tag:SetPoint("RIGHT", skillButton.money, "LEFT", -6, 0)
        rightReserved = (skillButton.money:GetWidth() or 60) + 14
    else
        tag:SetPoint("RIGHT", skillButton, "RIGHT", -8, 0)
    end
    tag:Show()

    if skillButton.name and skillButton:GetWidth() and skillButton:GetWidth() > 100 then
        local tagW = tag:GetStringWidth() or 48
        local avail = skillButton:GetWidth() - 56 - tagW - rightReserved
        if avail < 60 then avail = 60 end
        local curW = skillButton.name:GetStringWidth() or avail
        skillButton.name:SetWidth(math_min(curW, avail))
    end
end

function T.RefreshAll()
    local tf = _G.ClassTrainerFrame
    if not tf or not tf:IsShown() or not tf.ScrollBox then return end
    if type(tf.ScrollBox.ForEachFrame) == "function" then
        tf.ScrollBox:ForEachFrame(function(frame, elementData)
            if frame and frame.name then
                T.UpdateServiceButton(frame, elementData)
            end
        end)
    end
end

function T.Setup()
    if T.ready then return end
    local tf = _G.ClassTrainerFrame
    if not tf or not tf.ScrollBox then return end
    T.ready = true

    local sbMixin = _G.ScrollBoxListMixin
    local initEvent = sbMixin and sbMixin.Event and sbMixin.Event.OnInitializedFrame
    if initEvent and type(tf.ScrollBox.RegisterCallback) == "function" then
        tf.ScrollBox:RegisterCallback(initEvent, function(_, frame, elementData)
            if frame and frame.name then
                T.UpdateServiceButton(frame, elementData)
            end
        end, T)
    elseif type(_G.ClassTrainerFrame_InitServiceButton) == "function" and type(_G.hooksecurefunc) == "function" then
        _G.hooksecurefunc("ClassTrainerFrame_InitServiceButton", function(skillButton, elementData)
            T.UpdateServiceButton(skillButton, elementData)
        end)
    end

    T.RefreshAll()
end

if sfui.events then
    if sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("ADDON_LOADED", function(_, loadedAddon)
            if loadedAddon == "Blizzard_TrainerUI" then
                T.Setup()
            end
        end)
        sfui.events.RegisterEvent("PLAYER_LOGIN", T.Setup)
        sfui.events.RegisterEvent("TRAINER_SHOW", function()
            T.Setup()
            T.RefreshAll()
        end)
    end
    if sfui.events.RegisterMessage then
        sfui.events.RegisterMessage("SFUI_CRAFTING_PRICES_UPDATED", T.RefreshAll)
        sfui.events.RegisterMessage("SFUI_CRAFTING_ITEMS_CACHED", T.RefreshAll)
        sfui.events.RegisterMessage("SFUI_CRAFTING_SETTINGS_CHANGED", T.RefreshAll)
    end
end
