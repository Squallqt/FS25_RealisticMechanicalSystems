-- Copyright © 2026 Squallqt. All rights reserved.

---Battery of a machine, and where a cable goes in under its hull on the way to it or to its cab
RMS_BatteryPosts = {}

local SIDES = {
    LEFT = { x = 1, z = 0, textKey = "rms_battery_side_left" },
    RIGHT = { x = -1, z = 0, textKey = "rms_battery_side_right" },
    FRONT = { x = 0, z = 1, textKey = "rms_battery_side_front" },
    REAR = { x = 0, z = -1, textKey = "rms_battery_side_rear" }
}
local FAMILIES = {
    TRACTOR = { side = "RIGHT", mark = "ROOM", ahead = -0.1, height = 0.9, sillAhead = 0.75 },
    TRACTORSL = { side = "LEFT", mark = "SEAT", ahead = 1.2, height = 1, sillAhead = 0.75 },
    HARVESTER = { side = "LEFT", mark = "SEAT", ahead = -2.75, height = 1.1, sillAhead = 0.15 },
    MOWER = { side = "RIGHT", mark = "SEAT", ahead = -0.7, height = 1.2, sillAhead = 0.75 },
    FORAGE_HARVESTER = { side = "RIGHT", mark = "ROOM", ahead = -0.3, height = 0.95, sillAhead = 0.15 },
    ROOT_HARVESTER = { side = "LEFT", mark = "ENGINE", ahead = 0.9, height = 1.2, sillAhead = 0.3 },
    SPECIALTY_HARVESTER = { side = "LEFT", mark = "ROOM", ahead = 0.35, height = 1.1, sillAhead = 0.4 },
    SUGARCANE_HARVESTER = { side = "LEFT", mark = "ROOM", ahead = 0.2, height = 1.3, sillAhead = 0.5 },
    SPRAYER = { side = "LEFT", mark = "ROOM", ahead = 3.4, height = 1.6, sillAhead = 0.4 },
    LOADER_COMPACT = { side = "REAR", ahead = 0, height = 0.95, sillAhead = 0.65 },
    FORKLIFTS = { side = "RIGHT", mark = "ROOM", ahead = -0.1, height = 0.7, sillAhead = 0.65 },
    WHEEL_LOADER = { side = "REAR", ahead = 0.3, height = 1.2, sillAhead = 0.25 },
    TELEHANDLER = { side = "RIGHT", mark = "ROOM", ahead = 0, height = 0.75, sillAhead = 0.45 },
    FORESTRY = { side = "LEFT", mark = "ENGINE", ahead = 0.4, height = 1.3, sillAhead = 0.35 },
    FORESTRYFORWARDERS = { side = "LEFT", mark = "SEAT", ahead = 0.4, height = 1.3, sillAhead = 0.35 },
    TRUCKS = { side = "LEFT", mark = "TYRE", ahead = -0.6, height = 0.85, sillAhead = 0.3 },
    ROAD_HEAVY = { side = "LEFT", mark = "TYRE", ahead = -0.6, height = 0.85, sillAhead = 0.3 },
    ROAD_LIGHT = { side = "FRONT", ahead = 0.3, height = 0.95, sillAhead = 0.3 }
}
local POST_GAP = 0.16 -- m between both leads
local TYRE_GAP = 0.15 -- m from a tyre to a cable
local OUTSIDE, SIDE_SHARE = 1, 0.3 -- m off the outline of a machine its hull is looked for from, least share of the machine out of its middle
local INSETS = { 0.45, 0.6, 0.3, 0.15 } -- m from the side of the hull to a cable under it, behind the steps first
local HIGHEST = 1 -- m over the battery the underside of a machine is looked for up to
local LOWEST = 0.05 -- m above the ground
local INSIDE = 0.15 -- m a cable goes on in the hull, out of sight
local SILL_DEPTH = 0.55 -- m from the seat down to the floor of the cab
local LOOK_REACH = 3 -- m, from the eyes of a player to the machine aimed at
local RANGE = 15 -- m, to the middle of a machine whose battery a player or a cable may reach
local SWITCH_GAIN = 0.5 -- m of cable saved by the other side of a cab for it to go in there
local LOW_HEIGHT = 0.3 -- m above the ground what a cable on it goes around is looked for at, over a kerb
local MOST_ASIDE, ASIDE_STEP = 3, 0.5 -- m, furthest and next place aside of its way a cable goes around by
local ASIDE_SHARES = { 0.5, 0.3, 0.7, 0.1, 0.9 } -- shares of its way it goes aside at
local FOOT_GAP, FOOT_HEIGHT = 0.9, 0.013 -- m, from the battery out to clamps on the ground, from the ground to their middle

local FOOT_PLACES = {
    { 0, 0 }, { -0.3, 0 }, { 0.3, 0 }, { 0, 0.4 }, { 0, -0.4 }, { -0.3, 0.4 }, { -0.3, -0.4 }, { 0.3, 0.4 }, { 0.3, -0.4 },
    { 0, 0.8 }, { 0, -0.8 }, { -0.3, 0.8 }, { -0.3, -0.8 }, { 0.3, 0.8 }, { 0.3, -0.8 }
}
local FOOT_ROOM = { 0.17, 0.045, 0.2 } -- m, half of the room both clamps take aside, up and out
local FOOT_ABOVE, FOOT_STEP = 0.047, 0.3 -- m, from their middle to the middle of that room, most up or down from the first place
local HULL_WAIT = 1000 -- ms a machine in the physics is waited for at the most, one whose hull nothing ever meets

local surfaceHit, lookHit, footHit, hullHit = {}, {}, {}, {}

---
function surfaceHit:onSurfaceHit(object, x, y, z, distance, nx, ny, nz, subShapeIndex, shapeId)
    if distance < self.distance and not getHasTrigger(object)
        and g_currentMission.vehicleSystem:getVehicleByNodeId(object, shapeId) == self.vehicle then
        self.object, self.distance, self.x, self.y, self.z = object, distance, x, y, z
    end
    return true
end

---Returns the part of the hull of a machine a ray meets first, and where
-- @param table vehicle vehicle
-- @param float x start x (vehicle)
-- @param float y start y (vehicle)
-- @param float z start z (vehicle)
-- @param float dx direction x (vehicle)
-- @param float dy direction y (vehicle)
-- @param float dz direction z (vehicle)
-- @param float distance length of the ray (m)
-- @return entityId? node component met, nil without any
-- @return float? x place x (vehicle)
-- @return float? y place y (vehicle)
-- @return float? z place z (vehicle)
local function findHull(vehicle, x, y, z, dx, dy, dz, distance)
    x, y, z = localToWorld(vehicle.rootNode, x, y, z)
    dx, dy, dz = localDirectionToWorld(vehicle.rootNode, dx, dy, dz)
    surfaceHit.vehicle, surfaceHit.object, surfaceHit.distance = vehicle, nil, math.huge
    raycastAll(x, y, z, dx, dy, dz, distance, "onSurfaceHit", surfaceHit, CollisionFlag.VEHICLE)
    for _, component in ipairs(vehicle.components) do
        if component.node == surfaceHit.object then
            return component.node, worldToLocal(vehicle.rootNode, surfaceHit.x, surfaceHit.y, surfaceHit.z)
        end
    end
    return nil, nil, nil, nil
end

---Returns how far out the side of the hull of a machine is, across or along it
-- @param table vehicle vehicle
-- @param table side side
-- @param float along place along the side (m)
-- @param float height height above the ground (m)
-- @return float out place of the side (m)
local function getSideOut(vehicle, side, along, height)
    local size, isAcross = vehicle.size, side.x ~= 0
    local length, middle, way = size.length, size.lengthOffset, side.z
    if isAcross then
        length, middle, way = size.width, size.widthOffset, side.x
    end
    local outside, inside = middle + way * (length / 2 + OUTSIDE), middle + way * length * SIDE_SHARE
    local node, x, _, z = findHull(vehicle, isAcross and outside or along, height, isAcross and along or outside, -side.x, 0, -side.z,
        math.abs(outside - inside))
    if node == nil then
        return inside
    end
    return isAcross and x or z
end

---Returns where a cable goes in under the hull of a machine, near one of its sides: the lowest part of the hull there
-- @param table vehicle vehicle
-- @param table side side it comes from
-- @param float along place along the side (m)
-- @param float height height above the ground of what it goes to (m)
-- @return table place node, x, y, z, height, lead and inset of the place
local function createPlace(vehicle, side, along, height)
    local out, root, isAcross, way = getSideOut(vehicle, side, along, height), vehicle.rootNode, side.x ~= 0, side.x + side.z
    for _, inset in ipairs(INSETS) do
        local across = out - way * inset
        local node, x, y, z = findHull(vehicle, isAcross and across or along, LOWEST, isAcross and along or across, 0, 1, 0, height + HIGHEST)
        if node ~= nil then
            local placeX, placeY, placeZ = localToLocal(root, node, x, y + INSIDE, z)
            return { node = node, x = placeX, y = placeY, z = placeZ, height = y, lead = INSIDE + inset, inset = inset }
        end
    end
    local across = out - way * INSETS[1]
    return { node = root, x = isAcross and across or along, y = height, z = isAcross and along or across, height = height,
        lead = INSETS[1], inset = INSETS[1] }
end

---Returns the tyres of a machine on one of its sides, and the room between its first and its last ones
-- @param table vehicle vehicle
-- @param table side side
-- @return table tyres place along the machine and reach of each (m)
-- @return float front rear edge of the first tyre (m)
-- @return float rear front edge of the last tyre (m)
local function getTyres(vehicle, side)
    local tyres, front, rear = {}, nil, nil
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local x, _, z = localToLocal(wheel.driveNode, vehicle.rootNode, 0, 0, 0)
        local radius = wheel.physics.radius
        front, rear = math.max(front or z - radius, z - radius), math.min(rear or z + radius, z + radius)
        if x * side.x > 0 then
            table.insert(tyres, { z = z, reach = radius + TYRE_GAP })
        end
    end
    return tyres, front or vehicle.size.lengthOffset, rear or vehicle.size.lengthOffset
end

---Returns the nearest place along a machine that no tyre stands at
-- @param table tyres tyres of its side
-- @param float along place along the machine (m)
-- @return float along place along the machine (m)
local function clearTyres(tyres, along)
    local ahead, behind = along, along
    for _ = 1, #tyres do
        for _, tyre in ipairs(tyres) do
            ahead = math.abs(ahead - tyre.z) < tyre.reach and tyre.z + tyre.reach or ahead
            behind = math.abs(behind - tyre.z) < tyre.reach and tyre.z - tyre.reach or behind
        end
    end
    return ahead - along < along - behind and ahead or behind
end

---Returns how far along the side of a machine the battery of its family is
-- @param table vehicle vehicle
-- @param table side side of the battery
-- @param table family family: mark it is measured from, and m ahead of it, or share of the way from the seat to the exhaust
-- @param float seatZ place of the seat along the machine (m)
-- @return float along place along the machine (m)
local function getBatteryAlong(vehicle, side, family, seatZ)
    local tyres, front, rear = getTyres(vehicle, side)
    local along = (front + rear) / 2
    local exhaustNode = vehicle.spec_RealisticMechanicalSystems.exhaustNode
    if family.mark == "TYRE" then
        along = front + family.ahead
    elseif family.mark == "SEAT" then
        along = seatZ + family.ahead
    elseif family.mark == "ROOM" then
        along = along + family.ahead
    elseif exhaustNode ~= nil then
        local _, _, exhaustZ = localToLocal(exhaustNode, vehicle.rootNode, 0, 0, 0)
        along = seatZ + (exhaustZ - seatZ) * family.ahead
    end
    return clearTyres(tyres, along)
end

---Returns the battery of a machine by its family, and where cables go in under the hull to it and to the cab
-- @param table vehicle vehicle
-- @return table posts posts of the machine
local function locatePosts(vehicle)
    local family = FAMILIES[RMS_Fluids.getVehicleCategory(vehicle)] or FAMILIES[RMS_Fluids.getProfileName(vehicle)]
    local side, size, root = SIDES[family.side], vehicle.size, vehicle.rootNode
    local character = vehicle.spec_enterable.vehicleCharacter
    local _, seatY, seatZ = localToLocal(character ~= nil and character.characterNode or root, root, 0, 0, 0)
    local isAcross = side.x ~= 0
    local along = isAcross and getBatteryAlong(vehicle, side, family, seatZ) or size.widthOffset + family.ahead

    local places, cabs = {}, {}
    for index, way in ipairs({ 1, -1 }) do
        places[index] = createPlace(vehicle, side, along + way * POST_GAP / 2, family.height)
    end
    for index, sillSide in ipairs({ SIDES.LEFT, SIDES.RIGHT }) do
        cabs[index] = createPlace(vehicle, sillSide, clearTyres(getTyres(vehicle, sillSide), seatZ + family.sillAhead),
            math.max(seatY - SILL_DEPTH, LOWEST))
    end
    local out = getSideOut(vehicle, side, along, family.height)
    return { side = side, sideName = family.side, places = places, cabs = cabs,
        batteryX = isAcross and out or along, batteryZ = isAcross and along or out,
        hull = { { size.widthOffset - size.width / 2, 0, size.lengthOffset - size.length / 2,
            size.widthOffset + size.width / 2, size.height, size.lengthOffset + size.length / 2 } } }
end

---
function hullHit:onHullHit(object)
    self.isMet = self.isMet or g_currentMission:getNodeObject(object) == self.vehicle
    return not self.isMet
end

---Tells whether something meets the hull of a machine, nothing does in the frame the game adds it to the physics
-- @param table vehicle vehicle
-- @return boolean isMet true once something does
local function getIsHullMet(vehicle)
    local size, root = vehicle.size, vehicle.rootNode
    local x, y, z = localToWorld(root, size.widthOffset, size.height / 2, size.lengthOffset)
    local rx, ry, rz = getWorldRotation(root)
    hullHit.vehicle, hullHit.isMet = vehicle, false
    overlapBox(x, y, z, rx, ry, rz, size.width / 2, size.height / 2, size.length / 2, "onHullHit", hullHit, CollisionFlag.VEHICLE, true, true, true, true)
    return hullHit.isMet
end

---Tells whether the places of the battery of a machine can be looked for already
-- @param table? vehicle vehicle, nil for none to wait for
-- @return boolean isReady true once they can, or for a machine without any
function RMS_BatteryPosts.getIsReady(vehicle)
    local spec = vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems or nil
    if spec == nil or spec.batteryPosts ~= nil or getIsHullMet(vehicle) then
        return true
    end
    spec.hullTime = vehicle.isAddedToPhysics and (spec.hullTime or g_time) or nil
    return spec.hullTime ~= nil and g_time - spec.hullTime > HULL_WAIT
end

---Returns the battery of a machine, where the positive then the negative lead go in, and the cable of a PC, left then right
-- @param table vehicle tracked machine
-- @return table posts side, sideName, places, cabs and place of the battery on the side (vehicle)
function RMS_BatteryPosts.get(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec.batteryPosts ~= nil then
        return spec.batteryPosts
    end
    local posts = locatePosts(vehicle)
    if RMS_BatteryPosts.getIsReady(vehicle) then
        spec.batteryPosts = posts
    end
    return posts
end

---Returns the distance between two places
-- @param table from first place
-- @param table to second place
-- @return float distance distance (m)
local function getDistance(from, to)
    return MathUtil.vector3Length(to.x - from.x, to.y - from.y, to.z - from.z)
end

---Returns the length of the shortest way between both ends of a cable, straight or by one place aside of what stands between them
-- @param table first first end: x, y, z and its vehicle, left aside
-- @param table second second end, its machine left aside
-- @param boolean isOnGround true for a cable on the ground
-- @return float length length (m), math.huge without a way
local function getWay(first, second, isOnGround)

    ---Tells whether nothing stands between two places
    -- @param table from first place
    -- @param table to second place
    -- @return boolean isFree true with nothing between them
    local function getIsFree(from, to)
        return RMS_Utils.getIsClear(from.x, from.y, from.z, to.x, to.y, to.z, second.vehicle, first.vehicle, isOnGround)
    end

    if getIsFree(first, second) then
        return getDistance(first, second)
    end
    local dx, dy, dz, shortest = second.x - first.x, second.y - first.y, second.z - first.z, math.huge
    local way = math.max(MathUtil.vector2Length(dx, dz), 0.001)
    for aside = ASIDE_STEP, MOST_ASIDE, ASIDE_STEP do
        for _, share in ipairs(ASIDE_SHARES) do
            for turn = -1, 1, 2 do
                local place = { x = first.x + dx * share + dz / way * aside * turn, y = first.y + dy * share,
                    z = first.z + dz * share - dx / way * aside * turn }
                local length = getDistance(first, place) + getDistance(place, second)
                if length < shortest and getIsFree(first, place) and getIsFree(place, second) then
                    shortest = length
                end
            end
        end
    end
    return shortest
end

---Returns the place on the ground under an end of a cable, at the height what the cable goes around is looked for at
-- @param table cableEnd end of the cable
-- @return table place x, y, z and vehicle of the place
local function getLowPlace(cableEnd)
    return { vehicle = cableEnd.vehicle, x = cableEnd.x, y = cableEnd.y - cableEnd.height + LOW_HEIGHT, z = cableEnd.z }
end

---Returns the length of cable between its ends around what stands there but the wheels: tight between them, or along the ground
-- @param table first first end
-- @param table second second end, on a machine
-- @return float length length (m), math.huge without a way
local function getLength(first, second)
    local dx, dz, tight, heights = second.x - first.x, second.z - first.z, math.huge, first.height + second.height
    if dx * first.outX + dz * first.outZ >= 0 and dx * second.outX + dz * second.outZ <= 0 then
        tight = getWay(first, second, false)
    end
    if tight <= heights + MathUtil.vector2Length(dx, dz) then
        return tight
    end
    return math.min(tight, heights + getWay(getLowPlace(first), getLowPlace(second), true))
end

---Returns the end of a cable where it comes out from under the side of a machine
-- @param table vehicle machine
-- @param table place place it goes in at
-- @param table side side of the machine it is on
-- @return table cableEnd vehicle, x, y, z, height above the ground, outX and outZ, the way out of the machine
local function getExit(vehicle, place, side)
    local x, y, z = localToWorld(place.node, place.x + side.x * place.inset, place.y - INSIDE, place.z + side.z * place.inset)
    local outX, _, outZ = localDirectionToWorld(place.node, side.x, 0, side.z)
    return { vehicle = vehicle, x = x, y = y, z = z, height = place.height, outX = outX, outZ = outZ }
end

---Returns the end of a cable that comes out of a trolley
-- @param table trolley trolley
-- @param entityId outlet outlet of the cable
-- @return table cableEnd vehicle, x, y, z and height above the ground, on no side
local function getOutlet(trolley, outlet)
    local _, height, _ = localToLocal(outlet, trolley.rootNode, 0, 0, 0)
    local x, y, z = getWorldTranslation(outlet)
    return { vehicle = trolley, x = x, y = y, z = z, height = height, outX = 0, outZ = 0 }
end

---Tells whether a place is close enough to a machine for a cable to be worth measuring
-- @param table vehicle vehicle
-- @param float x place x (world)
-- @param float y place y (world)
-- @param float z place z (world)
-- @return boolean isNear true close to it
local function getIsNear(vehicle, x, y, z)
    local middleX, middleY, middleZ = getWorldTranslation(vehicle.rootNode)
    return MathUtil.vector3Length(x - middleX, y - middleY, z - middleZ) < RANGE
end

---Returns the length of cable from the hand of a player to the battery of a machine, by its longest lead
-- @param table vehicle tracked machine
-- @param float x place x (world)
-- @param float y place y (world)
-- @param float z place z (world)
-- @param float height height of the place above the ground (m)
-- @return float length length (m), math.huge far from the machine
function RMS_BatteryPosts.getLengthTo(vehicle, x, y, z, height)
    if not getIsNear(vehicle, x, y, z) then
        return math.huge
    end
    local posts, longest, hand = RMS_BatteryPosts.get(vehicle), 0, { x = x, y = y, z = z, height = height, outX = 0, outZ = 0 }
    for _, place in ipairs(posts.places) do
        longest = math.max(longest, place.lead + getLength(hand, getExit(vehicle, place, posts.side)))
    end
    return longest
end

---Returns the length of lead a charger needs from its trolley to the battery of a machine, by its longest one
-- @param table vehicle tracked machine
-- @param table trolley trolley
-- @param table outlets outlets of the positive then the negative lead
-- @return float length length (m), math.huge far from the machine
function RMS_BatteryPosts.getLeadLength(vehicle, trolley, outlets)
    local x, y, z = getWorldTranslation(outlets[1])
    if not getIsNear(vehicle, x, y, z) then
        return math.huge
    end
    local posts, longest = RMS_BatteryPosts.get(vehicle), 0
    for index, place in ipairs(posts.places) do
        longest = math.max(longest, place.lead + getLength(getOutlet(trolley, outlets[index]), getExit(vehicle, place, posts.side)))
    end
    return longest
end

---Returns the length of cable between the batteries of two machines, by its longest lead
-- @param table firstVehicle first tracked machine
-- @param table secondVehicle second tracked machine
-- @return float length length (m), math.huge far from each other
function RMS_BatteryPosts.getLengthBetween(firstVehicle, secondVehicle)
    if not getIsNear(firstVehicle, getWorldTranslation(secondVehicle.rootNode)) then
        return math.huge
    end
    local first, second, longest = RMS_BatteryPosts.get(firstVehicle), RMS_BatteryPosts.get(secondVehicle), 0
    for index, place in ipairs(first.places) do
        local other = second.places[index]
        longest = math.max(longest, place.lead + other.lead
            + getLength(getExit(firstVehicle, place, first.side), getExit(secondVehicle, other, second.side)))
    end
    return longest
end

---Returns the length of cable from a trolley to the cab of a machine, by its nearest side
-- @param table vehicle tracked machine
-- @param table trolley trolley
-- @param entityId outlet outlet of the cable
-- @param table? sill place it already goes in by, kept until the other side is clearly nearer
-- @return float length length (m), math.huge far from the machine
-- @return table? place place it goes in at, nil far from the machine
-- @return table? side side of the machine
function RMS_BatteryPosts.getLengthToCab(vehicle, trolley, outlet, sill)
    local x, y, z = getWorldTranslation(outlet)
    if not getIsNear(vehicle, x, y, z) then
        return math.huge, nil, nil
    end
    local cabs, cableEnd = RMS_BatteryPosts.get(vehicle).cabs, getOutlet(trolley, outlet)
    local left = cabs[1].lead + getLength(cableEnd, getExit(vehicle, cabs[1], SIDES.LEFT))
    local right = cabs[2].lead + getLength(cableEnd, getExit(vehicle, cabs[2], SIDES.RIGHT))
    if left < right + (sill == cabs[1] and SWITCH_GAIN or sill == cabs[2] and -SWITCH_GAIN or 0) or left == right and sill == cabs[1] then
        return left, cabs[1], SIDES.LEFT
    end
    return right, cabs[2], SIDES.RIGHT
end

---Creates a node where a cable goes in under a machine, its z axis going up into the hull
-- @param table place place
-- @param table side side of the machine it comes from
-- @return entityId node node
function RMS_BatteryPosts.createNode(place, side)
    local node = createTransformGroup("cableEntry")
    link(place.node, node)
    setTranslation(node, place.x, place.y, place.z)
    setDirection(node, 0, 1, 0, side.x, 0, side.z)
    return node
end

---
function footHit:onFootHit(object)
    self.isMet = self.isMet or object ~= 0 and not getHasTrigger(object)
    return not self.isMet
end

---Returns the first free place on the ground in front of the battery of a machine
-- @param table vehicle tracked machine
-- @return float x place x (world)
-- @return float y place y (world)
-- @return float z place z (world)
-- @return float outX way out of the machine x
-- @return float outZ way out of the machine z
function RMS_BatteryPosts.getFoot(vehicle)
    local posts = RMS_BatteryPosts.get(vehicle)
    local exit = getExit(vehicle, posts.places[1], posts.side)
    local fromY, outX, outZ = exit.y, exit.outX, exit.outZ
    local fromX, fromZ = exit.x + outX * FOOT_GAP, exit.z + outZ * FOOT_GAP
    local firstY
    for _, place in ipairs(FOOT_PLACES) do
        local x, z = fromX + outX * place[1] + outZ * place[2], fromZ + outZ * place[1] - outX * place[2]
        local terrainHeight = getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z)
        local object, _, height = RaycastUtil.raycastClosest(x, fromY, z, 0, -1, 0, math.max(fromY - terrainHeight, 0) + FOOT_GAP,
            RMS_Utils.GROUND_MASK)
        local y = (object ~= nil and height or terrainHeight) + FOOT_HEIGHT
        firstY = firstY or y
        footHit.isMet = false
        overlapBox(x, y + FOOT_ABOVE, z, 0, MathUtil.getYRotationFromDirection(outX, outZ), 0, FOOT_ROOM[1], FOOT_ROOM[2], FOOT_ROOM[3], "onFootHit",
            footHit, RMS_Utils.WALL_MASK, true, true, true, true)
        if not footHit.isMet and math.abs(y - firstY) < FOOT_STEP then
            return x, y, z, outX, outZ
        end
    end
    return fromX, firstY, fromZ, outX, outZ
end

---Tells whether a node is out of a machine on the side of its battery
-- @param table vehicle tracked machine
-- @param table posts posts of the machine
-- @param entityId node node
-- @return boolean isOnSide true on that side
local function getIsOnSide(vehicle, posts, node)
    local x, _, z = localToLocal(node, vehicle.rootNode, 0, 0, 0)
    return (x - posts.batteryX) * posts.side.x + (z - posts.batteryZ) * posts.side.z > 0
end

---
function lookHit:onLookHit(object, x, y, z, distance, nx, ny, nz, subShapeIndex, shapeId)
    if distance < self.distance and not getHasTrigger(object) then
        self.vehicle, self.distance = g_currentMission.vehicleSystem:getVehicleByNodeId(object, shapeId), distance
    end
    return true
end

---Returns the machine a player aims at from the side of its battery: anywhere on it, on its tyres or on a tool attached along it
-- @param table player player
-- @return table? machine tracked machine, nil without any
function RMS_BatteryPosts.findMachine(player)
    local x, y, z, dx, dy, dz = player.targeter:getLastLookRay()
    if x == nil then
        return nil
    end
    lookHit.vehicle, lookHit.distance = nil, LOOK_REACH
    raycastAll(x, y, z, dx, dy, dz, LOOK_REACH, "onLookHit", lookHit, RMS_Utils.WALL_MASK)
    local aimed = lookHit.vehicle
    local tyreVehicle, _, _, tyreDistance = RMS_TyreAim.getLookedAt(player)
    if tyreVehicle ~= nil and tyreDistance < lookHit.distance then
        aimed = tyreVehicle
    end
    if aimed == nil then
        return nil
    end
    local machine = aimed.spec_RealisticMechanicalSystems ~= nil and aimed or aimed.rootVehicle
    local spec = machine.spec_RealisticMechanicalSystems
    if spec == nil or spec.isUntracked then
        return nil
    end
    local posts = RMS_BatteryPosts.get(machine)
    local isAlong = machine == aimed or RMS_Utils.getRayBoxesEntry(machine.rootNode, posts.hull, x, y, z, dx, dy, dz, LOOK_REACH) < LOOK_REACH
    return isAlong and getIsOnSide(machine, posts, player.rootNode) and machine or nil
end

---Returns the text telling on which side of a machine its battery is
-- @param table vehicle tracked machine
-- @return string text text
function RMS_BatteryPosts.getSideText(vehicle)
    return g_i18n:getText(RMS_BatteryPosts.get(vehicle).side.textKey)
end
