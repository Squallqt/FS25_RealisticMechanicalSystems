-- Copyright © 2026 Squallqt. All rights reserved.

---Couplings of an attached implement made by hand: PTO shaft, top link, and each hose carried to its socket
RMS_Hitch = {}

RMS_Hitch.FAMILY = { PTO = 1, HYDRAULIC = 2, ELECTRIC = 3, AIR = 4, TOP_LINK = 5, TRANSFER = 6 }
RMS_Hitch.FAMILY_NAMES = { "pto", "hydraulic", "electric", "air", "topLink", "transfer" }
RMS_Hitch.OTHER_MODS = { "FS25_attachImplementsManually", "FS25_manualAttach" }
RMS_Hitch.WARNING_DURATION = 2500 -- ms
RMS_Hitch.DRIVERLESS_TIME = 5000 -- ms
RMS_Hitch.HEIGHT = { NONE = 0, UP = 1, DOWN = 2 }
RMS_Hitch.ACTION = { TAKE = 1, STOW = 2, PLUG = 3, UNPLUG = 4 }
RMS_Hitch.HOSES = { KEEP = 0, STOW = 1, RESET = 2 }
RMS_Hitch.REFUSALS = { "rms_hitch_no_socket", "rms_hitch_yellow_first", "rms_hitch_red_first", "rms_hitch_missing_transfer" }

local FAMILY = RMS_Hitch.FAMILY
local HEIGHT = RMS_Hitch.HEIGHT
local ACTION = RMS_Hitch.ACTION
local HOSES = RMS_Hitch.HOSES
local HOSE_FAMILY_LIST = { FAMILY.HYDRAULIC, FAMILY.ELECTRIC, FAMILY.AIR, FAMILY.TRANSFER }
local COUPLER_FAMILIES = { FAMILY.HYDRAULIC, FAMILY.ELECTRIC }
local COUPLER_SUFFIX = "Coupler"
local NUM_FAMILIES = #RMS_Hitch.FAMILY_NAMES
local HOSE_FAMILIES = {
    hydraulicin = FAMILY.HYDRAULIC,
    hydraulicout = FAMILY.HYDRAULIC,
    lubricating_oil = FAMILY.HYDRAULIC,
    electric = FAMILY.ELECTRIC,
    isobus = FAMILY.ELECTRIC,
    cable_bundle = FAMILY.ELECTRIC
}
local ELECTRIC_WORDS = { "electric", "isobus", "cable", "camera" }
local TRANSFER_REFUSAL = "rms_hitch_missing_transfer"
local SAVE_KEY = "vehicles.vehicle(?).rmsHitch#unplugged"
local HOSES_SAVE_KEY = "vehicles.vehicle(?).rmsHitch#hoses"
local LINKS_SAVE_KEY = "vehicles.vehicle(?).rmsHitch#links"
local HEIGHT_SAVE_KEY = "vehicles.vehicle(?).rmsHitch#height"
local CHECK_INTERVAL = 500 -- ms
local DRIVERLESS_SPEED = 1 -- km/h
local THROTTLE = 0.1 -- share of the pedal
local LOWERED_GAP = 0.05 -- gap between an attacher joint and the end of its travel the game takes it for arrived within

-- time each implement with a coupling unplugged has been moving without a driver (ms)
local lacking = {}
local checkTimer = 0
-- implements a savegame attached, in the order it did, until every one of them has its hoses back
local loaded = {}
local poweredExemptions
-- top arms kept stowed on their machine
local stowed = {}
-- true once the game plays the sound an implement has for the hoses a gesture moves
local isHeard = false
-- true while the game hands the move of an implement on to the attacher joints that follow it
local isFollowing = false
-- true while a loaded implement gets the height of its hitch back
local isRestoring = false
-- pipes laid along a machine between an implement ahead and one behind: true while shown, false for one the game could not draw
local shownPipes = setmetatable({}, { __mode = "k" })
-- vehicles whose hitch reads again, on the next frame, which tanks feed its implements
local refed = {}
-- machines each vehicle reaches along the transfer lines of its hitch, until a hose or a hitch changes
local reaches = {}
-- booms whose tanks the server opens once they work
local owed = {}
local modDirectory = g_currentModDirectory

---Tells whether another mod already has the implements attached by hand, RMS then leaving them to it
-- @return boolean isHandled true when one does
function RMS_Hitch.getIsHandledByOtherMod()
    for _, modName in ipairs(RMS_Hitch.OTHER_MODS) do
        if g_modIsLoaded[modName] then
            return true
        end
    end
    return false
end

---Tells whether three-point implements and front loaders are attached and detached on foot in this game
-- @return boolean isOnFoot false with the setting off or another mod attaching by hand
function RMS_Hitch.getIsOnFoot()
    return RMS_Config.HITCH.ON_FOOT and not RMS_Hitch.getIsHandledByOtherMod()
end

---Tells whether the couplings are plugged by hand in this game
-- @return boolean isManual false with the setting off or another mod attaching by hand
function RMS_Hitch.getIsManual()
    return RMS_Config.HITCH.MANUAL_COUPLINGS and not RMS_Hitch.getIsHandledByOtherMod()
end

---Returns the family a hose belongs to
-- @param string hoseType type of the hose
-- @return integer? family family, nil for a hose the game plugs by itself
local function getHoseFamily(hoseType)
    local name = string.lower(hoseType)
    if string.startsWith(name, "airdouble") then
        return FAMILY.AIR
    elseif string.startsWith(name, "tool_connector") then
        return FAMILY.TRANSFER
    end
    return HOSE_FAMILIES[name]
end

---Tells whether an implement has a hose of a family for the machine ahead
-- @param table vehicle implement
-- @param integer family family
-- @return boolean hasHose true with one
function RMS_Hitch.getHasHose(vehicle, family)
    for _, hose in ipairs(vehicle.spec_connectionHoses ~= nil and vehicle.spec_connectionHoses.hoseNodes or {}) do
        if getHoseFamily(hose.type) == family then
            return true
        end
    end
    return false
end

---Returns the family a coupling of its own belongs to: the current for one named after a cable, else the oil
-- @param string customType type of the coupling
-- @return integer family family
function RMS_Hitch.getCustomFamily(customType)
    local name = string.lower(customType)
    for _, word in ipairs(ELECTRIC_WORDS) do
        if string.find(name, word, 1, true) ~= nil then
            return FAMILY.ELECTRIC
        end
    end
    return FAMILY.HYDRAULIC
end

---Returns a state with every coupling alike
-- @param boolean isPlugged value of every family
-- @return table plugged value by family
local function getEvenState(isPlugged)
    local plugged = {}
    for family = 1, NUM_FAMILIES do
        plugged[family] = isPlugged
    end
    return plugged
end

---Tells whether a coupling of a vehicle is plugged, the machines it is attached to left aside
-- @param table vehicle vehicle
-- @param integer family family
-- @return boolean isPlugged true when plugged, or without such a coupling
function RMS_Hitch.getIsPlugged(vehicle, family)
    local spec = vehicle.spec_rmsHitch
    return spec == nil or spec.plugged[family]
end

---Tells whether a family reaches a vehicle from the machine at the head of its hitch
-- @param table vehicle vehicle
-- @param integer family family
-- @return boolean isLive false when it is unplugged on the hitch of the vehicle or of a machine it is attached to
function RMS_Hitch.getIsLive(vehicle, family)
    if next(lacking) == nil then
        return true
    end
    while vehicle ~= nil do
        local attacherVehicle = vehicle.getAttacherVehicle ~= nil and vehicle:getAttacherVehicle() or nil
        -- a loaded implement reads what it saved before the game attaches it
        if attacherVehicle ~= nil and not RMS_Hitch.getIsPlugged(vehicle, family) then
            return false
        end
        vehicle = attacherVehicle
    end
    return true
end

---Returns the machine a vehicle is attached to and its attached implement of the game
-- @param table vehicle vehicle
-- @return table? attacherVehicle machine it is attached to, nil when detached
-- @return table? implement attached implement of the game, nil while the game attaches it
function RMS_Hitch.getHitch(vehicle)
    local attacherVehicle = vehicle.getAttacherVehicle ~= nil and vehicle:getAttacherVehicle() or nil
    if attacherVehicle == nil then
        return nil, nil
    end
    return attacherVehicle, attacherVehicle:getImplementByObject(vehicle)
end

---Returns the height of a PTO of a machine over an attacher joint at rest, where the game judges the shaft
-- @param table output PTO output of the machine
-- @param table joint attacher joint of that machine
-- @return float height height in the frame of the joint (m)
local function getRestHeight(output, joint)
    local _, height, _ = localToLocal(output.outputNode, joint.jointTransformOrig, 0, 0, 0)
    if joint.transNode == nil then
        return height
    end
    -- a hitch that slides is moved to the height of the drawbar as the game attaches the implement
    local x, y, z = getTranslation(joint.transNode)
    local rest = joint.transNodeOrgTrans
    local _, shift, _ = localDirectionToLocal(getParent(joint.transNode), joint.jointTransformOrig, rest[1] - x, rest[2] - y, rest[3] - z)
    return height - shift
end

---Tells whether the game takes a shaft off a trailer attacher joint, where it would go through the drawbar
-- @param table input PTO input of the implement
-- @param table output PTO output of the machine
-- @param table joint attacher joint of that machine
-- @return boolean isBarred true when the game takes it off
local function getIsShaftBarred(input, output, joint)
    local jointType = joint.jointType
    if jointType ~= AttacherJoints.JOINTTYPE_TRAILER and jointType ~= AttacherJoints.JOINTTYPE_TRAILERLOW
        and jointType ~= AttacherJoints.JOINTTYPE_TRAILERCAR then
        return false
    end
    local height = getRestHeight(output, joint)
    return input.aboveAttacher and height < 0 or not input.aboveAttacher and height > 0
end

---Returns the PTOs of a machine the shafts of an implement mount on
-- @param table vehicle implement
-- @param integer inputJointDescIndex input attacher joint of the implement
-- @param table attacherVehicle machine it is attached to
-- @param integer jointDescIndex attacher joint of that machine
-- @return table outputs PTO outputs, none without a shaft on a PTO of that machine
local function getShaftOutputs(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)
    local found = {}
    local spec, outputs = vehicle.spec_powerTakeOffs, attacherVehicle.spec_powerTakeOffs
    if spec == nil or outputs == nil then
        return found
    end
    local joint = attacherVehicle:getAttacherJointByJointDescIndex(jointDescIndex)
    for _, output in pairs(outputs.outputPowerTakeOffs) do
        -- a shaft handed on through the implement ahead is left to the game
        if output.attacherJointIndices[jointDescIndex] ~= nil and output.skipToInputAttacherIndex == nil then
            for _, input in pairs(spec.inputPowerTakeOffs) do
                if input.inputAttacherJointIndices[inputJointDescIndex] ~= nil and input.ptoName == output.ptoName
                    and not getIsShaftBarred(input, output, joint) then
                    table.insert(found, output)
                    break
                end
            end
        end
    end
    return found
end

---Tells whether a socket of a machine takes a hose: any socket of its own, the end of a pipe only while the pipe is shown
-- @param table attacherVehicle machine
-- @param table target socket of that machine
-- @return boolean isOffered true when it takes one
local function getIsSocketOffered(attacherVehicle, target)
    local pipe = attacherVehicle.spec_connectionHoses.targetNodeToToolConnection[target.index]
    return pipe == nil or shownPipes[pipe] == true
end

---Returns the sockets a machine has for a hose on an attacher joint, free or taken
-- @param table attacherVehicle machine
-- @param integer jointDescIndex attacher joint of that machine
-- @param table hose hose of the implement
-- @return table sockets sockets of its kind
local function findSockets(attacherVehicle, jointDescIndex, hose)
    local spec = attacherVehicle.spec_connectionHoses
    local sockets = {}
    for _, target in ipairs(spec ~= nil and spec.targetNodesByType[hose.type] or {}) do
        if target.attacherJointIndices[jointDescIndex] ~= nil and target.specType == hose.specType
            and getIsSocketOffered(attacherVehicle, target) then
            table.insert(sockets, target)
        end
    end
    return sockets
end

---Tells whether a machine has a socket of its own for a hose on an attacher joint
-- @param table attacherVehicle machine
-- @param integer jointDescIndex attacher joint of that machine
-- @param table hose hose of the implement
-- @return boolean isOffered true with a socket
local function getIsHoseOffered(attacherVehicle, jointDescIndex, hose)
    return #findSockets(attacherVehicle, jointDescIndex, hose) > 0
end

---Tells whether the hitch lays a hose of an implement itself
-- @param table attacherVehicle machine
-- @param integer jointDescIndex attacher joint of that machine
-- @param table hose hose of the implement
-- @return boolean isFollowed false for a hose without a family, and for a transfer hose the machine offers no socket to
local function getIsHoseFollowed(attacherVehicle, jointDescIndex, hose)
    local family = getHoseFamily(hose.type)
    return family ~= nil and (family ~= FAMILY.TRANSFER or getIsHoseOffered(attacherVehicle, jointDescIndex, hose))
end

---Returns the implement that brings a hose to an end of a pipe of a machine
-- @param table carrier machine
-- @param table target end of the pipe
-- @param table claimed free hoses other pipes of the machine count on already
-- @return table? vehicle implement, nil without one
-- @return table? hose its hose on that end, else its first one free
local function getEndHose(carrier, target, claimed)
    local found, free = nil, nil
    for _, attached in ipairs(carrier:getAttachedImplements()) do
        local vehicle = attached.object
        local spec = vehicle ~= nil and vehicle.spec_connectionHoses or nil
        -- an implement being detached stays in the list of the machine until its detach ends
        if spec ~= nil and spec.connectionHosesActive and vehicle.spec_rmsHitch.leftMachine == nil
            and target.attacherJointIndices[attached.jointDescIndex] ~= nil then
            for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(attached.inputJointDescIndex)) do
                if hose.type == target.type and hose.specType == target.specType then
                    if hose.targetHose == target then
                        return vehicle, hose
                    elseif hose.targetHose == nil and free == nil and not claimed[hose] then
                        found, free = vehicle, hose
                    end
                end
            end
        end
    end
    return found, free
end

---Returns the implements each pipe of a machine runs between
-- @param table carrier machine
-- @return table pairs implement, hose and socket of each end, by pipe that has an implement at each end
local function getPipePairs(carrier)
    local spec = carrier.spec_connectionHoses
    local found, claimed = {}, {}
    for _, pipe in ipairs(spec.toolConnectorHoses) do
        local pair = {}
        for index, target in ipairs({ spec.targetNodes[pipe.startTargetNodeIndex], spec.targetNodes[pipe.endTargetNodeIndex] }) do
            local vehicle, hose = getEndHose(carrier, target, claimed)
            pair[index] = vehicle ~= nil and { vehicle = vehicle, hose = hose, target = target } or nil
        end
        if pair[1] ~= nil and pair[2] ~= nil and pair[1].vehicle ~= pair[2].vehicle then
            claimed[pair[1].hose], claimed[pair[2].hose] = true, true
            found[pipe] = pair
        end
    end
    return found
end

---Tells whether an implement has transfer hoses for sockets of the machine it is attached to
-- @param table vehicle implement
-- @param table attacherVehicle machine it is attached to
-- @param table implement attached implement of the game
-- @return boolean hasLine true with such a hose
-- @return boolean isOff true with one left off
local function getDirectLine(vehicle, attacherVehicle, implement)
    local spec, offered = vehicle.spec_connectionHoses, attacherVehicle.spec_connectionHoses
    if spec == nil or offered == nil or not spec.connectionHosesActive then
        return false, false
    end
    local kinds = {}
    for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(implement.inputJointDescIndex)) do
        if getHoseFamily(hose.type) == FAMILY.TRANSFER then
            local key = hose.type .. "/" .. tostring(hose.specType)
            local kind = kinds[key]
            if kind == nil then
                kind = { hoses = 0, laid = 0, sockets = 0 }
                for _, target in ipairs(offered.targetNodesByType[hose.type] or {}) do
                    if target.attacherJointIndices[implement.jointDescIndex] ~= nil and target.specType == hose.specType
                        and offered.targetNodeToToolConnection[target.index] == nil then
                        kind.sockets = kind.sockets + 1
                    end
                end
                kinds[key] = kind
            end
            kind.hoses = kind.hoses + 1
            kind.laid = kind.laid + (hose.targetHose ~= nil and 1 or 0)
        end
    end
    local hasLine, isOff = false, false
    for _, kind in pairs(kinds) do
        hasLine = hasLine or kind.sockets > 0
        isOff = isOff or kind.laid < math.min(kind.hoses, kind.sockets)
    end
    return hasLine, isOff
end

---Returns the machines a vehicle reaches along the transfer lines of its hitch
-- @param table lines transfer lines of the hitch
-- @param table vehicle vehicle
-- @param boolean isWhole true to follow only the lines with every hose on
-- @return table reached true by machine reached
local function getReached(lines, vehicle, isWhole)
    local reached, queue = { [vehicle] = true }, { vehicle }
    while #queue > 0 do
        local current = table.remove(queue)
        for _, line in ipairs(lines) do
            local other = line.first == current and line.second or line.second == current and line.first or nil
            if other ~= nil and not reached[other] and (line.isWhole or not isWhole) then
                reached[other] = true
                table.insert(queue, other)
            end
        end
    end
    return reached
end

---Tells whether a hose left off cuts the transfer lines between two machines of a hitch
-- @param table tank machine
-- @param table vehicle machine
-- @return boolean isCut true while what one holds does not reach the other
local function getIsTransferCut(tank, vehicle)
    if RMS_Hitch.getIsHandledByOtherMod() then
        return false
    end
    local reach = reaches[vehicle]
    if reach == nil then
        local lines = {}
        -- two machines linked by several lines need all of them
        local function add(first, second, isWhole)
            for _, line in ipairs(lines) do
                if line.first == first and line.second == second or line.first == second and line.second == first then
                    line.isWhole = line.isWhole and isWhole
                    return
                end
            end
            table.insert(lines, { first = first, second = second, isWhole = isWhole })
        end
        for _, each in ipairs(vehicle.rootVehicle.childVehicles) do
            local attacherVehicle, implement = RMS_Hitch.getHitch(each)
            if implement ~= nil then
                local hasLine, isOff = getDirectLine(each, attacherVehicle, implement)
                if hasLine then
                    add(each, attacherVehicle, not isOff)
                end
            end
            if each.spec_connectionHoses ~= nil and each.getAttachedImplements ~= nil then
                for pipe, pair in pairs(getPipePairs(each)) do
                    if shownPipes[pipe] then
                        add(pair[1].vehicle, pair[2].vehicle, pair[1].hose.targetHose == pair[1].target and pair[2].hose.targetHose == pair[2].target)
                    end
                end
            end
        end
        reach = { linked = getReached(lines, vehicle, false), fed = getReached(lines, vehicle, true) }
        reaches[vehicle] = reach
    end
    return reach.linked[tank] == true and reach.fed[tank] == nil
end

---Tells whether a coupling of its own has its other half on the machine
-- @param table coupling hose or target of the implement
-- @param table? halves targets or hoses the machine declares on its attacher joint
-- @return boolean isOffered true when the machine has it
local function getIsCustomOffered(coupling, halves)
    for _, half in ipairs(halves or {}) do
        if half.type == coupling.type and half.specType == coupling.specType then
            return true
        end
    end
    return false
end

---Calls a function with each coupling of its own an implement declares on an input attacher joint
-- @param table vehicle implement
-- @param integer inputJointDescIndex input attacher joint of the implement
-- @param table attacherVehicle machine it is attached to
-- @param integer jointDescIndex attacher joint of that machine
-- @param function callback takes family, hose, target (one nil while unplugged), isOffered, half of the implement, halves of the machine
local function forEachCustomCoupling(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex, callback)
    local spec, offered = vehicle.spec_connectionHoses, attacherVehicle.spec_connectionHoses
    local targets = offered ~= nil and offered.customHoseTargetsByAttacher[jointDescIndex] or nil
    for _, customHose in ipairs(spec.customHosesByInputAttacher[inputJointDescIndex] or {}) do
        callback(RMS_Hitch.getCustomFamily(customHose.type), customHose, customHose.connectedTarget, getIsCustomOffered(customHose, targets), customHose,
            targets)
    end
    local hoses = offered ~= nil and offered.customHosesByAttacher[jointDescIndex] or nil
    for _, customTarget in ipairs(spec.customHoseTargetsByInputAttacher[inputJointDescIndex] or {}) do
        callback(RMS_Hitch.getCustomFamily(customTarget.type), customTarget.connectedHose, customTarget, getIsCustomOffered(customTarget, hoses),
            customTarget, hoses)
    end
end

---Returns a state with every coupler of its own alike
-- @param boolean isCoupled value of every family
-- @return table coupled value by family
local function getEvenCouplers(isCoupled)
    local coupled = {}
    for _, family in ipairs(COUPLER_FAMILIES) do
        coupled[family] = isCoupled
    end
    return coupled
end

---Returns the hoses of an attached implement a player carries to their socket, the machine having a kind of socket for each
-- @param table vehicle implement
-- @param integer? family family, nil for every family
-- @return table hoses hoses of the game
function RMS_Hitch.getHoses(vehicle, family)
    local hoses = {}
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    local spec = vehicle.spec_connectionHoses
    if implement == nil or spec == nil or not spec.connectionHosesActive then
        return hoses
    end
    for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(implement.inputJointDescIndex)) do
        local hoseFamily = getHoseFamily(hose.type)
        if hoseFamily ~= nil and (family == nil or hoseFamily == family) and getIsHoseOffered(attacherVehicle, implement.jointDescIndex, hose) then
            table.insert(hoses, hose)
        end
    end
    return hoses
end

---Returns the sockets of the machine made for a hose of an attached implement, free or taken
-- @param table vehicle implement
-- @param table hose hose of the game
-- @return table sockets sockets of its kind
function RMS_Hitch.getSockets(vehicle, hose)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    return findSockets(attacherVehicle, implement.jointDescIndex, hose)
end

---Returns the sockets of the machine a hose of an attached implement may be plugged into
-- @param table vehicle implement
-- @param table hose hose of the game
-- @return table sockets free sockets of its kind in the order the game takes them, without the nodes that hand a hose on nor the ends of a hidden pipe
function RMS_Hitch.getFreeSockets(vehicle, hose)
    local sockets = {}
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement ~= nil and attacherVehicle.iterateConnectionTargets ~= nil then
        attacherVehicle:iterateConnectionTargets(function(target, isSkipNode)
            if not isSkipNode and getIsSocketOffered(attacherVehicle, target) then
                table.insert(sockets, target)
            end
            return true
        end, implement.jointDescIndex, hose.type, hose.specType)
    end
    return sockets
end

---Tells whether a hose of an attached implement is on a socket
-- @param table vehicle implement
-- @param table hose hose of the game
-- @return boolean isOn true when plugged
function RMS_Hitch.getIsHoseOn(vehicle, hose)
    local sockets = vehicle.spec_rmsHitch.sockets
    return sockets ~= nil and sockets[hose.index] ~= nil
end

---Tells whether a hose off any socket is left over: those of its kind fill every socket made for them
-- @param table vehicle implement
-- @param table hose hose of the game
-- @param table hoses hoses of its family
-- @return boolean isSpare false for an air line, a trailer braking until each one is on
function RMS_Hitch.getIsSpare(vehicle, hose, hoses)
    if getHoseFamily(hose.type) == FAMILY.AIR then
        return false
    end
    local count = 0
    for _, other in ipairs(hoses) do
        if other.type == hose.type and other.specType == hose.specType and RMS_Hitch.getIsHoseOn(vehicle, other) then
            count = count + 1
        end
    end
    return count >= #RMS_Hitch.getSockets(vehicle, hose)
end

---Returns the player who carries a hose of an attached implement
-- @param table vehicle implement
-- @param table hose hose of the game
-- @return integer? userId user id of the player, nil for a hose nobody carries
function RMS_Hitch.getHoseHolder(vehicle, hose)
    return vehicle.spec_rmsHitch.holders[hose.index]
end

---Returns where a hose waits on its implement
-- @param table hose hose of the game
-- @return entityId node its stowed plug where the implement shows one, else where the hose starts
function RMS_Hitch.getStowNode(hose)
    return hose.adapterNode or hose.hoseNode
end

---Returns the socket a hose of an attached implement is plugged into
-- @param table vehicle implement
-- @param table hose hose of the game
-- @return table? target socket of the machine, the one its state gives it while the game still waits to join it, nil off any socket
function RMS_Hitch.getHoseSocket(vehicle, hose)
    local sockets = vehicle.spec_rmsHitch.sockets
    if hose.targetHose ~= nil or sockets == nil or sockets[hose.index] == nil then
        return hose.targetHose
    end
    return vehicle:getAttacherVehicle().spec_connectionHoses.targetNodes[sockets[hose.index]]
end

---Tells whether an implement has a coupler of its own in a family the machine has the other half of
-- @param table vehicle implement
-- @param integer family family
-- @return boolean hasCoupler true with one
-- @return boolean isJoined true once each one is joined
function RMS_Hitch.getHasCoupler(vehicle, family)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    local hasCoupler, isJoined = false, true
    if implement ~= nil and vehicle.spec_connectionHoses ~= nil then
        forEachCustomCoupling(vehicle, implement.inputJointDescIndex, attacherVehicle, implement.jointDescIndex,
            function(customFamily, customHose, customTarget, isOffered)
                if customFamily == family and isOffered then
                    hasCoupler = true
                    isJoined = isJoined and customHose ~= nil and customTarget ~= nil
                end
            end)
    end
    return hasCoupler, hasCoupler and isJoined
end

---Returns the top arm of an attacher joint and where it lands on an implement
-- @param table vehicle implement
-- @param integer inputJointDescIndex input attacher joint of the implement
-- @param table attacherVehicle machine it is attached to
-- @param integer jointDescIndex attacher joint of that machine
-- @return table? topArm top arm of the game, nil when one side has none
-- @return entityId? node top reference node of the implement
local function getTopArm(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)
    local topArm = attacherVehicle:getAttacherJointByJointDescIndex(jointDescIndex).topArm
    local node = vehicle:getInputAttacherJointByJointDescIndex(inputJointDescIndex).topReferenceNode
    if topArm == nil or node == nil then
        return nil, nil
    end
    return topArm, node
end

---Returns the families a hitch asks for, a hose the machine has no socket for left to the game
-- @param table vehicle implement
-- @param integer inputJointDescIndex input attacher joint of the implement
-- @param table attacherVehicle machine it is attached to
-- @param integer jointDescIndex attacher joint of that machine
-- @return table needs true for each family asked for, by family
function RMS_Hitch.getNeeds(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)
    local needs = getEvenState(false)
    needs[FAMILY.PTO] = #getShaftOutputs(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex) > 0
    needs[FAMILY.TOP_LINK] = getTopArm(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex) ~= nil

    local hoses = vehicle.spec_connectionHoses
    if hoses == nil or not hoses.connectionHosesActive then
        return needs
    end
    for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(inputJointDescIndex)) do
        local family = getHoseFamily(hose.type)
        if family ~= nil and not needs[family] then
            needs[family] = getIsHoseOffered(attacherVehicle, jointDescIndex, hose)
        end
    end
    forEachCustomCoupling(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex, function(family, _, _, isOffered)
        needs[family] = needs[family] or isOffered
    end)
    return needs
end

---Returns the families the hitch of an attached implement asks for
-- @param table vehicle implement
-- @return table? needs true for each family asked for, nil when detached
function RMS_Hitch.getAttachedNeeds(vehicle)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil then
        return nil
    end
    return RMS_Hitch.getNeeds(vehicle, implement.inputJointDescIndex, attacherVehicle, implement.jointDescIndex)
end

---Tells whether RMS leaves the hitch of an implement to the game
-- @param table vehicle implement
-- @return boolean isLeft true without the specialization, or for a contract implement
function RMS_Hitch.getIsLeftToGame(vehicle)
    return vehicle.spec_rmsHitch == nil or vehicle.propertyState == VehiclePropertyState.MISSION
end

---Returns where a coupling of an attached implement is plugged
-- @param table vehicle implement
-- @param table attacherVehicle machine it is attached to
-- @param table implement attached implement of the game
-- @param integer family family
-- @return entityId? node PTO stub of the machine, top reference of the implement, else coupler of its own of the family
function RMS_Hitch.getCouplingNode(vehicle, attacherVehicle, implement, family)
    local inputJointDescIndex, jointDescIndex = implement.inputJointDescIndex, implement.jointDescIndex
    if family == FAMILY.TOP_LINK then
        local _, node = getTopArm(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)
        return node
    elseif family == FAMILY.PTO then
        local output = getShaftOutputs(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)[1]
        return output ~= nil and output.outputNode or nil
    end
    local node = nil
    if vehicle.spec_connectionHoses ~= nil then
        forEachCustomCoupling(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex,
            function(customFamily, customHose, customTarget, isOffered)
                if customFamily == family and isOffered then
                    node = node or (customTarget or customHose).node
                end
            end)
    end
    return node
end

---Counts what an attached implement joins on its machine for a family
-- @param table vehicle implement
-- @param integer family family
-- @return integer wanted shafts, hoses and couplers the machine has a kind of socket for
-- @return integer joined those the game has joined, among them
-- @return boolean hasRoom false when none of the couplings still to join finds a socket free
local function countCouplings(vehicle, family)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil or family == FAMILY.TOP_LINK then
        return 0, 0, true
    end
    local inputJointDescIndex, jointDescIndex = implement.inputJointDescIndex, implement.jointDescIndex
    local wanted, joined, room = 0, 0, 0
    if family == FAMILY.PTO then
        for _, output in ipairs(getShaftOutputs(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)) do
            wanted = wanted + 1
            -- the game leaves a shaft too short or too bent for its PTO parked on the implement
            local shaft = output.connectedVehicle == vehicle and output.connectedInput.linkNode or nil
            if output.connectedVehicle == vehicle and (shaft == nil or getParent(shaft) == output.outputNode) then
                joined = joined + 1
            elseif output.connectedVehicle == nil or output.connectedVehicle == vehicle then
                room = room + 1
            end
        end
        return wanted, joined, joined == wanted or room > 0
    end
    if vehicle.spec_connectionHoses == nil then
        return 0, 0, true
    end

    for _, hose in ipairs(RMS_Hitch.getHoses(vehicle, family)) do
        wanted = wanted + 1
        if hose.connectedObject ~= nil then
            joined = joined + 1
        elseif #RMS_Hitch.getFreeSockets(vehicle, hose) > 0 then
            room = room + 1
        end
    end

    -- by kind of coupler: those of the implement, those joined, the halves of the machine, those free
    local kinds = {}
    local function getKind(key, sockets, getIsSocket, getIsFree)
        local kind = kinds[key]
        if kind == nil then
            kind = { couplings = 0, joined = 0, sockets = 0, free = 0 }
            for _, socket in ipairs(sockets or {}) do
                if getIsSocket(socket) then
                    kind.sockets = kind.sockets + 1
                    kind.free = kind.free + (getIsFree(socket) and 1 or 0)
                end
            end
            kinds[key] = kind
        end
        return kind
    end
    forEachCustomCoupling(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex,
        function(customFamily, customHose, customTarget, isOffered, own, halves)
            if customFamily == family and isOffered then
                local kind = getKind((own == customHose and "hose/" or "target/") .. own.type .. "/" .. tostring(own.specType), halves,
                    function(half) return half.type == own.type and half.specType == own.specType end,
                    function(half) return not half.isActive end)
                kind.couplings = kind.couplings + 1
                kind.joined = kind.joined + (customHose ~= nil and customTarget ~= nil and 1 or 0)
            end
        end)
    for _, kind in pairs(kinds) do
        if kind.sockets > 0 then
            wanted = wanted + kind.couplings
            joined = joined + kind.joined
            room = room + math.min(kind.couplings - kind.joined, kind.free)
        end
    end
    return wanted, joined, joined == wanted or room > 0
end

---Tells whether a coupling of an attached implement is plugged and the game has joined all of it
-- @param table vehicle implement
-- @param integer family family
-- @return boolean isConnected true once every shaft is mounted and every hose lies on a socket, or with nothing of the game to join
function RMS_Hitch.getIsConnected(vehicle, family)
    if not RMS_Hitch.getIsPlugged(vehicle, family) then
        return false
    end
    local wanted, joined = countCouplings(vehicle, family)
    return joined >= wanted
end

---Tells whether a coupling of an attached implement holds it on its machine
-- @param table vehicle implement
-- @param integer family family
-- @return boolean isHeld true with a hose or a coupler joined, or a shaft or a top link plugged
function RMS_Hitch.getIsHeld(vehicle, family)
    local wanted, joined = countCouplings(vehicle, family)
    if family ~= FAMILY.PTO and family ~= FAMILY.TOP_LINK then
        return joined > 0
    end
    return RMS_Hitch.getIsPlugged(vehicle, family) and (joined > 0 or wanted == 0)
end

---Takes a hose of an implement off its socket, the sound the implement has for it heard
-- @param table vehicle implement
-- @param table hose hose of the game
local function disconnect(vehicle, hose)
    local sample = hose.targetHose ~= nil and vehicle.isClient and vehicle.spec_connectionHoses.samples.disconnect[hose.type] or nil
    vehicle:disconnectHose(hose)
    isHeard = isHeard or sample ~= nil and g_soundManager:getIsSamplePlaying(sample)
end

---Joins or parts the couplers of its own an attached implement has in a family
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isCoupled true to join them
local function setCouplersJoined(vehicle, family, isCoupled)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil or vehicle.spec_connectionHoses == nil or implement.attachingIsInProgress then
        return
    end
    local inputJointDescIndex, jointDescIndex = implement.inputJointDescIndex, implement.jointDescIndex
    if isCoupled then
        if vehicle.spec_connectionHoses.connectionHosesActive then
            vehicle:connectCustomHosesToAttacherVehicle(attacherVehicle, inputJointDescIndex, jointDescIndex)
        end
        return
    end
    forEachCustomCoupling(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex, function(customFamily, customHose, customTarget)
        if customFamily == family and customHose ~= nil and customTarget ~= nil then
            vehicle:disconnectCustomHoseNode(customHose, customTarget)
        end
    end)
end

---Mounts or parks the PTO shaft of an attached implement
-- @param table vehicle implement
-- @param table attacherVehicle machine it is attached to
-- @param table implement attached implement of the game
-- @param boolean isPlugged true to mount it
local function setShaftMounted(vehicle, attacherVehicle, implement, isPlugged)
    if attacherVehicle.attachPowerTakeOff == nil then
        return
    end
    local inputJointDescIndex, jointDescIndex = implement.inputJointDescIndex, implement.jointDescIndex
    if isPlugged then
        -- a shaft the hitch does not ask for is left to the game, and a PTO another implement holds keeps its shaft
        local wanted, _, hasRoom = countCouplings(vehicle, FAMILY.PTO)
        if wanted == 0 or not hasRoom then
            return
        end
        attacherVehicle:attachPowerTakeOff(vehicle, inputJointDescIndex, jointDescIndex)
        -- the game mounts the shaft itself at the end of a hitch still under way
        if not implement.attachingIsInProgress then
            PowerTakeOffs.onPostAttachImplement(attacherVehicle, vehicle, inputJointDescIndex, jointDescIndex)
        end
        return
    end
    -- the game drops the shafts waiting on every joint of the machine
    local spec = attacherVehicle.spec_powerTakeOffs
    local waiting = spec.delayedPowerTakeOffsMountings
    attacherVehicle:detachPowerTakeOff(attacherVehicle, implement)
    for _, mounting in ipairs(waiting) do
        if mounting.jointDescIndex ~= jointDescIndex then
            table.insert(spec.delayedPowerTakeOffsMountings, mounting)
        end
    end
end

---Lays the top arm of a hitch on its implement, or stows it on its machine
-- @param table vehicle implement
-- @param table attacherVehicle machine it is attached to
-- @param table implement attached implement of the game
-- @param boolean isFitted true to lay it on the implement
local function setTopLinkFitted(vehicle, attacherVehicle, implement, isFitted)
    local topArm, node = getTopArm(vehicle, implement.inputJointDescIndex, attacherVehicle, implement.jointDescIndex)
    if topArm == nil then
        return
    end
    local spec = vehicle.spec_rmsHitch
    if isFitted then
        stowed[topArm], spec.stowedTopArm = nil, nil
    else
        stowed[topArm], spec.stowedTopArm = true, topArm
    end
    topArm:setIsActive(isFitted)
    if isFitted then
        -- the game aims it at the implement on the updates of a machine in use only
        topArm:update(0, node)
    end
end

---Hands the top arm an implement kept stowed back to the game
-- @param table vehicle implement
local function freeTopArm(vehicle)
    local spec = vehicle.spec_rmsHitch
    if spec.stowedTopArm ~= nil then
        stowed[spec.stowedTopArm], spec.stowedTopArm = nil, nil
    end
end

---Reads the lamps of a vehicle and of what it carries again, the beacons handed on by the game from the first one
-- @param table vehicle vehicle
-- @param boolean? isCarried true for what the first vehicle carries
local function relight(vehicle, isCarried)
    if vehicle.setLightsTypesMask ~= nil then
        vehicle:setLightsTypesMask(vehicle:getLightsTypesMask(), true, true)
        local attacherVehicle = vehicle:getAttacherVehicle()
        if not isCarried and attacherVehicle ~= nil and attacherVehicle.getBeaconLightsVisibility ~= nil then
            vehicle:setBeaconLightsVisibility(attacherVehicle:getBeaconLightsVisibility(), true, true)
        end
        -- the server hands the lamps of a vehicle on to what it carries by itself
        if vehicle.isServer then
            return
        end
    end
    for _, attached in ipairs(vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or {}) do
        if attached.object ~= nil then
            relight(attached.object, true)
        end
    end
end

---Gives a trailer the brake pedal its air line carries, on the server
-- @param table vehicle trailer
-- @param table attacherVehicle machine it is attached to
-- @param boolean isPlugged true once the air is plugged
local function rebrake(vehicle, attacherVehicle, isPlugged)
    if vehicle.brake == nil then
        return
    end
    if not isPlugged then
        vehicle:brake(1)
    elseif attacherVehicle.spec_wheels ~= nil then
        SpecializationUtil.raiseEvent(attacherVehicle, "onBrake", attacherVehicle.spec_wheels.brakePedal)
    else
        vehicle:brake(0)
    end
end

---Tells whether a tank of the hitch holds a product a vehicle is cut from
-- @param table vehicle vehicle the product is for
-- @param table? fillTypes fill types looked for
-- @param integer? fillType only fill type looked for
-- @return boolean isHeldBack true with such a tank
local function getIsHeldBack(vehicle, fillTypes, fillType)
    for _, tank in ipairs(vehicle.rootVehicle.childVehicles) do
        local isCut = nil
        for _, fillUnit in ipairs(tank ~= vehicle and tank.spec_fillUnit ~= nil and tank:getFillUnits() or {}) do
            if fillUnit.fillLevel > 0 and (fillUnit.fillType == fillType or fillTypes ~= nil and table.find(fillTypes, fillUnit.fillType) ~= nil) then
                if isCut == nil then
                    isCut = getIsTransferCut(tank, vehicle)
                end
                if isCut then
                    return true
                end
            end
        end
    end
    return false
end

---Tells whether a seeder is empty and cut from its seed
-- @param table vehicle vehicle
-- @return boolean isKept true while it is
local function getIsSeedKept(vehicle)
    local sowingMachine = vehicle.spec_sowingMachine
    return sowingMachine ~= nil and sowingMachine.consumableName == nil and vehicle:getFillUnitFillLevel(sowingMachine.fillUnitIndex) <= 0
        and getIsHeldBack(vehicle, nil, sowingMachine.seedFillType)
end

---Tells whether a sprayer is empty and cut from what it spreads
-- @param table vehicle vehicle
-- @return boolean isKept true while it is
local function getIsSprayKept(vehicle)
    local sprayer = vehicle.spec_sprayer
    return sprayer ~= nil and sprayer.allowsSpraying and vehicle:getFillUnitFillLevel(vehicle:getSprayerFillUnitIndex()) <= 0
        and getIsHeldBack(vehicle, sprayer.supportedSprayTypes, nil)
end

---Tells whether a seeder or a sprayer is empty and cut from its product
-- @param table vehicle vehicle
-- @param boolean? isAny true to count what a seeder spreads besides its seed
-- @return boolean isKeptEmpty true while it is
local function getIsKeptEmpty(vehicle, isAny)
    local sowingMachine = vehicle.spec_sowingMachine
    if sowingMachine ~= nil and sowingMachine.consumableName == nil and not isAny then
        return getIsSeedKept(vehicle)
    end
    return getIsSeedKept(vehicle) or getIsSprayKept(vehicle)
end

---Returns why a machine may not be turned on by its own hitch
-- @param table vehicle vehicle
-- @return string? reason l10n key, nil when its hitch allows it
local function getOwnTurnOnRefusal(vehicle)
    if not RMS_Hitch.getIsPlugged(vehicle, FAMILY.PTO) then
        return "rms_hitch_missing_pto"
    end
    for _, input in pairs(vehicle.spec_powerTakeOffs ~= nil and vehicle.spec_powerTakeOffs.inputPowerTakeOffs or {}) do
        if input.connectedVehicle ~= nil then
            -- a shaft turns with the one of each machine ahead
            return not RMS_Hitch.getIsLive(vehicle, FAMILY.PTO) and "rms_hitch_missing_pto" or nil
        end
    end
    return RMS_Hitch.getIsDry(vehicle) and "rms_hitch_missing_hydraulic" or nil
end

---Returns why a machine may not be turned on by its hitch, or by the one of the header of a harvester
-- @param table vehicle vehicle
-- @return string? reason l10n key, nil when allowed
function RMS_Hitch.getTurnOnRefusal(vehicle)
    if next(lacking) == nil then
        return nil
    end
    local refusal = getOwnTurnOnRefusal(vehicle) or getIsKeptEmpty(vehicle) and TRANSFER_REFUSAL or nil
    local combine = vehicle.spec_combine
    if refusal == nil and combine ~= nil then
        for cutter in pairs(combine.attachedCutters) do
            if cutter ~= vehicle then
                refusal = refusal or getOwnTurnOnRefusal(cutter)
            end
        end
    end
    return refusal
end

---Turns off a machine and the implements it carries that their hitch refuses to run
-- @param table vehicle vehicle
local function settle(vehicle)
    local refusal = vehicle.getIsTurnedOn ~= nil and vehicle:getIsTurnedOn() and RMS_Hitch.getTurnOnRefusal(vehicle) or nil
    if refusal == TRANSFER_REFUSAL then
        -- tank levels reach the players late: the server alone judges
        if vehicle.isServer then
            vehicle:setIsTurnedOn(false)
        end
    elseif refusal ~= nil then
        vehicle:setIsTurnedOn(false, true)
    end
    for _, attached in ipairs(vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or {}) do
        if attached.object ~= nil then
            settle(attached.object)
        end
    end
end

---Carries a changed coupling out on the hitch of an attached implement, its hoses and couplers laid by their own gestures
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true when plugged
local function applyFamily(vehicle, family, isPlugged)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil then
        return
    end
    if family == FAMILY.TOP_LINK then
        setTopLinkFitted(vehicle, attacherVehicle, implement, isPlugged)
    elseif family == FAMILY.PTO then
        setShaftMounted(vehicle, attacherVehicle, implement, isPlugged)
    elseif vehicle.spec_connectionHoses ~= nil and family ~= FAMILY.TRANSFER then
        -- the hoses this implement hands on for the ones it carries follow its own
        local handedOn = vehicle.spec_connectionHoses.updateableHoses
        for index = #handedOn, 1, -1 do
            local hose = handedOn[index]
            if not isPlugged and hose ~= nil and hose.isClonedSkipNodeHose and hose.connectedObject == attacherVehicle
                and getHoseFamily(hose.type) == family then
                vehicle:disconnectHose(hose)
            end
        end
        if isPlugged and not implement.attachingIsInProgress then
            vehicle:retryHoseSkipNodeConnections()
        end
    end
    if family == FAMILY.ELECTRIC then
        relight(vehicle)
    elseif family == FAMILY.AIR and vehicle.isServer then
        rebrake(vehicle, attacherVehicle, isPlugged)
    end
    if not isPlugged then
        settle(vehicle.rootVehicle)
    end
end

---Takes off a socket the hose the game laid there for an implement that does not keep it on that socket
-- @param table target socket of a machine
local function freeSocket(target)
    local holder = target.connectedObject
    for _, hose in ipairs(holder.spec_connectionHoses.updateableHoses) do
        if hose.targetHose == target then
            local sockets = holder.spec_rmsHitch ~= nil and holder.spec_rmsHitch.sockets or nil
            -- a hose handed on along the implement has no socket of its own
            if hose.index == nil or sockets == nil or sockets[hose.index] ~= target.index then
                holder:disconnectHose(hose)
            end
            return
        end
    end
end

---Lays the hoses of an attached implement on the sockets its state gives them, and takes the others off
-- @param table vehicle implement
local function layHoses(vehicle)
    local spec = vehicle.spec_rmsHitch
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil or spec.sockets == nil or not vehicle.spec_connectionHoses.connectionHosesActive then
        return
    end
    local targets = attacherVehicle.spec_connectionHoses ~= nil and attacherVehicle.spec_connectionHoses.targetNodes or {}
    -- every hose to move comes off before the first one is laid: two of them may swap their sockets
    local moved = {}
    for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(implement.inputJointDescIndex)) do
        local current = hose.targetHose
        -- a hose handed on along the implement ahead stays with the game
        if getIsHoseFollowed(attacherVehicle, implement.jointDescIndex, hose) and not (current ~= nil and current.isSkipNode) then
            local index = spec.sockets[hose.index]
            local target = index ~= nil and targets[index] or nil
            if current ~= target or index ~= nil and target == nil then
                if current ~= nil then
                    vehicle:disconnectHose(hose)
                end
                table.insert(moved, { hose = hose, target = target })
            end
        end
    end
    for _, move in ipairs(moved) do
        local hose, target = move.hose, move.target
        if target ~= nil and target.type == hose.type and target.specType == hose.specType then
            if target.connectedObject ~= nil then
                freeSocket(target)
            end
            -- a socket another implement keeps is asked for again once that implement has laid its own hoses
            if target.connectedObject == nil then
                vehicle:connectHose(hose, attacherVehicle, target)
            end
        elseif vehicle.isServer then
            -- a saved socket the machine no longer has
            spec.sockets[hose.index] = nil
        end
    end
    -- the game lays again what lost its socket, and what waited for one
    if #moved > 0 and attacherVehicle.retryHoseSkipNodeConnections ~= nil then
        attacherVehicle:retryHoseSkipNodeConnections()
    end
end

---Shows in the hand of their player the hoses of an attached implement its state gives one
-- @param table vehicle implement
local function showHeldHoses(vehicle)
    local hoses = vehicle.spec_connectionHoses ~= nil and vehicle.spec_connectionHoses.hoseNodes or {}
    for index, userId in pairs(vehicle.spec_rmsHitch.holders) do
        if hoses[index] ~= nil and RMS_Hitch.getHitch(vehicle) ~= nil then
            RMS_HitchHand.hold(vehicle, hoses[index], userId)
        end
    end
end

---Follows the hoses of an implement the game has just attached by itself, each from the socket the game gave it
-- @param table vehicle implement
local function followHoses(vehicle)
    local spec = vehicle.spec_rmsHitch
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    spec.sockets = {}
    for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(implement.inputJointDescIndex)) do
        local target = hose.targetHose
        -- a hose handed on along the implement ahead stays with the game
        if getIsHoseFollowed(attacherVehicle, implement.jointDescIndex, hose) and not (target ~= nil and target.isSkipNode) then
            spec.sockets[hose.index] = target ~= nil and target.index or nil
            -- the players lay it where the server has it, whatever their own game gave it
            if vehicle.isServer then
                g_server:broadcastEvent(RMS_HitchHoseEvent.new(vehicle, hose.index, spec.sockets[hose.index] or 0, 0, false), nil, nil, vehicle)
            end
        end
    end
end

---Lays the hoses of an attached implement as its state gives them, those a player carries in his hand
-- @param table vehicle implement
local function settleHoses(vehicle)
    layHoses(vehicle)
    showHeldHoses(vehicle)
end

---Follows an implement as long as a coupling of its hitch, or a hose that links it to another machine, is off
-- @param table vehicle implement
function RMS_Hitch.refreshLacking(vehicle)
    local isLacking = RMS_HitchLink.getHasOff(vehicle)
    for family = 1, NUM_FAMILIES do
        isLacking = isLacking or not vehicle.spec_rmsHitch.plugged[family]
    end
    lacking[vehicle] = isLacking and (lacking[vehicle] or 0) or nil
end

---Sets the couplings of an implement and carries each change out, the same way before and after its hitch
-- @param table vehicle implement
-- @param table plugged true for each plugged family, by family
-- @param table coupled true for each family whose coupler of its own is joined, by family
-- @param integer hoses one of RMS_Hitch.HOSES
function RMS_Hitch.setState(vehicle, plugged, coupled, hoses)
    local spec = vehicle.spec_rmsHitch
    if hoses ~= HOSES.KEEP then
        RMS_HitchHand.releaseAll(vehicle)
        spec.holders = {}
        spec.sockets = hoses == HOSES.STOW and vehicle.spec_connectionHoses ~= nil and {} or nil
        layHoses(vehicle)
    end
    for _, family in ipairs(COUPLER_FAMILIES) do
        if spec.coupled[family] ~= coupled[family] then
            spec.coupled[family] = coupled[family]
            setCouplersJoined(vehicle, family, coupled[family])
        end
    end
    for family = 1, NUM_FAMILIES do
        local isPlugged = plugged[family]
        if spec.plugged[family] ~= isPlugged then
            spec.plugged[family] = isPlugged
            lacking[vehicle] = lacking[vehicle] or 0
            applyFamily(vehicle, family, isPlugged)
        end
    end
    RMS_Hitch.refreshLacking(vehicle)
    RMS_HitchAim.refresh()
end

---Returns a sound of a gesture, loaded on its first use
-- @param table vehicle implement
-- @param string name name of the sound
-- @return table sound sample and node it is heard from
local function getSound(vehicle, name)
    local spec = vehicle.spec_rmsHitch
    spec.sounds = spec.sounds or {}
    if spec.sounds[name] == nil then
        local soundsFile = loadXMLFile("rmsHitchSounds", modDirectory .. "sounds/sounds.xml")
        -- the game hangs every variant of a sound on the node it is loaded under
        local node = createTransformGroup("rmsHitchSound")
        link(getRootNode(), node)
        spec.sounds[name] = { node = node,
            sample = g_soundManager:loadSampleFromXML(soundsFile, "sounds", name, modDirectory, node, 1, AudioGroup.VEHICLE) }
        delete(soundsFile)
    end
    return spec.sounds[name]
end

---Plays the sound of a gesture on an implement
-- @param table vehicle implement
-- @param string name name of the sound
-- @param float x x of the gesture (world)
-- @param float y y (world)
-- @param float z z (world)
function RMS_Hitch.playSound(vehicle, name, x, y, z)
    local sound = getSound(vehicle, name)
    setWorldTranslation(sound.node, x, y, z)
    g_soundManager:playSample(sound.sample)
end

---Returns where the gesture on a coupling of an attached implement is heard
-- @param table vehicle implement
-- @param integer family family
-- @return float? x x of the coupling, else of the attacher joint (world), nil when detached
-- @return float? y y (world)
-- @return float? z z (world)
local function getGesturePlace(vehicle, family)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil then
        return nil
    end
    return getWorldTranslation(RMS_Hitch.getCouplingNode(vehicle, attacherVehicle, implement, family)
        or attacherVehicle:getAttacherJointByJointDescIndex(implement.jointDescIndex).jointTransform)
end

---Plays the sound of a gesture on a coupling of an implement
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true once plugged
-- @param float x x of the coupling (world)
-- @param float y y (world)
-- @param float z z (world)
function RMS_Hitch.playGesture(vehicle, family, isPlugged, x, y, z)
    local name = RMS_Hitch.FAMILY_NAMES[family]
    RMS_Hitch.playSound(vehicle, "hitch" .. string.upper(string.sub(name, 1, 1)) .. string.sub(name, 2) .. (isPlugged and "On" or "Off"), x, y, z)
end

---Sets the couplings of an implement as the server gives them, with the sound of the gesture that changed one
-- @param table vehicle implement
-- @param table plugged true for each plugged family, by family
-- @param integer? gesture family whose shaft, top link or coupler a player moved by hand, nil or 0 for a state the game set
-- @param table coupled true for each family whose coupler of its own is joined, by family
-- @param integer hoses one of RMS_Hitch.HOSES
function RMS_Hitch.applyState(vehicle, plugged, gesture, coupled, hoses)
    local isGesture = gesture ~= nil and gesture ~= 0 and vehicle.isClient
    local isOn = isGesture and plugged[gesture]
    if isGesture and coupled[gesture] ~= nil then
        isOn = coupled[gesture]
    end
    local x, y, z
    -- a coupling taken off is heard where it was before the game stows it, one put on where the game lays it
    if isGesture and not isOn then
        x, y, z = getGesturePlace(vehicle, gesture)
    end
    isHeard = false
    RMS_Hitch.setState(vehicle, plugged, coupled, hoses)
    if isGesture and isOn then
        x, y, z = getGesturePlace(vehicle, gesture)
    end
    if x ~= nil and not isHeard then
        RMS_Hitch.playGesture(vehicle, gesture, isOn, x, y, z)
    end
end

---Sets the couplings of an implement on the server and tells the players
-- @param table vehicle implement
-- @param table plugged true for each plugged family, by family
-- @param integer? gesture family whose shaft, top link or coupler a player moved by hand
-- @param table? coupled true for each family whose coupler of its own is joined, nil to leave them
-- @param integer? hoses one of RMS_Hitch.HOSES, nil to leave the hoses
local function shareState(vehicle, plugged, gesture, coupled, hoses)
    local spec = vehicle.spec_rmsHitch
    coupled, hoses = coupled or spec.coupled, hoses or HOSES.KEEP
    local isChanged = hoses == HOSES.STOW or hoses == HOSES.RESET and spec.sockets ~= nil
    for family = 1, NUM_FAMILIES do
        isChanged = isChanged or spec.plugged[family] ~= plugged[family]
    end
    for _, family in ipairs(COUPLER_FAMILIES) do
        isChanged = isChanged or spec.coupled[family] ~= coupled[family]
    end
    if isChanged then
        g_server:broadcastEvent(RMS_HitchEvent.new(vehicle, plugged, gesture, coupled, hoses), nil, nil, vehicle)
        RMS_Hitch.applyState(vehicle, plugged, gesture, coupled, hoses)
    end
end

---Tells whether the couplings of an implement count as plugged whatever its hoses, as in the game
-- @param table vehicle implement
-- @return boolean isAuto true with the couplings not plugged by hand, or for a contract implement
function RMS_Hitch.getIsAuto(vehicle)
    return not RMS_Hitch.getIsManual() or RMS_Hitch.getIsLeftToGame(vehicle)
end

---Tells whether a family of hoses of an attached implement carries what it is for
-- @param table vehicle implement
-- @param integer family family
-- @return boolean isJoined true with its coupler joined and no hose left off, stowed or in a hand, that a socket is meant for
local function getIsFamilyJoined(vehicle, family)
    local spec = vehicle.spec_rmsHitch
    if RMS_Hitch.getIsAuto(vehicle) then
        return true
    elseif spec.coupled[family] == false then
        return false
    end
    local hoses = RMS_Hitch.getHoses(vehicle, family)
    for _, hose in ipairs(hoses) do
        if not RMS_Hitch.getIsHoseOn(vehicle, hose) and not RMS_Hitch.getIsSpare(vehicle, hose, hoses) then
            return false
        end
    end
    return true
end

---Works the families of hoses out again from the hoses and tells the players, on the server
-- @param table vehicle implement, each implement of its machine following: a socket freed or taken changes theirs too
local function shareFamilies(vehicle)
    local attacherVehicle = RMS_Hitch.getHitch(vehicle)
    local hitched = { vehicle }
    for _, attached in ipairs(attacherVehicle ~= nil and attacherVehicle:getAttachedImplements() or {}) do
        if attached.object ~= nil and attached.object ~= vehicle and attached.object.spec_rmsHitch ~= nil then
            table.insert(hitched, attached.object)
        end
    end
    for _, each in ipairs(hitched) do
        local plugged = table.clone(each.spec_rmsHitch.plugged)
        for _, family in ipairs(HOSE_FAMILY_LIST) do
            plugged[family] = getIsFamilyJoined(each, family)
        end
        shareState(each, plugged)
    end
end

---Lays a hose of an attached implement on a socket, in the hand of a player or back on the implement, the way the server gives it
-- @param table vehicle implement
-- @param integer hoseIndex index of the hose among those of the implement
-- @param integer targetIndex index of the socket among those of the machine, 0 off any socket
-- @param integer holderId user id of the player who carries it, 0 for none
-- @param boolean isGesture true for a hose a player has just plugged or unplugged by hand, heard at its socket
function RMS_Hitch.setHose(vehicle, hoseIndex, targetIndex, holderId, isGesture)
    local spec = vehicle.spec_rmsHitch
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    local hose = vehicle.spec_connectionHoses ~= nil and vehicle.spec_connectionHoses.hoseNodes[hoseIndex] or nil
    if implement == nil or hose == nil or spec.sockets == nil then
        return
    end

    local target = targetIndex ~= 0 and attacherVehicle.spec_connectionHoses.targetNodes[targetIndex] or nil
    local heard = target or hose.targetHose
    local x, y, z
    if heard ~= nil then
        x, y, z = getWorldTranslation(heard.node)
    end
    isHeard = false
    RMS_HitchHand.release(vehicle, hose)
    spec.sockets[hoseIndex] = target ~= nil and targetIndex or nil
    spec.holders[hoseIndex] = target == nil and holderId ~= 0 and holderId or nil
    if hose.targetHose ~= target then
        if hose.targetHose ~= nil then
            disconnect(vehicle, hose)
        end
        if target ~= nil then
            vehicle:connectHose(hose, attacherVehicle, target)
        end
    end
    if spec.holders[hoseIndex] ~= nil then
        RMS_HitchHand.hold(vehicle, hose, holderId)
    end
    if isGesture and vehicle.isClient and x ~= nil and not isHeard then
        RMS_Hitch.playGesture(vehicle, getHoseFamily(hose.type), target ~= nil, x, y, z)
    end
    RMS_HitchAim.refresh()
end

---Lays a hose of an attached implement on the server and tells the players
-- @param table vehicle implement
-- @param table hose hose of the game
-- @param table? target socket of the machine, nil off any socket
-- @param integer? holderId user id of the player who carries it, nil for none
-- @param boolean? isGesture true for a hose a player has just plugged or unplugged by hand
local function shareHose(vehicle, hose, target, holderId, isGesture)
    local targetIndex = target ~= nil and target.index or 0
    g_server:broadcastEvent(RMS_HitchHoseEvent.new(vehicle, hose.index, targetIndex, holderId or 0, isGesture == true), nil, nil, vehicle)
    RMS_Hitch.setHose(vehicle, hose.index, targetIndex, holderId or 0, isGesture == true)
end

---Stows the hoses of an attached implement players carry, on the server
-- @param table vehicle implement
-- @param integer? userId user id of the only player whose hoses are stowed, nil for every player
function RMS_Hitch.stowHeld(vehicle, userId)
    RMS_HitchLink.stowHeld(vehicle, userId)
    local dropped = {}
    for index, holderId in pairs(vehicle.spec_rmsHitch.holders) do
        if userId == nil or holderId == userId then
            table.insert(dropped, vehicle.spec_connectionHoses.hoseNodes[index])
        end
    end
    for _, hose in ipairs(dropped) do
        shareHose(vehicle, hose)
    end
    if #dropped > 0 then
        shareFamilies(vehicle)
    end
end

---Plugs the hoses of a family that are off their socket, each on the first one free as the game takes them, on the server
-- @param table vehicle implement
-- @param integer family family
-- @param integer? userId user id of the only player whose hoses are plugged, nil for every hose off its socket
-- @param boolean? isGesture true for hoses a player plugs by hand, the first one heard
-- @return boolean isShort true when a hose finds no socket free and goes back on the implement
local function plugFamily(vehicle, family, userId, isGesture)
    local spec = vehicle.spec_rmsHitch
    local isShort = false
    for _, hose in ipairs(spec.sockets ~= nil and RMS_Hitch.getHoses(vehicle, family) or {}) do
        if not RMS_Hitch.getIsHoseOn(vehicle, hose) and (userId == nil or spec.holders[hose.index] == userId) then
            local target = RMS_Hitch.getFreeSockets(vehicle, hose)[1]
            if target ~= nil or spec.holders[hose.index] ~= nil then
                shareHose(vehicle, hose, target, nil, isGesture and target ~= nil)
            end
            isGesture = isGesture and target == nil
            isShort = isShort or target == nil
        end
    end
    return isShort
end

---Plugs every coupling of an implement, each hose still off on the first socket free, on the server
-- @param table vehicle implement
local function plugAll(vehicle)
    RMS_Hitch.stowHeld(vehicle)
    for _, family in ipairs(HOSE_FAMILY_LIST) do
        plugFamily(vehicle, family)
    end
    local plugged = table.clone(vehicle.spec_rmsHitch.plugged)
    plugged[FAMILY.PTO], plugged[FAMILY.TOP_LINK] = true, true
    shareState(vehicle, plugged, nil, getEvenCouplers(true))
    shareFamilies(vehicle)
    RMS_HitchLink.joinAll(vehicle)
end

---Forgets the couplings of an implement that is not attached, on the server
-- @param table vehicle implement
local function resetAll(vehicle)
    shareState(vehicle, getEvenState(true), nil, getEvenCouplers(true), HOSES.RESET)
end

---Shows a pipe of a machine as the game draws it, the hoses of its ends left for their own gestures
-- @param table carrier machine
-- @param table pipe pipe of the game laid along that machine
-- @param table pair implement, hose and socket of each end
-- @return boolean isShown false when the game could not draw it
local function showPipe(carrier, pipe, pair)
    shownPipes[pipe] = true
    -- the game draws a pipe when the hose of one end meets the one that waits at the other
    pipe.delayedMounting = { sourceObject = pair[1].vehicle, sourceHose = pair[1].hose, targetObject = carrier, targetHose = pair[1].target }
    carrier:updateToolConnectionHose(pair[2].vehicle, pair[2].hose, carrier, pair[2].target, true)
    if not pipe.connected then
        shownPipes[pipe] = false
        -- the hose the hitch held back goes the way of the game
        pair[2].vehicle:connectHose(pair[2].hose, carrier, pair[2].target)
        return false
    end
    -- left as drawn, the game would hide it as soon as one hose comes off
    pipe.connected, pipe.delayedUnmounting = false, nil
    return true
end

---Hides a pipe of a machine, its hoses taken off, on the server for every player
-- @param table carrier machine
-- @param table pipe pipe of the game laid along that machine
local function hidePipe(carrier, pipe)
    local targets = carrier.spec_connectionHoses.targetNodes
    local ends = { targets[pipe.startTargetNodeIndex], targets[pipe.endTargetNodeIndex] }
    for _, target in ipairs(ends) do
        local holder = target.connectedObject
        for _, hose in ipairs(holder ~= nil and holder.spec_connectionHoses.updateableHoses or {}) do
            if hose.targetHose == target then
                if carrier.isServer then
                    shareHose(holder, hose)
                else
                    holder:disconnectHose(hose)
                end
                break
            end
        end
    end
    shownPipes[pipe] = nil
    pipe.connected = true
    carrier:updateToolConnectionHose(carrier, nil, carrier, ends[1], false)
    -- as in the game, the hose of the implement left alone waits for another one at the other end
    for _, target in ipairs(ends) do
        local vehicle, hose = getEndHose(carrier, target, {})
        if vehicle ~= nil then
            pipe.delayedMounting = { sourceObject = vehicle, sourceHose = hose, targetObject = carrier, targetHose = target }
            break
        end
    end
end

---Shows the pipes of a machine with an implement at each end and hides the others
-- @param table carrier machine
local function refreshPipes(carrier)
    local spec = carrier.spec_connectionHoses
    if spec == nil or carrier.getAttachedImplements == nil or RMS_Hitch.getIsHandledByOtherMod() then
        return
    end
    local found = getPipePairs(carrier)
    local isChanged = false
    for _, pipe in ipairs(spec.toolConnectorHoses) do
        local pair = found[pipe]
        if shownPipes[pipe] and pair == nil then
            hidePipe(carrier, pipe)
            isChanged = true
        elseif pair == nil then
            shownPipes[pipe] = nil
        -- a pipe the game drew for a hose handed on along an implement stays with the game
        elseif shownPipes[pipe] == nil and not pipe.connected and showPipe(carrier, pipe, pair) then
            isChanged = true
            for _, each in ipairs(pair) do
                layHoses(each.vehicle)
            end
        end
    end
    if not isChanged then
        return
    end
    refed[carrier], reaches = true, {}
    -- implements a savegame attached settle their families once all of them are there
    if not carrier.isServer or #loaded > 0 then
        return
    end
    local first = nil
    for _, attached in ipairs(carrier:getAttachedImplements()) do
        local vehicle = attached.object
        local hitch = vehicle ~= nil and vehicle.spec_rmsHitch or nil
        if hitch ~= nil and hitch.sockets ~= nil then
            first = first or vehicle
            -- a transfer hose in a hand whose socket is gone goes back on its implement
            local dropped = {}
            for index in pairs(hitch.holders) do
                local hose = vehicle.spec_connectionHoses.hoseNodes[index]
                if not getIsHoseFollowed(carrier, attached.jointDescIndex, hose) then
                    table.insert(dropped, hose)
                end
            end
            for _, hose in ipairs(dropped) do
                shareHose(vehicle, hose)
            end
            if RMS_Hitch.getIsAuto(vehicle) then
                plugFamily(vehicle, FAMILY.TRANSFER)
            end
        end
    end
    if first ~= nil then
        shareFamilies(first)
    end
end

---Plugs or unplugs a shaft, a top link or the coupler of its own of a family a player asks for, on the server
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true to plug it
-- @param boolean isCoupler true for the coupler of its own of the family
function RMS_Hitch.requestPlugged(vehicle, family, isPlugged, isCoupler)
    if RMS_Hitch.getGestureRefusal(vehicle, family) ~= nil or vehicle.spec_attachable.detachingInProgress then
        return
    end
    local spec = vehicle.spec_rmsHitch
    if isCoupler then
        local coupled = table.clone(spec.coupled)
        coupled[family] = isPlugged
        shareState(vehicle, spec.plugged, family, coupled)
        shareFamilies(vehicle)
        return
    end
    local plugged = table.clone(spec.plugged)
    -- a coupling the game plugged while every socket was taken is joined on the sockets freed since
    if isPlugged and plugged[family] and not RMS_Hitch.getIsHeld(vehicle, family) then
        plugged[family] = false
        shareState(vehicle, plugged)
        plugged = table.clone(plugged)
    end
    plugged[family] = isPlugged
    shareState(vehicle, plugged, family)
end

---Tells a player why the server refuses what he asks
-- @param table player player
-- @param string reason l10n key
function RMS_Hitch.tell(player, reason)
    if player == g_localPlayer then
        g_currentMission:showBlinkingWarning(g_i18n:getText(reason), RMS_Hitch.WARNING_DURATION)
    else
        player.connection:sendEvent(RMS_HitchHoseEvent.newRefusal(table.find(RMS_Hitch.REFUSALS, reason)))
    end
end

---Takes, stows, plugs or unplugs the hoses a player asks for, on the server
-- @param table vehicle implement
-- @param table player player who asks
-- @param integer action one of RMS_Hitch.ACTION
-- @param integer family family of the hoses
-- @param integer hoseIndex index of the only hose asked for, 0 for every hose of the family
-- @param integer targetIndex index of the socket a single hose is plugged into, 0 for the first one free
function RMS_Hitch.requestHose(vehicle, player, action, family, hoseIndex, targetIndex)
    local spec = vehicle.spec_rmsHitch
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil or vehicle.spec_attachable.detachingInProgress then
        return
    end
    local userId = player.userId
    local single = hoseIndex ~= 0 and vehicle.spec_connectionHoses.hoseNodes[hoseIndex] or nil
    local target = targetIndex ~= 0 and attacherVehicle.spec_connectionHoses.targetNodes[targetIndex] or nil
    local refusal = RMS_Hitch.getGestureRefusal(vehicle, family, action, single, target)
    if refusal ~= nil then
        RMS_Hitch.tell(player, refusal)
        return
    end
    -- one hose in the hand at a time, whatever two requests that cross ask for
    if single ~= nil and (action == ACTION.TAKE or action == ACTION.UNPLUG) and #RMS_HitchHand.getHeld(userId) > 0 then
        return
    end
    local hoses = single ~= nil and { single } or RMS_Hitch.getHoses(vehicle, family)
    if action == ACTION.PLUG and single == nil then
        if plugFamily(vehicle, family, userId, true) then
            RMS_Hitch.tell(player, "rms_hitch_no_socket")
        end
    else
        local isGesture = true
        for _, hose in ipairs(hoses) do
            local isOn, holderId = RMS_Hitch.getIsHoseOn(vehicle, hose), spec.holders[hose.index]
            if action == ACTION.TAKE and not isOn and holderId == nil and #RMS_Hitch.getFreeSockets(vehicle, hose) > 0 then
                shareHose(vehicle, hose, nil, userId)
            elseif action == ACTION.STOW and holderId == userId then
                shareHose(vehicle, hose)
            elseif action == ACTION.PLUG and holderId == userId then
                shareHose(vehicle, hose, target, nil, true)
            elseif action == ACTION.UNPLUG and isOn then
                shareHose(vehicle, hose, nil, userId, isGesture)
                isGesture = false
            end
        end
    end
    shareFamilies(vehicle)
end

---Tells whether an attached implement hangs above the ground, by its hitch or by the one of a machine that carries it
-- @param table vehicle implement
-- @return boolean isLifted true once a hitch the driver may lower, up to the head of the hitch, has not come down
local function getIsLifted(vehicle)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    while implement ~= nil do
        local joint = attacherVehicle:getAttacherJointByJointDescIndex(implement.jointDescIndex)
        local control = vehicle.spec_attacherJointControl
        if control ~= nil and control.jointDesc == joint then
            -- the game takes such a hitch for arrived within a hundredth of where it is sent
            local height = control.heightController
            if height ~= nil and math.abs(height.moveAlpha - joint.lowerAlpha) > 0.01 + 1 / AttacherJointControl.ALPHA_MAX_VALUE then
                return true
            end
        elseif joint.allowsLowering and vehicle:getInputAttacherJointByJointDescIndex(implement.inputJointDescIndex).allowsLowering
            and vehicle:getAllowsLowering() and joint.moveAlpha ~= nil and math.abs(joint.moveAlpha - joint.lowerAlpha) > LOWERED_GAP then
            return true
        end
        vehicle = attacherVehicle
        attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    end
    return false
end

---Tells whether an implement, or one it carries, has its top link off
-- @param table vehicle implement
-- @return boolean isOff true when one has
local function getHasTopLinkOff(vehicle)
    if not RMS_Hitch.getIsPlugged(vehicle, FAMILY.TOP_LINK) then
        return true
    end
    for _, attached in ipairs(vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or {}) do
        if attached.object ~= nil and getHasTopLinkOff(attached.object) then
            return true
        end
    end
    return false
end

---Tells whether an attached implement has an air line of a colour on its socket
-- @param table vehicle implement
-- @param string hoseType type of the line, in small letters
-- @return boolean? isOn true when plugged, nil without such a line
local function getIsAirLineOn(vehicle, hoseType)
    for _, hose in ipairs(RMS_Hitch.getHoses(vehicle, FAMILY.AIR)) do
        if string.lower(hose.type) == hoseType then
            return RMS_Hitch.getIsHoseOn(vehicle, hose)
        end
    end
    return nil
end

---Returns why a player may not make a gesture on a coupling
-- @param table vehicle implement
-- @param integer family family
-- @param integer? action one of RMS_Hitch.ACTION for hoses, nil for a shaft, a top link or the coupler of its own of the family
-- @param table? hose only hose of the gesture, nil for every hose of the family
-- @param table? target socket a single hose is plugged into
-- @return string? reason l10n key, nil when allowed
function RMS_Hitch.getGestureRefusal(vehicle, family, action, hose, target)
    local rootVehicle = vehicle.rootVehicle
    if family == FAMILY.PTO and rootVehicle.getIsMotorStarted ~= nil and rootVehicle:getIsMotorStarted() then
        return "rms_hitch_stop_engine"
    elseif family == FAMILY.TOP_LINK then
        return RMS_Hitch.getIsPlugged(vehicle, family) and getIsLifted(vehicle) and "rms_hitch_lower_first" or nil
    elseif action == nil then
        local wanted, joined, hasRoom = countCouplings(vehicle, family)
        local isHeld = RMS_Hitch.getIsPlugged(vehicle, family) and (joined > 0 or wanted == 0)
        return not isHeld and not hasRoom and "rms_hitch_no_socket" or nil
    elseif action == ACTION.TAKE then
        for _, each in ipairs(hose ~= nil and { hose } or RMS_Hitch.getHoses(vehicle, family)) do
            if not RMS_Hitch.getIsHoseOn(vehicle, each) and #RMS_Hitch.getFreeSockets(vehicle, each) > 0 then
                return nil
            end
        end
        return "rms_hitch_no_socket"
    elseif hose == nil then
        return nil
    end
    local hoseType = string.lower(hose.type)
    if action == ACTION.PLUG then
        if table.find(RMS_Hitch.getFreeSockets(vehicle, hose), target) == nil then
            return "rms_hitch_no_socket"
        elseif hoseType == "airdoublered" and getIsAirLineOn(vehicle, "airdoubleyellow") == false then
            return "rms_hitch_yellow_first"
        end
    elseif action == ACTION.UNPLUG and hoseType == "airdoubleyellow" and getIsAirLineOn(vehicle, "airdoublered") then
        return "rms_hitch_red_first"
    end
    return nil
end

---Tells whether a hitch is made and undone on foot
-- @param table attacherVehicle machine holding the attacher joint
-- @param integer jointDescIndex attacher joint of that machine
-- @param table vehicle implement
-- @return boolean isOnFoot true for a three-point implement or a front loader
function RMS_Hitch.getIsHitchedOnFoot(attacherVehicle, jointDescIndex, vehicle)
    if not RMS_Hitch.getIsOnFoot() or RMS_Hitch.getIsLeftToGame(vehicle) then
        return false
    end
    local jointType = attacherVehicle:getAttacherJointByJointDescIndex(jointDescIndex).jointType
    return jointType == AttacherJoints.JOINTTYPE_IMPLEMENT or jointType == AttacherJoints.JOINTTYPE_ATTACHABLEFRONTLOADER
end

---Returns the couplings that still hold an attached implement on its machine
-- @param table vehicle implement
-- @return table couplings implement and family of each coupling that holds it, and the link of a hose to another machine
function RMS_Hitch.getPluggedCouplings(vehicle)
    local couplings = {}
    local needs = not RMS_Hitch.getIsLeftToGame(vehicle) and RMS_Hitch.getIsManual() and RMS_Hitch.getAttachedNeeds(vehicle) or nil
    for family = 1, NUM_FAMILIES do
        if needs ~= nil and needs[family] and RMS_Hitch.getIsHeld(vehicle, family) then
            table.insert(couplings, { vehicle = vehicle, family = family })
        end
    end
    for _, link in ipairs(needs ~= nil and RMS_HitchLink.getPluggedLinks(vehicle) or {}) do
        table.insert(couplings, { vehicle = link.vehicle, family = link.family, link = link })
    end
    return couplings
end

---Returns the warning of a detach its couplings refuse
-- @param table couplings couplings still plugged
-- @return string? warning text naming what is still plugged, nil when nothing is
function RMS_Hitch.getDetachWarning(couplings)
    local names = {}
    for _, coupling in ipairs(couplings) do
        table.addElement(names, g_i18n:getText("rms_hitch_" .. RMS_Hitch.FAMILY_NAMES[coupling.family]))
    end
    if #names == 0 then
        return nil
    end
    return string.format(g_i18n:getText("rms_hitch_unplug_first"), table.concat(names, ", "))
end

---Shows a warning of the hitch to the local player
-- @param string text text
local function warn(text)
    g_currentMission:showBlinkingWarning(text, RMS_Hitch.WARNING_DURATION)
end

---Tells the local player at the wheel of a machine why its hitch refuses a key
-- @param table vehicle vehicle of the hitch
-- @param string reason l10n key
function RMS_Hitch.warnAtWheel(vehicle, reason)
    if g_localPlayer ~= nil and g_localPlayer:getCurrentVehicle() == vehicle.rootVehicle then
        warn(g_i18n:getText(reason))
    end
end

---Tells whether an implement the game lifts by a step of its folding is folded beyond it
-- @param table vehicle implement
-- @return boolean isLifted true for one whose hitch is left to the game
local function getIsLiftedByFolding(vehicle)
    local foldable = vehicle.spec_foldable
    return foldable ~= nil and foldable.foldMiddleAnimTime ~= nil and not vehicle:getIsUnfolded()
end

---Tells whether an implement stays on the ground once attached
-- @param table vehicle implement
-- @param integer inputJointDescIndex input attacher joint it is attached by
-- @return boolean staysLowered true when it does
local function getStaysLowered(vehicle, inputJointDescIndex)
    local isAllowed = vehicle:getAllowsLowering()
    if not isAllowed or not vehicle:getInputAttacherJointByJointDescIndex(inputJointDescIndex).allowsLowering
        or vehicle.getDynamicMountObject ~= nil and vehicle:getDynamicMountObject() ~= nil then
        return false
    end
    for _, carrier in pairs(g_currentMission.vehicleSystem.vehicles) do
        local spec = carrier.spec_dynamicMountAttacher
        if spec ~= nil and spec.pendingDynamicMountObjects[vehicle] ~= nil then
            return false
        end
    end
    return true
end

---
function RMS_Hitch.attachImplementFromInfo(vehicle, superFunc, info)
    local attachable = info.attachable
    if attachable == nil or not RMS_Hitch.getIsManual() or RMS_Hitch.getIsLeftToGame(attachable) then
        return superFunc(vehicle, info)
    end
    -- the game refuses a joint already taken and an implement attached elsewhere: its couplings there stay as they are
    local joint = info.attacherVehicle:getAttacherJointByJointDescIndex(info.attacherVehicleJointDescIndex)
    if joint.jointIndex ~= 0 or attachable:getActiveInputAttacherJointDescIndex() ~= nil and not attachable:getAllowMultipleAttachments() then
        return superFunc(vehicle, info)
    end

    local needs = RMS_Hitch.getNeeds(attachable, info.attachableJointDescIndex, info.attacherVehicle, info.attacherVehicleJointDescIndex)
    local unplugged, uncoupled = {}, getEvenCouplers(true)
    for family = 1, NUM_FAMILIES do
        unplugged[family] = not needs[family]
    end
    local hoses, spec = attachable.spec_connectionHoses, attachable.spec_rmsHitch
    if hoses ~= nil and hoses.connectionHosesActive then
        forEachCustomCoupling(attachable, info.attachableJointDescIndex, info.attacherVehicle, info.attacherVehicleJointDescIndex,
            function(family, _, _, isOffered)
                uncoupled[family] = uncoupled[family] and not isOffered
            end)
    end
    spec.laysOnSwitch = hoses ~= nil and not hoses.connectionHosesActive or nil
    shareState(attachable, unplugged, nil, uncoupled, HOSES.STOW)
    -- the game lifts an implement it attaches unless the attacher joint is lowered by default; some take the state of their folding instead
    local input = attachable:getInputAttacherJointByJointDescIndex(info.attachableJointDescIndex)
    local isDefaultLowered, usesFolding = joint.isDefaultLowered, input.useFoldingLoweredState
    local isKept = joint.allowsLowering and getStaysLowered(attachable, info.attachableJointDescIndex)
    joint.isDefaultLowered = isDefaultLowered or isKept
    input.useFoldingLoweredState = usesFolding and (not isKept or getIsLiftedByFolding(attachable))
    local isAttached = superFunc(vehicle, info)
    joint.isDefaultLowered, input.useFoldingLoweredState = isDefaultLowered, usesFolding
    -- read on the implement: another mod may drop what the game returns
    if attachable:getAttacherVehicle() ~= info.attacherVehicle then
        resetAll(attachable)
    end
    return isAttached
end

---
function RMS_Hitch.actionEventAttach(vehicle, superFunc, ...)
    local info = vehicle.spec_attacherJoints.attachableInfo
    if info.attachable ~= nil then
        if RMS_Hitch.getIsHitchedOnFoot(info.attacherVehicle, info.attacherVehicleJointDescIndex, info.attachable) then
            warn(g_i18n:getText("rms_hitch_attach_on_foot"))
            return
        end
    elseif RMS_Hitch.warnCabDetach(vehicle) then
        return
    end
    return superFunc(vehicle, ...)
end

---
function RMS_Hitch.actionEventDetach(vehicle, superFunc, ...)
    if RMS_Hitch.warnCabDetach(vehicle) then
        return
    end
    return superFunc(vehicle, ...)
end

---Warns the driver whose detach the hitch refuses: couplings still plugged, or a hitch undone on foot
-- @param table vehicle machine driven
-- @return boolean isRefused true when the detach is refused
function RMS_Hitch.warnCabDetach(vehicle)
    local object = vehicle:getSelectedVehicle()
    local attacherVehicle, implement = nil, nil
    if object ~= nil and object ~= vehicle then
        attacherVehicle, implement = RMS_Hitch.getHitch(object)
    end
    if implement == nil or not object:isDetachAllowed() then
        return false
    end
    local couplings = RMS_Hitch.getPluggedCouplings(object)
    local warning = RMS_Hitch.getDetachWarning(couplings)
    if warning == nil and RMS_Hitch.getIsHitchedOnFoot(attacherVehicle, implement.jointDescIndex, object) then
        warning = g_i18n:getText("rms_hitch_detach_on_foot")
    end
    if warning ~= nil then
        warn(warning)
        RMS_HitchAim.blink(couplings)
    end
    return warning ~= nil
end

---Returns the place of a hose an implement hands on for the one behind it, among the nodes it hands hoses on by
-- @param table vehicle implement
-- @param table hose hose of the game laid along the implement
-- @return integer? index index of its node, nil for another hose
local function getRelayIndex(vehicle, hose)
    for index, skipNode in ipairs(vehicle.spec_connectionHoses.hoseSkipNodes) do
        if skipNode.node == hose.node then
            return index
        end
    end
    return nil
end

---Lays a hose an implement hands on for the one behind it where the server has it, for a player
-- @param table vehicle implement
-- @param integer relayIndex index of the node it hands the hose on by
-- @param integer targetIndex index of the socket among those of the machine, 0 off any socket
function RMS_Hitch.setRelay(vehicle, relayIndex, targetIndex)
    local wanted = targetIndex ~= 0 and targetIndex or nil
    vehicle.spec_rmsHitch.relays[relayIndex] = wanted
    local skipNode = vehicle.spec_connectionHoses.hoseSkipNodes[relayIndex]
    local hose = skipNode ~= nil and skipNode.parentHose or nil
    local current = hose ~= nil and hose.targetHose ~= nil and hose.targetHose.index or nil
    -- the game lays it again from the hose of the implement behind, on the socket now kept for it
    if hose ~= nil and current ~= wanted and hose.childVehicle ~= nil and hose.childHose ~= nil then
        hose.childVehicle:disconnectHose(hose.childHose)
        vehicle:retryHoseSkipNodeConnections()
    end
end

---
function RMS_Hitch.connectHose(vehicle, superFunc, sourceHose, targetObject, targetHose, updateToolConnections)
    local spec = vehicle.spec_rmsHitch
    local family = targetObject ~= vehicle and getHoseFamily(sourceHose.type) or nil
    local isTransfer = family == FAMILY.TRANSFER
    local pipe = isTransfer and targetObject.spec_connectionHoses.targetNodeToToolConnection[targetHose.index] or nil
    if pipe ~= nil and shownPipes[pipe] then
        -- each end of a shown pipe takes the hose a player plugged there, whatever the other end has
        if spec == nil or spec.sockets == nil or sourceHose.index == nil or spec.sockets[sourceHose.index] ~= targetHose.index then
            return false
        end
        updateToolConnections = false
    elseif pipe ~= nil then
        -- the hitch shows the pipe once both implements are attached, then lays their hoses
        if shownPipes[pipe] == nil and not pipe.connected and not RMS_Hitch.getIsHandledByOtherMod()
            and getPipePairs(targetObject)[pipe] ~= nil then
            return false
        end
        -- an implement alone at its end stays with the game
        family = nil
    elseif isTransfer and sourceHose.index == nil then
        -- a transfer hose handed on along an implement stays with the game
        family = nil
    end
    local relayIndex = nil
    if family ~= nil and spec ~= nil then
        if sourceHose.index == nil then
            -- a hose this vehicle hands on for the implement behind it
            if not spec.plugged[family] then
                return false
            end
            relayIndex = not RMS_Hitch.getIsHandledByOtherMod() and getRelayIndex(vehicle, sourceHose) or nil
            -- the game of a player takes the first socket free: the server tells whether it is on one, and which
            if relayIndex ~= nil and not vehicle.isServer then
                local kept = targetObject.spec_connectionHoses.targetNodes[spec.relays[relayIndex]]
                if kept ~= nil and kept ~= targetHose and kept.connectedObject ~= nil then
                    freeSocket(kept)
                end
                if kept == nil or kept ~= targetHose and kept.connectedObject ~= nil then
                    return false
                end
                targetHose = kept
            end
        elseif spec.sockets ~= nil and spec.sockets[sourceHose.index] ~= targetHose.index then
            return false
        end
    end
    local isConnected = superFunc(vehicle, sourceHose, targetObject, targetHose, updateToolConnections)
    if isConnected and relayIndex ~= nil and vehicle.isServer then
        spec.relays[relayIndex] = targetHose.index
        g_server:broadcastEvent(RMS_HitchHoseEvent.newRelay(vehicle, relayIndex, targetHose.index), nil, nil, vehicle)
    end
    local sample = isConnected and vehicle.isClient and vehicle.spec_connectionHoses.samples.connect[sourceHose.type] or nil
    isHeard = isHeard or sample ~= nil and g_soundManager:getIsSamplePlaying(sample)
    if isConnected and isTransfer and not RMS_Hitch.getIsHandledByOtherMod() then
        refed[vehicle], reaches = true, {}
    end
    return isConnected
end

---
function RMS_Hitch.disconnectHose(vehicle, superFunc, hose)
    local spec = vehicle.spec_rmsHitch
    local isRelay = vehicle.isServer and spec ~= nil and hose.isClonedSkipNodeHose and hose.targetHose ~= nil
    local isTransferOff = hose.targetHose ~= nil and getHoseFamily(hose.type) == FAMILY.TRANSFER and not RMS_Hitch.getIsHandledByOtherMod()
    superFunc(vehicle, hose)
    if isTransferOff then
        refed[vehicle], reaches = true, {}
    end
    local relayIndex = isRelay and getRelayIndex(vehicle, hose) or nil
    -- the players take a hose handed on off its socket once the server has
    if relayIndex ~= nil and spec.relays[relayIndex] ~= nil then
        spec.relays[relayIndex] = nil
        g_server:broadcastEvent(RMS_HitchHoseEvent.newRelay(vehicle, relayIndex, 0), nil, nil, vehicle)
    end
end

---
function RMS_Hitch.setConnectionHosesActive(vehicle, superFunc, isActive)
    superFunc(vehicle, isActive)
    reaches = {}
    local spec = vehicle.spec_rmsHitch
    local attacherVehicle = RMS_Hitch.getHitch(vehicle)
    if spec == nil or attacherVehicle == nil then
        return
    end
    refreshPipes(attacherVehicle)
    if spec.sockets == nil then
        return
    end
    if isActive then
        layHoses(vehicle)
    end
    if not vehicle.isServer then
        return
    elseif not isActive then
        RMS_Hitch.stowHeld(vehicle)
    elseif spec.laysOnSwitch or RMS_Hitch.getIsAuto(vehicle) then
        -- hoses the game kept off at the hitch are plugged as the game does when it switches them on
        spec.laysOnSwitch = nil
        for _, family in ipairs(HOSE_FAMILY_LIST) do
            plugFamily(vehicle, family)
        end
    end
    shareFamilies(vehicle)
end

---
function RMS_Hitch.connectHoseToSkipNode(vehicle, superFunc, sourceHose, targetObject, skipNode, childHose, childVehicle)
    local family = getHoseFamily(sourceHose.type)
    -- the game lays the hose on along the machines ahead, all of them plugged or none
    if family ~= nil and family ~= FAMILY.TRANSFER
        and not (RMS_Hitch.getIsPlugged(vehicle, family) and RMS_Hitch.getIsLive(targetObject, family)) then
        return false
    end
    return superFunc(vehicle, sourceHose, targetObject, skipNode, childHose, childVehicle)
end

---
function RMS_Hitch.connectCustomHoseNode(vehicle, superFunc, customHose, customTarget, targetObject)
    local spec = vehicle.spec_rmsHitch
    if RMS_Hitch.getHitch(vehicle) ~= targetObject and RMS_Hitch.getHitch(targetObject) ~= vehicle then
        if not RMS_HitchLink.follow(customHose, customTarget) then
            return
        end
    elseif spec ~= nil and not spec.coupled[RMS_Hitch.getCustomFamily(customHose.type)] then
        return
    end
    return superFunc(vehicle, customHose, customTarget, targetObject)
end

---
function RMS_Hitch.attachPowerTakeOff(vehicle, superFunc, attachableObject, inputJointDescIndex, jointDescIndex)
    if not RMS_Hitch.getIsPlugged(attachableObject, FAMILY.PTO) then
        return true
    end
    return superFunc(vehicle, attachableObject, inputJointDescIndex, jointDescIndex)
end

---
function RMS_Hitch.getTurnedOnNotAllowedWarning(vehicle, superFunc)
    local refusal = RMS_Hitch.getTurnOnRefusal(vehicle)
    if refusal ~= nil then
        return g_i18n:getText(refusal)
    end
    return superFunc(vehicle)
end

---
function RMS_Hitch.actionEventTurnOn(vehicle, superFunc, ...)
    superFunc(vehicle, ...)
    -- a machine holds the key of an implement it carries
    for _, each in ipairs(vehicle.rootVehicle.childVehicles) do
        if each ~= vehicle and each.getAttacherVehicle ~= nil and getIsKeptEmpty(each, true) then
            local carrier = each:getAttacherVehicle()
            while carrier ~= nil and carrier ~= vehicle do
                carrier = carrier.getAttacherVehicle ~= nil and carrier:getAttacherVehicle() or nil
            end
            if carrier == vehicle then
                warn(g_i18n:getText(TRANSFER_REFUSAL))
                return
            end
        end
    end
end

---
function RMS_Hitch.getAreFilledActionsAllowed(vehicle, nativeFunc, superFunc)
    if not getIsKeptEmpty(vehicle) then
        return nativeFunc(vehicle, superFunc)
    elseif vehicle.rootVehicle:getActionControllerDirection() == 1 then
        return false, g_i18n:getText(TRANSFER_REFUSAL)
    end
    -- the game asks for a filled tank to stop and lift too
    return superFunc(vehicle)
end

---
function RMS_Hitch.getDrawSeedFillText(vehicle, nativeFunc, superFunc)
    if getIsSeedKept(vehicle) then
        return superFunc(vehicle)
    end
    return nativeFunc(vehicle, superFunc)
end

---
function RMS_Hitch.getDrawSprayFillText(vehicle, nativeFunc, superFunc)
    if getIsSprayKept(vehicle) then
        return superFunc(vehicle)
    end
    return nativeFunc(vehicle, superFunc)
end

---
function RMS_Hitch.getCanToggleSprayer(vehicle, nativeFunc, superFunc)
    -- the game hides the key of an empty boom
    if getIsKeptEmpty(vehicle) then
        return superFunc(vehicle)
    end
    return nativeFunc(vehicle, superFunc)
end

---
function RMS_Hitch.addFillTypeSources(sources, superFunc, currentVehicle, excludeVehicle, fillTypes)
    -- the game reads the tanks again each time a hitch changes
    if currentVehicle == excludeVehicle.rootVehicle then
        reaches = {}
    end
    superFunc(sources, currentVehicle, excludeVehicle, fillTypes)
    -- a tank transfer lines link to the implement feeds it once every hose on the way is on
    if currentVehicle ~= excludeVehicle and getIsTransferCut(currentVehicle, excludeVehicle) then
        for _, tanks in pairs(sources) do
            for index = #tanks, 1, -1 do
                if tanks[index].vehicle == currentVehicle then
                    table.remove(tanks, index)
                end
            end
        end
    end
end

---Tells whether the hydraulics of a vehicle are unplugged
-- @param table vehicle vehicle
-- @return boolean isDry true without its hydraulics
function RMS_Hitch.getIsDry(vehicle)
    return not RMS_Hitch.getIsLive(vehicle, FAMILY.HYDRAULIC) or RMS_HitchLink.getIsDry(vehicle)
end

---Returns the callbacks of the powered keys the hydraulics of an implement do not move
-- @return table exemptions true by callback
local function getPoweredExemptions()
    if poweredExemptions == nil then
        poweredExemptions = {
            [TurnOnVehicle.actionEventTurnOn] = true,
            [TurnOnVehicle.actionEventTurnOnAll] = true,
            [AttacherJoints.actionEventLowerAllImplements] = true,
            [AttacherJointControl.actionEventAttacherJointControl] = true,
            [AttacherJointControl.actionEventAttacherJointControlSetPoint] = true,
            [BaleCounter.actionEventResetCounter] = true,
            [SowingMachine.actionEventToggleSeedTypeBack] = true,
            [Baler.actionEventToggleSize] = true,
            [Baler.actionEventToggleAutomaticDrop] = true,
            [PalletFiller.actionEventBuyPallets] = true
        }
    end
    return poweredExemptions
end

---
function RMS_Hitch.addPoweredActionEvent(vehicle, superFunc, actionEventsTable, inputAction, target, callback, triggerUp, triggerDown, triggerAlways, ...)
    -- the linkage of the tractor lifts what does not lower by its own hydraulics
    local isLifted = callback == AttacherJoints.actionEventLowerImplement and vehicle.spec_attachable ~= nil
        and vehicle.spec_attachable.lowerAnimation == nil
    if vehicle.spec_rmsHitch == nil or isLifted or getPoweredExemptions()[callback] then
        return superFunc(vehicle, actionEventsTable, inputAction, target, callback, triggerUp, triggerDown, triggerAlways, ...)
    end
    local function run(eventTarget, actionName, inputValue, ...)
        if not RMS_Hitch.getIsDry(vehicle) then
            return callback(eventTarget, actionName, inputValue, ...)
        elseif not triggerAlways then
            warn(g_i18n:getText("rms_hitch_missing_hydraulic"))
        elseif inputValue ~= 0 then
            warn(g_i18n:getText("rms_hitch_missing_hydraulic"))
            return callback(eventTarget, actionName, 0, ...)
        else
            return callback(eventTarget, actionName, inputValue, ...)
        end
    end
    return superFunc(vehicle, actionEventsTable, inputAction, target, run, triggerUp, triggerDown, triggerAlways, ...)
end

---Tells whether the player may not fold an implement: a folding its hydraulics move, unplugged
-- @param table vehicle implement
-- @return boolean isRefused true when refused
local function getIsFoldRefused(vehicle)
    return vehicle.spec_foldable.requiresPower and RMS_Hitch.getIsDry(vehicle)
end

---
function RMS_Hitch.getIsFoldAllowed(vehicle, superFunc, direction, onAiTurnOn)
    if getIsFoldRefused(vehicle) then
        return false, g_i18n:getText("rms_hitch_missing_hydraulic")
    elseif not RMS_Hitch.getIsPlugged(vehicle, FAMILY.TOP_LINK) then
        return false, g_i18n:getText("rms_hitch_missing_topLink")
    end
    return superFunc(vehicle, direction, onAiTurnOn)
end

---
function RMS_Hitch.setFoldState(vehicle, superFunc, direction, moveToMiddle, noEventSend)
    if not noEventSend and direction ~= 0 and not RMS_Hitch.getIsPlugged(vehicle, FAMILY.TOP_LINK) then
        RMS_Hitch.warnAtWheel(vehicle, "rms_hitch_missing_topLink")
        return
    end
    return superFunc(vehicle, direction, moveToMiddle, noEventSend)
end

---
function RMS_Hitch.runFoldEvent(event, superFunc, connection)
    local vehicle = event.object
    if not connection:getIsServer() and vehicle ~= nil and vehicle:getIsSynchronized() and (not RMS_Hitch.getIsPlugged(vehicle, FAMILY.TOP_LINK)
        or event.direction ~= 0 and vehicle.spec_foldable.requiresPower and RMS_HitchLink.getIsDry(vehicle)) then
        local spec = vehicle.spec_foldable
        connection:sendEvent(FoldableSetFoldDirectionEvent.new(vehicle, spec.foldMoveDirection, spec.moveToMiddle))
        return
    end
    return superFunc(event, connection)
end

---
function RMS_Hitch.setFoldMiddleState(vehicle, superFunc, doLowering)
    if not getIsFoldRefused(vehicle) then
        return superFunc(vehicle, doLowering)
    end
end

---
function RMS_Hitch.actionEventUnload(vehicle, superFunc, actionName, ...)
    if actionName ~= nil and RMS_Hitch.getIsDry(vehicle) then
        warn(g_i18n:getText("rms_hitch_missing_hydraulic"))
        return
    end
    return superFunc(vehicle, actionName, ...)
end

---
function RMS_Hitch.onPickupSetLoweredAll(vehicle, superFunc, doLowering, jointDescIndex)
    if not RMS_Hitch.getIsDry(vehicle) then
        return superFunc(vehicle, doLowering, jointDescIndex)
    end
end

---
function RMS_Hitch.getAreControlledActionsAllowed(vehicle, nativeFunc, superFunc)
    local refusal = RMS_Hitch.getTurnOnRefusal(vehicle)
    -- the sequence that stops and lifts needs no product
    if refusal == TRANSFER_REFUSAL and vehicle.rootVehicle:getActionControllerDirection() ~= 1 then
        refusal = nil
    end
    refusal = refusal or RMS_Hitch.getIsDry(vehicle) and "rms_hitch_missing_hydraulic"
        or getHasTopLinkOff(vehicle) and "rms_hitch_missing_topLink" or nil
    if refusal ~= nil then
        return false, g_i18n:getText(refusal)
    end
    return nativeFunc(vehicle, superFunc)
end

---
function RMS_Hitch.runStartDetachEvent(event, superFunc, connection)
    -- a player asked for it while another one plugged a coupling
    if not connection:getIsServer() and event.vehicle ~= nil and #RMS_Hitch.getPluggedCouplings(event.vehicle) > 0 then
        return
    end
    return superFunc(event, connection)
end

---
function RMS_Hitch.updateTrailerAutomaticRedischarge(vehicle, superFunc)
    if not RMS_Hitch.getIsDry(vehicle) then
        return superFunc(vehicle)
    end
end

---Returns why an attacher joint may not make the move a player asks of it
-- @param table vehicle machine holding the attacher joint
-- @param integer jointDescIndex attacher joint of that machine
-- @param boolean moveDown true to lower it
-- @return string? reason l10n key, nil when allowed
function RMS_Hitch.getJointMoveRefusal(vehicle, jointDescIndex, moveDown)
    local implement = vehicle:getImplementByJointDescIndex(jointDescIndex)
    local object = implement ~= nil and implement.object or nil
    if object == nil then
        return nil
    elseif not moveDown and getHasTopLinkOff(object) then
        return "rms_hitch_missing_topLink"
    elseif object.spec_attachable.lowerAnimation ~= nil and RMS_Hitch.getIsDry(object) then
        return "rms_hitch_missing_hydraulic"
    end
    return nil
end

---Refuses the move of an attacher joint a player asks for, or that follows the implement ahead, telling the driver why
-- @param table vehicle machine holding the attacher joint
-- @param integer jointDescIndex attacher joint of that machine
-- @param boolean moveDown true to lower it
-- @param boolean? noEventSend true for a move the game or the network makes
-- @return boolean isRefused true when refused
function RMS_Hitch.refuseJointMove(vehicle, jointDescIndex, moveDown, noEventSend)
    if noEventSend and not isFollowing then
        return false
    end
    local reason = RMS_Hitch.getJointMoveRefusal(vehicle, jointDescIndex, moveDown)
    if reason ~= nil then
        RMS_Hitch.warnAtWheel(vehicle, reason)
    end
    return reason ~= nil
end

---
function RMS_Hitch.setLowered(vehicle, superFunc, lowered)
    local wasFollowing = isFollowing
    isFollowing = true
    superFunc(vehicle, lowered)
    isFollowing = wasFollowing
    if lowered and getIsKeptEmpty(vehicle, true) then
        RMS_Hitch.warnAtWheel(vehicle, TRANSFER_REFUSAL)
    end
end

---
function RMS_Hitch.runLowerImplementEvent(event, superFunc, connection)
    local vehicle = event.vehicle
    if not connection:getIsServer() and vehicle ~= nil and vehicle:getIsSynchronized()
        and RMS_Hitch.getJointMoveRefusal(vehicle, event.jointIndex, event.moveDown) ~= nil then
        connection:sendEvent(VehicleLowerImplementEvent.new(vehicle, event.jointIndex, vehicle:getJointMoveDown(event.jointIndex)))
        return
    end
    return superFunc(event, connection)
end

---Sends the hitch of an implement where another machine asks, or stops it on its way
-- @param table vehicle implement
-- @param integer move one of RMS_Hitch.HEIGHT
-- @return boolean isSet false once detached, or for a lift a missing top link refuses
function RMS_Hitch.setHeightTarget(vehicle, move)
    local spec = vehicle.spec_attacherJointControl
    local joint = spec.jointDesc
    if joint == nil or move == HEIGHT.UP and getHasTopLinkOff(vehicle) then
        return false
    end
    if move == HEIGHT.NONE then
        spec.heightTargetAlpha = -1
    else
        -- each machine works the ends of the travel out for itself
        spec.heightTargetAlpha = move == HEIGHT.UP and joint.upperAlpha or joint.lowerAlpha
        spec.nextHeightDampingUpdateTime = g_time + joint.moveTime
    end
    return true
end

---
function RMS_Hitch.controlAttacherJointHeight(vehicle, superFunc, moveAlpha)
    local spec = vehicle.spec_attacherJointControl
    local joint = spec.jointDesc
    -- without its top link, or the one of an implement it carries, the hitch goes down, whoever asks, never up
    if moveAlpha ~= nil and joint ~= nil and not isRestoring and getHasTopLinkOff(vehicle) then
        local asked = math.clamp(moveAlpha, math.min(joint.upperAlpha, joint.lowerAlpha), math.max(joint.upperAlpha, joint.lowerAlpha))
        if math.abs(asked - joint.upperAlpha) < math.abs(joint.moveAlpha - joint.upperAlpha) then
            moveAlpha = joint.moveAlpha
            -- the game would ask for the same lift again on every frame
            spec.heightTargetAlpha = -1
            spec.heightController.moveAlphaLastManual = moveAlpha
        end
    end
    return superFunc(vehicle, moveAlpha)
end

---
function RMS_Hitch.getIsAttacherJointControlDampingAllowed(vehicle, superFunc)
    return not getHasTopLinkOff(vehicle) and superFunc(vehicle)
end

---
function RMS_Hitch.actionEventAttacherJointControl(vehicle, superFunc, actionName, inputValue, ...)
    local spec = vehicle.spec_attacherJointControl
    local control, joint = spec.nameToControl[actionName], spec.jointDesc
    if inputValue ~= 0 and joint ~= nil and control == spec.heightController and getHasTopLinkOff(vehicle)
        and (control.invertAxis and -inputValue or inputValue) * control.mouseSpeedFactor * (joint.upperAlpha - control.moveAlpha) > 0 then
        warn(g_i18n:getText("rms_hitch_missing_topLink"))
        return
    end
    local wasSent = spec.heightTargetAlpha ~= -1
    superFunc(vehicle, actionName, inputValue, ...)
    -- the game stops the hitch on its way on the machine of the player who takes the axis
    if wasSent and spec.heightTargetAlpha == -1 and RMS_Hitch.getIsManual() then
        RMS_HitchHeightEvent.send(vehicle, HEIGHT.NONE)
    end
end

---
function RMS_Hitch.actionEventAttacherJointControlSetPoint(vehicle, superFunc, ...)
    local spec = vehicle.spec_attacherJointControl
    if spec.jointDesc == nil then
        return superFunc(vehicle, ...)
    end
    -- the key sends the hitch up unless it stands there or goes there
    if getHasTopLinkOff(vehicle) and not vehicle:getControlAttacherJointDirection() then
        warn(g_i18n:getText("rms_hitch_missing_topLink"))
        return
    end
    superFunc(vehicle, ...)
    -- the game keeps the height the key asks for on the machine of the player who presses it
    if RMS_Hitch.getIsManual() then
        RMS_HitchHeightEvent.send(vehicle, spec.heightTargetAlpha == spec.jointDesc.upperAlpha and HEIGHT.UP or HEIGHT.DOWN)
    end
end

---
function RMS_Hitch.updateTopArm(topArm, superFunc, dt, targetNode)
    if not stowed[topArm] then
        return superFunc(topArm, dt, targetNode)
    end
end

---
function RMS_Hitch.getIsPlowRotationAllowed(vehicle, superFunc)
    return not RMS_Hitch.getIsDry(vehicle) and superFunc(vehicle)
end

---Tells whether a trailer may not start tipping: without its hydraulics, a tipping under way going on to its end
-- @param table vehicle vehicle
-- @return boolean isRefused true when refused
local function getIsTippingRefused(vehicle)
    return vehicle.spec_trailer ~= nil and vehicle:getDischargeState() == Dischargeable.DISCHARGE_STATE_OFF and RMS_Hitch.getIsDry(vehicle)
end

---
function RMS_Hitch.getCanDischargeToGround(vehicle, superFunc, dischargeNode)
    if getIsTippingRefused(vehicle) then
        return false
    end
    return superFunc(vehicle, dischargeNode)
end

---
function RMS_Hitch.getCanDischargeToObject(vehicle, superFunc, dischargeNode)
    if getIsTippingRefused(vehicle) then
        return false
    end
    return superFunc(vehicle, dischargeNode)
end

---
function RMS_Hitch.getIsLightActive(vehicle, superFunc, light)
    return RMS_Hitch.getIsLive(vehicle, FAMILY.ELECTRIC) and superFunc(vehicle, light)
end

---
function RMS_Hitch.setBeaconLightsVisibility(vehicle, superFunc, visibility, force, noEventSend)
    return superFunc(vehicle, visibility and RMS_Hitch.getIsLive(vehicle, FAMILY.ELECTRIC), force, noEventSend)
end

---
function RMS_Hitch.brake(vehicle, superFunc, brakePedal, ...)
    if not RMS_Hitch.getIsPlugged(vehicle, FAMILY.AIR) then
        brakePedal = 1
    end
    RMS_TrailerHold.brake(vehicle, superFunc, brakePedal, ...)
end

---
function RMS_Hitch.aiJobStarted(vehicle)
    if vehicle.isServer then
        RMS_Hitch.plugChain(vehicle.rootVehicle)
        RMS_TrailerHold.releaseChain(vehicle.rootVehicle)
    end
end

---Plugs every coupling of the implements a machine carries, on the server
-- @param table rootVehicle machine at the head of the hitch
function RMS_Hitch.plugChain(rootVehicle)
    for vehicle in pairs(lacking) do
        if vehicle.rootVehicle == rootVehicle then
            plugAll(vehicle)
        end
    end
end

---Stows the hoses players carry, then plugs every coupling or works the families out again by the setting, on the server
function RMS_Hitch.refreshAll()
    if g_currentMission:getIsServer() then
        RMS_HitchHand.stowAll()
        for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
            if vehicle.spec_rmsHitch ~= nil and vehicle:getAttacherVehicle() ~= nil then
                if RMS_Hitch.getIsManual() then
                    shareFamilies(vehicle)
                else
                    plugAll(vehicle)
                end
            end
        end
    end
    RMS_HitchAim.refresh()
end

---Tells whether a machine drives with its engine pulling and no player at the wheel
-- @param table rootVehicle machine at the head of the hitch
-- @return boolean isDriverless true when it does
function RMS_Hitch.getIsDriverless(rootVehicle)
    local isControlled = rootVehicle.getIsControlled ~= nil and rootVehicle:getIsControlled()
    return not isControlled and rootVehicle.getIsMotorStarted ~= nil and rootVehicle:getIsMotorStarted()
        and rootVehicle:getLastSpeed() > DRIVERLESS_SPEED and rootVehicle:getMotor().lastAcceleratorPedal ~= 0
end

---Warns the local driver who pulls away with a trailer held or its air unplugged, or works a seeder or a sprayer a transfer hose left off keeps empty
local function warnDriver()
    local driven = g_localPlayer ~= nil and g_localPlayer:getCurrentVehicle() or nil
    if driven == nil or driven.spec_drivable == nil or driven.spec_motorized == nil then
        return
    end
    if driven:getLastSpeed() > DRIVERLESS_SPEED then
        for _, vehicle in ipairs(driven.childVehicles) do
            if (vehicle.spec_sowingMachine ~= nil or vehicle.spec_sprayer ~= nil) and (vehicle:getIsTurnedOn() or vehicle:getIsLowered())
                and getIsKeptEmpty(vehicle, true) then
                g_currentMission:showBlinkingWarning(g_i18n:getText(TRANSFER_REFUSAL), CHECK_INTERVAL * 2)
                return
            end
        end
    end
    -- one pedal brakes and reverses unless the driver changes direction by hand
    local axis = driven.spec_drivable.axisForward
    local isReversing = axis < -THROTTLE and driven.movingDirection <= 0
        and driven.spec_motorized.directionChangeMode ~= VehicleMotor.DIRECTION_CHANGE_MODE_MANUAL
    if axis < THROTTLE and not isReversing and driven:getCruiseControlState() == Drivable.CRUISECONTROL_STATE_OFF then
        return
    end
    for vehicle in pairs(lacking) do
        if vehicle.rootVehicle == driven and not RMS_Hitch.getIsLive(vehicle, FAMILY.AIR) then
            g_currentMission:showBlinkingWarning(g_i18n:getText("rms_hitch_missing_air"), CHECK_INTERVAL * 2)
            return
        end
    end
    local warning = RMS_TrailerHold.getDriveWarning(driven)
    if warning ~= nil then
        g_currentMission:showBlinkingWarning(g_i18n:getText(warning), CHECK_INTERVAL * 2)
    end
end

---Puts back the hoses of an implement a savegame attached, on the server
-- @param table vehicle implement
local function restoreHoses(vehicle)
    local spec = vehicle.spec_rmsHitch
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil then
        return
    end
    -- a transfer hose saved on the end of a pipe the machine no longer shows goes back on the implement
    for _, hose in ipairs(spec.sockets ~= nil and vehicle:getConnectionHosesByInputAttacherJoint(implement.inputJointDescIndex) or {}) do
        if spec.sockets[hose.index] ~= nil and getHoseFamily(hose.type) ~= nil
            and not getIsHoseFollowed(attacherVehicle, implement.jointDescIndex, hose) then
            shareHose(vehicle, hose)
        end
    end
    -- a family saved plugged without the socket of each hose has all of them on, and so have the transfer hoses the game laid itself
    for _, family in ipairs(HOSE_FAMILY_LIST) do
        if spec.plugged[family] and (spec.plugsFamilies or family == FAMILY.TRANSFER) then
            plugFamily(vehicle, family)
        end
    end
end

---Ends the loading of an implement a savegame attached, on the server
-- @param table vehicle implement
local function finishLoading(vehicle)
    local spec = vehicle.spec_rmsHitch
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement ~= nil then
        -- a coupling saved unplugged that the hitch does not ask for is plugged
        local needs = RMS_Hitch.getNeeds(vehicle, implement.inputJointDescIndex, attacherVehicle, implement.jointDescIndex)
        local plugged, coupled = table.clone(spec.plugged), table.clone(spec.coupled)
        for family = 1, NUM_FAMILIES do
            plugged[family] = plugged[family] or not needs[family]
        end
        for _, family in ipairs(COUPLER_FAMILIES) do
            coupled[family] = coupled[family] or not (RMS_Hitch.getHasCoupler(vehicle, family))
        end
        shareState(vehicle, plugged, nil, coupled)
        if RMS_Hitch.getIsAuto(vehicle) then
            plugAll(vehicle)
        else
            shareFamilies(vehicle)
        end
    end
    spec.plugsFamilies = nil
end

---Returns the tanks that feed a boom
-- @param table vehicle boom
-- @return table tanks fill unit index by tank
local function getBoomTanks(vehicle)
    local sprayer, tanks = vehicle.spec_sprayer, {}
    for _, fillType in ipairs(sprayer.supportedSprayTypes) do
        for _, source in ipairs(sprayer.fillTypeSources[fillType]) do
            tanks[source.vehicle] = source.fillUnitIndex
        end
    end
    return tanks
end

---Opens the tanks of a boom at work, on the server
-- @param table vehicle boom
-- @return boolean isServed false while the boom, lowered, waits to start or a tank to open
local function openBoomTanks(vehicle)
    if not vehicle:getIsLowered() then
        return true
    elseif not vehicle:getIsTurnedOn() then
        return false
    end
    local isServed = true
    for tank, fillUnitIndex in pairs(getBoomTanks(vehicle)) do
        if tank.getIsTurnedOn ~= nil and not tank:getIsTurnedOn() and tank:getFillUnitFillLevel(fillUnitIndex) > 0 then
            if tank:getCanBeTurnedOn() then
                tank:setIsTurnedOn(true)
            else
                isServed = false
            end
        end
    end
    return isServed
end

---Has the implements of a hitch read their tanks again
-- @param table rootVehicle machine at the head of the hitch
local function feedAgain(rootVehicle)
    local booms = {}
    for _, vehicle in ipairs(rootVehicle.isServer and rootVehicle.childVehicles or {}) do
        local sprayer = vehicle.spec_sprayer
        if sprayer ~= nil and (sprayer.activateTankOnLowering or sprayer.activateOnLowering) then
            booms[vehicle] = getBoomTanks(vehicle)
        end
    end
    rootVehicle:raiseStateChange(VehicleStateChange.FILLTYPE_CHANGE)
    for vehicle, before in pairs(booms) do
        local sprayer, after = vehicle.spec_sprayer, getBoomTanks(vehicle)
        if sprayer.activateTankOnLowering then
            for tank in pairs(before) do
                if after[tank] == nil and tank.getIsTurnedOn ~= nil and tank:getIsTurnedOn() then
                    tank:setIsTurnedOn(false)
                end
            end
            -- the game opens them as the boom comes down only
            for tank in pairs(after) do
                owed[vehicle] = owed[vehicle] or before[tank] == nil or nil
            end
        end
        -- the game starts a boom again by itself only when it waits
        if sprayer.activateOnLowering and vehicle:getIsLowered() and not vehicle:getCanBeTurnedOn() then
            sprayer.pendingActivationAfterLowering = true
        end
    end
end

---Called on every frame
-- @param float dt time since the last frame (ms)
function RMS_Hitch.update(dt)
    RMS_HitchLink.update()
    if next(refed) ~= nil then
        local roots = {}
        for vehicle in pairs(refed) do
            if not vehicle.isDeleted then
                roots[vehicle.rootVehicle] = true
            end
        end
        refed = {}
        for rootVehicle in pairs(roots) do
            feedAgain(rootVehicle)
        end
    end
    -- the game attaches the vehicles it loads one after the other
    local isLoading = g_currentMission.vehicleSystem.loadedVehicles ~= nil
    if #loaded > 0 and not isLoading then
        local implements = loaded
        loaded = {}
        -- every implement has its hoses back before the families of any are worked out: they share the sockets of a machine
        for _, vehicle in ipairs(implements) do
            if not vehicle.isDeleted then
                restoreHoses(vehicle)
            end
        end
        for _, vehicle in ipairs(implements) do
            if not vehicle.isDeleted then
                finishLoading(vehicle)
            end
        end
    end
    if next(lacking) == nil and next(owed) == nil and not RMS_TrailerHold.getIsAnyDragged() then
        return
    end
    checkTimer = checkTimer + dt
    if checkTimer < CHECK_INTERVAL then
        return
    end
    checkTimer = 0
    if g_currentMission:getIsServer() then
        for vehicle in pairs(owed) do
            if vehicle.isDeleted or openBoomTanks(vehicle) then
                owed[vehicle] = nil
            end
        end
        local isManual = RMS_Hitch.getIsManual()
        for vehicle, time in pairs(lacking) do
            if not isLoading and vehicle:getIsSynchronized() then
                local rootVehicle = vehicle.rootVehicle
                lacking[vehicle] = RMS_Hitch.getIsDriverless(rootVehicle) and time + CHECK_INTERVAL or 0
                if vehicle:getAttacherVehicle() == nil then
                    resetAll(vehicle)
                elseif not isManual or rootVehicle:getIsAIActive() or lacking[vehicle] >= RMS_Hitch.DRIVERLESS_TIME then
                    plugAll(vehicle)
                end
            end
        end
    end
    warnDriver()
end

---Reads the couplings the hitch of an attached implement asks for
-- @param table vehicle implement
-- @return table couplings name of each family asked for and of each link, whether it is joined, and the count of its hoses joined and wanted
function RMS_Hitch.readCouplings(vehicle)
    local needs = vehicle.spec_rmsHitch ~= nil and RMS_Hitch.getIsManual() and RMS_Hitch.getAttachedNeeds(vehicle) or nil
    local couplings = {}
    for family, name in ipairs(RMS_Hitch.FAMILY_NAMES) do
        if needs ~= nil and needs[family] then
            local hoses, joined = RMS_Hitch.getHoses(vehicle, family), 0
            for _, hose in ipairs(hoses) do
                joined = joined + (hose.connectedObject ~= nil and 1 or 0)
            end
            local isCounted = family ~= FAMILY.PTO and family ~= FAMILY.TOP_LINK
            table.insert(couplings, { name = name, isPlugged = RMS_Hitch.getIsConnected(vehicle, family), wanted = isCounted and #hoses or nil,
                joined = isCounted and joined or nil })
        end
    end
    for _, link in ipairs(RMS_HitchLink.getLinks(vehicle)) do
        table.insert(couplings, { name = RMS_Hitch.FAMILY_NAMES[link.family] .. "Link", isPlugged = RMS_HitchLink.getIsJoined(link) })
    end
    return couplings
end

---
function RMS_Hitch.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Attachable, specializations)
end

---
function RMS_Hitch.initSpecialization()
    Vehicle.xmlSchemaSavegame:register(XMLValueType.STRING, SAVE_KEY, "Couplings left unplugged")
    Vehicle.xmlSchemaSavegame:register(XMLValueType.STRING, HOSES_SAVE_KEY, "Socket of each hose plugged by hand")
    Vehicle.xmlSchemaSavegame:register(XMLValueType.STRING, LINKS_SAVE_KEY, "Hoses plugged by hand to a machine it is not attached to")
    Vehicle.xmlSchemaSavegame:register(XMLValueType.FLOAT, HEIGHT_SAVE_KEY, "Height of the hitch an implement sets itself")
end

---
function RMS_Hitch.registerEventListeners(vehicleType)
    for _, name in ipairs({ "onPreLoad", "onDelete", "onPostAttach", "onPreDetach", "onPostDetach", "onReadStream", "onWriteStream" }) do
        SpecializationUtil.registerEventListener(vehicleType, name, RMS_Hitch)
    end
end

---
function RMS_Hitch:onPreLoad(savegame)
    local spec = self.spec_rmsHitch
    spec.plugged, spec.coupled, spec.holders, spec.relays = getEvenState(true), getEvenCouplers(true), {}, {}
    spec.links, spec.linked, spec.linkHolders = {}, {}, {}
    -- with the setting off everything is plugged, each hose on the socket it was saved on; another mod attaching by hand keeps them
    local isSaved = savegame ~= nil and not savegame.resetVehicles and not RMS_Hitch.getIsHandledByOtherMod()
    local isManual = isSaved and RMS_Hitch.getIsManual()
    spec.savedHeight = isManual and savegame.xmlFile:getValue(savegame.key .. ".rmsHitch#height") or nil
    local saved = isManual and savegame.xmlFile:getValue(savegame.key .. ".rmsHitch#unplugged") or nil
    local hoses = isSaved and savegame.xmlFile:getValue(savegame.key .. ".rmsHitch#hoses") or nil
    for name in string.gmatch(saved or "", "%S+") do
        local family = table.find(RMS_Hitch.FAMILY_NAMES, name)
        local coupler = table.find(RMS_Hitch.FAMILY_NAMES, string.sub(name, 1, -#COUPLER_SUFFIX - 1))
        if family ~= nil then
            spec.plugged[family] = false
            lacking[self] = 0
            -- a family saved without the socket of each hose has all of them off, its coupler too
            if hoses == nil and family ~= FAMILY.PTO and family ~= FAMILY.TOP_LINK and self.spec_connectionHoses ~= nil then
                spec.sockets = {}
                if spec.coupled[family] ~= nil then
                    spec.coupled[family] = false
                end
            end
        elseif coupler ~= nil and string.endsWith(name, COUPLER_SUFFIX) then
            spec.coupled[coupler] = false
        end
    end
    if hoses ~= nil and self.spec_connectionHoses ~= nil then
        spec.sockets = {}
        for hoseIndex, targetIndex in string.gmatch(hoses, "(%d+):(%d+)") do
            spec.sockets[tonumber(hoseIndex)] = tonumber(targetIndex)
        end
    end
    spec.plugsFamilies = spec.sockets ~= nil and hoses == nil
    local joined = isSaved and savegame.xmlFile:getValue(savegame.key .. ".rmsHitch#links") or nil
    if joined ~= nil then
        spec.savedLinks = {}
        for index in string.gmatch(joined, "%d+") do
            spec.savedLinks[tonumber(index)] = true
        end
    end
end

---
function RMS_Hitch:onDelete()
    RMS_HitchLink.forgetAll(self)
    lacking[self] = nil
    RMS_HitchHand.releaseAll(self)
    freeTopArm(self)
    for _, sound in pairs(self.spec_rmsHitch.sounds or {}) do
        g_soundManager:deleteSample(sound.sample)
        delete(sound.node)
    end
end

---
function RMS_Hitch:onPostAttach(attacherVehicle, inputJointDescIndex, jointDescIndex, loadFromSavegame)
    local spec = self.spec_rmsHitch
    local hoses = self.spec_connectionHoses
    spec.isFromSavegame = loadFromSavegame
    refreshPipes(attacherVehicle)
    RMS_HitchLink.showSockets(self)
    -- with another mod attaching by hand, the hoses are its own and none is followed
    if spec.sockets == nil and hoses ~= nil and not RMS_Hitch.getIsHandledByOtherMod() then
        followHoses(self)
        spec.laysOnSwitch = self.isServer and not hoses.connectionHosesActive or nil
    end
    -- the hoses come back on the sockets they were saved on, or the server gave a player who joins
    settleHoses(self)
    if loadFromSavegame and self.isServer then
        -- what is still off is plugged once every implement has its saved sockets back: two of them may share those of a machine
        table.insert(loaded, self)
    elseif self.isServer and RMS_Hitch.getIsAuto(self) then
        plugAll(self)
    end
    -- the game has just laid the top arm on the implement
    if not spec.plugged[FAMILY.TOP_LINK] then
        setTopLinkFitted(self, attacherVehicle, attacherVehicle:getImplementByObject(self), false)
    end
    -- an implement that sets the height of its hitch itself stays where it is attached, and where it was saved
    local control = self.spec_attacherJointControl
    if control ~= nil and control.jointDesc ~= nil and control.heightController ~= nil and RMS_Hitch.getIsManual()
        and not RMS_Hitch.getIsLeftToGame(self) then
        local height = control.heightController
        if not loadFromSavegame then
            control.heightTargetAlpha = -1
        elseif self.isServer and spec.savedHeight ~= nil then
            isRestoring = true
            self:controlAttacherJoint(height, spec.savedHeight, false)
            isRestoring = false
        end
        -- the game calls the hitch back to the height it had before its last move
        height.moveAlphaLastManual = height.moveAlpha
    end
    spec.savedHeight = nil
end

---
function RMS_Hitch:onPreDetach(attacherVehicle)
    self.spec_rmsHitch.leftMachine = attacherVehicle
    RMS_HitchLink.forgetAll(self)
end

---
function RMS_Hitch:onPostDetach()
    local spec = self.spec_rmsHitch
    RMS_HitchHand.releaseAll(self)
    spec.plugged, spec.coupled, spec.holders, spec.sockets = getEvenState(true), getEvenCouplers(true), {}, nil
    spec.relays, spec.laysOnSwitch, spec.isFromSavegame = {}, nil, nil
    lacking[self] = nil
    freeTopArm(self)
    refreshPipes(spec.leftMachine)
    -- the sockets it leaves change what the implements still on the machine carry
    for _, attached in ipairs(self.isServer and spec.leftMachine:getAttachedImplements() or {}) do
        if attached.object ~= nil and attached.object ~= self and attached.object.spec_rmsHitch ~= nil then
            shareFamilies(attached.object)
            break
        end
    end
    spec.leftMachine = nil
    RMS_HitchAim.refresh()
end

---
function RMS_Hitch:saveToXMLFile(xmlFile, key, usedModNames)
    if lacking[self] ~= nil then
        local names = {}
        for family, name in ipairs(RMS_Hitch.FAMILY_NAMES) do
            if not self.spec_rmsHitch.plugged[family] then
                table.insert(names, name)
            end
            if self.spec_rmsHitch.coupled[family] == false then
                table.insert(names, name .. COUPLER_SUFFIX)
            end
        end
        -- the hose of a link is kept apart
        if #names > 0 then
            xmlFile:setValue(key .. "#unplugged", table.concat(names, " "))
        end
    end
    -- a hose in a hand is saved stowed
    local sockets = self.spec_rmsHitch.sockets
    -- hoses the game has kept off since the hitch are plugged when it switches them on, after a loading too
    if sockets ~= nil and self:getAttacherVehicle() ~= nil and not self.spec_rmsHitch.laysOnSwitch then
        local laid = {}
        for _, hose in ipairs(self.spec_connectionHoses.hoseNodes) do
            if sockets[hose.index] ~= nil then
                table.insert(laid, hose.index .. ":" .. sockets[hose.index])
            end
        end
        xmlFile:setValue(key .. "#hoses", #laid > 0 and table.concat(laid, " ") or "-")
    end
    local joined = RMS_HitchLink.getSaved(self)
    if joined ~= nil then
        xmlFile:setValue(key .. "#links", joined)
    end
    -- the game lifts an implement that sets the height of its hitch itself at each loading
    local control = self.spec_attacherJointControl
    if control ~= nil and control.jointDesc ~= nil and control.heightController ~= nil and RMS_Hitch.getIsManual() then
        xmlFile:setValue(key .. "#height", control.heightController.moveAlpha)
    end
end

---Writes the families and the couplers of an implement
-- @param integer streamId stream id
-- @param table plugged true for each plugged family, by family
-- @param table coupled true for each family whose coupler of its own is joined, by family
function RMS_Hitch.writeState(streamId, plugged, coupled)
    for family = 1, NUM_FAMILIES do
        streamWriteBool(streamId, plugged[family])
    end
    for _, family in ipairs(COUPLER_FAMILIES) do
        streamWriteBool(streamId, coupled[family])
    end
end

---Reads the families and the couplers of an implement
-- @param integer streamId stream id
-- @return table plugged true for each plugged family, by family
-- @return table coupled true for each family whose coupler of its own is joined, by family
function RMS_Hitch.readState(streamId)
    local plugged, coupled = {}, {}
    for family = 1, NUM_FAMILIES do
        plugged[family] = streamReadBool(streamId)
    end
    for _, family in ipairs(COUPLER_FAMILIES) do
        coupled[family] = streamReadBool(streamId)
    end
    return plugged, coupled
end

---
function RMS_Hitch:onWriteStream(streamId, connection)
    local spec = self.spec_rmsHitch
    RMS_Hitch.writeState(streamId, spec.plugged, spec.coupled)
    local hoses = spec.sockets ~= nil and self.spec_connectionHoses.hoseNodes or {}
    streamWriteUInt8(streamId, #hoses)
    for _, hose in ipairs(hoses) do
        streamWriteUInt8(streamId, spec.sockets[hose.index] or 0)
        if streamWriteBool(streamId, spec.holders[hose.index] ~= nil) then
            User.streamWriteUserId(streamId, spec.holders[hose.index])
        end
    end
    -- hoses handed on for the implement behind, by the node they are handed on by
    local relays = {}
    for relayIndex in pairs(spec.relays) do
        table.insert(relays, relayIndex)
    end
    streamWriteUInt8(streamId, #relays)
    for _, relayIndex in ipairs(relays) do
        streamWriteUInt8(streamId, relayIndex)
        streamWriteUInt8(streamId, spec.relays[relayIndex])
    end
    RMS_HitchLink.writeStream(self, streamId)
end

---
function RMS_Hitch:onReadStream(streamId, connection)
    local spec = self.spec_rmsHitch
    local plugged, coupled = RMS_Hitch.readState(streamId)
    local count = streamReadUInt8(streamId)
    local sockets, holders = count > 0 and {} or nil, {}
    for hoseIndex = 1, count do
        local targetIndex = streamReadUInt8(streamId)
        sockets[hoseIndex] = targetIndex ~= 0 and targetIndex or nil
        if streamReadBool(streamId) then
            holders[hoseIndex] = User.streamReadUserId(streamId)
        end
    end
    RMS_Hitch.setState(self, plugged, coupled, HOSES.KEEP)
    -- the game may have attached the implement already, its hoses plugged in its own order
    spec.sockets, spec.holders = sockets or spec.sockets, holders
    if RMS_Hitch.getHitch(self) ~= nil then
        settleHoses(self)
    end
    for _ = 1, streamReadUInt8(streamId) do
        local relayIndex = streamReadUInt8(streamId)
        RMS_Hitch.setRelay(self, relayIndex, streamReadUInt8(streamId))
    end
    RMS_HitchLink.readStream(self, streamId)
end

FillUnit.addFillTypeSources = Utils.overwrittenFunction(FillUnit.addFillTypeSources, RMS_Hitch.addFillTypeSources)
Sprayer.getCanToggleTurnedOn = Utils.overwrittenFunction(Sprayer.getCanToggleTurnedOn, RMS_Hitch.getCanToggleSprayer)
Sprayer.getDrawFirstFillText = Utils.overwrittenFunction(Sprayer.getDrawFirstFillText, RMS_Hitch.getDrawSprayFillText)
SowingMachine.getDrawFirstFillText = Utils.overwrittenFunction(SowingMachine.getDrawFirstFillText, RMS_Hitch.getDrawSeedFillText)
Sprayer.getAreControlledActionsAllowed = Utils.overwrittenFunction(Sprayer.getAreControlledActionsAllowed, RMS_Hitch.getAreFilledActionsAllowed)
SowingMachine.getAreControlledActionsAllowed = Utils.overwrittenFunction(SowingMachine.getAreControlledActionsAllowed,
    RMS_Hitch.getAreFilledActionsAllowed)
TurnOnVehicle.actionEventTurnOn = Utils.overwrittenFunction(TurnOnVehicle.actionEventTurnOn, RMS_Hitch.actionEventTurnOn)
ConnectionHoses.connectHose = Utils.overwrittenFunction(ConnectionHoses.connectHose, RMS_Hitch.connectHose)
ConnectionHoses.disconnectHose = Utils.overwrittenFunction(ConnectionHoses.disconnectHose, RMS_Hitch.disconnectHose)
ConnectionHoses.connectHoseToSkipNode = Utils.overwrittenFunction(ConnectionHoses.connectHoseToSkipNode, RMS_Hitch.connectHoseToSkipNode)
ConnectionHoses.connectCustomHoseNode = Utils.overwrittenFunction(ConnectionHoses.connectCustomHoseNode, RMS_Hitch.connectCustomHoseNode)
ConnectionHoses.setConnectionHosesActive = Utils.overwrittenFunction(ConnectionHoses.setConnectionHosesActive,
    RMS_Hitch.setConnectionHosesActive)
PowerTakeOffs.attachPowerTakeOff = Utils.overwrittenFunction(PowerTakeOffs.attachPowerTakeOff, RMS_Hitch.attachPowerTakeOff)
TurnOnVehicle.getTurnedOnNotAllowedWarning = Utils.overwrittenFunction(TurnOnVehicle.getTurnedOnNotAllowedWarning,
    RMS_Hitch.getTurnedOnNotAllowedWarning)
Vehicle.addPoweredActionEvent = Utils.overwrittenFunction(Vehicle.addPoweredActionEvent, RMS_Hitch.addPoweredActionEvent)
Foldable.getIsFoldAllowed = Utils.overwrittenFunction(Foldable.getIsFoldAllowed, RMS_Hitch.getIsFoldAllowed)
Foldable.setFoldMiddleState = Utils.overwrittenFunction(Foldable.setFoldMiddleState, RMS_Hitch.setFoldMiddleState)
Attachable.getAreControlledActionsAllowed = Utils.overwrittenFunction(Attachable.getAreControlledActionsAllowed,
    RMS_Hitch.getAreControlledActionsAllowed)
Pickup.onSetLoweredAll = Utils.overwrittenFunction(Pickup.onSetLoweredAll, RMS_Hitch.onPickupSetLoweredAll)
AttachableStartDetachEvent.run = Utils.overwrittenFunction(AttachableStartDetachEvent.run, RMS_Hitch.runStartDetachEvent)
Trailer.updateTrailerAutomaticRedischarge = Utils.overwrittenFunction(Trailer.updateTrailerAutomaticRedischarge,
    RMS_Hitch.updateTrailerAutomaticRedischarge)
Plow.getIsPlowRotationAllowed = Utils.overwrittenFunction(Plow.getIsPlowRotationAllowed, RMS_Hitch.getIsPlowRotationAllowed)
Dischargeable.getCanDischargeToGround = Utils.overwrittenFunction(Dischargeable.getCanDischargeToGround, RMS_Hitch.getCanDischargeToGround)
Dischargeable.getCanDischargeToObject = Utils.overwrittenFunction(Dischargeable.getCanDischargeToObject, RMS_Hitch.getCanDischargeToObject)
Lights.getIsLightActive = Utils.overwrittenFunction(Lights.getIsLightActive, RMS_Hitch.getIsLightActive)
Lights.setBeaconLightsVisibility = Utils.overwrittenFunction(Lights.setBeaconLightsVisibility, RMS_Hitch.setBeaconLightsVisibility)
Wheels.brake = Utils.overwrittenFunction(Wheels.brake, RMS_Hitch.brake)
AIJobVehicle.aiJobStarted = Utils.prependedFunction(AIJobVehicle.aiJobStarted, RMS_Hitch.aiJobStarted)
AttacherJoints.actionEventAttach = Utils.overwrittenFunction(AttacherJoints.actionEventAttach, RMS_Hitch.actionEventAttach)
AttacherJoints.actionEventDetach = Utils.overwrittenFunction(AttacherJoints.actionEventDetach, RMS_Hitch.actionEventDetach)
AttacherJointTopArm.update = Utils.overwrittenFunction(AttacherJointTopArm.update, RMS_Hitch.updateTopArm)
VehicleLowerImplementEvent.run = Utils.overwrittenFunction(VehicleLowerImplementEvent.run, RMS_Hitch.runLowerImplementEvent)
Attachable.setLowered = Utils.overwrittenFunction(Attachable.setLowered, RMS_Hitch.setLowered)
Foldable.setFoldState = Utils.overwrittenFunction(Foldable.setFoldState, RMS_Hitch.setFoldState)
AttacherJointControl.controlAttacherJointHeight = Utils.overwrittenFunction(AttacherJointControl.controlAttacherJointHeight,
    RMS_Hitch.controlAttacherJointHeight)
AttacherJointControl.getIsAttacherJointControlDampingAllowed = Utils.overwrittenFunction(
    AttacherJointControl.getIsAttacherJointControlDampingAllowed, RMS_Hitch.getIsAttacherJointControlDampingAllowed)
AttacherJointControl.actionEventAttacherJointControl = Utils.overwrittenFunction(AttacherJointControl.actionEventAttacherJointControl,
    RMS_Hitch.actionEventAttacherJointControl)
AttacherJointControl.actionEventAttacherJointControlSetPoint = Utils.overwrittenFunction(
    AttacherJointControl.actionEventAttacherJointControlSetPoint, RMS_Hitch.actionEventAttacherJointControlSetPoint)
Baler.actionEventUnloading = Utils.overwrittenFunction(Baler.actionEventUnloading, RMS_Hitch.actionEventUnload)
BaleWrapper.actionEventEmpty = Utils.overwrittenFunction(BaleWrapper.actionEventEmpty, RMS_Hitch.actionEventUnload)
FoldableSetFoldDirectionEvent.run = Utils.overwrittenFunction(FoldableSetFoldDirectionEvent.run, RMS_Hitch.runFoldEvent)
