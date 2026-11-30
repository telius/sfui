sfui = sfui or {}
sfui.trackedbuffs = sfui.trackedbuffs or {}

-- retail & camelot (forever) blizzard cdm buff socket module
local isSupportedClient = (sfui.isRetail or sfui.isCamelot) == true
if not isSupportedClient then return end

local cfg = sfui.config
local common = sfui.common
local CreateFrame = CreateFrame
local UIParent = UIParent
local InCombatLockdown = InCombatLockdown
local hooksecurefunc = hooksecurefunc
local wipe = table.wipe or wipe
local ipairs = ipairs
local tonumber = tonumber
local type = type
local select = select
local tostring = tostring
local table_sort = table.sort
local table_insert = table.insert
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local bit_band = bit and bit.band
local UnitHasVehicleUI = UnitHasVehicleUI
local UnitInVehicle = UnitInVehicle
local C_CooldownViewer = C_CooldownViewer
local C_Item = C_Item
local C_Timer = C_Timer
local C_CVar = C_CVar
local Enum = Enum
local EventRegistry = EventRegistry
local issecretvalue = sfui.common.issecretvalue

-- static reuse & state (zero-polling memory & cpu design; weak-keyed side tables keep blizzFrame untainted)
local activeFrames = {}
local slots = {}
local previewSlots = {}
local _liveActive = {}
local _liveIndex = {}
local _liveIcon = {}
local _liveFrames = {}
local _knownLiveIcon = {}
local _seen = {}
local _hookedItems = setmetatable({}, { __mode = "k" })
local _skinnedItems = setmetatable({}, { __mode = "k" })
local _anchoredSlot = setmetatable({}, { __mode = "k" })

local isPreviewMode = false
local previewActive = false
local socketContainer = nil
local mover = nil
local isHooked = false
local isRegistryHooked = false
local pendingTabRefresh = false
local pendingLayoutPreview = false
local _buffsDirty = false
local _pendingBuffsSync = false
local _iconAssetEpoch = 0
local ResolveBuffDisplay

local FALLBACK_SPELL_CATEGORIES = {
    [4] = {
        icon = "Interface/ICONS/INV_POTION_114",
        name = "combat potion",
    },
    [30] = {
        icon = "Interface/ICONS/INV_POTION_54",
        name = "health potion",
    },
    [1711] = {
        icon = "Interface/ICONS/Warlock_ Healthstone",
        name = "healthstone",
        itemID = 5512,
    },
    [2566] = {
        icon = "Interface/ICONS/Warlock_ Bloodstone",
        name = "demonic healthstone",
        itemID = 224464,
    },
}

local IsSecret = sfui.safety.issecretvalue
local IsPlainNumber = sfui.safety.IsPlainNumber
local IsPlainPositiveNumber = sfui.safety.IsPlainPositiveNumber

local function IsPlainNonEmptyString(v)
    if issecretvalue and issecretvalue(v) then return false end
    return type(v) == "string" and v ~= ""
end

local function IsPlainTable(v)
    if issecretvalue and issecretvalue(v) then return false end
    return type(v) == "table"
end

local function IsPlainValidTexture(tex)
    if issecretvalue and issecretvalue(tex) then return false end
    if tex == nil then return false end
    local t = type(tex)
    if t == "number" then
        return tex > 0
    elseif t == "string" then
        return tex ~= "" and tex ~= "0" and tex ~= "FileData ID 0" and tex:lower() ~= "filedata id 0"
    end
    return false
end

local function InspectLiveIconTexture(iconRegion)
    if not iconRegion or IsSecret(iconRegion) then return false, false, nil end
    local tex = iconRegion.GetTexture and iconRegion:GetTexture()
    if IsSecret(tex) then
        return false, true, nil
    end
    if IsPlainValidTexture(tex) then
        return true, false, tex
    end

    local fid = iconRegion.GetTextureFileID and iconRegion:GetTextureFileID()
    if IsSecret(fid) then
        return false, true, nil
    end
    if IsPlainPositiveNumber(fid) then
        return true, false, fid
    end

    local atlas = iconRegion.GetAtlas and iconRegion:GetAtlas()
    if IsSecret(atlas) then
        return false, true, nil
    end
    if IsPlainNonEmptyString(atlas) then
        return true, false, nil
    end

    return false, false, nil
end

local PANDEMIC_GLOW_OPTS = {
    glowType = "pixel",
    glowColor = { 1, 0.85, 0.2, 1 },
    glowLines = 8,
    glowThickness = 2,
}

local DEFAULT_PREVIEW_ICONS = {
    136080, -- fireball / flame shock
    136096, -- frostbolt
    136116, -- pyroblast
    136075, -- combustion
}

local ALL_CDM_CATEGORIES = { 0, 1, 2, 3, 4, 5, 6, 7, 8 }

local CreateSocketContainer -- forward declaration
local SyncWithBlizzard      -- forward declaration
local RenderPreview         -- forward declaration
local HookItemFrame         -- forward declaration

local function GetBlizzBuffViewer()
    return _G.BuffIconCooldownViewer
end

local function GetCooldownInfoSafe(id)
    if not IsPlainPositiveNumber(id) then return nil end
    local entryMod = sfui.tracking and sfui.tracking.entry
    if entryMod and entryMod.SafeGetCooldownInfo then
        return entryMod.SafeGetCooldownInfo(id)
    end
    if C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCooldownInfo then
        return C_CooldownViewer.GetCooldownViewerCooldownInfo(id)
    end
    return nil
end

local function IsMoverActive()
    return (mover and mover:IsShown()) == true or (sfui.movers and sfui.movers.isUnlocked) == true
end

local function ScheduleBuffsTabRefresh(layoutChanged)
    if layoutChanged then
        pendingLayoutPreview = true
    end
    if pendingTabRefresh then return end
    pendingTabRefresh = true

    local function runRefresh()
        pendingTabRefresh = false
        local doPreview = pendingLayoutPreview
        pendingLayoutPreview = false

        if doPreview and (isPreviewMode or IsMoverActive()) and #activeFrames == 0 then
            RenderPreview()
        end

        local to = sfui.trackedoptions
        local content = to and to.buffsContent
        if not content then return end

        local isTabOpen = to.frame and to.frame:IsShown() and to.frame.selectedTabId == 4
        if isTabOpen and content._generated and to.RefreshBuffsList then
            to.RefreshBuffsList(content)
        else
            content._listDirty = true
        end
    end

    if C_Timer and C_Timer.After then
        C_Timer.After(0, runRefresh)
    else
        runRefresh()
    end
end

local SyncBuffsTicker
local _buffsTickerActive = false

local function FlushBuffsSync()
    _pendingBuffsSync = false
    _buffsDirty = false
    SyncWithBlizzard()
end

local function RequestBuffsSync(layoutChanged)
    _buffsDirty = true
    ScheduleBuffsTabRefresh(layoutChanged == true)
    if _pendingBuffsSync then return end
    if C_Timer and C_Timer.After then
        _pendingBuffsSync = true
        C_Timer.After(0, FlushBuffsSync)
    else
        FlushBuffsSync()
    end
end

-- static comparator for active cooldown frame ordering
local function CompareActiveFrames(a, b)
    local rawLa = a.layoutIndex
    local rawLb = b.layoutIndex
    local la = IsPlainNumber(rawLa) and rawLa or 999
    local lb = IsPlainNumber(rawLb) and rawLb or 999
    if la ~= lb then
        return la < lb
    end
    local rawCa = a.cooldownID
    local rawCb = b.cooldownID
    local ca = IsPlainNumber(rawCa) and rawCa or 0
    local cb = IsPlainNumber(rawCb) and rawCb or 0
    return ca < cb
end

-- check if blizzard buff item is in pandemic refresh window
local function IsBlizzardItemInPandemic(blizzFrame)
    if not blizzFrame or IsSecret(blizzFrame) then return false end
    local icon = blizzFrame.PandemicIcon
    if not icon or IsSecret(icon) or not icon.IsShown then return false end
    local shown = icon:IsShown()
    if IsSecret(shown) then return false end
    return shown == true
end

local function IsBlizzShownPlain(frame)
    if not frame or IsSecret(frame) or not frame.IsShown then return false end
    local shown = frame:IsShown()
    if IsSecret(shown) then return false end
    return shown == true
end

-- determine if item is currently active without inspecting secret cooldown values
local function IsItemActive(blizzFrame)
    if not blizzFrame or IsSecret(blizzFrame) then return false end
    if not IsPlainPositiveNumber(blizzFrame.cooldownID) then return false end

    local active = blizzFrame.isActive
    if IsSecret(active) then
        return IsBlizzShownPlain(blizzFrame)
    end
    if active ~= nil then
        return active == true
    end
    if blizzFrame.IsActive then
        local val = blizzFrame:IsActive()
        if IsSecret(val) then
            return IsBlizzShownPlain(blizzFrame)
        end
        return val == true
    end
    return IsBlizzShownPlain(blizzFrame)
end

local function DisarmBlizzardItemMouse(blizzFrame)
    if not blizzFrame then return end
    if blizzFrame.SetMouseMotionEnabled then
        blizzFrame:SetMouseMotionEnabled(false)
    end
    if blizzFrame.SetMouseClickEnabled then
        blizzFrame:SetMouseClickEnabled(false)
    end
    if blizzFrame.EnableMouse then
        blizzFrame:EnableMouse(false)
    end
end

local function DetachFrameToViewer(blizzFrame, viewer, targetParent)
    local curParent = blizzFrame:GetParent()
    if _anchoredSlot[blizzFrame] ~= nil
        or (not IsSecret(curParent) and curParent ~= targetParent and curParent ~= viewer) then
        blizzFrame:SetParent(targetParent)
    end
    _anchoredSlot[blizzFrame] = nil
end

-- return any previously socketed frame back to blizzard's hidden viewer when inactive
local function ReturnInactiveFramesToViewer(viewer, returnAll)
    if not viewer or not viewer.itemFramePool then return end
    local targetParent = (viewer.GetItemContainerFrame and viewer:GetItemContainerFrame()) or viewer
    for blizzFrame in viewer.itemFramePool:EnumerateActive() do
        HookItemFrame(blizzFrame)
        if returnAll or not IsItemActive(blizzFrame) then
            DetachFrameToViewer(blizzFrame, viewer, targetParent)
        end
    end
end

local function StripIconMasks(iconRegion)
    if not iconRegion or IsSecret(iconRegion) or not iconRegion.GetNumMaskTextures or not iconRegion.RemoveMaskTexture then
        return
    end
    local count = iconRegion:GetNumMaskTextures()
    if not IsPlainPositiveNumber(count) then return end
    for idx = count, 1, -1 do
        local mask = iconRegion.GetMaskTexture and iconRegion:GetMaskTexture(idx)
        if mask and not IsSecret(mask) then
            iconRegion:RemoveMaskTexture(mask)
            if mask.Hide then
                mask:Hide()
            end
        end
    end
end

local function SkinRegion(blizzFrame, region)
    if not region or IsSecret(region) then return end
    local mainIcon = blizzFrame.Icon
    if region:IsObjectType("MaskTexture") then
        if mainIcon and not IsSecret(mainIcon) and mainIcon.RemoveMaskTexture then
            mainIcon:RemoveMaskTexture(region)
        end
        region:Hide()
    elseif region:IsObjectType("Texture") and (IsSecret(mainIcon) or region ~= mainIcon) then
        region:SetAlpha(0)
    end
end

local function SkinRegionsVararg(blizzFrame, ...)
    local n = select("#", ...)
    for i = 1, n do
        SkinRegion(blizzFrame, select(i, ...))
    end
end

local function StyleStackFontString(fs)
    if not fs then return end
    if common and common.style_text then
        common.style_text(fs, "NumberFontNormal", 13, "OUTLINE")
    elseif _G.NumberFontNormal then
        local font = _G.NumberFontNormal:GetFont()
        if font then
            fs:SetFont(font, 13, "OUTLINE")
        else
            fs:SetFontObject(_G.NumberFontNormal)
        end
    else
        fs:SetFont("Fonts\\ARIALN.TTF", 13, "OUTLINE")
    end
    fs:SetTextColor(1, 1, 1, 1)
    fs:SetJustifyH("RIGHT")
end

-- skin blizzard item into sfui square style with 1px border & tabular font (zero keys written onto blizzFrame)
local function SkinBlizzardItem(blizzFrame)
    if not blizzFrame then return end
    DisarmBlizzardItemMouse(blizzFrame)
    if _skinnedItems[blizzFrame] then return end
    _skinnedItems[blizzFrame] = true

    -- strip circular masks and extraneous blizzard overlay textures without table allocation
    SkinRegionsVararg(blizzFrame, blizzFrame:GetRegions())

    -- apply sfui square texcoords and remove any attached circular masks
    if blizzFrame.Icon then
        StripIconMasks(blizzFrame.Icon)
        sfui.common.set_square_icon_coords(blizzFrame.Icon)
        blizzFrame.Icon:ClearAllPoints()
        blizzFrame.Icon:SetAllPoints(blizzFrame)
    end

    -- setup blizzard cooldown widget
    if blizzFrame.Cooldown then
        blizzFrame.Cooldown:ClearAllPoints()
        blizzFrame.Cooldown:SetAllPoints(blizzFrame)
        blizzFrame.Cooldown:SetDrawEdge(true)
    end

    -- style stack count fontstring with tabular digits
    local appText = blizzFrame.Applications and blizzFrame.Applications.Applications
    if appText then
        appText:ClearAllPoints()
        appText:SetPoint("BOTTOMRIGHT", blizzFrame, "BOTTOMRIGHT", -2, 2)
        StyleStackFontString(appText)
    end

    -- hide debuff border
    if blizzFrame.DebuffBorder then
        if blizzFrame.DebuffBorder.SetAlpha then
            blizzFrame.DebuffBorder:SetAlpha(0)
        end
        blizzFrame.DebuffBorder:Hide()
    end
end

-- acquire or create a slot with sfui 1px black border
local function GetOrCreateSlot(index)
    local slot = slots[index]
    if slot then return slot end

    local name = "SfuiTrackedBuffSlot_" .. index
    slot = CreateFrame("Frame", name, socketContainer)
    slot:SetSize(42, 42)
    slot:EnableMouse(false)
    slot:Hide()

    -- 1px solid black border backdrop
    local bg = slot:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(slot)
    bg:SetColorTexture(0, 0, 0, 1)
    slot.bg = bg

    -- fallback icon on our own slot frame (never touches blizzFrame -> zero taint)
    local fallbackIcon = slot:CreateTexture(nil, "ARTWORK")
    fallbackIcon:SetPoint("TOPLEFT", slot, "TOPLEFT", 1, -1)
    fallbackIcon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
    sfui.common.set_square_icon_coords(fallbackIcon)
    fallbackIcon:Hide()
    slot.fallbackIcon = fallbackIcon

    slots[index] = slot
    return slot
end

-- acquire or create a preview dummy slot with sfui 1px black border
local function GetOrCreatePreviewSlot(index)
    local slot = previewSlots[index]
    if slot then return slot end

    local name = "SfuiTrackedBuffPreviewSlot_" .. index
    slot = CreateFrame("Frame", name, socketContainer)
    slot:SetSize(42, 42)
    slot:EnableMouse(false)
    slot:Hide()

    -- 1px solid black border backdrop
    local bg = slot:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(slot)
    bg:SetColorTexture(0, 0, 0, 1)
    slot.bg = bg

    -- icon texture with 1px inset
    local icon = slot:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", slot, "TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
    sfui.common.set_square_icon_coords(icon)
    slot.icon = icon

    -- preview cooldown frame (created before appFrame so stack count renders above swipe/countdown)
    local cd = CreateFrame("Cooldown", nil, slot, "CooldownFrameTemplate")
    cd:ClearAllPoints()
    cd:SetPoint("TOPLEFT", slot, "TOPLEFT", 1, -1)
    cd:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
    cd:SetDrawEdge(true)
    slot.cooldown = cd

    -- applications / stack count in an elevated child frame above cooldown
    local appFrame = CreateFrame("Frame", nil, slot)
    appFrame:SetAllPoints(slot)
    appFrame:SetFrameLevel(cd:GetFrameLevel() + 5)
    local appText = appFrame:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    appText:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
    StyleStackFontString(appText)
    slot.appFrame = appFrame
    slot.appText = appText

    previewSlots[index] = slot
    return slot
end

-- update container and mover screen position
local function UpdatePosition()
    if not socketContainer then CreateSocketContainer() end
    if not socketContainer then return end
    local db = SfuiDB and SfuiDB.trackedBuffs
    local bCfg = cfg and cfg.trackedBuffs

    -- heal previous default if unchanged
    if db and db.anchor and db.anchor.x == 0 and (db.anchor.y == -220 or db.anchor.y == -110) and not db.anchor.isCustom then
        db.anchor.isCustom = false
    end
    if db and db.size == 36 then
        db.size = 42
    end

    local isCustom = false
    if db and db.anchor then
        if db.anchor.isCustom == true then
            isCustom = true
        elseif db.anchor.isCustom == nil then
            if db.anchor.x ~= 0 or (db.anchor.y ~= -220 and db.anchor.y ~= -110) then
                isCustom = true
            end
        end
    end

    if not isCustom then
        local topAnchor = sfui.trackedbars and sfui.trackedbars.GetTopAnchor and sfui.trackedbars.GetTopAnchor()
        if not topAnchor and sfui.trackedbars and sfui.trackedbars.UpdateTopAnchor then
            topAnchor = sfui.trackedbars.UpdateTopAnchor()
        end
        topAnchor = topAnchor or _G["SfuiTrackedBarsTopAnchor"] or _G["sfui_bar0_Backdrop"] or UIParent

        socketContainer:ClearAllPoints()
        socketContainer:SetPoint("BOTTOM", topAnchor, "TOP", 0, 4)

        if mover then
            mover:ClearAllPoints()
            mover:SetPoint("BOTTOM", topAnchor, "TOP", 0, 4)
        end
    else
        local defPoint = (bCfg and bCfg.anchor and bCfg.anchor.point) or "CENTER"
        local point = (db and db.anchor and db.anchor.point) or defPoint
        local x = (db and db.anchor and db.anchor.x) or 0
        local y = (db and db.anchor and db.anchor.y) or 0

        socketContainer:ClearAllPoints()
        socketContainer:SetPoint(point, UIParent, point, x, y)

        if mover then
            mover:ClearAllPoints()
            mover:SetPoint(point, UIParent, point, x, y)
        end
    end
end
sfui.trackedbuffs.UpdatePosition = UpdatePosition

-- render preview dummy buffs for live slider adjustment and mover repositioning
RenderPreview = function()
    if not socketContainer then CreateSocketContainer() end
    if not socketContainer then return end

    local bCfg = cfg and cfg.trackedBuffs
    local db = SfuiDB and SfuiDB.trackedBuffs or bCfg or {}
    local size = db.size or (cfg and cfg.trackedBuffs and cfg.trackedBuffs.size) or 42
    local spacing = db.spacing or 4

    local tracked = sfui.trackedbuffs.GetTrackedBuffs and sfui.trackedbuffs.GetTrackedBuffs()
    local numPreview = (tracked and #tracked > 0) and math_max(3, math_min(#tracked, 5)) or 3

    local totalWidth = numPreview * size + (numPreview - 1) * spacing
    socketContainer:SetSize(totalWidth, size)
    socketContainer._lastWidth = totalWidth
    socketContainer._lastHeight = size
    socketContainer:Show()

    if mover then
        local moverW = math_max(totalWidth, 120)
        mover:SetSize(moverW, size)
        mover._lastWidth = moverW
        mover._lastHeight = size
    end

    local startX = -totalWidth / 2 + size / 2

    for i = 1, numPreview do
        local slot = GetOrCreatePreviewSlot(i)
        slot:SetSize(size, size)

        local trackedIcon = tracked and tracked[i] and tracked[i].icon
        local iconTexture = (IsPlainValidTexture(trackedIcon) and trackedIcon) or
            DEFAULT_PREVIEW_ICONS[((i - 1) % #DEFAULT_PREVIEW_ICONS) + 1]
        slot.icon:SetTexture(iconTexture)
        slot.icon:SetAlpha(1)
        slot.icon:Show()

        -- dummy stack count on 2nd slot
        if i == 2 then
            slot.appText:SetText("3")
            slot.appText:Show()
        else
            slot.appText:SetText("")
            slot.appText:Hide()
        end

        -- dummy cooldown animation
        if slot.cooldown then
            slot.cooldown:SetCooldown(GetTime() - (i * 2), 15)
        end

        -- pandemic glow preview on 1st slot if db.glow enabled
        if i == 1 and (db.glow ~= false) then
            if sfui.glows and sfui.glows.start_glow then
                sfui.glows.start_glow(slot, PANDEMIC_GLOW_OPTS)
            end
        else
            if sfui.glows and sfui.glows.stop_glow then
                sfui.glows.stop_glow(slot)
            end
        end

        local posX = startX + (i - 1) * (size + spacing)
        slot:ClearAllPoints()
        slot:SetPoint("CENTER", socketContainer, "CENTER", posX, 0)
        slot:Show()
    end

    -- hide any extra preview slots
    for i = numPreview + 1, #previewSlots do
        local slot = previewSlots[i]
        slot:Hide()
        if sfui.glows and sfui.glows.stop_glow then
            sfui.glows.stop_glow(slot)
        end
    end

    -- hide real blizzard slots during dummy preview
    for _, slot in ipairs(slots) do
        slot:Hide()
        slot._posX = nil
        if slot._isGlowing then
            slot._isGlowing = false
            if sfui.glows and sfui.glows.stop_glow then
                sfui.glows.stop_glow(slot)
            end
        end
    end

    previewActive = true
end

-- hide preview dummy slots
local function HidePreview()
    previewActive = false
    for _, slot in ipairs(previewSlots) do
        slot:Hide()
        if sfui.glows and sfui.glows.stop_glow then
            sfui.glows.stop_glow(slot)
        end
    end
end

local function HideAllSlots()
    for _, slot in ipairs(slots) do
        if slot:IsShown() then
            slot:Hide()
            slot._posX = nil
            if slot._isGlowing then
                slot._isGlowing = false
                if sfui.glows and sfui.glows.stop_glow then sfui.glows.stop_glow(slot) end
            end
        end
    end
end

-- live layout update for size and spacing changes
local function UpdateLayout()
    if not socketContainer then CreateSocketContainer() end
    if not socketContainer then return end

    local bCfg = cfg and cfg.trackedBuffs
    local db = SfuiDB and SfuiDB.trackedBuffs or bCfg or {}
    local size = db.size or (cfg and cfg.trackedBuffs and cfg.trackedBuffs.size) or 42
    local spacing = db.spacing or 4

    if #activeFrames > 0 then
        local numActive = #activeFrames
        local totalWidth = numActive * size + (numActive - 1) * spacing
        socketContainer:SetSize(totalWidth, size)
        socketContainer._lastWidth = totalWidth
        socketContainer._lastHeight = size
        if mover then
            local moverW = math_max(totalWidth, 120)
            mover:SetSize(moverW, size)
            mover._lastWidth = moverW
            mover._lastHeight = size
        end

        local startX = -totalWidth / 2 + size / 2
        for i = 1, numActive do
            local slot = slots[i]
            if slot then
                slot:SetSize(size, size)
                slot._size = size
                local posX = startX + (i - 1) * (size + spacing)
                slot:ClearAllPoints()
                slot:SetPoint("CENTER", socketContainer, "CENTER", posX, 0)
                slot._posX = posX
            end
        end
    elseif isPreviewMode or (mover and mover:IsShown()) then
        RenderPreview()
    else
        SyncWithBlizzard()
    end
end
sfui.trackedbuffs.UpdateLayout = UpdateLayout

-- create the socket container and mover frame
CreateSocketContainer = function()
    if socketContainer then return end

    socketContainer = CreateFrame("Frame", "SfuiTrackedBuffsSocket", UIParent)
    socketContainer:SetSize(42, 42)
    socketContainer:EnableMouse(false)
    UpdatePosition()

    -- create mover frame for /sfui unlock integration
    local moverName = "sfui_TrackedBuffsMover"
    mover = CreateFrame("Frame", moverName, UIParent, "BackdropTemplate")
    mover:SetClampedToScreen(true)
    mover:SetMovable(true)
    mover:EnableMouse(false)
    mover:RegisterForDrag("LeftButton")
    mover:SetFrameStrata("HIGH")
    mover:SetFrameLevel(50)
    mover:SetSize(120, 42)
    mover:Hide()

    if common and common.apply_flat_backdrop then
        local app = cfg and cfg.appearance
        local hlCol = (app and app.highlightColor) or { 0.4, 0, 1, 0.4 }
        local borderCol = (app and app.accentColor) or { 0, 1, 1, 1 }
        common.apply_flat_backdrop(mover, { hlCol[1], hlCol[2], hlCol[3], 0.5 },
            { borderCol[1], borderCol[2], borderCol[3], 1 })
    end

    local label = mover:CreateFontString(nil, "OVERLAY", (cfg and cfg.font) or "GameFontNormal")
    label:SetPoint("CENTER", mover, "CENTER", 0, 0)
    label:SetText("tracked buffs")
    label:SetTextColor(1, 1, 1, 1)
    mover.label = label

    mover:SetScript("OnDragStart", function(self)
        if InCombatLockdown() then return end
        self:StartMoving()
    end)

    mover:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local cx, cy = self:GetCenter()
        local screenWidth = UIParent:GetWidth()
        local screenHeight = UIParent:GetHeight()
        local offsetX = math_floor(cx - (screenWidth / 2) + 0.5)
        local offsetY = math_floor(cy - (screenHeight / 2) + 0.5)

        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "CENTER", offsetX, offsetY)

        SfuiDB = SfuiDB or {}
        SfuiDB.trackedBuffs = SfuiDB.trackedBuffs or {}
        SfuiDB.trackedBuffs.anchor = SfuiDB.trackedBuffs.anchor or {}
        SfuiDB.trackedBuffs.anchor.point = "CENTER"
        SfuiDB.trackedBuffs.anchor.x = offsetX
        SfuiDB.trackedBuffs.anchor.y = offsetY
        SfuiDB.trackedBuffs.anchor.isCustom = true

        if socketContainer then
            socketContainer:ClearAllPoints()
            socketContainer:SetPoint("CENTER", UIParent, "CENTER", offsetX, offsetY)
        end

        if sfui.trackedoptions and sfui.trackedoptions.SyncBuffsPositionControls then
            sfui.trackedoptions.SyncBuffsPositionControls(offsetX, offsetY)
        end
    end)

    mover:HookScript("OnShow", function()
        if not isPreviewMode then
            sfui.trackedbuffs.SetPreviewMode(true)
        end
    end)

    mover:HookScript("OnHide", function()
        local optionsOpenOnBuffs = sfui.trackedoptions and sfui.trackedoptions.frame
            and sfui.trackedoptions.frame:IsShown()
            and sfui.trackedoptions.frame.selectedTabId == 4
        if not optionsOpenOnBuffs then
            sfui.trackedbuffs.SetPreviewMode(false)
        end
    end)

    -- register with sfui movers
    if sfui.movers and sfui.movers.Register then
        sfui.movers.Register(socketContainer, {
            key = "trackedBuffs",
            label = "tracked buffs",
            preferredPoint = "CENTER",
            customSize = function()
                local bCfg = cfg and cfg.trackedBuffs
                local db = (SfuiDB and SfuiDB.trackedBuffs) or bCfg or {}
                local size = db.size or (bCfg and bCfg.size) or 42
                local w = socketContainer and socketContainer:GetWidth() or 0
                local h = socketContainer and socketContainer:GetHeight() or 0
                if w <= size and #activeFrames == 0 then
                    local spacing = db.spacing or 4
                    local tracked = sfui.trackedbuffs.GetTrackedBuffs and sfui.trackedbuffs.GetTrackedBuffs()
                    local n = (tracked and #tracked > 0) and math_max(3, math_min(#tracked, 5)) or 3
                    w = n * size + (n - 1) * spacing
                    h = size
                end
                return math_max(w, size), math_max(h, size)
            end,
            getPoint = function()
                local db = SfuiDB and SfuiDB.trackedBuffs
                if db and db.anchor and db.anchor.isCustom then
                    local pt = db.anchor.point or "CENTER"
                    return pt, UIParent, pt, db.anchor.x or 0, db.anchor.y or 0
                end
                if socketContainer and sfui.movers and sfui.movers.CalculateRelativeCoordinates then
                    local left = socketContainer:GetLeft()
                    local bottom = socketContainer:GetBottom()
                    local w = socketContainer:GetWidth()
                    local h = socketContainer:GetHeight()
                    if left and bottom and w and h and w > 0 and h > 0 then
                        local pt, relPt, x, y = sfui.movers.CalculateRelativeCoordinates(left, bottom, w, h, "CENTER")
                        return pt, UIParent, relPt, x, y
                    end
                end
                return "CENTER", UIParent, "CENTER", 0, 260
            end,
            setPoint = function(point, _, _, x, y)
                local savedPt = point or "CENTER"
                local savedX = math_floor((x or 0) + 0.5)
                local savedY = math_floor((y or 0) + 0.5)
                socketContainer:ClearAllPoints()
                socketContainer:SetPoint(savedPt, UIParent, savedPt, savedX, savedY)
                if mover then
                    mover:ClearAllPoints()
                    mover:SetPoint(savedPt, UIParent, savedPt, savedX, savedY)
                end
                SfuiDB = SfuiDB or {}
                SfuiDB.trackedBuffs = SfuiDB.trackedBuffs or {}
                SfuiDB.trackedBuffs.anchor = SfuiDB.trackedBuffs.anchor or {}
                SfuiDB.trackedBuffs.anchor.point = savedPt
                SfuiDB.trackedBuffs.anchor.x = savedX
                SfuiDB.trackedBuffs.anchor.y = savedY
                SfuiDB.trackedBuffs.anchor.isCustom = true
                if sfui.trackedoptions and sfui.trackedoptions.SyncBuffsPositionControls then
                    sfui.trackedoptions.SyncBuffsPositionControls(savedX, savedY)
                end
            end,
            resetPosition = function()
                local db = SfuiDB and SfuiDB.trackedBuffs
                if db and db.anchor then
                    db.anchor.isCustom = false
                    db.anchor.x = nil
                    db.anchor.y = nil
                    db.anchor.point = nil
                end
                UpdatePosition()
                if sfui.trackedoptions and sfui.trackedoptions.SyncBuffsPositionControls then
                    sfui.trackedoptions.SyncBuffsPositionControls(0, 0)
                end
            end,
            isEnabled = function()
                local db = SfuiDB and SfuiDB.trackedBuffs
                return not db or db.enabled ~= false
            end,
            onEnterEditMode = function()
                if not isPreviewMode then
                    sfui.trackedbuffs.SetPreviewMode(true)
                end
                if sfui.trackedbuffs.SyncMover then
                    sfui.trackedbuffs.SyncMover()
                end
            end,
            onExitEditMode = function()
                local optionsOpenOnBuffs = sfui.trackedoptions and sfui.trackedoptions.frame
                    and sfui.trackedoptions.frame:IsShown()
                    and sfui.trackedoptions.frame.selectedTabId == 4
                if not optionsOpenOnBuffs then
                    sfui.trackedbuffs.SetPreviewMode(false)
                end
            end,
        })
    elseif sfui.actionbars and sfui.actionbars.movers and sfui.actionbars.movers.list then
        sfui.actionbars.movers.list["trackedBuffs"] = mover
    end
end

function sfui.trackedbuffs.SyncMover()
    local m = sfui.movers
    if not m or not m.isUnlocked or not m.list or not m.registry then return end
    local mv = m.list["trackedBuffs"]
    local reg = m.registry["trackedBuffs"]
    if not mv or not reg or mv._isDragging then return end
    if reg.customSize then
        local w, h = reg.customSize()
        if w and h and w > 0 and h > 0 then
            mv:SetSize(w, h)
        end
    end
    if reg.getPoint then
        local pt, relTo, relPt, x, y = reg.getPoint()
        if pt then
            mv._anchorPoint = pt
            mv._lastSavedPt = pt
            mv._lastSavedX = x or 0
            mv._lastSavedY = y or 0
            mv:ClearAllPoints()
            mv:SetPoint(pt, relTo or UIParent, relPt or pt, x or 0, y or 0)
        end
    end
end

-- control preview mode for options configuring
function sfui.trackedbuffs.SetPreviewMode(enable)
    if enable == nil then
        enable = not isPreviewMode
    end
    isPreviewMode = enable

    if not socketContainer then CreateSocketContainer() end
    UpdatePosition()

    if isPreviewMode then
        SyncWithBlizzard()
    else
        HidePreview()
        SyncWithBlizzard()
    end
end

function sfui.trackedbuffs.IsPreview()
    return isPreviewMode == true
end

function sfui.trackedbuffs.IsMoverShown()
    return IsMoverActive()
end

local function SyncSlotPandemicGlow(slot, blizzFrame, allowGlow)
    local inPandemic = IsBlizzardItemInPandemic(blizzFrame)
    if inPandemic and blizzFrame.PandemicIcon and blizzFrame.PandemicIcon.GetAlpha then
        local pAlpha = blizzFrame.PandemicIcon:GetAlpha()
        if (issecretvalue and issecretvalue(pAlpha)) or pAlpha ~= 0 then
            blizzFrame.PandemicIcon:SetAlpha(0)
        end
    end
    if inPandemic and allowGlow then
        if not slot._isGlowing then
            slot._isGlowing = true
            if sfui.glows and sfui.glows.start_glow then
                sfui.glows.start_glow(slot, PANDEMIC_GLOW_OPTS)
            end
        end
    elseif slot._isGlowing then
        slot._isGlowing = false
        if sfui.glows and sfui.glows.stop_glow then
            sfui.glows.stop_glow(slot)
        end
    end
end

local function EnsureBlizzFrameSocketed(slot, blizzFrame)
    if not slot or not blizzFrame then return end

    local sc = blizzFrame.GetScale and blizzFrame:GetScale()
    if IsPlainNumber(sc) and sc ~= 1 then
        blizzFrame:SetScale(1)
    end

    local curParent = blizzFrame:GetParent()
    local parentSecret = IsSecret(curParent)
    local parentMismatch = (not parentSecret) and (curParent ~= slot)

    local numPoints = blizzFrame.GetNumPoints and blizzFrame:GetNumPoints()
    local pointsPlain = IsPlainNumber(numPoints) and numPoints or nil

    local needsAnchor = (_anchoredSlot[blizzFrame] ~= slot)
        or parentMismatch
        or (pointsPlain ~= nil and pointsPlain ~= 2)

    if (_anchoredSlot[blizzFrame] ~= slot) or parentMismatch then
        blizzFrame:SetParent(slot)
    end
    if needsAnchor then
        blizzFrame:ClearAllPoints()
        blizzFrame:SetPoint("TOPLEFT", slot, "TOPLEFT", 1, -1)
        blizzFrame:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -1, 1)
        _anchoredSlot[blizzFrame] = slot
    end

    local slotLevel = slot.GetFrameLevel and slot:GetFrameLevel()
    local bfLevel = blizzFrame.GetFrameLevel and blizzFrame:GetFrameLevel()
    if IsPlainNumber(slotLevel) and IsPlainNumber(bfLevel) and bfLevel <= slotLevel then
        blizzFrame:SetFrameLevel(slotLevel + 1)
    end

    local alpha = blizzFrame.GetAlpha and blizzFrame:GetAlpha()
    if IsPlainNumber(alpha) and alpha ~= 1 then
        blizzFrame:SetAlpha(1)
    end
    local shown = blizzFrame.IsShown and blizzFrame:IsShown()
    if not IsSecret(shown) and not shown then
        blizzFrame:Show()
    end

    local iconRegion = blizzFrame.Icon
    if iconRegion and not IsSecret(iconRegion) then
        if iconRegion.GetNumPoints then
            local iconPts = iconRegion:GetNumPoints()
            if IsPlainNumber(iconPts) and iconPts == 0 then
                iconRegion:SetAllPoints(blizzFrame)
            end
        end
        if iconRegion.IsShown then
            local iconShown = iconRegion:IsShown()
            if not IsSecret(iconShown) and not iconShown then
                iconRegion:Show()
            end
        end
        if iconRegion.GetAlpha then
            local iconAlpha = iconRegion:GetAlpha()
            if IsPlainNumber(iconAlpha) and iconAlpha ~= 1 then
                iconRegion:SetAlpha(1)
            end
        end
    end
end

local function SetSlotFallbackTexture(slot, fbTex)
    local curFb = slot.fallbackIcon.GetTexture and slot.fallbackIcon:GetTexture()
    if slot._fallbackTex ~= fbTex or not IsPlainValidTexture(curFb) then
        slot._fallbackTex = fbTex
        slot.fallbackIcon:SetTexture(fbTex)
    end
    if slot.fallbackIcon:GetAlpha() ~= 1 then
        slot.fallbackIcon:SetAlpha(1)
    end
    if not slot.fallbackIcon:IsShown() then
        slot.fallbackIcon:Show()
    end
end

local _hasMissingBuffIcon = false

local function SyncSlotFallbackIcon(slot, blizzFrame)
    if not slot or not slot.fallbackIcon then return end

    local hasPlainValid, isSecret, plainTex = InspectLiveIconTexture(blizzFrame and blizzFrame.Icon)
    local cid = blizzFrame and blizzFrame.cooldownID
    local validCid = IsPlainPositiveNumber(cid)

    if hasPlainValid then
        if validCid and plainTex ~= nil then
            _knownLiveIcon[cid] = plainTex
        end
        if slot.fallbackIcon:IsShown() then
            slot.fallbackIcon:Hide()
        end
    elseif isSecret then
        if validCid then
            if slot._fbCid ~= cid or slot._fbEpoch ~= _iconAssetEpoch then
                local _, resolvedTex = ResolveBuffDisplay(cid, nil, blizzFrame)
                slot._fbResolved = resolvedTex
                slot._fbCid = cid
                slot._fbEpoch = _iconAssetEpoch
            end
            local resolved = slot._fbResolved
            if IsPlainValidTexture(resolved) and resolved ~= 134400 then
                SetSlotFallbackTexture(slot, resolved)
                return
            end
        end
        _hasMissingBuffIcon = true
        if slot.fallbackIcon:IsShown() then
            slot.fallbackIcon:Hide()
        end
    else
        local fbTex = 134400
        if validCid then
            if slot._fbElseCid ~= cid or slot._fbElseEpoch ~= _iconAssetEpoch then
                local _, resolvedTex = ResolveBuffDisplay(cid, nil, blizzFrame)
                slot._fbElseResolved = resolvedTex
                slot._fbElseCid = cid
                slot._fbElseEpoch = _iconAssetEpoch
            end
            local resolvedTex = slot._fbElseResolved
            if IsPlainValidTexture(resolvedTex) and resolvedTex ~= 134400 then
                fbTex = resolvedTex
            else
                _hasMissingBuffIcon = true
            end
        else
            _hasMissingBuffIcon = true
        end
        SetSlotFallbackTexture(slot, fbTex)
    end
end

-- synchronize active buff items from blizzard's bufficoncooldownviewer
SyncWithBlizzard = function()
    _buffsDirty = false
    _hasMissingBuffIcon = false
    if not socketContainer then CreateSocketContainer() end
    if not socketContainer then return end

    local viewer = GetBlizzBuffViewer()
    local db = SfuiDB and SfuiDB.trackedBuffs or (cfg and cfg.trackedBuffs) or {}
    local moverActive = IsMoverActive()

    if db.enabled == false and not isPreviewMode and not moverActive then
        wipe(activeFrames)
        ReturnInactiveFramesToViewer(viewer, true)
        socketContainer:Hide()
        HidePreview()
        HideAllSlots()
        return
    end

    -- combat & visibility checks (bypassed if previewMode or mover is shown)
    local inCombat = common and common.is_in_combat and common.is_in_combat()
    local mustHide = false
    if not isPreviewMode and not moverActive then
        if db.hideOOC and not inCombat then
            mustHide = true
        elseif not inCombat then
            if db.hideMounted and common and common.is_mounted_or_travel_form and common.is_mounted_or_travel_form() then
                mustHide = true
            elseif db.hideInVehicle and ((UnitHasVehicleUI and UnitHasVehicleUI("player")) or (UnitInVehicle and UnitInVehicle("player"))) then
                mustHide = true
            elseif sfui.isRetail and db.hideDragonriding and common and common.IsDragonriding and common.IsDragonriding() then
                mustHide = true
            end
        end
    end

    if mustHide then
        wipe(activeFrames)
        ReturnInactiveFramesToViewer(viewer, true)
        socketContainer:Hide()
        HidePreview()
        HideAllSlots()
        return
    end

    -- collect active frames & return inactive ones to hidden viewer
    wipe(activeFrames)
    if viewer and viewer.itemFramePool then
        local targetParent = (viewer.GetItemContainerFrame and viewer:GetItemContainerFrame()) or viewer
        for blizzFrame in viewer.itemFramePool:EnumerateActive() do
            HookItemFrame(blizzFrame)
            if IsItemActive(blizzFrame) then
                table_insert(activeFrames, blizzFrame)
            else
                DetachFrameToViewer(blizzFrame, viewer, targetParent)
            end
        end
    end

    -- sort by blizzard layoutIndex to preserve user cdm ordering
    if #activeFrames > 1 then
        table_sort(activeFrames, CompareActiveFrames)
    end

    local numActive = #activeFrames
    if numActive == 0 then
        if isPreviewMode or moverActive then
            if not previewActive then
                RenderPreview()
            end
            return
        end

        if previewActive then
            HidePreview()
        end
        socketContainer:Hide()
        HideAllSlots()
        return
    end

    -- real active blizzard buffs exist: hide preview if active
    if previewActive then
        HidePreview()
    end
    if not socketContainer:IsShown() then
        socketContainer:Show()
    end

    local size = db.size or (cfg and cfg.trackedBuffs and cfg.trackedBuffs.size) or 42
    local spacing = db.spacing or 4
    local totalWidth = numActive * size + (numActive - 1) * spacing
    if socketContainer._lastWidth ~= totalWidth or socketContainer._lastHeight ~= size then
        socketContainer:SetSize(totalWidth, size)
        socketContainer._lastWidth = totalWidth
        socketContainer._lastHeight = size
    end

    if mover then
        local moverW = math_max(totalWidth, 120)
        if mover._lastWidth ~= moverW or mover._lastHeight ~= size then
            mover:SetSize(moverW, size)
            mover._lastWidth = moverW
            mover._lastHeight = size
        end
    end

    -- center active icons symmetrically around socket center
    local startX = -totalWidth / 2 + size / 2
    local allowGlow = (db.glow ~= false)

    for i = 1, numActive do
        local blizzFrame = activeFrames[i]
        local slot = GetOrCreateSlot(i)
        if slot._size ~= size then
            slot:SetSize(size, size)
            slot._size = size
        end

        SkinBlizzardItem(blizzFrame)
        EnsureBlizzFrameSocketed(slot, blizzFrame)

        if blizzFrame.Applications then
            local baseLevel = blizzFrame.GetFrameLevel and blizzFrame:GetFrameLevel() or 0
            local cdLevel = blizzFrame.Cooldown and blizzFrame.Cooldown.GetFrameLevel and
                blizzFrame.Cooldown:GetFrameLevel() or baseLevel
            if IsPlainNumber(baseLevel) and IsPlainNumber(cdLevel) then
                local targetLevel = (cdLevel > baseLevel and cdLevel or baseLevel) + 5
                local appLevel = blizzFrame.Applications:GetFrameLevel()
                if IsPlainNumber(appLevel) and appLevel < targetLevel then
                    blizzFrame.Applications:SetFrameLevel(targetLevel)
                end
            end
            local appShown = blizzFrame.Applications:IsShown()
            if not IsSecret(appShown) and not appShown then
                blizzFrame.Applications:Show()
            end
            local appAlpha = blizzFrame.Applications:GetAlpha()
            if IsPlainNumber(appAlpha) and appAlpha ~= 1 then
                blizzFrame.Applications:SetAlpha(1)
            end
            local appFs = blizzFrame.Applications.Applications
            if appFs then
                local fsShown = appFs:IsShown()
                if not IsSecret(fsShown) and not fsShown then
                    appFs:Show()
                end
                local fsAlpha = appFs:GetAlpha()
                if IsPlainNumber(fsAlpha) and fsAlpha ~= 1 then
                    appFs:SetAlpha(1)
                end
            end
        end

        SyncSlotFallbackIcon(slot, blizzFrame)

        -- pandemic / alert glow
        SyncSlotPandemicGlow(slot, blizzFrame, allowGlow)

        -- position slot centered
        local posX = startX + (i - 1) * (size + spacing)
        if slot._posX ~= posX or not slot:IsShown() then
            slot:ClearAllPoints()
            slot:SetPoint("CENTER", socketContainer, "CENTER", posX, 0)
            slot._posX = posX
            slot:Show()
        end
    end

    -- hide remaining inactive slots
    for i = numActive + 1, #slots do
        local slot = slots[i]
        if slot:IsShown() then
            slot:Hide()
            slot._posX = nil
            if slot._isGlowing then
                slot._isGlowing = false
                if sfui.glows and sfui.glows.stop_glow then
                    sfui.glows.stop_glow(slot)
                end
            end
        end
    end
    if SyncBuffsTicker then SyncBuffsTicker() end
end
sfui.trackedbuffs.Sync = SyncWithBlizzard

-- toggle mover frame visibility for options / slash command
function sfui.trackedbuffs.ToggleMover(show)
    if not mover then CreateSocketContainer() end
    if not mover then return false end
    if show == nil then
        show = not mover:IsShown()
    end
    if show then
        mover:Show()
        mover:EnableMouse(true)
        sfui.trackedbuffs.SetPreviewMode(true)
    else
        mover:Hide()
        mover:EnableMouse(false)
        local optionsOpenOnBuffs = sfui.trackedoptions and sfui.trackedoptions.frame
            and sfui.trackedoptions.frame:IsShown()
            and sfui.trackedoptions.frame.selectedTabId == 4
        if not optionsOpenOnBuffs then
            sfui.trackedbuffs.SetPreviewMode(false)
        end
    end
    return mover:IsShown()
end

-- inspect blizzard cdm state without mutating any cvars or edit mode settings
function sfui.trackedbuffs.GetBlizzardStatus()
    if C_CVar and C_CVar.GetCVarBool and not C_CVar.GetCVarBool("cooldownViewerEnabled") then
        return "cvar_disabled",
            "blizzard cooldown manager is disabled in game options; enable it so blizzard updates live buff icons."
    end
    local viewer = GetBlizzBuffViewer()
    local visEnum = Enum and Enum.CooldownViewerVisibleSetting
    if viewer and visEnum and viewer.visibleSetting ~= nil then
        if viewer.visibleSetting == visEnum.Hidden then
            return "viewer_hidden",
                "blizzard 'tracked buffs' is set to 'hidden' in edit mode; set visibility to 'always' for live updates."
        elseif viewer.visibleSetting == visEnum.InCombat then
            return "viewer_combat_only",
                "note: blizzard 'tracked buffs' visibility is set to 'in combat' in edit mode (out-of-combat buffs only update in combat)."
        end
    end
    return "ok", nil
end

ResolveBuffDisplay = function(id, info, blizzFrame)
    local validID = IsPlainPositiveNumber(id) and id or nil
    if blizzFrame and IsSecret(blizzFrame) then
        blizzFrame = nil
    end
    local frameInfo = blizzFrame and blizzFrame.cooldownInfo
    if not IsPlainTable(frameInfo) then
        frameInfo = nil
    end
    info = info or frameInfo or (validID and GetCooldownInfoSafe(validID)) or nil
    if not IsPlainTable(info) then
        info = nil
    end

    local name, icon

    local function TrySpell(sid)
        if not IsPlainPositiveNumber(sid) then return end
        if not name and common and common.get_spell_name then
            local sName = common.get_spell_name(sid)
            if IsPlainNonEmptyString(sName) then
                name = sName
            end
        end
        if not icon and common and common.get_spell_icon then
            local sIcon = common.get_spell_icon(sid)
            if IsPlainValidTexture(sIcon) then
                icon = sIcon
            end
        end
    end

    local function TryItem(itemID)
        if not IsPlainPositiveNumber(itemID) then return end
        if not C_Item then return end
        if not name and C_Item.GetItemNameByID then
            local iName = C_Item.GetItemNameByID(itemID)
            if IsPlainNonEmptyString(iName) then
                name = iName
            end
        end
        if not icon and C_Item.GetItemIconByID then
            local iIcon = C_Item.GetItemIconByID(itemID)
            if IsPlainValidTexture(iIcon) then
                icon = iIcon
            elseif C_Item.RequestLoadItemDataByID then
                C_Item.RequestLoadItemDataByID(itemID)
            end
        end
    end

    if blizzFrame then
        TrySpell(blizzFrame.auraSpellID)
        local td = blizzFrame.totemData
        if IsPlainTable(td) then
            local tSlot = td.slot
            local getTotemInfo = _G.GetTotemInfo
            if IsPlainPositiveNumber(tSlot) and getTotemInfo then
                local hasTotem, tName, _, _, tIcon, _, tSpellID = getTotemInfo(tSlot)
                if not IsSecret(hasTotem) and hasTotem then
                    if not name and IsPlainNonEmptyString(tName) then
                        name = tName
                    end
                    if not icon and IsPlainValidTexture(tIcon) then
                        icon = tIcon
                    end
                    TrySpell(tSpellID)
                end
            end
            if not name and IsPlainNonEmptyString(td.name) then
                name = td.name
            end
            TrySpell(td.spellID)
        end
    end

    if info then
        local eqSlot = info.equipSlot
        if IsPlainPositiveNumber(eqSlot) then
            local getInvID = _G.GetInventoryItemID
            local slotItem = getInvID and getInvID("player", eqSlot)
            TryItem(slotItem)
            local getInvTex = _G.GetInventoryItemTexture
            if not icon and getInvTex then
                local invTex = getInvTex("player", eqSlot)
                if IsPlainValidTexture(invTex) then
                    icon = invTex
                end
            end
            TrySpell(info.linkedSpellID)
            if (not name or not icon) and IsPlainTable(info.linkedSpellIDs) then
                for i = 1, #info.linkedSpellIDs do
                    TrySpell(info.linkedSpellIDs[i])
                    if name and icon then break end
                end
            end
            if not name then
                name = (eqSlot == 14 and "trinket 2") or (eqSlot == 13 and "trinket 1") or ("slot " .. tostring(eqSlot))
            end
            if not icon and _G.GetInventorySlotInfo then
                local slotName = (eqSlot == 14 and "Trinket1Slot") or (eqSlot == 13 and "Trinket0Slot") or nil
                if slotName then
                    local _, slotTex = _G.GetInventorySlotInfo(slotName)
                    if IsPlainValidTexture(slotTex) then
                        icon = slotTex
                    end
                end
            end
        end

        local catID = info.spellCategoryID
        if IsPlainNumber(catID) then
            local catMeta = (sfui.tracking and sfui.tracking.SPELL_CATEGORY_METADATA) or FALLBACK_SPELL_CATEGORIES
            local catEntry = (catMeta and catMeta[catID]) or FALLBACK_SPELL_CATEGORIES[catID]
            if not icon and IsPlainValidTexture(info.lastItemIDForCategoryIcon) then
                icon = info.lastItemIDForCategoryIcon
            end
            local catItemID = info.lastItemIDForCategory
            if not IsPlainPositiveNumber(catItemID) then
                catItemID = catEntry and (catEntry.fallbackItemID or catEntry.itemID)
            end
            TryItem(catItemID)
            if IsPlainTable(catEntry) then
                if not icon and IsPlainValidTexture(catEntry.icon) then
                    icon = catEntry.icon
                end
                if not name then
                    if IsPlainNonEmptyString(catEntry.tooltipTitle) then
                        name = catEntry.tooltipTitle
                    elseif IsPlainNonEmptyString(catEntry.name) then
                        name = catEntry.name
                    end
                end
            end
        end

        if not name or not icon then
            TrySpell(info.linkedSpellID)
            TrySpell(info.overrideTooltipSpellID)
            TrySpell(info.overrideSpellID)
            TrySpell(info.spellID)
            if (not name or not icon) and IsPlainTable(info.linkedSpellIDs) then
                for i = 1, #info.linkedSpellIDs do
                    TrySpell(info.linkedSpellIDs[i])
                    if name and icon then break end
                end
            end
        end

        if not name or not icon then
            TryItem(info.itemID)
        end

        if not name and IsPlainNumber(catID) then
            name = "category " .. tostring(catID)
        end
    end

    if not icon and validID then
        if IsPlainValidTexture(_liveIcon[validID]) then
            icon = _liveIcon[validID]
        elseif IsPlainValidTexture(_knownLiveIcon[validID]) then
            icon = _knownLiveIcon[validID]
        end
    end

    if info == nil and validID and (not name or not icon) then
        TrySpell(validID)
    end

    return name or ("unknown (" .. (validID and tostring(validID) or "?") .. ")"),
        (IsPlainValidTexture(icon) and icon) or 134400
end

local function IsHideByDefault(info)
    if not IsPlainTable(info) or not bit_band then return false end
    local flags = info.flags
    if not IsPlainNumber(flags) then return false end
    local hideFlag = Enum and Enum.CooldownSetSpellFlags and Enum.CooldownSetSpellFlags.HideByDefault
    if not IsPlainNumber(hideFlag) then return false end
    return bit_band(flags, hideFlag) ~= 0
end

local function AppendBuffResult(result, id, info, orderIdx)
    if _seen[id] then return end
    _seen[id] = true
    local name, icon = ResolveBuffDisplay(id, info, _liveFrames[id])
    table_insert(result, {
        id = id,
        name = name,
        icon = icon,
        active = _liveActive[id] == true,
        layoutIndex = _liveIndex[id] or orderIdx or 999,
    })
end

local function CompareBuffResults(a, b)
    if a.layoutIndex ~= b.layoutIndex then
        return (a.layoutIndex or 999) < (b.layoutIndex or 999)
    end
    return (a.name or "") < (b.name or "")
end

-- retrieve list of assigned tracked buffs in blizzard cdm (100% read-only, zero taint)
function sfui.trackedbuffs.GetTrackedBuffs()
    local result = {}
    wipe(_liveActive)
    wipe(_liveIndex)
    wipe(_liveIcon)
    wipe(_liveFrames)
    wipe(_seen)

    local viewer = GetBlizzBuffViewer()
    if viewer and viewer.itemFramePool then
        for blizzFrame in viewer.itemFramePool:EnumerateActive() do
            HookItemFrame(blizzFrame)
            local id = blizzFrame.cooldownID
            if IsPlainPositiveNumber(id) then
                _liveActive[id] = IsItemActive(blizzFrame)
                _liveFrames[id] = blizzFrame
                local lIdx = blizzFrame.layoutIndex
                if IsPlainNumber(lIdx) then
                    _liveIndex[id] = lIdx
                end
                local hasPlainValid, _, plainTex = InspectLiveIconTexture(blizzFrame.Icon)
                if hasPlainValid and plainTex then
                    _liveIcon[id] = plainTex
                    _knownLiveIcon[id] = plainTex
                end
            end
        end
    end

    local cat = (Enum and Enum.CooldownViewerCategory and Enum.CooldownViewerCategory.TrackedBuff) or 2
    local settings = _G.CooldownViewerSettings
    local dp = settings and settings.dataProvider
    local dd = dp and not dp.displayDataDirty and dp.displayData
    local resolvedFromLayout = false

    -- 1. read-only lookup from already-built blizzard displayData (never calls CheckBuildDisplayData)
    if dd and dd.orderedCooldownIDs and dd.cooldownInfoByID then
        resolvedFromLayout = true
        for idx, id in ipairs(dd.orderedCooldownIDs) do
            if IsPlainPositiveNumber(id) then
                local info = dd.cooldownInfoByID[id]
                if IsPlainTable(info) then
                    local isInv = info.isInvisible
                    local infoCat = info.category
                    local isKnown = info.isKnown
                    if not IsSecret(isInv) and not isInv
                        and IsPlainNumber(infoCat) and infoCat == cat
                        and not IsSecret(isKnown) and isKnown ~= false then
                        AppendBuffResult(result, id, info, idx)
                    end
                end
            end
        end
    else
        -- 2. read-only lookup from deserialized layoutManager active layout (works even when displayData is dirty or cvar is 0)
        local lm = settings and settings.layoutManager
        local activeLayoutID = lm and lm.activeLayoutID
        local activeLayout = activeLayoutID and lm.layouts and lm.layouts[activeLayoutID]
        if activeLayout then
            resolvedFromLayout = true
            local overrides = activeLayout.cooldownInfo
            local ordered = activeLayout.orderedCooldownIDs
            local orderCounter = 0

            local function checkLayoutID(id)
                if not IsPlainPositiveNumber(id) or _seen[id] then return end
                local info = GetCooldownInfoSafe(id)
                if not IsPlainTable(info) then return end
                local isInv = info.isInvisible
                local isKnown = info.isKnown
                if IsSecret(isInv) or isInv or IsSecret(isKnown) or isKnown == false then return end
                local block = overrides and overrides[id]
                local effCat
                if IsPlainTable(block) and not IsSecret(block.category) and block.category ~= nil then
                    effCat = tonumber(block.category)
                elseif IsHideByDefault(info) then
                    effCat = -2
                elseif IsPlainNumber(info.category) then
                    effCat = info.category
                end
                if effCat == cat then
                    orderCounter = orderCounter + 1
                    AppendBuffResult(result, id, info, orderCounter)
                end
            end

            if ordered then
                for _, id in ipairs(ordered) do
                    checkLayoutID(id)
                end
            end
            if C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCategorySet then
                for _, scanCat in ipairs(ALL_CDM_CATEGORIES) do
                    local ids = C_CooldownViewer.GetCooldownViewerCategorySet(scanCat, false)
                    if ids then
                        for _, id in ipairs(ids) do
                            checkLayoutID(id)
                        end
                    end
                end
            end
        end
    end

    -- 3. unmodified default layout fallback
    if not resolvedFromLayout and C_CooldownViewer and C_CooldownViewer.GetCooldownViewerCategorySet then
        local ids = C_CooldownViewer.GetCooldownViewerCategorySet(cat, false)
        if ids then
            for idx, id in ipairs(ids) do
                if IsPlainPositiveNumber(id) then
                    local info = GetCooldownInfoSafe(id)
                    if IsPlainTable(info) and not IsSecret(info.isInvisible) and not info.isInvisible
                        and not IsHideByDefault(info) then
                        AppendBuffResult(result, id, info, idx)
                    end
                end
            end
        end
    end

    -- 4. ensure any currently acquired live frame in BuffIconCooldownViewer is included
    if viewer and viewer.itemFramePool then
        for blizzFrame in viewer.itemFramePool:EnumerateActive() do
            local id = blizzFrame.cooldownID
            if IsPlainPositiveNumber(id) and not _seen[id] then
                AppendBuffResult(result, id, nil, _liveIndex[id] or 999)
            end
        end
    end

    if #result > 1 then
        table_sort(result, CompareBuffResults)
    end

    wipe(_liveFrames)
    return result
end

-- hook only transition-level item frame methods (never Show/HidePandemicStateFrame, which OnUpdate runs per-frame!)
HookItemFrame = function(blizzFrame)
    if not blizzFrame or _hookedItems[blizzFrame] or not hooksecurefunc then return end
    _hookedItems[blizzFrame] = true

    if blizzFrame.OnActiveStateChanged then
        hooksecurefunc(blizzFrame, "OnActiveStateChanged", function()
            RequestBuffsSync(false)
        end)
    end
    if blizzFrame.RefreshSpellTexture then
        hooksecurefunc(blizzFrame, "RefreshSpellTexture", function()
            RequestBuffsSync(false)
        end)
    end
end

-- lightweight 10Hz pandemic & expiration check (unregisters automatically when 0 buffs active)
local function OnTrackedBuffsTick()
    if _buffsDirty then
        FlushBuffsSync()
        return
    end
    local numActive = #activeFrames
    if numActive == 0 then
        if SyncBuffsTicker then SyncBuffsTicker() end
        return
    end

    local db = SfuiDB and SfuiDB.trackedBuffs or (cfg and cfg.trackedBuffs) or {}
    local allowGlow = (db.glow ~= false)

    for i = 1, numActive do
        local blizzFrame = activeFrames[i]
        if not IsItemActive(blizzFrame) then
            FlushBuffsSync()
            return
        end
        local slot = slots[i]
        if slot and slot:IsShown() then
            SyncSlotFallbackIcon(slot, blizzFrame)
            SyncSlotPandemicGlow(slot, blizzFrame, allowGlow)
        end
    end
end

SyncBuffsTicker = function()
    local want = (#activeFrames > 0) or _buffsDirty
    if want == _buffsTickerActive then return end
    _buffsTickerActive = want
    if want then
        if sfui.events and sfui.events.RegisterUpdate then
            sfui.events.RegisterUpdate("TrackedBuffs", 0.10, OnTrackedBuffsTick)
        end
    else
        if sfui.events and sfui.events.UnregisterUpdate then
            sfui.events.UnregisterUpdate("TrackedBuffs")
        end
    end
end

-- hook blizzard cooldown viewer & eventregistry callbacks
local function HookBlizzardViewer()
    local viewer = GetBlizzBuffViewer()
    if viewer and not isHooked and hooksecurefunc then
        isHooked = true

        if viewer.OnAcquireItemFrame then
            hooksecurefunc(viewer, "OnAcquireItemFrame", function(_, itemFrame)
                HookItemFrame(itemFrame)
            end)
        end
        if viewer.itemFramePool then
            for blizzFrame in viewer.itemFramePool:EnumerateActive() do
                HookItemFrame(blizzFrame)
            end
        end

        hooksecurefunc(viewer, "RefreshLayout", function()
            wipe(_anchoredSlot)
            SyncWithBlizzard()
            for i = 1, #activeFrames do
                local blizzFrame = activeFrames[i]
                local slot = slots[i]
                if slot and blizzFrame then
                    EnsureBlizzFrameSocketed(slot, blizzFrame)
                end
            end
            ScheduleBuffsTabRefresh(true)
        end)
        hooksecurefunc(viewer, "RefreshData", function()
            RequestBuffsSync(false)
        end)
        if viewer.UpdateShownState then
            hooksecurefunc(viewer, "UpdateShownState", function()
                RequestBuffsSync(true)
            end)
        end
    end

    if not isRegistryHooked and EventRegistry and EventRegistry.RegisterCallback then
        isRegistryHooked = true
        local function onCdmChanged()
            RequestBuffsSync(true)
        end
        EventRegistry:RegisterCallback("CooldownViewerSettings.OnDataChanged", onCdmChanged, "sfui_trackedbuffs_data")
        EventRegistry:RegisterCallback("CooldownViewerSettings.OnShow", onCdmChanged, "sfui_trackedbuffs_show")
        EventRegistry:RegisterCallback("CooldownViewerSettings.OnHide", onCdmChanged, "sfui_trackedbuffs_hide")
        EventRegistry:RegisterCallback("EditMode.Exit", onCdmChanged, "sfui_trackedbuffs_editmode")
    end
end

-- event registration (state transitions + coalesced pandemic/layout updates)
local function RegisterEvents()
    local function onStateEvent()
        HookBlizzardViewer()
        SyncWithBlizzard()
    end
    local function onLayoutEvent()
        _iconAssetEpoch = _iconAssetEpoch + 1
        HookBlizzardViewer()
        RequestBuffsSync(true)
    end
    local function onIconAssetLoaded()
        if not _hasMissingBuffIcon then return end
        _iconAssetEpoch = _iconAssetEpoch + 1
        RequestBuffsSync(false)
    end

    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", onLayoutEvent)
    sfui.events.RegisterEvent("COOLDOWN_VIEWER_DATA_LOADED", onLayoutEvent)
    sfui.events.RegisterEvent("PLAYER_SPECIALIZATION_CHANGED", onLayoutEvent)
    sfui.events.RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED", onLayoutEvent)
    sfui.events.RegisterEvent("TRAIT_CONFIG_UPDATED", onLayoutEvent)
    sfui.events.RegisterEvent("SPELLS_CHANGED", onLayoutEvent)
    sfui.events.RegisterEvent("PLAYER_EQUIPMENT_CHANGED", onLayoutEvent)
    sfui.events.RegisterEvent("SPELL_UPDATE_ICON", onIconAssetLoaded)
    sfui.events.RegisterEvent("SPELL_DATA_LOAD_RESULT", onIconAssetLoaded)
    sfui.events.RegisterEvent("PLAYER_REGEN_DISABLED", onStateEvent)
    sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED", onStateEvent)
    sfui.events.RegisterEvent("UPDATE_BONUS_ACTIONBAR", onStateEvent)
    sfui.events.RegisterEvent("PLAYER_MOUNT_DISPLAY_CHANGED", onStateEvent)
    if sfui.isRetail then
        sfui.events.RegisterEvent("PLAYER_CAN_GLIDE_CHANGED", onStateEvent)
    end
    if sfui.events.RegisterUnitEvents then
        sfui.events.RegisterUnitEvents({ "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }, "player", onStateEvent)
    elseif sfui.events.RegisterUnitEvent then
        sfui.events.RegisterUnitEvent("UNIT_ENTERED_VEHICLE", "player", onStateEvent)
        sfui.events.RegisterUnitEvent("UNIT_EXITED_VEHICLE", "player", onStateEvent)
    end
    sfui.events.RegisterEvent("ADDON_LOADED", function(_, arg1)
        if arg1 == "Blizzard_CooldownViewer" then
            onLayoutEvent()
        end
    end)
    if SyncBuffsTicker then SyncBuffsTicker() end
end

-- lifecycle hooks
function sfui.trackedbuffs.OnInit()
    if not isSupportedClient then return end
    if not InCombatLockdown() and common and common.is_addon_loaded and common.ensure_addon_loaded
        and not common.is_addon_loaded("Blizzard_CooldownViewer") then
        common.ensure_addon_loaded("Blizzard_CooldownViewer")
    end
    if common and common.hide_blizzard_cooldown_viewers then
        common.hide_blizzard_cooldown_viewers()
    end
    CreateSocketContainer()
    HookBlizzardViewer()
    RegisterEvents()
end

function sfui.trackedbuffs.OnEnable()
    if not isSupportedClient then return end
    HookBlizzardViewer()
    UpdatePosition()
    SyncWithBlizzard()
end

-- telemetry & debug for mem.lua
local _tbuffDebug = {}
function sfui.trackedbuffs_debug_info()
    local db                   = SfuiDB and SfuiDB.trackedBuffs
    _tbuffDebug.enabled        = not db or db.enabled ~= false
    _tbuffDebug.activeCount    = #activeFrames
    _tbuffDebug.slotCount      = #slots
    _tbuffDebug.previewActive  = previewActive
    _tbuffDebug.containerShown = (socketContainer and socketContainer:IsShown()) == true
    _tbuffDebug.isHooked       = isHooked
    _tbuffDebug.isMoverShown   = (mover and mover:IsShown()) == true
    return _tbuffDebug
end

sfui.trackedbuffs.GetDebugInfo = sfui.trackedbuffs_debug_info

-- register module with sfui
if sfui.RegisterModule then
    sfui.RegisterModule("trackedbuffs", sfui.trackedbuffs)
end
