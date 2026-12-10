local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.dungeonjournal = sfui.dungeonjournal or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/dungeonjournal/dj_core.lua
--  Lightweight Core Runtime for Camelot / Classic Forever Dungeon Journal.
--  Always loaded at login so tooltips, map pins, quest tracker, sync, and
--  options work without paying the memory/parse cost of the full DJ UI.
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then
    return
end

local _G                              = _G
local CreateFrame                     = _G.CreateFrame
local UIParent                        = _G.UIParent
local GetCursorPosition               = _G.GetCursorPosition
local IsInInstance                    = _G.IsInInstance
local GetInstanceInfo                 = _G.GetInstanceInfo
local UnitLevel                       = _G.UnitLevel
local pairs, ipairs, next             = _G.pairs, _G.ipairs, _G.next
local pcall, type, tostring, tonumber = _G.pcall, _G.type, _G.tostring, _G.tonumber
local math_floor                      = math.floor
local string_format                   = string.format
local strsplit                        = _G.strsplit
local MenuUtil                        = _G.MenuUtil

local common                          = sfui.common
local dj                              = sfui.dungeonjournal

local lastSfuiDBRef                   = nil
local cachedDJDB                      = nil
local cachedCharHidden                = nil
local cachedCharKey                   = nil
local syncedWishlistUnion             = false
local cachedDataRef                   = nil
local dungeonByID                     = nil
local dungeonTabByID                  = nil

dj._state = dj._state or {
    selectedDungeonID = nil,
    selectedMode      = "map",
    selectedTab       = "dungeons",
    lastJournalTab    = "dungeons",
    RefreshSidebar    = nil,
    RefreshBossView   = nil,
    RefreshQuestView  = nil,
    frame             = nil,
}
local state = dj._state

-- ─── SavedVariables helpers ───────────────────────────────────────────────────
sfui.db.RegisterDefaults("dungeonjournal", {
    lastDungeon                = nil,
    lastMode                   = "map",
    lastTab                    = "dungeons",
    questFaction               = "all",
    lastBoss                   = 1,
    lastQuest                  = 1,
    autoDetectInstance         = true,
    showItemTooltips           = true,
    wishlist                   = {},
    charHidden                 = {},
    showHiddenInSidebar        = false,
    autoHideTrivialPins        = false,
    questPinsMatchDungeonLevel = true,
    showAllDungeons            = false,
    onyxiaAlert                = true,
    onyxiaAlertSeen            = {},
})

local GetPlayerKey = sfui.common.get_player_unique_key

local function ResetDBCacheIfNeeded()
    local cur = _G.SfuiDB
    if cur ~= lastSfuiDBRef then
        lastSfuiDBRef = cur
        cachedDJDB = nil
        cachedCharHidden = nil
        cachedCharKey = nil
        syncedWishlistUnion = false
    end
end

local function GetCharHidden()
    ResetDBCacheIfNeeded()
    local charKey = GetPlayerKey()
    if cachedCharHidden and cachedCharKey == charKey then
        return cachedCharHidden
    end

    SfuiDB = SfuiDB or {}
    lastSfuiDBRef = SfuiDB
    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
    local djDB = SfuiDB.dungeonjournal
    djDB.charHidden = djDB.charHidden or {}

    if not djDB.charHidden[charKey] then
        djDB.charHidden[charKey] = {
            hiddenDungeons      = {},
            hiddenPins          = {},
            hiddenQuestPins     = {},
            showHiddenInSidebar = djDB.showHiddenInSidebar or false,
            showAllDungeons     = djDB.showAllDungeons or false,
        }
        if djDB.hiddenDungeons and next(djDB.hiddenDungeons) then
            for k, v in pairs(djDB.hiddenDungeons) do
                djDB.charHidden[charKey].hiddenDungeons[k] = v
            end
        end
        if djDB.hiddenPins and next(djDB.hiddenPins) then
            for k, v in pairs(djDB.hiddenPins) do
                djDB.charHidden[charKey].hiddenPins[k] = v
            end
        end
        if djDB.hiddenQuestPins and next(djDB.hiddenQuestPins) then
            for k, v in pairs(djDB.hiddenQuestPins) do
                djDB.charHidden[charKey].hiddenQuestPins[k] = v
            end
        end
        djDB.hiddenDungeons = nil
        djDB.hiddenPins = nil
        djDB.hiddenQuestPins = nil
    end

    local data = djDB.charHidden[charKey]
    data.hiddenDungeons = data.hiddenDungeons or {}
    data.hiddenPins = data.hiddenPins or {}
    data.hiddenQuestPins = data.hiddenQuestPins or {}
    cachedCharHidden = data
    cachedCharKey = charKey
    return data
end
dj.GetCharHidden = GetCharHidden

local function DJ_DB()
    ResetDBCacheIfNeeded()
    if cachedDJDB then
        return cachedDJDB
    end

    SfuiDB = SfuiDB or {}
    lastSfuiDBRef = SfuiDB
    SfuiDB.dungeonjournal = SfuiDB.dungeonjournal or {}
    local djDB = SfuiDB.dungeonjournal
    djDB.wishlist = djDB.wishlist or {}
    if not syncedWishlistUnion then
        syncedWishlistUnion = true
        if type(djDB.charWishlist) == "table" then
            for _, charMap in pairs(djDB.charWishlist) do
                if type(charMap) == "table" then
                    for id, flag in pairs(charMap) do
                        if flag == true then
                            djDB.wishlist[id] = true
                        end
                    end
                end
            end
        end
    end
    local charData = GetCharHidden()
    djDB.hiddenDungeons = charData.hiddenDungeons
    djDB.hiddenPins = charData.hiddenPins
    djDB.hiddenQuestPins = charData.hiddenQuestPins
    if charData.showHiddenInSidebar ~= nil then
        djDB.showHiddenInSidebar = charData.showHiddenInSidebar
    end
    if charData.showAllDungeons ~= nil then
        djDB.showAllDungeons = charData.showAllDungeons
    end
    cachedDJDB = djDB
    return djDB
end
dj.GetDB = DJ_DB
dj.DB    = DJ_DB

local CHAR_SCOPED_OPTIONS = { showHiddenInSidebar = true, showAllDungeons = true }

local function PersistCharOption(key, val)
    DJ_DB()[key] = val
    if CHAR_SCOPED_OPTIONS[key] then
        GetCharHidden()[key] = val
    end
end
dj._PersistCharOption = PersistCharOption

-- ─── Wishlist API ─────────────────────────────────────────────────────────────
function dj.IsWishlisted(itemID)
    if not itemID then return false end
    local id = tonumber(itemID)
    if not id then return false end
    local db = DJ_DB()
    return db.wishlist ~= nil and db.wishlist[id] == true
end

function dj.GetWishlistCharacters(itemID)
    if not itemID then return nil end
    local id = tonumber(itemID)
    if not id then return nil end
    local db = DJ_DB()
    local names = nil
    local seen = {}
    local myGUID = _G.UnitGUID and _G.UnitGUID("player")
    if type(db.charWishlist) == "table" then
        for guid, charMap in pairs(db.charWishlist) do
            if type(charMap) == "table" and charMap[id] == true then
                local alt = SfuiDB and SfuiDB.alts and SfuiDB.alts[guid]
                local sameRuleset = (guid == myGUID) or not alt or not (sfui.alts and sfui.alts.IsSameRuleset)
                    or sfui.alts.IsSameRuleset(alt, guid)
                local rawName = sameRuleset
                    and ((alt and alt.name) or (guid == myGUID and (_G.UnitName and _G.UnitName("player")))) or nil
                if rawName and rawName ~= "" then
                    local clean = (rawName:match("^([^%-]+)") or rawName):lower()
                    if not seen[clean] then
                        seen[clean] = true
                        local classToken = (alt and alt.class) or (guid == myGUID and select(2, _G.UnitClass("player")))
                        if classToken and sfui.colors and sfui.colors.class_color_name then
                            clean = sfui.colors.class_color_name(clean, classToken)
                        end
                        names = names or {}
                        names[#names + 1] = clean
                    end
                end
            end
        end
    end
    return names
end

function dj.ToggleWishlist(itemID)
    if not itemID then return false end
    local id = tonumber(itemID)
    if not id then return false end
    local db = DJ_DB()
    db.wishlist = db.wishlist or {}
    db.charWishlist = db.charWishlist or {}
    db.charWishlistRev = db.charWishlistRev or {}
    local myGUID = _G.UnitGUID and _G.UnitGUID("player")
    local newState
    if myGUID then
        db.charWishlist[myGUID] = db.charWishlist[myGUID] or {}
        if db.charWishlist[myGUID][id] ~= nil then
            newState = not db.charWishlist[myGUID][id]
        else
            newState = not db.wishlist[id]
        end
        if newState then
            db.charWishlist[myGUID][id] = true
        else
            db.charWishlist[myGUID][id] = nil
        end
        db.charWishlistRev[myGUID] = (_G.time and _G.time()) or 1
    else
        newState = not db.wishlist[id]
    end
    if newState then
        db.wishlist[id] = true
    else
        local stillWanted = false
        for _, charMap in pairs(db.charWishlist) do
            if type(charMap) == "table" and charMap[id] == true then
                stillWanted = true
                break
            end
        end
        db.wishlist[id] = stillWanted and true or nil
    end
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_WISHLIST_UPDATED", id, newState)
    end
    if sfui.print then
        local _, link = common.get_item_info(id)
        local name = link or ("item #" .. id)
        if newState then
            sfui.print("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:14:14:0:0|t |cffcc44ffwishlist added:|r " .. name)
        else
            sfui.print("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:14:14:0:0|t |cff888888wishlist removed:|r " .. name)
        end
    end
    return newState
end

function dj.GetWishlist()
    local db = DJ_DB()
    return db.wishlist or {}
end

function dj.AddWishlistItem(itemID, silent, deferBroadcast)
    local id = tonumber(itemID)
    if not id then return false end
    local db = DJ_DB()
    db.wishlist = db.wishlist or {}
    db.charWishlist = db.charWishlist or {}
    db.charWishlistRev = db.charWishlistRev or {}
    local myGUID = _G.UnitGUID and _G.UnitGUID("player")
    if myGUID then
        db.charWishlist[myGUID] = db.charWishlist[myGUID] or {}
        if db.charWishlist[myGUID][id] == true then
            db.wishlist[id] = true
            return false
        end
        db.charWishlist[myGUID][id] = true
        db.charWishlistRev[myGUID] = (_G.time and _G.time()) or 1
    elseif db.wishlist[id] == true then
        return false
    end
    db.wishlist[id] = true
    if not deferBroadcast and sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_WISHLIST_UPDATED", id, true)
    end
    if not silent and sfui.print then
        local _, link = common.get_item_info(id)
        sfui.print("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:14:14:0:0|t |cffcc44ffwishlist added:|r " .. (link or ("item #" .. id)))
    end
    return true
end

function dj.AddWishlistItemsBatch(itemIDs, silent)
    if type(itemIDs) ~= "table" or #itemIDs == 0 then return 0 end
    local db = DJ_DB()
    db.wishlist = db.wishlist or {}
    db.charWishlist = db.charWishlist or {}
    db.charWishlistRev = db.charWishlistRev or {}
    local myGUID = _G.UnitGUID and _G.UnitGUID("player")
    local myMap = nil
    if myGUID then
        db.charWishlist[myGUID] = db.charWishlist[myGUID] or {}
        myMap = db.charWishlist[myGUID]
    end
    local added = 0
    local lastAddedID = nil
    for i = 1, #itemIDs do
        local id = tonumber(itemIDs[i])
        if id then
            if myMap then
                if myMap[id] ~= true then
                    myMap[id] = true
                    db.wishlist[id] = true
                    added = added + 1
                    lastAddedID = id
                else
                    db.wishlist[id] = true
                end
            elseif db.wishlist[id] ~= true then
                db.wishlist[id] = true
                added = added + 1
                lastAddedID = id
            end
        end
    end
    if added > 0 then
        if myGUID then
            db.charWishlistRev[myGUID] = (_G.time and _G.time()) or 1
        end
        if sfui.events and sfui.events.SendMessage then
            sfui.events.SendMessage("SFUI_DJ_WISHLIST_UPDATED", lastAddedID, true)
        end
        if not silent and sfui.print then
            sfui.print(string_format(
                "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:14:14:0:0|t |cffcc44ffadded %d items to wishlist.|r",
                added))
        end
    end
    return added
end

function dj.FulfillWishlistItem(itemID)
    local id = tonumber(itemID)
    if not id then return false end
    local db = DJ_DB()
    local myGUID = _G.UnitGUID and _G.UnitGUID("player")
    if not myGUID or type(db.charWishlist) ~= "table" or not db.charWishlist[myGUID] or not db.charWishlist[myGUID][id] then
        return false
    end
    db.charWishlist[myGUID][id] = nil
    db.charWishlistRev = db.charWishlistRev or {}
    db.charWishlistRev[myGUID] = (_G.time and _G.time()) or 1
    local stillWanted = false
    for _, charMap in pairs(db.charWishlist) do
        if type(charMap) == "table" and charMap[id] == true then
            stillWanted = true
            break
        end
    end
    if db.wishlist then
        db.wishlist[id] = stillWanted and true or nil
    end
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_WISHLIST_UPDATED", id, false)
    end
    if sfui.print then
        local _, link = common.get_item_info(id)
        sfui.print("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_3:14:14:0:0|t |cff33ff88wishlist fulfilled:|r " .. (link or ("item #" .. id)))
    end
    return true
end

-- ─── Data access ─────────────────────────────────────────────────────────────
local function GetData()
    return sfui.dj_camelot
        or (sfui.data and sfui.data.dj_camelot)
        or {}
end
dj.GetData = GetData

local function GetList()
    local db = GetData()
    if state.selectedTab == "raids" then
        return db.raids or {}
    end
    return db.dungeons or {}
end
dj.GetList = GetList

local function EnsureDungeonLookup()
    local db = GetData()
    if cachedDataRef == db and dungeonByID then return end
    cachedDataRef = db
    dungeonByID = {}
    dungeonTabByID = {}
    for _, d in ipairs(db.dungeons or {}) do
        if d.id then
            dungeonByID[d.id] = d
            dungeonTabByID[d.id] = "dungeons"
        end
    end
    for _, r in ipairs(db.raids or {}) do
        if r.id then
            dungeonByID[r.id] = r
            dungeonTabByID[r.id] = "raids"
        end
    end
end

local function FindDungeon(id)
    if not id then return nil, nil end
    EnsureDungeonLookup()
    return dungeonByID[id], dungeonTabByID[id]
end
dj.FindDungeon = FindDungeon

local function GetCurrentDungeon()
    if state.selectedDungeonID then
        local d = FindDungeon(state.selectedDungeonID)
        if d then return d end
    end
    local list = GetList()
    if list and #list > 0 then
        return list[1]
    end
    return nil
end
dj.GetCurrentDungeon = GetCurrentDungeon

local function GetCurrentInstanceDungeon()
    if IsInInstance then
        local inInstance, instanceType = IsInInstance()
        if not inInstance or (instanceType ~= "party" and instanceType ~= "raid") then
            return nil
        end
    else
        return nil
    end

    if sfui.dj_camelot and sfui.dj_camelot.GetCurrentInstanceDungeon then
        local dID, flIdx = sfui.dj_camelot.GetCurrentInstanceDungeon()
        if dID then
            local d = FindDungeon(dID) or (sfui.dj_camelot.GetDungeonByName and sfui.dj_camelot.GetDungeonByName(dID))
            if d then return d, flIdx end
        end
    end

    local instName = GetInstanceInfo and GetInstanceInfo()
    if not instName or instName == "" then return nil end

    if sfui.dj_camelot and sfui.dj_camelot.GetDungeonByName then
        return sfui.dj_camelot.GetDungeonByName(instName)
    end
    return nil
end
dj.GetCurrentInstanceDungeon = GetCurrentInstanceDungeon

-- ─── Item & Quality Helpers ───────────────────────────────────────────────────
local function GetItemInfo(itemID)
    return common.get_item_info(itemID)
end

local function GetItemQuality(itemID)
    return common.get_item_quality(itemID) or 3
end

local function GetQualityColor(quality)
    local r, g, b = common.get_item_quality_color(quality)
    return r, g, b
end
dj.GetQualityColor = GetQualityColor

local function InsertItemLinkIntoChat(link)
    return sfui.common.insert_link_to_chat(link)
end
dj.InsertItemLinkIntoChat = InsertItemLinkIntoChat

local function ResolveItemLink(btn, fallbackItemID)
    local itemID = (btn and btn.itemID) or fallbackItemID
    local itemLink = btn and btn.link

    if not (itemLink and type(itemLink) == "string" and itemLink:find("|Hitem:")) and itemID then
        local _, l = common.get_item_info(itemID)
        itemLink = l
        if itemLink and btn then
            btn.link = itemLink
        end
    end

    if not (itemLink and type(itemLink) == "string" and itemLink:find("|Hitem:")) and itemID then
        local rawName = (btn and btn.nameText and btn.nameText.GetText and btn.nameText:GetText()) or ("item #" .. itemID)
        local cleanName = sfui.common.strip_colors(rawName)
        local quality = common.get_item_quality(itemID) or 1
        local r, g, b = GetQualityColor(quality)
        local hex = "ff" .. sfui.colors.rgb_to_hex(r, g, b)
        itemLink = string_format("|c%s|Hitem:%d:0:0:0:0:0:0:0:0:0:0:0:0|h[%s]|h|r", hex, itemID, cleanName)
        if btn then
            btn.link = itemLink
        end
    end

    return itemLink
end
dj.ResolveItemLink = ResolveItemLink

local function HandleItemClick(btn, mouseBtn, itemID)
    if mouseBtn == "LeftButton" then
        local isChatLink = (_G.IsModifiedClick and _G.IsModifiedClick("CHATLINK"))
            or (_G.IsShiftKeyDown and _G.IsShiftKeyDown())
        local isDressUp  = (_G.IsModifiedClick and _G.IsModifiedClick("DRESSUP"))
            or (_G.IsControlKeyDown and _G.IsControlKeyDown())

        if isChatLink or isDressUp then
            local itemLink = ResolveItemLink(btn, itemID)
            if not itemLink then return end

            if isChatLink then
                InsertItemLinkIntoChat(itemLink)
            elseif isDressUp then
                local targetID = (btn and btn.itemID) or itemID or itemLink
                if sfui.nav and sfui.nav.OpenRecipeOrFishing and sfui.nav.OpenRecipeOrFishing(itemLink or targetID) then
                    return
                end
                if not (_G.HandleModifiedItemClick and _G.HandleModifiedItemClick(itemLink)) then
                    if _G.DressUpItemLink then
                        _G.DressUpItemLink(itemLink)
                    elseif _G.DressUpLink then
                        _G.DressUpLink(itemLink)
                    end
                end
            end
        end
    end
end
dj.HandleItemClick = HandleItemClick

local function EnsureShoppingTooltips(tip)
    if not tip then return false end
    if not tip.shoppingTooltips and _G.ShoppingTooltip1 and _G.ShoppingTooltip2 then
        tip.shoppingTooltips = { _G.ShoppingTooltip1, _G.ShoppingTooltip2 }
    end
    return type(tip.shoppingTooltips) == "table" and tip.shoppingTooltips[1] ~= nil and tip.shoppingTooltips[2] ~= nil
end

local function ShowCompareTooltip(tip, skipCompare)
    if not tip then return end
    local hasShopping = EnsureShoppingTooltips(tip)
    if hasShopping and _G.GameTooltip_HideShoppingTooltips then
        _G.GameTooltip_HideShoppingTooltips(tip)
    end
    if skipCompare or not hasShopping then return end
    local primaryInfo = tip.GetPrimaryTooltipInfo and tip:GetPrimaryTooltipInfo()
    if primaryInfo then
        primaryInfo.compareItem = true
    end
    if _G.GameTooltip_ShowCompareItem then
        _G.GameTooltip_ShowCompareItem(tip)
    end
end
dj.ShowCompareTooltip = ShowCompareTooltip

local function HideCompareTooltip(tip)
    if not tip then return end
    if EnsureShoppingTooltips(tip) and _G.GameTooltip_HideShoppingTooltips then
        _G.GameTooltip_HideShoppingTooltips(tip)
    end
    tip:Hide()
end
dj.HideCompareTooltip = HideCompareTooltip

local IsQuestCompleted = sfui.queststate.IsCompleted
dj.IsQuestCompleted = IsQuestCompleted
dj.IsQuestDone      = IsQuestCompleted

local function IsQuestActive(questID)
    if not questID then return false end
    local qs = sfui.queststate
    if qs and qs.IsActive then
        return qs.IsActive(questID) == true
    end
    if sfui.pins and sfui.pins.IsQuestActive then
        return sfui.pins.IsQuestActive(questID)
    end
    if _G.C_QuestLog and _G.C_QuestLog.IsOnQuest then
        local on = _G.C_QuestLog.IsOnQuest(questID)
        if on then return true end
    end
    if _G.C_QuestLog and _G.C_QuestLog.GetLogIndexForQuestID then
        local idx = _G.C_QuestLog.GetLogIndexForQuestID(questID)
        if type(idx) == "number" and idx > 0 then return true end
    end
    if _G.GetQuestLogIndexByID then
        local idx = _G.GetQuestLogIndexByID(questID)
        if type(idx) == "number" and idx > 0 then return true end
    end
    return false
end
dj.IsQuestActive = IsQuestActive
dj.IsQuestInLog  = IsQuestActive

local function ReleaseAll(pool)
    if not pool then return end
    for _, btn in ipairs(pool) do
        btn:Hide()
    end
end
dj.ReleaseAll = ReleaseAll

local function GetPlayerFaction()
    local _, faction = sfui.common.get_player_faction()
    return faction == "horde" and "horde" or "alliance"
end
dj.GetPlayerFaction = GetPlayerFaction

local cachedPlayerClass = nil
local cachedPlayerRace  = nil

local function GetCachedPlayerClass()
    if cachedPlayerClass then return cachedPlayerClass end
    local playerClass = nil
    if _G.UnitClassBase then
        local c = _G.UnitClassBase("player")
        if c and not (_G.issecretvalue and _G.issecretvalue(c)) and type(c) == "string" then
            playerClass = c
        end
    end
    if not playerClass and _G.UnitClass then
        local _, c = _G.UnitClass("player")
        if c and not (_G.issecretvalue and _G.issecretvalue(c)) and type(c) == "string" then
            playerClass = c
        end
    end
    if playerClass and playerClass ~= "" then
        cachedPlayerClass = playerClass:upper()
    end
    return cachedPlayerClass
end

local function GetCachedPlayerRace()
    if cachedPlayerRace then return cachedPlayerRace end
    if _G.UnitRace then
        local raceName, raceFile = _G.UnitRace("player")
        local pRace = nil
        if raceFile and not (_G.issecretvalue and _G.issecretvalue(raceFile)) and type(raceFile) == "string" then
            pRace = raceFile:lower()
        elseif raceName and not (_G.issecretvalue and _G.issecretvalue(raceName)) and type(raceName) == "string" then
            pRace = raceName:lower()
        end
        if pRace and pRace ~= "" then
            cachedPlayerRace = pRace
        end
    end
    return cachedPlayerRace
end

local function IsQuestClassRaceEligible(quest)
    if not quest then return true end

    local classReq = quest.classOnly or quest.class or quest.classes
    if classReq then
        local pClass = GetCachedPlayerClass()
        if pClass then
            if type(classReq) == "string" then
                if classReq:upper() ~= pClass then return false end
            elseif type(classReq) == "table" then
                local matched = false
                for _, token in ipairs(classReq) do
                    if type(token) == "string" and token:upper() == pClass then
                        matched = true
                        break
                    end
                end
                if not matched then return false end
            end
        end
    end

    local raceReq = quest.races or quest.race
    if raceReq then
        local pRace = GetCachedPlayerRace()
        if pRace then
            local isUndead = (pRace == "scourge" or pRace == "undead")
            if type(raceReq) == "string" then
                local r = raceReq:lower()
                local rUndead = (r == "scourge" or r == "undead")
                if r ~= pRace and not (isUndead and rUndead) then return false end
            elseif type(raceReq) == "table" then
                local matched = false
                for _, token in ipairs(raceReq) do
                    if type(token) == "string" then
                        local r = token:lower()
                        local rUndead = (r == "scourge" or r == "undead")
                        if r == pRace or (isUndead and rUndead) then
                            matched = true
                            break
                        end
                    end
                end
                if not matched then return false end
            end
        end
    end

    return true
end
dj.IsQuestClassRaceEligible = IsQuestClassRaceEligible

function dj.GetQuestChainInfo(quest)
    if not quest then return nil end
    local steps = quest._cachedChainSteps
    if steps == false then return nil end
    if not steps then
        local rawChain = quest.chain
        if not rawChain and quest.chainStart then
            rawChain = { quest.chainStart }
        end
        if not rawChain or #rawChain == 0 then
            quest._cachedChainSteps = false
            return nil
        end

        steps = {}
        local questCoordsDB = sfui.dj_camelot and sfui.dj_camelot.questCoords
        for _, s in ipairs(rawChain) do
            local inDung = (s.pickedUpInDungeon == true or s.inDungeon == true)
            local coords = (not inDung) and (
                s.coords
                or (questCoordsDB and s.id and questCoordsDB[s.id])
            ) or nil
            steps[#steps + 1] = {
                id = s.id,
                name = s.name,
                pickup = s.pickup,
                coords = coords,
                entranceCoords = s.entranceCoords,
                level = s.level,
                minLevel = s.minLevel,
                faction = s.faction,
                objective = s.objective,
                pickedUpInDungeon = inDung or (s.id == quest.id and quest.pickedUpInDungeon == true) or nil,
                acceptOnly = s.acceptOnly or nil,
                classOnly = s.classOnly or nil,
                races = s.races or nil,
                isDungeonQuest = s.isDungeonQuest or (s.id == quest.id),
            }
        end
        if steps[#steps].id ~= quest.id then
            local qInDung = (quest.pickedUpInDungeon == true or quest.inDungeon == true)
            local qCoords = (not qInDung) and (
                (questCoordsDB and quest.id and questCoordsDB[quest.id])
                or quest.coords
            ) or nil
            steps[#steps + 1] = {
                id = quest.id,
                name = quest.name,
                pickup = quest.pickup,
                coords = qCoords,
                entranceCoords = quest.entranceCoords,
                level = quest.level,
                minLevel = quest.minLevel,
                faction = quest.faction,
                objective = quest.objective,
                pickedUpInDungeon = qInDung or nil,
                classOnly = quest.classOnly or nil,
                races = quest.races or nil,
                isDungeonQuest = true,
            }
        end
        quest._cachedChainSteps = steps
    end

    local currentStep = nil
    local currentStepIndex = nil

    for i, s in ipairs(steps) do
        local isDone = s.id and (
            dj.IsQuestCompleted(s.id)
            or (s.acceptOnly and dj.IsQuestActive(s.id))
        )
        if not isDone then
            currentStep = s
            currentStepIndex = i
            break
        end
    end

    local allDone = (currentStep == nil)
    return steps, currentStep, currentStepIndex, allDone
end

function dj._registerSidebar(fn)
    state.RefreshSidebar = fn
    dj.RefreshSidebar = fn
end

function dj._registerBosses(fn) state.RefreshBossView = fn end

function dj._registerQuests(fn) state.RefreshQuestView = fn end

-- ─── Level Range Filter Helper ───────────────────────────────────────────────
function dj.IsDungeonInLevelRange(dungeon, playerLevel)
    if not dungeon then return false end
    local pLvl = playerLevel or (UnitLevel and UnitLevel("player")) or 1
    local minLvl = dungeon.minLevel
    local maxLvl = dungeon.maxLevel
    if not minLvl or not maxLvl then
        if dungeon.level then
            local low, high = tostring(dungeon.level):match("^(%d+)%s*-%s*(%d+)$")
            if low and high then
                minLvl = minLvl or tonumber(low)
                maxLvl = maxLvl or tonumber(high)
            else
                local single = tonumber(dungeon.level)
                if single then
                    minLvl = minLvl or single
                    maxLvl = maxLvl or single
                end
            end
        end
    end
    minLvl = minLvl or 1
    maxLvl = maxLvl or 60
    return pLvl >= minLvl and pLvl <= maxLvl
end

-- ─── Hiding System API ────────────────────────────────────────────────────────
function dj.IsDungeonHidden(dungeonID)
    if not dungeonID then return false end
    local charData = GetCharHidden()
    return charData.hiddenDungeons and charData.hiddenDungeons[dungeonID] == true
end

function dj.AreDungeonPinsHidden(dungeonID)
    if not dungeonID then return false end
    local charData = GetCharHidden()
    if charData.hiddenDungeons and charData.hiddenDungeons[dungeonID] == true then return true end
    if charData.hiddenPins and charData.hiddenPins[dungeonID] == true then return true end
    return false
end

function dj.IsQuestPinHidden(questID, dungeonID)
    if not questID then return false end
    local charData = GetCharHidden()
    if charData.hiddenQuestPins and charData.hiddenQuestPins[questID] == true then return true end
    if dungeonID and dj.AreDungeonPinsHidden(dungeonID) then return true end
    return false
end

function dj.SetDungeonHidden(dungeonID, hidden)
    if not dungeonID then return end
    local charData = GetCharHidden()
    if hidden then
        charData.hiddenDungeons[dungeonID] = true
    else
        charData.hiddenDungeons[dungeonID] = nil
    end
    if state.RefreshSidebar then state.RefreshSidebar() end
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_SETTING_CHANGED", "hiddenDungeons", dungeonID)
    elseif dj.UpdatePins then
        dj.UpdatePins(true)
    end
end

function dj.SetDungeonPinsHidden(dungeonID, hidden)
    if not dungeonID then return end
    local charData = GetCharHidden()
    if hidden then
        charData.hiddenPins[dungeonID] = true
    else
        charData.hiddenPins[dungeonID] = nil
    end
    if state.RefreshSidebar then state.RefreshSidebar() end
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_SETTING_CHANGED", "hiddenPins", dungeonID)
    elseif dj.UpdatePins then
        dj.UpdatePins(true)
    end
end

function dj.SetQuestPinHidden(questID, hidden)
    if not questID then return end
    local charData = GetCharHidden()
    if hidden then
        charData.hiddenQuestPins[questID] = true
    else
        charData.hiddenQuestPins[questID] = nil
    end
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_SETTING_CHANGED", "hiddenQuestPins", questID)
    elseif dj.UpdatePins then
        dj.UpdatePins(true)
    end
end

function dj.GetHiddenCounts()
    local charData = GetCharHidden()
    local dCount = 0
    for _ in pairs(charData.hiddenDungeons or {}) do dCount = dCount + 1 end
    local pCount = 0
    for _ in pairs(charData.hiddenPins or {}) do pCount = pCount + 1 end
    local qCount = 0
    for _ in pairs(charData.hiddenQuestPins or {}) do qCount = qCount + 1 end
    return dCount, pCount, qCount, (dCount + pCount + qCount)
end

function dj.RestoreAllHidden()
    local charData = GetCharHidden()
    local _, _, _, total = dj.GetHiddenCounts()
    charData.hiddenDungeons = {}
    charData.hiddenPins = {}
    charData.hiddenQuestPins = {}
    if SfuiDB and SfuiDB.dungeonjournal then
        SfuiDB.dungeonjournal.hiddenDungeons = charData.hiddenDungeons
        SfuiDB.dungeonjournal.hiddenPins = charData.hiddenPins
        SfuiDB.dungeonjournal.hiddenQuestPins = charData.hiddenQuestPins
    end
    if state.RefreshSidebar then state.RefreshSidebar() end
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_SETTING_CHANGED", "restoreAll", total)
    elseif dj.UpdatePins then
        dj.UpdatePins(true)
    end
    if sfui.print and total > 0 then
        sfui.print(string_format("restored %d hidden item%s (dungeons and map pins).", total, (total > 1 and "s" or "")))
    end
end

dj.RestoreHiddenDungeons = dj.RestoreAllHidden

function dj.IsDungeonTrivial(dungeon, playerLevel)
    if not dungeon then return false end
    local pLvl = playerLevel or (UnitLevel and UnitLevel("player")) or 1
    local maxLvl = dungeon.maxLevel
    if not maxLvl and dungeon.level then
        local _, high = tostring(dungeon.level):match("^(%d+)%s*-%s*(%d+)$")
        if high then
            maxLvl = tonumber(high)
        else
            maxLvl = tonumber(dungeon.level)
        end
    end
    if not maxLvl then return false end
    local grayDiff
    if pLvl <= 5 then
        grayDiff = 0
    elseif pLvl <= 39 then
        grayDiff = 5 + math_floor(pLvl / 10)
    elseif pLvl <= 59 then
        grayDiff = 1 + math_floor(pLvl / 5)
    else
        grayDiff = 9
    end
    return (pLvl - maxLvl) > grayDiff
end

-- ─── Chat Undo Hyperlink Hook ─────────────────────────────────────────────────
if _G.hooksecurefunc then
    pcall(_G.hooksecurefunc, "SetItemRef", function(link)
        if not link or type(link) ~= "string" then return end
        if link:sub(1, 10) == "sfui_undo:" then
            local tag, kind, idStr = strsplit(":", link)
            if tag ~= "sfui_undo" or not kind or not idStr then return end

            if kind == "dungeon" then
                dj.SetDungeonHidden(idStr, false)
                local d = dj.FindDungeon(idStr)
                if sfui.print then
                    sfui.print(string_format("restored |cffffd100%s|r to adventure guide and map.", d and d.name or idStr))
                end
            elseif kind == "pins" then
                dj.SetDungeonPinsHidden(idStr, false)
                local d = dj.FindDungeon(idStr)
                if sfui.print then
                    sfui.print(string_format("restored map pins for |cffffd100%s|r.", d and d.name or idStr))
                end
            elseif kind == "quest" then
                local qid = tonumber(idStr) or idStr
                dj.SetQuestPinHidden(qid, false)
                if sfui.print then
                    sfui.print(string_format("restored quest pin |cffffd100#%s|r to map.", tostring(qid)))
                end
            end
        end
    end)
end

-- ─── Shared Context Menu Helper ───────────────────────────────────────────────
local sharedContextMenu = nil
local _ctxTitle, _ctxItems

local function PopulateContextMenu(_, rootDescription)
    rootDescription:SetTag("MENU_SFUI_DJ")
    if _ctxTitle then
        rootDescription:CreateTitle(_ctxTitle)
    end
    for _, it in ipairs(_ctxItems or {}) do
        if it.isDivider then
            rootDescription:CreateDivider()
        else
            rootDescription:CreateButton(it.text, it.func)
        end
    end
end

function dj.ShowContextMenu(owner, title, items)
    if not items or #items == 0 then return end

    if MenuUtil and MenuUtil.CreateContextMenu then
        _ctxTitle = title
        _ctxItems = items
        local ok = pcall(MenuUtil.CreateContextMenu, owner, PopulateContextMenu)
        if ok then return end
    end

    if not sharedContextMenu then
        local f = CreateFrame("Frame", "SFUI_DJ_ContextMenu", UIParent, "BackdropTemplate")
        sharedContextMenu = f
        f:SetFrameStrata("TOOLTIP")
        f:SetFrameLevel(100)
        f:SetClampedToScreen(true)
        common.apply_flat_backdrop(f, { 0.08, 0.08, 0.11, 0.98 }, { 1, 0.78, 0.2, 0.8 })

        local t = f:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
        f.title = t
        t:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -8)
        t:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
        t:SetJustifyH("LEFT")
        t:SetTextColor(1, 0.82, 0, 1)

        f.menuButtons = {}

        local dismiss = CreateFrame("Button", nil, UIParent)
        dismiss:SetFrameStrata("TOOLTIP")
        dismiss:SetFrameLevel(f:GetFrameLevel() - 1)
        dismiss:SetAllPoints()
        dismiss:SetScript("OnClick", function()
            f:Hide()
            dismiss:Hide()
        end)
        dismiss:Hide()
        f.dismiss = dismiss

        f:SetScript("OnHide", function()
            dismiss:Hide()
        end)
    end

    local f = sharedContextMenu
    f.title:SetText(title or "options")

    local itemY = 26
    local btnW = 220
    local btnH = 22

    for idx, it in ipairs(items) do
        local btn = f.menuButtons[idx]
        if not btn then
            btn = CreateFrame("Button", nil, f)
            btn:SetHeight(btnH)
            local fs = btn:CreateFontString(nil, "OVERLAY", "SfuiFontHighlightSmall")
            btn.text = fs
            fs:SetPoint("LEFT", btn, "LEFT", 10, 0)
            fs:SetPoint("RIGHT", btn, "RIGHT", -10, 0)
            fs:SetJustifyH("LEFT")

            local hi = btn:CreateTexture(nil, "HIGHLIGHT")
            hi:SetAllPoints()
            hi:SetColorTexture(1, 1, 1, 0.12)

            f.menuButtons[idx] = btn
        end

        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -itemY)
        btn:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -itemY)
        btn.text:SetText(it.text)
        if it.color then
            btn.text:SetTextColor(it.color[1], it.color[2], it.color[3], 1)
        else
            btn.text:SetTextColor(0.9, 0.9, 0.9, 1)
        end

        btn:SetScript("OnClick", function()
            f:Hide()
            if f.dismiss then f.dismiss:Hide() end
            if it.func then it.func() end
        end)

        btn:Show()
        itemY = itemY + btnH + 2
    end

    for i = #items + 1, #f.menuButtons do
        f.menuButtons[i]:Hide()
    end

    f:SetSize(btnW, itemY + 8)

    local cursorX, cursorY = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale() or 1
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (cursorX / scale) + 2, (cursorY / scale) + 2)

    if f.dismiss then f.dismiss:Show() end
    f:Show()
end

-- ─── Options & Selection Accessors ────────────────────────────────────────────
function dj.GetOption(key)
    local saved = DJ_DB()
    if key == "showEntrancePins" then
        return saved.showEntrancePins ~= false
    elseif key == "showQuestPins" then
        return saved.showQuestPins ~= false
    elseif key == "questPinsRequireLevel" then
        return saved.questPinsRequireLevel ~= false
    elseif key == "questPinsMatchDungeonLevel" then
        return saved.questPinsMatchDungeonLevel ~= false
    elseif key == "autoDetectInstance" then
        return saved.autoDetectInstance ~= false
    elseif key == "showItemTooltips" then
        return saved.showItemTooltips ~= false
    elseif key == "showHiddenInSidebar" then
        return saved.showHiddenInSidebar == true
    elseif key == "autoHideTrivialPins" then
        return saved.autoHideTrivialPins == true
    elseif key == "showAllDungeons" then
        return saved.showAllDungeons == true
    end
    return saved[key]
end

function dj.SetOption(key, val)
    PersistCharOption(key, val)
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_SETTING_CHANGED", key, val)
    elseif dj.UpdatePins then
        dj.UpdatePins(true)
    end
end

function dj.GetSelectedDungeonID()
    return state.selectedDungeonID
end

function dj.GetSelectedMode()
    return state.selectedMode
end

function dj.GetSelectedTab()
    return state.selectedTab
end

local itemHelpers = {
    GetItemInfo        = GetItemInfo,
    GetItemInstantInfo = common.get_item_instant_info,
    RequestItemLoad    = common.request_item_load,
    GetItemQuality     = GetItemQuality,
    FindDungeon        = FindDungeon,
    GetList            = GetList,
}

function dj.GetItemHelpers()
    return itemHelpers
end

function dj.ClearCache()
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_DJ_CLEAR_CACHE")
    end
end

function dj.GetFrame()
    return state.frame
end

function dj.Close()
    if state.frame and state.frame:IsShown() then
        state.frame:Hide()
    end
end

function dj.Rebuild()
    -- No-op until LoD UI overrides when open
end

-- ─── LoD UI Entry-Point Stubs ─────────────────────────────────────────────────
local function make_ui_stub(methodName)
    local stub
    stub = function(...)
        if sfui.EnsureCamelotUI and sfui.EnsureCamelotUI() then
            local realFn = dj[methodName]
            if type(realFn) == "function" and realFn ~= stub then
                return realFn(...)
            end
        end
    end
    dj[methodName] = stub
end

for _, m in ipairs({
    "Toggle", "Open", "OpenTab", "SelectDungeon", "OpenToDungeon",
    "OpenToQuest", "OpenToBoss", "SelectQuest", "SetSelectedDungeonID",
    "SetMode", "SetTab", "OpenHiddenManager", "CreateFrame",
}) do
    if dj[m] == nil then
        make_ui_stub(m)
    end
end

-- ─── Backward Compatibility Aliases ───────────────────────────────────────────
sfui.lootviewer_camelot = dj
sfui.ToggleLootViewer   = function(...)
    return dj.Toggle(...)
end

-- ─── Module Telemetry & Registration ──────────────────────────────────────────
local _djDebug = {}
function sfui.dungeonjournal_debug_info()
    _djDebug.isCreated       = (state.frame ~= nil)
    _djDebug.isShown         = (state.frame ~= nil and state.frame:IsShown() == true)
    _djDebug.selectedMode    = state.selectedMode
    _djDebug.selectedTab     = state.selectedTab
    _djDebug.selectedDungeon = state.selectedDungeonID
    if dj.onyxia and dj.onyxia.GetDebugInfo then
        local oi                = dj.onyxia.GetDebugInfo()
        _djDebug.onyxiaEligible = oi.eligible
        _djDebug.onyxiaAttuned  = oi.attuned
    end
    return _djDebug
end

dj.GetDebugInfo = sfui.dungeonjournal_debug_info

if sfui.RegisterModule then
    dj.OnSpecChanged = function(self)
        if state.frame and state.frame:IsShown() and self.Rebuild then
            self.Rebuild()
        end
    end
    sfui.RegisterModule("dungeonjournal", dj)
end

-- ─── Safe Logout Persistence Guard ────────────────────────────────────────────
local function OnLogoutPersistence()
    if SfuiDB and SfuiDB.dungeonjournal then
        local charData = GetCharHidden()
        if SfuiDB.dungeonjournal.showHiddenInSidebar ~= nil then
            charData.showHiddenInSidebar = SfuiDB.dungeonjournal.showHiddenInSidebar
        end
        SfuiDB.dungeonjournal.hiddenDungeons = nil
        SfuiDB.dungeonjournal.hiddenPins = nil
        SfuiDB.dungeonjournal.hiddenQuestPins = nil
    end
end
if sfui.events then
    if sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("PLAYER_LOGOUT", OnLogoutPersistence)
    end
    if sfui.events.RegisterMessage then
        sfui.events.RegisterMessage("SFUI_PERSISTENCE_FLUSH", OnLogoutPersistence)
    end
end
