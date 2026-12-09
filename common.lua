local addonName, addon = ...
sfui = sfui or {}
sfui.common = sfui.common or {}

local issecretvalue = (sfui.safety and sfui.safety.issecretvalue) or _G.issecretvalue or function() return false end
sfui.common.issecretvalue = sfui.common.issecretvalue or issecretvalue

function sfui.common.print(msg, ...)
    local prefix = (sfui.config and sfui.config.prefix) or "|cff6600ffsfui:|r"
    if msg == nil then
        print(prefix, ...)
        return
    end

    local text = tostring(msg)
    -- Defensively strip any repeated sfui: / [sfui] / color-wrapped sfui: prefixes
    local changed = true
    while changed do
        local prev = text
        -- Strip whole color-wrapped sfui prefix: e.g. |cff6600ffsfui:|r or |cff6600ffsfui|r: or |cff8888ff[SFUI]|r
        text = text:gsub("^%s*|c%x%x%x%x%x%x%x%x%[?[Ss][Ff][Uu][Ii]%]?%:?|r%:?%s*", "")
        -- Preserve error color wrapper: e.g. |cffff0000SFUI Error:|r -> |cffff0000error:|r
        text = text:gsub("^(%s*|c%x%x%x%x%x%x%x%x)[Ss][Ff][Uu][Ii]%s+([Ee][Rr][Rr][Oo][Rr]:?)", "%1%2")
        -- Strip any partial color-wrapped sfui if left without closing |r
        text = text:gsub("^(%s*|c%x%x%x%x%x%x%x%x)%[?[Ss][Ff][Uu][Ii]%]?%:?%s*", "%1")

        -- Strip plain sfui: or [sfui] prefix
        text = text:gsub("^%s*%[?[Ss][Ff][Uu][Ii]%]?%:?%s*", "")
        changed = (text ~= prev)
    end

    if text == "" then
        print(prefix, ...)
    else
        print(prefix .. " " .. text, ...)
    end
end

sfui.print = sfui.common.print

function sfui.common.get_tooltip()
    return sfui.tooltip or _G.GameTooltip
end

-- hides the private addon tooltip and resets the cursor (replaces GameTooltip_Hide/HideResetCursor)
function sfui.common.hide_tooltip()
    local tip = sfui.tooltip
    if tip and tip:IsShown() then
        tip:Hide()
    end
    if ResetCursor then ResetCursor() end
end

--- Returns a valid font file path for FontString:SetFont (never passes a FontObject name)
function sfui.common.get_font_file()
    local cfg = sfui.config
    if cfg then
        local f = cfg.fontFile
        if f and f ~= "" and f ~= "GameFontNormal" and f ~= "SfuiFontNormal" then
            return f
        end
        local fp = cfg.font_path
        if fp and fp ~= "" and fp ~= "GameFontNormal" and fp ~= "SfuiFontNormal" then
            return fp
        end
    end
    local gf = _G.GameFontNormal and _G.GameFontNormal.GetFont and _G.GameFontNormal:GetFont()
    if gf and gf ~= "" and gf ~= "GameFontNormal" and gf ~= "SfuiFontNormal" then
        return gf
    end
    return _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
end

--- Returns font path, size, and standardized flags tuple for FontString:SetFont().
function sfui.common.get_font(size)
    local flags = (sfui.config and sfui.config.font_flags) or ""
    return sfui.common.get_font_file(), size or 12, flags
end

--- Explicitly clears font drop shadow offset and color on a FontString or Font object.
function sfui.common.clear_font_shadow(fs)
    if not fs then return end
    if fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
    if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, 0) end
end

--- Applies standardized font path, size, zero-outline flags, and zero shadow to a FontString.
function sfui.common.apply_font(fs, size, fontFile)
    if not fs or not fs.SetFont then return end
    local curFile, curSize
    if fs.GetFont then
        local f, s = fs:GetFont()
        if f and not (sfui.common.issecretvalue and sfui.common.issecretvalue(f)) then
            curFile = f
        end
        if type(s) == "number" and not (sfui.common.issecretvalue and sfui.common.issecretvalue(s)) then
            curSize = s
        end
    end
    local path = fontFile or sfui.common.get_font_file() or curFile
    local finalSize = size or curSize or 12
    local flags = (sfui.config and sfui.config.font_flags) or ""
    if path then
        fs:SetFont(path, finalSize, flags)
    end
    sfui.common.clear_font_shadow(fs)
end

--- Creates clean global SfuiFont* Font objects with no outline and no drop shadow.
function sfui.common.init_fonts()
    local CreateFont = _G.CreateFont
    if not CreateFont then
        if sfui.config then
            sfui.config.font = "GameFontNormal"
            sfui.config.font_small = "GameFontNormalSmall"
            sfui.config.font_medium = "GameFontNormal"
            sfui.config.font_large = "GameFontNormalLarge"
            sfui.config.font_highlight = "GameFontHighlight"
            sfui.config.font_highlight_small = "GameFontHighlightSmall"
            sfui.config.font_highlight_medium = "GameFontHighlight"
            sfui.config.font_highlight_large = "GameFontHighlightLarge"
            sfui.config.font_disable = "GameFontDisable"
            sfui.config.font_disable_small = "GameFontDisableSmall"
            sfui.config.font_number = "NumberFontNormal"
            sfui.config.font_number_small = "NumberFontNormalSmall"
            sfui.config.font_chat = "ChatFontNormal"
        end
        return
    end

    local defaultPath = sfui.common.get_font_file()
    local flags = (sfui.config and sfui.config.font_flags) or ""

    local specs = {
        { name = "SfuiFontNormal",          base = "GameFontNormal",          fallbackSize = 12, keepBaseFile = false },
        { name = "SfuiFontNormalSmall",     base = "GameFontNormalSmall",     fallbackSize = 10, keepBaseFile = false },
        { name = "SfuiFontNormalMedium",    base = "GameFontNormalMed2",      fallbackBase = "GameFontNormal", fallbackSize = 14, keepBaseFile = false },
        { name = "SfuiFontNormalLarge",     base = "GameFontNormalLarge",     fallbackSize = 16, keepBaseFile = false },
        { name = "SfuiFontHighlight",       base = "GameFontHighlight",       fallbackSize = 12, keepBaseFile = false },
        { name = "SfuiFontHighlightSmall",  base = "GameFontHighlightSmall",  fallbackSize = 10, keepBaseFile = false },
        { name = "SfuiFontHighlightMedium", base = "GameFontHighlightMedium", fallbackBase = "GameFontHighlightMed2", fallbackBase2 = "GameFontHighlight", fallbackSize = 14, keepBaseFile = false },
        { name = "SfuiFontHighlightLarge",  base = "GameFontHighlightLarge",  fallbackSize = 16, keepBaseFile = false },
        { name = "SfuiFontDisable",         base = "GameFontDisable",         fallbackSize = 12, keepBaseFile = false },
        { name = "SfuiFontDisableSmall",    base = "GameFontDisableSmall",    fallbackSize = 10, keepBaseFile = false },
        { name = "SfuiFontNumber",          base = "NumberFontNormal",        fallbackSize = 14, keepBaseFile = true },
        { name = "SfuiFontNumberSmall",     base = "NumberFontNormalSmall",   fallbackSize = 12, keepBaseFile = true },
        { name = "SfuiFontChat",            base = "ChatFontNormal",          fallbackSize = 12, keepBaseFile = false },
    }

    for _, spec in ipairs(specs) do
        local fontObj = _G[spec.name] or CreateFont(spec.name)
        local baseObj = _G[spec.base] or (spec.fallbackBase and _G[spec.fallbackBase]) or (spec.fallbackBase2 and _G[spec.fallbackBase2])
        local path = defaultPath
        local size = spec.fallbackSize
        local r, g, b, a = 1, 1, 1, 1

        if baseObj then
            if baseObj.GetFont then
                local bf, bs = baseObj:GetFont()
                if spec.keepBaseFile and bf and bf ~= "" then
                    path = bf
                end
                if type(bs) == "number" and bs > 0 then
                    size = bs
                end
            end
            if baseObj.GetTextColor then
                local br, bg, bb, ba = baseObj:GetTextColor()
                if br and bg and bb then
                    r, g, b, a = br, bg, bb, ba or 1
                end
            end
        end

        if fontObj.SetFont then
            fontObj:SetFont(path, size, flags)
        end
        sfui.common.clear_font_shadow(fontObj)
        if fontObj.SetTextColor then
            fontObj:SetTextColor(r, g, b, a)
        end
    end
end

sfui.common.init_fonts()

--- Rounds a number to the specified number of decimal places (default 0)
--- @param num number|nil
--- @param decimals number|nil
--- @return number
function sfui.common.round(num, decimals)
    if not num then return 0 end
    if not decimals or decimals == 0 then
        return math.floor(num + 0.5)
    end
    local mult = 10 ^ decimals
    return math.floor(num * mult + 0.5) / mult
end

sfui.round           = sfui.common.round

-- ─── AddOn API (C_AddOns on modern clients, legacy globals on older builds) ───
local C_AddOns_api   = _G.C_AddOns or {}
local _IsAddOnLoaded = C_AddOns_api.IsAddOnLoaded or _G.IsAddOnLoaded
local _LoadAddOn     = C_AddOns_api.LoadAddOn or _G.LoadAddOn
local _GetMetadata   = C_AddOns_api.GetAddOnMetadata or _G.GetAddOnMetadata

function sfui.common.is_addon_loaded(name)
    if not name or not _IsAddOnLoaded then return false end
    return _IsAddOnLoaded(name) and true or false
end

-- loads a load-on-demand addon if needed; returns loaded, reason (never throws)
function sfui.common.ensure_addon_loaded(name)
    if name == "Blizzard_CooldownViewer" then
        -- never load blizzard_cooldownviewer from addon context: calling c_addons.loadaddon
        -- from an addon taints all cooldownviewer frames and item frame pools, causing
        -- disallowtaintedaccess crashes when unit_aura or player_target_changed indexes
        -- self.aurainstanceidtoitemframesmap. blizzard_cooldownviewer is loaded cleanly
        -- by the engine via optionaldeps in sfui.toc.
        return sfui.common.is_addon_loaded(name), "AVOID_TAINT"
    end
    if sfui.common.is_addon_loaded(name) then return true end
    if not _LoadAddOn then return false, "NO_API" end
    local ok, loaded, reason = pcall(_LoadAddOn, name)
    if not ok then return false, loaded end
    return loaded and true or false, reason
end

function sfui.common.get_addon_metadata(name, field)
    if not _GetMetadata then return nil end
    return _GetMetadata(name, field)
end

-- ─── Player faction ───────────────────────────────────────────────────────────
-- returns the english faction token ("Alliance"/"Horde"/"Neutral", may be nil)
-- and its lowercase form. not cached: pandaren / mercenary mode can change it.
local _UnitFactionGroup = _G.UnitFactionGroup
function sfui.common.get_player_faction()
    local faction = _UnitFactionGroup and _UnitFactionGroup("player")
    return faction, faction and faction:lower() or nil
end

function sfui.common.SyncTrackedSpells()
    -- No-op stub for backwards compatibility
end

function sfui.common.get_tracked_bar_db(id)
    if not id then return {} end
    return (SfuiDB and SfuiDB.trackedBars and SfuiDB.trackedBars[id]) or {}
end

-- ────────────────────────────────────────────────────────────────────────────
-- Domain Services Note:
-- Safety, Colors, Talents, and Items have been extracted to /core:
--   sfui/core/safety.lua  (sfui.safety  -> sfui.common)
--   sfui/core/colors.lua  (sfui.colors  -> sfui.common)
--   sfui/core/talents.lua (sfui.talents -> sfui.common)
--   sfui/core/items.lua   (sfui.items   -> sfui.common)
-- All public APIs remain accessible via sfui.common.* for backward compatibility.
-- ────────────────────────────────────────────────────────────────────────────

-- ────────────────────────────────────────────────────────────────────────────
-- Spell Engine (C_Spell Modernization & Normalization)
-- ────────────────────────────────────────────────────────────────────────────
local C_Spell                          = _G.C_Spell or {}
local C_Spell_GetSpellInfo             = C_Spell.GetSpellInfo
local C_Spell_GetSpellName             = C_Spell.GetSpellName
local C_Spell_GetSpellTexture          = C_Spell.GetSpellTexture or _G.GetSpellTexture
local C_Spell_GetSpellCooldown         = C_Spell.GetSpellCooldown or _G.GetSpellCooldown
local C_Spell_IsSpellDataCached        = C_Spell.IsSpellDataCached
local C_Spell_RequestLoadSpellData     = C_Spell.RequestLoadSpellData

-- Secret-safe texture validator (treats secret values as valid; rejects nil, 0, and "")
function sfui.common.is_valid_texture(tex)
    if issecretvalue(tex) then return true end
    return tex ~= nil and tex ~= 0 and tex ~= ""
end

-- Returns unified spell info table or nil
-- Compatible with both modern C_Spell.GetSpellInfo (table) and legacy _G.GetSpellInfo (multi-return)
function sfui.common.get_spell_info(spellID)
    if issecretvalue(spellID) or not spellID then return nil end
    if C_Spell_GetSpellInfo then
        local info = C_Spell_GetSpellInfo(spellID)
        if info and not issecretvalue(info) and not issecretvalue(info.name) then
            local tex = info.iconID or info.originalIconID
            return {
                name     = info.name,
                icon     = tex,
                iconID   = tex,
                castTime = info.castTime,
                minRange = info.minRange,
                maxRange = info.maxRange,
                spellID  = info.spellID or spellID,
            }
        end
    end
    if _G.GetSpellInfo then
        local name, _, icon, castTime, minRange, maxRange, id = _G.GetSpellInfo(spellID)
        if not issecretvalue(name) and name then
            return {
                name     = name,
                icon     = icon,
                iconID   = icon,
                castTime = castTime,
                minRange = minRange,
                maxRange = maxRange,
                spellID  = id or spellID,
            }
        end
    end
    return nil
end

-- Returns spell name string or nil
function sfui.common.get_spell_name(spellID)
    if issecretvalue(spellID) or not spellID then return nil end
    if C_Spell_GetSpellName then
        local name = C_Spell_GetSpellName(spellID)
        if not issecretvalue(name) and name and name ~= "" then return name end
    end
    if C_Spell_GetSpellInfo then
        local info = C_Spell_GetSpellInfo(spellID)
        if info and not issecretvalue(info) and not issecretvalue(info.name) and info.name and info.name ~= "" then
            return info.name
        end
    end
    if _G.GetSpellInfo then
        local name = _G.GetSpellInfo(spellID)
        if not issecretvalue(name) and name and name ~= "" then return name end
    end
    return nil
end

-- Returns spell icon texture (fileID/path) or nil
function sfui.common.get_spell_icon(spellID)
    if issecretvalue(spellID) or not spellID then return nil end
    if C_Spell_GetSpellTexture then
        local icon = C_Spell_GetSpellTexture(spellID)
        if not issecretvalue(icon) and icon ~= nil and icon ~= 0 and icon ~= "" then return icon end
    end
    if C_Spell_GetSpellInfo then
        local info = C_Spell_GetSpellInfo(spellID)
        if not issecretvalue(info) and info then
            local icon = info.iconID or info.originalIconID
            if not issecretvalue(icon) and icon ~= nil and icon ~= 0 and icon ~= "" then return icon end
        end
    end
    if _G.GetSpellTexture then
        local icon = _G.GetSpellTexture(spellID)
        if not issecretvalue(icon) and icon ~= nil and icon ~= 0 and icon ~= "" then return icon end
    end
    if C_Spell_RequestLoadSpellData and type(spellID) == "number" and spellID > 0 then
        if not C_Spell_IsSpellDataCached or not C_Spell_IsSpellDataCached(spellID) then
            C_Spell_RequestLoadSpellData(spellID)
        end
    end
    return nil
end

local _spellIdToNameCache = (sfui.pool and sfui.pool.create_bounded_cache)
    and sfui.pool.create_bounded_cache(2000)
    or nil
local _spellIdToNameFallback = _spellIdToNameCache and _spellIdToNameCache.data or {}

--- Cross-client safe spell range check (supports Retail C_Spell, Classic/Camelot _G, and protects secret values)
--- @param spell number|string
--- @param unit string
--- @return boolean|nil inRange returns true if in range, false if out of range, nil if invalid/unknown
function sfui.common.is_spell_in_range(spell, unit)
    if issecretvalue(spell) or issecretvalue(unit) or not spell or not unit then return nil end
    if C_Spell and C_Spell.IsSpellInRange then
        local inRange = C_Spell.IsSpellInRange(spell, unit)
        if not issecretvalue(inRange) and inRange ~= nil then
            return inRange == true
        end
    elseif _G.IsSpellInRange then
        local spellName = spell
        if type(spell) == "number" then
            spellName = _spellIdToNameFallback[spell]
            if not spellName then
                spellName = sfui.common.get_spell_name(spell) or spell
                if _spellIdToNameCache then
                    _spellIdToNameCache:Set(spell, spellName)
                else
                    _spellIdToNameFallback[spell] = spellName
                end
            end
        end
        local inRange = _G.IsSpellInRange(spellName, unit)
        if inRange ~= nil and not issecretvalue(inRange) then
            if inRange == 1 then return true end
            if inRange == 0 then return false end
        end
    end
    return nil
end

--- Checks if a spell is a known class buff/aura pattern or currently active on the player.
--- @param spellIDOrName number|string
--- @return boolean isAura, string|nil spellName
function sfui.common.is_known_aura_spell(spellIDOrName)
    if not spellIDOrName then return false end
    if type(spellIDOrName) == "number" and sfui.api and sfui.api.IsKnownAuraSpellID and sfui.api.IsKnownAuraSpellID(spellIDOrName) then
        return true, sfui.common.get_spell_name(spellIDOrName)
    end
    local name = type(spellIDOrName) == "string" and spellIDOrName or sfui.common.get_spell_name(spellIDOrName)
    if not name or name == "" then return false end

    if sfui.spells_db.MatchesAuraPattern(name) then
        return true, name
    end

    -- Dynamic check: is it already active on the player?
    local aura = sfui.api.GetUnitAuraByNameOrID("player", name)
    if aura then
        return true, name
    end

    return false, name
end

-- Returns normalized cooldown info: startTime, duration, isEnabled, modRate
function sfui.common.get_spell_cooldown(spellID)
    if not spellID then return 0, 0, false, 1 end
    if C_Spell_GetSpellCooldown then
        local cd = C_Spell_GetSpellCooldown(spellID)
        if cd then
            if type(cd) == "table" then
                return cd.startTime or 0, cd.duration or 0, cd.isEnabled ~= false, cd.modRate or 1
            else
                local start, dur, enabled, modRate = C_Spell_GetSpellCooldown(spellID)
                return start or 0, dur or 0, enabled ~= 0 and enabled ~= false, modRate or 1
            end
        end
    end
    if _G.GetSpellCooldown then
        local start, dur, enabled, modRate = _G.GetSpellCooldown(spellID)
        return start or 0, dur or 0, enabled ~= 0 and enabled ~= false, modRate or 1
    end
    return 0, 0, false, 1
end

-- Safely requests async spell data loading
function sfui.common.request_spell_load(spellID)
    if spellID and C_Spell_RequestLoadSpellData then
        C_Spell_RequestLoadSpellData(spellID)
    end
end

if sfui.api then
    sfui.api.GetSpellInfo     = sfui.common.get_spell_info
    sfui.api.GetSpellName     = sfui.common.get_spell_name
    sfui.api.GetSpellTexture  = sfui.common.get_spell_icon
    sfui.api.GetSpellCooldown = sfui.common.get_spell_cooldown
end

-- Returns normalized item cooldown info: startTime, duration, isEnabled
-- Prioritizes C_Spell.GetItemCooldown (AllowedWhenTainted in Camelot) for combat taint safety.
function sfui.common.get_item_cooldown(itemID)
    if sfui.api and sfui.api.GetItemCooldown then
        return sfui.api.GetItemCooldown(itemID)
    end
    return 0, 0, 0
end

-- ────────────────────────────────────────────────────────────────────────────
-- Container & Bag Engine (C_Container Modernization)
-- ────────────────────────────────────────────────────────────────────────────
local C_Container                      = _G.C_Container or {}
local C_Container_GetContainerNumSlots = C_Container.GetContainerNumSlots or _G.GetContainerNumSlots
local C_Container_GetContainerItemInfo = C_Container.GetContainerItemInfo or _G.GetContainerItemInfo
local C_Container_GetContainerItemLink = C_Container.GetContainerItemLink or _G.GetContainerItemLink
local C_Container_GetContainerItemID   = C_Container.GetContainerItemID or _G.GetContainerItemID

--- Iterates over the player's equipped bags and invokes callback for each item.
--- Stops iteration early if callback returns true.
--- @param callback fun(bag: number, slot: number, itemID: number|nil, itemLink: string|nil, itemInfo: table|nil): boolean|nil
--- @param includeReagent boolean|nil If true or nil, includes reagent bag (index 5)
--- @param skipEmpty boolean|nil If true or nil, only calls callback on non-empty slots
--- @param needInfo boolean|nil If false, avoids calling C_Container.GetContainerItemInfo (zero table allocations)
--- @return boolean Returns true if iteration was terminated early by callback
function sfui.common.for_each_bag_item(callback, includeReagent, skipEmpty, needInfo)
    if type(callback) ~= "function" then return false end
    if not C_Container_GetContainerNumSlots then return false end

    local maxBag = (includeReagent ~= false) and (_G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5) or (_G.NUM_BAG_SLOTS or 4)
    local shouldSkipEmpty = (skipEmpty ~= false)

    for bag = 0, maxBag do
        local numSlots = C_Container_GetContainerNumSlots(bag) or 0
        for slot = 1, numSlots do
            -- Fast path: Query numeric itemID first (zero table allocation)
            local itemID = C_Container_GetContainerItemID and C_Container_GetContainerItemID(bag, slot)
            local itemLink = nil
            local info = nil

            if itemID or not shouldSkipEmpty then
                itemLink = C_Container_GetContainerItemLink and C_Container_GetContainerItemLink(bag, slot)

                -- Only query heavy itemInfo table if caller needs it or didn't explicitly opt out
                if needInfo ~= false then
                    info = C_Container_GetContainerItemInfo and C_Container_GetContainerItemInfo(bag, slot)
                    if not itemID and info then
                        itemID = info.itemID or sfui.common.get_item_id(info.hyperlink)
                    end
                    if not itemLink and info then
                        itemLink = info.hyperlink
                    end
                end

                if not shouldSkipEmpty or itemID or itemLink or info then
                    if callback(bag, slot, itemID, itemLink, info) then
                        return true
                    end
                end
            end
        end
    end
    return false
end

-- ────────────────────────────────────────────────────────────────────────────
-- Map & Zone Engine (C_Map Modernization)
-- ────────────────────────────────────────────────────────────────────────────
local C_Map                   = _G.C_Map or {}
local C_Map_GetBestMapForUnit = C_Map.GetBestMapForUnit
local C_Map_GetMapInfo        = C_Map.GetMapInfo

--- Returns the player's current best uiMapID (or synthetic dungeon/instance ID when C_Map is nil inside instances)
--- @return number
function sfui.common.get_player_map_id()
    if C_Map_GetBestMapForUnit then
        local mapID = C_Map_GetBestMapForUnit("player")
        if mapID and mapID > 0 then
            return mapID
        end
    end
    local zText = (_G.GetRealZoneText and _G.GetRealZoneText()) or (_G.GetZoneText and _G.GetZoneText())
    if zText and zText ~= "" and sfui.fishing_data and sfui.fishing_data.ResolveZoneNameID then
        return sfui.fishing_data.ResolveZoneNameID(zText)
    end
    return 0
end

--- Returns map info table for the given uiMapID or nil
--- @param mapID number
--- @return table|nil
function sfui.common.get_map_info(mapID)
    if not mapID or mapID <= 0 then return nil end
    if C_Map_GetMapInfo then
        return C_Map_GetMapInfo(mapID)
    end
    return nil
end

--- Returns map info table for the player's current best map or nil
--- @return table|nil
function sfui.common.get_player_map_info()
    local mapID = sfui.common.get_player_map_id()
    return sfui.common.get_map_info(mapID)
end

--- Returns the localized name of the specified uiMapID or nil
--- @param mapID number
--- @return string|nil
function sfui.common.get_map_name(mapID)
    local info = sfui.common.get_map_info(mapID)
    if info and info.name then return info.name end
    return (mapID and sfui.fishing_data and sfui.fishing_data.ZONE_NAMES and sfui.fishing_data.ZONE_NAMES[mapID]) or nil
end

--- Returns the localized name of the player's current zone/map or nil
--- @return string|nil
function sfui.common.get_player_map_name()
    return sfui.common.get_map_name(sfui.common.get_player_map_id())
end

-- ────────────────────────────────────────────────────────────────────────────
-- Currency Engine (C_CurrencyInfo Modernization)
-- ────────────────────────────────────────────────────────────────────────────
local C_CurrencyInfo                 = _G.C_CurrencyInfo or {}
local C_CurrencyInfo_GetCurrencyInfo = C_CurrencyInfo.GetCurrencyInfo or _G.GetCurrencyInfo

--- Returns currency info table or nil
--- @param currencyID number
--- @return table|nil
function sfui.common.get_currency_info(currencyID)
    if not currencyID then return nil end
    local cID = tonumber(currencyID)
    if not cID or cID <= 0 then return nil end
    if C_CurrencyInfo_GetCurrencyInfo then
        return C_CurrencyInfo_GetCurrencyInfo(cID)
    end
    return nil
end

--- Returns current quantity of the specified currency, or 0
--- Zero garbage allocation (no fallback table allocation).
--- @param currencyID number
--- @return number
function sfui.common.get_currency_quantity(currencyID)
    local info = sfui.common.get_currency_info(currencyID)
    return (info and info.quantity) or 0
end

--- Returns localized name of the specified currency, or nil
--- @param currencyID number
--- @return string|nil
function sfui.common.get_currency_name(currencyID)
    local info = sfui.common.get_currency_info(currencyID)
    return info and info.name or nil
end

--- Returns icon fileID/path for the specified currency, or nil
--- @param currencyID number
--- @return number|string|nil
function sfui.common.get_currency_icon(currencyID)
    local info = sfui.common.get_currency_info(currencyID)
    return info and (info.iconFileID or info.icon) or nil
end

-- ────────────────────────────────────────────────────────────────────────────
-- Cooldown Panels & Tracked Bars DB:
-- Extracted to sfui/frames/tracking/panels.lua (sfui.tracking -> sfui.common)
-- ────────────────────────────────────────────────────────────────────────────


local primaryResourcesCache = {
    DEATHKNIGHT = Enum.PowerType.RunicPower,
    DEMONHUNTER = Enum.PowerType.Fury,
    DRUID = { [0] = Enum.PowerType.Mana, [1] = Enum.PowerType.Energy, [5] = Enum.PowerType.Rage, [8] = Enum.PowerType.Rage, [27] = Enum.PowerType.Mana, [31] = Enum.PowerType.LunarPower, [35] = Enum.PowerType.LunarPower, [1484] = Enum.PowerType.Mana },
    EVOKER = Enum.PowerType.Mana,
    HUNTER = Enum.PowerType.Focus,
    MAGE = Enum.PowerType.Mana,
    MONK = { [0] = Enum.PowerType.Energy, [268] = Enum.PowerType.Energy, [269] = Enum.PowerType.Energy, [270] = Enum.PowerType.Mana },
    PALADIN = Enum.PowerType.Mana,
    PRIEST = { [0] = Enum.PowerType.Mana, [256] = Enum.PowerType.Mana, [257] = Enum.PowerType.Mana, [258] = Enum.PowerType.Insanity, [1487] = Enum.PowerType.Mana },
    ROGUE = Enum.PowerType.Energy,
    SHAMAN = { [0] = Enum.PowerType.Mana, [262] = Enum.PowerType.Maelstrom, [263] = Enum.PowerType.Mana, [264] = Enum.PowerType.Mana, [1489] = Enum.PowerType.Mana },
    WARLOCK = Enum.PowerType.Mana,
    WARRIOR = Enum.PowerType.Rage
}

local secondaryResourcesCache = {
    DEATHKNIGHT = Enum.PowerType.Runes,
    DEMONHUNTER = nil,
    DRUID = { [1] = Enum.PowerType.ComboPoints, [5] = Enum.PowerType.Mana, [8] = Enum.PowerType.Mana },
    EVOKER = Enum.PowerType.Essence,
    HUNTER = nil,
    MAGE = { [62] = Enum.PowerType.ArcaneCharges },
    MONK = { [268] = "STAGGER", [269] = Enum.PowerType.Chi, [270] = nil },
    PALADIN = Enum.PowerType.HolyPower,
    PRIEST = { [258] = Enum.PowerType.Mana },
    ROGUE = Enum.PowerType.ComboPoints,
    SHAMAN = { [262] = Enum.PowerType.Mana },
    WARLOCK = Enum.PowerType.SoulShards,
    WARRIOR = nil
}

--- Check whether a shapeshift form ID corresponds to Bear/Dire Bear Form across clients.
--- @param form number|nil
--- @return boolean
function sfui.common.is_druid_bear_form(form)
    if not form or (issecretvalue and issecretvalue(form)) then return false end
    return form == 5 or form == 8 or (_G.DRUID_BEAR_FORM ~= nil and form == _G.DRUID_BEAR_FORM)
end

--- Check whether a spellID is the highest known rank via native C_ActionBar API when available.
--- @param spellID number
--- @return boolean|nil isHighest nil when native API is unavailable
function sfui.common.is_highest_spell_rank(spellID)
    if not spellID or (issecretvalue and issecretvalue(spellID)) or type(spellID) ~= "number" or spellID <= 0 then
        return true
    end
    if _G.C_ActionBar and type(_G.C_ActionBar.IsHighestSpellRank) == "function" then
        return _G.C_ActionBar.IsHighestSpellRank(spellID) ~= false
    end
    return nil
end

-- ────────────────────────────────────────────────────────────────────────────
-- Trailing-Edge Debounce & Unified Out-of-Combat Queue Delegation
-- ────────────────────────────────────────────────────────────────────────────
-- trailing-edge debounce: only the last call per key within `delay` seconds runs.
-- reuses a persistent slot and single timer per key to avoid per-event closures.
local _debounceSlots = {}
function sfui.common.debounce(key, delay, fn)
    if type(fn) ~= "function" then return end
    local cTimer = _G.C_Timer
    local hasNewTimer = cTimer and cTimer.NewTimer
    local hasAfter = cTimer and cTimer.After
    if not hasNewTimer and not hasAfter then
        local keyStr = tostring(key)
        local label = "debounce:" .. keyStr
        if sfui.events and sfui.events.SafeCall then
            sfui.events.SafeCall(fn, "debounce", keyStr, label)
        else
            fn()
        end
        return
    end

    local slot = _debounceSlots[key]
    if not slot then
        local keyStr = tostring(key)
        local label = "debounce:" .. keyStr
        slot = {
            fn = nil,
            deadline = 0,
            firesAt = 0,
            timer = nil,
            active = false,
            gen = 0,
        }
        slot.onFire = function()
            local now = _G.GetTime and _G.GetTime() or 0
            local rem = slot.deadline - now
            if rem > 0.005 and slot.deadline > (slot.firesAt + 0.005) then
                slot.firesAt = now + rem
                if cTimer.NewTimer then
                    slot.timer = cTimer.NewTimer(rem, slot.onFire)
                else
                    cTimer.After(rem, slot.onFire)
                end
                return
            end
            slot.timer = nil
            slot.active = false
            local cb = slot.fn
            slot.fn = nil
            if type(cb) == "function" then
                if sfui.events and sfui.events.SafeCall then
                    sfui.events.SafeCall(cb, "debounce", keyStr, label)
                else
                    cb()
                end
            end
        end
        _debounceSlots[key] = slot
    end

    local wait = delay or 0
    local now = _G.GetTime and _G.GetTime() or 0
    slot.fn = fn
    slot.deadline = now + wait

    if hasNewTimer then
        if slot.timer and (slot.deadline + 0.005) < slot.firesAt then
            slot.timer:Cancel()
            slot.timer = nil
            slot.active = false
        end
        if not slot.active then
            slot.active = true
            slot.firesAt = slot.deadline
            slot.timer = cTimer.NewTimer(wait, slot.onFire)
        end
    else
        -- C_Timer.After fallback (cannot cancel; guard with gen on shorter delay)
        if not slot.active or (slot.deadline + 0.005) < slot.firesAt then
            slot.active = true
            slot.firesAt = slot.deadline
            cTimer.After(wait, slot.onFire)
        end
    end
end

--- Cancel a pending trailing-edge debounce scheduled by `sfui.common.debounce(key, ...)`.
function sfui.common.cancel_debounce(key)
    local slot = _debounceSlots[key]
    if not slot then return end
    slot.fn = nil
    slot.active = false
    if slot.timer and slot.timer.Cancel then
        slot.timer:Cancel()
    end
    slot.timer = nil
end

--- Enqueue a callback via the unified priority-budgeted OOC queue in `core/safety.lua`.
--- Supports both legacy `run_after_combat(fn)` and keyed `run_after_combat(key, fn, ...)`.
function sfui.common.run_after_combat(keyOrFn, maybeFn, ...)
    if sfui.safety and sfui.safety.DeferOutOfCombat then
        if type(keyOrFn) == "function" then
            return sfui.safety.DeferOutOfCombat(nil, sfui.safety.OOC_P1, keyOrFn, maybeFn, ...)
        end
        return sfui.safety.DeferOutOfCombat(keyOrFn, maybeFn, ...)
    end
    local cb = type(keyOrFn) == "function" and keyOrFn or maybeFn
    if type(cb) == "function" and not InCombatLockdown() then
        cb(...)
    end
end
sfui.common.after_combat = sfui.common.run_after_combat
sfui.common.DeferOutOfCombat = sfui.safety and sfui.safety.DeferOutOfCombat

-- ------------------------------------------------------------
-- Central Combat State Tracker
-- ------------------------------------------------------------
-- InCombatLockdown() lags behind PLAYER_REGEN_DISABLED during event dispatch,
-- so any handlers running in that window (e.g. UPDATE_STEALTH or shapeshift openers)
-- read "out of combat" if relying solely on InCombatLockdown(). Similarly,
-- UnitAffectingCombat("player") is the authoritative unit combat state.
-- This helper maintains an event-driven flag synced with engine APIs.
local InCombatLockdown = _G.InCombatLockdown
local UnitAffectingCombat = _G.UnitAffectingCombat
local _centralInCombat = false

local function sync_combat_state()
    local locked = InCombatLockdown and InCombatLockdown()
    local affecting = UnitAffectingCombat and UnitAffectingCombat("player")
    _centralInCombat = (locked or affecting) and true or false
    sfui.in_combat = _centralInCombat
    return _centralInCombat
end

function sfui.common.is_in_combat(event)
    if event == "PLAYER_REGEN_DISABLED" then
        _centralInCombat = true
        sfui.in_combat = true
        return true
    end
    if event == "PLAYER_REGEN_ENABLED" then
        _centralInCombat = false
        sfui.in_combat = false
        return false
    end
    if _centralInCombat then return true end
    local locked = InCombatLockdown and InCombatLockdown()
    local affecting = UnitAffectingCombat and UnitAffectingCombat("player")
    if locked or affecting then
        _centralInCombat = true
        sfui.in_combat = true
        return true
    end
    return false
end

sfui.common.in_combat = sfui.common.is_in_combat
sfui.is_in_combat = sfui.common.is_in_combat
sfui.in_combat = false

sfui.events.RegisterEvent("PLAYER_REGEN_DISABLED", function()
    _centralInCombat = true
    sfui.in_combat = true
end)

sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED", function()
    _centralInCombat = false
    sfui.in_combat = false
end)

sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", sync_combat_state)
sfui.events.RegisterUnitEvent("UNIT_FLAGS", "player", sync_combat_state)
sfui.events.RegisterEvent("PLAYER_FLAGS_CHANGED", sync_combat_state)

sync_combat_state()

function sfui.common.get_state()
    return sfui.state and sfui.state.current or nil
end

-- ------------------------------------------------------------
-- Central Safe CVar Accessors (Combat Lockdown Protected)
-- ------------------------------------------------------------
local pendingCVars = {}

local function apply_cvar(cvar, strVal)
    local get = (_G.C_CVar and _G.C_CVar.GetCVar) or _G.GetCVar
    local set = (_G.C_CVar and _G.C_CVar.SetCVar) or _G.SetCVar
    if not set then return false end
    if get and get(cvar) == strVal then return true end
    local ok = pcall(set, cvar, strVal)
    if not ok and tonumber(strVal) ~= nil then
        ok = pcall(set, cvar, tonumber(strVal))
    end
    return ok
end

--- Safely sets a CVar without triggering combat lockdown / protected function errors.
--- If called while in combat lockdown, the change is queued and applied upon leaving combat.
--- @param cvar string CVar name
--- @param val any CVar value (coerced to string)
function sfui.common.set_cvar(cvar, val)
    if not cvar or val == nil then return false end
    local strVal = tostring(val)
    local get = (_G.C_CVar and _G.C_CVar.GetCVar) or _G.GetCVar

    -- Avoid setting if already matching
    if get and get(cvar) == strVal then
        pendingCVars[cvar] = nil
        return true
    end

    -- If in combat lockdown, SetCVar is protected and will throw a UI error. Defer until combat ends.
    if _G.InCombatLockdown and _G.InCombatLockdown() then
        if not pendingCVars[cvar] then
            sfui.common.run_after_combat(function()
                local queuedVal = pendingCVars[cvar]
                pendingCVars[cvar] = nil
                if queuedVal ~= nil then
                    apply_cvar(cvar, queuedVal)
                end
            end)
        end
        pendingCVars[cvar] = strVal
        return false
    end

    pendingCVars[cvar] = nil
    return apply_cvar(cvar, strVal)
end

--- Safely gets a CVar value
--- @param cvar string CVar name
--- @return string|nil
function sfui.common.get_cvar(cvar)
    if not cvar then return nil end
    local get = (_G.C_CVar and _G.C_CVar.GetCVar) or _G.GetCVar
    return get and get(cvar)
end

-- ------------------------------------------------------------
-- Central Vehicle and Dragonflying / Skyriding State Cache
-- ------------------------------------------------------------
local _dragonflyingCache = nil
local _getBonusIdx = C_ActionBar and C_ActionBar.GetBonusBarIndex or GetBonusBarIndex
local _getBonusOff = C_ActionBar and C_ActionBar.GetBonusBarOffset or GetBonusBarOffset

function sfui.common.invalidate_dragonflying_cache()
    _dragonflyingCache = nil
end

function sfui.common.is_dragonflying()
    if _dragonflyingCache ~= nil then return _dragonflyingCache end
    local cur = sfui.state and sfui.state.current
    if cur and cur.revision > 0 and cur.isDragonriding then
        _dragonflyingCache = true
        return true
    end
    local isFlying, canGlide = false, false
    if C_PlayerInfo and C_PlayerInfo.GetGlidingInfo then
        isFlying, canGlide = C_PlayerInfo.GetGlidingInfo()
    end
    local hasSkyridingBar = _getBonusIdx and _getBonusOff and
        (_getBonusIdx() == 11 and _getBonusOff() == 5) or false
    local hasVigor = (_G.UnitPowerMax and (_G.UnitPowerMax("player", 29) or 0) > 0) and
        (sfui.safety and sfui.safety.is_mounted_or_travel_form and sfui.safety.is_mounted_or_travel_form()) or false
    _dragonflyingCache = (isFlying or hasVigor or (canGlide and hasSkyridingBar)) and true or false
    return _dragonflyingCache
end
if sfui.safety then
    sfui.safety.IsDragonriding = sfui.common.is_dragonflying
end
sfui.common.IsDragonriding = sfui.common.is_dragonflying

function sfui.common.is_in_vehicle()
    if sfui.common.is_dragonflying() then return false end
    local cur = sfui.state and sfui.state.current
    if cur and cur.revision > 0 and cur.inVehicle then
        return true
    end
    if UnitInVehicle("player") or UnitHasVehicleUI("player") then return true end
    if UnitExists("vehicle") and UnitVehicleSkin and UnitVehicleSkin("player") ~= nil then return true end
    if C_ActionBar and C_ActionBar.HasVehicleActionBar and C_ActionBar.HasVehicleActionBar() then return true end
    return false
end

local function on_glide_or_vehicle_event()
    sfui.common.invalidate_dragonflying_cache()
end

sfui.events.RegisterEvent("PLAYER_CAN_GLIDE_CHANGED", on_glide_or_vehicle_event)
sfui.events.RegisterEvent("PLAYER_IS_GLIDING_CHANGED", on_glide_or_vehicle_event)
sfui.events.RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED", on_glide_or_vehicle_event)
sfui.events.RegisterEvent("UPDATE_SHAPESHIFT_FORM", on_glide_or_vehicle_event)
sfui.events.RegisterUnitEvents({ "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }, "player", on_glide_or_vehicle_event)
sfui.events.RegisterEvent("VEHICLE_UPDATE", on_glide_or_vehicle_event)
sfui.events.RegisterEvent("UPDATE_VEHICLE_ACTIONBAR", on_glide_or_vehicle_event)
sfui.events.RegisterEvent("UPDATE_OVERRIDE_ACTIONBAR", on_glide_or_vehicle_event)
sfui.events.RegisterEvent("UPDATE_POSSESS_BAR", on_glide_or_vehicle_event)
sfui.events.RegisterEvent("UPDATE_BONUS_ACTIONBAR", on_glide_or_vehicle_event)
sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", on_glide_or_vehicle_event)


function sfui.common.update_widget_bar(widget_frame, icons_pool, labels_pool, source_data, get_details_func)
    if not widget_frame then return end
    local cfg = sfui.config.widget_bar
    local last_icon = nil
    local i = 1
    for _, itemID in ipairs(source_data) do
        local details = get_details_func(itemID)
        if details then
            local icon = icons_pool[i]
            if not icon then
                icon = CreateFrame("Button", nil, widget_frame)
                icon:SetSize(cfg.icon_size, cfg.icon_size)
                local texture = icon:CreateTexture(nil, "ARTWORK")
                texture:SetAllPoints(icon)
                icon.texture = texture
                icon:SetScript("OnEnter", details.on_enter)
                icon:SetScript("OnLeave", details.on_leave)
                icon:SetScript("OnMouseUp", details.on_mouseup)
                icons_pool[i] = icon
            end
            local label = labels_pool[i]
            if not label then
                label = widget_frame:CreateFontString(nil, "OVERLAY", sfui.config.font_small)
                label:SetPoint("TOP", icon, "BOTTOM", 0, cfg.label_offset_y)
                label:SetTextColor(cfg.label_color[1], cfg.label_color[2], cfg.label_color[3])
                labels_pool[i] = label
            end
            icon.id = itemID
            icon.texture:SetTexture(details.texture or sfui.config.textures.gold_icon)
            label:SetText(details.quantity)
            if i == 1 then
                icon:SetPoint("TOPLEFT", cfg.spacing or 5, -(cfg.spacing or 5))
            elseif last_icon then
                icon:SetPoint("TOPLEFT", last_icon, "TOPRIGHT", cfg.icon_spacing, 0)
            end
            icon:Show()
            label:Show()
            last_icon = icon
            i = i + 1
        end
    end
    for j = i, #icons_pool do icons_pool[j]:Hide() end
    for j = i, #labels_pool do labels_pool[j]:Hide() end
    if last_icon and not InCombatLockdown() then
        local left = widget_frame:GetLeft()
        if left then
            widget_frame:SetWidth(last_icon:GetRight() - left + (cfg.spacing or 5))
        end
        if CharacterFrame:IsShown() then widget_frame:Show() end
    else
        widget_frame:Hide()
    end
end

function sfui.common.get_primary_resource()
    local pClass = sfui.common.get_player_class()
    if not pClass then return nil end

    local isClassic = (sfui.compat and (sfui.compat.has.camelot or sfui.compat.is_classic_era or sfui.compat.is_classic))
        or (sfui.version and (sfui.version.classic_era or sfui.version.camelot or not sfui.version.retail))

    if isClassic then
        if pClass == "HUNTER" then
            return Enum.PowerType.Mana or 0
        end
        if UnitPowerType then
            local uType = UnitPowerType("player")
            if uType ~= nil then
                return uType
            end
        end
    end

    if pClass == "DRUID" then
        local form = GetShapeshiftFormID and GetShapeshiftFormID() or 0
        local druidCache = primaryResourcesCache[pClass]
        local res = druidCache and druidCache[form]
        if res ~= nil then return res end
        if UnitPowerType then
            return UnitPowerType("player")
        end
        return Enum.PowerType.Mana or 0
    end

    local cache = primaryResourcesCache[pClass]
    local res
    if type(cache) == "table" then
        local specID = sfui.common.get_current_spec_id()
        res = cache[specID]
        if res == nil and cache[0] ~= nil then
            res = cache[0]
        end
    else
        res = cache
    end

    if res == nil and UnitPowerType then
        res = UnitPowerType("player")
    end

    return res or Enum.PowerType.Mana or 0
end

function sfui.common.get_secondary_resource()
    local pClass = sfui.common.get_player_class()
    if not pClass then return nil end

    local isClassic = sfui.isClassic

    if isClassic and pClass ~= "ROGUE" and pClass ~= "DRUID" then
        sfui.bars.bar1_in_use = false
        return nil
    end

    local res
    if pClass == "DRUID" then
        local form = GetShapeshiftFormID and GetShapeshiftFormID() or 0
        local isCamelotOrClassic = sfui.isClassicClient
        if isCamelotOrClassic then
            if form == 1 then
                res = Enum.PowerType.ComboPoints
            elseif sfui.common.is_druid_bear_form(form) or (UnitPowerType and UnitPowerType("player") ~= Enum.PowerType.Mana) then
                res = Enum.PowerType.Mana
            end
        else
            local druidCache = secondaryResourcesCache[pClass]
            res = druidCache and druidCache[form]
        end
    else
        local cache = secondaryResourcesCache[pClass]
        if type(cache) == "table" then
            local specID = sfui.common.get_current_spec_id()
            res = cache[specID]
        else
            res = cache
        end
    end

    sfui.bars.bar1_in_use = (res ~= nil)
    return res
end

-- ────────────────────────────────────────────────────────────────────────────
-- UI Widgets & Styling Note:
-- Factory methods (create_bar, create_panel, create_border, create_button,
-- create_flat_button, create_slider_input, create_checkbox, set_color,
-- create_font_string, etc.) are located in sfui/core/widgets.lua and
-- sfui/core/colors.lua and bound to sfui.common.*.
-- ────────────────────────────────────────────────────────────────────────────

local sharedScanTooltip
function sfui.common.get_scan_tooltip()
    if not sharedScanTooltip and _G.CreateFrame then
        sharedScanTooltip = _G.CreateFrame("GameTooltip", "SfuiScanTooltip", _G.UIParent, "GameTooltipTemplate")
        if sharedScanTooltip then
            sharedScanTooltip._sfuiIsScanner = true
            sfui.scanTooltip = sharedScanTooltip
        end
    end
    if sharedScanTooltip then
        sharedScanTooltip._sfuiIsScanner = true
        sfui.scanTooltip = sharedScanTooltip
        local owner = _G.UIParent or _G.WorldFrame
        if sharedScanTooltip.SetOwner and owner then
            sharedScanTooltip:SetOwner(owner, "ANCHOR_NONE")
        end
        if sharedScanTooltip.ClearLines then
            sharedScanTooltip:ClearLines()
        end
    end
    return sharedScanTooltip, "SfuiScanTooltip"
end

--- Iterate tooltip left/right lines for either a link/itemID or a custom tip setup function.
--- Automatically filters secret values and stops early if `visitorFn(leftText, rightText, lineIdx, leftFS, rightFS)` returns truthy.
function sfui.common.scan_tooltip_lines(setupOrLink, visitorFn)
    if type(visitorFn) ~= "function" or not setupOrLink then return false end
    if type(setupOrLink) ~= "function" and C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local arg = type(setupOrLink) == "number" and ("item:" .. setupOrLink) or setupOrLink
        local data = C_TooltipInfo.GetHyperlink(arg)
        if data and data.lines then
            for idx, line in ipairs(data.lines) do
                local lTxt = (not issecretvalue(line.leftText) and type(line.leftText) == "string") and line.leftText or nil
                local rTxt = (not issecretvalue(line.rightText) and type(line.rightText) == "string") and line.rightText or nil
                if lTxt or rTxt then
                    if visitorFn(lTxt or "", rTxt, idx, nil, nil, line) then
                        return true
                    end
                end
            end
            return false
        end
    end

    local tip, tipName = sfui.common.get_scan_tooltip()
    if not tip then return false end
    if type(setupOrLink) == "function" then
        setupOrLink(tip)
    elseif type(setupOrLink) == "number" then
        if tip.SetItemByID then
            tip:SetItemByID(setupOrLink)
        elseif tip.SetHyperlink then
            tip:SetHyperlink("item:" .. setupOrLink)
        end
    elseif type(setupOrLink) == "string" and tip.SetHyperlink then
        tip:SetHyperlink(setupOrLink)
    end

    local numLines = (tip.NumLines and tip:NumLines()) or 0
    for i = 1, numLines do
        local fsL = _G[tipName .. "TextLeft" .. i]
        local fsR = _G[tipName .. "TextRight" .. i]
        local rawL = fsL and fsL.GetText and fsL:GetText()
        local rawR = fsR and fsR.GetText and fsR:GetText()
        local lTxt = (not issecretvalue(rawL) and type(rawL) == "string") and rawL or nil
        local rTxt = (not issecretvalue(rawR) and type(rawR) == "string") and rawR or nil
        if lTxt or rTxt then
            if visitorFn(lTxt or "", rTxt, i, fsL, fsR, nil) then
                if tip.Hide then tip:Hide() end
                return true
            end
        end
    end
    if tip.Hide then tip:Hide() end
    return false
end

function sfui.common.is_item_known(itemLink)
    if not itemLink then return false end

    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local data = C_TooltipInfo.GetHyperlink(itemLink)
        if data and data.lines then
            for _, line in ipairs(data.lines) do
                local text = line.leftText
                if text then
                    if text == ITEM_SPELL_KNOWN or text == "Already known" then
                        return true
                    end
                    if string.find(text, "You've collected this appearance") then
                        return true
                    end
                end
            end
        end
    else
        local tip, tipName = sfui.common.get_scan_tooltip()
        if tip and tip.SetHyperlink then
            tip:SetHyperlink(itemLink)
            local numLines = (tip.NumLines and tip:NumLines()) or 0
            for i = 1, numLines do
                local fs = _G[tipName .. "TextLeft" .. i]
                local text = fs and fs:GetText()
                if text then
                    if text == ITEM_SPELL_KNOWN or text == "Already known" or string.find(text, "Already known", 1, true) then
                        return true
                    end
                end
            end
        end
    end

    local itemID = sfui.items and sfui.items.get_item_id and sfui.items.get_item_id(itemLink)
    if itemID then
        if C_TransmogCollection and C_TransmogCollection.GetItemInfo then
            local _, sourceID = C_TransmogCollection.GetItemInfo(itemID)
            if sourceID and C_TransmogCollection.GetAppearanceSourceInfo then
                local _, _, _, _, isCollected = C_TransmogCollection.GetAppearanceSourceInfo(
                    sourceID)
                if isCollected then
                    return true
                end
            end
        end

        if C_ToyBox and C_ToyBox.GetToyInfo then
            local toyID = C_ToyBox.GetToyInfo(itemID)
            if toyID and PlayerHasToy and PlayerHasToy(itemID) then return true end
        end
    end

    return false
end

function sfui.common.is_spell_known(spellID)
    if not spellID then return false end
    local sID = tonumber(spellID) or spellID

    local C_SpellBook = _G.C_SpellBook
    local Enum = _G.Enum
    if C_SpellBook then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
        if C_SpellBook.IsSpellKnown and bank then
            local ok, known = pcall(C_SpellBook.IsSpellKnown, sID, bank)
            if ok and known then return true end
        end
        if C_SpellBook.IsSpellInSpellBook and bank then
            local ok, known = pcall(C_SpellBook.IsSpellInSpellBook, sID, bank, true)
            if ok and known then return true end
        end
        if C_SpellBook.IsSpellKnownOrInSpellBook then
            local ok, known = pcall(C_SpellBook.IsSpellKnownOrInSpellBook, sID)
            if ok and known then return true end
        end
        if C_SpellBook.FindSpellBookSlotForSpell then
            local ok, slot = pcall(C_SpellBook.FindSpellBookSlotForSpell, sID)
            if ok and slot and slot > 0 then return true end
        end
    end

    local spellApi = _G.C_Spell
    if spellApi then
        if spellApi.IsSpellKnown then
            local ok, known = pcall(spellApi.IsSpellKnown, sID)
            if ok and known then return true end
        end
        if spellApi.IsSpellKnownOrOverridesKnown then
            local ok, known = pcall(spellApi.IsSpellKnownOrOverridesKnown, sID)
            if ok and known then return true end
        end
    end

    if _G.IsPlayerSpell then
        local ok, known = pcall(_G.IsPlayerSpell, sID)
        if ok and known then return true end
    end
    if _G.IsSpellKnown then
        local ok, known = pcall(_G.IsSpellKnown, sID)
        if ok and known then return true end
    end

    return false
end

function sfui.common.check_flyout_slot(flyoutID, targetSpellID)
    if not flyoutID then return false end
    local getInfo = _G.GetFlyoutInfo or (_G.C_SpellBook and _G.C_SpellBook.GetFlyoutInfo)
    local getSlot = _G.GetFlyoutSlotInfo or (_G.C_SpellBook and _G.C_SpellBook.GetFlyoutSlotInfo)
    if not getInfo or not getSlot then return false end
    local info1, _, info3 = getInfo(flyoutID)
    local numSlots = (type(info1) == "table" and info1.numSlots) or info3 or 0
    for i = 1, numSlots do
        local r1, r2, r3 = getSlot(flyoutID, i)
        local sID, isKnown
        if type(r1) == "table" then
            sID = r1.spellID or r1.overrideSpellID
            isKnown = r1.isKnown
        else
            sID = r1
            local overrideID = r2
            isKnown = r3
            if overrideID == targetSpellID then sID = overrideID end
        end
        if sID == targetSpellID and isKnown then
            return true
        end
    end
    return false
end

function sfui.common.is_quest_completed(questID)
    if not questID then return false end
    if sfui.queststate and sfui.queststate.IsCompleted then
        return sfui.queststate.IsCompleted(questID)
    end
    if _G.C_QuestLog and _G.C_QuestLog.IsQuestFlaggedCompleted then
        return _G.C_QuestLog.IsQuestFlaggedCompleted(questID) == true
    end
    if _G.IsQuestFlaggedCompleted then
        return _G.IsQuestFlaggedCompleted(questID) == true
    end
    return false
end

function sfui.common.is_toy_known(toyID)
    if not toyID then return false end
    local id = tonumber(toyID)
    if not id then return false end
    local PlayerHasToy = _G.PlayerHasToy
    if PlayerHasToy then
        local ok, hasToy = pcall(PlayerHasToy, id)
        if ok and hasToy then return true end
    end
    local C_ToyBox = _G.C_ToyBox
    if C_ToyBox and C_ToyBox.PlayerHasToy then
        local ok, hasToy = pcall(C_ToyBox.PlayerHasToy, id)
        if ok and hasToy then return true end
    end
    return false
end

function sfui.common.is_item_toy(itemID)
    if not itemID then return false end
    local id = tonumber(itemID)
    if not id then return false end
    if _G.PlayerHasToy then
        local ok, hasToy = pcall(_G.PlayerHasToy, id)
        if ok and hasToy then return true end
    end
    if _G.C_ToyBox then
        if _G.C_ToyBox.GetToyInfo then
            local ok, toyID = pcall(_G.C_ToyBox.GetToyInfo, id)
            if ok and toyID then return true end
        end
        if _G.C_ToyBox.GetToyLink then
            local ok, link = pcall(_G.C_ToyBox.GetToyLink, id)
            if ok and link then return true end
        end
    end
    return false
end

function sfui.common.shorten_name(name, length)
    if not name or type(name) ~= "string" then return "" end
    length = length or 25
    if string.len(name) <= length then return name end
    return string.sub(name, 1, length - 3) .. "..."
end

-- Shared Masque group for all sfui buttons
function sfui.common.get_masque_group()
    -- Check global setting
    local enabled = sfui.config.icon_panel_global_defaults.enableMasque
    if SfuiDB and SfuiDB.iconGlobalSettings and SfuiDB.iconGlobalSettings.enableMasque ~= nil then
        enabled = SfuiDB.iconGlobalSettings.enableMasque
    end

    if not enabled then
        return nil
    end

    local Masque = LibStub and LibStub("Masque", true)
    if not Masque then return nil end
    local group = Masque:Group("sfui")
    if group and not group._sfui_init then
        -- Set "Dream" as the preferred default skin with safety checks
        if group.Skin then
            group:Skin("Dream")
        elseif group.SetSkin then
            group:SetSkin("Dream")
        end
        group._sfui_init = true
    end
    return group
end

-- Centralized Helper to Sync Frame with Masque State
function sfui.common.sync_masque(frame, subElements)
    if not frame then return end
    if InCombatLockdown() then return end
    local Masque = LibStub and LibStub("Masque", true)
    if not Masque then return end
    local group = Masque:Group("sfui")
    if not group then return end

    local enabled = sfui.config.icon_panel_global_defaults.enableMasque
    if SfuiDB and SfuiDB.iconGlobalSettings and SfuiDB.iconGlobalSettings.enableMasque ~= nil then
        enabled = SfuiDB.iconGlobalSettings.enableMasque
    end

    if enabled then
        if not frame._isMasqued then
            group:AddButton(frame, subElements)
            frame._isMasqued = true
        end
    else
        if frame._isMasqued then
            group:RemoveButton(frame)
            frame._isMasqued = false
        end
    end
end

-- ========================
-- Item Utilities
-- ========================


-- Checks if a decor item grants House XP (e.g. uncollected first-time bonus)
function sfui.common.decor_grants_xp(link)
    if not link then return false end
    local itemID = sfui.common.get_item_id_from_link(link)
    if not itemID then return false end

    if C_HousingCatalog and C_HousingCatalog.GetCatalogEntryInfoByItem then
        local ok, info = pcall(C_HousingCatalog.GetCatalogEntryInfoByItem, itemID)
        if ok and info then
            if info.firstAcquisitionBonus and info.firstAcquisitionBonus > 0 then
                return true, info.firstAcquisitionBonus
            end
            return false
        end
    end

    if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
        local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
        if ok and data and data.lines then
            for i = 1, #data.lines do
                local line = data.lines[i]
                local text = line and (line.leftText or (line.args and line.args[2] and line.args[2].stringVal))
                if text and (text:find("House XP", 1, true) or text:find("First%-Time Collection Bonus", 1, true)) then
                    return true
                end
            end
        end
    end
    return false
end

-- Checks if the player is currently in a Player Housing zone (Razorwind Shores, Founder's Point, houses, plots, neighborhoods)
function sfui.common.is_housing_zone()
    -- 1. Official C_Housing APIs (Patch 12.0+)
    if C_Housing then
        if C_Housing.IsOnNeighborhoodMap and C_Housing.IsOnNeighborhoodMap() then return true end
        if C_Housing.IsInsideHouseOrPlot and C_Housing.IsInsideHouseOrPlot() then return true end
        if C_Housing.IsInsideHouse and C_Housing.IsInsideHouse() then return true end
        if C_Housing.IsInsidePlot and C_Housing.IsInsidePlot() then return true end
        if C_Housing.GetCurrentNeighborhoodGUID and C_Housing.GetCurrentNeighborhoodGUID() then return true end
    end
    if C_HousingNeighborhood and C_HousingNeighborhood.GetNeighborhoodMapData then
        local ok, data = pcall(C_HousingNeighborhood.GetNeighborhoodMapData)
        if ok and data and #data > 0 then return true end
    end

    -- 2. Instance Info Name check (Razorwind Shores, Founder's Point, etc.)
    if _G.GetInstanceInfo then
        local instName = _G.GetInstanceInfo()
        if instName and instName ~= "" then
            local lower = instName:lower()
            if lower:find("razorwind") or lower:find("founder") or lower:find("housing") or lower:find("neighborhood") then
                return true
            end
        end
    end

    -- 3. Area and Subzone text checks
    local zone = (_G.GetRealZoneText and _G.GetRealZoneText()) or (_G.GetZoneText and _G.GetZoneText()) or ""
    if zone ~= "" then
        local lower = zone:lower()
        if lower:find("razorwind") or lower:find("founder") or lower:find("housing") or lower:find("neighborhood") then
            return true
        end
    end

    local subzone = (_G.GetSubZoneText and _G.GetSubZoneText()) or (_G.GetMinimapZoneText and _G.GetMinimapZoneText()) or
    ""
    if subzone ~= "" then
        local lower = subzone:lower()
        if lower:find("razorwind") or lower:find("founder") then
            return true
        end
    end

    -- 4. Map Name check via C_Map
    local mapName = sfui.common.get_player_map_name()
    if mapName then
        local lower = mapName:lower()
        if lower:find("razorwind") or lower:find("founder") or lower:find("housing") or lower:find("neighborhood") then
            return true
        end
    end

    return false
end

-- ========================
-- Utility Helpers
-- ========================



function sfui.initialize_database()
    if type(SfuiDB) ~= "table" then SfuiDB = {} end
    SfuiDB.iconGlobalSettings = SfuiDB.iconGlobalSettings or {}
    local igs = SfuiDB.iconGlobalSettings
    local g = sfui.config.icon_panel_global_defaults
    if igs.enableMasque == nil then igs.enableMasque = g.enableMasque end
    if igs.readyGlow == nil then igs.readyGlow = g.readyGlow end
    if igs.glowType == nil then igs.glowType = g.glowType or "pixel" end

    local isCamClient = (sfui.isCamelot or (sfui.compat and sfui.compat.is_camelot))
    local fallbackTheme = isCamClient and "camelot" or "modern"
    local activeThemeID = (sfui.theme and sfui.theme.GetActiveThemeID and sfui.theme.GetActiveThemeID()) or fallbackTheme
    local activeTheme = sfui.theme and sfui.theme.GetTheme and sfui.theme.GetTheme(activeThemeID)
    local isBronzeCamelot = isCamClient and (activeThemeID == "camelot" or activeThemeID == "bronze")
    local defaultBarTexture = (activeTheme and (activeTheme.barTexture or (activeTheme.bars and activeTheme.bars.texture)))
        or (isBronzeCamelot and "Blizzard Nameplate")
        or "Flat"

    if type(SfuiDB.barTexture) ~= "string" or SfuiDB.barTexture == "" then
        SfuiDB.barTexture = defaultBarTexture
    elseif isBronzeCamelot and SfuiDB.barTexture == "Flat" and not SfuiDB._barTextureCustomized then
        -- Automatically swap Camelot to Blizzard Nameplate if still using the legacy default "Flat"
        SfuiDB.barTexture = "Blizzard Nameplate"
    end
    sfui.config.barTexture = sfui.widgets.get_bar_texture()
    SfuiDB.absorbBarColor = SfuiDB.absorbBarColor or sfui.config.absorbBarColor

    SfuiDB.minimap_icon = SfuiDB.minimap_icon or { hide = false }
    if SfuiDB.minimap_square == nil then
        SfuiDB.minimap_square = not isBronzeCamelot
    elseif isBronzeCamelot and SfuiDB.minimap_square == true and not SfuiDB._minimapSquareCustomized then
        -- Automatically default Bronze Camelot theme to round minimap if still using legacy default
        SfuiDB.minimap_square = false
    end
    if SfuiDB.minimap_square_bronze == nil then
        SfuiDB.minimap_square_bronze = (sfui.config and sfui.config.minimap and sfui.config.minimap.square_bronze ~= nil)
            and sfui.config.minimap.square_bronze
            or isBronzeCamelot
    end
    if SfuiDB.minimap_width == nil then SfuiDB.minimap_width = (sfui.config and sfui.config.minimap and (sfui.config.minimap.width or sfui.config.minimap.default_size)) or
        220 end
    if SfuiDB.minimap_height == nil then SfuiDB.minimap_height = (sfui.config and sfui.config.minimap and (sfui.config.minimap.height or sfui.config.minimap.default_size)) or
        220 end
    SfuiDB.minimap_collect_buttons = (SfuiDB.minimap_collect_buttons == nil) and true or SfuiDB.minimap_collect_buttons
    SfuiDB.minimap_dock_mail = (SfuiDB.minimap_dock_mail == nil) and true or SfuiDB.minimap_dock_mail
    SfuiDB.minimap_system_mode = SfuiDB.minimap_system_mode or "system"
    if SfuiDB.minimap_rearrange == nil then SfuiDB.minimap_rearrange = true end
    SfuiDB.minimap_buttons_mouseover = (SfuiDB.minimap_buttons_mouseover == nil) and false or
        SfuiDB.minimap_buttons_mouseover
    if SfuiDB.minimap_show_status == nil then SfuiDB.minimap_show_status = true end
    if SfuiDB.minimap_show_location == nil then SfuiDB.minimap_show_location = true end
    if SfuiDB.minimap_zone_x == nil or not SfuiDB._minimapZoneCustomized then
        SfuiDB.minimap_zone_x = (sfui.config and sfui.config.minimap and sfui.config.minimap.zone_x) or 0
    end
    if SfuiDB.minimap_zone_y == nil or not SfuiDB._minimapZoneCustomized or SfuiDB.minimap_zone_y == 50 or SfuiDB.minimap_zone_y == 40 or SfuiDB.minimap_zone_y == 30 or SfuiDB.minimap_zone_y == 10 then
        SfuiDB.minimap_zone_y = (sfui.config and sfui.config.minimap and sfui.config.minimap.zone_y) or 35
        SfuiDB._minimapZoneCustomized = nil
    end
    if SfuiDB.minimap_masque == nil then SfuiDB.minimap_masque = true end
    if SfuiDB.minimap_auto_zoom == nil then SfuiDB.minimap_auto_zoom = true end
    if SfuiDB.minimap_auto_zoom_delay == nil then SfuiDB.minimap_auto_zoom_delay = 5 end
    if SfuiDB.minimap_button_x == nil then SfuiDB.minimap_button_x = (sfui.config and sfui.config.minimap and sfui.config.minimap.button_bar and sfui.config.minimap.button_bar.defaultX) or
        0 end
    if SfuiDB.minimap_button_y == nil then SfuiDB.minimap_button_y = (sfui.config and sfui.config.minimap and sfui.config.minimap.button_bar and sfui.config.minimap.button_bar.defaultY) or
        0 end
    if SfuiDB.minimap_x == nil then SfuiDB.minimap_x = (sfui.config and sfui.config.minimap and sfui.config.minimap.x) or
        0 end
    if SfuiDB.minimap_y == nil or (SfuiDB.minimap_y == 0 and SfuiDB.minimap_point == "TOPRIGHT" and not SfuiDB._minimapPositionCustomized) then
        SfuiDB.minimap_y = (sfui.config and sfui.config.minimap and sfui.config.minimap.y) or 35
    end
    if SfuiDB.minimap_point == nil or (SfuiDB.minimap_point == "TOPRIGHT" and not SfuiDB._minimapPositionCustomized) then
        SfuiDB.minimap_point = (sfui.config and sfui.config.minimap and sfui.config.minimap.point) or "BOTTOMRIGHT"
    end
    if SfuiDB.minimap_relative_point == nil or (SfuiDB.minimap_relative_point == "TOPRIGHT" and not SfuiDB._minimapPositionCustomized) then
        SfuiDB.minimap_relative_point = (sfui.config and sfui.config.minimap and sfui.config.minimap.relative_point) or
        "BOTTOMRIGHT"
    end
    if SfuiDB.showBoonsDetails == nil then SfuiDB.showBoonsDetails = true end
    if SfuiDB.autoSellGreys == nil then SfuiDB.autoSellGreys = true end
    if SfuiDB.autoRepair == nil then SfuiDB.autoRepair = true end
    if SfuiDB.maxAutoRepairCost == nil then SfuiDB.maxAutoRepairCost = 5000 end
    if SfuiDB.autoRankUp == nil then SfuiDB.autoRankUp = true end
    if SfuiDB.repairThreshold == nil then SfuiDB.repairThreshold = 90 end
    if SfuiDB.enableMasterHammer == nil then SfuiDB.enableMasterHammer = true end
    if SfuiDB.enableMerchant == nil then SfuiDB.enableMerchant = true end
    if SfuiDB.repairIconColor == nil then SfuiDB.repairIconColor = sfui.config.masterHammer.defaultColor end
    if SfuiDB.enableCursorRing == nil then SfuiDB.enableCursorRing = true end
    if SfuiDB.cursorRingScale == nil then SfuiDB.cursorRingScale = 1.0 end
    if SfuiDB.cursorRing144hz == nil then SfuiDB.cursorRing144hz = false end
    if SfuiDB.useSpecColor == nil then SfuiDB.useSpecColor = true end
    if SfuiDB.specColorFallback == nil then SfuiDB.specColorFallback = { 1, 1, 1, 1 } end
    if SfuiDB.altMailRouting == nil then
        SfuiDB.altMailRouting = {
            enabled               = true,
            autoOpenAtMailbox     = true,
            disenchanterGUID      = nil,
            disenchantQuality     = 2,
            disenchantQualityMode = "all",
            disenchantWeapons     = true,
            disenchantArmor       = true,
            routes                = {},
            ignoredItems          = {},
        }
    end

    -- Bar settings
    if SfuiDB.healthBarX == nil then SfuiDB.healthBarX = 0 end
    if SfuiDB.healthBarY == nil then SfuiDB.healthBarY = 300 end
    if SfuiDB.enableHealthBar == nil then SfuiDB.enableHealthBar = true end
    if SfuiDB.enablePowerBar == nil then SfuiDB.enablePowerBar = true end
    if SfuiDB.enableSecondaryPowerBar == nil then SfuiDB.enableSecondaryPowerBar = true end
    if SfuiDB.enableVigorBar == nil then SfuiDB.enableVigorBar = true end
    if SfuiDB.enableMountSpeedBar == nil then SfuiDB.enableMountSpeedBar = true end
    if SfuiDB.enableSwingBars == nil then SfuiDB.enableSwingBars = true end
    if SfuiDB.enableTargetBar == nil then SfuiDB.enableTargetBar = true end
    if SfuiDB.enableThreatBar == nil then SfuiDB.enableThreatBar = true end
    if SfuiDB.threatBarGroup == nil then SfuiDB.threatBarGroup = true end
    if SfuiDB.threatBarPet == nil then SfuiDB.threatBarPet = true end
    if SfuiDB.threatBarSolo == nil then SfuiDB.threatBarSolo = false end
    if SfuiDB.enablePetBar == nil then SfuiDB.enablePetBar = true end
    if SfuiDB.bars_oocAlways == nil then SfuiDB.bars_oocAlways = false end
    if SfuiDB.bars_showHealthMissing == nil then SfuiDB.bars_showHealthMissing = true end
    if SfuiDB.bars_showPowerMissing == nil then SfuiDB.bars_showPowerMissing = false end
    if SfuiDB.bars_showCasting == nil then SfuiDB.bars_showCasting = false end
    if SfuiDB.bars_showFriendlyTarget == nil then SfuiDB.bars_showFriendlyTarget = false end

    -- Castbar settings
    if SfuiDB.castBarEnabled == nil then SfuiDB.castBarEnabled = sfui.config.castBar.enabled end
    if SfuiDB.castBarX == nil then SfuiDB.castBarX = sfui.config.castBar.pos.x end
    if SfuiDB.castBarY == nil then SfuiDB.castBarY = sfui.config.castBar.pos.y end
    sfui.config.castBar.enabled = SfuiDB.castBarEnabled
    sfui.config.castBar.pos.x = SfuiDB.castBarX
    sfui.config.castBar.pos.y = SfuiDB.castBarY

    if SfuiDB.targetCastBarEnabled == nil then SfuiDB.targetCastBarEnabled = sfui.config.targetCastBar.enabled end
    if SfuiDB.targetCastBarX == nil then SfuiDB.targetCastBarX = sfui.config.targetCastBar.pos.x end
    if SfuiDB.targetCastBarY == nil then SfuiDB.targetCastBarY = sfui.config.targetCastBar.pos.y end
    sfui.config.targetCastBar.enabled = SfuiDB.targetCastBarEnabled
    sfui.config.targetCastBar.pos.x = SfuiDB.targetCastBarX
    sfui.config.targetCastBar.pos.y = SfuiDB.targetCastBarY

    -- automation settings
    if SfuiDB.auto_role_check == nil then SfuiDB.auto_role_check = true end
    if SfuiDB.auto_sign_lfg == nil then SfuiDB.auto_sign_lfg = true end
    if SfuiDB.trainAllButton == nil then SfuiDB.trainAllButton = true end
    if SfuiDB.autoDungeonPortalPopup == nil then SfuiDB.autoDungeonPortalPopup = true end
    if SfuiDB.portalPopupOnlyWhenFull == nil then SfuiDB.portalPopupOnlyWhenFull = true end

    -- Tracked Bars
    SfuiDB.trackedBars = SfuiDB.trackedBars or {}
    if SfuiDB.trackedBarsX == nil then SfuiDB.trackedBarsX = -300 end
    if SfuiDB.trackedBarsY == nil then SfuiDB.trackedBarsY = 300 end
    local tbAnchor = SfuiDB.trackedBars.anchor
    local isLegacyZero = tbAnchor and (tbAnchor.point == nil) and (tbAnchor.x == 0 and tbAnchor.y == 0)
    if not tbAnchor or (tbAnchor.x == nil and tbAnchor.y == nil) or isLegacyZero then
        SfuiDB.trackedBars.anchor = {
            point = "BOTTOM",
            relPoint = "BOTTOM",
            x = SfuiDB.trackedBarsX or -300,
            y = SfuiDB.trackedBarsY or 300,
        }
    end

    -- Actionbars lock state & shift-to-drag sync
    SfuiDB.actionbars = SfuiDB.actionbars or {}
    if SfuiDB.actionbars.lockButtons == nil then
        SfuiDB.actionbars.lockButtons = (sfui.config and sfui.config.actionbars and sfui.config.actionbars.lockButtons ~= nil) and
        sfui.config.actionbars.lockButtons or true
    end
    sfui.common.set_cvar("lockActionBars", SfuiDB.actionbars.lockButtons and 1 or 0)
    if _G.Settings and _G.Settings.SetValue then
        pcall(_G.Settings.SetValue, "lockActionBars", SfuiDB.actionbars.lockButtons)
    end
    if _G.SetModifiedClick then
        local mod = SfuiDB.actionbars.movementModifier
            or (sfui.config and sfui.config.actionbars and sfui.config.actionbars.movementModifier)
            or "SHIFT"
        _G.SetModifiedClick("PICKUPACTION", mod)
    end
    if _G.LoadBindings and _G.Enum and _G.Enum.BindingSet then
        pcall(_G.LoadBindings, _G.Enum.BindingSet.Account)
    end
end

-- Robust player key generator resilient to realmless architectures and first+last names
local _cached_player_key = nil
function sfui.common.get_player_unique_key()
    if _cached_player_key then return _cached_player_key end

    local guid = _G.UnitGUID and _G.UnitGUID("player")
    if guid and guid ~= "" then
        _cached_player_key = guid
        return guid
    end

    local name = _G.UnitName and _G.UnitName("player")
    local getRealm = _G.GetNormalizedRealmName or _G.GetRealmName
    local realm = getRealm and getRealm()
    if (not realm or realm == "") and _G.GetCVar then
        realm = _G.GetCVar("realmName")
    end
    if not realm or realm == "" then
        realm = "Global"
    end

    if name and name ~= "" and name ~= "Unknown Entity" and name ~= "Unknown" then
        local safeName = name:gsub("%s+", "_")
        local key = safeName .. "-" .. realm
        _cached_player_key = key
        return key
    end

    return "player"
end

function sfui.common.get_player_display_name()
    if sfui.alts and sfui.alts.GetDisplayName and _G.SfuiDB and _G.SfuiDB.alts then
        local guid = _G.UnitGUID and _G.UnitGUID("player")
        local myAlt = guid and _G.SfuiDB.alts[guid]
        if myAlt then
            local disp = sfui.alts.GetDisplayName(myAlt, guid)
            if disp and disp ~= "" and disp ~= "Unknown" then
                return disp
            end
        end
    end
    local name, arg2
    if _G.UnitName then
        name, arg2 = _G.UnitName("player")
    end
    if name and name ~= "" and name ~= "Unknown Entity" and name ~= "Unknown" then
        if (sfui.isCamelot or (_G.RegionalUniqueNamesEnabled and _G.RegionalUniqueNamesEnabled())) and arg2 and arg2 ~= "" and not name:find(" ", 1, true) then
            local r1 = _G.GetRealmName and _G.GetRealmName()
            local r2 = _G.GetNormalizedRealmName and _G.GetNormalizedRealmName()
            if arg2 ~= r1 and arg2 ~= r2 then
                local sep = (_G.Constants and _G.Constants.CharacterNameSeparatorConsts and _G.Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR) or " "
                return name .. sep .. arg2
            end
        end
        return name
    end
    return "Unknown"
end

sfui.common.CAMELOT_RULESETS = { "normal", "pvp", "rp", "rppvp" }

function sfui.common.parse_camelot_ruleset(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    local trimmed = raw:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then return nil end
    local low = trimmed:lower()
    local compact = low:gsub("[%s%-_]", "")
    if compact == "normal" or compact == "pve" then return "normal" end
    if compact == "pvp" then return "pvp" end
    if compact == "rp" then return "rp" end
    if compact == "rppvp" then return "rppvp" end

    -- Backend shard server names (e.g. "CAMWOW EU5 Realm 1 PvE", "CAMWOW EU5 Realm 9 RPPvP")
    if low:find("^camwow") or low:find("realm", 1, true) then
        if low:match("rp%-?pvp%s*$") then return "rppvp" end
        if low:match("%spvp%s*$") or compact:match("%dpvp$") then return "pvp" end
        if low:match("%srp%s*$") or compact:match("%drp$") then return "rp" end
        if low:match("%spve%s*$") or compact:match("%dpve$") then return "normal" end
    end
    return nil
end

function sfui.common.get_camelot_ruleset()
    if not (sfui.isCamelot or (_G.RegionalUniqueNamesEnabled and _G.RegionalUniqueNamesEnabled())) then
        return nil
    end
    local C_GR = _G.C_GameRules
    local GR = _G.Enum and _G.Enum.GameRule
    if C_GR and C_GR.IsGameRuleActive and GR then
        local isPvP = (GR.PvPRuleset ~= nil) and (C_GR.IsGameRuleActive(GR.PvPRuleset) == true) or false
        local isRP  = (GR.RPRuleset ~= nil) and (C_GR.IsGameRuleActive(GR.RPRuleset) == true) or false
        if isPvP and isRP then
            return "rppvp"
        elseif isPvP then
            return "pvp"
        elseif isRP then
            return "rp"
        end
        return "normal"
    end
    local realm = (_G.GetRealmName and _G.GetRealmName()) or ""
    return sfui.common.parse_camelot_ruleset(realm) or "normal"
end

-- helper to persistently suppress blizzard cooldownviewer frames without mutating anchors or calling Hide()
local COOLDOWN_VIEWER_NAMES = {
    "EssentialCooldownViewer",
    "UtilityCooldownViewer",
    "BuffBarCooldownViewer",
    "BuffIconCooldownViewer",
}
local cooldownViewersInitialized = false
local hookedCooldownViewers = setmetatable({}, { __mode = "k" })
local hookedCooldownSelections = setmetatable({}, { __mode = "k" })
local hookedCooldownItems = setmetatable({}, { __mode = "k" })
local enforcingCooldownAlpha = setmetatable({}, { __mode = "k" })

local function force_alpha_zero(frame)
    if not frame or not frame.SetAlpha then return end
    if enforcingCooldownAlpha[frame] then return end

    enforcingCooldownAlpha[frame] = true
    frame:SetAlpha(0)
    enforcingCooldownAlpha[frame] = nil
end

local function disarm_frame_mouse(frame)
    if not frame or (InCombatLockdown and InCombatLockdown()) then return end
    if frame.IsProtected and frame:IsProtected() then return end

    if frame.EnableMouse then frame:EnableMouse(false) end
    if frame.SetMouseClickEnabled then frame:SetMouseClickEnabled(false) end
    if frame.SetMouseMotionEnabled then frame:SetMouseMotionEnabled(false) end
    if frame.EnableMouseClicks then frame:EnableMouseClicks(false) end
    if frame.EnableMouseMotion then frame:EnableMouseMotion(false) end
end

local function disarm_cooldown_item(itemFrame)
    if not itemFrame then return end

    -- only disarm mouse input on item frames; do not lock itemFrame alpha because
    -- tracking/buffs.lua sockets live BuffIconCooldownViewer items at alpha 1.
    disarm_frame_mouse(itemFrame)

    if not hookedCooldownItems[itemFrame] then
        hookedCooldownItems[itemFrame] = true
        if hooksecurefunc and itemFrame.SetTooltipsShown then
            hooksecurefunc(itemFrame, "SetTooltipsShown", function(self)
                disarm_frame_mouse(self)
            end)
        end
    end
end

local function disarm_viewer_items(viewer)
    if not viewer or not viewer.itemFramePool or not viewer.itemFramePool.EnumerateActive then return end

    for itemFrame in viewer.itemFramePool:EnumerateActive() do
        disarm_cooldown_item(itemFrame)
    end
end

local function disarm_viewer_selection(viewer)
    local sel = viewer and viewer.Selection
    if not sel then return end

    force_alpha_zero(sel)
    disarm_frame_mouse(sel)

    if not hookedCooldownSelections[sel] then
        hookedCooldownSelections[sel] = true
        if hooksecurefunc and sel.SetAlpha then
            hooksecurefunc(sel, "SetAlpha", function(self)
                force_alpha_zero(self)
            end)
        end
        if sel.HookScript then
            sel:HookScript("OnShow", function(self)
                force_alpha_zero(self)
                disarm_frame_mouse(self)
            end)
        end
    end
end

local function disarm_and_hide_viewer(viewer)
    if not viewer then return end

    force_alpha_zero(viewer)
    disarm_frame_mouse(viewer)
    disarm_viewer_selection(viewer)
    disarm_viewer_items(viewer)

    if not hookedCooldownViewers[viewer] then
        hookedCooldownViewers[viewer] = true
        if hooksecurefunc then
            if viewer.SetAlpha then
                hooksecurefunc(viewer, "SetAlpha", function(self)
                    force_alpha_zero(self)
                end)
            end
            if viewer.UpdateSystemSettingOpacity then
                hooksecurefunc(viewer, "UpdateSystemSettingOpacity", function(self)
                    force_alpha_zero(self)
                end)
            end
            if viewer.RefreshLayout then
                hooksecurefunc(viewer, "RefreshLayout", function(self)
                    force_alpha_zero(self)
                    disarm_frame_mouse(self)
                    disarm_viewer_selection(self)
                    disarm_viewer_items(self)
                end)
            end
            if viewer.OnAcquireItemFrame then
                hooksecurefunc(viewer, "OnAcquireItemFrame", function(self, itemFrame)
                    force_alpha_zero(self)
                    disarm_cooldown_item(itemFrame)
                end)
            end
            if viewer.SetTooltipsShown then
                hooksecurefunc(viewer, "SetTooltipsShown", function(self)
                    disarm_viewer_items(self)
                end)
            end
            if viewer.UpdateShownState then
                hooksecurefunc(viewer, "UpdateShownState", function(self)
                    force_alpha_zero(self)
                end)
            end
        end
        if viewer.HookScript then
            viewer:HookScript("OnShow", function(self)
                force_alpha_zero(self)
                disarm_frame_mouse(self)
                disarm_viewer_selection(self)
            end)
        end
    end
end

local COOLDOWN_HIDE_REGISTRY_CALLBACKS = {
    "CinematicFrame.CinematicStopped",
    "EditMode.Enter",
    "EditMode.Exit",
    "EditMode.RefreshCooldownViewer",
    "CooldownViewerSettings.OnShow",
    "CooldownViewerSettings.OnHide",
    "CooldownViewerSettings.OnDataChanged",
    "UI.TopLevelParentShown",
}

local COOLDOWN_HIDE_GAME_EVENTS = {
    "CINEMATIC_STOP",
    "STOP_MOVIE",
    "CHALLENGE_MODE_START",
    "CHALLENGE_MODE_RESET",
    "UPDATE_SHAPESHIFT_FORM",
    "UPDATE_BONUS_ACTIONBAR",
    "EDIT_MODE_LAYOUTS_UPDATED",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_SPECIALIZATION_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED",
    "TRAIT_CONFIG_UPDATED",
    "COOLDOWN_VIEWER_DATA_LOADED",
    "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED",
    "UPDATE_OVERRIDE_ACTIONBAR",
    "UPDATE_VEHICLE_ACTIONBAR",
}

function sfui.common.hide_blizzard_cooldown_viewers()
    -- ensure the addon is loaded first on retail; on classic / forever it is loaded on demand
    -- by tracking modules to avoid unsupported cvar side-effects.
    if sfui.isRetail and not (InCombatLockdown and InCombatLockdown()) then
        sfui.common.ensure_addon_loaded("Blizzard_CooldownViewer")
    end

    for _, name in ipairs(COOLDOWN_VIEWER_NAMES) do
        local viewer = _G[name]
        if viewer then
            disarm_and_hide_viewer(viewer)
        end
    end

    if not cooldownViewersInitialized then
        cooldownViewersInitialized = true

        local function onHideEvent()
            sfui.common.hide_blizzard_cooldown_viewers()
        end

        if _G.CinematicFrame and _G.CinematicFrame.HookScript then
            _G.CinematicFrame:HookScript("OnHide", onHideEvent)
        end
        if _G.MovieFrame and _G.MovieFrame.HookScript then
            _G.MovieFrame:HookScript("OnHide", onHideEvent)
        end

        if EventRegistry and EventRegistry.RegisterCallback then
            for _, callbackName in ipairs(COOLDOWN_HIDE_REGISTRY_CALLBACKS) do
                EventRegistry:RegisterCallback(callbackName, onHideEvent, "sfui_hide_cdv")
            end
        end

        if sfui.events and sfui.events.RegisterEvent then
            for _, eventName in ipairs(COOLDOWN_HIDE_GAME_EVENTS) do
                sfui.events.RegisterEvent(eventName, onHideEvent)
            end
            sfui.events.RegisterEvent("ADDON_LOADED", function(_, loadedAddon)
                if loadedAddon == "Blizzard_CooldownViewer" then
                    onHideEvent()
                end
            end)
        end
    end
end

function sfui.common.are_blizzard_cooldown_viewers_hidden()
    for _, name in ipairs(COOLDOWN_VIEWER_NAMES) do
        local f = _G[name]
        if f and f.GetAlpha then
            local a = f:GetAlpha()
            if not issecretvalue(a) and a > 0 then
                return false
            end
        end
    end
    return true
end

function sfui.common.get_short_string(name)
    if not name then return "" end

    local overrides = sfui.portals_db and sfui.portals_db.SHORT_STRINGS or {}

    if overrides[name] then return overrides[name] end

    local abbrev = ""
    for word in name:gmatch("%a+") do
        if word:upper() ~= "OF" and word:upper() ~= "THE" then
            local first = word:sub(1, 1)
            if first == first:upper() then
                abbrev = abbrev .. first
            end
        end
    end
    if abbrev:len() > 0 and abbrev:len() <= 4 then return abbrev end

    return name:sub(1, 4):upper()
end

function sfui.common.get_short_map_name(mapID)
    if not mapID then return nil end
    local ccm = _G.C_ChallengeMode
    local name = ccm and ccm.GetMapUIInfo and ccm.GetMapUIInfo(mapID)
    if not name then return nil end
    return sfui.common.get_short_string(name)
end

--- Parse a Mythic+ keystone level from a string (e.g. LFG title, comment, or chat message).
--- Prioritizes explicit "+" notation ("+12", "M+12"), then tagged notation ("key 12", "(12)"),
--- and finally bounded standalone integers (2-40) via frontier pattern.
--- @param str string|number|nil
--- @return number|nil
function sfui.common.parse_keystone_level(str)
    if not str then return nil end
    if type(str) == "number" then
        return (str >= 2 and str <= 40) and str or nil
    end
    if type(str) ~= "string" or str == "" then return nil end

    -- 1. Explicit "+" notation: "+12", "+ 12", "M+12", "m+ 12"
    local plusLevel = str:match("[+]%s*(%d+)")
    if plusLevel then
        local num = tonumber(plusLevel)
        if num and num >= 2 and num <= 40 then
            return num
        end
    end

    -- 2. Explicit keyword notation: "key 12", "keystone 12", "(12)"
    local tagLevel = str:match("[Kk][Ee][Yy]%s*(%d+)") or str:match("%((%d+)%)")
    if tagLevel then
        local num = tonumber(tagLevel)
        if num and num >= 2 and num <= 40 then
            return num
        end
    end

    -- 3. Standalone number between 2 and 40 (keystone levels)
    -- Using frontier patterns %f[%d] and %f[%D] so it doesn't match ilvl (e.g. 615) or score (e.g. 2500)
    for numStr in str:gmatch("%f[%d](%d+)%f[%D]") do
        local num = tonumber(numStr)
        if num and num >= 2 and num <= 40 then
            return num
        end
    end
    return nil
end

function sfui.common.get_activity_id(data)
    if not data then return nil end
    if type(data.activityID) == "number" and data.activityID > 0 then
        return data.activityID
    end
    if type(data.activityIDs) == "table" and data.activityIDs[1] then
        return data.activityIDs[1]
    end
    return nil
end

function sfui.common.is_valid_dungeon_activity(actInfo)
    if not actInfo then return false end
    if actInfo.isMythicPlusActivity or actInfo.isMythicActivity then
        return true
    end
    if actInfo.categoryID == 2 then
        return true
    end
    return false
end

--- Authoritative M+ keystone query across bags, C_MythicPlus, and C_LFGList.
--- Prioritizes physical bags for instant reflection of downgrades/rerolls/upgrades.
--- @return table|nil { mapID = number|nil, level = number, link = string|nil, name = string|nil, itemID = number|nil }
function sfui.common.get_owned_keystone_info()
    local playerLevel = _G.UnitLevel and _G.UnitLevel("player")
    local maxLevel = (_G.GetMaxPlayerLevel and _G.GetMaxPlayerLevel()) or 80
    if playerLevel and playerLevel < maxLevel then
        return nil
    end

    local C_Item          = _G.C_Item
    local C_MythicPlus    = _G.C_MythicPlus
    local C_LFGList       = _G.C_LFGList
    local C_ChallengeMode = _G.C_ChallengeMode

    -- 1. Query the C_MythicPlus API directly (the exact Blizzard API that powers the in-game M+ Challenges panel)
    local mpMap           = C_MythicPlus and C_MythicPlus.GetOwnedKeystoneChallengeMapID and
    C_MythicPlus.GetOwnedKeystoneChallengeMapID()
    local mpLvl           = C_MythicPlus and C_MythicPlus.GetOwnedKeystoneLevel and C_MythicPlus.GetOwnedKeystoneLevel()

    local bagMapID, bagLevel, bagLink, bagItemID, linkDungeonName
    if mpLvl and mpLvl > 0 and mpLvl < 100 then
        bagLevel = mpLvl
    end
    if mpMap and mpMap > 0 then
        bagMapID = mpMap
    end

    -- 2. Scan physical bags to retrieve clickable item link (for chat linking & tooltips) or as fallback
    sfui.common.for_each_bag_item(function(bag, slot, itemID, itemLink)
        if not itemLink and _G.C_Container and _G.C_Container.GetContainerItemLink then
            itemLink = _G.C_Container.GetContainerItemLink(bag, slot)
        end
        if itemLink then
            local isKeystone = (itemID and (itemID == 180653 or itemID == 187786 or itemID == 151086 or (C_Item and C_Item.IsItemKeystoneByID and C_Item.IsItemKeystoneByID(itemID))))
                or string.find(itemLink, "keystone", 1, true)
                or string.find(itemLink, "item:180653", 1, true)
                or string.find(itemLink, "item:187786", 1, true)
                or string.find(itemLink, "item:151086", 1, true)

            if isKeystone then
                bagItemID                    = itemID or bagItemID or 180653
                bagLink                      = itemLink

                -- A. Bracket notation from display link text: [Keystone: Dungeon Name (12)]
                local rawBracket, bracketLvl = string.match(itemLink, "%[(.-)%s*%((%d+)%)%]")
                if not bagLevel and bracketLvl then
                    local bl = tonumber(bracketLvl)
                    if bl and bl > 0 and bl < 100 then
                        bagLevel = bl
                    end
                end
                if rawBracket then
                    local cleanName = string.match(rawBracket, ":%s*(.+)") or rawBracket
                    linkDungeonName = cleanName:match("^%s*(.-)%s*$")
                end

                -- B. Hyperlink payload:
                -- Modern Retail: keystone:itemID:mapID:level:... (e.g. keystone:180653:587:12:...)
                -- Legacy:        keystone:mapID:level:... (e.g. keystone:587:12:...)
                if not bagMapID or not bagLevel then
                    local p1, p2, p3 = string.match(itemLink, "keystone:(%d+):(%d+):?(%d*)")
                    if p1 then
                        local n1 = tonumber(p1)
                        local n2 = tonumber(p2)
                        local n3 = tonumber(p3)
                        if n1 and n1 > 10000 and n2 and n3 then
                            bagItemID = n1
                            if not bagMapID then bagMapID = n2 end
                            if not bagLevel or bagLevel >= 100 then bagLevel = n3 end
                        elseif n1 and n2 then
                            if not bagMapID then bagMapID = n1 end
                            if not bagLevel or bagLevel >= 100 then bagLevel = n2 end
                        end
                    end
                end

                -- C. Item hyperlink format: item:180653:... (modifiers 17 = mapID, 18 = level)
                if (not bagMapID or not bagLevel or bagLevel >= 100) and string.find(itemLink, "item:", 1, true) then
                    local raw = string.match(itemLink, "item:%d+:([^|]+)")
                    if raw then
                        local temp = { strsplit(":", itemLink) }
                        for i = 1, #temp - 1 do
                            if temp[i] == "17" and not bagMapID then
                                bagMapID = tonumber(temp[i + 1])
                            elseif temp[i] == "18" and (not bagLevel or bagLevel >= 100) then
                                local l = tonumber(temp[i + 1])
                                if l and l > 0 and l < 100 then
                                    bagLevel = l
                                end
                            end
                        end
                    end
                end

                -- D. Parenthesized fallback: %(%d+%)
                if not bagLevel or bagLevel >= 100 then
                    local nameLevel = string.match(itemLink, "%((%d+)%)")
                    if nameLevel then
                        local nl = tonumber(nameLevel)
                        if nl and nl > 0 and nl < 100 then
                            bagLevel = nl
                        end
                    end
                end

                -- Validate bagMapID against C_ChallengeMode: if invalid mapID, clear it
                if bagMapID and bagMapID > 0 and C_ChallengeMode and C_ChallengeMode.GetMapUIInfo then
                    local testName = C_ChallengeMode.GetMapUIInfo(bagMapID)
                    if not testName then
                        bagMapID = nil
                    end
                end

                -- Fallback: resolve mapID from dungeon name against current season maps
                if not bagMapID and linkDungeonName and C_ChallengeMode and C_ChallengeMode.GetMapTable then
                    local maps = C_ChallengeMode.GetMapTable()
                    if maps then
                        for _, mID in ipairs(maps) do
                            local mName = C_ChallengeMode.GetMapUIInfo(mID)
                            if mName and (mName == linkDungeonName or string.find(mName, linkDungeonName, 1, true) or string.find(linkDungeonName, mName, 1, true)) then
                                bagMapID = mID
                                break
                            end
                        end
                    end
                end

                if bagLevel and bagLevel > 0 and bagMapID and bagMapID > 0 then
                    return true
                end
            end
        end
    end, true, true, true)

    -- 3. Fall back to C_LFGList if still missing or out of bounds
    if (not bagMapID or not bagLevel or bagLevel >= 100) and C_LFGList and C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel then
        local activityID, _, lfgLevel = C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel()
        if not activityID then
            activityID, _, lfgLevel = C_LFGList.GetOwnedKeystoneActivityAndGroupAndLevel(true)
        end
        if lfgLevel and lfgLevel > 0 and lfgLevel < 100 then
            if not bagLevel or bagLevel >= 100 then bagLevel = lfgLevel end
            if not bagMapID and activityID then
                local actInfo = C_LFGList.GetActivityInfoTable and C_LFGList.GetActivityInfoTable(activityID)
                if actInfo and actInfo.mapID then
                    bagMapID = actInfo.mapID
                end
            end
        end
    end

    -- 4. If we have a valid keystone level (< 100), resolve name and return full keystone record
    if bagLevel and bagLevel > 0 and bagLevel < 100 then
        local mapName = nil
        if bagMapID and bagMapID > 0 and C_ChallengeMode and C_ChallengeMode.GetMapUIInfo then
            mapName = C_ChallengeMode.GetMapUIInfo(bagMapID)
        end
        if not mapName and linkDungeonName and linkDungeonName ~= "" then
            mapName = linkDungeonName
        end
        return {
            mapID  = bagMapID,
            level  = bagLevel,
            link   = bagLink,
            name   = mapName,
            itemID = bagItemID or 180653,
        }
    end

    return nil
end

sfui.items = sfui.items or {}
sfui.items.get_owned_keystone_info = sfui.common.get_owned_keystone_info

--- Inserts a hyperlink into the active chat / edit box with multiple engine fallbacks.
--- @param link string|nil Hyperlink to insert
--- @return boolean inserted True if successfully inserted, false otherwise
function sfui.common.insert_link_to_chat(link)
    if not link then return false end

    -- 1. Modern retail engine API
    if _G.ChatFrameUtil and _G.ChatFrameUtil.InsertLink and _G.ChatFrameUtil.InsertLink(link) then
        return true
    end

    -- 2. Classic / legacy chat edit box helper
    if _G.ChatEdit_InsertLink and _G.ChatEdit_InsertLink(link) then
        return true
    end

    -- 3. Active chat edit box direct insert (must be actively open, not a deactivated IM-mode box)
    local activeChat = (_G.ChatFrameUtil and _G.ChatFrameUtil.GetActiveWindow and _G.ChatFrameUtil.GetActiveWindow())
        or (_G.ChatEdit_GetActiveWindow and _G.ChatEdit_GetActiveWindow())
        or _G.ACTIVE_CHAT_EDIT_BOX

    if activeChat and activeChat:IsVisible() and activeChat.Insert then
        activeChat:Insert(link)
        if activeChat.SetFocus then
            activeChat:SetFocus()
        end
        return true
    end

    -- 4. Macro text frame (must be visible on screen and focused)
    if _G.MacroFrameText and _G.MacroFrameText:IsVisible() and _G.MacroFrameText:HasFocus() then
        _G.MacroFrameText:Insert(link)
        return true
    end

    -- 5. Communities chat edit box (must be visible on screen and focused)
    if _G.CommunitiesFrame and _G.CommunitiesFrame.ChatEditBox and _G.CommunitiesFrame.ChatEditBox:IsVisible() and _G.CommunitiesFrame.ChatEditBox:HasFocus() then
        _G.CommunitiesFrame.ChatEditBox:Insert(link)
        return true
    end

    return false
end

sfui.common.insert_link_into_chat = sfui.common.insert_link_to_chat

-- ---------------------------------------------------------------------------
-- CHARACTER FRAME HEADER BUTTONS
-- ---------------------------------------------------------------------------
sfui.character = sfui.character or {}

function sfui.character.AlignHeaderButtons()
    local charFrame = _G.CharacterFrame
    local closeBtn = _G.CharacterFrameCloseButton
    if not charFrame or not closeBtn then return end

    local isChonky = (sfui.common and sfui.common.is_addon_loaded and sfui.common.is_addon_loaded("ChonkyCharacterSheet"))
        or _G.CCSsetbtn ~= nil

    local buttons = {
        _G.SfuiGearToggleBtn,
        _G.SfuiCombatStatsToggleBtn,
        _G.SfuiTrainerToggleBtn,
    }

    -- chonky's buttons (settings gear + camera) sit to the left of the close button (~42px)
    local baseOffset = isChonky and -56 or -6
    local prevBtn = nil

    for i = 1, #buttons do
        local btn = buttons[i]
        if btn then
            btn:SetSize(16, 16)
            btn:ClearAllPoints()
            if btn:IsShown() then
                if prevBtn then
                    btn:SetPoint("RIGHT", prevBtn, "LEFT", -4, 0)
                else
                    btn:SetPoint("RIGHT", closeBtn, "LEFT", baseOffset, 0)
                end
                prevBtn = btn
            else
                btn:SetPoint("RIGHT", closeBtn, "LEFT", baseOffset, 0)
            end
        end
    end
end

function sfui.character.HookHeaderButtons()
    if sfui.character._header_hooked then return end
    local charFrame = _G.CharacterFrame
    if not charFrame or not _G.hooksecurefunc then return end
    sfui.character._header_hooked = true

    _G.hooksecurefunc(charFrame, "Show", function()
        sfui.character.AlignHeaderButtons()
        if C_Timer and C_Timer.After then
            C_Timer.After(0, sfui.character.AlignHeaderButtons)
        end
    end)
end

-- ---------------------------------------------------------------------------
-- TAINT-FREE ESCAPE DISMISSAL (PRIVATE SPECIAL FRAMES REGISTRY)
-- ---------------------------------------------------------------------------
-- Never insert addon frame names into _G.UISpecialFrames: in Retail 12.x,
-- ToggleGameMenu() -> TryHandleGameMenuEsc() -> CloseAllWindows() ->
-- CloseWindows() iterates pairs(UISpecialFrames) inside CloseSpecialWindows()
-- and returns a tainted boolean that taints GameMenuFrame:InitButtons() and
-- EditModeManagerFrame.
local _specialFrames = {}
local _specialFrameSet = {}
local _specialFrameWatched = {}
local _escButton = nil
local _escBound = false

local function ResolveSpecialFrame(entry)
    if type(entry) == "string" then
        return _G[entry]
    elseif type(entry) == "table" then
        return entry
    end
    return nil
end

local function SyncSpecialFramesEscBinding()
    if not _escButton then return end
    if InCombatLockdown and InCombatLockdown() then return end

    local anyShown = false
    for i = 1, #_specialFrames do
        local f = ResolveSpecialFrame(_specialFrames[i])
        if f and f.IsShown and f:IsShown() then
            anyShown = true
            break
        end
    end

    if anyShown and not _escBound then
        if _G.SetOverrideBindingClick then
            _G.SetOverrideBindingClick(_escButton, true, "ESCAPE", "SfuiSpecialFramesEscButton")
            _escBound = true
        end
    elseif not anyShown and _escBound then
        if _G.ClearOverrideBindings then
            _G.ClearOverrideBindings(_escButton)
        end
        _escBound = false
    end
end

local function EnsureSpecialFrameWatched(f)
    if not f or type(f) ~= "table" or _specialFrameWatched[f] then return end
    _specialFrameWatched[f] = true

    if CreateFrame then
        local ok, watcher = pcall(CreateFrame, "Frame", nil, f)
        if ok and watcher then
            watcher:SetScript("OnShow", SyncSpecialFramesEscBinding)
            watcher:SetScript("OnHide", SyncSpecialFramesEscBinding)
        end
    end

    if _G.hooksecurefunc then
        if f.Show then _G.hooksecurefunc(f, "Show", SyncSpecialFramesEscBinding) end
        if f.Hide then _G.hooksecurefunc(f, "Hide", SyncSpecialFramesEscBinding) end
    end
end

local function EnsureEscButton()
    if _escButton or not CreateFrame then return end
    _escButton = CreateFrame("Button", "SfuiSpecialFramesEscButton", UIParent)
    _escButton:Hide()
    _escButton:SetScript("OnClick", function()
        for i = #_specialFrames, 1, -1 do
            local f = ResolveSpecialFrame(_specialFrames[i])
            if f and f.IsShown and f:IsShown() and f.Hide then
                EnsureSpecialFrameWatched(f)
                f:Hide()
            end
        end
        SyncSpecialFramesEscBinding()
    end)
    if sfui.events and sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED", function()
            SyncSpecialFramesEscBinding()
        end)
    end
end

function sfui.common.register_special_frame(frameOrName)
    if not frameOrName then return end
    EnsureEscButton()
    if not _specialFrameSet[frameOrName] then
        _specialFrameSet[frameOrName] = true
        _specialFrames[#_specialFrames + 1] = frameOrName
    end
    local f = ResolveSpecialFrame(frameOrName)
    if f then
        EnsureSpecialFrameWatched(f)
        if f.IsShown and f:IsShown() then
            SyncSpecialFramesEscBinding()
        end
    end
end
