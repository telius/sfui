local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.rares = sfui.rares or {}
sfui.rares.browser = sfui.rares.browser or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/rares/rares_tab_list.lua
--  Pooled Scroll List & Zone / Entry Filter Builders for the Rares Tab
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local R = sfui.rares
local B = R.browser
local _G = _G
local pairs, ipairs = _G.pairs, _G.ipairs
local tostring, tonumber = _G.tostring, _G.tonumber
local math_max = math.max
local string_format = string.format
local table_concat, table_sort = table.concat, table.sort

-- ─── Pooled Scroll List Widget ───────────────────────────────────────────────
local function create_list_row(parent, rowH, onClick)
    local btn = _G.CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetHeight(rowH)
    btn:RegisterForClicks("LeftButtonUp")
    if sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(btn, { 0.06, 0.06, 0.08, 0.85 }, { 0.16, 0.16, 0.20, 0.9 })
    end

    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetSize(rowH - 12, rowH - 12)
    icon:SetPoint("LEFT", btn, "LEFT", 6, 0)
    if sfui.widgets and sfui.widgets.set_square_icon_coords then
        sfui.widgets.set_square_icon_coords(icon)
    end
    btn.icon = icon

    local rightText = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rightText:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -6, -5)
    rightText:SetJustifyH("RIGHT")
    btn.rightText = rightText

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOPLEFT", icon, "RIGHT", 6, -1)
    label:SetPoint("RIGHT", rightText, "LEFT", -6, 0)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    btn.label = label

    local sub = btn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sub:SetPoint("BOTTOMLEFT", icon, "RIGHT", 6, 1)
    sub:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    sub:SetJustifyH("LEFT")
    sub:SetWordWrap(false)
    btn.sub = sub

    local hdr = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hdr:SetPoint("LEFT", btn, "LEFT", 6, 0)
    hdr:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
    hdr:SetJustifyH("LEFT")
    hdr:SetWordWrap(false)
    btn.hdr = hdr

    btn:SetScript("OnClick", function(self)
        if self._item and not self._item.isHeader and onClick then
            onClick(self._item)
        end
    end)

    return btn
end

function B.CreateList(parent, globalName, rowH, onSelect)
    rowH = rowH or 34
    local theme = sfui.theme
    local widgets = sfui.widgets

    local box = _G.CreateFrame("Frame", nil, parent, "BackdropTemplate")
    if theme and theme.ApplyContainerStyle then
        theme.ApplyContainerStyle(box)
    elseif sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(box, { 0.04, 0.04, 0.06, 0.9 }, { 0.2, 0.2, 0.25, 1 })
    end

    local sf, sc = widgets.create_scroll_frame(box, globalName, 10, 10)
    sf:SetPoint("TOPLEFT", box, "TOPLEFT", 4, -4)
    sf:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -22, 4)
    if theme and theme.ApplyScrollBarStyle and sf.ScrollBar then
        theme.ApplyScrollBarStyle(sf.ScrollBar)
    end

    sf:SetScript("OnSizeChanged", function(self, w)
        if w and w > 0 then sc:SetWidth(w) end
    end)

    local listObj = {
        frame       = box,
        scrollFrame = sf,
        scrollChild = sc,
        rows        = {},
        items       = {},
        selectedKey = nil,
    }

    local function style_row(btn, item)
        local pal = theme and theme.GetPalette and theme.GetPalette()
        local accent = pal and pal.accentColor or { 1.0, 0.78, 0.20, 1.0 }
        local dim = pal and pal.dimTextColor or { 0.62, 0.62, 0.66, 1.0 }
        local border = pal and pal.borderColor or { 0.18, 0.18, 0.22, 0.9 }
        local bg = pal and pal.containerColor or { 0.06, 0.06, 0.09, 0.9 }

        if item.isHeader then
            btn:SetBackdropColor(bg[1] or 0.06, bg[2] or 0.06, bg[3] or 0.09, 0.4)
            btn:SetBackdropBorderColor(0, 0, 0, 0)
            btn.hdr:SetTextColor(accent[1] or 1, accent[2] or 0.78, accent[3] or 0.2, 1)
            return
        end

        local selected = (listObj.selectedKey ~= nil and item.key == listObj.selectedKey)
        if selected then
            btn:SetBackdropColor(accent[1] * 0.18, accent[2] * 0.18, accent[3] * 0.18, 0.95)
            btn:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.95)
        elseif item.killed then
            btn:SetBackdropColor(bg[1] or 0.06, bg[2] or 0.06, bg[3] or 0.09, 0.85)
            btn:SetBackdropBorderColor(0.20, 0.55, 0.28, 0.75)
        else
            btn:SetBackdropColor(bg[1] or 0.06, bg[2] or 0.06, bg[3] or 0.09, 0.85)
            btn:SetBackdropBorderColor(border[1] or 0.18, border[2] or 0.18, border[3] or 0.22, 0.75)
        end

        local c = item.color
        if c then
            btn.label:SetTextColor(c[1] or 1, c[2] or 1, c[3] or 1, 1)
        else
            btn.label:SetTextColor(0.92, 0.92, 0.95, 1)
        end
        btn.rightText:SetTextColor(dim[1] or 0.62, dim[2] or 0.62, dim[3] or 0.66, 1)
        btn.sub:SetTextColor(dim[1] or 0.62, dim[2] or 0.62, dim[3] or 0.66, 1)
    end

    function listObj:SetItems(items)
        self.items = items or {}
        local y = 0
        local gap = 2
        for i, item in ipairs(self.items) do
            local btn = self.rows[i]
            if not btn then
                btn = create_list_row(sc, rowH, onSelect)
                self.rows[i] = btn
            end
            btn._item = item
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", sc, "TOPLEFT", 0, -y)
            btn:SetPoint("RIGHT", sc, "RIGHT", -2, 0)

            if item.isHeader then
                btn:SetHeight(18)
                btn.icon:Hide()
                btn.label:Hide()
                btn.sub:Hide()
                btn.rightText:Hide()
                btn.hdr:Show()
                btn.hdr:SetText(item.label or "")
                y = y + 18 + gap
            else
                btn:SetHeight(rowH)
                btn.hdr:Hide()
                btn.label:Show()
                btn.sub:Show()
                btn.rightText:Show()

                if item.icon then
                    btn.icon:SetTexture(item.icon)
                    btn.icon:Show()
                    btn.label:SetPoint("TOPLEFT", btn.icon, "RIGHT", 6, -1)
                    btn.sub:SetPoint("BOTTOMLEFT", btn.icon, "RIGHT", 6, 1)
                else
                    btn.icon:Hide()
                    btn.label:SetPoint("TOPLEFT", btn, "TOPLEFT", 6, -3)
                    btn.sub:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 6, 3)
                end

                btn.label:SetText(item.label or "")
                btn.rightText:SetText(item.right or "")
                btn.sub:SetText(item.sub or "")
                y = y + rowH + gap
            end

            style_row(btn, item)
            btn:Show()
        end

        for i = #self.items + 1, #self.rows do
            self.rows[i]:Hide()
            self.rows[i]._item = nil
        end

        sc:SetHeight(math_max(10, y))
        local w = sf:GetWidth()
        if w and w > 0 then sc:SetWidth(w) end
    end

    function listObj:SetSelected(key)
        self.selectedKey = key
        for i = 1, #self.items do
            local btn = self.rows[i]
            if btn and btn:IsShown() and btn._item then
                style_row(btn, btn._item)
            end
        end
    end

    function listObj:ApplyTheme()
        if theme and theme.ApplyContainerStyle then theme.ApplyContainerStyle(box) end
        if theme and theme.ApplyScrollBarStyle and sf.ScrollBar then
            theme.ApplyScrollBarStyle(sf.ScrollBar)
        end
        for i = 1, #self.items do
            local btn = self.rows[i]
            if btn and btn:IsShown() and btn._item then
                style_row(btn, btn._item)
            end
        end
    end

    return listObj
end

-- ─── Zone & Entry Filter Builders ────────────────────────────────────────────
local function entry_matches_search(entry, query)
    if not query or query == "" then return true end
    if entry.name and entry.name:find(query, 1, true) then
        return true
    end
    local drops = R.loot and R.loot.GetDrops and R.loot.GetDrops(entry)
    local getInfoFn = sfui.items and sfui.items.get_item_info
    if drops and getInfoFn then
        for _, d in ipairs(drops) do
            local iName = getInfoFn(d.itemID)
            if iName and iName:lower():find(query, 1, true) then
                return true
            end
        end
    end
    return false
end

function B.BuildFilteredEntries(mapID, kind, searchQuery)
    local out = {}
    if not mapID then return out end
    local q = searchQuery and searchQuery ~= "" and searchQuery:lower() or nil

    local onlyNotable = R.Get("filterNotable") == true
    local onlyNew = R.Get("filterNew") == true
    local onlyLoot = R.Get("filterLoot") == true
    local hideTrivial = R.Get("filterTrivial") == true

    local playerLvl = (_G.UnitLevel and _G.UnitLevel("player")) or 1
    local _, _, _, _, zoneMaxLvl = R.GetZoneInfo(mapID)
    if kind == "treasure" and hideTrivial and zoneMaxLvl and zoneMaxLvl < (playerLvl - 10) then
        return out
    end

    local rawList = R.GetZoneEntries(mapID, kind)
    for _, entry in ipairs(rawList) do
        local eval = R.loot and R.loot.Evaluate and R.loot.Evaluate(entry) or nil
        local hasWish = eval and eval.hasWishlist
        local hasUpg = eval and eval.hasUpgrade
        local isWorthy = entry.isNotable or hasWish or hasUpg

        local ok = true
        if onlyNotable and not isWorthy then ok = false end
        if ok and onlyNew and not entry.isNew then ok = false end
        if ok and onlyLoot and not (hasWish or hasUpg) then ok = false end
        if ok and kind == "rare" and hideTrivial and R.IsTrivial(entry.maxLevel) and not isWorthy then
            ok = false
        end
        if ok and q and not entry_matches_search(entry, q) then
            ok = false
        end

        if ok then
            out[#out + 1] = { entry = entry, eval = eval }
        end
    end

    if kind == "rare" then
        table_sort(out, function(a, b)
            local ea, eb = a.entry, b.entry
            local wa = (a.eval and a.eval.hasWishlist) and 2 or ((a.eval and a.eval.hasUpgrade) and 1 or 0)
            local wb = (b.eval and b.eval.hasWishlist) and 2 or ((b.eval and b.eval.hasUpgrade) and 1 or 0)
            if wa ~= wb then return wa > wb end
            if ea.isNotable ~= eb.isNotable then return ea.isNotable == true end
            if (ea.maxLevel or 0) ~= (eb.maxLevel or 0) then return (ea.maxLevel or 0) < (eb.maxLevel or 0) end
            return (ea.name or "") < (eb.name or "")
        end)
    else
        table_sort(out, function(a, b)
            local ea, eb = a.entry, b.entry
            if ea.isNotable ~= eb.isNotable then return ea.isNotable == true end
            return (ea.name or "") < (eb.name or "")
        end)
    end

    return out
end

local CAPITALS = {
    [1453] = true, -- stormwind city
    [1454] = true, -- orgrimmar
    [1455] = true, -- ironforge
    [1456] = true, -- thunder bluff
    [1457] = true, -- darnassus
    [1458] = true, -- undercity
}

function B.BuildZoneItems(kind, searchQuery)
    local curZoneID = R.GetPlayerZoneMapID()
    local curBucket, newBucket, kalBucket, ekBucket = {}, {}, {}, {}
    local hasActiveFilter = (searchQuery and searchQuery ~= "")
        or (R.Get("filterNotable") == true)
        or (R.Get("filterNew") == true)
        or (R.Get("filterLoot") == true)
        or (R.Get("filterTrivial") == true)

    for mapID in R.IterateZones() do
        local name, continent, isNew, minL, maxL = R.GetZoneInfo(mapID)
        local matches = B.BuildFilteredEntries(mapID, kind, searchQuery)
        local cnt = #matches
        if cnt > 0 or mapID == curZoneID or (not hasActiveFilter and not CAPITALS[mapID]) then
            local sub = (minL and maxL) and string_format("lvl %d-%d", minL, maxL) or "world zone"
            local rightText = tostring(cnt)
            if kind == "rare" and cnt > 0 and R.IsKilled then
                local killedCnt = 0
                for _, m in ipairs(matches) do
                    if m.entry and R.IsKilled(m.entry.id) then
                        killedCnt = killedCnt + 1
                    end
                end
                if killedCnt > 0 then
                    rightText = string_format("|cff45e066%d|r/%d", killedCnt, cnt)
                end
            end
            local rec = {
                key   = mapID,
                label = name or tostring(mapID),
                sub   = sub,
                right = rightText,
                minL  = minL or 0,
                count = cnt,
                color = (cnt == 0) and { 0.55, 0.55, 0.60 } or nil,
            }
            if mapID == curZoneID then
                curBucket[#curBucket + 1] = rec
            elseif isNew then
                newBucket[#newBucket + 1] = rec
            elseif continent == 1 then
                kalBucket[#kalBucket + 1] = rec
            else
                ekBucket[#ekBucket + 1] = rec
            end
        end
    end

    local function sort_zones(tbl)
        table_sort(tbl, function(a, b)
            if a.minL ~= b.minL then return a.minL < b.minL end
            return a.label < b.label
        end)
    end
    sort_zones(newBucket)
    sort_zones(kalBucket)
    sort_zones(ekBucket)

    local items = {}
    local function append_section(title, tbl)
        if #tbl == 0 then return end
        items[#items + 1] = { isHeader = true, label = title }
        for _, r in ipairs(tbl) do
            items[#items + 1] = r
        end
    end

    append_section("current zone", curBucket)
    append_section("forever zones", newBucket)
    append_section("kalimdor", kalBucket)
    append_section("eastern kingdoms", ekBucket)
    return items
end

function B.BuildEntryItems(mapID, kind, searchQuery)
    local filtered = B.BuildFilteredEntries(mapID, kind, searchQuery)
    local items = {}

    for _, row in ipairs(filtered) do
        local entry = row.entry
        local eval = row.eval
        local tags = {}
        local killInfo = (kind == "rare" and R.GetKillInfo) and R.GetKillInfo(entry.id) or nil
        if killInfo then
            tags[#tags + 1] = (killInfo.count > 1)
                and string_format("|cff45e066[killed x%d]|r", killInfo.count)
                or "|cff45e066[killed]|r"
        end

        if eval and eval.hasUpgrade then tags[#tags + 1] = "|cff33ff88[upgrade]|r" end
        if eval and eval.hasWishlist then tags[#tags + 1] = "|cffcc44ff[wishlist]|r" end
        if entry.isNotable then tags[#tags + 1] = "|cffffd100[notable]|r" end
        if entry.isNew then tags[#tags + 1] = "|cff66ccff[new]|r" end
        if entry.isUnmapped then tags[#tags + 1] = "|cff888888[unmapped]|r" end

        local icon, color, right
        if kind == "rare" then
            icon = entry.isUnmapped and "Interface\\Icons\\INV_Misc_QuestionMark"
                or (entry.isElite and "Interface\\Icons\\INV_Misc_Bone_ElfSkull_01"
                    or "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01")
            local dr, dg, db = R.GetDifficultyColor(entry.maxLevel)
            color = { dr, dg, db }
            right = "lvl " .. tostring(entry.maxLevel or "?")
        else
            icon = "Interface\\Icons\\INV_Box_02"
            color = entry.isNotable and { 1.0, 0.82, 0.20 } or { 0.90, 0.85, 0.72 }
            local pts = R.GetTreasureSpawns(mapID, entry.id)
            right = tostring(#pts)
        end

        local subStr = table_concat(tags, " ")
        if subStr == "" then
            subStr = (kind == "rare") and (entry.isElite and "rare elite" or "rare") or "treasure container"
        end

        local rowLabel = entry.name or ""
        if killInfo then
            rowLabel = "|cff45e066✓|r " .. rowLabel
        end

        items[#items + 1] = {
            key    = entry.id,
            label  = rowLabel,
            sub    = subStr,
            right  = right,
            icon   = icon,
            color  = color,
            killed = killInfo ~= nil,
            entry  = entry,
            eval   = eval,
        }
    end

    return items
end
