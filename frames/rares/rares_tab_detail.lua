local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.rares = sfui.rares or {}
sfui.rares.browser = sfui.rares.browser or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/rares/rares_tab_detail.lua
--  Detail Card & Interactive Wishlist/Upgrade Loot List for Rares & Treasures
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local R = sfui.rares
local B = R.browser
local _G = _G
local ipairs = _G.ipairs
local tostring, tonumber = _G.tostring, _G.tonumber
local math_max = math.max
local string_format = string.format

local STAR_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_3"

local detailState = {
    frame       = nil,
    scrollFrame = nil,
    scrollChild = nil,
    rows        = {},
    markBtn     = nil,
    curEntry    = nil,
    curMapID    = nil,
    curKind     = nil,
}

local function sync_mark_button()
    local btn = detailState.markBtn
    if not btn then return end
    if _G.InCombatLockdown and _G.InCombatLockdown() then
        if sfui.safety and sfui.safety.DeferOutOfCombat then
            sfui.safety.DeferOutOfCombat("sfui_rares_detail_mark", sfui.safety.OOC_P0, sync_mark_button)
        end
        return
    end
    local entry = detailState.curEntry
    if detailState.frame and detailState.frame:IsShown() and entry and entry.kind == "rare" then
        if sfui.widgets and sfui.widgets.configure_target_mark_button then
            sfui.widgets.configure_target_mark_button(btn, entry.name)
        end
        btn:Show()
    else
        btn:Hide()
    end
end

local function get_row_item_id(row)
    return row and row._itemID
end

local function create_loot_row(parent)
    local widgets = sfui.widgets
    local row = _G.CreateFrame("Button", nil, parent, "BackdropTemplate")
    row:SetHeight(38)
    row:RegisterForClicks("LeftButtonUp")
    if sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(row, { 0.06, 0.06, 0.09, 0.9 }, { 0.16, 0.16, 0.20, 0.85 })
    end

    local iconBtn = _G.CreateFrame("Frame", nil, row, "BackdropTemplate")
    iconBtn:SetSize(30, 30)
    iconBtn:SetPoint("LEFT", row, "LEFT", 5, 0)
    if sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(iconBtn, { 0, 0, 0, 1 }, { 0.3, 0.3, 0.35, 0.9 })
    end
    local iconTex = iconBtn:CreateTexture(nil, "ARTWORK")
    iconTex:SetPoint("TOPLEFT", 1, -1)
    iconTex:SetPoint("BOTTOMRIGHT", -1, 1)
    if widgets and widgets.set_square_icon_coords then
        widgets.set_square_icon_coords(iconTex)
    end
    row.iconBtn = iconBtn
    row.iconTex = iconTex

    local starBtn = _G.CreateFrame("Button", nil, row)
    starBtn:SetSize(18, 18)
    starBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    local starIcon = starBtn:CreateTexture(nil, "ARTWORK")
    starIcon:SetAllPoints()
    starIcon:SetTexture(STAR_TEX)
    starBtn.starIcon = starIcon
    starBtn:SetScript("OnClick", function()
        if row._itemID and sfui.dungeonjournal and sfui.dungeonjournal.ToggleWishlist then
            sfui.dungeonjournal.ToggleWishlist(row._itemID)
        end
    end)
    if widgets and widgets.attach_tooltip then
        widgets.attach_tooltip(starBtn, "wishlist", "toggle item on your dungeon journal wishlist.")
    end
    row.starBtn = starBtn

    local rightText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rightText:SetPoint("TOPRIGHT", starBtn, "TOPLEFT", -6, 1)
    rightText:SetJustifyH("RIGHT")
    row.rightText = rightText

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameText:SetPoint("TOPLEFT", iconBtn, "TOPRIGHT", 8, -1)
    nameText:SetPoint("RIGHT", rightText, "LEFT", -6, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row.nameText = nameText

    local typeText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    typeText:SetPoint("BOTTOMLEFT", iconBtn, "TOPRIGHT", 8, -28)
    typeText:SetPoint("RIGHT", starBtn, "LEFT", -6, 0)
    typeText:SetJustifyH("LEFT")
    typeText:SetWordWrap(false)
    row.typeText = typeText

    if widgets and widgets.attach_item_tooltip then
        widgets.attach_item_tooltip(row, get_row_item_id)
    end
    if widgets and widgets.attach_item_click then
        widgets.attach_item_click(row, get_row_item_id)
    end

    return row
end

local function primary_spawn(entry, mapID)
    if not (entry and mapID) then return nil end
    if entry.kind == "rare" then
        local pts = entry.spawns and entry.spawns[mapID]
        return pts and pts[1] or nil
    else
        local pts = R.GetTreasureSpawns(mapID, entry.id)
        return pts and pts[1] or nil
    end
end

function B.CreateDetail(parent)
    local theme = sfui.theme
    local widgets = sfui.widgets

    local f = _G.CreateFrame("Frame", nil, parent, "BackdropTemplate")
    if theme and theme.ApplyCardStyle then
        theme.ApplyCardStyle(f, 1)
    elseif sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(f, { 0.05, 0.05, 0.08, 0.92 }, { 0.22, 0.22, 0.28, 1 })
    end

    local iconBox = _G.CreateFrame("Frame", nil, f, "BackdropTemplate")
    iconBox:SetSize(34, 34)
    iconBox:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -12)
    if sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(iconBox, { 0, 0, 0, 1 }, { 0.35, 0.35, 0.40, 1 })
    end
    local iconTex = iconBox:CreateTexture(nil, "ARTWORK")
    iconTex:SetPoint("TOPLEFT", 1, -1)
    iconTex:SetPoint("BOTTOMRIGHT", -1, 1)
    if widgets and widgets.set_square_icon_coords then widgets.set_square_icon_coords(iconTex) end
    f.iconTex = iconTex

    local titleText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    titleText:SetPoint("TOPLEFT", iconBox, "TOPRIGHT", 10, 0)
    titleText:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)
    f.titleText = titleText

    local subText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    subText:SetPoint("TOPLEFT", titleText, "BOTTOMLEFT", 0, -4)
    subText:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    subText:SetJustifyH("LEFT")
    subText:SetWordWrap(false)
    f.subText = subText

    local noteText = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    noteText:SetPoint("TOPLEFT", iconBox, "BOTTOMLEFT", 0, -6)
    noteText:SetPoint("RIGHT", f, "RIGHT", -12, 0)
    noteText:SetHeight(28)
    noteText:SetJustifyH("LEFT")
    noteText:SetJustifyV("TOP")
    noteText:SetWordWrap(true)
    noteText:SetTextColor(0.55, 0.80, 1.00)
    f.noteText = noteText

    -- Action buttons row (anchored directly to Frame f — never to a FontString region)
    local wpBtn = widgets.create_flat_button(f, "waypoint", 74, 22)
    wpBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -84)
    wpBtn:SetScript("OnClick", function()
        local p1 = primary_spawn(detailState.curEntry, detailState.curMapID)
        if p1 and sfui.map and sfui.map.SetUserWaypoint then
            sfui.map.SetUserWaypoint(detailState.curMapID, p1.x, p1.y, detailState.curEntry.name)
        end
    end)
    f.wpBtn = wpBtn

    local mapBtn = widgets.create_flat_button(f, "show on map", 92, 22)
    mapBtn:SetPoint("LEFT", wpBtn, "RIGHT", 6, 0)
    mapBtn:SetScript("OnClick", function()
        local e = detailState.curEntry
        local mid = detailState.curMapID
        local p1 = primary_spawn(e, mid)
        if not (e and mid and p1) then return end
        R.SetFocus(e.kind, e.id, mid)
        if sfui.pins and sfui.pins.RequestRefresh then
            sfui.pins.RequestRefresh(0)
        end
        if sfui.map and sfui.map.OpenWorldMap then
            sfui.map.OpenWorldMap(mid, true)
        elseif _G.OpenWorldMap then
            _G.OpenWorldMap(mid)
        end
        if _G.C_Timer and _G.C_Timer.After then
            local targetID = e.id
            _G.C_Timer.After(0.3, function()
                if sfui.pins and sfui.pins.HighlightPin then
                    sfui.pins.HighlightPin(targetID, 1.2)
                end
            end)
        end
    end)
    f.mapBtn = mapBtn

    if widgets and widgets.create_target_mark_button then
        local markBtn = widgets.create_target_mark_button(f, 94, 22)
        markBtn:ClearAllPoints()
        markBtn:SetPoint("LEFT", mapBtn, "RIGHT", 6, 0)
        detailState.markBtn = markBtn
        f.markBtn = markBtn
    end

    local lootHeader = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lootHeader:SetPoint("TOPLEFT", wpBtn, "BOTTOMLEFT", 0, -10)
    lootHeader:SetText("drops & rewards")
    lootHeader:SetTextColor(1.0, 0.82, 0.20)
    f.lootHeader = lootHeader

    local sf, sc = widgets.create_scroll_frame(f, "sfui_rares_detail_scroll", 10, 10)
    sf:SetPoint("TOPLEFT", wpBtn, "BOTTOMLEFT", 0, -26)
    sf:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -24, 10)
    if theme and theme.ApplyScrollBarStyle and sf.ScrollBar then
        theme.ApplyScrollBarStyle(sf.ScrollBar)
    end
    sf:SetScript("OnSizeChanged", function(self, w)
        if w and w > 0 then sc:SetWidth(w) end
    end)

    local emptyText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    emptyText:SetPoint("TOP", sf, "TOP", 0, -24)
    emptyText:SetText("select a rare or treasure on the left.")
    f.emptyText = emptyText

    f:HookScript("OnShow", sync_mark_button)
    f:HookScript("OnHide", sync_mark_button)

    detailState.frame = f
    detailState.scrollFrame = sf
    detailState.scrollChild = sc
    return detailState
end

function B.ShowEntry(kind, id, mapID)
    local f = detailState.frame
    if not f then return end

    local entry = (kind == "treasure") and R.GetTreasure(id) or R.GetRare(id)
    detailState.curEntry = entry
    detailState.curMapID = mapID
    detailState.curKind = kind

    if not entry then
        f.titleText:SetText("no selection")
        f.titleText:SetTextColor(0.7, 0.7, 0.7)
        f.subText:SetText("")
        f.noteText:SetText("")
        f.iconTex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        f.wpBtn:Disable(); f.wpBtn:SetAlpha(0.4)
        f.mapBtn:Disable(); f.mapBtn:SetAlpha(0.4)
        local byMap = sfui.rares_data and sfui.rares_data.BY_MAP
        local mRec = mapID and byMap and byMap[mapID]
        local rawCount = 0
        if mRec then
            if kind == "treasure" then
                if mRec.t and next(mRec.t) ~= nil then rawCount = 1 end
            elseif mRec.r then
                rawCount = #mRec.r
            end
        end
        if mapID and rawCount == 0 then
            f.emptyText:SetText("no entries cached for this zone yet — run scripts/sync-rares.py --interval 3")
        else
            f.emptyText:SetText("select a rare or treasure from the list.")
        end
        f.emptyText:Show()
        for _, r in ipairs(detailState.rows) do
            r:Hide(); r._itemID = nil
        end
        sync_mark_button()
        return
    end

    local zName = (mapID and R.GetZoneInfo(mapID)) or "unknown zone"
    local p1 = primary_spawn(entry, mapID)
    local hasSpawns = (p1 ~= nil)

    local spawnCount = 0
    if entry.kind == "rare" then
        spawnCount = (entry.spawns and entry.spawns[mapID]) and #entry.spawns[mapID] or 0
    else
        spawnCount = mapID and #R.GetTreasureSpawns(mapID, entry.id) or 0
    end

    local killInfo = nil
    if entry.kind == "rare" then
        killInfo = R.GetKillInfo and R.GetKillInfo(entry.id) or nil
        local icon = entry.isUnmapped and "Interface\\Icons\\INV_Misc_QuestionMark"
            or (entry.isElite and "Interface\\Icons\\INV_Misc_Bone_ElfSkull_01"
                or "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01")
        f.iconTex:SetTexture(icon)
        local r, g, b = R.GetDifficultyColor(entry.maxLevel)
        local titleStr = entry.name or "rare"
        if killInfo then
            titleStr = "|cff45e066✓|r " .. titleStr
        end
        f.titleText:SetText(titleStr)
        f.titleText:SetTextColor(r, g, b)

        local lvlStr = (entry.minLevel and entry.maxLevel and entry.minLevel ~= entry.maxLevel)
            and string_format("%d-%d", entry.minLevel, entry.maxLevel)
            or tostring(entry.maxLevel or "?")
        local sub = string_format("lvl %s %s  ·  %s  ·  %d spawn%s",
            lvlStr, entry.isElite and "rare elite" or "rare", zName, spawnCount, spawnCount == 1 and "" or "s")
        local seenStore = _G.SfuiDB and _G.SfuiDB.rares and _G.SfuiDB.rares.seen
        local seenTs = seenStore and (seenStore[entry.id] or seenStore[tostring(entry.id)])
        local ago = seenTs and R.FormatAgo(seenTs)
        if ago then
            sub = sub .. "  ·  seen " .. ago
        end
        f.subText:SetText(sub)
        f.subText:SetTextColor(0.75, 0.75, 0.80)
    else
        f.iconTex:SetTexture("Interface\\Icons\\INV_Box_02")
        f.titleText:SetText(entry.name or "treasure")
        f.titleText:SetTextColor(1.0, 0.82, 0.20)
        f.subText:SetText(string_format("treasure  ·  %s  ·  %d spawn%s",
            zName, spawnCount, spawnCount == 1 and "" or "s"))
        f.subText:SetTextColor(0.75, 0.75, 0.80)
    end

    local notes = {}
    if killInfo then
        local kPart = "|cff45e066killed|r"
        if killInfo.count > 1 then
            kPart = kPart .. " x" .. tostring(killInfo.count)
        end
        if killInfo.lastBy and killInfo.lastBy ~= "" then
            kPart = kPart .. " by " .. killInfo.lastBy
        end
        if killInfo.charCount > 1 then
            kPart = kPart .. string_format(" (%d toons)", killInfo.charCount)
        end
        local kAgo = killInfo.lastTime and killInfo.lastTime > 0 and R.FormatAgo and R.FormatAgo(killInfo.lastTime)
        if kAgo then
            kPart = kPart .. " · " .. kAgo
        end
        notes[#notes + 1] = kPart
    end
    if entry.isNew then notes[#notes + 1] = "|cff66ccff[new in forever]|r" end
    if entry.isUnmapped and not hasSpawns then
        notes[#notes + 1] = "|cff88ccffno confirmed spawn yet — run scripts/sync-rares.py or record a sighting.|r"
    elseif entry.isUnmapped and hasSpawns then
        local s = R.GetSighting(entry.id)
        notes[#notes + 1] = string_format("|cff88ccffcommunity sighting (%dx recorded).|r", s and tonumber(s.count) or 1)
    end
    f.noteText:SetText(table.concat(notes, "  ·  "))

    if hasSpawns then
        f.wpBtn:Enable(); f.wpBtn:SetAlpha(1.0)
        f.mapBtn:Enable(); f.mapBtn:SetAlpha(1.0)
    else
        f.wpBtn:Disable(); f.wpBtn:SetAlpha(0.4)
        f.mapBtn:Disable(); f.mapBtn:SetAlpha(0.4)
    end

    sync_mark_button()

    -- Render loot rows
    local drops = R.loot and R.loot.GetDrops and R.loot.GetDrops(entry) or {}
    local sc = detailState.scrollChild
    local getInfoFn = sfui.items and sfui.items.get_item_info
    local getInstantFn = sfui.items and sfui.items.get_item_instant_info
    local getQualColorFn = sfui.items and sfui.items.get_item_quality_color
    local reqLoadFn = sfui.items and sfui.items.request_item_load
    local isWishFn = sfui.dungeonjournal and sfui.dungeonjournal.IsWishlisted
    local buildTagsFn = sfui.dungeonjournal and sfui.dungeonjournal.BuildItemTags

    local y = 0
    for i, d in ipairs(drops) do
        local row = detailState.rows[i]
        if not row then
            row = create_loot_row(sc)
            detailState.rows[i] = row
        end
        local iid = d.itemID
        row._itemID = iid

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
        local qr, qg, qb = 1, 1, 1
        if getQualColorFn then
            qr, qg, qb = getQualColorFn(quality)
        end

        row.iconTex:SetTexture(icon or 134400)
        row.iconBtn:SetBackdropBorderColor(qr, qg, qb, 0.85)
        row.nameText:SetText(name and name:lower() or ("item #" .. tostring(iid)))
        row.nameText:SetTextColor(qr, qg, qb)

        if d.recorded then
            row.rightText:SetText("|cff88ccff[recorded]|r")
        elseif d.pct and d.pct > 0 then
            row.rightText:SetText(d.isNew
                and string_format("|cff66ff66%.1f%% · forever|r", d.pct)
                or string_format("|cffb3b3b3%.1f%%|r", d.pct))
        elseif d.isNew then
            row.rightText:SetText("|cff66ff66seen in forever|r")
        else
            row.rightText:SetText("")
        end

        local isWish = isWishFn and isWishFn(iid) or false
        if isWish then
            row.starBtn.starIcon:SetDesaturated(false)
            row.starBtn.starIcon:SetAlpha(1.0)
            row:SetBackdropBorderColor(0.80, 0.27, 1.00, 0.75)
        else
            row.starBtn.starIcon:SetDesaturated(true)
            row.starBtn.starIcon:SetAlpha(0.25)
            row:SetBackdropBorderColor(0.16, 0.16, 0.20, 0.85)
        end

        local tagText, borderHint = "", nil
        if buildTagsFn then
            tagText, borderHint = buildTagsFn(iid, link, { isWish = isWish })
        end
        row.typeText:SetText(tagText or "")
        if not isWish and borderHint then
            if borderHint == "upgrade" then
                row:SetBackdropBorderColor(0.20, 0.75, 0.45, 0.65)
            else
                row:SetBackdropBorderColor(0.35, 0.72, 0.95, 0.60)
            end
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", sc, "TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", sc, "RIGHT", -2, 0)
        row:Show()
        y = y + 40
    end

    for i = #drops + 1, #detailState.rows do
        detailState.rows[i]:Hide()
        detailState.rows[i]._itemID = nil
    end

    if #drops == 0 then
        f.emptyText:SetText("no notable drops recorded for this entry.")
        f.emptyText:Show()
    else
        f.emptyText:Hide()
    end

    sc:SetHeight(math_max(10, y))
    local w = detailState.scrollFrame:GetWidth()
    if w and w > 0 then sc:SetWidth(w) end
end

function B.ApplyDetailTheme()
    local f = detailState.frame
    if not f then return end
    local theme = sfui.theme
    if theme and theme.ApplyCardStyle then theme.ApplyCardStyle(f, 1) end
    if theme and theme.ApplyButtonStyle then
        theme.ApplyButtonStyle(f.wpBtn, false)
        theme.ApplyButtonStyle(f.mapBtn, false)
        if f.markBtn then theme.ApplyButtonStyle(f.markBtn, false) end
    end
    if theme and theme.ApplyScrollBarStyle and detailState.scrollFrame and detailState.scrollFrame.ScrollBar then
        theme.ApplyScrollBarStyle(detailState.scrollFrame.ScrollBar)
    end
end
