local addonName, addon = ...
sfui = sfui or {}
sfui.playerauras = sfui.playerauras or {}

-- =============================================================================
--  sfui/frames/bars/auras.lua
--  Taint-safe integration for Blizzard BuffFrame, DebuffFrame, and
--  ExternalDefensivesFrame (skinning, centering, overrides, and movers).
-- =============================================================================

local _G = _G
local ipairs = _G.ipairs
local pairs = _G.pairs
local type = _G.type
local math_abs = math.abs
local math_ceil = math.ceil
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local CreateFrame = _G.CreateFrame
local UIParent = _G.UIParent
local InCombatLockdown = _G.InCombatLockdown
local hooksecurefunc = _G.hooksecurefunc
local issecretvalue = sfui.safety.issecretvalue

local playerauras = sfui.playerauras

-- Weak-keyed side tables: NEVER write custom properties onto Blizzard aura frames or buttons.
local _buttonState = setmetatable({}, { __mode = "k" })
local _bucketState = setmetatable({}, { __mode = "k" })
local _hookedFontObjects = setmetatable({}, { __mode = "k" })

local _dispelColorCurve = nil
local _pendingCombatSync = false
local _initialized = false
local _inEditMode = false

local EDGE_SIZE_DEFAULT = 1
local WHITE_TEX = "Interface\\Buttons\\WHITE8X8"

local DEBUFF_FALLBACK_COLORS = {
    Magic   = { 0.20, 0.60, 1.00, 1.0 },
    Curse   = { 0.60, 0.00, 1.00, 1.0 },
    Disease = { 0.60, 0.40, 0.00, 1.0 },
    Poison  = { 0.00, 0.60, 0.00, 1.0 },
    Bleed   = { 0.80, 0.10, 0.10, 1.0 },
    Enrage  = { 0.80, 0.10, 0.10, 1.0 },
    None    = { 0.80, 0.10, 0.10, 1.0 },
}

local TEMP_ENCHANT_COLOR = { 0.65, 0.25, 0.95, 1.0 }

local BUCKETS = {
    {
        key = "buffs",
        globalName = "BuffFrame",
        moverKey = "playerBuffs",
        label = "player buffs",
        preferredPoint = "TOPRIGHT",
        defaultPos = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -16, y = -16 },
        previewCount = 6,
        previewColor = { 0.25, 0.75, 1.00, 0.35 },
        optional = false,
    },
    {
        key = "debuffs",
        globalName = "DebuffFrame",
        moverKey = "playerDebuffs",
        label = "player debuffs",
        preferredPoint = "TOPRIGHT",
        defaultPos = { point = "TOPRIGHT", relPoint = "TOPRIGHT", x = -16, y = -110 },
        previewCount = 4,
        previewColor = { 0.90, 0.25, 0.25, 0.35 },
        optional = false,
    },
    {
        key = "externalDefensives",
        globalName = "ExternalDefensivesFrame",
        moverKey = "playerExternalDefensives",
        label = "external defensives",
        preferredPoint = "CENTER",
        defaultPos = { point = "CENTER", relPoint = "CENTER", x = 0, y = -120 },
        previewCount = 3,
        previewColor = { 0.95, 0.75, 0.20, 0.35 },
        optional = true,
    },
}

-- =============================================================================
--  Database Helpers
-- =============================================================================
local function EnsureBucketDefaults(dst, def)
    if type(dst) ~= "table" then dst = {} end
    if type(def) ~= "table" then return dst end
    for k, v in pairs(def) do
        if dst[k] == nil and k ~= "pos" then
            dst[k] = v
        end
    end
    return dst
end

function playerauras.GetDB()
    local cfgDefaults = (sfui.config and sfui.config.playerAuras) or {}
    if not _G.SfuiDB then
        local db = {}
        for k, v in pairs(cfgDefaults) do
            if type(v) == "table" then
                db[k] = EnsureBucketDefaults({}, v)
            else
                db[k] = v
            end
        end
        return db
    end

    _G.SfuiDB.playerAuras = _G.SfuiDB.playerAuras or {}
    local db = _G.SfuiDB.playerAuras
    for k, v in pairs(cfgDefaults) do
        if type(v) == "table" then
            db[k] = EnsureBucketDefaults(db[k], v)
        elseif db[k] == nil then
            db[k] = v
        end
    end
    return db
end

function playerauras.GetBucketDB(key)
    local db = playerauras.GetDB()
    return db and db[key]
end

local function FindBucket(key)
    for _, b in ipairs(BUCKETS) do
        if b.key == key then
            return b
        end
    end
    return nil
end

-- =============================================================================
--  Theme & Style Helpers
-- =============================================================================
local function GetDefaultBorderColor()
    if sfui.theme and sfui.theme.GetTheme and sfui.theme.GetActiveThemeID then
        local t = sfui.theme.GetTheme(sfui.theme.GetActiveThemeID())
        local col = (t and t.colors and t.colors.borderColor) or (t and t.window and t.window.borderColor)
        if type(col) == "table" and col[1] then
            return col[1], col[2], col[3], col[4] or 1
        end
    end
    local app = sfui.config and sfui.config.appearance and sfui.config.appearance.borderColor
    if type(app) == "table" and app[1] then
        return app[1], app[2], app[3], app[4] or 1
    end
    return 0, 0, 0, 1
end

local function ResolveIconStyle(db)
    local squareIcons = true
    local borderPx = EDGE_SIZE_DEFAULT
    local enableMasque = false

    if db.syncGlobalStyle ~= false then
        local igs = _G.SfuiDB and _G.SfuiDB.iconGlobalSettings
        local gdef = (sfui.config and sfui.config.icon_panel_global_defaults) or {}

        if igs and igs.squareIcons ~= nil then
            squareIcons = igs.squareIcons
        elseif gdef.squareIcons ~= nil then
            squareIcons = gdef.squareIcons
        end

        local showBorder = gdef.showBorder
        if igs and igs.showBorder ~= nil then
            showBorder = igs.showBorder
        end
        borderPx = showBorder and 2 or 1

        if igs and igs.enableMasque ~= nil then
            enableMasque = igs.enableMasque
        elseif gdef.enableMasque ~= nil then
            enableMasque = gdef.enableMasque
        end
    end

    return squareIcons, borderPx, enableMasque
end

local function EnsureDispelColorCurve()
    if _dispelColorCurve then return _dispelColorCurve end
    if not (_G.C_CurveUtil and _G.C_CurveUtil.CreateColorCurve) then return nil end

    local curve = _G.C_CurveUtil.CreateColorCurve()
    if not curve then return nil end

    if curve.SetType and _G.Enum and _G.Enum.LuaCurveType and _G.Enum.LuaCurveType.Step then
        curve:SetType(_G.Enum.LuaCurveType.Step)
    end

    local function AddDispelPoint(x, cTbl, fr, fg, fb)
        local r = (cTbl and cTbl.r) or fr
        local g = (cTbl and cTbl.g) or fg
        local b = (cTbl and cTbl.b) or fb
        if _G.CreateColor then
            curve:AddPoint(x, _G.CreateColor(r, g, b, 1))
        end
    end

    -- Enum.AuraDispelType numeric IDs: 0=None, 1=Magic, 2=Curse, 3=Disease, 4=Poison, 9=Enrage, 11=Bleed
    AddDispelPoint(0, _G.DEBUFF_TYPE_NONE_COLOR, 0.80, 0.10, 0.10)
    AddDispelPoint(1, _G.DEBUFF_TYPE_MAGIC_COLOR, 0.20, 0.60, 1.00)
    AddDispelPoint(2, _G.DEBUFF_TYPE_CURSE_COLOR, 0.60, 0.00, 1.00)
    AddDispelPoint(3, _G.DEBUFF_TYPE_DISEASE_COLOR, 0.60, 0.40, 0.00)
    AddDispelPoint(4, _G.DEBUFF_TYPE_POISON_COLOR, 0.00, 0.60, 0.00)
    AddDispelPoint(9, _G.DEBUFF_TYPE_BLEED_COLOR, 0.80, 0.10, 0.10)
    AddDispelPoint(11, _G.DEBUFF_TYPE_BLEED_COLOR, 0.80, 0.10, 0.10)

    _dispelColorCurve = curve
    return _dispelColorCurve
end

local function ApplyEdgeVertexColor(state, r, g, b, a)
    if not state or not state.edges then return end
    for i = 1, 4 do
        state.edges[i]:SetVertexColor(r, g, b, a or 1)
    end
end

local function SetEdgesShown(state, shown)
    if not state or not state.edges then return end
    for i = 1, 4 do
        state.edges[i]:SetShown(shown)
    end
end

local function CanQueryUnitAuraColor(unit, auraInstanceID)
    if issecretvalue and (issecretvalue(unit) or issecretvalue(auraInstanceID)) then
        return false
    end
    if auraInstanceID == nil then
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    local cSecrets = _G.C_Secrets
    if cSecrets then
        if cSecrets.ShouldAurasBeSecret and cSecrets.ShouldAurasBeSecret() then
            return false
        end
        if cSecrets.ShouldUnitAuraInstanceBeSecret and cSecrets.ShouldUnitAuraInstanceBeSecret(unit, auraInstanceID) then
            return false
        end
    end
    return true
end

local function UpdateButtonBorderColor(aura)
    if not aura or aura.isAuraAnchor then return end
    local state = _buttonState[aura]
    if not state or not state.wrap then return end

    local db = playerauras.GetDB()
    if db.enabled == false then
        SetEdgesShown(state, false)
        return
    end

    local auraType = aura.auraType
    local isColoredSpecial = false

    if db.showDebuffBorderColor ~= false then
        if auraType == "TempEnchant" then
            SetEdgesShown(state, true)
            ApplyEdgeVertexColor(state, TEMP_ENCHANT_COLOR[1], TEMP_ENCHANT_COLOR[2], TEMP_ENCHANT_COLOR[3], TEMP_ENCHANT_COLOR[4])
            return
        elseif auraType == "Debuff" or auraType == "DeadlyDebuff" then
            isColoredSpecial = true
            SetEdgesShown(state, true)

            local info = aura.buttonInfo
            local dt = info and info.debuffType
            local dtSecret = issecretvalue and issecretvalue(dt)
            if not dtSecret and dt ~= nil then
                local bCol = (_G.DebuffTypeColor and _G.DebuffTypeColor[dt])
                if bCol then
                    ApplyEdgeVertexColor(state, bCol.r, bCol.g, bCol.b, 1)
                    return
                end
                local fCol = DEBUFF_FALLBACK_COLORS[dt]
                if fCol then
                    ApplyEdgeVertexColor(state, fCol[1], fCol[2], fCol[3], fCol[4] or 1)
                    return
                end
            end

            if _G.C_UnitAuras and _G.C_UnitAuras.GetAuraDispelTypeColor and info then
                local unit = aura.unit or (_G.PlayerFrame and _G.PlayerFrame.unit) or "player"
                if CanQueryUnitAuraColor(unit, info.auraInstanceID) then
                    local curve = EnsureDispelColorCurve()
                    if curve then
                        local col = _G.C_UnitAuras.GetAuraDispelTypeColor(unit, info.auraInstanceID, curve)
                        if col and col.GetRGBA then
                            for i = 1, 4 do
                                state.edges[i]:SetVertexColor(col:GetRGBA())
                            end
                            return
                        end
                    end
                else
                    _pendingCombatSync = true
                end
            elseif dtSecret then
                _pendingCombatSync = true
            end

            local defRed = (_G.DebuffTypeColor and _G.DebuffTypeColor["none"]) or DEBUFF_FALLBACK_COLORS.None
            ApplyEdgeVertexColor(state, defRed.r or defRed[1], defRed.g or defRed[2], defRed.b or defRed[3], 1)
            return
        end
    end

    if state.wrap._isMasqued and not isColoredSpecial then
        SetEdgesShown(state, false)
        return
    end

    SetEdgesShown(state, true)
    local br, bg, bb, ba = GetDefaultBorderColor()
    ApplyEdgeVertexColor(state, br, bg, bb, ba)
end

-- =============================================================================
--  Button Skinning (Taint-Free Weak Table State)
-- =============================================================================
local function EnsureButtonState(aura)
    local state = _buttonState[aura]
    if state then return state end

    local wrap = CreateFrame("Frame", nil, aura)
    if wrap.EnableMouse then wrap:EnableMouse(false) end
    wrap:SetAllPoints(aura.Icon)
    if wrap.SetFrameLevel and aura.GetFrameLevel then
        wrap:SetFrameLevel((aura:GetFrameLevel() or 1) + 1)
    end

    local edges = {}
    for i = 1, 4 do
        local t = wrap:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetTexture(WHITE_TEX)
        edges[i] = t
    end

    -- top, bottom, left, right
    edges[1]:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
    edges[1]:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", 0, 0)
    edges[2]:SetPoint("BOTTOMLEFT", wrap, "BOTTOMLEFT", 0, 0)
    edges[2]:SetPoint("BOTTOMRIGHT", wrap, "BOTTOMRIGHT", 0, 0)
    edges[3]:SetPoint("TOPLEFT", wrap, "TOPLEFT", 0, 0)
    edges[3]:SetPoint("BOTTOMLEFT", wrap, "BOTTOMLEFT", 0, 0)
    edges[4]:SetPoint("TOPRIGHT", wrap, "TOPRIGHT", 0, 0)
    edges[4]:SetPoint("BOTTOMRIGHT", wrap, "BOTTOMRIGHT", 0, 0)

    state = {
        wrap = wrap,
        edges = edges,
        masqueRegions = { Icon = aura.Icon },
        updateHooked = false,
        borderPx = nil,
    }
    _buttonState[aura] = state
    return state
end

local function LayoutEdges(state, px)
    if state.borderPx == px then return end
    state.borderPx = px
    state.edges[1]:SetHeight(px)
    state.edges[2]:SetHeight(px)
    state.edges[3]:SetWidth(px)
    state.edges[4]:SetWidth(px)
end

local function ApplyDurationFont(fontString)
    if not fontString or not fontString.SetFont then return end
    local db = playerauras.GetDB()
    if db.enabled == false then return end
    local size = db.durationFontSize or 11
    sfui.common.apply_font(fontString, size)
end

local function SkinAuraButton(aura, shouldSkin)
    if not aura or aura.isAuraAnchor then return end
    if not aura.Icon or not aura.Icon.SetTexCoord then return end

    local db = playerauras.GetDB()
    local state = EnsureButtonState(aura)
    local active = (shouldSkin ~= false) and (db.enabled ~= false)

    if not state.updateHooked and aura.Update then
        state.updateHooked = true
        hooksecurefunc(aura, "Update", function(self)
            local curDb = playerauras.GetDB()
            if curDb.enabled == false then return end
            local parent = self.GetParent and self:GetParent()
            local owner = parent and parent.GetParent and parent:GetParent()
            local bState = owner and _bucketState[owner]
            if bState and bState.bucket then
                local bCfg = curDb[bState.bucket.key]
                if not bCfg or bCfg.enabled == false then return end
            end
            if self.DebuffBorder and self.DebuffBorder.SetAlpha then
                self.DebuffBorder:SetAlpha(0)
            end
            if self.TempEnchantBorder and self.TempEnchantBorder.SetAlpha then
                self.TempEnchantBorder:SetAlpha(0)
            end
            UpdateButtonBorderColor(self)
        end)
    end

    if not active then
        if aura.DebuffBorder and aura.DebuffBorder.SetAlpha then
            aura.DebuffBorder:SetAlpha(1)
        end
        if aura.TempEnchantBorder and aura.TempEnchantBorder.SetAlpha then
            aura.TempEnchantBorder:SetAlpha(1)
        end
        aura.Icon:SetTexCoord(0, 1, 0, 1)
        SetEdgesShown(state, false)
        return
    end

    if aura.DebuffBorder and aura.DebuffBorder.SetAlpha then
        aura.DebuffBorder:SetAlpha(0)
    end
    if aura.TempEnchantBorder and aura.TempEnchantBorder.SetAlpha then
        aura.TempEnchantBorder:SetAlpha(0)
    end

    local squareIcons, borderPx, enableMasque = ResolveIconStyle(db)

    -- Masque sync exclusively on our sfui-owned child wrapper (never on Blizzard's button)
    if db.syncGlobalStyle ~= false and sfui.common and sfui.common.sync_masque then
        sfui.common.sync_masque(state.wrap, state.masqueRegions)
    elseif state.wrap._isMasqued and not (InCombatLockdown and InCombatLockdown()) then
        local LibStub = _G.LibStub
        local Masque = LibStub and LibStub("Masque", true)
        local group = Masque and Masque:Group("sfui")
        if group and group.RemoveButton then
            group:RemoveButton(state.wrap)
            state.wrap._isMasqued = false
        end
    end

    if not (state.wrap._isMasqued and enableMasque) then
        if squareIcons and sfui.common and sfui.common.set_square_icon_coords then
            sfui.common.set_square_icon_coords(aura.Icon)
        else
            aura.Icon:SetTexCoord(0, 1, 0, 1)
        end
        LayoutEdges(state, borderPx)
    else
        LayoutEdges(state, 1)
    end

    if aura.Duration and aura.Duration.SetFont then
        if not _hookedFontObjects[aura.Duration] and aura.Duration.SetFontObject then
            _hookedFontObjects[aura.Duration] = true
            hooksecurefunc(aura.Duration, "SetFontObject", function(fs)
                ApplyDurationFont(fs)
            end)
        end
        sfui.common.apply_font(aura.Duration, db.durationFontSize or 11)
    end

    if aura.Count and aura.Count.SetFont then
        sfui.common.apply_font(aura.Count, db.countFontSize or 12)
        aura.Count:ClearAllPoints()
        aura.Count:SetPoint("BOTTOMRIGHT", aura.Icon, "BOTTOMRIGHT", -2, 2)
        if aura.Count.SetJustifyH then
            aura.Count:SetJustifyH("RIGHT")
        end
    end

    UpdateButtonBorderColor(aura)
end

-- =============================================================================
--  Bucket Layout Metrics, Sizing & Grid Arrangement
-- =============================================================================
local function GetBucketLayoutMetrics(bucket, frame, db, bucketCfg)
    local container = frame.AuraContainer
    local isHorizontal = true
    if not bucketCfg.overrideLayout and container and container.isHorizontal == false then
        isHorizontal = false
    end

    local iconSize, spacing, perRow, growUp, growRight
    if bucketCfg.overrideLayout then
        iconSize = math_max(16, bucketCfg.iconSize or 36)
        spacing = math_max(0, bucketCfg.spacing or 4)
        perRow = math_max(1, bucketCfg.perRow or 12)
        growUp = bucketCfg.growUp == true
        growRight = bucketCfg.growRight == true
    else
        local scale = (container and container.iconScale) or 1
        iconSize = math_max(16, math_floor(30 * scale + 0.5))
        spacing = math_max(0, math_floor(((container and container.iconPadding) or 5) * scale + 0.5))
        perRow = math_max(1, (container and container.iconStride) or 12)
        growUp = (container and container.addIconsToTop) == true
        growRight = (container and container.addIconsToRight) == true
    end

    local durReserve = math_max(12, (db.durationFontSize or 11) + math_abs(db.durationOffsetY or -2) + 2)
    local cellW = isHorizontal and iconSize or (iconSize + 30)
    local cellH = isHorizontal and (iconSize + durReserve) or iconSize

    return {
        isHorizontal = isHorizontal,
        iconSize = iconSize,
        spacing = spacing,
        perRow = perRow,
        growUp = growUp,
        growRight = growRight,
        cellW = cellW,
        cellH = cellH,
    }
end

local function ComputeAnchorPoint(bucketCfg, m)
    if bucketCfg.center then
        if m.isHorizontal then
            return m.growUp and "BOTTOM" or "TOP"
        else
            return m.growRight and "LEFT" or "RIGHT"
        end
    end
    local v = m.growUp and "BOTTOM" or "TOP"
    local h = m.growRight and "LEFT" or "RIGHT"
    return v .. h
end

local function ComputeAnchorDimensions(m)
    if m.isHorizontal then
        local w = m.perRow * m.cellW + math_max(0, m.perRow - 1) * m.spacing
        local h = m.cellH
        return math_max(m.cellW, w), math_max(m.cellH, h)
    else
        local w = m.cellW
        local h = m.perRow * m.cellH + math_max(0, m.perRow - 1) * m.spacing
        return math_max(m.cellW, w), math_max(m.cellH, h)
    end
end

local function ApplyButtonGeometry(aura, m, db)
    if aura.SetScale then aura:SetScale(1) end
    if aura.SetSize then aura:SetSize(m.cellW, m.cellH) end

    local icon = aura.Icon
    if icon then
        if icon.SetSize then icon:SetSize(m.iconSize, m.iconSize) end
        icon:ClearAllPoints()
        if m.isHorizontal then
            local iconPt = m.growUp and "BOTTOM" or "TOP"
            icon:SetPoint(iconPt, aura, iconPt, 0, 0)
        else
            local iconPt = m.growRight and "LEFT" or "RIGHT"
            icon:SetPoint(iconPt, aura, iconPt, 0, 0)
        end

        if aura.Duration then
            aura.Duration:ClearAllPoints()
            if m.isHorizontal then
                local durPt = m.growUp and "BOTTOM" or "TOP"
                local relPt = m.growUp and "TOP" or "BOTTOM"
                local offY = m.growUp and math_abs(db.durationOffsetY or -2) or (db.durationOffsetY or -2)
                aura.Duration:SetPoint(durPt, icon, relPt, 0, offY)
            else
                local durPt = m.growRight and "LEFT" or "RIGHT"
                local relPt = m.growRight and "RIGHT" or "LEFT"
                aura.Duration:SetPoint(durPt, icon, relPt, m.growRight and 3 or -3, 0)
            end
        end
    end
end

local function LayoutListInGrid(list, container, m, isCentered, startLine)
    local count = #list
    if count == 0 then return end

    local perRow = m.perRow
    local cellW = m.cellW
    local cellH = m.cellH
    local spacing = m.spacing

    if m.isHorizontal then
        local yDir = m.growUp and 1 or -1
        local vPoint = m.growUp and "BOTTOM" or "TOP"

        for i = 1, count do
            local aura = list[i]
            local row = math_floor((i - 1) / perRow) + startLine
            local col = (i - 1) % perRow
            local lineStart = math_floor((i - 1) / perRow) * perRow + 1
            local rowCount = math_min(perRow, count - lineStart + 1)
            local y = yDir * row * (cellH + spacing)

            aura:ClearAllPoints()
            if isCentered then
                local rowWidth = rowCount * cellW + math_max(0, rowCount - 1) * spacing
                local x = -(rowWidth / 2) + (col * (cellW + spacing)) + (cellW / 2)
                aura:SetPoint(vPoint, container, vPoint, x, y)
            else
                local xDir = m.growRight and 1 or -1
                local hPoint = m.growRight and "LEFT" or "RIGHT"
                local pt = vPoint .. hPoint
                local x = xDir * col * (cellW + spacing)
                aura:SetPoint(pt, container, pt, x, y)
            end
        end
    else
        local xDir = m.growRight and 1 or -1
        local hPoint = m.growRight and "LEFT" or "RIGHT"

        for i = 1, count do
            local aura = list[i]
            local colIdx = math_floor((i - 1) / perRow) + startLine
            local rowIdx = (i - 1) % perRow
            local lineStart = math_floor((i - 1) / perRow) * perRow + 1
            local colCount = math_min(perRow, count - lineStart + 1)
            local x = xDir * colIdx * (cellW + spacing)

            aura:ClearAllPoints()
            if isCentered then
                local colHeight = colCount * cellH + math_max(0, colCount - 1) * spacing
                local y = (colHeight / 2) - (rowIdx * (cellH + spacing)) - (cellH / 2)
                aura:SetPoint(hPoint, container, hPoint, x, y)
            else
                local yDir = m.growUp and 1 or -1
                local vPoint = m.growUp and "BOTTOM" or "TOP"
                local pt = vPoint .. hPoint
                local y = yDir * rowIdx * (cellH + spacing)
                aura:SetPoint(pt, container, pt, x, y)
            end
        end
    end
end

local function SyncCollapseButtonVisibility(frame, db)
    local btn = frame and frame.CollapseAndExpandButton
    if not btn then return end

    if db.enabled ~= false and db.hideCollapseButton ~= false then
        if btn.SetAlpha then btn:SetAlpha(0) end
        if btn.EnableMouse and not (InCombatLockdown and InCombatLockdown()) then
            btn:EnableMouse(false)
        end
    else
        if btn.SetAlpha then btn:SetAlpha(1) end
        if btn.EnableMouse and not (InCombatLockdown and InCombatLockdown()) then
            btn:EnableMouse(true)
        end
    end
end

local function LayoutBucket(bucket)
    local frame = _G[bucket.globalName]
    if not frame or not frame.AuraContainer then return end
    local bState = _bucketState[frame]
    if not bState or bState.layingOut then return end

    local db = playerauras.GetDB()
    local bucketCfg = db[bucket.key]
    if not bucketCfg then return end

    bState.layingOut = true

    if db.enabled == false or bucketCfg.enabled == false then
        if frame.ConsolidatedBuffs then
            SkinAuraButton(frame.ConsolidatedBuffs, false)
        end
        for _, aura in ipairs(frame.auraFrames or {}) do
            if not aura.isAuraAnchor then
                SkinAuraButton(aura, false)
            end
        end
        SyncCollapseButtonVisibility(frame, db)
        bState.layingOut = false
        return
    end

    local m = GetBucketLayoutMetrics(bucket, frame, db, bucketCfg)
    local container = frame.AuraContainer
    local anchorPt = ComputeAnchorPoint(bucketCfg, m)

    if frame == _G.BuffFrame then
        SyncCollapseButtonVisibility(frame, db)
    end

    local visibleAuras = {}
    local privateAnchors = {}

    if frame.ConsolidatedBuffs and frame.ConsolidatedBuffs.ShouldShow and frame.ConsolidatedBuffs:ShouldShow() then
        SkinAuraButton(frame.ConsolidatedBuffs)
        ApplyButtonGeometry(frame.ConsolidatedBuffs, m, db)
        visibleAuras[#visibleAuras + 1] = frame.ConsolidatedBuffs
    end

    for _, aura in ipairs(frame.auraFrames or {}) do
        if aura.isAuraAnchor then
            ApplyButtonGeometry(aura, m, db)
            privateAnchors[#privateAnchors + 1] = aura
        else
            SkinAuraButton(aura)
            ApplyButtonGeometry(aura, m, db)
            if aura:IsShown() then
                visibleAuras[#visibleAuras + 1] = aura
            end
        end
    end

    local anchorW, anchorH = ComputeAnchorDimensions(m)
    if not (InCombatLockdown and InCombatLockdown()) then
        if bState.anchorFrame then
            bState.anchorFrame:SetSize(anchorW, anchorH)
        end
        if frame.SetSize then
            bState.repositioning = true
            frame:SetSize(anchorW, anchorH)
            bState.repositioning = false
        end
    end

    container:ClearAllPoints()
    if frame == _G.BuffFrame and frame.CollapseAndExpandButton and db.hideCollapseButton == false
        and not bucketCfg.center and frame.CollapseAndExpandButton:IsShown() then
        local cbtn = frame.CollapseAndExpandButton
        if m.isHorizontal then
            if m.growRight then
                container:SetPoint(anchorPt, cbtn, (m.growUp and "BOTTOMRIGHT" or "TOPRIGHT"), m.spacing, 0)
            else
                container:SetPoint(anchorPt, cbtn, (m.growUp and "BOTTOMLEFT" or "TOPLEFT"), -m.spacing, 0)
            end
        else
            if m.growUp then
                container:SetPoint(anchorPt, cbtn, (m.growRight and "TOPLEFT" or "TOPRIGHT"), 0, m.spacing)
            else
                container:SetPoint(anchorPt, cbtn, (m.growRight and "BOTTOMLEFT" or "BOTTOMRIGHT"), 0, -m.spacing)
            end
        end
    else
        container:SetPoint(anchorPt, frame, anchorPt, 0, 0)
    end

    LayoutListInGrid(visibleAuras, container, m, bucketCfg.center == true, 0)

    if #privateAnchors > 0 then
        local startLine = (#visibleAuras > 0) and math_ceil(#visibleAuras / m.perRow) or 0
        LayoutListInGrid(privateAnchors, container, m, bucketCfg.center == true, startLine)
    end

    -- Sync preview strip squares if mover edit mode is active
    if bState.previewIcons and bState.previewFrame and bState.previewFrame:IsShown() then
        local previewList = {}
        local pCount = math_min(#bState.previewIcons, m.perRow)
        for i = 1, pCount do
            local p = bState.previewIcons[i]
            p:SetSize(m.iconSize, m.iconSize)
            p:Show()
            previewList[i] = p
        end
        for i = pCount + 1, #bState.previewIcons do
            bState.previewIcons[i]:Hide()
        end
        LayoutListInGrid(previewList, bState.previewFrame, m, bucketCfg.center == true, 0)
    end

    if sfui.movers and sfui.movers.isUnlocked and sfui.movers.list and sfui.movers.list[bucket.moverKey] then
        local mv = sfui.movers.list[bucket.moverKey]
        if mv and not (InCombatLockdown and InCombatLockdown()) then
            mv:SetSize(anchorW, anchorH)
        end
    end

    bState.layingOut = false
end

-- =============================================================================
--  Positioning & sfui.movers Integration
-- =============================================================================
local function ApplyBucketPosition(bucket)
    local frame = _G[bucket.globalName]
    if not frame then return end
    local bState = _bucketState[frame]
    if not bState or not bState.anchorFrame then return end

    local db = playerauras.GetDB()
    local bucketCfg = db[bucket.key]
    if not bucketCfg or db.enabled == false or bucketCfg.enabled == false then
        return
    end

    if InCombatLockdown and InCombatLockdown() then
        _pendingCombatSync = true
        return
    end

    local pos = bucketCfg.pos or bucket.defaultPos
    local pt = pos.point or bucket.defaultPos.point
    local relPt = pos.relPoint or pt
    local x = pos.x or 0
    local y = pos.y or 0

    bState.anchorFrame:ClearAllPoints()
    bState.anchorFrame:SetPoint(pt, UIParent, relPt, x, y)

    local m = GetBucketLayoutMetrics(bucket, frame, db, bucketCfg)
    local anchorPt = ComputeAnchorPoint(bucketCfg, m)

    bState.repositioning = true
    frame:ClearAllPoints()
    frame:SetPoint(anchorPt, bState.anchorFrame, anchorPt, 0, 0)
    bState.repositioning = false
end

local function CreatePreviewStrip(anchorFrame, bucket)
    local pf = CreateFrame("Frame", nil, anchorFrame)
    pf:SetAllPoints(anchorFrame)
    if pf.EnableMouse then pf:EnableMouse(false) end
    pf:Hide()

    local icons = {}
    local col = bucket.previewColor or { 0.3, 0.8, 1.0, 0.35 }
    for i = 1, (bucket.previewCount or 4) do
        local box = CreateFrame("Frame", nil, pf)
        box:SetSize(32, 32)
        local bg = box:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetTexture(WHITE_TEX)
        bg:SetVertexColor(col[1], col[2], col[3], col[4] or 0.35)
        icons[i] = box
    end

    return pf, icons
end

local function EnsureBucketHooked(bucket)
    local frame = _G[bucket.globalName]
    if not frame or _bucketState[frame] then return end

    local anchorFrame = CreateFrame("Frame", "SfuiPlayerAurasAnchor_" .. bucket.key, UIParent)
    anchorFrame:SetSize(240, 48)
    if anchorFrame.SetClampedToScreen then anchorFrame:SetClampedToScreen(true) end
    if anchorFrame.EnableMouse then anchorFrame:EnableMouse(false) end

    local previewFrame, previewIcons = CreatePreviewStrip(anchorFrame, bucket)

    local bState = {
        bucket = bucket,
        anchorFrame = anchorFrame,
        previewFrame = previewFrame,
        previewIcons = previewIcons,
        repositioning = false,
        layingOut = false,
    }
    _bucketState[frame] = bState

    if sfui.movers and sfui.movers.Register then
        sfui.movers.Register(anchorFrame, {
            key = bucket.moverKey,
            label = bucket.label,
            preferredPoint = bucket.preferredPoint or "TOPRIGHT",
            customSize = function()
                local db = playerauras.GetDB()
                local bucketCfg = db[bucket.key] or {}
                local m = GetBucketLayoutMetrics(bucket, frame, db, bucketCfg)
                return ComputeAnchorDimensions(m)
            end,
            getPoint = function()
                local db = playerauras.GetDB()
                local bucketCfg = db[bucket.key]
                local pos = (bucketCfg and bucketCfg.pos) or bucket.defaultPos
                local pt = pos.point or bucket.defaultPos.point
                local relPt = pos.relPoint or pt
                return pt, UIParent, relPt, pos.x or 0, pos.y or 0
            end,
            setPoint = function(point, _, relPoint, x, y)
                local bucketCfg = playerauras.GetBucketDB(bucket.key)
                if bucketCfg then
                    bucketCfg.pos = {
                        point = point or bucket.defaultPos.point,
                        relPoint = relPoint or point or bucket.defaultPos.relPoint,
                        x = math_floor((x or 0) + 0.5),
                        y = math_floor((y or 0) + 0.5),
                    }
                end
                ApplyBucketPosition(bucket)
            end,
            resetPosition = function()
                playerauras.ResetBucketPosition(bucket.key)
            end,
            isEnabled = function()
                local db = playerauras.GetDB()
                local bucketCfg = db[bucket.key]
                return db.enabled ~= false and (not bucketCfg or bucketCfg.enabled ~= false)
            end,
            onEnterEditMode = function()
                if bState.previewFrame then
                    bState.previewFrame:Show()
                end
                LayoutBucket(bucket)
            end,
            onExitEditMode = function()
                if bState.previewFrame then
                    bState.previewFrame:Hide()
                end
                LayoutBucket(bucket)
            end,
        })
    end

    -- Anti-snapback hook on SetPoint
    hooksecurefunc(frame, "SetPoint", function(self)
        local curState = _bucketState[self]
        if not curState or curState.repositioning then return end
        local db = playerauras.GetDB()
        local bucketCfg = db[bucket.key]
        if db.enabled == false or not bucketCfg or bucketCfg.enabled == false then return end
        if InCombatLockdown and InCombatLockdown() then
            _pendingCombatSync = true
            return
        end
        ApplyBucketPosition(bucket)
    end)

    -- Hooks for layout / aura updates
    if frame.UpdateGridLayout then
        hooksecurefunc(frame, "UpdateGridLayout", function()
            ApplyBucketPosition(bucket)
            LayoutBucket(bucket)
        end)
    end
    if frame.AuraContainer and frame.AuraContainer.UpdateGridLayout then
        hooksecurefunc(frame.AuraContainer, "UpdateGridLayout", function()
            LayoutBucket(bucket)
        end)
    end
    if frame.UpdateAuraContainerAnchor then
        hooksecurefunc(frame, "UpdateAuraContainerAnchor", function()
            LayoutBucket(bucket)
        end)
    end
    if frame.UpdateAuraButtons then
        hooksecurefunc(frame, "UpdateAuraButtons", function()
            LayoutBucket(bucket)
        end)
    end
    if frame.RefreshConsolidationFrameVisibility then
        hooksecurefunc(frame, "RefreshConsolidationFrameVisibility", function()
            SyncCollapseButtonVisibility(frame, playerauras.GetDB())
        end)
    end
end

-- =============================================================================
--  Public Refresh & Reset APIs
-- =============================================================================
function playerauras.RefreshBucket(key)
    local bucket = FindBucket(key)
    if not bucket then return end
    EnsureBucketHooked(bucket)

    local db = playerauras.GetDB()
    local bucketCfg = db[bucket.key]
    local frame = _G[bucket.globalName]
    if not frame then return end

    if db.enabled == false or not bucketCfg or bucketCfg.enabled == false then
        LayoutBucket(bucket)
        if frame.UpdateGridLayout and not _inEditMode then
            frame:UpdateGridLayout()
        end
        return
    end

    ApplyBucketPosition(bucket)
    LayoutBucket(bucket)
end

function playerauras.RefreshAll()
    for _, bucket in ipairs(BUCKETS) do
        local frame = _G[bucket.globalName]
        if frame then
            EnsureBucketHooked(bucket)
            playerauras.RefreshBucket(bucket.key)
        end
    end
end

function playerauras.ResetBucketPosition(key)
    local bucket = FindBucket(key)
    if not bucket then return end
    local bucketCfg = playerauras.GetBucketDB(key)
    if bucketCfg then
        bucketCfg.pos = nil
    end
    ApplyBucketPosition(bucket)

    if sfui.movers and sfui.movers.list and sfui.movers.list[bucket.moverKey] then
        local mv = sfui.movers.list[bucket.moverKey]
        local pos = bucket.defaultPos
        if mv and not (InCombatLockdown and InCombatLockdown()) then
            mv:ClearAllPoints()
            mv:SetPoint(pos.point, UIParent, pos.relPoint, pos.x, pos.y)
        end
    end
end

function playerauras.ResetPositions()
    for _, bucket in ipairs(BUCKETS) do
        playerauras.ResetBucketPosition(bucket.key)
    end
end

function playerauras.ApplyTheme()
    local db = playerauras.GetDB()
    if db.enabled == false then return end
    for _, bucket in ipairs(BUCKETS) do
        local bCfg = db[bucket.key]
        local frame = _G[bucket.globalName]
        if frame and bCfg and bCfg.enabled ~= false then
            for _, aura in ipairs(frame.auraFrames or {}) do
                if not aura.isAuraAnchor then
                    UpdateButtonBorderColor(aura)
                end
            end
            if frame.ConsolidatedBuffs then
                UpdateButtonBorderColor(frame.ConsolidatedBuffs)
            end
        end
    end
end

-- =============================================================================
--  Lifecycle Events
-- =============================================================================
function playerauras.Initialize()
    if _initialized then
        playerauras.RefreshAll()
        return
    end
    _initialized = true
    playerauras.RefreshAll()
end

if sfui.events and sfui.events.RegisterEvent then
    sfui.events.RegisterEvent("PLAYER_LOGIN", playerauras.Initialize)
    sfui.events.RegisterEvent("PLAYER_ENTERING_WORLD", function()
        playerauras.Initialize()
    end)
    sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if _pendingCombatSync then
            _pendingCombatSync = false
            playerauras.RefreshAll()
        end
    end)
end

if sfui.events and sfui.events.RegisterMessage then
    sfui.events.RegisterMessage("SFUI_THEME_CHANGED", function()
        playerauras.ApplyTheme()
    end)
end

if _G.EventRegistry and _G.EventRegistry.RegisterCallback then
    _G.EventRegistry:RegisterCallback("EditMode.Enter", function()
        _inEditMode = true
    end, playerauras)
    _G.EventRegistry:RegisterCallback("EditMode.Exit", function()
        _inEditMode = false
        if _G.C_Timer and _G.C_Timer.After then
            _G.C_Timer.After(0, playerauras.RefreshAll)
        else
            playerauras.RefreshAll()
        end
    end, playerauras)
end
