-- Copyright © 2026 Squallqt. All rights reserved.

---Drawing of a greased pin in its sleeve, as greased and as worn as its vehicle, and a line under it
RMS_GreasePinFrame = {}

local RMS_GreasePinFrame_mt = Class(RMS_GreasePinFrame, FrameElement)

local PIN = {
    WIDTH = 313,
    HEIGHT = 167,
    CENTER_X = 156.5,
    HALF_LENGTH = 94.5,
    MIN_GREASED_LENGTH = 4,
    SLEEVE_Y = 67,
    SURFACE_Y = 75,
    HEAD_HEIGHT = 9,
    MAX_PLAY = 5.5,
    DRY_EXPONENT = 0.7,
    SCRATCH_LEVELS = 8,
    SCRATCH_EXPONENT = 0.65,
    DUST_LEVELS = 5,
    UPPER_GLOW_Y = 69,
    LOWER_GLOW_Y = 119,
    GLOW_HALF_WIDTH = { 20, 94 },
    GLOW_HALF_HEIGHT = { 24, 47 },
    GLOW_OFFSET = { 94.5, 52 },
    GLOW_ALPHA = { 0.53, 1 }
}
local PIN_LOOKS = { done = "Done", due = "Due", late = "Late" }

---Creates the drawing
-- @return table self instance of the drawing
function RMS_GreasePinFrame.new()
    return FrameElement.new(nil, RMS_GreasePinFrame_mt)
end

---Draws the pin from the greasing and the condition of a vehicle, bare without grease points, and writes a line under it
-- @param table greasing reading of RMS_Greasing.read
-- @param float condition condition of the vehicle, 1 for a pin without a scratch
-- @param float factor wear factor of the greasing
-- @param string text line under the pin
-- @param table color rgba color of the line
function RMS_GreasePinFrame:write(greasing, condition, factor, text, color)
    self.pinText:setText(text)
    self.pinText:setTextColor(unpack(color))

    local isLate = greasing.state == "late"
    local hasPoints = greasing.total > 0
    local look = RMS_Greasing.getIsDueSoon(greasing) and "Soon" or PIN_LOOKS[greasing.state]
    local unitX, unitY = self.pinDrawing.size[1] / PIN.WIDTH, self.pinDrawing.size[2] / PIN.HEIGHT
    local wear = 1 - condition
    local surfaceY = PIN.SURFACE_Y + PIN.MAX_PLAY * wear
    local dryShare = (math.log(factor) / math.log(RMS_Config.GREASING.DRY_WEAR_FACTOR)) ^ PIN.DRY_EXPONENT
    local greasedLength = PIN.HALF_LENGTH * (1 - dryShare)
    local hasGrease = hasPoints and greasedLength > PIN.MIN_GREASED_LENGTH

    for index, film in ipairs(self.pinFilms) do
        film:setVisible(hasGrease)
        film:setImageSlice(nil, "rms_GreasePin.film" .. look)
        film:setPosition((PIN.CENTER_X - greasedLength) * unitX)
        -- the play opens above the pin, which hides the lower film
        film:setSize(2 * greasedLength * unitX, index == 1 and (surfaceY - PIN.SLEEVE_Y) * unitY or nil)
    end
    for _, beads in ipairs(self.pinBeads) do
        beads:setVisible(hasPoints and not isLate)
        if not isLate then
            beads:setImageSlice(nil, "rms_GreasePin.beads" .. look)
        end
    end
    self.pinGreaser:setVisible(hasPoints)
    self.pinGreaser:setImageSlice(nil, "rms_GreasePin.greaser" .. (hasGrease and look or "Dry"))

    self.pinAxle:setPosition(nil, -(surfaceY - PIN.HEAD_HEIGHT) * unitY)
    self.pinSurface:setPosition(nil, -surfaceY * unitY)
    local scratchLevel = MathUtil.round(PIN.SCRATCH_LEVELS * wear ^ PIN.SCRATCH_EXPONENT)
    self.pinScratches:setVisible(scratchLevel > 0)
    if scratchLevel > 0 then
        self.pinScratches:setImageSlice(nil, "rms_GreasePin.scratches" .. scratchLevel)
    end

    self.pinGlow:setVisible(isLate)
    self.pinHeat:setVisible(isLate)
    self.pinDust[1]:setVisible(isLate)
    self.pinDust[2]:setVisible(isLate)
    if isLate then
        local dustLevel = math.max(MathUtil.round(PIN.DUST_LEVELS * dryShare), 1)
        self.pinDust[1]:setImageSlice(nil, "rms_GreasePin.dustLeft" .. dustLevel)
        self.pinDust[2]:setImageSlice(nil, "rms_GreasePin.dustRight" .. dustLevel)

        local halfWidth = MathUtil.lerp(PIN.GLOW_HALF_WIDTH[1], PIN.GLOW_HALF_WIDTH[2], dryShare)
        local halfHeight = MathUtil.lerp(PIN.GLOW_HALF_HEIGHT[1], PIN.GLOW_HALF_HEIGHT[2], dryShare)
        local offset = MathUtil.lerp(PIN.GLOW_OFFSET[1], PIN.GLOW_OFFSET[2], dryShare)
        local alpha = MathUtil.lerp(PIN.GLOW_ALPHA[1], PIN.GLOW_ALPHA[2], dryShare)
        -- one glow at each end of the two films, again on the pin, cut at its edges
        for index, glow in ipairs(self.pinGlows) do
            local x = PIN.CENTER_X + (index % 2 == 0 and offset or -offset) - halfWidth
            local y = (index <= 2 and PIN.UPPER_GLOW_Y or PIN.LOWER_GLOW_Y) - halfHeight
            local heat = self.pinHeats[index]
            glow:setPosition(x * unitX, -y * unitY)
            heat:setPosition((x - PIN.CENTER_X + PIN.HALF_LENGTH) * unitX, (surfaceY - y) * unitY)
            glow:setSize(2 * halfWidth * unitX, 2 * halfHeight * unitY)
            heat:setSize(2 * halfWidth * unitX, 2 * halfHeight * unitY)
            glow:setImageColor(nil, nil, nil, nil, alpha)
            heat:setImageColor(nil, nil, nil, nil, alpha)
        end
    end
end
