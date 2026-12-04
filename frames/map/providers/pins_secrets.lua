local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/map/providers/pins_secrets.lua
--  WorldMap & Minimap Pin Provider: Secret Questlines
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local pins = sfui.pins
local R = sfui.rares
if not (pins and R and R.secrets) then return end

local _G = _G
local ipairs = _G.ipairs
local tostring = _G.tostring
local string_format = string.format

local COL_DONE     = { 0.45, 0.45, 0.50, 0.85 }
local COL_CURRENT  = { 0.96, 0.80, 0.25, 1.00 }
local COL_UPCOMING = { 0.40, 0.78, 0.96, 0.95 }
local COL_PLATE_BG = { 0.08, 0.08, 0.11, 0.92 }
local HALO_DARK    = { 0, 0, 0, 0.70 }
local HALO_CURRENT = { 0.96, 0.80, 0.25, 0.52 }

local function on_enter_secret_pin(pin, tip, data)
    if not (tip and data and data.chain and data.step) then return end
    local chain = data.chain
    local step = data.step
    local stepIdx = data.stepIdx
    local total = data.total
    local status = data.status

    tip:SetOwner(pin, "ANCHOR_RIGHT")
    tip:ClearLines()
    tip:AddLine(string_format("%s  ·  step %d/%d", chain.name, stepIdx, total), 1.00, 0.82, 0.00)

    local stepHeader = step.name or "step"
    if data.pinName and data.pinName ~= "" and data.pinName ~= step.name then
        stepHeader = stepHeader .. "  ·  " .. data.pinName
    end
    tip:AddLine(stepHeader, 0.20, 0.85, 1.00)
    tip:AddLine(" ")

    if status == "done" then
        tip:AddLine("|cff45e066[completed]|r")
    elseif status == "current" then
        tip:AddLine("|cffffd100[current step]|r")
    else
        tip:AddLine("|cff888888[upcoming]|r")
    end

    if step.text and step.text ~= "" then
        tip:AddLine(" ")
        tip:AddLine(step.text, 0.90, 0.90, 0.90, true)
    end
    if step.where and step.where ~= "" then
        tip:AddLine("|cffaaaaaa" .. "where: " .. step.where .. "|r", 0.75, 0.75, 0.80, true)
    end
    if stepIdx == total and chain.reward and chain.reward ~= "" then
        tip:AddLine(" ")
        tip:AddLine("|cff00ff00reward:|r " .. chain.reward, 0.20, 1.00, 0.40, true)
    end

    tip:AddLine(" ")
    tip:AddLine("|cff80c0ffclick: open in adventure guide · ctrl-right-click: mark step done/undone · shift-click: waypoint|r", 0.75, 0.75, 0.80, true)
    tip:Show()
end

local function on_click_secret_pin(pin, button, data)
    if not (data and data.chain) then return end
    if button == "RightButton" and _G.IsControlKeyDown and _G.IsControlKeyDown() then
        R.secrets.ToggleStepMark(data.chain.id, data.stepIdx)
    elseif button == "LeftButton" then
        if R.browser and R.browser.OpenTo then
            R.browser.OpenTo("secret", data.chain.id, data.stepIdx)
        end
    end
end

local buildMapID = nil
local buildOut = {}

local function build_secret_pins()
    local mapID = buildMapID
    local out = {}
    local hideDone = R.Get("hideCompletedSteps") ~= false
    local style = R.Get("pinStyle") or "plate"

    for _, chain in ipairs(R.secrets.GetChains()) do
        local _, total, _, statuses = R.secrets.GetProgress(chain)
        for i, step in ipairs(chain.steps or {}) do
            local status = statuses[i] or "upcoming"
            if not (hideDone and status == "done") then
                local visiblePins = R.secrets.GetVisiblePins(step)
                for pIdx, p in ipairs(visiblePins) do
                    if p[1] == mapID then
                        local ringCol, countColor, desaturated, vertexColor, size
                        if status == "done" then
                            ringCol     = COL_DONE
                            countColor  = { 0.50, 0.50, 0.50, 0.80 }
                            desaturated = true
                            vertexColor = { 0.60, 0.60, 0.60, 0.80 }
                            size        = 13
                        elseif status == "current" then
                            ringCol     = COL_CURRENT
                            countColor  = { 1.00, 0.90, 0.20, 1.00 }
                            desaturated = false
                            vertexColor = { 1, 1, 1, 1 }
                            size        = 18
                        else
                            ringCol     = COL_UPCOMING
                            countColor  = { 0.70, 0.85, 1.00, 1.00 }
                            desaturated = false
                            vertexColor = { 1, 1, 1, 1 }
                            size        = 15
                        end

                        local sPin = {
                            id          = string_format("secret_%s_%d_%d", chain.id, i, pIdx),
                            provider    = "secrets",
                            mapID       = mapID,
                            x           = p[2],
                            y           = p[3],
                            unmasked    = true,
                            shadow      = true,
                            minZoom     = (status == "current") and 1.0 or 2.8,
                            desaturated = desaturated,
                            countText   = tostring(i),
                            countColor  = countColor,
                            title       = string_format("%s: step %d", chain.name, i),
                            chain       = chain,
                            step        = step,
                            stepIdx     = i,
                            total       = total,
                            status      = status,
                            pinName     = p.name,
                            OnEnter     = on_enter_secret_pin,
                            OnClick     = on_click_secret_pin,
                        }

                        if style == "plate" then
                            sPin.size       = size
                            sPin.plateColor = COL_PLATE_BG
                            sPin.ringColor  = ringCol
                            sPin.icon       = chain.icon or "Interface\\Icons\\INV_Misc_Map02"
                            sPin.glyphInset = 3
                            sPin.glyphColor = vertexColor
                            sPin.haloColor  = (status == "current") and HALO_CURRENT or HALO_DARK
                            sPin.haloPad    = 4
                        elseif style == "dots" then
                            sPin.size       = (status == "current") and 12 or 9
                            sPin.plateColor = ringCol
                            sPin.ringColor  = { 0.06, 0.06, 0.08, 0.95 }
                            sPin.haloColor  = (status == "current") and HALO_CURRENT or HALO_DARK
                            sPin.haloPad    = (status == "current") and 5 or 3
                        else
                            sPin.size       = size
                            sPin.atlas      = "VignetteEvent"
                            sPin.icon       = chain.icon or "Interface\\Icons\\INV_Misc_Map02"
                            sPin.glyphColor = ringCol
                            sPin.haloColor  = (status == "current") and HALO_CURRENT or HALO_DARK
                            sPin.haloPad    = 4
                        end

                        out[#out + 1] = sPin
                    end
                end
            end
        end
    end

    buildOut = out
end

local function get_secret_pins(mapID)
    if not mapID then return nil end
    buildMapID = mapID
    buildOut = {}
    if sfui.events and sfui.events.SafeCall then
        sfui.events.SafeCall(build_secret_pins, "pins", "GetPins:secrets", "pins_secrets")
    else
        build_secret_pins()
    end
    return buildOut
end

pins.RegisterProvider("secrets", {
    priority    = 15,
    defaultSize = 20,
    enabled     = function()
        if sfui.IsModuleEnabled and not sfui.IsModuleEnabled("rares") then
            return false
        end
        return R.Get("showSecrets") ~= false
    end,
    GetPins     = get_secret_pins,
})

pins.RegisterTrackingCategory("secret questlines", {
    {
        text = "show secret questlines",
        get  = function() return R.Get("showSecrets") ~= false end,
        set  = function(v) R.Set("showSecrets", v) end,
    },
    {
        text = "hide completed steps",
        get  = function() return R.Get("hideCompletedSteps") ~= false end,
        set  = function(v) R.Set("hideCompletedSteps", v) end,
    },
})

local openMapSecretRegistered = false
local function ensure_openmap_secret_toggle()
    if openMapSecretRegistered then return end
    local api = _G.OpenMapAPI
    if type(api) ~= "table" or type(api.RegisterMenuToggle) ~= "function" then return end
    openMapSecretRegistered = true
    api.RegisterMenuToggle("sfui", {
        id      = "sfui_secrets",
        label   = "secret questlines",
        icon    = "Interface\\Icons\\INV_Misc_Map02",
        section = "sfui",
        tab     = "show",
        get     = function() return R.Get("showSecrets") ~= false end,
        set     = function(v) R.Set("showSecrets", v) end,
    })
end

ensure_openmap_secret_toggle()
if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_LOGIN", ensure_openmap_secret_toggle)
end
