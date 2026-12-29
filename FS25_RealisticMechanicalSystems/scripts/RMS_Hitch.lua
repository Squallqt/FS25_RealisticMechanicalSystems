-- Copyright © 2026 Squallqt. All rights reserved.

---Couplings of an attached implement plugged by hand: PTO shaft, hydraulics, electrics and air
RMS_Hitch = {}

RMS_Hitch.FAMILY = { PTO = 1, HYDRAULIC = 2, ELECTRIC = 3, AIR = 4 }
RMS_Hitch.FAMILY_NAMES = { "pto", "hydraulic", "electric", "air" }
RMS_Hitch.OTHER_MODS = { "FS25_attachImplementsManually", "FS25_manualAttach" }
RMS_Hitch.WARNING_DURATION = 2500 -- ms

local FAMILY = RMS_Hitch.FAMILY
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
local CHECK_INTERVAL = 500 -- ms
local DRIVERLESS_SPEED = 1 -- km/h
local DRIVERLESS_TIME = 5000 -- ms
local THROTTLE = 0.1

-- time each implement with a coupling unplugged has been moving without a driver (ms)
local lacking = {}
local checkTimer = 0
local poweredExemptions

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
-- @return boolean isLive false when it is unplugged on the vehicle or on a machine it is attached to
function RMS_Hitch.getIsLive(vehicle, family)
    if next(lacking) == nil then
        return true
    end
    while vehicle ~= nil do
        if not RMS_Hitch.getIsPlugged(vehicle, family) then
            return false
        end
        vehicle = vehicle.getAttacherVehicle ~= nil and vehicle:getAttacherVehicle() or nil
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

---Returns the PTO of a machine the shaft of an implement mounts on; a shaft handed on through the implement ahead to the PTO of
-- another machine is left to the game
-- @param table vehicle implement
-- @param integer inputJointDescIndex input attacher joint of the implement
-- @param table attacherVehicle machine it is attached to
-- @param integer jointDescIndex attacher joint of that machine
-- @return table? output PTO output, nil without a shaft on a PTO of that machine
local function getShaftOutput(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)
    local spec, outputs = vehicle.spec_powerTakeOffs, attacherVehicle.spec_powerTakeOffs
    if spec == nil or outputs == nil then
        return nil
    end
    for _, output in pairs(outputs.outputPowerTakeOffs) do
        if output.attacherJointIndices[jointDescIndex] ~= nil and output.skipToInputAttacherIndex == nil then
            for _, input in pairs(spec.inputPowerTakeOffs) do
                if input.inputAttacherJointIndices[inputJointDescIndex] ~= nil and input.ptoName == output.ptoName then
                    return output
                end
            end
        end
    end
    return nil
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
-- @param function callback called per coupling: family, hose, target (one of the two nil while unplugged), isOffered
local function forEachCustomCoupling(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex, callback)
    local spec, offered = vehicle.spec_connectionHoses, attacherVehicle.spec_connectionHoses
    for _, customHose in ipairs(spec.customHosesByInputAttacher[inputJointDescIndex] or {}) do
        callback(getCustomFamily(customHose.type), customHose, customHose.connectedTarget,
            getIsCustomOffered(customHose, offered ~= nil and offered.customHoseTargetsByAttacher[jointDescIndex] or nil))
    end
    for _, customTarget in ipairs(spec.customHoseTargetsByInputAttacher[inputJointDescIndex] or {}) do
        callback(getCustomFamily(customTarget.type), customTarget.connectedHose, customTarget,
            getIsCustomOffered(customTarget, offered ~= nil and offered.customHosesByAttacher[jointDescIndex] or nil))
    end
end

---Returns the families a hitch asks for: a shaft that has its PTO, a hose or a coupling the machine has a socket for; what the
-- machine has no socket for is left to the game
-- @param table vehicle implement
-- @param integer inputJointDescIndex input attacher joint of the implement
-- @param table attacherVehicle machine it is attached to
-- @param integer jointDescIndex attacher joint of that machine
-- @return table needs true for each family asked for, by family
function RMS_Hitch.getNeeds(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)
    local needs = { false, false, false, false }
    needs[FAMILY.PTO] = getShaftOutput(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex) ~= nil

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
-- @return entityId? node socket or PTO stub of the machine, else the end of the hose on the implement, nil without any
function RMS_Hitch.getCouplingNode(vehicle, attacherVehicle, implement, family)
    local inputJointDescIndex, jointDescIndex = implement.inputJointDescIndex, implement.jointDescIndex
    if family == FAMILY.PTO then
        local output = getShaftOutput(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex)
        return output ~= nil and output.outputNode or nil
    end
    local spec = vehicle.spec_connectionHoses
    if spec == nil then
        return nil
    end
    for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(inputJointDescIndex)) do
        if getHoseFamily(hose.type) == family then
            local target = hose.targetHose
            if target == nil and attacherVehicle.getConnectionTarget ~= nil then
                target = attacherVehicle:getConnectionTarget(jointDescIndex, hose.type, hose.specType)
            end
            if target ~= nil then
                return target.node
            end
        end
    end
    local node = nil
    forEachCustomCoupling(vehicle, inputJointDescIndex, attacherVehicle, jointDescIndex, function(customFamily, customHose, customTarget)
        if customFamily == family then
            node = node or (customTarget or customHose).node
        end
    end)
    return node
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
    local inputJointDescIndex = vehicle:getActiveInputAttacherJointDescIndex()
    for _, hose in ipairs(vehicle:getConnectionHosesByInputAttacherJoint(inputJointDescIndex)) do
        if getHoseFamily(hose.type) == family then
            vehicle:disconnectHose(hose)
        end
    end
    -- hoses laid along the implement for the ones it carries
    for index = #spec.updateableHoses, 1, -1 do
        local hose = spec.updateableHoses[index]
        if hose ~= nil and hose.connectedObject == attacherVehicle and getHoseFamily(hose.type) == family then
            vehicle:disconnectHose(hose)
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
    if family == FAMILY.PTO then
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

---Sets the couplings of an implement on the server and tells the players
-- @param table vehicle implement
-- @param table plugged true for each plugged family, by family
local function shareState(vehicle, plugged)
    local current = vehicle.spec_rmsHitch.plugged
    for family = 1, NUM_FAMILIES do
        if current[family] ~= plugged[family] then
            g_server:broadcastEvent(RMS_HitchEvent.new(vehicle, plugged), nil, nil, vehicle)
            RMS_Hitch.setState(vehicle, plugged)
            return
        end
    end
end

---Plugs every coupling of an implement, on the server
-- @param table vehicle implement
local function plugAll(vehicle)
    shareState(vehicle, { true, true, true, true })
end

---Plugs or unplugs a coupling of an implement, on the server
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true to plug it
function RMS_Hitch.setPlugged(vehicle, family, isPlugged)
    local plugged = table.clone(vehicle.spec_rmsHitch.plugged)
    plugged[family] = isPlugged
    shareState(vehicle, plugged)
end

---Plugs or unplugs a coupling a player asks for, on the server: not with the engine running for a shaft, nor on an implement
-- whose detach has begun
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true to plug it
function RMS_Hitch.requestPlugged(vehicle, family, isPlugged)
    if RMS_Hitch.getGestureRefusal(vehicle, family) == nil and not vehicle.spec_attachable.detachingInProgress then
        RMS_Hitch.setPlugged(vehicle, family, isPlugged)
    end
end

---Returns why a player may not plug or unplug a coupling
-- @param table vehicle implement
-- @param integer family family
-- @return string? reason l10n key, nil when allowed
function RMS_Hitch.getGestureRefusal(vehicle, family)
    local rootVehicle = vehicle.rootVehicle
    if family == FAMILY.PTO and rootVehicle.getIsMotorStarted ~= nil and rootVehicle:getIsMotorStarted() then
        return "rms_hitch_stop_engine"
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
-- @return table couplings implement and family of each coupling still plugged
function RMS_Hitch.getPluggedCouplings(vehicle)
    local couplings = {}
    local needs = not RMS_Hitch.getIsLeftToGame(vehicle) and RMS_Hitch.getIsManual() and RMS_Hitch.getAttachedNeeds(vehicle) or nil
    for family = 1, NUM_FAMILIES do
        if needs ~= nil and needs[family] and RMS_Hitch.getIsPlugged(vehicle, family) then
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
    local unplugged = { not needs[1], not needs[2], not needs[3], not needs[4] }
    shareState(attachable, unplugged)
    local isAttached = superFunc(vehicle, info)
    -- read on the implement itself: another mod may drop what the game returns, and the game may have detached the implement from
    -- another machine first, which plugged everything again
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
    return superFunc(vehicle, sourceHose, targetObject, targetHose, updateToolConnections)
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
    end
    return superFunc(vehicle, direction, onAiTurnOn)
end

---
function RMS_Hitch.setFoldMiddleState(vehicle, superFunc, doLowering)
    if not getIsFoldRefused(vehicle) then
        return superFunc(vehicle, doLowering)
    end
end

---
function RMS_Hitch.onPickupSetLoweredAll(vehicle, superFunc, doLowering, jointDescIndex)
    if not RMS_Hitch.getIsDry(vehicle) then
        return superFunc(vehicle, doLowering, jointDescIndex)
    end
end

---
function RMS_Hitch.getAreControlledActionsAllowed(vehicle, nativeFunc, superFunc)
    local refusal = RMS_Hitch.getTurnOnRefusal(vehicle) or RMS_Hitch.getIsDry(vehicle) and "rms_hitch_missing_hydraulic" or nil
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

---Tells whether the linkage may not lower or lift the implement on an attacher joint: one that lowers by its own hydraulics,
-- unplugged
-- @param table vehicle machine holding the attacher joint
-- @param integer jointDescIndex attacher joint of that machine
-- @return boolean isRefused true when refused
function RMS_Hitch.getIsLoweringRefused(vehicle, jointDescIndex)
    local implement = vehicle:getImplementByJointDescIndex(jointDescIndex)
    local object = implement ~= nil and implement.object or nil
    return object ~= nil and object.spec_attachable.lowerAnimation ~= nil and RMS_Hitch.getIsDry(object)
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

---Follows the implements with a coupling unplugged, on their interval: plugs on the server what a detach left, what a worker
-- drives, what has driven itself for a while, a machine left rolling to a stop aside, and everything once the setting of the
-- couplings is off; warns the local driver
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
-- @return table couplings name of each family asked for and whether it is plugged, none while RMS leaves them to the game
function RMS_Hitch.readCouplings(vehicle)
    local needs = vehicle.spec_rmsHitch ~= nil and RMS_Hitch.getIsManual() and RMS_Hitch.getAttachedNeeds(vehicle) or nil
    local couplings = {}
    for family, name in ipairs(RMS_Hitch.FAMILY_NAMES) do
        if needs ~= nil and needs[family] then
            table.insert(couplings, { name = name, isPlugged = RMS_Hitch.getIsPlugged(vehicle, family) })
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
    spec.plugged = { true, true, true, true }
    local saved = savegame ~= nil and not savegame.resetVehicles and savegame.xmlFile:getValue(savegame.key .. ".rmsHitch#unplugged") or nil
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
end

---
function RMS_Hitch:onPostAttach(attacherVehicle, inputJointDescIndex, jointDescIndex, loadFromSavegame)
    -- a coupling saved unplugged that the hitch asks for no more, its mod updated since, is forgotten
    if loadFromSavegame and self.isServer and lacking[self] ~= nil then
        local needs = RMS_Hitch.getNeeds(self, inputJointDescIndex, attacherVehicle, jointDescIndex)
        local plugged = table.clone(self.spec_rmsHitch.plugged)
        for family = 1, NUM_FAMILIES do
            plugged[family] = plugged[family] or not needs[family]
        end
        shareState(self, plugged)
    end
end

---
function RMS_Hitch:onPostDetach()
    local spec = self.spec_rmsHitch
    spec.plugged = { true, true, true, true }
    lacking[self] = nil
    RMS_HitchAim.refresh()
end

---
function RMS_Hitch:saveToXMLFile(xmlFile, key, usedModNames)
    if lacking[self] == nil then
        return
    end
    local names = {}
    for family, name in ipairs(RMS_Hitch.FAMILY_NAMES) do
        if not self.spec_rmsHitch.plugged[family] then
            table.insert(names, name)
        end
    end
    xmlFile:setValue(key .. "#unplugged", table.concat(names, " "))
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
