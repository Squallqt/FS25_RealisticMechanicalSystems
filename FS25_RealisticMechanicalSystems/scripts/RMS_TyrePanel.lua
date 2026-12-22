-- Copyright © 2026 Squallqt. All rights reserved.

---Drawings of the tyres and tracks: a lug in section, the machine from above, a card for each wheel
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
local TIGHT_CARD = 66 -- px, height under which the name and the state stand beside the figure
local CARD_LAYOUTS = { [2] = { step = 186, height = 178, tyre = 32, sides = 60, sidesHeight = 106 }, -- px
    [3] = { step = 124, height = 116, tyre = 30, sides = 52, sidesHeight = 56 } }
local LABEL, DIM = { 0.58, 0.6, 0.53, 1 }, { 0.32, 0.34, 0.3, 1 }
local WHITE = { 1, 1, 1, 1 }

local overlays

---Creates the images, once their atlases are loaded
function RMS_TyrePanel.createOverlays()
    overlays = {
        tyre = g_overlayManager:createOverlay("rms_Tyres.tractor0", 0, 0, 0, 0),
        body = g_overlayManager:createOverlay("rms_Machines.tractor", 0, 0, 0, 0)
    }
end

---Deletes the images
function RMS_TyrePanel.deleteOverlays()
    if overlays ~= nil then
        overlays.tyre:delete()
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

---Returns the colour of the state of a tyre or track
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @return table color rgba color
function RMS_TyrePanel.getColor(reading)
    if reading.isDue then
        return RMS_Breakdowns.COLORS.CRITICAL
    end
    return reading.status == RMS_TyreWorkshop.STATUS.GOOD and RMS_Utils.COLOR.HIGHLIGHT or RMS_Breakdowns.COLORS.WARNING
end

---Draws a lug in section: its new height dashed, what is left, the height it is replaced at
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float width width (screen)
-- @param float height height (screen)
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @param boolean? isRefitted true to show the new lug over the worn one
function RMS_TyrePanel.drawLug(x, y, width, height, reading, isRefitted)
    local green, color = RMS_Utils.COLOR.HIGHLIGHT, RMS_TyrePanel.getColor(reading)
    local lugX, lugWidth = x + width * LUG_PLACE, width * LUG_WIDTH
    local base, lugHeight = y + height * LUG_BASE, height * (1 - LUG_BASE)
    drawRect(x, y, width, height * LUG_BASE, STEEL)
    if isRefitted then
        drawImage(overlays.tyre, "rms_Tyres.lug", lugX, base, lugWidth, lugHeight, { green[1], green[2], green[3], 0.28 })
    end
    drawImage(overlays.tyre, "rms_Tyres.lugOutline", lugX, base, lugWidth, lugHeight, isRefitted and green or DASH)
    local left = math.clamp(reading.left, 0.012, 1)
    drawImage(overlays.tyre, "rms_Tyres.lug", lugX, base, lugWidth, lugHeight * left, color, left)

    local line = base + lugHeight * reading.wornShare
    drawRect(x, line, width, 2 * g_pixelSizeScaledY, WHITE)
    RMS_TyrePanel.drawText(x + width, line + 5 * g_pixelSizeScaledY, 11, reading.wornHeight, WHITE, true, true)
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

---Writes a card too low for lines one under the other: its name over its state, the figure beside its lug
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float width width (screen)
-- @param float height height (screen)
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @param boolean isRight true for a card written from its right
-- @param table valueColor rgba color of the figure
local function writeTightCard(x, y, width, height, reading, isRight, valueColor)
    local px, py = g_pixelSizeScaledX, g_pixelSizeScaledY
    local rows, middle = height / py, y + height / 2
    local lugWidth, textSize, size = rows * 1.15 * px, math.clamp(rows * 0.27, 11, 14), math.clamp(rows * 0.5, 16, 26)
    local lugX = isRight and x + 12 * px or x + width - 12 * px - lugWidth
    RMS_TyrePanel.drawLug(lugX, y + 5 * py, lugWidth, height - 10 * py, reading)

    local line, figureWidth = middle - size * 0.36 * py, nil
    if isRight then
        local figureX = lugX + lugWidth + 14 * px
        figureWidth = RMS_TyrePanel.drawText(figureX, line, size, reading.leftHeight, valueColor, true) + 5 * px
        figureWidth = figureWidth + RMS_TyrePanel.drawText(figureX + figureWidth, line, size * 0.5, reading.unit, WHITE, true)
    else
        figureWidth = RMS_TyrePanel.drawText(lugX - 14 * px, line, size * 0.5, reading.unit, WHITE, true, true) + 5 * px
        figureWidth = figureWidth + RMS_TyrePanel.drawText(lugX - 14 * px - figureWidth, line, size, reading.leftHeight, valueColor, true, true)
    end

    local textX, room = isRight and x + width - 18 * px or x + 18 * px, width - lugWidth - figureWidth - 54 * px
    RMS_TyrePanel.drawText(textX, middle + textSize * 0.35 * py, textSize, reading.name, LABEL, true, isRight, room)
    RMS_TyrePanel.drawText(textX, middle - textSize * 0.9 * py, textSize, reading.statusText, RMS_TyrePanel.getColor(reading), true, isRight,
        room)
end

---Draws the card of a tyre or track
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float width width (screen)
-- @param float height height (screen)
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @param boolean isRight true for a card written from its right
local function drawCard(x, y, width, height, reading, isRight)
    local px, py, color = g_pixelSizeScaledX, g_pixelSizeScaledY, RMS_TyrePanel.getColor(reading)
    drawRect(x, y, width, height, CARD)
    if reading.status ~= RMS_TyreWorkshop.STATUS.GOOD then
        drawFrame(x, y, width, height, 2, color)
    end
    local rows = height / py
    local valueColor = reading.status == RMS_TyreWorkshop.STATUS.GOOD and RMS_Utils.COLOR.TEXT or color
    if rows < TIGHT_CARD then
        writeTightCard(x, y, width, height, reading, isRight, valueColor)
        return
    end
    local lugWidth, isLow = math.min(128, rows * 1.15) * px, rows < 100
    local margin, lugX = 18 * px, isRight and x + 12 * px or x + width - 12 * px - lugWidth
    RMS_TyrePanel.drawLug(lugX, y + 8 * py, lugWidth, height - 18 * py, reading)

    local textX, room = isRight and x + width - margin or x + margin, width - lugWidth - 42 * px
    local figure, unit = reading.leftHeight, reading.unit
    local line = y + height - (isLow and 18 or 22) * py
    RMS_TyrePanel.drawText(textX, line, isLow and 14 or 15, reading.name, LABEL, true, isRight, room)
    local size = isLow and 26 or 34
    line = line - (size + 2) * py
    if isRight then
        local unitWidth = RMS_TyrePanel.drawText(textX, line, size * 0.5, unit, WHITE, true, true)
        RMS_TyrePanel.drawText(textX - unitWidth - 6 * px, line, size, figure, valueColor, true, true)
    else
        local figureWidth = RMS_TyrePanel.drawText(textX, line, size, figure, valueColor, true)
        RMS_TyrePanel.drawText(textX + figureWidth + 6 * px, line, size * 0.5, unit, WHITE, true)
    end
    line = line - (isLow and 17 or 21) * py
    RMS_TyrePanel.drawText(textX, line, isLow and 14 or 15, reading.statusText, color, true, isRight, room)
    if not isLow then
        RMS_TyrePanel.drawText(textX, line - 17 * py, 13, reading.detail, DIM, false, isRight, room)
    end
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
    local gap, cardWidth = (#axles > 3 and 6 or 10) * py, 352 * px
    local cardHeight = math.min((height - gap * (#axles - 1)) / #axles, 118 * py)
    local top = y + (height + cardHeight * #axles + gap * (#axles - 1)) / 2
    local middleX, middleWidth = x + cardWidth + 46 * px, width - 2 * cardWidth - 92 * px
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
                local bend = from + (isRight and -1 or 1) * (8 + 34 * rank / (#axles + 1)) * px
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
    local lengthX, lengthY = math.min(34 * px, (right - left) / 3), math.min(34 * py, (top - bottom) / 3)
    for _, x in ipairs({ left, right }) do
        for _, y in ipairs({ bottom, top }) do
            drawRect(x == left and x or x - lengthX, y == bottom and y or y - 4 * py, lengthX, 4 * py, WHITE)
            drawRect(x == left and x or x - 4 * px, y == bottom and y or y - lengthY, 4 * px, lengthY, WHITE)
        end
    end
end

---Draws the tyre or track a player on foot looks at: its frame, and its card beside it
-- @param table reading reading of RMS_TyreWorkshop.readPart
-- @param float? left left of the wheel (screen), nil when it does not stand whole before the camera
-- @param float? right right of the wheel (screen)
-- @param float? bottom bottom of the wheel (screen)
-- @param float? top top of the wheel (screen)
function RMS_TyrePanel.drawLookedAt(reading, left, right, bottom, top)
    local px, py, color = g_pixelSizeScaledX, g_pixelSizeScaledY, RMS_TyrePanel.getColor(reading)
    local width, height, gap = 396 * px, 236 * py, 42 * px
    local x, y = 0.5 + 120 * px, 0.5 - height / 2
    if left ~= nil then
        drawCorners(left, right, bottom, top)
        local isLeft = left - gap - width > 20 * px
        x = isLeft and left - gap - width or math.min(right + gap, 1 - width - 20 * px)
        y = math.clamp((bottom + top) / 2 - height / 2, LOWEST_CARD, HIGHEST_CARD - height)
        local middle = math.clamp((bottom + top) / 2, y, y + height)
        if isLeft then
            drawRect(x + width, middle, gap, 2 * py, WHITE)
        elseif right + gap < 1 - width - 20 * px then
            drawRect(right, middle, gap, 2 * py, WHITE)
        end
    end

    local background = HUD.COLOR.BACKGROUND_DARK
    drawFilledRectRound(x, y, width, height, 0.25, background[1], background[2], background[3], 0.92)
    -- the same shape again, cut to its left edge: the bar follows the corners of the card
    drawFilledRectRound(x, y, width, height, 0.25, color[1], color[2], color[3], color[4], x, y, x + 5 * px, y + height)
    local textX, room = x + 24 * px, width - 44 * px
    RMS_TyrePanel.drawText(textX, y + height - 34 * py, 20, reading.name, RMS_Utils.COLOR.TEXT, true, false, room)
    if reading.label ~= "" then
        RMS_TyrePanel.drawText(textX, y + height - 54 * py, 13.5, reading.label, LABEL, false, false, room)
    end
    RMS_TyrePanel.drawLug(x + width - 170 * px, y + 62 * py, 150 * px, 112 * py, reading)

    local valueColor = reading.status == RMS_TyreWorkshop.STATUS.GOOD and RMS_Utils.COLOR.TEXT or color
    local figureWidth = RMS_TyrePanel.drawText(textX, y + 112 * py, 54, reading.leftHeight, valueColor, true)
    RMS_TyrePanel.drawText(textX + figureWidth + 8 * px, y + 112 * py, 20, reading.unit, WHITE, true)
    RMS_TyrePanel.drawText(textX, y + 80 * py, 19, reading.statusText, color, true, false, 200 * px)
    drawRect(textX, y + 56 * py, room, py, STEEL)
    RMS_TyrePanel.drawText(textX, y + 34 * py, 13.5, reading.effect, RMS_Utils.COLOR.TEXT, false, false, room)
    RMS_TyrePanel.drawText(textX, y + 14 * py, 13.5, reading.detail, LABEL, false, false, room)
    RMS_TyrePanel.resetText()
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
        card:setPosition(nil, frame.tyreCardTop - (index - 1) * layout.step * unit)
        card:setSize(nil, layout.height * unit)
        card:getDescendantByName("frame"):setSize(nil, layout.height * unit)
        RMS_Utils.insetCardBackground(card)
        card:getDescendantByName("tyre"):setPosition(nil, -layout.tyre * unit)
        local sides = card:getDescendantByName("sides")
        sides:setPosition(nil, -layout.sides * unit)
        sides:setSize(nil, layout.sidesHeight * unit)
    end
end

---Reads the vehicle of an order and writes the cards of the axles it may refit, those of the choice lit
-- @param table frame screen with tyreCards, tyreAllButton and tyreGain
-- @param table vehicle vehicle
-- @param string choice choice of RMS_TyreWorkshop.getChoices
-- @param function getPrice called with a choice, returns its price
function RMS_TyrePanel.writeOrder(frame, vehicle, choice, getPrice)
    local ALL, choices = RMS_TyreWorkshop.ALL, RMS_TyreWorkshop.getChoices(vehicle)
    local hasAxles, hasGain = #choices > 1, false
    frame.tyreChoices, frame.tyreView = choices, RMS_TyrePanel.readView(vehicle)
    placeCards(frame, #choices - 1)
    for index, card in ipairs(frame.tyreCards) do
        local isShown = index == 1 or index < #choices
        card:setVisible(isShown)
        if isShown then
            local sides, name = RMS_TyreWorkshop.readPosition(vehicle, RMS_TyreWorkshop.getPosition(choices[index])
                or vehicle.spec_rmsTyreWear.groups[1].position)
            local reading = sides.left or sides.right or sides.middle
            card.rmsSides, card.rmsIsOrdered = sides, choice == ALL or choice == choices[index]
            card:setSelected(card.rmsIsOrdered)
            card:getDescendantByName("name"):setText(name)
            card:getDescendantByName("tyre"):setText(reading.label)
            card:getDescendantByName("price"):setText(g_i18n:formatMoney(getPrice(choices[index]), 0, true, false))
            for _, side in pairs(sides) do
                hasGain = hasGain or card.rmsIsOrdered and side.status ~= RMS_TyreWorkshop.STATUS.GOOD
            end
        end
    end
    frame.tyreAllButton:setVisible(hasAxles)
    frame.tyreAllButton:setSelected(choice == ALL)
    if hasAxles then
        frame.tyreAllButton:getDescendantByName("name"):setText(g_i18n:getText(ALL))
        frame.tyreAllButton:getDescendantByName("price"):setText(g_i18n:formatMoney(getPrice(ALL), 0, true, false))
    end
    frame.tyreGain:setVisible(hasGain)
end

---Draws the vehicle of an order from above, the wheels it refits lit
-- @param table element element of the vehicle
-- @param table view view of readView
-- @param string choice choice of RMS_TyreWorkshop.getChoices
function RMS_TyrePanel.drawOrderVehicle(element, view, choice)
    local position = RMS_TyreWorkshop.getPosition(choice)
    drawVehicle(element.absPosition[1], element.absPosition[2], element.absSize[1], element.absSize[2], view, function(part)
        return (position == nil or part.position == position) and RMS_Utils.COLOR.HIGHLIGHT or DASH
    end)
end

---Draws both sides of the axle of a card: the lug left, the new one over it once ordered
-- @param table element element of the drawing, in its card
function RMS_TyrePanel.drawOrderSides(element)
    local card, px, py = element.parent, g_pixelSizeScaledX, g_pixelSizeScaledY
    local x, y, height = element.absPosition[1], element.absPosition[2], element.absSize[2]
    local half = element.absSize[1] / 2
    -- a low card writes the new lug beside the one left, not under it
    local isLow = height < 80 * py
    local lugWidth, textGap = (isLow and 60 or 106) * px, (isLow and 68 or 116) * px
    local sideLine, figureLine = y + height - (isLow and 16 or 20) * py, y + (isLow and 12 * py or height - 48 * py)
    for index, side in ipairs({ "left", "right" }) do
        local reading = card.rmsSides[side] or index == 1 and card.rmsSides.middle or nil
        if reading ~= nil then
            local sideX, color = x + (index - 1) * half, RMS_TyrePanel.getColor(reading)
            local textX, isGood = sideX + textGap, reading.status == RMS_TyreWorkshop.STATUS.GOOD
            local figure, unit = reading.leftHeight, reading.unit
            RMS_TyrePanel.drawLug(sideX, y, lugWidth, height, reading, card.rmsIsOrdered)
            if reading.side ~= "middle" then
                RMS_TyrePanel.drawText(textX, sideLine, 14, g_i18n:getText("rms_tyre_side_" .. side), LABEL, true, false, 88 * px)
            end
            local unitX = textX + RMS_TyrePanel.drawText(textX, figureLine, 26, figure, isGood and RMS_Utils.COLOR.TEXT or color, true) + 5 * px
            local unitWidth = RMS_TyrePanel.drawText(unitX, figureLine, 14, unit, WHITE, true)
            if card.rmsIsOrdered then
                local newX = isLow and unitX + unitWidth + 8 * px or textX
                RMS_TyrePanel.drawText(newX, isLow and figureLine or y + height - 72 * py, 15,
                    string.format("\226\134\146 %s %s", reading.height, unit), RMS_Utils.COLOR.HIGHLIGHT, true, false,
                    math.min(88 * px, sideX + half - newX))
            end
        end
    end
    RMS_TyrePanel.resetText()
end
