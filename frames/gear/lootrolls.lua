local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.lootrolls = sfui.lootrolls or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/gear/lootrolls.lua
--  Lean, Pooled Group Loot Roll Replacer (Blizzard GroupLootFrame Replacer)
--
--  Features:
--    - Safely suppresses Blizzard's GroupLootFrame1..4 without touching
--      GroupLootContainer (keeps BonusRollFrame intact).
--    - Styled identically to sfui.lootfeed via sfui.theme.ApplyLootfeedRowStyle.
--    - Independent sfui.movers anchor defaulting to CENTER (0, 0).
--    - Live Need / Greed / Disenchant / Transmog / Pass counts on buttons,
--      persisting after roll until winner is announced + full hover breakdown.
--    - Hybrid C_LootHistory (encounters) + active-only CHAT_MSG_LOOT tracking.
--    - 0% idle CPU: single OnUpdate + CHAT_MSG_LOOT unhooked when no rolls active.
-- ══════════════════════════════════════════════════════════════════════════════

local _G                       = _G
local CreateFrame              = _G.CreateFrame
local UIParent                 = _G.UIParent
local InCombatLockdown         = _G.InCombatLockdown
local IsShiftKeyDown           = _G.IsShiftKeyDown
local IsControlKeyDown         = _G.IsControlKeyDown
local IsAltKeyDown             = _G.IsAltKeyDown
local GetTime                  = _G.GetTime
local pairs                    = _G.pairs
local ipairs                   = _G.ipairs
local type                     = _G.type
local tonumber                 = _G.tonumber
local tostring                 = _G.tostring
local next                     = _G.next
local math_floor               = math.floor
local math_max                 = math.max
local math_min                 = math.min
local table_insert             = table.insert
local table_remove             = table.remove
local table_sort               = table.sort
local string_format            = string.format
local string_match             = string.match
local string_gsub              = string.gsub

local common                   = sfui.common or {}
local theme                    = sfui.theme or {}
local issecretvalue            = (sfui.safety and sfui.safety.issecretvalue) or _G.issecretvalue or function() return false end
local wipe                     = (sfui.common and sfui.common.wipe) or _G.wipe or function(t)
    for k in pairs(t) do t[k] = nil end
    return t
end

local ROLL_PASS                = 0
local ROLL_NEED                = 1
local ROLL_GREED               = 2
local ROLL_DISENCHANT          = 3
local ROLL_TRANSMOG            = 4

local AWAIT_TIMEOUT            = 180
local FADE_DURATION            = 0.35
local ROW_SPACING              = 4
local COUNTDOWN_RESYNC_SEC     = 0.25

local QUALITY_COLORS           = {
    [0] = { 0.62, 0.62, 0.62 },
    [1] = { 1.00, 1.00, 1.00 },
    [2] = { 0.12, 1.00, 0.00 },
    [3] = { 0.00, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 },
    [5] = { 1.00, 0.50, 0.00 },
    [6] = { 0.90, 0.80, 0.50 },
    [7] = { 0.00, 0.80, 1.00 },
}

local CHOICE_LABELS            = {
    [ROLL_NEED]       = "need",
    [ROLL_GREED]      = "greed",
    [ROLL_DISENCHANT] = "disenchant",
    [ROLL_TRANSMOG]   = "transmog",
    [ROLL_PASS]       = "pass",
}

local CHOICE_COLORS            = {
    [ROLL_NEED]       = { 0.25, 1.00, 0.25 },
    [ROLL_GREED]      = { 0.35, 0.70, 1.00 },
    [ROLL_DISENCHANT] = { 0.75, 0.45, 1.00 },
    [ROLL_TRANSMOG]   = { 0.92, 0.55, 0.92 },
    [ROLL_PASS]       = { 0.65, 0.65, 0.70 },
}

local CHOICE_ORDER             = { ROLL_NEED, ROLL_TRANSMOG, ROLL_DISENCHANT, ROLL_GREED, ROLL_PASS }

local RETAIL_STATE_TO_CHOICE
do
    local S = _G.Enum and _G.Enum.EncounterLootDropRollState
    if S then
        RETAIL_STATE_TO_CHOICE = {
            [S.NeedMainSpec] = ROLL_NEED,
            [S.NeedOffSpec]  = ROLL_NEED,
            [S.Transmog]     = ROLL_TRANSMOG,
            [S.Greed]        = ROLL_GREED,
            [S.Pass]         = ROLL_PASS,
        }
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  State & Object Pools
-- ─────────────────────────────────────────────────────────────────────────────
local container                = nil
local rowPool                  = {}
local rollerNodePool           = {}
local activeRolls              = {}
local rollsByID                = {}
local dropKeyToRoll            = {}
local pendingLoads             = {}
local hookedBlizzFrames        = {}
local hoveredWidget            = nil -- active row or roll button under cursor
local testSeq                  = -100
local chatListenerActive       = false
local tickerActive             = false
local eventCallbacks           = nil

-- Reusable scratch lists for zero-allocation tooltip sorting
local ttScratch                = {
    [ROLL_NEED]       = {},
    [ROLL_TRANSMOG]   = {},
    [ROLL_DISENCHANT] = {},
    [ROLL_GREED]      = {},
    [ROLL_PASS]       = {},
}

local function GetConfig()
    return (SfuiDB and SfuiDB.lootrolls) or (sfui.config and sfui.config.lootrolls) or {}
end

local function IsEnabled()
    local cfg = GetConfig()
    return cfg.enabled ~= false
end

local function GetFont(size)
    if common.get_font_file then
        return common.get_font_file(), size or 12, ""
    end
    return _G.STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size or 12, ""
end

local function GetBarTexture()
    if sfui.widgets and sfui.widgets.get_bar_texture then
        return sfui.widgets.get_bar_texture()
    end
    return "Interface\\Buttons\\WHITE8x8"
end

local function GetTooltip()
    return (common.get_tooltip and common.get_tooltip()) or _G.GameTooltip
end

local function ItemIDFromLink(link)
    if type(link) ~= "string" or issecretvalue(link) then return nil end
    if sfui.items and sfui.items.get_item_id then
        local id = sfui.items.get_item_id(link)
        if id then return id end
    end
    return tonumber(string_match(link, "item:(%d+)"))
end

local function GetSurnameSeparator()
    local sep = _G.Constants and _G.Constants.CharacterNameSeparatorConsts
        and _G.Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
    return (type(sep) == "string" and sep ~= "") and sep or " "
end

local function IsCamelotNameSystem()
    if _G.RegionalUniqueNamesEnabled and _G.RegionalUniqueNamesEnabled() then
        return true
    end
    if _G.C_CharacterCreation and _G.C_CharacterCreation.AreRegionalUniqueNamesEnabled
        and _G.C_CharacterCreation.AreRegionalUniqueNamesEnabled()
    then
        return true
    end
    if _G.NameUtil and _G.NameUtil.GetUnitFirstName ~= nil then
        return true
    end
    return false
end

local function IsServerRealmName(token)
    if type(token) ~= "string" or token == "" or issecretvalue(token) then
        return false
    end
    if sfui.common and sfui.common.is_server_realm_name then
        return sfui.common.is_server_realm_name(token)
    end
    return false
end

local function TrimString(s)
    if type(s) ~= "string" then return "" end
    return string_match(s, "^%s*(.-)%s*$") or ""
end

local function ParsePlayerName(raw)
    if type(raw) ~= "string" or raw == "" or issecretvalue(raw) then
        return nil, nil
    end
    local s = string_gsub(raw, "|Hplayer:[^|]*|h%[?([^%]|]*)%]?|h", "%1")
    s = string_gsub(s, "|c%x%x%x%x%x%x%x%x", "")
    s = string_gsub(s, "|r", "")
    s = string_gsub(s, "%s*%+.*$", "")
    s = string_gsub(s, "%s*%([^%)]*%)$", "")
    s = TrimString(s)
    if s:sub(1, 1) == "[" and s:sub(-1) == "]" then
        s = TrimString(s:sub(2, -2))
    end
    if s == "" or string_match(s, "^%d+$") or s:lower() == "everyone" then
        return nil, nil
    end

    local surname = nil
    local left, right = string_match(s, "^([^%-]+)%-(.+)$")
    if left and right then
        left = TrimString(left)
        right = TrimString(right)
        s = left
        if right ~= "" and IsCamelotNameSystem() and not IsServerRealmName(right) then
            surname = right
        end
    end

    local firstName = s
    local sep = GetSurnameSeparator()
    if sep ~= "" then
        local sIdx, eIdx = s:find(sep, 1, true)
        if sIdx and sIdx > 1 then
            local fPart = TrimString(s:sub(1, sIdx - 1))
            local sPart = TrimString(s:sub(eIdx + 1))
            if sPart:find(sep, 1, true) or sPart:lower() == "automatically" then
                return nil, nil
            end
            if fPart ~= "" then
                firstName = fPart
                if sPart ~= "" and not IsServerRealmName(sPart) then
                    surname = sPart
                end
            end
        end
    end

    if firstName == "" or string_match(firstName, "^%d+$") or firstName:lower() == "everyone" then
        return nil, nil
    end
    return firstName, surname
end

local function CleanPlayerName(raw)
    local first = ParsePlayerName(raw)
    return first
end

local function GetUnitNameParts(unit)
    if not _G.UnitName then return nil, nil end
    local n1, n2 = _G.UnitName(unit)
    if not n1 or issecretvalue(n1) then return nil, nil end
    local firstName, surname = ParsePlayerName(n1)
    if not firstName then return nil, nil end
    if surname == nil and type(n2) == "string" and not issecretvalue(n2) and n2 ~= "" then
        local trimmed2 = TrimString(n2)
        if trimmed2 ~= "" and IsCamelotNameSystem() and not IsServerRealmName(trimmed2) then
            surname = trimmed2
        end
    end
    return firstName, surname
end

local function InspectUnitForMatch(unit, isSelf, wantGUID, wantFirst, wantSurname, guidMatch, exactMatch, firstMatches)
    local uGUID = _G.UnitGUID and _G.UnitGUID(unit) or nil
    if issecretvalue(uGUID) or type(uGUID) ~= "string" or uGUID == "" then
        uGUID = nil
    end
    local uFirst, uSurname = GetUnitNameParts(unit)
    local cf = nil
    if _G.UnitClass then
        local _, rawCf = _G.UnitClass(unit)
        if rawCf and not issecretvalue(rawCf) then cf = rawCf end
    end

    if wantGUID and uGUID == wantGUID then
        guidMatch.guid, guidMatch.first, guidMatch.surname, guidMatch.cf, guidMatch.isSelf =
            uGUID, uFirst, uSurname, cf, isSelf
        return true
    end
    if not uFirst or not wantFirst then return false end
    if uFirst:lower() ~= wantFirst then return false end

    if wantSurname and uSurname then
        if wantSurname == uSurname:lower() then
            exactMatch.guid, exactMatch.first, exactMatch.surname, exactMatch.cf, exactMatch.isSelf =
                uGUID, uFirst, uSurname, cf, isSelf
        end
        return false
    end

    firstMatches[#firstMatches + 1] = {
        guid = uGUID,
        first = uFirst,
        surname = uSurname,
        cf = cf,
        isSelf = isSelf,
    }
    return false
end

local function ResolveGroupMember(rawName, guid)
    local wantGUID = (type(guid) == "string" and not issecretvalue(guid) and guid ~= "") and guid or nil
    local pFirst, pSurname = ParsePlayerName(rawName)
    local wantFirst = pFirst and pFirst:lower() or nil
    local wantSurname = pSurname and pSurname:lower() or nil
    if not wantGUID and not wantFirst then return nil end

    local guidMatch = {}
    local exactMatch = {}
    local firstMatches = {}

    if InspectUnitForMatch("player", true, wantGUID, wantFirst, wantSurname, guidMatch, exactMatch, firstMatches) then
        return guidMatch.guid, guidMatch.first, guidMatch.surname, guidMatch.cf, guidMatch.isSelf
    end

    local numGroup = _G.GetNumGroupMembers and _G.GetNumGroupMembers() or 0
    if not issecretvalue(numGroup) and type(numGroup) == "number" and numGroup > 0 then
        local prefix = (_G.IsInRaid and _G.IsInRaid()) and "raid" or "party"
        local limit = (prefix == "party") and math_min(4, numGroup) or numGroup
        for i = 1, limit do
            local unit = prefix .. i
            local isSelfUnit = (_G.UnitIsUnit and _G.UnitIsUnit(unit, "player") == true) or false
            if InspectUnitForMatch(unit, isSelfUnit, wantGUID, wantFirst, wantSurname, guidMatch, exactMatch, firstMatches) then
                return guidMatch.guid, guidMatch.first, guidMatch.surname, guidMatch.cf, guidMatch.isSelf
            end
        end
    end

    if exactMatch.first or exactMatch.guid then
        return exactMatch.guid, exactMatch.first, exactMatch.surname, exactMatch.cf, exactMatch.isSelf
    end
    if #firstMatches == 1 then
        local m = firstMatches[1]
        return m.guid, m.first, m.surname, m.cf, m.isSelf
    end
    return nil
end

local function ResolveGroupMemberClass(name, guid)
    local _, _, _, cf = ResolveGroupMember(name, guid)
    return cf
end

local function AcquireRoller()
    return table_remove(rollerNodePool) or {}
end

local function ReleaseRollers(row)
    if not row.rollers then return end
    for k, node in pairs(row.rollers) do
        wipe(node)
        table_insert(rollerNodePool, node)
        row.rollers[k] = nil
    end
end

local function ClassColoredName(displayName, classFile)
    if type(displayName) ~= "string" or displayName == "" or issecretvalue(displayName) then
        return "?"
    end
    local short = string_gsub(displayName, "|Hplayer:[^|]*|h%[?([^%]|]*)%]?|h", "%1")
    short = string_gsub(short, "|c%x%x%x%x%x%x%x%x", "")
    short = TrimString(string_gsub(short, "|r", ""))
    if short == "" then return "?" end
    local cc = _G.RAID_CLASS_COLORS
    local col = classFile and cc and cc[classFile]
    if col and sfui.colors and sfui.colors.rgb_to_hex then
        return string_format("|cff%s%s|r", sfui.colors.rgb_to_hex(col.r, col.g, col.b), short)
    elseif col and col.colorStr then
        return "|c" .. col.colorStr .. short .. "|r"
    end
    return short
end

local function FormatRollerDisplayName(row, entry)
    if not entry or not entry.name or entry.name == "" then return "?" end
    if entry.surname and entry.surname ~= "" and row and row.rollers then
        local firstLower = entry.name:lower()
        local surLower = entry.surname:lower()
        for _, other in pairs(row.rollers) do
            if other ~= entry and other.name and other.name:lower() == firstLower then
                local oSur = other.surname and other.surname:lower() or nil
                if oSur ~= surLower then
                    return entry.name .. GetSurnameSeparator() .. entry.surname
                end
            end
        end
    end
    return entry.name
end

local function FindMatchingRoller(row, firstName, surname, guid)
    local rollers = row and row.rollers
    if not rollers then return nil, nil end

    if guid then
        if rollers[guid] then
            return guid, rollers[guid]
        end
        for k, entry in pairs(rollers) do
            if entry.guid == guid then
                return k, entry
            end
        end
    end

    if not firstName then return nil, nil end
    local firstLower = firstName:lower()
    local surLower = surname and surname:lower() or nil

    -- Check whether multiple distinct surnames share this first name in the row.
    local firstCount = 0
    for _, entry in pairs(rollers) do
        if entry.name and entry.name:lower() == firstLower then
            if not (guid and entry.guid and entry.guid ~= guid) then
                firstCount = firstCount + 1
            end
        end
    end

    for k, entry in pairs(rollers) do
        if entry.name and entry.name:lower() == firstLower then
            local conflictGUID = (guid and entry.guid and entry.guid ~= guid)
            if not conflictGUID then
                local eSur = entry.surname and entry.surname:lower() or nil
                if surLower and eSur then
                    if surLower == eSur then
                        return k, entry
                    end
                elseif firstCount == 1 then
                    return k, entry
                end
            end
        end
    end
    return nil, nil
end

local function AcquireOrUpdateRoller(row, name, class, choice, roll, isWinner, isSelf, guid)
    local firstName, surname = ParsePlayerName(name)
    local cleanGUID = (type(guid) == "string" and not issecretvalue(guid) and guid ~= "") and guid or nil

    local uGUID, uFirst, uSurname, uClass, uIsSelf = ResolveGroupMember(name, cleanGUID)
    guid = uGUID or cleanGUID
    firstName = uFirst or firstName
    surname = uSurname or surname
    if not firstName and not guid then return nil end
    firstName = firstName or "?"

    class = class or uClass
    isSelf = isSelf or uIsSelf

    local canonicalKey = guid or (firstName:lower() .. (surname and (" " .. surname:lower()) or ""))
    local oldKey, e = FindMatchingRoller(row, firstName, surname, guid)
    if e then
        if oldKey ~= canonicalKey then
            local upgradeToGUID = (e.guid == nil and guid ~= nil)
            local upgradeWithSurname = (e.guid == nil and guid == nil and e.surname == nil and surname ~= nil)
            if upgradeToGUID or upgradeWithSurname then
                row.rollers[oldKey] = nil
                row.rollers[canonicalKey] = e
            end
        end
    else
        e = AcquireRoller()
        row.rollers[canonicalKey] = e
    end

    e.name = firstName
    if surname and surname ~= "" then
        e.surname = surname
    end
    if guid then
        e.guid = guid
    end
    e.class = class or e.class or ResolveGroupMemberClass(firstName .. (e.surname and (" " .. e.surname) or ""), e.guid)
    if choice ~= nil then e.choice = choice end
    if roll ~= nil then e.roll = roll end
    if isWinner then e.isWinner = true end
    if isSelf then e.isSelf = true end
    return e
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Blizzard GroupLootFrame1..4 Suppression (keeps GroupLootContainer safe)
-- ─────────────────────────────────────────────────────────────────────────────
local function HideBlizzRollFrame(frame)
    if not frame or not IsEnabled() then return end
    if frame.Hide then frame:Hide() end
    if _G.GroupLootContainer and _G.GroupLootContainer_RemoveFrame then
        _G.GroupLootContainer_RemoveFrame(_G.GroupLootContainer, frame)
    end
end

local function SuppressDefaultRollUI()
    if not IsEnabled() then return end
    local num = _G.NUM_GROUP_LOOT_FRAMES or 4
    for i = 1, num do
        local f = _G["GroupLootFrame" .. i]
        if f then
            if f.UnregisterAllEvents then f:UnregisterAllEvents() end
            HideBlizzRollFrame(f)
            if not hookedBlizzFrames[f] and type(_G.hooksecurefunc) == "function" then
                hookedBlizzFrames[f] = true
                _G.hooksecurefunc(f, "Show", HideBlizzRollFrame)
            end
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Container & Movers Integration
-- ─────────────────────────────────────────────────────────────────────────────
local UpdateLayout
local OnTickerUpdate
local SyncActiveListeners
local RefreshHoverTooltip

local function EnsureContainer()
    if container then return container end
    local cfg = GetConfig()
    container = CreateFrame("Frame", "sfui_lootrolls_container", UIParent)
    local pos = cfg.pos or { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
    container:SetPoint(pos.point or "CENTER", UIParent, pos.relativePoint or "CENTER", pos.x or 0, pos.y or 0)
    container:SetSize(cfg.width or 330, cfg.rowHeight or 34)
    container:SetClampedToScreen(true)
    container:SetMovable(true)
    container:EnableMouse(false)
    container:RegisterForDrag("LeftButton")

    container:SetScript("OnDragStart", function(f)
        if not InCombatLockdown or not InCombatLockdown() then
            f:StartMoving()
        end
    end)
    container:SetScript("OnDragStop", function(f)
        f:StopMovingOrSizing()
        local point, _, relPoint, x, y = f:GetPoint()
        local c = GetConfig()
        c.pos = c.pos or {}
        c.pos.point = point or "CENTER"
        c.pos.relativePoint = relPoint or "CENTER"
        c.pos.x = math_floor((x or 0) + 0.5)
        c.pos.y = math_floor((y or 0) + 0.5)
    end)

    if sfui.movers and sfui.movers.Register then
        sfui.movers.Register(container, {
            key = "lootrolls",
            label = "loot rolls",
            preferredPoint = "CENTER",
            getPoint = function()
                local c = GetConfig()
                local p = c and c.pos
                local pt = (p and p.point) or "CENTER"
                local rPt = (p and p.relativePoint) or pt
                return pt, UIParent, rPt, (p and p.x) or 0, (p and p.y) or 0
            end,
            setPoint = function(point, _, relPoint, x, y)
                local pt = point or "CENTER"
                local rPt = relPoint or pt
                local sx = math_floor((x or 0) + 0.5)
                local sy = math_floor((y or 0) + 0.5)
                container:ClearAllPoints()
                container:SetPoint(pt, UIParent, rPt, sx, sy)
                local c = GetConfig()
                c.pos = c.pos or {}
                c.pos.point = pt
                c.pos.relativePoint = rPt
                c.pos.x = sx
                c.pos.y = sy
            end,
            resetPosition = function()
                local c = GetConfig()
                c.pos = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
                container:ClearAllPoints()
                container:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
            end,
            isEnabled = IsEnabled,
        })
    end

    return container
end

function sfui.lootrolls.ResetPosition()
    local c = GetConfig()
    c.pos = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 }
    if container then
        container:ClearAllPoints()
        container:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Tooltip Rendering (Row Full Breakdown + Button Choice Filter)
-- ─────────────────────────────────────────────────────────────────────────────
local function SortRollerList(a, b)
    local ra, rb = a.roll or -1, b.roll or -1
    if ra ~= rb then return ra > rb end
    return (a.name or "") < (b.name or "")
end

local function AppendRollersBreakdown(tip, row, filterChoice)
    if not row or not row.rollers or not next(row.rollers) then return end

    for _, c in ipairs(CHOICE_ORDER) do
        wipe(ttScratch[c])
    end

    for _, entry in pairs(row.rollers) do
        local list = entry.choice ~= nil and ttScratch[entry.choice]
        if list then
            list[#list + 1] = entry
        end
    end

    local anyAdded = false
    for _, choice in ipairs(CHOICE_ORDER) do
        if filterChoice == nil or filterChoice == choice then
            local list = ttScratch[choice]
            if #list > 0 then
                table_sort(list, SortRollerList)
                if not anyAdded then
                    if filterChoice == nil then
                        tip:AddLine(" ")
                    end
                    anyAdded = true
                end
                local col = CHOICE_COLORS[choice] or { 0.8, 0.8, 0.8 }
                tip:AddLine(CHOICE_LABELS[choice] .. ":", col[1], col[2], col[3])
                for i = 1, #list do
                    local e = list[i]
                    local playerStr = ClassColoredName(FormatRollerDisplayName(row, e), e.class)
                    if e.isSelf then
                        playerStr = playerStr .. " |cff888888(you)|r"
                    end
                    if e.isWinner then
                        playerStr = playerStr .. " |cff40e070[winner]|r"
                    end
                    if e.roll then
                        local numHex = e.isWinner and "40e070" or (e.isSelf and "ffd100" or "cccccc")
                        tip:AddLine(string_format("  |cff%s%d|r  %s", numHex, e.roll, playerStr), 1, 1, 1)
                    else
                        tip:AddLine("  " .. playerStr, 1, 1, 1)
                    end
                end
            end
        end
    end
end

local function ShowRowTooltip(row)
    local tip = GetTooltip()
    if not tip or not row then return end
    local anchor = (row.GetRight and row:GetRight() and row:GetRight() > ((UIParent:GetWidth() or 1000) * 0.5))
        and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
    tip:SetOwner(row, anchor)

    if row.rollID and not row.testMode and not row.awaiting and not row.completed and tip.SetLootRollItem then
        tip:SetLootRollItem(row.rollID)
    elseif row.link and tip.SetHyperlink then
        tip:SetHyperlink(row.link)
    else
        tip:ClearLines()
        local qc = QUALITY_COLORS[row.quality or 1] or QUALITY_COLORS[1]
        tip:AddLine(row.itemName or "loot roll", qc[1], qc[2], qc[3])
    end

    AppendRollersBreakdown(tip, row, nil)
    if IsShiftKeyDown and IsShiftKeyDown() and _G.GameTooltip_ShowCompareItem then
        _G.GameTooltip_ShowCompareItem(tip)
    end
    if row.awaiting or row.completed then
        tip:AddLine(" ")
        tip:AddLine("|cff888888right-click to dismiss|r", 0.6, 0.6, 0.6)
    end
    tip:Show()
end

local function ShowButtonTooltip(btn)
    local tip = GetTooltip()
    local row = btn and btn.row
    if not tip or not row then return end
    tip:SetOwner(btn, "ANCHOR_TOPLEFT")
    tip:ClearLines()
    local label = CHOICE_LABELS[btn.rollType] or "roll"
    local col = CHOICE_COLORS[btn.rollType] or { 1, 1, 1 }
    tip:AddLine(label, col[1], col[2], col[3])

    if btn.reason then
        local rStr = _G["LOOT_ROLL_INELIGIBLE_REASON" .. tostring(btn.reason)]
        if type(rStr) == "string" and rStr ~= "" then
            if btn.deSkill and btn.deSkill > 0 and rStr:find("%%d") then
                rStr = string_format(rStr, btn.deSkill)
            end
            tip:AddLine(rStr:lower(), 1, 0.25, 0.25, true)
        end
    end

    AppendRollersBreakdown(tip, row, btn.rollType)
    tip:Show()
end

RefreshHoverTooltip = function(targetRow)
    if not hoveredWidget then return end
    if hoveredWidget.row == targetRow then
        ShowButtonTooltip(hoveredWidget)
    elseif hoveredWidget == targetRow then
        ShowRowTooltip(targetRow)
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Row Counts, Status Display & Winner Completion
-- ─────────────────────────────────────────────────────────────────────────────
local function UpdateRowCounts(row)
    if not row or not row.rollers then return end
    local counts = row.counts
    counts[ROLL_NEED]       = 0
    counts[ROLL_GREED]      = 0
    counts[ROLL_DISENCHANT] = 0
    counts[ROLL_TRANSMOG]   = 0
    counts[ROLL_PASS]       = 0

    for _, e in pairs(row.rollers) do
        if e.choice ~= nil and counts[e.choice] ~= nil then
            counts[e.choice] = counts[e.choice] + 1
        end
    end

    for _, btn in ipairs(row.buttons) do
        if btn:IsShown() then
            local n = counts[btn.rollType] or 0
            btn.countText:SetText(n > 0 and tostring(n) or "")
        end
    end

    if row.awaiting and not row.completed then
        local best = nil
        local bestWeight = -1
        for _, e in pairs(row.rollers) do
            if e.choice and e.choice ~= ROLL_PASS then
                local w = (e.choice == ROLL_NEED and 3) or 2
                local rVal = e.roll or 0
                local score = w * 1000 + rVal
                if score > bestWeight then
                    bestWeight = score
                    best = e
                end
            end
        end
        if best then
            local cStr = ClassColoredName(FormatRollerDisplayName(row, best), best.class)
            if best.roll then
                row.statusText:SetText(string_format("%s (%d)", cStr, best.roll))
            else
                row.statusText:SetText(string_format("%s: %s", CHOICE_LABELS[best.choice] or "roll", cStr))
            end
        elseif row.selfChoice ~= nil then
            row.statusText:SetText("|cff9999aa" .. (CHOICE_LABELS[row.selfChoice] or "rolled") .. "|r")
        else
            row.statusText:SetText("|cff9999aawaiting|r")
        end
    end
end

local function AnchorTitleRightTo(row, targetFrame)
    row.title:ClearAllPoints()
    row.title:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
    if targetFrame then
        row.title:SetPoint("RIGHT", targetFrame, "LEFT", -6, 0)
    else
        row.title:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    end
end

local function LayoutRowButtons(row)
    local prev = nil
    local leftmost = nil
    -- Anchor right-to-left: pass <- greed/tmog <- de <- need
    for i = #row.buttons, 1, -1 do
        local btn = row.buttons[i]
        if btn._offered then
            btn:ClearAllPoints()
            if prev then
                btn:SetPoint("RIGHT", prev, "LEFT", -2, 0)
            else
                btn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
            end
            btn:Show()
            prev = btn
            leftmost = btn
        else
            btn:Hide()
        end
    end
    row.leftmostButton = leftmost
    row.timeText:ClearAllPoints()
    if leftmost then
        row.timeText:SetPoint("RIGHT", leftmost, "LEFT", -5, 0)
        AnchorTitleRightTo(row, row.timeText)
    else
        row.timeText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        AnchorTitleRightTo(row, row.timeText)
    end
end

local function SetRowAwaiting(row, selfChoice)
    if not row or row.completed then return end
    row.awaiting = true
    row.awaitUntil = GetTime() + AWAIT_TIMEOUT
    if selfChoice ~= nil then
        row.selfChoice = selfChoice
    end
    for _, btn in ipairs(row.buttons) do
        btn:Hide()
    end
    row.timeText:Hide()
    row.timerFill:SetValue(0)
    row.timerStrip:SetValue(0)
    row.statusText:Show()
    AnchorTitleRightTo(row, row.statusText)
    UpdateRowCounts(row)
    RefreshHoverTooltip(row)
end

local function CompleteRoll(row, winnerName, winnerClass, winnerChoice, winnerRoll, isSelf, allPassed, winnerGUID)
    if not row or row.completed then return end
    row.completed = true
    row.awaiting = false

    for _, btn in ipairs(row.buttons) do
        btn:Hide()
    end
    row.timeText:Hide()
    row.timerFill:SetValue(0)
    row.timerStrip:SetValue(0)
    row.statusText:Show()
    AnchorTitleRightTo(row, row.statusText)

    local winEntry = nil
    if not allPassed then
        winEntry = AcquireOrUpdateRoller(row, winnerName, winnerClass, winnerChoice, winnerRoll, true, isSelf, winnerGUID)
    end
    if winEntry then
        row.winnerName = FormatRollerDisplayName(row, winEntry)
        winnerChoice = (winnerChoice ~= nil) and winnerChoice or winEntry.choice
        winnerRoll   = winnerRoll or winEntry.roll
        winnerClass  = winEntry.class or winnerClass
        isSelf       = isSelf or winEntry.isSelf
    end

    if allPassed or not winEntry then
        row.statusText:SetText("|cff888888all passed|r")
    else
        local display = ClassColoredName(row.winnerName, winnerClass)
        if winnerRoll then
            row.statusText:SetText(string_format("%s |cff40e070(%d)|r", display, winnerRoll))
        elseif winnerChoice ~= nil and CHOICE_LABELS[winnerChoice] then
            row.statusText:SetText(string_format("%s |cff888888(%s)|r", display, CHOICE_LABELS[winnerChoice]))
        else
            row.statusText:SetText(display)
        end
    end

    local cfg = GetConfig()
    local holdSec = isSelf and (cfg.expireWon or 10) or (cfg.expireLost or 6)
    row.expireAt = GetTime() + holdSec
    row.fadingOut = false
    row.fadeStart = nil
    RefreshHoverTooltip(row)
end

local function SetRollButtonState(btn, enabled, reason, deSkill)
    btn.reason = reason
    btn.deSkill = deSkill
    if enabled then
        btn:Enable()
        btn:SetAlpha(1.0)
        if btn.texObj and btn.texObj.SetDesaturated then
            btn.texObj:SetDesaturated(false)
        end
    else
        btn:Disable()
        btn:SetAlpha(0.32)
        if btn.texObj and btn.texObj.SetDesaturated then
            btn.texObj:SetDesaturated(true)
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Row Pool & Construction
-- ─────────────────────────────────────────────────────────────────────────────
local function HandleTestButtonClick(row, rollType)
    local myName = (_G.UnitName and _G.UnitName("player")) or "player"
    local myClass = "MAGE"
    if _G.UnitClass then
        local _, cf = _G.UnitClass("player")
        if cf and not issecretvalue(cf) then myClass = cf end
    end
    local myRoll = (rollType ~= ROLL_PASS) and 88 or nil
    AcquireOrUpdateRoller(row, myName, myClass, rollType, myRoll, false, true)
    UpdateRowCounts(row)
    SetRowAwaiting(row, rollType)

    if _G.C_Timer and type(_G.C_Timer.After) == "function" then
        local token = row.instanceToken
        _G.C_Timer.After(1.5, function()
            if not row:IsShown() or row.instanceToken ~= token or row.completed then return end
            if rollType == ROLL_PASS then
                CompleteRoll(row, "Partypal", "PALADIN", ROLL_NEED, 92, false, false)
            else
                CompleteRoll(row, myName, myClass, rollType, 88, true, false)
            end
        end)
    end
end

local function CreateRollButton(row, rollType, texturePath)
    local cfg = GetConfig()
    local rowH = cfg.rowHeight or 34
    local sz = math_min(22, math_max(18, rowH - 12))

    local btn = CreateFrame("Button", nil, row)
    btn:SetSize(sz, sz)
    btn:SetFrameLevel((row:GetFrameLevel() or 1) + 4)
    btn:EnableMouse(true)
    if btn.SetMotionScriptsWhileDisabled then
        btn:SetMotionScriptsWhileDisabled(true)
    end
    btn.row = row
    btn.rollType = rollType

    local tex = btn:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints(btn)
    tex:SetTexture(texturePath)
    btn.texObj = tex

    local hi = btn:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints(btn)
    hi:SetTexture(texturePath)
    hi:SetBlendMode("ADD")
    hi:SetAlpha(0.55)
    btn.hiObj = hi

    local cnt = btn:CreateFontString(nil, "OVERLAY")
    local fFile = GetFont(11)
    cnt:SetFont(fFile, 11, "OUTLINE")
    cnt:SetPoint("CENTER", btn, "CENTER", 0, 0)
    cnt:SetTextColor(1, 1, 1, 1)
    btn.countText = cnt

    btn:SetScript("OnEnter", function(self)
        row.isPaused = true
        hoveredWidget = self
        ShowButtonTooltip(self)
    end)
    btn:SetScript("OnLeave", function()
        row.isPaused = false
        hoveredWidget = nil
        local tip = GetTooltip()
        if tip and tip.Hide then tip:Hide() end
    end)
    btn:SetScript("OnClick", function(self)
        local r = self.row
        if not r then return end
        if r.testMode then
            HandleTestButtonClick(r, self.rollType)
            return
        end
        if _G.RollOnLoot and r.rollID then
            _G.RollOnLoot(r.rollID, self.rollType)
        end
    end)

    return btn
end

local function ReleaseRow(row)
    if not row then return end
    if hoveredWidget == row or (hoveredWidget and hoveredWidget.row == row) then
        hoveredWidget = nil
        local tip = GetTooltip()
        if tip and tip.Hide then tip:Hide() end
    end

    if row.rollID and rollsByID[row.rollID] == row then
        rollsByID[row.rollID] = nil
    end
    if row.dropKey and dropKeyToRoll[row.dropKey] == row then
        dropKeyToRoll[row.dropKey] = nil
    end

    for i = #activeRolls, 1, -1 do
        if activeRolls[i] == row then
            table_remove(activeRolls, i)
            break
        end
    end

    ReleaseRollers(row)
    row:Hide()
    row:SetAlpha(1)
    row.statusText:SetText("")
    row.rollID = nil
    row.itemID = nil
    row.link = nil
    row.itemName = nil
    row.quality = nil
    row.duration = nil
    row.expires = nil
    row.lastSyncTime = nil
    row.dropKey = nil
    row.awaiting = false
    row.awaitUntil = nil
    row.completed = false
    row.expireAt = nil
    row.fadingOut = false
    row.fadeStart = nil
    row.isPaused = false
    row.testMode = false
    row.selfChoice = nil
    row.winnerName = nil
    row.instanceToken = (row.instanceToken or 0) + 1

    table_insert(rowPool, row)
    UpdateLayout()
    SyncActiveListeners()
end

local function CreateRowFrame(parent)
    local cfg = GetConfig()
    local width = cfg.width or 330
    local rowH = cfg.rowHeight or 34
    local iconSize = math_max(18, rowH - 6)
    local barTex = GetBarTexture()

    local row = CreateFrame("Button", nil, parent, "BackdropTemplate")
    row:SetSize(width, rowH)
    row:EnableMouse(true)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:RegisterForDrag("LeftButton")

    local mult = sfui.pixelScale or 1
    if row.SetBackdrop then
        row:SetBackdrop({
            bgFile   = [[Interface\Buttons\WHITE8x8]],
            edgeFile = [[Interface\Buttons\WHITE8x8]],
            edgeSize = mult,
        })
        row:SetBackdropColor(0, 0, 0, 0.55)
        row:SetBackdropBorderColor(0, 0, 0, 0.55)
    end

    local cardBg = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    cardBg:Hide()
    row.cardBg = cardBg

    local timerFill = CreateFrame("StatusBar", nil, row)
    timerFill:SetPoint("TOPLEFT", row, "TOPLEFT", 1, -1)
    timerFill:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -1, 1)
    timerFill:SetFrameLevel((row:GetFrameLevel() or 1) + 1)
    timerFill:SetStatusBarTexture(barTex)
    timerFill:SetStatusBarColor(1, 1, 1, 0.22)
    timerFill:SetMinMaxValues(0, 1)
    timerFill:SetValue(1)
    row.timerFill = timerFill

    local timerStrip = CreateFrame("StatusBar", nil, row)
    timerStrip:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 1, 1)
    timerStrip:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -1, 1)
    timerStrip:SetHeight(2)
    timerStrip:SetFrameLevel((row:GetFrameLevel() or 1) + 3)
    timerStrip:SetStatusBarTexture(barTex)
    timerStrip:SetStatusBarColor(1, 1, 1, 0.90)
    timerStrip:SetMinMaxValues(0, 1)
    timerStrip:SetValue(1)
    row.timerStrip = timerStrip

    local accent = row:CreateTexture(nil, "ARTWORK", nil, 2)
    accent:SetWidth(3)
    accent:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    accent:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    accent:SetColorTexture(1, 1, 1, 1)
    row.accent = accent

    local iconSlot = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    iconSlot:Hide()
    row.iconSlot = iconSlot

    local icon = row:CreateTexture(nil, "ARTWORK", nil, 1)
    icon:SetSize(iconSize, iconSize)
    icon:SetPoint("LEFT", row, "LEFT", 6, 0)
    if common.set_square_icon_coords then
        common.set_square_icon_coords(icon)
    end
    row.icon = icon

    local iconBorder = row:CreateTexture(nil, "OVERLAY", nil, 1)
    iconBorder:Hide()
    row.iconBorder = iconBorder

    local hoverOverlay = row:CreateTexture(nil, "OVERLAY", nil, 2)
    hoverOverlay:SetAllPoints(row)
    hoverOverlay:Hide()
    row.hoverOverlay = hoverOverlay

    local f10 = GetFont(10)
    local bopTag = row:CreateFontString(nil, "OVERLAY")
    bopTag:SetFont(f10, 9, "OUTLINE")
    bopTag:SetPoint("BOTTOM", icon, "BOTTOM", 0, 1)
    bopTag:SetTextColor(1, 0.35, 0.25, 1)
    row.bopTag = bopTag

    local countTag = row:CreateFontString(nil, "OVERLAY")
    countTag:SetFont(f10, 10, "OUTLINE")
    countTag:SetPoint("TOPRIGHT", icon, "TOPRIGHT", -1, -1)
    countTag:SetTextColor(1, 1, 1, 1)
    row.countTag = countTag

    local needBtn  = CreateRollButton(row, ROLL_NEED,       [[Interface\Buttons\UI-GroupLoot-Dice-Up]])
    local greedBtn = CreateRollButton(row, ROLL_GREED,      [[Interface\Buttons\UI-GroupLoot-Coin-Up]])
    local deBtn    = CreateRollButton(row, ROLL_DISENCHANT, [[Interface\Buttons\UI-GroupLoot-DE-Up]])
    local tmogBtn  = CreateRollButton(row, ROLL_TRANSMOG,   [[Interface\MINIMAP\TRACKING\Transmogrifier]])
    local passBtn  = CreateRollButton(row, ROLL_PASS,       [[Interface\Buttons\UI-GroupLoot-Pass-Up]])

    row.needBtn    = needBtn
    row.greedBtn   = greedBtn
    row.deBtn      = deBtn
    row.tmogBtn    = tmogBtn
    row.passBtn    = passBtn
    row.buttons    = { needBtn, greedBtn, deBtn, tmogBtn, passBtn }

    local f11 = GetFont(11)
    local timeText = row:CreateFontString(nil, "OVERLAY")
    timeText:SetFont(f11, 11, "")
    timeText:SetJustifyH("RIGHT")
    timeText:SetTextColor(0.80, 0.80, 0.85, 1)
    row.timeText = timeText

    local statusText = row:CreateFontString(nil, "OVERLAY")
    statusText:SetFont(f11, 11, "")
    statusText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    statusText:SetJustifyH("RIGHT")
    statusText:SetWordWrap(false)
    statusText:Hide()
    row.statusText = statusText

    local f12 = GetFont(12)
    local title = row:CreateFontString(nil, "OVERLAY")
    title:SetFont(f12, 12, "")
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    row.title = title

    row.rollers = {}
    row.counts  = {}

    row:SetScript("OnEnter", function(self)
        self.isPaused = true
        hoveredWidget = self
        if self.hoverOverlay and self.lootfeedStyle == "outfit_card" then
            self.hoverOverlay:Show()
        end
        ShowRowTooltip(self)
    end)

    row:SetScript("OnLeave", function(self)
        self.isPaused = false
        if hoveredWidget == self then
            hoveredWidget = nil
        end
        if self.hoverOverlay then
            self.hoverOverlay:Hide()
        end
        local tip = GetTooltip()
        if tip and tip.Hide then tip:Hide() end
    end)

    row:SetScript("OnDragStart", function(self)
        if IsAltKeyDown and IsAltKeyDown() and container and (not InCombatLockdown or not InCombatLockdown()) then
            container:StartMoving()
            self._dragging = true
        end
    end)

    row:SetScript("OnDragStop", function(self)
        if self._dragging and container then
            self._dragging = false
            container:StopMovingOrSizing()
            local point, _, relPoint, x, y = container:GetPoint()
            local c = GetConfig()
            c.pos = c.pos or {}
            c.pos.point = point or "CENTER"
            c.pos.relativePoint = relPoint or "CENTER"
            c.pos.x = math_floor((x or 0) + 0.5)
            c.pos.y = math_floor((y or 0) + 0.5)
        end
    end)

    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if self.awaiting or self.completed or self.testMode then
                ReleaseRow(self)
            end
            return
        end
        if not self.link then return end
        if IsShiftKeyDown and IsShiftKeyDown() then
            if common.insert_link_to_chat then
                common.insert_link_to_chat(self.link)
            elseif _G.ChatEdit_InsertLink then
                _G.ChatEdit_InsertLink(self.link)
            end
        elseif IsControlKeyDown and IsControlKeyDown() and _G.DressUpLink then
            _G.DressUpLink(self.link)
        end
    end)

    row.instanceToken = 0
    row.awaiting      = false
    row.completed     = false
    row.fadingOut     = false
    row.isPaused      = false
    row.testMode      = false
    return row
end

local function AcquireRow()
    local root = EnsureContainer()
    local row = table_remove(rowPool)
    if not row then
        row = CreateRowFrame(root)
    else
        local cfg = GetConfig()
        row:SetSize(cfg.width or 330, cfg.rowHeight or 34)
    end
    row.instanceToken = (row.instanceToken or 0) + 1
    row:SetAlpha(1)
    row:Show()
    return row
end

UpdateLayout = function()
    if not container then return end
    local cfg = GetConfig()
    local growDown = (cfg.growDirection == "DOWN")
    local rowH = cfg.rowHeight or 34
    local w = cfg.width or 330

    container:SetSize(w, rowH)
    for idx, row in ipairs(activeRolls) do
        row:ClearAllPoints()
        row:SetWidth(w)
        row:SetHeight(rowH)
        local yOff = (idx - 1) * (rowH + ROW_SPACING)
        if growDown then
            row:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -yOff)
        else
            row:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", 0, yOff)
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Active-Only Timer Loop & CHAT_MSG_LOOT Roll Parser
-- ─────────────────────────────────────────────────────────────────────────────
local chatPatterns = nil

local function StripLootHistoryFromFormat(fmt)
    if type(fmt) ~= "string" then return nil end
    local s, e = fmt:find("|HlootHistory:.-|h.-|h:?%s*")
    if not s then
        return string_match(fmt, "^%s*(.-)%s*$") or fmt
    end
    local tagPos = tonumber(fmt:sub(s, e):match("%%(%d+)%$"))
    local rest = fmt:sub(1, s - 1) .. fmt:sub(e + 1)
    if tagPos then
        rest = string_gsub(rest, "%%(%d+)%$", function(posStr)
            local pos = tonumber(posStr)
            return "%" .. ((pos and pos > tagPos) and (pos - 1) or pos) .. "$"
        end)
    end
    return string_match(rest, "^%s*(.-)%s*$") or rest
end

local function FormatGlobalToPattern(globalName, defaultPattern, action, choice, isSelf)
    local fmt = StripLootHistoryFromFormat(_G[globalName])
    if fmt and not issecretvalue(fmt) and type(fmt) == "string" and fmt ~= "" then
        local pat = fmt
        -- Normalize positional (%1$s / %2$d) and sequential (%s / %d) placeholders before escaping
        pat = string_gsub(pat, "%%(%d+)%$([sd])", function(_, kind)
            return (kind == "d") and "__SFUI_NUM__" or "__SFUI_STR__"
        end)
        pat = string_gsub(pat, "%%([sd])", function(kind)
            return (kind == "d") and "__SFUI_NUM__" or "__SFUI_STR__"
        end)
        pat = string_gsub(pat, "([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        pat = string_gsub(pat, "__SFUI_STR__", "(.-)")
        pat = string_gsub(pat, "__SFUI_NUM__", "(%%d+)")
        return {
            pattern = "^" .. pat .. "$",
            action  = action,
            choice  = choice,
            isSelf  = isSelf,
        }
    end
    return {
        pattern = defaultPattern,
        action  = action,
        choice  = choice,
        isSelf  = isSelf,
    }
end

local function EnsureChatPatterns()
    if chatPatterns then return chatPatterns end
    chatPatterns = {
        FormatGlobalToPattern("LOOT_ROLL_ALL_PASSED",               "^Everyone passed on: (.-)$",                              "allpass", ROLL_PASS,       false),
        FormatGlobalToPattern("LOOT_ROLL_PASSED_SELF_AUTO",         "^You automatically passed on: (.+)$",                      "select",  ROLL_PASS,       true),
        FormatGlobalToPattern("LOOT_ROLL_PASSED_AUTO",              "^(.-) automatically passed on: (.+)$",                     "select",  ROLL_PASS,       false),
        FormatGlobalToPattern("LOOT_ROLL_PASSED_AUTO_FEMALE",       "^(.-) automatically passed on: (.+)$",                     "select",  ROLL_PASS,       false),
        FormatGlobalToPattern("LOOT_ROLL_NEED_SELF",                "^You have selected Need for: (.-)$",                       "select",  ROLL_NEED,       true),
        FormatGlobalToPattern("LOOT_ROLL_GREED_SELF",               "^You have selected Greed for: (.-)$",                      "select",  ROLL_GREED,      true),
        FormatGlobalToPattern("LOOT_ROLL_DISENCHANT_SELF",          "^You have selected Disenchant for: (.-)$",                 "select",  ROLL_DISENCHANT, true),
        FormatGlobalToPattern("LOOT_ROLL_TRANSMOG_SELF",            "^You have selected Transmog for: (.-)$",                   "select",  ROLL_TRANSMOG,   true),
        FormatGlobalToPattern("LOOT_ROLL_PASSED_SELF",              "^You passed on: (.-)$",                                    "select",  ROLL_PASS,       true),
        FormatGlobalToPattern("LOOT_ROLL_NEED",                     "^(.-) has selected Need for: (.-)$",                       "select",  ROLL_NEED,       false),
        FormatGlobalToPattern("LOOT_ROLL_GREED",                    "^(.-) has selected Greed for: (.-)$",                      "select",  ROLL_GREED,      false),
        FormatGlobalToPattern("LOOT_ROLL_DISENCHANT",               "^(.-) has selected Disenchant for: (.-)$",                 "select",  ROLL_DISENCHANT, false),
        FormatGlobalToPattern("LOOT_ROLL_TRANSMOG",                 "^(.-) has selected Transmog for: (.-)$",                   "select",  ROLL_TRANSMOG,   false),
        FormatGlobalToPattern("LOOT_ROLL_PASSED",                   "^(.-) passed on: (.-)$",                                   "select",  ROLL_PASS,       false),
        FormatGlobalToPattern("LOOT_ROLL_ROLLED_NEED_ROLE_BONUS",   "^Need Roll %- (%d+) for (.-) by (.-)$",                   "roll",    ROLL_NEED,       false),
        FormatGlobalToPattern("LOOT_ROLL_ROLLED_NEED",              "^Need Roll %- (%d+) for (.-) by (.-)$",                   "roll",    ROLL_NEED,       false),
        FormatGlobalToPattern("LOOT_ROLL_ROLLED_GREED",             "^Greed Roll %- (%d+) for (.-) by (.-)$",                  "roll",    ROLL_GREED,      false),
        FormatGlobalToPattern("LOOT_ROLL_ROLLED_DE",                "^Disenchant Roll %- (%d+) for (.-) by (.-)$",             "roll",    ROLL_DISENCHANT, false),
        FormatGlobalToPattern("LOOT_ROLL_ROLLED_TRANSMOG",          "^Transmog Roll %- (%d+) for (.-) by (.-)$",              "roll",    ROLL_TRANSMOG,   false),
        FormatGlobalToPattern("LOOT_ROLL_YOU_WON_NO_SPAM_NEED",     "^You won: (.-) %(Need %- (%d+)%)$",                       "won",     ROLL_NEED,       true),
        FormatGlobalToPattern("LOOT_ROLL_YOU_WON_NO_SPAM_GREED",    "^You won: (.-) %(Greed %- (%d+)%)$",                      "won",     ROLL_GREED,      true),
        FormatGlobalToPattern("LOOT_ROLL_YOU_WON_NO_SPAM_DE",       "^You won: (.-) %(Disenchant %- (%d+)%)$",                 "won",     ROLL_DISENCHANT, true),
        FormatGlobalToPattern("LOOT_ROLL_YOU_WON_NO_SPAM_TRANSMOG", "^You won: (.-) %(Transmog %- (%d+)%)$",                   "won",     ROLL_TRANSMOG,   true),
        FormatGlobalToPattern("LOOT_ROLL_YOU_WON",                  "^You won: (.-)$",                                          "won",     nil,             true),
        FormatGlobalToPattern("LOOT_ROLL_WON_NO_SPAM_NEED",         "^(.-) won: (.-) %(Need %- (%d+)%)$",                      "won",     ROLL_NEED,       false),
        FormatGlobalToPattern("LOOT_ROLL_WON_NO_SPAM_GREED",        "^(.-) won: (.-) %(Greed %- (%d+)%)$",                     "won",     ROLL_GREED,      false),
        FormatGlobalToPattern("LOOT_ROLL_WON_NO_SPAM_DE",           "^(.-) won: (.-) %(Disenchant %- (%d+)%)$",                "won",     ROLL_DISENCHANT, false),
        FormatGlobalToPattern("LOOT_ROLL_WON_NO_SPAM_TRANSMOG",     "^(.-) won: (.-) %(Transmog %- (%d+)%)$",                  "won",     ROLL_TRANSMOG,   false),
        FormatGlobalToPattern("LOOT_ROLL_WON",                      "^(.-) won: (.-)$",                                         "won",     nil,             false),
    }
    return chatPatterns
end

local function FindLiveRowByItemID(itemID, allowCompleted)
    if not itemID then return nil end
    for i = 1, #activeRolls do
        local row = activeRolls[i]
        if row.itemID == itemID and (allowCompleted or not row.completed) then
            return row
        end
    end
    return nil
end

local function HandleLootRollChatMsg(_, msg)
    if type(msg) ~= "string" or issecretvalue(msg) or #activeRolls == 0 then return end
    if not msg:find("|Hitem:", 1, true) then return end

    local itemID = ItemIDFromLink(msg)
    if not itemID then return end

    -- Strip embedded |HlootHistory:<id>|h[Loot]|h tags before pattern matching so the
    -- numeric lootHistory ID can never be captured in place of a player name.
    local cleanMsg = string_gsub(msg, "|HlootHistory:[^|]*|h.-|h:?%s*", "")
    cleanMsg = TrimString(cleanMsg)

    local patterns = EnsureChatPatterns()
    for i = 1, #patterns do
        local rule = patterns[i]
        local c1, c2, c3, c4 = string_match(cleanMsg, rule.pattern)
        if c1 then
            local row = FindLiveRowByItemID(itemID, false)
            if not row then return end

            if rule.action == "allpass" then
                CompleteRoll(row, nil, nil, ROLL_PASS, nil, false, true)
                return
            end

            local playerFirst, playerSurname, rollVal
            local rawCaps = { c1, c2, c3, c4 }
            for idx = 1, 4 do
                local val = rawCaps[idx]
                if val and not val:find("|Hitem:", 1, true) then
                    if string_match(val, "^%d+$") then
                        rollVal = rollVal or tonumber(val)
                    else
                        local f, s = ParsePlayerName(val)
                        if f then
                            playerFirst = f
                            playerSurname = s
                        end
                    end
                end
            end

            local sep = GetSurnameSeparator()
            local player = playerFirst and (playerSurname and (playerFirst .. sep .. playerSurname) or playerFirst) or nil
            local isSelf = (rule.isSelf == true) or (playerFirst and playerFirst:lower() == "you") or false

            local myFirst, mySurname = GetUnitNameParts("player")
            local myGUID = _G.UnitGUID and _G.UnitGUID("player") or nil
            if issecretvalue(myGUID) or type(myGUID) ~= "string" or myGUID == "" then myGUID = nil end

            if not isSelf and playerFirst and myFirst and playerFirst:lower() == myFirst:lower() then
                if not playerSurname or not mySurname or playerSurname:lower() == mySurname:lower() then
                    isSelf = true
                end
            end

            local uGUID, _, _, uClass, uIsSelf = ResolveGroupMember(player, isSelf and myGUID or nil)
            if uIsSelf then isSelf = true end

            if isSelf then
                if myFirst then
                    player = mySurname and (myFirst .. sep .. mySurname) or myFirst
                elseif not player or (playerFirst and playerFirst:lower() == "you") then
                    player = "player"
                end
                uGUID = uGUID or myGUID
            end
            if not player or player == "" then return end

            local cls = uClass or ResolveGroupMemberClass(player, uGUID)
            if rule.action == "won" then
                CompleteRoll(row, player, cls, rule.choice, rollVal, isSelf, false, uGUID)
            else
                AcquireOrUpdateRoller(row, player, cls, rule.choice, rollVal, false, isSelf, uGUID)
                UpdateRowCounts(row)
                RefreshHoverTooltip(row)
            end
            return
        end
    end
end

OnTickerUpdate = function(arg1, arg2)
    local elapsed = (type(arg1) == "number" and arg1) or (type(arg2) == "number" and arg2) or 0
    local count = #activeRolls
    if count == 0 then return end
    local now = GetTime()

    for i = count, 1, -1 do
        local row = activeRolls[i]
        if row.fadingOut then
            if row.isPaused then
                row.fadeStart = now
                row:SetAlpha(1)
            else
                local dt = now - (row.fadeStart or now)
                local alpha = 1 - (dt / FADE_DURATION)
                if alpha <= 0 then
                    ReleaseRow(row)
                else
                    row:SetAlpha(alpha)
                end
            end
        elseif row.completed then
            if row.isPaused then
                local cfg = GetConfig()
                row.expireAt = math_max(row.expireAt or 0, now + math_min(2, (cfg.expireLost or 6)))
            elseif now >= (row.expireAt or 0) then
                row.fadingOut = true
                row.fadeStart = now
            end
        elseif row.awaiting then
            if now >= (row.awaitUntil or 0) then
                row.fadingOut = true
                row.fadeStart = now
            end
        else
            -- Active rolling countdown
            row.lastSyncTime = (row.lastSyncTime or 0) + elapsed
            if not row.testMode and row.rollID and row.lastSyncTime >= COUNTDOWN_RESYNC_SEC and _G.GetLootRollTimeLeft then
                row.lastSyncTime = 0
                local tl = _G.GetLootRollTimeLeft(row.rollID)
                if type(tl) == "number" and not issecretvalue(tl) and tl >= 0 then
                    row.expires = now + (tl / 1000)
                end
            end

            local remaining = (row.expires or now) - now
            if remaining <= 0 then
                row.timerFill:SetValue(0)
                row.timerStrip:SetValue(0)
                row.timeText:SetText("0s")
                SetRowAwaiting(row, row.selfChoice)
            else
                local dur = row.duration or 60
                local frac = math_max(0, math_min(1, remaining / dur))
                row.timerFill:SetValue(frac)
                row.timerStrip:SetValue(frac)
                row.timeText:SetText(string_format("%ds", math_floor(remaining + 0.5)))
                if frac <= 0.15 then
                    row.timerStrip:SetStatusBarColor(1, 0.28, 0.22, 0.95)
                end
            end
        end
    end
end

SyncActiveListeners = function()
    local active = (#activeRolls > 0)
    if sfui.events and sfui.events.RegisterUpdate and sfui.events.UnregisterUpdate then
        if active and not tickerActive then
            tickerActive = true
            sfui.events.RegisterUpdate("SfuiLootRolls", 0.05, OnTickerUpdate)
        elseif not active and tickerActive then
            tickerActive = false
            sfui.events.UnregisterUpdate("SfuiLootRolls")
        end
    elseif container then
        tickerActive = active
        container:SetScript("OnUpdate", active and OnTickerUpdate or nil)
    end
    if sfui.events and sfui.events.RegisterEvent then
        if active and not chatListenerActive then
            chatListenerActive = true
            sfui.events.RegisterEvent("CHAT_MSG_LOOT", HandleLootRollChatMsg)
        elseif not active and chatListenerActive and sfui.events.UnregisterEvent then
            chatListenerActive = false
            sfui.events.UnregisterEvent("CHAT_MSG_LOOT", HandleLootRollChatMsg)
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Start / Cancel / Recover Loot Rolls
-- ─────────────────────────────────────────────────────────────────────────────
local function SpawnRollRow(opts)
    local row = AcquireRow()
    row.rollID   = opts.rollID
    row.itemID   = opts.itemID
    row.link     = opts.link
    row.itemName = opts.name
    row.quality  = opts.quality or 1
    row.duration = math_max(1, opts.duration or 60)
    row.expires  = GetTime() + math_max(1, opts.remaining or row.duration)
    row.testMode = opts.testMode and true or false
    row.lastSyncTime = 0

    if opts.rollID then
        rollsByID[opts.rollID] = row
    end

    local qCol = QUALITY_COLORS[row.quality] or QUALITY_COLORS[1]
    row.icon:SetTexture(opts.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
    row.title:SetText(row.itemName or "item")
    row.title:SetTextColor(qCol[1], qCol[2], qCol[3], 1)

    row.bopTag:SetText(opts.bop and "bop" or "")
    row.countTag:SetText((opts.count and opts.count > 1) and tostring(opts.count) or "")

    row.timerFill:SetStatusBarTexture(GetBarTexture())
    row.timerFill:SetStatusBarColor(qCol[1], qCol[2], qCol[3], 0.20)
    row.timerFill:SetMinMaxValues(0, 1)
    row.timerFill:SetValue(math_min(1, (row.expires - GetTime()) / row.duration))

    row.timerStrip:SetStatusBarTexture(GetBarTexture())
    row.timerStrip:SetStatusBarColor(qCol[1], qCol[2], qCol[3], 0.90)
    row.timerStrip:SetMinMaxValues(0, 1)
    row.timerStrip:SetValue(math_min(1, (row.expires - GetTime()) / row.duration))

    row.needBtn._offered  = true
    row.greedBtn._offered = not (opts.canTransmog and not opts.canGreed)
    row.deBtn._offered    = (opts.canDisenchant == true)
    row.tmogBtn._offered  = (opts.canTransmog == true)
    row.passBtn._offered  = true

    SetRollButtonState(row.needBtn,  opts.canNeed ~= false, opts.reasonNeed, nil)
    SetRollButtonState(row.greedBtn, opts.canGreed ~= false, opts.reasonGreed, nil)
    SetRollButtonState(row.deBtn,    opts.canDisenchant == true, opts.reasonDE, opts.deSkill)
    SetRollButtonState(row.tmogBtn,  opts.canTransmog == true, nil, nil)
    SetRollButtonState(row.passBtn,  true, nil, nil)

    row.statusText:Hide()
    row.timeText:Show()
    LayoutRowButtons(row)
    UpdateRowCounts(row)

    if theme and theme.ApplyLootfeedRowStyle then
        theme.ApplyLootfeedRowStyle(row, qCol, row.quality, false)
    elseif row.accent then
        row.accent:SetColorTexture(qCol[1], qCol[2], qCol[3], 1)
    end

    table_insert(activeRolls, row)
    UpdateLayout()
    SyncActiveListeners()
    return row
end

local function OnStartLootRoll(rollID, rollTime)
    if not IsEnabled() or not rollID then return end
    if rollsByID[rollID] then return end
    if not _G.GetLootRollItemInfo or not _G.GetLootRollItemLink then return end

    local timeLeft = _G.GetLootRollTimeLeft and _G.GetLootRollTimeLeft(rollID) or nil
    if type(timeLeft) == "number" and not issecretvalue(timeLeft) and timeLeft <= 0 then
        return
    end

    local texture, name, count, quality, bop, canNeed, canGreed, canDisenchant,
        reasonNeed, reasonGreed, reasonDE, deSkill, canTransmog = _G.GetLootRollItemInfo(rollID)
    local link = _G.GetLootRollItemLink(rollID)
    local itemID = ItemIDFromLink(link)

    if not name or issecretvalue(name) then
        if itemID and pendingLoads[rollID] ~= itemID and _G.C_Item and _G.C_Item.RequestLoadItemDataByID then
            pendingLoads[rollID] = itemID
            _G.C_Item.RequestLoadItemDataByID(itemID)
        end
        return
    end
    pendingLoads[rollID] = nil

    if issecretvalue(quality) then quality = 1 end
    if issecretvalue(count) then count = 1 end
    if issecretvalue(bop) then bop = false end

    local totalMs = (type(rollTime) == "number" and not issecretvalue(rollTime) and rollTime > 0) and rollTime or nil
    if not totalMs and _G.C_Loot and _G.C_Loot.GetLootRollDuration then
        local d = _G.C_Loot.GetLootRollDuration(rollID)
        if type(d) == "number" and not issecretvalue(d) and d > 0 then totalMs = d end
    end
    local remMs = (type(timeLeft) == "number" and not issecretvalue(timeLeft) and timeLeft > 0) and timeLeft or totalMs or 60000
    totalMs = math_max(remMs, totalMs or ((quality == 2) and 60000 or 180000))

    SpawnRollRow({
        rollID        = rollID,
        itemID        = itemID,
        link          = (not issecretvalue(link)) and link or nil,
        name          = name,
        texture       = (not issecretvalue(texture)) and texture or nil,
        count         = count,
        quality       = quality,
        bop           = bop,
        canNeed       = canNeed,
        canGreed      = canGreed,
        canDisenchant = canDisenchant,
        canTransmog   = canTransmog,
        reasonNeed    = (reasonNeed and reasonNeed ~= 0) and reasonNeed or nil,
        reasonGreed   = (reasonGreed and reasonGreed ~= 0) and reasonGreed or nil,
        reasonDE      = (reasonDE and reasonDE ~= 0) and reasonDE or nil,
        deSkill       = deSkill,
        duration      = totalMs / 1000,
        remaining     = remMs / 1000,
    })
end

local function OnCancelLootRoll(rollID)
    pendingLoads[rollID] = nil
    local row = rollsByID[rollID]
    if row and not row.completed then
        SetRowAwaiting(row, row.selfChoice)
    end
end

local function OnCancelAllLootRolls()
    wipe(pendingLoads)
    for i = #activeRolls, 1, -1 do
        ReleaseRow(activeRolls[i])
    end
end

local function RecoverActiveRolls()
    if not IsEnabled() or not _G.GetActiveLootRollIDs then return end
    local ids = _G.GetActiveLootRollIDs()
    if type(ids) ~= "table" then return end
    for _, rollID in ipairs(ids) do
        local dur = (_G.C_Loot and _G.C_Loot.GetLootRollDuration) and _G.C_Loot.GetLootRollDuration(rollID) or nil
        OnStartLootRoll(rollID, dur)
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  C_LootHistory Integration (Encounter Boss Drops)
-- ─────────────────────────────────────────────────────────────────────────────
local function DropKey(encounterID, lootListKey)
    return (encounterID or 0) * 100000 + (lootListKey or 0)
end

local function ResolveDropRow(encounterID, lootListKey, hyperlink)
    local key = DropKey(encounterID, lootListKey)
    local cached = dropKeyToRoll[key]
    if cached and (rollsByID[cached.rollID] == cached) then
        return cached
    end

    local wantID = ItemIDFromLink(hyperlink)
    if not wantID then return nil end
    local best = nil
    for i = 1, #activeRolls do
        local row = activeRolls[i]
        if not row.dropKey and not row.completed and row.itemID == wantID then
            if not best or (row.rollID or 0) < (best.rollID or 0) then
                best = row
            end
        end
    end
    if best then
        best.dropKey = key
        dropKeyToRoll[key] = best
    end
    return best
end

local function OnLootHistoryUpdateDrop(encounterID, lootListKey)
    local lh = _G.C_LootHistory
    if not lh or type(lh.GetSortedInfoForDrop) ~= "function" then return end
    local drop = lh.GetSortedInfoForDrop(encounterID, lootListKey)
    if type(drop) ~= "table" or issecretvalue(drop) then return end

    local done = (drop.winner ~= nil) or (drop.allPassed == true)
    local row = ResolveDropRow(encounterID, lootListKey, drop.itemHyperlink)
    if not row or row.completed then return end

    if type(drop.rollInfos) == "table" and RETAIL_STATE_TO_CHOICE then
        for _, info in ipairs(drop.rollInfos) do
            if type(info) == "table" and not issecretvalue(info)
                and not issecretvalue(info.playerName) and not issecretvalue(info.playerClass)
            then
                local choice = RETAIL_STATE_TO_CHOICE[info.state]
                local rNum = (info.roll ~= nil and not issecretvalue(info.roll)) and info.roll or nil
                local pGUID = (type(info.playerGUID) == "string" and not issecretvalue(info.playerGUID)) and info.playerGUID or nil
                local e = AcquireOrUpdateRoller(row, info.playerName, info.playerClass, choice, rNum, info.isWinner == true, info.isSelf == true, pGUID)
                if e and info.isSelf and choice ~= nil and row.selfChoice == nil then
                    row.selfChoice = choice
                end
            end
        end
    end

    UpdateRowCounts(row)
    if done then
        local w = drop.winner
        if w and not issecretvalue(w) and not issecretvalue(w.playerName) and not issecretvalue(w.playerClass) then
            local wChoice = RETAIL_STATE_TO_CHOICE and RETAIL_STATE_TO_CHOICE[w.state] or nil
            local wRoll = (w.roll ~= nil and not issecretvalue(w.roll)) and w.roll or nil
            local wGUID = (type(w.playerGUID) == "string" and not issecretvalue(w.playerGUID)) and w.playerGUID or nil
            CompleteRoll(row, w.playerName, w.playerClass, wChoice, wRoll, w.isSelf == true, false, wGUID)
        else
            CompleteRoll(row, nil, nil, ROLL_PASS, nil, false, drop.allPassed == true)
        end
    else
        RefreshHoverTooltip(row)
    end
end

local function OnLootHistoryClear()
    wipe(dropKeyToRoll)
    for i = 1, #activeRolls do
        activeRolls[i].dropKey = nil
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
--  Theme, Test Mode & Lifecycle
-- ─────────────────────────────────────────────────────────────────────────────
function sfui.lootrolls.UpdateTheme()
    for _, row in ipairs(activeRolls) do
        local qCol = QUALITY_COLORS[row.quality or 1] or QUALITY_COLORS[1]
        if theme and theme.ApplyLootfeedRowStyle then
            theme.ApplyLootfeedRowStyle(row, qCol, row.quality, false)
        end
        row.timerFill:SetStatusBarTexture(GetBarTexture())
        row.timerStrip:SetStatusBarTexture(GetBarTexture())
    end
    for _, row in ipairs(rowPool) do
        if theme and theme.ApplyLootfeedRowStyle then
            theme.ApplyLootfeedRowStyle(row, nil, nil, false)
        end
        row.timerFill:SetStatusBarTexture(GetBarTexture())
        row.timerStrip:SetStatusBarTexture(GetBarTexture())
    end
    UpdateLayout()
end

function sfui.lootrolls.TriggerTestRoll()
    if not EnsureContainer() then return end

    testSeq = testSeq - 1
    local r1 = SpawnRollRow({
        rollID        = testSeq,
        itemID        = 19019,
        link          = "|cffff8000|Hitem:19019::::::::60:::::::|h[Thunderfury, Blessed Blade of the Windseeker]|h|r",
        name          = "[Thunderfury, Blessed Blade of the Windseeker]",
        texture       = "Interface\\Icons\\INV_Sword_39",
        count         = 1,
        quality       = 5,
        bop           = true,
        canNeed       = true,
        canGreed      = true,
        canDisenchant = false,
        duration      = 30,
        remaining     = 30,
        testMode      = true,
    })
    AcquireOrUpdateRoller(r1, "Tankbro", "WARRIOR", ROLL_NEED, 74, false, false)
    AcquireOrUpdateRoller(r1, "Healbot", "PRIEST", ROLL_PASS, nil, false, false)
    UpdateRowCounts(r1)

    testSeq = testSeq - 1
    local r2 = SpawnRollRow({
        rollID        = testSeq,
        itemID        = 128827,
        link          = "|cffa335ee|Hitem:128827::::::::60:::::::|h[Abyssal Shard]|h|r",
        name          = "[Abyssal Shard]",
        texture       = "Interface\\Icons\\INV_Misc_Gem_Amethyst_02",
        count         = 2,
        quality       = 4,
        bop           = false,
        canNeed       = false,
        reasonNeed    = 1,
        canGreed      = true,
        canDisenchant = true,
        duration      = 24,
        remaining     = 24,
        testMode      = true,
    })
    AcquireOrUpdateRoller(r2, "Boltgod", "MAGE", ROLL_GREED, 51, false, false)
    AcquireOrUpdateRoller(r2, "Stabby",  "ROGUE", ROLL_GREED, 37, false, false)
    UpdateRowCounts(r2)
end

if sfui.db and sfui.db.RegisterDefaults and sfui.config and sfui.config.lootrolls then
    sfui.db.RegisterDefaults("lootrolls", sfui.config.lootrolls)
end

sfui.RegisterModule("lootrolls", {
    OnInit = function()
        if sfui.db and sfui.db.RegisterDefaults and sfui.config and sfui.config.lootrolls then
            sfui.db.RegisterDefaults("lootrolls", sfui.config.lootrolls)
            return
        end
        SfuiDB = SfuiDB or {}
        SfuiDB.lootrolls = SfuiDB.lootrolls or {}
        local db = SfuiDB.lootrolls
        local cfg = sfui.config and sfui.config.lootrolls or {}
        for k, v in pairs(cfg) do
            if db[k] == nil then
                if type(v) == "table" then
                    db[k] = {}
                    for subK, subV in pairs(v) do db[k][subK] = subV end
                else
                    db[k] = v
                end
            end
        end
    end,

    OnEnable = function(self)
        if not IsEnabled() then return end
        EnsureContainer()
        SuppressDefaultRollUI()

        if not eventCallbacks and sfui.events and sfui.events.RegisterEvent then
            eventCallbacks = {
                ["START_LOOT_ROLL"] = function(_, id, rollTime) OnStartLootRoll(id, rollTime) end,
                ["CANCEL_LOOT_ROLL"] = function(_, id) OnCancelLootRoll(id) end,
                ["CANCEL_ALL_LOOT_ROLLS"] = function() OnCancelAllLootRolls() end,
                ["PLAYER_ENTERING_WORLD"] = function()
                    SuppressDefaultRollUI()
                    RecoverActiveRolls()
                end,
                ["GET_ITEM_INFO_RECEIVED"] = function(_, itemID, success)
                    if success and itemID then
                        for rollID, wantedID in pairs(pendingLoads) do
                            if wantedID == itemID then
                                pendingLoads[rollID] = nil
                                OnStartLootRoll(rollID, nil)
                            end
                        end
                    end
                end,
                ["MODIFIER_STATE_CHANGED"] = function()
                    if hoveredWidget and hoveredWidget.row then
                        RefreshHoverTooltip(hoveredWidget.row)
                    elseif hoveredWidget then
                        RefreshHoverTooltip(hoveredWidget)
                    end
                end,
                ["LOOT_HISTORY_UPDATE_DROP"] = function(_, encID, lootKey) OnLootHistoryUpdateDrop(encID, lootKey) end,
                ["LOOT_HISTORY_CLEAR_HISTORY"] = function() OnLootHistoryClear() end,
            }
            for ev, cb in pairs(eventCallbacks) do
                sfui.events.RegisterEvent(ev, cb)
            end
        end
        RecoverActiveRolls()
    end,

    OnDisable = function()
        if eventCallbacks and sfui.events and sfui.events.UnregisterEvent then
            for ev, cb in pairs(eventCallbacks) do
                sfui.events.UnregisterEvent(ev, cb)
            end
            eventCallbacks = nil
        end
        wipe(pendingLoads)
        OnCancelAllLootRolls()
    end,
})

if sfui.events and sfui.events.RegisterMessage then
    sfui.events.RegisterMessage("SFUI_THEME_CHANGED", function()
        sfui.lootrolls.UpdateTheme()
    end)
end

-- ─── Diagnostics Helper ──────────────────────────────────────────────────────
local _lrDebug = {}
function sfui.lootrolls.GetDebugInfo()
    _lrDebug.enabled     = IsEnabled()
    _lrDebug.activeRolls = #activeRolls
    _lrDebug.rowPool     = #rowPool
    _lrDebug.rollerPool  = #rollerNodePool
    _lrDebug.chatHooked  = chatListenerActive
    _lrDebug.updateLoop  = tickerActive
    return _lrDebug
end
sfui.lootrolls_debug_info = sfui.lootrolls.GetDebugInfo
