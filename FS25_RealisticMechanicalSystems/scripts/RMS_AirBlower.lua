-- Copyright © 2026 Squallqt. All rights reserved.

---Air blower clearing the dust of a radiator and an air filter with the air of its hose
RMS_AirBlower = {}

local specName = "spec_" .. g_currentModName .. ".rmsAirBlower"
local modDirectory = g_currentModDirectory

RMS_AirBlower.WARNING_DURATION = 2200
RMS_AirBlower.DISTANCE_STEP = 0.05
RMS_AirBlower.MIN_DUST_DISTANCE = 0.1

local MS_PER_SECOND = 1000

---Returns the text key answering a blow at a machine, nil while there is dust to clear
-- @param table machineSpec RMS specialization of the machine
-- @return string? textKey l10n key of the answer
local function getAnswerKey(machineSpec)
    if not machineSpec.blowOutApplies then
        return "rms_blower_cleaning_not_require"
    elseif machineSpec.radiatorDirt > 0 or RMS_Consumables.getAirFilterLooseDust(machineSpec) > 0 then
        return nil
    elseif RMS_Consumables.getIsAirFilterWornOut(machineSpec) then
        return "rms_blower_filter_requires_maintenance"
    end
    return "rms_blower_already_clean"
end

---Shows the answer of a blow at a machine
-- @param table machine machine
-- @param string textKey l10n key of the answer
local function showAnswer(machine, textKey)
    local hours = textKey == "rms_blower_filter_requires_maintenance" and RMS_Utils.formatAirFilterServiceHours(machine) or nil
    g_currentMission:showBlinkingWarning(string.format(g_i18n:getText(textKey), machine:getFullName(), hours), RMS_AirBlower.WARNING_DURATION)
end

---Moves the dust to the machine blown at
-- @param table spec blower specialization
-- @param float distance distance to the machine (m)
local function placeDust(spec, distance)
    local reach = math.max(distance, RMS_AirBlower.MIN_DUST_DISTANCE)
    setTranslation(spec.dustRoot, spec.dustBase[1] + spec.dustDirection[1] * reach, spec.dustBase[2] + spec.dustDirection[2] * reach,
        spec.dustBase[3] + spec.dustDirection[3] * reach)
end

---Stops the dust and brings it back to the nozzle
-- @param table spec blower specialization
local function stopDust(spec)
    if spec.dust ~= nil then
        ParticleUtil.setEmittingState(spec.dust, false)
        setTranslation(spec.dustRoot, unpack(spec.dustBase))
    end
end

---Shows a warning to the local player
-- @param string textKey l10n key of the warning
local function warn(textKey)
    g_currentMission:showBlinkingWarning(g_i18n:getText(textKey), RMS_AirBlower.WARNING_DURATION)
end

---Sends what the blower does through the server to every player once it changed, its hose left where it hangs
-- @param table blower air blower
-- @param boolean isBlowing true while the blower blows
-- @param table? target machine blown at
-- @param float distance distance to the machine (m)
local function share(blower, isBlowing, target, distance)
    local spec = blower[specName]
    if isBlowing ~= spec.isBlowing or target ~= spec.target or math.abs(distance - spec.distance) >= RMS_AirBlower.DISTANCE_STEP then
        RMS_AirBlowerEvent.send(blower, isBlowing, target, distance, spec.line.source, spec.line.outletIndex)
    end
end

---Offers what the key does: the hose plugged or taken off at the outlet looked at, else the air blown while it is held
-- @param table spec blower specialization
-- @param table player player carrying the blower
-- @param float dt time since the last frame (ms)
local function offer(spec, player, dt)
    local textKey = not spec.isBlowing and spec.line:getOffer(player, dt) or "rms_blower_action_short"
    g_inputBinding:setActionEventText(spec.eventId, g_i18n:getText(textKey))
    RMS_HeldKeys.set(InputAction.ACTIVATE_HANDTOOL, textKey == "rms_blower_action_short")
end

---Stops the blower once it has no more air, its hose past its end or the engine of the tractor off
-- @param table blower air blower
local function followAir(blower)
    local spec = blower[specName]
    local refusal = spec.isBlowing and spec.line:getRefusal() or nil
    if spec.line.source ~= nil and spec.line:follow() then
        RMS_AirBlowerEvent.send(blower, false, nil, 0)
    elseif refusal ~= nil then
        warn(refusal)
        share(blower, false, nil, 0)
    end
end

---Takes the air of a blow from the tank its hose hangs from, on the server
-- @param table line air line of the blower
-- @param float dt time since the last frame (ms)
local function drawAir(line, dt)
    local source = line.source
    if source ~= nil and source.drawRMSAir ~= nil and not source.isDeleted then
        source:drawRMSAir(RMS_TyrePressure.getRate(1, RMS_Config.UPKEEP.BLOWER_FLOW) * dt / MS_PER_SECOND, 0)
    end
end

---
function RMS_AirBlower.prerequisitesPresent(specializations)
    return true
end

---
function RMS_AirBlower.registerFunctions(handToolType)
    SpecializationUtil.registerFunction(handToolType, "setRMSAirBlowerState", RMS_AirBlower.setRMSAirBlowerState)
end

---
function RMS_AirBlower.registerEventListeners(handToolType)
    for _, name in ipairs({ "onLoad", "onDelete", "onUpdate", "onWriteStream", "onReadStream", "onHeldEnd",
        "onCarryingPlayerEnteredVehicle", "onRegisterActionEvents" }) do
        SpecializationUtil.registerEventListener(handToolType, name, RMS_AirBlower)
    end
end

---
function RMS_AirBlower:onLoad(xmlFile, baseDirectory)
    local spec = self[specName]
    spec.raycastNode = I3DUtil.indexToObject(self.components, "raycastNode", self.i3dMappings)
    spec.line = RMS_AirLine.new(self, I3DUtil.indexToObject(self.components, "hoseCoupler", self.i3dMappings), nil, spec.raycastNode)
    spec.isBlowing, spec.target, spec.distance = false, nil, 0

    if self.isClient then
        local soundsFile = loadXMLFile("rmsAirBlowerSounds", modDirectory .. "sounds/rms_sounds.xml")
        spec.blowSample = g_soundManager:loadSampleFromXML(soundsFile, "sounds", "blowerMotor", modDirectory, self.components, 0,
            AudioGroup.VEHICLE, self.i3dMappings, self)
        spec.resistanceSample = g_soundManager:loadSampleFromXML(soundsFile, "sounds", "blowerAirflow", modDirectory,
            self.components, 0, AudioGroup.VEHICLE, self.i3dMappings, self)
        delete(soundsFile)

        local emitter = I3DUtil.indexToObject(self.components, "dustOutlet", self.i3dMappings)
        spec.dustRoot = getParent(emitter)
        spec.dustBase = { getTranslation(spec.dustRoot) }
        spec.dustDirection = { localDirectionToLocal(spec.dustRoot, getParent(spec.dustRoot), 0, 0, -1) }
        spec.dust = ParticleUtil.copyParticleSystem(nil, nil, g_particleSystemManager:getParticleSystem("wheel_dust"), emitter)
        stopDust(spec)
    end
end

---
function RMS_AirBlower:onDelete()
    local spec = self[specName]
    if spec.line ~= nil then
        spec.line:delete()
    end
    if self.isClient then
        g_soundManager:deleteSamples({ spec.blowSample, spec.resistanceSample })
        if spec.dust ~= nil then
            ParticleUtil.deleteParticleSystem(spec.dust)
        end
    end
end

---
function RMS_AirBlower:onWriteStream(streamId, connection)
    local spec = self[specName]
    RMS_AirBlowerEvent.writeState(streamId, spec.isBlowing, spec.target, spec.distance, spec.line.source, spec.line.outletIndex)
end

---
function RMS_AirBlower:onReadStream(streamId, connection)
    RMS_AirBlowerEvent.readState(streamId, self, function(...)
        self:setRMSAirBlowerState(...)
    end)
end

---Keeps what the blower does, its hose hanging from the source
-- @param boolean isBlowing true while the blower blows
-- @param table? target machine blown at
-- @param float distance distance to the machine (m)
-- @param table? source vehicle the hose hangs from, nil without a hose
-- @param integer? outletIndex index of its outlet
function RMS_AirBlower:setRMSAirBlowerState(isBlowing, target, distance, source, outletIndex)
    local spec = self[specName]
    spec.line:plug(source, outletIndex)
    spec.isBlowing, spec.target, spec.distance = isBlowing, target, distance
    if target == nil then
        spec.answer = nil
    end
    if self.isClient then
        RMS_SoundManager.setSamplePlaying(spec.blowSample, isBlowing)
        RMS_SoundManager.setSamplePlaying(spec.resistanceSample, target ~= nil)
        if target == nil then
            stopDust(spec)
        end
    end
end

---
function RMS_AirBlower:onRegisterActionEvents()
    if not self:getIsActiveForInput(true) then
        return
    end

    local _, eventId = self:addActionEvent(InputAction.ACTIVATE_HANDTOOL, self, RMS_AirBlower.onAction, true, true, false, true, nil)
    g_inputBinding:setActionEventTextPriority(eventId, GS_PRIO_VERY_HIGH)
    self[specName].eventId = eventId
end

---Plugs the hose on the outlet looked at or takes it off, else blows while the key is held or says why it does not
-- @param string actionName input action
-- @param float inputValue input value
function RMS_AirBlower:onAction(actionName, inputValue)
    local spec = self[specName]
    if inputValue == 0 then
        share(self, false, nil, 0)
        return
    end

    local source, outletIndex = spec.line:findOutlet(RMS_Utils.getLocalCarrier(self))
    if source ~= nil then
        if spec.line:getIsPlugged(source, outletIndex) then
            source, outletIndex = nil, nil
        end
        RMS_AirBlowerEvent.send(self, false, nil, 0, source, outletIndex)
        return
    end

    local refusal = spec.line:getRefusal()
    if refusal ~= nil then
        warn(refusal)
        return
    end
    local machine, distance = RMS_Utils.raycastMachine(spec.raycastNode)
    share(self, true, machine, distance or 0)
    if machine == nil then
        warn("rms_blower_no_vehicle")
    end
end

---Stops a blower and takes its hose off, after the states it still waits for
-- @param table blower air blower
local function putAway(blower)
    RMS_Utils.applyOnceLoaded(blower, {}, function()
        blower:setRMSAirBlowerState(false, nil, 0)
    end)
end

---
function RMS_AirBlower:onHeldEnd()
    if RMS_Utils.getLocalCarrier(self) ~= nil then
        RMS_HeldKeys.set(InputAction.ACTIVATE_HANDTOOL, false)
    end
    putAway(self)
end

---
function RMS_AirBlower:onCarryingPlayerEnteredVehicle()
    putAway(self)
end

---
function RMS_AirBlower:onUpdate(dt)
    local spec, player = self[specName], RMS_Utils.getLocalCarrier(self)
    local isLocal = player ~= nil and self:getIsHeld()
    if isLocal then
        followAir(self)
        offer(spec, player, dt)
    end
    if self.isClient then
        spec.line:update()
    end
    if not spec.isBlowing then
        return
    end

    local machine, distance = spec.target, spec.distance
    if isLocal then
        machine, distance = RMS_Utils.raycastMachine(spec.raycastNode)
        share(self, true, machine, distance or 0)
    end
    if self.isServer then
        drawAir(spec.line, dt)
    end
    if machine == nil then
        return
    end

    local machineSpec = machine.spec_RealisticMechanicalSystems
    local textKey = getAnswerKey(machineSpec)
    local answer = textKey ~= nil and { machine, textKey } or nil
    if isLocal and answer ~= nil and (spec.answer == nil or spec.answer[1] ~= machine or spec.answer[2] ~= textKey) then
        showAnswer(machine, textKey)
    end
    spec.answer = answer

    if self.isServer and machineSpec.blowOutApplies then
        machine:cleanRadiatorAndAirFilter(dt)
    end

    if self.isClient then
        local clogging = machineSpec.airFilterDirt + machineSpec.radiatorDirt
        if RMS_Consumables.getAirFilterLooseDust(machineSpec) > 0 or machineSpec.radiatorDirt > 0 then
            placeDust(spec, distance)
            ParticleUtil.setEmitCountScale(spec.dust, math.max(clogging / 20, 0.01))
            ParticleUtil.setParticleLifespan(spec.dust, math.clamp(clogging * 1200, 600, 1200))
            ParticleUtil.setEmittingState(spec.dust, true)
        else
            stopDust(spec)
        end
    end
end
