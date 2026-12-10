local _, _ = ...
sfui = sfui or {}
sfui.map = sfui.map or {}
sfui.map.overlay = sfui.map.overlay or {}

if sfui.isRetail then return end

local overlay            = sfui.map.overlay

overlay._internal = overlay._internal or {}
local I                  = overlay._internal
local S                  = {
    isActive               = false,
    eventsWired            = false,
    lastOverlayInteractive = false,
    hbdFilterModeApplied   = "restore",
    hbdFilterDirty         = true,
    hbdFilterAccum         = 0,
    groundSuppressed       = nil,
    nudgingZoom            = false,
    lastUsingNativeGround  = false,
    panelHidden            = false,
    mapPackLoadReason      = nil,
    canvasFrame            = nil,
    pinFrame               = nil,
    radialMask             = nil,
    directPinsDirty        = true,
    lastPinCont            = nil,
    lastInstPinCont        = nil,
}
I.state                  = S
-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/map/overlay.lua
--  ARPG-Style Minimap Overlay (Camelot / Classic)
--
--  Renders pre-baked BLP2 (DXT5) contour/wall-hatch tiles from `sfui_overlay_maps`
--  beneath a click-through, groundless `_G.Minimap` so Blizzard C++ blips,
--  active-quest Questie/LibQuestieDB pins, and waypoint/corpse directional
--  chevrons render crisply over gameplay, with automatic combat dimming,
--  UI-panel fading, `Alt+Scroll` live zoom/opacity, and `sfui.movers` support.
-- ══════════════════════════════════════════════════════════════════════════════

local _G                 = _G
local CreateFrame        = _G.CreateFrame
local CreateVector2D     = _G.CreateVector2D
local UIParent           = _G.UIParent
local Minimap            = _G.Minimap
local C_Timer            = _G.C_Timer
local InCombatLockdown   = _G.InCombatLockdown
local UnitPosition       = _G.UnitPosition
local UnitFactionGroup   = _G.UnitFactionGroup
local UnitIsDeadOrGhost  = _G.UnitIsDeadOrGhost
local GetPlayerFacing    = _G.GetPlayerFacing
local GetUnitSpeed       = _G.GetUnitSpeed
local GetCVar            = _G.GetCVar
local SetCVar            = _G.SetCVar
local IsAltKeyDown       = _G.IsAltKeyDown
local IsShiftKeyDown     = _G.IsShiftKeyDown
local IsIndoors          = _G.IsIndoors
local IsInInstance       = _G.IsInInstance
local GetInstanceInfo    = _G.GetInstanceInfo
local GetTime            = _G.GetTime
local wipe               = sfui.safety.wipe
local table_sort         = table.sort

local math_abs           = math.abs
local math_sin           = math.sin
local math_cos           = math.cos
local math_sqrt          = math.sqrt
local math_atan2         = math.atan2 or function(y, x) return math.atan(y, x) end
local math_pi            = math.pi
local math_floor         = math.floor
local math_min           = math.min
local math_max           = math.max
local string_format      = string.format
local select             = select
local ipairs             = ipairs
local pairs              = pairs
local next               = next
local type               = type
local tostring           = tostring
local tonumber           = tonumber
local pcall              = pcall
local setmetatable       = setmetatable

local is_secret          = sfui.safety.issecretvalue
    or function() return false end

local ZOOM_RADII_OUTDOOR = { [0] = 233.33, [1] = 200.0, [2] = 166.67, [3] = 133.33, [4] = 100.0, [5] = 66.67 }
local ZOOM_RADII_INDOOR  = { [0] = 116.67, [1] = 100.0, [2] = 83.33, [3] = 66.67, [4] = 50.0, [5] = 33.33 }

local DEFAULTS           = {
    overlay_size            = 560,
    overlay_alpha           = 0.85,
    overlay_combat_alpha    = 0.22,
    overlay_instance_alpha  = 0.35,
    overlay_hide_on_panels  = true,
    overlay_x               = 0,
    overlay_y               = 0,
    overlay_zoom            = 1,
    overlay_pins_mode       = "auto",
    overlay_alt_interactive = true,
    overlay_rotate          = true,
    overlay_pin_scale       = 1.0,
    overlay_compass         = true,
}

local MAPS_ADDON_NAME    = "sfui_overlay_maps"
local MASK_PATH          = "Interface\\AddOns\\sfui\\media\\overlay\\radial_mask.tga"
local CHEVRON_PATH       = "Interface\\AddOns\\sfui\\media\\overlay\\chevron_arrow.tga"
local ICON_QUEST_TURNIN  = "Interface\\GossipFrame\\ActiveQuestIcon"
local ICON_OBJECTIVE     = "Interface\\Cursor\\Attack"
local ICON_BOSS          = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local ICON_PORTAL        = "Interface\\Icons\\Spell_Shadow_Teleport"

-- Full UI panels that temporarily fade the overlay out; excludes SfuiOptionsFrame for live previewing.
local AUTO_HIDE_PANELS   = {
    "WorldMapFrame", "CharacterFrame", "SpellBookFrame",
    "PlayerTalentFrame", "TalentFrame", "MerchantFrame",
    "GossipFrame", "MailFrame", "AuctionFrame", "AuctionHouseFrame",
    "BankFrame", "QuestLogFrame", "QuestFrame", "TradeSkillFrame",
    "CraftFrame", "ClassTrainerFrame", "TaxiFrame", "GuildFrame",
    "FriendsFrame", "CommunitiesFrame", "MacroFrame",
    "GameMenuFrame", "SettingsPanel", "InterfaceOptionsFrame",
}

local round_num          = (sfui.common and sfui.common.round)
    or function(val, dec)
        local mult = 10 ^ (dec or 0)
        return math_floor(val * mult + 0.5) / mult
    end

local can_modify_region  = (sfui.safety and sfui.safety.CanModifyRegion)
    or function(f)
        if not f then return false end
        if not (InCombatLockdown and InCombatLockdown()) then
            return true
        end
        if f.IsProtected then
            local prot = f:IsProtected()
            if is_secret(prot) or prot then
                return false
            end
        end
        if f.IsAnchoringRestricted then
            local rest = f:IsAnchoringRestricted()
            if is_secret(rest) or rest then
                return false
            end
        end
        return true
    end

local function is_alt_down_clean()
    local rawAlt = IsAltKeyDown and IsAltKeyDown()
    return (not is_secret(rawAlt)) and (rawAlt and true or false) or false
end

-- ── Runtime & Cached Draw State ───────────────────────────────────────────────
local pendingCombatSync        = false
local pendingMouseSync         = false
local FlushCombatSync, QueueCombatSync
local hybridHooked             = false
local clusterHooked            = false
local zoomButtonsHooked        = false
local moverRegistered          = false
local savedZoom                = nil
local savedRotate              = nil
local overlayHiddenQuestiePins = setmetatable({}, { __mode = "k" })
local hookedPanels             = setmetatable({}, { __mode = "k" })

local holderFrame              = nil
local wheelCatcher             = nil

local tilePool                 = {}
local activeTiles              = {}
local pinPool                  = {}
local activePinButtons         = {}
local directPinCache           = {}
local instPinCache             = {}

local SURROUND_GLOBAL_KEYS     = {
    "MinimapCompassTexture",
    "MinimapCompassTextureUnderlay",
    "sfui_SquareMinimapBackdrop",
    "sfui_SquareMinimapBronzeOverlay",
}

local perfState                = {
    cachedHbdPins         = nil,
    rotateMinimap         = nil,
    cachedInstID          = nil,
    uiPanelsHooked        = false,
    overlayTickReg        = false,
    refreshingLayout      = false,
    inTransition          = false,
    lastAppliedActive     = nil,
    lastAppliedInter      = nil,
    lastAppliedWheel      = nil,
    lastMaskApplied       = nil,
    prevTileCount         = 0,
    prevPinCount          = 0,
    lastQuestMasks        = {},
    lastQuestCount        = -1,
    zdb                   = false,
    areaToMapCache        = {},
    texPathCache          = {},
    texPathCacheBase      = nil,
    scratchVec2           = nil,
    hbdMouseApplied       = setmetatable({}, { __mode = "k" }),
    hbdSweptOnce          = false,
    lastPinPushFacing     = 0,
    lastPinPushMap        = nil,
    lastPinPushWX         = nil,
    lastPinPushWY         = nil,
    lastPinPushAt         = 0,
    lastCompassPushFacing = nil,
    altDown               = nil,
    lastFallbackPosAt     = -1,
    lastFallbackMapID     = nil,
    lastFallbackWX        = nil,
    lastFallbackWY        = nil,
    lastFallbackCont      = nil,
    lastPinPushRad        = nil,
    lastPinPushRot        = nil,
    genericChildrenN      = 0,
    genericChildren       = {},
    pendingHbdEnter       = false,
}

local tileScratch              = {
    wx           = 0,
    wy           = 0,
    cosF         = 1,
    sinF         = 0,
    ppy          = 1,
    negFacing    = 0,
    viewRadius   = 100,
    count        = 0,
    fnames       = {},
    texBase      = {},
    cxs          = {},
    cys          = {},
    sides        = {},
    assignedSlot = {},
    slotByFname  = {},
    slotFname    = {},
    usedSlot     = {},
    MAX_TILES    = 48,
}

local alphaState               = {
    curCanvas = 0,
    tgtCanvas = 0,
    appCanvas = nil,
    curMini = 1,
    tgtMini = 1,
    appMini = nil,
    curPins = 0,
    tgtPins = 0,
    appPins = nil,
}

local navTargets               = {
    waypoint = nil,
    corpse   = nil,
    rev      = 0,
}

local viewCache                = {
    dirty     = true,
    hasData   = false,
    wx        = nil,
    wy        = nil,
    cont      = nil,
    mapID     = nil,
    facing    = 0,
    viewRad   = 100,
    size      = 560,
    alt       = false,
    mode      = "auto",
    pinScale  = 1,
    questRev  = -1,
    navRev    = -1,
    rotate    = true,
    noWorld   = false,
    idleSkips = 0,
    draws     = 0,
}

local _debugInfo               = {}

local update_effective_alphas
local apply_pin_mouse_state

local function sync_compass()
    if sfui.map and sfui.map.compass and sfui.map.compass.SyncState then
        sfui.map.compass:SyncState()
    end
end

local optCache = {}
local optCacheValid = false

local function refresh_opt_cache()
    optCacheValid = false
    wipe(optCache)
end

-- ── Options & Data Pack Accessors ─────────────────────────────────────────────
local function ensure_db()
    if not _G.SfuiDB then return DEFAULTS end
    local dirty = false
    for k, v in pairs(DEFAULTS) do
        if _G.SfuiDB[k] == nil then
            _G.SfuiDB[k] = v
            dirty = true
        end
    end
    if dirty then
        refresh_opt_cache()
    end
    return _G.SfuiDB
end

local function get_opt(key)
    if optCacheValid then
        local cached = optCache[key]
        if cached ~= nil then
            return cached
        end
    end
    local val
    if _G.SfuiDB and _G.SfuiDB[key] ~= nil then
        val = _G.SfuiDB[key]
    else
        val = DEFAULTS[key]
    end
    if _G.SfuiDB and val ~= nil then
        optCacheValid = true
        optCache[key] = val
    end
    return val
end

local function get_map_data()
    return sfui.overlay_maps_data or sfui.overlay_poc_data
end

local function cmp_cave_area(a, b)
    local aa = ((a.maxX or 0) - (a.minX or 0)) * ((a.maxY or 0) - (a.minY or 0))
    local ab = ((b.maxX or 0) - (b.minX or 0)) * ((b.maxY or 0) - (b.minY or 0))
    return aa < ab
end

local function ensure_data_indices(data)
    if not data or data._indexed then return end
    data._indexed = true
    local byMap = {}
    local unmappedByCont = {}
    if data.caves then
        for _, cave in ipairs(data.caves) do
            if cave.uiMapID ~= nil then
                byMap[cave.uiMapID] = cave
            else
                local c = cave.cont or 0
                local bucket = unmappedByCont[c]
                if not bucket then
                    bucket = {}
                    unmappedByCont[c] = bucket
                end
                bucket[#bucket + 1] = cave
            end
        end
    end
    for _, bucket in pairs(unmappedByCont) do
        if #bucket > 1 then
            table_sort(bucket, cmp_cave_area)
        end
    end
    data._cavesByMapID = byMap
    data._unmappedCavesByCont = unmappedByCont
end

local function ensure_map_pack_loaded()
    if get_map_data() ~= nil then
        S.mapPackLoadReason = nil
        return true
    end
    if sfui.common and sfui.common.ensure_addon_loaded then
        local loaded, reason = sfui.common.ensure_addon_loaded(MAPS_ADDON_NAME)
        S.mapPackLoadReason = reason
        return loaded and get_map_data() ~= nil
    end
    local cAddOns = _G.C_AddOns
    local loadFn = (cAddOns and cAddOns.LoadAddOn) or _G.LoadAddOn
    if loadFn then
        local ok, loaded, reason = pcall(loadFn, MAPS_ADDON_NAME)
        S.mapPackLoadReason = ok and reason or "LOAD_ERR"
        return ok and loaded and get_map_data() ~= nil
    end
    S.mapPackLoadReason = "NO_LOADER"
    return false
end

local function in_combat_now()
    if sfui.state and sfui.state.Is then
        return sfui.state.Is("inCombat") == true
    end
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

local function is_dead_or_ghost_now()
    if sfui.state and sfui.state.Is then
        if sfui.state.Is("isDeadOrGhost") then return true end
    end
    return (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) and true or false
end

-- ── Alpha, Combat Dim & Panel Auto-Hide ───────────────────────────────────────
local function has_blocking_panel_open()
    if not get_opt("overlay_hide_on_panels") then
        return false
    end
    for _, name in ipairs(AUTO_HIDE_PANELS) do
        local f = _G[name]
        if f and f.IsShown then
            local shown = f:IsShown()
            if not is_secret(shown) and shown then
                return true
            end
        end
    end
    return false
end

local function apply_alphas_to_widgets()
    if S.canvasFrame and alphaState.appCanvas ~= alphaState.curCanvas then
        alphaState.appCanvas = alphaState.curCanvas
        S.canvasFrame:SetAlpha(alphaState.curCanvas)
    end
    if S.pinFrame and alphaState.appPins ~= alphaState.curPins then
        alphaState.appPins = alphaState.curPins
        S.pinFrame:SetAlpha(alphaState.curPins)
    end
    if Minimap and Minimap.SetAlpha and alphaState.appMini ~= alphaState.curMini then
        alphaState.appMini = alphaState.curMini
        Minimap:SetAlpha(alphaState.curMini)
    end
end

update_effective_alphas = function(immediate)
    if not S.isActive then
        alphaState.tgtCanvas = 0
        alphaState.tgtPins   = 0
        alphaState.tgtMini   = 1
        alphaState.curCanvas = 0
        alphaState.curPins   = 0
        alphaState.curMini   = 1
        apply_alphas_to_widgets()
        return
    end

    if S.panelHidden then
        alphaState.tgtCanvas = 0
        alphaState.tgtPins   = 0
        alphaState.tgtMini   = 0
    else
        local combat = in_combat_now()
        local baseAlpha = S.lastUsingNativeGround
            and (get_opt("overlay_instance_alpha") or 0.35)
            or (get_opt("overlay_alpha") or 0.85)
        local combatCap = combat and (get_opt("overlay_combat_alpha") or 0.22) or 1.0
        local eff = math_min(baseAlpha, combatCap)

        if S.lastUsingNativeGround then
            alphaState.tgtCanvas = 0
            alphaState.tgtMini   = eff
            alphaState.tgtPins   = math_max(0.35, eff)
        else
            alphaState.tgtCanvas = eff
            alphaState.tgtMini   = combat and math_max(0.45, eff) or 1
            alphaState.tgtPins   = combat and math_max(0.45, eff) or 1
        end
    end

    if immediate then
        alphaState.curCanvas = alphaState.tgtCanvas
        alphaState.curPins   = alphaState.tgtPins
        alphaState.curMini   = alphaState.tgtMini
        apply_alphas_to_widgets()
    end
end

local function approach(cur, tgt, rate)
    local diff = tgt - cur
    if math_abs(diff) <= 0.005 then return tgt end
    return cur + diff * rate
end

local function step_alphas(elapsed)
    if alphaState.curCanvas == alphaState.tgtCanvas
        and alphaState.curPins == alphaState.tgtPins
        and alphaState.curMini == alphaState.tgtMini then
        return
    end
    local rate           = math_min(1, (elapsed or 0.016) * 12)
    alphaState.curCanvas = approach(alphaState.curCanvas, alphaState.tgtCanvas, rate)
    alphaState.curPins   = approach(alphaState.curPins, alphaState.tgtPins, rate)
    alphaState.curMini   = approach(alphaState.curMini, alphaState.tgtMini, rate)
    apply_alphas_to_widgets()
end


local function sync_overlay_ticker()
    local ev = sfui.events
    if not (ev and ev.RegisterUpdate and ev.UnregisterUpdate) then return end
    local shouldRun = S.isActive and not S.panelHidden
    if shouldRun then
        if not perfState.overlayTickReg and I.on_overlay_tick then
            perfState.overlayTickReg = true
            ev.RegisterUpdate("MapOverlay", 0.016, I.on_overlay_tick)
        end
    else
        if perfState.overlayTickReg then
            perfState.overlayTickReg = false
            ev.UnregisterUpdate("MapOverlay")
        end
    end
    if sfui.map then
        if sfui.map.compass and sfui.map.compass.SetExternalDrive then
            sfui.map.compass:SetExternalDrive(shouldRun)
        end
        if sfui.map.pins and sfui.map.pins.SetOverlayDriving then
            sfui.map.pins.SetOverlayDriving(shouldRun)
        end
    end
end

local function refresh_panel_visibility()
    if not S.isActive then return end
    refresh_opt_cache()
    local nextHidden = has_blocking_panel_open()
    if nextHidden ~= S.panelHidden then
        S.panelHidden = nextHidden
        viewCache.dirty = true
        update_effective_alphas(true)
        if apply_pin_mouse_state then
            apply_pin_mouse_state()
        end
        sync_overlay_ticker()
        sync_compass()
        if not S.panelHidden and I.update_view then
            I.update_view(0)
        end
    elseif nextHidden then
        update_effective_alphas(true)
        sync_overlay_ticker()
    end
end

local function hook_ui_panels()
    if not perfState.uiPanelsHooked then
        perfState.uiPanelsHooked = true
    end
    for _, name in ipairs(AUTO_HIDE_PANELS) do
        local f = _G[name]
        if f and not hookedPanels[f] and f.HookScript then
            hookedPanels[f] = true
            f:HookScript("OnShow", refresh_panel_visibility)
            f:HookScript("OnHide", refresh_panel_visibility)
        end
    end
end

-- ── Questie HBD Pin Filter & Mouse/Wheel Control ──────────────────────────────
local function get_questie_hbd_pins()
    local loader = _G.QuestieLoader
    if not loader or not loader.ImportModule then
        perfState.cachedHbdLoader = nil
        perfState.cachedHbdPins = nil
        return nil
    end
    if perfState.cachedHbdLoader == loader and perfState.cachedHbdPins ~= nil then
        return perfState.cachedHbdPins
    end
    if loader._modules and not loader._modules["HBDPins"] then
        return nil
    end
    local ok, mod = pcall(loader.ImportModule, loader, "HBDPins")
    if ok and type(mod) == "table" then
        perfState.cachedHbdLoader = loader
        perfState.cachedHbdPins = mod
        return mod
    end
    return nil
end

local function is_questie_pins_active()
    local q = _G.Questie
    if not (q and q.started) then return false end
    local prof = q.db and q.db.profile
    if prof and prof.enableMiniMapIcons == false then return false end
    return get_questie_hbd_pins() ~= nil
end

local function is_questie_pin_active(pin)
    if pin.isManualIcon then return false end
    local d = pin.data
    if type(d) ~= "table" then return true end
    local t = d.Type
    return (t == "complete" or t == "monster" or t == "object" or t == "item" or t == "event")
end

local function hide_questie_pin(pin)
    if not pin then return end
    if pin.FakeHide then
        if not pin.hidden then
            overlayHiddenQuestiePins[pin] = pin.data or true
            pin:FakeHide()
        end
    elseif pin.SetAlpha then
        overlayHiddenQuestiePins[pin] = true
        pin:SetAlpha(0)
    end
end

local function restore_questie_pin(pin, savedData)
    if not pin then return end
    if pin.FakeShow then
        if (savedData == true or pin.data == savedData) and pin.hidden then
            local keepHidden = (pin.ShouldBeHidden and pin:ShouldBeHidden()) or false
            if not keepHidden then
                pin:FakeShow()
            end
        end
    elseif pin.SetAlpha then
        pin:SetAlpha(1)
    end
end

local function sync_questie_hbd_filter(filterMode, fullScan)
    local hbdMouseApplied = perfState.hbdMouseApplied
    if filterMode == "restore" then
        for pin, savedData in pairs(overlayHiddenQuestiePins) do
            restore_questie_pin(pin, savedData)
            if pin and pin.EnableMouse and hbdMouseApplied[pin] ~= true and can_modify_region(pin) then
                pin:EnableMouse(true)
                hbdMouseApplied[pin] = true
            end
            overlayHiddenQuestiePins[pin] = nil
        end
        S.hbdFilterModeApplied = "restore"
        S.hbdFilterDirty = false
        return
    end

    local hbdPins = get_questie_hbd_pins()
    if not hbdPins then
        S.hbdFilterModeApplied = filterMode
        S.hbdFilterDirty = false
        return
    end

    if S.hbdFilterModeApplied ~= filterMode then
        fullScan = true
        S.hbdFilterModeApplied = filterMode
    end

    if filterMode == "hide_all" then
        local src = fullScan and hbdPins.minimapPins or (hbdPins.activeMinimapPins or hbdPins.minimapPins)
        if src then
            for pin in pairs(src) do
                hide_questie_pin(pin)
            end
        end
    elseif filterMode == "active_only" then
        local altOpt = get_opt("overlay_alt_interactive") ~= false
        local interactive = (not S.isActive) or (altOpt and is_alt_down_clean() and not S.panelHidden)
        if fullScan then
            for pin, savedData in pairs(overlayHiddenQuestiePins) do
                if pin.data ~= savedData and savedData ~= true then
                    overlayHiddenQuestiePins[pin] = nil
                elseif is_questie_pin_active(pin) then
                    restore_questie_pin(pin, savedData)
                    overlayHiddenQuestiePins[pin] = nil
                end
            end
        end
        local src = fullScan and hbdPins.minimapPins or (hbdPins.activeMinimapPins or hbdPins.minimapPins)
        if src then
            for pin in pairs(src) do
                if not is_questie_pin_active(pin) then
                    hide_questie_pin(pin)
                elseif not pin.hidden and pin.EnableMouse and hbdMouseApplied[pin] ~= interactive and can_modify_region(pin) then
                    pin:EnableMouse(interactive)
                    hbdMouseApplied[pin] = interactive
                end
            end
        end
    end

    S.hbdFilterDirty = false
end

local function handle_overlay_wheel(_, delta)
    if not (S.isActive and (get_opt("overlay_alt_interactive") ~= false) and is_alt_down_clean() and not S.panelHidden) then
        return
    end
    local step = (delta and delta > 0) and 1 or -1
    local rawShift = IsShiftKeyDown and IsShiftKeyDown()
    local shiftNow = (not is_secret(rawShift)) and (rawShift and true or false) or false

    if shiftNow then
        local key = S.lastUsingNativeGround and "overlay_instance_alpha" or "overlay_alpha"
        local cur = get_opt(key) or (S.lastUsingNativeGround and 0.35 or 0.85)
        local nxt = math_max(0.15, math_min(1.0, round_num(cur + step * 0.05, 2)))
        if _G.SfuiDB then
            _G.SfuiDB[key] = nxt
            refresh_opt_cache()
        end
        viewCache.dirty = true
        update_effective_alphas(true)
    else
        local curZ = get_opt("overlay_zoom") or 1
        local nxtZ = math_max(0, math_min(5, math_floor(curZ + 0.5) + step))
        if _G.SfuiDB then
            _G.SfuiDB.overlay_zoom = nxtZ
            refresh_opt_cache()
        end
        if Minimap and Minimap.SetZoom then
            Minimap:SetZoom(nxtZ)
        end
        viewCache.dirty = true
        if I.update_view then
            I.update_view(0)
        end
    end
end

local function is_generic_minimap_pin(ch, hbdMap)
    if not ch or (ch.IsForbidden and ch:IsForbidden()) then
        return false
    end
    if ch == _G.MinimapBackdrop or ch == _G.HybridMinimap or ch == _G.sfuiMinimapPinsContainer then
        return false
    end
    if Minimap and (ch == Minimap.ZoomIn or ch == Minimap.ZoomOut or ch == Minimap.ZoomHitArea) then
        return false
    end
    local name = ch.GetName and ch:GetName()
    if type(name) == "string" and name:find("^sfui") then
        return false
    end
    if hbdMap and hbdMap[ch] ~= nil then
        return false
    end
    return (ch.IsObjectType and ch:IsObjectType("Button"))
        or (ch.GetScript and ch:GetScript("OnEnter") ~= nil)
end

local function trigger_minimap_native_hover()
    if not (Minimap and Minimap.IsShown and Minimap:IsShown() and Minimap.IsMouseOver and Minimap:IsMouseOver()) then
        return
    end
    local me = Minimap.GetScript and Minimap:GetScript("OnEnter")
    if me then
        me(Minimap)
        local ou = Minimap.GetScript and Minimap:GetScript("OnUpdate")
        if ou then
            ou(Minimap, 0)
        end
    end
    if Minimap.ZoomIn and Minimap.ZoomIn.Hide then Minimap.ZoomIn:Hide() end
    if Minimap.ZoomOut and Minimap.ZoomOut.Hide then Minimap.ZoomOut:Hide() end
end

local function trigger_hovered_pin_on_enter(hbdPins, genericCount)
    for _, btn in ipairs(activePinButtons) do
        if btn and btn.IsShown and btn:IsShown() and btn.IsMouseOver and btn:IsMouseOver() then
            if I.pin_on_enter then
                I.pin_on_enter(btn)
                return true
            end
        end
    end
    if sfui.map and sfui.map.pins and sfui.map.pins.TriggerHoveredMinimapPinEnter
        and sfui.map.pins.TriggerHoveredMinimapPinEnter() then
        return true
    end
    if hbdPins then
        local src = hbdPins.activeMinimapPins or hbdPins.minimapPins
        if src then
            for pin in pairs(src) do
                if pin and not pin.hidden and pin.IsShown and pin:IsShown()
                    and pin.IsMouseOver and pin:IsMouseOver() then
                    local onEnter = pin.GetScript and pin:GetScript("OnEnter")
                    if onEnter then
                        onEnter(pin)
                        return true
                    end
                end
            end
        end
    end
    if genericCount and genericCount > 0 then
        local list = perfState.genericChildren
        for i = 1, genericCount do
            local ch = list[i]
            if ch and ch.IsShown and ch:IsShown() and ch.IsMouseOver and ch:IsMouseOver() then
                local onEnter = ch.GetScript and ch:GetScript("OnEnter")
                if onEnter then
                    onEnter(ch)
                    return true
                end
            end
        end
    end
    return false
end

local function apply_generic_children_mouse(hbdMap, interactive, collectHover, n, ...)
    local blocked = false
    local count = 0
    local list = perfState.genericChildren
    for i = 1, n do
        local ch = select(i, ...)
        if is_generic_minimap_pin(ch, hbdMap) then
            if collectHover then
                count = count + 1
                list[count] = ch
            end
            if ch.EnableMouse then
                if can_modify_region(ch) then
                    ch:EnableMouse(interactive)
                else
                    blocked = true
                end
            end
        end
    end
    for i = count + 1, perfState.genericChildrenN do
        list[i] = nil
    end
    perfState.genericChildrenN = count
    return blocked, count
end

apply_pin_mouse_state = function(force)
    local altOpt = get_opt("overlay_alt_interactive") ~= false
    local altNow = is_alt_down_clean()
    local overlayInteractive = (S.isActive and altOpt and altNow and not S.panelHidden) and true or false
    local becameInteractive = overlayInteractive and not S.lastOverlayInteractive
    local leftInteractive = S.lastOverlayInteractive and not overlayInteractive
    local interactive = (not S.isActive) or overlayInteractive
    local wheelActive = overlayInteractive

    if not force and not pendingMouseSync
        and perfState.lastAppliedActive == S.isActive
        and perfState.lastAppliedInter == interactive
        and perfState.lastAppliedWheel == wheelActive
        and S.lastOverlayInteractive == overlayInteractive then
        return false
    end

    S.lastOverlayInteractive = overlayInteractive
    local blocked = false

    if Minimap then
        if can_modify_region(Minimap) then
            if not S.isActive then
                if Minimap.EnableMouse then Minimap:EnableMouse(true) end
                if Minimap.SetMouseClickEnabled then Minimap:SetMouseClickEnabled(true) end
                if Minimap.SetMouseMotionEnabled then Minimap:SetMouseMotionEnabled(true) end
            elseif overlayInteractive then
                if Minimap.SetMouseClickEnabled and Minimap.SetMouseMotionEnabled then
                    Minimap:SetMouseClickEnabled(false)
                    Minimap:SetMouseMotionEnabled(true)
                elseif Minimap.EnableMouseMotion then
                    if Minimap.EnableMouse then Minimap:EnableMouse(false) end
                    Minimap:EnableMouseMotion(true)
                elseif Minimap.EnableMouse then
                    Minimap:EnableMouse(true)
                end
            else
                if leftInteractive then
                    local ml = Minimap.GetScript and Minimap:GetScript("OnLeave")
                    if ml then ml(Minimap) end
                    if Minimap.SetScript and Minimap.GetScript and Minimap:GetScript("OnUpdate") then
                        Minimap:SetScript("OnUpdate", nil)
                    end
                end
                if Minimap.EnableMouse then Minimap:EnableMouse(false) end
                if Minimap.SetMouseClickEnabled then Minimap:SetMouseClickEnabled(false) end
                if Minimap.SetMouseMotionEnabled then Minimap:SetMouseMotionEnabled(false) end
            end
        else
            blocked = true
        end
    end

    local hbdPins = get_questie_hbd_pins()
    local hbdMap = hbdPins and hbdPins.minimapPins
    if hbdMap then
        local hbdMouseApplied = perfState.hbdMouseApplied
        for pin in pairs(hbdMap) do
            if pin and pin.EnableMouse then
                if force or hbdMouseApplied[pin] ~= interactive then
                    if can_modify_region(pin) then
                        pin:EnableMouse(interactive)
                        hbdMouseApplied[pin] = interactive
                    else
                        blocked = true
                    end
                end
            end
        end
    end

    if sfui.map and sfui.map.pins and sfui.map.pins.SetMinimapPinsMouseEnabled then
        sfui.map.pins.SetMinimapPinsMouseEnabled(interactive)
    end

    for _, btn in ipairs(activePinButtons) do
        if btn then
            if btn.EnableMouse and btn._mouseEnabled ~= interactive then
                btn._mouseEnabled = interactive
                btn:EnableMouse(interactive)
            end
            if btn.EnableMouseWheel and btn._wheelEnabled ~= wheelActive then
                btn._wheelEnabled = wheelActive
                btn:EnableMouseWheel(wheelActive)
            end
        end
    end

    local genericCount = 0
    if Minimap and Minimap.GetChildren then
        local chBlocked, chCount = apply_generic_children_mouse(hbdMap, interactive, S.isActive and becameInteractive,
            select("#", Minimap:GetChildren()), Minimap:GetChildren())
        if chBlocked then blocked = true end
        genericCount = chCount
    end

    if wheelCatcher and wheelCatcher.EnableMouseWheel and wheelCatcher._wheelEnabled ~= wheelActive then
        if can_modify_region(wheelCatcher) then
            wheelCatcher._wheelEnabled = wheelActive
            wheelCatcher:EnableMouseWheel(wheelActive)
        else
            blocked = true
        end
    end

    if S.isActive and becameInteractive then
        if not trigger_hovered_pin_on_enter(hbdPins, genericCount) then
            trigger_minimap_native_hover()
        end
    elseif leftInteractive then
        if sfui.common and sfui.common.hide_tooltip then
            sfui.common.hide_tooltip()
        end
        if _G.GameTooltip and _G.GameTooltip.IsShown and _G.GameTooltip:IsShown() then
            _G.GameTooltip:Hide()
        end
    end

    pendingMouseSync = blocked
    if not blocked then
        perfState.lastAppliedActive = S.isActive
        perfState.lastAppliedInter = interactive
        perfState.lastAppliedWheel = wheelActive
    else
        perfState.lastAppliedActive = nil
        QueueCombatSync()
    end
    return true
end

local function force_hbd_reposition()
    local hbdPins = get_questie_hbd_pins()
    if hbdPins and Minimap then
        if hbdPins.SetMinimapObject then
            hbdPins:SetMinimapObject(Minimap)
        elseif hbdPins.UpdateMinimapPins then
            hbdPins:UpdateMinimapPins(true)
        end
    end
    if sfui.map and sfui.map.pins and sfui.map.pins.RequestMinimapRefresh then
        sfui.map.pins.RequestMinimapRefresh(0)
    end
end

-- ── Minimap CVar & Surround Sync ──────────────────────────────────────────────
local function get_rotate_cvar()
    local rv = (sfui.common and sfui.common.get_cvar and sfui.common.get_cvar("rotateMinimap"))
        or (_G.C_CVar and _G.C_CVar.GetCVar and _G.C_CVar.GetCVar("rotateMinimap"))
        or (GetCVar and GetCVar("rotateMinimap"))
    if rv == nil or is_secret(rv) or type(rv) ~= "string" then
        if _G.CVarCallbackRegistry and _G.CVarCallbackRegistry.GetCVarValueBool then
            local b = _G.CVarCallbackRegistry:GetCVarValueBool("rotateMinimap")
            if not is_secret(b) then
                return b and "1" or "0"
            end
        end
        return "0"
    end
    return rv
end

-- Direct CVar write so rotateMinimap still switches immediately in combat lockdown.
local function set_rotate_cvar(val)
    perfState.rotateMinimap = (val == "1")
    if _G.C_CVar and _G.C_CVar.SetCVar then
        _G.C_CVar.SetCVar("rotateMinimap", val)
    elseif SetCVar then
        SetCVar("rotateMinimap", val)
    end
end

local function sync_rotate_cvar(wantRotate)
    if wantRotate then
        if savedRotate == nil and (_G.SfuiDB == nil or _G.SfuiDB._overlaySavedRotate == nil) then
            local cur = get_rotate_cvar()
            savedRotate = cur
            if _G.SfuiDB then
                _G.SfuiDB._overlaySavedRotate = cur
            end
        end
        local cur = get_rotate_cvar()
        perfState.rotateMinimap = (cur == "1")
        if cur ~= "1" then
            set_rotate_cvar("1")
        end
    else
        local restore = savedRotate or (_G.SfuiDB and _G.SfuiDB._overlaySavedRotate)
        if restore ~= nil then
            savedRotate = nil
            if _G.SfuiDB then
                _G.SfuiDB._overlaySavedRotate = nil
            end
            local cur = get_rotate_cvar()
            if cur ~= restore then
                set_rotate_cvar(restore)
            else
                perfState.rotateMinimap = (cur == "1")
            end
        else
            perfState.rotateMinimap = (get_rotate_cvar() == "1")
        end
    end
end

local function sync_blob_rings(suppress)
    if not Minimap then return end
    local ringA = suppress and 0 or 1
    local fillA = suppress and 0 or 0.3
    if Minimap.SetQuestBlobRingAlpha then Minimap:SetQuestBlobRingAlpha(ringA) end
    if Minimap.SetQuestBlobInsideAlpha then Minimap:SetQuestBlobInsideAlpha(fillA) end
    if Minimap.SetQuestBlobOutsideAlpha then Minimap:SetQuestBlobOutsideAlpha(fillA) end
    if Minimap.SetArchBlobRingAlpha then Minimap:SetArchBlobRingAlpha(ringA) end
end

local function nudge_minimap_zoom()
    if S.nudgingZoom or not (Minimap and Minimap.GetZoom and Minimap.SetZoom) then
        return
    end
    local z = Minimap:GetZoom()
    if is_secret(z) or type(z) ~= "number" then
        return
    end
    S.nudgingZoom = true
    local altZ = (z > 0) and (z - 1) or 1
    Minimap:SetZoom(altZ)
    Minimap:SetZoom(z)
    S.nudgingZoom = false
end

local function sync_ground_textures(suppress)
    local wantDraw = not (suppress and true or false)
    local cMini = _G.C_Minimap
    local curDraw = cMini and cMini.GetDrawGroundTextures and cMini.GetDrawGroundTextures()
    if is_secret(curDraw) or type(curDraw) ~= "boolean" then
        curDraw = nil
    end
    if S.groundSuppressed == (not wantDraw) and (curDraw == nil or curDraw == wantDraw) then
        return false
    end
    local wasSuppressed = (S.groundSuppressed == true) or (curDraw == false)
    S.groundSuppressed = not wantDraw
    if cMini and cMini.SetDrawGroundTextures then
        cMini.SetDrawGroundTextures(wantDraw)
    end
    if wantDraw and wasSuppressed then
        nudge_minimap_zoom()
    end
    return true
end

-- ── Frame Holder, Mover & Canvas Layout ───────────────────────────────────────
local function ensure_holder()
    if holderFrame then return end
    holderFrame = CreateFrame("Frame", "sfui_MapOverlayHolder", UIParent)
    holderFrame:SetSize(220, 220)
    holderFrame:EnableMouse(false)
    holderFrame:SetPoint("CENTER", UIParent, "CENTER", get_opt("overlay_x") or 0, get_opt("overlay_y") or 0)
end

local function apply_holder_position()
    if not holderFrame or not can_modify_region(holderFrame) then return end
    local ox = get_opt("overlay_x") or 0
    local oy = get_opt("overlay_y") or 0
    holderFrame:ClearAllPoints()
    holderFrame:SetPoint("CENTER", UIParent, "CENTER", ox, oy)
end

local function register_mover()
    if moverRegistered or not (sfui.movers and sfui.movers.Register) then return end
    ensure_holder()
    moverRegistered = true
    sfui.movers.Register(holderFrame, {
        key = "map_overlay",
        label = "minimap overlay",
        preferredPoint = "CENTER",
        customSize = function()
            local s = math_min(get_opt("overlay_size") or 560, 260)
            return s, s
        end,
        getPoint = function()
            return "CENTER", UIParent, "CENTER", get_opt("overlay_x") or 0, get_opt("overlay_y") or 0
        end,
        setPoint = function(_, _, _, x, y)
            if _G.SfuiDB then
                _G.SfuiDB.overlay_x = round_num(x or 0, 0)
                _G.SfuiDB.overlay_y = round_num(y or 0, 0)
            end
            apply_holder_position()
            overlay:RefreshLayout()
        end,
        resetPosition = function()
            if _G.SfuiDB then
                _G.SfuiDB.overlay_x = 0
                _G.SfuiDB.overlay_y = 0
            end
            apply_holder_position()
            overlay:RefreshLayout()
        end,
        isEnabled = function() return true end,
    })
end

local function ensure_frames()
    ensure_holder()
    if S.canvasFrame then return end

    S.canvasFrame = CreateFrame("Frame", "sfui_MapOverlayCanvas", UIParent)
    S.canvasFrame:SetFrameStrata("LOW")
    S.canvasFrame:SetFrameLevel(6)
    S.canvasFrame:EnableMouse(false)
    S.canvasFrame:SetClipsChildren(true)
    S.canvasFrame:Hide()

    S.radialMask = S.canvasFrame:CreateMaskTexture()
    S.radialMask:SetAllPoints(S.canvasFrame)
    S.radialMask:SetTexture(MASK_PATH, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")

    wheelCatcher = CreateFrame("Frame", "sfui_MapOverlayWheel", UIParent)
    wheelCatcher:SetFrameStrata("LOW")
    wheelCatcher:SetFrameLevel(5)
    wheelCatcher:SetAllPoints(S.canvasFrame)
    wheelCatcher:EnableMouse(false)
    wheelCatcher:EnableMouseWheel(false)
    wheelCatcher:SetScript("OnMouseWheel", handle_overlay_wheel)
    wheelCatcher:Hide()

    S.pinFrame = CreateFrame("Frame", "sfui_MapOverlayPins", UIParent)
    S.pinFrame:SetFrameStrata("LOW")
    S.pinFrame:SetFrameLevel(14)
    S.pinFrame:EnableMouse(false)
    S.pinFrame:SetClipsChildren(true)
    S.pinFrame:Hide()
end

local function refresh_canvas_layout()
    if not S.canvasFrame then return end
    apply_holder_position()

    local sz = get_opt("overlay_size") or 560
    S.canvasFrame:ClearAllPoints()
    S.canvasFrame:SetPoint("CENTER", holderFrame, "CENTER", 0, 0)
    S.canvasFrame:SetSize(sz, sz)

    if S.pinFrame then
        S.pinFrame:ClearAllPoints()
        S.pinFrame:SetPoint("CENTER", holderFrame, "CENTER", 0, 0)
        S.pinFrame:SetSize(sz, sz)
    end

    viewCache.dirty = true
    update_effective_alphas(true)

    if S.isActive and Minimap then
        if can_modify_region(Minimap) then
            Minimap:ClearAllPoints()
            Minimap:SetPoint("CENTER", S.canvasFrame, "CENTER", 0, 0)
            Minimap:SetSize(sz, sz)
            force_hbd_reposition()
        else
            pendingCombatSync = true
            QueueCombatSync()
        end
    end
end

local function hook_hybrid_minimap()
    if hybridHooked then return end
    local hybrid = _G.HybridMinimap
    if not hybrid or not hybrid.HookScript then return end
    hybridHooked = true
    hybrid:HookScript("OnShow", function(self)
        if S.isActive then
            self:SetAlpha(0)
            S.groundSuppressed = nil
            sync_ground_textures(not S.lastUsingNativeGround)
            if _G.C_Minimap and _G.C_Minimap.SetIgnoreRotateMinimap then
                _G.C_Minimap.SetIgnoreRotateMinimap(false)
            end
        end
    end)
    hybrid:HookScript("OnHide", function()
        if S.isActive then
            S.groundSuppressed = nil
            sync_ground_textures(not S.lastUsingNativeGround)
        end
    end)
end

local function hook_zoom_button(zb)
    if zb and zb.HookScript then
        zb:HookScript("OnShow", function(self)
            if S.isActive and self.Hide then
                self:Hide()
            end
        end)
    end
end

local function hook_minimap_zoom_buttons()
    if zoomButtonsHooked or not Minimap then return end
    if Minimap.ZoomIn or Minimap.ZoomOut then
        zoomButtonsHooked = true
    end
    hook_zoom_button(Minimap.ZoomIn)
    hook_zoom_button(Minimap.ZoomOut)
end

local function apply_zoom_button_surround(zb, active)
    if not zb then return end
    if zb.SetAlpha then zb:SetAlpha(active and 0 or 1) end
    if active and zb.Hide then zb:Hide() end
    if zb.EnableMouse and can_modify_region(zb) then
        zb:EnableMouse(not active)
    end
end

local function suppress_blizzard_surround(active)
    hook_minimap_zoom_buttons()

    local a = active and 0 or 1
    for i = 1, #SURROUND_GLOBAL_KEYS do
        local f = _G[SURROUND_GLOBAL_KEYS[i]]
        if f then
            if f.SetAlpha then f:SetAlpha(a) end
            if active and f.EnableMouse and can_modify_region(f) then
                f:EnableMouse(false)
            end
        end
    end
    local diel = _G.MinimapCluster and _G.MinimapCluster.DielFrame
    if diel then
        if diel.SetAlpha then diel:SetAlpha(a) end
        if active and diel.EnableMouse and can_modify_region(diel) then
            diel:EnableMouse(false)
        end
    end

    if Minimap then
        apply_zoom_button_surround(Minimap.ZoomIn, active)
        apply_zoom_button_surround(Minimap.ZoomOut, active)
        if Minimap.ZoomHitArea then
            if Minimap.ZoomHitArea.SetAlpha then Minimap.ZoomHitArea:SetAlpha(a) end
            if Minimap.ZoomHitArea.EnableMouse and can_modify_region(Minimap.ZoomHitArea) then
                Minimap.ZoomHitArea:EnableMouse(not active)
            end
        end
    end

    local mb = _G.MinimapBackdrop
    if mb then
        if active and mb.EnableMouse and can_modify_region(mb) then
            mb:EnableMouse(false)
        end
        if mb.ExternalEventURLButton then
            if mb.ExternalEventURLButton.SetAlpha then
                mb.ExternalEventURLButton:SetAlpha(active and 0 or 1)
            end
            if mb.ExternalEventURLButton.EnableMouse and can_modify_region(mb.ExternalEventURLButton) then
                mb.ExternalEventURLButton:EnableMouse(not active)
            end
        end
    end

    if _G.HybridMinimap then
        hook_hybrid_minimap()
        if _G.HybridMinimap.SetAlpha then
            _G.HybridMinimap:SetAlpha(active and 0 or 1)
        end
    end
end

local function apply_overlay_mask()
    if not (Minimap and Minimap.SetMaskTexture) then return end
    if sfui.map and sfui.map.square then
        sfui.map.square._internalMaskChange = true
    end
    pcall(Minimap.SetMaskTexture, Minimap, MASK_PATH)
    if sfui.map and sfui.map.square then
        sfui.map.square._internalMaskChange = nil
    end
    suppress_blizzard_surround(true)
end

local function hook_minimap_cluster()
    if clusterHooked then return end
    local cluster = _G.MinimapCluster
    if not cluster or not cluster.UpdateMinimapConfig or not _G.hooksecurefunc then return end
    clusterHooked = true
    _G.hooksecurefunc(cluster, "UpdateMinimapConfig", function()
        if S.isActive and not perfState.refreshingLayout and not perfState.inTransition then
            apply_overlay_mask()
            refresh_canvas_layout()
        end
    end)
end

local function restore_corner_minimap_immediate()
    local isSquare = sfui.map and sfui.map.square and sfui.map.square.IsEnabled and sfui.map.square:IsEnabled()
    local holder = sfui.minimap and sfui.minimap.Holder
    local w = (holder and holder.GetWidth and holder:GetWidth() and holder:GetWidth() > 0 and holder:GetWidth())
        or (_G.SfuiDB and _G.SfuiDB.minimap_width)
        or 220
    local h = (holder and holder.GetHeight and holder:GetHeight() and holder:GetHeight() > 0 and holder:GetHeight())
        or (_G.SfuiDB and _G.SfuiDB.minimap_height)
        or 220

    if Minimap and Minimap.SetMaskTexture then
        if sfui.map and sfui.map.square then
            sfui.map.square._internalMaskChange = true
        end
        if isSquare then
            local ok = pcall(Minimap.SetMaskTexture, Minimap, "SquareMask")
            if not ok then
                ok = pcall(Minimap.SetMaskTexture, Minimap, 130937)
                if not ok then
                    pcall(Minimap.SetMaskTexture, Minimap, "Interface\\ChatFrame\\ChatFrameBackground")
                end
            end
        elseif sfui.isCamelot and _G.MinimapCluster and _G.MinimapCluster.UpdateMinimapConfig then
            _G.MinimapCluster:UpdateMinimapConfig()
        else
            local ok = pcall(Minimap.SetMaskTexture, Minimap, "ui-hud-minimap-frame-generic-mask")
            if not ok then
                pcall(Minimap.SetMaskTexture, Minimap, "Interface\\CharacterFrame\\TempPortraitAlphaMask")
            end
        end
        if sfui.map and sfui.map.square then
            sfui.map.square._internalMaskChange = nil
        end
    end

    if Minimap and holder and can_modify_region(Minimap) then
        if isSquare then
            Minimap:ClearAllPoints()
            Minimap:SetPoint("CENTER", holder, "CENTER", 0, 0)
            Minimap:SetSize(w, h)
            if _G.sfui_SquareMinimapBackdrop then
                _G.sfui_SquareMinimapBackdrop:SetAlpha(1)
                _G.sfui_SquareMinimapBackdrop:Show()
            end
            if _G.sfui_SquareMinimapBronzeOverlay then
                _G.sfui_SquareMinimapBronzeOverlay:SetAlpha(1)
                _G.sfui_SquareMinimapBronzeOverlay:SetShown(_G.SfuiDB and _G.SfuiDB.minimap_square_bronze == true or
                false)
            end
            if _G.MinimapCompassTexture then _G.MinimapCompassTexture:SetAlpha(0) end
            if _G.MinimapCompassTextureUnderlay then _G.MinimapCompassTextureUnderlay:SetAlpha(0) end
            if _G.MinimapCluster and _G.MinimapCluster.DielFrame then _G.MinimapCluster.DielFrame:SetAlpha(0) end
        else
            local baseScale = w / 220
            local scale = (baseScale > 0.2) and baseScale or 1.0
            local aperture = 192 * scale
            local offX = 4 * scale
            local offY = -4 * scale
            Minimap:ClearAllPoints()
            Minimap:SetPoint("CENTER", holder, "CENTER", -offX, -offY)
            Minimap:SetSize(aperture, aperture)
            if _G.sfui_SquareMinimapBackdrop then _G.sfui_SquareMinimapBackdrop:Hide() end
            if _G.sfui_SquareMinimapBronzeOverlay then _G.sfui_SquareMinimapBronzeOverlay:Hide() end
        end
    elseif Minimap and not can_modify_region(Minimap) then
        pendingCombatSync = true
        QueueCombatSync()
    end
end

local function apply_minimap_state()
    pendingCombatSync = false
    ensure_frames()

    if S.isActive then
        hook_minimap_cluster()
        hook_ui_panels()
        sync_rotate_cvar(get_opt("overlay_rotate") ~= false)
        sync_blob_rings(true)

        S.lastUsingNativeGround = false
        S.hbdFilterDirty = true
        S.panelHidden = has_blocking_panel_open()
        viewCache.dirty = true

        if Minimap then
            if savedZoom == nil and Minimap.GetZoom then
                savedZoom = Minimap:GetZoom()
            end
            if Minimap.SetZoom then
                local targetZoom = math_max(0, math_min(5, math_floor((get_opt("overlay_zoom") or 1) + 0.5)))
                Minimap:SetZoom(targetZoom)
            end
            if can_modify_region(Minimap) then
                if Minimap.SetFixedFrameStrata then Minimap:SetFixedFrameStrata(false) end
                if Minimap.SetFixedFrameLevel then Minimap:SetFixedFrameLevel(false) end
                if Minimap.GetParent and Minimap:GetParent() ~= UIParent then
                    Minimap:SetParent(UIParent)
                end
                Minimap:SetFrameStrata("LOW")
                Minimap:SetFrameLevel(10)
                if Minimap.EnableMouse then Minimap:EnableMouse(false) end
                if Minimap.EnableMouseWheel then Minimap:EnableMouseWheel(false) end
            else
                pendingCombatSync = true
                QueueCombatSync()
            end
            apply_overlay_mask()
        else
            suppress_blizzard_surround(true)
        end

        S.groundSuppressed = nil
        if _G.C_Minimap and _G.C_Minimap.SetIgnoreRotateMinimap then
            _G.C_Minimap.SetIgnoreRotateMinimap(false)
        end

        S.canvasFrame:Show()
        if wheelCatcher then wheelCatcher:Show() end
        refresh_canvas_layout()
    else
        S.canvasFrame:Hide()
        if wheelCatcher then wheelCatcher:Hide() end
        S.pinFrame:Hide()
        sync_rotate_cvar(false)
        sync_questie_hbd_filter("restore", true)
        suppress_blizzard_surround(false)
        sync_blob_rings(false)
        S.groundSuppressed = nil
        S.lastUsingNativeGround = false
        S.panelHidden = false
        alphaState.appCanvas, alphaState.appMini, alphaState.appPins = nil, nil, nil
        update_effective_alphas(true)

        local hybridShown = (_G.HybridMinimap and _G.HybridMinimap.IsShown and _G.HybridMinimap:IsShown())
        if _G.C_Minimap and _G.C_Minimap.SetDrawGroundTextures then
            _G.C_Minimap.SetDrawGroundTextures(not hybridShown)
        end
        if _G.C_Minimap and _G.C_Minimap.SetIgnoreRotateMinimap then
            _G.C_Minimap.SetIgnoreRotateMinimap(hybridShown and true or false)
        end

        if Minimap then
            if Minimap.SetAlpha then Minimap:SetAlpha(1) end
            if savedZoom ~= nil and Minimap.SetZoom then
                Minimap:SetZoom(savedZoom)
                savedZoom = nil
            end
            if can_modify_region(Minimap) then
                if Minimap.EnableMouse then Minimap:EnableMouse(true) end
                if Minimap.EnableMouseWheel then Minimap:EnableMouseWheel(true) end
            else
                pendingCombatSync = true
                QueueCombatSync()
            end
        end

        if InCombatLockdown and InCombatLockdown() then
            restore_corner_minimap_immediate()
        end

        if sfui.map and sfui.map.square and sfui.map.square.Apply then
            sfui.map.square:Apply()
        elseif sfui.minimap and sfui.minimap.update_position then
            sfui.minimap.update_position()
        end
    end

    if sfui.minimap and sfui.minimap.refresh then
        sfui.minimap.refresh()
    end
    apply_pin_mouse_state()
    force_hbd_reposition()
end

FlushCombatSync = function()
    if pendingCombatSync then
        apply_minimap_state()
    elseif pendingMouseSync then
        apply_pin_mouse_state()
    end
end

QueueCombatSync = function()
    if InCombatLockdown and InCombatLockdown() and sfui.safety and sfui.safety.DeferOutOfCombat then
        sfui.safety.DeferOutOfCombat("overlay_combat_sync", sfui.safety.OOC_P1, FlushCombatSync)
    end
end

-- ── Player State, Waypoint & Corpse Navigation Targets ────────────────────────

-- ── Shared Internal Exports ───────────────────────────────────────────────────
I.is_secret                = is_secret
I.ZOOM_RADII_OUTDOOR       = ZOOM_RADII_OUTDOOR
I.ZOOM_RADII_INDOOR        = ZOOM_RADII_INDOOR
I.CHEVRON_PATH             = CHEVRON_PATH
I.ICON_QUEST_TURNIN        = ICON_QUEST_TURNIN
I.ICON_OBJECTIVE           = ICON_OBJECTIVE
I.ICON_BOSS                = ICON_BOSS
I.ICON_PORTAL              = ICON_PORTAL
I.is_alt_down_clean        = is_alt_down_clean
I.sync_compass             = sync_compass
I.refresh_opt_cache        = refresh_opt_cache
I.ensure_db                = ensure_db
I.get_opt                  = get_opt
I.get_map_data             = get_map_data
I.ensure_data_indices      = ensure_data_indices
I.ensure_map_pack_loaded   = ensure_map_pack_loaded
I.in_combat_now            = in_combat_now
I.is_dead_or_ghost_now     = is_dead_or_ghost_now
I.has_blocking_panel_open  = has_blocking_panel_open
I.step_alphas              = step_alphas
I.sync_overlay_ticker      = sync_overlay_ticker
I.refresh_panel_visibility = refresh_panel_visibility
I.hook_ui_panels           = hook_ui_panels
I.is_questie_pins_active   = is_questie_pins_active
I.sync_questie_hbd_filter  = sync_questie_hbd_filter
I.handle_overlay_wheel     = handle_overlay_wheel
I.trigger_minimap_native_hover = trigger_minimap_native_hover
I.get_rotate_cvar          = get_rotate_cvar
I.sync_rotate_cvar         = sync_rotate_cvar
I.sync_blob_rings          = sync_blob_rings
I.nudge_minimap_zoom       = nudge_minimap_zoom
I.sync_ground_textures     = sync_ground_textures
I.ensure_holder            = ensure_holder
I.apply_holder_position    = apply_holder_position
I.register_mover           = register_mover
I.apply_overlay_mask       = apply_overlay_mask
I.hook_minimap_cluster     = hook_minimap_cluster
I.suppress_blizzard_surround = suppress_blizzard_surround
I.refresh_canvas_layout    = refresh_canvas_layout
I.apply_minimap_state      = apply_minimap_state
I.update_effective_alphas  = update_effective_alphas
I.apply_pin_mouse_state    = apply_pin_mouse_state
I.tilePool                 = tilePool
I.activeTiles              = activeTiles
I.pinPool                  = pinPool
I.activePinButtons         = activePinButtons
I.directPinCache           = directPinCache
I.instPinCache             = instPinCache
I.perfState                = perfState
I.tileScratch              = tileScratch
I.alphaState               = alphaState
I.navTargets               = navTargets
I.viewCache                = viewCache
I._debugInfo               = _debugInfo
