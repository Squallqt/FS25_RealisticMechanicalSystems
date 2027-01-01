-- Copyright © 2026 Squallqt. All rights reserved.

---Loops a hose may lie in from one of its ends to the other, of its own length and clear of what stands around, the most natural ones first
RMS_HoseWay = {}
local RMS_HoseWay_mt = Class(RMS_HoseWay)

local SETS = {
    { rings = 7, spacing = 0.0625, directions = 12, widths = { 1.2 }, pieces = 8, tries = 9 },
    { rings = 14, spacing = 0.0375, directions = 24, widths = { 0.7, 1.2, 1.8 }, pieces = 10, tries = 14 }
}
local PIECES_PER_METER = 2 -- of half a loop, by metre of hose
local LOOPS_AT_ONCE, WAYS_AT_ONCE = 12, 6 -- loops made and looked at in a frame
local MOST_WAYS = 6 -- free loops given of a set, all those of the last one while something is wrong with each
local GRAVITY = 9.81 -- m/s2
local CELL = 0.05 -- m between two places the ground is read at
local GROUND_ABOVE = 0.2 -- m under the lower end the ground is looked for from, before the clearance of the hose
local ROUND = 0.04 -- m over which a loop comes down onto the ground
local DEEPEST_SAG = 40 -- m
local LEAVING, LEAST_LEAVING = 0.3, 0.2 -- m a loop follows its fitting over, seen from the side and from above
local CLEARANCE, LIFT = 0.003, 0.012 -- m around a loop, off the ground it lies on
local CROSSING_HEIGHT = 0.08 -- m between two parts that cross
local NOTHING = 0.0001

---Returns the distance between two places
-- @param table x values x
-- @param table y values y
-- @param table z values z
-- @param integer first index of the first place
-- @param integer second index of the second place
-- @return float distance distance (m)
local function getDistance(x, y, z, first, second)
    return MathUtil.vector3Length(x[second] - x[first], y[second] - y[first], z[second] - z[first])
end

---Writes a coordinate of a Bézier curve
-- @param table values values it is written in
-- @param integer first index of its start
-- @param integer side 1 to go on upwards in the values, -1 downwards
-- @param float from start
-- @param float out place it leaves its start towards
-- @param float back place it comes to its end from
-- @param float to end
-- @param integer pieces number of pieces
local function bend(values, first, side, from, out, back, to, pieces)
    for piece = 0, pieces do
        local share = piece / pieces
        local rest = 1 - share
        values[first + piece * side] = rest * rest * rest * from + 3 * rest * rest * share * out + 3 * rest * share * share * back
            + share * share * share * to
    end
end

---Returns a height brought onto the ground, evenly where it comes close to it
-- @param float height height above the ground (m), under 0 below it
-- @return float height height above the ground (m)
local function land(height)
    if math.abs(height) > 10 * ROUND then
        return math.max(height, 0)
    end
    return ROUND * math.log(1 + math.exp(height / ROUND))
end

---Tells on which side of a line, seen from above, a place is
-- @param table x values x
-- @param table z values z
-- @param integer index index of the first place of the line, the next one being its second
-- @param integer place index of the place
-- @return float side above 0 on one side, under 0 on the other
local function getSide(x, z, index, place)
    local after = index + 1
    return (x[after] - x[index]) * (z[place] - z[index]) - (z[after] - z[index]) * (x[place] - x[index])
end

---Counts the times a line lies over itself
-- @param table x values x
-- @param table y values y
-- @param table z values z
-- @param integer count number of places
-- @return integer crossings number of crossings
function RMS_HoseWay.countCrossings(x, y, z, count)
    local crossings = 0
    for index = 1, count - 4 do
        for other = index + 3, count - 1 do
            if math.abs(y[other] - y[index]) < CROSSING_HEIGHT and getSide(x, z, index, other) * getSide(x, z, index, other + 1) < 0
                and getSide(x, z, other, index) * getSide(x, z, other, index + 1) < 0 then
                crossings = crossings + 1
            end
        end
    end
    return crossings
end

---Returns how sharply a line bends at a place
-- @param table x values x
-- @param table y values y
-- @param table z values z
-- @param integer index index of the place, neither the first one nor the last one
-- @return float radius radius of the bend (m)
-- @return float length length of line that bends so (m)
function RMS_HoseWay.getRadius(x, y, z, index)
    local before, after = index - 1, index + 1
    local first, second = getDistance(x, y, z, before, index), getDistance(x, y, z, index, after)
    local along = (x[index] - x[before]) * (x[after] - x[index]) + (y[index] - y[before]) * (y[after] - y[index])
        + (z[index] - z[before]) * (z[after] - z[index])
    local length = (first + second) / 2
    local turn = math.acos(math.clamp(along / math.max(first * second, NOTHING * NOTHING), -1, 1))
    return length / math.max(turn, NOTHING), length
end

---Creates the search of the loops of a hose between its ends as they are
-- @param table hose hose, the tyres around it read
-- @return table self instance of the search
function RMS_HoseWay.new(hose)
    local self = setmetatable({}, RMS_HoseWay_mt)
    self.hose, self.length, self.ends, self.grounds = hose, (hose.count - 1) * hose.step, {}, {}
    for index, fitting in ipairs(hose.fittings) do
        local x, y, z = localToWorld(fitting.node, 0, 0, fitting.place)
        local outX, outY, outZ = localDirectionToWorld(fitting.node, 0, 0, fitting.way)
        self.ends[index] = { x = x, y = y, z = z, outX = outX, outY = outY, outZ = outZ, machine = fitting.machine }
    end
    self:setSet(1)
    return self
end

---Starts a set of loops
-- @param integer set index of the set, past the last one for none
function RMS_HoseWay:setSet(set)
    self.set, self.ways, self.loop, self.looked, self.given = SETS[set], {}, 0, 0, 0
    self.setIndex = set
    if self.set ~= nil then
        self.loopCount = 1 + self.set.rings * self.set.directions * #self.set.widths
    end
end

---Tells whether the first set of loops is over
-- @return boolean isPast true once it is
function RMS_HoseWay:getIsPastFirstSet()
    return self.setIndex > 1
end

---Returns the height a hose lies at in a place
-- @param float x place x (world)
-- @param float z place z (world)
-- @return float height height of its axis (world)
function RMS_HoseWay:getGround(x, z)
    local column, row = math.floor(x / CELL + 0.5), math.floor(z / CELL + 0.5)
    local rows = self.grounds[column]
    if rows == nil then
        rows = {}
        self.grounds[column] = rows
    end
    if rows[row] == nil then
        rows[row] = RMS_Hose.getGroundHeight(column * CELL, math.min(self.ends[1].y, self.ends[2].y) - GROUND_ABOVE, row * CELL,
            self.hose.kind.diameter)
    end
    return rows[row]
end

---Draws a loop seen from above, from one end to the other through a place around their middle
-- @param float ring distance from their middle to that place (m), 0 for a straight line
-- @param float angle direction of that place (rad)
-- @param float width how wide it goes through it
-- @return table way loop: count, trace x and z, length along it and height of the ground at each place
function RMS_HoseWay:trace(ring, angle, width)
    local first, second = self.ends[1], self.ends[2]
    local pieces = math.max(self.set.pieces, math.ceil(self.length * PIECES_PER_METER))
    local gapX, gapZ = second.x - first.x, second.z - first.z
    local gap = math.max(MathUtil.vector2Length(gapX, gapZ), NOTHING)
    local middleX, middleZ = (first.x + second.x) / 2 + math.sin(angle) * ring, (first.z + second.z) / 2 + math.cos(angle) * ring
    local dirX, dirZ = gapX / gap, gapZ / gap
    if ring > 0 then
        dirX, dirZ = math.cos(angle), -math.sin(angle)
        if dirX * gapX + dirZ * gapZ < 0 then
            dirX, dirZ = -dirX, -dirZ
        end
    end
    local wide, out = math.max(ring * 0.55, gap * 0.2) * width, math.max(LEAST_LEAVING, ring * 0.3)
    dirX, dirZ = dirX * wide, dirZ * wide

    local way = { count = 2 * pieces + 1, traceX = {}, traceZ = {}, along = { 0 }, ground = {}, x = {}, y = {}, z = {} }
    bend(way.traceX, 1, 1, first.x, first.x + first.outX * out, middleX - dirX, middleX, pieces)
    bend(way.traceZ, 1, 1, first.z, first.z + first.outZ * out, middleZ - dirZ, middleZ, pieces)
    bend(way.traceX, pieces + 1, 1, middleX, middleX + dirX, second.x + second.outX * out, second.x, pieces)
    bend(way.traceZ, pieces + 1, 1, middleZ, middleZ + dirZ, second.z + second.outZ * out, second.z, pieces)
    for index = 1, way.count do
        local x, z = way.traceX[index], way.traceZ[index]
        way.ground[index] = self:getGround(x, z)
        if index > 1 then
            way.along[index] = way.along[index - 1] + MathUtil.vector2Length(x - way.traceX[index - 1], z - way.traceZ[index - 1])
        end
    end
    return way
end

---Has a loop leave an end the way its fitting goes
-- @param table way loop
-- @param integer first index of the end
-- @param integer side 1 from the first end, -1 from the second one
-- @param table fitting end
local function leave(way, first, side, fitting)
    local x, y, z, reach = way.x, way.y, way.z, math.min(LEAVING, way.along[way.count] / 3)
    local pieces, length = 0, 0
    while length < reach and pieces + 1 < way.count / 3 do
        pieces = pieces + 1
        length = length + getDistance(x, y, z, first + (pieces - 1) * side, first + pieces * side)
    end
    if pieces == 0 then
        return
    end
    local to = first + pieces * side
    local after = to + side
    local pull = math.max(length, MathUtil.vector3Length(x[to] - fitting.x, y[to] - fitting.y, z[to] - fitting.z)) / 3
    local share = pull / math.max(getDistance(x, y, z, to, after), NOTHING)
    bend(x, first, side, fitting.x, fitting.x + fitting.outX * pull, x[to] - (x[after] - x[to]) * share, x[to], pieces)
    bend(y, first, side, fitting.y, fitting.y + fitting.outY * pull, y[to] - (y[after] - y[to]) * share, y[to], pieces)
    bend(z, first, side, fitting.z, fitting.z + fitting.outZ * pull, z[to] - (z[after] - z[to]) * share, z[to], pieces)
end

---Hangs a loop between both ends, lying on the ground where it comes down to it
-- @param table way loop
-- @param float sag how deep it hangs, without the ground (m)
-- @return float length length of the loop (m)
function RMS_HoseWay:hang(way, sag)
    local x, y, z, count, first, second = way.x, way.y, way.z, way.count, self.ends[1], self.ends[2]
    local long = math.max(way.along[count], NOTHING)
    for index = 1, count do
        local share, ground = way.along[index] / long, way.ground[index]
        x[index], z[index] = way.traceX[index], way.traceZ[index]
        y[index] = ground + land(MathUtil.lerp(first.y, second.y, share) - 4 * sag * share * (1 - share) - ground)
    end
    leave(way, 1, 1, first)
    leave(way, count, -1, second)
    local length = 0
    for index = 2, count do
        length = length + getDistance(x, y, z, index - 1, index)
    end
    return length
end

---Makes a loop of the set, hung as deep as the length of the hose makes it, kept unless it cannot be or bends too sharply
-- @param integer loop index of the loop, from 0
function RMS_HoseWay:addLoop(loop)
    local set = self.set
    local rank, widthCount = math.max(loop - 1, 0), #set.widths
    local turn = math.floor(rank / widthCount)
    local ring = loop > 0 and (math.floor(turn / set.directions) + 1) * set.spacing * self.length or 0
    local way = self:trace(ring, 2 * math.pi * (turn % set.directions) / set.directions, set.widths[rank % widthCount + 1])
    if self:hang(way, 0) > self.length or self:hang(way, DEEPEST_SAG) < self.length then
        return
    end
    local low, high = 0, DEEPEST_SAG
    for _ = 1, set.tries do
        local middle = (low + high) / 2
        if self:hang(way, middle) > self.length then
            high = middle
        else
            low = middle
        end
    end
    self:hang(way, low)

    local x, y, z, kind, stiff, heavy = way.x, way.y, way.z, self.hose.kind, 0, 0
    for index = 2, way.count - 1 do
        local radius, length = RMS_HoseWay.getRadius(x, y, z, index)
        if radius < self.hose.leastBendRadius then
            return
        end
        stiff, heavy = stiff + length / (radius * radius), heavy + length * (y[index] - way.ground[index])
    end
    way.energy = kind.stiffness * stiff / 2 + kind.weight * GRAVITY * heavy
    table.insert(self.ways, way)
end

---Tells whether nothing stands on a loop, that does not lie over itself either
-- @param table way loop
-- @return boolean isFree true for a free one
function RMS_HoseWay:getIsFree(way)
    local x, y, z, hose = way.x, way.y, way.z, self.hose
    for index = 2, way.count - 2 do
        local after, machine = index + 1, nil
        for _, fitting in ipairs(self.ends) do
            if fitting.machine ~= nil
                and MathUtil.vector3Length(x[index] - fitting.x, y[index] - fitting.y, z[index] - fitting.z) < RMS_Hose.FREE_LENGTH then
                machine = fitting.machine
            end
        end
        local lift = math.min(y[index], y[after]) < math.max(way.ground[index], way.ground[after]) + LIFT and LIFT or 0
        if hose:getIsInTyre(x[index], y[index], z[index]) or hose:getIsTouched(x[index], y[index] + lift, z[index], x[after], y[after] + lift,
            z[after], hose.kind.diameter / 2 + CLEARANCE, machine) then
            return false
        end
    end
    return RMS_HoseWay.countCrossings(x, y, z, way.count) == 0
end

---Returns the places of the points of the hose along a loop, evenly apart
-- @param table way loop
-- @return table points x, y and z of each point
function RMS_HoseWay:getPoints(way)
    local x, y, z, count, length = way.x, way.y, way.z, self.hose.count, 0
    for index = 2, way.count do
        length = length + getDistance(x, y, z, index - 1, index)
    end
    local points = { x = { x[1] }, y = { y[1] }, z = { z[1] } }
    local step, from, point = length / (count - 1), 0, 1
    for index = 2, way.count do
        local before, part = index - 1, getDistance(x, y, z, index - 1, index)
        while point < count - 1 and point * step <= from + part do
            local share = (point * step - from) / part
            point = point + 1
            points.x[point], points.y[point], points.z[point] = MathUtil.vector3Lerp(x[before], y[before], z[before], x[index], y[index],
                z[index], share)
        end
        from = from + part
    end
    points.x[count], points.y[count], points.z[count] = x[way.count], y[way.count], z[way.count]
    return points
end

---Goes on with the search for a frame
-- @param boolean isAnyRight true once nothing but a bend is wrong with a loop given before
-- @return table? points places of the points of the next free loop, nil while it is looked for
-- @return boolean isOver true once none is left
function RMS_HoseWay:findNext(isAnyRight)
    if self.set == nil then
        return nil, true
    end
    if self.loop < self.loopCount then
        for _ = 1, math.min(LOOPS_AT_ONCE, self.loopCount - self.loop) do
            self:addLoop(self.loop)
            self.loop = self.loop + 1
        end
        if self.loop == self.loopCount then
            table.sort(self.ways, function(a, b) return a.energy < b.energy end)
        end
        return nil, false
    end
    for _ = 1, WAYS_AT_ONCE do
        self.looked = self.looked + 1
        local way = self.ways[self.looked]
        if way == nil or self.given >= MOST_WAYS and (isAnyRight or self.setIndex < #SETS) then
            self:setSet(self.setIndex + 1)
            return nil, false
        end
        if self:getIsFree(way) then
            self.given = self.given + 1
            return self:getPoints(way), false
        end
    end
    return nil, false
end
