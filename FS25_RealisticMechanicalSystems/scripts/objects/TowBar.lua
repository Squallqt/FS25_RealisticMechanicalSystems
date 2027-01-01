-- Copyright © 2026 Squallqt. All rights reserved.

---Rigid tow bar whose eyes are held by two vehicles
RMS_TowBar = {}
RMS_TowBar.SPEC_NAME = "FS25_RealisticMechanicalSystems.rmsTowBar"
RMS_TowBar.SPEC_TABLE_NAME = "spec_" .. RMS_TowBar.SPEC_NAME
RMS_TowBar.TOWING_MASS = 0.25

local lockedBars = {}
local pendingBars = {}

---Returns the tow bar specialization of a vehicle, nil without one
-- @param table? vehicle vehicle
-- @return table? spec tow bar specialization
local function getSpec(vehicle)
    return vehicle ~= nil and vehicle[RMS_TowBar.SPEC_TABLE_NAME] or nil
end

---Holds the second eye of the bars received from the server once their holder is synchronized
local function resolvePendingBars()
    for bar, data in pairs(pendingBars) do
        local holder = NetworkUtil.getObject(data.objectId)
        if holder ~= nil and holder:getIsSynchronized() then
            pendingBars[bar] = nil
            RMS_TowBar.lock(bar, holder, data.jointIndex, data.inputIndex, true)
        end
    end
end

---Returns the tow bar whose second eye hangs on a vehicle or its implements
-- @param table vehicle root vehicle
-- @return table? bar tow bar, nil without one
function RMS_TowBar.getHeldBar(vehicle)
    resolvePendingBars()
    for bar in pairs(lockedBars) do
        if getSpec(bar).link.vehicle:getRootVehicle() == vehicle then
            return bar
        end
    end
    return nil
end

---Returns the tow bar held at both eyes with a vehicle at one end
-- @param table vehicle root vehicle
-- @return table? bar tow bar, nil without one
function RMS_TowBar.getLinkingBar(vehicle)
    for bar in pairs(lockedBars) do
        if bar:getAttacherVehicle() ~= nil and (bar:getRootVehicle() == vehicle or getSpec(bar).link.vehicle:getRootVehicle() == vehicle) then
            return bar
        end
    end
    return nil
end

---Returns the tow bar towing a vehicle, held at both eyes
-- @param table vehicle root vehicle
-- @return table? bar tow bar, nil when the vehicle is not towed by one
function RMS_TowBar.getTowingBar(vehicle)
    for bar in pairs(lockedBars) do
        if getSpec(bar).towedVehicle == vehicle then
            return bar
        end
    end
    return nil
end

---Returns the vehicle at the other end of a bar that tows one
-- @param table bar tow bar
-- @return table puller root vehicle pulling the towed one
local function getPuller(bar)
    local spec = getSpec(bar)
    local first = bar:getRootVehicle()
    return first ~= spec.towedVehicle and first or spec.link.vehicle:getRootVehicle()
end

---
function RMS_TowBar.getIsActive(vehicle, superFunc)
    if superFunc(vehicle) then
        return true
    end
    local bar = RMS_TowBar.getTowingBar(vehicle)
    return bar ~= nil and getPuller(bar):getIsActive()
end

---
function RMS_TowBar.updateVehiclePhysics(vehicle, superFunc, axisForward, axisSide, doHandbrake, dt)
    local rotatedTime = vehicle.rotatedTime
    local acceleration = superFunc(vehicle, axisForward, axisSide, doHandbrake, dt)
    -- the bar steers a towed machine, its driver cannot with the engine off
    if RMS_TowBar.getTowingBar(vehicle) ~= nil then
        vehicle.rotatedTime = rotatedTime
    end
    return acceleration
end

---
function RMS_TowBar.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Attachable, specializations)
end

---
function RMS_TowBar.initSpecialization()
    local saveKey = "vehicles.vehicle(?)." .. RMS_TowBar.SPEC_NAME
    Vehicle.xmlSchemaSavegame:register(XMLValueType.STRING, saveKey .. "#holderUniqueId", "Vehicle holding the second eye")
    Vehicle.xmlSchemaSavegame:register(XMLValueType.INT, saveKey .. "#jointIndex", "Attacher joint holding the second eye")
    Vehicle.xmlSchemaSavegame:register(XMLValueType.INT, saveKey .. "#inputJointIndex", "Eye held by that attacher joint")
end

---
function RMS_TowBar.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "addToPhysics", RMS_TowBar.addToPhysics)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "removeFromPhysics", RMS_TowBar.removeFromPhysics)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getIsInputAttacherActive", RMS_TowBar.getIsInputAttacherActive)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getAdditionalComponentMass", RMS_TowBar.getAdditionalComponentMass)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getTotalMass", RMS_TowBar.getTotalMass)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getCanBePickedUp", RMS_TowBar.getCanBePickedUp)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getAllowMultipleAttachments", RMS_TowBar.getAllowMultipleAttachments)
end

---
function RMS_TowBar.registerFunctions(vehicleType)
    SpecializationUtil.registerFunction(vehicleType, "getHandsJointBreakForceFactor", RMS_TowBar.getHandsJointBreakForceFactor)
end

---
function RMS_TowBar.registerEventListeners(vehicleType)
    for _, name in ipairs({ "onLoad", "onLoadFinished", "onPreDelete", "onUpdate", "onPostAttach", "onPostDetach", "saveToXMLFile",
        "onReadStream", "onWriteStream" }) do
        SpecializationUtil.registerEventListener(vehicleType, name, RMS_TowBar)
    end
end

---
function RMS_TowBar:onLoad(savegame)
    local spec = self[RMS_TowBar.SPEC_TABLE_NAME]
    if savegame ~= nil and not savegame.resetVehicles then
        local key = savegame.key .. "." .. RMS_TowBar.SPEC_NAME
        local uniqueId = savegame.xmlFile:getValue(key .. "#holderUniqueId")
        local jointIndex = savegame.xmlFile:getValue(key .. "#jointIndex")
        local inputIndex = savegame.xmlFile:getValue(key .. "#inputJointIndex")
        if uniqueId ~= nil and jointIndex ~= nil and inputIndex ~= nil then
            spec.linkToLoad = { uniqueId = uniqueId, jointIndex = jointIndex, inputIndex = inputIndex }
        end
    end
end

---
function RMS_TowBar:onLoadFinished(savegame)
    local spec = self[RMS_TowBar.SPEC_TABLE_NAME]
    if self.isServer and spec.linkToLoad ~= nil then
        g_messageCenter:subscribe(MessageType.VEHICLE_LOADED, RMS_TowBar.onHolderLoaded, self)
        RMS_TowBar.onHolderLoaded(self, g_currentMission.vehicleSystem:getVehicleByUniqueId(spec.linkToLoad.uniqueId))
    end
end

---Holds the saved second eye again once the vehicle that held it exists
-- @param table? vehicle loaded vehicle
function RMS_TowBar:onHolderLoaded(vehicle)
    local spec = self[RMS_TowBar.SPEC_TABLE_NAME]
    local link = spec.linkToLoad
    if vehicle == nil or vehicle:getUniqueId() ~= link.uniqueId then
        return
    end
    spec.linkToLoad = nil
    g_messageCenter:unsubscribe(MessageType.VEHICLE_LOADED, self)
    if vehicle.getAttacherJointByJointDescIndex ~= nil and vehicle:getAttacherJointByJointDescIndex(link.jointIndex) ~= nil
        and self:getInputAttacherJointByJointDescIndex(link.inputIndex) ~= nil then
        RMS_TowBar.lock(self, vehicle, link.jointIndex, link.inputIndex, true)
    end
end

---
function RMS_TowBar:onPreDelete()
    RMS_TowBar.unlock(self, true)
end

---
function RMS_TowBar.onHolderPreDelete(vehicle)
    for bar in pairs(lockedBars) do
        if getSpec(bar).link.vehicle == vehicle then
            RMS_TowBar.unlock(bar, true)
        end
    end
end

---Tells whether a vehicle pulls: a player or a worker drives it with its engine running
-- @param table vehicle root vehicle
-- @return boolean isPulling true when it does
local function getIsPulling(vehicle)
    local isDriven = vehicle.getIsControlled ~= nil and vehicle:getIsControlled() or vehicle:getIsAIActive()
    return isDriven and vehicle.getIsMotorStarted ~= nil and vehicle:getIsMotorStarted()
end

---Tells whether RMS can tow a vehicle
-- @param table vehicle root vehicle
-- @return boolean canBeTowed true when RMS tracks it and it steers
local function getCanBeTowed(vehicle)
    return vehicle.spec_RealisticMechanicalSystems ~= nil and vehicle.getAISteeringSpeed ~= nil
end

---Returns the vehicle a bar held at both eyes tows: the one that does not pull while the other one does
-- @param table bar tow bar
-- @return table? vehicle towed root vehicle, nil when none
local function findTowedVehicle(bar)
    local link = getSpec(bar).link
    if link == nil or bar:getAttacherVehicle() == nil then
        return nil
    end
    local first, second = bar:getRootVehicle(), link.vehicle:getRootVehicle()
    local isFirstPulling = getIsPulling(first)
    if first == second or isFirstPulling == getIsPulling(second) then
        return nil
    end
    local towed = isFirstPulling and second or first
    return getCanBeTowed(towed) and towed or nil
end

---Updates the vehicle a bar tows and runs what starts or stops with it
-- @param table bar tow bar
local function updateTowedVehicle(bar)
    local spec = getSpec(bar)
    local towed = findTowedVehicle(bar)
    if towed ~= spec.towedVehicle then
        local previous = spec.towedVehicle
        spec.towedVehicle = towed
        if previous ~= nil then
            RMS_TowBar.onTowingChanged(previous)
        end
        if towed ~= nil then
            RMS_TowBar.onTowingChanged(towed)
        end
    end
end

---
function RMS_TowBar:getAdditionalComponentMass(superFunc, component)
    local additionalMass = superFunc(self, component)
    local spec = getSpec(self)
    if spec.link ~= nil and self:getAttacherVehicle() ~= nil then
        additionalMass = additionalMass + RMS_TowBar.TOWING_MASS - component.defaultMass
    end
    return additionalMass
end

---
function RMS_TowBar:getTotalMass(superFunc, onlyGivenVehicle)
    local mass = superFunc(self, onlyGivenVehicle)
    -- the physics mass of a held bar is not carried weight
    for _, component in ipairs(self.components) do
        mass = mass - (component.mass - component.defaultMass)
    end
    local towed = getSpec(self).towedVehicle
    if not onlyGivenVehicle and towed ~= nil and towed ~= self:getRootVehicle() then
        mass = mass + towed:getTotalMass()
    end
    return mass
end

---Returns the mass a vehicle tows through the second eye of a bar it holds
-- @param table vehicle vehicle
-- @return float mass towed mass (t)
function RMS_TowBar.getHolderTowedMass(vehicle)
    local mass = 0
    for bar in pairs(lockedBars) do
        local spec = getSpec(bar)
        if spec.link.vehicle == vehicle and spec.towedVehicle ~= nil and spec.towedVehicle == bar:getRootVehicle() then
            mass = mass + spec.towedVehicle:getTotalMass()
        end
    end
    return mass
end

---
function RMS_TowBar:getCanBePickedUp(superFunc, byPlayer)
    return getSpec(self).link == nil and self:getAttacherVehicle() == nil and superFunc(self, byPlayer)
end

---
function RMS_TowBar:getAllowMultipleAttachments(superFunc)
    return superFunc(self) or self:getAttacherVehicle() ~= nil and getSpec(self).link == nil
end

---
function RMS_TowBar:getHandsJointBreakForceFactor()
    return math.max(HandToolHands.MAXIMUM_PICKUP_MASS / self:getTotalMass(), 1)
end

---Holds the free eye of the bar in an attacher joint of another vehicle
-- @param table bar tow bar
-- @param table vehicle vehicle holding the eye
-- @param integer jointIndex attacher joint index of that vehicle
-- @param integer inputIndex eye index of the bar
-- @param boolean? noSmoothAttach true to hold the eye at once
-- @return boolean isLocked true when the eye is held
function RMS_TowBar.lock(bar, vehicle, jointIndex, inputIndex, noSmoothAttach)
    local spec = getSpec(bar)
    local joint = vehicle:getAttacherJointByJointDescIndex(jointIndex)
    if spec.link ~= nil or joint.jointIndex ~= 0 then
        return false
    end
    local link = { object = bar, jointDescIndex = jointIndex, inputJointDescIndex = inputIndex, vehicle = vehicle }
    vehicle:createAttachmentJoint(link, noSmoothAttach)
    -- out of physics the joint is created once both vehicles are added
    local holderRoot = g_currentMission:getNodeObject(joint.rootNode) or vehicle
    if joint.jointIndex == 0 and holderRoot.isAddedToPhysics and bar.isAddedToPhysics then
        return false
    end
    spec.link = link
    lockedBars[bar] = true
    bar:setMassDirty()
    bar:raiseActive()
    updateTowedVehicle(bar)
    vehicle:requestActionEventUpdate()
    if bar.isServer then
        g_server:broadcastEvent(RMS_TowBarEvent.new(bar, vehicle, jointIndex, inputIndex, true), nil, nil, bar)
    end
    return true
end

---Frees the second eye of the bar
-- @param table bar tow bar
-- @param boolean? noEventSend true not to tell the clients
-- @param boolean? isReleased true when a player frees it
function RMS_TowBar.unlock(bar, noEventSend, isReleased)
    pendingBars[bar] = nil
    local spec = getSpec(bar)
    local link = spec.link
    if link == nil then
        return
    end
    local vehicle = link.vehicle
    local autoAttach = vehicle.spec_autoAttachTrailers
    if isReleased and bar.isServer and autoAttach ~= nil then
        -- an automatic hitch waits for the freed eye to leave, as after a detach
        autoAttach.disallowAutoAttachUntilReset[bar:getUniqueId()] = { jointDescIndex = link.jointDescIndex, inputJointDescIndex = link.inputJointDescIndex }
    end
    local joint = vehicle:getAttacherJointByJointDescIndex(link.jointDescIndex)
    if bar.isServer then
        if joint.jointIndex ~= 0 then
            removeJoint(joint.jointIndex)
        end
        if not joint.enableCollision then
            local input = bar:getInputAttacherJointByJointDescIndex(link.inputJointDescIndex)
            for _, component in pairs(vehicle.components) do
                if component.node ~= joint.rootNodeBackup and not component.collideWithAttachables then
                    setPairCollision(component.node, input.rootNode, true)
                end
            end
        end
    end
    joint.jointIndex = 0
    lockedBars[bar] = nil
    spec.link = nil
    bar:setMassDirty()
    updateTowedVehicle(bar)
    vehicle:requestActionEventUpdate()
    bar:raiseActive()
    if bar.isServer and not noEventSend then
        g_server:broadcastEvent(RMS_TowBarEvent.new(bar, vehicle, link.jointDescIndex, link.inputJointDescIndex, false), nil, nil, bar)
    end
end

---Creates the joint of the second eye again after the bar or its holder came back into physics
-- @param table bar tow bar
local function rejoin(bar)
    local link = getSpec(bar).link
    if link ~= nil and link.vehicle:getAttacherJointByJointDescIndex(link.jointDescIndex).jointIndex == 0 then
        link.vehicle:createAttachmentJoint(link, true)
    end
end

---Marks the joint of the second eye gone as its bar or holder leaves physics
-- @param table bar tow bar
local function dropJoint(bar)
    local link = getSpec(bar).link
    if link ~= nil then
        link.vehicle:getAttacherJointByJointDescIndex(link.jointDescIndex).jointIndex = 0
    end
end

---
function RMS_TowBar.addToPhysics(bar, superFunc)
    if not superFunc(bar) then
        return false
    end
    if bar.isServer then
        rejoin(bar)
    end
    return true
end

---
function RMS_TowBar.removeFromPhysics(bar, superFunc)
    if bar.isServer then
        dropJoint(bar)
    end
    return superFunc(bar)
end

---
function RMS_TowBar.addHolderToPhysics(vehicle, nativeFunc, superFunc)
    if not nativeFunc(vehicle, superFunc) then
        return false
    end
    if vehicle.isServer then
        for bar in pairs(lockedBars) do
            if getSpec(bar).link.vehicle == vehicle then
                rejoin(bar)
            end
        end
    end
    return true
end

---
function RMS_TowBar.removeHolderFromPhysics(vehicle, nativeFunc, superFunc)
    if vehicle.isServer then
        for bar in pairs(lockedBars) do
            if getSpec(bar).link.vehicle == vehicle then
                dropJoint(bar)
            end
        end
    end
    return nativeFunc(vehicle, superFunc)
end

---
function RMS_TowBar:getIsInputAttacherActive(superFunc, inputAttacherJoint)
    local link = getSpec(self).link
    if link ~= nil and inputAttacherJoint == self:getInputAttacherJointByJointDescIndex(link.inputJointDescIndex)
        or self:getAttacherVehicle() ~= nil and inputAttacherJoint == self:getActiveInputAttacherJoint() then
        return false
    end
    return superFunc(self, inputAttacherJoint)
end

---Runs what a towed vehicle does as its towing starts or stops
-- @param table vehicle towed vehicle
function RMS_TowBar.onTowingChanged(vehicle)
    RMS_Drivetrain.refreshParkBrakePedal(vehicle)
    vehicle:requestActionEventUpdate()
end

---Tells whether a vehicle holds the second eye of a bar
-- @param table vehicle vehicle
-- @return boolean isHolding true when it holds one
local function getIsHoldingBar(vehicle)
    for bar in pairs(lockedBars) do
        if getSpec(bar).link.vehicle == vehicle then
            return true
        end
    end
    return false
end

---
function RMS_TowBar.isDetachAllowed(vehicle, superFunc)
    if getIsHoldingBar(vehicle) then
        return false, nil, false
    end
    return superFunc(vehicle)
end

---Registers the key freeing the second eye in the vehicle holding it, ahead of the attach key of the game
-- @param table vehicle root vehicle
function RMS_TowBar.registerActionEvents(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if RMS_TowBar.getHeldBar(vehicle) == nil then
        return
    end
    -- the game keeps one event per key and trigger, the release flank keeps both events apart
    local _, eventId = vehicle:addActionEvent(spec.towBarActionEvents, InputAction.ATTACH, vehicle, RMS_TowBar.onDetachAction, true, true, false, true, nil)
    if eventId ~= nil then
        g_inputBinding:setActionEventText(eventId, g_i18n:getText("action_detach"))
        g_inputBinding:setActionEventTextPriority(eventId, GS_PRIO_VERY_HIGH)
        RMS_TowBar.updateActionEvents(vehicle)
    end
end

---Tells whether the attach key of the game has nothing to attach or detach in a vehicle
-- @param table vehicle vehicle
-- @return boolean isIdle true when it has nothing to do
local function getIsAttachKeyIdle(vehicle)
    if vehicle.spec_attacherJoints.attachableInfo.attachable ~= nil then
        return false
    end
    local selected = vehicle:getSelectedVehicle()
    return selected == nil or selected == vehicle or selected.isDetachAllowed == nil or not selected:isDetachAllowed()
end

---Shows the key freeing the second eye while the attach key of the game has nothing to do
-- @param table vehicle root vehicle
function RMS_TowBar.updateActionEvents(vehicle)
    local event = vehicle.spec_RealisticMechanicalSystems.towBarActionEvents[InputAction.ATTACH]
    if event ~= nil then
        local isActive = getIsAttachKeyIdle(vehicle)
        g_inputBinding:setActionEventActive(event.actionEventId, isActive)
        g_inputBinding:setActionEventTextVisibility(event.actionEventId, isActive)
    end
end

---
function RMS_TowBar.onDetachAction(vehicle, actionName, inputValue)
    local bar = RMS_TowBar.getHeldBar(vehicle)
    if inputValue ~= 0 and bar ~= nil then
        RMS_TowBarEvent.sendUnlock(bar)
    end
end

---Narrows the joint of the second eye as the game does after attaching
-- @param table link link of the second eye
-- @param float dt time since the last frame (ms)
local function updateSmoothAttach(link, dt)
    local done = true
    for i = 1, 3 do
        local lastRot, lastTrans = link.attachingRotLimit[i], link.attachingTransLimit[i]
        link.attachingRotLimit[i] = math.max(0, lastRot - link.attachingRotLimitSpeed[i] * dt)
        link.attachingTransLimit[i] = math.max(0, lastTrans - link.attachingTransLimitSpeed[i] * dt)
        if link.attachingRotLimit[i] > 0 or link.attachingTransLimit[i] > 0 or lastRot > 0 or lastTrans > 0 then
            done = false
        end
    end
    link.attachingIsInProgress = not done
    -- trailer joints never lower, alpha has no effect
    local joint = link.vehicle:getAttacherJointByJointDescIndex(link.jointDescIndex)
    for i = 1, 3 do
        AttacherJoints.updateAttacherJointRotationLimit(link, joint, i, true, 1)
        AttacherJoints.updateAttacherJointTranslationLimit(link, joint, i, true, 1)
    end
end

---Steers a towed vehicle toward the eye the other vehicle holds
-- @param table vehicle towed vehicle
-- @param table bar tow bar
-- @param float dt time since the last frame (ms)
local function steerTowedVehicle(vehicle, bar, dt)
    local eyeIndex = bar:getActiveInputAttacherJointDescIndex()
    if vehicle == bar:getRootVehicle() then
        eyeIndex = getSpec(bar).link.inputJointDescIndex
    end
    local input = bar:getInputAttacherJointByJointDescIndex(eyeIndex)
    local lx, _, lz = localToLocal(input.node, vehicle.spec_wheels.steeringCenterNode, 0, 0, 0)
    local rotTime = 0
    if lx ~= 0 then
        rotTime = vehicle:getSteeringRotTimeByCurvature(2 * lx / (lx * lx + lz * lz))
    end
    local target = rotTime >= 0 and math.min(rotTime, vehicle.maxRotTime) or math.max(rotTime, vehicle.minRotTime)
    local step = dt * vehicle:getAISteeringSpeed()
    vehicle.rotatedTime = target > vehicle.rotatedTime and math.min(vehicle.rotatedTime + step, target) or math.max(vehicle.rotatedTime - step, target)
end

---
function RMS_TowBar:onUpdate(dt)
    if pendingBars[self] ~= nil then
        self:raiseActive()
        resolvePendingBars()
    end
    local spec = self[RMS_TowBar.SPEC_TABLE_NAME]
    local link = spec.link
    if link == nil then
        return
    end
    self:raiseActive()
    updateTowedVehicle(self)
    if self.isServer then
        if link.attachingIsInProgress then
            updateSmoothAttach(link, dt)
        end
        local towed = spec.towedVehicle
        if towed ~= nil then
            towed:raiseActive()
            steerTowedVehicle(towed, self, dt)
        end
    end
end

---Updates what changes as the first eye is held or freed
-- @param table bar tow bar
local function onFirstEyeChanged(bar)
    bar:setMassDirty()
    updateTowedVehicle(bar)
end

---
function RMS_TowBar:onPostAttach()
    onFirstEyeChanged(self)
end

---
function RMS_TowBar:onPostDetach()
    onFirstEyeChanged(self)
end

---
function RMS_TowBar:saveToXMLFile(xmlFile, key)
    local link = self[RMS_TowBar.SPEC_TABLE_NAME].link
    if link ~= nil then
        xmlFile:setValue(key .. "#holderUniqueId", link.vehicle:getUniqueId())
        xmlFile:setValue(key .. "#jointIndex", link.jointDescIndex)
        xmlFile:setValue(key .. "#inputJointIndex", link.inputJointDescIndex)
    end
end

---
function RMS_TowBar:onWriteStream(streamId, connection)
    local link = self[RMS_TowBar.SPEC_TABLE_NAME].link
    if streamWriteBool(streamId, link ~= nil) then
        NetworkUtil.writeNodeObject(streamId, link.vehicle)
        streamWriteUIntN(streamId, link.jointDescIndex, 7)
        streamWriteUIntN(streamId, link.inputJointDescIndex, 4)
    end
end

---
function RMS_TowBar:onReadStream(streamId, connection)
    if streamReadBool(streamId) then
        pendingBars[self] = { objectId = NetworkUtil.readNodeObjectId(streamId), jointIndex = streamReadUIntN(streamId, 7), inputIndex = streamReadUIntN(streamId, 4) }
        self:raiseActive()
    end
end

---
function RMS_TowBar.attachImplementFromInfo(vehicle, superFunc, info)
    local bar = info.attachable
    local spec = getSpec(bar)
    if spec == nil or bar:getAttacherVehicle() == nil then
        return RMS_Hitch.attachImplementFromInfo(vehicle, superFunc, info)
    end
    if info.attacherVehicle:getRootVehicle() == bar:getRootVehicle() then
        return false
    end
    return RMS_TowBar.lock(bar, info.attacherVehicle, info.attacherVehicleJointDescIndex, info.attachableJointDescIndex)
end
