local addonName, addon = ...
sfui = sfui or {}
sfui.gear = sfui.gear or {}

local cfg = sfui.config
local common = sfui.common
local _G = _G
local CreateFrame = _G.CreateFrame
local C_EquipmentSet = _G.C_EquipmentSet
local GetInstanceInfo = _G.GetInstanceInfo
local UIParent = _G.UIParent
local ipairs = _G.ipairs
local pairs = _G.pairs
local type = _G.type
local table = _G.table
local string = _G.string
local setmetatable = _G.setmetatable
local tonumber = _G.tonumber
local tostring = _G.tostring
local select = _G.select
local next = _G.next
local wipe = (sfui.common and sfui.common.wipe) or _G.wipe
local GetInventoryItemLink = sfui.common.get_inventory_item_link
local GetItemInfoInstant = sfui.common.get_item_instant_info
local GetItemInfo = sfui.common.get_item_info
local IsShiftKeyDown = _G.IsShiftKeyDown

local show_tooltip = sfui.gear.show_tooltip -- defined in engine.lua
local set_square_icon_coords = sfui.widgets.set_square_icon_coords

local function show_item_tooltip(owner, itemID, anchor, extraLines)
    local tip = sfui.common.get_tooltip()
    if not tip or not owner or not itemID then return end
    tip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    tip:SetItemByID(itemID)
    if extraLines then
        for _, el in ipairs(extraLines) do
            if type(el) == "table" then
                local txt = el[1] and tostring(el[1]):lower() or ""
                tip:AddLine(txt, el[2], el[3], el[4])
            else
                tip:AddLine(tostring(el):lower())
            end
        end
    end
    tip:Show()
end

local hide_tooltip = sfui.common.hide_tooltip

local function HasQuickDock()
    return (not sfui.isRetail) and (sfui.gear.HasQuickDock == true)
end

local function GetHeaderHeight()
    if sfui.gear.GetHeaderHeight then
        return sfui.gear.GetHeaderHeight()
    end
    return (not sfui.isRetail) and 34 or 56
end

local function GetHeaderWidth()
    if sfui.gear.GetHeaderWidth then
        return sfui.gear.GetHeaderWidth()
    end
    return 280
end

local function GetCollapsedHeight()
    if sfui.gear.GetCollapsedHeight then
        return sfui.gear.GetCollapsedHeight()
    end
    return GetHeaderHeight()
end

local function GetContentTopOffset()
    if sfui.gear.GetContentTopOffset then
        return sfui.gear.GetContentTopOffset()
    end
    return GetHeaderHeight()
end

local function GetCardHeight()
    if sfui.gear.GetCardHeight then
        return sfui.gear.GetCardHeight()
    end
    return (not sfui.isRetail) and 168 or 140
end

local function GetStatRowY()
    if sfui.gear.GetStatRowY then
        return sfui.gear.GetStatRowY()
    end
    return -112
end

local function GetLockBaseY()
    if sfui.gear.GetLockBaseY then
        return sfui.gear.GetLockBaseY()
    end
    return -32
end

local function GetDropdownWidth()
    if sfui.gear.GetDropdownWidth then
        return sfui.gear.GetDropdownWidth()
    end
    return 96
end

-- -------------------------------------------------------------------------
-- STAT DEFINITIONS & COLOR CODING
-- -------------------------------------------------------------------------
local pawnScratchList = {
    { stat = "", weight = 0 }, { stat = "", weight = 0 },
    { stat = "", weight = 0 }, { stat = "", weight = 0 },
    { stat = "", weight = 0 }, { stat = "", weight = 0 },
    { stat = "", weight = 0 }, { stat = "", weight = 0 },
    { stat = "", weight = 0 }, { stat = "", weight = 0 },
    { stat = "", weight = 0 }, { stat = "", weight = 0 },
    { stat = "", weight = 0 }, { stat = "", weight = 0 },
    { stat = "", weight = 0 }, { stat = "", weight = 0 },
}
local function pawnSortDesc(a, b) return a.weight > b.weight end

local DEFENSIVE_STATS     = {
    Def = true,
    Defense = true,
    Dodge = true,
    Parry = true,
    Block = true,
    BlockVal = true,
    BlockValue = true,
    blockval = true,
    Arm = true,
    Armor = true,
}
sfui.gear.DEFENSIVE_STATS = DEFENSIVE_STATS

local statAbbrv           = {
    -- Retail
    Haste = "h",
    Mastery = "m",
    Versatility = "v",
    Crit = "c",
    H = "h",
    M = "m",
    V = "v",
    C = "c",
    haste = "h",
    mastery = "m",
    versatility = "v",
    crit = "c",
    h = "h",
    m = "m",
    v = "v",
    c = "c",
    -- Classic Primary / Power
    SP = "sp",
    SpellPower = "sp",
    SpellDamage = "sp",
    sp = "sp",
    Heal = "heal",
    Healing = "heal",
    heal = "heal",
    Hit = "hit",
    hit = "hit",
    AP = "ap",
    AttackPower = "ap",
    ap = "ap",
    RAP = "rap",
    RangedAP = "rap",
    rap = "rap",
    MP5 = "mp5",
    ManaRegen = "mp5",
    mp5 = "mp5",
    Str = "str",
    Strength = "str",
    str = "str",
    Agi = "agi",
    Agility = "agi",
    agi = "agi",
    Int = "int",
    Intellect = "int",
    int = "int",
    Spi = "spi",
    Spirit = "spi",
    spi = "spi",
    Stam = "stam",
    Stamina = "stam",
    stam = "stam",
    -- Classic Defensive (Tank only)
    Def = "def",
    Defense = "def",
    def = "def",
    Dodge = "dodge",
    dodge = "dodge",
    Parry = "parry",
    parry = "parry",
    Block = "block",
    block = "block",
    BlockVal = "bv",
    BlockValue = "bv",
    blockval = "bv",
    Arm = "arm",
    Armor = "arm",
    arm = "arm",
    -- Camelot Secondary Stats
    ArP = "arp",
    ArmorPenetration = "arp",
    arp = "arp",
    Exp = "exp",
    Expertise = "exp",
    exp = "exp",
}
sfui.gear.statAbbrv       = statAbbrv

local statFullName        = {
    H = "haste",
    Haste = "haste",
    h = "haste",
    haste = "haste",
    M = "mastery",
    Mastery = "mastery",
    m = "mastery",
    mastery = "mastery",
    V = "versatility",
    Versatility = "versatility",
    v = "versatility",
    versatility = "versatility",
    C = "crit",
    Crit = "crit",
    c = "crit",
    crit = "crit",
    SP = "spell power",
    SpellPower = "spell power",
    SpellDamage = "spell power",
    sp = "spell power",
    Heal = "healing",
    Healing = "healing",
    heal = "healing",
    Hit = "hit chance",
    hit = "hit chance",
    AP = "attack power",
    AttackPower = "attack power",
    ap = "attack power",
    RAP = "ranged attack power",
    RangedAP = "ranged attack power",
    rap = "ranged attack power",
    MP5 = "mana per 5 sec",
    ManaRegen = "mana per 5 sec",
    mp5 = "mana per 5 sec",
    Str = "strength",
    Strength = "strength",
    str = "strength",
    Agi = "agility",
    Agility = "agility",
    agi = "agility",
    Int = "intellect",
    Intellect = "intellect",
    int = "intellect",
    Spi = "spirit",
    Spirit = "spirit",
    spi = "spirit",
    Stam = "stamina",
    Stamina = "stamina",
    stam = "stamina",
    Def = "defense",
    Defense = "defense",
    def = "defense",
    Dodge = "dodge",
    dodge = "dodge",
    Parry = "parry",
    parry = "parry",
    Block = "block",
    block = "block",
    BlockVal = "block value",
    BlockValue = "block value",
    blockval = "block value",
    Arm = "armor",
    Armor = "armor",
    arm = "armor",
    -- Camelot Secondary Stats
    ArP = "armor penetration",
    ArmorPenetration = "armor penetration",
    arp = "armor penetration",
    Exp = "expertise",
    Expertise = "expertise",
    exp = "expertise",
}
sfui.gear.statFullName    = statFullName

local STAT_COLORS         = (sfui.config and sfui.config.stat_colors) or {
    haste       = { 0.2, 0.85, 0.3, 1.0 },
    crit        = { 1.0, 0.45, 0.1, 1.0 },
    mastery     = { 0.75, 0.4, 1.0, 1.0 },
    versatility = { 0.2, 0.65, 1.0, 1.0 },
    -- Classic additions
    spellpower  = { 0.3, 0.75, 1.0, 1.0 },
    healing     = { 0.2, 0.95, 0.5, 1.0 },
    hit         = { 1.0, 0.85, 0.2, 1.0 },
    ap          = { 0.95, 0.3, 0.2, 1.0 },
    rap         = { 0.4, 0.85, 0.3, 1.0 },
    mp5         = { 0.3, 0.55, 0.95, 1.0 },
    strength    = { 0.85, 0.45, 0.25, 1.0 },
    agility     = { 0.3, 0.85, 0.45, 1.0 },
    intellect   = { 0.35, 0.65, 0.95, 1.0 },
    spirit      = { 0.8, 0.8, 0.95, 1.0 },
    stamina     = { 0.75, 0.65, 0.35, 1.0 },
    defense     = { 0.6, 0.65, 0.75, 1.0 },
    dodge       = { 0.35, 0.75, 0.8, 1.0 },
    parry       = { 0.75, 0.55, 0.35, 1.0 },
    block       = { 0.85, 0.75, 0.3, 1.0 },
    blockval    = { 0.75, 0.8, 0.4, 1.0 },
    armor       = { 0.55, 0.55, 0.55, 1.0 },
    arp         = { 0.85, 0.25, 0.45, 1.0 },
    exp         = { 0.95, 0.65, 0.2, 1.0 },
}

local statKeyMap          = {
    Haste = "haste",
    H = "haste",
    Crit = "crit",
    C = "crit",
    Mastery = "mastery",
    M = "mastery",
    Versatility = "versatility",
    V = "versatility",
    SP = "spellpower",
    SpellPower = "spellpower",
    SpellDamage = "spellpower",
    Heal = "healing",
    Healing = "healing",
    Hit = "hit",
    AP = "ap",
    AttackPower = "ap",
    RAP = "rap",
    RangedAP = "rap",
    MP5 = "mp5",
    ManaRegen = "mp5",
    Str = "strength",
    Strength = "strength",
    Agi = "agility",
    Agility = "agility",
    Int = "intellect",
    Intellect = "intellect",
    Spi = "spirit",
    Spirit = "spirit",
    Stam = "stamina",
    Stamina = "stamina",
    Def = "defense",
    Defense = "defense",
    Dodge = "dodge",
    Parry = "parry",
    Block = "block",
    BlockVal = "blockval",
    BlockValue = "blockval",
    Arm = "armor",
    Armor = "armor",
    ArP = "arp",
    ArmorPenetration = "arp",
    Exp = "exp",
    Expertise = "exp",
}

local statBgColors        = setmetatable({
    none = { 0.12, 0.12, 0.12, 0.9 },
    None = { 0.12, 0.12, 0.12, 0.9 },
}, {
    __index = function(_, k)
        local colors = sfui.config and sfui.config.stat_colors or STAT_COLORS
        local statKey = statKeyMap[k]
        return statKey and colors[statKey]
    end,
})
sfui.gear.statBgColors    = statBgColors

-- Unified PvE / PvP lock colors (used for labels, buttons, tooltips)
local PVE_COLOR           = { 0.45, 0.65, 1.0 }
local PVP_COLOR           = { 1.0, 0.4, 0.4 }
local BOTH_COLOR          = { 0.72, 0.52, 1.0 }

sfui.gear.TANK_SPECS      = sfui.gear.TANK_SPECS or {}

local claimedItemIDs      = {}
local columnOccupied      = {}
local curOrderScratch     = {}

local function updateIconRow(icons, lockTbl, forPvP, specID)
    if not icons then return end

    wipe(claimedItemIDs)
    wipe(columnOccupied)

    for i = 1, #icons do
        icons[i]:Hide()
        icons[i].itemID = nil
    end

    if not lockTbl then return end

    local numSpecID = tonumber(specID or (icons and icons.specID)) or 0
    local isVanilla = not sfui.isRetail
        or (numSpecID >= 1482 and numSpecID <= 1491)
        or (sfui.gear.IsClassicSpec and sfui.gear.IsClassicSpec(numSpecID))
    local usesAmmo = sfui.api and sfui.api.UnitUsesAmmo and sfui.api.UnitUsesAmmo("player")
    local slotOrder
    if isVanilla then
        if usesAmmo then
            slotOrder = { 13, 14, 11, 12, 2, 16, 17, 18, 0 }
        else
            slotOrder = { 13, 14, 11, 12, 2, 16, 17, 18 }
        end
    else
        slotOrder = { 13, 14, 11, 12, 2, 16, 17 }
    end

    for colIdx, slotID in ipairs(slotOrder) do
        local link = GetInventoryItemLink("player", slotID)
        if link then
            local itemID = GetItemInfoInstant(link)
            if itemID and lockTbl[itemID] then
                local ico = icons[colIdx]
                if ico then
                    local nativeIcon = select(5, GetItemInfoInstant(link))
                    local tex = nativeIcon or sfui.items.get_item_icon(itemID)
                    ico.tex:SetTexture(tex)
                    ico.itemID = itemID
                    ico:Show()

                    claimedItemIDs[itemID] = true
                    columnOccupied[colIdx] = true
                end
            end
        end
    end

    local function getSlotCategory(slotID)
        if slotID == 13 or slotID == 14 then
            return "TRINKET"
        elseif slotID == 11 or slotID == 12 then
            return "FINGER"
        elseif slotID == 2 then
            return "NECK"
        elseif slotID == 16 then
            return "MAINHAND"
        elseif slotID == 17 then
            return "OFFHAND"
        elseif slotID == 18 then
            return "RANGED"
        elseif slotID == 0 then
            return "AMMO"
        end
        return "UNKNOWN"
    end

    local function matchesSlotCategory(equipLoc, category)
        if category == "TRINKET" then
            return equipLoc == "INVTYPE_TRINKET"
        elseif category == "FINGER" then
            return equipLoc == "INVTYPE_FINGER"
        elseif category == "NECK" then
            return equipLoc == "INVTYPE_NECK"
        elseif category == "MAINHAND" then
            return equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND"
                or equipLoc == "INVTYPE_2HWEAPON" or
                (not isVanilla and (equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT"))
        elseif category == "OFFHAND" then
            return equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND" or equipLoc == "INVTYPE_SHIELD" or
            equipLoc == "INVTYPE_HOLDABLE"
        elseif category == "RANGED" then
            return equipLoc == "INVTYPE_RANGED" or equipLoc == "INVTYPE_RANGEDRIGHT" or equipLoc == "INVTYPE_THROWN" or
            equipLoc == "INVTYPE_RELIC"
        elseif category == "AMMO" then
            return equipLoc == "INVTYPE_AMMO"
        end
        return false
    end

    for lockedID in pairs(lockTbl) do
        if not claimedItemIDs[lockedID] then
            local _, _, _, equipLoc, nativeIcon = GetItemInfoInstant(lockedID)
            if equipLoc then
                for colIdx, slotID in ipairs(slotOrder) do
                    if not columnOccupied[colIdx] then
                        local category = getSlotCategory(slotID)
                        if matchesSlotCategory(equipLoc, category) then
                            local ico = icons[colIdx]
                            if ico then
                                local tex = nativeIcon or sfui.items.get_item_icon(lockedID)
                                ico.tex:SetTexture(tex)
                                ico.itemID = lockedID
                                ico:Show()

                                claimedItemIDs[lockedID] = true
                                columnOccupied[colIdx] = true
                                break
                            end
                        end
                    end
                end
            end
        end
    end
end

local function resolveStatOrder(specID, db, pool, isTank)
    local numStats = #pool
    local weights = db and db.pawn_weights
    if weights and next(weights) then
        local m = 0
        for stat, w in pairs(weights) do
            m = m + 1
            local entry = pawnScratchList[m]
            if not entry then
                entry = { stat = "", weight = 0 }
                pawnScratchList[m] = entry
            end
            entry.stat = stat
            entry.weight = w
        end
        for i = m + 1, #pawnScratchList do
            pawnScratchList[i] = nil
        end
        table.sort(pawnScratchList, pawnSortDesc)
        wipe(curOrderScratch)
        for i = 1, numStats do
            curOrderScratch[i] = pawnScratchList[i] and pawnScratchList[i].stat or pool[i] or "none"
        end
        return curOrderScratch
    end

    local rawOrder = db and db.stat_order
    if sfui.gear.SanitizeStatOrder then
        return sfui.gear.SanitizeStatOrder(specID, rawOrder, pool, isTank)
    end
    wipe(curOrderScratch)
    for i = 1, numStats do
        curOrderScratch[i] = rawOrder and rawOrder[i] or pool[i] or "none"
    end
    return curOrderScratch
end
sfui.gear.GetResolvedStatOrder = resolveStatOrder

local function ensureStatRowButtons(card, ui, id, numStats)
    if not card or not ui then return end
    ui.statBtns = ui.statBtns or {}
    ui.statTgls = ui.statTgls or {}

    local statRowY = GetStatRowY()
    local startX = (numStats >= 10) and 46 or 48
    local statBtnW = (numStats >= 10) and 26 or 28
    local sepW = (numStats >= 10) and 12 or 14
    local gap = 2
    local needsLayout = (ui._lastStatCount ~= numStats) or (ui._lastStatRowY ~= statRowY)
    ui._lastStatRowY = statRowY

    local function getLiveContext()
        local ldb = (SfuiDB and SfuiDB.gear and SfuiDB.gear[id]) or {}
        local isTank = (sfui.gear.IsTankSpec and sfui.gear.IsTankSpec(id, ldb)) or false
        local role = (ldb and ldb.classic_role) or (sfui.gear.GetClassicRole and sfui.gear.GetClassicRole(id, ldb))
        local pool = (sfui.gear.GetStatPool and sfui.gear.GetStatPool(id, isTank, role)) or
        { "Crit", "Haste", "Mastery", "Versatility" }
        local liveNum = #pool
        local liveOrder = resolveStatOrder(id, ldb, pool, isTank)
        return liveNum, liveOrder
    end

    local curAnchor = nil
    for j = 1, numStats do
        local sBtn = ui.statBtns[j]
        if not sBtn then
            sBtn = common.create_flat_button(card, "", statBtnW, 20)
            sBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            local capturedIndex = j
            sBtn:SetScript("OnClick", function(_, button)
                local liveNum, liveOrder = getLiveContext()
                if capturedIndex > liveNum then return end
                SfuiDB.gear[id] = SfuiDB.gear[id] or {}
                local ldb = SfuiDB.gear[id]
                ldb.stat_order = {}
                for idx = 1, liveNum do
                    ldb.stat_order[idx] = liveOrder[idx]
                end
                local currentList = ldb.stat_order
                if button == "LeftButton" then
                    if capturedIndex > 1 then
                        local temp = currentList[capturedIndex]
                        currentList[capturedIndex] = currentList[capturedIndex - 1]
                        currentList[capturedIndex - 1] = temp
                    end
                elseif button == "RightButton" then
                    if capturedIndex < liveNum then
                        local temp = currentList[capturedIndex]
                        currentList[capturedIndex] = currentList[capturedIndex + 1]
                        currentList[capturedIndex + 1] = temp
                    end
                end
                ldb.pawn_weights = nil
                ldb.pawn_string = nil
                if not sfui.isRetail and sfui.gear.SyncActiveSpecToRoleConfig then
                    sfui.gear.SyncActiveSpecToRoleConfig(id)
                end
                if sfui.highest then
                    if sfui.highest.InvalidateOwnedBaselineCache then sfui.highest.InvalidateOwnedBaselineCache() end
                    if sfui.highest.InvalidateUpgradeEvalCache then sfui.highest.InvalidateUpgradeEvalCache() end
                end
                if sfui.upgrades and sfui.upgrades.MarkDirty then
                    sfui.upgrades.MarkDirty()
                end
                sfui.gear.UpdateStatUI()
                sfui.gear.Update()
            end)
            sBtn:SetScript("OnEnter", function(b)
                local _, liveOrder = getLiveContext()
                local curStat = liveOrder[capturedIndex]
                local full = statFullName[curStat] or curStat or "none"
                show_tooltip(b, "ANCHOR_TOP", full, {
                    { "left-click: move left (higher priority)",  0.8, 0.8, 0.8 },
                    { "right-click: move right (lower priority)", 0.8, 0.8, 0.8 },
                })
            end)
            sBtn:SetScript("OnLeave", function() hide_tooltip() end)
            ui.statBtns[j] = sBtn
            needsLayout = true
        end

        if needsLayout then
            sBtn:ClearAllPoints()
            sBtn:SetSize(statBtnW, 20)
            if j == 1 then
                sBtn:SetPoint("TOPLEFT", card, "TOPLEFT", startX, statRowY)
            else
                sBtn:SetPoint("LEFT", curAnchor, "RIGHT", gap, 0)
                sBtn:SetPoint("TOP", card, "TOP", 0, statRowY)
            end
        end
        sBtn:Show()
        curAnchor = sBtn

        if j < numStats then
            local tgl = ui.statTgls[j]
            if not tgl then
                tgl = common.create_flat_button(card, ">", sepW, 20)
                local fs = (tgl.text and tgl.text.SetTextColor and tgl.text) or
                (tgl.GetFontString and tgl:GetFontString())
                if fs and fs.SetTextColor then fs:SetTextColor(0.85, 0.85, 0.85) end
                tgl.idx = j
                tgl:SetScript("OnClick", function(b)
                    SfuiDB.gear[id] = SfuiDB.gear[id] or {}
                    local ldb = SfuiDB.gear[id]
                    local eq = ldb.stat_equals or {}
                    eq[b.idx] = not eq[b.idx]
                    ldb.stat_equals = eq
                    ldb.pawn_weights = nil
                    ldb.pawn_string = nil
                    if not sfui.isRetail and sfui.gear.SyncActiveSpecToRoleConfig then
                        sfui.gear.SyncActiveSpecToRoleConfig(id)
                    end
                    if sfui.highest then
                        if sfui.highest.InvalidateOwnedBaselineCache then sfui.highest.InvalidateOwnedBaselineCache() end
                        if sfui.highest.InvalidateUpgradeEvalCache then sfui.highest.InvalidateUpgradeEvalCache() end
                    end
                    if sfui.upgrades and sfui.upgrades.MarkDirty then
                        sfui.upgrades.MarkDirty()
                    end
                    sfui.gear.UpdateStatUI()
                    sfui.gear.Update()
                end)
                tgl:SetScript("OnEnter", function(b)
                    local ldb = SfuiDB.gear and SfuiDB.gear[id]
                    local eq = ldb and ldb.stat_equals or {}
                    local isEq = eq[b.idx]
                    show_tooltip(b, "ANCHOR_TOP", "priority operator", {
                        { isEq and "stats are equal in priority (=)" or "strict priority order (>)", 1,   1,   1 },
                        { "click to toggle between > and =",                                         0.7, 0.7, 0.7 },
                    })
                end)
                tgl:SetScript("OnLeave", function() hide_tooltip() end)
                ui.statTgls[j] = tgl
                needsLayout = true
            end

            if needsLayout then
                tgl:ClearAllPoints()
                tgl:SetSize(sepW, 20)
                tgl:SetPoint("LEFT", curAnchor, "RIGHT", gap, 0)
                tgl:SetPoint("TOP", card, "TOP", 0, statRowY)
            end
            tgl:Show()
            curAnchor = tgl
        end
    end

    for j = numStats + 1, #ui.statBtns do
        if ui.statBtns[j] then ui.statBtns[j]:Hide() end
    end
    for j = numStats, #ui.statTgls do
        if ui.statTgls[j] then ui.statTgls[j]:Hide() end
    end
    ui._lastStatCount = numStats
end

local function refreshStatRowUI(ui, specID, db)
    if not ui or not ui.card then return end
    local isTank = (sfui.gear.IsTankSpec and sfui.gear.IsTankSpec(specID, db)) or false
    local role = (db and db.classic_role) or (sfui.gear.GetClassicRole and sfui.gear.GetClassicRole(specID, db))
    local pool = (sfui.gear.GetStatPool and sfui.gear.GetStatPool(specID, isTank, role)) or
    { "Crit", "Haste", "Mastery", "Versatility" }
    local numStats = #pool
    local currentOrder = resolveStatOrder(specID, db, pool, isTank)
    local equals = (db and db.stat_equals) or {}

    if not sfui.isRetail and sfui.gear.RefreshClassicStatSummary then
        if ui.statBtns then
            for j = 1, #ui.statBtns do
                if ui.statBtns[j] then ui.statBtns[j]:Hide() end
            end
        end
        if ui.statTgls then
            for j = 1, #ui.statTgls do
                if ui.statTgls[j] then ui.statTgls[j]:Hide() end
            end
        end
        sfui.gear.RefreshClassicStatSummary(ui, specID, db, pool, currentOrder, equals)
        return
    end

    ensureStatRowButtons(ui.card, ui, specID, numStats)

    for j = 1, numStats do
        local sBtn = ui.statBtns[j]
        if sBtn then
            local s = currentOrder and currentOrder[j]
            if s then
                local abbr = statAbbrv[s] or s:sub(1, 4):lower()
                sBtn:SetText(abbr)
                local bgCol = statBgColors[s] or statBgColors.none
                sBtn:SetBackdropColor(bgCol[1], bgCol[2], bgCol[3], 0.85)
            end
        end
        if j < numStats and ui.statTgls and ui.statTgls[j] then
            ui.statTgls[j]:SetText(equals[j] and "=" or ">")
        end
    end
end

-- -------------------------------------------------------------------------
-- UPDATE STAT UI
-- -------------------------------------------------------------------------
function sfui.gear.UpdateStatUI()
    if not SfuiGearManagerFrame or not SfuiGearManagerFrame:IsShown() then return end
    SfuiDB = SfuiDB or {}
    SfuiDB.gear = SfuiDB.gear or {}

    if SfuiGearManagerFrame.EnsureFlavorLayout then
        SfuiGearManagerFrame:EnsureFlavorLayout()
    end

    if HasQuickDock() and sfui.gear.UpdateQuickDock then
        sfui.gear.UpdateQuickDock(SfuiGearManagerFrame)
    elseif SfuiGearManagerFrame.collapsed and sfui.gear.UpdateCollapsedRoleBar then
        sfui.gear.UpdateCollapsedRoleBar(SfuiGearManagerFrame)
    end

    local autoEnabled = (sfui.gear.isAutoEquipEnabled and sfui.gear.isAutoEquipEnabled()) or false
    if SfuiGearManagerFrame.autoToggle and SfuiGearManagerFrame.autoToggle.UpdateState then
        SfuiGearManagerFrame.autoToggle:UpdateState(autoEnabled)
    end
    if SfuiGearManagerFrame.enableChk and SfuiGearManagerFrame.enableChk.SetChecked then
        SfuiGearManagerFrame.enableChk:SetChecked(autoEnabled)
    end

    -- Header Status label: shows active gear mode
    if SfuiGearManagerFrame.statusLabel then
        local lbl = SfuiGearManagerFrame.statusLabel
        local activeResist = sfui.gear.GetActiveResistSchool and sfui.gear.GetActiveResistSchool()
        local isNaked = (sfui.gear.isNakedPaused and sfui.gear.isNakedPaused())
        if activeResist then
            local byKey = common.RESIST_SCHOOL_BY_KEY
            local def = byKey and byKey[activeResist]
            local val = nil
            if def and def.damageClass ~= nil and _G.UnitResistance then
                local _, _, effective = _G.UnitResistance("player", def.damageClass)
                if effective ~= nil and not (common.issecretvalue and common.issecretvalue(effective)) and type(effective) == "number" then
                    val = effective
                end
            end
            if val == nil and sfui.highest and sfui.highest.GetResistSummary then
                local summary = sfui.highest.GetResistSummary(activeResist)
                val = summary and summary.currentResist
            end
            if val ~= nil then
                lbl:SetText(string.format("%s resist: %d (locked)", activeResist, val))
            else
                lbl:SetText(activeResist .. " resist (locked)")
            end
            local c = (def and def.color) or { 1.0, 0.75, 0.3 }
            lbl:SetTextColor(c[1], c[2], c[3])
        elseif isNaked then
            lbl:SetText("naked (auto-equip paused)")
            lbl:SetTextColor(1.0, 0.65, 0.2)
        else
            local spec = common.get_current_spec_id()
            local db = spec and spec ~= 0 and SfuiDB.gear and SfuiDB.gear[spec]
            local _, instanceType = GetInstanceInfo()
            local isPvP = sfui.gear.isCurrentlyPvP and sfui.gear.isCurrentlyPvP()
            local targetSet = nil
            if db then
                if instanceType == "pvp" or instanceType == "arena" then
                    targetSet = db.pvp_set
                elseif instanceType == "party" or instanceType == "raid" or instanceType == "scenario" or instanceType == "delve" then
                    targetSet = db.pve_set
                elseif instanceType == "none" then
                    targetSet = isPvP and db.pvp_set or db.pve_set
                end
            end

            local text, r, g, b
            if targetSet and targetSet ~= "" and C_EquipmentSet and C_EquipmentSet.GetEquipmentSetID then
                local setID = C_EquipmentSet.GetEquipmentSetID(targetSet)
                local isEquipped = setID and select(4, C_EquipmentSet.GetEquipmentSetInfo(setID))
                local checkmark = isEquipped and " \xE2\x9C\x93" or ""
                text = (isPvP and "pvp" or "pve") .. ": " .. targetSet:lower() .. checkmark
                local baseColor = isPvP and PVP_COLOR or PVE_COLOR
                r, g, b = isEquipped and 0 or baseColor[1], isEquipped and 1 or baseColor[2],
                    isEquipped and 1 or baseColor[3]
            else
                text = isPvP and "pvp" or "pve"
                r, g, b = 0.55, 0.55, 0.55
            end

            lbl:SetText(text:lower())
            lbl:SetTextColor(r, g, b)
        end
    end

    -- Refresh UI for the active spec card
    local specID = SfuiGearManagerFrame.activeSpecID or common.get_current_spec_id()
    if specID and SfuiGearManagerFrame.specUIs and SfuiGearManagerFrame.specUIs[specID] then
        local ui = SfuiGearManagerFrame.specUIs[specID]
        local db = SfuiDB.gear[specID] or {}

        if ui.pveDrop and ui.pveDrop.SetSelectedValue then ui.pveDrop:SetSelectedValue(db.pve_set or "") end
        if ui.pvpDrop and ui.pvpDrop.SetSelectedValue then ui.pvpDrop:SetSelectedValue(db.pvp_set or "") end

        updateIconRow(ui.pveLockIcons, db.locked_items_pve, false, specID)
        updateIconRow(ui.pvpLockIcons, db.locked_items_pvp, true, specID)

        if ui.lockBtns then
            for _, entry in ipairs(ui.lockBtns) do
                local link = GetInventoryItemLink("player", entry.slotID)
                local iid = link and GetItemInfoInstant(link)
                local pveL = iid and db.locked_items_pve and db.locked_items_pve[iid]
                local pvpL = iid and db.locked_items_pvp and db.locked_items_pvp[iid]
                local btn = entry.btn

                if pveL and pvpL then
                    btn.lockColor = BOTH_COLOR
                    btn:SetBackdropBorderColor(BOTH_COLOR[1], BOTH_COLOR[2], BOTH_COLOR[3], 1.0)
                    btn:SetBackdropColor(BOTH_COLOR[1] * 0.28, BOTH_COLOR[2] * 0.28, BOTH_COLOR[3] * 0.28, 0.95)
                elseif pveL then
                    btn.lockColor = PVE_COLOR
                    btn:SetBackdropBorderColor(PVE_COLOR[1], PVE_COLOR[2], PVE_COLOR[3], 1.0)
                    btn:SetBackdropColor(PVE_COLOR[1] * 0.28, PVE_COLOR[2] * 0.28, PVE_COLOR[3] * 0.28, 0.95)
                elseif pvpL then
                    btn.lockColor = PVP_COLOR
                    btn:SetBackdropBorderColor(PVP_COLOR[1], PVP_COLOR[2], PVP_COLOR[3], 1.0)
                    btn:SetBackdropColor(PVP_COLOR[1] * 0.28, PVP_COLOR[2] * 0.28, PVP_COLOR[3] * 0.28, 0.95)
                else
                    btn.lockColor = nil
                    btn:SetBackdropBorderColor(0, 0, 0, 1)
                    btn:SetBackdropColor(0.08, 0.08, 0.08, 0.95)
                end
            end
        end

        -- Delegate platform-specific UI updates (Retail tier buttons / Classic role & naked buttons)
        if sfui.gear.UpdateFlavorUI then
            sfui.gear.UpdateFlavorUI(ui, specID, db)
        end

        -- Row 3: Stat priority buttons & operator buttons
        refreshStatRowUI(ui, specID, db)
    end

    if sfui.gear.RefreshStatEditor then
        sfui.gear.RefreshStatEditor()
    end
end

-- -------------------------------------------------------------------------
-- GEAR MANAGER MAIN WINDOW
-- -------------------------------------------------------------------------
local gearFrame = CreateFrame("Frame", "SfuiGearManagerFrame", UIParent, "BackdropTemplate")
sfui.gear.frame = gearFrame
gearFrame:SetPoint("CENTER")
gearFrame:SetMovable(true)
gearFrame:EnableMouse(true)
gearFrame:RegisterForDrag("LeftButton")
gearFrame:SetScript("OnDragStart", gearFrame.StartMoving)
gearFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local left = self:GetLeft()
    local top = self:GetTop()
    if left and top then
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
    local point, _, relativePoint, xOfs, yOfs = self:GetPoint()
    SfuiDB = SfuiDB or {}
    SfuiDB.gear_pos = {
        point = point,
        relativePoint = relativePoint,
        x = xOfs,
        y = yOfs
    }
end)

local HEADER_H = GetHeaderHeight()

sfui.theme.ApplyWindowStyle(gearFrame)
sfui.theme.RegisterWindow(gearFrame, function(frame, pal)
    if frame.headerBar then
        local hdrW = GetHeaderWidth()
        if hdrW then
            frame.headerBar.customWidth = hdrW
            frame.headerBar:SetWidth(hdrW)
        end
        sfui.theme.ApplyHeaderStyle(frame.headerBar, "gear manager")
    end
    if frame.collapsed and not HasQuickDock() then
        if frame.headerBar then frame.headerBar:Hide() end
        if frame.collapsedRoleBar then frame.collapsedRoleBar:Show() end
    end
    if frame.closeBtn then
        sfui.theme.ApplyCloseButtonStyle(frame.closeBtn)
    end
    if frame.upgradesBtn then
        frame.upgradesBtn:SetFrameLevel((frame.closeBtn and frame.closeBtn:GetFrameLevel()) or
        ((frame:GetFrameLevel() or 1) + 20))
    end
    if frame.quickDock then
        sfui.theme.ApplyContainerStyle(frame.quickDock)
    end
    if frame.content then
        sfui.theme.ApplyContainerStyle(frame.content)
    end
    if frame.specUIs then
        for _, ui in pairs(frame.specUIs) do
            if ui.card then
                sfui.theme.ApplyCardStyle(ui.card)
            end
        end
    end
    if sfui.gear.UpdateFlavorUI and frame.activeSpecID and frame.specUIs and frame.specUIs[frame.activeSpecID] then
        sfui.gear.UpdateFlavorUI(frame.specUIs[frame.activeSpecID], frame.activeSpecID,
            SfuiDB.gear and SfuiDB.gear[frame.activeSpecID])
    elseif HasQuickDock() and sfui.gear.UpdateQuickDock then
        sfui.gear.UpdateQuickDock(frame)
    end
    sfui.gear.UpdateStatUI()
end)
gearFrame:Hide()
gearFrame:SetFrameStrata("DIALOG")

-- Header Bar
sfui.theme.CreateWindowHeader(gearFrame, "gear manager", GetHeaderWidth())

-- Close & Collapse Buttons
local closeBtn = common.create_close_button(gearFrame, function() gearFrame:Hide() end, 22)
closeBtn:ClearAllPoints()
closeBtn:SetPoint("TOPRIGHT", gearFrame, "TOPRIGHT", -4, -4)
closeBtn:SetFrameLevel(gearFrame.headerBar:GetFrameLevel() + 5)
gearFrame.closeBtn = closeBtn

local collapseBtn = common.create_flat_button(gearFrame, "-", 18, 18)
collapseBtn:ClearAllPoints()
collapseBtn:SetPoint("RIGHT", closeBtn, "LEFT", -4, 0)
collapseBtn:SetFrameLevel(closeBtn:GetFrameLevel())
gearFrame.collapseBtn = collapseBtn

if not sfui.isRetail then
    local upgradesBtn = common.create_flat_button(gearFrame, "upgrades", 54, 18)
    upgradesBtn:ClearAllPoints()
    upgradesBtn:SetPoint("RIGHT", collapseBtn, "LEFT", -4, 0)
    upgradesBtn:SetFrameLevel(closeBtn:GetFrameLevel())
    upgradesBtn:SetScript("OnClick", function()
        if sfui.upgrades and sfui.upgrades.Toggle then
            sfui.upgrades.Toggle()
        end
    end)
    upgradesBtn:SetScript("OnEnter", function(b)
        show_tooltip(b, "ANCHOR_TOP", "adventure guide: upgrades", {
            { "open the adventure guide to browse dungeon, quest, and vendor upgrades in your level range.", 0.8, 0.8, 0.8, true },
        })
    end)
    upgradesBtn:SetScript("OnLeave", function() hide_tooltip() end)
    gearFrame.upgradesBtn = upgradesBtn
end

-- Collapsed Quick-Action Role Bar
local collapsedRoleBar = CreateFrame("Frame", nil, gearFrame)
collapsedRoleBar:SetSize(160, 24)
collapsedRoleBar:SetPoint("CENTER", gearFrame, "TOP", 0, -17)
collapsedRoleBar:SetFrameLevel(gearFrame:GetFrameLevel() + 15)
collapsedRoleBar:EnableMouse(false)
collapsedRoleBar:Hide()
gearFrame.collapsedRoleBar = collapsedRoleBar

local function anchorStatusToHeader(frame)
    if frame.statusLabel and frame.headerBar then
        frame.statusLabel:ClearAllPoints()
        frame.statusLabel:SetPoint("LEFT", frame, "LEFT", 12, 0)
        frame.statusLabel:SetPoint("RIGHT", frame.headerBar, "LEFT", -6, 0)
        frame.statusLabel:SetPoint("CENTER", frame.headerBar, "CENTER", 0, 0)
    end
end

function gearFrame:EnsureFlavorLayout()
    if not HasQuickDock() then return end
    if self.headerBar then
        local hdrW = GetHeaderWidth()
        if hdrW and self.headerBar.customWidth ~= hdrW then
            self.headerBar.customWidth = hdrW
            self.headerBar:SetWidth(hdrW)
            if sfui.theme and sfui.theme.ApplyHeaderStyle then
                sfui.theme.ApplyHeaderStyle(self.headerBar, "gear manager")
            end
        end
    end
    if self.collapsedRoleBar then
        self.collapsedRoleBar:Hide()
    end
    if not self.quickDock and sfui.gear.BuildQuickDock then
        sfui.gear.BuildQuickDock(self)
    end
    if self.quickDock and not self._quickDockWired then
        self._quickDockWired = true
        local dock = self.quickDock
        local dockLvl = (dock:GetFrameLevel() or 4) + 5
        if self.autoToggle then
            if self.autoToggle.SetParent then self.autoToggle:SetParent(dock) end
            self.autoToggle:SetSize(70, 22)
            self.autoToggle:ClearAllPoints()
            self.autoToggle:SetPoint("RIGHT", dock, "RIGHT", -8, 0)
            self.autoToggle:SetFrameLevel(dockLvl)
        end
        if self.highPvP then
            if self.highPvP.SetParent then self.highPvP:SetParent(dock) end
            self.highPvP:SetSize(32, 22)
            self.highPvP:ClearAllPoints()
            if self.autoToggle then
                self.highPvP:SetPoint("RIGHT", self.autoToggle, "LEFT", -4, 0)
            else
                self.highPvP:SetPoint("RIGHT", dock, "RIGHT", -82, 0)
            end
            self.highPvP:SetFrameLevel(dockLvl)
        end
        if self.highPvE then
            if self.highPvE.SetParent then self.highPvE:SetParent(dock) end
            self.highPvE:SetSize(32, 22)
            self.highPvE:ClearAllPoints()
            if self.highPvP then
                self.highPvE:SetPoint("RIGHT", self.highPvP, "LEFT", -4, 0)
            else
                self.highPvE:SetPoint("RIGHT", dock, "RIGHT", -118, 0)
            end
            self.highPvE:SetFrameLevel(dockLvl)
        end
        if self.content then
            local topOff = GetContentTopOffset()
            self.content:ClearAllPoints()
            self.content:SetPoint("TOPLEFT", self, "TOPLEFT", 8, -topOff)
            self.content:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -8, 8)
        end
    end
end

local function UpdateCollapseVisuals(frame)
    if not frame then return end
    if frame.EnsureFlavorLayout then
        frame:EnsureFlavorLayout()
    end
    local curHeaderH = GetHeaderHeight()
    local hasDock = HasQuickDock()
    if frame.collapsed then
        if frame.collapseBtn then frame.collapseBtn:SetText("+") end
        if hasDock then
            if frame.upgradesBtn then frame.upgradesBtn:Show() end
            if frame.content then frame.content:Hide() end
            if frame.headerBar then frame.headerBar:Show() end
            if frame.collapsedRoleBar then frame.collapsedRoleBar:Hide() end
            if frame.quickDock then
                frame.quickDock:Show()
                if sfui.gear.UpdateQuickDock then
                    sfui.gear.UpdateQuickDock(frame)
                end
            end
            frame:SetSize(496, GetCollapsedHeight())
            anchorStatusToHeader(frame)
        else
            if frame.upgradesBtn then frame.upgradesBtn:Hide() end
            if frame.content then frame.content:Hide() end
            if frame.headerBar then frame.headerBar:Hide() end
            if frame.collapsedRoleBar then
                frame.collapsedRoleBar:Show()
                if sfui.gear.UpdateCollapsedRoleBar then
                    sfui.gear.UpdateCollapsedRoleBar(frame)
                end
            end
            frame:SetSize(496, curHeaderH)
            if frame.statusLabel then
                frame.statusLabel:ClearAllPoints()
                frame.statusLabel:SetPoint("LEFT", frame, "LEFT", 12, 0)
                if frame.collapsedRoleBar and frame.collapsedRoleBar:IsShown() then
                    frame.statusLabel:SetPoint("RIGHT", frame.collapsedRoleBar, "LEFT", -6, 0)
                    frame.statusLabel:SetPoint("CENTER", frame.collapsedRoleBar, "CENTER", 0, 0)
                else
                    frame.statusLabel:SetPoint("RIGHT", frame, "CENTER", 0, 0)
                    frame.statusLabel:SetPoint("CENTER", frame, "CENTER", 0, 0)
                end
            end
        end
    else
        if frame.collapseBtn then frame.collapseBtn:SetText("-") end
        if frame.upgradesBtn then frame.upgradesBtn:Show() end
        if frame.content then frame.content:Show() end
        if frame.headerBar then frame.headerBar:Show() end
        if frame.collapsedRoleBar then frame.collapsedRoleBar:Hide() end
        if hasDock and frame.quickDock then
            frame.quickDock:Show()
            if sfui.gear.UpdateQuickDock then
                sfui.gear.UpdateQuickDock(frame)
            end
        end
        frame:SetSize(496, frame.expandedHeight or (GetContentTopOffset() + GetCardHeight() + 8))
        anchorStatusToHeader(frame)
    end
end
gearFrame.UpdateCollapseVisuals = UpdateCollapseVisuals

collapseBtn:SetScript("OnClick", function()
    local left = gearFrame:GetLeft()
    local top = gearFrame:GetTop()
    if left and top then
        gearFrame:ClearAllPoints()
        gearFrame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end

    gearFrame.collapsed = not gearFrame.collapsed
    SfuiDB = SfuiDB or {}
    SfuiDB.gear_collapsed = gearFrame.collapsed

    UpdateCollapseVisuals(gearFrame)
end)

-- Main content container
gearFrame.content = CreateFrame("Frame", nil, gearFrame, "BackdropTemplate")
gearFrame.content:SetPoint("TOPLEFT", gearFrame, "TOPLEFT", 8, -HEADER_H)
gearFrame.content:SetPoint("BOTTOMRIGHT", gearFrame, "BOTTOMRIGHT", -8, 8)
gearFrame.content:SetFrameLevel(gearFrame:GetFrameLevel() + 3)
gearFrame.content:Show()
sfui.theme.ApplyContainerStyle(gearFrame.content)

-- UI Helpers
local function mkLabel(parent, txt, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    fs:SetText(txt and tostring(txt):lower() or "")
    sfui.common.clear_font_shadow(fs)
    fs:SetTextColor(r or 0.65, g or 0.60, b or 0.50)
    return fs
end

-- Row 1: Action Buttons & Toggle (Parented to content, right-aligned)
local autoToggle = common.create_flat_button(gearFrame.content, "auto: off", 72, 20)
autoToggle:SetPoint("TOPRIGHT", gearFrame.content, "TOPRIGHT", -10, -6)
autoToggle:SetFrameLevel(gearFrame.content:GetFrameLevel() + 5)
function autoToggle:UpdateState(enabled)
    local useAH = sfui.theme.IsAuctionHouseButtonActive and sfui.theme.IsAuctionHouseButtonActive()
    if enabled then
        self:SetText("|cff66ff66auto: on|r")
        if useAH then
            sfui.theme.SetButtonSelected(self, true)
            self:SetBackdropBorderColor(0, 0, 0, 0)
            self:SetBackdropColor(0, 0, 0, 0)
        else
            local p = sfui.theme.GetPalette()
            local acc = p and p.accentColor or { 0.95, 0.85, 0.55 }
            self:SetBackdropBorderColor(acc[1], acc[2], acc[3], 0.9)
            self:SetBackdropColor(acc[1] * 0.25, acc[2] * 0.25, acc[3] * 0.25, 0.95)
        end
    else
        self:SetText("|cff888888auto: off|r")
        if useAH then
            sfui.theme.SetButtonSelected(self, false)
            self:SetBackdropBorderColor(0, 0, 0, 0)
            self:SetBackdropColor(0, 0, 0, 0)
        else
            local isCamelot = sfui.theme.IsCamelotActive and sfui.theme.IsCamelotActive()
            if isCamelot then
                self:SetBackdropBorderColor(0.28, 0.22, 0.14, 0.85)
                self:SetBackdropColor(0.12, 0.10, 0.08, 0.95)
            else
                self:SetBackdropBorderColor(0, 0, 0, 1)
                self:SetBackdropColor(0.08, 0.08, 0.08, 0.95)
            end
        end
    end
end

autoToggle:SetScript("OnClick", function()
    local newState = not sfui.gear.isAutoEquipEnabled()
    sfui.gear.setAutoEquipEnabled(newState)
    autoToggle:UpdateState(newState)
    if sfui.gearOptionsCheckbox and sfui.gearOptionsCheckbox.SetChecked then
        sfui.gearOptionsCheckbox:SetChecked(newState)
    end
    if newState then sfui.gear.Update() end
    sfui.gear.UpdateStatUI()
end)
autoToggle:SetScript("OnEnter", function(b)
    if sfui.theme.IsAuctionHouseButtonActive and sfui.theme.IsAuctionHouseButtonActive() then
        if b._sfuiAHHighlight then b._sfuiAHHighlight:Show() end
        if b.SetBackdropBorderColor then b:SetBackdropBorderColor(0, 0, 0, 0) end
        if b.SetBackdropColor then b:SetBackdropColor(0, 0, 0, 0) end
    else
        local p = sfui.theme.GetPalette()
        local hl = (p and p.highlightColor) or (cfg and cfg.colors and cfg.colors.cyan) or { 0, 1, 1 }
        b:SetBackdropBorderColor(hl[1], hl[2], hl[3], 1)
    end
    show_tooltip(b, "ANCHOR_TOP", "auto-equip gear", {
        { "automatically equips highest ilvl gear or your designated equipment set upon spec / zone changes.", 0.8, 0.8, 0.8, true }
    })
end)
autoToggle:SetScript("OnLeave", function(b)
    hide_tooltip()
    if sfui.theme.IsAuctionHouseButtonActive and sfui.theme.IsAuctionHouseButtonActive() then
        if b._sfuiAHHighlight then b._sfuiAHHighlight:Hide() end
    end
    autoToggle:UpdateState(sfui.gear.isAutoEquipEnabled())
end)
gearFrame.autoToggle = autoToggle
gearFrame.enableChk = autoToggle

gearFrame.highPvP = common.create_flat_button(gearFrame.content, "pvp", 34, 20)
gearFrame.highPvP:SetPoint("RIGHT", autoToggle, "LEFT", -6, 0)
gearFrame.highPvP:SetFrameLevel(gearFrame.content:GetFrameLevel() + 5)
gearFrame.highPvP:SetScript("OnClick", function()
    if sfui.gear.SetNakedPaused then sfui.gear.SetNakedPaused(false, true) end
    if sfui.gear.SetActiveResistSchool then sfui.gear.SetActiveResistSchool(nil, true) end
    if sfui.gear.pauseAutoEquip then sfui.gear.pauseAutoEquip(0) end
    if sfui.highest then
        sfui.highest.ClearValidationCache()
        sfui.highest.ClearCache()
        sfui.highest.EquipHighestILvl(true)
    end
end)
gearFrame.highPvP:SetScript("OnEnter", function(b)
    show_tooltip(b, "ANCHOR_TOP", "equip highest ilvl pvp gear")
end)
gearFrame.highPvP:SetScript("OnLeave", function() hide_tooltip() end)

gearFrame.highPvE = common.create_flat_button(gearFrame.content, "pve", 34, 20)
gearFrame.highPvE:SetPoint("RIGHT", gearFrame.highPvP, "LEFT", -4, 0)
gearFrame.highPvE:SetFrameLevel(gearFrame.content:GetFrameLevel() + 5)
gearFrame.highPvE:SetScript("OnClick", function()
    if sfui.gear.SetNakedPaused then sfui.gear.SetNakedPaused(false, true) end
    if sfui.gear.SetActiveResistSchool then sfui.gear.SetActiveResistSchool(nil, true) end
    if sfui.gear.pauseAutoEquip then sfui.gear.pauseAutoEquip(0) end
    if sfui.highest then
        sfui.highest.ClearValidationCache()
        sfui.highest.ClearCache()
        sfui.highest.EquipHighestILvl(false)
    end
end)
gearFrame.highPvE:SetScript("OnEnter", function(b)
    show_tooltip(b, "ANCHOR_TOP", "equip highest ilvl pve gear")
end)
gearFrame.highPvE:SetScript("OnLeave", function() hide_tooltip() end)

gearFrame.statusLabel = gearFrame:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
gearFrame.statusLabel:SetPoint("LEFT", gearFrame, "LEFT", 12, 0)
gearFrame.statusLabel:SetPoint("RIGHT", gearFrame.headerBar, "LEFT", -6, 0)
gearFrame.statusLabel:SetPoint("CENTER", gearFrame.headerBar, "CENTER", 0, 0)
gearFrame.statusLabel:SetJustifyH("LEFT")
gearFrame.statusLabel:SetWordWrap(false)
sfui.common.clear_font_shadow(gearFrame.statusLabel)
gearFrame.statusLabel:SetText("")

if gearFrame.EnsureFlavorLayout then
    gearFrame:EnsureFlavorLayout()
end

-- -------------------------------------------------------------------------
-- ON SHOW: BUILD CARDS & SPEC NAVIGATION
-- -------------------------------------------------------------------------
gearFrame:SetScript("OnShow", function(self)
    if self.EnsureFlavorLayout then
        self:EnsureFlavorLayout()
    end
    if not self.posLoaded then
        self.posLoaded = true
        if SfuiDB.gear_pos then
            self:ClearAllPoints()
            self:SetPoint(SfuiDB.gear_pos.point, UIParent, SfuiDB.gear_pos.relativePoint, SfuiDB.gear_pos.x,
                SfuiDB.gear_pos.y)
            if SfuiDB.gear_pos.point ~= "TOPLEFT" then
                local left = self:GetLeft()
                local top = self:GetTop()
                if left and top then
                    self:ClearAllPoints()
                    self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
                end
            end
        end
    end
    if self.initialized then
        if self.SelectSpecTab then
            local specId = common.get_current_spec_id()
            if specId and specId > 0 then self:SelectSpecTab(specId) end
        end
        sfui.gear.UpdateStatUI()
        UpdateCollapseVisuals(self)
        return
    end
    self.initialized = true
    self.specUIs = {}

    local _, specIDs = common.get_player_specs()
    specIDs = specIDs or {}

    local topOff = GetContentTopOffset()
    self.content:ClearAllPoints()
    self.content:SetPoint("TOPLEFT", self, "TOPLEFT", 8, -topOff)
    self.content:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -8, 8)

    local CARD_H = GetCardHeight()
    self.expandedHeight = topOff + CARD_H + 8

    if SfuiDB and SfuiDB.gear_collapsed ~= nil then
        self.collapsed = SfuiDB.gear_collapsed
    end

    UpdateCollapseVisuals(self)

    self.SelectSpecTab = function(f, specID)
        f.activeSpecID = specID
        f.expandedHeight = GetContentTopOffset() + GetCardHeight() + 8
        if f.collapsed then
            UpdateCollapseVisuals(f)
        else
            f:SetHeight(f.expandedHeight)
        end
        for id, ui in pairs(f.specUIs) do
            if id == specID then
                if ui.card then ui.card:Show() end
            else
                if ui.card then ui.card:Hide() end
            end
        end
        if sfui.gear.UpdateFlavorUI and f.specUIs[specID] then
            sfui.gear.UpdateFlavorUI(f.specUIs[specID], specID, SfuiDB.gear and SfuiDB.gear[specID])
        end
        if sfui.talents and sfui.talents.invalidate_protection_paladin_cache then
            sfui.talents.invalidate_protection_paladin_cache()
        end
        if sfui.buffs and sfui.buffs.scan and sfui.buffs.scan.RefreshSpellKnowledge then
            sfui.buffs.scan.RefreshSpellKnowledge()
            sfui.buffs.scan.RequestScan()
        end
        sfui.gear.UpdateStatUI()
    end

    -- Setup Retail Header Spec Tabs if available
    if sfui.gear.SetupHeaderTabs then
        sfui.gear.SetupHeaderTabs(self, specIDs)
    end

    local function createLockIcon(parent, specID, forPvP)
        local ico = CreateFrame("Button", nil, parent)
        ico:SetSize(22, 22)
        ico.specID = specID
        ico.forPvP = forPvP
        local t = ico:CreateTexture(nil, "ARTWORK")
        t:SetAllPoints()
        set_square_icon_coords(t)
        ico.tex = t

        ico:SetScript("OnEnter", function(b)
            if b.itemID then
                local col = forPvP and PVP_COLOR or PVE_COLOR
                local tag = forPvP and "[pvp locked] " or "[pve locked] "
                local extra = {
                    { tag .. "this item is locked and will not be swapped out.", col[1], col[2], col[3] },
                    { "click to unlock this item.",                              0.8,    0.8,    0.8 },
                }
                show_item_tooltip(b, b.itemID, "ANCHOR_TOP", extra)
            end
        end)
        ico:SetScript("OnLeave", function() hide_tooltip() end)
        ico:SetScript("OnClick", function(b)
            if b.itemID then
                SfuiDB.gear[specID] = SfuiDB.gear[specID] or {}
                local db = SfuiDB.gear[specID]
                local lockKey = forPvP and "locked_items_pvp" or "locked_items_pve"
                if db[lockKey] then
                    db[lockKey][b.itemID] = nil
                end
                if not sfui.isRetail and sfui.gear.SyncActiveSpecToRoleConfig then
                    sfui.gear.SyncActiveSpecToRoleConfig(specID)
                end
                if sfui.highest then
                    if sfui.highest.InvalidateOwnedBaselineCache then sfui.highest.InvalidateOwnedBaselineCache() end
                    if sfui.highest.InvalidateUpgradeEvalCache then sfui.highest.InvalidateUpgradeEvalCache() end
                end
                hide_tooltip()
                sfui.gear.UpdateStatUI()
                sfui.gear.Update()
            end
        end)
        return ico
    end

    local hasDock = HasQuickDock()
    local dropW = GetDropdownWidth()
    local pveDropX = hasDock and 60 or 58
    local pvpTagX = hasDock and 236 or 166
    local pvpDropX = hasDock and 288 or 214
    local lockBaseY = GetLockBaseY()
    local statRowY = GetStatRowY()

    local function createHorizontalDivider(parent, y)
        local div = parent:CreateTexture(nil, "ARTWORK")
        div:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, y)
        div:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -10, y)
        div:SetHeight(1)
        if div.SetColorTexture then
            div:SetColorTexture(1, 1, 1, 0.12)
        else
            div:SetTexture("Interface\\Buttons\\WHITE8x8")
            if div.SetVertexColor then div:SetVertexColor(1, 1, 1, 0.12) end
        end
        return div
    end

    for _, id in ipairs(specIDs or {}) do
        self.specUIs[id] = {}
        local ui = self.specUIs[id]

        local card = CreateFrame("Frame", nil, self.content)
        card:SetAllPoints(self.content)
        card:SetFrameLevel(self.content:GetFrameLevel() + 1)
        ui.card = card

        -- ROW 1: pve / pvp set dropdowns (quick equip buttons sit in dock on Classic, TOPRIGHT in content on Retail)
        local pveTag = mkLabel(card, "pve set:", 0.82, 0.72, 0.52)
        pveTag:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -11)

        local pveDrop = common.create_dropdown(card, dropW, sfui.gear.GetEquipmentSetOptions, function(val)
            SfuiDB.gear[id] = SfuiDB.gear[id] or { pve_set = "", pvp_set = "" }
            SfuiDB.gear[id].pve_set = val
            sfui.gear.Update()
            sfui.gear.UpdateStatUI()
        end, "")
        pveDrop:SetPoint("TOPLEFT", card, "TOPLEFT", pveDropX, -6)
        ui.pveDrop = pveDrop

        local pvpTag = mkLabel(card, "pvp set:", 0.95, 0.55, 0.55)
        pvpTag:SetPoint("TOPLEFT", card, "TOPLEFT", pvpTagX, -11)

        local pvpDrop = common.create_dropdown(card, dropW, sfui.gear.GetEquipmentSetOptions, function(val)
            SfuiDB.gear[id] = SfuiDB.gear[id] or { pve_set = "", pvp_set = "" }
            SfuiDB.gear[id].pvp_set = val
            sfui.gear.Update()
            sfui.gear.UpdateStatUI()
        end, "")
        pvpDrop:SetPoint("TOPLEFT", card, "TOPLEFT", pvpDropX, -6)
        ui.pvpDrop = pvpDrop

        if hasDock then
            ui.divTop = createHorizontalDivider(card, -34)
            ui.divBottom = createHorizontalDivider(card, -114)
        end

        -- ROW 2: Lock Slots & Modifiers
        local lockSlots
        if sfui.gear.GetLockSlots then
            lockSlots = sfui.gear.GetLockSlots(id)
        else
            lockSlots = {
                { label = "t1", slot = 13 },
                { label = "t2", slot = 14 },
                { label = "r1", slot = 11 },
                { label = "r2", slot = 12 },
                { label = "nk", slot = 2 },
                { label = "w1", slot = 16 },
                { label = "w2", slot = 17 },
            }
        end

        local pveLockLabel = mkLabel(card, "pve:", PVE_COLOR[1] * 0.8, PVE_COLOR[2] * 0.8, PVE_COLOR[3] * 0.8)
        pveLockLabel:SetPoint("TOPLEFT", card, "TOPLEFT", 10, lockBaseY - 4)

        local lockLabel = mkLabel(card, "lock:", 0.65, 0.60, 0.50)
        lockLabel:SetPoint("TOPLEFT", card, "TOPLEFT", 10, lockBaseY - 29)

        local pvpLockLabel = mkLabel(card, "pvp:", PVP_COLOR[1] * 0.8, PVP_COLOR[2] * 0.8, PVP_COLOR[3] * 0.8)
        pvpLockLabel:SetPoint("TOPLEFT", card, "TOPLEFT", 10, lockBaseY - 52)

        local function lockSlot(slot, forPvP)
            local link = GetInventoryItemLink("player", slot)
            if link then
                local itemID = GetItemInfoInstant(link)
                if itemID then
                    SfuiDB.gear[id] = SfuiDB.gear[id] or {}
                    local ldb = SfuiDB.gear[id]
                    ldb.locked_items_pve = ldb.locked_items_pve or {}
                    ldb.locked_items_pvp = ldb.locked_items_pvp or {}
                    local key = forPvP and "locked_items_pvp" or "locked_items_pve"
                    if ldb[key][itemID] then
                        ldb[key][itemID] = nil
                    else
                        ldb[key][itemID] = true
                    end
                    if not sfui.isRetail and sfui.gear.SyncActiveSpecToRoleConfig then
                        sfui.gear.SyncActiveSpecToRoleConfig(id)
                    end
                    if sfui.highest then
                        if sfui.highest.InvalidateOwnedBaselineCache then sfui.highest.InvalidateOwnedBaselineCache() end
                        if sfui.highest.InvalidateUpgradeEvalCache then sfui.highest.InvalidateUpgradeEvalCache() end
                    end
                    sfui.gear.UpdateStatUI()
                    sfui.gear.Update()
                end
            end
        end

        ui.lockBtns = {}
        ui.pveLockIcons = {}
        ui.pvpLockIcons = {}
        ui.pveLockIcons.specID = id
        ui.pvpLockIcons.specID = id

        local curLockX = 46
        for _, def in ipairs(lockSlots) do
            local pveIco = createLockIcon(card, id, false)
            pveIco:SetPoint("TOPLEFT", card, "TOPLEFT", curLockX + 1, lockBaseY)
            pveIco:Hide()
            table.insert(ui.pveLockIcons, pveIco)

            local btn = common.create_flat_button(card, def.label, 24, 20)
            btn:SetPoint("TOPLEFT", card, "TOPLEFT", curLockX, lockBaseY - 25)
            local capturedSlot = def.slot
            btn:SetScript("OnClick", function() lockSlot(capturedSlot, IsShiftKeyDown()) end)
            btn:SetScript("OnEnter", function(b)
                local link = GetInventoryItemLink("player", capturedSlot)
                if link then
                    local itemName = GetItemInfo(link)
                    local iid = GetItemInfoInstant(link)
                    local sdb = SfuiDB and SfuiDB.gear and SfuiDB.gear[id]
                    local pveL = iid and sdb and sdb.locked_items_pve and sdb.locked_items_pve[iid]
                    local pvpL = iid and sdb and sdb.locked_items_pvp and sdb.locked_items_pvp[iid]
                    local function format_tag(c, label)
                        return "|cff" .. sfui.colors.rgb_to_hex(c) .. label .. "|r "
                    end
                    local tag = ""
                    if pveL and pvpL then
                        tag = format_tag(BOTH_COLOR, "[pve+pvp]")
                    elseif pveL then
                        tag = format_tag(PVE_COLOR, "[pve]")
                    elseif pvpL then
                        tag = format_tag(PVP_COLOR, "[pvp]")
                    end
                    show_tooltip(b, "ANCHOR_TOP", tag .. (itemName and itemName:lower() or link or ""), {
                        { "click = toggle pve lock",       PVE_COLOR[1], PVE_COLOR[2], PVE_COLOR[3] },
                        { "shift+click = toggle pvp lock", PVP_COLOR[1], PVP_COLOR[2], PVP_COLOR[3] },
                    })
                else
                    local slotDesc = def.name or def.label
                    show_tooltip(b, "ANCHOR_TOP", "nothing equipped in " .. slotDesc, {
                        { "equip an item to toggle its lock state.", 0.6, 0.6, 0.6 }
                    })
                end
            end)
            btn:SetScript("OnLeave", function() hide_tooltip() end)
            table.insert(ui.lockBtns, { btn = btn, slotID = def.slot })

            local pvpIco = createLockIcon(card, id, true)
            pvpIco:SetPoint("TOPLEFT", card, "TOPLEFT", curLockX + 1, lockBaseY - 48)
            pvpIco:Hide()
            table.insert(ui.pvpLockIcons, pvpIco)

            curLockX = curLockX + 27
        end

        -- Delegate BuildCardModifiers to Retail (tier buttons) or Classic (off-armor + live resist readout)
        if sfui.gear.BuildCardModifiers then
            sfui.gear.BuildCardModifiers(card, ui, id, curLockX)
        end

        -- ROW 3: Stat Priorities & Pawn Weights
        local targetDB = SfuiDB.gear[id] or {}
        local statTag = mkLabel(card, "stats:", 0.65, 0.60, 0.50)
        statTag:SetPoint("TOPLEFT", card, "TOPLEFT", 10, statRowY - 4)
        refreshStatRowUI(ui, id, targetDB)
    end

    local activeSpecId = common.get_current_spec_id() or (specIDs and specIDs[1])
    if activeSpecId and self.SelectSpecTab then
        self:SelectSpecTab(activeSpecId)
    end
end)

function sfui.gear.toggle()
    if not SfuiGearManagerFrame then return end
    if SfuiGearManagerFrame:IsShown() then
        SfuiGearManagerFrame:Hide()
    else
        SfuiGearManagerFrame:Show()
    end
end
