-- Copyright © 2026 Squallqt. All rights reserved.

---Keys to hold, named in the key help with the game's own word for them
RMS_HeldKeys = {}

local WORD_COLOR = { 0.5, 0.5, 0.5, 1 }
local WORD_GAP = 0.2 -- share of the height of a line

local heldActions = {}

---Tells whether a key is held for what its line of the help says
-- @param string actionName input action
-- @param boolean isHeld true for a key to hold
function RMS_HeldKeys.set(actionName, isHeld)
    heldActions[actionName] = isHeld
end

---Returns a class standing for a button overlay of the game, whose other functions stay the game's
-- @param table class functions that write the word
-- @return table instance instance, its overlay, its word and its first key to fill
local function newStandIn(class)
    return setmetatable({}, { __index = function(instance, name)
        return class[name] or rawget(instance, "overlay")[name]
    end })
end

local HeldKey, HeldButton = {}, {}

---Returns the width of a key, the word before the first one
-- @param string key name of the key
-- @param float height height (screen)
-- @return float width width (screen)
-- @return float keyWidth width without the word (screen)
function HeldKey:getButtonWidth(key, height)
    return self.overlay:getButtonWidth(key, height, nil, key == self.firstKey and self.word or nil)
end

---Draws a key, the word before the first one
-- @param string key name of the key
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float height height (screen)
-- @param boolean isColored true for the colour of the overlay
-- @return float width width (screen)
function HeldKey:renderButton(key, x, y, height, isColored)
    return self.overlay:renderButton(key, x, y, height, isColored, nil, nil, nil, nil, nil, key == self.firstKey and self.word or nil)
end

---Returns the room of the word before the buttons of a gamepad
-- @param float height height (screen)
-- @return float width width (screen)
-- @return float size text size (screen)
function HeldButton:getWordWidth(height)
    local size = height * self.overlay.textSizeFactor
    setTextBold(true)
    local width = getTextWidth(size, self.word) + WORD_GAP * height / g_screenAspectRatio
    setTextBold(false)
    return width, size
end

---Returns the width of the buttons of a gamepad, with the word before them
-- @param table buttons buttons
-- @param boolean isCombo true for buttons pressed together
-- @param boolean isInHelp true in the key help
-- @param float height height (screen)
-- @return float width width (screen)
function HeldButton:getButtonWidth(buttons, isCombo, isInHelp, height)
    return self.overlay:getButtonWidth(buttons, isCombo, isInHelp, height) + self:getWordWidth(height)
end

---Draws the buttons of a gamepad, with the word before them
-- @param table buttons buttons
-- @param boolean isCombo true for buttons pressed together
-- @param boolean isInHelp true in the key help
-- @param float x left (screen)
-- @param float y bottom (screen)
-- @param float height height (screen)
function HeldButton:renderButton(buttons, isCombo, isInHelp, x, y, height)
    local width, size = self:getWordWidth(height)
    setTextBold(true)
    setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_MIDDLE)
    setTextColor(unpack(WORD_COLOR))
    renderText(x, y + height * 0.5 + size * self.overlay.textYOffsetFactor, size, self.word)
    setTextColor(1, 1, 1, 1)
    setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_BASELINE)
    setTextBold(false)
    self.overlay:renderButton(buttons, isCombo, isInHelp, x + width, y, height)
end

local heldKey, heldButton = newStandIn(HeldKey), newStandIn(HeldButton)

---
local function drawInputHelpElement(display, superFunc, x, y, helpElement, ...)
    if not heldActions[helpElement.actionName] then
        return superFunc(display, x, y, helpElement, ...)
    end
    local word = utf8ToUpper(g_i18n:getText("input_holdButton"))
    heldKey.overlay, heldKey.word, heldKey.firstKey = display.keyButtonOverlay, word, helpElement.keys[1]
    heldButton.overlay, heldButton.word = display.glyphButtonOverlay, word
    display.keyButtonOverlay, display.glyphButtonOverlay = heldKey, heldButton
    local bottom = superFunc(display, x, y, helpElement, ...)
    display.keyButtonOverlay, display.glyphButtonOverlay = heldKey.overlay, heldButton.overlay
    return bottom
end

InputHelpDisplay.drawInputHelpElement = Utils.overwrittenFunction(InputHelpDisplay.drawInputHelpElement, drawInputHelpElement)
