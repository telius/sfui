local addonName, addon = ...
sfui = sfui or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/core/module.lua
--  Unified Module Lifecycle Protocol & Registry
--
--  Usage:
--    local MyMod = sfui.RegisterModule("bars", {
--        OnInit = function(self) ... end,             -- ADDON_LOADED (defaults, tables)
--        OnEnable = function(self) ... end,           -- PLAYER_LOGIN (frames, events)
--        OnDisable = function(self) ... end,          -- User disabled in options
--        OnSettingsChanged = function(self, k, v) ... end, -- Broadcast from options
--        OnSpecChanged = function(self, specID) ... end,   -- Talent / spec update
--        GetDebugInfo = function(self) ... end,       -- Telemetry for sfui.mem
--    })
-- ══════════════════════════════════════════════════════════════════════════════

sfui.modules = sfui.modules or {}
local modules = sfui.modules

local _isAddonLoaded = false
local _isPlayerLoggedIn = false

local _curModuleCtx = nil

local function _module_error_handler(err)
    local stack = debugstack and debugstack(2, 20, 20)
    if _G.sfuibug and _G.sfuibug.RecordError then
        _G.sfuibug.RecordError(_curModuleCtx, err, stack)
    elseif _G.CallErrorHandler then
        _G.CallErrorHandler(err)
    elseif _G.geterrorhandler and _G.geterrorhandler() then
        _G.geterrorhandler()(err)
    else
        local lbl = _curModuleCtx and _curModuleCtx.label or "module"
        print("|cffff0000[sfui module error]|r " .. tostring(lbl) .. ": " .. tostring(err))
    end
    return err
end

local function _capture_reg_file()
    if not debugstack then return nil end
    local raw = debugstack(3, 1, 0)
    if not raw then return nil end
    local norm = string.gsub(raw, "\\", "/")
    return string.match(norm, "[Aa]dd[Oo]ns/[Ss][Ff][Uu][Ii]/([^:\"%]]+%.[lL][uU][aA])")
        or string.match(norm, "%.%.%.[^/:\r\n\"<>]*/[Ss][Ff][Uu][Ii]/([^:\"%]]+%.[lL][uU][aA])")
end

local function _safe_call(mod, method, ...)
    if mod and type(mod[method]) == "function" then
        local prevCtx = _curModuleCtx
        _curModuleCtx = {
            module = mod.name or "core",
            file = mod._file or "core/module.lua",
            label = tostring(mod.name) .. ":" .. method .. "()",
        }
        xpcall(mod[method], _module_error_handler, mod, ...)
        _curModuleCtx = prevCtx
    end
end

local function _safe_call_no_self(mod, method, ...)
    if mod and type(mod[method]) == "function" then
        local prevCtx = _curModuleCtx
        _curModuleCtx = {
            module = mod.name or "core",
            file = mod._file or "core/module.lua",
            label = tostring(mod.name) .. "." .. method .. "()",
        }
        xpcall(mod[method], _module_error_handler, ...)
        _curModuleCtx = prevCtx
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Scoped Dispatcher Handle Mixins & Canonical Enable/Disable Gating
-- ─────────────────────────────────────────────────────────────────────────────

local LEGACY_DB_ENABLE_CHECKS = {
    actionbars = function(db) return db.enableActionBars ~= false end,
    target     = function(db) return db.enableTargetBar ~= false end,
    pet        = function(db) return db.enablePetBar ~= false end,
    minimap    = function(db) return db.enableMinimap ~= false end,
    buffs      = function(db) return not (db.buffReminders and db.buffReminders.enabled == false) end,
    lootrolls  = function(db) return not (db.lootrolls and db.lootrolls.enabled == false) end,
}

--- Check whether a registered module is currently enabled.
--- @param name string
--- @return boolean
function sfui.IsModuleEnabled(name)
    if not name then return false end
    local db = _G.SfuiDB
    if db then
        if type(db.disabledModules) == "table" and db.disabledModules[name] == true then
            return false
        end
        local legacyCheck = LEGACY_DB_ENABLE_CHECKS[name]
        if legacyCheck and not legacyCheck(db) then
            return false
        end
    end
    return true
end

local ModuleScopedMethods = {}

function ModuleScopedMethods:RegisterEvent(event, callback)
    if not sfui.events or not event or type(callback) ~= "function" then return end
    self._scopedHandles = self._scopedHandles or {}
    sfui.events.RegisterEvent(event, callback)
    self._scopedHandles[#self._scopedHandles + 1] = { kind = "event", event = event, cb = callback }
    return callback
end

function ModuleScopedMethods:RegisterUnitEvent(event, unit, callback)
    if not sfui.events or not event or not unit or type(callback) ~= "function" then return end
    self._scopedHandles = self._scopedHandles or {}
    sfui.events.RegisterUnitEvent(event, unit, callback)
    self._scopedHandles[#self._scopedHandles + 1] = { kind = "unit_event", event = event, unit = unit, cb = callback }
    return callback
end

function ModuleScopedMethods:RegisterUnitEvents(events, unit, callback)
    if not sfui.events or type(events) ~= "table" or not unit or type(callback) ~= "function" then return end
    for i = 1, #events do
        self:RegisterUnitEvent(events[i], unit, callback)
    end
    return callback
end

function ModuleScopedMethods:RegisterThrottledEvent(event, interval, callback)
    if not sfui.events or not event or type(callback) ~= "function" then return end
    self._scopedHandles = self._scopedHandles or {}
    local wrapper = sfui.events.RegisterThrottledEvent(event, interval, callback)
    if wrapper then
        self._scopedHandles[#self._scopedHandles + 1] = { kind = "event", event = event, cb = wrapper }
    end
    return wrapper
end

function ModuleScopedMethods:RegisterDebouncedEvent(event, delay, callback)
    if not sfui.events or not event or type(callback) ~= "function" then return end
    self._scopedHandles = self._scopedHandles or {}
    local wrapper = sfui.events.RegisterDebouncedEvent(event, delay, callback)
    if wrapper then
        self._scopedHandles[#self._scopedHandles + 1] = { kind = "event", event = event, cb = wrapper }
    end
    return wrapper
end

function ModuleScopedMethods:RegisterMessage(message, callback)
    if not sfui.events or not message or type(callback) ~= "function" then return end
    self._scopedHandles = self._scopedHandles or {}
    sfui.events.RegisterMessage(message, callback)
    self._scopedHandles[#self._scopedHandles + 1] = { kind = "message", message = message, cb = callback }
    return callback
end

function ModuleScopedMethods:RegisterUpdate(arg1, arg2, arg3)
    if not sfui.events then return end
    self._scopedHandles = self._scopedHandles or {}
    sfui.events.RegisterUpdate(arg1, arg2, arg3)
    local target = (type(arg1) == "string" and arg1) or arg2
    self._scopedHandles[#self._scopedHandles + 1] = { kind = "update", target = target }
    return target
end

function ModuleScopedMethods:UnregisterAllScoped()
    local list = self._scopedHandles
    if not list or not sfui.events then return end
    for i = #list, 1, -1 do
        local h = list[i]
        list[i] = nil
        if h then
            if h.kind == "event" then
                sfui.events.UnregisterEvent(h.event, h.cb)
            elseif h.kind == "unit_event" then
                sfui.events.UnregisterUnitEvent(h.event, h.unit, h.cb)
            elseif h.kind == "message" then
                sfui.events.UnregisterMessage(h.message, h.cb)
            elseif h.kind == "update" then
                sfui.events.UnregisterUpdate(h.target)
            end
        end
    end
end

local function _attach_scoped_methods(target)
    for k, fn in pairs(ModuleScopedMethods) do
        if target[k] == nil then
            target[k] = fn
        end
    end
end

--- Register a module with standard lifecycle hooks.
--- @param name string Unique module identifier (e.g. "bars", "castbars", "gear")
--- @param def table Table containing module definition and lifecycle methods
--- @return table The registered module table
function sfui.RegisterModule(name, def)
    if not name or type(name) ~= "string" then return def end
    def = def or {}
    local regFile = _capture_reg_file()

    -- If sfui[name] was already declared as a namespace, merge in-place into sfui[name]
    -- so existing local upvalues across module files remain identical to sfui[name].
    local target = def
    if sfui[name] and type(sfui[name]) == "table" and sfui[name] ~= def then
        target = sfui[name]
        for k, v in pairs(def) do
            target[k] = v
        end
        for k, v in pairs(target) do
            if def[k] == nil then
                def[k] = v
            end
        end
    end
    target.name = name
    target._file = target._file or regFile
    def.name = name
    def._file = target._file
    _attach_scoped_methods(target)
    sfui[name] = target
    modules[name] = target

    -- Automatic late-binding if registered after lifecycle triggers
    if _isAddonLoaded and not target._initRan then
        target._initRan = true
        _safe_call(target, "OnInit")
    end
    if _isPlayerLoggedIn and not target._enabledRan and sfui.IsModuleEnabled(name) then
        target._enabledRan = true
        if type(target.OnEnable) == "function" then
            _safe_call(target, "OnEnable")
        elseif type(target.initialize) == "function" then
            _safe_call_no_self(target, "initialize")
        end
    end

    return target
end

--- Retrieve a registered module by name.
--- @param name string
--- @return table|nil
function sfui.GetModule(name)
    return modules[name]
end

--- Enable or disable a registered module at runtime without requiring `/reload`.
--- @param name string
--- @param enabled boolean
--- @return boolean applied
function sfui.SetModuleEnabled(name, enabled)
    if not name or type(name) ~= "string" then return false end
    local wantEnabled = (enabled ~= false)
    if _G.SfuiDB then
        _G.SfuiDB.disabledModules = _G.SfuiDB.disabledModules or {}
        _G.SfuiDB.disabledModules[name] = (not wantEnabled) and true or nil
    end

    local mod = modules[name]
    if mod then
        if wantEnabled then
            if not mod._initRan then
                mod._initRan = true
                _safe_call(mod, "OnInit")
            end
            if not mod._enabledRan then
                mod._enabledRan = true
                if type(mod.OnEnable) == "function" then
                    _safe_call(mod, "OnEnable")
                elseif type(mod.initialize) == "function" then
                    _safe_call_no_self(mod, "initialize")
                end
            end
        else
            if type(mod.UnregisterAllScoped) == "function" then
                mod:UnregisterAllScoped()
            end
            mod._enabledRan = false
            _safe_call(mod, "OnDisable")
        end
    end

    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_MODULE_STATE_CHANGED", name, wantEnabled)
    end
    return true
end

--- Execute OnInit() across all registered modules (called during ADDON_LOADED).
function sfui.InitModules()
    _isAddonLoaded = true
    for _, mod in pairs(modules) do
        if not mod._initRan then
            mod._initRan = true
            _safe_call(mod, "OnInit")
        end
    end
end

--- Execute OnEnable() across all enabled registered modules (called during PLAYER_LOGIN).
function sfui.EnableModules()
    _isPlayerLoggedIn = true
    for name, mod in pairs(modules) do
        if not mod._enabledRan and sfui.IsModuleEnabled(name) then
            mod._enabledRan = true
            if type(mod.OnEnable) == "function" then
                _safe_call(mod, "OnEnable")
            elseif type(mod.initialize) == "function" then
                _safe_call_no_self(mod, "initialize")
            end
        end
    end
end

-- Listen for settings changes dispatched from options.lua or slash commands
local SETTING_MODULE_ALIASES = {
    castbar        = "castbars",
    questlog       = "quests",
    recipe_catalog = "recipes",
}

sfui.events.RegisterMessage("SFUI_SETTING_CHANGED", function(_, moduleName, key, value)
    if not moduleName then return end
    local canonical = SETTING_MODULE_ALIASES[moduleName] or moduleName
    local mod = modules[canonical] or modules[moduleName] or sfui[canonical] or sfui[moduleName]
    if mod then
        if type(mod.OnSettingsChanged) == "function" then
            _safe_call(mod, "OnSettingsChanged", key, value)
        elseif type(mod.update_settings) == "function" then
            _safe_call_no_self(mod, "update_settings", key, value)
        elseif type(mod.UpdateSettings) == "function" then
            _safe_call_no_self(mod, "UpdateSettings", key, value)
        end
    end
end)

-- Listen for spec changes and forward to modules implementing OnSpecChanged
local _lastBroadcastSpecID = nil
local function _on_spec_changed(specID, force)
    specID = specID or sfui.common.get_current_spec_id()
    if not force and specID == _lastBroadcastSpecID then
        return
    end
    _lastBroadcastSpecID = specID

    for _, mod in pairs(modules) do
        if type(mod.OnSpecChanged) == "function" then
            _safe_call(mod, "OnSpecChanged", specID)
        end
    end
end

function sfui.BroadcastSpecChanged(specID, force)
    _on_spec_changed(specID, force)
end

sfui.events.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", function() _on_spec_changed() end)
sfui.events.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", function() _on_spec_changed() end)
sfui.events.RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED", function() _on_spec_changed() end)

sfui.events.RegisterMessage("SFUI_SPEC_COLORS_UPDATED", function(_, specID)
    _on_spec_changed(specID, true)
end)


if sfui.dispatcher_debug_info then
    sfui.events = sfui.events or {}
    sfui.events._file = "dispatcher.lua"
    sfui.events.GetDebugInfo = sfui.dispatcher_debug_info
    sfui.RegisterModule("dispatcher", sfui.events)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Declarative Module Taxonomy & Dynamic Discovery
-- ─────────────────────────────────────────────────────────────────────────────

local DEFAULT_TAXONOMY = {
    -- bars & combat
    bars           = { category = "bars & combat", client = "all", order = 10 },
    actionbars     = { category = "bars & combat", client = "all", order = 20 },
    castbars       = { category = "bars & combat", client = "all", order = 30 },
    vehicle        = { category = "bars & combat", client = "all", order = 40 },
    soulfragments  = { category = "bars & combat", client = "retail", order = 50 },
    threat         = { category = "bars & combat", client = "classic", order = 60 },
    target         = { category = "bars & combat", client = "classic", order = 70 },
    pet            = { category = "bars & combat", client = "classic", order = 75 },
    swing          = { category = "bars & combat", client = "classic", order = 80 },
    totembar       = { category = "bars & combat", client = "classic", order = 90 },
    experience     = { category = "bars & combat", client = "all", order = 100 },

    -- tracking & cooldowns
    trackedbars    = { category = "tracking & cooldowns", client = "all", order = 10 },
    trackedicons   = { category = "tracking & cooldowns", client = "all", order = 20 },
    trackedbuffs   = { category = "tracking & cooldowns", client = "cdm", order = 30 },
    cdm            = { category = "tracking & cooldowns", client = "all", order = 40 },
    glows          = { category = "tracking & cooldowns", client = "all", order = 50 },

    -- objectives
    quests         = { category = "objectives", client = "all", order = 10 },
    mythic         = { category = "objectives", client = "retail", order = 20 },
    dungeonjournal = { category = "objectives", client = "classic", order = 30 },
    worldevents    = { category = "objectives", client = "retail", order = 40 },
    location       = { category = "objectives", client = "all", order = 50 },
    pins           = { category = "objectives", client = "classic", order = 60 },
    rares          = { category = "objectives", client = "camelot", order = 65 },
    research       = { category = "objectives", client = "retail", order = 70 },

    -- automation
    automation     = { category = "automation", client = "all", order = 10 },
    autoquest      = { category = "automation", client = "all", order = 15 },
    fishing        = { category = "automation", client = "all", order = 20 },
    merchant       = { category = "automation", client = "all", order = 30 },
    triage         = { category = "automation", client = "all", order = 40 },
    transfer       = { category = "automation", client = "retail", order = 50 },
    rankup         = { category = "automation", client = "classic", order = 60 },
    pets           = { category = "automation", client = "all", order = 70 },
    hammer         = { category = "automation", client = "retail", order = 80 },
    bonusroll      = { category = "automation", client = "retail", order = 90 },
    lootspec       = { category = "automation", client = "retail", order = 100 },
    recipes        = { category = "automation", client = "classic", order = 110 },
    mail           = { category = "automation", client = "all", order = 120 },

    -- general & utilities
    alts           = { category = "general & utilities", client = "all", order = 10 },
    buffs          = { category = "general & utilities", client = "classic", order = 20 },
    chat           = { category = "general & utilities", client = "all", order = 25 },
    currency       = { category = "general & utilities", client = "all", order = 30 },
    cursor         = { category = "general & utilities", client = "all", order = 40 },
    dispatcher     = { category = "general & utilities", client = "all", order = 50 },
    gear           = { category = "general & utilities", client = "all", order = 60 },
    hide           = { category = "general & utilities", client = "all", order = 70 },
    logs           = { category = "general & utilities", client = "all", order = 80 },
    lootfeed       = { category = "general & utilities", client = "all", order = 90 },
    minimap        = { category = "general & utilities", client = "all", order = 100 },
    overlay        = { category = "general & utilities", client = "classic", order = 105 },
    portals        = { category = "general & utilities", client = "all", order = 110 },
    ring           = { category = "general & utilities", client = "all", order = 120 },
    stats          = { category = "general & utilities", client = "all", order = 130 },
    sync           = { category = "general & utilities", client = "all", order = 140 },
}

local CATEGORY_ORDER = {
    ["bars & combat"]        = 1,
    ["tracking & cooldowns"] = 2,
    ["objectives"]           = 3,
    ["automation"]           = 4,
    ["general & utilities"]  = 5,
}

local function is_module_client_eligible(client)
    if not client or client == "all" then return true end
    if client == "cdm" then return (sfui.isRetail or sfui.isCamelot) == true end
    if client == "retail" then return sfui.isRetail == true end
    if client == "classic" then return sfui.isRetail ~= true end
    if client == "camelot" then return sfui.isCamelot == true end
    if client == "era" then return sfui.isEra == true end
    return true
end

--- Get dynamic module sections filtered by active client flavor.
--- @return table Array of { title = string, modules = { string, ... } }
function sfui.GetModuleSections()
    local sections = {}
    local secMap = {}

    local function get_or_create_section(catName)
        if not secMap[catName] then
            local sec = { title = catName, modules = {} }
            secMap[catName] = sec
            sections[#sections + 1] = sec
        end
        return secMap[catName]
    end

    local seen = {}
    local allKeys = {}

    for name in pairs(DEFAULT_TAXONOMY) do
        if not seen[name] then
            seen[name] = true
            allKeys[#allKeys + 1] = name
        end
    end
    for name in pairs(modules) do
        if not seen[name] then
            seen[name] = true
            allKeys[#allKeys + 1] = name
        end
    end

    for _, name in ipairs(allKeys) do
        local mod = modules[name]
        local def = DEFAULT_TAXONOMY[name]
        local isHidden = (mod and mod.hidden) or (def and def.hidden)
        if not isHidden then
            local client = (mod and mod.client) or (def and def.client) or "all"
            if is_module_client_eligible(client) then
                local cat = (mod and mod.category) or (def and def.category) or "general & utilities"
                local sec = get_or_create_section(cat)
                table.insert(sec.modules, name)
            end
        end
    end

    -- Sort modules within each section: by order if defined, then alphabetical
    for _, sec in ipairs(sections) do
        table.sort(sec.modules, function(a, b)
            local modA, modB = modules[a], modules[b]
            local defA, defB = DEFAULT_TAXONOMY[a], DEFAULT_TAXONOMY[b]
            local orderA = (modA and modA.order) or (defA and defA.order)
            local orderB = (modB and modB.order) or (defB and defB.order)
            if orderA and orderB and orderA ~= orderB then
                return orderA < orderB
            elseif orderA and not orderB then
                return true
            elseif not orderA and orderB then
                return false
            end
            return a < b
        end)
    end

    -- Sort sections by predefined category order
    table.sort(sections, function(a, b)
        local oA = CATEGORY_ORDER[a.title] or 99
        local oB = CATEGORY_ORDER[b.title] or 99
        if oA ~= oB then return oA < oB end
        return a.title < b.title
    end)

    return sections
end

--- Get flattened list of module keys in display order.
--- @return table Array of module key strings
function sfui.GetModuleOrder()
    local sections = sfui.GetModuleSections()
    local order = {}
    for _, sec in ipairs(sections) do
        for _, modKey in ipairs(sec.modules) do
            table.insert(order, modKey)
        end
    end
    return order
end

