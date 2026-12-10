local _, _ = ...
sfui = sfui or {}
sfui.map = sfui.map or {}
sfui.map.overlay = sfui.map.overlay or {}

if sfui.isRetail then return end

local overlay            = sfui.map.overlay
local I                  = overlay._internal
local S                  = I.state

local _G                 = _G
local CreateFrame        = _G.CreateFrame
local C_Timer            = _G.C_Timer
local Minimap            = _G.Minimap
local UnitPosition       = _G.UnitPosition
local IsIndoors          = _G.IsIndoors
local IsInInstance       = _G.IsInInstance
local GetInstanceInfo    = _G.GetInstanceInfo
local GetTime            = _G.GetTime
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
local ipairs, pairs, type, tostring, tonumber = ipairs, pairs, type, tostring, tonumber

local is_secret          = I.is_secret
local CHEVRON_PATH       = I.CHEVRON_PATH
local ICON_OBJECTIVE     = I.ICON_OBJECTIVE
local ICON_BOSS          = I.ICON_BOSS
local ICON_PORTAL        = I.ICON_PORTAL

local is_alt_down_clean        = I.is_alt_down_clean
local sync_compass             = I.sync_compass
local refresh_opt_cache        = I.refresh_opt_cache
local ensure_db                = I.ensure_db
local get_opt                  = I.get_opt
local get_map_data             = I.get_map_data
local ensure_data_indices      = I.ensure_data_indices
local ensure_map_pack_loaded   = I.ensure_map_pack_loaded
local in_combat_now            = I.in_combat_now
local has_blocking_panel_open  = I.has_blocking_panel_open
local step_alphas              = I.step_alphas
local sync_overlay_ticker      = I.sync_overlay_ticker
local refresh_panel_visibility = I.refresh_panel_visibility
local hook_ui_panels           = I.hook_ui_panels
local is_questie_pins_active   = I.is_questie_pins_active
local sync_questie_hbd_filter  = I.sync_questie_hbd_filter
local handle_overlay_wheel     = I.handle_overlay_wheel
local trigger_minimap_native_hover = I.trigger_minimap_native_hover
local get_rotate_cvar          = I.get_rotate_cvar
local sync_rotate_cvar         = I.sync_rotate_cvar
local sync_blob_rings          = I.sync_blob_rings
local nudge_minimap_zoom       = I.nudge_minimap_zoom
local sync_ground_textures     = I.sync_ground_textures
local ensure_holder            = I.ensure_holder
local apply_holder_position    = I.apply_holder_position
local register_mover           = I.register_mover
local apply_overlay_mask       = I.apply_overlay_mask
local hook_minimap_cluster     = I.hook_minimap_cluster
local suppress_blizzard_surround = I.suppress_blizzard_surround
local refresh_canvas_layout    = I.refresh_canvas_layout
local apply_minimap_state      = I.apply_minimap_state
local update_effective_alphas  = I.update_effective_alphas
local apply_pin_mouse_state    = I.apply_pin_mouse_state

local tilePool                 = I.tilePool
local activeTiles              = I.activeTiles
local pinPool                  = I.pinPool
local activePinButtons         = I.activePinButtons
local directPinCache           = I.directPinCache
local instPinCache             = I.instPinCache
local perfState                = I.perfState
local tileScratch              = I.tileScratch
local alphaState               = I.alphaState
local navTargets               = I.navTargets
local viewCache                = I.viewCache
local _debugInfo               = I._debugInfo

local get_player_world_state   = I.get_player_world_state
local refresh_nav_targets      = I.refresh_nav_targets
local release_pin_cache        = I.release_pin_cache
local get_quest_revision       = I.get_quest_revision
local sync_quest_pin_dirty     = I.sync_quest_pin_dirty
local rebuild_direct_pins      = I.rebuild_direct_pins
local rebuild_instance_pins    = I.rebuild_instance_pins

local pin_on_enter
local update_view
local on_overlay_tick

local function acquire_tile(idx)
    local tex = tilePool[idx]
    if not tex then
        tex = S.canvasFrame:CreateTexture(nil, "ARTWORK")
        tex:SetTexCoord(0, 1, 0, 1)
        tex:AddMaskTexture(S.radialMask)
        tex._shown = false
        tilePool[idx] = tex
    end
    if not tex._shown then
        tex._shown = true
        tex:Show()
    end
    return tex
end

pin_on_enter = function(self)
    if S.isActive and Minimap and Minimap.GetScript and Minimap:GetScript("OnUpdate") then
        local ml = Minimap:GetScript("OnLeave")
        if ml then
            ml(Minimap)
        else
            Minimap:SetScript("OnUpdate", nil)
        end
    end
    local tip = sfui.common.get_tooltip()
    if not tip then return end
    tip:SetOwner(self, "ANCHOR_RIGHT")
    if tip.SetFrameStrata then
        tip:SetFrameStrata("TOOLTIP")
    end
    tip:SetText(tostring(self.pinTitle or "pin"):lower(), 1, 0.85, 0.25)
    local sub = self.pinSubtitle
    if (not sub or sub == "") and self.pinDistYds ~= nil then
        sub = string_format("%d yd", math_floor(self.pinDistYds + 0.5))
    end
    if sub and sub ~= "" then
        tip:AddLine(tostring(sub):lower(), 0.85, 0.85, 0.85, true)
    end
    tip:Show()
end

local function pin_on_leave(self)
    if sfui.common and sfui.common.hide_tooltip then
        sfui.common.hide_tooltip()
    end
    if _G.GameTooltip and _G.GameTooltip.Hide then
        if not self or not _G.GameTooltip.IsOwned or _G.GameTooltip:IsOwned(self) then
            _G.GameTooltip:Hide()
        end
    end
    if S.lastOverlayInteractive then
        trigger_minimap_native_hover()
    end
end

local function acquire_pin_button(idx, interactive, wheelActive)
    local btn = pinPool[idx]
    if not btn then
        btn = CreateFrame("Button", nil, S.pinFrame)
        btn:SetSize(16, 16)
        btn._lastSize = 16
        btn._shown = false
        btn.tex = btn:CreateTexture(nil, "OVERLAY")
        btn.tex:SetAllPoints(btn)
        btn:SetScript("OnEnter", pin_on_enter)
        btn:SetScript("OnLeave", pin_on_leave)
        btn:SetScript("OnMouseWheel", handle_overlay_wheel)
        pinPool[idx] = btn
    end
    local wantMouse = interactive and true or false
    local wantWheel = wheelActive and true or false
    if btn.EnableMouse and btn._mouseEnabled ~= wantMouse then
        btn._mouseEnabled = wantMouse
        btn:EnableMouse(wantMouse)
    end
    if btn.EnableMouseWheel and btn._wheelEnabled ~= wantWheel then
        btn._wheelEnabled = wantWheel
        btn:EnableMouseWheel(wantWheel)
    end
    if not btn._shown then
        btn._shown = true
        btn:Show()
    end
    activePinButtons[idx] = btn
    return btn
end

local function set_pin_texture(btn, iconPath, tc, rot, r, g, b, a)
    local t = btn.tex
    if btn._lastIcon ~= iconPath then
        btn._lastIcon = iconPath
        t:SetTexture(iconPath)
    end
    local tc1, tc2, tc3, tc4
    if tc then
        tc1, tc2, tc3, tc4 = tc[1], tc[2], tc[3], tc[4]
    else
        tc1, tc2, tc3, tc4 = 0, 1, 0, 1
    end
    if btn._lastTC1 ~= tc1 or btn._lastTC2 ~= tc2 or btn._lastTC3 ~= tc3 or btn._lastTC4 ~= tc4 then
        btn._lastTC1, btn._lastTC2, btn._lastTC3, btn._lastTC4 = tc1, tc2, tc3, tc4
        t:SetTexCoord(tc1, tc2, tc3, tc4)
    end
    if (btn._lastRot == nil or math_abs(btn._lastRot - rot) > 0.0005) and t.SetRotation then
        btn._lastRot = rot
        t:SetRotation(rot)
    end
    local rr, gg, bb, aa = r or 1, g or 1, b or 1, a or 1
    if btn._lastR ~= rr or btn._lastG ~= gg or btn._lastB ~= bb or btn._lastA ~= aa then
        btn._lastR, btn._lastG, btn._lastB, btn._lastA = rr, gg, bb, aa
        if t.SetVertexColor then
            t:SetVertexColor(rr, gg, bb, aa)
        end
    end
end

local function set_pin_geometry(btn, pSize, px, py, alpha)
    if btn._lastSize == nil or math_abs(btn._lastSize - pSize) > 0.02 then
        btn._lastSize = pSize
        btn:SetSize(pSize, pSize)
    end
    if btn._lastX == nil or math_abs(btn._lastX - px) > 0.02 or math_abs(btn._lastY - py) > 0.02 then
        btn._lastX = px
        btn._lastY = py
        btn:SetPoint("CENTER", S.pinFrame, "CENTER", px, py)
    end
    if btn._lastAlpha == nil or math_abs(btn._lastAlpha - alpha) > 0.005 then
        btn._lastAlpha = alpha
        btn:SetAlpha(alpha)
    end
end

local function project_pin_list(pinList, pinIdx, interactive, wheelActive, pinScale, wx, wy, cosF, sinF, ppy, viewRadius,
                                defaultIcon, defaultSize)
    local maxR = 0.96 * viewRadius
    local maxRSq = maxR * maxR
    for i = 1, #pinList do
        local p = pinList[i]
        local dx = wy - p.wy
        if math_abs(dx) <= maxR then
            local dy = wx - p.wx
            if math_abs(dy) <= maxR then
                local distSq = dx * dx + dy * dy
                if distSq <= maxRSq then
                    local rx = dx * cosF - dy * sinF
                    local ry = dx * sinF + dy * cosF
                    local normR = math_sqrt(distSq) / viewRadius
                    pinIdx = pinIdx + 1
                    local btn = acquire_pin_button(pinIdx, interactive, wheelActive)
                    local pSize = (p.size or defaultSize or 16) * pinScale
                    set_pin_texture(btn, p.icon or defaultIcon, p.tc, 0, 1, 1, 1, 1)
                    btn.pinTitle = p.title
                    btn.pinSubtitle = p.subtitle
                    btn.pinDistYds = nil
                    btn._lastDistYd = nil
                    btn._lastKind = nil
                    local alpha = 1
                    if normR > 0.80 then
                        alpha = math_max(0, 1 - (normR - 0.80) / 0.16)
                    elseif normR < 0.08 then
                        alpha = 0.55 + 0.45 * (normR / 0.08)
                    end
                    set_pin_geometry(btn, pSize, rx * ppy, -ry * ppy, alpha)
                end
            end
        end
    end
    return pinIdx
end

local function project_nav_marker(target, cont, pinIdx, interactive, wheelActive, pinScale, wx, wy, cosF, sinF, ppy,
                                  halfSz, viewRadius)
    if not (target and cont ~= nil and target.cont == cont and target.wx and target.wy) then
        return pinIdx
    end
    local dx = wy - target.wy
    local dy = wx - target.wx
    local rx = dx * cosF - dy * sinF
    local ry = dx * sinF + dy * cosF
    local distYds = math_sqrt(rx * rx + ry * ry)
    local normR = distYds / viewRadius

    pinIdx = pinIdx + 1
    local btn = acquire_pin_button(pinIdx, interactive, wheelActive)
    local px, py, pSize, iconPath, rot

    if normR > 0.88 and distYds > 0.001 then
        local edgePx = 0.88 * halfSz
        px = (rx / distYds) * edgePx
        py = (-ry / distYds) * edgePx
        iconPath = CHEVRON_PATH
        rot = math_atan2(-rx, -ry)
        pSize = (target.kind == "corpse" and 20 or 18) * pinScale
    else
        px = rx * ppy
        py = -ry * ppy
        if target.kind == "corpse" then
            iconPath = ICON_BOSS
            rot = 0
            pSize = 16 * pinScale
        else
            iconPath = CHEVRON_PATH
            rot = math_pi
            pSize = 16 * pinScale
        end
    end

    set_pin_texture(btn, iconPath, nil, rot, target.r, target.g, target.b, 1)
    btn.pinTitle = target.title
    btn.pinDistYds = distYds
    local distRounded = math_floor(distYds + 0.5)
    if btn._lastDistYd ~= distRounded or btn._lastKind ~= target.kind then
        btn._lastDistYd = distRounded
        btn._lastKind = target.kind
        btn.pinSubtitle = string_format("%d yd", distRounded)
    end
    set_pin_geometry(btn, pSize, px, py, 0.95)
    return pinIdx
end

local function update_hbd_filter_throttled(targetHbdFilter, elapsed)
    S.hbdFilterAccum = S.hbdFilterAccum + (elapsed or 0.016)
    if S.hbdFilterDirty or S.hbdFilterModeApplied ~= targetHbdFilter then
        sync_questie_hbd_filter(targetHbdFilter, true)
        S.hbdFilterAccum = 0
    elseif S.hbdFilterAccum >= 1.5 then
        sync_questie_hbd_filter(targetHbdFilter, false)
        S.hbdFilterAccum = 0
    end
end

local function collect_tile(texBase, texName, cx, cy, sideYards)
    local ts = tileScratch
    local n = ts.count + 1
    if n > ts.MAX_TILES then return end
    ts.count = n
    ts.fnames[n] = texName
    ts.texBase[n] = texBase
    ts.cxs[n] = cx
    ts.cys[n] = cy
    ts.sides[n] = sideYards
end

local function collect_grid(texBase, tiles, maxX, maxY, cols, rows, step, stride)
    if not tiles then return end
    local ts = tileScratch
    local wx, wy = ts.wx, ts.wy
    local halfStep = step * 0.5
    local cullR = ts.viewRadius + 2
    local cullRSq = cullR * cullR
    local colMin = math_max(0, math_floor((maxY - (wy + cullR)) / step))
    local colMax = math_min(cols - 1, math_floor((maxY - (wy - cullR)) / step))
    local rowMin = math_max(0, math_floor((maxX - (wx + cullR)) / step))
    local rowMax = math_min(rows - 1, math_floor((maxX - (wx - cullR)) / step))
    for col = colMin, colMax do
        local cy = maxY - (col + 0.5) * step
        local dyN = math_abs(wy - cy) - halfStep
        if dyN < 0 then dyN = 0 end
        local dyNSq = dyN * dyN
        local colOff = col * stride
        for row = rowMin, rowMax do
            local fname = tiles[colOff + row]
            if fname then
                local cx = maxX - (row + 0.5) * step
                local dxN = math_abs(wx - cx) - halfStep
                if dxN < 0 then dxN = 0 end
                if (dxN * dxN + dyNSq) <= cullRSq then
                    collect_tile(texBase, fname, cx, cy, step)
                end
            end
        end
    end
end

local function flush_collected_tiles()
    local ts = tileScratch
    local count = ts.count
    local prevPoolN = #tilePool
    for i = 1, prevPoolN do
        ts.usedSlot[i] = nil
    end

    -- Pass 1: preserve already-bound texture slots to avoid SetTexture churn
    for i = 1, count do
        local fname = ts.fnames[i]
        local slot = ts.slotByFname[fname]
        if slot and not ts.usedSlot[slot] and tilePool[slot] and tilePool[slot]._lastBase == ts.texBase[i] then
            ts.usedSlot[slot] = true
            ts.assignedSlot[i] = slot
        else
            ts.assignedSlot[i] = nil
        end
    end

    -- Pass 2: assign newly visible tiles to lowest free pool slots
    local nextFree = 1
    for i = 1, count do
        if not ts.assignedSlot[i] then
            while ts.usedSlot[nextFree] do
                nextFree = nextFree + 1
            end
            ts.usedSlot[nextFree] = true
            ts.assignedSlot[i] = nextFree
            nextFree = nextFree + 1
        end
    end

    local wx, wy = ts.wx, ts.wy
    local cosF, sinF = ts.cosF, ts.sinF
    local ppy, negFacing = ts.ppy, ts.negFacing

    for i = 1, count do
        local slot = ts.assignedSlot[i]
        local fname = ts.fnames[i]
        local tbase = ts.texBase[i]
        local oldFname = ts.slotFname[slot]
        if oldFname and oldFname ~= fname then
            if ts.slotByFname[oldFname] == slot then
                ts.slotByFname[oldFname] = nil
            end
        end
        ts.slotFname[slot] = fname
        ts.slotByFname[fname] = slot

        local tex = acquire_tile(slot)
        activeTiles[i] = tex
        if tex._lastFname ~= fname or tex._lastBase ~= tbase then
            if perfState.texPathCacheBase ~= tbase then
                perfState.texPathCacheBase = tbase
                for k in pairs(perfState.texPathCache) do
                    perfState.texPathCache[k] = nil
                end
            end
            local fullPath = perfState.texPathCache[fname]
            if not fullPath then
                fullPath = tbase .. fname
                perfState.texPathCache[fname] = fullPath
            end
            tex._lastFname = fname
            tex._lastBase = tbase
            tex._lastPath = fullPath
            tex:SetTexture(fullPath, "CLAMP", "CLAMP", "TRILINEAR")
        end

        local dx = wy - ts.cys[i]
        local dy = wx - ts.cxs[i]
        local rx = dx * cosF - dy * sinF
        local ry = dx * sinF + dy * cosF
        local px = rx * ppy
        local py = -ry * ppy
        local pxSize = ts.sides[i] * ppy

        if tex._lastRot == nil or math_abs(tex._lastRot - negFacing) > 0.0005 then
            tex._lastRot = negFacing
            tex:SetRotation(negFacing)
        end
        if tex._lastSize == nil or math_abs(tex._lastSize - pxSize) > 0.02 then
            tex._lastSize = pxSize
            tex:SetSize(pxSize, pxSize)
        end
        if tex._lastX == nil or math_abs(tex._lastX - px) > 0.02 or math_abs(tex._lastY - py) > 0.02 then
            tex._lastX = px
            tex._lastY = py
            tex:SetPoint("CENTER", S.canvasFrame, "CENTER", px, py)
        end
    end

    for i = count + 1, perfState.prevTileCount do
        activeTiles[i] = nil
    end
    perfState.prevTileCount = count

    for s = 1, #tilePool do
        local tex = tilePool[s]
        if not ts.usedSlot[s] and tex._shown then
            tex._shown = false
            tex:Hide()
        end
    end

    return count
end

local function is_view_unchanged(hasData, wx, wy, cont, bestMapID, facing, viewRadius, rotate, sz, interactive, mode,
                                 pinScale, questRev, navRev)
    if viewCache.dirty or viewCache.hasData ~= hasData then
        return false
    end
    if not wx or not wy then
        return viewCache.noWorld == true
            and viewCache.cont == cont
            and viewCache.mapID == bestMapID
            and viewCache.size == sz
            and math_abs(viewRadius - viewCache.viewRad) < 0.01
            and viewCache.navRev == navRev
    end
    if viewCache.noWorld or viewCache.wx == nil or viewCache.wy == nil then
        return false
    end
    return viewCache.cont == cont
        and viewCache.mapID == bestMapID
        and viewCache.size == sz
        and viewCache.alt == interactive
        and viewCache.mode == mode
        and viewCache.pinScale == pinScale
        and viewCache.questRev == questRev
        and viewCache.navRev == navRev
        and viewCache.rotate == rotate
        and math_abs(wx - viewCache.wx) < 0.02
        and math_abs(wy - viewCache.wy) < 0.02
        and math_abs(facing - viewCache.facing) < 0.0005
        and math_abs(viewRadius - viewCache.viewRad) < 0.01
end

local function record_view_snapshot(hasData, noWorld, wx, wy, cont, bestMapID, facing, viewRadius, rotate, sz,
                                    interactive, mode, pinScale, questRev, navRev)
    viewCache.dirty    = false
    viewCache.hasData  = hasData
    viewCache.noWorld  = noWorld
    viewCache.wx       = wx
    viewCache.wy       = wy
    viewCache.cont     = cont
    viewCache.mapID    = bestMapID
    viewCache.facing   = facing
    viewCache.viewRad  = viewRadius
    viewCache.rotate   = rotate
    viewCache.size     = sz
    viewCache.alt      = interactive
    viewCache.mode     = mode
    viewCache.pinScale = pinScale
    viewCache.questRev = questRev
    viewCache.navRev   = navRev
    viewCache.draws    = viewCache.draws + 1
end

update_view = function(elapsed)
    if not S.isActive or not S.canvasFrame then return end

    local data = get_map_data()
    local hasData = (data ~= nil)
    local sz = get_opt("overlay_size") or 560
    local wx, wy, cont, bestMapID, facing, viewRadius, rotate = get_player_world_state()
    perfState.lastCompassPushFacing = rotate and facing or nil
    local mode = get_opt("overlay_pins_mode") or "auto"
    local altNow = (perfState.altDown ~= nil) and perfState.altDown or is_alt_down_clean()
    local altOpt = get_opt("overlay_alt_interactive") ~= false
    local interactive = (altOpt and altNow and not S.panelHidden) and true or false
    local wheelActive = interactive
    local pinScale = get_opt("overlay_pin_scale") or 1.0
    local questRev = get_quest_revision()
    local navRev = navTargets.rev

    -- Resolve target Questie HBD filter mode every pass while respecting the 0.5s throttle
    local useDirectQDB = false
    local targetHbdFilter = "hide_all"
    if not wx or not wy then
        targetHbdFilter = (mode == "auto" and is_questie_pins_active()) and "active_only" or "hide_all"
    elseif mode == "questiedb" then
        useDirectQDB = (_G.QuestDB ~= nil and _G.NpcDB ~= nil)
        targetHbdFilter = "hide_all"
    elseif mode == "auto" then
        if is_questie_pins_active() then
            useDirectQDB = false
            targetHbdFilter = "active_only"
        else
            useDirectQDB = (_G.QuestDB ~= nil and _G.NpcDB ~= nil)
            targetHbdFilter = "hide_all"
        end
    end
    update_hbd_filter_throttled(targetHbdFilter, elapsed)

    if is_view_unchanged(hasData, wx, wy, cont, bestMapID, facing, viewRadius, rotate, sz, interactive, mode, pinScale, questRev, navRev) then
        viewCache.idleSkips = viewCache.idleSkips + 1
        return
    end

    if not wx or not wy then
        for i = 1, perfState.prevTileCount do
            local tex = activeTiles[i]
            if tex and tex._shown then
                tex._shown = false
                tex:Hide()
            end
            activeTiles[i] = nil
        end
        perfState.prevTileCount = 0
        for i = 1, perfState.prevPinCount do
            local btn = pinPool[i]
            if btn and btn._shown then
                btn._shown = false
                btn:Hide()
            end
            activePinButtons[i] = nil
        end
        perfState.prevPinCount = 0
        local changedNative = (S.lastUsingNativeGround ~= true)
        S.lastUsingNativeGround = true
        sync_ground_textures(false)
        update_effective_alphas(changedNative)
        if S.pinFrame and perfState.pinFrameShown ~= false then
            perfState.pinFrameShown = false
            S.pinFrame:Hide()
        end
        record_view_snapshot(hasData, true, nil, nil, cont, bestMapID, facing, viewRadius, rotate, sz, interactive, mode,
            pinScale, questRev, navRev)
        return
    end

    local now = (GetTime and GetTime()) or 0
    local movedForPins = perfState.lastPinPushWX == nil or perfState.lastPinPushWY == nil
        or math_abs(wx - perfState.lastPinPushWX) >= 0.05
        or math_abs(wy - perfState.lastPinPushWY) >= 0.05
    if (rotate and math_abs(facing - perfState.lastPinPushFacing) >= 0.01)
        or perfState.lastPinPushMap ~= bestMapID
        or perfState.lastPinPushRad ~= viewRadius
        or perfState.lastPinPushRot ~= rotate
        or (movedForPins and (now - perfState.lastPinPushAt) >= 0.1) then
        perfState.lastPinPushFacing = facing
        perfState.lastPinPushMap = bestMapID
        perfState.lastPinPushRad = viewRadius
        perfState.lastPinPushRot = rotate
        perfState.lastPinPushWX = wx
        perfState.lastPinPushWY = wy
        perfState.lastPinPushAt = now
        if sfui.map and sfui.map.pins and sfui.map.pins.UpdateMinimapPins then
            sfui.map.pins.UpdateMinimapPins(false, bestMapID, facing, viewRadius, rotate)
        end
    end

    local ppy = sz / (2 * viewRadius)
    local cosF = math_cos(facing)
    local sinF = math_sin(facing)
    local halfSz = sz * 0.5

    local ts = tileScratch
    ts.wx = wx
    ts.wy = wy
    ts.cosF = cosF
    ts.sinF = sinF
    ts.ppy = ppy
    ts.negFacing = -facing
    ts.viewRadius = viewRadius
    ts.count = 0

    local instData = data and cont and data.instances and data.instances[cont]
    if data then
        ensure_data_indices(data)
        if instData and instData.wings then
            for _, wing in ipairs(instData.wings) do
                if wx >= (wing.minX - viewRadius) and wx <= (wing.maxX + viewRadius)
                    and wy >= (wing.minY - viewRadius) and wy <= (wing.maxY + viewRadius) then
                    collect_grid(data.texBase, wing.tiles, wing.gridMaxX, wing.gridMaxY,
                        wing.cols or 1, wing.rows or 1, wing.stepYards or 96, 64)
                end
            end
        else
            local city = (bestMapID and data.cities and data.cities[bestMapID])
                or (bestMapID == 1458 and data.undercity) or nil
            if city and city.tiles then
                collect_grid(data.texBase, city.tiles, city.maxX, city.maxY,
                    city.cols or 6, city.rows or 6, city.stepYards or 128, 16)
            else
                local cave = bestMapID and data._cavesByMapID and data._cavesByMapID[bestMapID]
                if not cave and cont ~= nil and data._unmappedCavesByCont and data._unmappedCavesByCont[cont] then
                    local rawIndoors = IsIndoors and IsIndoors()
                    local indoors = (not is_secret(rawIndoors)) and rawIndoors or false
                    if indoors then
                        local bucket = data._unmappedCavesByCont[cont]
                        for _, c in ipairs(bucket) do
                            if wx >= c.minX and wx <= c.maxX and wy >= c.minY and wy <= c.maxY then
                                cave = c
                                break
                            end
                        end
                    end
                end
                if cave then
                    if cave.tiles then
                        collect_grid(data.texBase, cave.tiles, cave.gridMaxX, cave.gridMaxY,
                            cave.cols or 2, cave.rows or 2, cave.stepYards or 256, 16)
                    elseif cave.tex then
                        local cx = (cave.texMinX + cave.texMaxX) * 0.5
                        local cy = (cave.texMinY + cave.texMaxY) * 0.5
                        local side = cave.texMaxX - cave.texMinX
                        collect_tile(data.texBase, cave.tex, cx, cy, side)
                    end
                else
                    local contTiles = (data.continents and cont ~= nil and data.continents[cont])
                        or (cont == 0 and data.outdoor) or nil
                    if contTiles then
                        local contPrefix = data.continentPrefixes and data.continentPrefixes[cont]
                        local tileYds = data.tileYards or (1600 / 3)
                        local halfTile = tileYds * 0.5
                        local cullR = viewRadius + 2
                        local cullRSq = cullR * cullR
                        local txMin = math_floor(32 - (wy + cullR) / tileYds)
                        local txMax = math_floor(32 - (wy - cullR) / tileYds)
                        local tyMin = math_floor(32 - (wx + cullR) / tileYds)
                        local tyMax = math_floor(32 - (wx - cullR) / tileYds)
                        for tx = txMin, txMax do
                            local cy = (31.5 - tx) * tileYds
                            local dyN = math_abs(wy - cy) - halfTile
                            if dyN < 0 then dyN = 0 end
                            local dyNSq = dyN * dyN
                            local txOff = tx * 64
                            for ty = tyMin, tyMax do
                                local fname = contTiles[txOff + ty]
                                if fname then
                                    local cx = (31.5 - ty) * tileYds
                                    local dxN = math_abs(wx - cx) - halfTile
                                    if dxN < 0 then dxN = 0 end
                                    if (dxN * dxN + dyNSq) <= cullRSq then
                                        if fname == true and contPrefix then
                                            fname = contPrefix .. "_" .. tx .. "_" .. ty .. ".blp"
                                            contTiles[txOff + ty] = fname
                                        end
                                        collect_tile(data.texBase, fname, cx, cy, tileYds)
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    local tileIdx = flush_collected_tiles()

    local prevNative = S.lastUsingNativeGround
    local usingNativeGround = (tileIdx == 0)
    S.lastUsingNativeGround = usingNativeGround
    if usingNativeGround ~= prevNative or S.groundSuppressed == nil then
        sync_ground_textures(not usingNativeGround)
        update_effective_alphas(usingNativeGround ~= prevNative)
    end

    -- 2. Pins + Waypoint/Corpse Chevrons
    if viewCache.questRev ~= questRev then
        sync_quest_pin_dirty()
    end

    local pinIdx = 0
    local showCustomPins = (mode ~= "blizzard" and mode ~= "off")
    local showInstPins = showCustomPins and (instData ~= nil) and (instData.pins ~= nil)
    local nearVestibule = showCustomPins and data and (cont == 0) and (data.vestibulePins ~= nil)
        and (bestMapID == 19 or (wx >= 2750 and wx <= 3000 and wy >= -920 and wy <= -640))

    if showInstPins then
        if S.lastInstPinCont ~= cont then
            rebuild_instance_pins(instData, cont)
            S.directPinsDirty = false
        end
        pinIdx = project_pin_list(instPinCache, pinIdx, interactive, wheelActive, pinScale, wx, wy, cosF, sinF, ppy,
            viewRadius, ICON_BOSS, 16)
    elseif useDirectQDB and cont ~= nil then
        if S.directPinsDirty or S.lastPinCont ~= cont then
            rebuild_direct_pins(cont)
        end
        pinIdx = project_pin_list(directPinCache, pinIdx, interactive, wheelActive, pinScale, wx, wy, cosF, sinF, ppy,
            viewRadius, ICON_OBJECTIVE, 14)
    end

    if nearVestibule then
        pinIdx = project_pin_list(data.vestibulePins, pinIdx, interactive, wheelActive, pinScale, wx, wy, cosF, sinF, ppy,
            viewRadius, ICON_PORTAL, 14)
    end

    -- Corpse and User Waypoint markers (critical navigation aids stay active even when pins mode == "blizzard")
    if mode ~= "off" then
        pinIdx = project_nav_marker(navTargets.corpse, cont, pinIdx, interactive, wheelActive, pinScale, wx, wy, cosF,
            sinF, ppy, halfSz, viewRadius)
        pinIdx = project_nav_marker(navTargets.waypoint, cont, pinIdx, interactive, wheelActive, pinScale, wx, wy, cosF,
            sinF, ppy, halfSz, viewRadius)
    end

    local wantPinFrameShown = (pinIdx > 0)
    if perfState.pinFrameShown ~= wantPinFrameShown then
        perfState.pinFrameShown = wantPinFrameShown
        if wantPinFrameShown then
            S.pinFrame:Show()
        else
            S.pinFrame:Hide()
        end
    end

    for i = pinIdx + 1, perfState.prevPinCount do
        local btn = pinPool[i]
        if btn and btn._shown then
            btn._shown = false
            btn:Hide()
        end
        activePinButtons[i] = nil
    end
    perfState.prevPinCount = pinIdx

    record_view_snapshot(hasData, false, wx, wy, cont, bestMapID, facing, viewRadius, rotate, sz, interactive, mode,
        pinScale, questRev, navRev)
end

on_overlay_tick = function(elapsed)
    if not S.isActive or not S.canvasFrame then return end
    step_alphas(elapsed)
    if S.panelHidden and alphaState.curCanvas <= 0.005 and alphaState.curMini <= 0.005 then
        sync_overlay_ticker()
        return
    end
    update_view(elapsed)
    if sfui.map and sfui.map.compass and sfui.map.compass.UpdateFacing then
        sfui.map.compass:UpdateFacing(perfState.lastCompassPushFacing)
    end
end

-- ── Transition & Lifecycle Handlers ───────────────────────────────────────────
I.pin_on_enter    = pin_on_enter
I.update_view     = update_view
I.on_overlay_tick = on_overlay_tick

local function handle_zone_or_portal_transition(isEnteringWorld)
    perfState.inTransition = true
    perfState.cachedInstID = nil
    perfState.lastFallbackPosAt = -1
    perfState.lastFallbackMapID = nil
    perfState.altDown = is_alt_down_clean()
    refresh_opt_cache()
    S.directPinsDirty = true
    S.hbdFilterDirty = true
    S.lastInstPinCont = nil
    viewCache.dirty = true
    refresh_nav_targets()
    if not S.isActive then
        if isEnteringWorld then
            sync_rotate_cvar(false)
        end
        perfState.inTransition = false
        return
    end
    sync_rotate_cvar(get_opt("overlay_rotate") ~= false)
    sync_blob_rings(true)
    S.groundSuppressed = nil
    apply_overlay_mask()
    refresh_canvas_layout()
    update_view(0)
    if S.lastUsingNativeGround then
        nudge_minimap_zoom()
    end
    perfState.inTransition = false
    if isEnteringWorld and C_Timer and C_Timer.After then
        C_Timer.After(0.35, function()
            if not S.isActive then return end
            apply_overlay_mask()
            S.groundSuppressed = nil
            viewCache.dirty = true
            update_view(0)
            if S.lastUsingNativeGround then
                nudge_minimap_zoom()
            end
        end)
    end
end

local function handle_indoor_or_wmo_change()
    viewCache.dirty = true
    if not S.isActive then return end
    local prevMap = viewCache.mapID
    local prevNative = S.lastUsingNativeGround
    update_view(0)
    if viewCache.mapID ~= prevMap or S.lastUsingNativeGround ~= prevNative then
        apply_overlay_mask()
        if S.lastUsingNativeGround then
            nudge_minimap_zoom()
        end
    end
end

local function ensure_events_wired()
    if S.eventsWired or not sfui.events then return end
    S.eventsWired = true

    local function reg_ev(ev, fn)
        if overlay.RegisterEvent then
            overlay:RegisterEvent(ev, fn)
        elseif sfui.events.RegisterEvent then
            sfui.events.RegisterEvent(ev, fn)
        end
    end

    local function reg_msg(msg, fn)
        if overlay.RegisterMessage then
            overlay:RegisterMessage(msg, fn)
        elseif sfui.events.RegisterMessage then
            sfui.events.RegisterMessage(msg, fn)
        end
    end

    reg_ev("PLAYER_ENTERING_WORLD", function()
        handle_zone_or_portal_transition(true)
    end)
    reg_ev("PLAYER_LOGOUT", function()
        if S.isActive then
            sync_rotate_cvar(false)
        end
    end)
    reg_ev("MODIFIER_STATE_CHANGED", function(_, key)
        if not S.isActive then return end
        if key ~= "LALT" and key ~= "RALT" then
            return
        end
        perfState.altDown = is_alt_down_clean()
        if get_opt("overlay_alt_interactive") == false then
            return
        end
        if apply_pin_mouse_state() then
            viewCache.dirty = true
        end
    end)
    reg_ev("ZONE_CHANGED_NEW_AREA", function()
        handle_zone_or_portal_transition(false)
    end)
    reg_ev("ZONE_CHANGED_INDOORS", handle_indoor_or_wmo_change)
    reg_ev("NEW_WMO_CHUNK", handle_indoor_or_wmo_change)
    reg_ev("CVAR_UPDATE", function(_, cvarName)
        if cvarName == "rotateMinimap" then
            perfState.rotateMinimap = (get_rotate_cvar() == "1")
            if S.isActive then
                viewCache.dirty = true
            end
        end
    end)
    reg_ev("MINIMAP_UPDATE_ZOOM", function()
        if S.isActive and not S.nudgingZoom then
            viewCache.dirty = true
            update_view(0)
        end
    end)
    reg_ev("USER_WAYPOINT_UPDATED", function()
        refresh_nav_targets()
        if S.isActive then update_view(0) end
    end)
    reg_ev("SUPER_TRACKING_CHANGED", function()
        refresh_nav_targets()
        if S.isActive then update_view(0) end
    end)
    reg_ev("PLAYER_DEAD", function()
        refresh_nav_targets()
        if S.isActive then update_view(0) end
    end)
    reg_ev("PLAYER_ALIVE", function()
        refresh_nav_targets()
        if S.isActive then update_view(0) end
    end)
    reg_ev("PLAYER_UNGHOST", function()
        refresh_nav_targets()
        if S.isActive then update_view(0) end
    end)
    reg_ev("ADDON_LOADED", function(_, arg1)
        if S.isActive or perfState.uiPanelsHooked then
            hook_ui_panels()
        end
        if arg1 == "Blizzard_HybridMinimap" and S.isActive then
            suppress_blizzard_surround(true)
            S.groundSuppressed = nil
            viewCache.dirty = true
            update_view(0)
        end
    end)

    reg_msg("SFUI_STATE_CHANGED", function(_, changed)
        if not changed then return end
        if changed.isDeadOrGhost or changed.inInstance then
            refresh_nav_targets()
        end
        if S.isActive and changed.inCombat then
            update_effective_alphas(false)
            sync_compass()
        end
    end)
    reg_msg("SFUI_QUEST_STATE_UPDATED", function()
        if sync_quest_pin_dirty() then
            viewCache.dirty = true
        end
    end)

    -- Fallback quest listeners only if sfui.queststate isn't present in a standalone harness
    if not sfui.queststate then
        local function mark_q_dirty()
            if sync_quest_pin_dirty() then
                viewCache.dirty = true
            end
        end
        reg_ev("QUEST_LOG_UPDATE", mark_q_dirty)
        reg_ev("QUEST_ACCEPTED", mark_q_dirty)
        reg_ev("QUEST_TURNED_IN", mark_q_dirty)
        reg_ev("QUEST_REMOVED", mark_q_dirty)
    end
end

-- ── Public API & Module Lifecycle ─────────────────────────────────────────────
function overlay:IsActive()
    return S.isActive
end

function overlay:IsPanelHidden()
    return S.panelHidden
end

function overlay:IsInCombat()
    return in_combat_now()
end

function overlay:SetActive(state)
    ensure_db()
    refresh_opt_cache()
    local nextState = state and true or false
    if S.isActive == nextState then return end

    if nextState then
        ensure_events_wired()
        ensure_map_pack_loaded()
        hook_ui_panels()
    end

    S.isActive = nextState
    perfState.cachedInstID = nil
    perfState.lastAppliedActive = nil
    perfState.altDown = nextState and is_alt_down_clean() or false
    perfState.lastFallbackPosAt = -1
    perfState.lastFallbackMapID = nil
    S.directPinsDirty = true
    S.lastInstPinCont = nil
    S.lastPinCont = nil
    viewCache.dirty = true
    viewCache.questRev = -1

    if S.isActive then
        refresh_nav_targets()
        apply_minimap_state()
        sync_overlay_ticker()
        update_view(0)
        update_effective_alphas(true)
    else
        release_pin_cache(directPinCache)
        release_pin_cache(instPinCache)
        for qid in pairs(perfState.lastQuestMasks) do
            perfState.lastQuestMasks[qid] = nil
        end
        perfState.lastQuestCount = -1
        for i = 1, perfState.prevTileCount do
            activeTiles[i] = nil
        end
        perfState.prevTileCount = 0
        for i = 1, #tilePool do
            local tex = tilePool[i]
            if tex._shown then
                tex._shown = false
                tex:Hide()
            end
        end
        for i = 1, perfState.prevPinCount do
            activePinButtons[i] = nil
        end
        perfState.prevPinCount = 0
        for i = 1, #pinPool do
            local btn = pinPool[i]
            if btn._shown then
                btn._shown = false
                btn:Hide()
            end
        end
        perfState.pinFrameShown = false
        sync_overlay_ticker()
        apply_minimap_state()
    end
    sync_compass()
end

function overlay:Toggle()
    self:SetActive(not S.isActive)
end

function overlay:RefreshLayout()
    if perfState.refreshingLayout then return end
    perfState.refreshingLayout = true
    refresh_opt_cache()
    perfState.altDown = S.isActive and is_alt_down_clean() or false
    viewCache.dirty = true
    if S.isActive then
        hook_minimap_cluster()
        sync_rotate_cvar(get_opt("overlay_rotate") ~= false)
        S.panelHidden = has_blocking_panel_open()
        apply_overlay_mask()
        refresh_canvas_layout()
        apply_pin_mouse_state(true)
        sync_overlay_ticker()
        update_view(0)
        update_effective_alphas(true)
    end
    sync_compass()
    perfState.refreshingLayout = false
end

function overlay:OnInit()
    ensure_db()
    ensure_holder()
end

function overlay:OnEnable()
    ensure_db()
    ensure_holder()
    register_mover()
    ensure_events_wired()
end

function overlay:OnDisable()
    if S.isActive then
        self:SetActive(false)
    else
        sync_overlay_ticker()
        release_pin_cache(directPinCache)
        release_pin_cache(instPinCache)
    end
    sync_compass()
    S.eventsWired = false
end

function overlay:OnSettingsChanged(key)
    if type(key) ~= "string" then return end
    if key:sub(1, 8) == "overlay_" then
        refresh_opt_cache()
        viewCache.dirty = true
        self:RefreshLayout()
    end
end

function overlay:GetDebugInfo()
    local modeStr           = (not S.isActive) and "off"
        or (S.lastUsingNativeGround and "native-minimap" or "custom-tiles")
    _debugInfo.enabled      = S.isActive
    _debugInfo.active       = S.isActive
    _debugInfo.mode         = modeStr
    _debugInfo.packLoaded   = get_map_data() ~= nil
    _debugInfo.packReason   = S.mapPackLoadReason
    _debugInfo.combatDimmed = S.isActive and in_combat_now()
    _debugInfo.panelHidden  = S.isActive and S.panelHidden
    _debugInfo.activeTiles  = #activeTiles
    _debugInfo.pooledTiles  = #tilePool
    _debugInfo.activePins   = #activePinButtons
    _debugInfo.pooledPins   = #pinPool
    _debugInfo.idleSkips    = viewCache.idleSkips
    _debugInfo.draws        = viewCache.draws
    _debugInfo.hasWaypoint  = navTargets.waypoint ~= nil
    _debugInfo.hasCorpse    = navTargets.corpse ~= nil
    return _debugInfo
end

sfui.overlay_debug_info = function()
    return overlay:GetDebugInfo()
end

function overlay:HandleSlash(msg)
    ensure_db()
    refresh_opt_cache()
    local clean = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if clean == "" or clean == "toggle" then
        self:Toggle()
        return
    end
    local sub, val = clean:match("^(%S+)%s*(.*)$")
    if sub == "rotate" and _G.SfuiDB then
        if val == "" or val == "toggle" then
            _G.SfuiDB.overlay_rotate = (_G.SfuiDB.overlay_rotate == false)
        elseif val == "on" or val == "1" or val == "true" then
            _G.SfuiDB.overlay_rotate = true
        elseif val == "off" or val == "0" or val == "false" then
            _G.SfuiDB.overlay_rotate = false
        end
        self:RefreshLayout()
        if sfui.common and sfui.common.print then
            sfui.common.print("overlay rotation: " .. (_G.SfuiDB.overlay_rotate ~= false and "on" or "off"))
        end
    elseif sub == "panels" and _G.SfuiDB then
        if val == "" or val == "toggle" then
            _G.SfuiDB.overlay_hide_on_panels = (_G.SfuiDB.overlay_hide_on_panels == false)
        elseif val == "on" or val == "1" or val == "true" then
            _G.SfuiDB.overlay_hide_on_panels = true
        elseif val == "off" or val == "0" or val == "false" then
            _G.SfuiDB.overlay_hide_on_panels = false
        end
        refresh_panel_visibility()
        if sfui.common and sfui.common.print then
            sfui.common.print("overlay hide on panels: " .. (_G.SfuiDB.overlay_hide_on_panels ~= false and "on" or "off"))
        end
    elseif sub == "compass" and _G.SfuiDB then
        if val == "" or val == "toggle" then
            _G.SfuiDB.overlay_compass = (_G.SfuiDB.overlay_compass == false)
        elseif val == "on" or val == "1" or val == "true" then
            _G.SfuiDB.overlay_compass = true
        elseif val == "off" or val == "0" or val == "false" then
            _G.SfuiDB.overlay_compass = false
        end
        sync_compass()
        if sfui.common and sfui.common.print then
            sfui.common.print("overlay compass: " .. (_G.SfuiDB.overlay_compass ~= false and "on" or "off"))
        end
    elseif sub == "resetpos" then
        if _G.SfuiDB then
            _G.SfuiDB.overlay_x = 0
            _G.SfuiDB.overlay_y = 0
            _G.SfuiDB.overlay_compass_pos = nil
            _G.SfuiDB.overlay_compass_x = nil
            _G.SfuiDB.overlay_compass_y = nil
        end
        apply_holder_position()
        if sfui.map and sfui.map.compass and sfui.map.compass.UpdatePosition then
            sfui.map.compass:UpdatePosition()
        end
        self:RefreshLayout()
    elseif sub == "size" then
        local n = tonumber(val)
        if n and n >= 240 and n <= 1000 and _G.SfuiDB then
            _G.SfuiDB.overlay_size = n
            self:RefreshLayout()
        end
    elseif sub == "alpha" then
        local n = tonumber(val)
        if n and n >= 0.1 and n <= 1.0 and _G.SfuiDB then
            _G.SfuiDB.overlay_alpha = n
            self:RefreshLayout()
        end
    elseif sub == "combatalpha" then
        local n = tonumber(val)
        if n and n >= 0.05 and n <= 1.0 and _G.SfuiDB then
            _G.SfuiDB.overlay_combat_alpha = n
            self:RefreshLayout()
        end
    elseif sub == "instalpha" then
        local n = tonumber(val)
        if n and n >= 0.1 and n <= 1.0 and _G.SfuiDB then
            _G.SfuiDB.overlay_instance_alpha = n
            self:RefreshLayout()
        end
    elseif sub == "zoom" then
        local n = tonumber(val)
        if n and n >= 0 and n <= 5 and _G.SfuiDB then
            _G.SfuiDB.overlay_zoom = math_floor(n)
            if S.isActive and Minimap and Minimap.SetZoom then
                Minimap:SetZoom(_G.SfuiDB.overlay_zoom)
            end
            self:RefreshLayout()
        end
    elseif sub == "pins" and (val == "auto" or val == "questiedb" or val == "blizzard" or val == "off") and _G.SfuiDB then
        _G.SfuiDB.overlay_pins_mode = val
        S.directPinsDirty = true
        S.hbdFilterDirty = true
        self:RefreshLayout()
    elseif sub == "diag" then
        local ux, uy
        if UnitPosition then
            ux, uy = UnitPosition("player")
        end
        local coordState
        if is_secret(ux) or is_secret(uy) then
            coordState = "secret"
        elseif ux ~= nil and uy ~= nil then
            coordState = "ok"
        else
            coordState = "nil"
        end

        local inInstRaw = IsInInstance and IsInInstance()
        local inInstStr = is_secret(inInstRaw) and "secret" or tostring(inInstRaw and true or false)

        local rawInstID = nil
        if GetInstanceInfo then
            local _, _, _, _, _, _, _, iid = GetInstanceInfo()
            rawInstID = iid
        end
        local instStr = is_secret(rawInstID) and "secret" or tostring(rawInstID)

        local bMap = _G.C_Map and _G.C_Map.GetBestMapForUnit and _G.C_Map.GetBestMapForUnit("player")
        local mapStr = is_secret(bMap) and "secret" or tostring(bMap)

        local drawG = _G.C_Minimap and _G.C_Minimap.GetDrawGroundTextures and _G.C_Minimap.GetDrawGroundTextures()
        local gStr = is_secret(drawG) and "secret" or tostring(drawG)

        local mAlpha = (Minimap and Minimap.GetAlpha and Minimap:GetAlpha()) or 1
        local aStr = is_secret(mAlpha) and "secret" or
        (type(mAlpha) == "number" and string_format("%.2f", mAlpha) or tostring(mAlpha))

        local curZ = Minimap and Minimap.GetZoom and Minimap:GetZoom()
        local zStr = is_secret(curZ) and "secret" or tostring(curZ)

        local info = self:GetDebugInfo()
        local modeStr = (not S.isActive) and "off"
            or (S.lastUsingNativeGround and "native-minimap" or ("custom-tiles(" .. tostring(info.activeTiles) .. ")"))

        if sfui.common and sfui.common.print then
            sfui.common.print(
                "overlay diag: mode=" .. modeStr
                .. " pack=" .. (info.packLoaded and "loaded" or tostring(info.packReason or "missing"))
                .. " in_inst=" .. inInstStr
                .. " inst_id=" .. instStr
                .. " uimap=" .. mapStr
                .. " coords=" .. coordState
                .. " ground=" .. gStr
                .. " mm_alpha=" .. aStr
                .. " zoom=" .. zStr
                .. " combat_dim=" .. (info.combatDimmed and "yes" or "no")
                .. " panel_hidden=" .. (info.panelHidden and "yes" or "no")
                .. " skips=" .. tostring(info.idleSkips)
                .. " draws=" .. tostring(info.draws)
                .. " wp=" .. (info.hasWaypoint and "yes" or "no")
                .. " corpse=" .. (info.hasCorpse and "yes" or "no")
            )
        end
    elseif sfui.common and sfui.common.print then
        sfui.common.print(
        "overlay: /sfoverlay [toggle | compass <on|off> | rotate <on|off> | panels <on|off> | size <240-1000> | alpha <0.1-1.0> | combatalpha <0.05-1.0> | instalpha <0.1-1.0> | zoom <0-5> | pins <auto|questiedb|blizzard|off> | resetpos | diag]")
    end
end

if sfui.RegisterModule and sfui.GetModule then
    sfui.RegisterModule("overlay", overlay)
else
    if sfui.RegisterModule then
        sfui.RegisterModule("overlay", overlay)
    end
    overlay:OnInit()
    overlay:OnEnable()
end
