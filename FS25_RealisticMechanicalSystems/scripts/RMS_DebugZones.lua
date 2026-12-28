-- Copyright © 2026 Squallqt. All rights reserved.

---Zones of the debug window: the readings of a machine by theme, written or drawn, never cut
RMS_DebugZones = {}

local C = RMS_DebugCanvas
local COLOR, SEP = C.COLOR, C.SEP
local LEFT, CENTER, RIGHT = C.LEFT, C.CENTER, C.RIGHT
local label, measure, rect, rule, bar, fade, writeFitted = C.label, C.measure, C.rect, C.rule, C.bar, C.fade, C.writeFitted
local ROW, TONE, STATE, LAMP = RMS_DebugReading.ROW, RMS_DebugReading.TONE, RMS_DebugReading.STATE, RMS_DebugReading.LAMP

local TEXT, NOTE, SMALL = 15, 13, 12 -- text sizes
local HALF_GAP, LABEL_GAP, HEADER_GAP = 18, 8, 14
local ROW_GAP = 0.27 -- share of a line
local LAMP_COLORS = {[LAMP.RED] = COLOR.red, [LAMP.AMBER] = COLOR.orange, [LAMP.BLUE] = COLOR.blue, [LAMP.GREEN] = COLOR.ok}
local TONE_COLORS = {[TONE.NONE] = COLOR.green, [TONE.ALERT] = COLOR.orange, [TONE.CRITICAL] = COLOR.red}

---Returns a share as a whole percentage
-- @param float value share, 0 to 1
-- @return string text percentage
local function pct(value)
    return string.format("%d %%", math.floor(value * 100 + 0.5))
end

---Returns a rate of wear in % of life per hour, to three figures
-- @param float rate rate of wear (% of life per hour)
-- @return string text rate
local function perHour(rate)
    local format = rate < 9.995 and "%.2f %%/h" or rate < 99.95 and "%.1f %%/h" or "%.0f %%/h"
    return string.format(format, rate)
end

---Returns the first number of a text
-- @param string text text
-- @return float number number, 0 without one
local function getNumber(text)
    return tonumber(text:match("%-?%d+%.?%d*") or 0)
end

---Returns the colour of a value: wrong, just changed, or neither
-- @param table view window drawn
-- @param string key place of the value in the window
-- @param table entry item of the reading
-- @return table color rgba color
local function getValueColor(view, key, entry)
    local isAlert = entry.tone == TONE.ALERT
    local color = view.getChangeColor(key .. entry.label, isAlert and "!" .. entry.value or entry.value)
    return isAlert and COLOR.orange or color
end

---Writes lines one under the other
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width they hold in (layout pixels)
-- @param table lines lines
-- @param float px text size (layout pixels)
-- @param float pitch height of a line (layout pixels)
-- @param table color rgba color
-- @return float height height used
local function writeLines(x, y, w, lines, px, pitch, color)
    for index, line in ipairs(lines) do
        label(x, y + (index - 0.5) * pitch, line, px, color, LEFT, false, w)
    end
    return #lines * pitch
end

---Writes a header and its items, two to a line where they hold in half of it, a longer value on lines of its own
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param string header header, empty without one
-- @param table items items of the reading
-- @param string key place of the row in the window
-- @param float? px text size (layout pixels)
-- @param float? pitch height of a line (layout pixels)
-- @param table? labelColors colour of some labels, by label
-- @return float height height used
local function writeItems(view, x, y, w, header, items, key, px, pitch, labelColors)
    px, pitch, labelColors = px or TEXT, pitch or view.pitch, labelColors or {}
    local half, count = (w - HALF_GAP) / 2, 0
    -- lines whose right half waits for an item
    local free = {}
    if header ~= "" then
        label(x, y + pitch / 2, header, px, COLOR.text, LEFT, true, w)
        count, free[1] = 1, 1
    end
    local besideHeader = w - measure(header, px, true) - HEADER_GAP
    for _, entry in ipairs(items) do
        local color, labelColor = getValueColor(view, key, entry), labelColors[entry.label] or COLOR.label
        local labelW = entry.label ~= "" and measure(entry.label, px) + LABEL_GAP or 0
        local entryW = labelW + measure(entry.value, px, true)
        if entryW <= half then
            local left, line = x, free[1]
            if line ~= nil then
                left = x + half + HALF_GAP
                table.remove(free, 1)
            else
                count = count + 1
                line = count
                table.insert(free, line)
            end
            local middle = y + (line - 0.5) * pitch
            label(left, middle, entry.label, px, labelColor)
            label(left + half, middle, entry.value, px, color, RIGHT, true)
        elseif header ~= "" and count == 1 and free[1] == 1 and entryW <= besideHeader then
            free[1] = nil
            local width = label(x + w, y + pitch / 2, entry.value, px, color, RIGHT, true)
            label(x + w - width - LABEL_GAP, y + pitch / 2, entry.label, px, labelColor, RIGHT)
        elseif entryW <= w then
            count = count + 1
            local middle = y + (count - 0.5) * pitch
            label(x, middle, entry.label, px, labelColor)
            label(x + w, middle, entry.value, px, color, RIGHT, true)
        else
            if entry.label ~= "" then
                count = count + 1
                count = count + writeFitted(x, y + (count - 0.5) * pitch, entry.label, px, w, labelColor) - 1
            end
            for _, line in ipairs(C.wrapWords(entry.value, w, px, true)) do
                count = count + 1
                label(x + w, y + (count - 0.5) * pitch, line, px, color, RIGHT, true, w)
            end
        end
    end
    return count * pitch
end

---Writes items one after the other, broken between two of them
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table items items of the reading
-- @param string key place of the items in the window
-- @param float pitch height of a line (layout pixels)
-- @return float height height used
local function writeInline(view, x, y, w, items, key, pitch)
    local left, middle = x, y + pitch / 2
    for _, entry in ipairs(items) do
        local labelW = measure(entry.label, NOTE) + 4
        local width = labelW + measure(entry.value, NOTE, true)
        if left > x and left + width > x + w then
            left, middle = x, middle + pitch
        end
        label(left, middle, entry.label, NOTE, COLOR.label)
        label(left + labelW, middle, entry.value, NOTE, getValueColor(view, key, entry), LEFT, true, w - labelW)
        left = left + width + 10
    end
    return middle + pitch / 2 - y
end

---Draws what heats and what cools on both sides of an axis, each flow named under its side
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table row chart row of the reading
-- @return float height height used
local function drawFlows(x, y, w, row)
    ---Returns the colour of a flow
    -- @param float value heat flow
    -- @return table color rgba color
    local function getColor(value)
        return value > 0 and COLOR.heat or value < 0 and COLOR.blue or COLOR.text
    end
    ---Returns a flow with its sign
    -- @param float value heat flow
    -- @return string text heat flow
    local function format(value)
        return value == 0 and "0.0" or string.format("%+.1f", value)
    end
    label(x, y + 9, row.label, TEXT, COLOR.text, LEFT, true)
    local netW = label(x + w, y + 9, format(row.net) .. " " .. row.unit, TEXT, getColor(row.net), RIGHT, true)
    label(x + w - netW - 7, y + 9, "net", 14, COLOR.label, RIGHT)

    local heating, cooling = 0, 0
    for _, flow in ipairs(row.flows) do
        heating, cooling = heating + math.max(flow.value, 0), cooling + math.max(-flow.value, 0)
    end
    local axis, half = x + w / 2, w / 2 - 9
    local scale = (w / 2 - 2) / math.max(heating, cooling, 0.1)
    rect(x, y + 22, w, 7, COLOR.track, 3.5)
    local right, left, count = axis, axis, {[true] = 0, [false] = 0}
    for index, flow in ipairs(row.flows) do
        local length = math.abs(flow.value) * scale
        if length >= 0.5 then
            local color = fade(getColor(flow.value), 1 - 0.2 * ((index - 1) % 4))
            if flow.value > 0 then
                rect(right, y + 22, math.max(length - 1, 1), 7, color)
                right = right + length
            else
                rect(left - length, y + 22, math.max(length - 1, 1), 7, color)
                left = left - length
            end
        end
        local middle, start = y + 41 + count[flow.isCooling] * 17, flow.isCooling and x or axis + 9
        label(start, middle, flow.name, 14, COLOR.label)
        label(start + half, middle, format(flow.value), 14, getColor(flow.value), RIGHT, true)
        count[flow.isCooling] = count[flow.isCooling] + 1
    end
    rect(axis - 1, y + 19, 2, 13, COLOR.tick)
    return 32 + math.max(count[true], count[false]) * 17
end

---Writes a table: its name and headings, then a line for each entry
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table row table row of the reading
-- @return float height height used
local function drawTable(view, x, y, w, row)
    local top, pitch, places, right = y, view.pitch, {}, x + w
    for column = #row.heads, 1, -1 do
        local width = measure(row.heads[column], NOTE)
        for _, line in ipairs(row.lines) do
            width = math.max(width, measure(line.cells[column], 14, true))
        end
        places[column] = right
        right = right - width - 10
    end
    label(x, y + pitch / 2, row.label, TEXT, COLOR.text, LEFT, true)
    for column, head in ipairs(row.heads) do
        label(places[column], y + pitch / 2, head, NOTE, COLOR.dim, RIGHT)
    end
    for _, line in ipairs(row.lines) do
        y = y + pitch
        for column, cell in ipairs(line.cells) do
            label(places[column], y + pitch / 2, cell, 14, COLOR.text, RIGHT, true)
        end
        y = y + (writeFitted(x, y + pitch / 2, line.label, 14, right - x, COLOR.label) - 1) * pitch
    end
    return y + pitch - top
end

---Writes a gauge over its bar
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param string name name
-- @param string note note after the name, empty without one
-- @param string value value
-- @param float share share filled, 0 to 1
-- @param table? color rgba color of the value and of its bar, nil for the usual ones
local function drawGauge(x, y, w, name, note, value, share, color)
    local width = label(x, y + 9, name, TEXT, COLOR.label)
    label(x + width + 6, y + 10, note, SMALL, COLOR.dim)
    label(x + w, y + 9, value, TEXT, color or COLOR.text, RIGHT, true)
    bar(x, y + 19, w, 3, share, color or COLOR.bar)
end

---Draws the gauges of a row, two to a line where they hold in half of it
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table gauges gauges of the reading
-- @return float height height used
local function drawGauges(x, y, w, gauges)
    local half, count, isFree = (w - HALF_GAP) / 2, 0, false
    for _, gauge in ipairs(gauges) do
        local isHalf = measure(gauge.label, TEXT) + measure(gauge.note, SMALL) + measure(gauge.value, TEXT, true) + 14 <= half
        local isBeside = isHalf and isFree
        count = isBeside and count or count + 1
        drawGauge(isBeside and x + half + HALF_GAP or x, y + (count - 1) * 26, isHalf and half or w, gauge.label, gauge.note, gauge.value,
            gauge.share, gauge.alert and COLOR.red or nil)
        isFree = isHalf and not isBeside
    end
    return count * 26
end

---Writes a service clock over what it has left, and what the service under way makes of it
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table row clock row of the reading
-- @return float height height used
local function drawClock(x, y, w, row)
    local top, color = y, row.overdue and COLOR.red or COLOR.label
    local shareW = label(x + w, y + 9, pct(row.remaining), TEXT, COLOR.text, RIGHT, true)
    local labelW = label(x, y + 9, row.label, TEXT, COLOR.text, LEFT, true)
    bar(x, y + 20, w, 4, row.remaining, row.overdue and COLOR.red or COLOR.bar)
    if labelW + shareW + measure(row.left, 14) + 20 <= w then
        label(x + w - shareW - 8, y + 9, row.left, 14, color, RIGHT)
        y = y + 28
    else
        y = y + 27 + writeLines(x, y + 27, w, C.wrapWords(row.left, w, 14), 14, 17, color)
    end
    if row.renewed ~= "" then
        y = y + writeLines(x, y, w, C.wrapWords(row.renewed, w, 14), 14, 17, COLOR.green)
    end
    return y - top
end

---Draws the rows of a group one under the other, as each kind asks
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table group group of the reading
-- @param table? skipped rows drawn elsewhere, true by label
-- @return float height height used
local function drawRows(view, x, y, w, group, skipped)
    local top, gap = y, view.pitch * ROW_GAP
    for _, row in ipairs(group.rows) do
        if skipped == nil or not skipped[row.label] then
            if row.kind == ROW.CHART then
                y = y + drawFlows(x, y, w, row)
            elseif row.kind == ROW.GAUGES then
                y = y + drawGauges(x, y, w, row.gauges)
            elseif row.kind == ROW.CLOCK then
                y = y + drawClock(x, y, w, row)
            elseif row.kind == ROW.TABLE then
                y = y + drawTable(view, x, y, w, row)
            else
                y = y + writeItems(view, x, y, w, row.label, row.items, group.title .. row.label)
            end
            y = y + gap
        end
    end
    return y - top - gap
end

local TILE_LINES = {"temperature", "gauge", "thermostat"}

---Draws the temperatures of the engine and of its oils side by side, then their other readings and their heat flows
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table group group of the reading
-- @return float height height used
local function drawHeat(view, x, y, w, group)
    local top, tiles, rest, isShown = y, {}, {}, {}
    for _, row in ipairs(group.rows) do
        if row.kind == ROW.ITEMS then
            local tile = {name = row.label}
            for _, entry in ipairs(row.items) do
                if table.hasElement(TILE_LINES, entry.label) then
                    tile[entry.label], isShown[entry.label] = entry, true
                else
                    table.insert(rest, entry)
                end
            end
            table.insert(tiles, tile)
        end
    end
    local lead, gap = 76, 5
    local tileW, lines = math.min((w - lead - (#tiles - 1) * gap) / #tiles, 92), {}
    for _, name in ipairs(TILE_LINES) do
        if isShown[name] then
            table.insert(lines, name)
            writeFitted(x, y + (#lines == 1 and 34 or 25 + #lines * 18), name, 14, lead - 2, COLOR.label)
        end
    end
    local tileH = 40 + #lines * 18
    for index, tile in ipairs(tiles) do
        local left = x + lead + (index - 1) * (tileW + gap)
        local middle, temperature = left + tileW / 2, tile.temperature
        local color = temperature.tone == TONE.ALERT and COLOR.orange or nil
        rect(left, y, tileW, tileH, COLOR.tile, 7)
        writeFitted(middle, y + 12, tile.name, SMALL, tileW - 2, COLOR.label, CENTER)
        if temperature.value:find("%d") then
            writeFitted(middle, y + 32, temperature.value, 17, tileW - 4, color or COLOR.text, CENTER, true)
        else
            -- before the first reading: words, on two lines
            for line, text in ipairs(C.wrapWords(temperature.value, tileW - 4, SMALL)) do
                label(middle, y + 14 + line * 12, text, SMALL, COLOR.dim, CENTER, false, tileW - 4)
            end
        end
        bar(left + 7, y + 44, tileW - 14, 3, math.max(getNumber(temperature.value), 0) / 120,
            color or temperature.tone == TONE.COLD and COLOR.blue or COLOR.ok)
        for line = 2, #lines do
            local entry = tile[lines[line]]
            label(middle, y + 25 + line * 18, entry ~= nil and entry.value or "–", 14, entry ~= nil and COLOR.text or COLOR.label, CENTER, true, tileW)
        end
    end
    y = y + tileH + 6
    y = y + writeItems(view, x, y, w, "", rest, group.title)
    for _, row in ipairs(group.rows) do
        if row.kind == ROW.CHART then
            y = y + 6
            y = y + drawFlows(x, y, w, row)
        end
    end
    return y - top
end

local TANK_STRIPS, MAX_SLOPE = 16, 0.84

---Draws a sump, its oil leaning with the machine: across it, its left on the left, or along it, its front on the left
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param float h height (layout pixels)
-- @param float share share filled, 0 to 1
-- @param float slope slope of the oil, positive when it rises to the left
-- @param table color rgba color
local function drawTank(x, y, w, h, share, slope, color)
    rect(x, y, w, h, COLOR.tile, 7)
    local step = (w - 6) / TANK_STRIPS
    for strip = 1, TANK_STRIPS do
        local offset = (strip - 0.5) / TANK_STRIPS - 0.5
        local level = math.clamp(share - offset * slope * w / h, 0, 1)
        rect(x + 3 + (strip - 1) * step, y + 3 + (h - 6) * (1 - level), step, (h - 6) * level, color)
    end
end

---Draws the fluid levels as leaning sumps, then the oil mixture and the losses
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table group group of the reading
-- @return float height height used
local function drawFluids(view, x, y, w, group)
    local levels, lean = group.rows[1].gauges, group.rows[2]
    local slope = math.clamp(view.reading.lean, -MAX_SLOPE, MAX_SLOPE)
    local tileW, tallest = (w - (#levels - 1) * 6) / #levels, 0
    for index, level in ipairs(levels) do
        local left = x + (index - 1) * (tileW + 6)
        local middle, color = left + tileW / 2, level.alert and COLOR.red or COLOR.label
        drawTank(left, y, tileW, 46, level.share, slope, level.alert and COLOR.oilAlert or COLOR.oil)
        label(middle, y + 26, level.value, 16, COLOR.text, CENTER, true)
        local foot = y + 58 + writeFitted(middle, y + 57, level.label, NOTE, tileW, COLOR.text, CENTER, true) * 14
        for _, note in ipairs(level.note ~= "" and C.splitItems(level.note) or {}) do
            for _, line in ipairs(C.wrapWords(note, tileW, SMALL)) do
                label(middle, foot, line, SMALL, color, CENTER, false, tileW)
                foot = foot + 14
            end
        end
        tallest = math.max(tallest, foot - y)
    end
    return tallest + drawRows(view, x, y + tallest, w, group, {[group.rows[1].label] = true, [lean.label] = true})
end

---Draws the battery filled to its charge, then the readings of the circuit and where its current goes
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table group group of the reading
-- @return float height height used
local function drawElectrical(view, x, y, w, group)
    local top, pitch, gap = y, view.pitch, view.pitch * ROW_GAP
    local battery, rest = group.rows[1], {}
    local charge, health
    for _, entry in ipairs(battery.items) do
        if entry.label == "charge" then
            charge = entry
        elseif entry.label == "health" then
            health = entry
        else
            table.insert(rest, entry)
        end
    end
    -- as wide as its rated capacity, dark where its life went
    local caseW, caseH = w - 7, 2 * pitch + 8
    local lifeW = (caseW - 4) * getNumber(health.value) / 100
    rect(x + caseW, y + caseH * 0.3, 6, caseH * 0.4, COLOR.track, 2)
    rect(x, y, caseW, caseH, COLOR.tile, 7)
    rect(x + 2, y + 2, lifeW, caseH - 4, COLOR.tile, 6)
    rect(x + 2, y + 2, lifeW * getNumber(charge.value) / 100, caseH - 4, fade(COLOR.green, 0.3), 6)
    for index, entry in ipairs({charge, health}) do
        local middle = y + 4 + (index - 0.5) * pitch
        label(x + 11, middle, entry.label, TEXT, COLOR.text)
        label(x + caseW - 11, middle, entry.value, TEXT, COLOR.text, RIGHT, true)
    end
    y = y + caseH + gap
    y = y + writeItems(view, x, y, w, battery.label, rest, group.title .. battery.label) + gap
    for index = 2, #group.rows do
        local row = group.rows[index]
        if row.label == "Currents" then
            -- each load in the colour of its part of the bar
            local supply, total, labelColors = getNumber(row.items[1].value), 0, {}
            for item = 2, #row.items do
                local current = getNumber(row.items[item].value)
                total = total + current
                labelColors[row.items[item].label] = current > 0 and C.CAUSE_COLORS[item - 1] or nil
            end
            y = y + writeItems(view, x, y, w, row.label, row.items, group.title .. row.label, nil, nil, labelColors)
            local left, scale = x, w / math.max(supply, total, 1)
            rect(x, y + 1, w, 4, COLOR.track, 2)
            for item = 2, #row.items do
                local width = getNumber(row.items[item].value) * scale
                rect(left, y + 1, width - 1, 4, C.CAUSE_COLORS[item - 1])
                left = left + width
            end
            y = y + 7
        else
            y = y + writeItems(view, x, y, w, row.label, row.items, group.title .. row.label)
        end
        y = y + gap
    end
    return y - top - gap
end

local RISK_TIERS = {{"low", COLOR.ok}, {"moderate", COLOR.yellow}, {"high", COLOR.red}}

---Returns the name and colour of a risk tier
-- @param float risk risk ratio
-- @return table tier name and colour
local function getRiskTier(risk)
    return RISK_TIERS[RMS_Utils.getBreakdownRiskTier(risk)]
end

---Returns the colour of a failing or worn part, nil for the others
-- @param table part part of the reading
-- @return table? color rgba color
local function getPartColor(part)
    return part.stage > 0 and COLOR.red or part.isWorn and COLOR.orange or nil
end

---Returns the chance a part fails in the horizon and its colour
-- @param table part part of the reading
-- @return string text chance
-- @return table? color rgba color, nil for a low chance
local function getChance(part)
    local color = getPartColor(part) or part.chance >= 0.1 and COLOR.yellow or nil
    if part.stage > 0 then
        return "failing", color
    end
    local percent = math.floor(part.chance * 1000 + 0.5) / 10
    return percent == 0 and "<0.1 %" or percent == 100 and "100 %" or string.format("%.1f %%", percent), color
end

---Returns the text and colour of the wear under way in a system
-- @param table system system of the reading
-- @param table color rgba color at its usual rate
-- @return string text rate, or that nothing wears it
-- @return table color rgba color
local function getWearing(system, color)
    if system.wearing <= 0 then
        return "not wearing", COLOR.dim
    end
    return perHour(system.wearing), system.wearing > system.normal * 1.3 and COLOR.yellow or color
end

---Draws each system: its condition, risk and wear, a segment per part, the part most at risk, and what wears it beyond the normal rate
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @return float height height used
local function drawSystems(view, x, y, w)
    local top, pitch, reading = y, view.pitch, view.reading
    local causes = {}
    for _, group in ipairs(reading.wearNow) do
        causes[group.system] = group.causes
    end
    for _, head in ipairs({{"condition", 172}, {"risk", 218}, {"wearing", w}}) do
        label(x + head[2], y + 5, head[1], SMALL, COLOR.dim, RIGHT)
    end
    y = y + 15
    for _, system in ipairs(reading.systems) do
        local middle, part = y + pitch / 2, system.parts[1]
        C.image(RMS_DebugZones.PICTURES[system.name], x - 1, middle, 18, COLOR.label)
        local conditionW = label(x + 172, middle, pct(system.condition), TEXT, COLOR.text, RIGHT, true)
        writeFitted(x + 23, middle, system.name, TEXT, 143 - conditionW, COLOR.text, LEFT, true)
        label(x + 218, middle, string.format("×%.1f", system.risk), 14, getRiskTier(system.risk)[2], RIGHT, true)
        local wearing, wearingColor = getWearing(system, COLOR.text)
        label(x + w, middle, wearing, 14, wearingColor, RIGHT)
        local step = (w - 23) / #system.parts
        for index, entry in ipairs(system.parts) do
            local _, color = getChance(entry)
            rect(x + 23 + (index - 1) * step, y + pitch, step - 2, 4, COLOR.track)
            rect(x + 23 + (index - 1) * step, y + pitch, (step - 2) * math.min(entry.wear, 1), 4, color or COLOR.bar)
        end
        local chance, chanceColor = getChance(part)
        local chanceW = label(x + w, y + pitch + 13, chance, NOTE, chanceColor or COLOR.label, RIGHT, true)
        local count = writeFitted(x + 23, y + pitch + 13, part.name, NOTE, w - 23 - chanceW - 8, getPartColor(part) or COLOR.label)
        y = y + pitch * 1.55 + 13 + (count - 1) * 15
        for _, cause in ipairs(causes[system.name] or {}) do
            local color = cause.isAlert and COLOR.orange or COLOR.yellow
            bar(x, y + 3, 17, 5, cause.rate / system.normal, color)
            local rateW = label(x + w, y + 6, "+" .. perHour(cause.rate), NOTE, color, RIGHT, true)
            local causeW = label(x + 23, y + 6, cause.label, NOTE, color)
            if causeW + measure(cause.measure, NOTE) + rateW + 15 <= w - 23 then
                label(x + 23 + causeW + 7, y + 6, cause.measure, NOTE, COLOR.label)
                y = y + 18
            else
                y = y + 18 + writeLines(x + 23, y + 15, w - 23, C.wrapWords(cause.measure, w - 23, NOTE), NOTE, 15, COLOR.label)
            end
        end
    end
    local note = #reading.wearNow > 0 and "yellow: beyond the normal rate, the bar against it"
        or not reading.work.isActive and "nothing wears it beyond its normal rate right now" or nil
    if note ~= nil then
        y = y + writeLines(x, y, w, C.wrapWords(note, w, SMALL), SMALL, 15, COLOR.dim)
    end
    return y - top
end

---Writes the lamps lit, the codes and what the faults change
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @return float height height used
local function drawAlerts(view, x, y, w)
    local top, pitch, alerts = y, view.pitch, view.reading.alerts
    ---Writes the name of a list, and none or its note on the right
    -- @param string name name
    -- @param table list list
    -- @param string note note
    local function writeHead(name, list, note)
        label(x, y + pitch / 2, name, TEXT, COLOR.text, LEFT, true)
        label(x + w, y + pitch / 2, #list > 0 and note or "none", #list > 0 and SMALL or TEXT, COLOR.dim, RIGHT)
        y = y + pitch
    end
    writeHead("Lamps lit", alerts.lamps, "")
    local lit, lamps = {}, {}
    for _, lamp in ipairs(alerts.lamps) do
        lit[lamp.id] = lamp
    end
    for _, id in ipairs(RMS_Hud.INDICATOR_ORDER) do
        local lamp = lit[id]
        local textColor = view.getChangeColor("Lamp" .. id, lamp ~= nil and tostring(lamp.color) or "", true)
        if lamp ~= nil then
            local color = LAMP_COLORS[lamp.color]
            table.insert(lamps, {id = id, text = lamp.text, textColor = textColor, color = color, chip = fade(color, 0.15)})
        elseif textColor == COLOR.green then
            -- one that has just gone off stays the time of its change
            table.insert(lamps, {id = id, text = RMS_DebugReading.getLampName(id) .. " off", textColor = textColor, color = COLOR.dim, chip = COLOR.chip})
        end
    end
    if #lamps > 0 then
        local left = x
        for _, lamp in ipairs(lamps) do
            local width = measure(lamp.text, 14) + 38
            if left > x and left + width > x + w then
                left, y = x, y + 27
            end
            rect(left, y, width, 24, lamp.chip, 12)
            C.image(RMS_DebugZones.getLampPicture(view.vehicle, lamp.id), left + 7, y + 12, 19, lamp.color)
            label(left + 30, y + 12, lamp.text, 14, lamp.textColor)
            left = left + width + 5
        end
        y = y + 30
    end
    writeHead("Codes", alerts.codes, "what the diagnostic tool reads")
    for _, code in ipairs(alerts.codes) do
        y = y + writeLines(x, y, w, C.wrapWords(code, w, 14), 14, 17, code:find("hidden", 1, true) and COLOR.label or COLOR.text)
    end
    writeHead("Effects", alerts.effects, "what the faults change")
    return y - top + writeItems(view, x, y, w, "", alerts.effects, "Effects", 14, 18)
end

RMS_DebugZones.FAULT_GAP, RMS_DebugZones.FAULTS_NOTE_H = 9, 21
local FAULT_GAP, STEP = RMS_DebugZones.FAULT_GAP, 17

---Draws a fault: how bad it is, what comes next, how it is known
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table fault fault of the reading
-- @return float height height used
function RMS_DebugZones.drawFault(x, y, w, fault)
    local top, color = y, fault.isSeen and COLOR.red or COLOR.orange
    local left, room = x + 11, w - 11
    -- a step for each severity, the next one filling as it gets there
    local stepX = x + w - fault.stages * STEP + 3
    for step = 1, fault.stages do
        local stepLeft = stepX + (step - 1) * STEP
        rect(stepLeft, y + 5, STEP - 3, 8, COLOR.track, 2.5)
        if step <= fault.stage then
            rect(stepLeft, y + 5, STEP - 3, 8, color, 2.5)
        elseif step == fault.stage + 1 and fault.progress > 0 then
            rect(stepLeft, y + 5, math.max((STEP - 3) * fault.progress, 2), 8, fade(color, 0.55), 2.5)
        end
    end
    local nameRoom = stepX - left - 8
    local names = C.wrapWords(fault.name, nameRoom, 16, true)
    for index, name in ipairs(names) do
        label(left, y + 9 + (index - 1) * 18, name, 16, color, LEFT, true, nameRoom)
    end
    local facts = {string.format("severity %d of %d", fault.stage, fault.stages), fault.next}
    local nameW = measure(names[#names], 16, true)
    y = y + #names * 18 + 1
    if nameW + 8 + measure(fault.system, NOTE) <= nameRoom then
        label(left + nameW + 8, y - 9, fault.system, NOTE, COLOR.label)
    else
        table.insert(facts, 1, fault.system)
    end
    y = y + writeLines(left, y, room, C.wrapItems(facts, room, 14), 14, 17, COLOR.text)
    y = y + writeLines(left, y, room, C.wrapItems(fault.flags, room, NOTE), NOTE, 16, COLOR.label)
    for _, note in ipairs(fault.notes) do
        y = y + writeLines(left, y, room, C.wrapWords(note, room, NOTE), NOTE, 16, note:find("^warranty") and COLOR.red or COLOR.orange)
    end
    rect(x, top + 2, 3, y - top - 2, color, 1.5)
    return y - top + FAULT_GAP
end

---Draws a run of the faults, what their colours say under the first one
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param integer first first fault of the run
-- @param integer last last fault of the run
-- @return float height height used
function RMS_DebugZones.drawFaults(view, x, y, w, first, last)
    local top, faults = y, view.reading.faults
    if #faults == 0 then
        label(x, y + 9, "No fault on this machine", TEXT, COLOR.dim)
        return 20
    end
    for index = first, last do
        y = y + RMS_DebugZones.drawFault(x, y, w, faults[index])
    end
    if first == 1 then
        label(x, y + 5, "red: seen by the player, orange: hidden", SMALL, COLOR.dim)
        y = y + RMS_DebugZones.FAULTS_NOTE_H
    end
    return y - top - FAULT_GAP
end

---Writes the workshop work under way
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @return float height height used
local function drawWorkshop(view, x, y, w)
    local top, reading, work = y, view.reading, view.reading.work
    local priceW = label(x + w, y + 10, work.price, 17, COLOR.text, RIGHT, true)
    y = y + 7 + writeFitted(x, y + 10, work.title, 17, w - priceW - 10, COLOR.text, LEFT, true) * 18
    y = y + writeLines(x, y, w, C.wrapItems(work.chips, w, 14), 14, 18, COLOR.label)
    bar(x, y + 5, w, 7, work.progress, COLOR.green)
    y = y + 20
    y = y + writeLines(x, y, w, C.wrapItems(C.splitItems(work.progressText), w, 14), 14, 18, COLOR.text) + 4
    for _, list in ipairs({{"Repairs", work.repairs}, {"Inspections", work.inspections}}) do
        label(x, y + 9, list[1], TEXT, COLOR.text, LEFT, true)
        if #list[2] == 0 then
            label(x + w, y + 9, "none", TEXT, COLOR.dim, RIGHT)
        end
        y = y + 20
        if #list[2] > 0 then
            y = y + writeLines(x, y, w, C.wrapItems(list[2], w, 14), 14, 18, COLOR.text)
        end
    end
    local parts, clocks = 0, 0
    for _, system in ipairs(reading.systems) do
        for _, part in ipairs(system.parts) do
            parts = parts + (part.renewed ~= "" and 1 or 0)
        end
    end
    for _, group in ipairs(reading.machine) do
        for _, row in ipairs(group.rows) do
            clocks = clocks + (row.kind == ROW.CLOCK and row.renewed ~= "" and 1 or 0)
        end
    end
    local items = {}
    for _, count in ipairs({{"parts renewed", parts}, {"clocks renewed", clocks}}) do
        if count[2] > 0 then
            table.insert(items, {label = count[1], value = string.format("%d, on page Parts", count[2])})
        end
    end
    y = y + writeItems(view, x, y, w, "", items, "Workshop", TEXT, 20)
    y = y + writeItems(view, x, y, w, "", work.renewed, "Workshop", TEXT, 20)
    label(x, y + 8, "nothing wears in the workshop", SMALL, COLOR.dim)
    return y - top + 16
end

local CURVE_TOP, CURVE_STEP, CURVE_LEFT = 120, 20, 25 -- deg C or %, deg C or %, px

---Draws the temperatures and the load of the last minutes on one scale
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @return float height height used
local function drawCurves(view, x, y, w)
    local h, history = view.curveH, view.history
    local base, left, low, high = y + h - 16, x + CURVE_LEFT, 0, CURVE_TOP
    for _, sample in ipairs(history) do
        for _, value in ipairs({sample.engine, sample.oil, sample.load * 100}) do
            if value ~= -99 then
                low, high = math.min(low, math.floor(value / CURVE_STEP) * CURVE_STEP), math.max(high, math.ceil(value / CURVE_STEP) * CURVE_STEP)
            end
        end
    end
    local unit, step = (base - y - 24) / (high - low), (w - CURVE_LEFT) / history.size
    for value = low, high, CURVE_STEP do
        if value % (2 * CURVE_STEP) == 0 or value == low then
            rule(left, base - (value - low) * unit, w - CURVE_LEFT, 1, value == 0 and COLOR.track or COLOR.grid)
            label(left - 4, base - (value - low) * unit, tostring(value), SMALL, COLOR.dim, RIGHT)
        end
    end
    ---Returns where a value of the history stands
    -- @param table sample sample of the history
    -- @param float value value
    -- @return float x x (layout pixels)
    -- @return float y y (layout pixels)
    local function place(sample, value)
        return x + w - (sample.age + 0.5) * step, base - (value - low) * unit
    end
    for _, sample in ipairs(history) do
        local middle, height = place(sample, sample.load * 100)
        rect(middle - step / 2, height, step - 1, base + low * unit - height, fade(COLOR.green, 0.35))
    end
    for _, curve in ipairs({{"oil", COLOR.yellow}, {"engine", COLOR.heat}}) do
        for index = 2, #history do
            local before, after = history[index - 1], history[index]
            -- a gap while the window was closed, and before the first reading
            if before.age - after.age == 1 and before[curve[1]] ~= -99 and after[curve[1]] ~= -99 then
                local x1, y1 = place(before, before[curve[1]])
                local x2, y2 = place(after, after[curve[1]])
                C.line(x1, y1, x2, y2, 2, curve[2])
            end
        end
    end
    local legend = x
    for _, entry in ipairs({{view.reading.isElectric and "motor °C" or "engine °C", COLOR.heat}, {"gearbox oil °C", COLOR.yellow}, {"load %", COLOR.green}}) do
        rect(legend, y + 4, 9, 9, entry[2], 2)
        legend = legend + 26 + label(legend + 13, y + 8.5, entry[1], NOTE, COLOR.label)
    end
    label(left, y + h - 6, "5 min ago", SMALL, COLOR.dim)
    label(x + w, y + h - 6, "now", SMALL, COLOR.dim, RIGHT)
    return h
end

RMS_DebugZones.PICTURES = {
    ["Engine"] = "rms_Hud.picto_engine", ["Electric motor"] = "rms_Hud.picto_enginePower", ["Transmission"] = "rms_Hud.picto_transmissionFault",
    ["Hydraulics"] = "rms_WorkshopFluids.hydraulicOil", ["Cooling"] = "rms_Hud.picto_coolantAgri", ["Electrical"] = "rms_Hud.picto_battery",
    ["Chassis"] = "rms_WorkshopFluids.tyre", ["Fuel"] = "rms_Hud.oilCan", ["Traction battery"] = "rms_Hud.tractionBattery",
    ["PTO"] = "rms_Hud.picto_pto", ["Harvest"] = "rms_Hud.picto_wrench"
}

local LAMP_PICTOS = {gearbox = "transmissionFault", frontDrive = "frontWheelDrive", diffLock = "diffLock", pto = "pto"}

---Returns the picture a lamp has on the dashboard of a machine
-- @param table vehicle vehicle
-- @param string id lamp
-- @return string slice slice of its atlas
function RMS_DebugZones.getLampPicture(vehicle, id)
    local isRoad = RMS_Drivetrain.getIsRoadVehicleCategory(vehicle)
    local picto = LAMP_PICTOS[id] or RMS_Hud.getDashboardPicto(id, vehicle.spec_RealisticMechanicalSystems, isRoad,
        RMS_Drivetrain.getIsMachineCategory(vehicle))
    return picto ~= nil and RMS_HudLayout.pieces.pictos[picto] or "rms_Hud." .. RMS_Hud.getDialLampSlice(id, isRoad)
end

local WEATHER_PICTURES = {[WeatherType.SUN] = "gui.icon_weather_sun", [WeatherType.PARTIALLY_CLOUDY] = "gui.icon_weather_partiallyCloudy",
    [WeatherType.CLOUDY] = "gui.icon_weather_cloudy", [WeatherType.RAIN] = "gui.icon_weather_rain", [WeatherType.SNOW] = "gui.icon_weather_snow",
    [WeatherType.HAIL] = "gui.icon_weather_hail", [WeatherType.TWISTER] = "gui.icon_weather_twister", [WeatherType.THUNDER] = "gui.icon_weather_thunder"}

RMS_DebugZones.SIDE = {LEFT = 1, RIGHT = 2}
local SIDE = RMS_DebugZones.SIDE

local PLACES = {
    ["Electrical"] = {side = SIDE.LEFT, column = 1, picture = "rms_Hud.picto_battery", draw = drawElectrical},
    ["Starting"] = {side = SIDE.LEFT, column = 1, picture = "rms_Hud.preheat"},
    ["Fluids"] = {side = SIDE.LEFT, column = 2, picture = "rms_WorkshopFluids.crankcaseOil", draw = drawFluids},
    ["Exhaust"] = {side = SIDE.LEFT, column = 2, picture = "rms_Hud.picto_particulateFilter"},
    ["Traction battery"] = {side = SIDE.LEFT, column = 2, picture = "rms_Hud.tractionBattery"},
    ["Engine and heat"] = {side = SIDE.LEFT, column = 3, picture = "rms_Hud.picto_engine", draw = drawHeat},
    ["Filters and dirt"] = {side = SIDE.LEFT, column = 3, picture = "rms_WorkshopFluids.airfilter"},
    ["Drive"] = {side = SIDE.RIGHT, column = 1, picture = "rms_Hud.picto_frontWheelDrive"},
    ["Around"] = {side = SIDE.RIGHT, column = 1},
    ["Work"] = {side = SIDE.RIGHT, column = 2, picture = "rms_Hud.picto_pto"}
}
local OTHER_PLACE = {side = SIDE.RIGHT, column = 1, picture = "rms_Hud.picto_wrench"}

local WITH_MACHINE = {["Motor"] = true, ["Load"] = true}
local WITH_PARTS = {["Service"] = true, ["Warranty"] = true}

---Returns the note a group shows beside its title
-- @param table group group of the reading
-- @return string? text note, nil without one
local function getZoneNote(group)
    if group.title == "Fluids" then
        local lean = group.rows[2].items[1]
        return lean.label .. " " .. lean.value
    end
    return group.rows[1].caption
end

---Lists the zones of the first page but the faults, in the order of their columns
-- @param table view window drawn
-- @return table zones zones
function RMS_DebugZones.listZones(view)
    local reading, zones = view.reading, {}
    local running = reading.isRunning and STATE.RUNNING or STATE.IDLE
    for _, group in ipairs(reading.machine) do
        if not WITH_PARTS[group.title] then
            local place = PLACES[group.title] or OTHER_PLACE
            table.insert(zones, {title = group.title, side = place.side, column = place.column, note = getZoneNote(group), state = group.state,
                picture = place.picture or WEATHER_PICTURES[g_currentMission.environment.weather:getCurrentWeatherType()],
                draw = function(x, y, w)
                    return (place.draw or drawRows)(view, x, y, w, group, WITH_MACHINE)
                end})
        end
    end
    ---Adds a zone the groups do not have
    -- @param string title title
    -- @param integer side SIDE.LEFT or SIDE.RIGHT
    -- @param integer column usual column
    -- @param string picture slice of its atlas
    -- @param integer state RMS_DebugReading.STATE
    -- @param function draw drawing of the zone
    -- @param string? note note beside its title
    -- @param boolean? isCurves true for the zone that gives its room away
    local function add(title, side, column, picture, state, draw, note, isCurves)
        table.insert(zones, {title = title, side = side, column = column, picture = picture, state = state, note = note, isCurves = isCurves,
            draw = function(x, y, w)
                return draw(view, x, y, w)
            end})
    end
    if reading.work.isActive then
        add("Workshop", SIDE.LEFT, 2, "rms_Hud.maintenance", STATE.RUNNING, drawWorkshop)
    else
        add("Last 5 minutes", SIDE.LEFT, 2, "rms_Hud.picto_enginePower", running, drawCurves, nil, true)
    end
    add("Dashboard and codes", SIDE.RIGHT, 2, "rms_Hud.warning", reading.alerts.state, drawAlerts)
    add("Systems", SIDE.RIGHT, 3, "rms_Hud.picto_wrench", running, drawSystems, "%/h: life per hour of play")
    return zones
end

---Returns the zone of a run of the faults
-- @param table view window drawn
-- @param integer first first fault of the run
-- @param integer last last fault of the run
-- @return table zone zone
function RMS_DebugZones.newFaultZone(view, first, last)
    local faults = view.reading.faults
    local state = #faults > 0 and STATE.ALERT or STATE.IDLE
    for index = first, last do
        state = faults[index].isSeen and STATE.CRITICAL or state
    end
    return {title = first == 1 and "Faults" or "Faults, continued", side = SIDE.RIGHT, column = 3, picture = "rms_Hud.picto_transmissionFault", state = state,
        note = #faults > 0 and first == 1 and string.format("%d active", #faults) or nil, draw = function(x, y, w)
            return RMS_DebugZones.drawFaults(view, x, y, w, first, last)
        end}
end

---Returns the view of a vehicle that stands the other way round
-- @param table view view of RMS_TyrePanel.readView
-- @return table view view turned half a turn
local function turnView(view)
    local turned = {wheels = {}, axles = {}, front = -view.rear, rear = -view.front, reach = view.reach, bodyFront = -view.bodyRear,
        bodyRear = -view.bodyFront, halfBody = view.halfBody, body = view.body}
    for index, wheel in ipairs(view.wheels) do
        turned.wheels[index] = {part = wheel.part, x = -wheel.x, z = -wheel.z, length = wheel.length, width = wheel.width, image = wheel.image,
            color = wheel.color}
    end
    for index, axle in pairs(view.axles) do
        turned.axles[index] = {z = -axle.z, left = -axle.right, right = -axle.left}
    end
    return turned
end

---Places a vehicle and what it tows on one straight line, front up
-- @param table vehicle vehicle
-- @param float? along place of the vehicle on the line (m), 0 for the first one
-- @param integer? direction 1 when it looks forward, -1 when it hangs the other way round
-- @param table? train vehicles placed so far
-- @return table train vehicles from the machine to its last tool, their ends and half width (m), the view of those whose tyres are followed
function RMS_DebugZones.readTrain(vehicle, along, direction, train)
    along, direction, train = along or 0, direction or 1, train or {}
    local size, view = vehicle.size, nil
    local front, rear, half = size.lengthOffset + size.length / 2, size.lengthOffset - size.length / 2, size.width / 2
    if RMS_TyreWear.getIsFollowed(vehicle) then
        view = RMS_TyrePanel.readView(vehicle)
        front, rear, half = view.front, view.rear, view.halfBody
        view = direction == 1 and view or turnView(view)
    end
    table.insert(train, {vehicle = vehicle, id = NetworkUtil.getObjectId(vehicle), view = view, half = half, along = along, direction = direction,
        top = along + (direction == 1 and front or -rear), low = along + (direction == 1 and rear or -front)})
    if vehicle.getAttachedImplements ~= nil then
        for _, implement in ipairs(vehicle:getAttachedImplements()) do
            local tool, joint = implement.object, vehicle:getAttacherJointByJointDescIndex(implement.jointDescIndex).jointTransform
            local input = tool:getActiveInputAttacherJoint().node
            local _, _, jointZ = localToLocal(joint, vehicle.rootNode, 0, 0, 0)
            local _, _, inputZ = localToLocal(input, tool.rootNode, 0, 0, 0)
            -- the way the tool looks once its hitch lies on the one of the vehicle, whatever the turn under way
            local x, y, z = localDirectionToLocal(tool.rootNode, input, 0, 0, 1)
            local _, _, facing = localDirectionToLocal(joint, vehicle.rootNode, x, y, z)
            local toolDirection = facing < 0 and -direction or direction
            RMS_DebugZones.readTrain(tool, along + direction * jointZ - toolDirection * inputZ, toolDirection, train)
        end
    end
    return train
end

---Writes what a wheel reads, under its name
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table tyre tyre of the reading
-- @return float height height used
local function drawWheelNote(view, x, y, w, tyre)
    local top, color = y, TONE_COLORS[tyre.tone]
    if tyre.owner ~= "" then
        y = y + writeLines(x, y, w, C.wrapWords(tyre.owner, w, NOTE), NOTE, 15, COLOR.label)
    end
    label(x, y + 8, tyre.place, 14, COLOR.text, LEFT, true)
    label(x + w, y + 8, tyre.kind, NOTE, COLOR.label, RIGHT)
    rect(x, y + 17, w, 1.5, fade(color, 0.85))
    local left, new = tyre.tread:match("^(%S+) (.+)$")
    local width = label(x, y + 32, left, 21, tyre.tone == TONE.NONE and COLOR.text or color, LEFT, true)
    label(x + width + 5, y + 34, new, NOTE, COLOR.label)
    bar(x + w - 62, y + 31, 62, 5, tyre.left, color)
    y = y + 45 + writeInline(view, x, y + 45, w, tyre.items, "Tyre" .. tyre.vehicle .. tyre.key, 16)
    if #tyre.air > 0 then
        y = y + writeInline(view, x, y, w, tyre.air, "Air" .. tyre.vehicle .. tyre.key, 16)
    end
    return y - top
end

local NOTE_GAP = 11

---Lists the wheels of the train that have a reading, with the side their note goes to
-- @param table view window drawn
-- @param function place returns where a point of the line stands (layout pixels)
-- @return table sides notes of the left and of the right, from front to rear
local function listWheelNotes(view, place)
    local notes, byTyre = {}, {}
    ---Adds a wheel, or widens the note of its twin
    -- @param table entry vehicle of the train
    -- @param string key key of the tyre
    -- @param float across place across the vehicle (m), left positive
    -- @param float along place along the vehicle (m), front positive
    -- @param float width width (m)
    local function add(entry, key, across, along, width)
        local tyre = view.getTyre(entry.id, key)
        if tyre == nil then
            return
        end
        local left, middle = place(across + width / 2, entry.along + along)
        local right = place(across - width / 2, entry.along + along)
        local note = byTyre[tyre]
        if note == nil then
            note = {tyre = tyre, left = left, right = right, y = middle, side = across > 0.05 and 1 or across < -0.05 and 2 or nil}
            byTyre[tyre] = note
            table.insert(notes, note)
        end
        note.left, note.right = math.min(note.left, left), math.max(note.right, right)
    end
    for _, entry in ipairs(view.train) do
        if entry.view ~= nil then
            for _, wheel in ipairs(entry.view.wheels) do
                add(entry, wheel.part.key, wheel.x, wheel.z, wheel.width)
            end
            for _, part in ipairs(entry.vehicle.spec_rmsTyreWear.parts) do
                if part.isCovered then
                    add(entry, part.key, part.side * entry.direction, part.place * entry.direction, 0)
                end
            end
        end
    end
    table.sort(notes, function(a, b) return a.y < b.y end)
    local sides = {{}, {}}
    for _, note in ipairs(notes) do
        if note.side ~= nil then
            table.insert(sides[note.side], note)
        end
    end
    -- a wheel in the middle goes where there is more room
    for _, note in ipairs(notes) do
        if note.side == nil then
            local side = sides[#sides[1] <= #sides[2] and 1 or 2]
            local index = 1
            while side[index] ~= nil and side[index].y <= note.y do
                index = index + 1
            end
            table.insert(side, index, note)
        end
    end
    return sides
end

---Puts the notes of a side one under the other, each as near its wheel as the others allow
-- @param table view window drawn
-- @param table notes notes of the side
-- @param float y top of their room (layout pixels)
-- @param float w width (layout pixels)
-- @param float h height of their room (layout pixels)
-- @return boolean isWhole true when they all hold in it
local function placeWheelNotes(view, notes, y, w, h)
    local total = -NOTE_GAP
    for index, note in ipairs(notes) do
        note.head = note.tyre.owner ~= "" and #C.wrapWords(note.tyre.owner, w, NOTE) * 15 or 0
        note.height = C.measureOnly(drawWheelNote, view, 0, 0, w, note.tyre)
        total = total + note.height + NOTE_GAP
        local before = notes[index - 1]
        note.top = math.max(note.y - 18 - note.head, before ~= nil and before.top + before.height + NOTE_GAP or y + 4)
    end
    for index = #notes, 1, -1 do
        local note, after = notes[index], notes[index + 1]
        note.top = math.min(note.top, (after ~= nil and after.top - NOTE_GAP or y + h) - note.height)
    end
    return total <= h - 4
end

---Cuts the lines of a wheel table after a number of them, a title left with its first wheel unless it fills the first part by itself
-- @param table lines lines of listWheelLines, only the first ones left in it
-- @param integer count most lines kept
-- @return table rest lines of the second part
function RMS_DebugZones.cutWheelLines(lines, count)
    local rest = {}
    if #lines <= count then
        return rest
    end
    local last = count
    while last > 0 and lines[last].tyre == nil do
        last = last - 1
    end
    last = last > 0 and last or count
    while #lines > last do
        table.insert(rest, 1, table.remove(lines))
    end
    return rest
end

---Lists the lines of the wheel table: a title by vehicle and kind of tyre, then a line for each of them
-- @param table view window drawn
-- @param float w width (layout pixels)
-- @return table lines titles and tyres
local function listWheelLines(view, w)
    local lines = {}
    for _, entry in ipairs(view.train) do
        local kinds, byKind = {}, {}
        for _, tyre in ipairs(view.reading.tyres) do
            if tyre.vehicle == entry.id then
                if byKind[tyre.kind] == nil then
                    byKind[tyre.kind] = {}
                    table.insert(kinds, tyre.kind)
                end
                table.insert(byKind[tyre.kind], tyre)
            end
        end
        for _, kind in ipairs(kinds) do
            local titles = {}
            for _, title in ipairs(C.wrapWords(entry.vehicle:getFullName() .. SEP .. kind, w, 14, true)) do
                table.insert(titles, {title = title})
                table.insert(lines, titles[#titles])
            end
            for _, tyre in ipairs(byKind[kind]) do
                table.insert(lines, {tyre = tyre, titles = titles})
            end
        end
    end
    return lines
end

RMS_DebugZones.WHEEL_LINE = 17
local WHEEL_LINE, TRAIN_W = RMS_DebugZones.WHEEL_LINE, 100 -- the train beside its table

---Draws a table of wheels, a line each
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table lines lines of listWheelLines
-- @param float? pitch height of a line (layout pixels)
-- @return float height height used
local function drawWheelTable(x, y, w, lines, pitch)
    pitch = pitch or WHEEL_LINE
    local heads, widths, taken = {"tread"}, {0}, 0
    for _, line in ipairs(lines) do
        if line.tyre ~= nil then
            taken = math.max(taken, measure(line.tyre.place, NOTE, true) + 4)
            widths[1] = math.max(widths[1], measure(line.tyre.tread, NOTE, true))
            for index, entry in ipairs(line.tyre.items) do
                heads[index + 1] = entry.label
                widths[index + 1] = math.max(widths[index + 1] or measure(entry.label, SMALL), measure(entry.value, NOTE, true))
            end
        end
    end
    for _, width in ipairs(widths) do
        taken = taken + width
    end
    local places, right = {}, x + w
    for index = #heads, 1, -1 do
        places[index] = right
        label(right, y + pitch / 2, heads[index], SMALL, COLOR.dim, RIGHT)
        right = right - widths[index] - math.min((w - taken) / #heads, 24)
    end
    for index, line in ipairs(lines) do
        local top = y + index * pitch
        local middle = top + pitch / 2
        if line.tyre == nil then
            label(x, middle, line.title, 14, COLOR.text, LEFT, true, w)
        else
            local tyre = line.tyre
            if index % 2 == 0 then
                rect(x, top, w, pitch, COLOR.stripe, 3)
            end
            label(x + 4, middle, tyre.place, NOTE, COLOR.text, LEFT, true)
            label(places[1], middle, tyre.tread, NOTE, tyre.tone == TONE.NONE and COLOR.text or TONE_COLORS[tyre.tone], RIGHT, true)
            for column, entry in ipairs(tyre.items) do
                label(places[column + 1], middle, entry.value, NOTE, COLOR.text, RIGHT, true)
            end
        end
    end
    return (#lines + 1) * pitch
end

---Returns the zone of the wheels the first page has no room for
-- @param table lines lines of the wheel table
-- @return table zone zone
function RMS_DebugZones.newWheelZone(lines)
    return {title = "Wheels, continued", picture = "rms_WorkshopFluids.tyre", state = STATE.IDLE, draw = function(x, y, w)
        return drawWheelTable(x, y, w, lines)
    end}
end

---Draws the train from above, on one straight line
-- @param table view window drawn
-- @param function place returns where a point of the line stands (layout pixels)
-- @param float scale pixels of the layout for a metre
-- @param float zone width kept for the train (layout pixels)
local function drawTrain(view, place, scale, zone)
    local train, views, colors = view.train, {}, {}
    local metreW, metreH = C.toSize(scale)
    for _, entry in ipairs(train) do
        if entry.view == nil then
            local centre, y = place(0, entry.top)
            local w, h = math.min(entry.half * 2 * scale, zone - 8), (entry.top - entry.low) * scale
            rect(centre - w / 2, y, w, h, COLOR.toolEdge, 4)
            rect(centre - w / 2 + 1.5, y + 1.5, w - 3, h - 3, COLOR.tool, 3)
        else
            for _, wheel in ipairs(entry.view.wheels) do
                local tyre = view.getTyre(entry.id, wheel.part.key)
                colors[wheel.part] = tyre ~= nil and TONE_COLORS[tyre.tone] or nil
            end
            local centre, top = C.toScreen(place(0, entry.top))
            table.insert(views, {view = entry.view, centre = centre, top = top})
        end
    end
    -- the machine last, over what it carries
    for index = #views, 1, -1 do
        local drawn = views[index]
        RMS_TyrePanel.drawView(drawn.centre, drawn.top, metreW, metreH, drawn.view, function(part)
            return colors[part] or COLOR.toolEdge
        end, C.PAINTER)
    end
end

---Draws the machine and what it tows from above, each wheel beside what it reads, in notes or in a table once they are many
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param float h height (layout pixels)
-- @param float nose y the line everything hangs on comes from (layout pixels)
-- @return table rest lines of the wheel table without room
local function drawMachine(view, x, y, w, h, nose)
    local top, low, reach = -math.huge, math.huge, 0
    for _, entry in ipairs(view.train) do
        top, low = math.max(top, entry.top), math.min(low, entry.low)
        reach = math.max(reach, entry.view ~= nil and entry.view.reach or 0)
    end
    reach = reach > 0 and reach or 1.5
    local scale = math.min((h - 14) / (top - low), 79 / reach, 72)
    local zone, centre, first = math.max(reach * 2 * scale, 56) + 46, x + w / 2, 0
    ---Returns where a point of the line stands
    -- @param float across place across the line (m), left positive
    -- @param float along place along the line (m), front positive
    -- @return float x x (layout pixels)
    -- @return float y y (layout pixels)
    local function place(across, along)
        return centre - across * scale, first + (top - along) * scale
    end
    ---Puts the train in its height, a little nearer the front
    local function settle()
        first = y + math.max((h - (top - low) * scale) * 0.4, 10)
    end
    settle()
    local noteW = (w - zone) / 2
    local sides = listWheelNotes(view, place)
    local isNoted = placeWheelNotes(view, sides[1], y, noteW, h) and placeWheelNotes(view, sides[2], y, noteW, h)
    if not isNoted then
        scale, centre, zone = math.min((h - 14) / (top - low), TRAIN_W * 0.24 / reach), x + TRAIN_W / 2, TRAIN_W
        settle()
        sides = listWheelNotes(view, place)
    end

    local used, wire = (top - low) * scale, view.reading.isRunning and fade(COLOR.green, 0.9) or COLOR.wireOff
    C.image("rms_LampGlow.glow", centre - zone * 1.05, first + used / 2, zone * 2.1, fade(COLOR.green, 0.16), used + 80)
    if not isNoted then
        rule(x + w / 2, nose, 1.5, y + 3 - nose, wire)
        rule(centre, y + 3, x + w / 2 - centre, 1.5, wire)
        rule(centre, y + 3, 1.5, first - y - 3, wire)
    else
        rule(centre, nose, 1.5, first - nose, wire)
    end
    drawTrain(view, place, scale, zone)
    rect(centre - 1, first, 2, used, fade(COLOR.green, view.reading.isRunning and 0.55 or 0.12))

    if isNoted then
        for index, notes in ipairs(sides) do
            local isLeft = index == 1
            local left = isLeft and x or x + w - noteW
            for _, note in ipairs(notes) do
                local color, lineY = fade(TONE_COLORS[note.tyre.tone], 0.85), note.top + note.head + 17.75
                local from, to = isLeft and left + noteW or left, isLeft and note.left - 2 or note.right + 2
                local bend = from + (isLeft and 8 or -8)
                drawWheelNote(view, left, note.top, noteW, note.tyre)
                C.line(from, lineY, bend, lineY, 1.5, color)
                C.line(bend, lineY, to, note.y, 1.5, color)
                rect(to - 3, note.y - 3, 6, 6, TONE_COLORS[note.tyre.tone], 3)
            end
        end
        return {}
    end
    -- the wheels too near the one before go without their key: the table has them all in order
    for index, notes in ipairs(sides) do
        local last = -math.huge
        for _, note in ipairs(notes) do
            if note.y - last >= SMALL then
                label(index == 1 and note.left - 4 or note.right + 4, note.y, note.tyre.key, SMALL, COLOR.label, index == 1 and RIGHT or LEFT)
                last = note.y
            end
        end
    end
    local tableW = w - TRAIN_W
    local lines = listWheelLines(view, tableW)
    local rest = RMS_DebugZones.cutWheelLines(lines, math.floor((h - 10) / (WHEEL_LINE * C.getMinScale())) - 1)
    local pitch = math.min((h - 10) / (#lines + 1), 22)
    local tableScale = math.min(pitch / WHEEL_LINE, 1)
    C.setScale(tableScale, x + w, y + 8)
    drawWheelTable(x + w - tableW / tableScale, y + 8, tableW / tableScale, lines, pitch / tableScale)
    C.setScale(1)
    return rest
end

---Draws a run of the implements attached: their greasing in a table, their other readings under their name
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param integer first first implement of the run
-- @param integer last last implement of the run
-- @param boolean? isContinued true for the run of another page, under its own title
-- @return float height height used
local function drawTools(view, x, y, w, first, last, isContinued)
    local top, reading = y, view.reading
    local places = {["points due"] = w - 246, ["late"] = w - 176, ["wears"] = w - 112, ["day worked"] = w}
    local heads = {}
    for _, tool in ipairs(reading.tools) do
        for _, entry in ipairs(tool.items) do
            heads[entry.label] = places[entry.label]
        end
    end
    if not isContinued then
        local headW = label(x, y + 9, "Attached", TEXT, COLOR.text, LEFT, true)
        if #reading.tools == 0 then
            label(x, y + 29, "none", 14, COLOR.text)
            return 39
        end
        local hitchW = label(x + headW + 14, y + 9, "hitch", 14, COLOR.label)
        label(x + headW + hitchW + 20, y + 9, reading.hitch, 14, view.getChangeColor("hitch", reading.hitch), LEFT, true)
    end
    for head, place in pairs(heads) do
        label(x + place, y + 9, head, NOTE, COLOR.dim, RIGHT)
    end
    y = y + 20
    for index = first, last do
        local tool, others = reading.tools[index], {}
        for _, entry in ipairs(tool.items) do
            if places[entry.label] ~= nil then
                label(x + places[entry.label], y + 9, entry.value, 14, entry.tone == TONE.ALERT and COLOR.orange or COLOR.text, RIGHT, true)
            else
                table.insert(others, entry)
            end
        end
        local lines = C.wrapWords(tool.name, #tool.items > #others and w - 318 or w, 14)
        writeLines(x, y, w, lines, 14, 17, COLOR.text)
        y = y + 2 + #lines * 17
        if #others > 0 then
            y = y + writeInline(view, x + 14, y, w - 14, others, "Tool" .. index, 17)
        end
    end
    return y - top
end

---Returns the zone of the implements the first page has no room for
-- @param table view window drawn
-- @param integer first first implement of the zone
-- @return table zone zone
function RMS_DebugZones.newToolZone(view, first)
    return {title = "Attached, continued", picture = "rms_Hud.picto_pto", state = STATE.IDLE, draw = function(x, y, w)
        return drawTools(view, x, y, w, first, #view.reading.tools, true)
    end}
end

---Returns the zone of the lines a long text has left over
-- @param string title title
-- @param table lines lines of the text
-- @param integer first first line of the zone
-- @return table zone zone
function RMS_DebugZones.newTextZone(title, lines, first)
    return {title = title, picture = "rms_Hud.picto_wrench", state = STATE.IDLE, draw = function(x, y, w)
        local top = y
        for index = first, #lines do
            y = y + writeLines(x, y, w, C.wrapWords(lines[index], w, TEXT), TEXT, 18, COLOR.text)
        end
        return y - top
    end}
end

---Writes a figure over its unit, its name above
-- @param float x left, or right of a figure aligned right (layout pixels)
-- @param float y top (layout pixels)
-- @param table entry item of the reading, its unit after its number
local function writeFigure(x, y, entry)
    local value, unit = entry.value:match("^(%S+) (.+)$")
    label(x, y + 7, entry.label, NOTE, COLOR.label)
    local width = label(x, y + 31, value, 29, COLOR.text, LEFT, true)
    label(x + width + 5, y + 35, unit, TEXT, COLOR.label)
end

local FOOT_H, TOOLS_MAX_H = 74, 260
RMS_DebugZones.GEAR_LINES = 2

---Draws the middle of the first page: speed and gear, the machine from above, its tools, where its power goes
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float top top (layout pixels)
-- @param float w width (layout pixels)
-- @param float low foot (layout pixels)
-- @param float nose y the line everything hangs on comes from (layout pixels)
-- @return table wheelLines lines of the wheel table without room
-- @return integer nextTool first implement without room
function RMS_DebugZones.drawCentre(view, x, top, w, low, nose)
    local motor = RMS_DebugReading.findRow(view.reading, "Drive", "Motor").items
    writeFigure(x, top + 2, motor[1])
    writeFigure(x + 128, top + 2, motor[2])
    local gear, gearW = motor[3], w / 2 - 24
    local gearLines, gearSize = C.fitLines(gear.value, 29, gearW, true)
    local gearY, gearColor = top + (#gearLines == 1 and 33 or 26), view.getChangeColor("gear", gear.value, true)
    view.gearLines = gearLines
    label(x + w, top + 9, gear.label, NOTE, COLOR.label, RIGHT)
    for index = 1, math.min(#gearLines, RMS_DebugZones.GEAR_LINES) do
        label(x + w, gearY + (index - 1) * (gearSize + 2), gearLines[index], gearSize, gearColor, RIGHT, true, gearW)
    end

    local toolCount = #view.reading.tools
    while C.measureOnly(drawTools, view, x, 0, w, 1, toolCount) > TOOLS_MAX_H do
        toolCount = toolCount - 1
    end
    local foot = low - C.measureOnly(drawTools, view, x, 0, w, 1, toolCount) - FOOT_H
    local rest = drawMachine(view, x, top + 48, w, foot - top - 60, nose)
    local y = foot + drawTools(view, x, foot, w, 1, toolCount) + 8

    local kept, given = motor[4], motor[5]
    local keptPower, givenPower = math.max(getNumber(kept.value), 0), math.max(getNumber(given.value), 0)
    local labelW = label(x, y + 9, kept.label, 14, COLOR.label)
    label(x + labelW + 7, y + 9, kept.value, TEXT, COLOR.text, LEFT, true)
    local valueW = label(x + w, y + 9, given.value, TEXT, COLOR.text, RIGHT, true)
    label(x + w - valueW - 7, y + 9, given.label, 14, COLOR.label, RIGHT)
    rect(x, y + 21, w, 6, COLOR.track, 3)
    if keptPower + givenPower > 0 then
        local cut = w * keptPower / (keptPower + givenPower)
        rect(x, y + 21, cut - (givenPower > 0 and 1 or 0), 6, COLOR.green, 3)
        rect(x + cut + 1, y + 21, w - cut - 1, 6, COLOR.blue, 3)
    end

    y = y + 36
    local load = RMS_DebugReading.findRow(view.reading, "Drive", "Load").items
    if #load == 1 then
        label(x, y + 9, "Load", TEXT, COLOR.text, LEFT, true)
        label(x + w, y + 9, load[1].value, TEXT, COLOR.text, RIGHT, true)
        return rest, toolCount + 1
    end
    local names, widths, spare = {}, {}, w - (#load - 1) * 16
    for index, entry in ipairs(load) do
        names[index] = index == 1 and "load " .. entry.label or entry.label
        widths[index] = measure(names[index], TEXT) + 48
        spare = spare - widths[index]
    end
    for index, entry in ipairs(load) do
        local width = widths[index] + spare / #load
        drawGauge(x, y, width, names[index], "", entry.value, getNumber(entry.value) / 100)
        x = x + width + 16
    end
    return rest, toolCount + 1
end

---Returns the colour of a wear cause, normal wear grey
-- @param integer cause index of the cause in the system shares
-- @return table color rgba color
local function getCauseColor(cause)
    return cause == 1 and COLOR.normal or C.CAUSE_COLORS[(cause - 2) % #C.CAUSE_COLORS + 1]
end

---Writes what wore a system, normal wear first
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table system system of the reading
-- @return float height height used
local function writeShares(x, y, w, system)
    local isShown = {}
    for _, part in ipairs(system.parts) do
        for _, entry in ipairs(part.causes) do
            isShown[entry.cause] = entry.cause > 1
        end
    end
    local left, middle = x, y + 9
    ---Writes an entry after the others, on the next line when it asks for more room
    -- @param string text text
    -- @param table? color colour of the square before it
    local function write(text, color)
        local lead = color ~= nil and 14 or 0
        local width = lead + measure(text, NOTE)
        if left > x and left + width > x + w then
            left, middle = x, middle + 17
        end
        if color ~= nil then
            rect(left, middle - 5, 9, 9, color, 2)
        end
        label(left + lead, middle, text, NOTE, color ~= nil and COLOR.label or COLOR.text)
        left = left + width + 12
    end
    write("wear taken " .. pct(system.wearTaken))
    local count = 0
    for index, share in ipairs(system.shares) do
        if share.share >= 0.005 or index == 1 and share.share > 0 or isShown[index] then
            write(share.name .. " " .. pct(share.share), getCauseColor(index))
            count = count + 1
        end
    end
    if count == 0 then
        write("no wear yet")
    end
    return middle + 13 - y
end

---Returns where the columns of the part lines stand, as wide as their texts ask
-- @param table reading reading
-- @param float w width of a line (layout pixels)
-- @return table columns right of the cover, left and width of the gauge (layout pixels)
function RMS_DebugZones.getPartColumns(reading, w)
    local coverW, wearW = 0, 52
    for _, system in ipairs(reading.systems) do
        for _, part in ipairs(system.parts) do
            coverW = math.max(coverW, part.cover ~= "" and measure(part.cover, NOTE) + 10 or 0)
            wearW = math.max(wearW, part.renewed ~= "" and measure(part.renewed, NOTE, true) + 10 or 0)
        end
    end
    return {cover = 202 + coverW, gauge = 212 + coverW, gaugeW = math.max(w - 278 - coverW - wearW, 0), hasRenewals = wearW > 52}
end

---Draws a system: its risk and wear under way, what wore it, then a line for each part
-- @param table view window drawn, with the columns of the part lines
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param table system system of the reading
-- @return float height height used
function RMS_DebugZones.drawParts(view, x, y, w, system)
    local top, pitch, columns = y, view.pitch, view.columns
    local tier = getRiskTier(system.risk)
    local risk = string.format("risk %s ×%.1f", tier[1], system.risk)
    local riskW = measure(risk, 14, true) + 16
    rect(x, y, riskW, 21, fade(tier[2], 0.22), 10.5)
    label(x + 8, y + 10.5, risk, 14, COLOR.text, LEFT, true)
    local wearing, wearingColor = getWearing(system, COLOR.label)
    label(x + riskW + 10, y + 10.5, system.wearing > 0 and "wearing " .. wearing or wearing, 14, wearingColor)
    label(x + w, y + 10.5, "normal " .. perHour(system.normal), 14, COLOR.dim, RIGHT)
    y = y + 28

    local total, left = 0, x
    for _, share in ipairs(system.shares) do
        total = total + share.share
    end
    rect(x, y, w, 5, COLOR.track, 2.5)
    for index, share in ipairs(system.shares) do
        local width = total > 0 and w * share.share / total or 0
        rect(left, y, width > 0 and math.max(width - 1, 1) or 0, 5, getCauseColor(index))
        left = left + width
    end
    y = y + 9
    y = y + writeShares(x, y, w, system)

    for index, part in ipairs(system.parts) do
        local middle, color, nameX = y + (pitch - 3) / 2, getPartColor(part), x + (part.strain and 19 or 8)
        local count = writeFitted(nameX, middle, part.name, 16, x + 206 - nameX, color or COLOR.text, LEFT, color ~= nil)
        local height = pitch + (count - 1) * (C.MIN_TEXT + 2)
        if index % 2 == 1 then
            rect(x, y - 1.5, w, height, COLOR.stripe)
        end
        local gauge, share = x + columns.gauge, columns.gaugeW * math.min(part.wear, 1)
        rect(gauge, middle - 5.5, columns.gaugeW, 11, COLOR.track)
        rect(gauge, middle - 5.5, share > 0 and math.max(share, 2) or 0, 11, fade(color or COLOR.bar, color ~= nil and 0.95 or 0.62))
        local causeX = gauge
        for _, cause in ipairs(part.causes) do
            local width = share * cause.share
            if cause.cause > 1 and width > 0.3 then
                rect(causeX, middle - 5.5, width, 11, getCauseColor(cause.cause))
            end
            causeX = causeX + width
        end
        if part.tick >= 0 then
            rect(gauge + columns.gaugeW * part.tick - 1, middle - 8.5, 2, 17, COLOR.tick)
        end
        if part.strain then
            rect(x + 8, middle - 3, 6, 6, COLOR.text, 3)
        end
        label(x + columns.cover, middle, part.cover, NOTE, COLOR.ok, RIGHT)
        local chance, chanceColor = getChance(part)
        label(x + w - 4, middle, chance, TEXT, chanceColor or COLOR.text, RIGHT, chanceColor ~= nil)
        local right, now, before, after = x + w - 66, pct(part.wear), part.renewed:match("^(.+) → (.+)$")
        if before == nil then
            label(right, middle, now, TEXT, COLOR.text, RIGHT, true)
        else
            -- of the two, the wear it has by now stands out
            local isFitted = now == after
            right = right - label(right, middle, after, NOTE, isFitted and COLOR.green or COLOR.dim, RIGHT, isFitted) - 4
            right = right - label(right, middle, "→", NOTE, COLOR.dim, RIGHT) - 4
            label(right, middle, before, NOTE, isFitted and COLOR.dim or COLOR.text, RIGHT, not isFitted)
        end
        y = y + height
    end
    return y - top - 3
end

---Lists the zones beside the parts: the service and the warranty
-- @param table view window drawn
-- @return table zones zones
function RMS_DebugZones.listServiceZones(view)
    local zones, covered = {}, 0
    for _, system in ipairs(view.reading.systems) do
        for _, part in ipairs(system.parts) do
            covered = covered + (part.cover ~= "" and 1 or 0)
        end
    end
    for _, group in ipairs(view.reading.machine) do
        if WITH_PARTS[group.title] then
            local isWarranty = group.title == "Warranty"
            table.insert(zones, {title = group.title, picture = isWarranty and "rms_Hud.reliability" or "rms_Hud.picto_serviceBook", state = STATE.IDLE,
                draw = function(x, y, w)
                    local height = drawRows(view, x, y, w, group)
                    if isWarranty then
                        height = height + writeItems(view, x, y + height, w, "",
                            {{label = "part covers", value = covered > 0 and string.format("%d, on their parts", covered) or "none"}}, "Covers")
                    end
                    return height
                end})
        end
    end
    return zones
end

---Writes what the lines of the parts say and the systems the machine has not, on two lines
-- @param table view window drawn
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
function RMS_DebugZones.drawPartsLegend(view, x, y, w)
    local legend, absent = view.reading.legend, view.reading.absent
    local left, middle = x + 70, y + 13
    rule(x, y - 2, w, 1, COLOR.line)
    rect(x, middle - 5.5, 58, 11, COLOR.track)
    rect(x, middle - 5.5, 26, 11, fade(COLOR.bar, 0.62))
    rect(x + 18, middle - 5.5, 8, 11, C.CAUSE_COLORS[1])
    rect(x + 42, middle - 8.5, 2, 17, COLOR.tick)
    local entries = {
        {string.format("bar: wear, full after %.0f h of play at the normal pace, coloured by what wore the part", legend.fullAfter)},
        {"white mark: 1 in 10 of its kind failed by then"},
        {string.format("last figure: chance of failing in the next %.0f h, yellow from 10 %%", legend.horizon)},
        {"first of each list: the most at risk"},
        {"risk: against the system new, as the inspection report"},
        {"worn beyond its normal rate right now", hasDot = true},
        {"worn", color = COLOR.orange}, {"failing", color = COLOR.red},
        {"cover: until the machine is that old, used: cover of a used part, parts only"}
    }
    if view.columns.hasRenewals then
        table.insert(entries, {"wear before → after the overhaul, bright: now"})
    end
    if #absent > 0 then
        table.insert(entries, {"not followed on this machine: " .. table.concat(absent, ", ")})
    end
    for _, entry in ipairs(entries) do
        local lead, isBold = entry.hasDot and 11 or 0, entry.color ~= nil
        local width = lead + measure(entry[1], NOTE, isBold)
        if left + width > x + w then
            left, middle = x, middle + 18
        end
        if entry.hasDot then
            rect(left, middle - 3, 6, 6, COLOR.text, 3)
        end
        label(left + lead, middle, entry[1], NOTE, entry.color or COLOR.label, LEFT, isBold, w)
        left = left + width + 24
    end
end
