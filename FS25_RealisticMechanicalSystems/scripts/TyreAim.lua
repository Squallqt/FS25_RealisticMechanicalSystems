-- Copyright © 2026 Squallqt. All rights reserved.

---Tyre or track a player on foot looks at
RMS_TyreAim = {}

RMS_TyreAim.REACH = 4 -- m

local REACH = RMS_TyreAim.REACH
local VEHICLE_RANGE = 15 -- m
local PARALLEL = 0.000001
local INTERVAL = 100 -- ms
local OUTLINE_STEPS = 12
local BELT_TURNS = 64 -- directions a track is measured in, half the sides of its outline
local BELT_INSET = 0.04 -- m its outline is drawn in, so that none of its sides stands off the belt, up to 3 m long

local target, timer = nil, 0

---Narrows the part of a ray that runs between two planes
-- @param float position place of the ray across the planes
-- @param float direction direction of the ray across the planes
-- @param float low place of the first plane
-- @param float high place of the second plane
-- @param float near start of the part (m)
-- @param float far end of the part (m)
-- @return float near start of the part, past its end when the ray misses
-- @return float far end of the part
local function clipRay(position, direction, low, high, near, far)
    if math.abs(direction) < PARALLEL then
        if position < low or position > high then
            return 1, 0
        end
        return near, far
    end
    local first, second = (low - position) / direction, (high - position) / direction
    return math.max(near, math.min(first, second)), math.min(far, math.max(first, second))
end

---Returns where a ray enters a tyre
-- @param table tyre visual wheel and tyre of RMS_TyreWear
-- @param table ray origin and direction of the ray
-- @return float? distance distance (m), nil when the ray misses
local function getTyreEntry(tyre, ray)
    local node, radius, halfWidth = tyre.visualPart.node, tyre.visualWheel.radius, tyre.visualWheel.width / 2
    local x, y, z = worldToLocal(node, ray.x, ray.y, ray.z)
    local dx, dy, dz = worldDirectionToLocal(node, ray.dx, ray.dy, ray.dz)
    local near, far = clipRay(x, dx, -halfWidth, halfWidth, 0, REACH)
    local across = dy * dy + dz * dz
    if across < PARALLEL then
        return near <= far and y * y + z * z <= radius * radius and near or nil
    end
    local middle = -(y * dy + z * dz) / across
    local spread = middle * middle - (y * y + z * z - radius * radius) / across
    if spread < 0 then
        return nil
    end
    spread = math.sqrt(spread)
    near, far = math.max(near, middle - spread), math.min(far, middle + spread)
    return near <= far and near or nil
end

---Returns the box around what a track turns on, its wheels and its rollers
-- @param table part track of RMS_TyreWear
-- @return entityId node node of the box
-- @return table low lowest corner (m)
-- @return table high highest corner (m)
-- @return table circles y, z and radius of each wheel and roller (m)
local function getTrackBox(part)
    local node = part.wheels[1].wheel.node
    local low, high, circles = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }, {}

    ---Adds a wheel or a roller to the box and to the circles
    -- @param entityId turning node it turns on
    -- @param float halfWidth half of its width (m)
    -- @param float radius its radius (m)
    local function add(turning, halfWidth, radius)
        local middle, reach = { localToLocal(turning, node, 0, 0, 0) }, { halfWidth, radius, radius }
        for axis, place in ipairs(middle) do
            low[axis], high[axis] = math.min(low[axis], place - reach[axis]), math.max(high[axis], place + reach[axis])
        end
        table.insert(circles, { y = middle[2], z = middle[3], radius = radius })
    end
    for _, entry in ipairs(part.wheels) do
        add(entry.wheel.driveNode, entry.wheel.physics.width / 2, entry.wheel.physics.radiusOriginal)
    end
    for _, entry in ipairs(part.crawlers) do
        for _, roller in ipairs(entry.crawler.rotatingParts) do
            add(roller.node, 0, roller.radius or 0)
        end
    end
    return node, low, high, circles
end

---Returns where a ray enters a track, its belt tight around its wheels and its rollers
-- @param table part track of RMS_TyreWear
-- @param table ray origin and direction of the ray
-- @return float? distance distance (m), nil when the ray misses
local function getTrackEntry(part, ray)
    local node, low, high, circles = getTrackBox(part)
    local x, y, z = worldToLocal(node, ray.x, ray.y, ray.z)
    local dx, dy, dz = worldDirectionToLocal(node, ray.dx, ray.dy, ray.dz)
    local near, far = clipRay(x, dx, low[1], high[1], 0, REACH)
    for turn = 1, BELT_TURNS do
        local up, along = math.sin(turn * math.pi / BELT_TURNS), math.cos(turn * math.pi / BELT_TURNS)
        local first, last = math.huge, -math.huge
        for _, circle in ipairs(circles) do
            local place = circle.y * up + circle.z * along
            first = math.min(first, place - circle.radius + BELT_INSET)
            last = math.max(last, place + circle.radius - BELT_INSET)
        end
        near, far = clipRay(y * up + z * along, dy * up + dz * along, first, last, near, far)
    end
    return near <= far and near or nil
end

---Returns where a ray enters a tyre or track, the closest of twin tyres
-- @param table part tyre or track of RMS_TyreWear
-- @param table ray origin and direction of the ray
-- @return float? distance distance (m), nil when the ray misses
-- @return table? tyre tyre it enters, nil for a track
local function getPartEntry(part, ray)
    if part.isTrack then
        return getTrackEntry(part, ray)
    end
    local closest, closestTyre = nil, nil
    for _, tyre in ipairs(part.tyres) do
        -- a support wheel may be drawn in two places, one of them hidden
        local isShown = not part.isSupport or getEffectiveVisibility(tyre.visualPart.node)
        local entry = isShown and getTyreEntry(tyre, ray) or nil
        if entry ~= nil and (closest == nil or entry < closest) then
            closest, closestTyre = entry, tyre
        end
    end
    return closest, closestTyre
end

---Returns the tyre or track a player looks at, in front of anything else
-- @param table player player
-- @return table? vehicle vehicle it is on, nil without any
-- @return table? part tyre or track of RMS_TyreWear
-- @return table? tyre tyre of the part, nil for a track
-- @return float? distance distance from the eyes of the player (m)
function RMS_TyreAim.getLookedAt(player)
    local ray = {}
    ray.x, ray.y, ray.z, ray.dx, ray.dy, ray.dz = player.targeter:getLastLookRay()
    if ray.x == nil then
        return nil
    end
    local closest, lookedVehicle, lookedPart, lookedTyre = REACH, nil, nil, nil
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if vehicle.rootNode ~= nil and calcDistanceFrom(vehicle.rootNode, player.rootNode) < VEHICLE_RANGE
            and RMS_TyreWear.getIsFollowed(vehicle) then
            for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
                if not part.isCovered then
                    local entry, tyre = getPartEntry(part, ray)
                    if entry ~= nil and entry < closest then
                        closest, lookedVehicle, lookedPart, lookedTyre = entry, vehicle, part, tyre
                    end
                end
            end
        end
    end

    -- bodywork or another vehicle may stand before the tyre
    local hit = player.targeter.closestTargetsByKey[PlayerInputComponent]
    if lookedPart ~= nil and hit ~= nil and hit.distance < closest - 0.1 then
        return nil
    end
    return lookedVehicle, lookedPart, lookedTyre, closest
end

---Returns the outline of a tyre or track
-- @param table part tyre or track of RMS_TyreWear
-- @param table? tyre tyre of the part, nil for a track
-- @return entityId node node of the points
-- @return table points points (m)
local function getOutline(part, tyre)
    local points = {}
    if tyre ~= nil then
        local radius, halfWidth = tyre.visualWheel.radius, tyre.visualWheel.width / 2
        for step = 1, OUTLINE_STEPS do
            local angle = step * 2 * math.pi / OUTLINE_STEPS
            table.insert(points, { -halfWidth, radius * math.cos(angle), radius * math.sin(angle) })
            table.insert(points, { halfWidth, radius * math.cos(angle), radius * math.sin(angle) })
        end
        return tyre.visualPart.node, points
    end
    local node, low, high = getTrackBox(part)
    for corner = 0, 7 do
        table.insert(points, { corner % 2 == 0 and low[1] or high[1], math.floor(corner / 2) % 2 == 0 and low[2] or high[2],
            corner < 4 and low[3] or high[3] })
    end
    return node, points
end

---Returns the tyre looked at whose air a tool may move
-- @return table? vehicle vehicle, nil without such a tyre
-- @return table? part tyre part of RMS_TyreWear
-- @return table? tyre tyre of the part
function RMS_TyreAim.getTyre()
    if target == nil or target.isKept or target.vehicle.isDeleted or target.reading.air == nil then
        return nil
    end
    return target.vehicle, target.part, target.tyre
end

---Forgets the tyre or track looked at
function RMS_TyreAim.clear()
    target = nil
end

---Follows the look of the player, on its interval
-- @param table player player
-- @param float dt time since the last frame (ms)
-- @param boolean canLook false while the player does something else
function RMS_TyreAim.update(player, dt, canLook)
    if not canLook then
        target = nil
        return
    end
    timer = timer + dt
    if timer < INTERVAL then
        return
    end
    timer = 0
    -- the card of a tyre a tool works on stays, wherever the player looks
    local tool, vehicle, part, tyre, isKept = player:getHeldHandTool(), nil, nil, nil, false
    local isTyreTool = tool ~= nil and tool.writeRMSTyreWork ~= nil
    if isTyreTool then
        vehicle, part, tyre, isKept = tool:getRMSTyreAtWork()
    end
    if vehicle == nil or vehicle.isDeleted or isKept then
        local other, otherPart, otherTyre = RMS_TyreAim.getLookedAt(player)
        if isKept and other ~= nil and otherTyre ~= tyre then
            tool:leaveRMSTyre()
        end
        if other ~= nil or not isKept or vehicle.isDeleted then
            vehicle, part, tyre, isKept = other, otherPart, otherTyre, false
        end
    end
    if vehicle == nil then
        target = nil
        return
    end
    local node, points = getOutline(part, tyre)
    target = { vehicle = vehicle, node = node, points = points, part = part, tyre = tyre, isKept = isKept,
        reading = RMS_TyreWorkshop.readPart(vehicle, part, tyre) }
    if isTyreTool and RMS_TyreAim.getTyre() ~= nil then
        tool:writeRMSTyreWork(target.reading)
    end
end

---Returns the ground a tyre stands on, that its full radius would sink under once it is squashed
-- @param table part tyre or track of RMS_TyreWear
-- @param table? tyre tyre of the part, nil for a track
-- @return float height height in the world (m), under anything for a track and a support wheel
local function getGroundHeight(part, tyre)
    local entry = part.wheels[1]
    if tyre == nil or entry == nil then
        return -math.huge
    end
    local _, hubY = getWorldTranslation(tyre.visualPart.node)
    return hubY - entry.wheel.physics.radius + part.drop + RMS_TyreLook.getHubLoss(part, tyre.visualPart)
        - (part.look ~= nil and part.look.space or 0)
end

---Returns the frame of an outline on the screen
-- @param entityId node node of the points
-- @param table points points (m)
-- @param float ground height in the world the outline stops at (m)
-- @return float? left left (screen), nil when a part of it stands behind the camera
-- @return float? right right (screen)
-- @return float? bottom bottom (screen)
-- @return float? top top (screen)
local function getScreenFrame(node, points, ground)
    local left, right, bottom, top = 1, 0, 1, 0
    for _, point in ipairs(points) do
        local worldX, worldY, worldZ = localToWorld(node, point[1], point[2], point[3])
        local x, y, z = project(worldX, math.max(worldY, ground), worldZ)
        if z > 1 then
            return nil
        end
        left, right, bottom, top = math.min(left, x), math.max(right, x), math.min(bottom, y), math.max(top, y)
    end
    return math.max(left, 0.005), math.min(right, 0.995), math.max(bottom, 0.005), math.min(top, 0.995)
end

---Draws the card of the tyre or track looked at
function RMS_TyreAim.draw()
    -- the look is followed on foot alone
    if g_localPlayer == nil or g_localPlayer:getIsInVehicle() then
        target = nil
    end
    if target == nil or target.vehicle.isDeleted or g_gui:getIsGuiVisible() then
        return
    end
    RMS_TyrePanel.drawLookedAt(target.reading, getScreenFrame(target.node, target.points, getGroundHeight(target.part, target.tyre)))
end
