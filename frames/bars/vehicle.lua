local addonName, addon = ...
sfui = sfui or {}
sfui.vehicle = sfui.vehicle or {}

-- ============================================================================
-- SFUI Vehicle Bar
--
-- Displays up to 6 action buttons, health bar, power bar, and cast bar for the
-- current vehicle/override/possess bar, positioned cleanly relative to UIParent
-- using the player health & power bar coordinates.
--
-- DESIGN PRINCIPLES (combat / M+ safe & zero-allocation):
--   * Visibility driven ONLY via RegisterStateDriver — no Lua Hide/Show from
--     event callbacks (prevents ADDON_ACTION_BLOCKED on protected frames).
--   * Zero-allocation 20Hz OnUpdate ticker: uses stored button references,
--     state transition caches, and dirty checking.
--   * Secure attributes set out-of-combat / deferred via pendingUpdate.
--   * No EnableMouse() or Show()/Hide() calls on any Blizzard protected frame.
-- ============================================================================

local common = sfui.common
local g      = sfui.config
local GameTooltip = sfui.common.get_tooltip()
-- ─── Upvalue Localization ───────────────────────────────────────────────────
local CreateFrame         = _G.CreateFrame
local UIParent            = _G.UIParent
local InCombatLockdown    = _G.InCombatLockdown
local RegisterStateDriver = _G.RegisterStateDriver
local GetTime             = _G.GetTime
local math_min            = _G.math.min
local math_max            = _G.math.max
local math_floor          = _G.math.floor
local string_format       = _G.string.format
local issecretvalue = sfui.common.issecretvalue
local PowerBarColor       = _G.PowerBarColor

local DEFAULT_HEALTH_COLOR   = { 0, 0.8, 0.067, 1 }
local DEFAULT_POWER_COLOR    = { 0, 0.5, 1, 1 }
local DEFAULT_BACKDROP_COLOR = { 0, 0, 0, 0.7 }
local DEFAULT_CAST_COLOR     = { 1, 1, 1, 1 }
local DEFAULT_CHANNEL_COLOR  = { 0, 1, 0, 1 }

local UnitHealth          = _G.UnitHealth
local UnitHealthMax       = _G.UnitHealthMax
local UnitPower           = _G.UnitPower
local UnitPowerMax        = _G.UnitPowerMax
local UnitPowerType       = _G.UnitPowerType
local UnitCastingInfo     = _G.UnitCastingInfo
local UnitChannelInfo     = _G.UnitChannelInfo
local UnitExists          = _G.UnitExists
local UnitInVehicle       = _G.UnitInVehicle
local UnitHasVehicleUI    = _G.UnitHasVehicleUI
local CanExitVehicle          = _G.CanExitVehicle
local UnitControllingVehicle = _G.UnitControllingVehicle

local GetActionCooldown   = _G.GetActionCooldown
local GetBindingKey       = _G.GetBindingKey
local HasAction           = _G.HasAction

local C_ActionBar         = _G.C_ActionBar
local IsUsableAction      = C_ActionBar and C_ActionBar.IsUsableAction
local IsActionInRange     = C_ActionBar and C_ActionBar.IsActionInRange
local GetActionTexture    = C_ActionBar and C_ActionBar.GetActionTexture
local HasVehicleActionBar = C_ActionBar and C_ActionBar.HasVehicleActionBar
local GetVehicleBarIndex  = C_ActionBar and C_ActionBar.GetVehicleBarIndex
local HasOverrideActionBar = C_ActionBar and C_ActionBar.HasOverrideActionBar
local GetOverrideBarIndex = C_ActionBar and C_ActionBar.GetOverrideBarIndex
local HasTempShapeshiftActionBar = C_ActionBar and C_ActionBar.HasTempShapeshiftActionBar
local GetTempShapeshiftBarIndex = C_ActionBar and C_ActionBar.GetTempShapeshiftBarIndex
local GetActionCooldownDuration = C_ActionBar and C_ActionBar.GetActionCooldownDuration
local GetActionChargeDuration   = C_ActionBar and C_ActionBar.GetActionChargeDuration


-- Pre-allocated binding string lookup (prevents string allocation per refresh)
local BINDING_NAMES = {
    "ACTIONBUTTON1",
    "ACTIONBUTTON2",
    "ACTIONBUTTON3",
    "ACTIONBUTTON4",
    "ACTIONBUTTON5",
    "ACTIONBUTTON6",
}

-- ─── Constants ───────────────────────────────────────────────────────────────
local BTN_SIZE    = 54
local BTN_GAP     = 4
local MAX_BUTTONS = 6
local TICK_RATE   = 0.05
local STACK_OFFSET_Y = 69 -- 54 + 4 + 8 + 3 = 69px offset to align health bar at (hx, hy)

-- ─── Locals (zero-allocation tick & state tracking) ──────────────────────────
local _start, _duration, _enable
local _lastHealthCur, _lastHealthMax
local _lastPowerCur, _lastPowerMax, _lastPowerType
local _lastVisibleButtons = 0
local _lastUnit = "none"
local _btnUsableState = { 0, 0, 0, 0, 0, 0 }

local _casting = false
local _channeling = false
local _castStart = 0
local _castEnd = 0
local _castDuration = 0

-- ─── Secure Container ────────────────────────────────────────────────────────
local frame = CreateFrame("Frame", "SfuiVehicleBar", UIParent, "SecureHandlerStateTemplate")
frame:SetFrameStrata("MEDIUM")
frame:SetSize(MAX_BUTTONS * BTN_SIZE + (MAX_BUTTONS - 1) * BTN_GAP, BTN_SIZE)
local _hcfg = sfui.config and sfui.config.healthBar
local _hx = (_hcfg and _hcfg.pos and _hcfg.pos.x) or 0
local _hy = (_hcfg and _hcfg.pos and _hcfg.pos.y) or 300
frame:SetPoint("BOTTOM", UIParent, "BOTTOM", _hx, _hy - STACK_OFFSET_Y)
sfui.vehicle.frame = frame

-- State driver: same conditions Blizzard and ElvUI use for vehicle/override bars.
-- Petbattle stays hidden; vehicle UIs, possess bars, and override bars show.
-- Skyriding (which uses bonusbar:5 in modern WoW) is excluded so dismounting
-- never causes a transient 1-frame vehicle UI flash.
local visString = "[petbattle] hide; [vehicleui][possessbar][overridebar] show; hide"
RegisterStateDriver(frame, "visibility", visString)

-- ─── Buttons ─────────────────────────────────────────────────────────────────
local buttons = {}

for i = 1, MAX_BUTTONS do
    local btn = CreateFrame(
        "CheckButton",
        "SfuiVehicleBtn" .. i,
        frame,
        "SecureActionButtonTemplate"
    )
    btn:SetSize(BTN_SIZE, BTN_SIZE)
    -- Must be 0: SecureActionButtonMixin:CalculateAction() uses "action" attribute only when ID <= 0
    btn:SetID(0)
    btn.slotIndex = i
    btn:SetAttribute("type",   "action")
    btn:SetAttribute("action", i) -- initial; real value set in UpdateBar()
    btn._isOnCooldown = false

    -- Black border: plain BACKGROUND texture (hidden by default)
    btn.borderBackdrop = btn:CreateTexture(nil, "BACKGROUND")
    btn.borderBackdrop:SetAllPoints()
    btn.borderBackdrop:SetColorTexture(0, 0, 0, 1)
    btn.borderBackdrop:Hide()

    -- Custom square icon — flat and borderless
    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    sfui.common.set_square_icon_coords(btn.icon)
    btn.icon:SetAllPoints(btn)

    -- Cooldown (anchored to inset icon)
    local cd = CreateFrame("Cooldown", "SfuiVehicleBtn" .. i .. "Cooldown", btn, "CooldownFrameTemplate")
    cd:SetPoint("TOPLEFT",     btn.icon, "TOPLEFT",     0, 0)
    cd:SetPoint("BOTTOMRIGHT", btn.icon, "BOTTOMRIGHT", 0, 0)
    cd:SetDrawEdge(true)
    cd:SetHideCountdownNumbers(false)
    cd:SetFrameLevel(btn:GetFrameLevel() + 2)
    btn.cooldown = cd

    -- Keybind label
    btn.kb = btn:CreateFontString(nil, "OVERLAY", (sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall")
    sfui.common.clear_font_shadow(btn.kb)
    btn.kb:SetPoint("TOPRIGHT", -2, -2)

    -- Highlight & Pushed textures (matching trackedicons style)
    btn.HighlightTexture = btn:CreateTexture(nil, "HIGHLIGHT")
    btn.HighlightTexture:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    btn.HighlightTexture:SetAllPoints()
    btn:SetHighlightTexture(btn.HighlightTexture)

    btn.PushedTexture = btn:CreateTexture(nil, "OVERLAY")
    btn.PushedTexture:SetTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    btn.PushedTexture:SetAllPoints()
    btn:SetPushedTexture(btn.PushedTexture)

    -- Position
    if i == 1 then
        btn:SetPoint("LEFT", frame, "LEFT", 0, 0)
    else
        btn:SetPoint("LEFT", buttons[i - 1], "RIGHT", BTN_GAP, 0)
    end

    -- Pre-allocated Masque sub-elements table (zero allocation on refresh)
    btn.masqueSubElements = { Icon = btn.icon, Cooldown = cd }
    common.sync_masque(btn, btn.masqueSubElements)
    if btn._isMasqued and btn.borderBackdrop then btn.borderBackdrop:Hide() end

    btn:SetScript("OnEnter", function(self)
        local action = self.currentActionID or self:GetAttribute("action")
        if GameTooltip and action and HasAction(action) then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetAction(action)
            GameTooltip:Show()
        end
    end)
    btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    btn:HookScript("OnMouseDown", function()
        if sfui.vehicle and sfui.vehicle.AnimateButtonDown then
            sfui.vehicle.AnimateButtonDown(i)
        end
    end)
    btn:HookScript("OnMouseUp", function()
        if sfui.vehicle and sfui.vehicle.AnimateButtonUp then
            sfui.vehicle.AnimateButtonUp(i)
        end
    end)

    buttons[i] = btn
end
sfui.vehicle.buttons = buttons
-- ─── Tactile Button Press Animations (Visual Feedback) ───────────────────────
function sfui.vehicle.AnimateButtonDown(i)
    local btn = buttons and buttons[i]
    if btn and frame:IsShown() and btn:GetAlpha() > 0 then
        btn:SetButtonState("PUSHED")
        if btn.icon then
            btn.icon:ClearAllPoints()
            btn.icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -3)
            btn.icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
        end
        if btn.cooldown then
            btn.cooldown:ClearAllPoints()
            btn.cooldown:SetPoint("TOPLEFT", btn.icon, "TOPLEFT", 0, 0)
            btn.cooldown:SetPoint("BOTTOMRIGHT", btn.icon, "BOTTOMRIGHT", 0, 0)
        end
    end
end

function sfui.vehicle.AnimateButtonUp(i)
    local btn = buttons and buttons[i]
    if btn then
        btn:SetButtonState("NORMAL")
        if btn.icon then
            btn.icon:ClearAllPoints()
            btn.icon:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
            btn.icon:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
        end
        if btn.cooldown then
            btn.cooldown:ClearAllPoints()
            btn.cooldown:SetPoint("TOPLEFT", btn.icon, "TOPLEFT", 0, 0)
            btn.cooldown:SetPoint("BOTTOMRIGHT", btn.icon, "BOTTOMRIGHT", 0, 0)
        end
    end
end

-- ─── Vehicle Unit Resolver ───────────────────────────────────────────────────
local function GetVehicleUnit()
    if UnitExists("vehicle") then
        return "vehicle"
    elseif UnitExists("pet") and (UnitInVehicle("player") or UnitHasVehicleUI("player") or (HasOverrideActionBar and HasOverrideActionBar()) or (HasVehicleActionBar and HasVehicleActionBar())) then
        return "pet"
    end
    return "player"
end

-- ─── Texture Helper ─────────────────────────────────────────────────────────
local GetBarTexture = sfui.widgets.get_bar_texture

-- ─── Vehicle Health Bar ──────────────────────────────────────────────────────
local healthBackdrop = CreateFrame("Frame", "SfuiVehicleHealthBackdrop", frame, "BackdropTemplate")
healthBackdrop:SetHeight(16)
healthBackdrop:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, 15)
healthBackdrop:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, 15)
healthBackdrop:SetBackdrop({
    bgFile = (sfui.config and sfui.config.textures and sfui.config.textures.white) or "Interface\\Buttons\\WHITE8X8",
    tile = true,
    tileSize = 32,
})
healthBackdrop:Show()

local healthStatusBar = CreateFrame("StatusBar", "SfuiVehicleHealthBar", healthBackdrop)
healthStatusBar:SetPoint("TOPLEFT", healthBackdrop, "TOPLEFT", 1, -1)
healthStatusBar:SetPoint("BOTTOMRIGHT", healthBackdrop, "BOTTOMRIGHT", -1, 1)
healthStatusBar:SetStatusBarTexture(GetBarTexture())

local function UpdateVehicleHealth(force)
    if not frame:IsShown() then return end
    local unit = GetVehicleUnit()
    _lastUnit = unit
    local cur = (UnitExists(unit) and UnitHealth(unit)) or UnitHealth("player") or 100
    local maxVal = (UnitExists(unit) and UnitHealthMax(unit)) or UnitHealthMax("player") or 100

    if issecretvalue(cur) or issecretvalue(maxVal) or not maxVal or maxVal <= 0 then
        cur = 100
        maxVal = 100
    end

    if not force and cur == _lastHealthCur and maxVal == _lastHealthMax then
        return
    end
    _lastHealthCur = cur
    _lastHealthMax = maxVal

    healthBackdrop:Show()
    healthStatusBar:SetMinMaxValues(0, maxVal)
    healthStatusBar:SetValue(cur)

    local fgColor = (SfuiDB and SfuiDB.healthBarColor)
        or (sfui.config and sfui.config.healthBar and sfui.config.healthBar.color)
        or DEFAULT_HEALTH_COLOR
    if SfuiDB and SfuiDB.useSpecColor then
        fgColor = common.get_class_or_spec_color() or fgColor
    end
    local r, g, b, a = common.unpack_color(fgColor, 0, 0.8, 0.067, 1)
    healthStatusBar:SetStatusBarColor(r, g, b, a)

    local bgColor = (SfuiDB and SfuiDB.healthBarBackdropColor)
        or (sfui.config and sfui.config.healthBar and sfui.config.healthBar.backdrop and sfui.config.healthBar.backdrop.color)
        or DEFAULT_BACKDROP_COLOR
    local br, bg, bb, ba = common.unpack_color(bgColor, 0, 0, 0, 0.7)
    healthBackdrop:SetBackdropColor(br, bg, bb, ba)
end

-- ─── Vehicle Power Bar ───────────────────────────────────────────────────────
local powerBackdrop = CreateFrame("Frame", "SfuiVehiclePowerBackdrop", frame, "BackdropTemplate")
powerBackdrop:SetHeight(8)
powerBackdrop:SetPoint("TOPLEFT", healthBackdrop, "BOTTOMLEFT", 15, -3)
powerBackdrop:SetPoint("TOPRIGHT", healthBackdrop, "BOTTOMRIGHT", -15, -3)
powerBackdrop:SetBackdrop({
    bgFile = (sfui.config and sfui.config.textures and sfui.config.textures.white) or "Interface\\Buttons\\WHITE8X8",
    tile = true,
    tileSize = 32,
})
powerBackdrop:Hide()

local powerStatusBar = CreateFrame("StatusBar", "SfuiVehiclePowerBar", powerBackdrop)
powerStatusBar:SetPoint("TOPLEFT", powerBackdrop, "TOPLEFT", 1, -1)
powerStatusBar:SetPoint("BOTTOMRIGHT", powerBackdrop, "BOTTOMRIGHT", -1, 1)
powerStatusBar:SetStatusBarTexture(GetBarTexture())

local function UpdateVehiclePower(force)
    if not frame:IsShown() then return end
    local unit = GetVehicleUnit()
    local powerType, powerToken = UnitPowerType(unit)
    local cur = (UnitExists(unit) and UnitPower(unit, powerType)) or UnitPower("player") or 0
    local maxVal = (UnitExists(unit) and UnitPowerMax(unit, powerType)) or UnitPowerMax("player") or 0

    if issecretvalue(cur) or issecretvalue(maxVal) or not maxVal or maxVal <= 0 then
        powerBackdrop:Hide()
        _lastPowerCur, _lastPowerMax, _lastPowerType = nil, nil, nil
        return
    end

    if not force and cur == _lastPowerCur and maxVal == _lastPowerMax and powerType == _lastPowerType then
        return
    end
    _lastPowerCur = cur
    _lastPowerMax = maxVal
    _lastPowerType = powerType

    powerBackdrop:Show()
    powerStatusBar:SetMinMaxValues(0, maxVal)
    powerStatusBar:SetValue(cur)

    local pColor = nil
    if powerToken and PowerBarColor and PowerBarColor[powerToken] then
        pColor = PowerBarColor[powerToken]
    end
    if not pColor then
        pColor = common.get_resource_color(powerType)
    end
    if not pColor then
        pColor = DEFAULT_POWER_COLOR
    end

    local pr, pg, pb, pa = common.unpack_color(pColor, 0, 0.5, 1, 1)
    powerStatusBar:SetStatusBarColor(pr, pg, pb, pa)

    local bgColor = (SfuiDB and SfuiDB.healthBarBackdropColor)
        or (sfui.config and sfui.config.healthBar and sfui.config.healthBar.backdrop and sfui.config.healthBar.backdrop.color)
        or DEFAULT_BACKDROP_COLOR
    local br, bg, bb, ba = common.unpack_color(bgColor, 0, 0, 0, 0.7)
    powerBackdrop:SetBackdropColor(br, bg, bb, ba)
end

-- ─── Vehicle Cast Bar ────────────────────────────────────────────────────────
local castBackdrop = CreateFrame("Frame", "SfuiVehicleCastBackdrop", frame, "BackdropTemplate")
castBackdrop:SetHeight(16)
castBackdrop:SetPoint("BOTTOMLEFT", healthBackdrop, "TOPLEFT", 0, 4)
castBackdrop:SetPoint("BOTTOMRIGHT", healthBackdrop, "TOPRIGHT", 0, 4)
castBackdrop:SetBackdrop({
    bgFile = (sfui.config and sfui.config.textures and sfui.config.textures.white) or "Interface\\Buttons\\WHITE8X8",
    tile = true,
    tileSize = 32,
})
castBackdrop:Hide()

local castStatusBar = CreateFrame("StatusBar", "SfuiVehicleCastBar", castBackdrop)
castStatusBar:SetPoint("TOPLEFT", castBackdrop, "TOPLEFT", 1, -1)
castStatusBar:SetPoint("BOTTOMRIGHT", castBackdrop, "BOTTOMRIGHT", -1, 1)
castStatusBar:SetStatusBarTexture(GetBarTexture())

local castIconFrame = CreateFrame("Frame", nil, castBackdrop, "BackdropTemplate")
castIconFrame:SetSize(16, 16)
castIconFrame:SetPoint("RIGHT", castBackdrop, "LEFT", -4, 0)
castIconFrame:SetBackdrop({
    bgFile = (sfui.config and sfui.config.textures and sfui.config.textures.white) or "Interface\\Buttons\\WHITE8X8",
    tile = true,
    tileSize = 32,
})
castIconFrame:SetBackdropColor(0, 0, 0, 1)

local castIcon = castIconFrame:CreateTexture(nil, "ARTWORK")
castIcon:SetPoint("TOPLEFT", 1, -1)
castIcon:SetPoint("BOTTOMRIGHT", -1, 1)
castIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

local castNameText = castStatusBar:CreateFontString(nil, "OVERLAY", (sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall")
sfui.common.clear_font_shadow(castNameText)
castNameText:SetPoint("LEFT", 4, 0)
castNameText:SetPoint("RIGHT", castStatusBar, "RIGHT", -40, 0)
castNameText:SetJustifyH("LEFT")

local castTimerText = castStatusBar:CreateFontString(nil, "OVERLAY", (sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall")
sfui.common.clear_font_shadow(castTimerText)
castTimerText:SetPoint("RIGHT", -4, 0)
castTimerText:SetJustifyH("RIGHT")

local castSpark = castStatusBar:CreateTexture(nil, "OVERLAY")
castSpark:SetTexture("Interface/CastingBar/UI-CastingBar-Spark")
castSpark:SetBlendMode("ADD")
castSpark:SetSize(16, 32)
castSpark:SetPoint("CENTER", castStatusBar, "LEFT", 0, 0)
castSpark:Hide()

local _castBarWidth = 0
local _lastCastTenths = nil
local _vehicleTickInterval = nil

local on_vehicle_update

local function SyncVehicleTicker()
    if not frame:IsShown() then
        if _vehicleTickInterval ~= nil then
            _vehicleTickInterval = nil
            sfui.events.UnregisterUpdate("VehicleBar")
        end
        return
    end
    local targetRate = (_casting or _channeling) and 0.033 or 0.15
    if _vehicleTickInterval ~= targetRate then
        _vehicleTickInterval = targetRate
        sfui.events.RegisterUpdate("VehicleBar", targetRate, on_vehicle_update)
    end
end

local function StopCastBar()
    _casting = false
    _channeling = false
    _lastCastTenths = nil
    castBackdrop:Hide()
    castSpark:Hide()
    SyncVehicleTicker()
end

local function StartCast(unit)
    if not frame:IsShown() then return end
    local vUnit = GetVehicleUnit()
    if unit and unit ~= vUnit and unit ~= "vehicle" and unit ~= "pet" and unit ~= "player" then
        return
    end
    unit = vUnit

    local issecretvalue = sfui.common.issecretvalue
    local name, _, texture, startTimeMS, endTimeMS = UnitCastingInfo(unit)
    if name and startTimeMS and endTimeMS and not (issecretvalue and (issecretvalue(startTimeMS) or issecretvalue(endTimeMS))) then
        _casting = true
        _channeling = false
        _castStart = startTimeMS / 1000
        _castEnd = endTimeMS / 1000
        _castDuration = _castEnd - _castStart
        if _castDuration <= 0 then _castDuration = 0.001 end
        _castBarWidth = castStatusBar:GetWidth()

        castStatusBar:SetMinMaxValues(0, _castDuration)
        castStatusBar:SetValue(0)
        castNameText:SetText(name or "")

        local cbColor = (sfui.config and sfui.config.castBar and sfui.config.castBar.color) or DEFAULT_CAST_COLOR
        local cr, cg, cb, ca = common.unpack_color(cbColor, 1, 1, 1, 1)
        castStatusBar:SetStatusBarColor(cr, cg, cb, ca)

        local bgColor = (sfui.config and sfui.config.castBar and sfui.config.castBar.backdrop and sfui.config.castBar.backdrop.color) or DEFAULT_BACKDROP_COLOR
        local br, bg, bb, ba = common.unpack_color(bgColor, 0, 0, 0, 0.7)
        castBackdrop:SetBackdropColor(br, bg, bb, ba)

        if texture then
            castIcon:SetTexture(texture)
            castIconFrame:Show()
        else
            castIconFrame:Hide()
        end

        castSpark:Show()
        castBackdrop:Show()
        _lastCastTenths = nil
        SyncVehicleTicker()
        return
    end

    local cName, _, cTexture, cStartMS, cEndMS = UnitChannelInfo(unit)
    if cName and cStartMS and cEndMS and not (issecretvalue and (issecretvalue(cStartMS) or issecretvalue(cEndMS))) then
        _casting = false
        _channeling = true
        _castStart = cStartMS / 1000
        _castEnd = cEndMS / 1000
        _castDuration = _castEnd - _castStart
        if _castDuration <= 0 then _castDuration = 0.001 end
        _castBarWidth = castStatusBar:GetWidth()

        castStatusBar:SetMinMaxValues(0, _castDuration)
        castStatusBar:SetValue(_castDuration)
        castNameText:SetText(cName or "")

        local chColor = (sfui.config and sfui.config.castBar and sfui.config.castBar.channelColor) or DEFAULT_CHANNEL_COLOR
        local cr, cg, cb, ca = common.unpack_color(chColor, 0, 1, 0, 1)
        castStatusBar:SetStatusBarColor(cr, cg, cb, ca)

        local bgColor = (sfui.config and sfui.config.castBar and sfui.config.castBar.backdrop and sfui.config.castBar.backdrop.color) or DEFAULT_BACKDROP_COLOR
        local br, bg, bb, ba = common.unpack_color(bgColor, 0, 0, 0, 0.7)
        castBackdrop:SetBackdropColor(br, bg, bb, ba)

        if cTexture then
            castIcon:SetTexture(cTexture)
            castIconFrame:Show()
        else
            castIconFrame:Hide()
        end

        castSpark:Show()
        castBackdrop:Show()
        _lastCastTenths = nil
        SyncVehicleTicker()
        return
    end

    StopCastBar()
end

local function UpdateCastProgress()
    if not (_casting or _channeling) then return end
    local now = GetTime()
    if _casting then
        if now >= _castEnd then
            StopCastBar()
        else
            local elapsed = now - _castStart
            castStatusBar:SetValue(elapsed)
            local remaining = math_max(0, _castEnd - now)
            local tenths = math_floor(remaining * 10 + 0.5)
            if tenths ~= _lastCastTenths then
                _lastCastTenths = tenths
                castTimerText:SetFormattedText("%.1f", tenths * 0.1)
            end
            if _castDuration > 0 then
                local w = _castBarWidth > 0 and _castBarWidth or castStatusBar:GetWidth()
                local prog = math_min(1, math_max(0, elapsed / _castDuration))
                castSpark:SetPoint("CENTER", castStatusBar, "LEFT", w * prog, 0)
            end
        end
    elseif _channeling then
        if now >= _castEnd then
            StopCastBar()
        else
            local remaining = math_max(0, _castEnd - now)
            castStatusBar:SetValue(remaining)
            local tenths = math_floor(remaining * 10 + 0.5)
            if tenths ~= _lastCastTenths then
                _lastCastTenths = tenths
                castTimerText:SetFormattedText("%.1f", tenths * 0.1)
            end
            if _castDuration > 0 then
                local w = _castBarWidth > 0 and _castBarWidth or castStatusBar:GetWidth()
                local prog = math_min(1, math_max(0, remaining / _castDuration))
                castSpark:SetPoint("CENTER", castStatusBar, "LEFT", w * prog, 0)
            end
        end
    end
end

function sfui.vehicle.set_bar_texture(texturePath)
    if healthStatusBar then healthStatusBar:SetStatusBarTexture(texturePath) end
    if powerStatusBar then powerStatusBar:SetStatusBarTexture(texturePath) end
    if castStatusBar then castStatusBar:SetStatusBarTexture(texturePath) end
end

-- ─── Anchor ──────────────────────────────────────────────────────────────────
-- The entire stack is positioned matching the player health bar position (hx, hy).
-- The health bar sits at (hx, hy), the power bar directly underneath, and the buttons 69px underneath.
local function UpdateAnchor()
    if InCombatLockdown() then return end
    frame:ClearAllPoints()
    local hcfg = (g and g.healthBar) or (sfui.config and sfui.config.healthBar)
    local hx = (SfuiDB and SfuiDB.healthBarX) or (hcfg and hcfg.pos and hcfg.pos.x) or 0
    local hy = (SfuiDB and SfuiDB.healthBarY) or (hcfg and hcfg.pos and hcfg.pos.y) or 300
    frame:SetPoint("BOTTOM", UIParent, "BOTTOM", hx, hy - STACK_OFFSET_Y)
end

-- ─── Vehicle Keybind Helpers ────────────────────────────────────────────────
local _foundKeys = {}
local _seenKeys = {}

local function addTargetKeys(target)
    if not target or not GetBindingKey then return end
    local k1, k2, k3, k4 = GetBindingKey(target)
    if k1 and k1 ~= "" and not _seenKeys[k1] then _seenKeys[k1] = true; _foundKeys[#_foundKeys + 1] = k1 end
    if k2 and k2 ~= "" and not _seenKeys[k2] then _seenKeys[k2] = true; _foundKeys[#_foundKeys + 1] = k2 end
    if k3 and k3 ~= "" and not _seenKeys[k3] then _seenKeys[k3] = true; _foundKeys[#_foundKeys + 1] = k3 end
    if k4 and k4 ~= "" and not _seenKeys[k4] then _seenKeys[k4] = true; _foundKeys[#_foundKeys + 1] = k4 end
end

local function GetKeysForVehicleButton(i)
    wipe(_foundKeys)
    wipe(_seenKeys)

    -- 1. Standard Blizzard action binding (e.g. ACTIONBUTTON1)
    if BINDING_NAMES[i] then
        addTargetKeys(BINDING_NAMES[i])
    end

    -- 2. SFUI Action Bar 1 direct button binding
    addTargetKeys(string_format("CLICK sfui_ActionBar1_Button%d:LeftButton", i))

    -- 3. Dynamic SFUI Action Bar 1 button candidate targets if loaded
    local bar1 = sfui.actionbars and sfui.actionbars.bars and sfui.actionbars.bars[1]
    local barBtn = bar1 and bar1.buttons and bar1.buttons[i]
    if barBtn then
        if barBtn._sfuiBindingTargets then
            for _, target in ipairs(barBtn._sfuiBindingTargets) do
                addTargetKeys(target)
            end
        end
        if barBtn.keyBoundTarget then
            addTargetKeys(barBtn.keyBoundTarget)
        end
    end

    return _foundKeys
end

local function GetPrimaryHotkeyText(i)
    local keys = GetKeysForVehicleButton(i)
    local key = keys and keys[1]
    if not key or key == "" then
        return (sfui.keybinds and sfui.keybinds.get_action_key and sfui.keybinds.get_action_key(BINDING_NAMES[i]))
            or (GetBindingKey and GetBindingKey(BINDING_NAMES[i])) or ""
    end

    local KeyBound = _G.LibStub and _G.LibStub("LibKeyBound-1.0", true)
    if KeyBound and KeyBound.ToShortKey then
        return KeyBound:ToShortKey(key)
    elseif sfui.actionbars and sfui.actionbars.style and sfui.actionbars.style.FormatHotkeyText then
        return sfui.actionbars.style.FormatHotkeyText(key)
    end
    return key
end

-- ─── Bar-page resolver ───────────────────────────────────────────────────────
local function GetResolvedVehicleBarIndex()
    if HasVehicleActionBar and HasVehicleActionBar()        then return GetVehicleBarIndex()          end
    if HasOverrideActionBar and HasOverrideActionBar()       then return GetOverrideBarIndex()         end
    if HasTempShapeshiftActionBar and HasTempShapeshiftActionBar() then return GetTempShapeshiftBarIndex()   end
    -- Fallback for vehicle UI, canexitvehicle, or possess transitions
    if (UnitHasVehicleUI and UnitHasVehicleUI("player")) or (UnitInVehicle and UnitInVehicle("player")) or (CanExitVehicle and CanExitVehicle()) or (UnitControllingVehicle and UnitControllingVehicle("player")) then
        local v = (GetVehicleBarIndex and GetVehicleBarIndex())
        return (v and v > 0) and v or 12
    end
    if C_ActionBar and C_ActionBar.IsPossessBarVisible and C_ActionBar.IsPossessBarVisible() then
        local v = (GetVehicleBarIndex and GetVehicleBarIndex())
        return (v and v > 0) and v or 12
    end
    return nil
end

-- ─── UpdateBar — secure attributes & visuals (combat-safe) ───────────────────
local pendingUpdate = false

-- Forward declaration of visual updates
local UpdateCooldowns, UpdateUsable

local function UpdateBar()
    local barIndex = GetResolvedVehicleBarIndex()
    if not barIndex or barIndex == 0 then
        for i = 1, MAX_BUTTONS do
            buttons[i].currentActionID = nil
            buttons[i]._isOnCooldown = false
            buttons[i]:SetAlpha(0)
        end
        healthBackdrop:Hide()
        powerBackdrop:Hide()
        StopCastBar()
        _lastVisibleButtons = 0
        return
    end

    -- Secure attribute setting: cannot modify protected attributes in combat lockdown.
    -- If in combat, defer SetAttribute until PLAYER_REGEN_ENABLED.
    if InCombatLockdown() then
        pendingUpdate = true
    else
        pendingUpdate = false
        for i = 1, MAX_BUTTONS do
            local actionID = (barIndex - 1) * 12 + i
            buttons[i]:SetAttribute("action", actionID)
            buttons[i]:SetAttribute("actionpage", barIndex)
        end
        frame:SetAttribute("actionpage", barIndex)
    end

    -- Visual updates (textures, alphas, sizing) are non-secure and safe during combat!
    local lastVisible = 0
    for i = 1, MAX_BUTTONS do
        local btn = buttons[i]
        local actionID = (barIndex - 1) * 12 + i
        btn.currentActionID = actionID

        local tex = GetActionTexture and GetActionTexture(actionID)
        if tex then
            btn.icon:SetTexture(tex)
            btn:SetAlpha(1)
            lastVisible = i
        else
            btn.icon:SetTexture(nil)
            btn._isOnCooldown = false
            btn:SetAlpha(0)
        end

        -- Keybind label (centralized formatter)
        btn.kb:SetText(GetPrimaryHotkeyText(i))

        -- Masque re-sync
        common.sync_masque(btn, btn.masqueSubElements)
        if btn._isMasqued and btn.borderBackdrop then btn.borderBackdrop:Hide() end
    end

    _lastVisibleButtons = lastVisible

    if not InCombatLockdown() then
        -- Resize frame to fit only visible buttons (never touch protected frame size/points in combat)
        local w = math_max(1, lastVisible * BTN_SIZE + math_max(0, lastVisible - 1) * BTN_GAP)
        frame:SetSize(w, BTN_SIZE)
        UpdateAnchor()
    end

    UpdateVehicleHealth(true)
    UpdateVehiclePower(true)
    StartCast(GetVehicleUnit())

    if UpdateCooldowns then UpdateCooldowns() end
    if UpdateUsable then UpdateUsable() end
end
sfui.vehicle.UpdateBar = UpdateBar

-- ─── UpdateCooldowns — 12.0.1+ / Mythic+ Secret-Safe Cooldown Handling ────────
UpdateCooldowns = function()
    if not frame:IsShown() then return end
    for i = 1, MAX_BUTTONS do
        local btn = buttons[i]
        if btn:GetAlpha() > 0 then
            local actionID = btn.currentActionID or btn:GetAttribute("action")
            if actionID then
                local cd = btn.cooldown
                if cd then
                    -- 12.0.1+ / Mythic+ Secret-Safe Path:
                    -- SetCooldownFromDurationObject handles LuaDurationObject at C++ level
                    -- without passing secret numbers through Lua or triggering secret comparison errors.
                    if cd.SetCooldownFromDurationObject and GetActionCooldownDuration then
                        local durationObj = GetActionCooldownDuration(actionID, true)
                        -- If no standard cooldown is active, check charge recharge duration (e.g. vehicle mortars/speed boosts)
                        if not durationObj and GetActionChargeDuration then
                            durationObj = GetActionChargeDuration(actionID)
                        end

                        if durationObj then
                            cd:SetCooldownFromDurationObject(durationObj)
                            btn._isOnCooldown = true
                        elseif btn._isOnCooldown then
                            cd:Clear()
                            btn._isOnCooldown = false
                        end
                    else
                        -- Pre-12.0.1 Fallback with strict secret checks
                        local start, duration, enable = GetActionCooldown(actionID)
                        local isSecret = issecretvalue and (issecretvalue(start) or issecretvalue(duration) or issecretvalue(enable))
                        if isSecret then
                            if btn._isOnCooldown then
                                cd:Clear()
                                btn._isOnCooldown = false
                            end
                        elseif enable and enable ~= 0 and start and start > 0 and duration and duration > 0 then
                            cd:SetCooldown(start, duration)
                            btn._isOnCooldown = true
                        elseif btn._isOnCooldown then
                            cd:Clear()
                            btn._isOnCooldown = false
                        end
                    end
                end
            end
        end
    end
end

-- ─── UpdateUsable — icon tinting for usability / range with secret protection ─
UpdateUsable = function()
    if not frame:IsShown() then return end
    for i = 1, MAX_BUTTONS do
        local btn = buttons[i]
        if btn:GetAlpha() > 0 then
            local actionID = btn.currentActionID or btn:GetAttribute("action")
            if actionID then
                local usable, noMana
                if IsUsableAction then
                    usable, noMana = IsUsableAction(actionID)
                end
                local inRange = IsActionInRange and IsActionInRange(actionID)
                local state = 1

                -- Protect against secret values in M+ / combat
                if issecretvalue(usable) then
                    usable = true
                end
                if issecretvalue(noMana) then
                    noMana = false
                end
                if issecretvalue(inRange) then
                    inRange = nil
                end

                if not usable then
                    state = noMana and 2 or 3
                elseif inRange == false then
                    state = 4
                else
                    state = 1
                end

                if _btnUsableState[i] ~= state then
                    _btnUsableState[i] = state
                    if state == 1 then
                        btn.icon:SetVertexColor(1, 1, 1)
                    elseif state == 2 then
                        btn.icon:SetVertexColor(0.4, 0.4, 1.0)
                    elseif state == 3 then
                        btn.icon:SetVertexColor(0.4, 0.4, 0.4)
                    elseif state == 4 then
                        btn.icon:SetVertexColor(0.8, 0.2, 0.2)
                    end
                end
            end
        end
    end
end

-- ─── OnUpdate Ticker (non-secure) ────────────────────────────────────────────
local ticker = 0
on_vehicle_update = function(elapsed)
    if _casting or _channeling then
        UpdateCastProgress()
        ticker = ticker + elapsed
        if ticker >= TICK_RATE then
            ticker = 0
            UpdateUsable()
            UpdateVehicleHealth()
            UpdateVehiclePower()
        end
    else
        ticker = 0
        UpdateUsable()
        UpdateVehicleHealth()
        UpdateVehiclePower()
    end
end

-- ─── Unit-filtered spellcast events ──────────────────────────────────────────
local CAST_STOP_EVENTS = {
    UNIT_SPELLCAST_STOP        = true,
    UNIT_SPELLCAST_FAILED      = true,
    UNIT_SPELLCAST_INTERRUPTED = true,
    UNIT_SPELLCAST_CHANNEL_STOP= true,
    UNIT_SPELLCAST_EMPOWER_STOP= true,
}
local function on_unit_cast(event, unit)
    if not frame:IsShown() then return end
    local vUnit = GetVehicleUnit()
    if unit == "player" or unit == "vehicle" or unit == "pet" or unit == vUnit then
        if CAST_STOP_EVENTS[event] then
            StopCastBar()
        else
            StartCast(unit)
        end
    end
end

local VEHICLE_CAST_EVENTS = {
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_EMPOWER_START",
    "UNIT_SPELLCAST_EMPOWER_UPDATE",
    "UNIT_SPELLCAST_EMPOWER_STOP",
}

-- ─── Dynamic Combat & Spellcast Event Registration ───────────────────────────
-- Only registered while the vehicle frame is actually visible (OnShow).
-- When hidden (normal gameplay / out of vehicle), these unregister completely,
-- ensuring zero event handling and zero overhead during combat or idling.
local _combatEventsRegistered = false

local function register_vehicle_active_events()
    if _combatEventsRegistered then return end
    _combatEventsRegistered = true
    sfui.events.RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN", UpdateCooldowns)
    sfui.events.RegisterEvent("SPELL_UPDATE_COOLDOWN",     UpdateCooldowns)
    sfui.events.RegisterEvent("ACTIONBAR_UPDATE_USABLE",   UpdateUsable)
    sfui.events.RegisterUnitEvents(VEHICLE_CAST_EVENTS, "player",  on_unit_cast)
    sfui.events.RegisterUnitEvents(VEHICLE_CAST_EVENTS, "vehicle", on_unit_cast)
end

local function unregister_vehicle_active_events()
    if not _combatEventsRegistered then return end
    _combatEventsRegistered = false
    sfui.events.UnregisterEvent("ACTIONBAR_UPDATE_COOLDOWN", UpdateCooldowns)
    sfui.events.UnregisterEvent("SPELL_UPDATE_COOLDOWN",     UpdateCooldowns)
    sfui.events.UnregisterEvent("ACTIONBAR_UPDATE_USABLE",   UpdateUsable)
    sfui.events.UnregisterUnitEvents(VEHICLE_CAST_EVENTS, "player",  on_unit_cast)
    sfui.events.UnregisterUnitEvents(VEHICLE_CAST_EVENTS, "vehicle", on_unit_cast)
end

-- ─── Vehicle Keybind Compatibility ───────────────────────────────────────────
function sfui.vehicle.UpdateVehicleBindings()
    -- Keybindings remain managed on Action Bar 1 via secure state driver paging.
    -- Vehicle bar operates exclusively as a visual feedback HUD and never touches override bindings.
end

-- ─── OnShow / OnHide ─────────────────────────────────────────────────────────
frame:SetScript("OnShow", function()
    UpdateBar()
    register_vehicle_active_events()
    SyncVehicleTicker()
end)

frame:SetScript("OnHide", function()
    StopCastBar()
    unregister_vehicle_active_events()
    for i = 1, MAX_BUTTONS do
        buttons[i]._isOnCooldown = false
        if sfui.vehicle and sfui.vehicle.AnimateButtonUp then
            sfui.vehicle.AnimateButtonUp(i)
        end
    end
    SyncVehicleTicker()
    frame:SetScript("OnUpdate", nil)
end)

-- ─── Global Lifecycle Events ─────────────────────────────────────────────────
local function on_vehicle_global(event)
    if event == "PLAYER_REGEN_ENABLED" then
        if pendingUpdate then UpdateBar() end
    elseif event == "ACTIONBAR_UPDATE_STATE" then
        -- Only update when the vehicle bar is actually active or shown
        if frame:IsShown() or GetResolvedVehicleBarIndex() then
            UpdateBar()
        end
    elseif event == "UPDATE_BINDINGS" then
        if frame:IsShown() then
            for i = 1, MAX_BUTTONS do
                buttons[i].kb:SetText(GetPrimaryHotkeyText(i))
            end
        end
    else
        UpdateBar()
    end
end

sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD",    on_vehicle_global)
sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED",     on_vehicle_global)
sfui.events.RegisterUnitEvents({"UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE"}, "player", on_vehicle_global)
sfui.events.RegisterEvent("VEHICLE_UPDATE",           on_vehicle_global)
sfui.events.RegisterEvent("UPDATE_VEHICLE_ACTIONBAR", on_vehicle_global)
sfui.events.RegisterEvent("UPDATE_OVERRIDE_ACTIONBAR",on_vehicle_global)
sfui.events.RegisterEvent("UPDATE_POSSESS_BAR",       on_vehicle_global)
sfui.events.RegisterEvent("ACTIONBAR_UPDATE_STATE",   on_vehicle_global)
sfui.events.RegisterEvent("UPDATE_BINDINGS",          on_vehicle_global)

local _vehDebug = {}
function sfui.vehicle_debug_info()
    _vehDebug.frameCreated   = frame ~= nil
    _vehDebug.frameShown     = frame and frame:IsShown() or false
    _vehDebug.healthShown    = healthBackdrop and healthBackdrop:IsShown() or false
    _vehDebug.powerShown     = powerBackdrop and powerBackdrop:IsShown() or false
    _vehDebug.castShown      = castBackdrop and castBackdrop:IsShown() or false
    _vehDebug.visibleButtons = _lastVisibleButtons or 0
    _vehDebug.currentUnit    = _lastUnit or "none"
    return _vehDebug
end

if sfui.RegisterModule then
    sfui.vehicle = sfui.vehicle or {}
    sfui.vehicle.GetDebugInfo = sfui.vehicle_debug_info
    sfui.RegisterModule("vehicle", sfui.vehicle)
end
