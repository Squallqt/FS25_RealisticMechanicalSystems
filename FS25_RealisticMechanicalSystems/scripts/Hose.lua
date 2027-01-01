-- Copyright © 2026 Squallqt. All rights reserved.

---Hose or cable between two ends, moved by its weight, its stiffness and what it touches
RMS_Hose = {}
local RMS_Hose_mt = Class(RMS_Hose)

local modDirectory = g_currentModDirectory

RMS_Hose.KINDS = {
    AIR = { filename = "objects/tyreInflator/airHose.i3d", length = 10, diameter = 0.015, weight = 0.13, stiffness = 0.08 },
    PUMP = { filename = "objects/drumPump/pumpHose.i3d", clearFilename = "objects/drumPump/pumpHoseClear.i3d", length = 4,
        diameter = 0.0248, weight = 0.46, stiffness = 0.18, liesOnObjects = true, bendRadius = 0.076, leastBendRadius = 0.057 },
    JUMPER = { filename = "objects/jumperCables/jumperCable.i3d", length = 6.1, diameter = 0.0115, weight = 0.76, stiffness = 0.15,
        strandCount = 2 },
    CHARGER = { filename = "objects/batteryCharger/chargerCable.i3d", length = 3, diameter = 0.01, weight = 0.3, stiffness = 0.06 },
    DIAGNOSTIC = { filename = "objects/batteryCharger/diagnosticCable.i3d", length = 2.5, diameter = 0.0075, weight = 0.08,
        stiffness = 0.015 }
}
local SHARED_JOINTS = 3 -- joints of the first half of a tube that also start its second one, 60 being the most the game takes in one shape
local VALUES = { "x", "y", "z", "oldX", "oldY", "oldZ", "lastX", "lastY", "lastZ", "ground", "groundX", "groundZ", "lift", "over",
    "isLying", "placeX", "placeY", "placeZ", "jointX", "jointY", "jointZ", "dirX", "dirY", "dirZ", "upX", "upY", "upZ", "freeTime",
    "lineX", "lineY", "lineZ", "passed", "pull", "speedX", "speedY", "speedZ", "partX", "partY", "partZ", "shownX", "shownY", "shownZ",
    "sideX", "sideY", "sideZ" }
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
local SETTLE_TIME = 3000 -- ms both ends stand still for after which the hose rests, whatever it still does against a wall
local LAYING_STEPS, SETTLING_STEPS = 34, SETTLE_TIME / (STEP_PARTS * PART) -- of a hose that falls into place, that comes to rest
local MOST_AWAY = 3 -- parts of a new hose that go away from the outlet before it falls
local HIGH = 0.3 -- m above its ground from which a new hose does not lie on something
local FEWEST_MEANDERS, MOST_MEANDERS, SHARPEST_MEANDER = 2, 4, 2.6 -- the bends a new hose lies in, rad they turn at the most
local GROUND_MOVE, GROUND_SHARE = 0.03, 0.3 -- m a point moves before the ground under it is read again, share of its height above it
local TYRE_MARGIN, TYRE_HEIGHT = 0.07, 0.05 -- m, around a tyre, above its foot
local WAY_OUT = 0.6 -- m/s a point caught in a tyre leaves it by
local LYING = 0.5 -- share of the axle of a tyre that points up once it no longer stands
local WALL_MASK, FLOOR = RMS_Utils.WALL_MASK, RMS_Utils.FLOOR
local STANDING_MASK = RMS_Utils.GROUND_MASK + CollisionFlag.VEHICLE + CollisionFlag.DYNAMIC_OBJECT
local AROUND_MASK = WALL_MASK + CollisionFlag.ROAD -- all it touches or lies on but the terrain
local FIXED_MASK = CollisionFlag.STATIC_OBJECT + CollisionFlag.BUILDING + CollisionFlag.TREE
local WALL_MARGIN, SAME_WALL = 0.02, 0.95 -- m, around what stands in the way, likeness of the directions out of one surface
local PLACES, SAME_PLACE = 3, 0.3 -- places of a part looked at, share of it between two that touch one surface
local OTHER_SIDE, NEAR_PLACE = -0.5, 0.7 -- likeness of the directions out of the two sides of something thin, parts between two places on it
local THIN, LIFT = 0.15, 0.05 -- m, thickest thing found between two places, way out of a surface it is looked at again from
local DEEPEST = 0.2 -- m past a surface from which the hose is no longer over it
local SHORT = 1.005 -- times its length a part is left at by its fitting
local TIGHT, NEAR_END = 1.01, 0.75 -- times its length the hose is pulled to once tight, share of it reached where it then comes off
local FREE_TIME = 350 -- ms the hose pulled tight around something goes through it for, nearer
-- a hose that only leans on a wall is taken for tight too, for a moment
local TIGHT_TIME = 200 -- ms it stays tight for between two fixed ends or around a wall before it does or comes off
local WALL_TIMES = 4 -- times a step gives the hose its length back and puts it out of what it touches
local TYRES_INTERVAL, REACH_INTERVAL = 500, 100 -- ms
local VEHICLE_REACH = 10 -- m, from the middle of a vehicle to its wheels
local GROUND_REACH, GROUND_CLEARANCE = 10, 0.3 -- m
local NOTHING = 0.0001
local MOST_SWING = 2 -- times the last swing of an arm the next one is guessed at the most
local BENT_PLACES = 4 -- places, two by point, the hose bends over behind a fitting
local SPLIT, FLATTENED = 0.55, 0.8 -- m its strands are apart for behind their clamps, share of its tilt left at each place on the ground
RMS_Hose.FREE_LENGTH = 0.6 -- m from its end on a machine over which neither that machine nor what it holds under itself holds the hose
local FAR = 170 -- m from the camera, over the longest view distance of a hose
local CARRIED_TIME, CARRIED_SPEED = 300, 0.15 -- ms what carries both ends stands still for before the hose falls again, m/s it moves at
local LAYING_INTERVAL = 100 -- ms between two hoses laid as the camera comes near them
local STEPS_AT_ONCE = 4 -- of a hose laid while the one shown stays as it is, in a frame
local UPRIGHT, FLAT = 0.95, 0.9999 -- how far up a part goes to stand upright, a surface looks to be level
local TOLERANCE, ROAD_TOLERANCE = 0.002, 0.01 -- m the hose may go into something without being laid again, more into a road, less even than a floor
local ROAD_ABOVE = 0.3 -- m over the hose the surface of a road it went into is looked for from
local END_LENGTH = 0.1 -- m from an end over which what carries it is left aside
local TOUCHED, CROSSED = 100, 10 -- what a part in something and a crossing count for, against 1 at the most for a bend too sharp
local FOLDED = 1000 -- what a hose folded flat counts for, in proportion for one bent sharper than it may ever be
local CALM_TIME, CHECK_INTERVAL = 3000, 100 -- ms both ends stand still for before the hose is looked at, between two looks at them
local MOVED = 0.05 -- m an end or a point goes by for the hose to be looked at again
local WATCH_INTERVAL, SHIFTED = 1000, 0.01 -- ms between two looks at what stands around a hose, m or share of a way it moves by to count
local SHOWN_WAIT = 1e9 -- frames a hose that shows waits more than a hidden one
local MOST_TRIES = 4 -- times a hose with something wrong is laid again before the best it lay is left

local lastLaying = 0 -- ms
local queue = { loop = 0 } -- frame, hose laid in it, and the one for the next frame with the frame it waits since

---Returns the height the hose lies at
-- @param float x place x (world)
-- @param float y height above the ground it is looked for from (world)
-- @param float z place z (world)
-- @param float diameter diameter of the hose (m)
-- @param integer? mask what it lies on, the ground alone by default
-- @return float height height of its axis (world)
function RMS_Hose.getGroundHeight(x, y, z, diameter, mask)
    local terrainHeight = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)
    local object, _, height = RaycastUtil.raycastClosest(x, math.max(y, terrainHeight) + GROUND_CLEARANCE, z, 0, -1, 0, GROUND_REACH,
        mask or RMS_Utils.GROUND_MASK)
    return (object ~= nil and height or terrainHeight) + diameter / 2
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
-- @param float diameter diameter of the hose (m)
-- @return table? footprint wheel, middle, ground, radius and sides of the room, nil without a tyre standing on the ground
local function readFootprint(wheel, diameter)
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
    local ground = x ~= nil and RMS_Hose.getGroundHeight(x, y, z, diameter) or 0
    if x == nil or y - radius > ground + TYRE_HEIGHT then
        return nil
    end
    return { wheel = wheel, x = x + dx * (low + high) / 2, z = z + dz * (low + high) / 2, ground = ground, radius = radius, sides = {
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
-- @param float? margin room around the tyre left aside (m), none by default
-- @return boolean isIn true in it
local function getIsIn(footprint, x, y, z, margin)
    local across, along = toFootprint(footprint, x, z)
    margin = margin or 0
    return math.abs(across) < footprint.sides[1].half - margin and math.abs(along) < getAlongHalf(footprint, y) - margin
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

---Returns the object that carries a node
-- @param entityId node node
-- @return table? carrier vehicle or other object of the game, nil for a node in a hand or on the ground
local function getCarrier(node)
    while node ~= 0 do
        local object = g_currentMission:getNodeObject(node)
        if object ~= nil then
            return object
        end
        node = getParent(node)
    end
    return nil
end

---Creates a hose, connected nowhere
-- @param table kind kind of hose, one of RMS_Hose.KINDS
-- @param boolean? isClear true for the one that holds a clear liquid
-- @return table self instance of the hose
function RMS_Hose.new(kind, isClear)
    local self = setmetatable({}, RMS_Hose_mt)
    local file, request = g_i3DManager:loadSharedI3DFile(modDirectory .. (isClear and kind.clearFilename or kind.filename), false, false)
    local root = getChildAt(file, 0)
    local joints = getChildAt(root, 1)
    self.kind, self.request, self.tube, self.strands, self.halves = kind, request, getChildAt(root, 0), {}, {}
    self.plug = getNumOfChildren(root) > 2 and getChildAt(root, 2) or nil
    local strandCount = kind.strandCount or 1
    local jointCount = getNumOfChildren(joints) / strandCount
    for strand = 1, strandCount do
        self.strands[strand] = {}
        for index = 1, jointCount do
            self.strands[strand][index] = getChildAt(joints, 0)
            unlink(self.strands[strand][index])
        end
        for half, first in ipairs({ 1, (jointCount - SHARED_JOINTS) / 2 + 1 }) do
            local joint = self.strands[strand][first]
            table.insert(self.halves, { shape = getChildAt(self.tube, 2 * strand + half - 3), joint = joint,
                start = select(3, getTranslation(joint)) })
        end
    end
    link(getRootNode(), self.tube)
    self.hand, self.box = createTransformGroup("hoseHand"), createTransformGroup("hoseBox")
    link(getRootNode(), self.hand)
    link(getRootNode(), self.box)
    if self.plug ~= nil then
        link(getRootNode(), self.plug)
        setVisibility(self.plug, false)
    end
    delete(file)
    setVisibility(self.tube, false)

    self.count, self.step = (jointCount - 1) / 2, select(3, getTranslation(self.strands[1][4]))
    self.groundMask = kind.liesOnObjects and STANDING_MASK or RMS_Utils.GROUND_MASK
    -- a cable may turn square at a point
    self.bendRadius = kind.bendRadius or self.step / math.rad(90)
    self.leastBendRadius = kind.leastBendRadius or self.bendRadius
    self.bendShare = 1 / (6 + self.step ^ 4 * kind.weight / kind.stiffness / (PART / 1000) ^ 2)
    for _, name in ipairs(VALUES) do
        self[name] = {}
    end
    self.near, self.nearFootprints, self.pose, self.lastPose = { count = 0 }, {}, {}, {}
    self.walls, self.otherWalls = { count = 0 }, { count = 0 }
    for _, name in ipairs(WALL_VALUES) do
        self.walls[name], self.otherWalls[name] = {}, {}
    end
    return self
end

---Deletes the hose
function RMS_Hose:delete()
    self:disconnect()
    for _, joints in ipairs(self.strands) do
        for _, joint in ipairs(joints) do
            delete(joint)
        end
    end
    delete(self.hand)
    delete(self.box)
    if self.plug ~= nil then
        delete(self.plug)
    end
    delete(self.tube)
    g_i3DManager:releaseSharedI3DFile(self.request)
end

---Colours the hose, for one that shows what it holds
-- @param float red red
-- @param float green green
-- @param float blue blue
function RMS_Hose:setColor(red, green, blue)
    for _, half in ipairs(self.halves) do
        setShaderParameter(half.shape, "colorScale", red, green, blue, 0, false)
    end
end

---Hangs the hose between two ends, its last joint going with the hand that holds the second one
-- @param table outlet end it leaves along the z axis: node, isPlugged, machine, strands
-- @param table inlet end it comes to along the z axis: node, tool in hand, machine, strands
-- @param entityId? carrier node of what carries both ends, nil for them to move on their own
function RMS_Hose:connect(outlet, inlet, carrier)
    self:disconnect()
    self.outlet, self.isPlugged, self.carrier = outlet.node, outlet.isPlugged, carrier
    self.start = outlet.isPlugged and select(3, getTranslation(getChildAt(self.plug, 0))) or 0
    if self.plug ~= nil then
        setVisibility(self.plug, outlet.isPlugged)
    end
    self.fittings = { { node = outlet.node, place = self.start, index = 1, way = 1, strands = outlet.strands, machine = outlet.machine,
        carrier = getCarrier(outlet.node) } }
    self.tyresTime, self.reachTime, self.twists, self.isLaid = 0, 0, {}, false
    self.length, self.reach = 0, 0
    self.time, self.walkX, self.walkWay, self.walkRise = 0, nil, 0, 0
    self:setInlet(inlet)
    -- the game moves the hand after a tool that was there first, and both before it
    g_currentMission:addUpdateable(self)
end

---Takes the last joint of each strand off the tool it goes with
function RMS_Hose:freeLastJoints()
    if self.isInHand then
        self.isInHand = false
        for _, joints in ipairs(self.strands) do
            unlink(joints[#joints])
        end
    end
end

---Gives the hose another second end, where it goes on from the one it had
-- @param table inlet end it comes to, as in connect
function RMS_Hose:setInlet(inlet)
    if self.laying ~= nil then
        self:stopLaying()
    end
    self.inlet, self.tool, self.handTime, self.isFar, self.restTime, self.stillTime = inlet.node, inlet.tool, nil, not self.isLaid, 0, 0
    self.fittings[2] = { node = inlet.node, place = 0, index = self.count, way = -1, strands = inlet.strands, machine = inlet.machine,
        carrier = getCarrier(inlet.node) }
    self.hasSides, self.isWalled, self.isCaught, self.tightTime, self.hasNewInlet = false, false, false, 0, self.isLaid
    self:forgetChecks()
    self:freeLastJoints()
    if inlet.tool ~= nil then
        self.isInHand = true
        for strand, joints in ipairs(self.strands) do
            local lastJoint, split = joints[#joints], inlet.strands ~= nil and inlet.strands[strand] or nil
            link(inlet.node, lastJoint)
            setTranslation(lastJoint, split ~= nil and split.x or 0, split ~= nil and split.y or 0, split ~= nil and split.z or 0)
        end
    end
end

---Lays the hose anew when something fixed stands between the end it had and the one it was just given, it would be pulled through it
function RMS_Hose:leaveFormerInlet()
    self.hasNewInlet = false
    local formerX, formerY, formerZ = self.x[self.count], self.y[self.count], self.z[self.count]
    local x, y, z = localToWorld(self.inlet, 0, 0, 0)
    if self:getIsHit(1, formerX, formerY, formerZ, x - formerX, y - formerY, z - formerZ, 0, FIXED_MASK) then
        self:layAgain()
    end
end

---Puts both ends of the hose at their fittings
function RMS_Hose:takeEnds()
    for _, fitting in ipairs(self.fittings) do
        self.x[fitting.index], self.y[fitting.index], self.z[fitting.index] = localToWorld(fitting.node, 0, 0, fitting.place)
    end
end

---Takes the hose off the place it had, for it to be laid where its ends are
function RMS_Hose:restart()
    self.restTime, self.stillTime, self.isLaid, self.isFar, self.isHurried = 0, 0, true, false, false
    self.hasPose, self.carriedTime, self.hasSides, self.reach = false, 0, false, 0
    self:takeEnds()
    self:forgetChecks()
end

---Leaves the hose at the places of its points, for it to fall from there
function RMS_Hose:drop()
    for index = 1, self.count do
        local x, y, z = self.x[index], self.y[index], self.z[index]
        self.lastX[index], self.lastY[index], self.lastZ[index] = x, y, z
        self.partX[index], self.partY[index], self.partZ[index] = x, y, z
        self.ground[index], self.groundX[index], self.groundZ[index] = y, math.huge, math.huge
        self.lift[index], self.over[index] = 0, 0
        self.isLying[index], self.freeTime[index] = false, 0
    end
    self.walls.count, self.length, self.tightTime = 0, 0, 0
    for _, fitting in ipairs(self.fittings) do
        fitting.outX = nil
    end
end

---Puts the points of the hose somewhere else, for it to fall from there
-- @param table points x, y and z of each point, the ground of those that lay on it, and the ways of the strands of a cable that lay
function RMS_Hose:place(points)
    for index = 1, self.count do
        self.x[index], self.y[index], self.z[index] = points.x[index], points.y[index], points.z[index]
    end
    self:drop()
    for index, ground in pairs(points.lyingOn or {}) do
        self.isLying[index], self.ground[index] = true, ground
    end
    for index, side in ipairs(points.sides or {}) do
        self.sideX[index], self.sideY[index], self.sideZ[index] = side[1], side[2], side[3]
    end
end

---Returns the places of the points of the hose
-- @return table points x, y and z of each point, the ground of those that lie on it, and the ways of the strands of a cable
function RMS_Hose:getPoints()
    local points = { x = {}, y = {}, z = {}, lyingOn = {}, sides = {} }
    for index = 1, self.count do
        points.x[index], points.y[index], points.z[index] = self.x[index], self.y[index], self.z[index]
        points.lyingOn[index] = self.isLying[index] and self.ground[index] or nil
    end
    for index = 1, self.hasSides and 2 * self.count - 1 or 0 do
        points.sides[index] = { self.sideX[index], self.sideY[index], self.sideZ[index] }
    end
    return points
end

---Lets the hose fall from where it is, out of sight
-- @param integer steps number of steps
function RMS_Hose:fall(steps)
    local isCaught = self.isCaught
    for _ = 1, steps do
        self:followEnds(1)
        self:move(STEP_PARTS, math.huge)
    end
    -- a loop only tried is not caught by a wall
    self.isCaught = isCaught
end

---Shows the hose where it was laid
function RMS_Hose:showLaid()
    self.tightTime = 0
    self:measure()
    self:draw(false)
    setVisibility(self.tube, true)
end

---Lays the hose where its ends are and lets it fall, then another way if something is wrong with it
function RMS_Hose:layAgain()
    self.laying = nil
    self:restart()
    self:lay()
    self:fall(LAYING_STEPS)
    self:show(1)
    self:turn()
    self:showLaid()
    local flaws = self:getFlaws(self.bendRadius)
    if flaws > 0 then
        self:startLaying(flaws)
        -- between two fixed ends it is hidden until it is laid right
        self.laying.isHidden = self.tool == nil
        setVisibility(self.tube, self.tool ~= nil)
    end
end

---Starts laying the hose another way, or anew, a few steps by frame, the one shown left as it is until then
-- @param float? flaws what is wrong with it where it is, nil to lay it anew once carried somewhere else
-- @param boolean? hasLain true for one that lay already, each way it takes coming to rest out of sight before it is kept
function RMS_Hose:startLaying(flaws, hasLain)
    local points = self:getPoints()
    self.laying = { shown = points, best = points, flaws = flaws or math.huge, stepsLeft = 0, waitsSince = g_updateLoopIndex, isHidden = false,
        hasLain = hasLain, isSettled = false }
    if flaws == nil then
        self:restart()
        self:lay()
        self.laying.stepsLeft = LAYING_STEPS
    end
end

---Starts laying the hose where its ends are, out of sight until then
function RMS_Hose:startNear()
    self:startLaying()
    self.laying.shown, self.laying.isHidden = nil, true
    setVisibility(self.tube, false)
end

---Gives up laying the hose, that goes on from the one shown, or is laid at once when none was
function RMS_Hose:stopLaying()
    local shown = self.laying.shown
    self.laying = nil
    if shown == nil then
        self.isLaid, self.isFar, self.isHurried = false, true, true
        return
    end
    self:place(shown)
    setVisibility(self.tube, true)
end

---Tells whether the hose is the one laid in this frame: the hidden ones first, then the one that waited the longest
-- @return boolean isItsTurn true when it is
function RMS_Hose:getIsItsTurn()
    if queue.loop ~= g_updateLoopIndex then
        queue.loop, queue.hose, queue.nextHose, queue.nextSince = g_updateLoopIndex, queue.nextHose, nil, math.huge
    end
    local laying, isItsTurn = self.laying, queue.hose == self
    -- it keeps its turn until it has fallen once
    if isItsTurn and self.ways ~= nil then
        laying.waitsSince = g_updateLoopIndex
    end
    local since = laying.waitsSince + (laying.isHidden and 0 or SHOWN_WAIT)
    if since < queue.nextSince then
        queue.nextHose, queue.nextSince = self, since
    end
    return isItsTurn
end

---Goes on laying the hose for a frame: it falls, is looked at, then takes another way until nothing is wrong with it or no way is left
function RMS_Hose:goOnLaying()
    if self:getHasEndMoved() then
        self:stopLaying()
        return
    end
    if not self:getIsItsTurn() then
        return
    end

    local laying, isOver = self.laying, false
    if laying.stepsLeft > 0 then
        local steps = math.min(laying.stepsLeft, STEPS_AT_ONCE)
        self:fall(steps)
        laying.stepsLeft = laying.stepsLeft - steps
        if laying.stepsLeft > 0 then
            return
        end
        self:show(1)
        self:turn()
        local flaws = self:getFlaws(laying.isSettled and self.leastBendRadius or self.bendRadius)
        if flaws < laying.flaws then
            if laying.hasLain and not laying.isSettled then
                laying.stepsLeft, laying.isSettled = SETTLING_STEPS, true
                return
            end
            laying.flaws, laying.best = flaws, self:getPoints()
        end
        laying.isSettled, isOver = false, flaws == 0
    else
        self.ways = self.ways or RMS_HoseWay.new(self)
        local points, isLast = self.ways:findNext(laying.flaws < 1)
        if points ~= nil then
            self:place(points)
            laying.stepsLeft = LAYING_STEPS
        elseif isLast then
            self:place(laying.best)
            self.tries, isOver = MOST_TRIES, true
        elseif laying.isHidden and self.ways:getIsPastFirstSet() then
            -- it shows at its best so far while a better way is looked for
            laying.shown, laying.isHidden = laying.best, false
            self:place(laying.best)
            self:showLaid()
        end
    end
    if isOver then
        self.laying, self.restTime, self.stillTime = nil, 0, 0
        self:showLaid()
    end
end

---Takes the hose away
function RMS_Hose:disconnect()
    if self.outlet ~= nil then
        g_currentMission:removeUpdateable(self)
        self.outlet, self.inlet, self.laying = nil, nil, nil
        self:freeLastJoints()
        setVisibility(self.tube, false)
        if self.plug ~= nil then
            setVisibility(self.plug, false)
        end
    end
end

---Returns how far the hose reaches, pulled tight between its ends around the tyres
-- @return float reach length (m), over its own once caught by a wall
function RMS_Hose:getReach()
    return self.isCaught and math.max(self.reach, self.kind.length * TIGHT) or self.reach
end

---Reads the room the tyres near the outlet take on the ground
function RMS_Hose:readTyres()
    self.footprints = {}
    local reach = self.kind.length
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if vehicle.spec_wheels ~= nil and vehicle.rootNode ~= nil
            and calcDistanceFrom(vehicle.rootNode, self.outlet) < reach + VEHICLE_REACH then
            for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
                if calcDistanceFrom(wheel.driveNode, self.outlet) < reach + wheel.physics.radiusOriginal then
                    table.insert(self.footprints, readFootprint(wheel, self.kind.diameter))
                end
            end
        end
    end
end

---Finds the points and the middles of the parts a tyre may hold in a step, not what hangs from a hand held against it
function RMS_Hose:findNear()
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

---Tells whether a place is in the room of a tyre
-- @param float x place x (world)
-- @param float y place y (world)
-- @param float z place z (world)
-- @param float? margin room around the tyre left aside (m), none by default
-- @param table? machine machine whose tyres are left aside
-- @return boolean isInTyre true in it
function RMS_Hose:getIsInTyre(x, y, z, margin, machine)
    for _, footprint in ipairs(self.footprints) do
        if (machine == nil or footprint.wheel.vehicle ~= machine) and getIsIn(footprint, x, y, z, margin) then
            return true
        end
    end
    return false
end

---Keeps a place of the hose out of a tyre, on the side of it that it comes from
-- @param table footprint footprint of a wheel
-- @param integer index index of the point
-- @param float share share of the part from it, 0 on the point
-- @param float wayOut way a place caught in the tyre leaves it by (m)
-- @return boolean isIn true for a place that was in it
function RMS_Hose:leaveTyre(footprint, index, share, wayOut)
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
function RMS_Hose:pushOut(wayOut)
    local near, hasMoved = self.near, false
    for pair = 1, near.count do
        local index, footprint = near[pair], self.nearFootprints[pair]
        hasMoved = self:leaveTyre(footprint, index, 0, wayOut) or hasMoved
        hasMoved = index < self.count - 1 and self:leaveTyre(footprint, index, 0.5, wayOut) or hasMoved
    end
    return hasMoved
end

---Reads where the hand holds the hose, or where the arm is about to swing it to
-- @param float dt time since the last frame (ms)
function RMS_Hose:readHand(dt)
    local player, hand, inlet = self.tool ~= nil and self.tool:getCarryingPlayer() or nil, self.inlet, self.inlet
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
function RMS_Hose:followEnds(share)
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
function RMS_Hose:followPlayer(share)
    local player = self.tool ~= nil and self.tool:getCarryingPlayer() or nil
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
function RMS_Hose:hold(share)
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
function RMS_Hose:countHits(first, last)
    local x, y, z, hits = self.x, self.y, self.z, 0
    for index = first, last do
        for _, footprint in ipairs(self.footprints) do
            hits = getIsIn(footprint, x[index], y[index], z[index]) and hits + 1 or hits
        end
        local after = index + 1
        if self:getIsHit(index, x[index], y[index], z[index], x[after] - x[index], y[after] - y[index], z[after] - z[index], 0) then
            hits = hits + 1
        end
    end
    return hits
end

---Returns the height a place of a new hose lies at: over what stands there, a pallet for one
-- @param float x place x (world)
-- @param float y height nothing over it counts from (world)
-- @param float z place z (world)
-- @param float ground height of the ground (world)
-- @param float diameter diameter of the hose (m)
-- @return float height height of its axis (world)
local function getLyingHeight(x, y, z, ground, diameter)
    local object, _, height = RaycastUtil.raycastClosest(x, y, z, 0, -1, 0, math.max(y - ground, 0), WALL_MASK)
    return object ~= nil and math.max(height + diameter / 2 + WALL_MARGIN, ground) or ground
end

---Counts the points of a new hose that would lie high on something that stands on the ground
-- @param integer first first point
-- @param integer last last point
-- @param float top height nothing over it counts from (world)
-- @return integer high number of points
function RMS_Hose:countHigh(first, last, top)
    local x, y, z, high = self.x, self.y, self.z, 0
    for index = first, last do
        high = getLyingHeight(x[index], top, z[index], y[index], self.kind.diameter) > y[index] + HIGH and high + 1 or high
    end
    return high
end

---Hangs the hose from an end: it goes away the way it leaves it, then falls
-- @param table fitting fitting of the end
-- @param integer away number of parts away
-- @param float ground height it falls to (world)
-- @return integer fallCount number of points placed
function RMS_Hose:hang(fitting, away, ground)
    local x, y, z, step, first, way = self.x, self.y, self.z, self.step, fitting.index, fitting.way
    local awayX, _, awayZ = localDirectionToWorld(fitting.node, 0, 0, way)
    local level = math.max(MathUtil.vector2Length(awayX, awayZ), NOTHING)
    awayX, awayZ = awayX / level, awayZ / level
    local fallCount = math.min(away + math.max(math.floor((y[first] - ground) / step), 0), self.count - 2)
    for index = 1, fallCount do
        local out, point = math.min(index, away) * step, first + index * way
        x[point], y[point], z[point] = x[first] + awayX * out, y[first] - math.max(index - away, 0) * step, z[first] + awayZ * out
    end
    return fallCount
end

---Hangs the hose from an end where the least stands in its way, off the edge of what is under it
-- @param table fitting fitting of the end
-- @return integer fallCount number of points placed
-- @return integer bestAway number of parts away
-- @return float bestGround height it falls to (world)
function RMS_Hose:hangBest(fitting)
    local x, y, z, first, way, diameter = self.x, self.y, self.z, fitting.index, fitting.way, self.kind.diameter
    local bestAway, bestGround, fewestHits = 1, math.huge, math.huge
    -- under a machine it falls to the ground, not on this machine
    local mask = fitting.machine ~= nil and RMS_Utils.GROUND_MASK or self.groundMask
    for away = 1, MOST_AWAY do
        local point = self.kind.liesOnObjects and first + self:hang(fitting, away, y[first]) * way or first
        local ground = RMS_Hose.getGroundHeight(x[point], y[first], z[point], diameter, mask)
        local last = first + (self:hang(fitting, away, ground) - 1) * way
        local hits = way > 0 and self:countHits(math.min(first + 1, last), last) or self:countHits(math.min(first - 1, last), first - 1)
        if ground < bestGround - HIGH or ground < bestGround + HIGH and hits < fewestHits then
            fewestHits, bestAway, bestGround = hits, away, ground
        end
    end
    return self:hang(fitting, bestAway, bestGround), bestAway, bestGround
end

---Hangs a hose too short to reach the ground straight down from both of its ends to its middle
function RMS_Hose:hangShort()
    local x, y, z, count = self.x, self.y, self.z, self.count
    local distance = MathUtil.vector3Length(x[count] - x[1], y[count] - y[1], z[count] - z[1])
    local sag = math.sqrt(math.max(((count - 1) * self.step) ^ 2 - distance ^ 2, 0)) / 2
    for index = 2, count - 1 do
        local share = (index - 1) / (count - 1)
        local pointX, pointY, pointZ = MathUtil.vector3Lerp(x[1], y[1], z[1], x[count], y[count], z[count], share)
        local ground = RMS_Hose.getGroundHeight(pointX, y[1], pointZ, self.kind.diameter, self.groundMask)
        x[index], y[index], z[index] = pointX, math.max(pointY - sag * (1 - math.abs(2 * share - 1)), ground), pointZ
    end
end

---Lays the whole hose between its ends: it hangs from both, what is left lies in bends on the ground
function RMS_Hose:lay()
    local x, y, z, count, step = self.x, self.y, self.z, self.count, self.step
    local isOverObjects, inletFitting = self.kind.liesOnObjects or self.tool == nil, self.fittings[2]
    local outY, handX, handY, handZ = y[1], x[count], y[count], z[count]
    local outCount, _, outGround = self:hangBest(self.fittings[1])
    local handCount, handAway, handGround
    if self.tool ~= nil then
        handAway, handGround = 0, RMS_Hose.getGroundHeight(handX, handY, handZ, self.kind.diameter)
        handCount = self:hang(inletFitting, handAway, handGround)
    else
        handCount, handAway, handGround = self:hangBest(inletFitting)
        handX, handZ = x[count - handCount], z[count - handCount]
    end
    local lying = count - 1 - outCount - handCount
    local outX, outZ = x[1 + outCount], z[1 + outCount]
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

    if lying < 1 then
        self:hangShort()
    else
        -- the bends lie where the least stands in their way
        local bestBends, bestSharpness, bestSide, fewestHits = nil, nil, nil, math.huge
        local top = math.min(outY, handY)
        for bends = self.kind.liesOnObjects and 1 or FEWEST_MEANDERS, MOST_MEANDERS do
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
                if isOverObjects then
                    hits = hits + self:countHigh(2 + outCount, count - handCount - 1, top)
                end
                if hits < fewestHits then
                    fewestHits, bestBends, bestSharpness, bestSide = hits, bends, low, side
                end
            end
        end
        meander(bestBends, bestSharpness, bestSide)
        self:hang(inletFitting, handAway, handGround)
        if isOverObjects then
            for index = 2 + outCount, count - handCount - 1 do
                y[index] = getLyingHeight(x[index], top, z[index], y[index], self.kind.diameter)
            end
        end
    end
    self:drop()
end

---
function RMS_Hose:onWallHit(object, x, y, z, distance, nx, ny, nz)
    if getHasTrigger(object) then
        self.isTriggerHit = true
        return true
    end
    local owner = self.freeMachine ~= nil and g_currentMission:getNodeObject(object) or nil
    if distance < self.hitWay and (ny < FLOOR or getRigidBodyType(object) ~= RigidBodyType.STATIC)
        and (owner == nil or not RMS_Utils.getIsPassed(self.freeMachine, owner, x, y, z, true)) then
        self.hasHit, self.hitX, self.hitY, self.hitZ, self.hitWay, self.outX, self.outY, self.outZ = true, x, y, z, distance, nx, ny, nz
    end
    return true
end

---Returns the machine an end of the hose is on, near it
-- @param integer index index of the point
-- @return table? machine machine that does not hold the hose there, nor does what it holds under itself, nil for none
function RMS_Hose:getFreeMachine(index)
    local machine = nil
    for _, fitting in ipairs(self.fittings) do
        if fitting.machine ~= nil and math.abs(index - fitting.index) * self.step < RMS_Hose.FREE_LENGTH then
            machine = fitting.machine
        end
    end
    return machine
end

---Tells whether something stands on a way, its place and the direction out of its surface being kept, not the machine an end near it is on
-- @param integer index index of the point it is looked for from
-- @param float x start x (world)
-- @param float y start y (world)
-- @param float z start z (world)
-- @param float dx way x (m)
-- @param float dy way y (m)
-- @param float dz way z (m)
-- @param float further way looked at past its end (m)
-- @param integer? mask what may stand there, all but the ground by default
-- @return boolean isHit true with something on it
function RMS_Hose:getIsHit(index, x, y, z, dx, dy, dz, further, mask)
    local way = math.sqrt(dx * dx + dy * dy + dz * dz)
    self.hasHit, self.hitWay, self.isTriggerHit, self.freeMachine = false, math.huge, false, self:getFreeMachine(index)
    if way > NOTHING then
        raycastClosest(x, y, z, dx / way, dy / way, dz / way, way + further, "onWallHit", self, mask or WALL_MASK)
        if self.isTriggerHit then
            -- a trigger holds nothing, what is behind it does
            raycastAll(x, y, z, dx / way, dy / way, dz / way, way + further, "onWallHit", self, mask or WALL_MASK)
        end
    end
    return self.hasHit
end

---
function RMS_Hose:onBoxHit(object)
    local owner = object ~= 0 and g_currentMission:getNodeObject(object) or nil
    if object == 0 or getHasTrigger(object) or owner ~= nil and (owner == self.boxCarrier
        or self.boxMachine ~= nil and RMS_Utils.getIsPassed(self.boxMachine, owner, self.boxX, self.boxY, self.boxZ, true)) then
        return true
    end
    self.isBoxHit = true
    return false
end

---
function RMS_Hose:onSlopeHit(_, _, _, _, _, nx, ny, nz)
    self.slopeX, self.slopeY, self.slopeZ = nx, ny, nz
end

---Tells whether a straight part of a hose is in something
-- @param float x1 first place x (world)
-- @param float y1 first place y (world)
-- @param float z1 first place z (world)
-- @param float x2 second place x (world)
-- @param float y2 second place y (world)
-- @param float z2 second place z (world)
-- @param float half half of its thickness (m)
-- @param table? machine machine it goes into, left aside
-- @param table? carrier what carries its end, left aside
-- @return boolean isTouched true when it is
function RMS_Hose:getIsTouched(x1, y1, z1, x2, y2, z2, half, machine, carrier)
    local x, y, z, dx, dy, dz = (x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2, x2 - x1, y2 - y1, z2 - z1
    local length = MathUtil.vector3Length(dx, dy, dz)
    if length < NOTHING then
        return false
    end
    self.boxMachine, self.boxCarrier, self.boxX, self.boxY, self.boxZ = machine, carrier, x, y, z

    ---Tells whether something is in the part, its thickness square
    -- @param float upX way its upper side looks x
    -- @param float upY way its upper side looks y
    -- @param float upZ way its upper side looks z
    -- @return boolean isIn true with something in it
    local function getIsIn(upX, upY, upZ)
        self.isBoxHit = false
        setDirection(self.box, dx / length, dy / length, dz / length, upX, upY, upZ)
        local rx, ry, rz = getWorldRotation(self.box)
        overlapBox(x, y, z, rx, ry, rz, half, half, length / 2, "onBoxHit", self, WALL_MASK, true, true, true, true)
        return self.isBoxHit
    end

    -- a road is a surface alone, a hose under it meets nothing
    if RaycastUtil.raycastClosest(x, y + ROAD_ABOVE, z, 0, -1, 0, ROAD_ABOVE + self.kind.diameter / 2 - ROAD_TOLERANCE, CollisionFlag.ROAD) ~= nil then
        return true
    end
    local isUpright = math.abs(dy) > UPRIGHT * length
    if not getIsIn(0, isUpright and 0 or 1, isUpright and 1 or 0) then
        return false
    end
    -- on a slope a corner of it goes in where the round hose does not
    self.slopeY = nil
    raycastClosest(x, y, z, 0, -1, 0, 2 * self.kind.diameter, "onSlopeHit", self, WALL_MASK)
    return isUpright or self.slopeY == nil or self.slopeY < FLOOR or self.slopeY > FLAT or getIsIn(self.slopeX, self.slopeY, self.slopeZ)
end

---Counts what is wrong with the hose as it is drawn: a strand in something first, then a crossing and a bend too sharp between two fixed ends
-- @param float bendRadius sharpest bend allowed (m)
-- @return float flaws 0 with nothing wrong, the share under 1 being how much too sharp its sharpest bend is
function RMS_Hose:getFlaws(bendRadius)
    local half, last, flaws = self.kind.diameter / 2 - TOLERANCE, 2 * self.count - 1, 0
    local placeX, placeY, placeZ, first, second = self.placeX, self.placeY, self.placeZ, self.fittings[1], self.fittings[2]
    local ending = 2 * END_LENGTH / self.step
    -- between its moves it would be found otherwise each time
    self:show(1)
    for strand = 1, #self.strands do
        self:bend(strand)
        for index = 1, last - 1 do
            local after = index + 1
            local machine = self:getFreeMachine(math.floor(after / 2))
            local carrier = index - 1 < ending and first.carrier or last - after < ending and second.carrier or nil
            -- a tyre pushes a hose in hand by itself, and one goes in by the wheels of the machine it ends on; with half of the room
            -- around a tyre left free at both ends of a part, neither its middle nor its thickness reaches the tyre
            if self:getIsTouched(placeX[index], placeY[index], placeZ[index], placeX[after], placeY[after], placeZ[after], half, machine,
                carrier) or self.tool == nil
                and self:getIsInTyre(placeX[index], placeY[index], placeZ[index], TYRE_MARGIN / 2, machine or carrier) then
                flaws = flaws + TOUCHED
            end
        end
    end
    if self.tool == nil then
        local x, y, z, sharpest = self.x, self.y, self.z, math.huge
        flaws = flaws + CROSSED * RMS_HoseWay.countCrossings(x, y, z, self.count)
        for index = 2, self.count - 1 do
            sharpest = math.min(sharpest, (RMS_HoseWay.getRadius(x, y, z, index)))
        end
        if sharpest < bendRadius then
            flaws = flaws + 1 - sharpest / self.bendRadius + FOLDED * math.max(1 - sharpest / self.leastBendRadius, 0)
        end
    end
    return flaws
end

---
function RMS_Hose:onAroundHit(object)
    if object ~= 0 and self.found[object] == nil and not getHasTrigger(object) then
        local x, y, z = getWorldTranslation(object)
        local aheadX, aheadY, aheadZ = localDirectionToWorld(object, 0, 0, 1)
        local upX, upY, upZ = localDirectionToWorld(object, 0, 1, 0)
        self.found[object] = { x, y, z, aheadX, aheadY, aheadZ, upX, upY, upZ }
    end
    return true
end

---Reads where everything stands that the hose may touch or lie on, wherever it goes between its two ends
-- @return table around place and ways of each object by its node, and of each tyre by its wheel
function RMS_Hose:readAround()
    local first, second, reach = self.fittings[1], self.fittings[2], self.step * self.count / 2
    local x1, y1, z1 = localToWorld(first.node, 0, 0, first.place)
    local x2, y2, z2 = localToWorld(second.node, 0, 0, second.place)
    self.found = {}
    overlapBox((x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2, 0, 0, 0, reach, reach, reach, "onAroundHit", self, AROUND_MASK, true, true,
        true, true)
    -- another player's game has no body for a wheel
    self:readTyres()
    for _, footprint in ipairs(self.footprints) do
        self.found[footprint.wheel] = { footprint.x, footprint.z, footprint.sides[1].x, footprint.sides[1].z }
    end
    return self.found
end

---Tells whether something stands in the same place at two looks
-- @param table? first place and ways at the first one, nil when it was not there
-- @param table? second place and ways at the second one, nil when it is not there
-- @return boolean isSame true when it does, or was there at neither
local function getIsSame(first, second)
    if first == nil or second == nil then
        return first == second
    end
    for index, value in ipairs(first) do
        if math.abs(second[index] - value) > SHIFTED then
            return false
        end
    end
    return true
end

---Tells whether something around the hose came, left or moved, and stands still since the last look, whatever still moves beside it
-- @param table before what stood around it when it was laid
-- @param table last what stood around it at the last look
-- @param table now what stands around it
-- @return boolean hasChanged true once something did
local function getHasChanged(before, last, now)
    for _, around in ipairs({ before, now }) do
        for object in pairs(around) do
            if getIsSame(last[object], now[object]) and not getIsSame(before[object], now[object]) then
                return true
            end
        end
    end
    return false
end

---Forgets how the hose was found, for it to be looked at again once its ends stand still
function RMS_Hose:forgetChecks()
    self.ways, self.best, self.checked, self.isCheckedAtRest, self.isLeft, self.tries, self.calmTime, self.checkTime = nil, nil, nil, false,
        false, 0, 0, 0
    -- each hose is looked at in its own time
    self.watchTime, self.around, self.lastAround = math.random() * WATCH_INTERVAL, nil, nil
    self:readTyres()
    for _, fitting in ipairs(self.fittings) do
        fitting.checkX, fitting.checkY, fitting.checkZ = localToWorld(fitting.node, 0, 0, fitting.place)
    end
end

---Tells whether an end went elsewhere since the hose was laid or looked at
-- @return boolean hasMoved true once one did
function RMS_Hose:getHasEndMoved()
    for _, fitting in ipairs(self.fittings) do
        local x, y, z = localToWorld(fitting.node, 0, 0, fitting.place)
        if MathUtil.vector3Length(x - fitting.checkX, y - fitting.checkY, z - fitting.checkZ) > MOVED then
            return true
        end
    end
    return false
end

---Tells whether a point of the hose went elsewhere
-- @param table points places of its points before
-- @return boolean hasMoved true once one did
function RMS_Hose:getHasMoved(points)
    for index = 1, self.count do
        if MathUtil.vector3Length(self.x[index] - points.x[index], self.y[index] - points.y[index], self.z[index] - points.z[index]) > MOVED then
            return true
        end
    end
    return false
end

---Looks from time to time around a hose left where it lies: once something came, left or moved there and stands still, it is looked at again
-- @param float dt time since the last call (ms)
function RMS_Hose:watch(dt)
    self.watchTime = self.watchTime + dt
    if self.watchTime < WATCH_INTERVAL then
        return
    end
    self.watchTime = self.watchTime % WATCH_INTERVAL
    local last = self.lastAround
    self.lastAround = self:readAround()
    if last ~= nil and getHasChanged(self.around, last, self.lastAround) then
        self:forgetChecks()
        if self:getFlaws(self.leastBendRadius) < TOUCHED then
            -- what held it may be gone, it falls again
            self.restTime, self.stillTime = 0, 0
            self:drop()
        end
    end
end

---Looks at the hose once its ends stand still and once more at rest, and has it laid another way while something is wrong with it
function RMS_Hose:check()
    local isAtRest, dt = self.restTime >= REST_TIME, self.checkTime
    if self:getHasEndMoved() then
        self:forgetChecks()
    elseif self.checked ~= nil and self:getHasMoved(self.checked) then
        self.checked, self.isCheckedAtRest, self.calmTime = nil, false, 0
    end
    self.calmTime, self.checkTime = self.calmTime + dt, 0
    if self.isLeft or self.isCheckedAtRest or not isAtRest and self.checked ~= nil then
        if isAtRest or not self.isLeft then
            self:watch(dt)
        end
        return
    elseif not isAtRest and self.calmTime < CALM_TIME then
        return
    end
    self.around = self.around or self:readAround()
    self.checked, self.isCheckedAtRest = self:getPoints(), isAtRest
    local flaws = self:getFlaws(self.leastBendRadius)
    if flaws == 0 then
        -- it may stay so: it shows where it was looked at
        self:draw(false)
        return
    end
    if self.best == nil or flaws <= self.best.flaws then
        -- as good as before is kept too: what it lay on then may be gone
        self.best = { flaws = flaws, points = self.checked }
    end
    if self.tries < MOST_TRIES then
        self.tries, self.checked, self.isCheckedAtRest, self.calmTime = self.tries + 1, nil, false, 0
        self:startLaying(flaws, true)
        return
    end
    self:place(self.best.points)
    -- left there, it does not fall again: it would be found otherwise at the next look
    self:takeEnds()
    self:followEnds(1)
    self:showLaid()
    self.isLeft, self.restTime = true, REST_TIME
end

---Moves a place of the hose, on a point or on the part between it and the next one
-- @param integer index index of the point
-- @param float share share of the part from it, 0 on the point
-- @param float dx move x (m)
-- @param float dy move y (m)
-- @param float dz move z (m)
function RMS_Hose:shift(index, share, dx, dy, dz)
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
function RMS_Hose:getIsOtherSide(walls, index, share)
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
function RMS_Hose:addWall(walls, index, share)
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
function RMS_Hose:getIsTight()
    return self.length > (self.count - 1) * self.step * SHORT
end

---Returns where a place stands along the part between two points
-- @param integer index index of the first point
-- @param float placeX place x (world)
-- @param float placeY place y (world)
-- @param float placeZ place z (world)
-- @return float share share of the part from it, under 0 or over 1 past its ends
function RMS_Hose:getShare(index, placeX, placeY, placeZ)
    local x, y, z, after = self.x, self.y, self.z, index + 1
    local dx, dy, dz = x[after] - x[index], y[after] - y[index], z[after] - z[index]
    return ((placeX - x[index]) * dx + (placeY - y[index]) * dy + (placeZ - z[index]) * dz) / (dx * dx + dy * dy + dz * dz)
end

---Keeps a surface the hose touched in the step before and still touches, once it slid along it
-- @param table walls surfaces touched
-- @param table known surfaces touched before
-- @param integer wall index of the surface in them
function RMS_Hose:keepWall(walls, known, wall)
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
    if self:getIsHit(index, x + dx, y + dy, z + dz, -dx, -dy, -dz, 2 * WALL_MARGIN) then
        self:addWall(walls, index, share)
    end
end

---Keeps the surface of something thin that stands between two places of a part, on the side the part comes from
-- @param table walls surfaces touched
-- @param integer index index of the first point of the part
function RMS_Hose:findThin(walls, index)
    local x, y, z, after = self.x, self.y, self.z, index + 1
    local lineX, lineY, lineZ = x[after] - x[index], y[after] - y[index], z[after] - z[index]
    if not self:getIsHit(index, x[index], y[index], z[index], lineX, lineY, lineZ, 0) then
        return
    end
    local length = MathUtil.vector3Length(lineX, lineY, lineZ)
    local first = self.hitWay / length
    local last = self:getIsHit(index, x[after], y[after], z[after], -lineX, -lineY, -lineZ, 0) and 1 - self.hitWay / length or first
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
        if self:getIsHit(index, placeX + dx, placeY + dy, placeZ + dz, -dx, -dy, -dz, 0) and not self:getIsOtherSide(walls, index, share) then
            local before = (fromX - self.hitX) * self.outX + (fromY - self.hitY) * self.outY + (fromZ - self.hitZ) * self.outZ
            if before > furthest then
                furthest, bestX, bestY, bestZ = before, dx, dy, dz
            end
        end
    end
    if bestX ~= nil and self:getIsHit(index, placeX + bestX, placeY + bestY, placeZ + bestZ, -bestX, -bestY, -bestZ, 0) then
        self:addWall(walls, index, share)
    end
end

---Finds the surfaces the parts that moved in a step met on their way
-- @param table walls surfaces touched
function RMS_Hose:meetWalls(walls)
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
                if self:getIsHit(index, fromX, fromY, fromZ, toX - fromX, toY - fromY, toZ - fromZ, WALL_MARGIN) then
                    self:addWall(walls, index, share)
                end
            end
            self:findThin(walls, index)
        end
    end
end

---Finds the surfaces the hose touches after a step
-- @param float dt time of the step (ms)
function RMS_Hose:findWalls(dt)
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
function RMS_Hose:press(friction)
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
function RMS_Hose:straighten()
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
function RMS_Hose:lead(points)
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
function RMS_Hose:keepLength()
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
function RMS_Hose:shorten(first, way)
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
function RMS_Hose:land()
    local x, y, z, lastX, lastY, lastZ, lift, isLying = self.x, self.y, self.z, self.lastX, self.lastY, self.lastZ, self.lift, self.isLying
    local ground, groundX, groundZ = self.ground, self.groundX, self.groundZ
    for index = 2, self.count - 1 do
        local pointX, pointZ, depth = x[index], z[index], ground[index] + lift[index] - y[index]
        local move = math.max(GROUND_MOVE, -depth * GROUND_SHARE)
        if math.abs(pointX - groundX[index]) > move or math.abs(pointZ - groundZ[index]) > move then
            ground[index] = RMS_Hose.getGroundHeight(pointX, y[index], pointZ, self.kind.diameter, self.groundMask)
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
function RMS_Hose:climb(dt)
    local lift, over, most = self.lift, self.over, CLIMB * dt / 1000
    for index = 2, self.count - 1 do
        lift[index] = lift[index] + math.clamp(over[index] - lift[index], -most, most)
    end
end

---Gives the hose its length back from one fitting to the other
function RMS_Hose:fit()
    self:keepLength()
    if self:getIsTight() then
        -- a strong pull bends the hose too much for one time to be enough
        self:keepLength()
    end
    self:shorten(1, 1)
    self:shorten(self.count, -1)
end

---Lets the hose go through what it touches once it is pulled tight around it, caught there when that is a wall
-- @param float dt time of the step (ms)
function RMS_Hose:loosen(dt)
    local x, y, z, count, walls, freeTime = self.x, self.y, self.z, self.count, self.walls, self.freeTime
    local length = 0
    for index = 2, count do
        local before = index - 1
        length = length + MathUtil.vector3Length(x[index] - x[before], y[index] - y[before], z[index] - z[before])
    end
    self.tightTime = length < (count - 1) * self.step * TIGHT and 0 or self.tightTime + dt
    if self.tightTime == 0 or (self.tool == nil or self.isWalled) and self.tightTime < TIGHT_TIME then
        return
    end
    self.tightTime = 0
    if self.isWalled then
        self.isCaught = true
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
function RMS_Hose:settle(dt, wayOut)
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
    if self.isWalled or self.walls.count > 0 and (self.tool == nil or self.reach <= self.kind.length * NEAR_END) then
        self:loosen(dt)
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
function RMS_Hose:move(parts, wayOut)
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
function RMS_Hose:even()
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
function RMS_Hose:getTurn(fromX, fromZ, overX, overZ, toX, toZ)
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

---Tells whether a wall stands between what carries the outlet and the player with the other end
-- @return boolean isWalled true with a wall there, false for a hose no player holds or whose outlet nothing carries
function RMS_Hose:getIsWalled()
    local player = self.carrier ~= nil and self.tool ~= nil and self.tool:getCarryingPlayer() or nil
    if player == nil then
        return false
    end
    -- the end itself may reach into a wall, neither of them does
    local x, _, z = getWorldTranslation(self.carrier)
    local playerX, _, playerZ = getWorldTranslation(player.rootNode)
    local y, playerY = self.y[1], self.y[self.count]
    return self:getIsHit(1, x, y, z, playerX - x, playerY - y, playerZ - z, 0, FIXED_MASK)
end

---Measures the hose pulled tight between its ends, on the side of the tyres it lies on, up the slope between them
function RMS_Hose:measure()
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
    local isWalled = self:getIsWalled()
    if isWalled ~= self.isWalled then
        self.isWalled, self.tightTime = isWalled, 0
    end
    if not isWalled and self.reach > self.kind.length * NEAR_END and self.length > (count - 1) * self.step * TIGHT then
        self.reach = math.max(self.reach, self.length)
    end
end

---Has the hose go over itself where it crosses, the part nearer to the hand on top
function RMS_Hose:cross()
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
                if turn ~= 0 then
                    local place, otherPlace = (gapX * otherZ - gapZ * otherX) / turn, (gapX * lineZ - gapZ * lineX) / turn
                    if place >= 0 and place < 1 and otherPlace >= 0 and otherPlace < 1 then
                        over[index], over[index + 1] = lift[other] + self.kind.diameter, lift[other] + self.kind.diameter
                    end
                end
            end
        end
    end
end

---Tells the game where the hose is, for it to be drawn whenever a part of it stands before the camera
function RMS_Hose:bound()
    local x, y, z, count = self.x, self.y, self.z, self.count
    local middleX, middleY, middleZ = (x[1] + x[count]) / 2, (y[1] + y[count]) / 2, (z[1] + z[count]) / 2
    for _, half in ipairs(self.halves) do
        local placeX, placeY, placeZ = worldToLocal(half.joint, middleX, middleY, middleZ)
        setShapeBoundingSphere(half.shape, placeX, placeY, half.start + placeZ, self.step * count / 2)
    end
end

---Bends the hose evenly behind a fitting, the tube going straight out of it
-- @param table fitting fitting of the end
-- @param integer place index of the place of the end
-- @param integer joint index of the joint of the end
-- @param table? split place and way of the strand in the fitting, nil for a hose alone in it
function RMS_Hose:leave(fitting, place, joint, split)
    local x, y, z, way, second = self.placeX, self.placeY, self.placeZ, fitting.way, joint + fitting.way
    local behind, length, spacing = place + BENT_PLACES * way, BENT_PLACES * self.step / 2 * way, self.step / 6 * way
    local dirX, dirY, dirZ = localDirectionToWorld(fitting.node, split ~= nil and split.dx or 0, split ~= nil and split.dy or 0,
        split ~= nil and split.dz or 1)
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

---Reads where the hose is shown between its last two moves, its ends brought to their fittings
-- @param float share share of the way from the first one to the last one
function RMS_Hose:show(share)
    local x, y, z, partX, partY, partZ, shownX, shownY, shownZ = self.x, self.y, self.z, self.partX, self.partY, self.partZ, self.shownX,
        self.shownY, self.shownZ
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

---Reads the places of the hose, two by point
function RMS_Hose:readPlaces()
    halve(self.shownX, self.placeX, self.count)
    halve(self.shownY, self.placeY, self.count)
    halve(self.shownZ, self.placeZ, self.count)
end

---Returns the way from the second strand to the first one at an end
-- @param table fitting fitting of the end
-- @return float x way x (world)
-- @return float y way y (world)
-- @return float z way z (world)
local function getApart(fitting)
    local first, second = fitting.strands[1], fitting.strands[2]
    return localDirectionToWorld(fitting.node, first.x - second.x, first.y - second.y, first.z - second.z)
end

---Lays the two strands of a cable side by side, flat on the ground, then twisted for each one to come to its own clamp
function RMS_Hose:laySides()
    local sideX, sideY, sideZ = self.sideX, self.sideY, self.sideZ
    local last, firstLying, lastLying = 2 * self.count - 1, nil, nil
    local lastX, lastY, lastZ = getApart(self.fittings[1])
    for index = 1, last do
        if self.isLying[math.floor((index + 1) / 2)] then
            lastY = lastY * FLATTENED
            firstLying, lastLying = firstLying or index, index
        end
        lastX, lastY, lastZ = self:turnAcross(index, lastX, lastY, lastZ)
        sideX[index], sideY[index], sideZ[index] = lastX, lastY, lastZ
    end

    local endX, endY, endZ = self:getLine(last)
    local crossX, crossY, crossZ = MathUtil.crossProduct(endX, endY, endZ, lastX, lastY, lastZ)
    local apartX, apartY, apartZ = getApart(self.fittings[2])
    local twist = math.atan2(apartX * crossX + apartY * crossY + apartZ * crossZ, apartX * lastX + apartY * lastY + apartZ * lastZ)
    local splitPlaces = math.floor(SPLIT / self.step * 2)
    local from, to = lastLying or 1, last - splitPlaces
    if last - from < splitPlaces then
        from, to = 1, firstLying
    end
    to = math.max(to, from + splitPlaces / 2)
    for index = from, last do
        local share = math.min((index - from) / (to - from), 1)
        local turn = twist * share * share * (3 - 2 * share)
        local cos, sin = math.cos(turn), math.sin(turn)
        local dx, dy, dz = self:getLine(index)
        local wayX, wayY, wayZ = sideX[index], sideY[index], sideZ[index]
        crossX, crossY, crossZ = MathUtil.crossProduct(dx, dy, dz, wayX, wayY, wayZ)
        sideX[index], sideY[index], sideZ[index] = wayX * cos + crossX * sin, wayY * cos + crossY * sin, wayZ * cos + crossZ * sin
    end
end

---Returns the way of the hose at a place
-- @param integer index index of the place
-- @return float x way x (world)
-- @return float y way y (world)
-- @return float z way z (world)
function RMS_Hose:getLine(index)
    local x, y, z, before, after = self.placeX, self.placeY, self.placeZ, math.max(index - 1, 1), math.min(index + 1, 2 * self.count - 1)
    return MathUtil.vector3Normalize(x[after] - x[before], y[after] - y[before], z[after] - z[before])
end

---Turns a way straight across the hose at a place
-- @param integer index index of the place
-- @param float x way x (world)
-- @param float y way y (world)
-- @param float z way z (world)
-- @return float x way across it x (world)
-- @return float y way across it y (world)
-- @return float z way across it z (world)
function RMS_Hose:turnAcross(index, x, y, z)
    local dx, dy, dz = self:getLine(index)
    local along = x * dx + y * dy + z * dz
    return MathUtil.vector3Normalize(x - dx * along, y - dy * along, z - dz * along)
end

---Turns the two strands of a cable from where they were: held by their clamps, drawn along by their neighbours, flat on the ground
function RMS_Hose:turnSides()
    local sideX, sideY, sideZ, last = self.sideX, self.sideY, self.sideZ, 2 * self.count - 1
    sideX[1], sideY[1], sideZ[1] = self:turnAcross(1, getApart(self.fittings[1]))
    sideX[last], sideY[last], sideZ[last] = self:turnAcross(last, getApart(self.fittings[2]))
    for way = 1, -1, -2 do
        for index = way == 1 and 2 or last - 1, way == 1 and last - 1 or 2, way do
            local before, after = index - 1, index + 1
            local x, z = sideX[before] + sideX[index] + sideX[after], sideZ[before] + sideZ[index] + sideZ[after]
            local y = (sideY[before] + sideY[index] + sideY[after]) * (self.isLying[math.floor((index + 1) / 2)] and FLATTENED or 1)
            sideX[index], sideY[index], sideZ[index] = self:turnAcross(index, x, y, z)
        end
    end
end

---Moves the places of a strand off the middle of its cable: side by side with the other one, then apart to its own clamp at each end
-- @param integer strand index of the strand
function RMS_Hose:part(strand)
    local x, y, z, sideX, sideY, sideZ = self.placeX, self.placeY, self.placeZ, self.sideX, self.sideY, self.sideZ
    local last, half = 2 * self.count - 1, (strand == 1 and 0.5 or -0.5) * self.kind.diameter
    local splitPlaces = math.floor(SPLIT / self.step * 2)
    for index = 1, last do
        local dx, dy, dz = sideX[index] * half, sideY[index] * half, sideZ[index] * half
        for _, fitting in ipairs(self.fittings) do
            local place = fitting.way == 1 and index - 1 or last - index
            if fitting.strands ~= nil and place < splitPlaces then
                local split, share = fitting.strands[strand], 1 - place / splitPlaces
                share = share * share * (3 - 2 * share)
                local outX, outY, outZ = localDirectionToWorld(fitting.node, split.x, split.y, split.z)
                dx, dy, dz = dx + (outX - dx) * share, dy + (outY - dy) * share, dz + (outZ - dz) * share
            end
        end
        x[index], y[index], z[index] = x[index] + dx, y[index] + dy, z[index] + dz
        local point, after = math.floor((index + 1) / 2), math.min(math.floor(index / 2) + 1, self.count - 1)
        if self.isLying[point] then
            -- the lower strand of a tilted cable does not sink into the ground
            y[index] = math.max(y[index], (self.ground[point] + self.ground[after]) / 2)
        end
    end
end

---Reads the places of a strand as it is drawn, bent evenly out of both fittings
-- @param integer strand index of the strand
function RMS_Hose:bend(strand)
    local first, second = self.fittings[1], self.fittings[2]
    self:readPlaces()
    if #self.strands > 1 then
        self:part(strand)
    end
    self:leave(first, 1, 1, first.strands ~= nil and first.strands[strand] or nil)
    self:leave(second, 2 * self.count - 1, 2 * self.count + 1, second.strands ~= nil and second.strands[strand] or nil)
end

---Puts the joints of a strand along its places
-- @param integer strand index of the strand
function RMS_Hose:drawStrand(strand)
    local x, y, z, joints = self.placeX, self.placeY, self.placeZ, self.strands[strand]
    local jointX, jointY, jointZ, dirX, dirY, dirZ = self.jointX, self.jointY, self.jointZ, self.dirX, self.dirY, self.dirZ
    local upX, upY, upZ, count, second = self.upX, self.upY, self.upZ, #joints, self.fittings[2]
    local lastSplit = second.strands ~= nil and second.strands[strand] or nil
    for index = 3, count - 2 do
        local place = index - 1
        jointX[index], jointY[index], jointZ[index] = drawBack(x, place), drawBack(y, place), drawBack(z, place)
        dirX[index], dirY[index], dirZ[index] = MathUtil.vector3Normalize(x[place + 1] - x[place - 1], y[place + 1] - y[place - 1],
            z[place + 1] - z[place - 1])
    end

    -- each joint keeps the roll of the one before, for the braid not to twist
    local lastX, lastY, lastZ = localDirectionToWorld(self.outlet, 0, 1, 0)
    for index = 1, count do
        local dx, dy, dz = dirX[index], dirY[index], dirZ[index]
        local along = lastX * dx + lastY * dy + lastZ * dz
        lastX, lastY, lastZ = MathUtil.vector3Normalize(lastX - dx * along, lastY - dy * along, lastZ - dz * along)
        upX[index], upY[index], upZ[index] = lastX, lastY, lastZ
    end

    -- the second end holds the last one: what it turns is shared by all of them
    local hand = second.node
    local handX, handY, handZ = localDirectionToWorld(hand, 0, 1, 0)
    local sideX, sideY, sideZ = MathUtil.crossProduct(dirX[count], dirY[count], dirZ[count], lastX, lastY, lastZ)
    local twist = math.atan2(handX * sideX + handY * sideY + handZ * sideZ, handX * lastX + handY * lastY + handZ * lastZ)
    twist = MathUtil.normalizeRotationForShortestPath(twist, self.twists[strand] or 0)
    self.twists[strand] = twist

    for index, joint in ipairs(joints) do
        local dx, dy, dz, rollX, rollY, rollZ = dirX[index], dirY[index], dirZ[index], upX[index], upY[index], upZ[index]
        local crossX, crossY, crossZ = MathUtil.crossProduct(dx, dy, dz, rollX, rollY, rollZ)
        local turn = twist * (index - 1) / (count - 1)
        local cos, sin = math.cos(turn), math.sin(turn)
        rollX, rollY, rollZ = rollX * cos + crossX * sin, rollY * cos + crossY * sin, rollZ * cos + crossZ * sin
        if index == count and self.isInHand then
            local lastDirX, lastDirY, lastDirZ = 0, 0, 1
            if lastSplit ~= nil then
                lastDirX, lastDirY, lastDirZ = lastSplit.dx, lastSplit.dy, lastSplit.dz
            end
            setDirection(joint, lastDirX, lastDirY, lastDirZ, worldDirectionToLocal(hand, rollX, rollY, rollZ))
        else
            setTranslation(joint, jointX[index], jointY[index], jointZ[index])
            setDirection(joint, dx, dy, dz, rollX, rollY, rollZ)
        end
    end
end

---Turns the strands of a cable to where they are shown, for one that has two
function RMS_Hose:turn()
    if #self.strands > 1 then
        self:readPlaces()
        if self.hasSides then
            self:turnSides()
        else
            self:laySides()
            self.hasSides = true
        end
    end
end

---Puts the joints of the tube along the hose
-- @param boolean hasMoved true for a hose that moved, false for one shown as it was looked at
function RMS_Hose:draw(hasMoved)
    self:show(hasMoved and self.time / PART or 1)
    if hasMoved then
        self:turn()
    end
    for strand = 1, #self.strands do
        self:bend(strand)
        self:drawStrand(strand)
    end
    if self.isPlugged then
        setWorldTranslation(self.plug, getWorldTranslation(self.outlet))
        setWorldRotation(self.plug, getWorldRotation(self.outlet))
    end
    self:bound()
end

---Takes the hose along with what carries both of its ends, as it hangs
-- @param float dt time since the last frame (ms)
-- @return boolean isCarried true while that moves, and until it stands still
function RMS_Hose:carry(dt)
    local carrier, last, pose = self.carrier, self.pose, self.lastPose
    pose[1], pose[2], pose[3] = getWorldTranslation(carrier)
    pose[4], pose[5], pose[6] = localDirectionToWorld(carrier, 1, 0, 0)
    pose[7], pose[8], pose[9] = localDirectionToWorld(carrier, 0, 1, 0)
    pose[10], pose[11], pose[12] = localDirectionToWorld(carrier, 0, 0, 1)
    self.pose, self.lastPose = pose, last
    if not self.hasPose then
        self.hasPose = true
        return false
    end
    local most = CARRIED_SPEED * dt / 1000
    if MathUtil.vector3Length(pose[1] - last[1], pose[2] - last[2], pose[3] - last[3]) < most
        and MathUtil.vector3Length(pose[4] - last[4], pose[5] - last[5], pose[6] - last[6]) < most
        and MathUtil.vector3Length(pose[7] - last[7], pose[8] - last[8], pose[9] - last[9]) < most then
        if self.carriedTime > 0 then
            self.carriedTime, self.restTime, self.stillTime = self.carriedTime - dt, 0, 0
            if self.carriedTime <= 0 then
                self:startLaying()
            end
            return true
        end
        return false
    end

    if self.laying ~= nil then
        self:stopLaying()
        if not self.isLaid then
            return true
        end
    end
    self.carriedTime = CARRIED_TIME
    local x, y, z = self.x, self.y, self.z
    for index = 0, self.count + 1 do
        local dx, dy, dz = x[index] - last[1], y[index] - last[2], z[index] - last[3]
        local right, up = dx * last[4] + dy * last[5] + dz * last[6], dx * last[7] + dy * last[8] + dz * last[9]
        local ahead = dx * last[10] + dy * last[11] + dz * last[12]
        x[index] = pose[1] + pose[4] * right + pose[7] * up + pose[10] * ahead
        y[index] = pose[2] + pose[5] * right + pose[8] * up + pose[11] * ahead
        z[index] = pose[3] + pose[6] * right + pose[9] * up + pose[12] * ahead
        self.lastX[index], self.lastY[index], self.lastZ[index] = x[index], y[index], z[index]
        self.partX[index], self.partY[index], self.partZ[index] = x[index], y[index], z[index]
        self.groundX[index] = math.huge
    end
    self.walls.count, self.time = 0, 0
    self:draw(true)
    return true
end

---Leaves the hose as it is while it is far from the camera, laid again once near if its ends went elsewhere
-- @return boolean isFar true while it is far
function RMS_Hose:getIsFar()
    local isFar = calcDistanceFrom(self.outlet, g_cameraManager:getActiveCamera()) > FAR
    if self.isFar and not isFar then
        for _, fitting in ipairs(self.fittings) do
            local x, y, z = localToWorld(fitting.node, 0, 0, fitting.place)
            if not self.isLaid or MathUtil.vector3Length(x - self.x[fitting.index], y - self.y[fitting.index], z - self.z[fitting.index])
                > self.step then
                if g_time - lastLaying < LAYING_INTERVAL then
                    return true
                end
                lastLaying = g_time
                -- a hand or what carries both ends goes on meanwhile
                if self.tool ~= nil or self.isHurried then
                    self:layAgain()
                else
                    self:startNear()
                end
                break
            end
        end
    end
    if isFar then
        self.handTime, self.walkX, self.fittings[2].node = nil, nil, self.inlet
    end
    self.isFar = isFar
    return isFar
end

---
function RMS_Hose:update(dt)
    if not entityExists(self.outlet) or not entityExists(self.inlet) or self:getIsFar()
        or self.carrier ~= nil and self.tool == nil and self:carry(dt) then
        return
    end
    if self.hasNewInlet then
        self:leaveFormerInlet()
    end
    if self.laying ~= nil then
        self:readHand(dt)
        self:goOnLaying()
        return
    end
    self.tyresTime, self.reachTime, self.restTime = self.tyresTime + dt, self.reachTime + dt, self.restTime + dt
    self.checkTime = self.checkTime + dt
    if self.tyresTime >= TYRES_INTERVAL and (self.tool ~= nil or self.restTime < REST_TIME) then
        self.tyresTime = 0
        self:readTyres()
    end
    self:readHand(dt)
    self.time, self.stillTime = self.time + dt, self.stillTime + dt
    local left = math.floor(self.time / PART)
    while left > 0 do
        local parts = math.min(left, STEP_PARTS)
        -- the hand goes on until the frame, that the last move does not reach
        local share = parts * PART / self.time
        self.time, left = self.time - parts * PART, left - parts
        if self:followEnds(share) then
            self.restTime, self.stillTime = 0, 0
        end
        self:followPlayer(share)
        if self.restTime < REST_TIME and self:move(parts, WAY_OUT) > SLOWEST and self.stillTime < SETTLE_TIME then
            self.restTime = 0
        end
    end
    if self.checkTime >= CHECK_INTERVAL then
        self:check()
    end
    if self.laying ~= nil or self.restTime >= REST_TIME then
        return
    end
    if self.reachTime >= REACH_INTERVAL and self.restTime == 0 then
        self.reachTime = 0
        self:measure()
        self:cross()
    end
    self:draw(true)
end
