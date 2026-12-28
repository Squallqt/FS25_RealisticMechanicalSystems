-- Copyright © 2026 Squallqt. All rights reserved.

---Debug window of a machine, drawn over the game while its player drives
RMS_DebugWindow = {}

local C, Zones = RMS_DebugCanvas, RMS_DebugZones
local COLOR, SEP = C.COLOR, C.SEP
local LEFT, CENTER, RIGHT = C.LEFT, C.CENTER, C.RIGHT
local label, measure, rect, rule, fade, writeFitted = C.label, C.measure, C.rect, C.rule, C.fade, C.writeFitted
local STATE, SIDE = RMS_DebugReading.STATE, Zones.SIDE

local REFRESH_MS = 500
local READING_LIFE_MS = 2 * REFRESH_MS
local VERSIONS = "RMS " .. g_modManager:getModByName(g_currentModName).version .. SEP .. "FS25 " .. g_gameVersionDisplay .. g_gameVersionDisplayExtra
local HISTORY_SIZE, HISTORY_STEP_MS = 75, 4000 -- five minutes
local CHANGE_MS = 3000

-- pixels of a 2560 x 1440 screen at interface scale 1
local FRAME = {x = 40, y = 172, w = 2480, h = 838}
local HEAD_H, PAD, GAP = 76, 18, 18
local BUS, TOP = FRAME.y + HEAD_H + 7, FRAME.y + HEAD_H + 16
local FOOT_PAD, HUD_GAP = 12, 12
local NAME_PX, NAME_W, NAME_LINES = 27, 540, 4
local COLUMN_W, CENTRE_W = 296, 560
local CENTRE_X = FRAME.x + PAD + 3 * (COLUMN_W + GAP)
local TITLE_H, BETWEEN, BETWEEN_MAX = 27, 15, 44
local PITCH_MIN, PITCH_MAX, PITCH_CURVES, PITCH_STEP = 17, 23, 22, 0.5
local CURVES_H, CURVES_GROWTH = 118, 90
local SCALE_STEP = 0.01
local MORE_COLUMNS, MORE_PITCH, MORE_ROOM_MIN, MORE_WHEELS_MIN = 5, 20, 200, 6
local PART_COLUMNS, PART_W, SERVICE_PITCH = 4, 502, 20
local PART_PITCH_MIN, PART_PITCH_MAX, PART_GAP, PART_GAP_MAX, LEGEND_H = 18, 27, 16, 42, 42

local COLUMNS = {}
for index = 1, 3 do
    local left, right = FRAME.x + PAD + (index - 1) * (COLUMN_W + GAP), CENTRE_X + CENTRE_W + GAP + (index - 1) * (COLUMN_W + GAP)
    COLUMNS[index] = {x = left, w = COLUMN_W, trunk = left + COLUMN_W + GAP / 2}
    COLUMNS[index + 3] = {x = right, w = COLUMN_W, trunk = right - GAP / 2}
end

local STATE_COLORS = {[STATE.IDLE] = COLOR.green, [STATE.RUNNING] = COLOR.green, [STATE.ALERT] = COLOR.orange, [STATE.CRITICAL] = COLOR.red}
local TAB = {LIVE = 1, PARTS = 2}
local TAB_NAMES = {"Live", "Parts"}

RMS_DebugWindow.isOpen = false
RMS_DebugWindow.tab, RMS_DebugWindow.page, RMS_DebugWindow.pageCount = TAB.LIVE, 1, 1
RMS_DebugWindow.refreshTime, RMS_DebugWindow.drawnLoop = -math.huge, -math.huge

---Returns the colour of a branch of the harness
-- @param integer state RMS_DebugReading.STATE
-- @param float alpha alpha once lit
-- @return table color rgba color
local function getWireColor(state, alpha)
    return state == STATE.IDLE and COLOR.wireOff or fade(STATE_COLORS[state], alpha)
end

---Draws the title of a zone and its branch of the harness
-- @param table zone zone
-- @param float x left (layout pixels)
-- @param float y top (layout pixels)
-- @param float w width (layout pixels)
-- @param float trunk x of the trunk of the harness beside the column (layout pixels)
-- @return table node where the branch ends and where the note cuts it (layout pixels, scale left out), and its state
local function drawTitle(zone, x, y, w, trunk)
    local middle, color, wire = y + 9, STATE_COLORS[zone.state], getWireColor(zone.state, 0.9)
    C.image(zone.picture, x - 2, middle, 23, color)
    local left, right = x + 36 + label(x + 27, middle, zone.title:upper(), 16, color, LEFT, true), x + w
    if zone.value ~= nil then
        right = right - 7 - label(right, middle, zone.value, 21, COLOR.text, RIGHT, true)
    end
    if zone.note ~= nil and zone.note ~= "" then
        right = right - 8 - label(right, middle, zone.note, 13, zone.value ~= nil and COLOR.label or COLOR.dim, RIGHT)
    end
    local ending = left
    if trunk > x + w then
        rule(left, middle - 0.75, right - left, 1.5, wire)
        rule(math.max(right, x + w), middle - 0.75, trunk - x - w, 1.5, wire)
    else
        ending = x - 5
        rule(trunk, middle - 0.75, ending - trunk, 1.5, wire)
        rule(left, middle - 0.75, right - left, 1.5, COLOR.wireOff)
    end
    local endX, nodeY = C.toPage(ending, middle)
    local noteLeft, noteRight = endX, endX
    if trunk > x + w then
        noteLeft, noteRight = C.toPage(right, middle), C.toPage(x + w, middle)
    end
    return {x = endX, y = nodeY, noteLeft = noteLeft, noteRight = noteRight, state = zone.state}
end

---Draws the harness: a line across, then a trunk down each column to its zones, lit as far as something runs
-- @param table branches x of each trunk and its nodes
-- @param float? source x of the machine it comes from (layout pixels), nil without one
local function drawHarness(branches, source)
    local first, last, isLit = math.huge, -math.huge, false
    for _, branch in ipairs(branches) do
        local trunk, nodes, litTo = branch.trunk, branch.nodes, BUS
        if #nodes > 0 then
            first, last = math.min(first, trunk), math.max(last, trunk)
            rule(trunk - 0.75, BUS, 1.5, nodes[#nodes].y - BUS, COLOR.wireOff)
            for _, node in ipairs(nodes) do
                litTo = node.state == STATE.RUNNING and node.y or litTo
            end
            rule(trunk - 0.75, BUS, 1.5, litTo - BUS, fade(COLOR.green, 0.6))
            for _, node in ipairs(nodes) do
                if node.state > STATE.RUNNING then
                    rule(trunk - 0.75, litTo, 1.5, node.y - litTo, getWireColor(node.state, 0.75))
                end
                rect(trunk - 3.5, node.y - 3.5, 7, 7, node.state == STATE.IDLE and COLOR.nodeOff or STATE_COLORS[node.state], 3.5)
                if source ~= nil and node.state ~= STATE.IDLE then
                    C.addPulse({source, BUS, trunk, BUS, trunk, node.y, node.noteRight, node.y, node.noteLeft, node.y, node.x, node.y},
                        STATE_COLORS[node.state], 4)
                end
            end
            isLit = isLit or litTo > BUS
        end
    end
    rule(first, BUS - 0.75, last - first, 1.5, isLit and fade(COLOR.green, 0.6) or COLOR.wireOff)
    if source ~= nil then
        rect(source - 5, BUS - 5, 10, 10, isLit and COLOR.green or COLOR.nodeOff, 5)
    end
end

---Writes a fact of the machine, as large as its room allows
-- @param float x left (layout pixels)
-- @param float y top of the header (layout pixels)
-- @param float w width (layout pixels)
-- @param table fact name and text
local function writeFact(x, y, w, fact)
    label(x, y + 18, fact[1]:upper(), 12, COLOR.label, LEFT, true)
    local size, items = 15, C.splitItems(fact[2])
    local lines = C.wrapItems(items, w, size)
    while #lines > 2 and size > C.MIN_TEXT do
        size = size - 0.5
        lines = C.wrapItems(items, w, size)
    end
    for index, line in ipairs(lines) do
        label(x, y + 37 + (index - 1) * (size + 4), line, size, COLOR.text, LEFT, false, w)
    end
end

---Draws the header: the machine, its life, the pages and the key that turns them
-- @param table view window drawn
local function drawHeader(view)
    local window, reading = RMS_DebugWindow, view.reading
    local x, y, right = FRAME.x + PAD, FRAME.y, FRAME.x + FRAME.w - PAD
    -- a name on several lines starts higher and pushes the kind down, what is left of it goes on a page of its own
    local lines, size = C.fitLines(reading.name, NAME_PX, NAME_W, true)
    local count = math.min(#lines, NAME_LINES)
    local nameY = count == 1 and 27 or math.max(28 - count * 6, 8)
    for index = 1, count do
        label(x, y + nameY + (index - 1) * (size + 2), lines[index], size, COLOR.text, LEFT, true, NAME_W)
    end
    writeFitted(x, y + math.max(52, nameY + count * 14), table.concat(reading.kind, SEP), 16, NAME_W, COLOR.label)
    local vitals = reading.vitals
    for index, vital in ipairs({{vitals.condition, "Condition"}, {vitals.lifeUsed, "Life used"}, {vitals.reliability, "Reliability"},
        {vitals.faults, "Faults so far"}}) do
        local middle = 583 + index * 94
        label(middle, y + 27, vital[1], 26, COLOR.text, CENTER, true)
        label(middle, y + 52, vital[2], 13, COLOR.label, CENTER)
    end
    for index, line in ipairs(vitals.faultsNote ~= "" and C.wrapWords(vitals.faultsNote, 104, 12) or {}) do
        label(1010, y + 7 + index * 15, line, 12, COLOR.label, LEFT, false, 104)
    end
    local left = 1130
    for index, w in ipairs({170, 330, 430}) do
        writeFact(left, y, w, reading.facts[index])
        left = left + w + 26
    end

    local parts, readings = 0, #reading.tyres + #reading.tools
    for _, system in ipairs(reading.systems) do
        parts = parts + #system.parts
    end
    for _, group in ipairs(reading.machine) do
        for _, row in ipairs(group.rows) do
            readings = readings + (row.label ~= "" and 1 or 0)
        end
    end
    local pillX, counts = right, {string.format("%d readings", readings), string.format("%d parts", parts)}
    for index = #TAB_NAMES, 1, -1 do
        local isShown = window.tab == index
        local name = TAB_NAMES[index]
        if isShown and window.pageCount > 1 then
            name = string.format("%s %d of %d", name, window.page, window.pageCount)
        end
        local nameW = measure(name, 16, true)
        local w = nameW + measure(counts[index], 13) + 38
        pillX = pillX - w
        rect(pillX, y + 11, w, 29, isShown and COLOR.green or COLOR.chip, 14.5)
        label(pillX + 15, y + 25.5, name, 16, isShown and COLOR.dark or COLOR.text, LEFT, true)
        label(pillX + 23 + nameW, y + 26, counts[index], 13, isShown and COLOR.dark or COLOR.text)
        pillX = pillX - 8
    end
    local step = window.page < window.pageCount and "next page" or window.tab == TAB.LIVE and "parts" or "close"
    local hints = C.splitItems(VERSIONS)
    table.insert(hints, 1, RMS_Utils.getPrimaryKeyboardInputText("RMS_TOGGLE_DEBUG_WINDOW", "Alt Gr + F5") .. "  " .. step)
    hints = C.wrapItems(hints, 380, 13)
    for index, line in ipairs(hints) do
        label(right, y + (#hints == 1 and 56 or 37 + index * 14), line, 13, COLOR.label, RIGHT, false, 380)
    end

    -- its life runs under its name
    rect(FRAME.x, y + HEAD_H - 3, FRAME.w, 3, COLOR.track)
    rect(FRAME.x, y + HEAD_H - 3, FRAME.w * math.min(tonumber(vitals.lifeUsed:match("%d+")) / 100, 1), 3, COLOR.green)
end

---Returns the top of the speed meter of the game and of the cards of RMS
-- @param table? vehicle vehicle
-- @return float top top (screen)
local function getMeterTop(vehicle)
    local hud = g_currentMission.hud
    local _, top = hud.fillLevelsDisplay:getPosition()
    if hud.speedMeter:getVisible() then
        top = top + hud.fillLevelsDisplay.offsetY
    end
    return top + RMS_Hud.getSpeedMeterLift(vehicle)
end

---Returns the foot of the window, higher once the player enlarges the speed meter of the game
-- @param table? vehicle vehicle
-- @return float foot foot (layout pixels)
local function getFoot(vehicle)
    local _, meterY = C.fromScreen(0, getMeterTop(vehicle))
    return math.min(FRAME.y + FRAME.h, meterY - HUD_GAP)
end

---Returns where the window has to leave room for the fill levels of the game, a box each above its speed meter
-- @param table view window drawn
-- @return float left left (layout pixels), math.huge when none of them reaches the window
-- @return float top top (layout pixels), math.huge when none of them reaches the window
local function getFillLevelsCorner(view)
    local vehicle, display = view.vehicle, g_currentMission.hud.fillLevelsDisplay
    local seen, count = {}, 0
    vehicle:getFillLevelInformation({addFillLevel = function(_, fillType, _, _, _, _, typeId, _, infoText)
        local key = string.format("%s|%s|%s", tostring(fillType), tostring(typeId), tostring(infoText))
        if not seen[key] then
            seen[key], count = true, count + 1
        end
    end})
    local left, top = C.fromScreen(display:getPosition() - display.bgTotalWidth,
        getMeterTop(vehicle) + count * (display.bgScale.height + display.boxOffsetY))
    left, top = left - HUD_GAP, top - HUD_GAP
    if count == 0 or left >= FRAME.x + FRAME.w or top >= view.low then
        return math.huge, math.huge
    end
    return left, top
end

---Returns the height zones take in a column at a line pitch, their titles and the space between them with it
-- @param table entries zones of the column, with the height they ask for: fixed, and by the line pitch
-- @param float pitch height of a line (layout pixels)
-- @return float height height (layout pixels)
local function getHeight(entries, pitch)
    local height = #entries * (TITLE_H + BETWEEN) - BETWEEN
    for _, entry in ipairs(entries) do
        height = height + entry.fixed + entry.lines * pitch
    end
    return height
end

---Tells whether each column holds its zones
-- @param table columns zones of each column
-- @param table rooms height of each column (layout pixels)
-- @param float pitch height of a line (layout pixels)
-- @param float scale scale of the columns
-- @return boolean isWhole true when each one does
local function getIsWhole(columns, rooms, pitch, scale)
    for index, column in ipairs(columns) do
        if getHeight(column, pitch) > rooms[index] / scale then
            return false
        end
    end
    return true
end

---Shares the zones of a side between its columns: each in its usual one, or as few of them moved as can be once one does not hold
-- @param table entries zones of the side, with their usual column
-- @param table rooms height of its three columns (layout pixels)
-- @return table columns zones of each column
-- @return boolean isWhole true when each column holds at its closest lines
local function arrange(entries, rooms)
    local places = {}
    ---Returns how much the columns lack, and how high the tallest is
    -- @return float overflow height lacking in the worst column (layout pixels)
    -- @return float tallest height of the tallest column (layout pixels)
    local function read()
        local heights, overflow, tallest = {-BETWEEN, -BETWEEN, -BETWEEN}, 0, 0
        for index, entry in ipairs(entries) do
            heights[places[index]] = heights[places[index]] + TITLE_H + BETWEEN + entry.fixed + entry.lines * PITCH_MIN
        end
        for column, height in ipairs(heights) do
            overflow, tallest = math.max(overflow, height - rooms[column]), math.max(tallest, height)
        end
        return overflow, tallest
    end
    for index, entry in ipairs(entries) do
        places[index] = entry.column
    end
    local best, overflow = table.clone(places), read()
    if overflow > 0 then
        local bestMoves, bestTallest = 0, 0
        for share = 0, 3 ^ #entries - 1 do
            local moves, digits = 0, share
            for index, entry in ipairs(entries) do
                places[index] = digits % 3 + 1
                digits = math.floor(digits / 3)
                moves = moves + (places[index] ~= entry.column and 1 or 0)
            end
            local lack, tallest = read()
            if lack < overflow or lack == overflow and (moves < bestMoves or moves == bestMoves and tallest < bestTallest) then
                best, overflow, bestMoves, bestTallest = table.clone(places), lack, moves, tallest
            end
        end
    end
    local columns = {{}, {}, {}}
    for index, entry in ipairs(entries) do
        table.insert(columns[best[index]], entry)
    end
    return columns, overflow <= 0
end

---Shares the faults between the room the zones leave, from the last column to the first
-- @param table columns zones of each column
-- @param table rooms height of each column (layout pixels)
-- @param table faults height of each fault (layout pixels)
-- @param float pitch height of a line (layout pixels)
-- @param float scale scale of the columns
-- @return table runs first and last fault, column and height of each run
-- @return integer nextFault first fault without room
local function shareFaults(columns, rooms, faults, pitch, scale)
    local runs, first = {}, 1
    for column = #columns, 1, -1 do
        local note = first == 1 and Zones.FAULTS_NOTE_H or 0
        local free = rooms[column] / scale - getHeight(columns[column], pitch) - BETWEEN - TITLE_H + Zones.FAULT_GAP - note
        local last, used = first - 1, 0
        while last < #faults and used + faults[last + 1] <= free do
            last = last + 1
            used = used + faults[last]
        end
        if last >= first then
            table.insert(runs, {column = column, first = first, last = last, fixed = used + note - Zones.FAULT_GAP, lines = 0})
            first = last + 1
        end
    end
    return runs, first
end

---Settles the lines, the scale and the spaces of each column
-- @param table columns zones of each column
-- @param table rooms height of each column (layout pixels)
-- @param table runs runs of faults to add to them
-- @param float? pitch height of a line everywhere (layout pixels), the largest that holds in each column when nil
-- @param float scale scale of the columns
-- @return table plan columns, and the zones and faults without room
local function newPlan(columns, rooms, runs, pitch, scale)
    local plan = {columns = {}, more = {}}
    for _, run in ipairs(runs) do
        table.insert(columns[run.column], run)
    end
    for index, entries in ipairs(columns) do
        local room, lines, curves = rooms[index] / scale, pitch, nil
        for _, entry in ipairs(entries) do
            curves = entry.isCurves and entry or curves
        end
        if lines == nil then
            local fixed = getHeight(entries, 0)
            local perLine = getHeight(entries, 1) - fixed
            lines = perLine > 0 and math.floor((room - fixed) / perLine / PITCH_STEP) * PITCH_STEP or PITCH_MAX
            lines = math.clamp(lines, PITCH_MIN, curves ~= nil and PITCH_CURVES or PITCH_MAX)
        end
        local spare, growth = math.max(room - getHeight(entries, lines), 0), 0
        if curves ~= nil then
            growth = math.min(spare, CURVES_GROWTH)
        end
        for _, entry in ipairs(entries) do
            entry.height = entry.fixed + entry.lines * lines + (entry == curves and growth or 0)
        end
        plan.columns[index] = {entries = entries, pitch = lines, scale = scale, curveH = CURVES_H + growth,
            between = math.min(BETWEEN + (spare - growth) / math.max(#entries - 1, 1), BETWEEN_MAX)}
    end
    return plan
end

---Makes the zones and the faults hold: closer lines, zones in other columns, the curves given up, a smaller text, then another page
-- @param table entries zones of the first page, with their side, usual column and height
-- @param table faults height of each fault (layout pixels)
-- @param table rooms height of each column (layout pixels)
-- @return table plan plan of the page
local function makePlan(entries, faults, rooms)
    local wholeFaults = {title = "Faults", side = SIDE.RIGHT, column = 3, first = 1, last = #faults, fixed = 20, lines = 0}
    if #faults > 0 then
        wholeFaults.fixed = Zones.FAULTS_NOTE_H - Zones.FAULT_GAP
        for _, height in ipairs(faults) do
            wholeFaults.fixed = wholeFaults.fixed + height
        end
    end
    local columns
    for _, hasCurves in ipairs({true, false}) do
        ---Shares the zones of a side
        -- @param integer side SIDE.LEFT or SIDE.RIGHT
        -- @param boolean hasFaults true with all the faults under one title
        -- @return table columns zones of each column of the side
        -- @return boolean isWhole true when each column holds at its closest lines
        local function arrangeSide(side, hasFaults)
            local chosen, offset = {}, side == SIDE.LEFT and 0 or 3
            for _, entry in ipairs(entries) do
                if entry.side == side and (hasCurves or not entry.isCurves) then
                    table.insert(chosen, entry)
                end
            end
            if hasFaults then
                table.insert(chosen, wholeFaults)
            end
            return arrange(chosen, {rooms[offset + 1], rooms[offset + 2], rooms[offset + 3]})
        end
        local left, isLeftWhole = arrangeSide(SIDE.LEFT, false)
        local right, isRightWhole = arrangeSide(SIDE.RIGHT, true)
        if isLeftWhole and isRightWhole then
            return newPlan({left[1], left[2], left[3], right[1], right[2], right[3]}, rooms, {}, nil, 1)
        end
        if #faults > 0 then
            right, isRightWhole = arrangeSide(SIDE.RIGHT, false)
        end
        columns = {left[1], left[2], left[3], right[1], right[2], right[3]}
        if isLeftWhole and isRightWhole then
            for pitch = PITCH_MAX, PITCH_MIN, -PITCH_STEP do
                local runs, nextFault = shareFaults(columns, rooms, faults, pitch, 1)
                if nextFault > #faults and getIsWhole(columns, rooms, pitch, 1) then
                    return newPlan(columns, rooms, runs, pitch, 1)
                end
            end
        end
    end

    local minScale, runs, nextFault = C.getMinScale(), nil, nil
    for step = 1, math.ceil((1 - minScale) / SCALE_STEP) do
        local scale = math.max(1 - step * SCALE_STEP, minScale)
        runs, nextFault = shareFaults(columns, rooms, faults, PITCH_MIN, scale)
        if nextFault > #faults and getIsWhole(columns, rooms, PITCH_MIN, scale) then
            return newPlan(columns, rooms, runs, PITCH_MIN, scale)
        end
    end
    local more = {}
    for index = #columns, 1, -1 do
        while #columns[index] > 0 and getHeight(columns[index], PITCH_MIN) > rooms[index] / minScale do
            table.insert(more, 1, table.remove(columns[index]))
        end
    end
    runs, nextFault = shareFaults(columns, rooms, faults, PITCH_MIN, minScale)
    local plan = newPlan(columns, rooms, runs, PITCH_MIN, minScale)
    plan.more, plan.nextFault = more, nextFault
    return plan
end

local kept = {} -- what a layout keeps for the next one, so that nothing jumps

---Returns the zone of an entry of a plan
-- @param table view window drawn
-- @param table zones zones by title
-- @param table entry entry of the plan
-- @return table zone zone, a run of the faults when the entry names its first one
local function getZone(view, zones, entry)
    return entry.first ~= nil and Zones.newFaultZone(view, entry.first, entry.last) or zones[entry.title]
end

---Lays what the first page has no room for on pages of their own
-- @param table view window drawn
-- @param table plan plan of the first page
-- @param table zones zones by title
-- @param table wheelLines lines of the wheel table without room
-- @param integer nextTool first implement without room
-- @return table pages zones of each page with their place, none when all of them hold on the first one
local function listMorePages(view, plan, zones, wheelLines, nextTool)
    local faults, first = view.reading.faults, plan.nextFault or math.huge
    local pages, column, y = {}, MORE_COLUMNS, TOP
    local nameLines, texts = C.fitLines(view.reading.name, NAME_PX, NAME_W, true), {}
    if #nameLines > NAME_LINES then
        table.insert(texts, Zones.newTextZone("Name, continued", nameLines, NAME_LINES + 1))
    end
    if #view.gearLines > Zones.GEAR_LINES then
        table.insert(texts, Zones.newTextZone("Gear, continued", view.gearLines, Zones.GEAR_LINES + 1))
    end
    if #texts == 0 and #plan.more == 0 and #wheelLines == 0 and nextTool > #view.reading.tools and first > #faults then
        return pages
    end
    local w = (FRAME.w - 2 * PAD - (MORE_COLUMNS - 1) * GAP) / MORE_COLUMNS
    -- the last column stands over the fill levels of the game
    local lowest, columnCount = TOP + kept.limited, kept.limited < MORE_ROOM_MIN and MORE_COLUMNS - 1 or MORE_COLUMNS
    ---Returns the room left in the column under way, a title left out
    -- @return float room height (layout pixels)
    local function getRoom()
        return (column == MORE_COLUMNS and lowest or view.low) - y - TITLE_H
    end
    ---Goes to the top of the next column, of another page after the last one
    local function turn()
        column, y = column + 1, TOP
        if column > columnCount then
            column = 1
            table.insert(pages, {})
        end
    end
    ---Adds a zone under the others, or in several columns when it is taller than one
    -- @param table zone zone
    local function add(zone)
        local height, from = C.measureOnly(zone.draw, 0, 0, w), 0
        if height > getRoom() and y > TOP then
            turn()
        end
        while from < height do
            local top = from
            local bottom = height - top > getRoom() and C.findCut(zone.draw, w, top, getRoom()) or height
            table.insert(pages[#pages], {x = FRAME.x + PAD + (column - 1) * (w + GAP), y = y, w = w,
                zone = {title = top == 0 and zone.title or zone.title:match("^[^,]+") .. ", continued", picture = zone.picture, state = zone.state, note = zone.note,
                    draw = function(left, y0, width)
                        C.setPart(y0, y0 + bottom - top)
                        zone.draw(left, y0 - top, width)
                        C.setPart()
                    end}})
            y, from = y + TITLE_H + bottom - top + BETWEEN, bottom
            if from < height then
                turn()
            end
        end
    end
    view.pitch, view.curveH = MORE_PITCH, CURVES_H
    turn()
    for _, zone in ipairs(texts) do
        add(zone)
    end
    for _, entry in ipairs(plan.more) do
        add(getZone(view, zones, entry))
    end
    if nextTool <= #view.reading.tools then
        add(Zones.newToolZone(view, nextTool))
    end
    while #wheelLines > 0 do
        local count, titles = math.floor(getRoom() / Zones.WHEEL_LINE) - 1, wheelLines[1].titles or {}
        if y > TOP and count < math.min(#titles + #wheelLines, math.max(#titles + 1, MORE_WHEELS_MIN)) then
            turn()
        else
            -- the vehicle of the first wheel is named again, where its name leaves room for a wheel
            for index = #titles < count and #titles or 0, 1, -1 do
                table.insert(wheelLines, 1, titles[index])
            end
            local rest = Zones.cutWheelLines(wheelLines, count)
            add(Zones.newWheelZone(wheelLines))
            wheelLines = rest
        end
    end
    while first <= #faults do
        local last, used = first - 1, (first == 1 and Zones.FAULTS_NOTE_H or 0) - Zones.FAULT_GAP
        while last < #faults do
            local height = C.measureOnly(Zones.drawFault, 0, 0, w, faults[last + 1])
            if used + height > getRoom() then
                break
            end
            last, used = last + 1, used + height
        end
        if last < first then
            turn()
        else
            add(Zones.newFaultZone(view, first, last))
            first = last + 1
        end
    end
    return pages
end

---Returns the zones of the first page with the most height each asked for since the machine and its faults are the same
-- @param table view window drawn
-- @param table zones zones of the first page
-- @return table entries zones to share between the columns
-- @return table faults height of each fault (layout pixels)
local function readNeeds(view, zones)
    local entries, faults, needs = {}, {}, kept.needs
    view.curveH = CURVES_H
    for index, zone in ipairs(zones) do
        view.pitch = PITCH_MIN
        local low = C.measureOnly(zone.draw, 0, 0, COLUMN_W)
        view.pitch = PITCH_MAX
        local lines = (C.measureOnly(zone.draw, 0, 0, COLUMN_W) - low) / (PITCH_MAX - PITCH_MIN)
        local need = needs[zone.title] or {fixed = 0, lines = 0}
        needs[zone.title] = {fixed = math.max(need.fixed, low - lines * PITCH_MIN), lines = math.max(need.lines, lines)}
        entries[index] = {title = zone.title, side = zone.side, column = zone.column, isCurves = zone.isCurves, fixed = needs[zone.title].fixed,
            lines = needs[zone.title].lines}
    end
    for index, fault in ipairs(view.reading.faults) do
        kept.faults[index] = math.max(kept.faults[index] or 0, (C.measureOnly(Zones.drawFault, 0, 0, COLUMN_W, fault)))
        faults[index] = kept.faults[index]
    end
    return entries, faults
end

---Draws the zones of the first page column by column, plugged to the machine
-- @param table view window drawn
-- @param table plan plan of the page
-- @param table zones zones by title
-- @return boolean isHeld true when each zone held in the height kept for it
local function drawColumns(view, plan, zones)
    local branches, isHeld = {}, true
    for index, place in ipairs(plan.columns) do
        local column, nodes, y = COLUMNS[index], {}, TOP
        view.pitch, view.curveH = place.pitch, place.curveH
        C.setScale(place.scale, column.x, TOP)
        for _, entry in ipairs(place.entries) do
            local zone, w = getZone(view, zones, entry), column.w / place.scale
            table.insert(nodes, drawTitle(zone, column.x, y, w, column.x + (column.trunk - column.x) / place.scale))
            isHeld = zone.draw(column.x, y + TITLE_H, w) <= entry.height + 0.5 and isHeld
            y = y + TITLE_H + entry.height + place.between
        end
        C.setScale(1)
        table.insert(branches, {trunk = column.trunk, nodes = nodes})
    end
    drawHarness(branches, CENTRE_X + CENTRE_W / 2)
    return isHeld
end

---Draws a page of what the machine lives
-- @param table view window drawn
-- @return boolean isHeld false when the page has to be laid out again, a zone having grown
local function drawLive(view)
    local window, zones, byTitle, titles = RMS_DebugWindow, Zones.listZones(view), {}, {}
    for index, zone in ipairs(zones) do
        byTitle[zone.title], titles[index] = zone, zone.title
    end
    local room = view.low - TOP
    local levelsLeft, levelsTop = getFillLevelsCorner(view)
    local limited = math.min(room, levelsTop - TOP)
    local key = table.concat(titles, "|") .. "|" .. #view.reading.faults
    if kept.key ~= key then
        kept.key, kept.needs, kept.faults, kept.plan = key, {}, {}, nil
    end
    if kept.plan == nil or kept.room ~= room or kept.limited ~= limited or kept.minScale ~= C.getMinScale() then
        local rooms, entries, faults = {}, readNeeds(view, zones)
        for index, column in ipairs(COLUMNS) do
            rooms[index] = column.x + column.w > levelsLeft and limited or room
        end
        kept.plan, kept.room, kept.limited, kept.minScale = makePlan(entries, faults, rooms), room, limited, C.getMinScale()
    end

    local plan, isFirst = kept.plan, window.page == 1
    local arguments = {view, CENTRE_X, TOP, CENTRE_W, view.low, BUS}
    local wheelLines, nextTool
    if isFirst then
        wheelLines, nextTool = Zones.drawCentre(unpack(arguments))
    else
        wheelLines, nextTool = C.measureOnly(Zones.drawCentre, unpack(arguments))
    end
    local pages = listMorePages(view, plan, byTitle, wheelLines, nextTool)
    window.pageCount = 1 + #pages
    if window.page > window.pageCount then
        window.page = window.pageCount
        return false
    end
    if isFirst then
        local isHeld = drawColumns(view, plan, byTitle)
        if not isHeld then
            kept.plan = nil
        end
        return isHeld
    end
    local branches = {}
    view.pitch, view.curveH = MORE_PITCH, CURVES_H
    for _, place in ipairs(pages[window.page - 1]) do
        local trunk = place.x - GAP / 2
        if #branches == 0 or branches[#branches].trunk ~= trunk then
            table.insert(branches, {trunk = trunk, nodes = {}})
        end
        table.insert(branches[#branches].nodes, drawTitle(place.zone, place.x, place.y, place.w, trunk))
        place.zone.draw(place.x, place.y + TITLE_H, place.w)
    end
    drawHarness(branches)
    return true
end

---Shares the systems between the columns of as few pages as can be, at the largest lines that hold
-- @param table blocks systems, then the zones without room beside them, with the height they ask for
-- @param float room height of a column (layout pixels)
-- @return table columns blocks of each column, page after page
-- @return float pitch height of a line (layout pixels)
local function shareParts(blocks, room)
    local ranked = table.clone(blocks)
    table.sort(ranked, function(a, b)
        if a.lines ~= b.lines then return a.lines > b.lines end
        return a.index < b.index
    end)
    local pageCount = 1
    while true do
        for pitch = PART_PITCH_MAX, PART_PITCH_MIN, -PITCH_STEP do
            local columns, isWhole = {}, true
            for index = 1, pageCount * PART_COLUMNS do
                columns[index] = {height = -PART_GAP}
            end
            for _, block in ipairs(ranked) do
                local shortest = columns[1]
                for _, column in ipairs(columns) do
                    shortest = column.height < shortest.height and column or shortest
                end
                table.insert(shortest, block)
                shortest.height = shortest.height + PART_GAP + TITLE_H + block.fixed + block.lines * pitch
                isWhole = isWhole and (shortest.height <= room or #shortest == 1)
            end
            if isWhole then
                for _, column in ipairs(columns) do
                    table.sort(column, function(a, b) return a.index < b.index end)
                end
                return columns, pitch
            end
        end
        pageCount = pageCount + 1
    end
end

---Settles the zones beside the parts: closer lines, a smaller text, then the last ones left for under the parts
-- @param table view window drawn
-- @param table zones zones beside the parts
-- @param float w width of their column (layout pixels)
-- @param float room height of their column (layout pixels)
-- @return integer count number of zones that hold
-- @return float pitch height of a line (layout pixels)
-- @return float scale scale of the column
local function fitService(view, zones, w, room)
    local pitch, scale, count, minScale = SERVICE_PITCH, 1, #zones, C.getMinScale()
    while true do
        view.pitch = pitch
        local height = -BETWEEN
        for index = 1, count do
            height = height + TITLE_H + BETWEEN + C.measureOnly(zones[index].draw, 0, 0, w / scale)
        end
        if count == 0 or height <= room / scale then
            return count, pitch, scale
        elseif pitch > PITCH_MIN then
            pitch = pitch - PITCH_STEP
        elseif scale > minScale then
            scale = math.max(scale - SCALE_STEP, minScale)
        else
            pitch, scale, count = SERVICE_PITCH, 1, count - 1
        end
    end
end

---Draws a page of the parts, the service and the warranty beside them
-- @param table view window drawn
local function drawPartPages(view)
    local window, reading = RMS_DebugWindow, view.reading
    local x, room = FRAME.x + PAD, view.low - TOP - LEGEND_H
    -- only the service stands over the fill levels, wider than its column once the player enlarges them
    local levelsLeft, levelsTop = getFillLevelsCorner(view)
    local partW = math.min(PART_W, (levelsLeft - x - (PART_COLUMNS - 1) * GAP) / PART_COLUMNS)
    local serviceX = x + PART_COLUMNS * (partW + GAP)
    local serviceW, serviceRoom = FRAME.x + FRAME.w - PAD - serviceX, math.min(view.low, levelsTop) - TOP
    view.columns = Zones.getPartColumns(reading, partW)
    local blocks = {}
    for index, system in ipairs(reading.systems) do
        view.pitch = PART_PITCH_MAX
        local zone = {title = system.name, picture = Zones.PICTURES[system.name], state = system.wearing > 0 and STATE.RUNNING or STATE.IDLE,
            value = string.format("%d %%", math.floor(system.condition * 100 + 0.5)), note = "condition", draw = function(left, top, w)
                return Zones.drawParts(view, left, top, w, system)
            end}
        blocks[index] = {index = index, zone = zone, lines = #system.parts,
            fixed = C.measureOnly(zone.draw, 0, 0, partW) - #system.parts * PART_PITCH_MAX}
    end
    local serviceZones = Zones.listServiceZones(view)
    local besideCount, servicePitch, serviceScale = fitService(view, serviceZones, serviceW, serviceRoom)
    view.pitch = SERVICE_PITCH
    for index = besideCount + 1, #serviceZones do
        table.insert(blocks, {index = #blocks + 1, zone = serviceZones[index], lines = 0, pitch = SERVICE_PITCH,
            fixed = C.measureOnly(serviceZones[index].draw, 0, 0, partW)})
    end
    local columns, pitch = shareParts(blocks, room)
    window.pageCount = #columns / PART_COLUMNS
    window.page = math.min(window.page, window.pageCount)

    local branches = {}
    for index = 1, PART_COLUMNS do
        local column, left, nodes = columns[(window.page - 1) * PART_COLUMNS + index], x + (index - 1) * (partW + GAP), {}
        local gap = math.min(PART_GAP + math.max(room - column.height, 0) / math.max(#column - 1, 1), PART_GAP_MAX)
        local top, trunk = TOP, left - GAP / 2
        for _, block in ipairs(column) do
            view.pitch = block.pitch or pitch
            table.insert(nodes, drawTitle(block.zone, left, top, partW, trunk))
            top = top + TITLE_H + block.zone.draw(left, top + TITLE_H, partW) + gap
        end
        table.insert(branches, {trunk = trunk, nodes = nodes})
    end
    local nodes, top = {}, TOP
    view.pitch = servicePitch
    C.setScale(serviceScale, serviceX, TOP)
    for index = 1, besideCount do
        table.insert(nodes, drawTitle(serviceZones[index], serviceX, top, serviceW / serviceScale, serviceX - GAP / 2 / serviceScale))
        top = top + TITLE_H + serviceZones[index].draw(serviceX, top + TITLE_H, serviceW / serviceScale) + BETWEEN
    end
    C.setScale(1)
    table.insert(branches, {trunk = serviceX - GAP / 2, nodes = nodes})
    drawHarness(branches)
    Zones.drawPartsLegend(view, x, TOP + room + 4, serviceX - GAP - x)
end

---Lays out the window for a reading
-- @param table? view reading, vehicle, train and history shown, nil until the server answers
-- @return table commands commands to draw each frame
-- @return table overflows texts wider than their room
function RMS_DebugWindow.layout(view)
    local isHeld = false
    for _ = 1, 3 do
        C.begin()
        local foot = getFoot(view ~= nil and view.vehicle or nil)
        rect(FRAME.x - 1.5, FRAME.y - 1.5, FRAME.w + 3, foot - FRAME.y + 3, COLOR.frame, 17)
        rect(FRAME.x, FRAME.y, FRAME.w, foot - FRAME.y, COLOR.panel, 16)
        C.rectTop(FRAME.x, FRAME.y, FRAME.w, HEAD_H, COLOR.head, 16)
        if view == nil then
            label(FRAME.x + PAD, FRAME.y + 27, "Waiting for the server", 27, COLOR.label, LEFT, true)
            return C.finish()
        end
        view.low = foot - FOOT_PAD
        if RMS_DebugWindow.tab == TAB.LIVE then
            isHeld = drawLive(view)
        else
            drawPartPages(view)
            isHeld = true
        end
        if isHeld then
            break
        end
    end
    drawHeader(view)
    return C.finish()
end

---Returns the reading of a machine, asked of the server on a client
-- @param table vehicle vehicle
-- @return table? reading reading, nil until the server answers
local function getReading(vehicle)
    if vehicle.isServer then
        return RMS_DebugReading.read(vehicle)
    end
    RMS_DebugReadingEvent.request(vehicle)
    local received = RMS_DebugReading.serverReading
    if received == nil or received.vehicle ~= vehicle or g_time - received.time > READING_LIFE_MS then
        return nil
    end
    return received.reading
end

---Adds what the machine lives to the last minutes, a step at a time
-- @param table history steps of the last minutes
-- @param table trace temperatures and load of the reading
local function addToHistory(history, trace)
    local slot = math.floor(g_time / HISTORY_STEP_MS)
    local step = history[#history]
    if step == nil or step.slot ~= slot then
        step = {slot = slot, load = 0, count = 0}
        table.insert(history, step)
    end
    step.engine, step.oil, step.count = trace.engine, trace.oil, step.count + 1
    step.load = step.load + (trace.load - step.load) / step.count
    while slot - history[1].slot >= HISTORY_SIZE do
        table.remove(history, 1)
    end
    for _, entry in ipairs(history) do
        entry.age = slot - entry.slot
    end
end

---Returns the colour of a value, lit a moment once its words change
-- @param string key place of the value in the window
-- @param string value value
-- @param boolean? isWhole true when its figures count too
-- @return table color rgba color
local function getChangeColor(key, value, isWhole)
    local words = isWhole and value or string.gsub(value, "[%d%.,%+%-]", "")
    local change = kept.changes[key]
    if change == nil then
        change = {words = words, time = -math.huge}
        kept.changes[key] = change
    elseif change.words ~= words then
        change.words, change.time = words, g_time
    end
    return g_time - change.time < CHANGE_MS and COLOR.green or COLOR.text
end

---Forgets what the last layouts kept once the player drives another machine
-- @param table? vehicle vehicle driven, nil on foot
function RMS_DebugWindow.follow(vehicle)
    if vehicle ~= nil and kept.vehicle ~= vehicle then
        kept = {vehicle = vehicle, changes = {}, history = {size = HISTORY_SIZE}}
        RMS_DebugWindow.refreshTime = -math.huge
    end
end

---Gathers what the window shows of a machine
-- @param table vehicle vehicle
-- @param table reading reading
-- @return table view reading, vehicle, train and history shown
function RMS_DebugWindow.newView(vehicle, reading)
    RMS_DebugWindow.follow(vehicle)
    addToHistory(kept.history, reading.trace)
    local tyres = {}
    for _, tyre in ipairs(reading.tyres) do
        tyres[tyre.vehicle] = tyres[tyre.vehicle] or {}
        tyres[tyre.vehicle][tyre.key] = tyre
    end
    return {vehicle = vehicle, reading = reading, train = Zones.readTrain(vehicle), history = kept.history, getChangeColor = getChangeColor,
        getTyre = function(id, key)
            return tyres[id] ~= nil and tyres[id][key] or nil
        end}
end

---Tells whether the window stays open
-- @return boolean isOpen true while it stays open
function RMS_DebugWindow.getIsOpen()
    return RMS_DebugWindow.isOpen
end

---Opens the window of this player on its first page, or closes it
-- @param boolean isOpen true to open it
function RMS_DebugWindow.setOpen(isOpen)
    local window = RMS_DebugWindow
    window.isOpen, window.tab, window.page, window.pageCount = isOpen, TAB.LIVE, 1, 1
    window.refreshTime, kept = -math.huge, {}
end

---Tells whether the window shows over a machine
-- @param table? vehicle vehicle
-- @return boolean isShown true when it shows
local function getIsShown(vehicle)
    local spec = vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems or nil
    return RMS_DebugWindow.isOpen and g_currentMission.isMasterUser and spec ~= nil and not spec.isUntracked
end

---
function RMS_DebugWindow.onToggleAction()
    if not g_currentMission.isMasterUser then
        return
    end
    local window = RMS_DebugWindow
    if not getIsShown(RMS_Main.hud.vehicle) then
        window.setOpen(not window.isOpen)
    elseif window.page < window.pageCount then
        window.page, window.commands = window.page + 1, nil
    elseif window.tab == TAB.LIVE then
        window.tab, window.page, window.pageCount, window.commands = TAB.PARTS, 1, 1, nil
    else
        window.setOpen(false)
    end
end

---
local function onRegisterGlobalPlayerActionEvents()
    local _, eventId = g_inputBinding:registerActionEvent(InputAction.RMS_TOGGLE_DEBUG_WINDOW, RMS_DebugWindow,
        RMS_DebugWindow.onToggleAction, false, true, false, true)
    g_inputBinding:setActionEventTextVisibility(eventId, false)
end
PlayerInputComponent.registerGlobalPlayerActionEvents = Utils.appendedFunction(PlayerInputComponent.registerGlobalPlayerActionEvents,
    onRegisterGlobalPlayerActionEvents)

---
local function getHelpVisible(help, superFunc)
    local isWindowDrawn = g_updateLoopIndex - RMS_DebugWindow.drawnLoop <= 1
    local isStateSaved = g_gui.currentGuiName == "ConstructionScreen"
    return superFunc(help) and (isStateSaved or not isWindowDrawn)
end
InputHelpDisplay.getVisible = Utils.overwrittenFunction(InputHelpDisplay.getVisible, getHelpVisible)

---Draws the window under the HUD of the machine driven, read again on its interval
-- @param table? vehicle vehicle driven
function RMS_DebugWindow.draw(vehicle)
    if not getIsShown(vehicle) then
        return
    end
    local window = RMS_DebugWindow
    window.drawnLoop = g_updateLoopIndex
    if g_time >= window.refreshTime then
        local reading = getReading(vehicle)
        window.view, window.commands = reading ~= nil and window.newView(vehicle, reading) or nil, nil
        window.refreshTime = g_time + REFRESH_MS
    end
    window.commands = window.commands or window.layout(window.view)
    C.render(window.commands)
end
