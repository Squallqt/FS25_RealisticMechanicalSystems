-- Copyright © 2026 Squallqt. All rights reserved.

---Segmented progress ring, and stage a machine stands on
RMS_ProgressRing = {}
-- centre line radius, share of the ring box
RMS_ProgressRing.RADIUS = 107 / 256
RMS_ProgressRing.SEGMENTS = 100
-- segment slice size, share of the ring box
RMS_ProgressRing.SEGMENT_WIDTH = 36 / 1024
RMS_ProgressRing.SEGMENT_HEIGHT = 82 / 1024

-- sizes in reference pixels, at the back then in front
local STAGE = {
    RADIUS_X = 212,
    RADIUS_Y = 45,
    GAP = 12,
    MAX_GAP_SHARE = 0.5,
    WIDTH = { 3.2, 8.4 },
    SHADE = { 0.55, 1 },
    POINT_STEP = math.rad(1),
    GLOW_SIZE = 52,
    GLOW_STEP = 9,
    GLOW_ALPHA = 0.16
}

---Creates the overlays from the loaded atlases
function RMS_ProgressRing.createOverlays()
    RMS_ProgressRing.segment = g_overlayManager:createOverlay("rms_ProgressRing.segment", 0, 0, 0, 0)
    RMS_ProgressRing.disc = g_overlayManager:createOverlay("rms_ProgressRing.disc", 0, 0, 0, 0)
    RMS_ProgressRing.glow = g_overlayManager:createOverlay("rms_LampGlow.glow", 0, 0, 0, 0)
end

---Deletes the overlays
function RMS_ProgressRing.deleteOverlays()
    if RMS_ProgressRing.segment ~= nil then
        RMS_ProgressRing.segment:delete()
        RMS_ProgressRing.disc:delete()
        RMS_ProgressRing.glow:delete()
        RMS_ProgressRing.segment, RMS_ProgressRing.disc, RMS_ProgressRing.glow = nil, nil, nil
    end
end

---Draws the segments of a ring around a centre, the first share of them lit
-- @param float centerX centre x (screen)
-- @param float centerY centre y (screen)
-- @param float width width of the ring box (screen)
-- @param float height height of the ring box (screen)
-- @param float ratio share lit, 0 to 1
-- @param table arcColor rgba color of the lit segments
-- @param table trackColor rgba color of the other segments
function RMS_ProgressRing.render(centerX, centerY, width, height, ratio, arcColor, trackColor)
    local overlay = RMS_ProgressRing.segment
    local segmentWidth, segmentHeight = width * RMS_ProgressRing.SEGMENT_WIDTH, height * RMS_ProgressRing.SEGMENT_HEIGHT
    local radiusX, radiusY = width * RMS_ProgressRing.RADIUS, height * RMS_ProgressRing.RADIUS
    local count = RMS_ProgressRing.SEGMENTS
    local lit = math.floor(ratio * count + 1e-6)

    overlay:setDimension(segmentWidth, segmentHeight)
    for index = 0, count - 1 do
        local angle = (index + 0.5) * 2 * math.pi / count
        local color = index < lit and arcColor or trackColor
        overlay:setColor(color[1], color[2], color[3], color[4])
        overlay:setPosition(centerX + math.sin(angle) * radiusX - segmentWidth * 0.5, centerY + math.cos(angle) * radiusY - segmentHeight * 0.5)
        -- overlays turn counter-clockwise
        overlay:setRotation(-angle, segmentWidth * 0.5, segmentHeight * 0.5)
        overlay:render()
    end
end

---Draws a ring as high as a GUI area, centred in it
-- @param table area GUI element of the area
-- @param float ratio share lit, 0 to 1
-- @param table? arcColor rgba color of the lit segments
-- @param table? trackColor rgba color of the other segments
function RMS_ProgressRing.renderInArea(area, ratio, arcColor, trackColor)
    local height = area.absSize[2]
    RMS_ProgressRing.render(area.absPosition[1] + area.absSize[1] * 0.5, area.absPosition[2] + height * 0.5,
        height * g_screenHeight / g_screenWidth, height, ratio, arcColor or RMS_Utils.COLOR.HIGHLIGHT,
        trackColor or RMS_Utils.COLOR.RING_TRACK)
end

---Returns how far a stage runs by turn
-- @param float turn turn from the middle of the front (radians)
-- @return float speed length of a radian (reference pixels)
local function getStageSpeed(turn)
    return MathUtil.vector2Length(STAGE.RADIUS_X * math.cos(turn), STAGE.RADIUS_Y * math.sin(turn))
end

---Lays the arcs of a stage, the first one in the middle of the front, the next ones on both sides of it
-- @param table colors rgba color of each arc
-- @return table stage sprites of the glow, place from the centre and size (reference pixels) and color, and drawings of the back and front
function RMS_ProgressRing.layStage(colors)
    local stage = { glow = {}, back = RMS_Chart.newDrawing(), front = RMS_Chart.newDrawing() }
    local unitX, unitY = g_pixelSizeScaledX * g_screenWidth, g_pixelSizeScaledY * g_screenHeight
    local arc = 2 * math.pi / #colors
    for index, color in ipairs(colors) do
        local middle = math.floor(index / 2) * (index % 2 == 0 and arc or -arc)
        local nearness = (1 + math.cos(middle)) / 2
        local width = MathUtil.lerp(STAGE.WIDTH[1], STAGE.WIDTH[2], nearness)
        -- the rounded ends stand in the gap, as long on the sides as in front
        local first, last = middle - arc / 2, middle + arc / 2
        first = first + math.min((STAGE.GAP + width) / 2 / getStageSpeed(first), arc * STAGE.MAX_GAP_SHARE / 2)
        last = last - math.min((STAGE.GAP + width) / 2 / getStageSpeed(last), arc * STAGE.MAX_GAP_SHARE / 2)
        local shade = MathUtil.lerp(STAGE.SHADE[1], STAGE.SHADE[2], nearness)
        local lineColor = { color[1] * shade, color[2] * shade, color[3] * shade, 1 }
        local glowColor = { color[1], color[2], color[3], STAGE.GLOW_ALPHA * shade }

        local xs, ys, isBack, isCut, glowDistance = {}, {}, nil, false, 0
        local steps = math.ceil((last - first) / STAGE.POINT_STEP)
        for step = 0, steps do
            local turn = MathUtil.lerp(first, last, step / steps)
            local x, y = STAGE.RADIUS_X * math.sin(turn), -STAGE.RADIUS_Y * math.cos(turn)
            table.insert(xs, x * unitX)
            table.insert(ys, y * unitY)
            -- the machine stands between the back and the front, an arc on both is cut where it passes the side
            local isBehind = y > 0
            if isBack == nil then
                isBack = isBehind
            end
            if (isBehind ~= isBack or step == steps) and #xs > 1 then
                RMS_Chart.addArc(isBack and stage.back or stage.front, xs, ys, math.min(width * unitY, RMS_Chart.MAX_WIDTH), lineColor,
                    isCut, step < steps)
                xs, ys, isBack, isCut = { xs[#xs] }, { ys[#ys] }, isBehind, true
            end

            if glowDistance <= 0 then
                table.insert(stage.glow, { x = x, y = y, size = STAGE.GLOW_SIZE, color = glowColor })
                glowDistance = STAGE.GLOW_STEP
            end
            glowDistance = glowDistance - (last - first) / steps * getStageSpeed(turn)
        end
    end
    return stage
end

---Deletes the drawings of a stage
-- @param table? stage stage of layStage, nil when none
function RMS_ProgressRing.deleteStage(stage)
    if stage ~= nil then
        RMS_Chart.deleteDrawing(stage.back)
        RMS_Chart.deleteDrawing(stage.front)
    end
end

---Draws the glow and the back of a stage, or its front, around the centre of a GUI area
-- @param table area GUI element of the area
-- @param table stage stage of layStage
-- @param boolean isFront true for the front
function RMS_ProgressRing.renderStage(area, stage, isFront)
    local centerX, centerY = area.absPosition[1] + area.absSize[1] * 0.5, area.absPosition[2] + area.absSize[2] * 0.5
    if isFront then
        RMS_Chart.drawDrawing(stage.front, centerX, centerY)
        return
    end
    local overlay = RMS_ProgressRing.glow
    for _, sprite in ipairs(stage.glow) do
        local width, height = sprite.size * g_pixelSizeScaledX, sprite.size * g_pixelSizeScaledY
        overlay:setDimension(width, height)
        overlay:setColor(unpack(sprite.color))
        overlay:setPosition(centerX + sprite.x * g_pixelSizeScaledX - width * 0.5, centerY + sprite.y * g_pixelSizeScaledY - height * 0.5)
        overlay:render()
    end
    RMS_Chart.drawDrawing(stage.back, centerX, centerY)
end
