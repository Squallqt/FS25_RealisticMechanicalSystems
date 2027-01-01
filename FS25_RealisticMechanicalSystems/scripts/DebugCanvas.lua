-- Copyright © 2026 Squallqt. All rights reserved.

---Drawing board of the debug window, in pixels of a 2560 x 1440 screen at interface scale 1
RMS_DebugCanvas = {}

local SCREEN_W, SCREEN_H = 2560, 1440
local WINDOW_W, WINDOW_SHARE = 2480, 0.98 -- px, share of the width of the screen
local MIN_UNIT = 0.75 -- pixels of the screen per pixel of the layout
local MIN_SCALE, MIN_SCREEN_PX = 0.8, 9
local MIN_CORNER = 2 -- pixels of the screen, under it a corner does not show
local CORNER_UNIT = 20 -- pixels of a 1080p screen the engine counts a corner in
-- the capitals of the game font stand 25 of its 35 units on the line
local CAP_HALF = 25 / 35 / 2
local MEASURE_PX = 100
local MAX_WIDTHS = 6000
local PULSE_SPEED, PULSE_LENGTH, PULSE_GAP = 0.16, 26, 420 -- px per ms, px, px

RMS_DebugCanvas.SEP = "  ·  "
RMS_DebugCanvas.MIN_TEXT = 12 -- px, under it a text goes to the next line

---Returns the linear colour of an sRGB hex code
-- @param string hex sRGB hex code
-- @param float? alpha alpha
-- @return table color rgba color
local function srgb(hex, alpha)
    local color = {}
    for index = 1, 3 do
        local value = tonumber(hex:sub(index * 2 - 1, index * 2), 16) / 255
        color[index] = value <= 0.04045 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
    end
    color[4] = alpha or 1
    return color
end

local fades = {}

---Returns a colour at another alpha, the same table each time
-- @param table color rgba color
-- @param float alpha alpha
-- @return table color rgba color
function RMS_DebugCanvas.fade(color, alpha)
    fades[color] = fades[color] or {}
    fades[color][alpha] = fades[color][alpha] or {color[1], color[2], color[3], alpha}
    return fades[color][alpha]
end

RMS_DebugCanvas.COLOR = {
    frame = srgb("ffffff", 0.10),
    panel = srgb("090a08", 0.965),
    head = srgb("ffffff", 0.03),
    board = srgb("ffffff", 0.018),
    tile = srgb("ffffff", 0.045),
    stripe = srgb("ffffff", 0.028),
    line = srgb("ffffff", 0.08),
    grid = srgb("ffffff", 0.05),
    track = srgb("ffffff", 0.10),
    chip = srgb("ffffff", 0.08),
    wireOff = srgb("ffffff", 0.10),
    nodeOff = srgb("ffffff", 0.30),
    text = srgb("f2f5e8"),
    label = srgb("a6a99b"),
    dim = srgb("85877c"),
    dark = srgb("0b0d08"),
    ok = srgb("8fc31f"),
    yellow = srgb("f1d548"),
    orange = srgb("f29a3a"),
    red = srgb("f0544a"),
    blue = srgb("4aa8e6"),
    bar = srgb("c4c8b8"),
    oil = srgb("8f9680", 0.45),
    oilAlert = srgb("f0544a", 0.5),
    heat = srgb("ec9a46"),
    normal = srgb("5d6058"),
    tick = srgb("f2f5e8", 0.95),
    toolEdge = srgb("6f7365"),
    tool = srgb("2c2e27"),
    green = HUD.COLOR.ACTIVE
}
local COLOR = RMS_DebugCanvas.COLOR

RMS_DebugCanvas.CAUSE_COLORS = {srgb("4fb4dc"), srgb("b48ae8"), srgb("45c79c"), srgb("e384bd"), srgb("8f9bf2"), srgb("d9b25a"), srgb("6fd0d6")}

RMS_DebugCanvas.LEFT, RMS_DebugCanvas.CENTER, RMS_DebugCanvas.RIGHT = 1, 2, 3
local LEFT = RMS_DebugCanvas.LEFT
local ALIGNMENTS = {RenderText.ALIGN_LEFT, RenderText.ALIGN_CENTER, RenderText.ALIGN_RIGHT}

local ATLASES = {rms_Hud = "rms_Hud.picto_engine", rms_WorkshopFluids = "rms_WorkshopFluids.tyre", rms_LampGlow = "rms_LampGlow.glow",
    rms_ChartLine = "rms_ChartLine.line", rms_Machines = "rms_Machines.tractor", rms_Tyres = "rms_Tyres.tractor0", gui = "gui.icon_weather_sun"}
local WHITE = {1, 1, 1, 1}
local LINE_IMAGE_H = 1.4 -- height of the image of a line, its soft edges with it, over the line
local overlays

---Creates the images, once their atlases are loaded
function RMS_DebugCanvas.createOverlays()
    overlays = {}
    for atlas, slice in pairs(ATLASES) do
        overlays[atlas] = g_overlayManager:createOverlay(slice, 0, 0, 0, 0)
    end
end

---Deletes the images
function RMS_DebugCanvas.deleteOverlays()
    if overlays ~= nil then
        for _, overlay in pairs(overlays) do
            overlay:delete()
        end
        overlays = nil
    end
end

local L = {scale = 1, originX = 0, originY = 0}
local widths, widthCount = {[false] = {}, [true] = {}}, 0

---Starts a layout at the scale of the screen
function RMS_DebugCanvas.begin()
    local unit = g_screenHeight / SCREEN_H * math.min(g_gameSettings:getValue(GameSettings.SETTING.UI_SCALE), 1)
    L.unit = math.min(math.max(unit, MIN_UNIT), g_screenWidth * WINDOW_SHARE / WINDOW_W)
    L.left = (g_screenWidth - SCREEN_W * L.unit) / 2
    L.commands = {drawings = {}, wires = {}, texts = {}}
    L.styles, L.overflows = {}, {}
    L.isMeasuring = false
    L.scale, L.originX, L.originY = 1, 0, 0
    L.top, L.bottom = -math.huge, math.huge
end

---Ends a layout
-- @return table commands commands to draw each frame
-- @return table overflows texts wider than their room
function RMS_DebugCanvas.finish()
    return L.commands, L.overflows
end

---Draws what follows larger or smaller around a point
-- @param float scale scale, 1 to come back
-- @param float? x x of the point (layout pixels)
-- @param float? y y of the point (layout pixels)
function RMS_DebugCanvas.setScale(scale, x, y)
    L.scale, L.originX, L.originY = scale, x or 0, y or 0
end

---Draws of what follows only the part between two heights
-- @param float? top top (layout pixels), nil to come back
-- @param float? bottom bottom (layout pixels)
function RMS_DebugCanvas.setPart(top, bottom)
    L.top, L.bottom = top or -math.huge, bottom or math.huge
end

---Returns the smallest scale a column can take, its smallest text still read on this screen
-- @return float scale scale
function RMS_DebugCanvas.getMinScale()
    return math.min(math.max(MIN_SCALE, MIN_SCREEN_PX / (RMS_DebugCanvas.MIN_TEXT * L.unit)), 1)
end

---Returns a point of the layout before the scale in force
-- @param float x x (layout pixels)
-- @param float y y (layout pixels)
-- @return float x x (layout pixels)
-- @return float y y (layout pixels)
function RMS_DebugCanvas.toPage(x, y)
    return L.originX + (x - L.originX) * L.scale, L.originY + (y - L.originY) * L.scale
end

---Returns a point of the layout on the screen
-- @param float x x (layout pixels)
-- @param float y y (layout pixels)
-- @return float x x (screen)
-- @return float y y (screen)
function RMS_DebugCanvas.toScreen(x, y)
    local pageX, pageY = RMS_DebugCanvas.toPage(x, y)
    return (L.left + pageX * L.unit) / g_screenWidth, 1 - pageY * L.unit / g_screenHeight
end
local toScreen = RMS_DebugCanvas.toScreen

---Returns a point of the screen in the layout, before the scale in force
-- @param float x x (screen)
-- @param float y y (screen)
-- @return float x x (layout pixels)
-- @return float y y (layout pixels)
function RMS_DebugCanvas.fromScreen(x, y)
    return (x * g_screenWidth - L.left) / L.unit, (1 - y) * g_screenHeight / L.unit
end

---Returns the size on the screen of a length of the layout
-- @param float length length (layout pixels)
-- @return float width as a width (screen)
-- @return float height as a height (screen)
function RMS_DebugCanvas.toSize(length)
    local pixels = length * L.unit * L.scale
    return pixels / g_screenWidth, pixels / g_screenHeight
end

---Runs a part of the layout without drawing it
-- @param function draw part of the layout
-- @param any ... its arguments
-- @return any first what it returns first
-- @return any second what it returns next
function RMS_DebugCanvas.measureOnly(draw, ...)
    local wasMeasuring = L.isMeasuring
    L.isMeasuring = true
    local first, second = draw(...)
    L.isMeasuring = wasMeasuring
    return first, second
end

---Returns where a drawing taller than its room can be cut between two of its lines
-- @param function draw drawing, called with its place and width
-- @param float w width (layout pixels)
-- @param float from height it is cut at already (layout pixels)
-- @param float room height of the part to keep (layout pixels)
-- @return float cut height to cut it at (layout pixels)
function RMS_DebugCanvas.findCut(draw, w, from, room)
    L.spans = {}
    RMS_DebugCanvas.measureOnly(draw, 0, 0, w)
    local spans, cut, isMoved = L.spans, from + room, true
    L.spans = nil
    while isMoved do
        isMoved = false
        for _, span in ipairs(spans) do
            if span[1] < cut and span[2] > cut then
                cut, isMoved = span[1], true
            end
        end
    end
    return cut > from and cut or from + room
end

---Tells whether a drawing shows: not while measuring, nor out of the part drawn
-- @param float top top (layout pixels)
-- @param float bottom bottom (layout pixels)
-- @return boolean isShown true when it does
local function getIsShown(top, bottom)
    if L.spans ~= nil then
        table.insert(L.spans, {top, bottom})
    end
    local middle = (top + bottom) / 2
    return not L.isMeasuring and middle >= L.top and middle < L.bottom
end

---Returns the width of a text, measured once for all its sizes
-- @param string text text
-- @param float px text size (layout pixels)
-- @param boolean? isBold true for bold
-- @return float width width (layout pixels)
function RMS_DebugCanvas.measure(text, px, isBold)
    isBold = isBold == true
    local width = widths[isBold][text]
    if width == nil then
        if widthCount >= MAX_WIDTHS then
            widths, widthCount = {[false] = {}, [true] = {}}, 0
        end
        setTextBold(isBold)
        width = getTextWidth(MEASURE_PX / g_screenHeight, text) * g_screenWidth / MEASURE_PX
        setTextBold(false)
        widths[isBold][text], widthCount = width, widthCount + 1
    end
    return width * px
end
local measure = RMS_DebugCanvas.measure

---Adds a drawing to the layout, over the ones before it
-- @param table drawing rectangle or image
local function add(drawing)
    table.insert(L.commands.drawings, drawing)
end

---Draws a rectangle
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param float h height (layout pixels)
-- @param table color rgba color
-- @param float? radius corner radius (layout pixels)
function RMS_DebugCanvas.rect(x, y, w, h, color, radius)
    if not getIsShown(y, y + h) or w <= 0 or h <= 0 then
        return
    end
    local left, bottom = toScreen(x, y + h)
    local unit = L.unit * L.scale
    local corner = (radius or 0) * unit
    add({x = left, y = bottom, w = w * unit / g_screenWidth, h = h * unit / g_screenHeight, color = color,
        corner = corner < MIN_CORNER and 0 or corner * 1080 / g_screenHeight / CORNER_UNIT})
end
local rect = RMS_DebugCanvas.rect

---Draws a rectangle whose corners are rounded at the top only
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param float h height (layout pixels)
-- @param table color rgba color
-- @param float radius corner radius (layout pixels)
function RMS_DebugCanvas.rectTop(x, y, w, h, color, radius)
    rect(x, y, w, h + radius * 2, color, radius)
    local shape = L.commands.drawings[#L.commands.drawings]
    shape.clipX, shape.clipY = toScreen(x, y + h)
end

---Draws a thin line across or down, of whole pixels: off their grid it can vanish
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param float h height (layout pixels)
-- @param table color rgba color
function RMS_DebugCanvas.rule(x, y, w, h, color)
    if not getIsShown(y, y + h) or w <= 0 or h <= 0 then
        return
    end
    local left, top = toScreen(x, y)
    local unit = L.unit * L.scale
    local pixelsX, pixelsY = math.max(math.floor(w * unit + 0.5), 1), math.max(math.floor(h * unit + 0.5), 1)
    add({x = math.floor(left * g_screenWidth + 0.5) / g_screenWidth, y = (math.floor(top * g_screenHeight + 0.5) - pixelsY) / g_screenHeight,
        w = pixelsX / g_screenWidth, h = pixelsY / g_screenHeight, color = color, corner = 0})
end

local slices = {}

---Returns the place of a slice in its atlas, looked up once
-- @param string slice slice of the atlas
-- @return table place uvs, and ratio, its height over its width
local function getSlice(slice)
    if slices[slice] == nil then
        local info = g_overlayManager:getSliceInfoById(slice)
        local uvs, size = info.uvs, info.imageSize
        slices[slice] = {uvs = uvs, ratio = math.abs((uvs[4] - uvs[2]) * size[2] / ((uvs[5] - uvs[1]) * size[1]))}
    end
    return slices[slice]
end

local LINE_SLICE = "rms_ChartLine.line"

---Draws a straight line at any angle
-- @param float x1 x of its start (layout pixels)
-- @param float y1 y of its start (layout pixels)
-- @param float x2 x of its end (layout pixels)
-- @param float y2 y of its end (layout pixels)
-- @param float thickness thickness (layout pixels)
-- @param table color rgba color
function RMS_DebugCanvas.line(x1, y1, x2, y2, thickness, color)
    if not getIsShown(math.min(y1, y2), math.max(y1, y2)) then
        return
    end
    local startX, startY = toScreen(x1, y1)
    local endX, endY = toScreen(x2, y2)
    local acrossPx, upPx = (endX - startX) * g_screenWidth, (endY - startY) * g_screenHeight
    local angle, height = math.atan2(upPx, acrossPx), math.max(thickness * L.unit * L.scale, 1) * LINE_IMAGE_H
    add({slice = LINE_SLICE, uvs = getSlice(LINE_SLICE).uvs, overlay = overlays.rms_ChartLine, angle = angle,
        x = startX + math.sin(angle) * height / 2 / g_screenWidth, y = startY - math.cos(angle) * height / 2 / g_screenHeight,
        w = math.sqrt(acrossPx * acrossPx + upPx * upPx) / g_screenWidth, h = height / g_screenHeight, color = color})
end

---Draws an image of an atlas
-- @param string slice slice of the atlas
-- @param float x left (layout pixels)
-- @param float middle y of its middle (layout pixels)
-- @param float w width (layout pixels)
-- @param table color rgba color
-- @param float? h height (layout pixels), as its shape asks when nil
function RMS_DebugCanvas.image(slice, x, middle, w, color, h)
    h = h or w * getSlice(slice).ratio
    if not getIsShown(middle - h / 2, middle + h / 2) then
        return
    end
    local left, bottom = toScreen(x, middle + h / 2)
    local unit = L.unit * L.scale
    add({slice = slice, uvs = getSlice(slice).uvs, overlay = overlays[slice:match("^[^.]+")], x = left, y = bottom, w = w * unit / g_screenWidth,
        h = h * unit / g_screenHeight, color = color})
end

---Draws an image where it stands on the screen
-- @param string slice slice of the atlas
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float w width (screen)
-- @param float h height (screen)
local function paintImage(slice, x, y, w, h)
    if not L.isMeasuring then
        add({slice = slice, uvs = getSlice(slice).uvs, overlay = overlays[slice:match("^[^.]+")], x = x, y = y, w = w, h = h, color = WHITE})
    end
end

RMS_DebugCanvas.PAINTER = {
    rect = function(x, y, w, h, color)
        if not L.isMeasuring then
            add({x = x, y = y, w = w, h = h, color = color, corner = 0})
        end
    end,
    body = paintImage,
    tyre = paintImage
}

---Writes a text, its capitals centred on y
-- @param float x x (layout pixels)
-- @param float y y of the middle of its capitals (layout pixels)
-- @param string text text
-- @param float px text size (layout pixels)
-- @param table color rgba color
-- @param integer? align RMS_DebugCanvas.LEFT, CENTER or RIGHT, left when nil
-- @param boolean? isBold true for bold
-- @param float? room width it has to hold in (layout pixels)
-- @return float width width of the text (layout pixels)
function RMS_DebugCanvas.label(x, y, text, px, color, align, isBold, room)
    local width = measure(text, px, isBold)
    if not getIsShown(y - px / 2, y + px / 2) or text == "" then
        return width
    end
    if room ~= nil and width > room + 0.5 then
        table.insert(L.overflows, {text = text, width = width, room = room})
    end
    isBold, align = isBold == true, align or LEFT
    local styles = L.styles[color]
    if styles == nil then
        styles = {}
        L.styles[color] = styles
    end
    local key = isBold and -align or align
    local group = styles[key]
    if group == nil then
        group = {color = color, align = align, isBold = isBold}
        styles[key] = group
        table.insert(L.commands.texts, group)
    end
    local size = px * L.unit * L.scale / g_screenHeight
    local left, middle = toScreen(x, y)
    table.insert(group, {x = left, y = middle - CAP_HALF * size, size = size, text = text})
    return width
end

---Returns the lines words take in a width, a longer word broken between letters
-- @param string text text
-- @param float w width (layout pixels)
-- @param float px text size (layout pixels)
-- @param boolean? isBold true for bold
-- @return table lines lines
function RMS_DebugCanvas.wrapWords(text, w, px, isBold)
    if measure(text, px, isBold) <= w then
        return {text}
    end
    local lines, line = {}, ""
    for word in text:gmatch("%S+") do
        local joined = line == "" and word or line .. " " .. word
        if measure(joined, px, isBold) <= w then
            line = joined
        else
            if line ~= "" then
                table.insert(lines, line)
            end
            line = word
            while measure(line, px, isBold) > w and utf8Strlen(line) > 1 do
                local length, count = utf8Strlen(line), 1
                while count < length - 1 and measure(utf8Substr(line, 0, count + 1), px, isBold) <= w do
                    count = count + 1
                end
                table.insert(lines, utf8Substr(line, 0, count))
                line = utf8Substr(line, count, length - count)
            end
        end
    end
    table.insert(lines, line)
    return lines
end
local wrapWords = RMS_DebugCanvas.wrapWords

---Returns the lines items take in a width, broken between two items, then inside one too long
-- @param table items texts
-- @param float w width (layout pixels)
-- @param float px text size (layout pixels)
-- @return table lines lines
function RMS_DebugCanvas.wrapItems(items, w, px)
    local lines, line = {}, nil
    for _, entry in ipairs(items) do
        local joined = line == nil and entry or line .. RMS_DebugCanvas.SEP .. entry
        if measure(joined, px) <= w then
            line = joined
        else
            if line ~= nil then
                table.insert(lines, line)
            end
            local parts = wrapWords(entry, w, px)
            line = table.remove(parts)
            for _, part in ipairs(parts) do
                table.insert(lines, part)
            end
        end
    end
    table.insert(lines, line)
    return lines
end

---Returns the items of a text joined by the separator
-- @param string text text
-- @return table items items
function RMS_DebugCanvas.splitItems(text)
    local items, start = {}, 1
    while true do
        local first, last = text:find(RMS_DebugCanvas.SEP, start, true)
        if first == nil then
            table.insert(items, text:sub(start))
            return items
        end
        table.insert(items, text:sub(start, first - 1))
        start = last + 1
    end
end

---Returns a text on one line, a little smaller when it asks for more room, then on as many lines as it takes
-- @param string text text
-- @param float px text size (layout pixels)
-- @param float room width it has to hold in (layout pixels)
-- @param boolean? isBold true for bold
-- @return table lines lines
-- @return float size text size (layout pixels)
function RMS_DebugCanvas.fitLines(text, px, room, isBold)
    local width = measure(text, px, isBold)
    local size = width > room and math.max(px * room / width, RMS_DebugCanvas.MIN_TEXT) or px
    return wrapWords(text, room + 0.5, size, isBold), size
end

---Writes the lines of fitLines
-- @param float x x (layout pixels)
-- @param float y y of the middle of the first line (layout pixels)
-- @param string text text
-- @param float px text size (layout pixels)
-- @param float room width it has to hold in (layout pixels)
-- @param table color rgba color
-- @param integer? align RMS_DebugCanvas.LEFT, CENTER or RIGHT, left when nil
-- @param boolean? isBold true for bold
-- @return integer count number of lines
function RMS_DebugCanvas.writeFitted(x, y, text, px, room, color, align, isBold)
    local lines, size = RMS_DebugCanvas.fitLines(text, px, room, isBold)
    for index, line in ipairs(lines) do
        RMS_DebugCanvas.label(x, y + (index - 1) * (size + 2), line, size, color, align, isBold, room)
    end
    return #lines
end

---Draws a bar, its share filled
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param float h height (layout pixels)
-- @param float share share filled, 0 to 1
-- @param table color rgba color of the fill
function RMS_DebugCanvas.bar(x, y, w, h, share, color)
    rect(x, y, w, h, COLOR.track, h / 2)
    if share > 0 then
        rect(x, y, math.max(w * math.min(share, 1), h), h, color, h / 2)
    end
end

---Runs a pulse along a wire, from the machine to its zone
-- @param table points x and y of each corner of the wire (layout pixels), in turn
-- @param table color rgba color
-- @param integer hidden stretch of the wire it does not show on, a note standing there
function RMS_DebugCanvas.addPulse(points, color, hidden)
    local wire = {color = color, length = 0}
    for index = 1, #points - 3, 2 do
        local x1, y1, x2, y2 = points[index], points[index + 1], points[index + 2], points[index + 3]
        local length = math.abs(x2 - x1) + math.abs(y2 - y1)
        if length > 0 then
            table.insert(wire, {x = x1, y = y1, stepX = (x2 - x1) / length, stepY = (y2 - y1) / length, length = length,
                isHidden = index == 2 * hidden - 1})
            wire.length = wire.length + length
        end
    end
    table.insert(L.commands.wires, wire)
end

---Draws the pulses of the wires where they are by now
-- @param table wires wires of the layout
local function drawPulses(wires)
    for _, wire in ipairs(wires) do
        local head = g_time * PULSE_SPEED % (wire.length + PULSE_GAP)
        for _, part in ipairs(wire) do
            local first, last = math.max(head - PULSE_LENGTH, 0), math.min(head, part.length)
            if last > first and not part.isHidden then
                local left, right = part.x + part.stepX * first, part.x + part.stepX * last
                local top, foot = part.y + part.stepY * first, part.y + part.stepY * last
                local x, y = toScreen(math.min(left, right) - 1.25, math.max(top, foot) + 1.25)
                drawFilledRect(x, y, (math.abs(right - left) + 2.5) * L.unit / g_screenWidth, (math.abs(foot - top) + 2.5) * L.unit / g_screenHeight,
                    wire.color[1], wire.color[2], wire.color[3], 1)
            end
            head = head - part.length
            if head <= 0 then
                break
            end
        end
    end
end

---Draws an image
-- @param table image command of the layout
local function drawImage(image)
    local overlay, color = image.overlay, image.color
    overlay:setUVs(image.uvs)
    overlay:setPosition(image.x, image.y)
    overlay:setDimension(image.w, image.h)
    overlay:setRotation(image.angle or 0, 0, 0)
    overlay:setColor(color[1], color[2], color[3], color[4])
    overlay:render()
end

---Draws the rectangles, lines and images one over the other
-- @param table drawings commands of the layout
local function drawDrawings(drawings)
    for _, shape in ipairs(drawings) do
        local color = shape.color
        if shape.corner == 0 then
            drawFilledRect(shape.x, shape.y, shape.w, shape.h, color[1], color[2], color[3], color[4])
        elseif shape.clipY ~= nil then
            drawFilledRectRound(shape.x, shape.y, shape.w, shape.h, shape.corner, color[1], color[2], color[3], color[4], shape.clipX, shape.clipY, 1, 1)
        elseif shape.corner ~= nil then
            drawFilledRectRound(shape.x, shape.y, shape.w, shape.h, shape.corner, color[1], color[2], color[3], color[4])
        else
            drawImage(shape)
        end
    end
end

---Draws a layout
-- @param table commands commands of the layout
function RMS_DebugCanvas.render(commands)
    drawDrawings(commands.drawings)
    drawPulses(commands.wires)
    setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_BASELINE)
    for _, group in ipairs(commands.texts) do
        local color = group.color
        setTextColor(color[1], color[2], color[3], color[4])
        setTextAlignment(ALIGNMENTS[group.align])
        setTextBold(group.isBold)
        for _, entry in ipairs(group) do
            renderText(entry.x, entry.y, entry.size, entry.text)
        end
    end
    setTextAlignment(RenderText.ALIGN_LEFT)
    setTextBold(false)
    setTextColor(1, 1, 1, 1)
end
