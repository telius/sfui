local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}
sfui.rares = sfui.rares or {}
sfui.rares.radar = sfui.rares.radar or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/rares/rares_radar.lua
--  Live Rare Spotter, Combat-Safe Alert Toast & Auto-Mark Integration
-- ══════════════════════════════════════════════════════════════════════════════

if not sfui.isCamelot then return end

local R = sfui.rares
local RAD = R.radar
local _G = _G
local next, pairs, type = _G.next, _G.pairs, _G.type
local tonumber, tostring = _G.tonumber, _G.tostring
local math_floor = math.floor
local string_format = string.format

local issecretvalue = (sfui.safety and sfui.safety.issecretvalue) or _G.issecretvalue or function() return false end

RAD.alertCount = 0

local unitAlertThrottle = {}
local pendingToast = nil
local toastFrame = nil
local toastToken = 0

local function hide_toast_now()
    if toastFrame and toastFrame:IsShown() then
        toastFrame:Hide()
    end
end

local function schedule_toast_hide()
    if _G.InCombatLockdown and _G.InCombatLockdown() then
        if sfui.safety and sfui.safety.DeferOutOfCombat then
            sfui.safety.DeferOutOfCombat("sfui_rares_alert_hide", sfui.safety.OOC_P0, hide_toast_now)
        end
    else
        hide_toast_now()
    end
end

local function save_toast_pos(point, _, relPoint, x, y)
    local p = {
        point         = point or "TOP",
        relativePoint = relPoint or point or "TOP",
        x             = math_floor((x or 0) + 0.5),
        y             = math_floor((y or -180) + 0.5),
    }
    R.Set("alertPos", p)
    if toastFrame then
        toastFrame:ClearAllPoints()
        toastFrame:SetPoint(p.point, _G.UIParent, p.relativePoint, p.x, p.y)
    end
end

local function reset_toast_pos()
    R.Set("alertPos", false)
    if toastFrame then
        toastFrame:ClearAllPoints()
        toastFrame:SetPoint("TOP", _G.UIParent, "TOP", 0, -180)
    end
end

local function ensure_toast_frame()
    if toastFrame then return toastFrame end
    local theme = sfui.theme
    local widgets = sfui.widgets

    local f = _G.CreateFrame("Frame", "sfui_rares_alert", _G.UIParent, "BackdropTemplate")
    f:SetSize(300, 64)
    f:SetFrameStrata("HIGH")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)

    local pos = R.Get("alertPos")
    if type(pos) == "table" and pos.point then
        f:SetPoint(pos.point, _G.UIParent, pos.relativePoint or pos.point, pos.x or 0, pos.y or -180)
    else
        f:SetPoint("TOP", _G.UIParent, "TOP", 0, -180)
    end

    if (not theme or not theme.RegisterWindow) and sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(f, { 0.06, 0.06, 0.09, 0.94 }, { 0.85, 0.70, 0.20, 0.9 })
    end

    local content = _G.CreateFrame("Frame", nil, f)
    content:SetAllPoints(f)
    content:SetFrameLevel((f:GetFrameLevel() or 1) + 5)
    f.content = content

    local iconBtn = _G.CreateFrame("Frame", nil, content, "BackdropTemplate")
    iconBtn:SetSize(34, 34)
    iconBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 10, -10)
    if sfui.common and sfui.common.apply_flat_backdrop then
        sfui.common.apply_flat_backdrop(iconBtn, { 0, 0, 0, 1 }, { 0.3, 0.3, 0.35, 1 })
    end
    local iconTex = iconBtn:CreateTexture(nil, "ARTWORK")
    iconTex:SetPoint("TOPLEFT", 1, -1)
    iconTex:SetPoint("BOTTOMRIGHT", -1, 1)
    if widgets and widgets.set_square_icon_coords then
        widgets.set_square_icon_coords(iconTex)
    end
    f.iconBtn = iconBtn
    f.iconTex = iconTex

    local nameText = content:CreateFontString(nil, "OVERLAY", "SfuiFontNormal")
    nameText:SetPoint("TOPLEFT", iconBtn, "TOPRIGHT", 8, -1)
    nameText:SetPoint("RIGHT", content, "RIGHT", -28, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)
    f.nameText = nameText

    local subText = content:CreateFontString(nil, "OVERLAY", "SfuiFontNormalSmall")
    subText:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -3)
    subText:SetPoint("RIGHT", content, "RIGHT", -28, 0)
    subText:SetJustifyH("LEFT")
    subText:SetWordWrap(false)
    f.subText = subText

    local closeBtn = widgets and widgets.create_close_button and widgets.create_close_button(content, function()
        schedule_toast_hide()
    end, 18)
    if closeBtn then
        closeBtn:SetPoint("TOPRIGHT", content, "TOPRIGHT", -5, -5)
        f.closeBtn = closeBtn
    end

    if widgets and widgets.create_target_mark_button then
        local markBtn = widgets.create_target_mark_button(content, 108, 18)
        markBtn:ClearAllPoints()
        markBtn:SetPoint("BOTTOMLEFT", content, "BOTTOMLEFT", 52, 6)
        f.markBtn = markBtn
    end

    local detailsBtn = widgets and widgets.create_flat_button and widgets.create_flat_button(content, "details", 66, 18)
    if detailsBtn then
        detailsBtn:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -10, 6)
        detailsBtn:SetScript("OnClick", function()
            if f._info and R.browser and R.browser.OpenTo then
                R.browser.OpenTo("rare", f._info.id, f._info.mapID)
            end
        end)
        f.detailsBtn = detailsBtn
    end

    if sfui.movers and sfui.movers.Register then
        sfui.movers.Register(f, {
            key            = "rares_alert",
            label          = "rare alert",
            preferredPoint = "TOP",
            getPoint       = function()
                local p = R.Get("alertPos")
                if type(p) == "table" and p.point then
                    return p.point, _G.UIParent, p.relativePoint or p.point, p.x or 0, p.y or -180
                end
                return "TOP", _G.UIParent, "TOP", 0, -180
            end,
            setPoint       = save_toast_pos,
            resetPosition  = reset_toast_pos,
        })
    end

    if theme and theme.RegisterWindow then
        theme.RegisterWindow(f, function()
            if f.closeBtn and theme.ApplyCloseButtonStyle then theme.ApplyCloseButtonStyle(f.closeBtn) end
            if f.detailsBtn and theme.ApplyButtonStyle then theme.ApplyButtonStyle(f.detailsBtn, false) end
        end)
    elseif theme and theme.ApplyWindowStyle then
        theme.ApplyWindowStyle(f)
        if theme.ElevateWindowContents then
            theme.ElevateWindowContents(f)
        end
    end

    f:Hide()
    toastFrame = f
    return f
end

local function show_pending_toast()
    if not pendingToast then return end
    if _G.InCombatLockdown and _G.InCombatLockdown() then return end

    local now = _G.GetTime and _G.GetTime() or 0
    if (now - (pendingToast.seenAt or 0)) > 60 then
        pendingToast = nil
        return
    end

    local info = pendingToast.info
    pendingToast = nil

    local f = ensure_toast_frame()
    f._info = info

    local icon = "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"
    if info.isElite then
        icon = "Interface\\Icons\\INV_Misc_Bone_ElfSkull_01"
    end
    if info.notableItemID and sfui.items and sfui.items.get_item_instant_info then
        local _, _, _, _, tex = sfui.items.get_item_instant_info(info.notableItemID)
        if tex then icon = tex end
    end
    f.iconTex:SetTexture(icon)

    local r, g, b = R.GetDifficultyColor(info.level)
    f.nameText:SetText(info.name or "rare")
    f.nameText:SetTextColor(r, g, b, 1)

    local clsText = info.isElite and "rare elite" or "rare"
    local sub = string_format("lvl %d %s", tonumber(info.level) or 1, clsText)
    if info.tag and info.tag ~= "" then
        sub = sub .. "  ·  " .. info.tag
    end
    f.subText:SetText(sub)
    f.subText:SetTextColor(0.75, 0.75, 0.80, 1)

    if f.markBtn and sfui.widgets and sfui.widgets.configure_target_mark_button then
        sfui.widgets.configure_target_mark_button(f.markBtn, info.name)
        f.markBtn:Show()
    end

    f:Show()

    toastToken = toastToken + 1
    local myToken = toastToken
    if _G.C_Timer and _G.C_Timer.After then
        _G.C_Timer.After(20, function()
            if toastToken == myToken then
                schedule_toast_hide()
            end
        end)
    end
end

local function get_item_link_safe(itemID)
    if not itemID or not (sfui.items and sfui.items.get_item_info) then return nil end
    local _, link = sfui.items.get_item_info(itemID)
    return link
end

local function alert_rare(info)
    RAD.alertCount = (RAD.alertCount or 0) + 1

    if R.Get("alertChat") ~= false and sfui.common and sfui.common.print then
        local lvlPart = string_format("lvl %d%s", tonumber(info.level) or 1, info.isElite and " elite" or "")
        local msg = string_format("rare nearby: %s (%s)", info.name, lvlPart)
        if info.notableItemID then
            local link = get_item_link_safe(info.notableItemID)
            if link then
                msg = msg .. " · " .. link
            end
        end
        sfui.common.print(msg)
    end

    if R.Get("alertSound") ~= false and _G.PlaySound then
        local kit = (_G.SOUNDKIT and _G.SOUNDKIT.RAID_WARNING) or 8959
        _G.PlaySound(kit, "Master")
    end

    if R.Get("alertToast") ~= false then
        pendingToast = {
            info   = info,
            seenAt = _G.GetTime and _G.GetTime() or 0,
        }
        if _G.InCombatLockdown and _G.InCombatLockdown() then
            if sfui.safety and sfui.safety.DeferOutOfCombat then
                sfui.safety.DeferOutOfCombat("sfui_rares_alert", sfui.safety.OOC_P1, show_pending_toast)
            end
        else
            show_pending_toast()
        end
    end
end

local function check_unit(unit)
    if not unit or not (_G.UnitExists and _G.UnitExists(unit)) then return end
    if _G.IsInInstance and _G.IsInInstance() then return end

    local cls = _G.UnitClassification and _G.UnitClassification(unit)
    if not cls or issecretvalue(cls) or (cls ~= "rare" and cls ~= "rareelite") then
        return
    end

    local npcID = R.GetUnitNpcID(unit)
    if not npcID then return end

    if R.recorder and R.recorder.OnRareUnit then
        R.recorder.OnRareUnit(npcID, unit, cls)
    end

    if _G.UnitIsDeadOrGhost then
        local dead = _G.UnitIsDeadOrGhost(unit)
        if issecretvalue(dead) or dead then return end
    elseif _G.UnitIsDead then
        local dead = _G.UnitIsDead(unit)
        if issecretvalue(dead) or dead then return end
    end

    local mode = R.Get("alertMode") or "all"
    if mode == "off" then return end

    local entry = R.GetRare(npcID)
    local eval = entry and R.loot and R.loot.Evaluate and R.loot.Evaluate(entry) or nil

    if mode == "notable" then
        local worthy = (not entry)
            or entry.isNotable
            or entry.isNew
            or (eval and (eval.hasUpgrade or eval.hasWishlist))
        if not worthy then return end
    end

    local now = _G.GetTime and _G.GetTime() or 0
    local prev = unitAlertThrottle[npcID]
    if prev and (now - prev) < 300 then return end
    unitAlertThrottle[npcID] = now

    local uName = _G.UnitName and _G.UnitName(unit)
    if not uName or issecretvalue(uName) or type(uName) ~= "string" or uName == "" then
        uName = (entry and entry.name) or ("rare " .. tostring(npcID))
    end

    local uLv = _G.UnitLevel and _G.UnitLevel(unit)
    if not uLv or issecretvalue(uLv) or type(uLv) ~= "number" or uLv < 1 then
        uLv = (entry and entry.maxLevel) or 1
    end

    local tag = ""
    if eval and eval.hasWishlist then
        tag = "|cffcc44ffwishlist|r"
    elseif eval and eval.hasUpgrade then
        tag = "|cff33ff88upgrade|r"
    elseif entry and entry.isNotable then
        tag = "|cffffd100notable|r"
    elseif entry and entry.isNew then
        tag = "|cff66ccffforever|r"
    elseif not entry then
        tag = "|cff88ccffunmapped|r"
    end

    local firstMap = entry and entry.spawns and next(entry.spawns) or nil

    alert_rare({
        id            = npcID,
        name          = uName:lower(),
        level         = uLv,
        isElite       = (cls == "rareelite"),
        notableItemID = eval and eval.notableItemID,
        tag           = tag,
        mapID         = firstMap or R.GetPlayerZoneMapID(),
    })
end

local function on_nameplate_added(_, unit)
    check_unit(unit)
end

local function on_target_changed()
    check_unit("target")
end

local function on_mouseover_unit()
    check_unit("mouseover")
end

function RAD.ShowTest()
    local entry = R.GetRare(5823)
    local eval = entry and R.loot and R.loot.Evaluate and R.loot.Evaluate(entry) or nil
    alert_rare({
        id            = 5823,
        name          = (entry and entry.name) or "death flayer",
        level         = (entry and entry.maxLevel) or 11,
        isElite       = (entry and entry.isElite) or false,
        notableItemID = (eval and eval.notableItemID) or 284320,
        tag           = "|cffffd100notable|r",
        mapID         = 1411,
    })
end

function RAD.Enable(mod)
    if not mod or RAD._enabled then return end
    RAD._enabled = true
    if R.recorder and R.recorder.Enable then
        R.recorder.Enable(mod)
    end
    mod:RegisterEvent("NAME_PLATE_UNIT_ADDED", on_nameplate_added)
    mod:RegisterEvent("PLAYER_TARGET_CHANGED", on_target_changed)
    mod:RegisterEvent("UPDATE_MOUSEOVER_UNIT", on_mouseover_unit)
end
