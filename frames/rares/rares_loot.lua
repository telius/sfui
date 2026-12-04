local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.rares = sfui.rares or {}
sfui.rares.loot = sfui.rares.loot or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/rares/rares_loot.lua
--  Rare & Treasure Loot Decoder, Upgrade/Wishlist Evaluation & Tooltip Helper
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local R = sfui.rares
local L = R.loot
local _G = _G
local pairs, ipairs = _G.pairs, _G.ipairs
local tonumber, tostring = _G.tonumber, _G.tostring
local math_floor = math.floor
local string_format = string.format
local string_sub = string.sub
local table_sort = table.sort

L._lootRev = 1

local itemIndex = nil
local itemIndexRev = 0
local EMPTY_SOURCES = {}

function L.BumpLootRevision()
    L._lootRev = L._lootRev + 1
end

local function parse_first_coord_code(code)
    if not code or #code < 8 then return nil, nil end
    local ix = tonumber(string_sub(code, 1, 4))
    local iy = tonumber(string_sub(code, 5, 8))
    if not ix or not iy then return nil, nil end
    return ix / 10000, iy / 10000
end

local function sort_item_sources(a, b)
    if a.kind ~= b.kind then
        return a.kind == "rare"
    end
    if (a.pct or 0) ~= (b.pct or 0) then
        return (a.pct or 0) > (b.pct or 0)
    end
    return (a.id or 0) < (b.id or 0)
end

local function build_item_index()
    local idx = {}
    local data = sfui.rares_data
    if not data then
        itemIndex = idx
        itemIndexRev = L._lootRev
        return idx
    end

    -- Helper map: objID -> { mapID, x, y, level } for first map in BY_MAP
    local treasureFirst = {}
    if data.BY_MAP then
        local mapIDs = {}
        for mid in pairs(data.BY_MAP) do
            mapIDs[#mapIDs + 1] = mid
        end
        table_sort(mapIDs)
        for _, mid in ipairs(mapIDs) do
            local mRec = data.BY_MAP[mid]
            if mRec and mRec.t then
                local _, _, _, _, zMax = R.GetZoneInfo(mid)
                for oid, cStr in pairs(mRec.t) do
                    if not treasureFirst[oid] and type(cStr) == "string" then
                        local cCode = cStr:match("^(%d%d%d%d%d%d%d%d)")
                        local tx, ty = parse_first_coord_code(cCode)
                        if tx and ty then
                            treasureFirst[oid] = { mapID = mid, x = tx, y = ty, level = zMax }
                        end
                    end
                end
            end
        end
    end

    local sightings = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.sightings
    local seenRarePair = {}

    if data.RARES then
        for npcID, raw in pairs(data.RARES) do
            local dropsRaw = raw[6]
            if dropsRaw and dropsRaw ~= "" then
                local flags = raw[4] or 0
                local isNew = (flags % 2 == 1)
                local isElite = (math_floor(flags / 2) % 2 == 1)
                local level = raw[3] or raw[2]
                local cStr = raw[5] or ""
                local mStr, cCode = cStr:match("^(%d+):(%d%d%d%d%d%d%d%d)")
                local mapID = tonumber(mStr)
                local rx, ry = parse_first_coord_code(cCode)
                if not mapID and type(sightings) == "table" then
                    local s = sightings[npcID] or sightings[tostring(npcID)]
                    if type(s) == "table" and s.m and s.x and s.y then
                        mapID, rx, ry = tonumber(s.m), tonumber(s.x), tonumber(s.y)
                    end
                end

                for token in dropsRaw:gmatch("([^,]+)") do
                    local idStr, pct10Str = token:match("^(%d+):(%d+)")
                    local itemID = tonumber(idStr)
                    if itemID and itemID > 0 then
                        local bucket = idx[itemID]
                        if not bucket then
                            bucket = {}
                            idx[itemID] = bucket
                        end
                        bucket[#bucket + 1] = {
                            kind    = "rare",
                            id      = npcID,
                            name    = raw[1] or ("rare " .. tostring(npcID)),
                            mapID   = mapID,
                            x       = rx,
                            y       = ry,
                            pct     = (tonumber(pct10Str) or 0) / 10,
                            level   = level,
                            isElite = isElite,
                            isNew   = isNew,
                        }
                        seenRarePair[tostring(itemID) .. ":" .. tostring(npcID)] = true
                    end
                end
            end
        end
    end

    if data.TREASURES then
        for objID, raw in pairs(data.TREASURES) do
            local dropsRaw = raw[3]
            if dropsRaw and dropsRaw ~= "" then
                local flags = raw[2] or 0
                local isNew = (flags % 2 == 1)
                local loc = treasureFirst[objID]
                for token in dropsRaw:gmatch("([^,]+)") do
                    local idStr, pct10Str = token:match("^(%d+):(%d+)")
                    local itemID = tonumber(idStr)
                    if itemID and itemID > 0 then
                        local bucket = idx[itemID]
                        if not bucket then
                            bucket = {}
                            idx[itemID] = bucket
                        end
                        bucket[#bucket + 1] = {
                            kind    = "treasure",
                            id      = objID,
                            name    = raw[1] or ("treasure " .. tostring(objID)),
                            mapID   = loc and loc.mapID or nil,
                            x       = loc and loc.x or nil,
                            y       = loc and loc.y or nil,
                            pct     = (tonumber(pct10Str) or 0) / 10,
                            level   = loc and loc.level or nil,
                            isElite = false,
                            isNew   = isNew,
                        }
                    end
                end
            end
        end
    end

    -- Merge recorded loot from SfuiDB.rares.loot (rares only)
    local lootStore = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.loot
    if type(lootStore) == "table" then
        for k, tbl in pairs(lootStore) do
            local npcID = tonumber(k)
            if npcID and type(tbl) == "table" then
                local raw = data.RARES and data.RARES[npcID]
                local s = type(sightings) == "table" and (sightings[npcID] or sightings[tostring(npcID)]) or nil
                local rName = (raw and raw[1]) or (s and s.n) or ("rare " .. tostring(npcID))
                local rLvl = (raw and (raw[3] or raw[2])) or (s and s.lv)
                local flags = raw and raw[4] or 0
                local isElite = raw and (math_floor(flags / 2) % 2 == 1) or (s and s.c == "rareelite") or false
                local isNew = raw and (flags % 2 == 1) or (npcID >= 200000)
                local cStr = raw and raw[5] or ""
                local mStr, cCode = cStr:match("^(%d+):(%d%d%d%d%d%d%d%d)")
                local mapID = tonumber(mStr) or (s and tonumber(s.m))
                local rx, ry = parse_first_coord_code(cCode)
                if not rx and s and s.x and s.y then
                    rx, ry = tonumber(s.x), tonumber(s.y)
                end
                for ik in pairs(tbl) do
                    local itemID = tonumber(ik)
                    if itemID and itemID > 0 and not seenRarePair[tostring(itemID) .. ":" .. tostring(npcID)] then
                        seenRarePair[tostring(itemID) .. ":" .. tostring(npcID)] = true
                        local bucket = idx[itemID]
                        if not bucket then
                            bucket = {}
                            idx[itemID] = bucket
                        end
                        bucket[#bucket + 1] = {
                            kind    = "rare",
                            id      = npcID,
                            name    = rName,
                            mapID   = mapID,
                            x       = rx,
                            y       = ry,
                            pct     = 0,
                            level   = rLvl,
                            isElite = isElite,
                            isNew   = isNew,
                        }
                    end
                end
            end
        end
    end

    for _, bucket in pairs(idx) do
        table_sort(bucket, sort_item_sources)
    end

    itemIndex = idx
    itemIndexRev = L._lootRev
    return idx
end

function L.GetItemIndex()
    if not itemIndex or itemIndexRev ~= L._lootRev then
        return build_item_index()
    end
    return itemIndex
end

function L.GetItemSources(itemID)
    itemID = tonumber(itemID)
    if not itemID then return EMPTY_SOURCES end
    local idx = L.GetItemIndex()
    return idx[itemID] or EMPTY_SOURCES
end

local function decode_raw_drops(dropsRaw)
    local list = {}
    if not dropsRaw or dropsRaw == "" then return list end
    for token in dropsRaw:gmatch("([^,]+)") do
        local idStr, pct10Str, qualStr, newStr = token:match("^(%d+):(%d+):(%d+):?(%d*)$")
        local itemID = tonumber(idStr)
        if itemID and itemID > 0 then
            local pct10 = tonumber(pct10Str) or 0
            local qual = tonumber(qualStr) or 1
            local isNew = (newStr == "1") or (itemID >= 200000)
            list[#list + 1] = {
                itemID   = itemID,
                pct      = pct10 / 10,
                quality  = qual,
                isNew    = isNew,
                recorded = false,
            }
        end
    end
    return list
end

function L.GetDrops(entry)
    if not entry then return {} end
    if entry._drops and entry._dropsRev == L._lootRev then
        return entry._drops
    end

    local list = decode_raw_drops(entry.dropsRaw)
    if entry.kind == "rare" then
        local seenIDs = {}
        for _, d in ipairs(list) do
            seenIDs[d.itemID] = true
        end
        local lootStore = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.loot
        local extraTbl = lootStore and (lootStore[entry.id] or lootStore[tostring(entry.id)])
        if type(extraTbl) == "table" then
            local extras = {}
            for k in pairs(extraTbl) do
                local iid = tonumber(k)
                if iid and iid > 0 and not seenIDs[iid] then
                    local qual = 1
                    if sfui.items and sfui.items.get_item_quality then
                        qual = sfui.items.get_item_quality(iid) or 1
                    end
                    extras[#extras + 1] = {
                        itemID   = iid,
                        pct      = 0,
                        quality  = qual,
                        isNew    = iid >= 200000,
                        recorded = true,
                    }
                end
            end
            table_sort(extras, function(a, b) return a.itemID < b.itemID end)
            for _, ex in ipairs(extras) do
                list[#list + 1] = ex
            end
        end
    end

    entry._drops = list
    entry._dropsRev = L._lootRev
    return list
end

local function check_item_upgrade(itemID, link)
    if sfui.gear and sfui.gear.EvaluateItemUpgradeMulti then
        local multi = sfui.gear.EvaluateItemUpgradeMulti(link or itemID, true)
        if not multi then return false end
        if multi.primary and multi.primary.isUpgrade then return true end
        if multi.offRoles and multi.offRoles[1] then return true end
        return false
    end
    if sfui.gear and sfui.gear.EvaluateItemUpgrade then
        local ev = sfui.gear.EvaluateItemUpgrade(link or itemID, nil, true)
        return (ev and ev.isUpgrade) and true or false
    end
    return false
end

function L.Evaluate(entry)
    if not entry then return nil end
    if entry._eval and entry._evalRev == R.revision and entry._evalLootRev == L._lootRev then
        return entry._eval
    end

    local drops = L.GetDrops(entry)
    local hasUpgrade = false
    local hasWishlist = false
    local notableItemID = nil

    local isWishFn = sfui.dungeonjournal and sfui.dungeonjournal.IsWishlisted
    local getInfoFn = sfui.items and sfui.items.get_item_info
    local reqLoadFn = sfui.items and sfui.items.request_item_load
    local isRecipeFn = sfui.recipes and sfui.recipes.IsRecipe

    for _, d in ipairs(drops) do
        local iid = d.itemID
        if isWishFn and isWishFn(iid) then
            hasWishlist = true
        end
        if not notableItemID and (d.quality >= 3 or d.isNew or (isRecipeFn and isRecipeFn(iid))) then
            notableItemID = iid
        end
        if d.quality >= 2 and not hasUpgrade then
            local name, link = nil, nil
            if getInfoFn then
                name, link = getInfoFn(iid)
            end
            if name then
                if check_item_upgrade(iid, link) then
                    hasUpgrade = true
                end
            elseif reqLoadFn then
                reqLoadFn(iid)
            end
        end
    end

    local res = {
        hasUpgrade    = hasUpgrade,
        hasWishlist   = hasWishlist,
        notableItemID = notableItemID,
    }
    entry._eval = res
    entry._evalRev = R.revision
    entry._evalLootRev = L._lootRev
    return res
end

function L.AddToTooltip(tip, entry, maxLines)
    if not tip or not entry then return end
    local drops = L.GetDrops(entry)
    if #drops == 0 then return end

    maxLines = maxLines or 6
    local getInfoFn = sfui.items and sfui.items.get_item_info
    local getQualColorFn = sfui.items and sfui.items.get_item_quality_color
    local getInstantFn = sfui.items and sfui.items.get_item_instant_info
    local reqLoadFn = sfui.items and sfui.items.request_item_load
    local isWishFn = sfui.dungeonjournal and sfui.dungeonjournal.IsWishlisted
    local buildTagsFn = sfui.dungeonjournal and sfui.dungeonjournal.BuildItemTags

    local count = (#drops < maxLines) and #drops or maxLines
    tip:AddLine(" ")
    tip:AddLine("notable loot:", 1, 0.82, 0.20)

    for i = 1, count do
        local d = drops[i]
        local iid = d.itemID
        local name, link, quality, icon

        if getInfoFn then
            local iName, iLink, iQual, _, _, _, _, _, _, iTex = getInfoFn(iid)
            name, link, quality, icon = iName, iLink, iQual, iTex
        end
        if not icon and getInstantFn then
            local _, _, _, _, tex = getInstantFn(iid)
            icon = tex
        end
        if not name and reqLoadFn then
            reqLoadFn(iid)
        end

        quality = quality or d.quality or 1
        local r, g, b = 1, 1, 1
        if getQualColorFn then
            r, g, b = getQualColorFn(quality)
        end

        local leftText = string_format("|T%s:13:13:0:0|t %s", tostring(icon or 134400), name and name:lower() or ("item #" .. iid))
        local rightText = ""
        if d.recorded then
            rightText = "|cff88ccffrecorded|r"
        elseif d.pct and d.pct > 0 then
            rightText = d.isNew
                and string_format("|cff66ff66%.1f%% · forever|r", d.pct)
                or string_format("|cffb3b3b3%.1f%%|r", d.pct)
        elseif d.isNew then
            rightText = "|cff66ff66seen in forever|r"
        end

        tip:AddDoubleLine(leftText, rightText, r, g, b, 0.8, 0.8, 0.8)

        if buildTagsFn then
            local isWish = isWishFn and isWishFn(iid) or false
            local tagText = buildTagsFn(iid, link, { isWish = isWish })
            if tagText and tagText ~= "" then
                tip:AddLine("    " .. tagText, 0.85, 0.85, 0.85)
            end
        end
    end

    if #drops > maxLines then
        tip:AddLine(string_format("|cff888888+%d more (click to open)|r", #drops - maxLines))
    end
end

-- ─── Item Tooltip Drop-Source Annotation ─────────────────────────────────────
local function get_accent_hex()
    local pal = sfui.theme and sfui.theme.GetPalette and sfui.theme.GetPalette()
    local accent = pal and pal.accentColor
    local a1 = (accent and accent[1]) or 1
    local a2 = (accent and accent[2]) or 0.82
    local a3 = (accent and accent[3]) or 0.20
    return (sfui.colors and sfui.colors.rgb_to_hex and sfui.colors.rgb_to_hex(a1, a2, a3)) or "ffd133"
end

local function render_rare_source_tooltip(tooltip, ctx)
    if not tooltip or not ctx then return end
    if sfui.dungeonjournal and sfui.dungeonjournal.GetDB and sfui.dungeonjournal.GetDB().showItemTooltips == false then
        return
    end
    local itemID = ctx.itemID
    if not itemID or tooltip._sfuiRareAnnotated == itemID then return end

    local sources = L.GetItemSources(itemID)
    if #sources == 0 then return end

    tooltip._sfuiRareAnnotated = itemID
    local hex = get_accent_hex()
    local limit = (#sources < 2) and #sources or 2

    for i = 1, limit do
        local s = sources[i]
        local kindStr = (s.kind == "treasure" and "treasure")
            or (s.isElite and "rare elite")
            or "rare"
        local zName = (s.mapID and R.GetZoneInfo(s.mapID)) or "world"
        local pctStr = (s.pct and s.pct > 0) and string_format(" (%.1f%%)", s.pct) or ""
        local line = string_format(
            "|cff%sdrops from:|r %s  ·  |cff888888%s · %s%s|r",
            hex,
            tostring(s.name or "rare"),
            kindStr,
            tostring(zName),
            pctStr
        )
        tooltip:AddLine(line, 1, 1, 1, true)
    end

    if #sources > 2 then
        tooltip:AddLine(string_format("|cff888888+%d more sources|r", #sources - 2), 0.7, 0.7, 0.7)
    end
end

local function clear_rare_tooltip(tooltip)
    if tooltip then
        tooltip._sfuiRareAnnotated = nil
    end
end

if sfui.tooltips and sfui.tooltips.RegisterItemProvider then
    sfui.tooltips.RegisterItemProvider("rare_source", 21, render_rare_source_tooltip)
    if sfui.tooltips.RegisterClearCallback then
        sfui.tooltips.RegisterClearCallback("rares_tooltips", clear_rare_tooltip)
    end
end
