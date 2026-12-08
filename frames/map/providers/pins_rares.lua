local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/map/providers/pins_rares.lua
--  WorldMap & Minimap Pin Provider: Camelot Rares & Treasures
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local pins = sfui.pins
local R = sfui.rares
if not (pins and R) then return end

local _G = _G
local ipairs, pairs = _G.ipairs, _G.pairs
local tostring, tonumber = _G.tostring, _G.tonumber
local string_format = string.format

local MEDIA_DOT_FILL   = "Interface\\AddOns\\sfui\\media\\pins\\circle_fill.tga"
local ICON_FALLBACK    = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"

-- Muted parchment-friendly palette
local COL_WISHLIST     = { 0.78, 0.42, 0.98, 1.0 }
local COL_UPGRADE      = { 0.30, 0.86, 0.54, 1.0 }
local COL_NOTABLE      = { 0.96, 0.78, 0.28, 1.0 }
local COL_UNMAPPED     = { 0.44, 0.78, 0.96, 1.0 }
local COL_TREASURE     = { 0.88, 0.68, 0.34, 1.0 }

local COL_PLATE_BG     = { 0.08, 0.08, 0.11, 0.92 }
local COL_ALT_BG       = { 0.10, 0.10, 0.14, 0.85 }
local COL_ELITE_RIM    = { 0.94, 0.80, 0.38, 1.0 }
local COL_DARK_RIM     = { 0.06, 0.06, 0.08, 0.95 }
local COL_ALT_RIM      = { 0.06, 0.06, 0.08, 0.85 }
local COL_GLYPH_WHITE  = { 0.95, 0.95, 0.96, 1.0 }
local COL_GLYPH_TREAS  = { 0.96, 0.84, 0.45, 1.0 }
local COL_ALT_MUTED    = { 0.65, 0.65, 0.70, 0.85 }

local HALO_DARK        = { 0, 0, 0, 0.72 }
local HALO_ALT         = { 0, 0, 0, 0.55 }
local HALO_GOLD        = { 0.98, 0.82, 0.25, 0.58 }
local HALO_WISH        = { 0.78, 0.42, 0.98, 0.55 }
local HALO_UPGRADE     = { 0.30, 0.86, 0.54, 0.55 }
local HALO_NOTABLE     = { 0.96, 0.78, 0.28, 0.48 }

local function on_enter_pin(pin, tip, data)
    local entry = data.entry
    if not (tip and entry) then return end

    tip:SetOwner(pin, "ANCHOR_RIGHT")
    tip:ClearLines()

    if entry.kind == "rare" then
        local r, g, b = R.GetDifficultyColor(entry.maxLevel)
        tip:AddLine(entry.name or "rare", r, g, b)
        local lvlStr = (entry.minLevel and entry.maxLevel and entry.minLevel ~= entry.maxLevel)
            and string_format("%d-%d", entry.minLevel, entry.maxLevel)
            or tostring(entry.maxLevel or "?")
        local kindStr = entry.isElite and "rare elite" or "rare"
        tip:AddLine(string_format("%s  ·  level %s", kindStr, lvlStr), 0.75, 0.75, 0.80)
    else
        tip:AddLine(entry.name or "treasure", 1.00, 0.82, 0.20)
        tip:AddLine("treasure container", 0.75, 0.75, 0.80)
    end

    local zName = R.GetZoneInfo(data.mapID)
    if zName then
        tip:AddLine(zName, 0.65, 0.65, 0.70)
    end

    if entry.isNew then
        tip:AddLine("|cff66ccff[new in forever]|r")
    end
    if data.extraSpawns and data.extraSpawns > 0 then
        local plural = (data.extraSpawns > 1) and "s" or ""
        tip:AddLine(string_format("|cffaaaaaa+%d other spawn point%s|r", data.extraSpawns, plural))
    end
    if entry.isUnmapped then
        local s = R.GetSighting(entry.id)
        local note = s and string_format("|cff88ccffcommunity sighting (%dx)|r", tonumber(s.count) or 1)
            or "|cff88ccffunmapped sighting|r"
        tip:AddLine(note)
    end

    local seenStore = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.seen
    local seenTs = seenStore and (seenStore[entry.id] or seenStore[tostring(entry.id)])
    if seenTs then
        local ago = R.FormatAgo(seenTs)
        if ago then
            tip:AddLine("|cff888888last seen " .. ago .. "|r")
        end
    end

    if entry.kind == "rare" and R.GetKillInfo then
        local killInfo = R.GetKillInfo(entry.id)
        if killInfo then
            local kStr = "|cff45e066killed|r"
            if killInfo.count > 1 then
                kStr = kStr .. " x" .. tostring(killInfo.count)
            end
            if killInfo.lastBy and killInfo.lastBy ~= "" then
                kStr = kStr .. " by " .. killInfo.lastBy
            end
            local kAgo = killInfo.lastTime and killInfo.lastTime > 0 and R.FormatAgo and R.FormatAgo(killInfo.lastTime)
            if kAgo then
                kStr = kStr .. " · " .. kAgo
            end
            tip:AddLine(kStr)
        end
    end

    if R.loot and R.loot.AddToTooltip then
        R.loot.AddToTooltip(tip, entry, 6)
    end

    tip:AddLine(" ")
    tip:AddLine("|cff80c0ffleft-click: toggle spawns · right-click: adventure guide · ctrl-click: hide · shift-click: waypoint|r", 0.75, 0.75, 0.80, true)
    tip:Show()
end

local function on_click_pin(pin, button, data)
    local entry = data and data.entry
    if not entry then return end

    if _G.IsControlKeyDown and _G.IsControlKeyDown() then
        if _G.GameTooltip and _G.GameTooltip.IsShown and _G.GameTooltip:IsShown() then
            _G.GameTooltip:Hide()
        end
        if R.SetHidden then
            R.SetHidden(entry.kind, entry.id, true)
        end
        if sfui.common and sfui.common.print then
            sfui.common.print("hidden pin: " .. (entry.name or tostring(entry.id)) .. " (restore in options -> rares)")
        end
        return
    end

    if button == "LeftButton" then
        local cur = R.GetFocus and R.GetFocus()
        if R.SetFocus then
            if cur and cur.kind == entry.kind and cur.id == entry.id then
                R.SetFocus(nil)
            else
                R.SetFocus(entry.kind, entry.id, data.mapID)
            end
        end
        if sfui.pins and sfui.pins.RequestRefresh then
            sfui.pins.RequestRefresh(0)
        end
    elseif button == "RightButton" then
        if R.browser and R.browser.OpenTo then
            R.browser.OpenTo(entry.kind, entry.id, data.mapID)
        end
    end
end

local pinCache = {}
local buildMapID = nil
local buildPlayerLevel = nil
local buildOut = {}

local function build_pins_for_map()
    local mapID = buildMapID
    local playerLevel = buildPlayerLevel or 1
    local out = {}

    local showRares = R.Get("showRares") ~= false
    local showTreasures = R.Get("showTreasures") == true
    local notableOnly = R.Get("notableOnly") == true
    local showAllSpawns = R.Get("showAllSpawns") == true
    local hideTrivialTreasures = R.Get("hideTrivialTreasures") ~= false
    local hideKilledRares = R.Get("hideKilledRares") ~= false
    local style = R.Get("pinStyle") or "plate"
    local areaMode = R.Get("spawnAreas") or "always"

    local focus = R.GetFocus and R.GetFocus() or nil
    local focusKind = focus and focus.kind
    local focusID = focus and focus.id

    if showRares then
        local rares = R.GetZoneEntries(mapID, "rare")
        for _, entry in ipairs(rares) do
            local pts = entry.spawns and entry.spawns[mapID]
            if pts and #pts > 0 then
                local eval = R.loot and R.loot.Evaluate and R.loot.Evaluate(entry) or nil
                local hasWish = eval and eval.hasWishlist
                local hasUpg = eval and eval.hasUpgrade
                local isWorthy = entry.isNotable or hasWish or hasUpg
                local isFocused = (focusKind == "rare" and focusID == entry.id)

                local skip = false
                if R.IsHidden and R.IsHidden("rare", entry.id) then
                    skip = true
                elseif not isFocused then
                    if hideKilledRares and R.IsKilled and R.IsKilled(entry.id) then
                        skip = true
                    elseif R.IsTrivial(entry.maxLevel) and not isWorthy then
                        skip = true
                    elseif notableOnly and not isWorthy then
                        skip = true
                    end
                end

                if not skip then
                    local fill
                    if hasWish then
                        fill = COL_WISHLIST
                    elseif hasUpg then
                        fill = COL_UPGRADE
                    elseif entry.isNotable then
                        fill = COL_NOTABLE
                    elseif entry.isUnmapped then
                        fill = COL_UNMAPPED
                    else
                        local r, g, b = R.GetDifficultyColor(entry.maxLevel)
                        fill = { r, g, b, 1.0 }
                    end

                    local rarityHalo = isFocused and HALO_GOLD
                        or (hasWish and HALO_WISH)
                        or (hasUpg and HALO_UPGRADE)
                        or (entry.isNotable and HALO_NOTABLE)
                        or nil

                    local rareAtlas = entry.isElite and "VignetteKillElite" or "VignetteKill"
                    local minZoomRare = isFocused and 1.0 or (isWorthy and 1.8 or 2.8)
                    local minZoomAlt = isFocused and 1.0 or 5.5
                    local areaKey = (areaMode ~= "off" and #pts >= 2)
                        and ("rare:" .. tostring(entry.id) .. ":" .. tostring(mapID)) or nil
                    local p1 = pts[1]

                    local pinEntry = {
                        id            = entry.id,
                        provider      = "rares",
                        mapID         = mapID,
                        x             = p1.x,
                        y             = p1.y,
                        unmasked      = true,
                        shadow        = true,
                        minZoom       = minZoomRare,
                        countText     = isFocused and "1" or "",
                        countColor    = COL_ELITE_RIM,
                        title         = entry.name,
                        entry         = entry,
                        extraSpawns   = (#pts > 1) and (#pts - 1) or 0,
                        areaKey       = areaKey,
                        areaPoints    = areaKey and pts or nil,
                        areaColor     = areaKey and fill or nil,
                        areaFocused   = areaKey and isFocused or nil,
                        areaHoverOnly = areaKey and (areaMode == "hover") or nil,
                        OnEnter       = on_enter_pin,
                        OnClick       = on_click_pin,
                    }

                    if style == "plate" then
                        pinEntry.size       = isFocused and 18 or (isWorthy and 16 or 14)
                        pinEntry.plateColor = COL_PLATE_BG
                        pinEntry.ringColor  = isFocused and COL_ELITE_RIM or fill
                        pinEntry.atlas      = rareAtlas
                        pinEntry.icon       = ICON_FALLBACK
                        pinEntry.glyphInset = 3
                        pinEntry.glyphColor = COL_GLYPH_WHITE
                        pinEntry.haloColor  = { 0, 0, 0, 0.70 }
                        pinEntry.haloPad    = 4
                    elseif style == "dots" then
                        pinEntry.size       = isFocused and 13 or (isWorthy and 11 or (entry.isElite and 10 or 9))
                        pinEntry.plateColor = fill
                        pinEntry.ringColor  = (isFocused or entry.isElite) and COL_ELITE_RIM or COL_DARK_RIM
                        pinEntry.haloColor  = rarityHalo or HALO_DARK
                        pinEntry.haloPad    = rarityHalo and 5 or 3
                    else
                        pinEntry.size       = isFocused and 20 or (isWorthy and 17 or (entry.isElite and 16 or 15))
                        pinEntry.atlas      = rareAtlas
                        pinEntry.icon       = ICON_FALLBACK
                        pinEntry.glyphColor = (isWorthy or entry.isUnmapped or isFocused) and fill or COL_GLYPH_WHITE
                        pinEntry.haloColor  = rarityHalo or HALO_DARK
                        pinEntry.haloPad    = 5
                    end

                    out[#out + 1] = pinEntry

                    if #pts > 1 and (showAllSpawns or isFocused) then
                        for i = 2, #pts do
                            local pt = pts[i]
                            local altPin = {
                                id          = isFocused and entry.id or ("rare_alt_" .. tostring(entry.id) .. "_" .. tostring(i)),
                                provider    = "rares",
                                mapID       = mapID,
                                x           = pt.x,
                                y           = pt.y,
                                unmasked    = true,
                                shadow      = true,
                                minZoom     = minZoomAlt,
                                countText   = isFocused and tostring(i) or "",
                                countColor  = COL_ELITE_RIM,
                                title       = entry.name,
                                entry       = entry,
                                extraSpawns = #pts - 1,
                                areaKey     = areaKey,
                                OnEnter     = on_enter_pin,
                                OnClick     = on_click_pin,
                            }
                            if style == "plate" then
                                altPin.size       = isFocused and 11 or 8
                                altPin.plateColor = COL_ALT_BG
                                altPin.ringColor  = isFocused and COL_ELITE_RIM or COL_ALT_MUTED
                                altPin.haloColor  = HALO_ALT
                                altPin.haloPad    = 3
                            elseif style == "dots" then
                                altPin.size       = isFocused and 9 or 6
                                altPin.plateColor = isFocused and COL_NOTABLE or COL_ALT_MUTED
                                altPin.ringColor  = isFocused and COL_ELITE_RIM or COL_ALT_RIM
                                altPin.haloColor  = HALO_ALT
                                altPin.haloPad    = 2
                            else
                                altPin.size       = isFocused and 10 or 7
                                altPin.icon       = MEDIA_DOT_FILL
                                altPin.glyphColor = isFocused and COL_NOTABLE or COL_ALT_MUTED
                                altPin.ringColor  = isFocused and COL_ELITE_RIM or COL_ALT_RIM
                                altPin.haloColor  = HALO_ALT
                                altPin.haloPad    = 2
                            end
                            out[#out + 1] = altPin
                        end
                    end
                end
            end
        end
    end

    if showTreasures then
        local _, _, _, _, maxZoneLvl = R.GetZoneInfo(mapID)
        local hideZoneTreasures = hideTrivialTreasures and maxZoneLvl and maxZoneLvl < (playerLevel - 10)

        if not hideZoneTreasures or (focusKind == "treasure" and focus.mapID == mapID) then
            local treasures = R.GetZoneEntries(mapID, "treasure")
            for _, entry in ipairs(treasures) do
                local isFocused = (focusKind == "treasure" and focusID == entry.id)
                local eval = R.loot and R.loot.Evaluate and R.loot.Evaluate(entry) or nil
                local hasWish = eval and eval.hasWishlist
                local hasUpg = eval and eval.hasUpgrade
                local isWorthy = entry.isNotable or hasWish or hasUpg

                local isHidden = R.IsHidden and R.IsHidden("treasure", entry.id)
                local allow = (not isHidden) and (isFocused or (not hideZoneTreasures and (not notableOnly or isWorthy)))
                if allow then
                    local pts = R.GetTreasureSpawns(mapID, entry.id)
                    local fill = hasWish and COL_WISHLIST
                        or (hasUpg and COL_UPGRADE)
                        or (entry.isNotable and COL_NOTABLE)
                        or COL_TREASURE
                    local minZoomTreas = isFocused and 1.0 or (isWorthy and 3.5 or 5.0)
                    local treasAtlas = isWorthy and "VignetteLootElite" or "VignetteLoot"

                    for _, pt in ipairs(pts) do
                        local tPin = {
                            id          = entry.id,
                            provider    = "rares",
                            mapID       = mapID,
                            x           = pt.x,
                            y           = pt.y,
                            unmasked    = true,
                            shadow      = true,
                            minZoom     = minZoomTreas,
                            title       = entry.name,
                            entry       = entry,
                            extraSpawns = (#pts > 1) and (#pts - 1) or 0,
                            OnEnter     = on_enter_pin,
                            OnClick     = on_click_pin,
                        }
                        if style == "plate" then
                            tPin.size       = isFocused and 15 or (isWorthy and 13 or 11)
                            tPin.plateColor = COL_PLATE_BG
                            tPin.ringColor  = isFocused and COL_ELITE_RIM or fill
                            tPin.atlas      = "VignetteLoot"
                            tPin.icon       = MEDIA_DOT_FILL
                            tPin.glyphInset = 3
                            tPin.glyphColor = COL_GLYPH_TREAS
                            tPin.haloColor  = { 0, 0, 0, 0.65 }
                            tPin.haloPad    = 3
                        elseif style == "dots" then
                            tPin.size       = isFocused and 11 or (isWorthy and 9 or 7)
                            tPin.plateColor = fill
                            tPin.ringColor  = isFocused and COL_ELITE_RIM or COL_DARK_RIM
                            tPin.haloColor  = HALO_DARK
                            tPin.haloPad    = 3
                        else
                            tPin.size       = isFocused and 16 or (isWorthy and 14 or 12)
                            tPin.atlas      = treasAtlas
                            tPin.icon       = MEDIA_DOT_FILL
                            tPin.glyphColor = fill
                            tPin.haloColor  = isFocused and HALO_GOLD or HALO_DARK
                            tPin.haloPad    = 4
                        end
                        out[#out + 1] = tPin
                    end
                end
            end
        end
    end

    buildOut = out
end

local function get_rares_pins(mapID, playerLevel)
    if not mapID then return nil end
    local byMap = sfui.rares_data and sfui.rares_data.BY_MAP
    if not (byMap and byMap[mapID]) then
        local sightings = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.sightings
        if type(sightings) ~= "table" then return nil end
        local hasAny = false
        for _, s in pairs(sightings) do
            if type(s) == "table" and tonumber(s.m) == mapID then
                hasAny = true
                break
            end
        end
        if not hasAny then return nil end
    end

    local focus = R.GetFocus and R.GetFocus() or nil
    local focusKey = focus and (tostring(focus.kind) .. ":" .. tostring(focus.id)) or ""
    local cache = pinCache[mapID]
    if cache and cache.rev == R.revision and cache.level == playerLevel and cache.focus == focusKey then
        return cache.pins
    end

    buildMapID = mapID
    buildPlayerLevel = playerLevel
    buildOut = {}
    if sfui.events and sfui.events.SafeCall then
        sfui.events.SafeCall(build_pins_for_map, "pins", "GetPins:rares", "pins_rares")
    else
        build_pins_for_map()
    end

    pinCache[mapID] = {
        rev   = R.revision,
        level = playerLevel,
        focus = focusKey,
        pins  = buildOut,
    }
    return buildOut
end

pins.RegisterProvider("rares", {
    priority    = 14,
    defaultSize = 10,
    enabled     = function()
        if sfui.IsModuleEnabled and not sfui.IsModuleEnabled("rares") then
            return false
        end
        return (R.Get("showRares") ~= false) or (R.Get("showTreasures") == true)
    end,
    GetPins     = get_rares_pins,
})

pins.RegisterTrackingCategory("rares & treasures", {
    {
        text = "show rares",
        get  = function() return R.Get("showRares") ~= false end,
        set  = function(v) R.Set("showRares", v) end,
    },
    {
        text = "show treasures",
        get  = function() return R.Get("showTreasures") == true end,
        set  = function(v) R.Set("showTreasures", v) end,
    },
    {
        text = "notable loot only",
        get  = function() return R.Get("notableOnly") == true end,
        set  = function(v) R.Set("notableOnly", v) end,
    },
    {
        text = "show all spawn points",
        get  = function() return R.Get("showAllSpawns") == true end,
        set  = function(v) R.Set("showAllSpawns", v) end,
    },
    {
        text = "hide trivial treasures",
        get  = function() return R.Get("hideTrivialTreasures") ~= false end,
        set  = function(v) R.Set("hideTrivialTreasures", v) end,
    },
    {
        text = "hide killed rares",
        get  = function() return R.Get("hideKilledRares") ~= false end,
        set  = function(v) R.Set("hideKilledRares", v) end,
    },
})

local openMapTogglesRegistered = false
local function ensure_openmap_toggles()
    if openMapTogglesRegistered then return end
    local api = _G.OpenMapAPI
    if type(api) ~= "table" or type(api.RegisterMenuToggle) ~= "function" then return end
    openMapTogglesRegistered = true
    api.RegisterMenuToggle("sfui", {
        id      = "sfui_rares",
        label   = "rares",
        icon    = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
        section = "sfui",
        tab     = "show",
        get     = function() return R.Get("showRares") ~= false end,
        set     = function(v) R.Set("showRares", v) end,
    })
    api.RegisterMenuToggle("sfui", {
        id      = "sfui_treasures",
        label   = "treasures",
        icon    = "Interface\\Icons\\INV_Box_02",
        section = "sfui",
        tab     = "show",
        get     = function() return R.Get("showTreasures") == true end,
        set     = function(v) R.Set("showTreasures", v) end,
    })
end

ensure_openmap_toggles()
if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_LOGIN", ensure_openmap_toggles)
end
