local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.rares = sfui.rares or {}
sfui.rares.browser = sfui.rares.browser or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/rares/rares_tab_secrets.lua
--  Secret Questlines Progression View Inside the Adventure Guide Rares Tab
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local R = sfui.rares
local B = R.browser
local _G = _G
local ipairs = _G.ipairs
local tostring = _G.tostring
local math_max = math.max
local string_format = string.format

local sv = {
    frame       = nil,
    chainList   = nil,
    rightCard   = nil,
    scrollFrame = nil,
    scrollChild = nil,
    rows        = {},
    selectedID  = nil,
    focusStep   = nil,
}

local function create_step_row(parent)
    local widgets = sfui.widgets
    local row = _G.CreateFrame("Button", nil, parent, "BackdropTemplate")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    if sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(row, { 0.06, 0.06, 0.09, 0.9 }, { 0.16, 0.16, 0.20, 0.85 })
    end

    local wpBtn = widgets.create_flat_button(row, "waypoint", 70, 20)
    wpBtn:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -6)
    wpBtn:SetScript("OnClick", function()
        local p = row._firstPin
        if not p then return end
        local step = row._step
        if sfui.map and sfui.map.SetUserWaypoint then
            sfui.map.SetUserWaypoint(p[1], p[2], p[3], (step and step.name) or "secret step")
        end
        if sfui.map and sfui.map.OpenWorldMap then
            sfui.map.OpenWorldMap(p[1], true)
        end
    end)
    row.wpBtn = wpBtn

    local title = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -7)
    title:SetPoint("RIGHT", wpBtn, "LEFT", -8, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    row.title = title

    local desc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    desc:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    desc:SetJustifyH("LEFT")
    desc:SetWordWrap(true)
    row.desc = desc

    local whereText = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    whereText:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -3)
    whereText:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    whereText:SetJustifyH("LEFT")
    whereText:SetWordWrap(true)
    row.whereText = whereText

    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" and _G.IsControlKeyDown and _G.IsControlKeyDown() then
            if self._chainID and self._stepIdx and R.secrets and R.secrets.ToggleStepMark then
                R.secrets.ToggleStepMark(self._chainID, self._stepIdx)
            end
        end
    end)

    return row
end

local function select_chain(chainID)
    sv.selectedID = chainID
    B.RefreshSecrets()
end

function B.CreateSecretsView(parent)
    local theme = sfui.theme
    local widgets = sfui.widgets

    local f = _G.CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:Hide()

    local listObj = B.CreateList(f, "sfui_rares_secrets_list", 42, function(item)
        sv.focusStep = nil
        select_chain(item.key)
    end)
    listObj.frame:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    listObj.frame:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    listObj.frame:SetWidth(235)
    sv.chainList = listObj

    local card = _G.CreateFrame("Frame", nil, f, "BackdropTemplate")
    card:SetPoint("TOPLEFT", listObj.frame, "TOPRIGHT", 8, 0)
    card:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    if theme and theme.ApplyCardStyle then
        theme.ApplyCardStyle(card, 1)
    elseif sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(card, { 0.05, 0.05, 0.08, 0.92 }, { 0.22, 0.22, 0.28, 1 })
    end
    sv.rightCard = card

    local title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -10)
    title:SetPoint("RIGHT", card, "RIGHT", -120, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    card.title = title

    local progLabel = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    progLabel:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -12)
    progLabel:SetJustifyH("RIGHT")
    card.progLabel = progLabel

    local bar = _G.CreateFrame("StatusBar", nil, card, "BackdropTemplate")
    bar:SetHeight(10)
    bar:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -32)
    bar:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    local barTex = (widgets and widgets.get_bar_texture and widgets.get_bar_texture())
        or "Interface\\TargetingFrame\\UI-StatusBar"
    bar:SetStatusBarTexture(barTex)
    bar:SetStatusBarColor(0.25, 0.85, 0.45, 1.0)
    if sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(bar, { 0.03, 0.03, 0.05, 0.9 }, { 0.18, 0.18, 0.22, 0.9 })
    end
    card.bar = bar

    local rewardText = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    rewardText:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -8)
    rewardText:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    rewardText:SetJustifyH("LEFT")
    rewardText:SetWordWrap(true)
    card.rewardText = rewardText

    local reqText = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    reqText:SetPoint("TOPLEFT", rewardText, "BOTTOMLEFT", 0, -4)
    reqText:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    reqText:SetJustifyH("LEFT")
    reqText:SetWordWrap(true)
    card.reqText = reqText

    local hintText = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hintText:SetPoint("TOPLEFT", reqText, "BOTTOMLEFT", 0, -6)
    hintText:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    hintText:SetJustifyH("LEFT")
    hintText:SetText("ctrl+right-click any step to toggle manual completion")
    hintText:SetTextColor(0.55, 0.78, 1.00)
    card.hintText = hintText

    local sf, sc = widgets.create_scroll_frame(card, "sfui_rares_secrets_steps_scroll", 10, 10)
    sf:SetPoint("TOPLEFT", hintText, "BOTTOMLEFT", 0, -8)
    sf:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -24, 10)
    if theme and theme.ApplyScrollBarStyle and sf.ScrollBar then
        theme.ApplyScrollBarStyle(sf.ScrollBar)
    end
    sf:SetScript("OnSizeChanged", function(self, w)
        if w and w > 0 then sc:SetWidth(w) end
    end)

    sv.frame = f
    sv.scrollFrame = sf
    sv.scrollChild = sc
    return sv
end

function B.RefreshSecrets()
    if not (sv.frame and R.secrets) then return end
    local chains = R.secrets.GetChains()
    local listItems = {}
    local firstIncomplete = nil

    for _, ch in ipairs(chains) do
        local done, total = R.secrets.GetProgress(ch)
        if not firstIncomplete and done < total then
            firstIncomplete = ch.id
        end
        listItems[#listItems + 1] = {
            key   = ch.id,
            label = ch.name,
            sub   = ch.reward or "",
            right = string_format("%d/%d", done, total),
            icon  = ch.icon,
            color = (done >= total) and { 0.45, 0.90, 0.55 } or { 1.00, 0.85, 0.25 },
        }
    end

    if not sv.selectedID or not R.secrets.FindChain(sv.selectedID) then
        sv.selectedID = firstIncomplete or (chains[1] and chains[1].id)
    end

    sv.chainList:SetSelected(sv.selectedID)
    sv.chainList:SetItems(listItems)

    local chain = R.secrets.FindChain(sv.selectedID)
    local card = sv.rightCard
    if not chain then
        card.title:SetText("no secret chains available")
        card.progLabel:SetText("")
        card.bar:SetMinMaxValues(0, 1)
        card.bar:SetValue(0)
        card.rewardText:SetText("")
        card.reqText:SetText("")
        for _, r in ipairs(sv.rows) do r:Hide() end
        return
    end

    local done, total, _, statuses = R.secrets.GetProgress(chain)
    card.title:SetText(chain.name or "secret chain")
    card.title:SetTextColor(1.0, 0.82, 0.20)
    card.progLabel:SetText(string_format("%d/%d completed", done, total))
    card.progLabel:SetTextColor(done >= total and 0.35 or 0.90, done >= total and 0.95 or 0.90, done >= total and 0.55 or 0.95)
    card.bar:SetMinMaxValues(0, math_max(1, total))
    card.bar:SetValue(done)

    local rLine = chain.reward and ("|cffffd100reward:|r " .. chain.reward) or ""
    if chain.unsolved and chain.unsolved ~= "" then
        rLine = rLine .. "\n|cffff9933status:|r " .. chain.unsolved
    end
    card.rewardText:SetText(rLine)
    card.reqText:SetText(chain.requirement and ("requirement: " .. chain.requirement) or "")

    local sc = sv.scrollChild
    local curW = sc:GetWidth()
    if not curW or curW < 200 then curW = 540 end

    local y = 0
    local scrollTargetY = nil
    local steps = chain.steps or {}

    for i, step in ipairs(steps) do
        local row = sv.rows[i]
        if not row then
            row = create_step_row(sc)
            sv.rows[i] = row
        end
        row._chainID = chain.id
        row._stepIdx = i
        row._step = step

        local st = statuses[i] or "upcoming"
        local glyph = (st == "done" and "|cff45e066✓|r")
            or (st == "current" and "|cffffd100▶|r")
            or "|cff778899•|r"
        local manual = R.secrets.IsStepMarked(chain.id, i) and "  |cff80c0ff[manual]|r" or ""

        row.title:SetText(string_format("%s  %d. %s%s", glyph, i, step.name or "step", manual))
        if st == "done" then
            row.title:SetTextColor(0.55, 0.65, 0.55)
            row:SetBackdropBorderColor(0.20, 0.45, 0.25, 0.70)
        elseif st == "current" then
            row.title:SetTextColor(1.00, 0.85, 0.25)
            row:SetBackdropBorderColor(1.00, 0.82, 0.15, 0.95)
        else
            row.title:SetTextColor(0.85, 0.85, 0.90)
            row:SetBackdropBorderColor(0.16, 0.16, 0.20, 0.85)
        end

        if sv.focusStep and sv.focusStep == i then
            row:SetBackdropBorderColor(0.25, 0.85, 1.00, 1.00)
            scrollTargetY = y
        end

        row.desc:SetText(step.text or "")

        local vPins = R.secrets.GetVisiblePins(step)
        local p1 = vPins[1]
        row._firstPin = p1
        if p1 then
            row.wpBtn:Show()
            row.wpBtn:Enable()
        else
            row.wpBtn:Hide()
        end

        if step.where and step.where ~= "" then
            row.whereText:SetText("location: " .. step.where)
            row.whereText:Show()
        else
            row.whereText:SetText("")
            row.whereText:Hide()
        end

        row:SetWidth(curW - 4)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", sc, "TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", sc, "RIGHT", -2, 0)

        local descH = (row.desc.GetStringHeight and row.desc:GetStringHeight()) or 14
        local whereH = (step.where and step.where ~= "") and ((row.whereText.GetStringHeight and row.whereText:GetStringHeight()) or 12) + 4 or 0
        local rowH = math_max(46, 28 + descH + whereH + 8)
        row:SetHeight(rowH)
        row:Show()
        y = y + rowH + 4
    end

    for i = #steps + 1, #sv.rows do
        sv.rows[i]:Hide()
        sv.rows[i]._step = nil
    end

    sc:SetHeight(math_max(10, y))
    if scrollTargetY and sv.scrollFrame and sv.scrollFrame.SetVerticalScroll then
        sv.scrollFrame:SetVerticalScroll(scrollTargetY)
    end
end

function B.FocusChain(chainID, stepIdx)
    sv.selectedID = chainID
    sv.focusStep = stepIdx
    B.RefreshSecrets()
end

function B.SetSecretsShown(shown)
    if sv.frame then
        sv.frame:SetShown(shown)
        if shown then
            B.RefreshSecrets()
        end
    end
end

function B.ApplySecretsTheme()
    if sv.chainList then sv.chainList:ApplyTheme() end
    local theme = sfui.theme
    if sv.rightCard and theme and theme.ApplyCardStyle then
        theme.ApplyCardStyle(sv.rightCard, 1)
    end
    if theme and theme.ApplyScrollBarStyle and sv.scrollFrame and sv.scrollFrame.ScrollBar then
        theme.ApplyScrollBarStyle(sv.scrollFrame.ScrollBar)
    end
    for _, row in ipairs(sv.rows) do
        if row.wpBtn and theme and theme.ApplyButtonStyle then
            theme.ApplyButtonStyle(row.wpBtn, false)
        end
    end
end
