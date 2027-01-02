-- Copyright © 2026 Squallqt. All rights reserved.

---Hitch, coupling, hose, socket, park brake and chock points a player on foot sees around him, and the one he looks at
RMS_HitchAim = {}

local INTERVAL = 250 -- ms
local VEHICLE_RANGE = 30 -- m
local RANGE = 7 -- m
local REACH = 3.2 -- m
RMS_HitchAim.REACH = REACH
local NEAR = 2 -- m
local AIM_RADIUS = 0.07 -- share of the screen height
local SIGHT_MARGIN = 0.75 -- m
local FRAME_MARGIN = 1.5 -- m an open frame, drawn thinner than the shape it collides with, hides nothing of its own hitch within
local SIZE = { NEAR = 60, FAR = 30, LOOKED = 72, HOSE_LOOKED = 30, READABLE = 20 }
local GROWTH = 1.2 -- share of its size the pictogram of a hose grows to under the eyes
local FAR_ALPHA = 0.5
local TIGHT = 0.03 -- m
local TIGHT_MARGIN = 0.001 -- m
local TIGHT_PASSES = 20
local NEIGHBOUR = 0.25 -- m
local ROW = 0.1 -- m between two hoses of any family shown at one size
local BUNDLE_MARGIN = 1 -- m past the range, for the far points of a bundle
local OPENING = 0.2 -- m past the reach an open bundle closes at
local FILL = 0.95 -- share of the gap between two pictograms they take
local SLANT = 0.7 -- share of a real gap its pictograms keep seen from the side
local WIDE = 0.06 -- m
local ABREAST = 0.1 -- m between two parts of the hitch on one place
local STICKINESS = 0.15 -- share of the radius of a pictogram
local SAME_PLACE = 0.2 -- share of the radius of a pictogram
local RING_SHARE = 1.19 -- share of the pictogram the ring of a held key is drawn at
local NAME_SIZE = 17 -- reference pixels
local ACTION_SIZE = 15 -- reference pixels
local KEY_HEIGHT = 24 -- reference pixels
local KEY_GAP = 6 -- reference pixels
local TEXT_DROP = 0.36 -- share of a text size from its middle down to its baseline
local WHITE = { 1, 1, 1 }
local BLINK_TIME = 8000 -- ms
local BLINK_PERIOD = 360 -- ms
local ACTION = { ATTACH = 1, DETACH = 2, COUPLING = 3, TAKE = 4, STOW = 5, PLUG = 6, UNPLUG = 7, HOLD = 8 }
local HOSE_ACTIONS = { [ACTION.TAKE] = "TAKE", [ACTION.STOW] = "STOW", [ACTION.PLUG] = "PLUG", [ACTION.UNPLUG] = "UNPLUG" } -- name in RMS_Hitch.ACTION
local ACTION_TEXTS = { [ACTION.TAKE] = "rms_hitch_take", [ACTION.STOW] = "rms_hitch_stow", [ACTION.PLUG] = "rms_hitch_plug",
    [ACTION.UNPLUG] = "rms_hitch_unplug" }
local PICTOS = { "threePoint", "clevis", "ball", "fifthWheel", "header", "loader", "loaderTool", "telehandler", "wheelLoader", "skidSteer",
    "hookLift", "bigBag", "pin", "pto", "hydraulic", "electric", "air", "topLink", "transfer", "parkBrake", "chocks", "ring" }
local HOLD_PARTS = {
    { picto = "parkBrake", name = "rms_trailerHold_brake", set = "rms_trailerHold_apply", free = "rms_trailerHold_release" },
    { picto = "chocks", name = "rms_trailerHold_chocks", set = "rms_trailerHold_place", free = "rms_trailerHold_remove" }
}
local HITCH_PICTOS = { implement = "threePoint", trailer = "clevis", trailerLow = "ball", trailerCar = "ball", semitrailerCar = "ball",
    semitrailer = "fifthWheel", cutter = "header", cutterHarvester = "header", attachableFrontloader = "loader", frontloader = "loaderTool",
    telehandler = "telehandler", wheelLoader = "wheelLoader", skidSteer = "skidSteer", hookLift = "hookLift", bigBag = "bigBag" }
local AIR_NAMES = { airdoubleyellow = "rms_hitch_air_yellow", airdoublered = "rms_hitch_air_red" }

local points, shown, timer = { bundles = {} }, {}, INTERVAL
-- nodes of the points whose bundle stands open
local opened = {}
local metrePixels = 0 -- reference pixels of a metre seen one metre away
local looked, held = nil, { time = 0, isConsumed = false }
local blink = { couplings = {}, endTime = 0 }
-- hoses in the hand of the local player that find every socket taken
local stranded = {}
local overlays, glyph
local hitchPictos = {}
local eventId
local sight = {}

---Creates the overlays of the pictograms
function RMS_HitchAim.createOverlays()
    overlays = {}
    for _, name in ipairs(PICTOS) do
        overlays[name] = g_overlayManager:createOverlay("rms_Hitch." .. name, 0, 0, 0, 0)
    end
    for typeName, picto in pairs(HITCH_PICTOS) do
        hitchPictos[AttacherJoints.jointTypeNameToInt[typeName]] = picto
    end
    glyph = InputGlyphElement.new(g_inputDisplayManager, KEY_HEIGHT * g_pixelSizeScaledX, KEY_HEIGHT * g_pixelSizeScaledY)
    g_messageCenter:subscribe(MessageType.INPUT_MODE_CHANGED, RMS_HitchAim.readKey, RMS_HitchAim)
end

---Reads the key or the button of the points again
function RMS_HitchAim.readKey()
    glyph:setAction(InputAction.ATTACH)
end

---Deletes the overlays
function RMS_HitchAim.deleteOverlays()
    if overlays ~= nil then
        for _, overlay in pairs(overlays) do
            overlay:delete()
        end
        glyph:delete()
        g_messageCenter:unsubscribeAll(RMS_HitchAim)
        overlays, glyph = nil, nil
    end
end

---Searches the points again at the next frame
function RMS_HitchAim.refresh()
    timer = INTERVAL
end

---Forgets the points and the key held on one
function RMS_HitchAim.clear()
    if #points > 0 or looked ~= nil then
        points, shown, looked, opened = { bundles = {} }, {}, nil, {}
        held.time, held.isConsumed = 0, false
        RMS_HeldKeys.set(InputAction.ATTACH, false)
    end
end

---Tells whether the player looks at a point
-- @return boolean isLooking true when he does
function RMS_HitchAim.getIsLooking()
    return looked ~= nil
end

---
function sight:onHit(object, _, _, _, distance)
    if getHasTrigger(object) or distance > self.frameDistance and g_currentMission.nodeToObject[object] == self.vehicle then
        return true
    end
    self.isMet = true
    return false
end

---Tells whether a machine or a building stands between the eyes of the player and a place
-- @param table eyes x, y and z of the eyes (world)
-- @param float x place x (world)
-- @param float y place y (world)
-- @param float z place z (world)
-- @param table? vehicle open frame the place is on the hitch of, nil for another place
-- @return boolean isHidden true when something stands before it
local function getIsHidden(eyes, x, y, z, vehicle)
    local dx, dy, dz = x - eyes[1], y - eyes[2], z - eyes[3]
    local distance = MathUtil.vector3Length(dx, dy, dz)
    if distance <= SIGHT_MARGIN then
        return false
    end
    sight.isMet, sight.vehicle, sight.frameDistance = false, vehicle, vehicle ~= nil and distance - FRAME_MARGIN or math.huge
    raycastAll(eyes[1], eyes[2], eyes[3], dx / distance, dy / distance, dz / distance, distance - SIGHT_MARGIN, "onHit", sight,
        RMS_Utils.WALL_MASK)
    return sight.isMet
end

---Returns the open frame a point is on the hitch of: a mounted implement that carries neither tank nor hopper
-- @param table point point
-- @return table? vehicle implement, nil for any other one, an implement not attached yet, a park brake or chocks
local function getOpenFrame(point)
    local vehicle = point.vehicle
    if point.action == ACTION.HOLD or vehicle.spec_fillUnit ~= nil and #vehicle.spec_fillUnit.fillUnits > 0 then
        return nil
    end
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement ~= nil
        and attacherVehicle:getAttacherJointByJointDescIndex(implement.jointDescIndex).jointType == AttacherJoints.JOINTTYPE_IMPLEMENT then
        return vehicle
    end
    return nil
end

---Returns where the hoses and sockets too close to tell apart are shown, parted aslant, whoever holds or plugs them
-- @param table vehicle implement
-- @return table spots x, y and z in the space of its node, by hose and by socket, nil for one shown on its node
local function getSpots(vehicle)
    local places, known, spots = {}, {}, {}
    local function add(key, node)
        if not known[key] then
            local x, y, z = getWorldTranslation(node)
            known[key] = true
            table.insert(places, { key = key, node = node, realX = x, realY = y, realZ = z, x = x, y = y, z = z })
        end
    end
    for _, hose in ipairs(RMS_Hitch.getHoses(vehicle)) do
        add(hose, RMS_Hitch.getStowNode(hose))
        for _, target in ipairs(RMS_Hitch.getSockets(vehicle, hose)) do
            add(target, target.node)
        end
    end

    for _ = 1, TIGHT_PASSES do
        local isLaid = true
        for first = 1, #places - 1 do
            for second = first + 1, #places do
                local a, b = places[first], places[second]
                local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
                local gap = MathUtil.vector3Length(dx, dy, dz)
                if gap < TIGHT - TIGHT_MARGIN then
                    local rise, length = dy < -TIGHT_MARGIN and -1 or 1, math.max(gap, TIGHT_MARGIN)
                    -- half along their real line, half upwards: a row along the eyes of the player would hide its own pictograms
                    dx, dy, dz = MathUtil.vector3Normalize(dx / length, dy / length + rise, dz / length)
                    local push = (TIGHT - gap) / 2
                    a.x, a.y, a.z = a.x - dx * push, a.y - dy * push, a.z - dz * push
                    b.x, b.y, b.z = b.x + dx * push, b.y + dy * push, b.z + dz * push
                    isLaid = false
                end
            end
        end
        if isLaid then
            break
        end
    end

    for _, place in ipairs(places) do
        local dx, dy, dz = place.x - place.realX, place.y - place.realY, place.z - place.realZ
        local shift = MathUtil.vector3Length(dx, dy, dz)
        if shift > 0 then
            local share = math.min(1, TIGHT / shift)
            spots[place.key] = { worldToLocal(place.node, place.realX + dx * share, place.realY + dy * share, place.realZ + dz * share) }
        end
    end
    return spots
end

---Adds the hoses of a family of an attached implement, one by one or as one handful, the others counting for their bundle alone
-- @param table found points found
-- @param table vehicle implement
-- @param integer family family
-- @param string name name of the family
-- @param integer userId user id of the local player
-- @param boolean hasHandFull true while the local player carries a hose
local function addHoses(found, vehicle, family, name, userId, hasHandFull)
    local isByHose = RMS_Config.HITCH.HOSE_BY_HOSE
    local mine, stowed, plugged, known = {}, {}, {}, {}
    local isLaid = true
    local hoses = RMS_Hitch.getHoses(vehicle, family)
    for _, hose in ipairs(hoses) do
        local holderId = RMS_Hitch.getHoseHolder(vehicle, hose)
        if RMS_Hitch.getIsHoseOn(vehicle, hose) then
            table.insert(plugged, hose)
            isLaid = isLaid and hose.connectedObject ~= nil
        elseif holderId == userId then
            table.insert(mine, hose)
        elseif holderId == nil and not hasHandFull and not RMS_Hitch.getIsSpare(vehicle, hose, hoses) then
            table.insert(stowed, hose)
        end
    end
    local function add(action, hose, socket, isDone, target)
        local text = isByHose and AIR_NAMES[string.lower(hose.type)] or "rms_hitch_" .. name
        local point = { vehicle = vehicle, action = action, family = family, picto = name, name = text, isDone = isDone,
            node = socket ~= nil and socket.node or RMS_Hitch.getStowNode(hose), spotKey = socket or hose,
            hose = isByHose and hose or nil, target = target, isIdle = hasHandFull and action == ACTION.UNPLUG }
        known[hose] = true
        table.insert(found, point)
        return point
    end

    if isByHose then
        for _, hose in ipairs(plugged) do
            add(ACTION.UNPLUG, hose, RMS_Hitch.getHoseSocket(vehicle, hose), hose.connectedObject ~= nil)
        end
        for _, hose in ipairs(mine) do
            add(ACTION.STOW, hose, nil, false)
            local sockets = RMS_Hitch.getFreeSockets(vehicle, hose)
            for _, target in ipairs(sockets) do
                add(ACTION.PLUG, hose, target, false, target)
            end
            found.stranded[hose] = #sockets == 0 or nil
        end
        for _, hose in ipairs(stowed) do
            add(ACTION.TAKE, hose, nil, false)
        end
    else
        if #plugged > 0 then
            add(ACTION.UNPLUG, plugged[1], RMS_Hitch.getHoseSocket(vehicle, plugged[1]), isLaid and RMS_Hitch.getIsPlugged(vehicle, family))
        end
        if #mine > 0 then
            add(ACTION.STOW, mine[1], nil, false)
            local target = nil
            for _, hose in ipairs(mine) do
                target = target or RMS_Hitch.getFreeSockets(vehicle, hose)[1]
            end
            if target ~= nil then
                add(ACTION.PLUG, mine[1], target, false)
            end
            found.stranded[mine[1]] = target == nil or nil
        elseif #stowed > 0 then
            -- a hose whose socket is taken keeps its pictogram: the key tells why it stays there
            local first = stowed[1]
            for index = #stowed, 1, -1 do
                if #RMS_Hitch.getFreeSockets(vehicle, stowed[index]) > 0 then
                    first = stowed[index]
                end
            end
            add(ACTION.TAKE, first, nil, false)
        end
    end

    -- one of a handful, in the hand of another player or left by a full one
    for _, hose in ipairs(hoses) do
        if not known[hose] then
            if RMS_Hitch.getIsHoseOn(vehicle, hose) then
                add(ACTION.UNPLUG, hose, RMS_Hitch.getHoseSocket(vehicle, hose), hose.connectedObject ~= nil).isAside = true
            elseif not RMS_Hitch.getIsSpare(vehicle, hose, hoses) then
                add(ACTION.TAKE, hose, nil, false).isAside = true
            end
        end
    end
end

---Adds the hoses that link an attached implement to another machine than the one ahead
-- @param table found points found
-- @param table vehicle implement
-- @param integer userId user id of the local player
-- @param boolean hasHandFull true while the local player carries a hose
local function addLinks(found, vehicle, userId, hasHandFull)
    for _, link in ipairs(RMS_HitchLink.getLinks(vehicle)) do
        local name = RMS_Hitch.FAMILY_NAMES[link.family]
        local isJoined, holderId = RMS_HitchLink.getIsJoined(link), RMS_HitchLink.getHolder(link)
        local function add(action, node, isAside)
            table.insert(found, { vehicle = vehicle, action = action, family = link.family, link = link, picto = name, name = "rms_hitch_" .. name,
                node = node, isDone = isJoined, isAside = isAside, isIdle = hasHandFull and action == ACTION.UNPLUG and not link.isBundle })
        end
        if isJoined then
            add(ACTION.UNPLUG, link.target.node)
        elseif link.isBundle then
            add(ACTION.PLUG, link.target.node)
        elseif holderId == userId then
            add(ACTION.STOW, link.stowNode)
            add(ACTION.PLUG, link.target.node)
        else
            add(ACTION.TAKE, link.stowNode, holderId ~= nil or hasHandFull)
        end
    end
end

---Returns the pictogram of the part an attacher joint holds an implement with
-- @param table joint attacher joint
-- @return string picto name of the pictogram
local function getHitchPicto(joint)
    local picto = hitchPictos[joint.jointType]
    -- a linkage without arms and a fifth wheel that cannot turn take the pin
    if picto == "threePoint" and joint.bottomArm == nil and joint.topArm == nil or picto == "fifthWheel" and joint.lowerRotLimit[2] == 0 then
        return "pin"
    end
    return picto or "pin"
end

---Adds the hitch and the couplings of an attached implement
-- @param table found points found
-- @param table vehicle implement
-- @param integer userId user id of the local player
-- @param boolean hasHandFull true while the local player carries a hose
local function addCouplings(found, vehicle, userId, hasHandFull)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil or RMS_Hitch.getIsLeftToGame(vehicle) then
        return
    end
    local joint = attacherVehicle:getAttacherJointByJointDescIndex(implement.jointDescIndex)
    local attachable = vehicle.spec_attachable
    -- a wagon of a train or a weight the game attaches by itself is never detached by hand
    if attachable.attacherJoint.allowsDetaching ~= false and not attachable.isAdditionalAttachment then
        table.insert(found, { vehicle = vehicle, node = joint.jointTransform, action = ACTION.DETACH, isDone = true, isHeld = true,
            picto = getHitchPicto(joint), name = "rms_hitch_hitch" })
    end
    if not RMS_Hitch.getIsManual() then
        return
    end
    local needs = RMS_Hitch.getNeeds(vehicle, implement.inputJointDescIndex, attacherVehicle, implement.jointDescIndex)
    for family, name in ipairs(RMS_Hitch.FAMILY_NAMES) do
        local node = needs[family] and RMS_Hitch.getCouplingNode(vehicle, attacherVehicle, implement, family) or nil
        if family == RMS_Hitch.FAMILY.PTO or family == RMS_Hitch.FAMILY.TOP_LINK then
            if needs[family] then
                table.insert(found, { vehicle = vehicle, action = ACTION.COUPLING, family = family, picto = name, name = "rms_hitch_" .. name,
                    node = node or joint.jointTransform, isDone = RMS_Hitch.getIsConnected(vehicle, family),
                    isHeld = RMS_Hitch.getIsHeld(vehicle, family) })
            end
        elseif needs[family] then
            if node ~= nil then
                local _, isJoined = RMS_Hitch.getHasCoupler(vehicle, family)
                table.insert(found, { vehicle = vehicle, action = ACTION.COUPLING, family = family, isCoupler = true, picto = name,
                    name = "rms_hitch_" .. name, node = node, isDone = isJoined, isHeld = vehicle.spec_rmsHitch.coupled[family] })
            end
            addHoses(found, vehicle, family, name, userId, hasHandFull)
        end
    end
    addLinks(found, vehicle, userId, hasHandFull)
end

---Tells whether an input attacher joint faces an attacher joint as the attach key of the game asks
-- @param table input input attacher joint of the game's list
-- @param table joint attacher joint
-- @return boolean isFacing true within the angle of the game
local function getIsFacing(input, joint)
    local axis = input.inputAttacherJoint.attachAngleLimitAxis
    local dx, dy, dz = localDirectionToLocal(input.node, joint.jointTransform, axis == 1 and 1 or 0, axis == 2 and 1 or 0,
        (axis == 1 or axis == 2) and 0 or 1)
    return (axis == 1 and dx or axis == 2 and dy or dz) > AttacherJoints.MAX_ATTACH_ANGLE
end

---Returns the implement standing ready at a free attacher joint, by the tests the attach key of the game makes
-- @param table vehicle machine holding the attacher joint
-- @param table joint attacher joint
-- @return table? input input attacher joint of the game's list, nil without an implement in reach
-- @return float distance squared distance between the two joints on the level (m2)
-- @return float drop squared distance between their heights (m2)
local function findAttachable(vehicle, joint)
    local x, y, z = getWorldTranslation(joint.jointTransform)
    local closest, reach, drop = nil, AttacherJoints.MAX_ATTACH_DISTANCE_SQ, nil
    for _, input in ipairs(g_currentMission.vehicleSystem.inputAttacherJoints) do
        local candidate = input.vehicle
        if input.jointType == joint.jointType and candidate:getIsInputAttacherActive(input.inputAttacherJoint)
            and (candidate:getActiveInputAttacherJointDescIndex() == nil or candidate:getAllowMultipleAttachments()) then
            local inputX, inputY, inputZ = getWorldTranslation(input.node)
            local distance, height = MathUtil.vector2LengthSq(x - inputX, z - inputZ), (y - inputY) ^ 2
            if distance < reach and height < AttacherJoints.MAX_ATTACH_DISTANCE_SQ * 4 and getIsFacing(input, joint)
                and AttacherJoints.getAttacherJointCompatibility(vehicle, joint, candidate, input.inputAttacherJoint) then
                closest, reach, drop = input, distance, height
            end
        end
    end
    return closest, reach, drop
end

---Adds the free attacher joints of a machine near a place an implement stands ready at
-- @param table found points found
-- @param table vehicle machine
-- @param entityId node node of the place
local function addAttach(found, vehicle, node)
    local ready = {}
    for jointDescIndex, joint in ipairs(vehicle.spec_attacherJoints.attacherJoints) do
        if joint.jointIndex == 0 and calcDistanceFrom(joint.jointTransform, node) < RANGE and vehicle:getIsAttachingAllowed(joint) then
            local input, gap, drop = findAttachable(vehicle, joint)
            if input ~= nil and not RMS_Hitch.getIsLeftToGame(input.vehicle) then
                -- one point for joints on one place, on the nearest one
                local place = #ready + 1
                for index, other in ipairs(ready) do
                    if other.vehicle == input.vehicle and calcDistanceFrom(other.node, joint.jointTransform) < TIGHT then
                        place = index
                    end
                end
                if ready[place] == nil or gap < ready[place].gap and drop < ready[place].drop then
                    ready[place] = { vehicle = input.vehicle, node = joint.jointTransform, action = ACTION.ATTACH, isDone = false,
                        gap = gap, drop = drop, picto = getHitchPicto(joint), name = "rms_hitch_hitch",
                        info = { attacherVehicle = vehicle, attacherVehicleJointDescIndex = jointDescIndex, attachable = input.vehicle,
                            attachableJointDescIndex = input.jointIndex } }
                end
            end
        end
    end
    for _, point in ipairs(ready) do
        table.insert(found, point)
    end
end

---Adds the park brake and the chocks of an implement
-- @param table found points found
-- @param table vehicle implement
-- @param entityId node node of the local player
local function addHold(found, vehicle, node)
    for _, point in ipairs(RMS_TrailerHold.getPoints(vehicle, node)) do
        local part = HOLD_PARTS[point.part]
        table.insert(found, { vehicle = vehicle, node = point.node, action = ACTION.HOLD, part = point.part, index = point.index, isHeld = point.isHeld,
            isDone = point.isDone, picto = part.picto, name = part.name })
    end
end

---Returns how far a player stands from the place right under or over a node
-- @param entityId node node
-- @param entityId playerNode node of the player
-- @return float distance distance on the level (m)
function RMS_HitchAim.getFlatDistance(node, playerNode)
    local x, _, z = getWorldTranslation(node)
    local playerX, _, playerZ = getWorldTranslation(playerNode)
    return MathUtil.vector2Length(x - playerX, z - playerZ)
end

---Tells whether two points stand for the same hitch, coupling, hose, socket, link, park brake or chocks
-- @param table? first point
-- @param table? second point
-- @return boolean isSame true for the same one
local function getIsSame(first, second)
    return first ~= nil and second ~= nil and first.vehicle == second.vehicle and first.action == second.action
        and first.family == second.family and first.hose == second.hose and first.target == second.target
        and first.isCoupler == second.isCoupler and first.link == second.link and first.part == second.part
end

---Tells whether the key of a point takes off what it stands for
-- @param table point point
-- @return boolean isUndoing true for a plugged hose, a mounted shaft, a fitted top link, a joined coupler, a park brake or chocks set
local function getIsUndoing(point)
    return point.action == ACTION.UNPLUG or (point.action == ACTION.COUPLING or point.action == ACTION.HOLD) and point.isHeld
end

---Places a point where it is shown
-- @param table point point
local function place(point)
    if point.spot ~= nil then
        point.worldX, point.worldY, point.worldZ = localToWorld(point.node, unpack(point.spot))
    else
        point.worldX, point.worldY, point.worldZ = getWorldTranslation(point.node)
    end
end

---Places a bundle in the middle of its points
-- @param table bundle bundle
local function center(bundle)
    local x, y, z = 0, 0, 0
    for _, point in ipairs(bundle.points) do
        x, y, z = x + point.worldX, y + point.worldY, z + point.worldZ
    end
    local count = #bundle.points
    bundle.worldX, bundle.worldY, bundle.worldZ = x / count, y / count, z / count
end

---Returns how far two points or bundles stand from each other
-- @param table first point or bundle
-- @param table second point or bundle
-- @return float gap distance (m)
local function getGap(first, second)
    return MathUtil.vector3Length(first.worldX - second.worldX, first.worldY - second.worldY, first.worldZ - second.worldZ)
end

---Tells whether a hose is left to plug where a point stands
-- @param table point point of a hose, a socket, a coupler or a link
-- @return boolean isLeft false once it is laid and its family works
local function getIsLeft(point)
    return not point.isDone or point.link == nil and not RMS_Hitch.getIsPlugged(point.vehicle, point.family)
end

---Sorts the hoses of a bundle into rows, each one shown at one size: those of a family, and those that stand close
-- @param table bundle bundle
local function line(bundle)
    for _, start in ipairs(bundle.points) do
        if start.row == nil then
            local row = { start }
            start.row = row
            -- the list grows while it is read, as the one of the bundle
            for _, point in ipairs(row) do
                for _, other in ipairs(bundle.points) do
                    if other.row == nil and (other.family == point.family or getGap(point, other) < ROW) then
                        other.row = row
                        table.insert(row, other)
                    end
                end
            end
        end
    end
end

---Gathers the hoses and sockets that stand together, shown as one out of reach
-- @param table found points found
-- @return table bundles bundles, one for a hose that stands alone too
local function gather(found)
    local bundles = {}
    for _, start in ipairs(found) do
        if start.isHose and start.bundle == nil then
            local bundle = { points = { start }, isHose = true, isDone = true }
            start.bundle = bundle
            table.insert(bundles, bundle)
            -- the list grows while it is read: each point brings those beside it
            for _, point in ipairs(bundle.points) do
                for _, other in ipairs(found) do
                    if other.isHose and other.bundle == nil and getGap(point, other) < NEIGHBOUR then
                        other.bundle = bundle
                        table.insert(bundle.points, other)
                    end
                end
            end
        end
    end
    for _, bundle in ipairs(bundles) do
        line(bundle)
        local family = math.huge
        for _, point in ipairs(bundle.points) do
            local isLeft = getIsLeft(point)
            -- the first hose left to plug takes the picture from those laid
            if isLeft and bundle.isDone then
                bundle.isDone, family = false, math.huge
            end
            if isLeft ~= bundle.isDone and point.family < family then
                bundle.picto, family = point.picto, point.family
            end
        end
    end
    return bundles
end

---Shows the parts of the hitch that stand on one place one above the other
-- @param table found points found
local function layAbreast(found)
    for index, point in ipairs(found) do
        local count = 0
        for other = 1, index - 1 do
            if not point.isHose and not found[other].isHose and calcDistanceFrom(point.node, found[other].node) < TIGHT then
                count = count + 1
            end
        end
        if count > 0 then
            local x, y, z = getWorldTranslation(point.node)
            local dx, dy, dz = localDirectionToWorld(point.vehicle.rootNode, 0, 1, 0)
            local shift = count * ABREAST
            point.spot = { worldToLocal(point.node, x + dx * shift, y + dy * shift, z + dz * shift) }
        end
    end
end

---Searches the points around a player, with their bundles and whether a machine hides them from him
-- @param table player player
-- @return table found points found
local function search(player)
    local found = { stranded = {}, bundles = {} }
    local isHitching = RMS_Hitch.getIsOnFoot() or RMS_Hitch.getIsManual()
    if not isHitching and not RMS_TrailerHold.getIsActive() then
        return found
    end
    local hasHandFull = #RMS_HitchHand.getHeld(player.userId) > 0
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if vehicle.rootNode ~= nil and not vehicle.isDeleted and calcDistanceFrom(vehicle.rootNode, player.rootNode) < VEHICLE_RANGE
            and g_currentMission.accessHandler:canPlayerAccess(vehicle, player) and not vehicle.rootVehicle:getIsAIActive() then
            if isHitching then
                addCouplings(found, vehicle, player.userId, hasHandFull)
            end
            if isHitching and vehicle.spec_attacherJoints ~= nil then
                addAttach(found, vehicle, player.rootNode)
            end
            if not hasHandFull then
                addHold(found, vehicle, player.rootNode)
            end
        end
    end

    local eyes = { player.targeter:getLastLookRay() }
    for index = #found, 1, -1 do
        if eyes[1] == nil or calcDistanceFrom(found[index].node, player.rootNode) > RANGE + BUNDLE_MARGIN then
            table.remove(found, index)
        end
    end
    local spots = {}
    for _, point in ipairs(found) do
        local x, y, z = getWorldTranslation(point.node)
        point.isHidden = getIsHidden(eyes, x, y, z, getOpenFrame(point))
        point.isHose = HOSE_ACTIONS[point.action] ~= nil or point.isCoupler == true
        if point.spotKey ~= nil then
            spots[point.vehicle] = spots[point.vehicle] or getSpots(point.vehicle)
            point.spot = spots[point.vehicle][point.spotKey]
        end
    end
    layAbreast(found)
    for _, point in ipairs(found) do
        place(point)
    end
    found.bundles = gather(found)
    -- a socket another player took while the hose was on its way
    for hose in pairs(found.stranded) do
        if not stranded[hose] then
            g_currentMission:showBlinkingWarning(g_i18n:getText("rms_hitch_no_socket"), RMS_Hitch.WARNING_DURATION)
        end
    end
    stranded = found.stranded
    return found
end

---Returns the text of the key of a point
-- @param table point point
-- @return string text text
local function getActionText(point)
    if point.action == ACTION.ATTACH then
        return g_i18n:getText("action_attach")
    elseif point.action == ACTION.DETACH then
        return g_i18n:getText("action_detach")
    elseif point.action == ACTION.HOLD then
        local part = HOLD_PARTS[point.part]
        return g_i18n:getText(point.isHeld and part.free or part.set)
    end
    return g_i18n:getText(ACTION_TEXTS[point.action] or point.isHeld and "rms_hitch_unplug" or "rms_hitch_plug")
end

---Attaches the implement standing ready at an attacher joint, as the key of the game does from the seat
-- @param table player player
-- @param table info attach info of the game
local function attach(player, info)
    local isAllowed, warning = info.attachable:isAttachAllowed(player.farmId, info.attacherVehicle)
    if not isAllowed then
        if warning ~= nil then
            g_currentMission:showBlinkingWarning(warning, RMS_Hitch.WARNING_DURATION)
        end
    elseif g_server ~= nil then
        info.attacherVehicle:attachImplementFromInfo(info)
    else
        g_client:getServerConnection():sendEvent(VehicleAttachRequestEvent.new(info))
    end
end

---Blinks the pictograms of the couplings that refuse a detach
-- @param table couplings implement, family and link of each coupling still plugged
function RMS_HitchAim.blink(couplings)
    blink.couplings, blink.endTime = couplings, g_time + BLINK_TIME
end

---Tells whether the pictogram of a point or a bundle is hidden by its blinking
-- @param table item point or bundle
-- @return boolean isHidden true while it is, a bundle blinking with any of its points
local function getIsBlinkedOff(item)
    if g_time >= blink.endTime or math.floor(g_time / BLINK_PERIOD) % 2 ~= 0 then
        return false
    end
    for _, point in ipairs(item.points or { item }) do
        for _, coupling in ipairs(blink.couplings) do
            if getIsUndoing(point) and coupling.vehicle == point.vehicle and coupling.family == point.family and coupling.link == point.link then
                return true
            end
        end
    end
    return false
end

---Detaches an implement as the key of the game does from the seat, or tells what is still plugged and blinks it
-- @param table vehicle implement
local function detach(vehicle)
    local isAllowed, gameWarning, isShown = vehicle:isDetachAllowed()
    local couplings = RMS_Hitch.getPluggedCouplings(vehicle)
    if not isAllowed then
        if isShown == nil or isShown then
            g_currentMission:showBlinkingWarning(gameWarning or vehicle:getAttacherVehicle().spec_attacherJoints.texts.detachNotAllowed,
                RMS_Hitch.WARNING_DURATION)
        end
    elseif #couplings > 0 then
        RMS_HitchAim.blink(couplings)
        g_currentMission:showBlinkingWarning(RMS_Hitch.getDetachWarning(couplings), RMS_Hitch.WARNING_DURATION)
    else
        vehicle:startDetachProcess()
    end
end

---Runs the key on the point looked at: a press attaches, detaches, takes a hose or stows it, a hold plugs, unplugs, sets or frees
-- @param table inputComponent input component of the player
-- @param string _ input action
-- @param float inputValue input value
local function onInput(inputComponent, _, inputValue)
    if inputValue == 0 then
        held.time, held.isConsumed = 0, false
        return
    end
    local point = looked
    if point == nil or held.isConsumed then
        return
    end
    if point.action == ACTION.ATTACH or point.action == ACTION.DETACH then
        held.isConsumed = true
        if point.action == ACTION.ATTACH then
            attach(inputComponent.player, point.info)
        else
            detach(point.vehicle)
        end
        return
    end

    if point.action == ACTION.HOLD then
        held.time = held.time + g_currentDt
        if held.time >= RMS_OnFootKeys.HOLD_TIME then
            held.time, held.isConsumed = 0, true
            RMS_TrailerHoldEvent.send(point.vehicle, point.part, not point.isHeld, point.index)
        end
        return
    end

    local hoseAction = RMS_Hitch.ACTION[HOSE_ACTIONS[point.action]]
    local refusal = point.link == nil and RMS_Hitch.getGestureRefusal(point.vehicle, point.family, hoseAction, point.hose, point.target) or nil
    if refusal ~= nil then
        held.isConsumed = true
        g_currentMission:showBlinkingWarning(g_i18n:getText(refusal), RMS_Hitch.WARNING_DURATION)
        return
    end
    local hoseIndex, targetIndex = point.hose ~= nil and point.hose.index or 0, point.target ~= nil and point.target.index or 0
    if point.action == ACTION.TAKE or point.action == ACTION.STOW then
        held.isConsumed = true
        if point.link ~= nil then
            RMS_HitchLinkEvent.sendRequest(point.vehicle, point.link.index, hoseAction)
        else
            RMS_HitchHoseEvent.sendRequest(point.vehicle, hoseAction, point.family, hoseIndex, 0)
        end
        return
    end
    held.time = held.time + g_currentDt
    if held.time >= RMS_OnFootKeys.HOLD_TIME then
        held.time, held.isConsumed = 0, true
        if point.link ~= nil then
            RMS_HitchLinkEvent.sendRequest(point.vehicle, point.link.index, hoseAction)
        elseif hoseAction ~= nil then
            RMS_HitchHoseEvent.sendRequest(point.vehicle, hoseAction, point.family, hoseIndex, targetIndex)
        else
            RMS_HitchEvent.send(point.vehicle, point.family, not point.isHeld, point.isCoupler == true)
        end
    end
end

---Registers the key of the points
-- @param table inputComponent input component of the player
function RMS_HitchAim.registerActionEvents(inputComponent)
    local _
    _, eventId = g_inputBinding:registerActionEvent(InputAction.ATTACH, inputComponent, onInput, true, true, true, true, nil, true)
    g_inputBinding:setActionEventActive(eventId, false)
    g_inputBinding:setActionEventTextPriority(eventId, GS_PRIO_VERY_HIGH)
end

---Finds where a point or a bundle stands on the screen and how deep
-- @param table item point or bundle with its place (world)
-- @param entityId camera camera of the player
local function locate(item, camera)
    local x, y, z = project(item.worldX, item.worldY, item.worldZ)
    local _, _, back = worldToLocal(camera, item.worldX, item.worldY, item.worldZ)
    item.x, item.y, item.depth = x, y, -back
    item.isAhead = z <= 1 and back < 0
end

---Returns how far two pictograms stand from each other on the screen
-- @param table first point or bundle
-- @param table second point or bundle
-- @return float gap distance (reference pixels)
local function getSeenGap(first, second)
    return MathUtil.vector2Length((first.x - second.x) / g_pixelSizeScaledX, (first.y - second.y) / g_pixelSizeScaledY)
end

---Sizes the pictogram of a point or a bundle by its distance
-- @param table item point or bundle
local function size(item)
    local share = math.clamp((item.distance - NEAR) / (RANGE - NEAR), 0, 1)
    item.size = MathUtil.lerp(SIZE.NEAR, SIZE.FAR, share)
    item.alpha = MathUtil.lerp(1, FAR_ALPHA, share)
end

---Shrinks two pictograms until they no longer touch, down to the breadth of parts that hide each other
-- @param table first point or bundle, a hose before any part of the hitch
-- @param table second point or bundle
local function fit(first, second)
    local seen = getSeenGap(first, second) * FILL
    local areHoses = first.isHose and second.isHose and first.points == nil and second.points == nil
    if seen >= (areHoses and math.max(first.size, second.size) or (first.size + second.size) / 2) then
        return
    end
    local gap = getGap(first, second)
    -- a part behind a machine only counts beside those around it
    if gap > NEIGHBOUR and (first.isHidden or second.isHidden) then
        return
    end
    if areHoses then
        local breadth = math.clamp(gap, TIGHT, WIDE) * SLANT * FILL * metrePixels / math.max(first.depth, second.depth)
        local room = math.max(seen, breadth)
        first.size, second.size = math.min(first.size, room), math.min(second.size, room)
    elseif first.isHose and not second.isHose then
        -- a hose keeps the size of its row, the part of the hitch yields
        second.size = math.min(second.size, math.max(2 * seen - first.size, SIZE.READABLE))
    else
        local room = math.max(seen, SIZE.READABLE)
        first.size = math.min(first.size, room)
        second.size = math.min(second.size, 2 * room - first.size)
    end
end

---Gives the hoses of each row the size of the smallest
-- @param table items points and bundles of hoses, sized
local function even(items)
    for _, item in ipairs(items) do
        if item.row ~= nil then
            item.row.size = math.huge
        end
    end
    for _, item in ipairs(items) do
        if item.row ~= nil then
            item.row.size = math.min(item.row.size, item.size)
        end
    end
    for _, item in ipairs(items) do
        item.size = item.row ~= nil and item.row.size or item.size
    end
end

---Grows the pictogram of the point looked at into the room left around it, and sizes the ring of its key
-- @param table point point
local function grow(point)
    local grown = point.isHose and math.max(point.size * GROWTH, SIZE.HOSE_LOOKED) or SIZE.LOOKED
    local ring = math.huge
    for _, item in ipairs(shown) do
        if item ~= point then
            local seen = getSeenGap(point, item)
            grown = math.min(grown, 2 * seen * FILL - item.size)
            ring = math.min(ring, 2 * seen - item.size)
        end
    end
    point.size = math.max(point.size, grown)
    point.ringSize = math.max(point.size, math.min(point.size * RING_SHARE, ring))
end

---Tells whether a point or a bundle is drawn before another one
-- @param table first point or bundle
-- @param table second point or bundle
-- @return boolean isBefore true for a part of the hitch before a hose, then for the deeper one
local function getIsDrawnBefore(first, second)
    if first.isHose ~= second.isHose then
        return not first.isHose
    end
    return first.depth > second.depth
end

---Tells whether a place is in the picture
-- @param table point point
-- @return boolean isInside true on the screen
local function getIsInside(point)
    return point.isAhead and point.x >= 0 and point.x <= 1 and point.y >= 0 and point.y <= 1
end

---Opens a bundle within reach into its points, or closes it and finds where it stands
-- @param table bundle bundle, its points placed
-- @param entityId camera camera of the player
local function turn(bundle, camera)
    local wasOpen, reach = false, math.huge
    bundle.distance, bundle.isSeen, bundle.isHidden = math.huge, false, true
    for _, point in ipairs(bundle.points) do
        wasOpen = wasOpen or opened[point.node] == true
        reach, bundle.distance = math.min(reach, point.reach), math.min(bundle.distance, point.distance)
        bundle.isSeen = bundle.isSeen or point.isSeen
        bundle.isHidden = bundle.isHidden and point.isHidden
    end
    bundle.isOpen = reach <= (wasOpen and REACH + OPENING or REACH)
    for _, point in ipairs(bundle.points) do
        opened[point.node] = bundle.isOpen or nil
    end
    if bundle.isOpen then
        return
    end
    center(bundle)
    locate(bundle, camera)
    for _, point in ipairs(bundle.points) do
        -- its middle behind the camera, it stands on a point that is seen
        if point.isSeen and not bundle.isAhead then
            bundle.x, bundle.y, bundle.depth, bundle.isAhead = point.x, point.y, point.depth, true
        end
    end
end

---Lays the points and the bundles on the screen with their size
-- @param table player player
-- @return table laid points and bundles in the picture, in the order they are drawn in
local function layOut(player)
    local camera = getCamera()
    metrePixels = 0.5 / (math.tan(getFovY(camera) * 0.5) * g_pixelSizeScaledY)
    for _, point in ipairs(points) do
        -- a machine has just left: the points are searched again at the next frame
        if not entityExists(point.node) then
            RMS_HitchAim.refresh()
            return {}
        end
        place(point)
        point.distance = calcDistanceFrom(point.node, player.rootNode)
        -- a link runs above the head of the player, over the drawbar
        point.reach = point.link ~= nil and RMS_HitchAim.getFlatDistance(point.node, player.rootNode) or point.distance
        locate(point, camera)
        point.isInside = getIsInside(point)
        point.isSeen = point.isInside and not point.isHidden
    end
    for _, bundle in ipairs(points.bundles) do
        turn(bundle, camera)
    end

    local items, laid = {}, {}
    local function add(item)
        -- a hose out of the picture still counts for the size of its row
        local isCounted = item.isInside or item.isHose and item.isAhead and (item.points == nil or item.isSeen)
        if item.distance <= RANGE and isCounted then
            size(item)
            -- a bundle stays whole in the picture as long as one of its points
            if item.points ~= nil then
                local halfWidth, halfHeight = item.size / 2 * g_pixelSizeScaledX, item.size / 2 * g_pixelSizeScaledY
                item.x, item.y = math.clamp(item.x, halfWidth, 1 - halfWidth), math.clamp(item.y, halfHeight, 1 - halfHeight)
            end
            table.insert(items, item)
        end
    end
    for _, bundle in ipairs(points.bundles) do
        for _, item in ipairs(bundle.isOpen and bundle.points or { bundle }) do
            if not item.isAside then
                add(item)
            end
        end
    end
    local numHoses = #items
    for first = 1, numHoses - 1 do
        for second = first + 1, numHoses do
            fit(items[first], items[second])
        end
    end
    even(items)
    for _, point in ipairs(points) do
        if not point.isHose then
            add(point)
        end
    end
    for second = numHoses + 1, #items do
        for first = 1, second - 1 do
            fit(items[first], items[second])
        end
    end
    for _, item in ipairs(items) do
        if item.isSeen then
            table.insert(laid, item)
        end
    end
    table.sort(laid, getIsDrawnBefore)
    return laid
end

---Returns the point the player looks at: the one whose middle is the nearest to the middle of the screen, for its size
-- @return table? point point, nil without one or on a pictogram out of reach or whose key does nothing
local function getLooked()
    local closest, closestShare = nil, math.huge
    for _, item in ipairs(shown) do
        local gap = MathUtil.vector2Length((item.x - 0.5) * g_screenAspectRatio, item.y - 0.5)
        local share = gap / (item.size / 2 * g_pixelSizeScaledY)
        -- the point of a key being held stands a hair nearer than it does
        if held.time > 0 and getIsSame(item, looked) then
            share = share - STICKINESS
        end
        -- of two on one place, the front one, drawn last
        if gap < AIM_RADIUS and share < closestShare + SAME_PLACE then
            closest, closestShare = item, share
        end
    end
    if closest ~= nil and closest.points == nil and closest.reach <= REACH and not closest.isIdle then
        return closest
    end
    return nil
end

---Follows the points around the player, the one he looks at and its key
-- @param table player player
-- @param float dt time since the last frame (ms)
-- @param boolean canAct false while the player does something else
function RMS_HitchAim.update(player, dt, canAct)
    if not canAct or RMS_Hitch.getIsHandledByOtherMod() then
        RMS_HitchAim.clear()
        g_inputBinding:setActionEventActive(eventId, false)
        return
    end
    timer = timer + dt
    if timer >= INTERVAL then
        timer = 0
        points = search(player)
    end

    shown = layOut(player)
    local point = getLooked()
    if not getIsSame(point, looked) then
        held.time = 0
        if point ~= nil then
            RMS_HitchAim.readKey()
        end
    end
    looked = point
    if point ~= nil then
        grow(point)
    end

    -- the key stays read until its release once it has done its work
    local isActive = point ~= nil or held.isConsumed
    g_inputBinding:setActionEventActive(eventId, isActive)
    if not isActive then
        held.time = 0
    end
    RMS_HeldKeys.set(InputAction.ATTACH, point ~= nil and (point.action == ACTION.COUPLING or point.action == ACTION.PLUG
        or point.action == ACTION.UNPLUG or point.action == ACTION.HOLD))
    if point ~= nil then
        g_inputBinding:setActionEventText(eventId, getActionText(point))
    end
end

---Writes a text with its shadow
-- @param float x x (screen)
-- @param float y baseline (screen)
-- @param float size size (screen)
-- @param string text text
local function writeShadowed(x, y, size, text)
    setTextColor(0, 0, 0, 0.75)
    renderText(x + g_pixelSizeScaledX, y - g_pixelSizeScaledY, size, text)
    setTextColor(1, 1, 1, 1)
    renderText(x, y, size, text)
end

---Draws a slice of the atlas
-- @param table overlay overlay of the slice
-- @param float x middle (screen)
-- @param float y middle (screen)
-- @param float side side (reference pixels)
-- @param table color color
-- @param float alpha alpha
local function drawSlice(overlay, x, y, side, color, alpha)
    local width, height = side * g_pixelSizeScaledX, side * g_pixelSizeScaledY
    overlay:setDimension(width, height)
    overlay:setPosition(x - width / 2, y - height / 2)
    overlay:setColor(color[1], color[2], color[3], alpha)
    overlay:render()
end

---Draws a pictogram in its ring
-- @param string name name of the pictogram
-- @param float x middle (screen)
-- @param float y middle (screen)
-- @param float side side (reference pixels)
-- @param table color color of the ring
-- @param float alpha alpha
local function drawPicto(name, x, y, side, color, alpha)
    drawSlice(overlays[name], x, y, side, WHITE, alpha)
    drawSlice(overlays.ring, x, y, side, color, alpha)
end

---Moves a text up or down until it covers no pictogram
-- @param float x middle of the text (screen)
-- @param float bottom bottom it starts from (screen)
-- @param float width width of the text (screen)
-- @param float height height of the text (screen)
-- @param boolean isUp true to move it up
-- @return float bottom bottom of the text (screen)
local function getClearBottom(x, bottom, width, height, isUp)
    local isClear
    repeat
        isClear = true
        for _, item in ipairs(shown) do
            local side = (item == looked and item.ringSize or item.size) / 2
            local low, high = item.y - side * g_pixelSizeScaledY, item.y + side * g_pixelSizeScaledY
            if math.abs(item.x - x) < width / 2 + side * g_pixelSizeScaledX and high > bottom and low < bottom + height then
                bottom = isUp and high + g_pixelSizeScaledY or low - height - g_pixelSizeScaledY
                isClear = false
            end
        end
    until isClear
    return bottom
end

---Returns where the text of the point looked at goes: over its bundle, else under it, else beside every pictogram
-- @param table point point
-- @param float width width of the text (screen)
-- @param float height height of the text (screen)
-- @return float x middle of the text (screen)
-- @return float bottom bottom of the text (screen)
local function getLabelPlace(point, width, height)
    local low, high, left, right = point.y, point.y, point.x, point.x
    for _, item in ipairs(shown) do
        if item.bundle ~= nil and item.bundle == point.bundle then
            low, high = math.min(low, item.y), math.max(high, item.y)
        end
        local halfWidth = (item == point and item.ringSize or item.size) / 2 * g_pixelSizeScaledX
        left, right = math.min(left, item.x - halfWidth), math.max(right, item.x + halfWidth)
    end
    local over = getClearBottom(point.x, high, width, height, true)
    if over + height <= 1 then
        return point.x, over
    end
    local under = getClearBottom(point.x, low - height, width, height, false)
    if under >= 0 then
        return point.x, under
    end
    local x = right + width <= 1 and right + width / 2 or left - width / 2
    return math.clamp(x, width / 2, 1 - width / 2), math.clamp(point.y - height / 2, 0, 1 - height)
end

---Draws the name of the point looked at and its key clear of the pictograms
-- @param table point point
local function drawLabel(point)
    local nameSize, actionSize = NAME_SIZE * g_pixelSizeScaledY, ACTION_SIZE * g_pixelSizeScaledY
    local keyHeight = KEY_HEIGHT * g_pixelSizeScaledY
    local name, actionText = g_i18n:getText(point.name), getActionText(point)
    local keyWidth = glyph:getGlyphWidth() + KEY_GAP * g_pixelSizeScaledX
    local actionWidth = keyWidth + getTextWidth(actionSize, actionText)
    setTextBold(true)
    local width = math.max(getTextWidth(nameSize, name), actionWidth, SIZE.HOSE_LOOKED * g_pixelSizeScaledX)
    setTextBold(false)
    -- a pictogram too small to read comes again over the name
    local pictoHeight = point.size < SIZE.READABLE and SIZE.HOSE_LOOKED * g_pixelSizeScaledY or 0

    local x, bottom = getLabelPlace(point, width, keyHeight * 1.7 + nameSize + pictoHeight)
    local keyBottom = bottom + keyHeight * 0.4
    local nameY = keyBottom + keyHeight * 1.3
    setTextAlignment(RenderText.ALIGN_CENTER)
    setTextBold(true)
    writeShadowed(x, nameY, nameSize, name)
    setTextBold(false)
    if pictoHeight > 0 then
        drawPicto(point.picto, x, nameY + nameSize + pictoHeight / 2, SIZE.HOSE_LOOKED, WHITE, 1)
    end

    local left = x - actionWidth / 2
    glyph:setPosition(left, keyBottom)
    glyph:draw()
    setTextAlignment(RenderText.ALIGN_LEFT)
    writeShadowed(left + keyWidth, keyBottom + keyHeight / 2 - actionSize * TEXT_DROP, actionSize, actionText)
end

---Draws the pictograms of the points, their ring telling what is left to plug, and the name and key of the one looked at
function RMS_HitchAim.draw()
    -- the points are followed on foot alone
    if g_localPlayer == nil or g_localPlayer:getIsInVehicle() then
        RMS_HitchAim.clear()
    end
    if #shown == 0 or g_gui:getIsGuiVisible() then
        return
    end

    local todo, done = RMS_Breakdowns.COLORS.WARNING, HUD.COLOR.ACTIVE
    for _, item in ipairs(shown) do
        if not getIsBlinkedOff(item) then
            local isLooked = item == looked
            drawPicto(item.picto, item.x, item.y, item.size, isLooked and WHITE or item.isDone and done or todo, isLooked and 1 or item.alpha)
        end
        if item == looked and held.time > 0 then
            RMS_ProgressRing.render(item.x, item.y, item.ringSize * g_pixelSizeScaledX, item.ringSize * g_pixelSizeScaledY,
                held.time / RMS_OnFootKeys.HOLD_TIME, getIsUndoing(item) and todo or done, RMS_Utils.COLOR.RING_TRACK)
        end
    end
    if looked ~= nil then
        drawLabel(looked)
    end
    setTextAlignment(RenderText.ALIGN_LEFT)
    setTextColor(1, 1, 1, 1)
end
