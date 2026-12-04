local addonName, addon = ...
---@diagnostic disable: undefined-global, undefined-field
sfui = sfui or {}

-- ══════════════════════════════════════════════════════════════════════════════
--  sfui/frames/map/pin_areas.lua
--  Fitted Spawn-Area & Patrol-Path Quad Renderer (WorldMap & OpenMap)
-- ══════════════════════════════════════════════════════════════════════════════

if not (sfui.isCamelot or sfui.isClassic) then return end

local areas = {}
sfui.pin_areas = areas

local _G = _G
local ipairs, pairs = _G.ipairs, _G.pairs
local math_abs, math_cos, math_floor, math_huge, math_max, math_min, math_pi, math_sin, math_sqrt =
    math.abs, math.cos, math.floor, math.huge, math.max, math.min, math.pi, math.sin, math.sqrt
local math_atan2 = math.atan2 or _G.atan2
local table_sort = table.sort
local string_format = string.format

local MEDIA_DIR        = "Interface\\AddOns\\sfui\\media\\pins\\"
local TEX_AREA_FILL    = MEDIA_DIR .. "area_fill.tga"
local TEX_AREA_RING    = MEDIA_DIR .. "area_ring.tga"
local TEX_AREA_RING_B  = MEDIA_DIR .. "area_ring_bold.tga"
local TEX_AREA_SOFT    = MEDIA_DIR .. "area_soft.tga"

-- Zone coordinate aspect ratio (WoW zone maps are ~3:2 width:height)
local ASPECT_X         = 1.5
local DEFAULT_REACH    = 0.022
local MAX_STRETCH      = 2.3
local MIN_COVER        = 0.30
local MAX_REACH        = 0.16
local MAX_SPLITS       = 3
local PADDING_SHARE    = 0.45
local SOFT_GROWTH      = 1.28

local ALPHA_FILL_BASE  = 0.15
local ALPHA_FILL_FOCUS = 0.28
local ALPHA_RING_BASE  = 0.48
local ALPHA_RING_FOCUS = 0.85
local ALPHA_SOFT_BASE  = 0.20
local ALPHA_SOFT_FOCUS = 0.38

local OVAL_SIGNS = {
    { -1, -1 }, -- TOPLEFT
    { -1,  1 }, -- BOTTOMLEFT
    {  1,  1 }, -- BOTTOMRIGHT
    {  1, -1 }, -- TOPRIGHT
}

-- ─── Convex Hull & Khachiyan Minimum-Enclosing Ellipse ──────────────────────
local function get_hull(points)
    local n = #points
    if n < 3 then return points end

    local sorted = {}
    for i = 1, n do
        sorted[i] = points[i]
    end
    table_sort(sorted, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        return a[2] < b[2]
    end)

    -- Deduplicate near-identical points so hull winding never sees zero-length edges
    local unique = { sorted[1] }
    for i = 2, n do
        local prev = unique[#unique]
        local cur = sorted[i]
        if math_abs(cur[1] - prev[1]) > 1e-6 or math_abs(cur[2] - prev[2]) > 1e-6 then
            unique[#unique + 1] = cur
        end
    end
    if #unique < 3 then return unique end

    local function cross(o, a, b)
        return (a[1] - o[1]) * (b[2] - o[2]) - (a[2] - o[2]) * (b[1] - o[1])
    end

    local hull = {}
    for i = 1, #unique do
        while #hull >= 2 and cross(hull[#hull - 1], hull[#hull], unique[i]) <= 0 do
            hull[#hull] = nil
        end
        hull[#hull + 1] = unique[i]
    end
    local lower = #hull + 1
    for i = #unique - 1, 1, -1 do
        while #hull >= lower and cross(hull[#hull - 1], hull[#hull], unique[i]) <= 0 do
            hull[#hull] = nil
        end
        hull[#hull + 1] = unique[i]
    end
    hull[#hull] = nil
    return hull
end

local function fit_smallest_oval(points)
    local hull = get_hull(points)
    local count = #hull
    if count < 3 then return nil end

    local weights = {}
    local inv = 1 / count
    for i = 1, count do
        weights[i] = inv
    end

    for _ = 1, 60 do
        local a, b, c, d, e, f = 0, 0, 0, 0, 0, 0
        for i = 1, count do
            local x, y, w = hull[i][1], hull[i][2], weights[i]
            a = a + w * x * x
            b = b + w * x * y
            c = c + w * x
            d = d + w * y * y
            e = e + w * y
            f = f + w
        end

        local det = a * (d * f - e * e) - b * (b * f - e * c) + c * (b * e - d * c)
        if math_abs(det) < 1e-24 then
            return nil
        end

        local i11 = (d * f - e * e) / det
        local i12 = (c * e - b * f) / det
        local i13 = (b * e - c * d) / det
        local i22 = (a * f - c * c) / det
        local i23 = (b * c - a * e) / det
        local i33 = (a * d - b * b) / det

        local worst, worstIdx = 0, 1
        for i = 1, count do
            local x, y = hull[i][1], hull[i][2]
            local measure = x * (i11 * x + i12 * y + i13)
                + y * (i12 * x + i22 * y + i23)
                + (i13 * x + i23 * y + i33)
            if measure > worst then
                worst, worstIdx = measure, i
            end
        end

        if worst <= 1.005 then break end
        local step = (worst - 3) / (3 * (worst - 1))
        if step <= 0 then break end
        if step < 0.002 then break end

        for i = 1, count do
            weights[i] = weights[i] * (1 - step)
        end
        weights[worstIdx] = weights[worstIdx] + step
    end

    local meanX, meanY = 0, 0
    for i = 1, count do
        meanX = meanX + weights[i] * hull[i][1]
        meanY = meanY + weights[i] * hull[i][2]
    end

    local xx, xy, yy = 0, 0, 0
    for i = 1, count do
        local dx, dy, w = hull[i][1] - meanX, hull[i][2] - meanY, weights[i]
        xx = xx + w * dx * dx
        xy = xy + w * dx * dy
        yy = yy + w * dy * dy
    end

    local angle = 0.5 * math_atan2(2 * xy, xx - yy)
    local ux, uy = math_cos(angle), math_sin(angle)
    local alongSq = 2 * (xx * ux * ux + 2 * xy * ux * uy + yy * uy * uy)
    local acrossSq = 2 * (xx * uy * uy - 2 * xy * ux * uy + yy * ux * ux)
    if alongSq <= 1e-12 or acrossSq <= 1e-12 then
        return nil
    end
    return meanX, meanY, ux, uy, math_sqrt(alongSq), math_sqrt(acrossSq)
end

local function fit_oval(points, reach)
    local count = #points
    local meanX, meanY, ux, uy, along, across = fit_smallest_oval(points)
    if not meanX then
        meanX, meanY = 0, 0
        for i = 1, count do
            meanX = meanX + points[i][1]
            meanY = meanY + points[i][2]
        end
        meanX, meanY = meanX / count, meanY / count

        local xx, xy, yy = 0, 0, 0
        for i = 1, count do
            local dx, dy = points[i][1] - meanX, points[i][2] - meanY
            xx = xx + dx * dx
            xy = xy + dx * dy
            yy = yy + dy * dy
        end
        local angle = 0.5 * math_atan2(2 * xy, xx - yy)
        ux, uy = math_cos(angle), math_sin(angle)
        along, across = 0, 0
        for i = 1, count do
            local dx, dy = points[i][1] - meanX, points[i][2] - meanY
            along = math_max(along, math_abs(dx * ux + dy * uy))
            across = math_max(across, math_abs(dy * ux - dx * uy))
        end
    end

    if across > along then
        along, across = across, along
        ux, uy = -uy, ux
    end

    local least = reach * 0.4
    along = math_max(along, least)
    across = math_max(across, least)

    local grow = 1
    for i = 1, count do
        local dx, dy = points[i][1] - meanX, points[i][2] - meanY
        local a = (dx * ux + dy * uy) / along
        local b = (dy * ux - dx * uy) / across
        grow = math_max(grow, math_sqrt(a * a + b * b))
    end

    local pad = reach * PADDING_SHARE
    return {
        x      = meanX,
        y      = meanY,
        ux     = ux,
        uy     = uy,
        along  = along * grow + pad,
        across = across * grow + pad,
    }
end

local function build_oval_corners(oval)
    local scale = oval.isSoft and SOFT_GROWTH or 1
    local corners = {}
    for c = 1, 4 do
        local s = OVAL_SIGNS[c]
        local a = s[1] * oval.along * scale
        local b = s[2] * oval.across * scale
        local ax = oval.x + a * oval.ux - b * oval.uy
        local ay = oval.y + a * oval.uy + b * oval.ux
        corners[c] = { ax / ASPECT_X, ay }
    end
    oval.corners = corners
end

local function fit_ovals_recursive(points, reach, depth, out)
    local oval = fit_oval(points, reach)
    local count = #points

    if depth < MAX_SPLITS and count >= 4 then
        local cells, covered = {}, 0
        for i = 1, count do
            local key = math_floor(points[i][1] / reach) * 65536 + math_floor(points[i][2] / reach)
            if not cells[key] then
                cells[key] = true
                covered = covered + 1
            end
        end
        local cover = covered * 3 * reach * reach / (math_pi * oval.along * oval.across)

        if (oval.along / oval.across) > MAX_STRETCH or cover < MIN_COVER or oval.along > MAX_REACH then
            local lowX, lowY, highX, highY
            local low, high = math_huge, -math_huge
            for i = 1, count do
                local proj = (points[i][1] - oval.x) * oval.ux + (points[i][2] - oval.y) * oval.uy
                if proj < low then
                    low, lowX, lowY = proj, points[i][1], points[i][2]
                end
                if proj > high then
                    high, highX, highY = proj, points[i][1], points[i][2]
                end
            end

            local first, second
            for _ = 1, 2 do
                first, second = {}, {}
                local sumLX, sumLY, sumHX, sumHY = 0, 0, 0, 0
                for i = 1, count do
                    local x, y = points[i][1], points[i][2]
                    local dLow = (x - lowX) ^ 2 + (y - lowY) ^ 2
                    local dHigh = (x - highX) ^ 2 + (y - highY) ^ 2
                    if dLow <= dHigh then
                        first[#first + 1] = points[i]
                        sumLX, sumLY = sumLX + x, sumLY + y
                    else
                        second[#second + 1] = points[i]
                        sumHX, sumHY = sumHX + x, sumHY + y
                    end
                end
                if #first == 0 or #second == 0 then break end
                lowX, lowY = sumLX / #first, sumLY / #first
                highX, highY = sumHX / #second, sumHY / #second
            end

            if first and second and #first > 0 and #second > 0 then
                fit_ovals_recursive(first, reach, depth + 1, out)
                fit_ovals_recursive(second, reach, depth + 1, out)
                return
            end
        end
    end

    oval.isPart = (depth > 0)
    oval.isSoft = oval.isPart
    build_oval_corners(oval)
    out[#out + 1] = oval
end

--- Compute fitted ellipses in normalized zone coordinates for a list of {x, y} points.
--- Exposed for unit tests and inspection.
function areas.FitOvals(points, reach)
    if type(points) ~= "table" or #points < 2 then return {} end
    reach = reach or DEFAULT_REACH
    local aspectPts = {}
    for i = 1, #points do
        local p = points[i]
        if p and p.x and p.y then
            aspectPts[#aspectPts + 1] = { p.x * ASPECT_X, p.y }
        end
    end
    if #aspectPts < 2 then return {} end
    local ovals = {}
    fit_ovals_recursive(aspectPts, reach, 0, ovals)
    return ovals
end

-- ─── Geometry Cache ──────────────────────────────────────────────────────────
local geomCache = {}

local function get_points_signature(points)
    local n = #points
    if n == 0 then return "" end
    local p1 = points[1]
    local pm = points[math_floor((n + 1) * 0.5)]
    local pn = points[n]
    return string_format("%d:%.3f:%.3f:%.3f:%.3f:%.3f:%.3f",
        n,
        p1 and p1.x or 0, p1 and p1.y or 0,
        pm and pm.x or 0, pm and pm.y or 0,
        pn and pn.x or 0, pn and pn.y or 0)
end

local function get_cached_ovals(key, points)
    local sig = get_points_signature(points)
    local cached = key and geomCache[key]
    if cached and cached.sig == sig then
        return cached.ovals
    end
    local ovals = areas.FitOvals(points, DEFAULT_REACH)
    if key then
        geomCache[key] = { sig = sig, ovals = ovals }
    end
    return ovals
end

-- ─── Quad Placement & Pooled Texture Engine ───────────────────────────────────
local texPool = {}
local activeItems = {}
local itemsByKey = {}
local curLayer = nil
local curCanvasW = 0
local curCanvasH = 0
local curHostMapID = nil
local curOpenMapAPI = nil
local curHoverKey = nil

local function to_hundredths(v)
    return math_floor(v * 100 + 0.5) / 100
end

local function set_quad(tex, c1, c2, c3, c4, anchor)
    local left = math_min(c1[1], c2[1], c3[1], c4[1])
    local top = math_min(c1[2], c2[2], c3[2], c4[2])
    local x1, y1 = to_hundredths(c1[1] - left), to_hundredths(c1[2] - top)
    local x2, y2 = to_hundredths(c2[1] - left), to_hundredths(c2[2] - top)
    local x3, y3 = to_hundredths(c3[1] - left), to_hundredths(c3[2] - top)
    local x4, y4 = to_hundredths(c4[1] - left), to_hundredths(c4[2] - top)
    local w = math_max(x1, x2, x3, x4, 0.01)
    local h = math_max(y1, y2, y3, y4, 0.01)

    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", anchor, "TOPLEFT", left, -top)
    tex:SetSize(w, h)
    if tex.SetVertexOffset then
        tex:SetVertexOffset(1, x1, -y1)
        tex:SetVertexOffset(2, x2, h - y2)
        tex:SetVertexOffset(4, x3 - w, h - y3)
        tex:SetVertexOffset(3, x4 - w, -y4)
    end
end

local function acquire_texture(layer, subLevel)
    local tex = texPool[#texPool]
    if tex then
        texPool[#texPool] = nil
        if tex:GetParent() ~= layer then
            tex:SetParent(layer)
        end
        tex:SetDrawLayer("ARTWORK", subLevel or 0)
        return tex
    end
    tex = layer:CreateTexture(nil, "ARTWORK", nil, subLevel or 0)
    return tex
end

local function project_corner(corner, srcMapID, hostMapID, canvasW, canvasH, api)
    if api then
        local u, v = api.WorldFromMap(srcMapID, corner[1], corner[2])
        if not (u and v) then return nil end
        local mx, my = api.MapFromWorld(hostMapID, u, v)
        if not (mx and my) then return nil end
        return { mx * canvasW, my * canvasH }
    end
    return { corner[1] * canvasW, corner[2] * canvasH }
end

local function apply_item_visual(item, isHovered)
    local alpha = (isHovered or item.isFocused) and item.hoverAlpha or item.baseAlpha
    local tex = item.tex
    if alpha <= 0 then
        tex:SetAlpha(0)
        tex:Hide()
    else
        tex:SetAlpha(alpha)
        tex:Show()
    end
end

--- Clear all rendered spawn areas and recycle textures to pool.
function areas.Clear()
    for i = 1, #activeItems do
        local item = activeItems[i]
        local tex = item.tex
        tex:Hide()
        if tex.SetVertexOffset then
            tex:SetVertexOffset(1, 0, 0)
            tex:SetVertexOffset(2, 0, 0)
            tex:SetVertexOffset(3, 0, 0)
            tex:SetVertexOffset(4, 0, 0)
        end
        texPool[#texPool + 1] = tex
        activeItems[i] = nil
    end
    for k in pairs(itemsByKey) do
        itemsByKey[k] = nil
    end
    curHoverKey = nil
end

--- Begin a new WorldMap render pass for spawn areas.
function areas.BeginFrame(layer, canvasW, canvasH, hostMapID, openMapApi)
    local prevHover = curHoverKey
    areas.Clear()
    curHoverKey = prevHover
    curLayer = layer
    curCanvasW = canvasW or 0
    curCanvasH = canvasH or 0
    curHostMapID = hostMapID
    curOpenMapAPI = openMapApi
end

--- Add and project a rare's fitted spawn area or patrol path onto the current map canvas.
function areas.AddArea(key, srcMapID, points, color, isFocused, hoverOnly)
    if not (curLayer and curCanvasW > 0 and curCanvasH > 0 and points and #points >= 2) then
        return
    end
    srcMapID = srcMapID or curHostMapID
    if not srcMapID then return end

    local ovals = get_cached_ovals(key, points)
    if not ovals or #ovals == 0 then return end

    local r = (color and color[1]) or 0.96
    local g = (color and color[2]) or 0.78
    local b = (color and color[3]) or 0.28
    local isActiveHover = (key ~= nil and key == curHoverKey) or isFocused
    local bucket = key and itemsByKey[key]
    if key and not bucket then
        bucket = {}
        itemsByKey[key] = bucket
    end

    local function register_tex(texPath, subLevel, c1, c2, c3, c4, baseA, focusA)
        local tex = acquire_texture(curLayer, subLevel)
        tex:SetTexture(texPath)
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetVertexColor(r, g, b, 1)
        set_quad(tex, c1, c2, c3, c4, curLayer)
        local item = {
            tex        = tex,
            areaKey    = key,
            isFocused  = isFocused and true or false,
            baseAlpha  = hoverOnly and 0 or baseA,
            hoverAlpha = focusA,
        }
        activeItems[#activeItems + 1] = item
        if bucket then
            bucket[#bucket + 1] = item
        end
        apply_item_visual(item, isActiveHover)
    end

    for i = 1, #ovals do
        local ov = ovals[i]
        local cs = ov.corners
        local c1 = project_corner(cs[1], srcMapID, curHostMapID, curCanvasW, curCanvasH, curOpenMapAPI)
        local c2 = c1 and project_corner(cs[2], srcMapID, curHostMapID, curCanvasW, curCanvasH, curOpenMapAPI)
        local c3 = c2 and project_corner(cs[3], srcMapID, curHostMapID, curCanvasW, curCanvasH, curOpenMapAPI)
        local c4 = c3 and project_corner(cs[4], srcMapID, curHostMapID, curCanvasW, curCanvasH, curOpenMapAPI)

        if c1 and c2 and c3 and c4 then
            local minX = math_min(c1[1], c2[1], c3[1], c4[1])
            local maxX = math_max(c1[1], c2[1], c3[1], c4[1])
            local minY = math_min(c1[2], c2[2], c3[2], c4[2])
            local maxY = math_max(c1[2], c2[2], c3[2], c4[2])

            if maxX >= -40 and minX <= curCanvasW + 40 and maxY >= -40 and minY <= curCanvasH + 40 then
                if ov.isSoft then
                    register_tex(TEX_AREA_SOFT, -2, c1, c2, c3, c4, ALPHA_SOFT_BASE, ALPHA_SOFT_FOCUS)
                else
                    local spanW = math_min(maxX - minX, maxY - minY)
                    local ringTex = (spanW < 72) and TEX_AREA_RING_B or TEX_AREA_RING
                    register_tex(TEX_AREA_FILL, -2, c1, c2, c3, c4, ALPHA_FILL_BASE, ALPHA_FILL_FOCUS)
                    register_tex(ringTex, -1, c1, c2, c3, c4, ALPHA_RING_BASE, ALPHA_RING_FOCUS)
                end
            end
        end
    end
end

--- Highlight or reveal an area by key when hovering its rare pin.
function areas.SetHovered(key)
    if curHoverKey == key then return end
    local prevKey = curHoverKey
    curHoverKey = key

    if prevKey and itemsByKey[prevKey] then
        local prevList = itemsByKey[prevKey]
        for i = 1, #prevList do
            apply_item_visual(prevList[i], false)
        end
    end
    if key and itemsByKey[key] then
        local nextList = itemsByKey[key]
        for i = 1, #nextList do
            apply_item_visual(nextList[i], true)
        end
    end
end
