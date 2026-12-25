-- Copyright © 2026 Squallqt. All rights reserved.

---Air hose of a hand tool, from its outlet to the hand
RMS_AirHose = {}
local RMS_AirHose_mt = Class(RMS_AirHose)

local modDirectory = g_currentModDirectory

local FILENAME = modDirectory .. "objects/tyreInflator/airHose.i3d"
local HALF_JOINTS = 60 -- joints of each half of the tube, the most the game takes: the last three of the first half also start the second one
local DIAMETER, WEIGHT, STIFFNESS = 0.015, 0.13, 0.08 -- m, kg/m, N m2
local VALUES = { "x", "y", "z", "oldX", "oldY", "oldZ", "lastX", "lastY", "lastZ", "ground", "groundX", "groundZ", "lift", "over",
    "isLying", "placeX", "placeY", "placeZ", "jointX", "jointY", "jointZ", "dirX", "dirY", "dirZ", "upX", "upY", "upZ", "freeTime",
    "lineX", "lineY", "lineZ", "passed", "pull", "speedX", "speedY", "speedZ", "partX", "partY", "partZ", "shownX", "shownY", "shownZ" }
local WALL_VALUES = { "index", "share", "x", "y", "z", "outX", "outY", "outZ" }
local PART, STEP_PARTS = 1000 / 300, 6 -- ms the hose moves by at once, whatever the frame rate, times it does between two looks at what stands in its way
local GRAVITY = 9.81 -- m/s2
local KEPT = 0.3 -- share of its speed a point keeps in a second
local SWING, RISE = 3, 1.5 -- m/s a point goes on at the most, sideways and upwards, besides the way of the player
local EVENED = 1 - math.exp(-PART / 47) -- share of the moves of its neighbours a point takes each time, 47 ms to go their way
local GIVE = 0.001 -- of the hose under a pull, against the weight of a point
local SLEEVE = 3 -- times the hose is stiffer in its fittings
local SHARPEST_BEND = math.rad(55) -- rad the hose turns by at a point at the most
local LED_POINTS, FIRST_LED_BEND, LED_BEND = 5, math.rad(35), math.rad(65) -- points a fitting leads at once, rad the hose turns by at it and at them
local FRICTION = 0.8 -- of the hose on the ground and on what it touches
local TOUCH = 0.01 -- m above the ground under which a point lies on it
local CLIMB = 0.06 -- m/s a point rises by where the hose goes over itself
local STILL, SLOWEST, REST_TIME = 0.0003, 0.018, 400 -- m, m/s, ms without a faster move after which the hose rests
local LAYING_STEPS = 34
local MOST_AWAY = 3 -- parts of a new hose that go away from the outlet before it falls
local FEWEST_MEANDERS, MOST_MEANDERS, SHARPEST_MEANDER = 2, 4, 2.6 -- the bends a new hose lies in, rad they turn at the most
local GROUND_MOVE, GROUND_SHARE = 0.03, 0.3 -- m a point moves before the ground under it is read again, share of its height above it
local TYRE_MARGIN, TYRE_HEIGHT = 0.07, 0.05 -- m, around a tyre, above its foot
local WAY_OUT = 0.6 -- m/s a point caught in a tyre leaves it by
local LYING = 0.5 -- share of the axle of a tyre that points up once it no longer stands
local WALL_MASK = CollisionFlag.VEHICLE + CollisionFlag.STATIC_OBJECT + CollisionFlag.BUILDING + CollisionFlag.DYNAMIC_OBJECT + CollisionFlag.TREE
local WALL_MARGIN, SAME_WALL = 0.02, 0.95 -- m, around what stands in the way, likeness of the directions out of one surface
local PLACES, SAME_PLACE = 3, 0.3 -- places of a part looked at, share of it between two that touch one surface
local OTHER_SIDE, NEAR_PLACE = -0.5, 0.7 -- likeness of the directions out of the two sides of something thin, parts between two places on it
local THIN, LIFT = 0.15, 0.05 -- m, thickest thing found between two places, way out of a surface it is looked at again from
local DEEPEST = 0.2 -- m past a surface from which the hose is no longer over it
local FLOOR = 0.7 -- how far up the direction out of a surface points for the hose to lie on it
local SHORT = 1.005 -- times its length a part is left at by its fitting
local TIGHT, NEAR_END = 1.01, 7.5 -- times its length the hose is pulled to once tight, m of reach from which it then comes off
local FREE_TIME = 350 -- ms the hose pulled tight around something goes through it for, nearer
local WALL_TIMES = 4 -- times a step gives the hose its length back and puts it out of what it touches
local TYRES_INTERVAL, REACH_INTERVAL = 500, 100 -- ms
local VEHICLE_REACH = 10 -- m, from the middle of a vehicle to its wheels
local GROUND_REACH, GROUND_CLEARANCE = 10, 0.3 -- m
local NOTHING = 0.0001
local MOST_SWING = 2 -- times the last swing of an arm the next one is guessed at the most
local BENT_PLACES = 4 -- places, two by point, the hose bends over behind a fitting

---Returns the height the hose lies at
-- @param float x place x (world)
-- @param float y height above the ground it is looked for from (world)
-- @param float z place z (world)
-- @return float height height of its axis (world)
local function getGroundHeight(x, y, z)
    local terrainHeight = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)
    local object, _, height = RaycastUtil.raycastClosest(x, math.max(y, terrainHeight) + GROUND_CLEARANCE, z, 0, -1, 0, GROUND_REACH,
        RMS_Utils.GROUND_MASK)
    return (object ~= nil and height or terrainHeight) + DIAMETER / 2
end

---Returns half of the length a tyre takes at a height
-- @param float radius radius of the tyre (m)
-- @param float height height above the ground (m)
-- @return float half half of the length, with the room around the tyre (m)
local function getHalfLength(radius, height)
    height = math.max(height, TYRE_HEIGHT)
    return math.sqrt(math.max(height * (2 * radius - height), 0)) + TYRE_MARGIN
end

---Returns the room the tyres of a wheel take on the ground
-- @param table wheel wheel
-- @return table? footprint middle, ground, radius and sides of the room, nil without a tyre standing on the ground
local function readFootprint(wheel)
    local x, y, z, dx, dz = nil, nil, nil, 0, 0
    local low, high, radius = math.huge, -math.huge, 0
    for _, visualWheel in ipairs(wheel.visualWheels) do
        local node = visualWheel:getTireNode()
        if node ~= nil then
            local tyreX, tyreY, tyreZ = getWorldTranslation(node)
            if x == nil then
                local axleX, axleY, axleZ = localDirectionToWorld(node, 1, 0, 0)
                if math.abs(axleY) > LYING then
                    return nil
                end
                local length = MathUtil.vector2Length(axleX, axleZ)
                x, y, z, dx, dz = tyreX, tyreY, tyreZ, axleX / length, axleZ / length
            end
            local place = (tyreX - x) * dx + (tyreZ - z) * dz
            low, high = math.min(low, place - visualWheel.width / 2), math.max(high, place + visualWheel.width / 2)
            radius = math.max(radius, visualWheel.radius)
        end
    end
    local ground = x ~= nil and getGroundHeight(x, y, z) or 0
    if x == nil or y - radius > ground + TYRE_HEIGHT then
        return nil
    end
    return { x = x + dx * (low + high) / 2, z = z + dz * (low + high) / 2, ground = ground, radius = radius, sides = {
        { x = dx, z = dz, half = (high - low) / 2 + TYRE_MARGIN },
        { x = -dz, z = dx, half = getHalfLength(radius, 0) }
    } }
end

---Returns where a place stands from the middle of a footprint, along its sides
-- @param table footprint footprint of a wheel
-- @param float x place x (world)
-- @param float z place z (world)
-- @return float across place along the axle (m)
-- @return float along place along the way the wheel rolls (m)
local function toFootprint(footprint, x, z)
    local dx, dz, first, second = x - footprint.x, z - footprint.z, footprint.sides[1], footprint.sides[2]
    return dx * first.x + dz * first.z, dx * second.x + dz * second.z
end

---Returns half of the length a tyre takes at a place
-- @param table footprint footprint of a wheel
-- @param float y height of the place (world)
-- @return float half half of the length (m), 0 over the tyre
local function getAlongHalf(footprint, y)
    local height = y - footprint.ground
    return height < 2 * footprint.radius and getHalfLength(footprint.radius, height) or 0
end

---Tells whether a place is in the room of a tyre
-- @param table footprint footprint of a wheel
-- @param float x place x (world)
-- @param float y place y (world)
-- @param float z place z (world)
-- @return boolean isIn true in it
local function getIsIn(footprint, x, y, z)
    local across, along = toFootprint(footprint, x, z)
    return math.abs(across) < footprint.sides[1].half and math.abs(along) < getAlongHalf(footprint, y)
end

---Reads a coordinate of the hose at its points and halfway between them, on the bend that goes through them and their neighbours
-- @param table values values at the points
-- @param table places values at the places, two by point
-- @param integer count number of points
local function halve(values, places, count)
    for index = 1, count do
        places[2 * index - 1] = values[index]
        if index < count then
            places[2 * index] = (9 * (values[index] + values[index + 1]) - values[index - 1] - values[index + 2]) / 16
        end
    end
end

---Returns where a joint of the tube goes for the tube to pass through its place: the game draws a bend outside of its joints
-- @param table places values of a coordinate at the places
-- @param integer index index of the place, not one of an end
-- @return float value value at the joint
local function drawBack(places, index)
    return (places[index - 1] + 4 * places[index] + places[index + 1]) / 6
end

---Returns a place of the hose, on a point or on the part between it and the next one
-- @param table x values x
-- @param table y values y
-- @param table z values z
-- @param integer index index of the point
-- @param float share share of the part from it, 0 on the point
-- @return float placeX place x
-- @return float placeY place y
-- @return float placeZ place z
local function getPlace(x, y, z, index, share)
    local rest, after = 1 - share, index + 1
    return x[index] * rest + x[after] * share, y[index] * rest + y[after] * share, z[index] * rest + z[after] * share
end

---Creates a hose, connected nowhere
-- @return table self instance of the hose
function RMS_AirHose.new()
    local self = setmetatable({}, RMS_AirHose_mt)
    local file, request = g_i3DManager:loadSharedI3DFile(FILENAME, false, false)
    local root = getChildAt(file, 0)
    local joints = getChildAt(root, 1)
    self.request, self.tube, self.plug, self.joints = request, getChildAt(root, 0), getChildAt(root, 2), {}
    for index = 1, getNumOfChildren(joints) do
        self.joints[index] = getChildAt(joints, 0)
        unlink(self.joints[index])
    end
    link(getRootNode(), self.tube)
    link(getRootNode(), self.plug)
    self.hand = createTransformGroup("airHoseHand")
    link(getRootNode(), self.hand)
    delete(file)
    setVisibility(self.tube, false)
    setVisibility(self.plug, false)

    self.halves = {}
    for index, first in ipairs({ 1, #self.joints - HALF_JOINTS + 1 }) do
        local joint = self.joints[first]
        self.halves[index] = { shape = getChildAt(self.tube, index - 1), joint = joint, start = select(3, getTranslation(joint)) }
    end
    self.count, self.step = (#self.joints - 1) / 2, select(3, getTranslation(self.joints[4]))
    self.bendShare = 1 / (6 + self.step ^ 4 * WEIGHT / STIFFNESS / (PART / 1000) ^ 2)
    for _, name in ipairs(VALUES) do
        self[name] = {}
    end
    self.near, self.nearFootprints = { count = 0 }, {}
    self.walls, self.otherWalls = { count = 0 }, { count = 0 }
    for _, name in ipairs(WALL_VALUES) do
        self.walls[name], self.otherWalls[name] = {}, {}
    end
    return self
end

---Deletes the hose
function RMS_AirHose:delete()
    self:disconnect()
    for _, joint in ipairs(self.joints) do
        delete(joint)
    end
    delete(self.hand)
    delete(self.plug)
    delete(self.tube)
    g_i3DManager:releaseSharedI3DFile(self.request)
end

---Hangs the hose between an outlet and the inlet of a tool, its last joint going with the hand
-- @param entityId outlet node of the outlet, the hose leaving along its z axis
-- @param entityId inlet node of the inlet, the hose coming along its z axis
-- @param boolean isPlugged true for an outlet the plug of the hose goes in, false where a head already holds it
-- @param table tool hand tool of the inlet
function RMS_AirHose:connect(outlet, inlet, isPlugged, tool)
    self:disconnect()
    self.outlet, self.inlet, self.isPlugged, self.tool, self.handTime = outlet, inlet, isPlugged, tool, nil
    self.start = isPlugged and select(3, getTranslation(getChildAt(self.plug, 0))) or 0
    setVisibility(self.plug, isPlugged)
    local lastJoint = self.joints[#self.joints]
    link(inlet, lastJoint)
    setTranslation(lastJoint, 0, 0, 0)

    self.fittings = { { node = outlet, place = self.start, index = 1, way = 1 }, { node = inlet, place = 0, index = self.count, way = -1 } }
    for _, fitting in ipairs(self.fittings) do
        self.x[fitting.index], self.y[fitting.index], self.z[fitting.index] = localToWorld(fitting.node, 0, 0, fitting.place)
    end
    self.tyresTime, self.reachTime, self.restTime, self.twist = 0, 0, 0, nil
    self.time, self.walkX, self.walkWay, self.walkRise = 0, nil, 0, 0
    self.walls.count, self.length, self.reach = 0, 0, 0
    self:readTyres()
    self:lay()
    for _ = 1, LAYING_STEPS do
        self:followEnds(1)
        self:move(STEP_PARTS, math.huge)
    end
    self:measure()
    self:draw()
    setVisibility(self.tube, true)
    -- the game moves the hand after a tool that was there first, and both before it
    g_currentMission:addUpdateable(self)
end

---Takes the hose away
function RMS_AirHose:disconnect()
    if self.outlet ~= nil then
        g_currentMission:removeUpdateable(self)
        self.outlet, self.inlet = nil, nil
        unlink(self.joints[#self.joints])
        setVisibility(self.tube, false)
        setVisibility(self.plug, false)
    end
end

---Returns how far the hose reaches, pulled tight between its ends around the tyres
-- @return float reach length (m)
function RMS_AirHose:getReach()
    return self.reach
end

---Reads the room the tyres near the outlet take on the ground
function RMS_AirHose:readTyres()
    self.footprints = {}
    local reach = RMS_Config.TYRES.AIR.HOSE_LENGTH
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if vehicle.spec_wheels ~= nil and vehicle.rootNode ~= nil and calcDistanceFrom(vehicle.rootNode, self.outlet) < reach + VEHICLE_REACH then
            for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
                if calcDistanceFrom(wheel.driveNode, self.outlet) < reach then
                    table.insert(self.footprints, readFootprint(wheel))
                end
            end
        end
    end
end

---Finds the points and the middles of the parts a tyre may hold in a step, not what hangs from a hand held against it
function RMS_AirHose:findNear()
    local near, x, y, z, count = self.near, self.x, self.y, self.z, self.count
    near.count = 0
    for _, footprint in ipairs(self.footprints) do
        local acrossReach, alongReach = footprint.sides[1].half + self.step, footprint.radius + self.step
        local isAtHand = getIsIn(footprint, x[count], y[count], z[count])
        for index = 2, count - 1 do
            local across, along = toFootprint(footprint, x[index], z[index])
            if math.abs(across) < acrossReach and math.abs(along) < alongReach and (self.isLying[index] or not isAtHand) then
                near.count = near.count + 1
                near[near.count], self.nearFootprints[near.count] = index, footprint
            end
        end
    end
end

---Keeps a place of the hose out of a tyre, on the side of it that it comes from
-- @param table footprint footprint of a wheel
-- @param integer index index of the point
-- @param float share share of the part from it, 0 on the point
-- @param float wayOut way a place caught in the tyre leaves it by (m)
-- @return boolean isIn true for a place that was in it
function RMS_AirHose:leaveTyre(footprint, index, share, wayOut)
    local x, y, z = getPlace(self.x, self.y, self.z, index, share)
    local across, along = toFootprint(footprint, x, z)
    local first, second, alongHalf = footprint.sides[1], footprint.sides[2], getAlongHalf(footprint, y)
    if math.abs(across) >= first.half or math.abs(along) >= alongHalf then
        return false
    end
    local oldX, _, oldZ = getPlace(self.oldX, self.oldY, self.oldZ, index, share)
    local oldAcross, oldAlong = toFootprint(footprint, oldX, oldZ)
    local acrossWay, alongWay = oldAcross < 0 and -1 or 1, oldAlong < 0 and -1 or 1
    local acrossRoom, alongRoom = first.half - across * acrossWay, alongHalf - along * alongWay
    local acrossGap, alongGap = math.abs(oldAcross) - first.half + TYRE_MARGIN, math.abs(oldAlong) - alongHalf + TYRE_MARGIN
    local acrossPush, alongPush = 0, 0
    if acrossRoom < TYRE_MARGIN and alongRoom < TYRE_MARGIN then
        -- the room is round at its corners
        local acrossOut, alongOut = TYRE_MARGIN - acrossRoom, TYRE_MARGIN - alongRoom
        local out = math.max(TYRE_MARGIN / MathUtil.vector2Length(acrossOut, alongOut) - 1, 0)
        acrossPush, alongPush = acrossOut * out, alongOut * out
    elseif acrossGap <= 0 and alongGap <= 0 then
        acrossPush = acrossRoom <= alongRoom and math.min(acrossRoom, wayOut) or 0
        alongPush = acrossRoom > alongRoom and math.min(alongRoom, wayOut) or 0
    elseif alongGap / math.max(math.abs(oldAlong - along), NOTHING) > acrossGap / math.max(math.abs(oldAcross - across), NOTHING) then
        -- it came in by the side it went through last
        alongPush = alongRoom
    else
        acrossPush = acrossRoom
    end
    acrossPush, alongPush = acrossPush * acrossWay, alongPush * alongWay
    local pushX, pushZ = first.x * acrossPush + second.x * alongPush, first.z * acrossPush + second.z * alongPush
    self:shift(index, share, pushX, 0, pushZ)
    if share == 0 then
        self.lastX[index], self.lastZ[index] = self.lastX[index] + pushX, self.lastZ[index] + pushZ
    end
    return true
end

---Keeps the hose out of the tyres
-- @param float wayOut way a place caught in a tyre leaves it by (m)
-- @return boolean hasMoved true once one held it
function RMS_AirHose:pushOut(wayOut)
    local near, hasMoved = self.near, false
    for pair = 1, near.count do
        local index, footprint = near[pair], self.nearFootprints[pair]
        hasMoved = self:leaveTyre(footprint, index, 0, wayOut) or hasMoved
        hasMoved = index < self.count - 1 and self:leaveTyre(footprint, index, 0.5, wayOut) or hasMoved
    end
    return hasMoved
end

---Reads where the hand holds the hose: the inlet in the view of its player, else where the arm swings it to, that the game only moves
-- after the hose
-- @param float dt time since the last frame (ms)
function RMS_AirHose:readHand(dt)
    local player, hand, inlet = self.tool:getCarryingPlayer(), self.inlet, self.inlet
    if player ~= nil and not (player:getForceHandToolFirstPerson() and player.camera.isFirstPerson) then
        local body = player.graphicsComponent.graphicsRootNode
        local x, y, z = localToLocal(inlet, body, 0, 0, 0)
        if self.handTime ~= nil then
            local share = 1 + math.min(dt / self.handTime, MOST_SWING)
            hand = self.hand
            setWorldTranslation(hand, localToWorld(body, MathUtil.vector3Lerp(self.handX, self.handY, self.handZ, x, y, z, share)))
            setWorldRotation(hand, getWorldRotation(inlet))
        end
        self.handX, self.handY, self.handZ, self.handTime = x, y, z, math.max(dt, 1)
    else
        self.handTime = nil
    end
    self.fittings[2].node = hand
end

---Reads where the fittings take the ends of the hose in a step
-- @param float share part of the way they made since that the step takes
-- @return boolean hasMoved true once one of them moved
function RMS_AirHose:followEnds(share)
    local hasMoved = false
    for _, fitting in ipairs(self.fittings) do
        local lastX, lastY, lastZ = self.x[fitting.index], self.y[fitting.index], self.z[fitting.index]
        local x, y, z = localToWorld(fitting.node, 0, 0, fitting.place)
        local outX, outY, outZ = localDirectionToWorld(fitting.node, 0, 0, self.step * fitting.way)
        if fitting.outX == nil or MathUtil.vector3Length(x - lastX, y - lastY, z - lastZ) > STILL
            or MathUtil.vector3Length(outX - fitting.outX, outY - fitting.outY, outZ - fitting.outZ) > STILL then
            fitting.x, fitting.y, fitting.z = MathUtil.vector3Lerp(lastX, lastY, lastZ, x, y, z, share)
            fitting.outX, fitting.outY, fitting.outZ = outX, outY, outZ
            hasMoved = true
        end
    end
    return hasMoved
end

---Reads the way of the player in a step, that the hose goes along with
-- @param float share part of the way made since that the step takes
function RMS_AirHose:followPlayer(share)
    local player = self.tool:getCarryingPlayer()
    local x, y, z = 0, 0, 0
    if player ~= nil then
        x, y, z = getWorldTranslation(player.rootNode)
    end
    if self.walkX ~= nil then
        self.walkWay, self.walkRise = MathUtil.vector2Length(x - self.walkX, z - self.walkZ) * share, math.max(y - self.walkY, 0) * share
        x, y, z = MathUtil.vector3Lerp(self.walkX, self.walkY, self.walkZ, x, y, z, share)
    end
    self.walkX, self.walkY, self.walkZ = x, y, z
end

---Puts the ends of the hose where a step takes their fittings, its bend going on evenly behind them for it to leave them straight
-- @param float share part of the way
function RMS_AirHose:hold(share)
    local x, y, z = self.x, self.y, self.z
    for _, fitting in ipairs(self.fittings) do
        local index, before, after = fitting.index, fitting.index - fitting.way, fitting.index + fitting.way
        x[index], y[index], z[index] = MathUtil.vector3Lerp(self.oldX[index], self.oldY[index], self.oldZ[index],
            fitting.x, fitting.y, fitting.z, share)
        x[before], y[before], z[before] = x[after] - 2 * fitting.outX, y[after] - 2 * fitting.outY, z[after] - 2 * fitting.outZ
    end
end

---Counts what stands in the way of a part of the hose
-- @param integer first first point
-- @param integer last last point
-- @return integer hits number of points in the room of a tyre and of parts with something on them
function RMS_AirHose:countHits(first, last)
    local x, y, z, hits = self.x, self.y, self.z, 0
    for index = first, last do
        for _, footprint in ipairs(self.footprints) do
            hits = getIsIn(footprint, x[index], y[index], z[index]) and hits + 1 or hits
        end
        local after = index + 1
        hits = self:getIsHit(x[index], y[index], z[index], x[after] - x[index], y[after] - y[index], z[after] - z[index], 0) and hits + 1 or hits
    end
    return hits
end

---Lays the whole hose between its ends: it hangs from both, what is left lies in bends on the ground
function RMS_AirHose:lay()
    local x, y, z, count, step = self.x, self.y, self.z, self.count, self.step
    local outX, outY, outZ, handX, handY, handZ = x[1], y[1], z[1], x[count], y[count], z[count]
    local outGround, handGround = getGroundHeight(outX, outY, outZ), getGroundHeight(handX, handY, handZ)
    local handCount = math.max(math.floor((handY - handGround) / step), 0)
    local awayX, _, awayZ = localDirectionToWorld(self.outlet, 0, 0, 1)
    local level = math.max(MathUtil.vector2Length(awayX, awayZ), NOTHING)
    awayX, awayZ = awayX / level, awayZ / level

    ---Lets the hose go away from the outlet, then fall
    -- @param integer away number of parts away
    -- @return integer fallCount number of points placed
    local function fall(away)
        local fallCount = away + math.max(math.floor((outY - outGround) / step), 0)
        for index = 1, fallCount do
            local out = math.min(index, away) * step
            x[1 + index], y[1 + index], z[1 + index] = outX + awayX * out, outY - math.max(index - away, 0) * step, outZ + awayZ * out
        end
        return fallCount
    end

    local fewestHits, bestAway = math.huge, nil
    for away = 1, MOST_AWAY do
        local hits = self:countHits(2, fall(away))
        if hits < fewestHits then
            fewestHits, bestAway = hits, away
        end
    end
    local outCount = fall(bestAway)
    local lying = count - 1 - outCount - handCount
    outX, outZ = x[1 + outCount], z[1 + outCount]
    local dx, dz = handX - outX, handZ - outZ
    local distance = MathUtil.vector2Length(dx, dz)
    if distance < step then
        local sideX, _, sideZ = localDirectionToWorld(self.inlet, 1, 0, 0)
        dx, dz, distance = sideX, sideZ, 0
    end
    local length = math.max(MathUtil.vector2Length(dx, dz), NOTHING)
    dx, dz = dx / length, dz / length

    ---Lays the part on the ground in bends, all on one side of its line
    -- @param integer bends number of bends
    -- @param float sharpness how far they turn (rad)
    -- @param integer? side side of the line, 1 or -1, nil to place no point
    -- @return float reach how far the hose goes along its line (m)
    local function meander(bends, sharpness, side)
        local along, across = 0, 0
        for index = 1, lying do
            local turn = sharpness * math.sin(2 * math.pi * bends * (index - 0.5) / lying)
            along, across = along + math.cos(turn) * step, across + math.sin(turn) * step
            if side ~= nil then
                local point = 1 + outCount + index
                x[point], z[point] = outX + dx * along - dz * across * side, outZ + dz * along + dx * across * side
                y[point] = MathUtil.lerp(outGround, handGround, index / lying)
            end
        end
        return along
    end

    -- the bends lie where the least stands in their way
    local bestBends, bestSharpness, bestSide = nil, nil, nil
    fewestHits = math.huge
    for bends = FEWEST_MEANDERS, MOST_MEANDERS do
        local low, high = 0, SHARPEST_MEANDER
        for _ = 1, 12 do
            local middle = (low + high) / 2
            if meander(bends, middle) > distance then
                low = middle
            else
                high = middle
            end
        end
        for side = -1, 1, 2 do
            meander(bends, low, side)
            local hits = self:countHits(2 + outCount, count - handCount - 1)
            if hits < fewestHits then
                fewestHits, bestBends, bestSharpness, bestSide = hits, bends, low, side
            end
        end
    end
    meander(bestBends, bestSharpness, bestSide)
    for index = 1, handCount do
        x[count - index], y[count - index], z[count - index] = handX, handY - index * step, handZ
    end
    for index = 1, count do
        self.lastX[index], self.lastY[index], self.lastZ[index] = x[index], y[index], z[index]
        self.ground[index], self.groundX[index], self.groundZ[index] = y[index], math.huge, math.huge
        self.lift[index], self.over[index] = 0, 0
        self.isLying[index], self.freeTime[index] = false, 0
    end
end

---Called by the game with what stands first in the way of a point, the ground being read from above
-- @param entityId object object hit
-- @param float x place x (world)
-- @param float y place y (world)
-- @param float z place z (world)
-- @param float distance way to it (m)
-- @param float nx direction out of its surface x
-- @param float ny direction out of its surface y
-- @param float nz direction out of its surface z
function RMS_AirHose:onWallHit(object, x, y, z, distance, nx, ny, nz)
    if ny < FLOOR or getRigidBodyType(object) ~= RigidBodyType.STATIC then
        self.hasHit, self.hitX, self.hitY, self.hitZ, self.hitWay, self.outX, self.outY, self.outZ = true, x, y, z, distance, nx, ny, nz
    end
end

---Tells whether something stands on a way, its place and the direction out of its surface being kept
-- @param float x start x (world)
-- @param float y start y (world)
-- @param float z start z (world)
-- @param float dx way x (m)
-- @param float dy way y (m)
-- @param float dz way z (m)
-- @param float further way looked at past its end (m)
-- @return boolean isHit true with something on it
function RMS_AirHose:getIsHit(x, y, z, dx, dy, dz, further)
    local way = math.sqrt(dx * dx + dy * dy + dz * dz)
    self.hasHit = false
    if way > NOTHING then
        raycastClosest(x, y, z, dx / way, dy / way, dz / way, way + further, "onWallHit", self, WALL_MASK)
    end
    return self.hasHit
end

---Moves a place of the hose, on a point or on the part between it and the next one
-- @param integer index index of the point
-- @param float share share of the part from it, 0 on the point
-- @param float dx move x (m)
-- @param float dy move y (m)
-- @param float dz move z (m)
function RMS_AirHose:shift(index, share, dx, dy, dz)
    local x, y, z, rest, after = self.x, self.y, self.z, 1 - share, index + 1
    local weight = 1 / (rest * rest + share * share)
    dx, dy, dz = dx * weight, dy * weight, dz * weight
    x[index], y[index], z[index] = x[index] + dx * rest, y[index] + dy * rest, z[index] + dz * rest
    if share > 0 then
        x[after], y[after], z[after] = x[after] + dx * share, y[after] + dy * share, z[after] + dz * share
    end
end

---Tells whether the hose already touches, near a place, the other side of the surface hit last
-- @param table walls surfaces touched
-- @param integer index index of the point
-- @param float share share of the part from it, 0 on the point
-- @return boolean isOtherSide true when it does
function RMS_AirHose:getIsOtherSide(walls, index, share)
    for wall = 1, walls.count do
        if math.abs(walls.index[wall] + walls.share[wall] - index - share) < NEAR_PLACE
            and walls.outX[wall] * self.outX + walls.outY[wall] * self.outY + walls.outZ[wall] * self.outZ < OTHER_SIDE then
            return true
        end
    end
    return false
end

---Keeps the surface hit last as one the hose touches, in the place of the one it had there, never both sides of something thin
-- @param table walls surfaces touched
-- @param integer index index of the point
-- @param float share share of the part from it, 0 on the point
function RMS_AirHose:addWall(walls, index, share)
    if self:getIsOtherSide(walls, index, share) then
        return
    end
    local place = walls.count + 1
    for other = 1, walls.count do
        if walls.index[other] == index and math.abs(walls.share[other] - share) < SAME_PLACE
            and walls.outX[other] * self.outX + walls.outY[other] * self.outY + walls.outZ[other] * self.outZ > SAME_WALL then
            place = other
        end
    end
    walls.count = math.max(walls.count, place)
    walls.index[place], walls.share[place], walls.x[place], walls.y[place], walls.z[place] = index, share, self.hitX, self.hitY, self.hitZ
    walls.outX[place], walls.outY[place], walls.outZ[place] = self.outX, self.outY, self.outZ
end

---Tells whether the hose is pulled past its length
-- @return boolean isTight true when it is
function RMS_AirHose:getIsTight()
    return self.length > (self.count - 1) * self.step * SHORT
end

---Returns where a place stands along the part between two points
-- @param integer index index of the first point
-- @param float placeX place x (world)
-- @param float placeY place y (world)
-- @param float placeZ place z (world)
-- @return float share share of the part from it, under 0 or over 1 past its ends
function RMS_AirHose:getShare(index, placeX, placeY, placeZ)
    local x, y, z, after = self.x, self.y, self.z, index + 1
    local dx, dy, dz = x[after] - x[index], y[after] - y[index], z[after] - z[index]
    return ((placeX - x[index]) * dx + (placeY - y[index]) * dy + (placeZ - z[index]) * dz) / (dx * dx + dy * dy + dz * dz)
end

---Keeps a surface the hose touched in the step before and still touches, once it slid along it
-- @param table walls surfaces touched
-- @param table known surfaces touched before
-- @param integer wall index of the surface in them
function RMS_AirHose:keepWall(walls, known, wall)
    local index, wallX, wallY, wallZ = known.index[wall], known.x[wall], known.y[wall], known.z[wall]
    local share = self:getShare(index, wallX, wallY, wallZ)
    if share < 0 and index > 2 then
        index = index - 1
        share = self:getShare(index, wallX, wallY, wallZ)
        if share >= 1 then
            index, share = index + 1, 0
        end
    elseif share >= 1 and index < self.count - 2 then
        index = index + 1
        share = math.max(self:getShare(index, wallX, wallY, wallZ), 0)
    end
    if share < 0 or share >= 1 or self.freeTime[index] > 0 then
        return
    end
    local x, y, z = getPlace(self.x, self.y, self.z, index, share)
    local dx, dy, dz = known.outX[wall] * LIFT, known.outY[wall] * LIFT, known.outZ[wall] * LIFT
    if self:getIsHit(x + dx, y + dy, z + dz, -dx, -dy, -dz, 2 * WALL_MARGIN) then
        self:addWall(walls, index, share)
    end
end

---Keeps the surface of something thin that stands between two places of a part, on the side the part comes from
-- @param table walls surfaces touched
-- @param integer index index of the first point of the part
function RMS_AirHose:findThin(walls, index)
    local x, y, z, after = self.x, self.y, self.z, index + 1
    local lineX, lineY, lineZ = x[after] - x[index], y[after] - y[index], z[after] - z[index]
    if not self:getIsHit(x[index], y[index], z[index], lineX, lineY, lineZ, 0) then
        return
    end
    local length = MathUtil.vector3Length(lineX, lineY, lineZ)
    local first = self.hitWay / length
    local last = self:getIsHit(x[after], y[after], z[after], -lineX, -lineY, -lineZ, 0) and 1 - self.hitWay / length or first
    local share = (first + last) / 2
    local placeX, placeY, placeZ = getPlace(x, y, z, index, share)
    local fromX, fromY, fromZ = getPlace(self.oldX, self.oldY, self.oldZ, index, share)

    -- up, down and to both sides of the part: the surface it went through is the one it stood the furthest out of
    lineX, lineY, lineZ = lineX / length, lineY / length, lineZ / length
    local level = math.max(math.sqrt(lineX * lineX + lineZ * lineZ), NOTHING)
    local sideX, sideZ = lineZ / level, -lineX / level
    local upX, upY, upZ = -lineY * lineX / level, level, -lineY * lineZ / level
    local furthest, bestX, bestY, bestZ = -math.huge, nil, nil, nil
    for direction = 1, 4 do
        local way, isUp = direction % 2 * 2 - 1, direction < 3
        local dx, dy, dz = (isUp and upX or sideX) * way * THIN, (isUp and upY or 0) * way * THIN, (isUp and upZ or sideZ) * way * THIN
        if self:getIsHit(placeX + dx, placeY + dy, placeZ + dz, -dx, -dy, -dz, 0) and not self:getIsOtherSide(walls, index, share) then
            local before = (fromX - self.hitX) * self.outX + (fromY - self.hitY) * self.outY + (fromZ - self.hitZ) * self.outZ
            if before > furthest then
                furthest, bestX, bestY, bestZ = before, dx, dy, dz
            end
        end
    end
    if bestX ~= nil and self:getIsHit(placeX + bestX, placeY + bestY, placeZ + bestZ, -bestX, -bestY, -bestZ, 0) then
        self:addWall(walls, index, share)
    end
end

---Finds the surfaces the parts that moved in a step met on their way
-- @param table walls surfaces touched
function RMS_AirHose:meetWalls(walls)
    local x, y, z, oldX, oldY, oldZ, freeTime = self.x, self.y, self.z, self.oldX, self.oldY, self.oldZ, self.freeTime
    local hasMoved = false
    for index = 2, self.count - 2 do
        local after = index + 1
        local isNextMoved = math.abs(x[after] - oldX[after]) + math.abs(y[after] - oldY[after]) + math.abs(z[after] - oldZ[after]) > STILL
        local isMoved = hasMoved or isNextMoved
        hasMoved = isNextMoved
        if isMoved and freeTime[index] == 0 then
            for place = 0, PLACES - 1 do
                local share = place / PLACES
                local fromX, fromY, fromZ = getPlace(oldX, oldY, oldZ, index, share)
                local toX, toY, toZ = getPlace(x, y, z, index, share)
                if self:getIsHit(fromX, fromY, fromZ, toX - fromX, toY - fromY, toZ - fromZ, WALL_MARGIN) then
                    self:addWall(walls, index, share)
                end
            end
            self:findThin(walls, index)
        end
    end
end

---Finds the surfaces the hose touches after a step
-- @param float dt time of the step (ms)
function RMS_AirHose:findWalls(dt)
    local known, walls, freeTime = self.walls, self.otherWalls, self.freeTime
    walls.count = 0
    for index = 2, self.count - 2 do
        freeTime[index] = math.max(freeTime[index] - dt, 0)
    end
    for wall = 1, known.count do
        self:keepWall(walls, known, wall)
    end
    self:meetWalls(walls)
    self.walls, self.otherWalls = walls, known
end

---Keeps the hose out of the surfaces it touches, along which it slides
-- @param float friction friction on them, 0 to leave its swing alone
function RMS_AirHose:press(friction)
    local x, y, z, lastX, lastY, lastZ, walls = self.x, self.y, self.z, self.lastX, self.lastY, self.lastZ, self.walls
    for wall = 1, walls.count do
        local index, share, outX, outY, outZ = walls.index[wall], walls.share[wall], walls.outX[wall], walls.outY[wall], walls.outZ[wall]
        local placeX, placeY, placeZ = getPlace(x, y, z, index, share)
        local depth = WALL_MARGIN - (placeX - walls.x[wall]) * outX - (placeY - walls.y[wall]) * outY - (placeZ - walls.z[wall]) * outZ
        if depth > 0 and depth < DEEPEST then
            local fromX, fromY, fromZ = getPlace(lastX, lastY, lastZ, index, share)
            local dx, dy, dz = placeX - fromX, placeY - fromY, placeZ - fromZ
            local out = dx * outX + dy * outY + dz * outZ
            dx, dy, dz = dx - outX * out, dy - outY * out, dz - outZ * out
            local slide, hold = math.sqrt(dx * dx + dy * dy + dz * dz), friction * depth
            local held = slide > hold and hold / slide or 1
            self:shift(index, share, outX * depth - dx * held, outY * depth - dy * held, outZ * depth - dz * held)
        end
    end
end

---Takes off each bend what the stiffness of the hose takes in a part of a step, and what bends it too sharply
function RMS_AirHose:straighten()
    local x, y, z, count, bendShare, sharpest = self.x, self.y, self.z, self.count, self.bendShare, 2 * self.step * math.sin(SHARPEST_BEND / 2)
    for index = 1, count do
        local before, after = index - 1, index + 1
        local beforeX, beforeY, beforeZ, pointX, pointY, pointZ = x[before], y[before], z[before], x[index], y[index], z[index]
        local afterX, afterY, afterZ = x[after], y[after], z[after]
        local dx, dy, dz = beforeX - 2 * pointX + afterX, beforeY - 2 * pointY + afterY, beforeZ - 2 * pointZ + afterZ
        local bend, share = math.sqrt(dx * dx + dy * dy + dz * dz), (index == 1 or index == count) and bendShare * SLEEVE or bendShare
        if bend > sharpest then
            share = math.max(share, (1 - sharpest / bend) / 6)
        end
        dx, dy, dz = dx * share, dy * share, dz * share
        x[before], y[before], z[before] = beforeX - dx, beforeY - dy, beforeZ - dz
        x[index], y[index], z[index] = pointX + 2 * dx, pointY + 2 * dy, pointZ + 2 * dz
        x[after], y[after], z[after] = afterX - dx, afterY - dy, afterZ - dz
    end
end

---Has the hose go the way of its fittings at once where they turn faster than its stiffness brings it along
-- @param integer points number of points behind each
function RMS_AirHose:lead(points)
    local x, y, z, lastX, lastY, lastZ, step = self.x, self.y, self.z, self.lastX, self.lastY, self.lastZ, self.step
    for _, fitting in ipairs(self.fittings) do
        local wayX, wayY, wayZ, sharpest = fitting.outX / step, fitting.outY / step, fitting.outZ / step, FIRST_LED_BEND
        for place = 1, points do
            local index = fitting.index + place * fitting.way
            local before = index - fitting.way
            local dx, dy, dz = x[index] - x[before], y[index] - y[before], z[index] - z[before]
            local length = math.max(math.sqrt(dx * dx + dy * dy + dz * dz), NOTHING)
            local along = (dx * wayX + dy * wayY + dz * wayZ) / length
            if along >= math.cos(sharpest) then
                break
            end
            local sideX, sideY, sideZ = dx / length - wayX * along, dy / length - wayY * along, dz / length - wayZ * along
            local side = math.max(math.sqrt(sideX * sideX + sideY * sideY + sideZ * sideZ), NOTHING)
            local out, turn = math.cos(sharpest), math.sin(sharpest) / side
            wayX, wayY, wayZ = MathUtil.vector3Normalize(wayX * out + sideX * turn, wayY * out + sideY * turn, wayZ * out + sideZ * turn)
            -- held there, it neither swings nor falls on
            x[index], y[index], z[index] = x[before] + wayX * length, y[before] + wayY * length, z[before] + wayZ * length
            lastX[index], lastY[index], lastZ[index] = x[index], y[index], z[index]
            sharpest = LED_BEND
        end
    end
end

---Gives the hose its length back between each two points, the pull of each part held by all the others at once
function RMS_AirHose:keepLength()
    local x, y, z, lineX, lineY, lineZ, passed, pull = self.x, self.y, self.z, self.lineX, self.lineY, self.lineZ, self.passed, self.pull
    local step, last = self.step, self.count - 1
    local beforeX, beforeY, beforeZ, beforeHold, beforePull, length = 0, 0, 0, 1, 0, 0
    for index = 1, last do
        local after = index + 1
        local dx, dy, dz = x[after] - x[index], y[after] - y[index], z[after] - z[index]
        local way = math.max(math.sqrt(dx * dx + dy * dy + dz * dz), NOTHING)
        dx, dy, dz = dx / way, dy / way, dz / way
        -- the fittings hold the ends
        local bend = index > 1 and beforeX * dx + beforeY * dy + beforeZ * dz or 0
        local share = bend / beforeHold
        beforeHold = (index > 1 and 1 or 0) + (index < last and 1 or 0) + GIVE - bend * share
        beforePull = (way - step + bend * beforePull) / beforeHold
        beforeX, beforeY, beforeZ, length = dx, dy, dz, length + way
        lineX[index], lineY[index], lineZ[index], passed[index], pull[index] = dx, dy, dz, share, beforePull
    end
    for index = last, 2, -1 do
        local before, after = index - 1, pull[index]
        local pulled = pull[before] + passed[index] * after
        pull[before] = pulled
        x[index] = x[index] + lineX[index] * after - lineX[before] * pulled
        y[index] = y[index] + lineY[index] * after - lineY[before] * pulled
        z[index] = z[index] + lineZ[index] * after - lineZ[before] * pulled
    end
    self.length = length
end

---Gives the hose its length back by a fitting that moves faster than its pull goes down the hose
-- @param integer first end it starts from
-- @param integer way 1 from the outlet, -1 from the hand
function RMS_AirHose:shorten(first, way)
    local x, y, z, longest = self.x, self.y, self.z, self.step * SHORT
    for place = 0, self.count - 3 do
        local index = first + place * way
        local after = index + way
        local dx, dy, dz = x[after] - x[index], y[after] - y[index], z[after] - z[index]
        local length = math.sqrt(dx * dx + dy * dy + dz * dz)
        if length >= longest then
            local share = longest / length
            x[after], y[after], z[after] = x[index] + dx * share, y[index] + dy * share, z[index] + dz * share
        elseif place > LED_POINTS then
            return
        end
    end
end

---Keeps the hose on the ground, which holds it by its weight there
function RMS_AirHose:land()
    local x, y, z, lastX, lastY, lastZ, lift, isLying = self.x, self.y, self.z, self.lastX, self.lastY, self.lastZ, self.lift, self.isLying
    local ground, groundX, groundZ = self.ground, self.groundX, self.groundZ
    for index = 2, self.count - 1 do
        local pointX, pointZ, depth = x[index], z[index], ground[index] + lift[index] - y[index]
        local move = math.max(GROUND_MOVE, -depth * GROUND_SHARE)
        if math.abs(pointX - groundX[index]) > move or math.abs(pointZ - groundZ[index]) > move then
            ground[index] = getGroundHeight(pointX, y[index], pointZ)
            groundX[index], groundZ[index] = pointX, pointZ
            depth = ground[index] + lift[index] - y[index]
        end
        if depth > 0 then
            local dx, dz = pointX - lastX[index], pointZ - lastZ[index]
            local slide, hold = math.sqrt(dx * dx + dz * dz), FRICTION * depth
            local share = slide > hold and 1 - hold / slide or 0
            x[index], y[index], z[index] = lastX[index] + dx * share, y[index] + depth, lastZ[index] + dz * share
            lastY[index] = y[index]
        end
        isLying[index] = depth > -TOUCH
    end
end

---Brings the points where the hose crosses itself to the height they go over it at
-- @param float dt time of the step (ms)
function RMS_AirHose:climb(dt)
    local lift, over, most = self.lift, self.over, CLIMB * dt / 1000
    for index = 2, self.count - 1 do
        lift[index] = lift[index] + math.clamp(over[index] - lift[index], -most, most)
    end
end

---Gives the hose its length back from one fitting to the other
function RMS_AirHose:fit()
    self:keepLength()
    if self:getIsTight() then
        -- a strong pull bends the hose too much for one time to be enough
        self:keepLength()
    end
    self:shorten(1, 1)
    self:shorten(self.count, -1)
end

---Lets the hose go through what it touches once it is pulled tight around it
function RMS_AirHose:loosen()
    local x, y, z, count, walls, freeTime = self.x, self.y, self.z, self.count, self.walls, self.freeTime
    local length = 0
    for index = 2, count do
        local before = index - 1
        length = length + MathUtil.vector3Length(x[index] - x[before], y[index] - y[before], z[index] - z[before])
    end
    if length < (count - 1) * self.step * TIGHT then
        return
    end
    for wall = 1, walls.count do
        local index = walls.index[wall]
        freeTime[index - 1], freeTime[index], freeTime[index + 1] = FREE_TIME, FREE_TIME, FREE_TIME
    end
    walls.count = 0
end

---Stops the hose at what it met in a step, its length kept and its swing left as it is
-- @param float dt time of the step (ms)
-- @param float wayOut way a point caught in a tyre leaves it by (m)
function RMS_AirHose:settle(dt, wayOut)
    local x, y, z, lastX, lastY, lastZ, speedX, speedY, speedZ = self.x, self.y, self.z, self.lastX, self.lastY, self.lastZ,
        self.speedX, self.speedY, self.speedZ
    for index = 2, self.count - 1 do
        speedX[index], speedY[index], speedZ[index] = x[index] - lastX[index], y[index] - lastY[index], z[index] - lastZ[index]
    end
    self:findWalls(dt)
    local time = 1
    while time <= WALL_TIMES and (self:pushOut(wayOut) or self.walls.count > 0) do
        if time > 1 and self.walls.count > 0 then
            -- its way out of one surface may lead into another
            self:meetWalls(self.walls)
        end
        self:fit()
        self:press(0)
        time = time + 1
    end
    self:pushOut(wayOut)
    if self.reach <= NEAR_END and self.walls.count > 0 then
        self:loosen()
    end
    local ground, lift = self.ground, self.lift
    for index = 2, self.count - 1 do
        y[index] = math.max(y[index], ground[index] + lift[index])
        lastX[index], lastY[index], lastZ[index] = x[index] - speedX[index], y[index] - speedY[index], z[index] - speedZ[index]
    end
end

---Moves the hose under its weight and the pull of its ends
-- @param integer parts number of times it moves
-- @param float wayOut speed a point caught in a tyre leaves it at (m/s)
-- @return float speed highest speed of a point along an axis (m/s)
function RMS_AirHose:move(parts, wayOut)
    local x, y, z, oldX, oldY, oldZ = self.x, self.y, self.z, self.oldX, self.oldY, self.oldZ
    local lastX, lastY, lastZ, partX, partY, partZ = self.lastX, self.lastY, self.lastZ, self.partX, self.partY, self.partZ
    local count, part, dt = self.count, PART / 1000, parts * PART
    wayOut = wayOut * part
    for index = 1, count do
        oldX[index], oldY[index], oldZ[index] = x[index], y[index], z[index]
    end
    self:findNear()
    self:climb(dt)

    local kept, fall, swing, rise = KEPT ^ part, GRAVITY * part ^ 2, SWING * part + self.walkWay / parts, RISE * part + self.walkRise / parts
    for time = 1, parts do
        partX[1], partY[1], partZ[1], partX[count], partY[count], partZ[count] = x[1], y[1], z[1], x[count], y[count], z[count]
        for index = 2, count - 1 do
            local pointX, pointY, pointZ = x[index], y[index], z[index]
            local driftX, driftZ = (pointX - lastX[index]) * kept, (pointZ - lastZ[index]) * kept
            local share = swing / math.max(math.sqrt(driftX * driftX + driftZ * driftZ), swing)
            x[index], z[index] = pointX + driftX * share, pointZ + driftZ * share
            y[index] = pointY + math.min(pointY - lastY[index], rise) * kept - fall
            lastX[index], lastY[index], lastZ[index] = pointX, pointY, pointZ
            partX[index], partY[index], partZ[index] = pointX, pointY, pointZ
        end
        self:hold((time - 1) / parts)
        self:straighten()
        self:hold(time / parts)
        self:lead(LED_POINTS)
        self:press(FRICTION)
        self:pushOut(wayOut)
        self:fit()
        self:land()
        self:even()
    end
    self:settle(dt, wayOut)
    -- a strong pull straightens the hose up to its fitting
    self:lead(BENT_PLACES / 2)

    local moved = 0
    for index = 2, count - 1 do
        moved = math.max(moved, math.abs(x[index] - oldX[index]), math.abs(y[index] - oldY[index]), math.abs(z[index] - oldZ[index]))
    end
    return moved / dt * 1000
end

---Evens the moves of the points that are next to each other, as the hose takes off its own swing
function RMS_AirHose:even()
    local x, y, z, lastX, lastY, lastZ, count = self.x, self.y, self.z, self.lastX, self.lastY, self.lastZ, self.count
    local beforeX, beforeY, beforeZ, share = x[2] - lastX[2], y[2] - lastY[2], z[2] - lastZ[2], EVENED
    for index = 3, count - 2 do
        local moveX, moveY, moveZ = x[index] - lastX[index], y[index] - lastY[index], z[index] - lastZ[index]
        local after = index + 1
        lastX[index] = lastX[index] - (beforeX - 2 * moveX + x[after] - lastX[after]) * share
        lastY[index] = lastY[index] - (beforeY - 2 * moveY + y[after] - lastY[after]) * share
        lastZ[index] = lastZ[index] - (beforeZ - 2 * moveZ + z[after] - lastZ[after]) * share
        beforeX, beforeY, beforeZ = moveX, moveY, moveZ
    end
end

---Returns the corner of a tyre the hose turns around once it is pulled tight from one side of it
-- @param float fromX first place x
-- @param float fromZ first place z
-- @param float overX place the hose goes through between them x
-- @param float overZ place the hose goes through between them z
-- @param float toX second place x
-- @param float toZ second place z
-- @return float? cornerX corner x, nil when no tyre holds it there
-- @return float? cornerZ corner z
function RMS_AirHose:getTurn(fromX, fromZ, overX, overZ, toX, toZ)
    local lineX, lineZ = toX - fromX, toZ - fromZ
    local way = lineX * (overZ - fromZ) - lineZ * (overX - fromX) < 0 and -1 or 1
    local furthest, cornerX, cornerZ = NOTHING, nil, nil
    for _, footprint in ipairs(self.footprints) do
        local x, z, first, second = footprint.x, footprint.z, footprint.sides[1], footprint.sides[2]
        local isInTurn = ((overX - fromX) * (z - fromZ) - (overZ - fromZ) * (x - fromX)) * way < 0
            and ((toX - overX) * (z - overZ) - (toZ - overZ) * (x - overX)) * way < 0
        if isInTurn then
            for corner = 0, 3 do
                local across, along = first.half * (corner % 2 * 2 - 1), second.half * (corner < 2 and -1 or 1)
                local atX, atZ = x + first.x * across + second.x * along, z + first.z * across + second.z * along
                local out = (lineX * (atZ - fromZ) - lineZ * (atX - fromX)) * way
                if out > furthest then
                    furthest, cornerX, cornerZ = out, atX, atZ
                end
            end
        end
    end
    return cornerX, cornerZ
end

---Measures the hose pulled tight between its ends, on the side of the tyres it lies on, up the slope between them
function RMS_AirHose:measure()
    local wayX, wayZ, count = {}, {}, self.count
    for index = 1, count do
        wayX[index], wayZ[index] = self.x[index], self.z[index]
    end

    ---Returns the length of the way from the place before one to the place after it
    -- @param integer index index of the place
    -- @param float x place it goes through x
    -- @param float z place it goes through z
    -- @return float length length (m)
    local function getLength(index, x, z)
        return MathUtil.vector2Length(x - wayX[index - 1], z - wayZ[index - 1]) + MathUtil.vector2Length(wayX[index + 1] - x, wayZ[index + 1] - z)
    end

    -- each change shortens the way, there is an end to them
    local isShorter = true
    while isShorter do
        isShorter = false
        local index = 2
        while index < #wayX do
            local x, z = wayX[index], wayZ[index]
            local cornerX, cornerZ = self:getTurn(wayX[index - 1], wayZ[index - 1], x, z, wayX[index + 1], wayZ[index + 1])
            if cornerX == nil then
                table.remove(wayX, index)
                table.remove(wayZ, index)
                isShorter = true
            else
                if getLength(index, cornerX, cornerZ) < getLength(index, x, z) - TOUCH then
                    wayX[index], wayZ[index], isShorter = cornerX, cornerZ, true
                end
                index = index + 1
            end
        end
    end
    local reach = 0
    for index = 2, #wayX do
        reach = reach + MathUtil.vector2Length(wayX[index] - wayX[index - 1], wayZ[index] - wayZ[index - 1])
    end
    self.reach = MathUtil.vector2Length(reach, self.y[count] - self.y[1])
    if self.reach > NEAR_END and self.length > (count - 1) * self.step * TIGHT then
        self.reach = math.max(self.reach, self.length)
    end
end

---Has the hose go over itself where it crosses, the part nearer to the hand on top
function RMS_AirHose:cross()
    local x, z, isLying, lift, over, near = self.x, self.z, self.isLying, self.lift, self.over, 2 * self.step
    for index = 2, self.count - 1 do
        over[index] = 0
    end
    for index = 5, self.count - 2 do
        for other = 2, isLying[index] and index - 3 or 0 do
            local gapX, gapZ = x[other] - x[index], z[other] - z[index]
            if math.abs(gapX) < near and math.abs(gapZ) < near then
                local lineX, lineZ = x[index + 1] - x[index], z[index + 1] - z[index]
                local otherX, otherZ = x[other + 1] - x[other], z[other + 1] - z[other]
                local turn = lineX * otherZ - lineZ * otherX
                local place, otherPlace = (gapX * otherZ - gapZ * otherX) / turn, (gapX * lineZ - gapZ * lineX) / turn
                if turn ~= 0 and place >= 0 and place < 1 and otherPlace >= 0 and otherPlace < 1 then
                    over[index], over[index + 1] = lift[other] + DIAMETER, lift[other] + DIAMETER
                end
            end
        end
    end
end

---Tells the game where the hose is, for it to be drawn whenever a part of it stands before the camera
function RMS_AirHose:bound()
    local x, y, z, count = self.x, self.y, self.z, self.count
    local middleX, middleY, middleZ = (x[1] + x[count]) / 2, (y[1] + y[count]) / 2, (z[1] + z[count]) / 2
    for _, half in ipairs(self.halves) do
        local placeX, placeY, placeZ = worldToLocal(half.joint, middleX, middleY, middleZ)
        setShapeBoundingSphere(half.shape, placeX, placeY, half.start + placeZ, self.step * count / 2)
    end
end

---Bends the hose evenly behind a fitting, however fast that turns, then turns the tube straight out of it: its first joint is on the
-- fitting, the second one at a third of the way to the next
-- @param table fitting fitting of the end
-- @param integer place index of the place of the end
-- @param integer joint index of the joint of the end
function RMS_AirHose:leave(fitting, place, joint)
    local x, y, z, way, second = self.placeX, self.placeY, self.placeZ, fitting.way, joint + fitting.way
    local behind, length, spacing = place + BENT_PLACES * way, BENT_PLACES * self.step / 2 * way, self.step / 6 * way
    local dirX, dirY, dirZ = localDirectionToWorld(fitting.node, 0, 0, 1)
    local endX, endY, endZ, behindX, behindY, behindZ = x[place], y[place], z[place], x[behind], y[behind], z[behind]
    local behindDirX, behindDirY, behindDirZ = MathUtil.vector3Normalize(x[behind + 1] - x[behind - 1], y[behind + 1] - y[behind - 1],
        z[behind + 1] - z[behind - 1])

    for index = 1, BENT_PLACES - 1 do
        local share = index / BENT_PLACES
        local square, rest = share * share, 1 - share
        local ofEnd, ofBehind = (1 + 2 * share) * rest * rest, square * (3 - 2 * share)
        local ofDir, ofBehindDir = share * rest * rest * length, -square * rest * length
        local bent = place + index * way
        x[bent] = endX * ofEnd + behindX * ofBehind + dirX * ofDir + behindDirX * ofBehindDir
        y[bent] = endY * ofEnd + behindY * ofBehind + dirY * ofDir + behindDirY * ofBehindDir
        z[bent] = endZ * ofEnd + behindZ * ofBehind + dirZ * ofDir + behindDirZ * ofBehindDir
    end

    self.jointX[joint], self.jointY[joint], self.jointZ[joint] = endX, endY, endZ
    self.dirX[joint], self.dirY[joint], self.dirZ[joint] = dirX, dirY, dirZ
    self.jointX[second], self.jointY[second], self.jointZ[second] = endX + dirX * spacing, endY + dirY * spacing, endZ + dirZ * spacing
    local share = 1 / (3 * BENT_PLACES)
    local ofWay, ofDir, ofBehindDir = 6 * share * (1 - share), (1 - share) * (1 - 3 * share) * length, share * (3 * share - 2) * length
    self.dirX[second], self.dirY[second], self.dirZ[second] = MathUtil.vector3Normalize(
        way * ((behindX - endX) * ofWay + dirX * ofDir + behindDirX * ofBehindDir),
        way * ((behindY - endY) * ofWay + dirY * ofDir + behindDirY * ofBehindDir),
        way * ((behindZ - endZ) * ofWay + dirZ * ofDir + behindDirZ * ofBehindDir))
end

---Reads where the hose is shown: between its last two moves, as far as the frame is from them, its ends brought to their fittings with the
-- points behind them
function RMS_AirHose:show()
    local x, y, z, partX, partY, partZ, shownX, shownY, shownZ = self.x, self.y, self.z, self.partX, self.partY, self.partZ, self.shownX,
        self.shownY, self.shownZ
    local share = self.time / PART
    for index = 1, self.count do
        shownX[index], shownY[index], shownZ[index] = MathUtil.vector3Lerp(partX[index], partY[index], partZ[index], x[index], y[index], z[index],
            share)
    end
    for _, fitting in ipairs(self.fittings) do
        local first, way = fitting.index, fitting.way
        local placeX, placeY, placeZ = localToWorld(fitting.node, 0, 0, fitting.place)
        local gapX, gapY, gapZ = placeX - shownX[first], placeY - shownY[first], placeZ - shownZ[first]
        for place = 0, LED_POINTS do
            local index, rest = first + place * way, 1 - place / (LED_POINTS + 1)
            shownX[index], shownY[index], shownZ[index] = shownX[index] + gapX * rest, shownY[index] + gapY * rest, shownZ[index] + gapZ * rest
        end
        local before, after = first - way, first + way
        local outX, outY, outZ = localDirectionToWorld(fitting.node, 0, 0, 2 * self.step * way)
        shownX[before], shownY[before], shownZ[before] = shownX[after] - outX, shownY[after] - outY, shownZ[after] - outZ
    end
end

---Puts the joints of the tube along the hose
function RMS_AirHose:draw()
    local x, y, z = self.placeX, self.placeY, self.placeZ
    local jointX, jointY, jointZ, dirX, dirY, dirZ = self.jointX, self.jointY, self.jointZ, self.dirX, self.dirY, self.dirZ
    local upX, upY, upZ, joints, count = self.upX, self.upY, self.upZ, self.joints, #self.joints
    self:show()
    halve(self.shownX, x, self.count)
    halve(self.shownY, y, self.count)
    halve(self.shownZ, z, self.count)
    self:leave(self.fittings[1], 1, 1)
    self:leave(self.fittings[2], count - 2, count)
    for index = 3, count - 2 do
        local place = index - 1
        jointX[index], jointY[index], jointZ[index] = drawBack(x, place), drawBack(y, place), drawBack(z, place)
        dirX[index], dirY[index], dirZ[index] = MathUtil.vector3Normalize(x[place + 1] - x[place - 1], y[place + 1] - y[place - 1],
            z[place + 1] - z[place - 1])
    end
    if self.isPlugged then
        setWorldTranslation(self.plug, getWorldTranslation(self.outlet))
        setWorldRotation(self.plug, getWorldRotation(self.outlet))
    end

    -- each joint keeps the roll of the one before, for the braid not to twist
    local lastX, lastY, lastZ = localDirectionToWorld(self.outlet, 0, 1, 0)
    for index = 1, count do
        local dx, dy, dz = dirX[index], dirY[index], dirZ[index]
        local along = lastX * dx + lastY * dy + lastZ * dz
        lastX, lastY, lastZ = MathUtil.vector3Normalize(lastX - dx * along, lastY - dy * along, lastZ - dz * along)
        upX[index], upY[index], upZ[index] = lastX, lastY, lastZ
    end

    -- the hand holds the last one: what it turns is shared by all of them
    local hand = self.fittings[2].node
    local handX, handY, handZ = localDirectionToWorld(hand, 0, 1, 0)
    local sideX, sideY, sideZ = MathUtil.crossProduct(dirX[count], dirY[count], dirZ[count], lastX, lastY, lastZ)
    local twist = math.atan2(handX * sideX + handY * sideY + handZ * sideZ, handX * lastX + handY * lastY + handZ * lastZ)
    twist = MathUtil.normalizeRotationForShortestPath(twist, self.twist or 0)
    self.twist = twist

    for index, joint in ipairs(joints) do
        local dx, dy, dz, rollX, rollY, rollZ = dirX[index], dirY[index], dirZ[index], upX[index], upY[index], upZ[index]
        local crossX, crossY, crossZ = MathUtil.crossProduct(dx, dy, dz, rollX, rollY, rollZ)
        local turn = twist * (index - 1) / (count - 1)
        local cos, sin = math.cos(turn), math.sin(turn)
        rollX, rollY, rollZ = rollX * cos + crossX * sin, rollY * cos + crossY * sin, rollZ * cos + crossZ * sin
        if index == count then
            setDirection(joint, 0, 0, 1, worldDirectionToLocal(hand, rollX, rollY, rollZ))
        else
            setTranslation(joint, jointX[index], jointY[index], jointZ[index])
            setDirection(joint, dx, dy, dz, rollX, rollY, rollZ)
        end
    end
    self:bound()
end

---Follows the ends of the hose
-- @param float dt time since the last frame (ms)
function RMS_AirHose:update(dt)
    if not entityExists(self.outlet) then
        return
    end
    self.tyresTime, self.reachTime, self.restTime = self.tyresTime + dt, self.reachTime + dt, self.restTime + dt
    if self.tyresTime >= TYRES_INTERVAL then
        self.tyresTime = 0
        self:readTyres()
    end
    self:readHand(dt)
    self.time = self.time + dt
    local left = math.floor(self.time / PART)
    while left > 0 do
        local parts = math.min(left, STEP_PARTS)
        -- the hand goes on until the frame, that the last move does not reach
        local share = parts * PART / self.time
        self.time, left = self.time - parts * PART, left - parts
        if self:followEnds(share) then
            self.restTime = 0
        end
        self:followPlayer(share)
        if self.restTime < REST_TIME and self:move(parts, WAY_OUT) > SLOWEST then
            self.restTime = 0
        end
    end
    if self.restTime >= REST_TIME then
        return
    end
    if self.reachTime >= REACH_INTERVAL and self.restTime == 0 then
        self.reachTime = 0
        self:measure()
        self:cross()
    end
    self:draw()
end
