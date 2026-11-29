local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.crafting = sfui.crafting or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/crafting/radar.lua
--  Cross-Alt Craft Profit Radar & 1-Click AH / Tracker Handoff
--
--  CPU Budget:
--    - 0% idle / combat / bag-event overhead (strictly on-demand when open).
--    - Single-pass alt inventory summation + memoized per-reagent live lookup.
--    - Time-sliced cold scan capped at 4ms/frame, halted on hide or combat.
-- ══════════════════════════════════════════════════════════════════════════════

if sfui.isRetail then return end

local _G                 = _G
local pairs              = _G.pairs
local ipairs             = _G.ipairs
local type               = _G.type
local tonumber           = _G.tonumber
local tostring           = _G.tostring
local wipe               = _G.wipe
local table_sort         = table.sort
local table_concat       = table.concat
local math_floor         = math.floor
local math_min           = math.min
local math_max           = math.max
local math_huge          = math.huge
local string_format      = string.format

local common             = sfui.common or {}
local theme              = sfui.theme or {}
local issecretvalue      = common.issecretvalue or function() return false end
local set_square_coords  = (common and common.set_square_icon_coords)
    or function(tex) if tex and tex.SetTexCoord then tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end end

local C                  = sfui.crafting
local P                  = C.prices
local E                  = C.engine
local R                  = {}
C.radar                  = R

local FRAME_W            = 790
local FRAME_H            = 510
local ROW_H              = 26
local ROW_PAD            = 2
local VISIBLE_ROWS       = 13
local SLICE_BUDGET_MS    = 4.0

local PROF_DEFS          = {
    { skillID = nil, label = "all",            short = "all" },
    { skillID = 171, label = "alchemy",        short = "alch" },
    { skillID = 164, label = "blacksmithing",  short = "bs" },
    { skillID = 185, label = "cooking",        short = "cook" },
    { skillID = 333, label = "enchanting",     short = "ench" },
    { skillID = 202, label = "engineering",    short = "eng" },
    { skillID = 165, label = "leatherworking", short = "lw" },
    { skillID = 197, label = "tailoring",      short = "tailor" },
    { skillID = 129, label = "first aid",      short = "first aid" },
}

local DEFAULT_SORT_ASC   = { name = true, crafter = true }

local state              = {
    frame             = nil,
    hostFrame         = nil,
    isMounted         = false,
    visibleRows       = VISIBLE_ROWS,
    listContainer     = nil,
    profBar           = nil,
    searchBox         = nil,
    clearSearchBtn    = nil,
    resetBtn          = nil,
    marginSortBtn     = nil,
    scrollFrame       = nil,
    rows              = {},
    profButtons       = {},
    profCounts        = {},
    profProfitCounts  = {},
    colHeaders        = {},
    selectedSkillID   = nil,
    searchText        = "",
    profitableOnly    = true,
    craftableOnly     = false,
    hideRawBetter     = false,
    vendorBasis       = false,
    sortMode          = "profit",
    sortAsc           = false,
    records           = {}, -- all scanned records
    filtered          = {}, -- displayed filtered & sorted entries
    filteredPool      = {}, -- pooled entry tables to avoid GC churn
    profitableCount   = 0,
    craftableCount    = 0,
    scanActive        = false,
    scanToken         = 0,
    dirty             = true,
    altBags           = {}, -- [itemID] = count across other same-ruleset alts
    ownedCache        = {}, -- [itemID] = total count (altBags + player bags/bank)
}

local function IsPanelVisible()
    if not state.frame then return false end
    if state.hostFrame and state.hostFrame ~= state.frame then
        return state.hostFrame:IsShown() == true and state.frame:IsShown() == true
    end
    return state.frame:IsShown() == true
end
R.IsPanelVisible = IsPanelVisible
R.IsShown = IsPanelVisible
R.IsScanning = function() return state.scanActive == true end

local function NowMs()
    if _G.debugprofilestop then
        return _G.debugprofilestop()
    end
    return ((_G.GetTime and _G.GetTime()) or 0) * 1000
end

-- ── Single-Pass Inventory Snapshot ───────────────────────────────────────────

function R.BuildOwnedInventory()
    wipe(state.altBags)
    wipe(state.ownedCache)

    local alts = SfuiDB and SfuiDB.alts
    if type(alts) ~= "table" then return end

    local myGUID = _G.UnitGUID and _G.UnitGUID("player")
    if issecretvalue(myGUID) then myGUID = nil end
    local isSameRuleset = sfui.alts and sfui.alts.IsSameRuleset

    for guid, alt in pairs(alts) do
        if guid ~= myGUID and type(alt) == "table" and not alt.isHidden then
            local same = (not isSameRuleset) or isSameRuleset(alt, guid)
            if same and type(alt.bagItems) == "table" then
                for itemID, count in pairs(alt.bagItems) do
                    local id = tonumber(itemID)
                    local cnt = tonumber(count)
                    if id and cnt and cnt > 0 then
                        state.altBags[id] = (state.altBags[id] or 0) + cnt
                    end
                end
            end
        end
    end
end

function R.GetTotalOwned(itemID)
    if not itemID then return 0 end
    local cached = state.ownedCache[itemID]
    if cached ~= nil then return cached end

    local total = state.altBags[itemID] or 0
    local live = 0
    if _G.C_Item and type(_G.C_Item.GetItemCount) == "function" then
        live = _G.C_Item.GetItemCount(itemID, true) or 0
    elseif type(_G.GetItemCount) == "function" then
        live = _G.GetItemCount(itemID, true) or 0
    end
    if type(live) == "number" and not issecretvalue(live) and live > 0 then
        total = total + live
    end
    state.ownedCache[itemID] = total
    return total
end

function R.GetOwnedBreakdown(itemID)
    local out = {}
    if not itemID then return out end

    local live = 0
    if _G.C_Item and type(_G.C_Item.GetItemCount) == "function" then
        live = _G.C_Item.GetItemCount(itemID, true) or 0
    elseif type(_G.GetItemCount) == "function" then
        live = _G.GetItemCount(itemID, true) or 0
    end
    if type(live) == "number" and not issecretvalue(live) and live > 0 then
        out[#out + 1] = { name = "you", count = live, isMe = true }
    end

    local alts = SfuiDB and SfuiDB.alts
    if type(alts) == "table" then
        local myGUID = _G.UnitGUID and _G.UnitGUID("player")
        if issecretvalue(myGUID) then myGUID = nil end
        local isSameRuleset = sfui.alts and sfui.alts.IsSameRuleset
        for guid, alt in pairs(alts) do
            if guid ~= myGUID and type(alt) == "table" and not alt.isHidden then
                local same = (not isSameRuleset) or isSameRuleset(alt, guid)
                local cnt = same and type(alt.bagItems) == "table" and tonumber(alt.bagItems[itemID]) or 0
                if cnt and cnt > 0 then
                    out[#out + 1] = {
                        name  = (alt.name and alt.name:lower()) or "alt",
                        count = cnt,
                        isMe  = false,
                    }
                end
            end
        end
    end

    table_sort(out, function(a, b)
        if a.isMe ~= b.isMe then return a.isMe end
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    return out
end

-- ── Craftable & Record Evaluation ────────────────────────────────────────────

local function ComputeCraftableCount(eco)
    if not eco or not eco.reagents or #eco.reagents == 0 then
        return eco and eco.noReagentCost and 1 or 0
    end
    local limit = math_huge
    for _, r in ipairs(eco.reagents) do
        local need = r.qty or 1
        if need > 0 then
            local have = r.itemID and R.GetTotalOwned(r.itemID) or 0
            local canMake = math_floor(have / need)
            if canMake < limit then
                limit = canMake
            end
        end
        if limit <= 0 then return 0 end
    end
    return (limit == math_huge) and 0 or limit
end

local function FormatCrafterSummary(crafters, hasMe)
    if not crafters or #crafters == 0 then return "—" end
    if hasMe then
        if #crafters == 1 then
            return "|cff00ff88you|r"
        end
        return string_format("|cff00ff88you|r |cff888888+%d|r", #crafters - 1)
    end
    local first = crafters[1].crafterName or "alt"
    if #crafters > 1 then
        return string_format("|cff80c0ff%s|r |cff888888+%d|r", first, #crafters - 1)
    end
    return "|cff80c0ff" .. first .. "|r"
end

local function EvaluateEntry(entry)
    local eco = E and E.Get(entry.recipeID)
    if not eco then return nil end
    if not eco.outputItemID and eco.net == nil and eco.vendorNet == nil then
        return nil
    end

    local craftable = ComputeCraftableCount(eco)
    local crafterSortKey = entry.hasMe and " you"
        or ((entry.crafters and entry.crafters[1] and entry.crafters[1].crafterName and entry.crafters[1].crafterName:lower()) or "~")
    return {
        recipeID       = entry.recipeID,
        skillID        = entry.skillID,
        name           = (entry.name and entry.name:lower()) or ("recipe #" .. entry.recipeID),
        outputItemID   = eco.outputItemID or entry.outputItemID,
        recipeItemID   = entry.recipeItemID,
        crafters       = entry.crafters,
        crafterSummary = FormatCrafterSummary(entry.crafters, entry.hasMe),
        crafterSortKey = crafterSortKey,
        hasMe          = entry.hasMe,
        eco            = eco,
        soldPerDay     = eco.soldPerDay,
        craftable      = craftable,
        sellRawBetter  = eco.sellRawBetter and true or false,
        isOutlier      = eco.isOutlier and true or false,
    }
end

-- ── Static Comparators, Filter & Scroll-Decoupled Render ─────────────────────

local function CompareNullableNum(va, vb, asc)
    if va == vb then return nil end
    if va == nil then return false end
    if vb == nil then return true end
    if asc then return va < vb end
    return va > vb
end

local function CompareByProfitDesc(a, b)
    local cmp = CompareNullableNum(a.net, b.net, false)
    if cmp ~= nil then return cmp end
    return (a.rec.name or "") < (b.rec.name or "")
end

local function CompareByProfitAsc(a, b)
    local cmp = CompareNullableNum(a.net, b.net, true)
    if cmp ~= nil then return cmp end
    return (a.rec.name or "") < (b.rec.name or "")
end

local function CompareByMarginDesc(a, b)
    local cmp = CompareNullableNum(a.margin, b.margin, false)
    if cmp ~= nil then return cmp end
    return CompareByProfitDesc(a, b)
end

local function CompareByMarginAsc(a, b)
    local cmp = CompareNullableNum(a.margin, b.margin, true)
    if cmp ~= nil then return cmp end
    return CompareByProfitDesc(a, b)
end

local function CompareBySoldDesc(a, b)
    local cmp = CompareNullableNum(a.rec.soldPerDay, b.rec.soldPerDay, false)
    if cmp ~= nil then return cmp end
    return CompareByProfitDesc(a, b)
end

local function CompareBySoldAsc(a, b)
    local cmp = CompareNullableNum(a.rec.soldPerDay, b.rec.soldPerDay, true)
    if cmp ~= nil then return cmp end
    return CompareByProfitDesc(a, b)
end

local function CompareByCraftableDesc(a, b)
    local ca, cb = a.rec.craftable or 0, b.rec.craftable or 0
    if ca ~= cb then return ca > cb end
    return CompareByProfitDesc(a, b)
end

local function CompareByCraftableAsc(a, b)
    local ca, cb = a.rec.craftable or 0, b.rec.craftable or 0
    if ca ~= cb then return ca < cb end
    return CompareByProfitDesc(a, b)
end

local function CompareByNameAsc(a, b)
    local na, nb = a.rec.name or "", b.rec.name or ""
    if na ~= nb then return na < nb end
    return CompareByProfitDesc(a, b)
end

local function CompareByNameDesc(a, b)
    local na, nb = a.rec.name or "", b.rec.name or ""
    if na ~= nb then return na > nb end
    return CompareByProfitDesc(a, b)
end

local function CompareByCrafterAsc(a, b)
    local ca, cb = a.rec.crafterSortKey or "~", b.rec.crafterSortKey or "~"
    if ca ~= cb then return ca < cb end
    return CompareByProfitDesc(a, b)
end

local function CompareByCrafterDesc(a, b)
    local ca, cb = a.rec.crafterSortKey or "~", b.rec.crafterSortKey or "~"
    if ca ~= cb then return ca > cb end
    return CompareByProfitDesc(a, b)
end

local SORT_COMPARATORS_DESC = {
    profit    = CompareByProfitDesc,
    margin    = CompareByMarginDesc,
    sold      = CompareBySoldDesc,
    craftable = CompareByCraftableDesc,
    name      = CompareByNameDesc,
    crafter   = CompareByCrafterDesc,
}

local SORT_COMPARATORS_ASC = {
    profit    = CompareByProfitAsc,
    margin    = CompareByMarginAsc,
    sold      = CompareBySoldAsc,
    craftable = CompareByCraftableAsc,
    name      = CompareByNameAsc,
    crafter   = CompareByCrafterAsc,
}

local function PopulateFiltered(records, opts, out, pool)
    local count = 0
    local profTotal = 0
    local craftTotal = 0
    if type(records) ~= "table" then return 0, 0, 0 end
    opts = opts or {}

    local wantSkill = opts.selectedSkillID or opts.skillID
    local query = (type(opts.searchText) == "string" and opts.searchText ~= "") and opts.searchText:lower() or nil
    local profOnly = opts.profitableOnly and true or false
    local craftOnly = opts.craftableOnly and true or false
    local hideRaw = opts.hideRawBetter and true or false
    local basis = opts.vendorBasis and "vendor" or "ah"
    local mode = opts.sortMode or "profit"
    local map = opts.sortAsc and SORT_COMPARATORS_ASC or SORT_COMPARATORS_DESC
    local comp = map[mode] or CompareByProfitDesc
    local collectProfStats = (out == state.filtered)

    if collectProfStats then
        wipe(state.profCounts)
        wipe(state.profProfitCounts)
    end

    for _, rec in ipairs(records) do
        local net, margin = E.PickNet(rec.eco, basis)
        if type(net) == "number" and net > 0 then
            profTotal = profTotal + 1
        end
        if (rec.craftable or 0) > 0 then
            craftTotal = craftTotal + 1
        end
        if collectProfStats and rec.skillID then
            state.profCounts[rec.skillID] = (state.profCounts[rec.skillID] or 0) + 1
            if type(net) == "number" and net > 0 then
                state.profProfitCounts[rec.skillID] = (state.profProfitCounts[rec.skillID] or 0) + 1
            end
        end

        local pass = true
        if wantSkill and rec.skillID ~= wantSkill then
            pass = false
        end
        if pass and hideRaw and rec.sellRawBetter then
            pass = false
        end
        if pass and craftOnly and (rec.craftable or 0) <= 0 then
            pass = false
        end
        if pass and profOnly and (type(net) ~= "number" or net <= 0) then
            pass = false
        end
        if pass and query then
            local hit = rec.name and rec.name:find(query, 1, true)
            if not hit and rec.crafters then
                for _, c in ipairs(rec.crafters) do
                    if c.crafterName and c.crafterName:lower():find(query, 1, true) then
                        hit = true
                        break
                    end
                end
            end
            if not hit then pass = false end
        end

        if pass then
            count = count + 1
            local entry = pool and pool[count]
            if not entry then
                entry = {}
                if pool then pool[count] = entry end
            end
            entry.rec = rec
            entry.net = net
            entry.margin = margin
            out[count] = entry
        end
    end

    for i = count + 1, #out do
        out[i] = nil
    end

    table_sort(out, comp)
    return count, profTotal, craftTotal
end

function R.FilterAndSort(records, opts)
    local out = {}
    PopulateFiltered(records, opts, out, nil)
    return out
end

-- ── UI Updates & Row Rendering ───────────────────────────────────────────────

local function SetBtnText(btn, txt)
    if not btn then return end
    if btn.fs then
        btn.fs:SetText(txt)
    elseif type(btn.SetText) == "function" then
        btn:SetText(txt)
    end
end

local function ApplyPillStyle(btn, active)
    if not btn then return end
    local isActive = (active == true)
    btn._active = isActive
    btn.isSelectedTab = isActive
    if theme and theme.ApplyTabStyle then
        theme.ApplyTabStyle(btn, isActive)
        return
    end
    local fs = btn.fs or (type(btn.GetFontString) == "function" and btn:GetFontString())
    if isActive then
        common.apply_flat_backdrop(btn, { 0.25, 0.20, 0.06, 0.90 }, { 1, 0.82, 0, 0.90 })
        if fs then fs:SetTextColor(1, 0.82, 0, 1) end
    else
        common.apply_flat_backdrop(btn, { 0.08, 0.08, 0.10, 0.65 }, { 0.20, 0.20, 0.24, 0.70 })
        if fs then fs:SetTextColor(0.68, 0.68, 0.72, 1) end
    end
end

local function CreateFilterPill(parent, text, width, height, tipTitle, tipDesc, onClick)
    local btn = _G.CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
    fs:SetWordWrap(false)
    fs:SetText(text or "")
    btn.fs = fs
    if btn.SetFontString then btn:SetFontString(fs) end
    btn._tipTitle = tipTitle
    btn._tipDesc = tipDesc

    if btn.HookScript then
        btn:HookScript("OnEnter", function(self)
            if not self._active and self.fs then
                self.fs:SetTextColor(0.92, 0.92, 0.96, 1)
            end
            if self._tipTitle and _G.GameTooltip then
                local tt = _G.GameTooltip
                tt:SetOwner(self, "ANCHOR_TOP")
                tt:AddLine(self._tipTitle, 1, 0.82, 0)
                if self._tipDesc then
                    tt:AddLine(self._tipDesc, 0.85, 0.85, 0.9, true)
                end
                tt:Show()
            end
        end)
        btn:HookScript("OnLeave", function(self)
            if _G.GameTooltip and _G.GameTooltip:GetOwner() == self then
                _G.GameTooltip:Hide()
            end
            ApplyPillStyle(self, self._active)
        end)
    end
    if onClick then
        btn:SetScript("OnClick", onClick)
    end
    ApplyPillStyle(btn, false)
    return btn
end

local function MeasurePillWidth(btn, text)
    local sw = (btn and btn.fs and btn.fs.GetStringWidth and btn.fs:GetStringWidth()) or 0
    if sw and sw > 0 then
        return math_max(42, math_floor(sw + 16))
    end
    return math_max(42, (#text * 6) + 16)
end

local function LayoutProfessionTabs()
    local bar = state.profBar
    if not bar then return end

    local totalFullW = 0
    local budget = state.isMounted and 550 or 520
    local visibleCount = 0

    for _, def in ipairs(PROF_DEFS) do
        local isAll = (def.skillID == nil)
        local cnt = isAll and #state.records or (state.profCounts[def.skillID] or 0)
        if isAll or cnt > 0 then
            visibleCount = visibleCount + 1
            local txt = (isAll and cnt > 0) and string_format("all (%d)", cnt) or def.label
            totalFullW = totalFullW + math_max(42, (#txt * 6) + 16)
        end
    end
    if visibleCount > 1 then
        totalFullW = totalFullW + ((visibleCount - 1) * 4)
    end
    local useShort = (totalFullW > budget)

    local prevBtn = nil
    for _, def in ipairs(PROF_DEFS) do
        local key = def.skillID or "all"
        local btn = state.profButtons[key]
        if btn then
            local isAll = (def.skillID == nil)
            local cnt = isAll and #state.records or (state.profCounts[def.skillID] or 0)
            if isAll or cnt > 0 then
                local profCnt = isAll and state.profitableCount or (state.profProfitCounts[def.skillID] or 0)
                local txt
                if isAll then
                    txt = (cnt > 0) and string_format("all (%d)", cnt) or "all"
                    btn._tipTitle = "all professions"
                    btn._tipDesc = (cnt > 0)
                        and string_format("%d learned recipes (%d profitable)", cnt, profCnt)
                        or "show recipes from all learned professions"
                else
                    txt = useShort and def.short or def.label
                    btn._tipTitle = def.label
                    btn._tipDesc = string_format("%d recipes (%d profitable)", cnt, profCnt)
                end
                SetBtnText(btn, txt)
                btn:SetWidth(MeasurePillWidth(btn, txt))
                btn:ClearAllPoints()
                if prevBtn then
                    btn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
                else
                    btn:SetPoint("LEFT", bar, "LEFT", 0, 0)
                end
                prevBtn = btn
                ApplyPillStyle(btn, state.selectedSkillID == def.skillID)
                btn:Show()
            else
                btn:Hide()
            end
        end
    end
end

local function HasCustomFilters()
    return state.selectedSkillID ~= nil
        or state.searchText ~= ""
        or state.profitableOnly ~= true
        or state.craftableOnly == true
        or state.hideRawBetter == true
        or state.vendorBasis == true
        or state.sortMode ~= "profit"
        or state.sortAsc == true
end

local function UpdateFilterControls()
    local f = state.frame
    if not f then return end

    LayoutProfessionTabs()

    ApplyPillStyle(f.profBtn, state.profitableOnly)
    ApplyPillStyle(f.craftBtn, state.craftableOnly)
    ApplyPillStyle(f.rawBtn, state.hideRawBetter)

    SetBtnText(f.vendorBtn, state.vendorBasis and "basis: vendor" or "basis: ah")
    ApplyPillStyle(f.vendorBtn, state.vendorBasis)

    ApplyPillStyle(state.marginSortBtn, state.sortMode == "margin")

    if state.resetBtn then
        state.resetBtn:SetShown(HasCustomFilters())
    end
    if state.clearSearchBtn then
        state.clearSearchBtn:SetShown(state.searchText ~= "")
    end

    local arrow = state.sortAsc and " ^" or " v"
    for key, btn in pairs(state.colHeaders) do
        local isMarginOnNet = (key == "profit" and state.sortMode == "margin")
        local active = (key == state.sortMode) or isMarginOnNet
        btn._isActive = active
        if btn.fs then
            if isMarginOnNet then
                btn.fs:SetText("net (%" .. arrow .. ")")
            elseif active then
                btn.fs:SetText(btn._baseLabel .. arrow)
            else
                btn.fs:SetText(btn._baseLabel)
            end
            if active then
                btn.fs:SetTextColor(1, 0.82, 0, 1)
            else
                btn.fs:SetTextColor(0.65, 0.65, 0.72, 1)
            end
        end
    end

    if f.sourceText and P then
        f.sourceText:SetText(P.GetSourceSummary())
    end
end

local function FormatRadarNet(net, margin, isOutlier, mode)
    if type(net) ~= "number" then
        return "|cff666666—|r"
    end
    local signHex = (net >= 0) and "40e070" or "ff5555"
    local bang = isOutlier and "|cffffaa33!|r" or ""
    local marginStr = margin and C.FormatMargin(margin) or nil

    if mode == "margin" and marginStr then
        return string_format("|cff%s%s|r%s", signHex, marginStr, bang)
    end

    local moneyStr
    if net >= 0.5 then
        moneyStr = "|cff40e070+|r" .. C.FormatMoneyColored(net)
    elseif net <= -0.5 then
        moneyStr = "|cffff5555-|r" .. C.FormatMoneyColored(-net)
    else
        moneyStr = "|cffeda55f0c|r"
    end

    if mode == "both" and marginStr then
        return string_format("%s |cff%s(%s)|r%s", moneyStr, signHex, marginStr, bang)
    end
    return moneyStr .. bang
end

local function UpdateStatusFooter(doneCount, totalCount)
    local f = state.frame
    if not f or not f.statusText then return end
    if state.scanActive and totalCount and totalCount > 0 then
        f.statusText:SetText(string_format("scanning %d / %d learned recipes...", doneCount or 0, totalCount))
        return
    end
    f.statusText:SetText(string_format(
        "showing %d  |cff555566·|r  %d profitable  |cff555566·|r  %d craftable now  |cff555566·|r  %d scanned",
        #state.filtered, state.profitableCount, state.craftableCount, #state.records
    ))
end

local function RenderRows()
    local sf = state.scrollFrame
    if not sf then return end

    local num = #state.filtered
    local offset = _G.FauxScrollFrame_GetOffset(sf)

    local f = state.frame
    if f and f.emptyText then
        if state.scanActive and num == 0 then
            f.emptyText:SetText("scanning learned recipes...")
            f.emptyText:Show()
        elseif #state.records == 0 then
            f.emptyText:SetText("no learned recipes found\nopen your professions once to scan")
            f.emptyText:Show()
        elseif num == 0 then
            f.emptyText:SetText(string_format("0 of %d recipes match current filters\nclick reset or adjust filters above", #state.records))
            f.emptyText:Show()
        else
            f.emptyText:Hide()
        end
    end

    local vis = state.visibleRows or VISIBLE_ROWS
    local mode = C.GetSetting("tagMode") or "both"
    for i = 1, vis do
        local row = state.rows[i]
        local idx = offset + i
        if row and idx <= num then
            local item = state.filtered[idx]
            local rec = item.rec
            row._item = item

            local icon = 134400
            if rec.outputItemID and _G.C_Item and _G.C_Item.GetItemIconByID then
                icon = _G.C_Item.GetItemIconByID(rec.outputItemID) or icon
            elseif rec.recipeID and _G.C_Spell and _G.C_Spell.GetSpellTexture then
                icon = _G.C_Spell.GetSpellTexture(rec.recipeID) or icon
            end
            row.icon:SetTexture(icon)

            local linkOrName = rec.name
            if rec.outputItemID and common.get_item_info then
                local _, link = common.get_item_info(rec.outputItemID)
                if link and link ~= "" then linkOrName = link end
            end
            row.nameText:SetText(linkOrName)
            row.crafterText:SetText(rec.crafterSummary)

            if (rec.craftable or 0) > 0 then
                row.haveText:SetText(string_format("|cff40e070%d|r", rec.craftable))
            else
                row.haveText:SetText("|cff6666660|r")
            end

            row.profitText:SetText(FormatRadarNet(item.net, item.margin, rec.isOutlier, mode))
            row.soldText:SetText(rec.soldPerDay and string_format("%.1f", rec.soldPerDay) or "|cff666666—|r")

            local isPinned = sfui.recipes and sfui.recipes.IsRecipePinned and sfui.recipes.IsRecipePinned(rec.recipeID)
            SetBtnText(row.pinBtn, isPinned and "unpin" or "pin")
            ApplyPillStyle(row.pinBtn, isPinned and true or false)

            row:Show()
        elseif row then
            row._item = nil
            row:Hide()
        end
    end
end

local function RebuildAndRender()
    local sf = state.scrollFrame
    if not sf then return end

    local vis = state.visibleRows or VISIBLE_ROWS
    local num, profCount, craftCount = PopulateFiltered(state.records, state, state.filtered, state.filteredPool)
    if state.selectedSkillID and #state.records > 0 and (state.profCounts[state.selectedSkillID] or 0) == 0 then
        state.selectedSkillID = nil
        num, profCount, craftCount = PopulateFiltered(state.records, state, state.filtered, state.filteredPool)
    end
    state.profitableCount = profCount
    state.craftableCount = craftCount
    _G.FauxScrollFrame_Update(sf, num, vis, ROW_H + ROW_PAD)

    UpdateFilterControls()
    UpdateStatusFooter()
    RenderRows()
end

function R.StopScan()
    state.scanActive = false
    state.scanToken = state.scanToken + 1
end

function R.StartScan()
    R.StopScan()
    if _G.InCombatLockdown and _G.InCombatLockdown() then return end
    if not E then return end

    state.dirty = false
    R.BuildOwnedInventory()
    wipe(state.records)

    local entries = E.GetCraftableRecipesForRoster() or {}
    local total = #entries
    local cursor = 1
    local token = state.scanToken

    if total == 0 then
        RebuildAndRender()
        return
    end

    state.scanActive = true
    UpdateStatusFooter(0, total)

    local function Step()
        if token ~= state.scanToken then return end
        if not IsPanelVisible() then
            R.StopScan()
            return
        end
        if _G.InCombatLockdown and _G.InCombatLockdown() then
            R.StopScan()
            return
        end

        local startMs = NowMs()
        while cursor <= total do
            local rec = EvaluateEntry(entries[cursor])
            if rec then
                state.records[#state.records + 1] = rec
            end
            cursor = cursor + 1
            if (cursor % 8 == 0) and (NowMs() - startMs) >= SLICE_BUDGET_MS then
                break
            end
        end

        if cursor <= total then
            UpdateStatusFooter(cursor - 1, total)
            if _G.C_Timer and _G.C_Timer.After then
                _G.C_Timer.After(0, Step)
            else
                Step()
            end
        else
            state.scanActive = false
            RebuildAndRender()
        end
    end

    Step()
end

-- ── 1-Click AH Missing Mats Search ───────────────────────────────────────────

local function HandleAHMissingMats(item)
    local rec = item and item.rec
    local eco = rec and rec.eco
    if not eco or not eco.reagents then return end

    local missingTerms = {}
    for _, r in ipairs(eco.reagents) do
        if r.itemID then
            local need = r.qty or 1
            local have = R.GetTotalOwned(r.itemID)
            if need - have > 0 then
                missingTerms[#missingTerms + 1] = P.GetItemName(r.itemID)
            end
        end
    end

    P.SearchAuctionator(missingTerms, rec.name or "recipe")
end

-- ── Row Creation & Tooltip ───────────────────────────────────────────────────

local function OnRowEnter(row)
    local item = row._item
    if not item or not item.rec then return end
    local rec = item.rec
    local eco = rec.eco
    local tt = _G.GameTooltip
    if not tt then return end

    tt:SetOwner(row, "ANCHOR_RIGHT")
    if rec.outputItemID and tt.SetItemByID then
        tt:SetItemByID(rec.outputItemID)
    else
        tt:AddLine(rec.name, 1, 0.82, 0)
    end

    tt:AddLine(" ")
    tt:AddLine(string_format("|cffffd100crafters:|r %s", rec.crafterSummary), 1, 1, 1)

    if eco and eco.reagents and #eco.reagents > 0 then
        tt:AddLine(" ")
        tt:AddLine("|cffffd100reagents & roster stock:|r", 1, 1, 1)
        for _, r in ipairs(eco.reagents) do
            local mName = P.GetItemName(r.itemID):lower()
            local have = r.itemID and R.GetTotalOwned(r.itemID) or 0
            local hHex = (have >= r.qty) and "40e070" or "ff5555"
            local costTxt = r.total and C.FormatMoneyCompact(r.total) or "?"
            local beTxt = r.breakEven and string_format(" |cff888888(be %s)|r", C.FormatMoneyCompact(r.breakEven)) or ""
            tt:AddDoubleLine(
                string_format("  %dx %s |cff%s(%d/%d)|r", r.qty, mName, hHex, have, r.qty),
                costTxt .. beTxt,
                0.9, 0.9, 0.9, 1, 1, 1
            )

            -- Show per-alt breakdown only for items present across characters
            local bd = r.itemID and R.GetOwnedBreakdown(r.itemID)
            if bd and #bd > 0 then
                local who = {}
                for b = 1, math_min(#bd, 3) do
                    who[#who + 1] = string_format("%s:%d", bd[b].name, bd[b].count)
                end
                if #bd > 3 then
                    who[#who + 1] = "+" .. (#bd - 3)
                end
                tt:AddLine("    |cff777788stock: " .. table_concat(who, ", ") .. "|r", 0.6, 0.6, 0.7)
            end
        end
    end

    tt:AddLine(" ")
    if eco and eco.costComplete then
        tt:AddDoubleLine("craft cost:", C.FormatMoneyCompact(eco.cost), 0.75, 0.75, 0.8, 1, 1, 1)
    end
    if eco and eco.saleUnit then
        tt:AddDoubleLine("ah sale (-cut):", C.FormatMoneyCompact((eco.sale or 0) - (eco.cut or 0))
            .. string_format(" |cff777788[%s %s]|r", eco.source or "?", C.FormatAge(eco.age)), 0.75, 0.75, 0.8, 1, 1, 1)
    end
    if item.net ~= nil then
        tt:AddDoubleLine("net profit:", C.FormatProfitTag(item.net, item.margin, rec.isOutlier, "both"), 0.75, 0.75, 0.8, 1, 1, 1)
    end
    if rec.sellRawBetter and eco and eco.rawMatsAHValue then
        tt:AddLine(string_format("|cffffaa33raw mats resell %s (beats crafting)|r", C.FormatMoneyCompact(eco.rawMatsAHValue)), 1, 0.7, 0.25)
    end
    if rec.isOutlier and eco and eco.outlierNote then
        tt:AddLine("|cffffaa33! outlier: " .. eco.outlierNote .. "|r", 1, 0.7, 0.25)
    end
    tt:Show()
end

local function CreateRow(parent, idx)
    local row = _G.CreateFrame("Button", nil, parent, "BackdropTemplate")
    row:SetHeight(ROW_H)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 6, -((idx - 1) * (ROW_H + ROW_PAD)) - 6)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -14, -((idx - 1) * (ROW_H + ROW_PAD)) - 6)

    if idx % 2 == 0 then
        common.apply_flat_backdrop(row, { 0.08, 0.08, 0.11, 0.45 }, { 0.14, 0.14, 0.18, 0.35 })
    else
        common.apply_flat_backdrop(row, { 0.05, 0.05, 0.07, 0.30 }, { 0.14, 0.14, 0.18, 0.25 })
    end

    local icon = row:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ROW_H - 6, ROW_H - 6)
    icon:SetPoint("LEFT", row, "LEFT", 5, 0)
    set_square_coords(icon)
    row.icon = icon

    local ahBtn = common.create_flat_button(row, "ah", 28, 18, function()
        if row._item then HandleAHMissingMats(row._item) end
    end)
    ahBtn:SetPoint("RIGHT", row, "RIGHT", -5, 0)
    row.ahBtn = ahBtn

    local pinBtn = CreateFilterPill(row, "pin", 38, 18, "pin recipe", "track or unpin this recipe on your screen.", function()
        if row._item and sfui.recipes and sfui.recipes.TogglePinRecipe then
            sfui.recipes.TogglePinRecipe(row._item.rec.recipeID)
            RenderRows()
        end
    end)
    pinBtn:SetPoint("RIGHT", ahBtn, "LEFT", -4, 0)
    row.pinBtn = pinBtn

    local soldText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    soldText:SetPoint("RIGHT", pinBtn, "LEFT", -8, 0)
    soldText:SetWidth(48)
    soldText:SetJustifyH("RIGHT")
    soldText:SetWordWrap(false)
    row.soldText = soldText

    local profitText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    profitText:SetPoint("RIGHT", soldText, "LEFT", -8, 0)
    profitText:SetWidth(118)
    profitText:SetJustifyH("RIGHT")
    profitText:SetWordWrap(false)
    row.profitText = profitText

    local haveText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    haveText:SetPoint("RIGHT", profitText, "LEFT", -8, 0)
    haveText:SetWidth(42)
    haveText:SetJustifyH("CENTER")
    haveText:SetWordWrap(false)
    row.haveText = haveText

    local crafterText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    crafterText:SetPoint("RIGHT", haveText, "LEFT", -8, 0)
    crafterText:SetWidth(110)
    crafterText:SetJustifyH("LEFT")
    crafterText:SetWordWrap(false)
    row.crafterText = crafterText

    local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nameText:SetPoint("LEFT", icon, "RIGHT", 7, 0)
    nameText:SetPoint("RIGHT", crafterText, "LEFT", -8, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    row.nameText = nameText

    row:SetScript("OnEnter", OnRowEnter)
    row:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)
    row:SetScript("OnClick", function(self)
        if not self._item then return end
        if _G.IsShiftKeyDown and _G.IsShiftKeyDown() and common.insert_link_to_chat then
            local rec = self._item.rec
            if rec.outputItemID and common.get_item_info then
                local _, link = common.get_item_info(rec.outputItemID)
                if link then
                    common.insert_link_to_chat(link)
                    return
                end
            end
        end
        if sfui.recipes and sfui.recipes.OpenBrowserToRecipe then
            sfui.recipes.OpenBrowserToRecipe(self._item.rec.recipeID)
        end
    end)

    return row
end

-- ── Frame Construction & Adventure Guide Mounting ────────────────────────────

local function BuildRadarContents(container, topOffset, sidePad, bottomPad, mounted, closeBtn)
    local vis = mounted and 14 or VISIBLE_ROWS
    state.visibleRows = vis

    local refreshBtn = common.create_flat_button(container, "refresh", 62, 18, function()
        if P and P.InvalidateCache then P.InvalidateCache() end
        if E and E.InvalidateCache then E.InvalidateCache() end
        R.StartScan()
    end)

    local sourceText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sourceText:SetJustifyH("RIGHT")
    container.sourceText = sourceText

    -- Row 1: Dynamic profession filter pills
    local profBar = _G.CreateFrame("Frame", nil, container)
    profBar:SetPoint("TOPLEFT", container, "TOPLEFT", sidePad, topOffset)
    profBar:SetPoint("TOPRIGHT", container, "TOPRIGHT", -sidePad, topOffset)
    profBar:SetHeight(22)
    state.profBar = profBar

    if mounted then
        refreshBtn:SetParent(profBar)
        refreshBtn:SetPoint("RIGHT", profBar, "RIGHT", 0, 0)
        sourceText:SetParent(profBar)
        sourceText:SetPoint("RIGHT", refreshBtn, "LEFT", -8, 0)
    else
        refreshBtn:SetPoint("RIGHT", closeBtn, "LEFT", -6, 0)
        sourceText:SetPoint("RIGHT", refreshBtn, "LEFT", -10, 0)
    end

    wipe(state.profButtons)
    for _, def in ipairs(PROF_DEFS) do
        local key = def.skillID or "all"
        local btn = CreateFilterPill(profBar, def.label, 48, 20, def.label, nil, function()
            state.selectedSkillID = def.skillID
            if state.scrollFrame then _G.FauxScrollFrame_SetOffset(state.scrollFrame, 0) end
            RebuildAndRender()
        end)
        state.profButtons[key] = btn
    end

    -- Row 2: Search (with clear button) + filter toggles + sort:% + reset
    local toolBar = _G.CreateFrame("Frame", nil, container)
    toolBar:SetPoint("TOPLEFT", profBar, "BOTTOMLEFT", 0, -6)
    toolBar:SetPoint("TOPRIGHT", profBar, "BOTTOMRIGHT", 0, -6)
    toolBar:SetHeight(22)

    local sb = _G.CreateFrame("EditBox", nil, toolBar, "BackdropTemplate")
    sb:SetSize(185, 20)
    sb:SetPoint("LEFT", toolBar, "LEFT", 0, 0)
    sb:SetAutoFocus(false)
    sb:SetFontObject("GameFontHighlightSmall")
    sb:SetTextInsets(6, 20, 0, 0)
    if theme and theme.ApplyInputStyle then
        theme.ApplyInputStyle(sb)
    else
        common.apply_flat_backdrop(sb, { 0.04, 0.04, 0.06, 0.9 }, { 0.22, 0.22, 0.28, 1 })
    end
    state.searchBox = sb

    local placeholder = sb:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    placeholder:SetPoint("LEFT", sb, "LEFT", 6, 0)
    placeholder:SetText("search recipe or crafter...")

    local clearBtn = _G.CreateFrame("Button", nil, sb)
    clearBtn:SetSize(16, 16)
    clearBtn:SetPoint("RIGHT", sb, "RIGHT", -3, 0)
    local clearFs = clearBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    clearFs:SetPoint("CENTER", 0, 0)
    clearFs:SetText("×")
    clearFs:SetTextColor(0.65, 0.65, 0.72, 1)
    clearBtn:SetScript("OnEnter", function() clearFs:SetTextColor(1, 0.82, 0, 1) end)
    clearBtn:SetScript("OnLeave", function() clearFs:SetTextColor(0.65, 0.65, 0.72, 1) end)
    clearBtn:SetScript("OnClick", function()
        sb:SetText("")
        sb:ClearFocus()
        state.searchText = ""
        if state.scrollFrame then _G.FauxScrollFrame_SetOffset(state.scrollFrame, 0) end
        RebuildAndRender()
    end)
    clearBtn:Hide()
    state.clearSearchBtn = clearBtn

    sb:SetScript("OnTextChanged", function(self, userInput)
        local txt = self:GetText():trim()
        placeholder:SetShown(txt == "")
        clearBtn:SetShown(txt ~= "")
        state.searchText = txt
        if not userInput then return end
        if state.scrollFrame then _G.FauxScrollFrame_SetOffset(state.scrollFrame, 0) end
        RebuildAndRender()
    end)
    sb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local function MakeToggle(anchor, label, width, key, tipTitle, tipDesc)
        local b = CreateFilterPill(toolBar, label, width, 20, tipTitle, tipDesc, function()
            state[key] = not state[key]
            if state.scrollFrame then _G.FauxScrollFrame_SetOffset(state.scrollFrame, 0) end
            RebuildAndRender()
        end)
        b:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
        return b
    end

    container.profBtn = MakeToggle(sb, "profitable", 74, "profitableOnly",
        "profitable only", "show only recipes with positive net profit.")
    container.craftBtn = MakeToggle(container.profBtn, "have mats", 74, "craftableOnly",
        "have mats", "show only recipes craftable right now with reagents across your characters.")
    container.rawBtn = MakeToggle(container.craftBtn, "beat raw", 66, "hideRawBetter",
        "beat raw materials", "hide recipes where selling raw reagents on the ah beats crafting.")
    container.vendorBtn = MakeToggle(container.rawBtn, "basis: ah", 92, "vendorBasis",
        "valuation basis", "toggle profit calculation between ah (-5% cut) and vendor sell value.")

    state.marginSortBtn = CreateFilterPill(toolBar, "sort: %", 58, 20,
        "sort by margin %", "rank recipes by profit percentage instead of flat gold profit.", function()
            if state.sortMode == "margin" then
                state.sortMode = "profit"
            else
                state.sortMode = "margin"
            end
            state.sortAsc = false
            if state.scrollFrame then _G.FauxScrollFrame_SetOffset(state.scrollFrame, 0) end
            RebuildAndRender()
        end)
    state.marginSortBtn:SetPoint("LEFT", container.vendorBtn, "RIGHT", 6, 0)

    state.resetBtn = CreateFilterPill(toolBar, "reset", 50, 20,
        "reset filters", "restore default filters and sort order.", function()
            state.selectedSkillID = nil
            state.searchText = ""
            if state.searchBox and state.searchBox.SetText then
                state.searchBox:SetText("")
                if state.searchBox.ClearFocus then state.searchBox:ClearFocus() end
            end
            state.profitableOnly = true
            state.craftableOnly = false
            state.hideRawBetter = false
            state.vendorBasis = false
            state.sortMode = "profit"
            state.sortAsc = false
            if state.scrollFrame then _G.FauxScrollFrame_SetOffset(state.scrollFrame, 0) end
            RebuildAndRender()
        end)
    state.resetBtn:SetPoint("RIGHT", toolBar, "RIGHT", 0, 0)
    state.resetBtn:Hide()

    local function ApplyColumnSort(sortKey)
        if state.sortMode == sortKey or (sortKey == "profit" and state.sortMode == "margin") then
            state.sortAsc = not state.sortAsc
        else
            state.sortMode = sortKey
            state.sortAsc = (DEFAULT_SORT_ASC[sortKey] == true)
        end
        if state.scrollFrame then _G.FauxScrollFrame_SetOffset(state.scrollFrame, 0) end
        RebuildAndRender()
    end

    -- Column header strip (clickable headers toggle sort column & direction)
    local colHdr = _G.CreateFrame("Frame", nil, container)
    colHdr:SetPoint("TOPLEFT", toolBar, "BOTTOMLEFT", 0, -8)
    colHdr:SetPoint("TOPRIGHT", toolBar, "BOTTOMRIGHT", 0, -8)
    colHdr:SetHeight(16)

    wipe(state.colHeaders)

    local function AddColHeader(label, sortKey, anchorFrame, point, relPoint, xOff, w, justify, rightAnchor)
        if not sortKey then
            local fs = colHdr:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            fs:SetPoint(point, anchorFrame, relPoint, xOff, 0)
            if w then fs:SetWidth(w) end
            fs:SetJustifyH(justify or "LEFT")
            fs:SetText(label)
            return fs
        end
        local btn = _G.CreateFrame("Button", nil, colHdr)
        btn:SetHeight(16)
        btn:SetPoint(point, anchorFrame, relPoint, xOff, 0)
        if rightAnchor then
            btn:SetPoint("RIGHT", rightAnchor, "LEFT", -8, 0)
        elseif w then
            btn:SetWidth(w)
        end
        local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        fs:SetAllPoints(btn)
        fs:SetJustifyH(justify or "LEFT")
        fs:SetWordWrap(false)
        fs:SetText(label)
        fs:SetTextColor(0.65, 0.65, 0.72, 1)
        btn.fs = fs
        btn._baseLabel = label
        btn:SetScript("OnEnter", function(self)
            if not self._isActive and self.fs then
                self.fs:SetTextColor(0.95, 0.95, 1, 1)
            end
        end)
        btn:SetScript("OnLeave", function(self)
            if not self._isActive and self.fs then
                self.fs:SetTextColor(0.65, 0.65, 0.72, 1)
            end
        end)
        btn:SetScript("OnClick", function()
            ApplyColumnSort(sortKey)
        end)
        state.colHeaders[sortKey] = btn
        return btn
    end

    local hActions = AddColHeader("actions", nil, colHdr, "RIGHT", "RIGHT", -16, 70, "RIGHT")
    local hSold    = AddColHeader("sold/d", "sold", hActions, "RIGHT", "LEFT", -8, 48, "RIGHT")
    local hNet     = AddColHeader("net (+%)", "profit", hSold, "RIGHT", "LEFT", -8, 118, "RIGHT")
    local hHave    = AddColHeader("have", "craftable", hNet, "RIGHT", "LEFT", -8, 42, "CENTER")
    local hCrafter = AddColHeader("crafter", "crafter", hHave, "RIGHT", "LEFT", -8, 110, "LEFT")
    AddColHeader("recipe", "name", colHdr, "LEFT", "LEFT", 32, nil, "LEFT", hCrafter)

    -- List Container + FauxScrollFrame
    local lc = _G.CreateFrame("Frame", nil, container, "BackdropTemplate")
    lc:SetPoint("TOPLEFT", colHdr, "BOTTOMLEFT", 0, -2)
    lc:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -sidePad, bottomPad + 18)
    if theme and theme.ApplyContainerStyle then
        theme.ApplyContainerStyle(lc)
    else
        common.apply_flat_backdrop(lc, { 0.03, 0.03, 0.05, 0.90 }, { 0.16, 0.16, 0.22, 0.90 })
    end
    state.listContainer = lc

    local sf = _G.CreateFrame("ScrollFrame", "SfuiCraftRadarScroll", lc, "FauxScrollFrameTemplate")
    sf:SetAllPoints(lc)
    state.scrollFrame = sf

    if sf.ScrollBar then
        sf.ScrollBar.scrollStep = (ROW_H + ROW_PAD) * 3
        if theme and theme.ApplyScrollBarStyle then
            theme.ApplyScrollBarStyle(sf.ScrollBar)
        elseif common.style_scrollbar then
            common.style_scrollbar(sf.ScrollBar)
        end
        sf.ScrollBar:ClearAllPoints()
        sf.ScrollBar:SetPoint("TOPRIGHT", lc, "TOPRIGHT", -3, -4)
        sf.ScrollBar:SetPoint("BOTTOMRIGHT", lc, "BOTTOMRIGHT", -3, 4)
        sf.ScrollBar:SetWidth(6)
    end

    sf:SetScript("OnVerticalScroll", function(self, offset)
        _G.FauxScrollFrame_OnVerticalScroll(self, offset, ROW_H + ROW_PAD, RenderRows)
    end)

    for i = 1, vis do
        state.rows[i] = CreateRow(lc, i)
    end

    local emptyText = lc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("CENTER")
    emptyText:SetJustifyH("CENTER")
    emptyText:SetTextColor(0.65, 0.65, 0.72)
    emptyText:Hide()
    container.emptyText = emptyText

    local statusText = container:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statusText:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", sidePad + 2, bottomPad)
    statusText:SetPoint("RIGHT", container, "RIGHT", -sidePad, 0)
    statusText:SetJustifyH("LEFT")
    container.statusText = statusText
end

local function CreateRadarFrame()
    if state.frame then return state.frame end

    local f = _G.CreateFrame("Frame", "SfuiCraftRadarFrame", _G.UIParent, "BackdropTemplate")
    f:SetSize(FRAME_W, FRAME_H)
    f:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)

    if common.register_special_frame then
        common.register_special_frame(f)
    end
    common.apply_flat_backdrop(f, { 0.05, 0.05, 0.07, 0.97 }, { 0.14, 0.14, 0.18, 1 })

    if theme and theme.CreateWindowHeader then
        f.headerBar = theme.CreateWindowHeader(f, "craft profit radar")
    else
        local hdr = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
        hdr:SetText("craft profit radar")
    end

    local closeBtn = _G.CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", 2, 2)
    closeBtn:SetSize(28, 28)
    closeBtn:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
    closeBtn:SetScript("OnClick", function() f:Hide() end)
    if theme and theme.ApplyCloseButtonStyle then
        theme.ApplyCloseButtonStyle(closeBtn)
    end

    BuildRadarContents(f, -34, 10, 8, false, closeBtn)

    f:SetScript("OnShow", function()
        if state.dirty or #state.records == 0 then
            R.StartScan()
        else
            RebuildAndRender()
        end
    end)

    f:SetScript("OnHide", function()
        R.StopScan()
    end)

    if theme and theme.ApplyWindowStyle then
        theme.ApplyWindowStyle(f)
    end

    f:Hide()
    state.frame = f
    return f
end

function R.ApplyTheme()
    if not state.frame then return end
    if not state.isMounted and state.frame.headerBar and theme and theme.ApplyHeaderStyle then
        theme.ApplyHeaderStyle(state.frame.headerBar, "craft profit radar")
    end
    if state.searchBox and theme and theme.ApplyInputStyle then
        theme.ApplyInputStyle(state.searchBox)
    end
    if state.listContainer and theme and theme.ApplyContainerStyle then
        theme.ApplyContainerStyle(state.listContainer)
    end
    if state.scrollFrame and state.scrollFrame.ScrollBar and theme and theme.ApplyScrollBarStyle then
        theme.ApplyScrollBarStyle(state.scrollFrame.ScrollBar)
    end
    UpdateFilterControls()
    if IsPanelVisible() then
        RenderRows()
    end
end

function R.OnPanelShown()
    if not state.frame then return end
    if state.dirty or #state.records == 0 then
        R.StartScan()
    else
        RebuildAndRender()
    end
end

function R.MountPanel(parentContainer, hostWindow)
    if not parentContainer then return nil end
    if state.isMounted and state.frame == parentContainer then
        state.hostFrame = hostWindow or state.hostFrame
        return state.frame
    end

    state.frame = parentContainer
    state.hostFrame = hostWindow or (parentContainer.GetParent and parentContainer:GetParent()) or parentContainer
    state.isMounted = true

    BuildRadarContents(parentContainer, -4, 6, 4, true, nil)
    R.ApplyTheme()

    if parentContainer.HookScript then
        parentContainer:HookScript("OnHide", R.StopScan)
    end
    return state.frame
end

function C.ShowRadar()
    if sfui.dungeonjournal and sfui.dungeonjournal.OpenTab then
        sfui.dungeonjournal.OpenTab("radar")
        return
    end
    local f = CreateRadarFrame()
    f:Show()
end

function C.HideRadar()
    if state.isMounted and state.hostFrame then
        if IsPanelVisible() and sfui.dungeonjournal and sfui.dungeonjournal.Close then
            sfui.dungeonjournal.Close()
        end
    elseif state.frame and state.frame:IsShown() then
        state.frame:Hide()
    end
end

function C.ToggleRadar()
    if IsPanelVisible() then
        C.HideRadar()
    else
        C.ShowRadar()
    end
end

-- ── Event Subscriptions (halt in combat, mark dirty for next show) ───────────

if sfui.events then
    local function MarkDirtyOrRefresh()
        state.dirty = true
        if IsPanelVisible() then
            R.StartScan()
        end
    end

    if sfui.events.RegisterEvent then
        sfui.events.RegisterEvent("PLAYER_REGEN_DISABLED", R.StopScan)
    end
    if sfui.events.RegisterMessage then
        sfui.events.RegisterMessage("SFUI_CRAFTING_PRICES_UPDATED", MarkDirtyOrRefresh)
        sfui.events.RegisterMessage("SFUI_CRAFTING_SETTINGS_CHANGED", MarkDirtyOrRefresh)
        sfui.events.RegisterMessage("SFUI_CRAFTING_ITEMS_CACHED", function()
            if IsPanelVisible() and not state.scanActive then
                RenderRows()
            end
        end)
        sfui.events.RegisterMessage("SFUI_ALT_SYNCED", MarkDirtyOrRefresh)
        sfui.events.RegisterMessage("SFUI_RECIPE_KNOWN_UPDATED", MarkDirtyOrRefresh)
        sfui.events.RegisterMessage("SFUI_RECIPE_BATCH_UPDATED", MarkDirtyOrRefresh)
    end
end
