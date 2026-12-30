-- Copyright © 2026 Squallqt. All rights reserved.

---Couplings of an attached implement made by hand: PTO shaft, hydraulics, electrics, air and top link
RMS_Hitch = {}

RMS_Hitch.FAMILY = { PTO = 1, HYDRAULIC = 2, ELECTRIC = 3, AIR = 4, TOP_LINK = 5 }
RMS_Hitch.FAMILY_NAMES = { "pto", "hydraulic", "electric", "air", "topLink" }
RMS_Hitch.OTHER_MODS = { "FS25_attachImplementsManually", "FS25_manualAttach" }
RMS_Hitch.WARNING_DURATION = 2500 -- ms
RMS_Hitch.HEIGHT = { NONE = 0, UP = 1, DOWN = 2 }

local FAMILY = RMS_Hitch.FAMILY
local HEIGHT = RMS_Hitch.HEIGHT
local NUM_FAMILIES = #RMS_Hitch.FAMILY_NAMES
local HOSE_FAMILIES = {
    hydraulicin = FAMILY.HYDRAULIC,
    hydraulicout = FAMILY.HYDRAULIC,
    lubricating_oil = FAMILY.HYDRAULIC,
    electric = FAMILY.ELECTRIC,
    isobus = FAMILY.ELECTRIC,
    cable_bundle = FAMILY.ELECTRIC
}
local ELECTRIC_WORDS = { "electric", "isobus", "cable" }
local SAVE_KEY = "vehicles.vehicle(?).rmsHitch#unplugged"
local HEIGHT_SAVE_KEY = "vehicles.vehicle(?).rmsHitch#height"
local CHECK_INTERVAL = 500 -- ms
local DRIVERLESS_SPEED = 1 -- km/h
local DRIVERLESS_TIME = 5000 -- ms
local THROTTLE = 0.1 -- share of the pedal
local LOWERED_GAP = 0.05 -- gap between an attacher joint and the end of its travel the game takes it for arrived within

-- time each implement with a coupling unplugged has been moving without a driver (ms)
local lacking = {}
local checkTimer = 0
local poweredExemptions
-- top arms kept stowed on their machine
local stowed = {}
-- true once the game plays the sound an implement has for the hoses a gesture moves
local isHeard = false
-- true while the game hands the move of an implement on to the attacher joints that follow it
local isFollowing = false
-- true while a loaded implement gets the height of its hitch back
local isRestoring = false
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
    return HOSE_FAMILIES[name] or (string.startsWith(name, "airdouble") and FAMILY.AIR or nil)
end

---Returns the family a coupling of its own a machine declares belongs to: a multi-coupler carries the oil, a connector named
-- after a cable the current
-- @param string customType type of the coupling
-- @return integer family family
local function getCustomFamily(customType)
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
    local _, y, _ = localToLocal(output.outputNode, joint.jointTransform, 0, 0, 0)
    return input.aboveAttacher and y < 0 or not input.aboveAttacher and y > 0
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

---Tells whether a machine has a socket of its own for a hose on an attacher joint; a hose laid on along the implement ahead to
-- the sockets of another machine is left to the game
-- @param table attacherVehicle machine
-- @param integer jointDescIndex attacher joint of that machine
-- @param table hose hose of the implement
-- @return boolean isOffered true with a socket
local function getIsHoseOffered(attacherVehicle, jointDescIndex, hose)
    local spec = attacherVehicle.spec_connectionHoses
    for _, target in ipairs(spec ~= nil and spec.targetNodesByType[hose.type] or {}) do
        if target.attacherJointIndices[jointDescIndex] ~= nil and target.specType == hose.specType then
            return true
        end
    end
    return false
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
-- @param function callback called per coupling: family, hose, target (one of the two nil while unplugged), isOffered, the half of
-- the implement, the halves the machine declares for it
local function forEachCustomCoupling(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex, callback)
    local spec, offered = vehicle.spec_connectionHoses, attacherVehicle.spec_connectionHoses
    local targets = offered ~= nil and offered.customHoseTargetsByAttacher[jointDescIndex] or nil
    for _, customHose in ipairs(spec.customHosesByInputAttacher[inputJointDescIndex] or {}) do
        callback(getCustomFamily(customHose.type), customHose, customHose.connectedTarget, getIsCustomOffered(customHose, targets), customHose,
            targets)
    end
    local hoses = offered ~= nil and offered.customHosesByAttacher[jointDescIndex] or nil
    for _, customTarget in ipairs(spec.customHoseTargetsByInputAttacher[inputJointDescIndex] or {}) do
        callback(getCustomFamily(customTarget.type), customTarget.connectedHose, customTarget, getIsCustomOffered(customTarget, hoses),
            customTarget, hoses)
    end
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
-- @return entityId? node socket or PTO stub of the machine, top reference of the implement, else the end of its hose, nil without any
function RMS_Hitch.getCouplingNode(vehicle, attacherVehicle, implement, family)
    local inputJointDescIndex, jointDescIndex = implement.inputJointDescIndex, implement.jointDescIndex
    if family == FAMILY.TOP_LINK then
        local _, node = getTopArm(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)
        return node
    elseif family == FAMILY.PTO then
        local output = getShaftOutputs(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)[1]
        return output ~= nil and output.outputNode or nil
    end
    local spec = vehicle.spec_connectionHoses
    if spec == nil then
        return nil
    end
    local node = nil
    for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(inputJointDescIndex)) do
        if getHoseFamily(hose.type) == family then
            local target = hose.targetHose
            if target == nil and attacherVehicle.getConnectionTarget ~= nil then
                target = attacherVehicle:getConnectionTarget(jointDescIndex, hose.type, hose.specType)
            end
            if target ~= nil then
                return target.node
            end
            -- every socket of the machine taken, the hose waits on the implement
            node = node or hose.hoseNode
        end
    end
    forEachCustomCoupling(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex, function(customFamily, customHose, customTarget)
        if customFamily == family then
            node = node or (customTarget or customHose).node
        end
    end)
    return node
end

---Counts what an attached implement joins on its machine for a family
-- @param table vehicle implement
-- @param integer family family
-- @return integer wanted couplings the machine has a kind of socket for
-- @return integer joined couplings the game has joined, among those
-- @return boolean hasRoom false when none of the couplings still to join finds a socket free
-- @return boolean isShort true when one of them finds every socket taken
local function countCouplings(vehicle, family)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil or family == FAMILY.TOP_LINK then
        return 0, 0, true, false
    end
    local inputJointDescIndex, jointDescIndex = implement.inputJointDescIndex, implement.jointDescIndex
    local wanted, joined, room, isShort = 0, 0, 0, false
    if family == FAMILY.PTO then
        for _, output in ipairs(getShaftOutputs(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)) do
            wanted = wanted + 1
            -- the game leaves a shaft too short or too bent for its PTO parked on the implement
            local shaft = output.connectedVehicle == vehicle and output.connectedInput.linkNode or nil
            if output.connectedVehicle == vehicle and (shaft == nil or getParent(shaft) == output.outputNode) then
                joined = joined + 1
            elseif output.connectedVehicle == nil or output.connectedVehicle == vehicle then
                room = room + 1
            else
                isShort = true
            end
        end
        return wanted, joined, joined == wanted or room > 0, isShort
    end
    if vehicle.spec_connectionHoses == nil then
        return 0, 0, true, false
    end

    -- by kind of coupling: those of the implement, those joined, the sockets of the machine, those free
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
    local offered = attacherVehicle.spec_connectionHoses
    for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(inputJointDescIndex)) do
        if getHoseFamily(hose.type) == family then
            local kind = getKind(hose.type .. "/" .. tostring(hose.specType), offered ~= nil and offered.targetNodesByType[hose.type] or nil,
                function(target) return target.attacherJointIndices[jointDescIndex] ~= nil and target.specType == hose.specType end,
                function(target) return target.connectedObject == nil end)
            kind.couplings = kind.couplings + 1
            kind.joined = kind.joined + (hose.connectedObject ~= nil and 1 or 0)
        end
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
            local missing = kind.couplings - kind.joined
            wanted = wanted + kind.couplings
            joined = joined + kind.joined
            room = room + math.min(missing, kind.free)
            isShort = isShort or missing > kind.free
        end
    end
    return wanted, joined, joined == wanted or room > 0, isShort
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
-- @return boolean isHeld true when plugged with a shaft or a hose of it joined, or with nothing of the game to join
function RMS_Hitch.getIsHeld(vehicle, family)
    if not RMS_Hitch.getIsPlugged(vehicle, family) then
        return false
    end
    local wanted, joined = countCouplings(vehicle, family)
    return joined > 0 or wanted == 0
end

---Tells whether plugging a coupling of an attached implement leaves a shaft or a hose of it without a socket
-- @param table vehicle implement
-- @param integer family family
-- @return boolean isShort true when the machine has too few sockets free
function RMS_Hitch.getIsShort(vehicle, family)
    local _, _, _, isShort = countCouplings(vehicle, family)
    return isShort
end

---Unplugs the hoses of a family from the machine an implement is attached to
-- @param table vehicle implement
-- @param table attacherVehicle machine it is attached to
-- @param integer family family
local function unplugHoses(vehicle, attacherVehicle, family)
    local spec = vehicle.spec_connectionHoses
    if spec == nil then
        return
    end
    -- the game plays the sound the implement has for a hose it takes off its socket
    local function disconnect(hose)
        local sample = hose.targetHose ~= nil and vehicle.isClient and spec.samples.disconnect[hose.type] or nil
        vehicle:disconnectHose(hose)
        isHeard = isHeard or sample ~= nil and g_soundManager:getIsSamplePlaying(sample)
    end
    local inputJointDescIndex = vehicle:getActiveInputAttacherJointDescIndex()
    for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(inputJointDescIndex)) do
        if getHoseFamily(hose.type) == family then
            disconnect(hose)
        end
    end
    -- hoses laid along the implement for the ones it carries
    for index = #spec.updateableHoses, 1, -1 do
        local hose = spec.updateableHoses[index]
        if hose ~= nil and hose.connectedObject == attacherVehicle and getHoseFamily(hose.type) == family then
            disconnect(hose)
        end
    end
    local jointDescIndex = attacherVehicle:getAttacherJointIndexFromObject(vehicle)
    forEachCustomCoupling(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex, function(customFamily, customHose, customTarget)
        if customFamily == family and customHose ~= nil and customTarget ~= nil then
            vehicle:disconnectCustomHoseNode(customHose, customTarget)
        end
    end)
end

---Plugs the hoses the state of an implement allows to the machine it is attached to
-- @param table vehicle implement
-- @param table attacherVehicle machine it is attached to
-- @param table implement attached implement of the game
local function plugHoses(vehicle, attacherVehicle, implement)
    local spec = vehicle.spec_connectionHoses
    if spec ~= nil and spec.connectionHosesActive then
        vehicle:connectHosesToAttacherVehicle(attacherVehicle, implement.inputJointDescIndex, implement.jointDescIndex)
        vehicle:connectCustomHosesToAttacherVehicle(attacherVehicle, implement.inputJointDescIndex, implement.jointDescIndex)
    end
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

---Returns why a machine may not be turned on: its PTO shaft unplugged, its hydraulics on a machine without a shaft, or the
-- header of a harvester
-- @param table vehicle vehicle
-- @return string? reason l10n key, nil when allowed
function RMS_Hitch.getTurnOnRefusal(vehicle)
    if next(lacking) == nil then
        return nil
    end
    local refusal = getOwnTurnOnRefusal(vehicle)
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
    if vehicle.getIsTurnedOn ~= nil and vehicle:getIsTurnedOn() and RMS_Hitch.getTurnOnRefusal(vehicle) ~= nil then
        vehicle:setIsTurnedOn(false, true)
    end
    for _, attached in ipairs(vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or {}) do
        if attached.object ~= nil then
            settle(attached.object)
        end
    end
end

---Carries a changed coupling out on the hitch of an attached implement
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
    elseif not isPlugged then
        unplugHoses(vehicle, attacherVehicle, family)
    elseif not implement.attachingIsInProgress then
        plugHoses(vehicle, attacherVehicle, implement)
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

---Sets the couplings of an implement and carries each change out, the same way before and after its hitch
-- @param table vehicle implement
-- @param table plugged true for each plugged family, by family
function RMS_Hitch.setState(vehicle, plugged)
    local spec = vehicle.spec_rmsHitch
    local isLacking = false
    for family = 1, NUM_FAMILIES do
        local isPlugged = plugged[family]
        isLacking = isLacking or not isPlugged
        if spec.plugged[family] ~= isPlugged then
            spec.plugged[family] = isPlugged
            lacking[vehicle] = lacking[vehicle] or 0
            applyFamily(vehicle, family, isPlugged)
        end
    end
    lacking[vehicle] = isLacking and (lacking[vehicle] or 0) or nil
    RMS_HitchAim.refresh()
end

---Returns the sound of a gesture on an implement, loaded at its first use
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true once plugged
-- @return table sound sample and the node it plays from
local function getSound(vehicle, family, isPlugged)
    local spec = vehicle.spec_rmsHitch
    local name = "hitch" .. string.upper(string.sub(RMS_Hitch.FAMILY_NAMES[family], 1, 1)) .. string.sub(RMS_Hitch.FAMILY_NAMES[family], 2)
        .. (isPlugged and "On" or "Off")
    spec.sounds = spec.sounds or {}
    if spec.sounds[name] == nil then
        local soundsFile = loadXMLFile("rmsHitchSounds", modDirectory .. "sounds/rms_sounds.xml")
        -- the game hangs every variant of a sound on the node it is loaded under
        local node = createTransformGroup("rmsHitchSound")
        link(getRootNode(), node)
        spec.sounds[name] = { node = node,
            sample = g_soundManager:loadSampleFromXML(soundsFile, "sounds", name, modDirectory, node, 1, AudioGroup.VEHICLE) }
        delete(soundsFile)
    end
    return spec.sounds[name]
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

---Sets the couplings of an implement as the server gives them, with the sound of the gesture that changed one
-- @param table vehicle implement
-- @param table plugged true for each plugged family, by family
-- @param integer? gesture family a player plugged or unplugged by hand, nil or 0 for a state the game set
function RMS_Hitch.applyState(vehicle, plugged, gesture)
    local isGesture = gesture ~= nil and gesture ~= 0 and vehicle.isClient
    local x, y, z
    -- a coupling taken off is heard where it was before the game stows it, one put on where the game lays it
    if isGesture and not plugged[gesture] then
        x, y, z = getGesturePlace(vehicle, gesture)
    end
    isHeard = false
    RMS_Hitch.setState(vehicle, plugged)
    if isGesture and plugged[gesture] then
        x, y, z = getGesturePlace(vehicle, gesture)
    end
    if x ~= nil and not isHeard then
        local sound = getSound(vehicle, gesture, plugged[gesture])
        setWorldTranslation(sound.node, x, y, z)
        g_soundManager:playSample(sound.sample)
    end
end

---Sets the couplings of an implement on the server and tells the players
-- @param table vehicle implement
-- @param table plugged true for each plugged family, by family
-- @param integer? gesture family a player plugged or unplugged by hand
local function shareState(vehicle, plugged, gesture)
    local current = vehicle.spec_rmsHitch.plugged
    for family = 1, NUM_FAMILIES do
        if current[family] ~= plugged[family] then
            g_server:broadcastEvent(RMS_HitchEvent.new(vehicle, plugged, gesture), nil, nil, vehicle)
            RMS_Hitch.applyState(vehicle, plugged, gesture)
            return
        end
    end
end

---Plugs every coupling of an implement, on the server
-- @param table vehicle implement
local function plugAll(vehicle)
    shareState(vehicle, getEvenState(true))
end

---Plugs or unplugs a coupling a player asks for, on the server
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true to plug it
function RMS_Hitch.requestPlugged(vehicle, family, isPlugged)
    if RMS_Hitch.getGestureRefusal(vehicle, family) == nil and not vehicle.spec_attachable.detachingInProgress then
        local plugged = table.clone(vehicle.spec_rmsHitch.plugged)
        -- a coupling the game plugged while every socket was taken is joined on the sockets freed since
        if isPlugged and plugged[family] and not RMS_Hitch.getIsHeld(vehicle, family) then
            plugged[family] = false
            shareState(vehicle, plugged)
            plugged = table.clone(plugged)
        end
        plugged[family] = isPlugged
        shareState(vehicle, plugged, family)
    end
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

---Returns why a player may not plug or unplug a coupling
-- @param table vehicle implement
-- @param integer family family
-- @return string? reason l10n key, nil when allowed
function RMS_Hitch.getGestureRefusal(vehicle, family)
    local rootVehicle = vehicle.rootVehicle
    if family == FAMILY.PTO and rootVehicle.getIsMotorStarted ~= nil and rootVehicle:getIsMotorStarted() then
        return "rms_hitch_stop_engine"
    elseif family == FAMILY.TOP_LINK then
        return RMS_Hitch.getIsPlugged(vehicle, family) and getIsLifted(vehicle) and "rms_hitch_lower_first" or nil
    end
    local wanted, joined, hasRoom = countCouplings(vehicle, family)
    local isHeld = RMS_Hitch.getIsPlugged(vehicle, family) and (joined > 0 or wanted == 0)
    return not isHeld and not hasRoom and "rms_hitch_no_socket" or nil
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
-- @return table couplings implement and family of each coupling that holds it
function RMS_Hitch.getPluggedCouplings(vehicle)
    local couplings = {}
    local needs = not RMS_Hitch.getIsLeftToGame(vehicle) and RMS_Hitch.getIsManual() and RMS_Hitch.getAttachedNeeds(vehicle) or nil
    for family = 1, NUM_FAMILIES do
        if needs ~= nil and needs[family] and RMS_Hitch.getIsHeld(vehicle, family) then
            table.insert(couplings, { vehicle = vehicle, family = family })
        end
    end
    return couplings
end

---Returns the warning of a detach its couplings refuse
-- @param table couplings couplings still plugged
-- @return string? warning text naming what is still plugged, nil when nothing is
function RMS_Hitch.getDetachWarning(couplings)
    local names = {}
    for _, coupling in ipairs(couplings) do
        table.insert(names, g_i18n:getText("rms_hitch_" .. RMS_Hitch.FAMILY_NAMES[coupling.family]))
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
local function warnAtWheel(vehicle, reason)
    if g_localPlayer ~= nil and g_localPlayer:getCurrentVehicle() == vehicle.rootVehicle then
        warn(g_i18n:getText(reason))
    end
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
    local before = table.clone(attachable.spec_rmsHitch.plugged)
    local unplugged = {}
    for family = 1, NUM_FAMILIES do
        unplugged[family] = not needs[family]
    end
    shareState(attachable, unplugged)
    -- the game lifts an implement it attaches unless the attacher joint is lowered by default
    local isDefaultLowered = joint.isDefaultLowered
    joint.isDefaultLowered = isDefaultLowered or joint.allowsLowering and getStaysLowered(attachable, info.attachableJointDescIndex)
    local isAttached = superFunc(vehicle, info)
    joint.isDefaultLowered = isDefaultLowered
    -- read on the implement: another mod may drop what the game returns
    shareState(attachable, attachable:getAttacherVehicle() == info.attacherVehicle and unplugged or before)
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

---
function RMS_Hitch.connectHose(vehicle, superFunc, sourceHose, targetObject, targetHose, updateToolConnections)
    local family = targetObject ~= vehicle and getHoseFamily(sourceHose.type) or nil
    if family ~= nil and not RMS_Hitch.getIsPlugged(vehicle, family) then
        return false
    end
    local isConnected = superFunc(vehicle, sourceHose, targetObject, targetHose, updateToolConnections)
    local sample = isConnected and vehicle.isClient and vehicle.spec_connectionHoses.samples.connect[sourceHose.type] or nil
    isHeard = isHeard or sample ~= nil and g_soundManager:getIsSamplePlaying(sample)
    return isConnected
end

---
function RMS_Hitch.connectHoseToSkipNode(vehicle, superFunc, sourceHose, targetObject, skipNode, childHose, childVehicle)
    local family = getHoseFamily(sourceHose.type)
    -- the game lays the hose on along the machines ahead, all of them plugged or none
    if family ~= nil and not (RMS_Hitch.getIsPlugged(vehicle, family) and RMS_Hitch.getIsLive(targetObject, family)) then
        return false
    end
    return superFunc(vehicle, sourceHose, targetObject, skipNode, childHose, childVehicle)
end

---
function RMS_Hitch.connectCustomHoseNode(vehicle, superFunc, customHose, customTarget, targetObject)
    if not RMS_Hitch.getIsPlugged(vehicle, getCustomFamily(customHose.type)) then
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

---Tells whether the hydraulics of a vehicle are unplugged
-- @param table vehicle vehicle
-- @return boolean isDry true without its hydraulics
function RMS_Hitch.getIsDry(vehicle)
    return not RMS_Hitch.getIsLive(vehicle, FAMILY.HYDRAULIC)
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
    if not noEventSend and not RMS_Hitch.getIsPlugged(vehicle, FAMILY.TOP_LINK) then
        warnAtWheel(vehicle, "rms_hitch_missing_topLink")
        return
    end
    return superFunc(vehicle, direction, moveToMiddle, noEventSend)
end

---
function RMS_Hitch.runFoldEvent(event, superFunc, connection)
    local vehicle = event.object
    if not connection:getIsServer() and vehicle ~= nil and vehicle:getIsSynchronized()
        and not RMS_Hitch.getIsPlugged(vehicle, FAMILY.TOP_LINK) then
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
    local refusal = RMS_Hitch.getTurnOnRefusal(vehicle) or RMS_Hitch.getIsDry(vehicle) and "rms_hitch_missing_hydraulic"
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
        warnAtWheel(vehicle, reason)
    end
    return reason ~= nil
end

---
function RMS_Hitch.setLowered(vehicle, superFunc, lowered)
    local wasFollowing = isFollowing
    isFollowing = true
    superFunc(vehicle, lowered)
    isFollowing = wasFollowing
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
    return superFunc(vehicle, brakePedal, ...)
end

---
function RMS_Hitch.aiJobStarted(vehicle)
    if vehicle.isServer then
        RMS_Hitch.plugChain(vehicle.rootVehicle)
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

---Plugs every coupling of every implement again once the setting is off, on the server
function RMS_Hitch.refreshAll()
    if g_currentMission:getIsServer() and not RMS_Hitch.getIsManual() then
        for vehicle in pairs(lacking) do
            plugAll(vehicle)
        end
    end
    RMS_HitchAim.refresh()
end

---Tells whether a machine drives with its engine pulling and no player at the wheel
-- @param table rootVehicle machine at the head of the hitch
-- @return boolean isDriverless true when it does
local function getIsDriverless(rootVehicle)
    local isControlled = rootVehicle.getIsControlled ~= nil and rootVehicle:getIsControlled()
    return not isControlled and rootVehicle.getIsMotorStarted ~= nil and rootVehicle:getIsMotorStarted()
        and rootVehicle:getLastSpeed() > DRIVERLESS_SPEED and rootVehicle:getMotor().lastAcceleratorPedal ~= 0
end

---Warns the local driver who pulls away with the air of a trailer unplugged
local function warnDriver()
    local driven = g_localPlayer ~= nil and g_localPlayer:getCurrentVehicle() or nil
    if driven == nil or driven.spec_drivable == nil or driven.spec_motorized == nil then
        return
    end
    -- one pedal brakes and reverses unless the driver changes direction by hand
    local axis = driven.spec_drivable.axisForward
    local isReversing = axis < -THROTTLE and driven.movingDirection <= 0
        and driven.spec_motorized.directionChangeMode ~= VehicleMotor.DIRECTION_CHANGE_MODE_MANUAL
    if axis < THROTTLE and not isReversing then
        return
    end
    for vehicle in pairs(lacking) do
        if vehicle.rootVehicle == driven and not RMS_Hitch.getIsLive(vehicle, FAMILY.AIR) then
            g_currentMission:showBlinkingWarning(g_i18n:getText("rms_hitch_missing_air"), CHECK_INTERVAL * 2)
            return
        end
    end
end

---Plugs on the server what may not stay unplugged and warns the local driver, on an interval
-- @param float dt time since the last frame (ms)
function RMS_Hitch.update(dt)
    if next(lacking) == nil then
        return
    end
    checkTimer = checkTimer + dt
    if checkTimer < CHECK_INTERVAL then
        return
    end
    checkTimer = 0
    if g_currentMission:getIsServer() then
        local isManual = RMS_Hitch.getIsManual()
        for vehicle, time in pairs(lacking) do
            local rootVehicle = vehicle.rootVehicle
            lacking[vehicle] = getIsDriverless(rootVehicle) and time + CHECK_INTERVAL or 0
            if not isManual or vehicle:getAttacherVehicle() == nil or rootVehicle:getIsAIActive() or lacking[vehicle] >= DRIVERLESS_TIME then
                plugAll(vehicle)
            end
        end
    end
    warnDriver()
end

---Reads the couplings the hitch of an attached implement asks for
-- @param table vehicle implement
-- @return table couplings name of each family asked for and whether it is plugged and joined, none while RMS leaves them to the game
function RMS_Hitch.readCouplings(vehicle)
    local needs = vehicle.spec_rmsHitch ~= nil and RMS_Hitch.getIsManual() and RMS_Hitch.getAttachedNeeds(vehicle) or nil
    local couplings = {}
    for family, name in ipairs(RMS_Hitch.FAMILY_NAMES) do
        if needs ~= nil and needs[family] then
            table.insert(couplings, { name = name, isPlugged = RMS_Hitch.getIsConnected(vehicle, family) })
        end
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
    Vehicle.xmlSchemaSavegame:register(XMLValueType.FLOAT, HEIGHT_SAVE_KEY, "Height of the hitch an implement sets itself")
end

---
function RMS_Hitch.registerEventListeners(vehicleType)
    for _, name in ipairs({ "onPreLoad", "onDelete", "onPostAttach", "onPostDetach", "onReadStream", "onWriteStream" }) do
        SpecializationUtil.registerEventListener(vehicleType, name, RMS_Hitch)
    end
end

---
function RMS_Hitch:onPreLoad(savegame)
    local spec = self.spec_rmsHitch
    spec.plugged = getEvenState(true)
    local isSaved = savegame ~= nil and not savegame.resetVehicles
    local saved = isSaved and savegame.xmlFile:getValue(savegame.key .. ".rmsHitch#unplugged") or nil
    spec.savedHeight = isSaved and RMS_Hitch.getIsManual() and savegame.xmlFile:getValue(savegame.key .. ".rmsHitch#height") or nil
    -- with another mod attaching by hand or the setting off, everything is plugged
    if saved ~= nil and RMS_Hitch.getIsManual() then
        for name in string.gmatch(saved, "%S+") do
            local family = table.find(RMS_Hitch.FAMILY_NAMES, name)
            if family ~= nil then
                spec.plugged[family] = false
                lacking[self] = 0
            end
        end
    end
end

---
function RMS_Hitch:onDelete()
    lacking[self] = nil
    freeTopArm(self)
    for _, sound in pairs(self.spec_rmsHitch.sounds or {}) do
        g_soundManager:deleteSample(sound.sample)
        delete(sound.node)
    end
end

---
function RMS_Hitch:onPostAttach(attacherVehicle, inputJointDescIndex, jointDescIndex, loadFromSavegame)
    -- a coupling saved unplugged that the hitch does not ask for is plugged
    if loadFromSavegame and self.isServer and lacking[self] ~= nil then
        local needs = RMS_Hitch.getNeeds(self, inputJointDescIndex, attacherVehicle, jointDescIndex)
        local plugged = table.clone(self.spec_rmsHitch.plugged)
        for family = 1, NUM_FAMILIES do
            plugged[family] = plugged[family] or not needs[family]
        end
        shareState(self, plugged)
    end
    -- the game has just laid the top arm on the implement
    local spec = self.spec_rmsHitch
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
function RMS_Hitch:onPostDetach()
    local spec = self.spec_rmsHitch
    spec.plugged = getEvenState(true)
    lacking[self] = nil
    freeTopArm(self)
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
        end
        xmlFile:setValue(key .. "#unplugged", table.concat(names, " "))
    end
    -- the game lifts an implement that sets the height of its hitch itself at each loading
    local control = self.spec_attacherJointControl
    if control ~= nil and control.jointDesc ~= nil and control.heightController ~= nil and RMS_Hitch.getIsManual() then
        xmlFile:setValue(key .. "#height", control.heightController.moveAlpha)
    end
end

---Writes the couplings of an implement
-- @param integer streamId stream id
-- @param table plugged true for each plugged family, by family
function RMS_Hitch.writeState(streamId, plugged)
    for family = 1, NUM_FAMILIES do
        streamWriteBool(streamId, plugged[family])
    end
end

---Reads the couplings of an implement
-- @param integer streamId stream id
-- @return table plugged true for each plugged family, by family
function RMS_Hitch.readState(streamId)
    local plugged = {}
    for family = 1, NUM_FAMILIES do
        plugged[family] = streamReadBool(streamId)
    end
    return plugged
end

---
function RMS_Hitch:onWriteStream(streamId, connection)
    RMS_Hitch.writeState(streamId, self.spec_rmsHitch.plugged)
end

---
function RMS_Hitch:onReadStream(streamId, connection)
    RMS_Hitch.setState(self, RMS_Hitch.readState(streamId))
end

ConnectionHoses.connectHose = Utils.overwrittenFunction(ConnectionHoses.connectHose, RMS_Hitch.connectHose)
ConnectionHoses.connectHoseToSkipNode = Utils.overwrittenFunction(ConnectionHoses.connectHoseToSkipNode, RMS_Hitch.connectHoseToSkipNode)
ConnectionHoses.connectCustomHoseNode = Utils.overwrittenFunction(ConnectionHoses.connectCustomHoseNode, RMS_Hitch.connectCustomHoseNode)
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
