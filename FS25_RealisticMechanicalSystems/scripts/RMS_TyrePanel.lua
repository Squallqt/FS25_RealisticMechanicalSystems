-- Copyright © 2026 Squallqt. All rights reserved.

---Drawings of the tyres and tracks: a lug in section, a pressure gauge, the machine from above, a card for each wheel
RMS_TyrePanel = {}

local IMAGES = {
    TRACTOR = "tractor", HARVESTER = "harvester", TRAILER = "trailer", BLOCK = "block", INDUSTRIAL = "block", ROAD = "road",
    RUBBER_TRACK = "rubberTrack", STEEL_TRACK = "steelTrack"
}
local BODIES = {
    TRACTOR = "tractor", HARVESTER = "harvester", FORAGE_HARVESTER = "harvester", ROOT_HARVESTER = "harvester",
    SPECIALTY_HARVESTER = "harvester", SUGARCANE_HARVESTER = "harvester", TELEHANDLER = "telehandler", WHEEL_LOADER = "telehandler",
    LOADER_COMPACT = "telehandler", ROAD_HEAVY = "truck", ROAD_LIGHT = "truck"
}
local HULLS = { tractor = 0.65, harvester = 0.71, selfPropelled = 0.54, trailer = 0.78, articulated = 0.51, telehandler = 0.62, truck = 0.7,
    implement = 0.8 } -- share of the width of the image
local LOOK_LIMITS = { 0.25, 0.65, 0.97 } -- tread gone
local LUG_PLACE, LUG_WIDTH, LUG_BASE = 0.27, 0.46, 0.1 -- shares of the drawing
local LOWEST_CARD, HIGHEST_CARD = 0.28, 0.76 -- screen, between the map and the list of the keys
local CARD = { 0.0055, 0.006, 0.0048, 1 }
local DASH, STEEL = { 0.17, 0.19, 0.15, 1 }, { 0.075, 0.083, 0.066, 1 }
RMS_TyrePanel.MAX_CARDS = 3
local FULL_CARD, TIGHT_CARD = 100, 66 -- px, height a card writes every line from, and the one under which its lines stand beside its figures
local FULL_FORM = { name = { 22, 15 }, figure = { 58, 34 }, state = { 79, 15 }, detail = { 96, 13 }, lug = { 26, 28 } } -- px
local LOW_FORM = { name = { 18, 14 }, figure = { 46, 26 }, state = { 63, 14 }, lug = { 23, 7 } } -- px
local CARD_WIDTH, AIR_CARD_WIDTH = 352, 440 -- px
local LUG_END, AIR_START, GAUGE_RADIUS, TIGHT_LUG = 222, 243, 43, 62 -- px, places from the outer side of a card
local GAUGE_ROOM = 1.04 -- image over the dial it holds
local GAUGE_TURN, ZONE_STEP, ZONE_SPILL = math.rad(135), math.rad(3), 0.03 -- half its scale, piece of its green zone and what it adds to each end
local SMALL_GAUGE, LARGE_GAUGE = 4, 10 -- bar
local CARD_LAYOUTS = {
    [2] = { step = 144, height = 136, name = 8, tyre = 32, sides = 54, sidesHeight = 74,
        lug = 74, text = 86, side = { 12, 13 }, lines = { 38, 66 }, figure = 22, unit = 12, after = 14 },
    [3] = { step = 96, height = 88, name = 3, tyre = 22, sides = 41, sidesHeight = 42,
        lug = 44, text = 54, side = { 10, 11 }, lines = { 25, 40 }, figure = 15, unit = 10, after = 11 }
} -- px
local LOOKED_AT = { width = 340, lowWidth = 290, name = 22, step = 15, band = 44, bandHeight = 44, lug = 49, gauge = 26, figure = 25, unit = 13,
    sentence = 12.5 } -- px
local STILL = 2 -- px, move of a wheel on the screen its card does not follow
local OFF_HALVES = 0.1 -- px the card stands off a whole pixel, for none of its parts to fall halfway between two
local LABEL, DIM = { 0.58, 0.6, 0.53, 1 }, { 0.32, 0.34, 0.3, 1 }
local WHITE = { 1, 1, 1, 1 }

local overlays
local cardX, cardY = 0, 0

---Creates the images, once their atlases are loaded
function RMS_TyrePanel.createOverlays()
    overlays = {
        tyre = g_overlayManager:createOverlay("rms_Tyres.tractor0", 0, 0, 0, 0),
        gauge = g_overlayManager:createOverlay("rms_Gauge.face4", 0, 0, 0, 0),
        body = g_overlayManager:createOverlay("rms_Machines.tractor", 0, 0, 0, 0)
    }
end

---Deletes the images
function RMS_TyrePanel.deleteOverlays()
    if overlays ~= nil then
        overlays.tyre:delete()
        overlays.gauge:delete()
        overlays.body:delete()
        overlays = nil
    end
end

---Draws an image, or the bottom of it
-- @param table overlay overlay of its atlas
-- @param string sliceId slice of the atlas
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float width width (screen)
-- @param float height height of the part drawn (screen)
-- @param table color rgba color
-- @param float? share share of the image drawn from its bottom, all of it when nil
local function drawImage(overlay, sliceId, x, y, width, height, color, share)
    overlay:setSliceId(sliceId)
    if share ~= nil and share < 1 then
        local uvs = { unpack(overlay.uvs) }
        uvs[4], uvs[8] = uvs[2] + (uvs[4] - uvs[2]) * share, uvs[6] + (uvs[8] - uvs[6]) * share
        setOverlayUVs(overlay.overlayId, unpack(uvs))
    end
    overlay:setPosition(x, y)
    overlay:setDimension(width, height)
    overlay:setColor(color[1], color[2], color[3], color[4] or 1)
    overlay:render()
end

---Draws a rectangle
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float width width (screen)
-- @param float height height (screen)
-- @param table color rgba color
local function drawRect(x, y, width, height, color)
    drawFilledRect(x, y, width, height, color[1], color[2], color[3], color[4] or 1)
end

---Draws the outline of a rectangle
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float width width (screen)
-- @param float height height (screen)
-- @param float px thickness (reference pixels)
-- @param table color rgba color
-- @param function? paint draws a rectangle, on the screen when nil
local function drawFrame(x, y, width, height, px, color, paint)
    paint = paint or drawRect
    local thickX, thickY = px * g_pixelSizeScaledX, px * g_pixelSizeScaledY
    paint(x, y, width, thickY, color)
    paint(x, y + height - thickY, width, thickY, color)
    paint(x, y, thickX, height, color)
    paint(x + width - thickX, y, thickX, height, color)
end

local SCREEN = {
    rect = drawRect,
    body = function(slice, x, y, width, height)
        drawImage(overlays.body, slice, x, y, width, height, WHITE)
    end,
    tyre = function(slice, x, y, width, height)
        drawImage(overlays.tyre, slice, x, y, width, height, WHITE)
    end
}

---Draws a text shrunk to its room
-- @param float x left, or right of a text aligned right (screen)
-- @param float y baseline (screen)
-- @param float px text size (reference pixels)
-- @param string text text
-- @param table color rgba color
-- @param boolean isBold true for bold
-- @param boolean? isRight true for a text aligned right
-- @param float? room width to fit in (screen)
-- @return float width width of the text (screen)
function RMS_TyrePanel.drawText(x, y, px, text, color, isBold, isRight, room)
    setTextBold(isBold)
    setTextAlignment(isRight and RenderText.ALIGN_RIGHT or RenderText.ALIGN_LEFT)
    setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_BASELINE)
    setTextColor(color[1], color[2], color[3], color[4] or 1)
    local size = px * g_pixelSizeScaledY
    if room ~= nil then
        size = RMS_FluidHandTool.fitTextSize(text, size, room)
    end
    renderText(x, y, size, text)
    return getTextWidth(size, text)
end

---Puts the text settings back
function RMS_TyrePanel.resetText()
    setTextBold(false)
    setTextAlignment(RenderText.ALIGN_LEFT)
    setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_BASELINE)
    setTextColor(1, 1, 1, 1)
end

---Returns how much a tyre or track calls for a workshop
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @param boolean isAir true for its air, false for its tread
-- @return integer level 0 in order, 1 to watch, 2 to settle now
local function getLevel(reading, isAir)
    if isAir then
        return reading.air ~= nil and reading.air.level or 0
    end
    return reading.isDue and 2 or reading.status ~= RMS_TyreWorkshop.STATUS.GOOD and 1 or 0
end

---Returns the colour of a level
-- @param integer level level of getLevel
-- @return table color rgba color
local function getLevelColor(level)
    return level == 2 and RMS_Breakdowns.COLORS.CRITICAL or level == 1 and RMS_Breakdowns.COLORS.WARNING or RMS_Utils.COLOR.HIGHLIGHT
end

---Returns the colour of a figure of a tyre or track
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @param boolean isAir true for its pressure, false for its lug
-- @return table color rgba color, the one of a plain text while it is in order
local function getFigureColor(reading, isAir)
    local level = getLevel(reading, isAir)
    return level == 0 and RMS_Utils.COLOR.TEXT or getLevelColor(level)
end

---Returns the colour of the state of a tyre or track, the worst of its tread and of its air
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @return table color rgba color
function RMS_TyrePanel.getColor(reading)
    return getLevelColor(math.max(getLevel(reading, false), getLevel(reading, true)))
end

---Draws a lug in section: its new height dashed, what is left, the height it is replaced at
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float width width (screen)
-- @param float height height (screen)
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @param float? newLeft share of the new height of the lug to come, shown over the worn one
function RMS_TyrePanel.drawLug(x, y, width, height, reading, newLeft)
    local green, color = RMS_Utils.COLOR.HIGHLIGHT, getLevelColor(getLevel(reading, false))
    local lugX, lugWidth = x + width * LUG_PLACE, width * LUG_WIDTH
    local base, lugHeight = y + height * LUG_BASE, height * (1 - LUG_BASE)
    drawRect(x, y, width, height * LUG_BASE, STEEL)
    if newLeft ~= nil then
        drawImage(overlays.tyre, "rms_Tyres.lug", lugX, base, lugWidth, lugHeight * newLeft, { green[1], green[2], green[3], 0.28 }, newLeft)
    end
    drawImage(overlays.tyre, "rms_Tyres.lugOutline", lugX, base, lugWidth, lugHeight, newLeft == 1 and green or DASH)
    local left = math.clamp(reading.left, 0.012, 1)
    drawImage(overlays.tyre, "rms_Tyres.lug", lugX, base, lugWidth, lugHeight * left, color, left)

    local line = base + lugHeight * reading.wornShare
    drawRect(x, line, width, 2 * g_pixelSizeScaledY, WHITE)
    RMS_TyrePanel.drawText(x + width, line + 5 * g_pixelSizeScaledY, 11, reading.wornHeight, WHITE, true, true)
end

---Draws the gauge of the air of a tyre: its needle, and the zone from its lowest pressure of fields to the one of roads
-- @param float x centre (screen)
-- @param float y centre (screen)
-- @param float radius radius (reference pixels)
-- @param table reading reading of RMS_TyreWorkshop.readPart
local function drawGauge(x, y, radius, reading)
    local air = reading.air
    local width, height = 2 * GAUGE_ROOM * radius * g_pixelSizeScaledX, 2 * GAUGE_ROOM * radius * g_pixelSizeScaledY
    local top = math.max(air.road, air.pressure) > SMALL_GAUGE and LARGE_GAUGE or SMALL_GAUGE

    ---Returns where a pressure stands on the dial
    -- @param float pressure pressure (bar)
    -- @return float angle angle from its top, clockwise (rad)
    local function getAngle(pressure)
        return GAUGE_TURN * (2 * math.clamp(pressure / top, 0, 1) - 1)
    end

    ---Draws an image of the gauge turned about its centre
    -- @param string slice slice of the atlas
    -- @param float angle angle, clockwise (rad)
    -- @param table color rgba color
    local function drawTurned(slice, angle, color)
        overlays.gauge:setRotation(-angle, width / 2, height / 2)
        drawImage(overlays.gauge, "rms_Gauge." .. slice, x - width / 2, y - height / 2, width, height, color)
    end

    drawTurned("face" .. top, 0, WHITE)
    local first, last = getAngle(air.low) - ZONE_SPILL + ZONE_STEP / 2, getAngle(air.road) + ZONE_SPILL - ZONE_STEP / 2
    local count = math.max(math.ceil((last - first) / ZONE_STEP), 1)
    for piece = 0, count do
        drawTurned("zone", first + (last - first) * piece / count, RMS_Utils.COLOR.HIGHLIGHT)
    end
    drawTurned("needle", getAngle(air.pressure), getFigureColor(reading, true))
end

---Returns the drawing of a vehicle from above
-- @param table vehicle vehicle
-- @return string body key of HULLS, slice of the atlas
local function getBody(vehicle)
    local body
    if vehicle.spec_RealisticMechanicalSystems == nil then
        body = (vehicle.spec_trailer ~= nil or vehicle.spec_dischargeable ~= nil or vehicle.spec_baleLoader ~= nil) and "trailer" or "implement"
    elseif vehicle.spec_articulatedAxis ~= nil and vehicle.spec_articulatedAxis.componentJoint ~= nil then
        body = "articulated"
    else
        body = BODIES[RMS_Fluids.getProfileName(vehicle)] or "selfPropelled"
    end
    return body
end

---Returns the wheels of a vehicle seen from above, each twin tyre by itself
-- @param table vehicle vehicle
-- @return table wheels part, place along and across (m, front and left positive), length and width (m), image and colour of its state
local function getWheels(vehicle)
    local wheels = {}
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        local first = #wheels + 1
        if part.isTrack then
            local front, rear, width = -math.huge, math.huge, 0
            for _, entry in ipairs(part.wheels) do
                local physics = entry.wheel.physics
                local _, _, z = localToLocal(entry.wheel.driveNode, vehicle.rootNode, 0, 0, 0)
                front, rear = math.max(front, z + physics.radiusOriginal), math.min(rear, z - physics.radiusOriginal)
                width = math.max(width, physics.width)
            end
            table.insert(wheels, { part = part, z = (front + rear) / 2, x = part.side, length = front - rear, width = width })
        elseif not part.isCovered then
            for _, tyre in ipairs(part.tyres) do
                if not tyre.isCopy then
                    local x, _, z = localToLocal(tyre.visualPart.node, vehicle.rootNode, 0, 0, 0)
                    table.insert(wheels, { part = part, z = z, x = x, length = tyre.visualWheel.radius * 2, width = tyre.visualWheel.width })
                end
            end
        end
        if first <= #wheels then
            local lost, color = RMS_TyreWear.getTreadLost(part), RMS_TyrePanel.getColor(RMS_TyreWorkshop.readPart(vehicle, part))
            local look = lost < LOOK_LIMITS[1] and 0 or lost < LOOK_LIMITS[2] and 1 or lost < LOOK_LIMITS[3] and 2 or 3
            for index = first, #wheels do
                wheels[index].image, wheels[index].color = "rms_Tyres." .. IMAGES[part.kind] .. look, color
            end
        end
    end
    return wheels
end

---Reads a vehicle as it shows from above, once for a screen that draws it
-- @param table vehicle vehicle
-- @return table view wheels, beams between them by axle, ends, half width and image of the body (m, front and left positive)
function RMS_TyrePanel.readView(vehicle)
    local wheels, axles = getWheels(vehicle), {}
    local front, rear, reach, inner, bodyReach = -math.huge, math.huge, 0, math.huge, 0
    -- support wheels stand anywhere under a tool: its body is as wide as its own wheels, once it has some
    local hasOwnWheels = not vehicle.spec_rmsTyreWear.parts[1].isSupport
    for _, wheel in ipairs(wheels) do
        front, rear = math.max(front, wheel.z + wheel.length / 2), math.min(rear, wheel.z - wheel.length / 2)
        reach = math.max(reach, math.abs(wheel.x) + wheel.width / 2)
        if not wheel.part.isSupport or not hasOwnWheels then
            inner = math.min(inner, math.max(math.abs(wheel.x) - wheel.width / 2, 0))
            bodyReach = math.max(bodyReach, math.abs(wheel.x) + wheel.width / 2)
        end
        if not wheel.part.isSupport then
            local axle = axles[wheel.part.axle] or { z = wheel.z, left = 0, right = 0 }
            axle.left, axle.right = math.max(axle.left, wheel.x), math.min(axle.right, wheel.x)
            axles[wheel.part.axle] = axle
        end
    end
    local size, body = vehicle.size, getBody(vehicle)
    local bodyFront, bodyRear = size.lengthOffset + size.length / 2, size.lengthOffset - size.length / 2
    return { wheels = wheels, axles = axles, front = math.max(front, bodyFront), rear = math.min(rear, bodyRear), reach = reach,
        bodyFront = bodyFront, bodyRear = bodyRear, halfBody = math.max(inner * 0.94, bodyReach * 0.42) / HULLS[body], body = "rms_Machines." .. body }
end

---Draws a vehicle from above at a scale, front up, its wheels where they stand and as worn as they are
-- @param float centre x of its middle (screen)
-- @param float top y of its front (screen)
-- @param float scaleX width of a metre (screen)
-- @param float scaleY height of a metre (screen)
-- @param table view view of readView
-- @param function? getFrameColor colour of the frame of a part, the one of its state when nil
-- @param table? painter draws a rectangle, a body and a tyre, on the screen when nil
-- @return table anchors outer side of the outer wheels by axle and side, x and y (screen)
function RMS_TyrePanel.drawView(centre, top, scaleX, scaleY, view, getFrameColor, painter)
    painter = painter or SCREEN
    ---Returns where a point of the vehicle stands on the screen
    -- @param float across place across the vehicle (m), left positive
    -- @param float along place along the vehicle (m), front positive
    -- @return float x x (screen)
    -- @return float y y (screen)
    local function place(across, along)
        return centre - across * scaleX, top - (view.front - along) * scaleY
    end

    for _, axle in pairs(view.axles) do
        local left, middle = place(axle.left, axle.z)
        local right = place(axle.right, axle.z)
        painter.rect(left, middle - 4 * g_pixelSizeScaledY, right - left, 8 * g_pixelSizeScaledY, STEEL)
    end
    local bodyX, bodyY = place(view.halfBody, view.bodyRear)
    painter.body(view.body, bodyX, bodyY, view.halfBody * 2 * scaleX, (view.bodyFront - view.bodyRear) * scaleY)

    local anchors = {}
    for _, wheel in ipairs(view.wheels) do
        local part = wheel.part
        local wheelX, wheelY = place(wheel.x + wheel.width / 2, wheel.z - wheel.length / 2)
        local wheelWidth, wheelHeight = wheel.width * scaleX, wheel.length * scaleY
        painter.rect(wheelX, wheelY, wheelWidth, wheelHeight, CARD)
        painter.tyre(wheel.image, wheelX, wheelY, wheelWidth, wheelHeight)
        local color = getFrameColor ~= nil and getFrameColor(part) or wheel.color
        drawFrame(wheelX - 2 * g_pixelSizeScaledX, wheelY - 2 * g_pixelSizeScaledY, wheelWidth + 4 * g_pixelSizeScaledX,
            wheelHeight + 4 * g_pixelSizeScaledY, 2, color, painter.rect)

        local wheelMiddle = wheelY + wheelHeight / 2
        local sides = anchors[part.axle] or { left = { x = math.huge }, right = { x = -math.huge } }
        if wheelX < sides.left.x then
            sides.left = { x = wheelX, y = wheelMiddle }
        end
        if wheelX + wheelWidth > sides.right.x then
            sides.right = { x = wheelX + wheelWidth, y = wheelMiddle }
        end
        anchors[part.axle] = sides
    end
    return anchors
end

---Draws a vehicle from above, as large as its room allows
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float width width (screen)
-- @param float height height (screen)
-- @param table view view of readView
-- @param function? getFrameColor colour of the frame of a part, the one of its state when nil
-- @return table anchors outer side of the outer wheels by axle and side, x and y (screen)
local function drawVehicle(x, y, width, height, view, getFrameColor)
    local length, aspect = view.front - view.rear, g_screenAspectRatio
    local scaleY = math.min(height / length, width * aspect / (view.reach * 2))
    return RMS_TyrePanel.drawView(x + width / 2, y + (height + length * scaleY) / 2, scaleY / aspect, scaleY, view, getFrameColor)
end

---Writes a figure and its unit
-- @param float x left, or right of a figure aligned right (screen)
-- @param float y baseline (screen)
-- @param float size text size of the figure (reference pixels)
-- @param string figure figure
-- @param string unit unit
-- @param table color rgba color of the figure
-- @param boolean? isRight true for a figure aligned right
-- @param float? unitSize text size of the unit (reference pixels), half the one of the figure when nil
-- @return float width width of both (screen)
local function writeValue(x, y, size, figure, unit, color, isRight, unitSize)
    local gap = size * 0.17 * g_pixelSizeScaledX
    unitSize = unitSize or size * 0.5
    if isRight then
        local unitWidth = RMS_TyrePanel.drawText(x, y, unitSize, unit, WHITE, true, true) + gap
        return unitWidth + RMS_TyrePanel.drawText(x - unitWidth, y, size, figure, color, true, true)
    end
    local figureWidth = RMS_TyrePanel.drawText(x, y, size, figure, color, true) + gap
    return figureWidth + RMS_TyrePanel.drawText(x + figureWidth, y, unitSize, unit, WHITE, true)
end

---Writes a card too low for lines one under the other: its name over its state, each figure beside its drawing
-- @param table card place of the card: its outer edge, bottom, width and height (screen), and the way it is written, 1 from its left, -1 from its right
-- @param table reading reading of RMS_TyreWorkshop.readPart
local function writeTightCard(card, reading)
    local px, py, air, isRight = g_pixelSizeScaledX, g_pixelSizeScaledY, reading.air, card.way < 0
    local rows, middle = card.height / py, card.y + card.height / 2
    local textSize, size = math.clamp(rows * 0.27, 11, 14), math.clamp(rows * 0.5, 16, 26)
    local line, lugWidth, lugEnd = middle - size * 0.36 * py, rows * 1.15, card.width / px - 12

    ---Returns a place in the card
    -- @param float place distance from its outer edge (reference pixels)
    -- @return float x x (screen)
    local function getX(place)
        return card.edge + card.way * place * px
    end

    if air ~= nil then
        local radius = rows / 2 - 4
        drawGauge(getX(lugEnd - radius), middle, radius, reading)
        local airEnd = lugEnd - 2 * radius - 8
        local airWidth = writeValue(getX(airEnd), line, size, air.text, air.unit, getFigureColor(reading, true), not isRight)
        lugWidth, lugEnd = math.min(lugWidth, TIGHT_LUG), airEnd - airWidth / px - 14
    end
    RMS_TyrePanel.drawLug(math.min(getX(lugEnd), getX(lugEnd - lugWidth)), card.y + 5 * py, lugWidth * px, card.height - 10 * py, reading)
    local figureEnd = lugEnd - lugWidth - 14
    local figureWidth = writeValue(getX(figureEnd), line, size, reading.leftHeight, reading.unit, getFigureColor(reading, false), not isRight)
    local isAirWorse = getLevel(reading, true) > getLevel(reading, false)
    local room = (figureEnd - 28) * px - figureWidth
    RMS_TyrePanel.drawText(getX(18), middle + textSize * 0.35 * py, textSize, reading.name, LABEL, true, isRight, room)
    RMS_TyrePanel.drawText(getX(18), middle - textSize * 0.9 * py, textSize, isAirWorse and air.name or reading.statusText,
        RMS_TyrePanel.getColor(reading), true, isRight, room)
end

---Draws the card of a tyre or track: its lug, then its pressure
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float width width (screen)
-- @param float height height (screen)
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @param boolean isRight true for a card written from its right
local function drawCard(x, y, width, height, reading, isRight)
    local px, py, air = g_pixelSizeScaledX, g_pixelSizeScaledY, reading.air
    local card = { edge = isRight and x + width or x, y = y, width = width, height = height, way = isRight and -1 or 1 }
    drawRect(x, y, width, height, CARD)
    if math.max(getLevel(reading, false), getLevel(reading, true)) > 0 then
        drawFrame(x, y, width, height, 2, RMS_TyrePanel.getColor(reading))
    end
    local rows, top = height / py, y + height
    if rows < TIGHT_CARD then
        writeTightCard(card, reading)
        return
    end
    local form = rows < FULL_CARD and LOW_FORM or FULL_FORM
    local lugWidth, lugEnd = air ~= nil and 82 or math.min(128, rows * 1.15), air ~= nil and LUG_END or width / px - 12

    ---Returns a place in the card
    -- @param float place distance from its outer edge (reference pixels)
    -- @return float x x (screen)
    local function getX(place)
        return card.edge + card.way * place * px
    end

    ---Writes a line of the card
    -- @param float place distance from its outer edge (reference pixels)
    -- @param table? row line and size of the text, nil for a card too low for it
    -- @param string text text
    -- @param table color rgba color
    -- @param boolean isBold true for bold
    -- @param float room width to fit in (reference pixels)
    local function writeLine(place, row, text, color, isBold, room)
        if row ~= nil then
            RMS_TyrePanel.drawText(getX(place), top - row[1] * py, row[2], text, color, isBold, isRight, room * px)
        end
    end

    local room, wideRoom = lugEnd - lugWidth - 28, air ~= nil and LUG_END - 18 or lugEnd - lugWidth - 28
    writeLine(18, form.name, reading.name, LABEL, true, wideRoom)
    writeValue(getX(18), top - form.figure[1] * py, form.figure[2], reading.leftHeight, reading.unit, getFigureColor(reading, false), isRight)
    writeLine(18, form.state, reading.statusText, getLevelColor(getLevel(reading, false)), true, room)
    writeLine(18, form.detail, reading.detail, DIM, false, wideRoom)
    local lugTop, lugBottom = unpack(air ~= nil and form.lug or { 10, 8 })
    RMS_TyrePanel.drawLug(math.min(getX(lugEnd), getX(lugEnd - lugWidth)), y + lugBottom * py, lugWidth * px,
        height - (lugTop + lugBottom) * py, reading)
    if air == nil then
        return
    end

    local radius = math.min(GAUGE_RADIUS, rows / 2 - 5)
    local airRoom = width / px - 12 - 2 * radius - 7 - AIR_START
    drawRect(math.min(getX(LUG_END + 7), getX(LUG_END + 8)), y + 14 * py, px, height - 28 * py, STEEL)
    writeValue(getX(AIR_START), top - form.figure[1] * py, form.figure[2], air.text, air.unit, getFigureColor(reading, true), isRight)
    writeLine(AIR_START, form.state, air.name, getLevelColor(air.level), true, airRoom)
    writeLine(AIR_START, form.detail, air.roadText, DIM, false, airRoom)
    drawGauge(getX(width / px - 12 - radius), y + height / 2, radius, reading)
end

---Draws the tyres and tracks of a vehicle: the vehicle from above, a card on each side of every axle
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float width width (screen)
-- @param float height height (screen)
-- @param table view view of readView
-- @param table axles readings of RMS_TyreWorkshop.readAxles
function RMS_TyrePanel.drawAxles(x, y, width, height, view, axles)
    local px, py = g_pixelSizeScaledX, g_pixelSizeScaledY
    local hasAir = false
    for _, wheel in ipairs(view.wheels) do
        hasAir = hasAir or wheel.part.hasAir == true
    end
    local gap, cardWidth = (#axles > 3 and 6 or 10) * py, (hasAir and AIR_CARD_WIDTH or CARD_WIDTH) * px
    local cardHeight = math.min((height - gap * (#axles - 1)) / #axles, (hasAir and 112 or 118) * py)
    local top = y + (height + cardHeight * #axles + gap * (#axles - 1)) / 2
    local lineRoom, bendStart, bendRoom = (hasAir and 26 or 46) * px, (hasAir and 5 or 8) * px, (hasAir and 14 or 34) * px
    local middleX, middleWidth = x + cardWidth + lineRoom, width - 2 * (cardWidth + lineRoom)
    local anchors = drawVehicle(middleX, y, middleWidth, height, view)
    for index, axle in ipairs(axles) do
        local cardY = top - cardHeight - (index - 1) * (cardHeight + gap)
        for _, side in ipairs({ "left", "right" }) do
            local reading, isRight = axle[side] or side == "left" and axle.middle or nil, side == "right"
            if reading ~= nil then
                local cardX, color = isRight and x + width - cardWidth or x, RMS_TyrePanel.getColor(reading)
                drawCard(cardX, cardY, cardWidth, cardHeight, reading, isRight)
                -- a line to the wheel, at the height of the card then at the one of the wheel
                local from, cardMiddle = isRight and cardX or cardX + cardWidth, cardY + cardHeight / 2
                local to, wheelY = anchors[index][side].x, anchors[index][side].y
                -- the line of the axle the nearest to its end bends last, so that none crosses another
                local rank = wheelY > cardMiddle and index or #axles + 1 - index
                local bend = from + (isRight and -1 or 1) * (bendStart + bendRoom * rank / (#axles + 1))
                drawRect(math.min(from, bend), cardMiddle, math.abs(bend - from), 2 * py, color)
                drawRect(bend, math.min(cardMiddle, wheelY), 2 * px, math.abs(cardMiddle - wheelY) + 2 * py, color)
                drawRect(math.min(bend, to), wheelY, math.abs(to - bend), 2 * py, color)
            end
        end
    end
    RMS_TyrePanel.resetText()
end

---Draws the corners of a frame around a wheel
-- @param float left left (screen)
-- @param float right right (screen)
-- @param float bottom bottom (screen)
-- @param float top top (screen)
local function drawCorners(left, right, bottom, top)
    local px, py = g_pixelSizeScaledX, g_pixelSizeScaledY
    local lengthX, lengthY = math.min(18 * px, (right - left) / 3), math.min(18 * py, (top - bottom) / 3)
    for _, x in ipairs({ left, right }) do
        for _, y in ipairs({ bottom, top }) do
            drawRect(x == left and x or x - lengthX, y == bottom and y or y - 2 * py, lengthX, 2 * py, WHITE)
            drawRect(x == left and x or x - 2 * px, y == bottom and y or y - lengthY, 2 * px, lengthY, WHITE)
        end
    end
end

---Returns the sentences of the card of a wheel looked at, two of them on a line that holds both, never hiding the one that sends to a workshop
-- nor what wore a tyre to keep
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @param float room width of a line (screen)
-- @return table lines text and rgba color of each, and the text at its right end, nil without any
local function getSentences(reading, room)
    local air, lines = reading.air, {}

    ---Adds a sentence and the one that goes with it
    -- @param string text sentence, empty for none
    -- @param table color rgba color
    -- @param string? other sentence that goes with it
    local function add(text, color, other)
        local size = LOOKED_AT.sentence * g_pixelSizeScaledY
        if text == "" then
            table.insert(lines, { text = other, color = LABEL })
        elseif other ~= nil and getTextWidth(size, text .. "    " .. other) > room then
            table.insert(lines, { text = text, color = color })
            table.insert(lines, { text = other, color = LABEL })
        else
            table.insert(lines, { text = text, color = color, right = other })
        end
    end

    setTextBold(false)
    -- a tool at work speaks first, then the tread once it calls for more than the air does
    local isAirFirst = air ~= nil and getLevel(reading, true) >= getLevel(reading, false)
    local effect, detail = isAirFirst and air.effect or reading.effect, reading.workDetail or isAirFirst and air.detail or reading.detail
    if reading.workState ~= nil then
        add(reading.workState, RMS_Utils.COLOR.HIGHLIGHT, reading.workDetail)
        add(effect, RMS_Utils.COLOR.TEXT)
    else
        add(effect, RMS_Utils.COLOR.TEXT, detail)
        if air ~= nil and air.advice ~= nil and air.advice ~= effect then
            add(air.advice, RMS_Utils.COLOR.TEXT)
        end
    end
    if detail ~= reading.detail and not reading.isDue and not (air ~= nil and air.isLost) then
        add(reading.detail, LABEL)
    end
    return lines
end

---Places the card of a wheel looked at on whole pixels, still while its wheel hardly moves: its parts would else be rounded each their own way
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @return float x left (screen)
-- @return float y bottom (screen)
local function placeLookedAt(x, y)
    if math.abs(x - cardX) > STILL * g_pixelSizeScaledX or math.abs(y - cardY) > STILL * g_pixelSizeScaledY then
        cardX = (MathUtil.round(x / g_pixelSizeX) + OFF_HALVES) * g_pixelSizeX
        cardY = (MathUtil.round(y / g_pixelSizeY) + OFF_HALVES) * g_pixelSizeY
    end
    return cardX, cardY
end

---Draws the frame of a wheel looked at and the line to its card
-- @param float width width of the card (screen)
-- @param float height height of the card (screen)
-- @param float? left left of the wheel (screen), nil when it does not stand whole before the camera
-- @param float? right right of the wheel (screen)
-- @param float? bottom bottom of the wheel (screen)
-- @param float? top top of the wheel (screen)
-- @return float x left of the card (screen)
-- @return float y bottom of the card (screen)
local function drawFrameLookedAt(width, height, left, right, bottom, top)
    local px, py = g_pixelSizeScaledX, g_pixelSizeScaledY
    if left == nil then
        return placeLookedAt(0.5 + 120 * px, 0.5 - height / 2)
    end
    drawCorners(left, right, bottom, top)
    local gap, wheelMiddle = 26 * px, (bottom + top) / 2
    local isLeft = left - gap - width > 20 * px
    local x, y = placeLookedAt(isLeft and left - gap - width or math.min(right + gap, 1 - width - 20 * px),
        math.clamp(wheelMiddle - height / 2, LOWEST_CARD, HIGHEST_CARD - height))
    local middle = math.clamp(wheelMiddle, y, y + height)
    if isLeft then
        drawRect(x + width, middle, gap, 2 * py, WHITE)
    elseif right + gap < 1 - width - 20 * px then
        drawRect(right, middle, gap, 2 * py, WHITE)
    end
    return x, y
end

---Draws the tyre or track a player on foot looks at: its frame, and its card beside it
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @param float? left left of the wheel (screen), nil when it does not stand whole before the camera
-- @param float? right right of the wheel (screen)
-- @param float? bottom bottom of the wheel (screen)
-- @param float? top top of the wheel (screen)
function RMS_TyrePanel.drawLookedAt(reading, left, right, bottom, top)
    local px, py, air, form = g_pixelSizeScaledX, g_pixelSizeScaledY, reading.air, LOOKED_AT
    local width = (air ~= nil and form.width or form.lowWidth) * px
    local room = width - 30 * px
    local sentences = getSentences(reading, room)
    local band = reading.label ~= "" and form.band or form.band - form.step
    local bandEnd = band + form.bandHeight + (air ~= nil and form.step + 1 or 0)
    local height = (bandEnd + #sentences * form.step + 11) * py
    local x, y = drawFrameLookedAt(width, height, left, right, bottom, top)

    local background, color, cardTop = HUD.COLOR.BACKGROUND_DARK, RMS_TyrePanel.getColor(reading), y + height
    drawFilledRectRound(x, y, width, height, 0.25, background[1], background[2], background[3], 0.92)
    -- the same shape again, cut to its left edge: the bar follows the corners of the card
    drawFilledRectRound(x, y, width, height, 0.25, color[1], color[2], color[3], color[4], x, y, x + 4 * px, y + height)

    local textX = x + 16 * px

    ---Writes a line of the card
    -- @param float lineX left, or right of a text aligned right (screen)
    -- @param float line baseline, from the top of the card (reference pixels)
    -- @param float size text size (reference pixels)
    -- @param string text text
    -- @param table textColor rgba color
    -- @param boolean isBold true for bold
    -- @param boolean isRight true for a text aligned right
    -- @param float textRoom width to fit in (screen)
    local function write(lineX, line, size, text, textColor, isBold, isRight, textRoom)
        RMS_TyrePanel.drawText(lineX, cardTop - line * py, size, text, textColor, isBold, isRight, textRoom)
    end

    write(textX, form.name, 15, reading.name, RMS_Utils.COLOR.TEXT, true, false, room)
    if reading.label ~= "" then
        write(textX, form.name + form.step, 12, reading.label, LABEL, false, false, room)
    end

    local figureLine, stateLine, bandY = band + 23, band + 39, cardTop - (band + form.bandHeight) * py
    local lugRoom = air ~= nil and room / 2 or room
    writeValue(textX, cardTop - figureLine * py, form.figure, reading.leftHeight, reading.unit, getFigureColor(reading, false), false, form.unit)
    write(textX, stateLine, form.sentence, reading.statusText, getLevelColor(getLevel(reading, false)), true, false, lugRoom - (form.lug + 18) * px)
    RMS_TyrePanel.drawLug(textX + lugRoom - (form.lug + 12) * px, bandY, form.lug * px, form.bandHeight * py, reading)
    if air ~= nil then
        local airX, radius = textX + lugRoom + 6 * px, form.gauge
        drawRect(textX + lugRoom - 2 * px, bandY + 2 * py, px, (form.bandHeight - 4) * py, STEEL)
        writeValue(airX, cardTop - figureLine * py, form.figure, air.text, air.unit, getFigureColor(reading, true), false, form.unit)
        write(airX, stateLine, form.sentence, air.name, getLevelColor(air.level), true, false, lugRoom - (2 * radius + 9) * px)
        drawGauge(textX + room - radius * px, bandY + form.bandHeight * py / 2, radius, reading)
        local rightText = air.fieldText ~= nil and air.roadText .. "  ·  " .. air.fieldText or air.roadText
        write(textX, bandEnd, 12, rightText, LABEL, false, false, room - (2 * radius + 8) * px)
    end
    for index, sentence in ipairs(sentences) do
        local line = bandEnd + index * form.step
        write(textX, line, form.sentence, sentence.text, sentence.color, false, false, room)
        if sentence.right ~= nil then
            write(textX + room, line, form.sentence, sentence.right, LABEL, false, true, room)
        end
    end
    RMS_TyrePanel.resetText()
end

---Builds the cards of the axles and of the jobs of an order from their templates
-- @param table frame screen with tyreCardTemplate, tyreAllButton and tyreJobTemplate
function RMS_TyrePanel.buildCards(frame)
    frame.tyreCards = RMS_Utils.cloneTemplate(frame.tyreCardTemplate, RMS_TyrePanel.MAX_CARDS)
    frame.tyreJobCards = RMS_Utils.cloneTemplate(frame.tyreJobTemplate, #RMS_TyreWorkshop.JOB_ORDER)
    for index, card in ipairs(frame.tyreJobCards) do
        card:setPosition((index - 1) * (frame.tyreJobRow.size[1] - card.size[1]) / (#frame.tyreJobCards - 1), 0)
        RMS_Utils.insetCardBackground(card)
    end
    RMS_Utils.insetCardBackground(frame.tyreAllButton)
    for _, cards in ipairs({ frame.tyreCards, { frame.tyreAllButton }, frame.tyreJobCards }) do
        for _, card in ipairs(cards) do
            RMS_Utils.mirrorSelectionToChildren(card)
        end
    end
end

---Places the cards of an order one under the other, lower once there are three
-- @param table frame screen with tyreCards
-- @param integer count number of cards shown
local function placeCards(frame, count)
    local layout, first = CARD_LAYOUTS[math.max(count, 2)], frame.tyreCards[1]
    if frame.tyreCardTop == nil then
        frame.tyreCardTop, frame.tyreCardUnit = first.position[2], first.size[2] / CARD_LAYOUTS[2].height
    end
    local unit = frame.tyreCardUnit
    for index, card in ipairs(frame.tyreCards) do
        card.rmsLayout = layout
        card:setPosition(nil, frame.tyreCardTop - (index - 1) * layout.step * unit)
        card:setSize(nil, layout.height * unit)
        card:getDescendantByName("frame"):setSize(nil, layout.height * unit)
        RMS_Utils.insetCardBackground(card)
        for name, place in pairs({ name = layout.name, price = layout.name, tyre = layout.tyre, sides = layout.sides }) do
            card:getDescendantByName(name):setPosition(nil, -place * unit)
        end
        card:getDescendantByName("sides"):setSize(nil, layout.sidesHeight * unit)
    end
end

---Writes the cards of the jobs a workshop does on the tyres of an order, none on a machine that only takes new tracks
-- @param table frame screen with tyreJobCards
-- @param table vehicle vehicle
-- @param string choice choice of RMS_TyreWorkshop.getChoices
-- @param string job RMS_TyreWorkshop.JOB
-- @param function getPrice called with a choice and a job, returns its price
local function writeJobs(frame, vehicle, choice, job, getPrice)
    local jobs = RMS_TyreWorkshop.getJobs(vehicle)
    frame.tyreJobs = jobs
    for index, element in ipairs(frame.tyreJobCards) do
        local cardJob = jobs[index]
        element:setVisible(#jobs > 1 and cardJob ~= nil)
        if cardJob ~= nil then
            local card = RMS_TyreWorkshop.readJob(vehicle, choice, cardJob, function(otherJob)
                return getPrice(choice, otherJob)
            end)
            element:setSelected(cardJob == job)
            element:setDisabled(not card.isUseful)
            for name, text in pairs({ name = g_i18n:getText(cardJob), line = card.line, detail = card.detail,
                price = card.isUseful and g_i18n:formatMoney(getPrice(choice, cardJob), 0, true, false) or "-" }) do
                element:getDescendantByName(name):setText(text)
            end
            element:getDescendantByName("rule"):setVisible(card.detail ~= "")
            for _, name in ipairs({ "wearLabel", "wear", "gaugeTrack", "gauge" }) do
                element:getDescendantByName(name):setVisible(card.wear ~= nil and (name ~= "gauge" or card.wear > 0))
            end
            if card.wear ~= nil then
                local condition, wear, gauge = 1 - card.wear / 100, element:getDescendantByName("wear"), element:getDescendantByName("gauge")
                local ideal, high, mid, low = unpack(RMS_Utils.CONDITION_LEVELS)
                wear:setText(string.format("%d %%", card.wear))
                wear:setTextColor(RMS_Utils.getScaleColor(condition, ideal, high, mid, low, false))
                gauge.color = { RMS_Utils.getGaugeColor(condition, ideal, high, mid, low, false) }
                gauge:setSize(card.wear / 100 * element:getDescendantByName("gaugeTrack").size[1], nil)
            end
        end
    end
end

---Reads the vehicle of an order and writes its axles, its jobs and their prices, what is ordered lit
-- @param table frame screen with tyreCards, tyreAllButton, tyreJobCards and tyreNote
-- @param table vehicle vehicle
-- @param string choice choice of RMS_TyreWorkshop.getChoices
-- @param string job RMS_TyreWorkshop.JOB
-- @param function getPrice called with a choice and a job, returns its price
function RMS_TyrePanel.writeOrder(frame, vehicle, choice, job, getPrice)
    local ALL, choices = RMS_TyreWorkshop.ALL, RMS_TyreWorkshop.getChoices(vehicle)

    ---Returns the price of the job on an axle
    -- @param string axleChoice choice of RMS_TyreWorkshop.getChoices
    -- @return string text price, a dash without work there
    -- @return boolean isUseful false without work there
    local function readPrice(axleChoice)
        if not RMS_TyreWorkshop.getIsJobUseful(vehicle, axleChoice, job) then
            return "-", false
        end
        return g_i18n:formatMoney(getPrice(axleChoice, job), 0, true, false), true
    end

    frame.tyreChoices, frame.tyreView = choices, RMS_TyrePanel.readView(vehicle)
    frame.tyreView.ordered = RMS_TyreWorkshop.readOrderedParts(vehicle, choice, job)
    placeCards(frame, #choices - 1)
    for index, card in ipairs(frame.tyreCards) do
        local isShown = index == 1 or index < #choices
        card:setVisible(isShown)
        if isShown then
            local sides, name = RMS_TyreWorkshop.readPosition(vehicle, RMS_TyreWorkshop.getPosition(choices[index])
                or vehicle.spec_rmsTyreWear.groups[1].position)
            local reading = sides.left or sides.right or sides.middle
            local price, isUseful = readPrice(choices[index])
            local isOrdered = isUseful and (choice == ALL or choice == choices[index])
            card.rmsSides = {}
            for side, sideReading in pairs(sides) do
                local after = {}
                if isOrdered then
                    after.left, after.height, after.pressure = RMS_TyreWorkshop.readAfter(vehicle, sideReading, job)
                end
                card.rmsSides[side] = { reading = sideReading, after = after }
            end
            card:setSelected(isOrdered)
            card:getDescendantByName("name"):setText(name)
            card:getDescendantByName("tyre"):setText(reading.label)
            card:getDescendantByName("price"):setText(price)
        end
    end
    frame.tyreAllButton:setVisible(#choices > 1)
    frame.tyreAllButton:setSelected(choice == ALL)
    if #choices > 1 then
        frame.tyreAllButton:getDescendantByName("name"):setText(g_i18n:getText(ALL))
        frame.tyreAllButton:getDescendantByName("price"):setText((readPrice(ALL)))
    end
    writeJobs(frame, vehicle, choice, job, getPrice)
    frame.tyreNote:setText(RMS_TyreWorkshop.getOrderNote(job))
end

---Draws the vehicle of an order from above, the wheels it works on lit
-- @param table element element of the vehicle
-- @param table view view of readView, with the parts ordered
function RMS_TyrePanel.drawOrderVehicle(element, view)
    drawVehicle(element.absPosition[1], element.absPosition[2], element.absSize[1], element.absSize[2], view, function(part)
        return view.ordered[part] and RMS_Utils.COLOR.HIGHLIGHT or DASH
    end)
end

---Writes a figure of a tyre or track, then the one a job leaves
-- @param float x left (screen)
-- @param float y baseline (screen)
-- @param float right right end of its room (screen)
-- @param table layout layout of CARD_LAYOUTS
-- @param string figure figure
-- @param string unit unit
-- @param table color rgba color of the figure
-- @param string? after figure once the job is done, nil when it stays
local function writeFigure(x, y, right, layout, figure, unit, color, after)
    local px = g_pixelSizeScaledX
    local unitX = x + RMS_TyrePanel.drawText(x, y, layout.figure, figure, color, true) + 4 * px
    local afterX = unitX + RMS_TyrePanel.drawText(unitX, y, layout.unit, unit, WHITE, true) + 7 * px
    if after ~= nil then
        RMS_TyrePanel.drawText(afterX, y, layout.after, string.format("\226\134\146 %s %s", after, unit), RMS_Utils.COLOR.HIGHLIGHT, true, false,
            right - afterX)
    end
end

---Draws both sides of the axle of a card: the lug and the pressure, then those the job leaves
-- @param table element element of the drawing, in its card
function RMS_TyrePanel.drawOrderSides(element)
    local card, px, py = element.parent, g_pixelSizeScaledX, g_pixelSizeScaledY
    local layout, half = card.rmsLayout, element.absSize[1] / 2
    local top = element.absPosition[2] + element.absSize[2]
    for index, side in ipairs({ "left", "right" }) do
        local shown = card.rmsSides[side] or index == 1 and card.rmsSides.middle or nil
        if shown ~= nil then
            local reading, after, x = shown.reading, shown.after, element.absPosition[1] + (index - 1) * half
            local textX, right = x + layout.text * px, x + half - 6 * px
            RMS_TyrePanel.drawLug(x, element.absPosition[2], layout.lug * px, element.absSize[2], reading, after.left)
            if reading.side ~= "middle" then
                RMS_TyrePanel.drawText(textX, top - layout.side[1] * py, layout.side[2], g_i18n:getText("rms_tyre_side_" .. side), LABEL, true, false,
                    right - textX)
            end
            writeFigure(textX, top - layout.lines[1] * py, right, layout, reading.leftHeight, reading.unit, getFigureColor(reading, false), after.height)
            if reading.air ~= nil then
                writeFigure(textX, top - layout.lines[2] * py, right, layout, reading.air.text, reading.air.unit, getFigureColor(reading, true),
                    after.pressure)
            end
        end
    end
    RMS_TyrePanel.resetText()
end
