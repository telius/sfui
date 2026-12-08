local _, _ = ...
sfui = sfui or {}
sfui.gear = sfui.gear or {}
sfui.gear.stat_editor = sfui.gear.stat_editor or {}

local _G = _G
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local C_Timer = _G.C_Timer
local InCombatLockdown = _G.InCombatLockdown
local IsShiftKeyDown = _G.IsShiftKeyDown
local IsMouseButtonDown = _G.IsMouseButtonDown
local GetCursorPosition = _G.GetCursorPosition
local GetInventoryItemLink = _G.GetInventoryItemLink
local ipairs = _G.ipairs
local pairs = _G.pairs
local type = _G.type
local tonumber = _G.tonumber
local tostring = _G.tostring
local next = _G.next
local math = math
local table = table
local string = string

local common = sfui.common or {}
local show_tooltip = sfui.gear.show_tooltip
local hide_tooltip = common.hide_tooltip

-- ─────────────────────────────────────────────────────────────────────────────
-- Stat Token <-> Pawn Key Mappings & Helpers
-- ─────────────────────────────────────────────────────────────────────────────
local TOKEN_TO_PAWN = {
    SP       = "SpellPower",
    Heal     = "Healing",
    Hit      = "Hit",
    Crit     = "Crit",
    H        = "Haste",
    AP       = "AttackPower",
    RAP      = "RangedAP",
    MP5      = "ManaRegen",
    Str      = "Strength",
    Agi      = "Agility",
    Int      = "Intellect",
    Spi      = "Spirit",
    Stam     = "Stamina",
    Def      = "Defense",
    Dodge    = "Dodge",
    Parry    = "Parry",
    Block    = "Block",
    BlockVal = "BlockValue",
    Arm      = "Armor",
}

local PAWN_IMPORT_MAP = {
    spellpower       = "SpellPower",
    spelldamage      = "SpellPower",
    sp               = "SpellPower",
    healing          = "Healing",
    heal             = "Healing",
    hitrating        = "Hit",
    hit              = "Hit",
    critrating       = "Crit",
    crit             = "Crit",
    hasterating      = "Haste",
    haste            = "Haste",
    attackpower      = "AttackPower",
    ap               = "AttackPower",
    rangedattackpower = "RangedAP",
    rap              = "RangedAP",
    manaregen        = "ManaRegen",
    mp5              = "ManaRegen",
    strength         = "Strength",
    str              = "Strength",
    agility          = "Agility",
    agi              = "Agility",
    intellect        = "Intellect",
    int              = "Intellect",
    spirit           = "Spirit",
    spi              = "Spirit",
    stamina          = "Stamina",
    stam             = "Stamina",
    defenserating    = "Defense",
    defense          = "Defense",
    def              = "Defense",
    dodgerating      = "Dodge",
    dodge            = "Dodge",
    parryrating      = "Parry",
    parry            = "Parry",
    blockrating      = "Block",
    block            = "Block",
    blockvalue       = "BlockValue",
    blockval         = "BlockValue",
    bv               = "BlockValue",
    armor            = "Armor",
    arm              = "Armor",
    holyspelldamage  = "HolySpellDamage",
    firespelldamage  = "FireSpellDamage",
    frostspelldamage = "FrostSpellDamage",
    shadowspelldamage = "ShadowSpellDamage",
    naturespelldamage = "NatureSpellDamage",
    arcanespelldamage = "ArcaneSpellDamage",
}

local SLOT_DISPLAY_NAMES = {
    [0]  = "ammo",
    [1]  = "head",
    [2]  = "neck",
    [3]  = "shoulder",
    [5]  = "chest",
    [6]  = "waist",
    [7]  = "legs",
    [8]  = "feet",
    [9]  = "wrist",
    [10] = "hands",
    [11] = "ring 1",
    [12] = "ring 2",
    [13] = "trinket 1",
    [14] = "trinket 2",
    [15] = "cloak",
    [16] = "main hand",
    [17] = "off hand",
    [18] = "ranged",
}

local ARMOR_SLIDER_MAX = 1.0
local STAT_SLIDER_MAX = 5.0
local WEIGHT_STEP = 0.05

local function copyArray(src)
    if type(src) ~= "table" then return nil end
    local dst = {}
    for i = 1, #src do
        dst[i] = src[i]
    end
    return dst
end

local function copyBoolMap(src)
    if type(src) ~= "table" then return nil end
    local dst = {}
    for k, v in pairs(src) do
        if v then dst[k] = true end
    end
    return next(dst) and dst or nil
end

local function roundStep(val, step)
    step = step or WEIGHT_STEP
    local n = tonumber(val) or 0
    if n <= 0 then return 0 end
    return math.floor((n / step) + 0.5) * step
end

local function formatWeightShort(w)
    w = tonumber(w) or 0
    if math.abs(w - math.floor(w + 0.5)) < 0.005 then
        return tostring(math.floor(w + 0.5))
    end
    local s = string.format("%.2f", w)
    s = s:gsub("0+$", ""):gsub("%.$", "")
    return s
end

local function getStatHex(token)
    local colors = sfui.gear.statBgColors
    local c = colors and colors[token]
    if c and sfui.colors and sfui.colors.rgb_to_hex then
        return sfui.colors.rgb_to_hex(c)
    end
    return "e0d0a0"
end

local function getStatAbbr(token)
    local map = sfui.gear.statAbbrv
    return (map and map[token]) or tostring(token or ""):sub(1, 4):lower()
end

local function getStatFullName(token)
    local map = sfui.gear.statFullName
    return (map and map[token]) or tostring(token or ""):lower()
end

local function isStatActiveInOrder(order, statTok)
    for i = 1, #order do
        if order[i] == statTok then return true end
    end
    return false
end

local function normalizeRankState(specID, db, pool, isTank)
    local rawOrder = db and db.stat_order
    local order
    if sfui.gear.SanitizeStatOrder then
        order = copyArray(sfui.gear.SanitizeStatOrder(specID, rawOrder, pool, isTank))
    elseif sfui.gear.GetResolvedStatOrder then
        order = copyArray(sfui.gear.GetResolvedStatOrder(specID, db, pool, isTank))
    else
        order = copyArray(pool)
    end
    local equals = copyBoolMap(db and db.stat_equals) or {}
    local disabled = copyBoolMap(db and db.stat_disabled) or {}
    for k in pairs(disabled) do
        if not isStatActiveInOrder(order, k) then
            disabled[k] = nil
        end
    end
    return order, equals, disabled
end

--- Parse a Pawn or comma-separated stat=value string into a canonical weights map.
function sfui.gear.stat_editor.ParsePawnString(text)
    local trimmed = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
    if trimmed == "" then return nil end
    local weights = {}
    for stat, val in trimmed:gmatch("([%a%d_]+)%s*=%s*([%d%.%-]+)") do
        local num = tonumber(val)
        if num and num >= 0 then
            local canon = PAWN_IMPORT_MAP[stat:lower()] or TOKEN_TO_PAWN[stat] or stat
            if num > 0 then
                weights[canon] = num
            else
                weights[canon] = 0
            end
        end
    end
    if not next(weights) then return nil end
    return weights
end

--- Serialize a weights map into a standard Pawn v1 string.
function sfui.gear.stat_editor.FormatPawnString(title, weights, pool)
    if type(weights) ~= "table" or not next(weights) then return "" end
    local entries = {}
    local seen = {}
    if type(pool) == "table" then
        for _, tok in ipairs(pool) do
            local pk = TOKEN_TO_PAWN[tok] or tok
            local w = tonumber(weights[pk])
            if w and w > 0 then
                seen[pk] = true
                entries[#entries + 1] = { key = pk, w = w }
            end
        end
    end
    for k, v in pairs(weights) do
        local w = tonumber(v)
        if w and w > 0 and not seen[k] then
            seen[k] = true
            entries[#entries + 1] = { key = k, w = w }
        end
    end
    if #entries == 0 then return "" end
    table.sort(entries, function(a, b)
        if math.abs(a.w - b.w) > 0.0001 then
            return a.w > b.w
        end
        return a.key < b.key
    end)
    local parts = {}
    for i = 1, #entries do
        parts[i] = entries[i].key .. "=" .. formatWeightShort(entries[i].w)
    end
    local safeTitle = tostring(title or "sfui"):gsub('"', "'")
    return string.format('( Pawn: v1: "%s": %s )', safeTitle, table.concat(parts, ", "))
end

--- Convert Rank-mode order, equals, and disabled flags into numeric Pawn weights.
function sfui.gear.stat_editor.BuildWeightsFromRank(order, equals, disabled, pool)
    local weights = {}
    local list = (type(order) == "table" and #order > 0) and order or pool or {}
    equals = equals or {}
    disabled = disabled or {}

    local n = #list
    local tierOf = {}
    local curTier = 1
    local groupHasActive = false
    for i = 1, n do
        local tok = list[i]
        if disabled[tok] then
            tierOf[i] = 0
        else
            tierOf[i] = curTier
            groupHasActive = true
        end
        if i < n and not equals[i] then
            if groupHasActive then
                curTier = curTier + 1
            end
            groupHasActive = false
        end
    end

    local maxTier = math.max(1, curTier)
    for i = 1, n do
        local tok = list[i]
        local pk = TOKEN_TO_PAWN[tok] or tok
        local t = tierOf[i]
        if t == 0 then
            weights[pk] = 0
        else
            local raw = 4.0 - ((t - 1) * (3.5 / math.max(1, maxTier - 1)))
            if maxTier == 1 then raw = 4.0 end
            raw = roundStep(math.max(0.5, raw), WEIGHT_STEP)
            if tok == "Arm" then
                raw = roundStep(math.max(0.05, math.min(0.40, raw * 0.08)), WEIGHT_STEP)
            end
            weights[pk] = raw
        end
    end
    return weights
end

--- Convert numeric Pawn weights back into Rank-mode order, equals, and disabled flags.
function sfui.gear.stat_editor.BuildRankFromWeights(weights, pool)
    local items = {}
    local srcPool = pool or {}
    weights = weights or {}

    for idx, tok in ipairs(srcPool) do
        local pk = TOKEN_TO_PAWN[tok] or tok
        local w = tonumber(weights[pk]) or 0
        if tok == "Arm" and w > 0 then
            w = w * 10
        end
        items[#items + 1] = {
            tok = tok,
            w = w,
            enabled = w > 0,
            poolIdx = idx,
        }
    end

    table.sort(items, function(a, b)
        if a.enabled ~= b.enabled then
            return a.enabled
        end
        if math.abs(a.w - b.w) > 0.0001 then
            return a.w > b.w
        end
        return a.poolIdx < b.poolIdx
    end)

    local order = {}
    local equals = {}
    local disabled = {}
    for i = 1, #items do
        order[i] = items[i].tok
        if not items[i].enabled then
            disabled[items[i].tok] = true
        end
        if i < #items and items[i].enabled and items[i + 1].enabled then
            if math.abs(items[i].w - items[i + 1].w) <= 0.001 then
                equals[i] = true
            end
        end
    end
    return order, equals, disabled
end

--- Reorder a stat token from fromIdx to toIdx while preserving untouched tie groups.
function sfui.gear.stat_editor.MoveArrayItem(order, equals, fromIdx, toIdx)
    if type(order) ~= "table" or #order < 2 then return order, equals end
    local n = #order
    if fromIdx < 1 or fromIdx > n or toIdx < 1 or toIdx > n or fromIdx == toIdx then
        return copyArray(order), copyBoolMap(equals) or {}
    end

    equals = equals or {}
    local tiers = {}
    local tier = 1
    for i = 1, n do
        tiers[i] = tier
        if i < n and not equals[i] then
            tier = tier + 1
        end
    end

    local newOrder = copyArray(order)
    local newTiers = copyArray(tiers)
    local movedTok = table.remove(newOrder, fromIdx)
    table.remove(newTiers, fromIdx)
    table.insert(newOrder, toIdx, movedTok)
    table.insert(newTiers, toIdx, tier + 1000)

    local newEquals = {}
    for i = 1, #newOrder - 1 do
        if newTiers[i] == newTiers[i + 1] then
            newEquals[i] = true
        end
    end
    return newOrder, newEquals
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Contextual Role Presets
-- ─────────────────────────────────────────────────────────────────────────────
local function buildHitPreset(specID, rKey, hitFirst, hitMuted)
    local def = sfui.gear.GetDefaultStats and sfui.gear.GetDefaultStats(specID, rKey)
    local base = copyArray(def) or { "Hit", "Crit", "AP", "Str", "Agi", "Stam", "H", "Arm" }
    local filtered = {}
    local hasHit = false
    for _, tok in ipairs(base) do
        if tok == "Hit" then
            hasHit = true
        else
            filtered[#filtered + 1] = tok
        end
    end
    local order = {}
    if hitFirst and hasHit then
        order[1] = "Hit"
    end
    for _, tok in ipairs(filtered) do
        order[#order + 1] = tok
    end
    if (not hitFirst) and hasHit then
        order[#order + 1] = "Hit"
    end
    local disabled = hitMuted and { Hit = true } or nil
    local weights = sfui.gear.stat_editor.BuildWeightsFromRank(order, nil, disabled, order)
    return {
        label = hitMuted and "hit capped" or "pre-hit cap",
        order = order,
        disabled = disabled,
        weights = weights,
    }
end

local function appendUniquePresets(dst, seenLabels, srcList)
    if type(srcList) ~= "table" then return end
    for _, p in ipairs(srcList) do
        local lbl = type(p) == "table" and type(p.label) == "string" and p.label:lower() or nil
        if lbl and not seenLabels[lbl] then
            seenLabels[lbl] = true
            dst[#dst + 1] = p
        end
    end
end

local function getPresetsForRole(specID, classID, roleKey)
    local rLower = roleKey and roleKey:lower() or "dps"
    local presets = {}
    local seen = {}

    local fp = sfui.data and sfui.data.forever_presets
    local classPresets = fp and fp[classID]
    if classPresets and classPresets[rLower] then
        appendUniquePresets(presets, seen, classPresets[rLower])
    end

    if rLower == "heal" or rLower == "resto" or rLower == "holy" or rLower == "disc" then
        if #presets < 2 then
            appendUniquePresets(presets, seen, {
                {
                    label = "throughput",
                    desc = "balanced healing throughput priority",
                    order = { "Heal", "SP", "Crit", "Int", "MP5", "Spi", "Stam", "H", "Arm" },
                    equals = { [1] = true },
                    weights = { Healing = 3.5, SpellPower = 3.5, Crit = 2.5, Intellect = 2.0, ManaRegen = 1.8, Spirit = 1.2, Stamina = 1.0, Haste = 1.5, Armor = 0 },
                },
                {
                    label = "regen",
                    desc = "mana sustainability and mp5/spirit priority",
                    order = { "MP5", "Spi", "Heal", "SP", "Int", "Crit", "Stam", "H", "Arm" },
                    equals = { [3] = true },
                    weights = { ManaRegen = 3.5, Spirit = 2.8, Healing = 2.5, SpellPower = 2.5, Intellect = 2.2, Crit = 1.2, Stamina = 1.0, Haste = 0.8, Armor = 0 },
                },
            })
        end
        return presets
    end

    if classID == 1491 and (rLower == "arms" or rLower == "fury" or rLower == "prot" or rLower == "tank") then
        appendUniquePresets(presets, seen, {
            {
                label = "spi/stam",
                desc = "spirit/stamina leveling and solo sustain build",
                order = { "Spi", "Stam", "Str", "AP", "Hit", "Crit", "Agi", "Arm", "H" },
                weights = { Spirit = 4.0, Stamina = 3.5, Strength = 2.0, AttackPower = 1.0, Hit = 1.5, Crit = 1.5, Agility = 1.0, Armor = 0.15, Haste = 0.5 },
            },
        })
    end

    if #presets == 0 then
        if rLower == "tank" or rLower == "prot" or rLower == "bear" then
            if classID == 1486 then
                appendUniquePresets(presets, seen, {
                    {
                        label = "threat (sp)",
                        order = { "SP", "Stam", "Def", "Arm", "Block", "Hit", "Str", "Dodge", "Parry" },
                        weights = { SpellPower = 4.0, Stamina = 2.0, Defense = 1.8, Armor = 0.15, Block = 1.4, Hit = 1.2, Intellect = 1.5, Strength = 0.8, Dodge = 1.0, Parry = 1.0 },
                    },
                    {
                        label = "mitigation",
                        order = { "Def", "Stam", "Arm", "Block", "Dodge", "Parry", "SP", "Str", "Hit" },
                        weights = { Defense = 3.5, Stamina = 2.5, Armor = 0.25, Block = 2.0, Dodge = 1.8, Parry = 1.8, SpellPower = 1.5, Strength = 0.6, Hit = 0.8 },
                    },
                    {
                        label = "aoe block",
                        order = { "SP", "Block", "Arm", "Stam", "Def", "Dodge", "Parry", "Str", "Hit" },
                        weights = { SpellPower = 3.5, Block = 3.0, Armor = 0.25, Stamina = 2.0, Defense = 1.5, Dodge = 1.0, Parry = 1.0, Strength = 0.5, Hit = 0.5 },
                    },
                })
            elseif classID == 1484 then
                appendUniquePresets(presets, seen, {
                    {
                        label = "mitigation",
                        order = { "Arm", "Stam", "Def", "Dodge", "Agi", "Str", "Hit", "AP" },
                        weights = { Armor = 0.30, Stamina = 2.8, Defense = 2.2, Dodge = 2.0, Agility = 1.8, Strength = 1.0, Hit = 1.0, AttackPower = 0.5 },
                    },
                    {
                        label = "threat",
                        order = { "Hit", "Agi", "Str", "AP", "Stam", "Arm", "Def", "Dodge" },
                        weights = { Hit = 3.5, Agility = 2.5, Strength = 2.2, AttackPower = 1.0, Stamina = 2.0, Armor = 0.20, Defense = 1.2, Dodge = 1.0 },
                    },
                })
            else
                appendUniquePresets(presets, seen, {
                    {
                        label = "mitigation",
                        order = { "Def", "Stam", "Arm", "Dodge", "Parry", "Block", "Str", "Hit", "Spi" },
                        weights = { Defense = 3.5, Stamina = 2.5, Armor = 0.25, Dodge = 2.0, Parry = 2.0, Block = 1.5, Strength = 1.0, Hit = 1.0, Spirit = 0 },
                    },
                    {
                        label = "threat",
                        order = { "Hit", "Str", "Stam", "Arm", "Def", "Block", "Dodge", "Parry", "Spi" },
                        weights = { Hit = 3.5, Strength = 2.8, Stamina = 2.2, Armor = 0.15, Defense = 1.5, Block = 1.2, Dodge = 1.0, Parry = 1.0, Spirit = 0 },
                    },
                })
            end
        elseif rLower == "arc" or rLower == "fire" or rLower == "frost" or rLower == "aff"
            or rLower == "demo" or rLower == "destro" or rLower == "shad" or rLower == "ele" or rLower == "moon"
        then
            appendUniquePresets(presets, seen, {
                {
                    label = "pre-hit cap",
                    order = { "Hit", "SP", "Crit", "Int", "H", "Spi", "MP5", "Stam", "Arm" },
                    weights = { Hit = 4.0, SpellPower = 3.0, Crit = 2.2, Intellect = 1.2, Haste = 1.8, Spirit = 0.6, ManaRegen = 0.6, Stamina = 0.8, Armor = 0 },
                },
                {
                    label = "hit capped",
                    order = { "SP", "Crit", "H", "Int", "Stam", "MP5", "Spi", "Arm", "Hit" },
                    disabled = { Hit = true },
                    weights = { SpellPower = 3.5, Crit = 2.6, Haste = 2.2, Intellect = 1.4, Stamina = 0.8, ManaRegen = 0.6, Spirit = 0.5, Hit = 0, Armor = 0 },
                },
            })
        else
            appendUniquePresets(presets, seen, {
                buildHitPreset(specID, roleKey, true, false),
                buildHitPreset(specID, roleKey, false, true),
            })
        end
    end

    return presets
end
sfui.gear.stat_editor.GetPresetsForRole = getPresetsForRole

-- ─────────────────────────────────────────────────────────────────────────────
-- Persistence, Cache Invalidation & Debounced Bag Preview
-- ─────────────────────────────────────────────────────────────────────────────
local MAX_ROWS = 10
local PREVIEW_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 0 }

local editorFrame = nil
local currentSpecID = nil
local previewLines = {}
local previewToken = 0
local equipToken = 0
local dragState = nil

local function getSpecContext(specID)
    specID = specID or currentSpecID or (SfuiGearManagerFrame and SfuiGearManagerFrame.activeSpecID)
        or (common.get_current_spec_id and common.get_current_spec_id())
    if not specID then return nil end
    SfuiDB = SfuiDB or {}
    SfuiDB.gear = SfuiDB.gear or {}
    SfuiDB.gear[specID] = SfuiDB.gear[specID] or {}
    local db = SfuiDB.gear[specID]
    local isTank = (sfui.gear.IsTankSpec and sfui.gear.IsTankSpec(specID, db)) or false
    local role = (db and db.classic_role) or (sfui.gear.GetClassicRole and sfui.gear.GetClassicRole(specID, db)) or "dps"
    local pool = (sfui.gear.GetStatPool and sfui.gear.GetStatPool(specID, isTank, role))
        or { "Crit", "Haste", "Mastery", "Versatility" }
    local numID = tonumber(specID) or 0
    local classID = (sfui.gear.GetClassicClassID and sfui.gear.GetClassicClassID(numID)) or numID
    local isWeightsMode = (type(db.pawn_weights) == "table" and next(db.pawn_weights) ~= nil)
    return specID, db, isTank, role, pool, classID, isWeightsMode
end

local function mirrorRolePayloadToRelatedSpecs(specID, db)
    local numID = tonumber(specID) or 0
    local bridge = sfui.talents and sfui.talents.SPEC_BRIDGE and
        (sfui.talents.SPEC_BRIDGE[specID] or sfui.talents.SPEC_BRIDGE[numID])
    local function copyFieldsTo(dst)
        dst.stat_order = copyArray(db.stat_order)
        dst.stat_equals = copyBoolMap(db.stat_equals)
        dst.stat_disabled = copyBoolMap(db.stat_disabled)
        if type(db.pawn_weights) == "table" then
            local pw = {}
            for k, v in pairs(db.pawn_weights) do pw[k] = v end
            dst.pawn_weights = pw
        else
            dst.pawn_weights = nil
        end
        dst.pawn_string = db.pawn_string
    end
    if bridge then
        if bridge.camelotID and bridge.camelotID ~= specID and SfuiDB.gear[bridge.camelotID] then
            copyFieldsTo(SfuiDB.gear[bridge.camelotID])
        end
        if bridge.classID and bridge.classID ~= specID and SfuiDB.gear[bridge.classID] then
            copyFieldsTo(SfuiDB.gear[bridge.classID])
        end
    end
end

local function schedulePreviewUpdate(delay)
    previewToken = previewToken + 1
    local myToken = previewToken
    local fn = function()
        if myToken ~= previewToken then return end
        if editorFrame and editorFrame:IsShown() and editorFrame.UpdatePreview then
            editorFrame:UpdatePreview()
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(delay or 0.12, fn)
    else
        fn()
    end
end

local function scheduleAutoEquipUpdate()
    equipToken = equipToken + 1
    local myToken = equipToken
    local fn = function()
        if myToken ~= equipToken then return end
        if InCombatLockdown and InCombatLockdown() then return end
        if sfui.gear and sfui.gear.Update then
            sfui.gear.Update()
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.6, fn)
    else
        fn()
    end
end

local function commitStatChange(specID, deferEquip)
    local db = SfuiDB and SfuiDB.gear and SfuiDB.gear[specID]
    if not db then return end
    mirrorRolePayloadToRelatedSpecs(specID, db)
    if not sfui.isRetail and sfui.gear.SyncActiveSpecToRoleConfig then
        sfui.gear.SyncActiveSpecToRoleConfig(specID)
    end
    if sfui.highest then
        if sfui.highest.ClearValidationCache then sfui.highest.ClearValidationCache() end
        if sfui.highest.ClearCache then sfui.highest.ClearCache() end
        if sfui.highest.InvalidateOwnedBaselineCache then sfui.highest.InvalidateOwnedBaselineCache() end
        if sfui.highest.InvalidateUpgradeEvalCache then sfui.highest.InvalidateUpgradeEvalCache() end
    end
    if sfui.upgrades and sfui.upgrades.MarkDirty then
        sfui.upgrades.MarkDirty()
    end
    if sfui.gear.UpdateStatUI then
        sfui.gear.UpdateStatUI()
    end
    schedulePreviewUpdate(0.12)
    if deferEquip then
        scheduleAutoEquipUpdate()
    elseif sfui.gear and sfui.gear.Update then
        sfui.gear.Update()
    end
end

local function resetSpecToDefault(specID)
    local id, db, _, role, pool = getSpecContext(specID)
    if not id or not db then return end
    local def = sfui.gear.GetDefaultStats and sfui.gear.GetDefaultStats(tonumber(id) or 0, role)
    db.stat_order = copyArray(def or pool)
    db.stat_equals = nil
    db.stat_disabled = nil
    db.pawn_weights = nil
    db.pawn_string = nil
    commitStatChange(id, false)
    if editorFrame and editorFrame:IsShown() then
        editorFrame:Refresh()
    end
end

local function applyPresetToSpec(specID, preset)
    local id, db = getSpecContext(specID)
    if not id or not db or not preset then return end
    local isWeightsMode = (type(db.pawn_weights) == "table" and next(db.pawn_weights) ~= nil)
    if isWeightsMode and type(preset.weights) == "table" then
        local pw = {}
        for k, v in pairs(preset.weights) do pw[k] = v end
        db.pawn_weights = pw
        db.pawn_string = sfui.gear.stat_editor.FormatPawnString(preset.label or "preset", pw)
        db.stat_order = copyArray(preset.order)
        db.stat_equals = copyBoolMap(preset.equals)
        db.stat_disabled = copyBoolMap(preset.disabled)
    else
        db.stat_order = copyArray(preset.order)
        db.stat_equals = copyBoolMap(preset.equals)
        db.stat_disabled = copyBoolMap(preset.disabled)
        db.pawn_weights = nil
        db.pawn_string = nil
    end
    commitStatChange(id, false)
    if editorFrame and editorFrame:IsShown() then
        editorFrame:Refresh()
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Summary Formatting & Card Bar Refresh
-- ─────────────────────────────────────────────────────────────────────────────
local function getSortedWeightEntries(db, pool)
    local weights = (db and db.pawn_weights) or {}
    local list = {}
    for _, tok in ipairs(pool or {}) do
        local pk = TOKEN_TO_PAWN[tok] or tok
        local w = tonumber(weights[pk]) or 0
        list[#list + 1] = { tok = tok, pk = pk, w = w }
    end
    table.sort(list, function(a, b)
        if (a.w > 0) ~= (b.w > 0) then
            return a.w > 0
        end
        if math.abs(a.w - b.w) > 0.0001 then
            return a.w > b.w
        end
        return getStatFullName(a.tok) < getStatFullName(b.tok)
    end)
    return list
end

local function formatColoredSummaryText(specID, db, pool, order, equals)
    local isWeightsMode = (type(db and db.pawn_weights) == "table" and next(db.pawn_weights) ~= nil)
    if isWeightsMode then
        local sorted = getSortedWeightEntries(db, pool)
        local parts = {}
        local offCount = 0
        local limit = 5
        for _, e in ipairs(sorted) do
            if e.w > 0 then
                if #parts < limit then
                    local hex = getStatHex(e.tok)
                    parts[#parts + 1] = "|cff" .. hex .. getStatAbbr(e.tok) .. "|r |cffbbbbbb" .. formatWeightShort(e.w) .. "|r"
                end
            else
                offCount = offCount + 1
            end
        end
        local prefix = "|cff99ccff[w]|r "
        if #parts == 0 then
            return prefix .. "|cff888888all stats 0|r"
        end
        local suffix = offCount > 0 and (" |cff777777(" .. offCount .. " off)|r") or ""
        return prefix .. table.concat(parts, " |cff666666>|r ") .. suffix
    end

    local disabled = (db and db.stat_disabled) or {}
    equals = equals or {}
    local parts = {}
    local offCount = 0
    local shown = 0
    local n = #(order or pool or {})
    for i = 1, n do
        local tok = (order and order[i]) or pool[i]
        if tok then
            if disabled[tok] then
                offCount = offCount + 1
            else
                if shown < 7 then
                    if shown > 0 then
                        local prevIdx = i - 1
                        local prevEq = (prevIdx >= 1) and equals[prevIdx] and not disabled[order[prevIdx]]
                        parts[#parts + 1] = prevEq and "|cffffd24d=|r" or "|cff777777>|r"
                    end
                    local hex = getStatHex(tok)
                    parts[#parts + 1] = "|cff" .. hex .. getStatAbbr(tok) .. "|r"
                end
                shown = shown + 1
            end
        end
    end
    local overflow = shown > 7 and (" |cff888888+" .. (shown - 7) .. "|r") or ""
    local suffix = offCount > 0 and (" |cff777777(" .. offCount .. " off)|r") or ""
    if #parts == 0 then
        return "|cff888888all stats muted|r"
    end
    return table.concat(parts, " ") .. overflow .. suffix
end

local function showSummaryTooltip(anchorBtn, specID)
    local _, db, _, role, pool = getSpecContext(specID)
    if not db then return end
    local lines = {}
    local isWeightsMode = (type(db.pawn_weights) == "table" and next(db.pawn_weights) ~= nil)
    lines[#lines + 1] = { "mode: " .. (isWeightsMode and "numeric weights" or "rank priority") .. " (" .. tostring(role):lower() .. ")", 0.95, 0.85, 0.55 }
    if isWeightsMode then
        local sorted = getSortedWeightEntries(db, pool)
        for _, e in ipairs(sorted) do
            local name = getStatFullName(e.tok)
            if e.w > 0 then
                lines[#lines + 1] = { string.format("  %s: %s", name, formatWeightShort(e.w)), 0.9, 0.9, 0.9 }
            else
                lines[#lines + 1] = { string.format("  %s: 0 (off)", name), 0.5, 0.5, 0.5 }
            end
        end
    else
        local isTank = (sfui.gear.IsTankSpec and sfui.gear.IsTankSpec(specID, db)) or false
        local order, equals, disabled = normalizeRankState(specID, db, pool, isTank)
        local rankNum = 0
        for i, tok in ipairs(order) do
            local name = getStatFullName(tok)
            if disabled[tok] then
                lines[#lines + 1] = { "  --  " .. name .. " (off)", 0.5, 0.5, 0.5 }
            else
                if i == 1 or not equals[i - 1] or disabled[order[i - 1]] then
                    rankNum = rankNum + 1
                end
                local eqTag = (i > 1 and equals[i - 1] and not disabled[order[i - 1]]) and "=" or "#" .. rankNum
                lines[#lines + 1] = { string.format("  %s  %s", eqTag, name), 0.9, 0.9, 0.9 }
            end
        end
    end
    lines[#lines + 1] = { "click to open stat priority & weight editor", 0.6, 0.9, 0.6 }
    show_tooltip(anchorBtn, "ANCHOR_TOP", "stat priorities", lines)
end

function sfui.gear.RefreshClassicStatSummary(ui, specID, db, pool, order, equals)
    if not ui or not ui.card then return end
    local card = ui.card
    local statRowY = (sfui.gear.GetStatRowY and sfui.gear.GetStatRowY()) or -120

    if not ui.statSummaryBtn then
        local sumBtn = common.create_flat_button(card, "", 328, 20)
        sumBtn:SetPoint("TOPLEFT", card, "TOPLEFT", 46, statRowY)
        local fs = (sumBtn.GetFontString and sumBtn:GetFontString()) or sumBtn.text
        if fs then
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", sumBtn, "LEFT", 6, 0)
            fs:SetPoint("RIGHT", sumBtn, "RIGHT", -6, 0)
            fs:SetJustifyH("LEFT")
            if fs.SetWordWrap then fs:SetWordWrap(false) end
        end
        sumBtn:SetScript("OnClick", function(b)
            sfui.gear.ToggleStatEditor(b._specID)
        end)
        sumBtn:SetScript("OnEnter", function(b)
            showSummaryTooltip(b, b._specID)
        end)
        sumBtn:SetScript("OnLeave", function() hide_tooltip() end)
        ui.statSummaryBtn = sumBtn

        local editBtn = common.create_flat_button(card, "edit", 44, 20)
        editBtn:SetPoint("LEFT", sumBtn, "RIGHT", 4, 0)
        editBtn:SetScript("OnClick", function(b)
            sfui.gear.ToggleStatEditor(b._specID)
        end)
        editBtn:SetScript("OnEnter", function(b)
            show_tooltip(b, "ANCHOR_TOP", "stat priority editor", {
                { "reorder stats, toggle ties (=), mute stats, or dial exact weights.", 0.85, 0.85, 0.85, true },
            })
        end)
        editBtn:SetScript("OnLeave", function() hide_tooltip() end)
        ui.statEditBtn = editBtn

        local rstBtn = common.create_flat_button(card, "rst", 28, 20)
        rstBtn:SetPoint("LEFT", editBtn, "RIGHT", 4, 0)
        rstBtn:SetScript("OnClick", function(b)
            resetSpecToDefault(b._specID)
        end)
        rstBtn:SetScript("OnEnter", function(b)
            show_tooltip(b, "ANCHOR_TOP", "reset stat priorities", {
                { "restore default stat priorities for this role and clear custom weights.", 0.85, 0.85, 0.85, true },
            })
        end)
        rstBtn:SetScript("OnLeave", function() hide_tooltip() end)
        ui.statResetBtn = rstBtn
    end

    ui.statSummaryBtn._specID = specID
    ui.statEditBtn._specID = specID
    ui.statResetBtn._specID = specID

    ui.statSummaryBtn:SetText(formatColoredSummaryText(specID, db, pool, order, equals))

    local isOpen = editorFrame and editorFrame:IsShown() and (currentSpecID == specID)
    if sfui.theme and sfui.theme.SetButtonSelected then
        sfui.theme.SetButtonSelected(ui.statEditBtn, isOpen)
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Docked Pop-Out Editor Window (Rank Drag List + Weight Sliders + Preview)
-- ─────────────────────────────────────────────────────────────────────────────
local function anchorEditorToGearFrame()
    if not editorFrame or not SfuiGearManagerFrame or not SfuiGearManagerFrame:IsShown() then return end
    local uiW = (UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 1920
    local gearRight = SfuiGearManagerFrame.GetRight and SfuiGearManagerFrame:GetRight()
    local edW = editorFrame:GetWidth() or 344
    editorFrame:ClearAllPoints()
    if gearRight and (gearRight + edW + 12 > uiW) then
        editorFrame:SetPoint("TOPRIGHT", SfuiGearManagerFrame, "TOPLEFT", -6, 0)
    else
        editorFrame:SetPoint("TOPLEFT", SfuiGearManagerFrame, "TOPRIGHT", 6, 0)
    end
end

local function styleSliderControl(slider)
    slider:SetOrientation("HORIZONTAL")
    slider:SetObeyStepOnDrag(true)
    if sfui.widgets and sfui.widgets.FLAT_BACKDROP then
        slider:SetBackdrop(sfui.widgets.FLAT_BACKDROP)
    else
        slider:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Buttons\\WHITE8x8",
            edgeSize = 1,
        })
    end
    slider:SetBackdropColor(0.08, 0.08, 0.08, 0.95)
    slider:SetBackdropBorderColor(0.24, 0.20, 0.14, 0.85)
    local pal = sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()
    local acc = (pal and pal.accentColor) or { 0.95, 0.80, 0.35 }
    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(8, 14)
    thumb:SetColorTexture(acc[1], acc[2], acc[3], 1)
    slider:SetThumbTexture(thumb)
end

local function createHorizontalRule(parent, y)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, y)
    line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -10, y)
    line:SetHeight(1)
    if line.SetColorTexture then
        line:SetColorTexture(1, 1, 1, 0.12)
    else
        line:SetTexture("Interface\\Buttons\\WHITE8x8")
        if line.SetVertexColor then line:SetVertexColor(1, 1, 1, 0.12) end
    end
    return line
end

local function createStatEditorFrame()
    if editorFrame then return editorFrame end

    local f = sfui.theme.create_window("SfuiGearStatEditorFrame", 344, 420, "stat priorities", {
        headerWidth = 144,
        escClose = true,
        onClose = function(win)
            win:Hide()
            if sfui.gear.UpdateStatUI then sfui.gear.UpdateStatUI() end
        end,
    })
    f:SetFrameStrata("DIALOG")

    local content = CreateFrame("Frame", nil, f, "BackdropTemplate")
    content:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -34)
    content:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 8)
    content:SetFrameLevel(f:GetFrameLevel() + 3)
    if sfui.theme and sfui.theme.ApplyContainerStyle then
        sfui.theme.ApplyContainerStyle(content)
    end
    f.content = content

    -- Top Bar: role title & Rank/Weights mode toggle
    local roleTitle = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    roleTitle:SetPoint("TOPLEFT", content, "TOPLEFT", 10, -10)
    roleTitle:SetTextColor(0.95, 0.85, 0.55)
    f.roleTitle = roleTitle

    local weightsModeBtn = common.create_flat_button(content, "weights", 58, 20)
    weightsModeBtn:SetPoint("TOPRIGHT", content, "TOPRIGHT", -10, -6)
    local rankModeBtn = common.create_flat_button(content, "rank", 46, 20)
    rankModeBtn:SetPoint("RIGHT", weightsModeBtn, "LEFT", -4, 0)
    f.rankModeBtn = rankModeBtn
    f.weightsModeBtn = weightsModeBtn

    local function switchEditorMode(toWeights)
        local id, db, isTank, role, pool = getSpecContext()
        if not id or not db then return end
        local currentlyWeights = (type(db.pawn_weights) == "table" and next(db.pawn_weights) ~= nil)
        if toWeights and not currentlyWeights then
            local order, equals, disabled = normalizeRankState(id, db, pool, isTank)
            local pw = sfui.gear.stat_editor.BuildWeightsFromRank(order, equals, disabled, pool)
            db.pawn_weights = pw
            db.pawn_string = sfui.gear.stat_editor.FormatPawnString(role or "custom", pw, pool)
            commitStatChange(id, true)
            f:Refresh()
        elseif (not toWeights) and currentlyWeights then
            local order, equals, disabled = sfui.gear.stat_editor.BuildRankFromWeights(db.pawn_weights, pool)
            db.stat_order = order
            db.stat_equals = equals
            db.stat_disabled = next(disabled) and disabled or nil
            db.pawn_weights = nil
            db.pawn_string = nil
            commitStatChange(id, true)
            f:Refresh()
        end
    end

    rankModeBtn:SetScript("OnClick", function() switchEditorMode(false) end)
    weightsModeBtn:SetScript("OnClick", function() switchEditorMode(true) end)

    -- Preset Row (up to 8 dynamic preset chips + default button, auto-wrapping up to 2 rows)
    local MAX_PRESET_CHIPS = 8
    local function showPresetTooltip(b)
        if b._isDefault then
            show_tooltip(b, "ANCHOR_TOP", "reset preset", {
                { "restore default stat priority and clear custom weights.", 0.85, 0.85, 0.85, true },
            })
            return
        end
        local p = b._preset
        if not p then return end
        local lines = {}
        if type(p.desc) == "string" and p.desc ~= "" then
            lines[#lines + 1] = { p.desc, 0.65, 0.85, 1.0, true }
        end
        if type(p.weights) == "table" then
            local sorted = {}
            for k, v in pairs(p.weights) do
                if type(v) == "number" and v > 0 then
                    sorted[#sorted + 1] = { k = k, v = v }
                end
            end
            table.sort(sorted, function(a, c)
                if math.abs(a.v - c.v) > 0.001 then return a.v > c.v end
                return a.k < c.k
            end)
            for idx = 1, math.min(5, #sorted) do
                lines[#lines + 1] = { string.format("  %s: %s", tostring(sorted[idx].k):lower(), formatWeightShort(sorted[idx].v)), 0.9, 0.9, 0.9 }
            end
        end
        show_tooltip(b, "ANCHOR_TOP", p.label or "preset", lines)
    end

    f.presetBtns = {}
    for i = 1, MAX_PRESET_CHIPS + 1 do
        local pb = common.create_flat_button(content, "", 74, 19)
        pb:SetPoint("TOPLEFT", content, "TOPLEFT", 10, -32)
        pb:SetScript("OnClick", function(b)
            if b._isDefault then
                resetSpecToDefault(currentSpecID)
            elseif b._preset then
                applyPresetToSpec(currentSpecID, b._preset)
            end
        end)
        pb:SetScript("OnEnter", showPresetTooltip)
        pb:SetScript("OnLeave", function() hide_tooltip() end)
        f.presetBtns[i] = pb
    end

    f.topDivider = createHorizontalRule(content, -56)

    -- Drag-and-drop insertion indicator + ghost
    local insertLine = content:CreateTexture(nil, "OVERLAY")
    insertLine:SetHeight(2)
    if insertLine.SetColorTexture then
        insertLine:SetColorTexture(1.0, 0.85, 0.25, 0.95)
    else
        insertLine:SetTexture("Interface\\Buttons\\WHITE8x8")
        if insertLine.SetVertexColor then insertLine:SetVertexColor(1.0, 0.85, 0.25, 0.95) end
    end
    insertLine:Hide()
    f.insertLine = insertLine

    local dragGhost = CreateFrame("Frame", nil, f, "BackdropTemplate")
    dragGhost:SetSize(148, 22)
    dragGhost:SetFrameStrata("TOOLTIP")
    dragGhost:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    dragGhost:SetBackdropColor(0.16, 0.14, 0.10, 0.95)
    dragGhost:SetBackdropBorderColor(1.0, 0.85, 0.25, 1.0)
    local ghostTxt = dragGhost:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ghostTxt:SetPoint("CENTER")
    dragGhost.text = ghostTxt
    dragGhost:Hide()
    f.dragGhost = dragGhost

    local dragTracker = CreateFrame("Frame", nil, f)
    dragTracker:Hide()

    local function computeDropIndex(numRows)
        local _, cy = GetCursorPosition()
        local scale = (content.GetEffectiveScale and content:GetEffectiveScale()) or 1
        cy = cy / scale
        local bestIdx = 1
        local minDist = 999999
        for i = 1, numRows do
            local r = f.rankRows[i]
            if r and r:IsShown() then
                local top = r:GetTop()
                local bot = r:GetBottom()
                if top and bot then
                    local mid = (top + bot) * 0.5
                    local d = math.abs(cy - mid)
                    if d < minDist then
                        minDist = d
                        bestIdx = i
                    end
                end
            end
        end
        return bestIdx
    end

    local mutateRank

    dragTracker:SetScript("OnUpdate", function()
        if not dragState then
            dragTracker:Hide()
            dragGhost:Hide()
            insertLine:Hide()
            return
        end
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            local fromIdx = dragState.fromIdx
            local toIdx = dragState.targetIdx or fromIdx
            dragState = nil
            dragTracker:Hide()
            dragGhost:Hide()
            insertLine:Hide()
            if fromIdx ~= toIdx and mutateRank then
                mutateRank(function(order, equals, disabled)
                    local o, eq = sfui.gear.stat_editor.MoveArrayItem(order, equals, fromIdx, toIdx)
                    return o, eq, disabled
                end)
            end
            return
        end
        local cx, cy = GetCursorPosition()
        local fScale = (f.GetEffectiveScale and f:GetEffectiveScale()) or 1
        dragGhost:ClearAllPoints()
        dragGhost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx / fScale, cy / fScale)

        local targetIdx = computeDropIndex(dragState.numRows)
        dragState.targetIdx = targetIdx
        local targetRow = f.rankRows[targetIdx]
        if targetRow and targetRow:IsShown() then
            insertLine:ClearAllPoints()
            if targetIdx < dragState.fromIdx then
                insertLine:SetPoint("BOTTOMLEFT", targetRow, "TOPLEFT", 24, 1)
                insertLine:SetPoint("BOTTOMRIGHT", targetRow, "TOPRIGHT", -8, 1)
            else
                insertLine:SetPoint("TOPLEFT", targetRow, "BOTTOMLEFT", 24, -1)
                insertLine:SetPoint("TOPRIGHT", targetRow, "BOTTOMRIGHT", -8, -1)
            end
            insertLine:Show()
        end
    end)

    -- ── Rank Mode Rows (pool of 10) ─────────────────────────────────────────
    f.rankRows = {}
    local LIST_TOP_Y = -62
    local ROW_STEP_Y = 26

    mutateRank = function(fn)
        local id, db, isTank, _, pool = getSpecContext()
        if not id or not db then return end
        local order, equals, disabled = normalizeRankState(id, db, pool, isTank)
        local newOrder, newEquals, newDisabled = fn(order, equals, disabled, #pool)
        if not newOrder then return end
        db.stat_order = newOrder
        db.stat_equals = next(newEquals or {}) and newEquals or nil
        db.stat_disabled = next(newDisabled or {}) and newDisabled or nil
        db.pawn_weights = nil
        db.pawn_string = nil
        commitStatChange(id, false)
        f:Refresh()
    end

    for i = 1, MAX_ROWS do
        local row = CreateFrame("Frame", nil, content)
        row:SetPoint("TOPLEFT", content, "TOPLEFT", 10, LIST_TOP_Y - ((i - 1) * ROW_STEP_Y))
        row:SetSize(308, 23)
        row.idx = i

        local rankLbl = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        rankLbl:SetPoint("LEFT", row, "LEFT", 0, 0)
        rankLbl:SetWidth(24)
        rankLbl:SetJustifyH("CENTER")
        row.rankLbl = rankLbl

        local pill = common.create_flat_button(row, "", 148, 22)
        pill:SetPoint("LEFT", rankLbl, "RIGHT", 4, 0)
        local pfs = (pill.GetFontString and pill:GetFontString()) or pill.text
        if pfs then
            pfs:ClearAllPoints()
            pfs:SetPoint("LEFT", pill, "LEFT", 6, 0)
            pfs:SetPoint("RIGHT", pill, "RIGHT", -6, 0)
            pfs:SetJustifyH("LEFT")
        end
        row.pill = pill

        pill:SetScript("OnMouseDown", function(_, button)
            if button ~= "LeftButton" or not row._tok then return end
            if IsShiftKeyDown() then return end
            dragState = {
                fromIdx = i,
                targetIdx = i,
                tok = row._tok,
                numRows = f._activeRowCount or 1,
            }
            ghostTxt:SetText(":: " .. getStatFullName(row._tok))
            dragGhost:Show()
            dragTracker:Show()
        end)

        pill:SetScript("OnMouseUp", function(_, button)
            if button ~= "LeftButton" then return end
            if IsShiftKeyDown() and row._tok then
                dragState = nil
                dragTracker:Hide()
                dragGhost:Hide()
                insertLine:Hide()
                if i > 1 then
                    mutateRank(function(order, equals, disabled)
                        local o, eq = sfui.gear.stat_editor.MoveArrayItem(order, equals, i, 1)
                        return o, eq, disabled
                    end)
                end
                return
            end
            if dragState and dragState.fromIdx == i then
                local fromIdx = dragState.fromIdx
                local toIdx = dragState.targetIdx or fromIdx
                dragState = nil
                dragTracker:Hide()
                dragGhost:Hide()
                insertLine:Hide()
                if fromIdx ~= toIdx then
                    mutateRank(function(order, equals, disabled)
                        local o, eq = sfui.gear.stat_editor.MoveArrayItem(order, equals, fromIdx, toIdx)
                        return o, eq, disabled
                    end)
                end
            end
        end)

        pill:SetScript("OnEnter", function(b)
            if dragState then return end
            local tok = row._tok
            if not tok then return end
            show_tooltip(b, "ANCHOR_RIGHT", getStatFullName(tok), {
                { "drag up/down to reorder priority.",    0.85, 0.85, 0.85 },
                { "shift+click: pin straight to #1.",     0.85, 0.85, 0.85 },
            })
        end)
        pill:SetScript("OnLeave", function() hide_tooltip() end)

        local tieBtn = common.create_flat_button(row, ">", 24, 22)
        tieBtn:SetPoint("LEFT", pill, "RIGHT", 4, 0)
        tieBtn:SetScript("OnClick", function()
            if i <= 1 then return end
            mutateRank(function(order, equals, disabled)
                equals[i - 1] = not equals[i - 1]
                return order, equals, disabled
            end)
        end)
        tieBtn:SetScript("OnEnter", function(b)
            local isEq = row._isTiedWithAbove
            show_tooltip(b, "ANCHOR_RIGHT", "tie priority with above", {
                { isEq and "currently equal (=) with row above." or "currently lower (>) than row above.", 1, 1, 1 },
                { "click to toggle = / >.", 0.7, 0.7, 0.7 },
            })
        end)
        tieBtn:SetScript("OnLeave", function() hide_tooltip() end)
        row.tieBtn = tieBtn

        local upBtn = common.create_flat_button(row, "^", 20, 22)
        upBtn:SetPoint("LEFT", tieBtn, "RIGHT", 4, 0)
        upBtn:SetScript("OnClick", function()
            if i <= 1 then return end
            mutateRank(function(order, equals, disabled)
                local o, eq = sfui.gear.stat_editor.MoveArrayItem(order, equals, i, i - 1)
                return o, eq, disabled
            end)
        end)
        row.upBtn = upBtn

        local downBtn = common.create_flat_button(row, "v", 20, 22)
        downBtn:SetPoint("LEFT", upBtn, "RIGHT", 2, 0)
        downBtn:SetScript("OnClick", function()
            mutateRank(function(order, equals, disabled, num)
                if i >= num then return nil end
                local o, eq = sfui.gear.stat_editor.MoveArrayItem(order, equals, i, i + 1)
                return o, eq, disabled
            end)
        end)
        row.downBtn = downBtn

        local muteBtn = common.create_flat_button(row, "on", 30, 22)
        muteBtn:SetPoint("LEFT", downBtn, "RIGHT", 4, 0)
        muteBtn:SetScript("OnClick", function()
            local tok = row._tok
            if not tok then return end
            mutateRank(function(order, equals, disabled, num)
                local nowOff = not disabled[tok]
                disabled[tok] = nowOff and true or nil
                if nowOff and i < num then
                    -- Move muted stat toward bottom so active stats remain grouped up top
                    local o, eq = sfui.gear.stat_editor.MoveArrayItem(order, equals, i, num)
                    return o, eq, disabled
                end
                return order, equals, disabled
            end)
        end)
        muteBtn:SetScript("OnEnter", function(b)
            show_tooltip(b, "ANCHOR_RIGHT", "mute stat", {
                { "toggle whether this stat contributes to gear scoring.", 0.85, 0.85, 0.85, true },
            })
        end)
        muteBtn:SetScript("OnLeave", function() hide_tooltip() end)
        row.muteBtn = muteBtn

        f.rankRows[i] = row
    end

    -- ── Weights Mode Rows (pool of 10) ──────────────────────────────────────
    f.weightRows = {}

    local function setStatWeight(pk, val, immediateEquip)
        local id, db, _, role, pool = getSpecContext()
        if not id or not db or not pk then return end
        db.pawn_weights = db.pawn_weights or {}
        local clean = math.max(0, tonumber(val) or 0)
        db.pawn_weights[pk] = clean
        db.pawn_string = sfui.gear.stat_editor.FormatPawnString(role or "custom", db.pawn_weights, pool)
        if f.pawnBox and not f.pawnBox:HasFocus() then
            f.pawnBox:SetText(db.pawn_string or "")
        end
        commitStatChange(id, immediateEquip ~= false)
    end

    for i = 1, MAX_ROWS do
        local wrow = CreateFrame("Frame", nil, content)
        wrow:SetPoint("TOPLEFT", content, "TOPLEFT", 10, LIST_TOP_Y - ((i - 1) * ROW_STEP_Y))
        wrow:SetSize(308, 23)

        local nameLbl = wrow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        nameLbl:SetPoint("LEFT", wrow, "LEFT", 0, 0)
        nameLbl:SetWidth(94)
        nameLbl:SetJustifyH("LEFT")
        if nameLbl.SetWordWrap then nameLbl:SetWordWrap(false) end
        wrow.nameLbl = nameLbl

        local slider = CreateFrame("Slider", nil, wrow, "BackdropTemplate")
        slider:SetPoint("LEFT", nameLbl, "RIGHT", 4, 0)
        slider:SetSize(130, 14)
        styleSliderControl(slider)
        wrow.slider = slider

        local numBox = CreateFrame("EditBox", nil, wrow, "BackdropTemplate")
        numBox:SetSize(44, 20)
        numBox:SetPoint("LEFT", slider, "RIGHT", 6, 0)
        numBox:SetAutoFocus(false)
        numBox:SetMaxLetters(6)
        numBox:SetFontObject("GameFontHighlightSmall")
        numBox:SetJustifyH("CENTER")
        if sfui.theme and sfui.theme.ApplyInputStyle then
            sfui.theme.ApplyInputStyle(numBox)
        end
        wrow.numBox = numBox

        local zeroBtn = common.create_flat_button(wrow, "0", 22, 20)
        zeroBtn:SetPoint("LEFT", numBox, "RIGHT", 4, 0)
        wrow.zeroBtn = zeroBtn

        slider:SetScript("OnValueChanged", function(s, val)
            if wrow._updating or not wrow._pawnKey then return end
            local rounded = roundStep(val, WEIGHT_STEP)
            if not numBox:HasFocus() then
                numBox:SetText(formatWeightShort(rounded))
            end
            f._draggingWeight = true
            setStatWeight(wrow._pawnKey, rounded, true)
            f._draggingWeight = false
        end)
        slider:SetScript("OnMouseUp", function()
            if wrow._pawnKey then
                f._draggingWeight = false
                commitStatChange(currentSpecID, true)
                f:Refresh()
            end
        end)

        numBox:SetScript("OnEscapePressed", function(eb)
            eb:ClearFocus()
            f:Refresh()
        end)
        local function commitNumBox(eb)
            local v = tonumber(eb:GetText())
            if v ~= nil and wrow._pawnKey then
                v = math.max(0, v)
                wrow._updating = true
                local maxV = wrow._maxVal or STAT_SLIDER_MAX
                slider:SetValue(math.min(maxV, v))
                wrow._updating = false
                eb:SetText(formatWeightShort(v))
                setStatWeight(wrow._pawnKey, v, true)
            else
                f:Refresh()
            end
        end
        numBox:SetScript("OnEnterPressed", function(eb)
            eb:ClearFocus()
            commitNumBox(eb)
        end)
        numBox:SetScript("OnEditFocusLost", function(eb)
            commitNumBox(eb)
        end)

        zeroBtn:SetScript("OnClick", function()
            if not wrow._pawnKey then return end
            wrow._updating = true
            slider:SetValue(0)
            numBox:SetText("0")
            wrow._updating = false
            setStatWeight(wrow._pawnKey, 0, true)
        end)

        wrow:Hide()
        f.weightRows[i] = wrow
    end

    -- ── Pawn Import/Export Bar (Weights Mode Only) ──────────────────────────
    local pawnRow = CreateFrame("Frame", nil, content)
    pawnRow:SetSize(308, 22)

    local pawnBox = CreateFrame("EditBox", nil, pawnRow, "BackdropTemplate")
    pawnBox:SetSize(202, 20)
    pawnBox:SetPoint("LEFT", pawnRow, "LEFT", 0, 0)
    pawnBox:SetAutoFocus(false)
    pawnBox:SetMaxLetters(0)
    pawnBox:SetFontObject("GameFontHighlightSmall")
    pawnBox:SetTextInsets(6, 6, 0, 0)
    if sfui.theme and sfui.theme.ApplyInputStyle then
        sfui.theme.ApplyInputStyle(pawnBox)
    end
    pawnBox:SetScript("OnEscapePressed", function(eb) eb:ClearFocus() end)
    pawnBox:SetScript("OnEnter", function(b)
        show_tooltip(b, "ANCHOR_TOP", "pawn / weight string", {
            { "paste a pawn string or key=val list (e.g. SpellPower=4, Stamina=2) and click import.", 0.85, 0.85, 0.85, true },
        })
    end)
    pawnBox:SetScript("OnLeave", function() hide_tooltip() end)
    f.pawnBox = pawnBox

    local importBtn = common.create_flat_button(pawnRow, "import", 48, 20)
    importBtn:SetPoint("LEFT", pawnBox, "RIGHT", 4, 0)

    local exportBtn = common.create_flat_button(pawnRow, "export", 48, 20)
    exportBtn:SetPoint("LEFT", importBtn, "RIGHT", 4, 0)

    local function runPawnImport()
        local id, db, _, _, pool = getSpecContext()
        if not id or not db then return end
        local raw = pawnBox:GetText() or ""
        local parsed = sfui.gear.stat_editor.ParsePawnString(raw)
        if not parsed then
            common.print("|cffff4444invalid weight string:|r expected key=value pairs")
            return
        end
        -- Ensure all active role stats exist as explicit 0 if omitted cleanly? No, preserve omitted=0 automatically.
        db.pawn_weights = parsed
        db.pawn_string = raw:match("^%s*(.-)%s*$")
        local order, equals, disabled = sfui.gear.stat_editor.BuildRankFromWeights(parsed, pool)
        db.stat_order = order
        db.stat_equals = equals
        db.stat_disabled = next(disabled) and disabled or nil
        pawnBox:ClearFocus()
        commitStatChange(id, false)
        f:Refresh()
        common.print("imported custom stat weights")
    end

    pawnBox:SetScript("OnEnterPressed", runPawnImport)
    importBtn:SetScript("OnClick", runPawnImport)
    exportBtn:SetScript("OnClick", function()
        local id, db, isTank, role, pool = getSpecContext()
        if not id or not db then return end
        local weights = db.pawn_weights
        if not (type(weights) == "table" and next(weights)) then
            local order, equals, disabled = normalizeRankState(id, db, pool, isTank)
            weights = sfui.gear.stat_editor.BuildWeightsFromRank(order, equals, disabled, pool)
        end
        local str = sfui.gear.stat_editor.FormatPawnString(role or "sfui", weights, pool)
        pawnBox:SetText(str)
        pawnBox:SetFocus()
        if pawnBox.HighlightText then pawnBox:HighlightText() end
    end)

    f.pawnRow = pawnRow

    -- ── Live Bag Swap Preview Footer ────────────────────────────────────────
    local footerDiv = createHorizontalRule(content, -340)
    f.footerDiv = footerDiv

    local previewBtn = CreateFrame("Button", nil, content)
    previewBtn:SetSize(244, 24)
    previewBtn:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 10, 8)
    local pvText = previewBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pvText:SetAllPoints(previewBtn)
    pvText:SetJustifyH("LEFT")
    if pvText.SetWordWrap then pvText:SetWordWrap(false) end
    f.previewText = pvText

    previewBtn:SetScript("OnEnter", function(b)
        if #previewLines == 0 then
            show_tooltip(b, "ANCHOR_TOP", "live bag preview", {
                { "currently equipped gear already scores highest for this setup.", 0.6, 0.9, 0.6, true },
            })
        else
            show_tooltip(b, "ANCHOR_TOP", "pending bag swaps", previewLines)
        end
    end)
    previewBtn:SetScript("OnLeave", function() hide_tooltip() end)

    local applyBtn = common.create_flat_button(content, "apply", 56, 22)
    applyBtn:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -10, 9)
    applyBtn:SetScript("OnClick", function()
        if InCombatLockdown and InCombatLockdown() then
            common.print("|cffff6644cannot swap gear in combat|r")
            return
        end
        if sfui.highest and sfui.highest.EquipHighestILvl then
            local isPvP = sfui.gear.isCurrentlyPvP and sfui.gear.isCurrentlyPvP() or false
            sfui.highest.ClearValidationCache()
            sfui.highest.ClearCache()
            sfui.highest.EquipHighestILvl(isPvP)
            schedulePreviewUpdate(0.25)
        end
    end)
    f.applyBtn = applyBtn

    function f:UpdatePreview()
        for i = 1, #previewLines do previewLines[i] = nil end
        if not (sfui.highest and sfui.highest.GetBestItems) then
            pvText:SetText("|cff888888preview unavailable|r")
            applyBtn:SetAlpha(0.45)
            return
        end
        local isPvP = sfui.gear.isCurrentlyPvP and sfui.gear.isCurrentlyPvP() or false
        local finalPick = sfui.highest.GetBestItems(isPvP)
        if type(finalPick) ~= "table" then
            pvText:SetText("|cff888888no active gear scan|r")
            applyBtn:SetAlpha(0.45)
            return
        end

        local getItemInstant = common.get_item_instant_info
        local slotLabels = {}
        for _, slotID in ipairs(PREVIEW_SLOTS) do
            local pick = finalPick[slotID]
            if pick and pick.link and not pick.isEquipped then
                local curLink = GetInventoryItemLink and GetInventoryItemLink("player", slotID)
                local curID = curLink and getItemInstant and getItemInstant(curLink)
                local pickID = pick.id or (getItemInstant and getItemInstant(pick.link))
                if (not curLink) or (pick.source == "bag") or (curID and pickID and curID ~= pickID) then
                    local slotName = SLOT_DISPLAY_NAMES[slotID] or ("slot " .. tostring(slotID))
                    slotLabels[#slotLabels + 1] = slotName
                    local oldTxt = (curLink and tostring(curLink):lower()) or "|cff888888empty|r"
                    local newTxt = tostring(pick.link):lower()
                    previewLines[#previewLines + 1] = { slotName .. ": " .. oldTxt .. " -> " .. newTxt, 0.9, 0.9, 0.9, true }
                end
            end
        end

        if #slotLabels == 0 then
            pvText:SetText("|cff66ff66gear already optimal|r")
            applyBtn:SetAlpha(0.45)
            if sfui.theme and sfui.theme.SetButtonSelected then
                sfui.theme.SetButtonSelected(applyBtn, false)
            end
        else
            local summaryList = table.concat(slotLabels, ", ")
            if #summaryList > 26 then
                summaryList = summaryList:sub(1, 24) .. ".."
            end
            pvText:SetText(string.format("|cffffd24dwould swap %d:|r |cffdddddd%s|r", #slotLabels, summaryList))
            applyBtn:SetAlpha(1.0)
            if sfui.theme and sfui.theme.SetButtonSelected then
                sfui.theme.SetButtonSelected(applyBtn, true)
            end
        end
    end

    function f:Refresh()
        if f._draggingWeight then return end
        local id, db, isTank, role, pool, classID, isWeightsMode = getSpecContext()
        if not id or not db then return end
        currentSpecID = id

        local classDisplay = (_G.UnitClass and _G.UnitClass("player")) or "character"
        roleTitle:SetText(string.format("%s - %s", tostring(classDisplay):lower(), tostring(role):lower()))

        if sfui.theme and sfui.theme.SetButtonSelected then
            sfui.theme.SetButtonSelected(rankModeBtn, not isWeightsMode)
            sfui.theme.SetButtonSelected(weightsModeBtn, isWeightsMode)
        end

        -- Presets (auto-wrap across up to 2 rows)
        local presets = getPresetsForRole(tonumber(id) or 0, classID, role)
        local MAX_ROW_RIGHT = 318
        local curX = 10
        local curY = -32
        local numPresetRows = 1
        local shownPresets = math.min(MAX_PRESET_CHIPS, #presets)
        for pIdx = 1, MAX_PRESET_CHIPS do
            local pb = f.presetBtns[pIdx]
            local preset = (pIdx <= shownPresets) and presets[pIdx] or nil
            if preset then
                local w = math.max(54, math.min(104, (#preset.label * 6) + 18))
                if curX > 10 and (curX + w) > MAX_ROW_RIGHT then
                    curX = 10
                    curY = curY - 23
                    numPresetRows = numPresetRows + 1
                end
                pb:SetSize(w, 19)
                pb:ClearAllPoints()
                pb:SetPoint("TOPLEFT", content, "TOPLEFT", curX, curY)
                pb:SetText(preset.label)
                pb._preset = preset
                pb._isDefault = false
                pb:Show()
                curX = curX + w + 4
            else
                pb._preset = nil
                pb:Hide()
            end
        end
        local defBtn = f.presetBtns[MAX_PRESET_CHIPS + 1]
        local defW = 54
        if curX > 10 and (curX + defW) > MAX_ROW_RIGHT then
            curX = 10
            curY = curY - 23
            numPresetRows = numPresetRows + 1
        end
        defBtn:SetSize(defW, 19)
        defBtn:ClearAllPoints()
        defBtn:SetPoint("TOPLEFT", content, "TOPLEFT", curX, curY)
        defBtn:SetText("default")
        defBtn._preset = nil
        defBtn._isDefault = true
        defBtn:Show()

        local dividerY = -32 - (numPresetRows * 23) - 1
        local activeListTopY = dividerY - 6
        f.topDivider:ClearAllPoints()
        f.topDivider:SetPoint("TOPLEFT", content, "TOPLEFT", 10, dividerY)
        f.topDivider:SetPoint("TOPRIGHT", content, "TOPRIGHT", -10, dividerY)

        for i = 1, MAX_ROWS do
            local ry = activeListTopY - ((i - 1) * ROW_STEP_Y)
            f.rankRows[i]:ClearAllPoints()
            f.rankRows[i]:SetPoint("TOPLEFT", content, "TOPLEFT", 10, ry)
            f.weightRows[i]:ClearAllPoints()
            f.weightRows[i]:SetPoint("TOPLEFT", content, "TOPLEFT", 10, ry)
        end

        local numStats = math.min(MAX_ROWS, #pool)
        f._activeRowCount = numStats

        if isWeightsMode then
            for i = 1, MAX_ROWS do f.rankRows[i]:Hide() end

            local sorted = getSortedWeightEntries(db, pool)
            for i = 1, MAX_ROWS do
                local wrow = f.weightRows[i]
                local entry = (i <= numStats) and sorted[i] or nil
                if entry then
                    wrow._updating = true
                    wrow._pawnKey = entry.pk
                    local maxV = (entry.tok == "Arm") and ARMOR_SLIDER_MAX or STAT_SLIDER_MAX
                    wrow._maxVal = maxV
                    local hex = getStatHex(entry.tok)
                    wrow.nameLbl:SetText("|cff" .. hex .. getStatFullName(entry.tok) .. "|r")
                    wrow.slider:SetMinMaxValues(0, maxV)
                    wrow.slider:SetValueStep(WEIGHT_STEP)
                    wrow.slider:SetValue(math.min(maxV, math.max(0, entry.w)))
                    if not wrow.numBox:HasFocus() then
                        wrow.numBox:SetText(formatWeightShort(entry.w))
                    end
                    wrow._updating = false
                    wrow:Show()
                else
                    wrow._pawnKey = nil
                    wrow:Hide()
                end
            end

            pawnRow:ClearAllPoints()
            pawnRow:SetPoint("TOPLEFT", content, "TOPLEFT", 10, activeListTopY - (numStats * ROW_STEP_Y) - 4)
            if not pawnBox:HasFocus() then
                pawnBox:SetText(db.pawn_string or sfui.gear.stat_editor.FormatPawnString(role or "custom", db.pawn_weights, pool))
            end
            pawnRow:Show()
        else
            for i = 1, MAX_ROWS do f.weightRows[i]:Hide() end
            pawnRow:Hide()

            local order, equals, disabled = normalizeRankState(id, db, pool, isTank)
            local activeRank = 0
            for i = 1, MAX_ROWS do
                local row = f.rankRows[i]
                local tok = (i <= #order) and order[i] or nil
                if tok then
                    row._tok = tok
                    local isMuted = (disabled[tok] == true)
                    local prevTok = (i > 1) and order[i - 1]
                    local prevMuted = prevTok and (disabled[prevTok] == true)
                    local tiedAbove = (i > 1) and (not isMuted) and (not prevMuted) and (equals[i - 1] == true)
                    row._isTiedWithAbove = tiedAbove

                    if isMuted then
                        row.rankLbl:SetText("|cff666666--|r")
                    else
                        if not tiedAbove then activeRank = activeRank + 1 end
                        row.rankLbl:SetText(tiedAbove and "|cffffd24d=|r" or ("|cffcccccc#" .. activeRank .. "|r"))
                    end

                    local c = (sfui.gear.statBgColors and sfui.gear.statBgColors[tok]) or { 0.25, 0.25, 0.25 }
                    row.pill:SetText(isMuted and ("|cff777777:: " .. getStatFullName(tok) .. "|r") or (":: " .. getStatFullName(tok)))
                    row.pill:SetBackdropColor(c[1] * (isMuted and 0.18 or 0.45), c[2] * (isMuted and 0.18 or 0.45), c[3] * (isMuted and 0.18 or 0.45), 0.90)
                    row.pill:SetBackdropBorderColor(c[1] * 0.8, c[2] * 0.8, c[3] * 0.8, isMuted and 0.35 or 0.9)

                    if i == 1 then
                        row.tieBtn:Hide()
                    else
                        row.tieBtn:Show()
                        row.tieBtn:SetText(tiedAbove and "|cffffd24d=|r" or "|cff888888>|r")
                    end
                    row.upBtn:SetAlpha(i > 1 and 1.0 or 0.35)
                    row.downBtn:SetAlpha(i < numStats and 1.0 or 0.35)
                    row.muteBtn:SetText(isMuted and "|cff888888off|r" or "|cff66ff66on|r")
                    row:Show()
                else
                    row._tok = nil
                    row:Hide()
                end
            end
        end

        local listBottom = math.abs(activeListTopY) + (numStats * ROW_STEP_Y) + (isWeightsMode and 32 or 4)
        local contentHeight = listBottom + 40
        f:SetHeight(contentHeight + 42)
        footerDiv:ClearAllPoints()
        footerDiv:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 10, 36)
        footerDiv:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -10, 36)

        f:UpdatePreview()
    end

    if SfuiGearManagerFrame and SfuiGearManagerFrame.HookScript then
        SfuiGearManagerFrame:HookScript("OnHide", function()
            if editorFrame and editorFrame:IsShown() then
                editorFrame:Hide()
            end
        end)
    end

    editorFrame = f
    return f
end

function sfui.gear.ToggleStatEditor(specID)
    if sfui.isRetail then return end
    local frame = createStatEditorFrame()
    local targetSpec = specID or currentSpecID or (SfuiGearManagerFrame and SfuiGearManagerFrame.activeSpecID)
        or (common.get_current_spec_id and common.get_current_spec_id())
    if frame:IsShown() and (not targetSpec or targetSpec == currentSpecID) then
        frame:Hide()
        if sfui.gear.UpdateStatUI then sfui.gear.UpdateStatUI() end
        return
    end
    currentSpecID = targetSpec
    anchorEditorToGearFrame()
    frame:Show()
    frame:Refresh()
    if sfui.gear.UpdateStatUI then sfui.gear.UpdateStatUI() end
end

function sfui.gear.RefreshStatEditor()
    if editorFrame and editorFrame:IsShown() then
        editorFrame:Refresh()
    end
end
