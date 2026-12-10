local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/core/camelot_data_loader.lua
--  Lazy Load-on-Demand proxy for sfui_camelot_data companion addon.
--  Defers parsing ~13k lines of static Camelot data until first table access.
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then
    return
end

local _G           = _G
local rawget       = _G.rawget
local setmetatable = _G.setmetatable

sfui.dj_camelot      = sfui.dj_camelot or {}
sfui.recipes_camelot = sfui.recipes_camelot or {}
sfui.fishing_data    = sfui.fishing_data or {}
sfui.sets_camelot    = sfui.sets_camelot or {}

local PROXY_TABLES = {
    sfui.dj_camelot,
    sfui.recipes_camelot,
    sfui.fishing_data,
    sfui.sets_camelot,
}

local _loaded  = false
local _loading = false

local function strip_proxies()
    for i = 1, #PROXY_TABLES do
        setmetatable(PROXY_TABLES[i], nil)
    end
end

function sfui.EnsureCamelotData()
    if _loaded or sfui._camelotDataLoaded then
        _loaded = true
        return true
    end
    if _loading then
        return false
    end
    _loading = true
    strip_proxies()

    local loadFn = (_G.C_AddOns and _G.C_AddOns.LoadAddOn) or _G.LoadAddOn
    local ok = false
    if loadFn then
        local loaded = loadFn("sfui_camelot_data")
        if loaded then
            ok = true
        end
    end

    if ok then
        _loaded = true
        sfui._camelotDataLoaded = true
    end
    _loading = false
    return ok
end

local lazyMT = {
    __index = function(t, k)
        sfui.EnsureCamelotData()
        return rawget(t, k)
    end,
}

for i = 1, #PROXY_TABLES do
    setmetatable(PROXY_TABLES[i], lazyMT)
end
