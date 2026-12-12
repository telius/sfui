local addonName, addon = ...
sfui = sfui or {}
local GameTooltip = sfui.common.get_tooltip()  -- private addon tooltip (methods.md §3.7.2)
sfui.widgets = sfui.widgets or {}
sfui.common = sfui.common or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/core/widgets.lua
--  Standardized UI Factory: Panels, Borders, Buttons, Inputs, Dropdowns
-- ══════════════════════════════════════════════════════════════════════════════

local CreateFrame = _G.CreateFrame
local UIParent    = _G.UIParent
local unpack      = _G.unpack or table.unpack

-- shared, read-only backdrop tables (BackdropTemplateMixin stores them by reference)
local WHITE_TEX = "Interface\\Buttons\\WHITE8x8"
local FLAT_BACKDROP = {
    bgFile   = WHITE_TEX,
    edgeFile = WHITE_TEX,
    edgeSize = 1,
}
local BG_ONLY_BACKDROP = {
    bgFile = WHITE_TEX,
}
sfui.widgets.WHITE_TEX        = WHITE_TEX
sfui.widgets.FLAT_BACKDROP    = FLAT_BACKDROP
sfui.widgets.BG_ONLY_BACKDROP = BG_ONLY_BACKDROP
sfui.common.WHITE_TEX         = WHITE_TEX
sfui.common.FLAT_BACKDROP     = FLAT_BACKDROP
sfui.common.BG_ONLY_BACKDROP  = BG_ONLY_BACKDROP

local pixelBackdropCache = {}
function sfui.widgets.get_pixel_backdrop(edgeSize)
    local es = edgeSize or (sfui.pixelScale or 1)
    if es == 1 then return FLAT_BACKDROP end
    local key = math.floor(es * 1000 + 0.5)
    local bd = pixelBackdropCache[key]
    if not bd then
        bd = {
            bgFile   = WHITE_TEX,
            edgeFile = WHITE_TEX,
            edgeSize = es,
        }
        pixelBackdropCache[key] = bd
    end
    return bd
end
sfui.common.get_pixel_backdrop = sfui.widgets.get_pixel_backdrop

function sfui.widgets.attach_hover_border(frame, normalColor, hoverColor)
    if not frame or not frame.HookScript then return end
    local nc = normalColor or { 0, 0, 0, 1 }
    local hc = hoverColor
        or (sfui.config and sfui.config.appearance and sfui.config.appearance.highlightColor)
        or (sfui.config and sfui.config.colors and sfui.config.colors.purple)
        or { 0.4, 0, 1, 1 }
    frame:HookScript("OnEnter", function(self)
        if self.SetBackdropBorderColor then
            self:SetBackdropBorderColor(hc[1], hc[2], hc[3], hc[4] or 1)
        end
    end)
    frame:HookScript("OnLeave", function(self)
        if self.SetBackdropBorderColor then
            self:SetBackdropBorderColor(nc[1], nc[2], nc[3], nc[4] or 1)
        end
    end)
end
sfui.common.attach_hover_border = sfui.widgets.attach_hover_border

function sfui.widgets.make_draggable(frame, opts)
    if not frame then return end
    opts = opts or {}
    frame:SetMovable(true)
    frame:EnableMouse(true)
    if opts.clamped ~= false then
        frame:SetClampedToScreen(true)
    end
    frame:RegisterForDrag(opts.button or "LeftButton")
    frame:SetScript("OnDragStart", function(self)
        if opts.canDrag and not opts.canDrag(self) then return end
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if opts.onStop then opts.onStop(self) end
    end)
end
sfui.common.make_draggable = sfui.widgets.make_draggable

function sfui.widgets.create_editbox(parent, width, height, opts)
    opts = opts or {}
    local app = sfui.config and sfui.config.appearance
    local ui = sfui.options and sfui.options.ui
    local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    sfui.common.set_pixel_snapping(eb)
    eb:SetSize(width or 140, height or 20)
    eb:SetAutoFocus(false)
    eb:SetFontObject(opts.font or (ui and ui.FONTS and ui.FONTS.body) or (sfui.config and sfui.config.font_chat) or "SfuiFontChat")
    if opts.fontSize and sfui.common.apply_font then
        sfui.common.apply_font(eb, opts.fontSize)
    end
    local inset = opts.textInset or 6
    eb:SetTextInsets(inset, inset, 0, 0)
    if opts.maxLetters then
        eb:SetMaxLetters(opts.maxLetters)
    end

    local bgCol = opts.bgColor or (app and app.editBoxColor) or { 0.05, 0.05, 0.05, 1 }
    local bdCol = opts.borderColor or { 0, 0, 0, 1 }
    local focusCol = opts.focusBorderColor or (app and app.highlightColor) or { 0.4, 0, 1, 1 }
    eb:SetBackdrop(FLAT_BACKDROP)
    eb:SetBackdropColor(bgCol[1], bgCol[2], bgCol[3], bgCol[4] or 1)
    eb:SetBackdropBorderColor(bdCol[1], bdCol[2], bdCol[3], bdCol[4] or 1)

    if opts.placeholder and opts.placeholder ~= "" then
        local ph = eb:CreateFontString(nil, "OVERLAY", opts.placeholderFont or (ui and ui.FONTS and ui.FONTS.muted) or "SfuiFontHighlightSmall")
        if sfui.common.clear_font_shadow then
            sfui.common.clear_font_shadow(ph)
        end
        ph:SetPoint("LEFT", eb, "LEFT", inset, 0)
        ph:SetText(opts.placeholder)
        local phCol = opts.placeholderColor or { 0.45, 0.45, 0.5, 0.9 }
        ph:SetTextColor(phCol[1], phCol[2], phCol[3], phCol[4] or 0.9)
        eb.placeholder = ph
        eb:HookScript("OnTextChanged", function(self)
            local txt = self:GetText()
            ph:SetShown(not txt or txt == "")
        end)
    end

    if opts.onTextChanged then
        eb:HookScript("OnTextChanged", opts.onTextChanged)
    end

    local onCommit = opts.onCommit
    eb:SetScript("OnEscapePressed", function(self)
        if opts.onEscape then
            opts.onEscape(self)
        else
            self:ClearFocus()
        end
    end)
    eb:SetScript("OnEnterPressed", function(self)
        if not opts.keepFocusOnEnter then
            self:ClearFocus()
        end
        if opts.onEnter then
            opts.onEnter(self:GetText() or "", self)
        elseif onCommit then
            onCommit(self:GetText() or "", self)
        end
    end)
    eb:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(focusCol[1], focusCol[2], focusCol[3], focusCol[4] or 1)
    end)
    eb:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(bdCol[1], bdCol[2], bdCol[3], bdCol[4] or 1)
        if onCommit then
            onCommit(self:GetText() or "", self)
        end
    end)

    return eb
end
sfui.common.create_editbox = sfui.widgets.create_editbox

-- Native hardware pixel snapping (Retail 12.1.5+ SetRoundLayoutToNearestPixel / PixelUtil)
function sfui.common.set_pixel_snapping(frame, recursive)
    if not frame then return end
    if recursive and PixelUtil and PixelUtil.SetRoundLayoutToNearestPixelRecursively then
        PixelUtil.SetRoundLayoutToNearestPixelRecursively(frame, true)
    elseif frame.SetRoundLayoutToNearestPixel then
        frame:SetRoundLayoutToNearestPixel(true)
    end
end
sfui.widgets.set_pixel_snapping = sfui.common.set_pixel_snapping

function sfui.widgets.create_panel(parent, width, height)
    local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    sfui.common.set_pixel_snapping(panel)
    panel:SetSize(width, height)
    panel:SetBackdrop(FLAT_BACKDROP)
    panel:SetBackdropColor(0.05, 0.05, 0.05, 0.9)
    panel:SetBackdropBorderColor(0, 0, 0, 1)
    return panel
end
sfui.common.create_panel = sfui.widgets.create_panel

function sfui.widgets.create_window_header(parent, titleText, customWidth)
    if sfui.theme and sfui.theme.CreateWindowHeader then
        return sfui.theme.CreateWindowHeader(parent, titleText, customWidth)
    end
    local headerBar = parent.headerBar or CreateFrame("Frame", nil, parent)
    parent.headerBar = headerBar
    headerBar.isWindowHeader = true
    sfui.common.set_pixel_snapping(headerBar)
    local pWidth = parent:GetWidth() or 0
    local targetW = customWidth or (pWidth > 0 and pWidth < 300 and math.max(120, pWidth - 55)) or 280
    headerBar.customWidth = targetW
    headerBar:SetSize(targetW, 26)
    headerBar:ClearAllPoints()
    headerBar:SetPoint("TOP", parent, "TOP", 0, -8)
    headerBar:EnableMouse(false)
    return headerBar
end
sfui.common.create_window_header = sfui.widgets.create_window_header

function sfui.widgets.create_border(frame, thickness, color, g, b, a)
    sfui.common.set_pixel_snapping(frame)
    local mult = sfui.pixelScale or 1
    thickness = (thickness or 1) * mult

    if not frame.borders then
        frame.borders = {}
        for i = 1, 4 do
            frame.borders[i] = frame:CreateTexture(nil, "BACKGROUND")
            frame.borders[i]:SetTexture(WHITE_TEX)
        end
    end

    local top, bottom, left, right = unpack(frame.borders)
    local r_val, g_val, b_val, a_val = 0, 0, 0, 1
    if type(color) == "table" then
        r_val = color[1] or color.r or 0
        g_val = color[2] or color.g or 0
        b_val = color[3] or color.b or 0
        a_val = color[4] or color.a or 1
    elseif type(color) == "number" then
        r_val = color
        g_val = g or 0
        b_val = b or 0
        a_val = (a ~= nil and a) or 1
    end

    for _, border in ipairs(frame.borders) do
        border:SetVertexColor(r_val, g_val, b_val, a_val)
    end

    top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    top:SetHeight(thickness)

    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(thickness)

    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
    left:SetWidth(thickness)

    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(thickness)
end
sfui.common.create_border = sfui.widgets.create_border

sfui.widgets.SQUARE_ICON_ZOOM = 0.08
sfui.common.SQUARE_ICON_ZOOM = sfui.widgets.SQUARE_ICON_ZOOM

function sfui.widgets.set_square_icon_coords(texture, zoom)
    if not texture or not texture.SetTexCoord then return end
    local z = zoom or sfui.widgets.SQUARE_ICON_ZOOM or 0.08
    texture:SetTexCoord(z, 1 - z, z, 1 - z)
end
sfui.common.set_square_icon_coords = sfui.widgets.set_square_icon_coords

function sfui.widgets.apply_square_icon_style(frame, texture)
    if not frame or not texture then return end

    sfui.widgets.set_square_icon_coords(texture)
    texture:ClearAllPoints()
    texture:SetAllPoints(frame)
    texture:SetDrawLayer("ARTWORK", 1)

    if frame.borderBackdrop then
        frame.borderBackdrop:Hide()
    end
end
sfui.common.apply_square_icon_style = sfui.widgets.apply_square_icon_style

sfui.widgets.ROUND_ICON_ZOOM = 0.12
sfui.common.ROUND_ICON_ZOOM = sfui.widgets.ROUND_ICON_ZOOM

function sfui.widgets.set_round_icon_coords(texture, coords)
    if not texture then return end
    local zoom = sfui.widgets.ROUND_ICON_ZOOM or 0.12
    if not coords then
        texture:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
        return
    end
    local left, right, top, bottom = coords[1], coords[2], coords[3], coords[4]
    if (not left) or (left == 0 and right == 1 and top == 0 and bottom == 1) then
        texture:SetTexCoord(zoom, 1 - zoom, zoom, 1 - zoom)
    else
        texture:SetTexCoord(left, right, top, bottom)
    end
end
sfui.common.set_round_icon_coords = sfui.widgets.set_round_icon_coords

function sfui.widgets.apply_round_icon_style(frame, texture, borderThickness, borderColor)
    if not frame then return end
    texture = texture or frame.icon

    local mult = sfui.pixelScale or 1
    local thickness = (borderThickness or 1) * mult

    if frame.borderBackdrop then
        frame.borderBackdrop:Hide()
    end

    if frame.CreateMaskTexture then
        -- 1. Outer circular mask (for border)
        if not frame.roundOuterMask then
            local outerMask = frame:CreateMaskTexture()
            outerMask:SetAllPoints(frame)
            outerMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            frame.roundOuterMask = outerMask
        end

        -- 2. Outer circular border texture
        if not frame.roundBorder then
            local border = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
            border:SetAllPoints(frame)
            border:AddMaskTexture(frame.roundOuterMask)
            frame.roundBorder = border
        end

        -- 3. Inner circular mask (for icon, dark bg, highlight)
        if not frame.roundInnerMask then
            local innerMask = frame:CreateMaskTexture()
            innerMask:SetPoint("TOPLEFT", frame, "TOPLEFT", thickness, -thickness)
            innerMask:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -thickness, thickness)
            innerMask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            frame.roundInnerMask = innerMask
        else
            frame.roundInnerMask:SetPoint("TOPLEFT", frame, "TOPLEFT", thickness, -thickness)
            frame.roundInnerMask:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -thickness, thickness)
        end

        -- 4. Inner background texture
        if not frame.roundBg then
            local bg = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
            bg:SetPoint("TOPLEFT", frame, "TOPLEFT", thickness, -thickness)
            bg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -thickness, thickness)
            bg:SetColorTexture(0.04, 0.04, 0.05, 0.95)
            bg:AddMaskTexture(frame.roundInnerMask)
            frame.roundBg = bg
        else
            frame.roundBg:SetPoint("TOPLEFT", frame, "TOPLEFT", thickness, -thickness)
            frame.roundBg:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -thickness, thickness)
        end

        -- 5. Icon texture
        if texture then
            texture:ClearAllPoints()
            texture:SetAllPoints(frame)
            if not texture._sfuiRoundCoordHooked then
                texture._sfuiRoundCoordHooked = true
                local origSetTexCoord = texture.SetTexCoord
                texture.SetTexCoord = function(self, left, right, top, bottom, ...)
                    if select("#", ...) > 0 then
                        return origSetTexCoord(self, left, right, top, bottom, ...)
                    end
                    local zoom = sfui.widgets.ROUND_ICON_ZOOM or 0.12
                    if (not left) or (left == 0 and right == 1 and top == 0 and bottom == 1) then
                        origSetTexCoord(self, zoom, 1 - zoom, zoom, 1 - zoom)
                    else
                        origSetTexCoord(self, left, right, top, bottom)
                    end
                end
            end
            texture:SetTexCoord(0, 1, 0, 1)
            if not texture.hasRoundMask then
                texture:AddMaskTexture(frame.roundInnerMask)
                texture.hasRoundMask = true
            end
        end

        -- 6. Highlight texture (if button)
        local hl = frame.highlightTexture or (frame.GetHighlightTexture and frame:GetHighlightTexture())
        if hl and not hl.hasRoundMask then
            hl:AddMaskTexture(frame.roundInnerMask)
            hl.hasRoundMask = true
        end
    else
        -- Fallback if engine doesn't have CreateMaskTexture
        if texture then
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", frame, "TOPLEFT", thickness, -thickness)
            texture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -thickness, thickness)
            if not texture._sfuiRoundCoordHooked then
                texture._sfuiRoundCoordHooked = true
                local origSetTexCoord = texture.SetTexCoord
                texture.SetTexCoord = function(self, left, right, top, bottom, ...)
                    if select("#", ...) > 0 then
                        return origSetTexCoord(self, left, right, top, bottom, ...)
                    end
                    local zoom = sfui.widgets.ROUND_ICON_ZOOM or 0.12
                    if (not left) or (left == 0 and right == 1 and top == 0 and bottom == 1) then
                        origSetTexCoord(self, zoom, 1 - zoom, zoom, 1 - zoom)
                    else
                        origSetTexCoord(self, left, right, top, bottom)
                    end
                end
            end
            texture:SetTexCoord(0, 1, 0, 1)
        end
    end

    -- 7. Border color helper & initial coloring
    if not frame.SetRoundBorderColor then
        function frame:SetRoundBorderColor(r, g, b, a)
            if self.roundBorder then
                if type(r) == "table" then
                    self.roundBorder:SetColorTexture(r[1] or r.r or 0, r[2] or r.g or 0, r[3] or r.b or 0, r[4] or r.a or 1)
                else
                    self.roundBorder:SetColorTexture(r or 0, g or 0, b or 0, a or 1)
                end
            end
        end
    end

    local r, g, b, a = 0, 0, 0, 1
    if borderColor then
        if type(borderColor) == "table" then
            r = borderColor[1] or borderColor.r or 0
            g = borderColor[2] or borderColor.g or 0
            b = borderColor[3] or borderColor.b or 0
            a = borderColor[4] or borderColor.a or 1
        end
    end
    frame:SetRoundBorderColor(r, g, b, a)

    if frame.cooldown then
        sfui.widgets.apply_round_cooldown_style(frame.cooldown, frame, borderThickness)
    end

    frame.isRoundStyle = true
    return frame
end
sfui.common.apply_round_icon_style = sfui.widgets.apply_round_icon_style

function sfui.widgets.apply_round_cooldown_style(cd, parent, borderThickness)
    if not cd then return end
    parent = parent or cd:GetParent()

    local mult = sfui.pixelScale or 1
    local thickness = (borderThickness or 1.5) * mult

    cd:ClearAllPoints()
    if parent then
        cd:SetPoint("TOPLEFT", parent, "TOPLEFT", thickness, -thickness)
        cd:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -thickness, thickness)
    end

    cd:SetDrawEdge(false)
    cd:SetDrawBling(false)

    if cd.SetUseCircularEdge then
        cd:SetUseCircularEdge(true)
    end

    if cd.SetHideCountdownNumbers then
        cd:SetHideCountdownNumbers(true)
    end

    local cdSwipeAtlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("CircleMask")
    if cdSwipeAtlas and cd.SetSwipeTexture and cd.SetTexCoordRange then
        cd:SetSwipeTexture(cdSwipeAtlas.file or cdSwipeAtlas.filename, 0, 0, 0, 0.65)
        local lowTexCoords = _G.CreateVector2D and _G.CreateVector2D(cdSwipeAtlas.leftTexCoord, cdSwipeAtlas.topTexCoord)
            or { x = cdSwipeAtlas.leftTexCoord, y = cdSwipeAtlas.topTexCoord }
        local highTexCoords = _G.CreateVector2D and _G.CreateVector2D(cdSwipeAtlas.rightTexCoord, cdSwipeAtlas.bottomTexCoord)
            or { x = cdSwipeAtlas.rightTexCoord, y = cdSwipeAtlas.bottomTexCoord }
        cd:SetTexCoordRange(lowTexCoords, highTexCoords)
    elseif cd.SetSwipeTexture then
        cd:SetSwipeTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", 0, 0, 0, 0.65)
    end

    if cd.SetSwipeColor then
        cd:SetSwipeColor(0, 0, 0, 0.65)
    end
end
sfui.common.apply_round_cooldown_style = sfui.widgets.apply_round_cooldown_style

function sfui.widgets.create_round_icon_button(parent, size, name)
    local btn = CreateFrame("Button", name, parent)
    size = size or 20
    btn:SetSize(size, size)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon = icon

    local hi = btn:CreateTexture(nil, "HIGHLIGHT")
    hi:SetAllPoints()
    hi:SetColorTexture(1, 1, 1, 0.25)
    btn.highlightTexture = hi

    sfui.widgets.apply_round_icon_style(btn, icon, 1)
    return btn
end
sfui.common.create_round_icon_button = sfui.widgets.create_round_icon_button

function sfui.widgets.create_fade_animations(frame)
    local fadeInGroup = frame:CreateAnimationGroup()
    local fadeIn = fadeInGroup:CreateAnimation("Alpha")
    fadeIn:SetDuration(0.5)
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetScript("OnPlay", function() frame:Show() end)

    local fadeOutGroup = frame:CreateAnimationGroup()
    local fadeOut = fadeOutGroup:CreateAnimation("Alpha")
    fadeOut:SetDuration(0.5)
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0)
    fadeOut:SetScript("OnFinished", function() frame:Hide() end)

    return fadeInGroup, fadeOutGroup
end
sfui.common.create_fade_animations = sfui.widgets.create_fade_animations

function sfui.widgets.create_bar(name, frameType, parent, template, configName, backdropType, backdropTemplate)
    local cfg = sfui.config[configName or name]
    local mult = sfui.pixelScale or 1
    local bType = backdropType or "Frame"
    local bTemplate = backdropTemplate or "BackdropTemplate"
    local backdrop = CreateFrame(bType, "sfui_" .. name .. "_Backdrop", parent, bTemplate)
    sfui.common.set_pixel_snapping(backdrop)
    backdrop:SetFrameStrata("MEDIUM")
    local padding = cfg.backdrop.padding * mult
    backdrop:SetSize(cfg.width + padding * 2, cfg.height + padding * 2)

    backdrop:SetBackdrop(BG_ONLY_BACKDROP)
    backdrop:SetBackdropColor(cfg.backdrop.color[1], cfg.backdrop.color[2], cfg.backdrop.color[3], cfg.backdrop.color[4])

    local bar = CreateFrame(frameType, "sfui_" .. name, backdrop, template)
    sfui.common.set_pixel_snapping(bar)
    bar:SetSize(cfg.width, cfg.height)
    bar:SetPoint("CENTER")
    if bar.SetStatusBarTexture then
        bar:SetStatusBarTexture(sfui.widgets.get_bar_texture())
    end
    bar.backdrop = backdrop
    bar.fadeInAnim, bar.fadeOutAnim = sfui.widgets.create_fade_animations(backdrop)
    return bar
end
sfui.common.create_bar = sfui.widgets.create_bar
function sfui.widgets.resolve_statusbar_texture(name)
    if not name or name == "" then
        return (sfui.config and sfui.config.barTexture) or "Interface/Buttons/WHITE8X8"
    end
    if type(name) == "number" then
        return name
    end
    local LSM = _G.LibStub and _G.LibStub("LibSharedMedia-3.0", true)
    local path
    if LSM then
        path = LSM:Fetch("statusbar", name, true)
    end
    if not path and sfui.config and sfui.config.blizzard_bar_textures then
        path = sfui.config.blizzard_bar_textures[name]
        if not path and type(name) == "string" then
            local norm = name:gsub("\\", "/"):lower()
            for k, v in pairs(sfui.config.blizzard_bar_textures) do
                if k:lower() == norm or v:gsub("\\", "/"):lower() == norm then
                    path = v
                    break
                end
            end
        end
    end
    if not path and type(name) == "string" then
        if name:find("^[iI]nterface[/\\]") then
            path = name
        elseif _G.C_Texture and _G.C_Texture.GetAtlasInfo and _G.C_Texture.GetAtlasInfo(name) then
            path = name
        end
    end
    return path or (sfui.config and sfui.config.barTexture) or "Interface/Buttons/WHITE8X8"
end
sfui.common.resolve_statusbar_texture = sfui.widgets.resolve_statusbar_texture

function sfui.widgets.get_bar_texture(textureName)
    local name = textureName or (SfuiDB and SfuiDB.barTexture)
    local path = sfui.widgets.resolve_statusbar_texture(name)
    sfui.config.barTexture = path
    return path
end
sfui.common.get_bar_texture = sfui.widgets.get_bar_texture


function sfui.widgets.style_text(fs, fontObj, size, _flags)
    if not fs then return end
    if fontObj then fs:SetFontObject(fontObj) end
    local font, curSize = fs:GetFont()
    local flags = (sfui.config and sfui.config.font_flags) or ""
    if font then
        fs:SetFont(font, size or curSize or 12, flags)
    end
    sfui.common.clear_font_shadow(fs)
    fs:SetTextColor(1, 1, 1, 1)
end
sfui.common.style_text = sfui.widgets.style_text

function sfui.widgets.create_flat_button(parent, text, width, height, onClick)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    sfui.common.set_pixel_snapping(btn)
    btn:SetSize(width, height)

    btn:SetNormalFontObject((sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall")
    btn:SetText(text or "")
    local fs = btn:GetFontString()
    if fs then
        sfui.common.apply_font(fs, 11)
        fs:SetTextColor(1, 1, 1, 1)
    end

    if onClick then
        btn:SetScript("OnClick", onClick)
    end

    btn:HookScript("OnEnter", function(self)
        if self.tooltip and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tooltip, 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    btn:HookScript("OnLeave", function(self)
        if GameTooltip and GameTooltip:GetOwner() == self then
            sfui.common.hide_tooltip()
        end
    end)

    sfui.theme.ApplyButtonStyle(btn, false)
    sfui.theme.RegisterButton(btn, false)

    return btn
end
sfui.common.create_flat_button = sfui.widgets.create_flat_button

function sfui.widgets.set_button_mail_icon(btn, iconSize)
    if not btn then return end
    btn:SetText("")
    iconSize = iconSize or 16

    local icon = btn.mailIcon or btn:CreateTexture(nil, "ARTWORK")
    btn.mailIcon = icon
    icon:ClearAllPoints()
    icon:SetSize(iconSize, iconSize)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)

    if sfui.theme and sfui.theme.HasAtlas and sfui.theme.HasAtlas("ui-hud-minimap-mail-up") then
        icon:SetAtlas("ui-hud-minimap-mail-up")
    else
        icon:SetTexture("Interface\\Icons\\INV_Letter_15")
        sfui.widgets.set_square_icon_coords(icon)
    end

    btn:HookScript("OnMouseDown", function()
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("CENTER", btn, "CENTER", 1, -1)
        end
    end)
    btn:HookScript("OnMouseUp", function()
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
        end
    end)

    return icon
end
sfui.common.set_button_mail_icon = sfui.widgets.set_button_mail_icon

--- Replace a flat button's label with a gear icon (settings / configuration)
--- @param btn table
--- @param iconSize number?
--- @return table|nil icon
function sfui.widgets.set_button_settings_icon(btn, iconSize)
    if not btn then return end
    btn:SetText("")
    iconSize = iconSize or 16

    local icon = btn.settingsIcon or btn:CreateTexture(nil, "ARTWORK")
    btn.settingsIcon = icon
    icon:ClearAllPoints()
    icon:SetSize(iconSize, iconSize)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)

    if sfui.theme and sfui.theme.HasAtlas and sfui.theme.HasAtlas("questlog-icon-setting") then
        icon:SetAtlas("questlog-icon-setting")
    else
        icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
        sfui.widgets.set_square_icon_coords(icon)
    end

    if not btn._sfuiSettingsIconHooked then
        btn._sfuiSettingsIconHooked = true
        btn:HookScript("OnMouseDown", function()
            icon:ClearAllPoints()
            icon:SetPoint("CENTER", btn, "CENTER", 1, -1)
        end)
        btn:HookScript("OnMouseUp", function()
            icon:ClearAllPoints()
            icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
        end)
    end

    return icon
end
sfui.common.set_button_settings_icon = sfui.widgets.set_button_settings_icon

function sfui.widgets.set_button_alts_icon(btn, iconSize)
    if not btn then return end
    btn:SetText("")
    iconSize = iconSize or 16

    local icon = btn.altsIcon or btn:CreateTexture(nil, "ARTWORK")
    btn.altsIcon = icon
    icon:ClearAllPoints()
    icon:SetSize(iconSize, iconSize)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)

    if sfui.theme and sfui.theme.HasAtlas and sfui.theme.HasAtlas("groupfinder-icon-friend") then
        icon:SetAtlas("groupfinder-icon-friend")
    elseif sfui.theme and sfui.theme.HasAtlas and sfui.theme.HasAtlas("ui-hud-minimap-guild-up") then
        icon:SetAtlas("ui-hud-minimap-guild-up")
    else
        icon:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore")
        sfui.widgets.set_square_icon_coords(icon)
    end

    btn:HookScript("OnMouseDown", function()
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("CENTER", btn, "CENTER", 1, -1)
        end
    end)
    btn:HookScript("OnMouseUp", function()
        if icon then
            icon:ClearAllPoints()
            icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
        end
    end)

    return icon
end
sfui.common.set_button_alts_icon = sfui.widgets.set_button_alts_icon

function sfui.widgets.create_submenu_button(parent, text, width, height)
    local btn = sfui.widgets.create_flat_button(parent, text or "", width or 18, height or 16)
    btn.isSubmenuButton = true
    btn.lockColor = true
    btn:SetFrameLevel((parent:GetFrameLevel() or 1) + 10)
    btn:RegisterForClicks("AnyUp")
    local fs = btn:GetFontString()
    if fs then
        sfui.common.apply_font(fs, 10)
    end
    return btn
end
sfui.common.create_submenu_button = sfui.widgets.create_submenu_button

function sfui.widgets.create_styled_button(parent, text, width, height)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    sfui.common.set_pixel_snapping(btn)
    btn:SetSize(width or 120, height or 25)

    btn.text = btn:CreateFontString(nil, "OVERLAY", sfui.config and sfui.config.font or "SfuiFontNormal")
    btn.text:SetPoint("CENTER")
    btn.text:SetText(text or "")
    sfui.widgets.style_text(btn.text)

    sfui.theme.ApplyButtonStyle(btn, true)
    sfui.theme.RegisterButton(btn, true)

    return btn
end
sfui.common.create_styled_button = sfui.widgets.create_styled_button

function sfui.widgets.create_close_button(parent, onClickFunc, size)
    size = size or 24
    local btn = sfui.widgets.create_flat_button(parent, "X", size, size)
    btn.isCloseButton = true
    btn:SetPoint("TOPRIGHT", -5, -5)
    btn:SetFrameLevel((parent:GetFrameLevel() or 1) + 20)
    local fs = btn:GetFontString()
    if fs then
        sfui.common.apply_font(fs, math.max(10, math.floor(size * 0.5)))
        fs:SetTextColor(1, 1, 1, 1)
    end
    btn:SetScript("OnClick", onClickFunc or function()
        if parent and parent.Hide then parent:Hide() end
    end)

    sfui.theme.ApplyCloseButtonStyle(btn)
    sfui.theme.RegisterCloseButton(btn)

    btn:SetScript("OnEnter", function(self)
        if not self.isThemedClose then
            self:SetBackdropBorderColor(1, 0.2, 0.2, 1)
            local fString = self:GetFontString()
            if fString then fString:SetTextColor(1, 0.3, 0.3, 1) end
        end
    end)
    btn:SetScript("OnLeave", function(self)
        if not self.isThemedClose then
            self:SetBackdropBorderColor(0, 0, 0, 1)
            local fString = self:GetFontString()
            if fString then fString:SetTextColor(1, 1, 1, 1) end
        end
    end)
    return btn
end
sfui.common.create_close_button = sfui.widgets.create_close_button

function sfui.widgets.create_remove_button(parent, onClickFunc, width, height, tooltip)
    local btn = sfui.widgets.create_flat_button(parent, "X", width or 20, height or 20)
    local fs = btn:GetFontString()
    if fs then
        sfui.common.apply_font(fs, math.max(9, math.floor((height or 20) * 0.5)))
        fs:SetTextColor(1, 1, 1, 1)
    end
    if onClickFunc then
        btn:SetScript("OnClick", onClickFunc)
    end
    btn:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(1, 0.2, 0.2, 1)
        local fString = self:GetFontString()
        if fString then fString:SetTextColor(1, 0.3, 0.3, 1) end
        if tooltip then
            local tip = sfui.common.get_tooltip()
            if tip then
                tip:SetOwner(self, "ANCHOR_RIGHT")
                tip:SetText(tooltip, 1, 0.3, 0.3)
                tip:Show()
            end
        end
    end)
    btn:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(0, 0, 0, 1)
        local fString = self:GetFontString()
        if fString then fString:SetTextColor(1, 1, 1, 1) end
        local tip = sfui.common.get_tooltip()
        if tip then tip:Hide() end
    end)
    return btn
end
sfui.common.create_remove_button = sfui.widgets.create_remove_button

function sfui.widgets.create_checkbox(parent, label, dbKeyOrGetter, onClickFunc, tooltip)
    local cb = CreateFrame("CheckButton", nil, parent, "BackdropTemplate")
    cb:SetSize(20, 20)

    cb:SetBackdrop(FLAT_BACKDROP)
    local app = sfui.config.appearance
    cb:SetBackdropColor(app.widgetBackdropColor[1], app.widgetBackdropColor[2], app.widgetBackdropColor[3], app.widgetBackdropColor[4])
    cb:SetBackdropBorderColor(0, 0, 0, 1)

    cb:SetCheckedTexture("Interface/Buttons/WHITE8X8")
    cb:GetCheckedTexture():SetVertexColor(app.highlightColor[1], app.highlightColor[2], app.highlightColor[3], 1)
    cb:GetCheckedTexture():SetPoint("TOPLEFT", 2, -2)
    cb:GetCheckedTexture():SetPoint("BOTTOMRIGHT", -2, 2)

    cb:SetHighlightTexture("Interface/Buttons/WHITE8X8")
    cb:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.1)

    cb.text = cb:CreateFontString(nil, "OVERLAY", sfui.config.font)
    cb.text:SetPoint("LEFT", cb, "RIGHT", 5, 0)
    cb.text:SetText(label)
    cb.label = cb.text

    local function updateChecked()
        if type(dbKeyOrGetter) == "string" then
            if SfuiDB and SfuiDB[dbKeyOrGetter] ~= nil then cb:SetChecked(SfuiDB[dbKeyOrGetter]) end
        elseif type(dbKeyOrGetter) == "function" then
            cb:SetChecked(dbKeyOrGetter())
        end
    end

    cb:SetScript("OnClick", function(self)
        local checked = self:GetChecked()
        if type(dbKeyOrGetter) == "string" and SfuiDB then SfuiDB[dbKeyOrGetter] = checked end
        if onClickFunc then onClickFunc(checked, self) end
    end)
    cb:SetScript("OnShow", updateChecked)
    updateChecked()

    if tooltip then
        cb:SetScript("OnEnter", function(self)
            local tip = sfui.common.get_tooltip()
            if tip then
                tip:SetOwner(self, "ANCHOR_RIGHT")
                tip:SetText(tooltip)
                tip:Show()
            end
        end)
        cb:SetScript("OnLeave", function(self)
            local tip = sfui.common.get_tooltip()
            if tip then tip:Hide() end
        end)
    end

    cb.update = updateChecked
    cb.Update = updateChecked
    return cb
end
sfui.common.create_checkbox = sfui.widgets.create_checkbox

function sfui.widgets.create_cvar_checkbox(parent, label, cvar, tooltip)
    return sfui.widgets.create_checkbox(parent, label, function()
        return (GetCVar and GetCVar(cvar) == "1") or (C_CVar and C_CVar.GetCVar and C_CVar.GetCVar(cvar) == "1")
    end, function(checked)
        if sfui.common and sfui.common.set_cvar then
            sfui.common.set_cvar(cvar, checked and "1" or "0")
        elseif (not InCombatLockdown or not InCombatLockdown()) then
            local setCVar = (C_CVar and C_CVar.SetCVar) or _G.SetCVar
            if setCVar then setCVar(cvar, checked and "1" or "0") end
        end
        if SfuiDB then SfuiDB[cvar] = checked end
    end, tooltip)
end
sfui.common.create_cvar_checkbox = sfui.widgets.create_cvar_checkbox

function sfui.widgets.create_color_swatch(parent, initialColor, onSetFunc)
    local swatch = CreateFrame("Button", nil, parent, "BackdropTemplate")
    swatch:SetSize(16, 16)
    swatch:SetBackdrop(FLAT_BACKDROP)
    swatch:SetBackdropBorderColor(0, 0, 0, 1)

    local app = sfui.config.appearance
    if initialColor then
        local r = initialColor.r or initialColor[1] or app.highlightColor[1]
        local g = initialColor.g or initialColor[2] or app.highlightColor[2]
        local b = initialColor.b or initialColor[3] or app.highlightColor[3]
        swatch:SetBackdropColor(r, g, b, 1)
    else
        swatch:SetBackdropColor(app.highlightColor[1], app.highlightColor[2], app.highlightColor[3], 1)
    end

    swatch:SetScript("OnClick", function()
        local r, g, b = swatch:GetBackdropColor()
        if ColorPickerFrame then
            ColorPickerFrame:SetupColorPickerAndShow({
                r = r, g = g, b = b,
                swatchFunc = function()
                    local nr, ng, nb = ColorPickerFrame:GetColorRGB()
                    swatch:SetBackdropColor(nr, ng, nb, 1)
                    if onSetFunc then onSetFunc(nr, ng, nb) end
                end,
                cancelFunc = function()
                    swatch:SetBackdropColor(r, g, b, 1)
                    if onSetFunc then onSetFunc(r, g, b) end
                end,
            })
        end
    end)
    return swatch
end
sfui.common.create_color_swatch = sfui.widgets.create_color_swatch

function sfui.widgets.create_slider_input(parent, label, dbKeyOrGetter, minVal, maxVal, step, onValueChangedFunc, tooltip, width)
    local container = CreateFrame("Frame", nil, parent)
    local w = 160
    if type(width) == "number" then
        w = width
    elseif type(tooltip) == "number" then
        w = tooltip
        tooltip = nil
    end

    container:SetSize(w, 40)

    if tooltip then
        container:SetScript("OnEnter", function(self)
            local tip = sfui.common.get_tooltip()
            if tip then
                tip:SetOwner(self, "ANCHOR_RIGHT")
                tip:SetText(tooltip)
                tip:Show()
            end
        end)
        container:SetScript("OnLeave", function(self)
            local tip = sfui.common.get_tooltip()
            if tip then tip:Hide() end
        end)
    end

    local title = container:CreateFontString(nil, "OVERLAY", (sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall")
    title:SetPoint("TOPLEFT", 0, 0)
    title:SetText(label)
    title:SetTextColor(1, 1, 1, 0.8)

    local slider = CreateFrame("Slider", nil, container, "BackdropTemplate")
    slider:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    slider:SetSize(w - 60, 10)
    slider:SetOrientation("HORIZONTAL")
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    slider:SetObeyStepOnDrag(true)

    slider:SetBackdrop(FLAT_BACKDROP)
    local app = sfui.config.appearance
    slider:SetBackdropColor(app.sliderBackdropColor[1], app.sliderBackdropColor[2], app.sliderBackdropColor[3], app.sliderBackdropColor[4])
    slider:SetBackdropBorderColor(0, 0, 0, 1)

    local thumb = slider:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(6, 12)
    thumb:SetColorTexture(app.highlightColor[1], app.highlightColor[2], app.highlightColor[3], 1)
    slider:SetThumbTexture(thumb)

    local editbox = CreateFrame("EditBox", nil, container, "BackdropTemplate")
    editbox:SetSize(45, 16)
    editbox:SetPoint("LEFT", slider, "RIGHT", 8, 0)
    editbox:SetAutoFocus(false)
    editbox:SetFontObject((sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall")
    editbox:SetJustifyH("CENTER")
    editbox:SetBackdrop(FLAT_BACKDROP)
    editbox:SetBackdropColor(app.editBoxColor[1], app.editBoxColor[2], app.editBoxColor[3], app.editBoxColor[4])
    editbox:SetBackdropBorderColor(0, 0, 0, 1)

    editbox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    editbox:SetScript("OnEnterPressed", function(self)
        local val = tonumber(self:GetText())
        if val then
            if val < minVal then val = minVal end
            if val > maxVal then val = maxVal end
            slider:SetValue(val)
            if type(dbKeyOrGetter) == "string" and SfuiDB then SfuiDB[dbKeyOrGetter] = val end
            if onValueChangedFunc then onValueChangedFunc(val) end
        end
        self:ClearFocus()
    end)
    editbox:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(app.highlightColor[1], app.highlightColor[2], app.highlightColor[3], 1)
    end)
    editbox:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(0, 0, 0, 1)
    end)

    local lastUpdate = 0
    local throttle = 0.05
    local isSyncing = false

    slider:SetScript("OnValueChanged", function(self, value)
        if isSyncing then return end
        local stepped = math.floor((value - minVal) / step + 0.5) * step + minVal
        if type(dbKeyOrGetter) == "string" and SfuiDB then SfuiDB[dbKeyOrGetter] = stepped end
        local displayVal = math.floor(stepped * 100) / 100
        editbox:SetText(tostring(displayVal))

        local now = GetTime()
        if now - lastUpdate > throttle then
            lastUpdate = now
            if onValueChangedFunc then onValueChangedFunc(stepped) end
        end
    end)

    slider:SetScript("OnMouseUp", function(self)
        if isSyncing then return end
        local value = self:GetValue()
        local stepped = math.floor((value - minVal) / step + 0.5) * step + minVal
        if type(dbKeyOrGetter) == "string" and SfuiDB then SfuiDB[dbKeyOrGetter] = stepped end
        if onValueChangedFunc then onValueChangedFunc(stepped) end
        lastUpdate = GetTime()
    end)

    container.slider = slider
    container.editbox = editbox
    container.label = title

    local function readValue()
        local val
        if type(dbKeyOrGetter) == "string" and SfuiDB then
            val = SfuiDB[dbKeyOrGetter]
        elseif type(dbKeyOrGetter) == "function" then
            val = dbKeyOrGetter()
        end
        return (val ~= nil) and val or minVal
    end

    local function syncValue()
        isSyncing = true
        local val = readValue()
        slider:SetValue(val)
        editbox:SetText(tostring(math.floor(val * 100) / 100))
        isSyncing = false
    end

    slider:SetScript("OnShow", syncValue)
    syncValue()

    function container:SetSliderValue(val)
        isSyncing = true
        slider:SetValue(val)
        editbox:SetText(tostring(val))
        isSyncing = false
    end

    container.update = syncValue
    container.Update = syncValue

    return container
end
sfui.common.create_slider_input = sfui.widgets.create_slider_input

function sfui.widgets.create_font_string(parent, font, point, x, y, colorName)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or (sfui.config and sfui.config.font) or "SfuiFontNormal")
    sfui.common.clear_font_shadow(fs)
    if point then
        fs:SetPoint(point, x or 0, y or 0)
    end
    if colorName then
        sfui.common.set_color(fs, colorName)
    end
    return fs
end
sfui.common.create_font_string = sfui.widgets.create_font_string

function sfui.widgets.create_label(parent, text, font, r, g, b)
    local label = parent:CreateFontString(nil, "OVERLAY", font or (sfui.config and sfui.config.font) or "SfuiFontNormal")
    label:SetText(text)
    if r and g and b then
        label:SetTextColor(r, g, b)
    else
        label:SetTextColor(1, 1, 1)
    end
    sfui.common.clear_font_shadow(label)
    return label
end
sfui.common.create_label = sfui.widgets.create_label

function sfui.widgets.style_scrollbar(scrollBar)
    if not scrollBar then return end
    if sfui.theme and sfui.theme.ApplyScrollBarStyle then
        sfui.theme.ApplyScrollBarStyle(scrollBar)
        return
    end

    local name = scrollBar.GetName and scrollBar:GetName()
    local upBtn = (name and _G[name .. "ScrollUpButton"]) or scrollBar.ScrollUpButton
    local downBtn = (name and _G[name .. "ScrollDownButton"]) or scrollBar.ScrollDownButton

    if upBtn and upBtn.Hide then
        upBtn:Hide()
        upBtn:SetAlpha(0)
        upBtn:EnableMouse(false)
    end
    if downBtn and downBtn.Hide then
        downBtn:Hide()
        downBtn:SetAlpha(0)
        downBtn:EnableMouse(false)
    end
    if scrollBar.Track and scrollBar.Track.Hide then
        scrollBar.Track:Hide()
    end
    local thumb = (scrollBar.GetThumbTexture and scrollBar:GetThumbTexture())
        or (scrollBar.GetThumb and scrollBar:GetThumb())
        or scrollBar.Thumb

    if scrollBar.GetNumRegions then
        for i = 1, scrollBar:GetNumRegions() do
            local region = select(i, scrollBar:GetRegions())
            if region and region:IsObjectType("Texture") and region ~= thumb then
                region:SetTexture(nil)
            end
        end
    end
    scrollBar:SetWidth(6)
    if not scrollBar.SetBackdrop and BackdropTemplateMixin then
        Mixin(scrollBar, BackdropTemplateMixin)
    end
    if scrollBar.SetBackdrop then
        scrollBar:SetBackdrop(BG_ONLY_BACKDROP)
        scrollBar:SetBackdropColor(0, 0, 0, 0.3)
    end
    if not thumb and scrollBar.CreateTexture and scrollBar.SetThumbTexture then
        thumb = scrollBar:CreateTexture(nil, "ARTWORK")
        scrollBar:SetThumbTexture(thumb)
    end
    if thumb then
        if thumb.SetSize then thumb:SetSize(6, 30) end
        if thumb.SetColorTexture then
            thumb:SetColorTexture(1, 1, 1, 0.75)
        elseif thumb.SetVertexColor then
            thumb:SetVertexColor(1, 1, 1, 0.75)
        end
    end
    local parent = scrollBar:GetParent()
    if parent and scrollBar.ClearAllPoints then
        scrollBar:ClearAllPoints()
        scrollBar:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -2, -2)
        scrollBar:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -2, 2)
    end
end
sfui.common.style_scrollbar = sfui.widgets.style_scrollbar

function sfui.widgets.create_scroll_frame(parent, name, childWidth, childHeight)
    local sf = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
    sf:EnableMouseWheel(true)
    sf.scrollBarHideable = 1
    if sf.ScrollBar and sfui.widgets.style_scrollbar then
        sfui.widgets.style_scrollbar(sf.ScrollBar)
    end

    local sc = CreateFrame("Frame", nil, sf)
    sc:SetSize(childWidth or 1, childHeight or 1)
    sf:SetScrollChild(sc)
    sf.scrollChild = sc

    return sf, sc
end
sfui.common.create_scroll_frame = sfui.widgets.create_scroll_frame

--------------------------------------------------------------------------------
-- Flat backdrop (1px WHITE8x8 bg + edge) helper (FLAT_BACKDROP hoisted above)
--------------------------------------------------------------------------------
-- bg / border are optional { r, g, b, a } tables; nil leaves the colour untouched
function sfui.widgets.apply_flat_backdrop(frame, bg, border)
    if not frame or not frame.SetBackdrop then return frame end
    frame:SetBackdrop(FLAT_BACKDROP)
    if bg then frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1) end
    if border then frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1) end
    return frame
end
sfui.common.apply_flat_backdrop = sfui.widgets.apply_flat_backdrop

--------------------------------------------------------------------------------
-- Tooltip wiring — replaces per-button OnEnter/OnLeave boilerplate
--------------------------------------------------------------------------------
-- title: string, or function(self, tip) that fills the tooltip itself
--        (return false from the function to suppress the tooltip)
-- lines: nil | string | { "line", { "line", r, g, b }, ... } | function(self, tip)
-- anchor: tooltip anchor (default "ANCHOR_RIGHT")
-- note: sets (overwrites) the frame's OnEnter / OnLeave scripts.
local function add_tooltip_lines(tip, self, lines)
    local t = type(lines)
    if t == "string" then
        tip:AddLine(lines, 0.85, 0.85, 0.85, true)
    elseif t == "function" then
        lines(self, tip)
    elseif t == "table" then
        for i = 1, #lines do
            local line = lines[i]
            if type(line) == "table" then
                tip:AddLine(line[1], line[2] or 0.85, line[3] or 0.85, line[4] or 0.85, true)
            else
                tip:AddLine(line, 0.85, 0.85, 0.85, true)
            end
        end
    end
end

local function attached_tooltip_on_enter(self)
    local tip = sfui.common.get_tooltip()
    if not tip then return end
    tip:SetOwner(self, self.sfuiTipAnchor or "ANCHOR_RIGHT")
    local title = self.sfuiTipTitle
    if type(title) == "function" then
        if title(self, tip) == false then
            tip:Hide()
            return
        end
    elseif title then
        tip:SetText(title, 1, 0.82, 0)
    end
    add_tooltip_lines(tip, self, self.sfuiTipLines)
    tip:Show()
end

local function attached_tooltip_on_leave()
    sfui.common.hide_tooltip()
end

function sfui.widgets.attach_tooltip(frame, title, lines, anchor)
    if not frame or not frame.SetScript then return frame end
    frame.sfuiTipTitle  = title
    frame.sfuiTipLines  = lines
    frame.sfuiTipAnchor = anchor
    if frame.sfuiTipAttached then return frame end
    frame.sfuiTipAttached = true
    -- hook when a handler already exists (e.g. themed button hover), else set
    if frame:GetScript("OnEnter") then
        frame:HookScript("OnEnter", attached_tooltip_on_enter)
    else
        frame:SetScript("OnEnter", attached_tooltip_on_enter)
    end
    if frame:GetScript("OnLeave") then
        frame:HookScript("OnLeave", attached_tooltip_on_leave)
    else
        frame:SetScript("OnLeave", attached_tooltip_on_leave)
    end
    return frame
end
sfui.common.attach_tooltip = sfui.widgets.attach_tooltip

--------------------------------------------------------------------------------
-- Generic object pool (methods.md §3.6) — consolidated in core/pool.lua
--------------------------------------------------------------------------------
sfui.widgets.create_pool = (sfui.pool and sfui.pool.create_object_pool) or sfui.common.create_pool
sfui.common.create_pool = sfui.widgets.create_pool

--------------------------------------------------------------------------------
-- Icon / text toggle button (eye, "all", map option buttons, …)
--------------------------------------------------------------------------------
-- opts = {
--   width, height       (default 22 x 22)
--   icon, iconSize      texture path + size (default 14); or
--   text                short label
--   getter()            -> boolean active state
--   setter(newValue)    called on click with the toggled value
--   tooltip             title string or function(self, tip) (see attach_tooltip)
--   tooltipLines        lines for attach_tooltip
-- }
-- returns btn; btn:UpdateState() re-reads the getter and restyles.
local TOGGLE_BG_OFF     = { 0.04, 0.04, 0.06, 0.9 }
local TOGGLE_BG_ON      = { 0.12, 0.12, 0.16, 0.95 }
local TOGGLE_BORDER_OFF = { 0.20, 0.20, 0.25, 0.8 }
local TOGGLE_BORDER_ON  = { 1, 0.82, 0, 0.8 }

function sfui.widgets.create_icon_toggle(parent, opts)
    opts = opts or {}
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(opts.width or 22, opts.height or 22)
    sfui.widgets.apply_flat_backdrop(btn, TOGGLE_BG_OFF, TOGGLE_BORDER_OFF)

    if opts.icon then
        local icon = btn:CreateTexture(nil, "ARTWORK")
        local sz = opts.iconSize or 14
        icon:SetSize(sz, sz)
        icon:SetPoint("CENTER")
        icon:SetTexture(opts.icon)
        icon:SetTexCoord(0.1, 0.9, 0.1, 0.9)
        btn.icon = icon
    end
    if opts.text then
        local fs = btn:CreateFontString(nil, "OVERLAY", (sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall")
        sfui.common.clear_font_shadow(fs)
        fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
        fs:SetText(opts.text)
        btn.text = fs
    end

    function btn:UpdateState()
        local active = opts.getter and opts.getter() and true or false
        local bg     = active and TOGGLE_BG_ON or TOGGLE_BG_OFF
        local border = active and TOGGLE_BORDER_ON or TOGGLE_BORDER_OFF
        self:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
        self:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
        if self.icon then
            self.icon:SetDesaturated(not active)
            if active then
                self.icon:SetVertexColor(1, 0.82, 0, 1)
            else
                self.icon:SetVertexColor(0.5, 0.5, 0.5, 0.8)
            end
        end
        if self.text then
            if active then
                self.text:SetTextColor(1, 0.82, 0, 1)
            else
                self.text:SetTextColor(0.5, 0.5, 0.5, 0.8)
            end
        end
        return active
    end

    btn:SetScript("OnClick", function(self)
        local active = opts.getter and opts.getter() and true or false
        if opts.setter then opts.setter(not active) end
        self:UpdateState()
    end)

    if opts.tooltip or opts.tooltipLines then
        sfui.widgets.attach_tooltip(btn, opts.tooltip, opts.tooltipLines, opts.tooltipAnchor)
    end

    btn:UpdateState()
    return btn
end
sfui.common.create_icon_toggle = sfui.widgets.create_icon_toggle

function sfui.widgets.create_keybind_input(parent, labelText, getFunc, setFunc, unbindFunc, tooltipTitle, tooltipDesc, width)
    local container = CreateFrame("Frame", nil, parent)
    container:SetSize(width or 360, 22)

    local font = sfui.config.font or "SfuiFontNormal"
    local fontSmall = sfui.config.font_small or "SfuiFontHighlightSmall"

    local label = container:CreateFontString(nil, "OVERLAY", font)
    label:SetPoint("LEFT", container, "LEFT", 0, 0)
    label:SetTextColor(0.9, 0.9, 0.9)
    label:SetText(labelText or "keybind:")
    container.label = label

    local bind_btn = sfui.widgets.create_flat_button(container, "not bound", 100, 20)
    bind_btn:SetPoint("LEFT", label, "RIGHT", 8, 0)
    bind_btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    container.bind_btn = bind_btn

    local unbind_btn = sfui.widgets.create_flat_button(container, "clear", 46, 20)
    unbind_btn:SetPoint("LEFT", bind_btn, "RIGHT", 6, 0)
    container.unbind_btn = unbind_btn

    local keybind_hint = container:CreateFontString(nil, "OVERLAY", fontSmall)
    keybind_hint:SetPoint("LEFT", unbind_btn, "RIGHT", 8, 0)
    keybind_hint:SetTextColor(0.6, 0.6, 0.6)
    container.keybind_hint = keybind_hint

    local is_listening = false
    local catcher = CreateFrame("Frame", nil, container)
    catcher:SetFrameStrata("DIALOG")
    catcher:SetAllPoints(UIParent or container)
    catcher:EnableMouse(true)
    catcher:Hide()
    container.catcher = catcher

    local function update_keybind_display()
        if is_listening then return end
        local rawKey, formatted
        if getFunc then
            rawKey, formatted = getFunc()
        end
        formatted = (formatted and formatted ~= "") and formatted or rawKey
        if formatted and formatted ~= "" then
            bind_btn:SetText("|cff00ffff" .. _G.tostring(formatted):lower() .. "|r")
            bind_btn:SetBackdropBorderColor(0, 0.8, 1, 0.85)
            keybind_hint:SetText("|cff666666(right-click to clear)|r")
        else
            bind_btn:SetText("|cff888888not bound|r")
            bind_btn:SetBackdropBorderColor(0, 0, 0, 1)
            keybind_hint:SetText("|cff666666(click to bind)|r")
        end
    end
    container.update_keybind_display = update_keybind_display

    local function stop_listening()
        if not is_listening then return end
        is_listening = false
        catcher:EnableKeyboard(false)
        catcher:Hide()
        bind_btn.lockColor = false
        bind_btn:SetBackdropBorderColor(0, 0, 0, 1)
        update_keybind_display()
    end
    container.stop_listening = stop_listening

    local function start_listening()
        local InCombat = _G.InCombatLockdown
        if InCombat and InCombat() then return end
        is_listening = true
        bind_btn.lockColor = true
        bind_btn:SetText("|cffffff00press key...|r")
        bind_btn:SetBackdropBorderColor(0, 1, 1, 1)
        keybind_hint:SetText("|cffffff00press key or button (esc to cancel)|r")

        catcher:Show()
        catcher:EnableKeyboard(true)
        if catcher.SetPropagateKeyboardInput then
            catcher:SetPropagateKeyboardInput(false)
        end
    end
    container.start_listening = start_listening

    bind_btn:SetScript("OnClick", function(_, button)
        local InCombat = _G.InCombatLockdown
        if InCombat and InCombat() then return end
        if button == "RightButton" then
            if is_listening then
                stop_listening()
            else
                if unbindFunc then unbindFunc() end
                update_keybind_display()
            end
        elseif button == "LeftButton" then
            if is_listening then
                stop_listening()
            else
                start_listening()
            end
        end
    end)

    unbind_btn:SetScript("OnClick", function()
        local InCombat = _G.InCombatLockdown
        if InCombat and InCombat() then return end
        if is_listening then
            stop_listening()
        end
        if unbindFunc then unbindFunc() end
        update_keybind_display()
    end)

    bind_btn:HookScript("OnEnter", function(self)
        local tip = sfui.common.get_tooltip()
        if tip then
            tip:SetOwner(self, "ANCHOR_TOP")
            tip:SetText(tooltipTitle or "keybind", 1, 1, 1)
            tip:AddLine("left-click: press any key or mouse button to bind.", 0.8, 0.8, 0.8, true)
            tip:AddLine("right-click: unbind active key.", 0.8, 0.8, 0.8, true)
            tip:AddLine("press esc while listening to cancel.", 0.6, 0.6, 0.6, true)
            if tooltipDesc then
                tip:AddLine(tooltipDesc, 0.6, 0.8, 1, true)
            end
            tip:Show()
        end
    end)
    bind_btn:HookScript("OnLeave", function()
        local tip = sfui.common.get_tooltip()
        if tip then tip:Hide() end
    end)

    unbind_btn:HookScript("OnEnter", function(self)
        local tip = sfui.common.get_tooltip()
        if tip then
            tip:SetOwner(self, "ANCHOR_TOP")
            tip:SetText("clear keybind", 1, 1, 1)
            tip:AddLine("removes the active keybind.", 0.8, 0.8, 0.8, true)
            tip:Show()
        end
    end)
    unbind_btn:HookScript("OnLeave", function()
        local tip = sfui.common.get_tooltip()
        if tip then tip:Hide() end
    end)

    local function is_meta_key(key)
        if _G.IsMetaKey then return _G.IsMetaKey(key) end
        return key == "LALT" or key == "RALT" or key == "ALT"
            or key == "LCTRL" or key == "RCTRL" or key == "CTRL"
            or key == "LSHIFT" or key == "RSHIFT" or key == "SHIFT"
            or key == "LMETA" or key == "RMETA" or key == "META"
    end
    sfui.widgets.is_meta_key = is_meta_key

    local function build_key_chord(key)
        if not key or key == "" then return nil end
        if _G.CreateKeyChordStringUsingMetaKeyState then
            return _G.CreateKeyChordStringUsingMetaKeyState(key)
        end
        local chord = {}
        local IsAlt = _G.IsAltKeyDown
        local IsControl = _G.IsControlKeyDown
        local IsShift = _G.IsShiftKeyDown
        local IsMeta = _G.IsMetaKeyDown
        if IsAlt and IsAlt() then table.insert(chord, "ALT") end
        if IsControl and IsControl() then table.insert(chord, "CTRL") end
        if IsShift and IsShift() then table.insert(chord, "SHIFT") end
        if IsMeta and IsMeta() then table.insert(chord, "META") end
        table.insert(chord, key)
        return table.concat(chord, "-")
    end

    catcher:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then
            stop_listening()
            return
        end
        if is_meta_key(key) or key == "UNKNOWN" or key == "PRINTSCREEN" then
            return
        end
        local chord = build_key_chord(key)
        if chord and chord ~= "" and setFunc then
            setFunc(chord)
        end
        stop_listening()
    end)

    catcher:SetScript("OnMouseWheel", function(_, delta)
        local key = delta > 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"
        local chord = build_key_chord(key)
        if chord and chord ~= "" and setFunc then
            setFunc(chord)
        end
        stop_listening()
    end)

    local mouse_button_map = {
        MiddleButton = "BUTTON3",
        Button3      = "BUTTON3",
        Button4      = "BUTTON4",
        Button5      = "BUTTON5",
        Button6      = "BUTTON6",
        Button7      = "BUTTON7",
        Button8      = "BUTTON8",
    }

    catcher:SetScript("OnMouseDown", function(_, btn)
        if btn == "LeftButton" or btn == "RightButton" then
            stop_listening()
        else
            local mapped = mouse_button_map[btn] or (_G.GetConvertedKeyOrButton and _G.GetConvertedKeyOrButton(btn))
            if mapped and mapped ~= "BUTTON1" and mapped ~= "BUTTON2" then
                local chord = build_key_chord(mapped)
                if chord and chord ~= "" and setFunc then
                    setFunc(chord)
                end
            end
            stop_listening()
        end
    end)

    container:SetScript("OnShow", function()
        update_keybind_display()
    end)

    update_keybind_display()
    return container
end
sfui.common.create_keybind_input = sfui.widgets.create_keybind_input

--- Create a 1px horizontal section divider anchored below `anchorFrame` (or optional parent fallback).
function sfui.widgets.create_section_divider(parent, anchorFrame, offsetY, rightPad)
    if not parent or not parent.CreateTexture then return nil end
    local sep = parent:CreateTexture(nil, "ARTWORK")
    sep:SetHeight(1)
    if anchorFrame then
        sep:SetPoint("TOPLEFT", anchorFrame, "BOTTOMLEFT", 0, offsetY or -12)
    else
        sep:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, offsetY or -12)
    end
    sep:SetPoint("RIGHT", parent, "RIGHT", rightPad or -15, 0)
    sep:SetColorTexture(0.2, 0.2, 0.28, 0.9)
    return sep
end
sfui.common.create_section_divider = sfui.widgets.create_section_divider

local function resolve_item_ref(getItem, frame)
    if type(getItem) == "function" then
        return getItem(frame)
    end
    return getItem
end

local function item_tooltip_on_enter(self)
    local itemRef = resolve_item_ref(self._sfuiItemTipSource, self)
    if not itemRef or not GameTooltip then return end
    local opts = self._sfuiItemTipOpts
    GameTooltip:SetOwner(self, (opts and opts.anchor) or "ANCHOR_RIGHT", (opts and opts.x) or 0, (opts and opts.y) or 0)
    if type(itemRef) == "number" and GameTooltip.SetItemByID then
        GameTooltip:SetItemByID(itemRef)
    elseif GameTooltip.SetHyperlink then
        local link = type(itemRef) == "number" and ("item:" .. itemRef) or itemRef
        GameTooltip:SetHyperlink(link)
    end
    if opts and opts.postShow then
        opts.postShow(self, GameTooltip, itemRef)
    end
    GameTooltip:Show()
    if opts and opts.compare and _G.GameTooltip_ShowCompareItem then
        local shouldCompare = (_G.IsModifiedClick and _G.IsModifiedClick("COMPAREITEMS"))
            or (_G.GetCVarBool and _G.GetCVarBool("alwaysCompareItems"))
        if shouldCompare then
            _G.GameTooltip_ShowCompareItem(GameTooltip)
        elseif _G.GameTooltip_HideShoppingTooltips then
            _G.GameTooltip_HideShoppingTooltips(GameTooltip)
        end
    end
end

local function item_tooltip_on_leave()
    sfui.common.hide_tooltip()
end

--- Attach standardized item hover tooltip (+ optional compare item) to a frame.
function sfui.widgets.attach_item_tooltip(frame, getItemFn, opts)
    if not frame or not frame.SetScript then return frame end
    frame._sfuiItemTipSource = getItemFn
    frame._sfuiItemTipOpts   = opts
    if frame._sfuiItemTipAttached then return frame end
    frame._sfuiItemTipAttached = true
    if frame:GetScript("OnEnter") then
        frame:HookScript("OnEnter", item_tooltip_on_enter)
    else
        frame:SetScript("OnEnter", item_tooltip_on_enter)
    end
    if frame:GetScript("OnLeave") then
        frame:HookScript("OnLeave", item_tooltip_on_leave)
    else
        frame:SetScript("OnLeave", item_tooltip_on_leave)
    end
    return frame
end
sfui.common.attach_item_tooltip = sfui.widgets.attach_item_tooltip

--- Handle standardized Shift-link and Ctrl-navigate/dressup clicks on an item button.
function sfui.widgets.attach_item_click(frame, getItemFn)
    if not frame or not frame.SetScript then return frame end
    frame._sfuiItemClickSource = getItemFn
    frame:HookScript("OnClick", function(self, button)
        if button ~= "LeftButton" then return end
        local ref = resolve_item_ref(self._sfuiItemClickSource, self)
        if not ref then return end
        local link = type(ref) == "number" and select(2, sfui.items.get_item_info(ref)) or ref
        if _G.IsShiftKeyDown and _G.IsShiftKeyDown() and link and _G.HandleModifiedItemClick then
            _G.HandleModifiedItemClick(link)
        elseif _G.IsControlKeyDown and _G.IsControlKeyDown() then
            if sfui.nav and sfui.nav.OpenItemSource and sfui.nav.OpenItemSource(ref) then
                return
            end
            if link and _G.DressUpItemLink then
                _G.DressUpItemLink(link)
            end
        end
    end)
    return frame
end
sfui.common.attach_item_click = sfui.widgets.attach_item_click

-- ──────────────────────────────────────────────────────────────────────────────
-- Combat-Safe Secure NPC Target & Raid-Mark Button (Detached Overlay)
-- Parent frames stay unprotected so Adventure Guide / Rares close in combat.
-- ──────────────────────────────────────────────────────────────────────────────
do
    local InCombatLockdown      = _G.InCombatLockdown
    local RegisterStateDriver   = _G.RegisterStateDriver
    local UnregisterStateDriver = _G.UnregisterStateDriver
    local type                  = _G.type
    local tostring              = _G.tostring

    local issecretvalue = (sfui.safety and sfui.safety.issecretvalue)
        or (sfui.common and sfui.common.issecretvalue)
        or _G.issecretvalue
        or function() return false end

    local sharedSecBtn  = nil
    local activeSlot    = nil
    local pendingDetach = false
    local regenWired    = false
    local nextMarkIdx   = 1

    local function safe_mark_str(v)
        if issecretvalue(v) then return nil end
        if type(v) == "string" and v ~= "" then return v end
        return nil
    end

    local function show_tooltip_for_slot(owner, slot, inCombat)
        if not GameTooltip or not slot or not slot._targetNpcName then return end
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
        GameTooltip:SetText("target & mark npc", 1, 0.82, 0.25)
        GameTooltip:AddLine("targets " .. slot._targetNpcName:lower() .. " and toggles raid mark.", 0.85, 0.85, 0.90, true)
        if inCombat then
            GameTooltip:AddLine("unavailable in combat", 1, 0.4, 0.4)
        end
        GameTooltip:Show()
    end

    local function detach_overlay()
        activeSlot = nil
        if not sharedSecBtn then return end
        if InCombatLockdown and InCombatLockdown() then
            pendingDetach = true
            return
        end
        pendingDetach = false
        if UnregisterStateDriver then
            UnregisterStateDriver(sharedSecBtn, "visibility")
        end
        sharedSecBtn:SetAttribute("type1", nil)
        sharedSecBtn:SetAttribute("macrotext1", nil)
        sharedSecBtn:Hide()
    end

    local function ensure_shared_overlay()
        if sharedSecBtn then return sharedSecBtn end
        local sec = CreateFrame("Button", "SfuiTargetMarkSecureOverlay", UIParent, "SecureActionButtonTemplate")
        sec:RegisterForClicks("AnyUp")
        local hi = sec:CreateTexture(nil, "HIGHLIGHT")
        hi:SetAllPoints()
        hi:SetColorTexture(1, 1, 1, 0.12)
        sec:SetScript("OnEnter", function(self)
            if activeSlot and activeSlot._targetNpcName then
                show_tooltip_for_slot(self, activeSlot, false)
            end
        end)
        sec:SetScript("OnLeave", function()
            if GameTooltip then GameTooltip:Hide() end
            detach_overlay()
        end)
        sec:SetScript("OnHide", function(self)
            if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == self then
                GameTooltip:Hide()
            end
            activeSlot = nil
            if InCombatLockdown and InCombatLockdown() then
                pendingDetach = true
            end
        end)
        sec:Hide()
        sharedSecBtn = sec
        return sec
    end

    local function attach_overlay(slot)
        if not slot or not slot._targetNpcName or not slot:IsVisible() then return false end
        if InCombatLockdown and InCombatLockdown() then return false end

        local l, b, w, h = slot:GetRect()
        if not l or not w or not h or w <= 0 or h <= 0 then return false end

        local uiScale = (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale()) or 1
        local slotScale = (slot.GetEffectiveScale and slot:GetEffectiveScale()) or 1
        local ratio = slotScale / uiScale

        local sec = ensure_shared_overlay()
        sec:ClearAllPoints()
        sec:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l * ratio, b * ratio)
        sec:SetSize(w * ratio, h * ratio)
        sec:SetFrameStrata(slot:GetFrameStrata() or "DIALOG")
        sec:SetFrameLevel((slot:GetFrameLevel() or 10) + 10)

        local markIdx = slot._raidMarkIndex or 1
        local macroText = "/targetexact " .. slot._targetNpcName .. "\n/tm ~" .. tostring(markIdx)
        sec:SetAttribute("type1", "macro")
        sec:SetAttribute("macrotext1", macroText)
        sec:SetAttribute("useOnKeyDown", false)
        if RegisterStateDriver then
            RegisterStateDriver(sec, "visibility", "[combat] hide; show")
        end
        sec:Show()

        activeSlot = slot
        pendingDetach = false
        return true
    end

    local function ensure_mark_regen_flush()
        if regenWired then return end
        regenWired = true
        if sfui.events and sfui.events.RegisterEvent then
            sfui.events.RegisterEvent("PLAYER_REGEN_ENABLED", function()
                if not sharedSecBtn then return end
                if pendingDetach or not activeSlot or not activeSlot:IsVisible() or not sharedSecBtn:IsMouseOver() then
                    pendingDetach = false
                    detach_overlay()
                end
            end)
        end
    end

    function sfui.widgets.configure_target_mark_button(btn, npcName)
        if not btn then return end
        ensure_mark_regen_flush()
        local clean = safe_mark_str(npcName)
        btn._targetNpcName = clean
        if clean and not btn._raidMarkIndex then
            btn._raidMarkIndex = nextMarkIdx
            nextMarkIdx = (nextMarkIdx % 6) + 1
        end
        if activeSlot == btn and not (InCombatLockdown and InCombatLockdown()) then
            if clean then
                attach_overlay(btn)
            else
                detach_overlay()
            end
        end
    end
    sfui.common.configure_target_mark_button = sfui.widgets.configure_target_mark_button

    function sfui.widgets.create_target_mark_button(parent, width, height)
        ensure_mark_regen_flush()
        local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
        btn:SetSize(width or 104, height or 22)
        btn:RegisterForClicks("AnyUp")
        local fs = btn:CreateFontString(nil, "OVERLAY", (sfui.config and sfui.config.font_highlight_small) or "SfuiFontHighlightSmall")
        sfui.common.clear_font_shadow(fs)
        btn.fs = fs
        fs:SetPoint("CENTER")
        fs:SetText("target & mark")
        if sfui.theme and sfui.theme.ApplyButtonStyle then
            sfui.theme.ApplyButtonStyle(btn, false)
            sfui.theme.RegisterButton(btn, false)
        elseif sfui.common and sfui.common.apply_flat_backdrop then
            sfui.common.apply_flat_backdrop(btn, { 0.10, 0.10, 0.14, 0.9 }, { 0.24, 0.24, 0.28, 1 })
        end
        btn:SetScript("OnEnter", function(self)
            if InCombatLockdown and InCombatLockdown() then
                show_tooltip_for_slot(self, self, true)
            elseif attach_overlay(self) then
                show_tooltip_for_slot(sharedSecBtn, self, false)
            else
                show_tooltip_for_slot(self, self, false)
            end
        end)
        btn:SetScript("OnLeave", function(self)
            if activeSlot == self and sharedSecBtn and sharedSecBtn:IsShown() and sharedSecBtn:IsMouseOver() then
                return
            end
            if GameTooltip then GameTooltip:Hide() end
        end)
        btn:SetScript("OnHide", function(self)
            if activeSlot == self then
                detach_overlay()
            end
        end)
        btn:Hide()
        return btn
    end
    sfui.common.create_target_mark_button = sfui.widgets.create_target_mark_button
end
