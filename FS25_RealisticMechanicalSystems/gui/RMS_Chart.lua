-- Copyright © 2026 Squallqt. All rights reserved.

---Draws the chart texture, legend strokes and point markers
RMS_Chart = {}

---Creates the stroke overlays from the loaded atlases
function RMS_Chart.createOverlays()
    RMS_Chart.line = g_overlayManager:createOverlay("rms_ChartLine.line", 0, 0, 0, 0)
    RMS_Chart.dashes = g_overlayManager:createOverlay("rms_ChartLine.dashes", 0, 0, 0, 0)
    RMS_Chart.disc = g_overlayManager:createOverlay("gui.whiteCircleFilled", 0, 0, 0, 0)
end

---Deletes the stroke overlays
function RMS_Chart.deleteOverlays()
    if RMS_Chart.line ~= nil then
        RMS_Chart.line:delete()
        RMS_Chart.dashes:delete()
        RMS_Chart.disc:delete()
        RMS_Chart.line, RMS_Chart.dashes, RMS_Chart.disc = nil, nil, nil
    end
end

---Draws a solid or dashed legend sample centred in its element.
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

-- Each BC3 block stores 16 coverage values and an opaque white color.
local TRANSPARENT_BLOCK = string.char(255, 0) .. string.rep(string.char(73, 146, 36), 2) .. string.rep(string.char(255), 4) .. string.rep("\0", 4)
local WHITE_BLOCK = string.char(255, 0) .. string.rep("\0", 6) .. string.rep(string.char(255), 4) .. string.rep("\0", 4)
local WHITE_COLOR_BLOCK = WHITE_BLOCK:sub(9)
-- With alpha endpoints 255 and 0, BC3 stores the intermediate levels in descending order.
local ALPHA_INDEX = { [0] = 1, 7, 6, 5, 4, 3, 2, 0 }
local WEIGHT = { 1, 8, 64, 512, 4096, 32768, 262144, 2097152 }

local function uint32(value)
    return string.char(value % 256, math.floor(value / 256) % 256, math.floor(value / 65536) % 256, math.floor(value / 16777216))
end

local function textureSize(value)
    local size = 4
    while size < value do
        size = size * 2
    end
    return size
end

local function toCoverage(value)
    return math.min(7, math.floor(value * 7 + 0.5))
end

local function setCoverage(blocks, stride, x, y, coverage)
    if coverage > 0 then
        local index = math.floor(y / 4) * stride + math.floor(x / 4)
        local block = blocks[index]
        if block == nil then
            block = {}
            blocks[index] = block
        end
        local pixel = y % 4 * 4 + x % 4 + 1
        if coverage > (block[pixel] or 0) then
            block[pixel] = coverage
        end
    end
end

local function stamp(blocks, stride, width, height, x0, y0, x1, y1, radius)
    local dx, dy = x1 - x0, y1 - y0
    local den = dx * dx + dy * dy
    local reach = radius + 0.5
    local reach2 = reach * reach
    local minY = math.max(0, math.floor(math.min(y0, y1) - reach))
    local maxY = math.min(height - 1, math.ceil(math.max(y0, y1) + reach))
    local minX = math.max(0, math.floor(x0 - reach))
    local maxX = math.min(width - 1, math.ceil(x1 + reach))
    for x = minX, maxX do
        local from, to = minY, maxY
        if dx > 0 and math.abs(dy) > reach then
            local u0 = math.max(0, (x + 0.5 - reach - x0) / dx)
            local u1 = math.min(1, (x + 0.5 + reach - x0) / dx)
            local a, b = y0 + dy * u0, y0 + dy * u1
            from = math.max(from, math.floor(math.min(a, b) - reach))
            to = math.min(to, math.ceil(math.max(a, b) + reach))
        end
        for y = from, to do
            local vx, vy = x + 0.5 - x0, y + 0.5 - y0
            local t = den == 0 and 0 or math.max(0, math.min(1, (vx * dx + vy * dy) / den))
            local ax, ay = vx - t * dx, vy - t * dy
            local distance2 = ax * ax + ay * ay
            if distance2 < reach2 then
                setCoverage(blocks, stride, x, y, toCoverage(reach - math.sqrt(distance2)))
            end
        end
    end
end

local function stroke(blocks, stride, width, height, xs, ys, thickness, dash)
    local radius = thickness / 2
    local remaining, drawn = dash or math.huge, true
    for index = 2, #xs do
        local x, y = xs[index - 1], ys[index - 1]
        local dx, dy = xs[index] - x, ys[index] - y
        local length = math.sqrt(dx * dx + dy * dy)
        local start = 0
        while start < length do
            local chunk = math.min(length - start, remaining)
            local stop = chunk == length - start and length or start + chunk
            if drawn then
                local a, b = start / length, stop / length
                stamp(blocks, stride, width, height, x + dx * a, y + dy * a, x + dx * b, y + dy * b, radius)
            end
            start = stop
            remaining = remaining - chunk
            if remaining == 0 then
                drawn = not drawn
                remaining = dash * (drawn and 1 or 1.4)
            end
        end
    end
end

local function getBandColumns(width, xs, stock, tuned)
    local columns = {}
    local point = 1
    for x = math.max(0, math.floor(xs[1] + 0.5)), math.min(width - 1, math.floor(xs[#xs] - 0.5)) do
        local center = x + 0.5
        while xs[point + 1] <= center and point < #xs - 1 do
            point = point + 1
        end
        local share = (center - xs[point]) / (xs[point + 1] - xs[point])
        local a = stock[point] + (stock[point + 1] - stock[point]) * share
        local b = tuned[point] + (tuned[point + 1] - tuned[point]) * share
        local column = math.floor(x / 4)
        local range = columns[column]
        if range == nil then
            range = { lows = {}, highs = {}, minLow = math.huge, maxHigh = -math.huge,
                maxLow = -math.huge, minHigh = math.huge, count = 0 }
            columns[column] = range
        end
        local low, high = math.min(a, b), math.max(a, b)
        local index = x % 4 + 1
        range.lows[index], range.highs[index] = low, high
        range.minLow, range.maxHigh = math.min(range.minLow, low), math.max(range.maxHigh, high)
        range.maxLow, range.minHigh = math.max(range.maxLow, low), math.min(range.minHigh, high)
        range.count = range.count + 1
    end
    return columns
end

local function encodeBlock(block)
    if block == nil then
        return TRANSPARENT_BLOCK
    end
    local first, second = 0, 0
    for index = 1, 8 do
        first = first + ALPHA_INDEX[block[index] or 0] * WEIGHT[index]
        second = second + ALPHA_INDEX[block[index + 8] or 0] * WEIGHT[index]
    end
    return string.char(255, 0, first % 256, math.floor(first / 256) % 256, math.floor(first / 65536),
        second % 256, math.floor(second / 256) % 256, math.floor(second / 65536)) .. WHITE_COLOR_BLOCK
end

local function encodeBandBlock(range, y)
    if range == nil or y >= range.maxHigh or y + 4 <= range.minLow then
        return TRANSPARENT_BLOCK
    end
    if range.count == 4 and y >= range.maxLow and y + 4 <= range.minHigh then
        return WHITE_BLOCK
    end
    local pixels = {}
    for x, low in pairs(range.lows) do
        local high = range.highs[x]
        for row = 0, 3 do
            local top = y + row
            pixels[row * 4 + x] = toCoverage(math.max(0, math.min(high, top + 1) - math.max(low, top)))
        end
    end
    return encodeBlock(pixels)
end

local function writeChartTexture(path, width, height, xs, stockPower, tunedPower, stockTorque, tunedTorque, pixel)
    local textureWidth, layerRows = textureSize(width), math.ceil(height / 4)
    local textureHeight = textureSize(layerRows * 4 * 3)
    local stride = textureWidth / 4
    local fill = getBandColumns(width, xs, stockPower, tunedPower)
    local stock, tuned = {}, {}
    stroke(stock, stride, width, height, xs, stockPower, 2.4 * pixel)
    stroke(tuned, stride, width, height, xs, tunedPower, 3 * pixel)
    stroke(stock, stride, width, height, xs, stockTorque, 2 * pixel, 7 * pixel)
    stroke(tuned, stride, width, height, xs, tunedTorque, 2.2 * pixel, 7 * pixel)

    -- These native file bindings are used by BitmapUtil and omitted from the SDK annotations.
    ---@diagnostic disable-next-line: undefined-global
    local file, fileWrite = createFile(path, FileAccess.WRITE), fileWrite
    if file == 0 then
        return nil
    end
    -- DDS_HEADER plus a DXT5 pixel format, one level without mipmaps.
    local header = "DDS "
    for _, value in ipairs({
        124, 0x81007, textureHeight, textureWidth, textureWidth * textureHeight, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        32, 4, 0x35545844, 0, 0, 0, 0, 0,
        0x1000, 0, 0, 0, 0,
    }) do
        header = header .. uint32(value)
    end
    fileWrite(file, header)
    local encoded = {}
    for row = 0, layerRows - 1 do
        for column = 0, stride - 1 do
            encoded[column + 1] = encodeBandBlock(fill[column], row * 4)
        end
        fileWrite(file, table.concat(encoded))
    end
    for _, blocks in ipairs({stock, tuned}) do
        for row = 0, layerRows - 1 do
            for column = 0, stride - 1 do
                encoded[column + 1] = encodeBlock(blocks[row * stride + column])
            end
            fileWrite(file, table.concat(encoded))
        end
    end
    local empty = string.rep(TRANSPARENT_BLOCK, stride)
    for _ = layerRows * 3, textureHeight / 4 - 1 do
        fileWrite(file, empty)
    end
    delete(file)
    return textureWidth, textureHeight, layerRows * 4
end

---Builds the three coverage masks and owns their temporary DDS file until the chart is released.
function RMS_Chart.createImage(width, height, xs, stockPower, tunedPower, stockTorque, tunedTorque, pixel)
    ---@diagnostic disable-next-line: undefined-global
    local date, tick = getDate("%Y%m%d%H%M%S"), math.floor(getTimeSec() * 1000000)
    ---@diagnostic disable-next-line: undefined-global
    local path = string.format("%srmsRemapChart_%s_%d.dds", getUserProfileAppPath(), date, tick)
    local textureWidth, textureHeight, layerHeight = writeChartTexture(path, width, height, xs, stockPower, tunedPower, stockTorque, tunedTorque, pixel)
    if textureWidth == nil then
        Logging.error("RMS: Could not write the remap chart texture")
        return { overlay = 0 }
    end
    local overlay = createImageOverlay(path)
    if overlay == 0 then
        ---@diagnostic disable-next-line: undefined-global
        deleteFile(path)
        Logging.error("RMS: Could not load the remap chart texture")
        return { overlay = 0 }
    end
    local layers = {}
    for index = 1, 3 do
        local top = (index - 1) * layerHeight
        layers[index] = {1 - (top + height) / textureHeight, 1 - top / textureHeight}
    end
    return { overlay = overlay, path = path, right = width / textureWidth, layers = layers }
end

---Draws the shaded band and the stock and tuned traces from one cached texture.
function RMS_Chart.drawImage(image, x, y, width, height, colors)
    local overlay = image.overlay
    if overlay ~= 0 then
        for index, uv in ipairs(image.layers) do
            setOverlayUVs(overlay, 0, uv[1], 0, uv[2], image.right, uv[1], image.right, uv[2])
            setOverlayColor(overlay, unpack(colors[index]))
            renderOverlay(overlay, x, y, width, height)
        end
    end
end

---Releases the cached overlay before removing its backing file.
function RMS_Chart.deleteImage(image)
    if image ~= nil and image.overlay ~= 0 then
        delete(image.overlay)
        ---@diagnostic disable-next-line: undefined-global
        deleteFile(image.path)
    end
end
