local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.crafting = sfui.crafting or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/crafting/prices.lua
--  Craft Profit Settings, Freshness Comparator (TSM / Auctionator) & Formatters
--
--  Primary AH source: TSM (`dbminbuyout`, fallback `dbmarket`).
--  Override: Auctionator whenever Auctionator's item timestamp is strictly newer
--  than TSM's data timestamp (or when TSM lacks a price).
--  Vendor buy prices are preferred for reagents when cheaper than AH.
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

local _G              = _G
local pairs           = _G.pairs
local ipairs          = _G.ipairs
local type            = _G.type
local tonumber        = _G.tonumber
local tostring        = _G.tostring
local select          = _G.select
local wipe            = sfui.safety.wipe
local time            = _G.time
local math_floor      = math.floor
local math_max        = math.max
local math_min        = math.min
local math_abs        = math.abs
local string_format   = string.format

local common          = sfui.common or {}
local issecretvalue   = sfui.safety.issecretvalue

local C               = sfui.crafting
local P               = {}
C.prices              = P
sfui.prices           = P

local CALLER_ID       = "sfui"
local SECONDS_DAY     = 86400
local SECONDS_12H     = 43200

local DEFAULTS        = {
    enabled                  = true,
    showRowTags              = true,
    showReagentCosts         = true,
    showPanel                = true,
    showTrainer              = true,
    showTooltip              = true,
    showReagentTooltipProfit = true,
    showBrowserProfit        = true,
    craftIntermediates       = true,
    crossAltCraft            = true,
    useVendorWhenCheaper     = true,
    netBasis                 = "ah",     -- "ah" | "vendor"
    tagMode                  = "profit", -- "profit" | "margin" | "both"
    ahCut                    = 0.05,
    outlierRatio             = 2.0,
    atrLastUpdate            = 0,
    vendorPrices             = {},
}

-- Compact unlimited-stock vanilla trade goods seed (copper per unit)
local VENDOR_SEED     = {
    [2320]  = 10,   -- coarse thread
    [2321]  = 100,  -- fine thread
    [4291]  = 500,  -- silken thread
    [8343]  = 2000, -- heavy silken thread
    [14341] = 5000, -- rune thread
    [2324]  = 25,   -- bleach
    [2604]  = 50,   -- red dye
    [6260]  = 50,   -- blue dye
    [2605]  = 100,  -- green dye
    [4340]  = 100,  -- gray dye
    [6261]  = 250,  -- orange dye
    [4341]  = 500,  -- yellow dye
    [4342]  = 2500, -- purple dye
    [2880]  = 100,  -- weak flux
    [3466]  = 2000, -- strong flux
    [3857]  = 500,  -- coal
    [3371]  = 4,    -- empty vial (20c / 5)
    [3372]  = 200,  -- leaded vial
    [8925]  = 2000, -- crystal vial
    [6217]  = 124,  -- copper rod
    [2678]  = 10,   -- mild spices
    [2692]  = 20,   -- hot spices
    [3713]  = 40,   -- soothing spices
    [159]   = 25,   -- refreshing spring water
    [1179]  = 125,  -- ice cold milk
    [4289]  = 50,   -- salt
    [4470]  = 38,   -- simple wood
}

-- Session state & flat SoA primitive caches (zero per-item table allocation)
local tsmDownloadTime = 0
local tsmHooked       = false
local atrRegistered   = false
local dbRef           = nil

local ahPriceCache    = {} -- [itemID] = number | false
local ahSourceCache   = {} -- [itemID] = "tsm" | "atr"
local ahAgeCache      = {} -- [itemID] = number (seconds)
local ahOutlierCache  = {} -- [itemID] = string (outlier note) | false
local soldCache       = {} -- [itemID] = number | false (lazy: dbregionsoldperday)
local tsmVendorCache  = {} -- [itemID] = number | false (lazy: vendorbuy)
local bindCache       = {} -- [itemID] = number (bindType: static across scans)
local sellPriceCache  = {} -- [itemID] = number (copper) | 0 (unsellable)
local sellRequested   = {} -- [itemID] = true
local sellDebounce    = false
local SyncSellRequestListener

-- ── Settings ─────────────────────────────────────────────────────────────────

local function EnsureDB()
    local root = _G.SfuiDB
    if dbRef and root and root.crafting == dbRef then
        return dbRef
    end
    root = root or {}
    _G.SfuiDB = root
    if type(root.crafting) ~= "table" then
        root.crafting = {}
    end
    local db = root.crafting
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then
            db[k] = (type(v) == "table") and {} or v
        end
    end
    if type(db.vendorPrices) ~= "table" then
        db.vendorPrices = {}
    end
    dbRef = db
    return db
end

function C.GetSettings()
    return EnsureDB()
end

function C.GetSetting(key)
    local db = EnsureDB()
    return db[key]
end

function C.IsEnabled()
    return EnsureDB().enabled ~= false
end

function C.GetAHCut()
    local cut = tonumber(EnsureDB().ahCut)
    if not cut or cut < 0 or cut > 0.5 then return 0.05 end
    return cut
end

function C.GetOutlierRatio()
    local ratio = tonumber(EnsureDB().outlierRatio)
    if not ratio or ratio < 1.1 then return 2.0 end
    return ratio
end

function P.InvalidateCache()
    wipe(ahPriceCache)
    wipe(ahSourceCache)
    wipe(ahAgeCache)
    wipe(ahOutlierCache)
    wipe(soldCache)
    wipe(tsmVendorCache)
    if C.engine and C.engine.InvalidateCache then
        C.engine.InvalidateCache()
    end
end

function C.SetSetting(key, val)
    local db = EnsureDB()
    if db[key] == val then return end
    db[key] = val
    P.InvalidateCache()
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_CRAFTING_SETTINGS_CHANGED", key, val)
    end
end

function C.ResetDefaults()
    dbRef = nil
    local db = EnsureDB()
    local savedVendor = db.vendorPrices
    local savedAtrTime = db.atrLastUpdate
    for k, v in pairs(DEFAULTS) do
        if k ~= "vendorPrices" and k ~= "atrLastUpdate" then
            db[k] = (type(v) == "table") and {} or v
        end
    end
    db.vendorPrices = savedVendor or {}
    db.atrLastUpdate = savedAtrTime or 0
    P.InvalidateCache()
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_CRAFTING_SETTINGS_CHANGED", "reset", true)
    end
end

-- ── Freshness Timestamps (TSM & Auctionator) ─────────────────────────────────

local function IsTSMRealmAuctionTag(tag)
    if type(tag) ~= "string" then return false end
    if tag:sub(1, 10) ~= "AUCTIONDB_" then return false end
    if tag:sub(1, 17) == "AUCTIONDB_REGION_" then return false end
    return true
end

local function OnTSMAppHelperLoadData(tag, _, data)
    if not IsTSMRealmAuctionTag(tag) or type(data) ~= "string" then return end
    local ts = tonumber(data:match("downloadTime=(%d+)"))
    if ts and ts > tsmDownloadTime then
        tsmDownloadTime = ts
        P.InvalidateCache()
    end
end

local function TryHookTSM()
    if tsmHooked then return end
    if type(_G.TSM_APPHELPER_LOAD_DATA) == "function" and type(_G.hooksecurefunc) == "function" then
        _G.hooksecurefunc("TSM_APPHELPER_LOAD_DATA", OnTSMAppHelperLoadData)
        tsmHooked = true
    end
end

function P.GetTSMTimestamp()
    local fullScanTime = 0
    local appDB = _G.TradeSkillMaster_AppHelperDB
    if type(appDB) == "table" and type(appDB.fullScan) == "table" then
        fullScanTime = tonumber(appDB.fullScan.updateTime) or 0
    end
    return math_max(tsmDownloadTime, fullScanTime)
end

local function OnAuctionatorDBUpdate()
    local db = EnsureDB()
    db.atrLastUpdate = time()
    P.InvalidateCache()
    if sfui.events and sfui.events.SendMessage then
        sfui.events.SendMessage("SFUI_CRAFTING_PRICES_UPDATED", "auctionator")
    end
end

local function TryRegisterAuctionator()
    if atrRegistered then return end
    local atr = _G.Auctionator
    local api = atr and atr.API and atr.API.v1
    if api and type(api.RegisterForDBUpdate) == "function" then
        atrRegistered = true
        api.RegisterForDBUpdate(CALLER_ID, OnAuctionatorDBUpdate)
    end
end

function P.GetAuctionatorGlobalTimestamp()
    local atr = _G.Auctionator
    local saved = atr and atr.SavedState
    local replicate = (type(saved) == "table" and tonumber(saved.TimeOfLastReplicateScan)) or 0
    local own = tonumber(EnsureDB().atrLastUpdate) or 0
    return math_max(replicate, own)
end

local function GetAuctionatorAPI()
    local atr = _G.Auctionator
    return atr and atr.API and atr.API.v1 or nil
end

function P.GetAuctionatorItemTimestamp(itemID, now)
    local api = GetAuctionatorAPI()
    if not api then return 0, nil end
    now = now or time()
    local globalTs = P.GetAuctionatorGlobalTimestamp()
    local ageDays = type(api.GetAuctionAgeByItemID) == "function" and api.GetAuctionAgeByItemID(CALLER_ID, itemID) or nil
    if type(ageDays) ~= "number" or issecretvalue(ageDays) then
        return 0, nil
    end
    if ageDays <= 0 then
        local ts = (globalTs > 0) and globalTs or math_max(0, now - SECONDS_12H)
        return ts, math_max(0, now - ts)
    end
    local capTs = math_max(0, now - ageDays * SECONDS_DAY)
    local ts = (globalTs > 0) and math_min(globalTs, capTs) or capTs
    return ts, math_max(0, now - ts)
end

-- ── Provider Lookups (lazy per-field, flat SoA caches) ───────────────────────

local function QueryTSMNumber(api, source, itemStr)
    local raw = api.GetCustomPriceValue(source, itemStr)
    if raw == nil or issecretvalue(raw) then return nil end
    if type(raw) == "number" then return raw end
    return tonumber(raw)
end

function P.GetTSMPrice(itemID)
    if not itemID then return nil end
    local api = _G.TSM_API
    if not api or type(api.GetCustomPriceValue) ~= "function" then
        return nil
    end
    local itemStr = "i:" .. itemID
    local buyout = QueryTSMNumber(api, "dbminbuyout", itemStr)
    if not buyout or buyout <= 0 then buyout = nil end
    local market = QueryTSMNumber(api, "dbmarket", itemStr)
    if not market or market <= 0 then market = nil end
    local price = buyout or market
    return price, market, buyout
end

function P.GetAuctionatorPrice(itemID)
    if not itemID then return nil end
    local api = GetAuctionatorAPI()
    if not api or type(api.GetAuctionPriceByItemID) ~= "function" then return nil end
    local p = api.GetAuctionPriceByItemID(CALLER_ID, itemID)
    if type(p) == "number" and not issecretvalue(p) and p > 0 then
        return p
    end
    return nil
end

--- Unified AH price lookup: TSM (`dbminbuyout` -> `dbmarket`) primary,
--- overridden by Auctionator only when Auctionator's item timestamp is newer than TSM (or TSM has no price).
--- @param itemID number
--- @return number|nil price, string|nil source, number|nil ageSec, boolean isOutlier, string|nil outlierNote
function P.GetAHPrice(itemID)
    if not itemID then return nil, nil, nil, false, nil end
    local cachedPrice = ahPriceCache[itemID]
    if cachedPrice ~= nil then
        if cachedPrice == false then
            return nil, nil, nil, false, nil
        end
        local note = ahOutlierCache[itemID]
        return cachedPrice, ahSourceCache[itemID], ahAgeCache[itemID], (note ~= false and note ~= nil),
            (note ~= false) and note or nil
    end

    local now = time()
    local tsmPrice, tsmMarket, tsmBuyout = P.GetTSMPrice(itemID)
    local tsmTs = P.GetTSMTimestamp()
    local tsmAge = (tsmTs > 0) and math_max(0, now - tsmTs) or nil

    local atrPrice = P.GetAuctionatorPrice(itemID)
    local atrTs, atrAge = 0, nil
    if atrPrice then
        atrTs, atrAge = P.GetAuctionatorItemTimestamp(itemID, now)
    end

    local useAtr = false
    if atrPrice then
        if not tsmPrice then
            useAtr = true
        elseif atrTs > 0 and atrTs > tsmTs then
            useAtr = true
        end
    end

    local finalPrice, finalSource, finalAge
    if useAtr then
        finalPrice  = atrPrice
        finalSource = "atr"
        finalAge    = atrAge
    elseif tsmPrice then
        finalPrice  = tsmPrice
        finalSource = "tsm"
        finalAge    = tsmAge
    else
        ahPriceCache[itemID] = false
        return nil, nil, nil, false, nil
    end

    local outlierNote = false
    local outlierRatio = C.GetOutlierRatio()

    if tsmBuyout and tsmMarket and tsmMarket > 0 and tsmBuyout > tsmMarket * outlierRatio then
        outlierNote = string_format("buyout %.1fx market", tsmBuyout / tsmMarket)
    elseif tsmPrice and atrPrice and finalAge and finalAge < SECONDS_DAY then
        local tAge = tsmAge or SECONDS_DAY
        local aAge = atrAge or SECONDS_DAY
        if tAge < SECONDS_DAY and aAge < SECONDS_DAY then
            local hi = math_max(tsmPrice, atrPrice)
            local lo = math_min(tsmPrice, atrPrice)
            if lo > 0 and (hi / lo) > 2.5 then
                outlierNote = string_format("tsm vs atr %.1fx gap", hi / lo)
            end
        end
    end

    ahPriceCache[itemID]   = finalPrice
    ahSourceCache[itemID]  = finalSource
    ahAgeCache[itemID]     = finalAge
    ahOutlierCache[itemID] = outlierNote

    return finalPrice, finalSource, finalAge, (outlierNote ~= false), (outlierNote ~= false) and outlierNote or nil
end

-- ── Vendor Buy / Sell Prices & Shared Item Helpers ───────────────────────────

function P.GetVendorBuyPrice(itemID)
    if not itemID then return nil end
    local db = EnsureDB()
    local learned = db.vendorPrices[itemID]
    if type(learned) == "number" and learned > 0 then
        return learned, "vendor"
    end
    local seed = VENDOR_SEED[itemID]
    if seed then
        return seed, "vendor"
    end
    local cached = tsmVendorCache[itemID]
    if cached ~= nil then
        return (cached ~= false) and cached or nil, (cached ~= false) and "vendor" or nil
    end
    local api = _G.TSM_API
    if api and type(api.GetCustomPriceValue) == "function" then
        local v = QueryTSMNumber(api, "vendorbuy", "i:" .. itemID)
        if v and v > 0 then
            tsmVendorCache[itemID] = v
            return v, "vendor"
        end
    end
    tsmVendorCache[itemID] = false
    return nil
end

function P.GetReagentBuyPrice(itemID)
    if not itemID then return nil end
    local ahPrice, ahSource, ahAge, isOutlier, outlierNote = P.GetAHPrice(itemID)
    local vendorPrice = P.GetVendorBuyPrice(itemID)
    local preferVendor = (EnsureDB().useVendorWhenCheaper ~= false)

    if vendorPrice and (not ahPrice or (preferVendor and vendorPrice <= ahPrice)) then
        return vendorPrice, "vendor", "vendor", nil, false, nil
    end
    if ahPrice then
        return ahPrice, "ah", ahSource, ahAge, isOutlier, outlierNote
    end
    return nil
end

local function PopulateItemMetadata(itemID)
    local cItem = _G.C_Item
    local getInfo = (cItem and cItem.GetItemInfo) or _G.GetItemInfo
    if type(getInfo) ~= "function" then return false end

    local name, _, _, _, _, _, _, _, _, _, sellPrice, _, _, bindType = getInfo(itemID)
    if name and not issecretvalue(name) then
        sellPriceCache[itemID] = (type(sellPrice) == "number" and not issecretvalue(sellPrice) and sellPrice > 0) and
        sellPrice or 0
        if type(bindType) == "number" and not issecretvalue(bindType) then
            bindCache[itemID] = bindType
        else
            bindCache[itemID] = 0
        end
        return true
    end
    return false
end

function P.GetVendorSellPrice(itemID)
    if not itemID then return nil end
    local cached = sellPriceCache[itemID]
    if cached ~= nil then
        return (cached > 0) and cached or nil, nil
    end

    if PopulateItemMetadata(itemID) then
        local v = sellPriceCache[itemID]
        return (v and v > 0) and v or nil, nil
    end

    local cItem = _G.C_Item
    if not sellRequested[itemID] and cItem and type(cItem.RequestLoadItemDataByID) == "function" then
        sellRequested[itemID] = true
        if SyncSellRequestListener then SyncSellRequestListener(true) end
        cItem.RequestLoadItemDataByID(itemID)
    end
    return nil, "pending"
end

function P.IsTradeable(itemID)
    if not itemID then return true end
    local bindType = bindCache[itemID]
    if bindType == nil then
        PopulateItemMetadata(itemID)
        bindType = bindCache[itemID]
    end
    return bindType ~= 1 and bindType ~= 4
end

function P.GetSoldPerDay(itemID)
    if not itemID then return nil end
    local cached = soldCache[itemID]
    if cached ~= nil then
        return (cached ~= false) and cached or nil
    end
    local api = _G.TSM_API
    if api and type(api.GetCustomPriceValue) == "function" then
        local v = QueryTSMNumber(api, "dbregionsoldperday", "i:" .. itemID)
        if v and v >= 0 then
            soldCache[itemID] = v
            return v
        end
    end
    soldCache[itemID] = false
    return nil
end

function P.ItemIDFromLink(link)
    if type(link) ~= "string" or issecretvalue(link) then return nil end
    if sfui.items and sfui.items.get_item_id then
        local id = sfui.items.get_item_id(link)
        if id then return id end
    end
    return tonumber(link:match("item:(%d+)"))
end

function P.GetItemName(itemID)
    if not itemID then return "item" end
    local cItem = _G.C_Item
    local n = cItem and cItem.GetItemNameByID and cItem.GetItemNameByID(itemID)
    if (not n or issecretvalue(n)) and common.get_item_info then
        n = common.get_item_info(itemID)
    end
    if n and not issecretvalue(n) and n ~= "" then
        return n
    end
    return "item #" .. tostring(itemID)
end

function P.SearchAuctionator(terms, recipeLabel, estCost)
    local label = (type(recipeLabel) == "string" and recipeLabel ~= "") and recipeLabel:lower() or nil
    if type(terms) ~= "table" or #terms == 0 then
        if common.print and label then
            common.print("all reagents ready for " .. label .. ".")
        end
        return false
    end
    local ahOpen = (_G.AuctionHouseFrame and _G.AuctionHouseFrame:IsShown())
        or (_G.AuctionFrame and _G.AuctionFrame:IsShown())
    local api = GetAuctionatorAPI()
    if ahOpen and api and type(api.MultiSearchExact) == "function" then
        api.MultiSearchExact(CALLER_ID, terms)
        return true
    end
    if common.print then
        local estStr = (type(estCost) == "number" and estCost > 0)
            and (" (~" .. C.FormatMoneyCompact(estCost) .. ")")
            or ""
        common.print("missing mats for " .. (label or "recipe") .. estStr .. ": " .. table.concat(terms, ", "))
    end
    return false
end

function C.BasicReagentType()
    local e = _G.Enum
    return (e and e.CraftingReagentType and e.CraftingReagentType.Basic) or 0
end

function P.GetItemValue(itemID)
    if not itemID then return nil, nil end
    local ahPrice, src, age, isOutlier, note = P.GetAHPrice(itemID)
    if ahPrice and ahPrice > 0 then
        return ahPrice, src, age, isOutlier, note
    end
    local sellPrice = P.GetVendorSellPrice(itemID)
    if sellPrice and sellPrice > 0 then
        return sellPrice, "vendor", nil, false, nil
    end
    return nil, nil
end

function P.HasAnyPriceSource()
    local api = _G.TSM_API
    if api and type(api.GetCustomPriceValue) == "function" then return true end
    local atr = GetAuctionatorAPI()
    if atr and type(atr.GetAuctionPriceByItemID) == "function" then return true end
    return false
end

function P.GetSourceSummary()
    local parts = {}
    local now = time()
    local tsmApi = _G.TSM_API
    if tsmApi and type(tsmApi.GetCustomPriceValue) == "function" then
        local tsmTs = P.GetTSMTimestamp()
        if tsmTs > 0 then
            parts[#parts + 1] = "tsm " .. C.FormatAge(math_max(0, now - tsmTs))
        else
            parts[#parts + 1] = "tsm active"
        end
    end
    local atrApi = GetAuctionatorAPI()
    if atrApi and type(atrApi.GetAuctionPriceByItemID) == "function" then
        local atrTs = P.GetAuctionatorGlobalTimestamp()
        if atrTs > 0 then
            parts[#parts + 1] = "atr " .. C.FormatAge(math_max(0, now - atrTs))
        else
            parts[#parts + 1] = "atr loaded"
        end
    end
    if #parts == 0 then
        return "no price addon loaded"
    end
    return table.concat(parts, " · ") .. " (dbminbuyout)"
end

-- ── Merchant Learning ────────────────────────────────────────────────────────

local function ReadMerchantItemPrice(index)
    local getLink = _G.GetMerchantItemLink
    local link = getLink and getLink(index)
    local itemID = P.ItemIDFromLink(link)
    if not itemID then return nil end

    local price, stack, extended, numAvailable
    local getMerchantInfo = (_G.C_MerchantFrame and _G.C_MerchantFrame.GetItemInfo)
        or (sfui.api and sfui.api.GetMerchantItemInfo)
    if type(getMerchantInfo) == "function" then
        local info = getMerchantInfo(index)
        if type(info) == "table" and not issecretvalue(info) then
            price        = info.price
            stack        = info.stackCount or info.quantity
            extended     = info.hasExtendedCost
            numAvailable = info.numAvailable
        end
    elseif type(_G.GetMerchantItemInfo) == "function" then
        local _, _, p, q, na, _, _, ext = _G.GetMerchantItemInfo(index)
        price, stack, numAvailable, extended = p, q, na, ext
    end

    if issecretvalue(price) or issecretvalue(stack) or issecretvalue(numAvailable) or issecretvalue(extended) then
        return nil
    end
    if _G.GetMerchantItemCostInfo then
        local costCount = _G.GetMerchantItemCostInfo(index)
        if not issecretvalue(costCount) and type(costCount) == "number" and costCount > 0 then
            extended = true
        end
    end
    if type(price) ~= "number" or price <= 0 or extended then return nil end
    if type(numAvailable) == "number" and numAvailable >= 0 then return nil end -- skip limited stock
    stack = (type(stack) == "number" and stack > 0) and stack or 1
    return itemID, price / stack
end

local function LearnMerchantVendorPrices()
    local db = EnsureDB()
    local num = _G.GetMerchantNumItems and _G.GetMerchantNumItems()
    if type(num) ~= "number" or issecretvalue(num) or num <= 0 then return end
    local changed = false
    for i = 1, num do
        local itemID, unit = ReadMerchantItemPrice(i)
        if itemID and unit and db.vendorPrices[itemID] ~= unit then
            db.vendorPrices[itemID] = unit
            changed = true
        end
    end
    if changed then
        P.InvalidateCache()
        if sfui.events and sfui.events.SendMessage then
            sfui.events.SendMessage("SFUI_CRAFTING_PRICES_UPDATED", "vendor")
        end
    end
end

-- ── Formatting Helpers (strictly lowercase) ──────────────────────────────────

local function SplitMoneyUnits(absVal)
    local g = math_floor(absVal / 10000)
    local s = math_floor((absVal % 10000) / 100)
    local c = math_floor(absVal % 100 + 0.5)
    if c >= 100 then
        s = s + 1
        c = c - 100
    end
    if s >= 100 then
        g = g + 1
        s = s - 100
    end
    return g, s, c
end

function C.FormatMoneyCompact(copper)
    if type(copper) ~= "number" then return "—" end
    local absVal = math_abs(copper)
    if absVal < 0.5 then return "0c" end
    local g, s, c = SplitMoneyUnits(absVal)
    if g >= 100 then
        return string_format("%dg", g)
    elseif g >= 1 then
        if s > 0 then
            return string_format("%dg%ds", g, s)
        end
        return string_format("%dg", g)
    elseif s >= 1 then
        if c > 0 and s < 10 then
            return string_format("%ds%dc", s, c)
        end
        return string_format("%ds", s)
    end
    return string_format("%dc", c)
end

function C.FormatMoneyColored(copper)
    if type(copper) ~= "number" then return "|cff666666—|r" end
    local absVal = math_abs(copper)
    if absVal < 0.5 then return "|cffeda55f0c|r" end
    local g, s, c = SplitMoneyUnits(absVal)
    if g >= 100 then
        return string_format("|cffffd100%dg|r", g)
    elseif g >= 1 then
        if s > 0 then
            return string_format("|cffffd100%dg|r|cffc7c7cf%ds|r", g, s)
        end
        return string_format("|cffffd100%dg|r", g)
    elseif s >= 1 then
        if c > 0 and s < 10 then
            return string_format("|cffc7c7cf%ds|r|cffeda55f%dc|r", s, c)
        end
        return string_format("|cffc7c7cf%ds|r", s)
    end
    return string_format("|cffeda55f%dc|r", c)
end

function C.FormatMoneySigned(copper)
    if type(copper) ~= "number" then return "—" end
    if copper >= 0.5 then
        return "+" .. C.FormatMoneyCompact(copper)
    elseif copper <= -0.5 then
        return "-" .. C.FormatMoneyCompact(-copper)
    end
    return "0c"
end

function C.FormatMargin(margin)
    if type(margin) ~= "number" then return nil end
    local pct = math_floor(margin * 100 + 0.5)
    if pct > 999 then pct = 999 elseif pct < -999 then pct = -999 end
    return (pct > 0) and string_format("+%d%%", pct) or string_format("%d%%", pct)
end

function C.FormatAge(seconds)
    if type(seconds) ~= "number" or seconds < 0 then return "?" end
    if seconds < 60 then return string_format("%ds", math_floor(seconds)) end
    if seconds < 3600 then return string_format("%dm", math_floor(seconds / 60)) end
    if seconds < SECONDS_DAY then return string_format("%dh", math_floor(seconds / 3600)) end
    return string_format("%dd", math_floor(seconds / SECONDS_DAY))
end

function C.FormatProfitTag(net, margin, isOutlier, mode)
    if type(net) ~= "number" then
        return "|cff666666—|r"
    end
    mode = mode or EnsureDB().tagMode or "profit"
    local hex = (net >= 0) and "40e070" or "ff5555"
    local bang = isOutlier and "|cffffaa33!|r" or ""
    local profitStr = string_format("|cff%s%s|r", hex, C.FormatMoneySigned(net))
    local marginStr = margin and C.FormatMargin(margin) or nil

    if mode == "margin" and marginStr then
        return string_format("|cff%s%s|r%s", hex, marginStr, bang)
    elseif mode == "both" and marginStr then
        return string_format("%s |cff888888(%s)|r%s", profitStr, marginStr, bang)
    end
    return profitStr .. bang
end

P.FormatCompact = C.FormatMoneyCompact
P.FormatColored = C.FormatMoneyColored
P.FormatSigned  = C.FormatMoneySigned

-- ── Event Hooks ──────────────────────────────────────────────────────────────

TryHookTSM()
TryRegisterAuctionator()

if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_LOGIN", function()
        dbRef = nil
        EnsureDB()
        TryHookTSM()
        TryRegisterAuctionator()
        P.InvalidateCache()
    end)

    sfui.events.RegisterEvent("ADDON_LOADED", function(_, loadedAddon)
        if loadedAddon == "TradeSkillMaster" or loadedAddon == "TradeSkillMaster_AppHelper" then
            TryHookTSM()
            P.InvalidateCache()
        elseif loadedAddon == "Auctionator" then
            TryRegisterAuctionator()
            P.InvalidateCache()
        end
    end)

    sfui.events.RegisterEvent("MERCHANT_SHOW", LearnMerchantVendorPrices)
    sfui.events.RegisterEvent("MERCHANT_UPDATE", LearnMerchantVendorPrices)

    local sellListening = false
    local lastSellItemID = nil
    local function FireVendorUpdate()
        sellDebounce = false
        if sfui.events and sfui.events.SendMessage then
            sfui.events.SendMessage("SFUI_CRAFTING_ITEMS_CACHED", lastSellItemID)
        end
    end

    local function OnSellItemInfoReceived(_, itemID, success)
        if not itemID or not sellRequested[itemID] then return end
        sellRequested[itemID] = nil
        if next(sellRequested) == nil and SyncSellRequestListener then
            SyncSellRequestListener(false)
        end
        if success == false then
            sellPriceCache[itemID] = 0
            bindCache[itemID] = 0
            return
        end
        lastSellItemID = itemID
        if sellDebounce then return end
        sellDebounce = true
        if _G.C_Timer and _G.C_Timer.After then
            _G.C_Timer.After(0.4, FireVendorUpdate)
        else
            FireVendorUpdate()
        end
    end

    SyncSellRequestListener = function(active)
        local want = active == true and (next(sellRequested) ~= nil)
        if want == sellListening then return end
        sellListening = want
        if want then
            sfui.events.RegisterEvent("GET_ITEM_INFO_RECEIVED", OnSellItemInfoReceived)
        elseif sfui.events.UnregisterEvent then
            sfui.events.UnregisterEvent("GET_ITEM_INFO_RECEIVED", OnSellItemInfoReceived)
        end
    end
    if next(sellRequested) ~= nil then
        SyncSellRequestListener(true)
    end
end
