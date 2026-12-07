local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.rares = sfui.rares or {}
sfui.rares.browser = sfui.rares.browser or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/rares/rares_tab.lua
--  Adventure Guide "rares" External Tab Orchestrator
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local R                   = sfui.rares
local B                   = R.browser
local _G                  = _G
local ipairs, next, pairs = _G.ipairs, _G.next, _G.pairs
local tostring, tonumber  = _G.tostring, _G.tonumber
local string_format       = string.format

local ui                  = {
    panel         = nil,
    toolbar       = nil,
    body          = nil,
    subTabBtns    = {},
    searchBox     = nil,
    filterToggles = {},
    statusText    = nil,
    zoneList      = nil,
    entryList     = nil,
    detail        = nil,
    secrets       = nil,
    eventsActive  = false,
}

local subTab              = nil
local selectedZone        = nil
local selectedEntry       = nil
local searchQuery         = ""

local function on_panel_event(_, arg1)
    if not B.IsVisible() then return end
    if arg1 ~= nil and sfui.safety and sfui.safety.issecretvalue and sfui.safety.issecretvalue(arg1) then
        return
    end
    B.Refresh()
end

local function register_panel_events()
    if ui.eventsActive or not sfui.events then return end
    ui.eventsActive = true
    if sfui.events.RegisterDebouncedEvent then
        sfui.events.RegisterDebouncedEvent("GET_ITEM_INFO_RECEIVED", 0.15, on_panel_event)
    end
end

local function unregister_panel_events()
    if not ui.eventsActive or not sfui.events or not sfui.events.UnregisterEvent then return end
    ui.eventsActive = false
    sfui.events.UnregisterEvent("GET_ITEM_INFO_RECEIVED", on_panel_event)
end

local function update_toolbar_styles()
    local theme = sfui.theme
    for key, btn in pairs(ui.subTabBtns) do
        local active = (subTab == key)
        if theme and theme.ApplyTabStyle then
            theme.ApplyTabStyle(btn, active)
        end
    end
    for _, tog in ipairs(ui.filterToggles) do
        if tog.UpdateState then tog:UpdateState() end
    end
end

local function find_first_valid_zone(zoneItems)
    for _, item in ipairs(zoneItems) do
        if not item.isHeader then
            return item.key
        end
    end
    return nil
end

local function refresh_impl()
    if not ui.panel then return end
    subTab = subTab or R.Get("lastSubTab") or "rares"
    update_toolbar_styles()

    local isSecrets = (subTab == "secrets")
    if ui.searchBox then ui.searchBox:SetShown(not isSecrets) end
    for _, tog in ipairs(ui.filterToggles) do
        tog:SetShown(not isSecrets)
    end

    if ui.zoneList then ui.zoneList.frame:SetShown(not isSecrets) end
    if ui.entryList then ui.entryList.frame:SetShown(not isSecrets) end
    if ui.detail and ui.detail.frame then ui.detail.frame:SetShown(not isSecrets) end
    if B.SetSecretsShown then B.SetSecretsShown(isSecrets) end

    if isSecrets then
        local done, total = R.secrets and R.secrets.GetSummary and R.secrets.GetSummary() or 0, 0
        if ui.statusText then
            ui.statusText:SetText(string_format("%d/%d chains", done, total))
        end
        return
    end

    local kind = (subTab == "treasures") and "treasure" or "rare"
    local zoneItems = B.BuildZoneItems(kind, searchQuery)

    if not selectedZone or not (sfui.rares_data and sfui.rares_data.ZONES and sfui.rares_data.ZONES[selectedZone]) then
        local playerZ = R.GetPlayerZoneMapID()
        local lastZ = R.Get("lastZone")
        if playerZ and sfui.rares_data and sfui.rares_data.ZONES and sfui.rares_data.ZONES[playerZ] then
            selectedZone = playerZ
        elseif lastZ and type(lastZ) == "number" and sfui.rares_data and sfui.rares_data.ZONES and sfui.rares_data.ZONES[lastZ] then
            selectedZone = lastZ
        else
            selectedZone = find_first_valid_zone(zoneItems)
        end
    end

    local zoneExistsInList = false
    for _, zi in ipairs(zoneItems) do
        if not zi.isHeader and zi.key == selectedZone then
            zoneExistsInList = true
            break
        end
    end
    if not zoneExistsInList then
        selectedZone = find_first_valid_zone(zoneItems) or selectedZone
    end

    ui.zoneList:SetSelected(selectedZone)
    ui.zoneList:SetItems(zoneItems)

    local entryItems = B.BuildEntryItems(selectedZone, kind, searchQuery)
    local foundEntry = false
    for _, ei in ipairs(entryItems) do
        if ei.key == selectedEntry then
            foundEntry = true
            break
        end
    end
    if not foundEntry then
        selectedEntry = entryItems[1] and entryItems[1].key or nil
    end

    ui.entryList:SetSelected(selectedEntry)
    ui.entryList:SetItems(entryItems)

    if B.ShowEntry then
        B.ShowEntry(kind, selectedEntry, selectedZone)
    end

    if ui.statusText then
        local info = sfui.rares_debug_info and sfui.rares_debug_info()
        local totalZ = info and info.zones or 0
        if kind == "rare" then
            local killedShown = 0
            for _, ei in ipairs(entryItems) do
                if ei.killed then killedShown = killedShown + 1 end
            end
            ui.statusText:SetText(string_format("%d rares · %d killed · %d zones", #entryItems, killedShown, totalZ))
        else
            ui.statusText:SetText(string_format("%d treasures shown · %d zones", #entryItems, totalZ))
        end
    end
end

local function make_sub_tab(parent, label, key, anchorRef, width)
    local theme = sfui.theme
    local btn = _G.CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width or 76, 24)
    if anchorRef then
        btn:SetPoint("LEFT", anchorRef, "RIGHT", 4, 0)
    else
        btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -1)
    end
    local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER")
    fs:SetText(label)
    btn.fs = fs
    if btn.SetFontString then btn:SetFontString(fs) end
    if theme and theme.ApplyTabStyle then theme.ApplyTabStyle(btn, false) end
    btn:SetScript("OnClick", function()
        subTab = key
        R.Set("lastSubTab", key)
        selectedEntry = nil
        B.Refresh()
    end)
    return btn
end

function B.MountPanel(parentContainer)
    if ui.panel then return end
    ui.panel = parentContainer
    subTab = R.Get("lastSubTab") or "rares"

    local theme = sfui.theme
    local widgets = sfui.widgets

    local toolbar = _G.CreateFrame("Frame", nil, parentContainer)
    toolbar:SetHeight(26)
    toolbar:SetPoint("TOPLEFT", parentContainer, "TOPLEFT", 0, 0)
    toolbar:SetPoint("TOPRIGHT", parentContainer, "TOPRIGHT", 0, 0)
    ui.toolbar = toolbar

    local raresBtn = make_sub_tab(toolbar, "rares", "rares", nil, 64)
    local treasBtn = make_sub_tab(toolbar, "treasures", "treasures", raresBtn, 78)
    local secBtn = make_sub_tab(toolbar, "secrets", "secrets", treasBtn, 68)
    ui.subTabBtns = { rares = raresBtn, treasures = treasBtn, secrets = secBtn }

    local sb = _G.CreateFrame("EditBox", nil, toolbar, "BackdropTemplate")
    sb:SetSize(170, 22)
    sb:SetPoint("LEFT", secBtn, "RIGHT", 10, 0)
    sb:SetAutoFocus(false)
    sb:SetFontObject("GameFontHighlightSmall")
    if theme and theme.ApplyInputStyle then theme.ApplyInputStyle(sb) end

    local ph = sb:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ph:SetPoint("LEFT", sb, "LEFT", 6, 0)
    ph:SetText("search...")
    sb:SetScript("OnTextChanged", function(self)
        local txt = self:GetText() or ""
        ph:SetShown(txt == "")
        searchQuery = txt
        B.Refresh()
    end)
    sb:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    ui.searchBox = sb

    local filterDefs = {
        { text = "notable", key = "filterNotable", tip = "show only entries with notable drops, upgrades, or wishlist items.", w = 56 },
        { text = "new",     key = "filterNew",     tip = "show only entries added in wow forever.",                            w = 42 },
        { text = "loot",    key = "filterLoot",    tip = "show only entries dropping an upgrade or wishlisted item.",          w = 42 },
        { text = "trivial", key = "filterTrivial", tip = "hide entries more than 10 levels below you (unless notable).",       w = 50 },
    }
    local prevToggle = sb
    for _, fdef in ipairs(filterDefs) do
        local key = fdef.key
        local tog = widgets.create_icon_toggle(toolbar, {
            width        = fdef.w,
            height       = 22,
            text         = fdef.text,
            getter       = function()
                return R.Get(key) == true
            end,
            setter       = function(v)
                R.Set(key, v)
                B.Refresh()
            end,
            tooltip      = fdef.text,
            tooltipLines = fdef.tip,
        })
        tog:SetPoint("LEFT", prevToggle, "RIGHT", 4, 0)
        ui.filterToggles[#ui.filterToggles + 1] = tog
        prevToggle = tog
    end

    local statusText = toolbar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statusText:SetPoint("RIGHT", toolbar, "RIGHT", -4, 0)
    statusText:SetJustifyH("RIGHT")
    ui.statusText = statusText

    local body = _G.CreateFrame("Frame", nil, parentContainer)
    body:SetPoint("TOPLEFT", parentContainer, "TOPLEFT", 0, -32)
    body:SetPoint("BOTTOMRIGHT", parentContainer, "BOTTOMRIGHT", 0, 0)
    ui.body = body

    ui.zoneList = B.CreateList(body, "sfui_rares_zones_scroll", 30, function(item)
        selectedZone = item.key
        selectedEntry = nil
        R.Set("lastZone", item.key)
        B.Refresh()
    end)
    ui.zoneList.frame:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    ui.zoneList.frame:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, 0)
    ui.zoneList.frame:SetWidth(185)

    ui.entryList = B.CreateList(body, "sfui_rares_entries_scroll", 34, function(item)
        selectedEntry = item.key
        ui.entryList:SetSelected(selectedEntry)
        local kind = (subTab == "treasures") and "treasure" or "rare"
        if B.ShowEntry then B.ShowEntry(kind, selectedEntry, selectedZone) end
    end)
    ui.entryList.frame:SetPoint("TOPLEFT", ui.zoneList.frame, "TOPRIGHT", 6, 0)
    ui.entryList.frame:SetPoint("BOTTOMLEFT", ui.zoneList.frame, "BOTTOMRIGHT", 6, 0)
    ui.entryList.frame:SetWidth(260)

    ui.detail = B.CreateDetail(body)
    ui.detail.frame:SetPoint("TOPLEFT", ui.entryList.frame, "TOPRIGHT", 6, 0)
    ui.detail.frame:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", 0, 0)

    ui.secrets = B.CreateSecretsView(body)

    parentContainer:HookScript("OnHide", function()
        unregister_panel_events()
    end)

    B.ApplyTheme()
end

function B.Refresh()
    if sfui.events and sfui.events.SafeCall then
        sfui.events.SafeCall(refresh_impl, "ui", "rares_browser_refresh", "rares_tab")
    else
        refresh_impl()
    end
end

function B.OnPanelShown()
    register_panel_events()
    if not selectedZone then
        local pz = R.GetPlayerZoneMapID()
        local lz = R.Get("lastZone")
        if pz and sfui.rares_data and sfui.rares_data.ZONES and sfui.rares_data.ZONES[pz] then
            selectedZone = pz
        elseif type(lz) == "number" then
            selectedZone = lz
        end
    end
    B.Refresh()
end

function B.ApplyTheme()
    local theme = sfui.theme
    if ui.searchBox and theme and theme.ApplyInputStyle then
        theme.ApplyInputStyle(ui.searchBox)
    end
    update_toolbar_styles()
    if ui.zoneList then ui.zoneList:ApplyTheme() end
    if ui.entryList then ui.entryList:ApplyTheme() end
    if B.ApplyDetailTheme then B.ApplyDetailTheme() end
    if B.ApplySecretsTheme then B.ApplySecretsTheme() end
end

function B.IsVisible()
    return (ui.panel and ui.panel:IsShown()) and true or false
end

function B.OpenTo(kind, id, mapID)
    if sfui.dungeonjournal and sfui.dungeonjournal.OpenTab then
        sfui.dungeonjournal.OpenTab("rares")
    end

    if kind == "secret" or kind == "secrets" then
        subTab = "secrets"
        R.Set("lastSubTab", "secrets")
        B.Refresh()
        if id and B.FocusChain then
            B.FocusChain(id, tonumber(mapID))
        end
        return
    end

    local resolvedKind = (kind == "treasure") and "treasures" or "rares"
    subTab = resolvedKind
    R.Set("lastSubTab", resolvedKind)

    -- Resolve target map if omitted
    local targetMap = mapID
    if not targetMap and id and resolvedKind == "rares" then
        local entry = R.GetRare(id)
        if entry and entry.spawns then
            targetMap = next(entry.spawns)
        end
        if not targetMap and sfui.rares_data and sfui.rares_data.BY_MAP then
            for mid, rec in pairs(sfui.rares_data.BY_MAP) do
                if rec.r then
                    for _, rid in ipairs(rec.r) do
                        if rid == id then
                            targetMap = mid; break
                        end
                    end
                end
                if targetMap then break end
            end
        end
    end

    if targetMap then
        selectedZone = targetMap
        R.Set("lastZone", targetMap)
    end
    if id then
        selectedEntry = id
        -- Ensure trivial filter doesn't hide an explicitly linked/targeted entry
        if R.Get("filterTrivial") ~= false and R.IsTrivial then
            local e = (resolvedKind == "treasures") and R.GetTreasure(id) or R.GetRare(id)
            if e and e.maxLevel and R.IsTrivial(e.maxLevel) then
                R.Set("filterTrivial", false)
            end
        end
    end

    B.Refresh()
    if id and B.ShowEntry then
        B.ShowEntry((resolvedKind == "treasures") and "treasure" or "rare", id, selectedZone)
    end
end
