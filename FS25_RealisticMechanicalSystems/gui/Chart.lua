-- Copyright © 2026 Squallqt. All rights reserved.

---Draws smooth strokes, and the band, legend and markers of the remap chart
RMS_Chart = {}
RMS_Chart.MAX_WIDTH = 14 -- px, widest arc the solid columns of the slice fill

-- stroke slice texels
local SLICE_COLUMNS, SLICE_ROWS = 13, 16
local EDGE_COLUMN = 8
local FIRST_COLUMN = 0.5 -- centre of the first solid column
local CLEAR_COLUMNS = 4.5 -- clear columns read past the edge
local DISC_EDGE = 62 / 64 -- radius of the disc, share of half its slice
local SOLID_COLUMN, SOLID_ROW = 4, 8
local LAST_SOLID_ROW = 11.5 -- centre of the last solid row
local FADE_ROW = 2.277 -- row of half coverage on the top fade
local FADE_ROWS = 3.446 -- top fade rows per screen pixel
local CLEAR_ROW = -0.5 -- farthest row read past the top fade
local CURVE_TOLERANCE = 0.05 -- px
local MAX_TURN = math.rad(15)
local DASH_GAP = 1.4 -- gap, share of the dash
-- cap faces at 45 and 0 degrees, share of the half width
local CAP_SIDE, CAP_TIP = 0.96, 1.08
local BAND_FADE = 1.6 -- share of the solid half width of the stroke above
local BAND_TOLERANCE = 0.25 -- px

---Creates the legend and marker overlays from the loaded atlases
function RMS_Chart.createOverlays()
    RMS_Chart.line = g_overlayManager:createOverlay("rms_ChartLine.line")
    RMS_Chart.dashes = g_overlayManager:createOverlay("rms_ChartLine.dashes")
    RMS_Chart.disc = g_overlayManager:createOverlay("gui.whiteCircleFilled")
end

---Deletes the legend and marker overlays
function RMS_Chart.deleteOverlays()
    if RMS_Chart.line ~= nil then
        RMS_Chart.line:delete()
        RMS_Chart.dashes:delete()
        RMS_Chart.disc:delete()
        RMS_Chart.line, RMS_Chart.dashes, RMS_Chart.disc = nil, nil, nil
    end
end

---Draws a solid or dashed legend sample centred in its element
-- @param table element swatch element
-- @param table entry legend entry
function RMS_Chart.drawLegendSwatch(element, entry)
    local overlay = entry.isDashed and RMS_Chart.dashes or RMS_Chart.line
    local height = element.absSize[2] * (entry.isDashed and 4 or 6) / 20
    local y = element.absPosition[2] + (element.absSize[2] - height) * 0.5
    overlay:setDimension(element.absSize[1], height)
    overlay:setColor(unpack(entry.color))
    overlay:setPosition(element.absPosition[1], y)
    overlay:render()
end

---Draws a disc centred on a screen point
-- @param float x centre x (screen)
-- @param float y centre y (screen)
-- @param float diameter diameter in screen pixels
-- @param table color rgba color
function RMS_Chart.drawDisc(x, y, diameter, color)
    local overlay = RMS_Chart.disc
    local width, height = diameter / g_screenWidth, diameter / g_screenHeight
    overlay:setDimension(width, height)
    overlay:setColor(color[1], color[2], color[3], color[4])
    overlay:setPosition(x - width * 0.5, y - height * 0.5)
    overlay:render()
end

---Returns an empty drawing
-- @return table drawing empty drawing
function RMS_Chart.newDrawing()
    return { slice = g_overlayManager:getSliceInfoById("rms_ChartLine.stroke"), ids = {}, xs = {}, ys = {}, widths = {}, heights = {} }
end

---Adds a rectangle of an image in a turned frame
-- @param table drawing drawing
-- @param string filename image
-- @param table corners uvs of the rectangle
-- @param float x frame origin x (px)
-- @param float y frame origin y (px)
-- @param float angle frame angle (radians)
-- @param float a0 start along (px)
-- @param float a1 end along (px)
-- @param float c0 start across (px)
-- @param float c1 end across (px)
-- @param table color rgba color
local function addImage(drawing, filename, corners, x, y, angle, a0, a1, c0, c1, color)
    local id = createImageOverlay(filename)
    setOverlayUVs(id, unpack(corners))
    setOverlayRotation(id, angle, 0, 0)
    setOverlayColor(id, color[1], color[2], color[3], color[4])
    local count, cos, sin = #drawing.ids + 1, math.cos(angle), math.sin(angle)
    drawing.ids[count] = id
    drawing.xs[count] = (x + cos * a0 - sin * c0) / g_screenWidth
    drawing.ys[count] = (y + sin * a0 + cos * c0) / g_screenHeight
    drawing.widths[count] = (a1 - a0) / g_screenWidth
    drawing.heights[count] = (c1 - c0) / g_screenHeight
end

---Adds a rectangle of the stroke slice in a turned frame
-- @param table drawing drawing
-- @param float x frame origin x (px)
-- @param float y frame origin y (px)
-- @param float angle frame angle (radians)
-- @param float a0 start along (px)
-- @param float a1 end along (px)
-- @param float c0 start across (px)
-- @param float c1 end across (px)
-- @param table u column at origin, per px along and across
-- @param table v row at origin, per px along and across
-- @param table color rgba color
local function addCell(drawing, x, y, angle, a0, a1, c0, c1, u, v, color)
    if a1 <= a0 or c1 <= c0 then
        return
    end
    local uvs, corners = drawing.slice.uvs, {}
    for index = 1, 4 do
        local along = index <= 2 and a0 or a1
        local across = index % 2 == 1 and c0 or c1
        local column = u[1] + u[2] * along + u[3] * across
        local row = v[1] + v[2] * along + v[3] * across
        corners[2 * index - 1] = uvs[1] + (uvs[5] - uvs[1]) * column / SLICE_COLUMNS
        corners[2 * index] = uvs[4] + (uvs[2] - uvs[4]) * row / SLICE_ROWS
    end
    addImage(drawing, drawing.slice.filename, corners, x, y, angle, a0, a1, c0, c1, color)
end

---Returns the turn from an angle to another
-- @param float before first angle (radians)
-- @param float after second angle (radians)
-- @return float turn turn, between minus pi and pi (radians)
local function getTurn(before, after)
    return (after - before + math.pi) % (2 * math.pi) - math.pi
end

---Returns how far a side of a stroke runs past a joint
-- @param float before angle before the joint (radians)
-- @param float after angle after the joint (radians)
-- @param integer side 1 left, -1 right
-- @param float radius half width (px)
-- @return float reach distance past the joint (px)
local function getJointReach(before, after, side, radius)
    local turn = getTurn(before, after)
    local half = math.tan(math.abs(turn) / 2)
    if side * turn > 0 then
        return -(radius - 0.5) * half
    end
    return (radius + 0.5) * half
end

---Adds the rounded end of a stroke
-- @param table drawing drawing
-- @param float x end x (px)
-- @param float y end y (px)
-- @param float angle direction out of the stroke (radians)
-- @param float radius half width (px)
-- @param float seam start of the cap past the end (px)
-- @param table color rgba color
local function addCap(drawing, x, y, angle, radius, seam, color)
    local side, tip = CAP_SIDE * radius, CAP_TIP * radius
    local rows = math.min(FADE_ROWS, (LAST_SOLID_ROW - FADE_ROW) / (tip - seam))
    local finish = tip + (FADE_ROW - CLEAR_ROW) / rows
    local diagonal = math.sqrt(0.5)
    local v = { FADE_ROW + rows * tip, -rows, 0 }
    addCell(drawing, x, y, angle, seam, finish, 0, radius + 0.5, { EDGE_COLUMN - side, diagonal, diagonal }, v, color)
    addCell(drawing, x, y, angle, seam, finish, -radius - 0.5, 0, { EDGE_COLUMN - side, diagonal, -diagonal }, v, color)
end

---Adds a stroke along a polyline, both ends rounded
-- @param table drawing drawing
-- @param table points x and y in turn (px)
-- @param float radius half width (px)
-- @param table color rgba color
local function addRun(drawing, points, radius, color)
    local count = #points / 2
    local angles, lengths = {}, {}
    for index = 1, count - 1 do
        local dx, dy = points[2 * index + 1] - points[2 * index - 1], points[2 * index + 2] - points[2 * index]
        angles[index], lengths[index] = math.atan2(dy, dx), math.sqrt(dx * dx + dy * dy)
    end
    local seam = (math.sqrt(2) * CAP_SIDE - 1) * radius
    -- each side also covers the solid half of the other side
    local core = math.min(radius - 0.5, EDGE_COLUMN - FIRST_COLUMN - radius)
    for index = 1, count - 1 do
        local angle = angles[index]
        for side = -1, 1, 2 do
            local before = index == 1 and seam or getJointReach(angles[index - 1], angle, side, radius)
            local after = index == count - 1 and seam or getJointReach(angle, angles[index + 1], side, radius)
            local near, far = -core, radius + 0.5
            if side < 0 then
                near, far = -radius - 0.5, core
            end
            addCell(drawing, points[2 * index - 1], points[2 * index], angle, -before, lengths[index] + after, near, far,
                { EDGE_COLUMN - radius, 0, side }, { SOLID_ROW, 0, 0 }, color)
        end
    end
    addCap(drawing, points[1], points[2], angles[1] + math.pi, radius, seam, color)
    addCap(drawing, points[2 * count - 1], points[2 * count], angles[count - 1], radius, seam, color)
end

---Returns the points a curve needs within tolerance
-- @param table xs x of each point (px)
-- @param table ys y of each point (px)
-- @return table points x and y in turn (px)
local function simplify(xs, ys)
    local points, anchor = { xs[1], ys[1] }, 1
    while anchor < #xs do
        local last = anchor + 1
        for candidate = anchor + 2, #xs do
            local dx, dy = xs[candidate] - xs[anchor], ys[candidate] - ys[anchor]
            local limit = CURVE_TOLERANCE * math.sqrt(dx * dx + dy * dy)
            for index = anchor + 1, candidate - 1 do
                if math.abs((xs[index] - xs[anchor]) * dy - (ys[index] - ys[anchor]) * dx) > limit then
                    limit = nil
                    break
                end
            end
            if limit == nil then
                break
            end
            last = candidate
        end
        points[#points + 1], points[#points + 2] = xs[last], ys[last]
        anchor = last
    end
    return points
end

---Returns a polyline with its sharp turns rounded
-- @param table points x and y in turn (px)
-- @param float radius radius of the arcs (px)
-- @return table rounded x and y in turn (px)
local function roundTurns(points, radius)
    local rounded = { points[1], points[2] }
    for index = 3, #points - 3, 2 do
        local px, py = rounded[#rounded - 1], rounded[#rounded]
        local x, y, nx, ny = points[index], points[index + 1], points[index + 2], points[index + 3]
        local before, after = math.atan2(y - py, x - px), math.atan2(ny - y, nx - x)
        local turn = getTurn(before, after)
        if math.abs(turn) <= MAX_TURN then
            rounded[#rounded + 1], rounded[#rounded + 2] = x, y
        else
            local half = math.tan(math.abs(turn) / 2)
            local reach = math.min(radius * half, math.sqrt((x - px) ^ 2 + (y - py) ^ 2) / 2, math.sqrt((nx - x) ^ 2 + (ny - y) ^ 2) / 2)
            local arc = reach / half * (turn > 0 and 1 or -1)
            local centreX = x - math.cos(before) * reach - math.sin(before) * arc
            local centreY = y - math.sin(before) * reach + math.cos(before) * arc
            local steps = math.ceil(math.abs(turn) / MAX_TURN)
            for step = 0, steps do
                local angle = before + turn * step / steps
                rounded[#rounded + 1], rounded[#rounded + 2] = centreX + math.sin(angle) * arc, centreY - math.cos(angle) * arc
            end
        end
    end
    rounded[#rounded + 1], rounded[#rounded + 2] = points[#points - 1], points[#points]
    return rounded
end

---Adds a point to a polyline unless it repeats the last
-- @param table points x and y in turn (px)
-- @param float x x (px)
-- @param float y y (px)
local function addPoint(points, x, y)
    if x ~= points[#points - 1] or y ~= points[#points] then
        points[#points + 1], points[#points + 2] = x, y
    end
end

---Returns the dashes along a polyline
-- @param table points x and y in turn (px)
-- @param float dash dash length (px)
-- @param float gap gap length (px)
-- @return table dashes points of each dash, x and y in turn (px)
local function getDashes(points, dash, gap)
    local dashes, current, left = {}, { points[1], points[2] }, dash
    for index = 3, #points - 1, 2 do
        local x0, y0, x1, y1 = points[index - 2], points[index - 1], points[index], points[index + 1]
        local length = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
        local done = 0
        while length - done > left do
            done = done + left
            local x, y = x0 + (x1 - x0) * done / length, y0 + (y1 - y0) * done / length
            if current ~= nil then
                addPoint(current, x, y)
                table.insert(dashes, current)
                current, left = nil, gap
            else
                current, left = { x, y }, dash
            end
        end
        left = left - (length - done)
        if current ~= nil then
            addPoint(current, x1, y1)
        end
    end
    if current ~= nil then
        table.insert(dashes, current)
    end
    return dashes
end

---Adds a solid or dashed stroke along a curve
-- @param table drawing drawing
-- @param table xs x of each point (px)
-- @param table ys y of each point (px)
-- @param float width stroke width (px)
-- @param table color rgba color
-- @param float? dash dash length (px), solid when nil
function RMS_Chart.addStroke(drawing, xs, ys, width, color, dash)
    local radius = width / 2
    local points = roundTurns(simplify(xs, ys), radius)
    if dash == nil then
        addRun(drawing, points, radius, color)
        return
    end
    for _, run in ipairs(getDashes(points, dash, dash * DASH_GAP)) do
        if #run >= 4 then
            addRun(drawing, run, radius, color)
        end
    end
end

---Adds an arc up to MAX_WIDTH wide, each end rounded or cut where another arc goes on
-- @param table drawing drawing
-- @param table xs x of each point (px)
-- @param table ys y of each point (px)
-- @param float width width (px)
-- @param table color rgba color
-- @param boolean isStartCut true for a start without a rounded end
-- @param boolean isEndCut true for an end without a rounded end
function RMS_Chart.addArc(drawing, xs, ys, width, color, isStartCut, isEndCut)
    local points, radius = simplify(xs, ys), width / 2
    local count, angles, lengths = #points / 2, {}, {}
    for index = 1, count - 1 do
        local dx, dy = points[2 * index + 1] - points[2 * index - 1], points[2 * index + 2] - points[2 * index]
        angles[index], lengths[index] = math.atan2(dy, dx), math.sqrt(dx * dx + dy * dy)
    end
    -- the halves of a piece, and the pieces at a joint, cover each other a little
    local cover = math.min(1, EDGE_COLUMN - FIRST_COLUMN - radius)
    for index, angle in ipairs(angles) do
        local before, after = isStartCut and 0.5 or 0, isEndCut and 0.5 or 0
        if index > 1 then
            before = (radius + 0.5) * math.tan(math.abs(getTurn(angles[index - 1], angle)) / 2)
        end
        if index < count - 1 then
            after = (radius + 0.5) * math.tan(math.abs(getTurn(angle, angles[index + 1])) / 2)
        end
        for side = -1, 1, 2 do
            local near, far = -cover, radius + 0.5
            if side < 0 then
                near, far = -far, cover
            end
            addCell(drawing, points[2 * index - 1], points[2 * index], angle, -before, lengths[index] + after, near, far,
                { EDGE_COLUMN - radius, 0, side }, { SOLID_ROW, 0, 0 }, color)
        end
    end

    local disc, reach = g_overlayManager:getSliceInfoById("rms_ProgressRing.disc"), radius / DISC_EDGE
    local uvs = disc.uvs
    local centre = (uvs[1] + uvs[5]) / 2
    local half = { centre, uvs[2], centre, uvs[4], uvs[5], uvs[6], uvs[7], uvs[8] }
    if not isStartCut then
        addImage(drawing, disc.filename, half, points[1], points[2], angles[1] + math.pi, 0, reach, -reach, reach, color)
    end
    if not isEndCut then
        addImage(drawing, disc.filename, half, points[2 * count - 1], points[2 * count], angles[count - 1], 0, reach, -reach, reach, color)
    end
end

---Tells whether a band edge is straight between two points
-- @param table xs x of each point (px)
-- @param table ys edge y of each point (px)
-- @param integer first first point
-- @param integer last last point
-- @param float fade fade width (px)
-- @return boolean isStraight true when straight
local function isStraightEdge(xs, ys, first, last, fade)
    local dx, dy = xs[last] - xs[first], ys[last] - ys[first]
    local length = math.sqrt(dx * dx + dy * dy)
    if math.abs(dy) * dx > (CLEAR_COLUMNS - 0.5) * fade * length then
        return false
    end
    for index = first + 1, last - 1 do
        if math.abs((xs[index] - xs[first]) * dy - (ys[index] - ys[first]) * dx) > BAND_TOLERANCE * length then
            return false
        end
    end
    return true
end

---Returns the column map fading the band out past an edge
-- @param float x0 left x (px)
-- @param float x1 right x (px)
-- @param float y0 edge y at the left (px)
-- @param float y1 edge y at the right (px)
-- @param float fade fade width (px)
-- @param integer side 1 band below, -1 band above
-- @return table u column at origin, per px along and across
local function getEdgeColumns(x0, x1, y0, y1, fade, side)
    local dx, dy = x1 - x0, y1 - y0
    local scale = side / (math.sqrt(dx * dx + dy * dy) * fade)
    return { EDGE_COLUMN + (dy * x0 - dx * y0) * scale, -dy * scale, dx * scale }
end

---Adds a column of the band
-- @param table drawing drawing
-- @param float x0 left x (px)
-- @param float x1 right x (px)
-- @param float low0 lower edge y at the left (px)
-- @param float low1 lower edge y at the right (px)
-- @param float high0 upper edge y at the left (px)
-- @param float high1 upper edge y at the right (px)
-- @param float lowFade lower edge fade width (px)
-- @param float highFade upper edge fade width (px)
-- @param table color rgba color
local function addBandColumn(drawing, x0, x1, low0, low1, high0, high1, lowFade, highFade, color)
    local dx = x1 - x0
    local lowMargin = 0.5 * lowFade * math.sqrt(dx * dx + (low1 - low0) ^ 2) / dx
    local highMargin = 0.5 * highFade * math.sqrt(dx * dx + (high1 - high0) ^ 2) / dx
    local floor, ceiling = math.max(low0, low1) + lowMargin, math.min(high0, high1) - highMargin
    if ceiling < floor then
        floor = (floor + ceiling) / 2
        ceiling = floor
    end
    local solid = { SOLID_ROW, 0, 0 }
    addCell(drawing, 0, 0, 0, x0, x1, math.min(low0, low1) - lowMargin, floor, getEdgeColumns(x0, x1, low0, low1, lowFade, -1), solid, color)
    addCell(drawing, 0, 0, 0, x0, x1, floor, ceiling, { SOLID_COLUMN, 0, 0 }, solid, color)
    addCell(drawing, 0, 0, 0, x0, x1, ceiling, math.max(high0, high1) + highMargin, getEdgeColumns(x0, x1, high0, high1, highFade, 1), solid, color)
end

---Adds the band between a lower and an upper curve
-- @param table drawing drawing
-- @param table xs x of each point (px)
-- @param table lows y of the lower curve (px)
-- @param table highs y of the upper curve (px)
-- @param float lowWidth width of the lower stroke (px)
-- @param float highWidth width of the upper stroke (px)
-- @param table color rgba color
function RMS_Chart.addBand(drawing, xs, lows, highs, lowWidth, highWidth, color)
    local lowFade, highFade = BAND_FADE * (lowWidth / 2 - 0.5), BAND_FADE * (highWidth / 2 - 0.5)
    local first = 1
    while first < #xs do
        local last = first + 1
        while last < #xs and isStraightEdge(xs, lows, first, last + 1, lowFade) and isStraightEdge(xs, highs, first, last + 1, highFade) do
            last = last + 1
        end
        local x0, dx = xs[first], xs[last] - xs[first]
        local low0, dLow, high0, dHigh = lows[first], lows[last] - lows[first], highs[first], highs[last] - highs[first]
        -- split a steep step
        local parts = math.ceil(math.max(1, math.abs(dLow) * dx / ((CLEAR_COLUMNS - 0.5) * lowFade * math.sqrt(dx * dx + dLow * dLow)),
            math.abs(dHigh) * dx / ((CLEAR_COLUMNS - 0.5) * highFade * math.sqrt(dx * dx + dHigh * dHigh))))
        for part = 0, parts - 1 do
            local a, b = part / parts, (part + 1) / parts
            addBandColumn(drawing, x0 + dx * a, x0 + dx * b, low0 + dLow * a, low0 + dLow * b, high0 + dHigh * a, high0 + dHigh * b,
                lowFade, highFade, color)
        end
        first = last
    end
end

---Draws a drawing from the bottom left of its area
-- @param table drawing drawing
-- @param float x left of the area (screen)
-- @param float y bottom of the area (screen)
function RMS_Chart.drawDrawing(drawing, x, y)
    local ids, xs, ys, widths, heights = drawing.ids, drawing.xs, drawing.ys, drawing.widths, drawing.heights
    for index = 1, #ids do
        renderOverlay(ids[index], x + xs[index], y + ys[index], widths[index], heights[index])
    end
end

---Deletes the overlays of a drawing
-- @param table? drawing drawing, nil when none
function RMS_Chart.deleteDrawing(drawing)
    if drawing ~= nil then
        for _, id in ipairs(drawing.ids) do
            delete(id)
        end
    end
end
