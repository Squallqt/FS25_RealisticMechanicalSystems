-- Copyright © 2026 Squallqt. All rights reserved.

---Vehicle breakdown effects
RMS_Breakdowns = {}

local BRAKE_SOUND_SPEED_THRESHOLD = 15
local RPM_CAP_RAMP = 50 -- rpm under a speed cap where the torque falls to zero

source(g_currentModDirectory .. "scripts/core/BreakdownRegistry.lua")


RMS_Breakdowns.EFFECT_HANDLERS = {}

---Returns the text describing a stage on a vehicle
-- @param table vehicle vehicle
-- @param table stage stage of the breakdown
-- @param table breakdown state of the breakdown
-- @param table definition definition of the breakdown
-- @return string description l10n key
function RMS_Breakdowns.getStageDescription(vehicle, stage, breakdown, definition)
    local variant = RMS_Utils.getBreakdownNameVariant(vehicle, definition)
    local variantDescription = variant ~= nil and stage.variantDescriptions[variant] or nil
    if type(variantDescription) == "table" then
        return variantDescription[breakdown.branch]
    elseif variantDescription ~= nil then
        return variantDescription
    end
    if stage.electricDescription ~= nil and vehicle.spec_RealisticMechanicalSystems.isElectricMachine then
        return stage.electricDescription
    end
    if stage.branchDescriptions ~= nil and stage.branchDescriptions[breakdown.branch] ~= nil then
        return stage.branchDescriptions[breakdown.branch]
    end
    return stage.description
end

---Starts the update an effect runs each step, applied again keeping its first one
-- @param table vehicle vehicle
-- @param string effectKey effect
-- @param function update update run each step
local function startFrameUpdate(vehicle, effectKey, update)
    local updates = vehicle.spec_RealisticMechanicalSystems.frameUpdates
    updates[effectKey] = updates[effectKey] or update
end

---Returns what an effect has under way, kept through a recalculation
-- @param table vehicle vehicle
-- @param string effectKey effect
-- @return table state status and timer of its event, then its own fields
function RMS_Breakdowns.getEffectState(vehicle, effectKey)
    local states = vehicle.spec_RealisticMechanicalSystems.effectStates
    states[effectKey] = states[effectKey] or { status = "IDLE", timer = 0 }
    return states[effectKey]
end

local getEffectState = RMS_Breakdowns.getEffectState

---Returns the RMS state of a machine, nil while it still loads
-- @param table vehicle vehicle
-- @return table? spec RMS specialization of the vehicle
function RMS_Breakdowns.getLoadedSpec(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    return spec ~= nil and spec.faultEffects ~= nil and spec or nil
end

local getLoadedSpec = RMS_Breakdowns.getLoadedSpec

---Stops the update of an effect and drops what it had under way
-- @param table vehicle vehicle
-- @param string effectKey effect
local function stopFrameUpdate(vehicle, effectKey)
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.frameUpdates[effectKey] = nil
    spec.effectStates[effectKey] = nil
end

---Warns the driver of the machine, nobody else
-- @param table vehicle vehicle
-- @param string textKey l10n key
-- @param integer duration duration (ms)
function RMS_Breakdowns.showWarning(vehicle, textKey, duration)
    if vehicle:getIsActiveForInput(true) then
        g_currentMission:showBlinkingWarning(g_i18n:getText(textKey), duration)
    end
end

local showWarning = RMS_Breakdowns.showWarning

-- power splitting four and six cylinder tractors, in hp
local STARTER_SIX_CYLINDER_HP = 150
-- catch sound of each family: its catch and its end, in ms
local STARTER_CATCHES = {
    Car = { catch = 237, length = 1031 },
    Tractor4 = { catch = 65, length = 716 },
    Tractor6 = { catch = 717, length = 1120 },
    Heavy = { catch = 311, length = 1418 }
}
-- fade from the starter loop into the catch sound, in ms
local STARTER_JOIN = 30

---Returns the starter family of a machine, by store category and power
-- @param table vehicle vehicle
-- @return string family Car, Tractor4, Tractor6 or Heavy
function RMS_Breakdowns.getStarterFamily(vehicle)
    local category = RMS_Drivetrain.getMainCategory(vehicle) or ""
    if category == "CARS" then
        return "Car"
    elseif category == "TRUCKS" or category:sub(-10) == "HARVESTERS" then
        return "Heavy"
    elseif category == "TRACTORSS" then
        return "Tractor4"
    end

    local isSmall = RMS_Fluids.getEnginePower(vehicle) <= STARTER_SIX_CYLINDER_HP
    if category == "TRACTORSM" or category == "TRACTORSL" then
        return isSmall and "Tractor4" or "Tractor6"
    end
    return isSmall and "Tractor4" or "Heavy"
end

---Returns the time from the catch to the engine start
-- @param table vehicle vehicle
-- @return integer delay catch in the catch sound of its family (ms)
function RMS_Breakdowns.getStarterCatchDelay(vehicle)
    return STARTER_CATCHES[RMS_Breakdowns.getStarterFamily(vehicle)].catch
end

---Returns the run up from the engine start to the idle
-- @param table vehicle vehicle
-- @return integer runUp run up (ms)
function RMS_Breakdowns.getStarterRunUp(vehicle)
    local catch = STARTER_CATCHES[RMS_Breakdowns.getStarterFamily(vehicle)]
    return catch.length - catch.catch
end

---Shares the volume of the engine sounds and of the catch sound
-- @param table vehicle vehicle
-- @param float progress 0 at the engine start, 1 once the engine sounds alone
local function setStarterHandover(vehicle, progress)
    local engineShare = math.sin(progress * math.pi / 2)
    for _, sample in ipairs(vehicle.spec_motorized.motorSamples) do
        RMS_SoundManager.setSampleVolumeOffset(sample, RMS_SoundManager.getSampleVolume(sample) * (engineShare - 1))
    end
    local catchSample = vehicle.spec_RealisticMechanicalSystems.samples.starterCatch
    RMS_SoundManager.setSampleVolumeOffset(catchSample, RMS_SoundManager.getSampleVolume(catchSample) * (math.cos(progress * math.pi / 2) - 1))
end

---Turns the starter of a hard start, then plays its catch
-- @param table vehicle vehicle
-- @param float dt time since the last frame (ms)
function RMS_Breakdowns.updateStarter(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not vehicle.isClient or spec.isElectricMachine then
        return
    end

    if spec.starterHandover ~= nil then
        spec.starterHandover = spec.starterHandover + dt
        local progress = math.min(spec.starterHandover / RMS_Breakdowns.getStarterRunUp(vehicle), 1)
        setStarterHandover(vehicle, progress)
        if progress >= 1 then
            RMS_SoundManager.setSampleVolumeOffset(spec.samples.starterCatch, 0)
            spec.starterHandover = nil
        end
    end

    local samples = spec.samples
    local state = spec.startState
    local crankSpeed = state == RMS_Start.STATE.CRANKING and RMS_Electrical.getCrankingSpeed(vehicle) or 0
    if state == RMS_Start.STATE.CATCHING and spec.isStarterTurning then
        -- loop first: stopping the engagement alone starts the queued loop
        RMS_SoundManager.stopSample(samples.starter, 0, STARTER_JOIN)
        RMS_SoundManager.stopSample(samples.starterIntro, 0, STARTER_JOIN)
        RMS_SoundManager.setSampleVolumeOffset(samples.starterCatch, 0)
        RMS_SoundManager.playSample(samples.starterCatch)
        spec.isStarterTurning = nil
        spec.isStarterCatching = true
    elseif crankSpeed > 0 then
        RMS_SoundManager.setSamplePitchOffset(samples.starterIntro, crankSpeed - 1)
        RMS_SoundManager.setSamplePitchOffset(samples.starter, crankSpeed - 1)
        if not spec.isStarterTurning then
            -- the engagement of the recording, the game chaining its loop
            RMS_SoundManager.playSample(samples.starterIntro)
            RMS_SoundManager.playSample(samples.starter, samples.starterIntro)
            spec.isStarterTurning = true
        end
    elseif spec.isStarterTurning then
        RMS_SoundManager.stopSample(samples.starter, 0, 0)
        RMS_SoundManager.stopSample(samples.starterIntro, 0, 0)
        spec.isStarterTurning = nil
    end
end

---Hands the catch over to the engine sounds, past their start recordings
-- @param table vehicle vehicle
function RMS_Breakdowns.onStarterCaught(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not spec.isStarterCatching then
        return
    end
    spec.isStarterCatching = nil
    local motorized = vehicle.spec_motorized
    RMS_SoundManager.stopSample(motorized.samples.motorStart, 0, 0)
    -- silent before they play: the game applies an offset some frames later
    spec.starterHandover = 0
    setStarterHandover(vehicle, 0)
    for _, sample in ipairs(motorized.motorSamples) do
        RMS_SoundManager.playSampleFrom(sample, RMS_SoundManager.getSampleStartDuration(sample))
    end
end

---Stops an engine running or starting, which the game never does when it may not run
-- @param table vehicle vehicle
local function stopRunningEngine(vehicle)
    local motorState = vehicle:getMotorState()
    if motorState == MotorState.ON or motorState == MotorState.STARTING then
        vehicle:stopMotor()
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.ENGINE_FAILURE_SYMPTOM = {
    apply = function(vehicle) startFrameUpdate(vehicle, "ENGINE_FAILURE_SYMPTOM", stopRunningEngine) end,
    remove = function(vehicle) stopFrameUpdate(vehicle, "ENGINE_FAILURE_SYMPTOM") end
}

-- read by the start sequence, listed for their side notifications
RMS_Breakdowns.EFFECT_HANDLERS.ENGINE_HARD_START_CHANGE = {}
RMS_Breakdowns.EFFECT_HANDLERS.GLOW_PLUG_HARD_START_CHANGE = {}

RMS_Breakdowns.EFFECT_HANDLERS.LIGHTS_FAILURE_SYMPTOM = {
    apply = function(vehicle)
        if RMS_Electrical.getIsUnpowered(vehicle) then
            RMS_Electrical.switchOffAllLights(vehicle, not vehicle.isServer)
        end
    end
}

local LIGHT_CIRCUITS = {
    LOW_BEAM_FAILURE = "LIGHT_TYPE_DEFAULT",
    HIGH_BEAM_FAILURE = "LIGHT_TYPE_HIGHBEAM",
    FRONT_WORK_LIGHTS_FAILURE = "LIGHT_TYPE_WORK_FRONT",
    REAR_WORK_LIGHTS_FAILURE = "LIGHT_TYPE_WORK_BACK"
}

---Tells whether one of the lights carries a light type and is mounted
-- @param table vehicle vehicle
-- @param table lights lights
-- @param integer lightType light type
-- @return boolean holdsType true when one does
local function getHoldsLightType(vehicle, lights, lightType)
    for _, light in ipairs(lights) do
        for _, lampLightType in ipairs(light.lightTypes or {}) do
            if lampLightType == lightType and RMS_Electrical.getIsLampMounted(vehicle, light.node) then
                return true
            end
        end
    end
    return false
end

---Tells whether the machine carries a lamp of a light type
-- @param table vehicle vehicle
-- @param integer lightType light type
-- @return boolean carriesType true when it carries one
local function getCarriesLightType(vehicle, lightType)
    local spec = vehicle.spec_lights
    if spec == nil then
        return false
    end
    for _, lights in pairs(spec.staticLights) do
        if getHoldsLightType(vehicle, lights, lightType) then
            return true
        end
    end
    for _, profile in pairs(spec.realLights) do
        for _, lights in pairs(profile) do
            if getHoldsLightType(vehicle, lights, lightType) then
                return true
            end
        end
    end
    return false
end

for effectKey, lightTypeName in pairs(LIGHT_CIRCUITS) do
    RMS_Breakdowns.EFFECT_HANDLERS[effectKey] = {
        -- the same mask set again puts the failed circuit out
        apply = function(vehicle) vehicle:setLightsTypesMask(vehicle:getLightsTypesMask(), true, true) end,
        getIsCarried = function(vehicle) return getCarriesLightType(vehicle, Lights[lightTypeName]) end
    }
end

RMS_Breakdowns.EFFECT_HANDLERS.BEACON_LIGHTS_FAILURE = {
    apply = function(vehicle)
        if vehicle:getBeaconLightsVisibility() then
            vehicle:setBeaconLightsVisibility(false, true, true)
        end
    end,

    getIsCarried = function(vehicle) return RMS_Electrical.getMountedBeaconCount(vehicle) > 0 end
}

RMS_Breakdowns.EFFECT_HANDLERS.TURN_LIGHTS_FAILURE = {
    apply = function(vehicle)
        if vehicle:getTurnLightState() ~= Lights.TURNLIGHT_OFF then
            vehicle:setTurnLightState(Lights.TURNLIGHT_OFF, true, true)
        end
    end,

    getIsCarried = RMS_Electrical.getCarriesTurnLights
}

---Tells whether the machine carries the lamps of a light circuit
-- @param table vehicle vehicle
-- @param string effectKey effect of the circuit failure
-- @return boolean carriesCircuit true when it carries them
function RMS_Breakdowns.getCarriesLightCircuit(vehicle, effectKey)
    return RMS_Breakdowns.EFFECT_HANDLERS[effectKey].getIsCarried(vehicle)
end

---Tells whether a light circuit is switched on
-- @param table vehicle vehicle
-- @param string effectKey effect of the circuit failure
-- @return boolean isOn true when switched on
function RMS_Breakdowns.getIsLightCircuitLit(vehicle, effectKey)
    local lightTypeName = LIGHT_CIRCUITS[effectKey]
    if lightTypeName ~= nil then
        return bit32.band(vehicle:getLightsTypesMask(), 2 ^ Lights[lightTypeName]) ~= 0
    elseif effectKey == "BEACON_LIGHTS_FAILURE" then
        return vehicle:getBeaconLightsVisibility()
    end
    return vehicle:getTurnLightState() ~= Lights.TURNLIGHT_OFF
end

---Returns a state of the root vehicle once it has loaded
-- @param table vehicle vehicle
-- @param function getState reads the state of a vehicle
-- @return any state state, false while the root vehicle loads
local function getRootState(vehicle, getState)
    local rootVehicle = vehicle:getRootVehicle()
    return getLoadedSpec(rootVehicle) ~= nil and getState(rootVehicle)
end

---Tells whether the root vehicle has no current for its lamps
-- @param table vehicle vehicle
-- @return boolean isUnpowered true without current
local function getIsUnpowered(vehicle)
    return getRootState(vehicle, RMS_Electrical.getIsUnpowered)
end

-- the light types that draw current: road, rear work and front work
local DRAWING_LIGHTS = 7

---Returns the breakdown effects the lights of a vehicle follow, its root vehicle's
-- @param table vehicle vehicle
-- @return table effects effects by key
local function getLightEffects(vehicle)
    local spec = vehicle:getRootVehicle().spec_RealisticMechanicalSystems
    return spec ~= nil and spec.faultEffects or {}
end

---Returns the lights left of those asked for: every failed circuit out, all of them without current
-- @param table vehicle vehicle
-- @param integer lightsTypesMask light types mask asked for
-- @return integer mask light types mask
local function getWorkingLights(vehicle, lightsTypesMask)
    if getRootState(vehicle, RMS_Electrical.getKeepsLightsOff) then
        return 0
    end
    local mask, effects = lightsTypesMask, getLightEffects(vehicle)
    for effectKey, lightTypeName in pairs(LIGHT_CIRCUITS) do
        if effects[effectKey] ~= nil then
            mask = bit32.band(mask, bit32.bnot(2 ^ Lights[lightTypeName]))
        end
    end
    return mask
end

---Tells whether the beacon lights work
-- @param table vehicle vehicle
-- @return boolean isWorking false as the lights, or without their circuit
local function getIsBeaconWorking(vehicle)
    return getLightEffects(vehicle).BEACON_LIGHTS_FAILURE == nil and not getRootState(vehicle, RMS_Electrical.getKeepsLightsOff)
end

---Returns the turn lights left of those asked for, off without their circuit or current
-- @param table vehicle vehicle
-- @param integer state one of the constants Lights.TURNLIGHT_*
-- @return integer state one of the constants Lights.TURNLIGHT_*
local function getWorkingTurnLight(vehicle, state)
    if getLightEffects(vehicle).TURN_LIGHTS_FAILURE ~= nil or getIsUnpowered(vehicle)
        or state ~= Lights.TURNLIGHT_HAZARD and getRootState(vehicle, RMS_Electrical.getKeepsLightsOff) then
        return Lights.TURNLIGHT_OFF
    end
    return state
end

---
function RMS_Breakdowns.setLightsTypesMask(self, superFunc, lightsTypesMask, force, noEventSend)
    local current = self:getLightsTypesMask()
    if current == 0 and getRootState(self, RMS_Electrical.getKeepsLightsOff) then
        return
    end
    local mask = getWorkingLights(self, lightsTypesMask)
    -- the game adds its own types to the mask, and a worker asks for the same lights at every update
    if bit32.band(mask, self.spec_lights.maxLightStateMask, DRAWING_LIGHTS) ~= bit32.band(current, DRAWING_LIGHTS) then
        RMS_Main.settleVehicle(self)
        mask = getWorkingLights(self, lightsTypesMask)
    end
    superFunc(self, mask, force, noEventSend)
end

---
function RMS_Breakdowns.setBeaconLightsVisibility(self, superFunc, visibility, force, noEventSend)
    local isVisible = visibility and getIsBeaconWorking(self)
    if isVisible ~= self:getBeaconLightsVisibility() then
        RMS_Main.settleVehicle(self)
        isVisible = visibility and getIsBeaconWorking(self)
    end
    superFunc(self, isVisible, force, noEventSend)
end

---
function RMS_Breakdowns.setTurnLightState(self, superFunc, state, force, noEventSend)
    local workingState = getWorkingTurnLight(self, state)
    if workingState ~= self:getTurnLightState() then
        RMS_Main.settleVehicle(self)
        workingState = getWorkingTurnLight(self, state)
    end
    superFunc(self, workingState, force, noEventSend)
end

---Puts the lamps out without current, the driver sitting in or not
-- @param table self vehicle
-- @param function superFunc original function
-- @param boolean onlyPowered argument of the game's function
-- @return boolean isActive true when the lamps may light
function RMS_Breakdowns.getIsActiveForLights(self, superFunc, onlyPowered)
    return not getIsUnpowered(self) and superFunc(self, onlyPowered)
end

---Tells whether a wheel has its physics shape
-- @param table? wheel wheel
-- @return boolean isShaped true with its shape
local function getHasWheelShape(wheel)
    return wheel ~= nil and wheel.physics.wheelShape ~= 0
end

-- a right wheel has isLeft false or lies at a positive x of the root
local SEIZED_WHEEL_CHOICES = {
    function(wheel, x) return (not wheel.isLeft or x > 0) and wheel.physics.brakeFactor > 0 end,
    function(wheel, x) return not wheel.isLeft or x > 0 end,
    function(wheel) return wheel.physics.brakeFactor > 0 end,
    function() return true end
}

---Returns the foremost wheel of those a choice keeps
-- @param table vehicle vehicle
-- @param function getIsChoice tells whether it keeps a wheel
-- @return integer? index index of the wheel, nil without one
local function getForemostWheelIndex(vehicle, getIsChoice)
    local foremost, foremostZ = nil, -math.huge
    for index, wheel in ipairs(vehicle.spec_wheels.wheels) do
        if getHasWheelShape(wheel) then
            local x, _, z = localToLocal(wheel.driveNode, vehicle.components[1].node, 0, 0, 0)
            if z > foremostZ and getIsChoice(wheel, x) then
                foremost, foremostZ = index, z
            end
        end
    end
    return foremost
end

---Returns the wheel a seizure locks: the foremost of the first choice any wheel meets
-- @param table vehicle vehicle
-- @return table? wheel wheel, nil without a wheel shape
local function getSeizedWheel(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local wheels = vehicle.spec_wheels.wheels
    if not getHasWheelShape(wheels[spec.seizedWheelIndex]) then
        spec.seizedWheelIndex = nil
        for _, getIsChoice in ipairs(SEIZED_WHEEL_CHOICES) do
            spec.seizedWheelIndex = spec.seizedWheelIndex or getForemostWheelIndex(vehicle, getIsChoice)
        end
    end
    return wheels[spec.seizedWheelIndex]
end

RMS_Breakdowns.EFFECT_HANDLERS.BRAKE_FORCE_CHANGE = {
    remove = function(vehicle) stopFrameUpdate(vehicle, "BRAKE_FORCE_CHANGE") end
}

---Refreshes the steering faults
-- @param table vehicle vehicle
local function refreshSteeringFaults(vehicle) RMS_Steering.refreshFaults(vehicle) end

for _, effectKey in ipairs({ "STEERING_STATIC_BIAS_SYMPTOM", "BRAKE_PULL_SYMPTOM", "STEERING_PLAY_SYMPTOM", "STEERING_WHEEL_FREE_SYMPTOM" }) do
    RMS_Breakdowns.EFFECT_HANDLERS[effectKey] = { apply = refreshSteeringFaults, remove = refreshSteeringFaults }
end

RMS_Breakdowns.EFFECT_HANDLERS.WHEEL_SEIZURE_SYMPTOM = {
    remove = function(vehicle) vehicle.spec_RealisticMechanicalSystems.seizedWheelIndex = nil end
}

local MISFIRE_SOUND_DIP = 0.6

---Dips the engine sounds on each misfire while the engine coughs
-- @param table vehicle vehicle
-- @param table cough state of the cough
-- @param float dt time of the step (ms)
local function updateMisfireSound(vehicle, cough, dt)
    local dip = 0
    if cough.status == "CHOKING" then
        -- Four-stroke firing frequency: one cycle per two revolutions
        cough.misfireCycles = (cough.misfireCycles or 0) + dt * vehicle:getMotor():getLastModulatedMotorRpm() / 120000
        if cough.misfireCycles >= 1 then
            cough.misfireCycles = cough.misfireCycles % 1
            dip = MISFIRE_SOUND_DIP
        end
    end
    -- the engine sounds fading in after a hard start keep their own volume
    if vehicle.spec_RealisticMechanicalSystems.starterHandover ~= nil then
        return
    end
    for _, sample in ipairs(vehicle.spec_motorized.motorSamples) do
        RMS_SoundManager.setSampleVolumeOffset(sample, -dip * sample.current.volume * sample.volumeScale)
    end
end

---Starts a cough of the engine
-- @param table cough state of the cough
function RMS_Breakdowns.startEngineCough(cough)
    cough.status, cough.timer = "CHOKING", 0
end

---Runs the coughs of a hesitating engine, parameters {duration in ms, motorLoad, amplitude}
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateEngineCough(vehicle, dt)
    local effect = vehicle.spec_RealisticMechanicalSystems.faultEffects.ENGINE_HESITATION_ODDS
    local cough = getEffectState(vehicle, "ENGINE_HESITATION_ODDS")
    if vehicle.isClient then
        updateMisfireSound(vehicle, cough, dt)
    end

    if cough.status == "CHOKING" then
        cough.timer = cough.timer + dt
        if cough.timer > effect.parameters.duration then
            cough.status, cough.timer = "IDLE", 0
        end
    elseif RMS_Utils.getEngineLoadShare(vehicle) > effect.parameters.motorLoad and vehicle.isServer
        and math.random() < RMS_Utils.getFrameChance(dt, effect.value) then
        RMS_Breakdowns.startEngineCough(cough)
        RMS_EffectSyncEvent.send(vehicle, "ENGINE_HESITATION_ODDS", "CHOKING")
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.ENGINE_HESITATION_ODDS = {
    apply = function(vehicle) startFrameUpdate(vehicle, "ENGINE_HESITATION_ODDS", updateEngineCough) end,

    remove = function(vehicle)
        stopFrameUpdate(vehicle, "ENGINE_HESITATION_ODDS")
        if vehicle.isClient then
            for _, sample in ipairs(vehicle.spec_motorized.motorSamples) do
                RMS_SoundManager.setSampleVolumeOffset(sample, 0)
            end
        end
    end
}

---Tells whether the game makes a brake of the drive axis
-- @param table vehicle vehicle
-- @param float axisForward drive axis
-- @param float dt time of the step (ms)
-- @return boolean isBraking true when the axis brakes
local function getIsBraking(vehicle, axisForward, dt)
    if math.abs(axisForward) < 0.001 then
        return false
    end
    local acceleration = axisForward * vehicle.spec_drivable.reverserDirection
    if vehicle:getIsManualDirectionChangeActive() then
        if axisForward < 0 then
            return true
        end
        acceleration = axisForward * vehicle.spec_motorized.motor.currentDirection
    end
    local speed = vehicle.lastSpeedReal * vehicle.movingDirection
    local direction = vehicle.nextMovingDirection or 0
    if direction * speed < -0.0014 then -- 5 km/h
        direction = 0
    end
    local sign = math.sign(acceleration)
    local canTurn = speed * sign > -0.0003 and (g_currentMission.missionInfo.stopAndGoBraking or direction == 0) -- 1.08 km/h
    if sign == direction or canTurn then
        return (vehicle.nextMovingDirectionTimer or 0) > dt
    end
    return true
end

---Plays the squeal of worn friction as a hard stop passes through town speed
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table effect brake effect
-- @param float axisForward drive axis
local function playBrakeSqueal(vehicle, spec, effect, axisForward)
    local speed = vehicle:getLastSpeed()
    local braking = getEffectState(vehicle, "BRAKE_FORCE_CHANGE")
    local previousSpeed = braking.speed or speed
    braking.speed = speed
    if previousSpeed >= BRAKE_SOUND_SPEED_THRESHOLD and speed < BRAKE_SOUND_SPEED_THRESHOLD and math.abs(axisForward) > 0.999
        and RMS_Drivetrain.getIsRoadVehicleCategory(vehicle) and math.random() < (effect.squealOdds or 0) then
        RMS_SoundManager.playSample(spec.samples.brakes)
        RMS_EffectSyncEvent.send(vehicle, "BRAKE_FORCE_CHANGE", "SOUND")
    end
end

---Locks the seized wheel by its brake
-- @param table vehicle vehicle
-- @param float intensity seizure, 0 to 1
local function seizeWheel(vehicle, intensity)
    local wheel = getSeizedWheel(vehicle)
    if wheel == nil then
        return
    end
    local brakeForce = vehicle:getBrakeForce()
    if brakeForce <= 0 then
        brakeForce = vehicle.spec_motorized.motor:getBrakeForce()
    end
    local physics = wheel.physics
    physics.torque = 0
    setWheelShapeProps(wheel.node, physics.wheelShape, 0, math.max(brakeForce, 100) * intensity, physics.steeringAngle,
        math.max(physics.rotationDamping * (3 + 4 * intensity), 5))
end

---Returns why the cruise control cannot hold
-- @param table vehicle vehicle
-- @return string? reason key of its message, nil while it can hold
local function getCruiseControlRefusal(vehicle)
    if RMS_Drivetrain.getIsParkBrakeHeld(vehicle) then
        return "CRUISE_CONTROL_PARK_BRAKE"
    elseif vehicle.spec_RealisticMechanicalSystems.faultEffects.ENGINE_LIMP_SYMPTOM ~= nil
        or RMS_ElectricDrive.getTractionShare(vehicle) == 0 then
        return "CRUISE_CONTROL_UNAVAILABLE"
    end
    return nil
end

---Takes off a cruise control that cannot hold and tells the driver why
-- @param table vehicle vehicle
local function refuseCruiseControl(vehicle)
    if vehicle:getCruiseControlState() == Drivable.CRUISECONTROL_STATE_OFF then
        return
    end
    local reason = getCruiseControlRefusal(vehicle)
    if reason ~= nil then
        vehicle:setCruiseControlState(Drivable.CRUISECONTROL_STATE_OFF)
        showWarning(vehicle, RMS_Breakdowns.STOP_MESSAGES[reason], 4000)
        RMS_EffectSyncEvent.send(vehicle, reason, "STOPPED")
    end
end

---
function RMS_Breakdowns.updateVehiclePhysics(vehicle, superFunc, axisForward, axisSide, doHandbrake, dt)
    refuseCruiseControl(vehicle)

    local effects = vehicle.spec_RealisticMechanicalSystems.faultEffects
    local isBraking = getIsBraking(vehicle, axisForward, dt)
    local limp = effects.ENGINE_LIMP_SYMPTOM
    if limp ~= nil and not isBraking then
        axisForward = math.clamp(axisForward, -1 - limp.value, 1 + limp.value)
    end
    axisForward = RMS_ElectricDrive.holdDriveRequest(vehicle, axisForward, isBraking)

    local brake = effects.BRAKE_FORCE_CHANGE
    if brake ~= nil and isBraking then
        playBrakeSqueal(vehicle, vehicle.spec_RealisticMechanicalSystems, brake, axisForward)
        axisForward = axisForward * math.max(1 + brake.value, 0.01)
    end

    local acceleration = superFunc(vehicle, axisForward, axisSide, doHandbrake, dt)
    local seizure = effects.WHEEL_SEIZURE_SYMPTOM
    if seizure ~= nil and vehicle.isAddedToPhysics then
        seizeWheel(vehicle, seizure.value)
    end
    return acceleration
end

---
WheelsUtil.getSmoothedAcceleratorAndBrakePedals = Utils.overwrittenFunction(WheelsUtil.getSmoothedAcceleratorAndBrakePedals,
    function(vehicle, superFunc, acceleratorPedal, brakePedal, dt)
        local smoothedAccelerator, smoothedBrake = superFunc(vehicle, acceleratorPedal, brakePedal, dt)
        local spec = getLoadedSpec(vehicle)
        if spec ~= nil then
            local cough = spec.effectStates.ENGINE_HESITATION_ODDS
            if cough ~= nil and cough.status == "CHOKING" then
                smoothedAccelerator = smoothedAccelerator * (1 - spec.faultEffects.ENGINE_HESITATION_ODDS.parameters.amplitude)
            end
        end
        return smoothedAccelerator, smoothedBrake
    end)

---Makes the game read the torque curve again
-- @param table vehicle vehicle
local function refreshTorqueCurve(vehicle) vehicle:updateMotorProperties() end

RMS_Breakdowns.EFFECT_HANDLERS.ENGINE_TORQUE_CHANGE = { apply = refreshTorqueCurve, remove = refreshTorqueCurve }
RMS_Breakdowns.EFFECT_HANDLERS.ENGINE_THERMAL_TORQUE_LIMIT = RMS_Breakdowns.EFFECT_HANDLERS.ENGINE_TORQUE_CHANGE

RMS_Breakdowns.EFFECT_HANDLERS.DRIVE_LOSS_SYMPTOM = {

}

RMS_Breakdowns.EFFECT_HANDLERS.TRAILER_BRAKE_FAILURE = {
}
RMS_Breakdowns.EFFECT_HANDLERS.PARK_BRAKE_AUTO_FAILURE = {}
RMS_Breakdowns.EFFECT_HANDLERS.ISOBUS_IMPLEMENT_BLOCKED = {}
RMS_Breakdowns.EFFECT_HANDLERS.HEADER_ENGAGE_BLOCKED = {}
RMS_Breakdowns.EFFECT_HANDLERS.UNLOADING_AUGER_BLOCKED = {}
RMS_Breakdowns.EFFECT_HANDLERS.GUIDANCE_BLOCKED = {
    apply = function(vehicle)
        local spec = vehicle.spec_aiAutomaticSteering
        if spec ~= nil and spec.steeringEnabled then
            vehicle:setAIAutomaticSteeringEnabled(false, nil, nil, true)
        end
    end
}

---Refuses the guidance of the game while its wheel angle sensor has failed
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param boolean? isEnabled true to engage, nil to toggle
-- @param integer? segmentIndex segment of the course
-- @param boolean? segmentIsLeft side of the segment
-- @param boolean? noEventSend true when the change came over the network
-- @return any ... what the game's function returns
function RMS_Breakdowns.setAIAutomaticSteeringEnabled(vehicle, superFunc, isEnabled, segmentIndex, segmentIsLeft, noEventSend)
    local spec = getLoadedSpec(vehicle)
    local isEngaging = isEnabled or isEnabled == nil and not vehicle.spec_aiAutomaticSteering.steeringEnabled
    if isEngaging and spec ~= nil and spec.faultEffects.GUIDANCE_BLOCKED ~= nil then
        showWarning(vehicle, "rms_fault_guidance_blocked_message", 3000)
        return
    end
    return superFunc(vehicle, isEnabled, segmentIndex, segmentIsLeft, noEventSend)
end

---Refuses on the server, before passing it on to the other players, the guidance a player engages while its wheel angle
-- sensor has failed: the player who did not know the fault yet disengages it again
-- @param table event guidance state event of the game
-- @param function superFunc original function
-- @param table connection connection the event came from
-- @return any ... what the game's function returns
function RMS_Breakdowns.runAutomaticSteeringStateEvent(event, superFunc, connection)
    local vehicle = event.vehicle
    local spec = vehicle ~= nil and getLoadedSpec(vehicle) or nil
    if not connection:getIsServer() and event.state and spec ~= nil and spec.faultEffects.GUIDANCE_BLOCKED ~= nil then
        g_server:broadcastEvent(AIAutomaticSteeringStateEvent.new(vehicle, false), nil, nil, vehicle)
        return
    end
    return superFunc(event, connection)
end

AIAutomaticSteeringStateEvent.run = Utils.overwrittenFunction(AIAutomaticSteeringStateEvent.run, RMS_Breakdowns.runAutomaticSteeringStateEvent)
AIAutomaticSteering.setAIAutomaticSteeringEnabled = Utils.overwrittenFunction(AIAutomaticSteering.setAIAutomaticSteeringEnabled,
    RMS_Breakdowns.setAIAutomaticSteeringEnabled)

---Tells whether a pipe state swings the unloading auger out, which a failed swing-out solenoid refuses
-- @param table vehicle vehicle
-- @param integer pipeState pipe state asked for
-- @return boolean isRefused true when refused
local function getIsAugerSwingRefused(vehicle, pipeState)
    local spec = getLoadedSpec(vehicle)
    return spec ~= nil and spec.faultEffects.UNLOADING_AUGER_BLOCKED ~= nil and pipeState > 1
        and vehicle.spec_pipe.targetState ~= pipeState
end

---
function RMS_Breakdowns.getIsPipeStateChangeAllowed(vehicle, superFunc, pipeState)
    if RMS_Hitch.getIsDry(vehicle) or getIsAugerSwingRefused(vehicle, pipeState) then
        return false
    end
    return superFunc(vehicle, pipeState)
end

---
function RMS_Breakdowns.setPipeState(vehicle, superFunc, pipeState, noEventSend)
    if vehicle.isServer and getIsAugerSwingRefused(vehicle, pipeState) then
        return
    end
    return superFunc(vehicle, pipeState, noEventSend)
end

---
function RMS_Breakdowns.runSetPipeStateEvent(event, superFunc, connection)
    local vehicle = event.object
    if not connection:getIsServer() and vehicle ~= nil and getIsAugerSwingRefused(vehicle, event.pipeState) then
        g_server:broadcastEvent(SetPipeStateEvent.new(vehicle, vehicle.spec_pipe.targetState), nil, nil, vehicle)
        return
    end
    return superFunc(event, connection)
end

Pipe.getIsPipeStateChangeAllowed = Utils.overwrittenFunction(Pipe.getIsPipeStateChangeAllowed, RMS_Breakdowns.getIsPipeStateChangeAllowed)
Pipe.setPipeState = Utils.overwrittenFunction(Pipe.setPipeState, RMS_Breakdowns.setPipeState)
SetPipeStateEvent.run = Utils.overwrittenFunction(SetPipeStateEvent.run, RMS_Breakdowns.runSetPipeStateEvent)

AttacherJoints.onBrake = Utils.overwrittenFunction(AttacherJoints.onBrake, function(self, superFunc, brakePedal)
    local spec = getLoadedSpec(self)
    local effect = spec ~= nil and spec.faultEffects.TRAILER_BRAKE_FAILURE or nil
    if effect ~= nil then
        brakePedal = brakePedal * (1 + effect.value)
    end
    superFunc(self, brakePedal)
end)

VehicleMotor.getMaxClutchTorque = Utils.overwrittenFunction(VehicleMotor.getMaxClutchTorque, function(self, superFunc)
    local spec = getLoadedSpec(self.vehicle)
    local effect = spec ~= nil and spec.faultEffects.DRIVE_LOSS_SYMPTOM or nil
    if effect == nil then
        return superFunc(self)
    end
    return superFunc(self) * (1 - effect.value)
end)

RMS_Breakdowns.EFFECT_HANDLERS.FOUR_WD_ENGAGE_FAILURE = {

}
RMS_Breakdowns.EFFECT_HANDLERS.FOUR_WD_STUCK_ENGAGED = {

}
RMS_Breakdowns.EFFECT_HANDLERS.DIFF_LOCK_ENGAGE_FAILURE = {

}
RMS_Breakdowns.EFFECT_HANDLERS.DIFF_LOCK_STUCK_ENGAGED = {

}

---Empties the particulate filter of its soot and ash, as a new or cleaned filter
-- @param table vehicle vehicle
function RMS_Breakdowns.cleanParticulateFilter(vehicle)
    local fuelReading = vehicle.spec_RealisticMechanicalSystems.fuelReading
    fuelReading.particulateFilterLevel, fuelReading.particulateFilterAsh, fuelReading.particulateFilterOilAsh = 0, 0, 0
end

---Sets the soot overload and the ash breakdowns of the particulate filter
-- @param table vehicle vehicle
function RMS_Breakdowns.updateParticulateFilterOverload(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local fuelReading = spec.fuelReading
    local config = RMS_Config.EXHAUST.PARTICULATE_FILTER
    local faultId = "PARTICULATE_FILTER_SOOT_OVERLOAD"
    local breakdown = spec.machineFaults[faultId]
    local isBlocked = spec.faultEffects.PARTICULATE_FILTER_BLOCKED ~= nil
    local isOut = spec.machineFaults.PARTICULATE_FILTER_ASH ~= nil or spec.machineFaults.PARTICULATE_FILTER_FAILURE ~= nil

    if fuelReading.isFilterOut and not isOut then
        RMS_Breakdowns.cleanParticulateFilter(vehicle)
    end
    if (fuelReading.isParticulateFilterOverloaded and breakdown == nil) or (fuelReading.isParticulateFilterBlocked and not isBlocked) then
        -- the ash stays, as after a regeneration
        fuelReading.particulateFilterLevel = fuelReading.particulateFilterAsh
    end
    fuelReading.isParticulateFilterBlocked = isBlocked

    local level = fuelReading.particulateFilterLevel
    local stage = level >= config.SERVICE_LEVEL and 2 or level >= config.DERATE_LEVEL and 1 or 0
    if stage == 0 then
        if breakdown ~= nil then
            vehicle:removeMachineFaults({ faultId })
        end
    elseif breakdown == nil then
        vehicle:addMachineFault(faultId, stage, { isVisible = true })
    else
        vehicle:setMachineFaultStage(faultId, stage)
    end
    fuelReading.isParticulateFilterOverloaded = stage > 0

    if spec.machineFaults.PARTICULATE_FILTER_ASH == nil and fuelReading.particulateFilterAsh >= 1 then
        spec.partAbuse.PARTICULATE_FILTER_ASH = fuelReading.particulateFilterOilAsh > 0 and RealisticMechanicalSystems.WARRANTY_ABUSE.oil or nil
        vehicle:addMachineFault("PARTICULATE_FILTER_ASH", 1, { isVisible = true })
        isOut = true
    end
    fuelReading.isFilterOut = isOut
end

local getImplementPtoRpm = PowerConsumer.getMaxPtoRpm

---Tells whether the engine runs itself up for a regeneration at the diagnostic tool, no implement turning
-- @param table vehicle vehicle
-- @return boolean isRunningUp true while it does
local function getIsRunningUp(vehicle)
    local spec = getLoadedSpec(vehicle)
    return spec ~= nil and spec.fuelReading.isForcedRegeneration and getImplementPtoRpm(vehicle) == 0
end

---Sets the torque and speed caps of the AdBlue inducement and the full filter, the filter's lifted while the engine runs itself
-- up for a regeneration at the diagnostic tool
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
function RMS_Breakdowns.updateEngineDerate(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local config = RMS_Config.EXHAUST

    local inducement = nil
    if spec.faultEffects.SCR_DOSING_FAILURE ~= nil then
        inducement = config.SCR_INDUCEMENT.DOSING
    elseif spec.faultEffects.NOX_MONITORING_FAILURE ~= nil then
        inducement = config.SCR_INDUCEMENT.MONITORING
    end

    if inducement == nil then
        spec.scrInducementHours = 0
    elseif vehicle:getIsMotorStarted() then
        spec.scrInducementHours = spec.scrInducementHours + dt / (60 * 60 * 1000)
    end

    local tank = RMS_AdBlue.getInducement(vehicle)
    local targetTorque, rpmCap = 1, nil
    if tank == "SEVERE" or inducement ~= nil and spec.scrInducementHours >= inducement.SEVERE_HOURS then
        targetTorque = config.SCR_INDUCEMENT.SEVERE_TORQUE
        rpmCap = vehicle:getMotor().peakMotorPowerRotSpeed * 30 / math.pi * config.SCR_INDUCEMENT.SEVERE_RPM
    elseif tank == "LOW" or inducement ~= nil and spec.scrInducementHours >= inducement.LOW_HOURS then
        targetTorque = config.SCR_INDUCEMENT.LOW_TORQUE
    end

    local torqueStep = config.SCR_INDUCEMENT.TORQUE_STEP_PER_MINUTE * dt / (60 * 1000)
    local torqueCap = spec.engineTorqueCap
    spec.engineTorqueCap = targetTorque < torqueCap and math.max(torqueCap - torqueStep, targetTorque) or targetTorque

    if spec.fuelReading.particulateFilterLevel >= config.PARTICULATE_FILTER.DERATE_LEVEL and not getIsRunningUp(vehicle) then
        rpmCap = math.min(rpmCap or math.huge, config.PARTICULATE_FILTER.DERATE_RPM)
    end
    local isChanged = spec.engineTorqueCap ~= torqueCap or rpmCap ~= spec.engineRpmCap
    spec.engineRpmCap = rpmCap
    spec.isEngineDerated = rpmCap ~= nil or spec.engineTorqueCap < 1
    if isChanged then
        vehicle:updateMotorProperties()
    end
end

---Returns the share of its torque the heat protection, the derates and the hot electric drive leave the engine
-- @param table vehicle vehicle
-- @return float share share, 0 to 1
function RMS_Breakdowns.getTorqueLimit(vehicle)
    return RMS_Thermal.getEngineTorqueFactor(vehicle) * vehicle.spec_RealisticMechanicalSystems.engineTorqueCap
        * RMS_ElectricDrive.getTractionShare(vehicle)
end

---Returns the share of its torque the speed cap of a derate leaves the engine at a speed
-- @param table vehicle vehicle
-- @param float rpm engine speed (rpm)
-- @return float share share, 0 to 1
local function getSpeedCapShare(vehicle, rpm)
    local rpmCap = vehicle.spec_RealisticMechanicalSystems.engineRpmCap
    return rpmCap ~= nil and math.clamp((rpmCap - rpm) / RPM_CAP_RAMP, 0, 1) or 1
end

---Returns the torque an engine can give at a speed, the speed cap of a derate left out
-- @param table motor motor
-- @param float rpm engine speed (rpm)
-- @return float torque torque (kNm)
function RMS_Breakdowns.getUncappedTorque(motor, rpm)
    local spec = motor.vehicle.spec_RealisticMechanicalSystems
    local rpmCap = spec.engineRpmCap
    spec.engineRpmCap = nil
    local torque = motor:getTorqueCurveValue(rpm)
    spec.engineRpmCap = rpmCap
    return torque
end

---Returns the engine speed the turning implements hold, the run-up of a regeneration left out
-- @param table vehicle vehicle
-- @return float rpm engine speed (rpm)
function RMS_Breakdowns.getImplementHeldRpm(vehicle)
    local motor = vehicle.spec_motorized.motor
    return getIsRunningUp(vehicle) and motor.minRpm or motor:getRequiredMotorRpmRange()
end

---
PowerConsumer.getMaxPtoRpm = Utils.overwrittenFunction(PowerConsumer.getMaxPtoRpm, function(vehicle, superFunc)
    local spec = getLoadedSpec(vehicle)
    local isRunningUp = getIsRunningUp(vehicle)
    if not isRunningUp and (spec == nil or spec.engineRpmCap == nil) then
        return superFunc(vehicle)
    end
    local motor = vehicle.spec_motorized.motor
    local ptoRatio = motor:getPtoMotorRpmRatio()
    local rpm = isRunningUp and motor.maxRpm * RMS_Config.EXHAUST.PARTICULATE_FILTER.REGENERATION_RPM_SHARE
        or superFunc(vehicle) * ptoRatio
    -- a speed cap leaves the engine all its torque only below its ramp
    return math.min(rpm, (spec.engineRpmCap or math.huge) - RPM_CAP_RAMP) / ptoRatio
end)

---Returns the share of its torque the breakdowns and the worn parts leave the engine, the same at every speed
-- @param table vehicle vehicle
-- @return float share share, 0.2 to 1
function RMS_Breakdowns.getFaultTorqueShare(vehicle)
    local effect = vehicle.spec_RealisticMechanicalSystems.faultEffects.ENGINE_TORQUE_CHANGE
    return effect ~= nil and math.max(1 + effect.value, 0.2) or 1
end

---
VehicleMotor.getTorqueCurveValue = Utils.overwrittenFunction(VehicleMotor.getTorqueCurveValue, function(self, superFunc, rpm)
    local torque = superFunc(self, rpm)
    local vehicle = self.vehicle
    local spec = getLoadedSpec(vehicle)
    if spec ~= nil then
        torque = torque * RMS_Breakdowns.getFaultTorqueShare(vehicle) * RMS_EngineRemap.getTorqueFactor(vehicle)
            * RMS_Breakdowns.getTorqueLimit(vehicle) * getSpeedCapShare(vehicle, rpm)
    end
    return torque
end)

---
VehicleMotor.getTorqueAndSpeedValues = Utils.overwrittenFunction(VehicleMotor.getTorqueAndSpeedValues, function(self, superFunc)
    local torques, rotationSpeeds = superFunc(self)
    local spec = getLoadedSpec(self.vehicle)
    if spec == nil or spec.engineRpmCap == nil then
        return torques, rotationSpeeds
    end
    -- the physics only joins the points it gets, the ramp of the speed cap needs its own two
    for _, rpm in ipairs({ spec.engineRpmCap - RPM_CAP_RAMP, spec.engineRpmCap }) do
        local rotationSpeed = rpm * math.pi / 30
        local index = #rotationSpeeds + 1
        for i, speed in ipairs(rotationSpeeds) do
            if speed >= rotationSpeed then
                index = i
                break
            end
        end
        if rotationSpeeds[index] ~= rotationSpeed then
            table.insert(rotationSpeeds, index, rotationSpeed)
            table.insert(torques, index, self:getTorqueCurveValue(rpm))
        end
    end
    return torques, rotationSpeeds
end)

RMS_Breakdowns.EFFECT_HANDLERS.FUEL_CONSUMPTION_CHANGE = {
}

---Burns the fuel a breakdown wastes, a remapped or limited engine at stock load
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param float dt time of the step (ms)
-- @param float accInput accelerator input
-- @return any ... what the game's function returns, on a machine RMS leaves alone
function RMS_Breakdowns.updateConsumersOverwrite(vehicle, superFunc, dt, accInput)
    local waste = vehicle.spec_RealisticMechanicalSystems.faultEffects.FUEL_CONSUMPTION_CHANGE
    local adBlue, diesel = RMS_AdBlue.getConsumers(vehicle)
    if adBlue == nil and waste == nil and RMS_EngineRemap.getStockLoad(vehicle, 1) == 1 then
        return superFunc(vehicle, dt, accInput)
    end

    local motorized = vehicle.spec_motorized
    local factor = 1 + (waste ~= nil and waste.value or 0)
    local load = motorized.smoothedLoadPercentage
    local usages = {}
    motorized.smoothedLoadPercentage = RMS_EngineRemap.getStockLoad(vehicle, load)
    for index, consumer in pairs(motorized.consumers) do
        if consumer.permanentConsumption then
            usages[index] = consumer.usage
        end
    end
    local pending = adBlue ~= nil and adBlue.fillLevelToChange or 0
    if adBlue ~= nil then
        adBlue.usage = diesel.usage * RMS_AdBlue.getRatio(vehicle)
    end
    for index in pairs(usages) do
        local consumer = motorized.consumers[index]
        consumer.usage = consumer.usage * factor
    end
    superFunc(vehicle, dt, accInput)
    for index, usage in pairs(usages) do
        motorized.consumers[index].usage = usage
    end
    if adBlue ~= nil then
        RMS_AdBlue.chargeWorker(vehicle, adBlue, pending)
    end
    motorized.smoothedLoadPercentage = load
end

-- a worn clutch takes longer to bite, the game slipping it meanwhile
RMS_Breakdowns.EFFECT_HANDLERS.TRANSMISSION_SLIP_SYMPTOM = {
    apply = function(vehicle, effect)
        local spec, motor = vehicle.spec_RealisticMechanicalSystems, vehicle:getMotor()
        spec.stockClutchSlippingTime = spec.stockClutchSlippingTime or motor.clutchSlippingTime
        motor.clutchSlippingTime = spec.stockClutchSlippingTime * (1 + effect.value) ^ 3
    end,

    remove = function(vehicle)
        local spec = vehicle.spec_RealisticMechanicalSystems
        vehicle:getMotor().clutchSlippingTime = spec.stockClutchSlippingTime
        spec.stockClutchSlippingTime = nil
    end
}

RMS_Breakdowns.EFFECT_HANDLERS.CVT_SLIP_SYMPTOM = {}
RMS_Breakdowns.EFFECT_HANDLERS.CVT_MAX_RATIO_CHANGE = {}

local TRANSMISSION_SLIP_CONVERGENCE_PER_SECOND = 0.9
local TRANSMISSION_SLIP_RESUME_GAP_SECONDS = 0.25

---Returns the seconds since the last slip ratio, none after a pause
-- @param table spec RMS specialization of the vehicle
-- @param string lastTimeKey spec field of the last time
-- @return float seconds time (s)
local function getSlipSeconds(spec, lastTimeKey)
    local now = g_currentMission.time
    local seconds = math.max((now - (spec[lastTimeKey] or now)) / 1000, 0)
    spec[lastTimeKey] = now
    return seconds > TRANSMISSION_SLIP_RESUME_GAP_SECONDS and 0 or seconds
end

---Returns the slip of a worn clutch, the engine running ahead while it accelerates at speed
-- @param table motor motor
-- @param table spec RMS specialization of the vehicle
-- @param float slip value of the slip effect
-- @param float minRatio lowest gear ratio
-- @return float slip share the ratio grows by
local function getClutchSlip(motor, spec, slip, minRatio)
    spec.slipAccumulatedMod = spec.slipAccumulatedMod or 0
    local seconds = getSlipSeconds(spec, "slipLastUpdateMs")
    local speedFactor = math.min(motor.vehicle:getLastSpeed() / (motor:getMaximumForwardSpeed() * 3.6), 1)
    if minRatio == 0 or speedFactor <= 0.5 then
        return 0
    end
    local acceleration = math.min(math.max(0, motor.motorRotAccelerationSmoothed / motor.motorRotationAccelerationLimit * 5), 1)
    local step = TRANSMISSION_SLIP_CONVERGENCE_PER_SECOND * seconds * (1 - math.min(speedFactor, 0.9))
    if spec.slipAccumulatedMod < acceleration then
        spec.slipAccumulatedMod = math.min(spec.slipAccumulatedMod + step, 1)
    else
        spec.slipAccumulatedMod = math.max(spec.slipAccumulatedMod - step, 0)
    end
    return slip * spec.slipAccumulatedMod
end

---Returns the ratio a slipping variator holds at low speed, and whether it slips
-- @param table motor motor
-- @param table spec RMS specialization of the vehicle
-- @param float slip value of the slip effect
-- @param float minRatio lowest gear ratio
-- @param float maxRatio highest gear ratio
-- @return float minRatio lowest gear ratio
-- @return boolean isSlipping true while it slips
local function getVariatorSlip(motor, spec, slip, minRatio, maxRatio)
    local vehicle = motor.vehicle
    local seconds = getSlipSeconds(spec, "cvtSlipLastUpdateMs")
    local lastAcceleration = spec.cvtSlipLastAccelerationFactor or 0
    local speedFactor = math.min(vehicle:getLastSpeed() / (motor:getMaximumForwardSpeed() * 3.6 / 2), 1)
    if minRatio == 0 or maxRatio == 0 or speedFactor >= 0.5 then
        return minRatio, false
    end
    local decayPerSecond = 0.01 / slip * math.max(speedFactor, 0.1) / (RMS_Utils.getEngineLoadShare(vehicle) + 0.2)
        / (vehicle:getTotalMass() / vehicle:getTotalMass(true))
    local acceleration = math.clamp(motor.motorRotAccelerationSmoothed / math.max(motor.motorRotationAccelerationLimit, 0.000001), 0, 1)
    if acceleration < lastAcceleration then
        acceleration = math.clamp(lastAcceleration - decayPerSecond * seconds, 0, 1)
    end
    spec.cvtSlipLastAccelerationFactor = acceleration
    return math.clamp(motor.gearRatio * acceleration, math.min(minRatio, minRatio * 10), math.max(minRatio, minRatio * 10)),
        acceleration >= 0.98 and speedFactor < 0.8
end

---Returns the ratios a variator takes at full load, letting the engine down under its held speed
-- @param table motor motor
-- @param table spec RMS specialization of the vehicle
-- @param float minRatio lowest gear ratio
-- @param float maxRatio highest gear ratio
-- @return float minRatio lowest gear ratio
-- @return float maxRatio highest gear ratio
local function getDroopRatio(motor, spec, minRatio, maxRatio)
    local C = RMS_Config.SYSTEMS.ENGINE
    local vehicle = motor.vehicle
    local seconds = getSlipSeconds(spec, "droopLastUpdateMs")
    local isFullLoad = motor.lastMotorAppliedTorque >= C.VARIATOR_DROOP_LOAD * motor.lastMotorAvailableTorque
    spec.droopReleaseTime = isFullLoad and 0 or (spec.droopReleaseTime or 0) + seconds
    local maxSpeed = maxRatio > 0 and motor:getMaximumForwardSpeed() or motor:getMaximumBackwardSpeed()
    local isHeldBack = spec.drivenWheelSpeed * 3.6 < math.min(motor:getSpeedLimit(), maxSpeed * 3.6) - C.VARIATOR_DROOP_SPEED_MARGIN
    local targetRpm = motor.peakMotorPowerRotSpeed * 30 / math.pi * (1 - C.VARIATOR_DROOP)
    if maxRatio == 0 or not isHeldBack or motor.lastAcceleratorPedal == 0 or getIsSleeping(vehicle.rootNode)
        or vehicle:getLastSpeed() < C.VARIATOR_DROOP_MIN_SPEED or spec.droopRatio == nil and not isFullLoad
        or spec.droopReleaseTime > C.VARIATOR_DROOP_RELEASE_TIME or targetRpm < motor:getRequiredMotorRpmRange() then
        spec.droopRatio = nil
        return minRatio, maxRatio
    end
    local lowest, highest = math.min(math.abs(minRatio), math.abs(maxRatio)), math.max(math.abs(minRatio), math.abs(maxRatio))
    local ratio = spec.droopRatio or math.abs(motor.gearRatio)
    ratio = ratio * math.exp(C.VARIATOR_DROOP_RATE * (targetRpm - motor:getLastRealMotorRpm()) / targetRpm * seconds)
    spec.droopRatio = math.clamp(ratio, lowest, highest)
    return minRatio, spec.droopRatio * math.sign(maxRatio)
end

-- a ratio that long leaves the wheels no drive at all
local NO_DRIVE_FACTOR = 100
local PRESSURE_DROP_FACTOR = 1.5

VehicleMotor.getMinMaxGearRatio = Utils.overwrittenFunction(VehicleMotor.getMinMaxGearRatio, function(self, superFunc)
    local minRatio, maxRatio = superFunc(self)
    local vehicle = self.vehicle
    local spec = getLoadedSpec(vehicle)
    if spec == nil then
        return minRatio, maxRatio
    end
    local effects = spec.faultEffects

    local isDriven = vehicle.isServer and self.lastAcceleratorPedal ~= 0
    local clutchSlip = effects.TRANSMISSION_SLIP_SYMPTOM
    if clutchSlip ~= nil then
        if clutchSlip.value >= 1 then
            if isDriven then
                RMS_Breakdowns.setEffectSeen(vehicle, "TRANSMISSION_SLIP_SYMPTOM")
            end
            return minRatio * NO_DRIVE_FACTOR, maxRatio * NO_DRIVE_FACTOR
        end
        local slip = getClutchSlip(self, spec, clutchSlip.value, minRatio)
        -- the ratio the wheels get against the one asked, below its limit
        if isDriven and 1 / (1 + slip) < RMS_Config.DIAGNOSTIC.SLIP_LIMIT_RATIO then
            RMS_Breakdowns.setEffectSeen(vehicle, "TRANSMISSION_SLIP_SYMPTOM")
        end
        minRatio, maxRatio = minRatio * (1 + slip), maxRatio * (1 + slip)
    end

    local isVariatorSlipping = false
    local variatorSlip = effects.CVT_SLIP_SYMPTOM
    if variatorSlip ~= nil and self.minForwardGearRatio ~= nil then
        if variatorSlip.value >= 1 then
            if isDriven then
                RMS_Breakdowns.setEffectSeen(vehicle, "CVT_SLIP_SYMPTOM")
            end
            return minRatio * NO_DRIVE_FACTOR, maxRatio * NO_DRIVE_FACTOR
        end
        minRatio, isVariatorSlipping = getVariatorSlip(self, spec, variatorSlip.value, minRatio, maxRatio)
        if isVariatorSlipping and isDriven then
            RMS_Breakdowns.setEffectSeen(vehicle, "CVT_SLIP_SYMPTOM")
        end
    end

    local longRatio = effects.CVT_MAX_RATIO_CHANGE
    local speedFactor = math.min(vehicle:getLastSpeed() / (self:getMaximumForwardSpeed() * 3.6 / 2), 1)
    if longRatio ~= nil and self.minForwardGearRatio ~= nil and not isVariatorSlipping and speedFactor > 0.5 then
        minRatio = minRatio + minRatio * longRatio.value * speedFactor
    end

    local pressureDrop = spec.effectStates.CVT_PRESSURE_DROP_ODDS
    if pressureDrop ~= nil and pressureDrop.timer > 0 then
        minRatio = minRatio * PRESSURE_DROP_FACTOR
    end

    if self.minForwardGearRatio ~= nil and not isVariatorSlipping and not spec.isElectricMachine and not RMS_Utils.hasAddonGearbox(vehicle) then
        return getDroopRatio(self, spec, minRatio, maxRatio)
    end
    return minRatio, maxRatio
end)

---Engages a delayed powershift gear, the effect value the delay in s, no gear biting from 1
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updatePowershiftEngagement(vehicle, dt)
    local engagement = getEffectState(vehicle, "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM")
    if engagement.status ~= "DELAYED" or not vehicle:getIsMotorStarted() then
        return
    end
    local spec = vehicle.spec_RealisticMechanicalSystems
    engagement.timer = engagement.timer + dt
    if engagement.timer > spec.faultEffects.POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM.value * 1000 then
        engagement.status = "ENGAGING"
        vehicle:getMotor():applyTargetGear()
        engagement.status = "IDLE"
        RMS_SoundManager.playSample(spec.samples.powershiftClunk)
        RMS_EffectSyncEvent.send(vehicle, "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", "CLUNK")
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM = {
    apply = function(vehicle) startFrameUpdate(vehicle, "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", updatePowershiftEngagement) end,
    remove = function(vehicle) stopFrameUpdate(vehicle, "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM") end
}

-- the shifting of the game running on a motor: the answer on automatic group shifting held for the call, the shift time
-- before it, an instant gear or a group shifted during it, a group refused, the gear kept in forced back at once
local runningGearUpdate = nil

---Returns the shifting of the game running on a motor
-- @param table motor motor
-- @return table? update shifting running, nil out of one
local function getGearUpdate(motor)
    return runningGearUpdate ~= nil and runningGearUpdate.motor == motor and runningGearUpdate or nil
end

---
VehicleMotor.applyTargetGear = Utils.overwrittenFunction(VehicleMotor.applyTargetGear, function(self, superFunc)
    local vehicle = self.vehicle
    local spec = getLoadedSpec(vehicle)
    local effect = spec ~= nil and spec.faultEffects.POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM or nil
    if effect == nil then
        return superFunc(self)
    end
    local engagement = getEffectState(vehicle, "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM")
    local update = getGearUpdate(self)
    -- a worn pack engages each gear late, or never at the end of its life, but the gear forced back in after a refused group
    if engagement.status == "ENGAGING" or update ~= nil and update.isGearForced then
        return superFunc(self)
    end
    if vehicle.isServer then
        RMS_Breakdowns.setEffectSeen(vehicle, "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM")
    end
    if effect.value >= 1 then
        self.targetGear = self.previousGear
        return superFunc(self)
    end
    engagement.status, engagement.timer = "DELAYED", 0
end)

---Collects the lift joints holding an implement, then the cylinders, of the chain
-- @param table vehicle vehicle
-- @param table functions lift joints and moving tools collected
-- @param table visited vehicles already collected
local function collectHydraulicFunctions(vehicle, functions, visited)
    if visited[vehicle] then
        return
    end
    visited[vehicle] = true

    local attacherSpec = vehicle.spec_attacherJoints
    if attacherSpec ~= nil then
        for _, implement in pairs(attacherSpec.attachedImplements) do
            local joint = attacherSpec.attacherJoints[implement.jointDescIndex]
            if RMS_Utils.getIsHydraulicLiftJoint(joint) then
                table.insert(functions, joint)
            end
        end
    end
    if vehicle.spec_cylindered ~= nil then
        for _, tool in ipairs(vehicle.spec_cylindered.movingTools) do
            if RMS_Utils.getIsHydraulicMovingTool(tool) and (tool.rotSpeed ~= nil or tool.transSpeed ~= nil or tool.animSpeed ~= nil) then
                table.insert(functions, tool)
            end
        end
    end
    for _, child in pairs(vehicle:getChildVehicles()) do
        collectHydraulicFunctions(child, functions, visited)
    end
end

---Returns a mass against the machine's own mass
-- @param table vehicle vehicle
-- @param float mass mass (t)
-- @return float ratio ratio, 0 to 1
local function getHydraulicMassRatio(vehicle, mass)
    return math.clamp(mass / math.max(vehicle:getTotalMass(true), 0.01), 0, 1)
end

---Returns the active breakdown carrying an effect
-- @param table spec RMS specialization of the vehicle
-- @param string effectKey effect
-- @return table? breakdown state of the breakdown, nil without one
function RMS_Breakdowns.getBreakdownCarryingEffect(spec, effectKey)
    for faultId, breakdown in pairs(spec.machineFaults) do
        if breakdown.isActive then
            local stage = RMS_Breakdowns.DEFINITIONS[faultId].stages[breakdown.stage]
            for _, effectData in ipairs(RMS_Utils.getBranchItems(stage.effects, breakdown)) do
                if effectData.id == effectKey then
                    return breakdown
                end
            end
        end
    end
    return nil
end

---Marks the breakdowns carrying an effect as seen by their controller, from the stage their lamp lights, on the server
-- @param table vehicle root vehicle
-- @param string effectKey effect that happened
function RMS_Breakdowns.setEffectSeen(vehicle, effectKey)
    if vehicle:getMotorState() == MotorState.OFF then
        return
    end
    local spec = vehicle.spec_RealisticMechanicalSystems
    for faultId, breakdown in pairs(spec.machineFaults) do
        local definition = RMS_Breakdowns.DEFINITIONS[faultId]
        local stage = definition.stages[breakdown.stage]
        if definition.seenBy == "event" and breakdown.isActive and not spec.seenBreakdowns[faultId]
            and #RMS_Utils.getBranchItems(stage.indicators, breakdown) > 0
            and RMS_DiagnosticTool.getIsFaultControllerCarried(vehicle, faultId, breakdown) then
            for _, effect in ipairs(RMS_Utils.getBranchItems(stage.effects, breakdown)) do
                if effect.id == effectKey then
                    spec.seenBreakdowns[faultId] = true
                end
            end
        end
    end
end

---Finds the function a valve fault hits, drawn once and found again on a new chain
-- @param table vehicle vehicle
-- @param string effectKey effect
local function updateHydraulicTarget(vehicle, effectKey)
    local breakdown = RMS_Breakdowns.getBreakdownCarryingEffect(vehicle.spec_RealisticMechanicalSystems, effectKey)
    if breakdown == nil then
        return
    end
    local state = getEffectState(vehicle, effectKey)
    local hash = vehicle:getChildVehicleHash()
    if state.hash == hash and state.index == breakdown.effectTargetIndex and state.index ~= 0 then
        return
    end

    local functions = {}
    collectHydraulicFunctions(vehicle, functions, {})
    if breakdown.effectTargetIndex == 0 and #functions > 0 and vehicle.isServer then
        breakdown.effectTargetIndex = math.random(1, #functions)
        RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.BREAKDOWNS)
    end
    state.hash, state.index, state.target = hash, breakdown.effectTargetIndex, functions[breakdown.effectTargetIndex]
end

---Returns the function a valve fault hits
-- @param table spec RMS specialization of the vehicle
-- @param string effectKey effect
-- @return table? target lift joint or moving tool, nil without one
local function getHydraulicTarget(spec, effectKey)
    local state = spec.faultEffects[effectKey] ~= nil and spec.effectStates[effectKey] or nil
    return state ~= nil and state.target or nil
end

---Creates the handler of a valve fault on one function
-- @param string effectKey effect
-- @return table handler apply and remove
local function newHydraulicTargetHandler(effectKey)
    ---Finds the function the fault hits
    -- @param table vehicle vehicle
    local function update(vehicle)
        updateHydraulicTarget(vehicle, effectKey)
    end
    return {
        apply = function(vehicle)
            startFrameUpdate(vehicle, effectKey, update)
            update(vehicle)
        end,
        remove = function(vehicle) stopFrameUpdate(vehicle, effectKey) end
    }
end

RMS_Breakdowns.EFFECT_HANDLERS.HYDRAULIC_SPEED_CHANGE = {}
RMS_Breakdowns.EFFECT_HANDLERS.LOADER_CONTROL_SYMPTOM = {}
RMS_Breakdowns.EFFECT_HANDLERS.LIFT_CONTROL_FAILURE = {}
RMS_Breakdowns.EFFECT_HANDLERS.HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM = newHydraulicTargetHandler("HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM")
RMS_Breakdowns.EFFECT_HANDLERS.HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM = newHydraulicTargetHandler("HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM")
RMS_Breakdowns.EFFECT_HANDLERS.ARMREST_FUNCTION_BLOCKED = newHydraulicTargetHandler("ARMREST_FUNCTION_BLOCKED")

---Scales the damping of the cab, suspensionParameters[axis] being {spring, damping}
-- @param table vehicle vehicle
-- @param float factor factor of the stock damping
local function setCabDamping(vehicle, factor)
    for _, suspension in ipairs(vehicle.spec_suspensions.suspensionNodes) do
        if suspension.isRotational and not suspension.useCharacterTorso then
            local parameters = suspension.suspensionParameters
            suspension.rmsDamping = suspension.rmsDamping or { parameters[1][2], parameters[2][2], parameters[3][2] }
            for axis, damping in ipairs(suspension.rmsDamping) do
                parameters[axis][2] = damping * factor
            end
        end
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.CAB_DAMPING_CHANGE = {
    apply = function(vehicle, effect) setCabDamping(vehicle, 1 + effect.value) end,
    remove = function(vehicle) setCabDamping(vehicle, 1) end
}

---Returns the middle between the foremost and the rearmost wheels: the front axle ahead of it, the rear one behind,
-- whichever steer (a four wheel steered tractor steers both)
-- @param table vehicle vehicle
-- @return float middleZ position along the machine
local function getAxlesMiddle(vehicle)
    local front, rear = -math.huge, math.huge
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        front, rear = math.max(front, wheel.physics.positionZ), math.min(rear, wheel.physics.positionZ)
    end
    return (front + rear) / 2
end

---Returns the rear wheels as the front ones ride on them locked: their shortest travel and their spring for their load
-- @param table vehicle vehicle
-- @return float? travel shortest travel (m), nil without a rear wheel
-- @return float stiffness mean spring for the rest load
local function getRearSuspension(vehicle)
    local travel, stiffness, count = nil, 0, 0
    local middleZ = getAxlesMiddle(vehicle)
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local physics = wheel.physics
        if physics.positionZ < middleZ and physics.restLoad > 0 then
            travel = math.min(travel or physics.suspTravel, physics.suspTravel)
            stiffness = stiffness + physics.spring / physics.restLoad
            count = count + 1
        end
    end
    return travel, count > 0 and stiffness / count or 0
end

---Returns how far a front axle fault has let the front axle sink towards its stops
-- @param table vehicle vehicle
-- @return float share 0 level, 1 on its stops
local function getFrontAxleSettleShare(vehicle)
    local settled = vehicle.spec_RealisticMechanicalSystems.faultEffects.FRONT_SUSPENSION_SETTLED
    if settled == nil then
        return 0
    elseif settled.parameters == nil or not settled.parameters.whileParked then
        return 1
    end
    return getEffectState(vehicle, "FRONT_SUSPENSION_SETTLED").appliedShare or 0
end

---Returns how a front axle fault holds the front axle: free, locked as the rear axle, or sunk towards its stops
-- @param table vehicle vehicle
-- @return string state "free", "locked" or how far settled
function RMS_Breakdowns.getFrontAxleState(vehicle)
    local share = getFrontAxleSettleShare(vehicle)
    if share > 0 then
        return string.format("settled %.0f%%", share * 100)
    end
    return vehicle.spec_RealisticMechanicalSystems.faultEffects.FRONT_SUSPENSION_LOCKED ~= nil and "locked" or "free"
end

---Gives the front wheels the suspension of a front axle fault: locked as the rear axle, or settled on its stops
-- @param table vehicle vehicle
local function refreshFrontSuspension(vehicle)
    local isLocked = vehicle.spec_RealisticMechanicalSystems.faultEffects.FRONT_SUSPENSION_LOCKED ~= nil
    local settleShare = getFrontAxleSettleShare(vehicle)
    local rearTravel, rearStiffness = getRearSuspension(vehicle)
    local middleZ = getAxlesMiddle(vehicle)
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local physics = wheel.physics
        if physics.positionZ > middleZ then
            physics.rmsSuspTravel = physics.rmsSuspTravel or physics.suspTravel
            physics.rmsDeltaY = physics.rmsDeltaY or physics.deltaYOriginal
            local travel, springMultiplier, offset = physics.rmsSuspTravel, 1, physics.rmsDeltaY
            -- compression at rest (m), the wheel offset keeping the axle at its height
            local restCompression = physics.rmsSuspTravel - physics.rmsDeltaY
            if isLocked and rearTravel ~= nil and physics.spring > 0 then
                travel = math.min(travel, rearTravel)
                springMultiplier = math.max(1, rearStiffness * physics.restLoad / physics.spring)
                offset = travel - restCompression / springMultiplier
            end
            -- settling, the rest load presses the wheel down its travel by the share, the axle sinking with it
            if settleShare > 0 then
                travel = physics.rmsSuspTravel
                springMultiplier = restCompression / (restCompression + settleShare * (physics.rmsSuspTravel - restCompression))
                offset = physics.rmsDeltaY
            end
            physics.suspTravel = travel
            physics.deltaYOriginal = offset
            physics.deltaY = offset + physics.sink
            physics.rmsSpringFactor = springMultiplier
            physics:setSuspensionMultipliers(physics.rmsGameSpringMultiplier or 1, physics.dampingMultiplier)
        end
    end
end

---Keeps the spring a front axle fault gives a wheel under the load multiplier of the game
-- @param table self wheel physics
-- @param function superFunc original function
-- @param float? springMultiplier spring multiplier of the game
-- @param float? dampingMultiplier damping multiplier of the game
function RMS_Breakdowns.setSuspensionMultipliers(self, superFunc, springMultiplier, dampingMultiplier)
    self.rmsGameSpringMultiplier = springMultiplier
    superFunc(self, (springMultiplier or 1) * (self.rmsSpringFactor or 1), dampingMultiplier)
end

WheelPhysics.setSuspensionMultipliers = Utils.overwrittenFunction(WheelPhysics.setSuspensionMultipliers,
    RMS_Breakdowns.setSuspensionMultipliers)

local FRONT_AXLE_SHARE_STEP = 0.05

---Returns how far a slow leak has let the front axle sink, as the server sends it to the players
-- @param table vehicle vehicle
-- @return float share 0 level, 1 on its stops
function RMS_Breakdowns.getFrontAxleLeakShare(vehicle)
    local states = vehicle.spec_RealisticMechanicalSystems.effectStates
    local state = states ~= nil and states.FRONT_SUSPENSION_SETTLED or nil
    return state ~= nil and state.appliedShare or 0
end

---Takes the front axle share the server computed, the front wheels of a player following it
-- @param table vehicle vehicle
-- @param float share 0 level, 1 on its stops
function RMS_Breakdowns.setFrontAxleLeakShare(vehicle, share)
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.frontAxleLeakShare = share
    if spec.faultEffects ~= nil and spec.faultEffects.FRONT_SUSPENSION_SETTLED ~= nil then
        local state = getEffectState(vehicle, "FRONT_SUSPENSION_SETTLED")
        if state.appliedShare ~= share then
            state.appliedShare = share
            refreshFrontSuspension(vehicle)
        end
    end
end

---Sends the front axle share to the players, from the server
-- @param table vehicle vehicle
local function sendFrontAxleLeakShare(vehicle)
    RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.DRIVETRAIN)
end

---Lets a slowly leaking front axle sink once the engine and its pump stop, and the pump level it again once the brake releases, on the server
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateSettledFrontAxle(vehicle, dt)
    local settled = vehicle.spec_RealisticMechanicalSystems.faultEffects.FRONT_SUSPENSION_SETTLED
    -- past the slow leak the axle stays on its stops: nothing more to compute
    if not vehicle.isServer or settled == nil or settled.parameters == nil or not settled.parameters.whileParked then
        return
    end
    local state = getEffectState(vehicle, "FRONT_SUSPENSION_SETTLED")
    local config = RMS_Config.DRIVETRAIN
    local share = state.settleShare or 0
    if not vehicle:getIsMotorStarted() then
        share = math.min(share + dt / config.FRONT_SUSPENSION_SETTLE_MS, 1)
    elseif not RMS_Drivetrain.getIsParkBrakeEngaged(vehicle) then
        share = math.max(share - dt / config.FRONT_SUSPENSION_LEVEL_MS, 0)
    end
    state.settleShare = share
    -- the wheel is set again by steps, as the game does for its axles
    local applied = state.appliedShare or 0
    if math.abs(share - applied) >= FRONT_AXLE_SHARE_STEP or share ~= applied and (share == 0 or share == 1) then
        state.appliedShare = share
        refreshFrontSuspension(vehicle)
        sendFrontAxleLeakShare(vehicle)
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.FRONT_SUSPENSION_LOCKED = { apply = refreshFrontSuspension, remove = refreshFrontSuspension }
RMS_Breakdowns.EFFECT_HANDLERS.FRONT_SUSPENSION_SETTLED = {
    apply = function(vehicle, _, _, noSideNotifications)
        local state = getEffectState(vehicle, "FRONT_SUSPENSION_SETTLED")
        if not vehicle.isServer then
            -- a player follows the share the server sent
            state.appliedShare = vehicle.spec_RealisticMechanicalSystems.frontAxleLeakShare
        elseif state.settleShare == nil and noSideNotifications and not vehicle:getIsMotorStarted() then
            -- a machine loads with its engine off, its pump stopped long since: its front axle already sits low
            state.settleShare, state.appliedShare = 1, 1
        end
        startFrameUpdate(vehicle, "FRONT_SUSPENSION_SETTLED", updateSettledFrontAxle)
        refreshFrontSuspension(vehicle)
        sendFrontAxleLeakShare(vehicle)
    end,
    remove = function(vehicle)
        stopFrameUpdate(vehicle, "FRONT_SUSPENSION_SETTLED")
        refreshFrontSuspension(vehicle)
        sendFrontAxleLeakShare(vehicle)
    end
}

-- origin time and applied share of the joints RMS slows, by joint
local slowedJoints = setmetatable({}, {__mode = "k"})
-- count of the hitch steps, to find the slowed joints a step did not visit
local hitchPass = 0

---Returns the time a joint takes over its whole travel at the speed of its own hydraulics
-- @param table joint attacher joint
-- @return float time time (ms)
local function getStockMoveDefaultTime(joint)
    local entry = slowedJoints[joint]
    return entry ~= nil and entry.defaultTime or joint.moveDefaultTime
end

---Returns a time stretched by a share of the speed, never ending at a share of 0
-- @param float time time at full speed (ms)
-- @param float share share of the speed
-- @return float time stretched time (ms)
local function getSlowedTime(time, share)
    return share > 0 and time / share or math.huge
end

---Puts a joint at a share of the speed of its hydraulics, its times worked out from the origin ones as the game does
-- @param table joint attacher joint
-- @param float share share of the speed, 1 for the full speed
-- @param table? object implement on the joint, nil for a free joint
local function setJointSpeedShare(joint, share, object)
    local entry = slowedJoints[joint]
    local isSteered = not joint.allowsLowering
    if entry == nil and share == 1 or entry ~= nil and entry.share == share and entry.object == object and entry.isSteered == isSteered then
        return
    end
    local defaultTime = getStockMoveDefaultTime(joint)
    local moveTime = defaultTime * math.abs(joint.upperAlpha - joint.lowerAlpha)
    if share == 1 then
        joint.moveDefaultTime, joint.moveTime = defaultTime, moveTime
        slowedJoints[joint] = nil
        return
    end
    slowedJoints[joint] = {defaultTime = defaultTime, share = share, object = object, isSteered = isSteered}
    -- an implement steering its own height moves by the time alone
    joint.moveDefaultTime = isSteered and defaultTime or getSlowedTime(defaultTime, share)
    joint.moveTime = getSlowedTime(moveTime, share)
end

---Tells whether an implement is folded on its transport locks
-- @param table implement implement
-- @return boolean isFolded true when folded
local function getIsFoldedAway(implement)
    return implement.getIsUnfolded ~= nil and not implement:getIsUnfolded()
end

---Restores the lift ranges no longer sagging, sags {joint = {top, share}}; a lift the driver lowers sets its own
-- @param table state state of the hold drift
-- @param table kept true by joint still sagging
local function restoreLiftRanges(state, kept)
    for joint, sag in pairs(state.sags) do
        if kept[joint] == nil then
            if not joint.moveDown then
                joint.upperAlpha = sag.top
            end
            state.sags[joint] = nil
        end
    end
end

---Sinks a raised implement, the top of its lift range sliding down
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateHoldDrift(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local breakdown = RMS_Breakdowns.getBreakdownCarryingEffect(spec, "HYDRAULIC_HOLD_DRIFT_SYMPTOM")
    local attacherSpec = vehicle.spec_attacherJoints
    if not vehicle.isServer or breakdown == nil or attacherSpec == nil then
        return
    end

    local lifts = {}
    for _, implement in pairs(attacherSpec.attachedImplements) do
        if RMS_Utils.getIsHydraulicLiftJoint(attacherSpec.attacherJoints[implement.jointDescIndex]) then
            table.insert(lifts, implement)
        end
    end
    if #lifts > 0 and (breakdown.effectTargetIndex <= 0 or breakdown.effectTargetIndex > #lifts) then
        breakdown.effectTargetIndex = math.random(1, #lifts)
        RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.BREAKDOWNS)
    end

    local state = getEffectState(vehicle, "HYDRAULIC_HOLD_DRIFT_SYMPTOM")
    local drift = spec.faultEffects.HYDRAULIC_HOLD_DRIFT_SYMPTOM.value
    local kept = {}
    for index, implement in ipairs(lifts) do
        local joint = attacherSpec.attacherJoints[implement.jointDescIndex]
        if index == breakdown.effectTargetIndex and not joint.moveDown and not getIsFoldedAway(implement.object) then
            local sag = state.sags[joint]
            local loadShare = getHydraulicMassRatio(vehicle, spec.hydraulicLiftMassByJoint[joint] or 0)
            if sag == nil and loadShare > 0 then
                sag = { top = joint.upperAlpha, share = math.max(drift * loadShare, 0.01) }
            end
            if sag ~= nil then
                local step = math.abs(joint.lowerAlpha - sag.top) * sag.share * dt / getStockMoveDefaultTime(joint)
                joint.upperAlpha = joint.upperAlpha + math.clamp(joint.lowerAlpha - joint.upperAlpha, -step, step)
                if joint.upperAlpha == joint.lowerAlpha then
                    -- on the ground it counts as lowered, one press raises it
                    joint.upperAlpha = sag.top
                    vehicle:setJointMoveDown(implement.jointDescIndex, true, false)
                else
                    state.sags[joint], kept[joint] = sag, true
                end
            end
        end
    end
    restoreLiftRanges(state, kept)
end

RMS_Breakdowns.EFFECT_HANDLERS.HYDRAULIC_HOLD_DRIFT_SYMPTOM = {
    apply = function(vehicle)
        local state = getEffectState(vehicle, "HYDRAULIC_HOLD_DRIFT_SYMPTOM")
        state.sags = state.sags or {}
        startFrameUpdate(vehicle, "HYDRAULIC_HOLD_DRIFT_SYMPTOM", updateHoldDrift)
    end,

    remove = function(vehicle)
        restoreLiftRanges(getEffectState(vehicle, "HYDRAULIC_HOLD_DRIFT_SYMPTOM"), {})
        stopFrameUpdate(vehicle, "HYDRAULIC_HOLD_DRIFT_SYMPTOM")
    end
}

---Returns the speed share of every hydraulic function, set by the pump and the fluid
-- @param table vehicle vehicle
-- @param table effects active effects
-- @return float share share of the speed
local function getHydraulicSpeedShare(vehicle, effects)
    local pump = effects.HYDRAULIC_SPEED_CHANGE
    return math.max(1 + RMS_Fluids.getHydraulicSpeedModifier(vehicle, pump ~= nil and pump.value or 0), 0)
end

local STICKING_SPOOL_MS = 1000 -- ms moving, then as long held

---Returns the speed share of a function on a sticking spool valve, moving a while then held as long
-- @param table? effect erratic function effect
-- @return float share share of the speed
local function getErraticShare(effect)
    if effect == nil then
        return 1
    end
    local isFlowing = math.floor(g_currentMission.time / STICKING_SPOOL_MS) % 2 == 0
    return isFlowing and 1 + effect.value or 0
end

---Marks the valve fault of a function as seen when the function is worked, on the server
-- @param table rootVehicle root vehicle
-- @param boolean isWorked true while the function hit is worked
-- @param string effectKey effect of the valve fault
local function setHydraulicTargetSeen(rootVehicle, isWorked, effectKey)
    if isWorked and rootVehicle.isServer then
        RMS_Breakdowns.setEffectSeen(rootVehicle, effectKey)
    end
end

---Returns the share of its speed a lift joint moves at under the faults
-- @param table joint attacher joint
-- @param table faults hydraulic faults of the machine
-- @return float share share of the speed
local function getLiftJointShare(joint, faults)
    if faults.isLiftFailed or joint == faults.blocked or joint == faults.armrestBlocked then
        return 0
    end
    local share = joint.moveDown and 1 or faults.raise
    if joint == faults.erratic then
        share = share * faults.erraticShare
    end
    return share
end

---
function RMS_Breakdowns.slowImplementLifts(self, superFunc, dt, ...)
    local rootVehicle = self:getRootVehicle()
    local spec = getLoadedSpec(rootVehicle)
    local faults
    if spec ~= nil then
        local effects = spec.faultEffects
        faults = { raise = getHydraulicSpeedShare(rootVehicle, effects),
            isLiftFailed = effects.LIFT_CONTROL_FAILURE ~= nil, blocked = getHydraulicTarget(spec, "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM"),
            armrestBlocked = getHydraulicTarget(spec, "ARMREST_FUNCTION_BLOCKED"),
            erratic = getHydraulicTarget(spec, "HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM"),
            erraticShare = getErraticShare(effects.HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM) }
    end

    local attacherSpec = self.spec_attacherJoints
    hitchPass = hitchPass + 1
    for _, implement in pairs(attacherSpec.attachedImplements) do
        local joint = attacherSpec.attacherJoints[implement.jointDescIndex]
        if implement.object ~= nil and RMS_Utils.getIsHydraulicLiftJoint(joint) then
            setJointSpeedShare(joint, faults ~= nil and getLiftJointShare(joint, faults) or 1, implement.object)
        end
        local entry = slowedJoints[joint]
        if entry ~= nil then
            entry.pass = hitchPass
        end
    end
    if next(slowedJoints) ~= nil then
        for _, joint in ipairs(attacherSpec.attacherJoints) do
            local entry = slowedJoints[joint]
            if entry ~= nil and entry.pass ~= hitchPass then
                -- a free joint takes the next implement at its own speed
                setJointSpeedShare(joint, 1, nil)
            end
        end
    end
    superFunc(self, dt, ...)
end

---
function RMS_Breakdowns.setJointMoveDown(self, superFunc, jointDescIndex, moveDown, noEventSend)
    if RMS_Hitch.refuseJointMove(self, jointDescIndex, moveDown, noEventSend) then
        return false
    end
    local rootVehicle = self:getRootVehicle()
    local spec = getLoadedSpec(rootVehicle)
    local joint = self.spec_attacherJoints.attacherJoints[jointDescIndex]
    if spec ~= nil and joint ~= nil then
        local isWorked = joint.allowsLowering and joint.moveDown ~= moveDown
        for _, effectKey in ipairs({ "HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM", "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM", "ARMREST_FUNCTION_BLOCKED" }) do
            setHydraulicTargetSeen(rootVehicle, isWorked and joint == getHydraulicTarget(spec, effectKey), effectKey)
        end
    end
    return superFunc(self, jointDescIndex, moveDown, noEventSend)
end

---Slows or stops the hydraulic cylinders by the faults of the machine
-- @param table self vehicle
-- @param function superFunc original function
-- @param float dt time since the last call (ms)
-- @param any ... further arguments of the game's function
function RMS_Breakdowns.slowMovingTools(self, superFunc, dt, ...)
    local rootVehicle = self:getRootVehicle()
    local spec = getLoadedSpec(rootVehicle)
    if spec == nil then
        superFunc(self, dt, ...)
        return
    end

    local effects = spec.faultEffects
    local speed = getHydraulicSpeedShare(rootVehicle, effects)
    local erratic = getHydraulicTarget(spec, "HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM")
    local blocked = getHydraulicTarget(spec, "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM")
    local armrestBlocked = getHydraulicTarget(spec, "ARMREST_FUNCTION_BLOCKED")
    local loader = effects.LOADER_CONTROL_SYMPTOM
    local stockSpeeds = {}
    for _, tool in ipairs(self.spec_cylindered.movingTools) do
        if RMS_Utils.getIsHydraulicMovingTool(tool) then
            local share = speed
            if tool == erratic then
                share = share * getErraticShare(effects.HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM)
                setHydraulicTargetSeen(rootVehicle, tool.move ~= 0, "HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM")
            end
            if tool == blocked then
                share = 0
                setHydraulicTargetSeen(rootVehicle, tool.move ~= 0, "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM")
            end
            if tool == armrestBlocked then
                share = 0
            end
            if loader ~= nil and RMS_Utils.getIsLoaderMovingTool(tool) then
                share = share * (1 + loader.value)
            end
            if share ~= 1 then
                stockSpeeds[tool] = { tool.rotSpeed, tool.transSpeed, tool.animSpeed }
                tool.rotSpeed = tool.rotSpeed ~= nil and tool.rotSpeed * share or nil
                tool.transSpeed = tool.transSpeed ~= nil and tool.transSpeed * share or nil
                tool.animSpeed = tool.animSpeed ~= nil and tool.animSpeed * share or nil
            end
        end
    end

    superFunc(self, dt, ...)

    for tool, speeds in pairs(stockSpeeds) do
        tool.rotSpeed, tool.transSpeed, tool.animSpeed = speeds[1], speeds[2], speeds[3]
    end
end

---
function RMS_Breakdowns.slowJointControl(self, superFunc, dt, ...)
    local controlSpec = self.spec_attacherJointControl
    local joint = controlSpec.jointDesc
    if joint ~= nil then
        local rootVehicle = self:getRootVehicle()
        local spec = getLoadedSpec(rootVehicle)
        setJointSpeedShare(joint, spec ~= nil and getHydraulicSpeedShare(rootVehicle, spec.faultEffects) or 1, self)
        local range = math.abs(joint.upperAlpha - joint.lowerAlpha)
        if range == 0 then
            -- no height left to move to
            controlSpec.heightTargetAlpha = -1
        elseif controlSpec.heightTargetAlpha ~= -1 and not (joint.moveTime > 0) then
            -- the game divides the height step by this time
            local entry = slowedJoints[joint]
            joint.moveTime = getSlowedTime(getStockMoveDefaultTime(joint) * range, entry ~= nil and entry.share or 1)
        end
    end
    superFunc(self, dt, ...)
end

---Spaces the blows of a hydraulic hammer by the pump faults
-- @param table self vehicle
-- @param function superFunc original function
-- @param any ... arguments of the game's function
-- @return any result what the game's function returns, false without pump
function RMS_Breakdowns.slowHammer(self, superFunc, ...)
    local rootVehicle = self:getRootVehicle()
    local spec = getLoadedSpec(rootVehicle)
    local share = spec ~= nil and getHydraulicSpeedShare(rootVehicle, spec.faultEffects) or 1
    if share == 1 then
        return superFunc(self, ...)
    elseif share <= 0 then
        return false
    end

    local workNode = self.spec_hydraulicHammer.workNode
    local intervalMin, intervalMax = workNode.hitIntervalMin, workNode.hitIntervalMax
    workNode.hitIntervalMin, workNode.hitIntervalMax = math.ceil(intervalMin / share), math.ceil(intervalMax / share)
    local result = superFunc(self, ...)
    workNode.hitIntervalMin, workNode.hitIntervalMax = intervalMin, intervalMax
    return result
end

AttacherJoints.onUpdateTick = Utils.overwrittenFunction(AttacherJoints.onUpdateTick, RMS_Breakdowns.slowImplementLifts)
AttacherJoints.setJointMoveDown = Utils.overwrittenFunction(AttacherJoints.setJointMoveDown, RMS_Breakdowns.setJointMoveDown)
Cylindered.onUpdate = Utils.overwrittenFunction(Cylindered.onUpdate, RMS_Breakdowns.slowMovingTools)
AttacherJointControl.onUpdate = Utils.overwrittenFunction(AttacherJointControl.onUpdate,
    RMS_Breakdowns.slowJointControl)
HydraulicHammer.hydraulicHammerRaycastCallback = Utils.overwrittenFunction(HydraulicHammer.hydraulicHammerRaycastCallback,
    RMS_Breakdowns.slowHammer)

RMS_Breakdowns.EFFECT_HANDLERS.MAX_SPEED_CHANGE = {}

---Lowers the speed limit by worn harvest organs and top speed faults
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param boolean onlyIfWorking only if working
-- @return float limit speed limit (km/h)
-- @return boolean doCheckSpeedLimit do check speed limit
function RMS_Breakdowns.getSpeedLimitOverwrite(vehicle, superFunc, onlyIfWorking)
    local speedLimit, doCheckSpeedLimit = superFunc(vehicle, onlyIfWorking)
    local spec = getLoadedSpec(vehicle)
    if spec == nil then
        return speedLimit, doCheckSpeedLimit
    end
    local effects = spec.faultEffects

    local throughput = effects.HARVEST_THROUGHPUT_LIMIT
    if throughput ~= nil and speedLimit < math.huge and vehicle:getIsTurnedOn() then
        speedLimit = speedLimit * (1 - throughput.value)
    end

    local topSpeed = effects.MAX_SPEED_CHANGE
    if topSpeed ~= nil then
        if speedLimit == math.huge then
            speedLimit = vehicle:getMotor().maxForwardSpeedOrigin * 3.6
        end
        speedLimit = speedLimit - speedLimit * topSpeed.value
    end
    return speedLimit, doCheckSpeedLimit
end

-- {spec field, value at rest, lowest value}, rest + effect value
local SPEC_VALUES = {
    ENGINE_HEAT_CHANGE = { "faultEngineHeat", 0 },
    TRANSMISSION_HEAT_CHANGE = { "faultGearboxHeat", 0 },
    HYDRAULIC_HEAT_CHANGE = { "extraHydraulicHeat", 0 },
    ELECTRICAL_LEAKAGE_SYMPTOM = { "circuitLeakageFactor", 0 },
    ELECTRICAL_CONTACT_RESISTANCE_SYMPTOM = { "circuitResistanceFactor", 0 },
    COOLANT_LEAK_RATE = { "coolantLeakRate", 0 },
    ENGINE_OIL_LEAK_RATE = { "engineOilLeakRate", 0 },
    TRANSMISSION_OIL_LEAK_RATE = { "transmissionOilLeakRate", 0 },
    HYDRAULIC_FLUID_LEAK_RATE = { "hydraulicFluidLeakRate", 0 },
    OIL_PRESSURE_LOSS = { "oilPressureLoss", 0 },
    THERMOSTAT_HEALTH_CHANGE = { "thermostatShare", 1 },
    RADIATOR_HEALTH_CHANGE = { "radiatorShare", 1 },
    FAN_CLUTCH_CHANGE = { "fanClutchShare", 1 },
    BATTERY_HEALTH_CHANGE = { "batteryShare", 1, 0 },
    ALTERNATOR_HEALTH_CHANGE = { "alternatorShare", 1, 0 },
    STARTER_HEALTH_CHANGE = { "starterHealth", 1 }
}

for effectKey, field in pairs(SPEC_VALUES) do
    local name, rest, lowest = field[1], field[2], field[3] or -math.huge
    RMS_Breakdowns.EFFECT_HANDLERS[effectKey] = {
        apply = function(vehicle, effect) vehicle.spec_RealisticMechanicalSystems[name] = math.max(rest + effect.value, lowest) end,
        remove = function(vehicle) vehicle.spec_RealisticMechanicalSystems[name] = rest end
    }
end

---Sets the drag of the park brake
-- @param table vehicle vehicle
-- @param float drag drag
local function setParkBrakeDrag(vehicle, drag)
    vehicle.spec_RealisticMechanicalSystems.parkBrakeDrag = drag
    RMS_Drivetrain.refreshParkBrakePedal(vehicle)
end

RMS_Breakdowns.EFFECT_HANDLERS.PARK_BRAKE_DRAG_SYMPTOM = {
    apply = function(vehicle, effect) setParkBrakeDrag(vehicle, effect.value) end,
    remove = function(vehicle) setParkBrakeDrag(vehicle, 0) end
}

RMS_Breakdowns.EFFECT_HANDLERS.THERMOSTAT_STUCK_SYMPTOM = {
    apply = function(vehicle, effect) vehicle.spec_RealisticMechanicalSystems.thermostatHeldAt = effect.parameters.stuckPosition end,
    remove = function(vehicle) vehicle.spec_RealisticMechanicalSystems.thermostatHeldAt = nil end
}

---Swings the idle around the stock one, a share of it over a period
-- @param table vehicle vehicle
-- @param table swing state of the swing
-- @param table effect effect of the swing
-- @param float dt time of the step (ms)
local function swingIdle(vehicle, swing, effect, dt)
    swing.timer = swing.timer + dt
    local stockIdle = vehicle.spec_RealisticMechanicalSystems.stockIdleRpm
    vehicle:getMotor().minRpm = stockIdle * (1 + effect.value * math.sin(2 * math.pi * swing.timer / effect.parameters.period))
end

---Starts an idle swing, the stock idle kept while either swing runs
-- @param table vehicle vehicle
-- @param string effectKey effect
-- @param function update update run each step
local function startIdleSwing(vehicle, effectKey, update)
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.stockIdleRpm = spec.stockIdleRpm or vehicle:getMotor().minRpm
    startFrameUpdate(vehicle, effectKey, update)
end

---Stops an idle swing, the stock idle back
-- @param table vehicle vehicle
-- @param string effectKey effect
-- @param string otherName effect of the other swing
local function stopIdleSwing(vehicle, effectKey, otherName)
    local spec = vehicle.spec_RealisticMechanicalSystems
    stopFrameUpdate(vehicle, effectKey)
    if spec.stockIdleRpm ~= nil then
        vehicle:getMotor().minRpm = spec.stockIdleRpm
    end
    if spec.faultEffects[otherName] == nil then
        spec.stockIdleRpm = nil
    end
end

---Swings the idle of a standing machine, parameters {period in ms}
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateIdleHunting(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local swing = getEffectState(vehicle, "IDLE_HUNTING_SYMPTOM")
    if vehicle:getIsMotorStarted() and vehicle:getLastSpeed() < 0.01 then
        swingIdle(vehicle, swing, spec.faultEffects.IDLE_HUNTING_SYMPTOM, dt)
    elseif vehicle:getMotor().minRpm ~= spec.stockIdleRpm then
        vehicle:getMotor().minRpm = spec.stockIdleRpm
        swing.timer = 0
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.IDLE_HUNTING_SYMPTOM = {
    apply = function(vehicle) startIdleSwing(vehicle, "IDLE_HUNTING_SYMPTOM", updateIdleHunting) end,
    remove = function(vehicle) stopIdleSwing(vehicle, "IDLE_HUNTING_SYMPTOM", "GLOW_PLUG_COLD_IDLE_SYMPTOM") end
}

---Swings the idle of a cold engine on bad glow plugs, unless the idle already hunts
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateGlowPlugColdIdle(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local swing = getEffectState(vehicle, "GLOW_PLUG_COLD_IDLE_SYMPTOM")
    local isHunting = spec.faultEffects.IDLE_HUNTING_SYMPTOM ~= nil
    if spec.preheatColdStartFaultSeverity >= 2 and spec.rawCoolantTemp < RMS_Config.SYSTEMS.ENGINE.COLD_TEMPERATURE
        and vehicle:getIsMotorStarted() and vehicle:getLastSpeed() < 0.01 and not isHunting then
        swingIdle(vehicle, swing, spec.faultEffects.GLOW_PLUG_COLD_IDLE_SYMPTOM, dt)
        return
    end
    swing.timer = 0
    if not isHunting then
        vehicle:getMotor().minRpm = spec.stockIdleRpm
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.GLOW_PLUG_COLD_IDLE_SYMPTOM = {
    apply = function(vehicle) startIdleSwing(vehicle, "GLOW_PLUG_COLD_IDLE_SYMPTOM", updateGlowPlugColdIdle) end,
    remove = function(vehicle) stopIdleSwing(vehicle, "GLOW_PLUG_COLD_IDLE_SYMPTOM", "IDLE_HUNTING_SYMPTOM") end
}

---Returns the loops and the volume a sample was loaded with, kept before RMS changes them
-- @param table sample sample
-- @return table loaded loops and volumeScale
local function keepLoadedSample(sample)
    sample.rmsLoaded = sample.rmsLoaded or { loops = sample.loops, volumeScale = sample.volumeScale }
    return sample.rmsLoaded
end

---Stops a noise and puts its sample back as loaded
-- @param table sample sample
local function silenceNoise(sample)
    local loaded = keepLoadedSample(sample)
    RMS_SoundManager.setSamplePlaying(sample, false, 0, 0)
    RMS_SoundManager.setSampleVolumeOffset(sample, 0)
    RMS_SoundManager.setSamplePitchOffset(sample, 0)
    sample.loops, sample.volumeScale = loaded.loops, loaded.volumeScale
end

local NOISE_ATTACK_MS = 220
local NOISE_RELEASE_MS = 520
local NOISE_MIN_VOLUME = 0.02
local TURBO_BOOST_START = 0.02

---Returns the noise eased toward the share of its cause, faster in than out
-- @param table noise state of the noise
-- @param float target share of its cause, 0 to 1
-- @param float dt time of the step (ms)
-- @return float gate share, 0 to 1
local function easeNoiseGate(noise, target, dt)
    local gate = noise.gate or 0
    local share = math.min(dt / (target > gate and NOISE_ATTACK_MS or NOISE_RELEASE_MS), 1)
    noise.gate = gate + (target - gate) * share
    return noise.gate
end

local KNOCK_RECORDING_RPM = { engineKnock = 670, pistonSlap = 580, valveClatter = 710, injectorKnock = 1620, highPressurePump = 800 }
local CRANK_DRIVEN_NOISES = { waterPumpBearing = true, accessoryBelt = true, fanClutchRoar = true, fanBladeImbalance = true,
    transmissionPump = true, hydraulicPump = true, engineKnock = true, pistonSlap = true, valveClatter = true,
    highPressurePump = true }
-- {full speed in m/s, pitch at full speed, exponent, pitch of the load}
local SPEED_PITCH = {
    hubBearingRumble = { 15.0, 0.12, 1.10, 0.03 },
    lockedWheelGrind = { 12.0, 0.06, 1.05, 0.05 },
    trackClatter = { 15.0, 0.08, 1.05, 0.02 },
    trackRoller = { 15.0, 0.12, 1.10, 0.03 },
    gearWhineNoise = { 15.0, 0.12, 1.10, 0.03 },
    gearboxBearingNoise = { 15.0, 0.12, 1.10, 0.03 },
    hydrostaticWhine = { 15.0, 0.12, 1.10, 0.03 },
    electricMotorBearing = { 15.0, 0.12, 1.10, 0.03 },
    parkBrakeDrag = { 12.0, 0.06, 1.05, 0.05 }
}
local FIXED_PITCH = { steeringOrbitrol = true, coolantSteam = true, gasLeak = true }
local CLUNK_MEAN_SECONDS = 1.2
local CLUNK_LOAD_MS = 500
local BUMP_STROKE_MS = 500

---Tells whether the steering moves
-- @param table vehicle vehicle
-- @param table noise state of the noise
-- @return boolean isMoving true while it moves
local function getIsSteeringMoving(vehicle, noise)
    local lastRotatedTime = noise.rotatedTime or vehicle.rotatedTime
    noise.rotatedTime = vehicle.rotatedTime
    return vehicle.rotatedTime ~= lastRotatedTime
end

---Tells whether a loader arm moves
-- @param table vehicle vehicle
-- @param table noise state of the noise
-- @return boolean isMoving true while one moves
local function getIsLoaderMoving(vehicle, noise)
    noise.positions = noise.positions or {}
    local isMoving = false
    for _, tool in ipairs(vehicle.spec_cylindered.movingTools) do
        if RMS_Utils.getIsLoaderMovingTool(tool) then
            local position = tool.curRot[tool.rotationAxis] + tool.curTrans[tool.translationAxis]
            isMoving = isMoving or noise.positions[tool] ~= nil and position ~= noise.positions[tool]
            noise.positions[tool] = position
        end
    end
    return isMoving
end

---Tells whether the front shafts take up their play as the drive changes direction
-- @param table vehicle vehicle
-- @param table noise state of the noise
-- @param float dt time of the step (ms)
-- @return boolean isTakenUp true while they take it up
local function getIsFrontDriveTakenUp(vehicle, noise, dt)
    local direction = vehicle:getLastSpeed() > 0.5 and vehicle.movingDirection or 0
    local isDriven = RMS_Drivetrain.getIsFrontAxleDriven(vehicle)
    if direction ~= 0 and direction ~= (noise.direction or 0) and isDriven then
        noise.loadedFor = CLUNK_LOAD_MS
    end
    noise.direction = direction
    noise.loadedFor = isDriven and math.max((noise.loadedFor or 0) - dt, 0) or 0
    return noise.loadedFor > 0
end

---Tells whether the cab bumps, a wheel stroking faster than its travel in half a second
-- @param table vehicle vehicle
-- @param table noise state of the noise
-- @param float dt time of the step (ms)
-- @return boolean isBumping true while it bumps
local function getIsCabBumping(vehicle, noise, dt)
    noise.lengths = noise.lengths or {}
    for index, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local length = wheel.physics.netInfo.suspensionLength
        local lastLength = noise.lengths[index] or length
        noise.lengths[index] = length
        if math.abs(length - lastLength) / wheel.physics.suspTravel > dt / BUMP_STROKE_MS then
            noise.loadedFor = CLUNK_LOAD_MS
        end
    end
    noise.loadedFor = math.max((noise.loadedFor or 0) - dt, 0)
    return noise.loadedFor > 0
end

---Creates the handler of worn joints knocking while their part moves, louder as they wear
-- @param string effectKey effect
-- @param string sampleName sample
-- @param function getIsMoving tells whether the part moves
-- @return table handler apply and remove
local function newClunkHandler(effectKey, sampleName, getIsMoving)
    ---Knocks by chance while the part moves
    -- @param table vehicle vehicle
    -- @param float dt time of the step (ms)
    local function update(vehicle, dt)
        local spec = vehicle.spec_RealisticMechanicalSystems
        local effect, sample = spec.faultEffects[effectKey], spec.samples[sampleName]
        if sample == nil or not vehicle:getIsMotorStarted() then
            return
        end
        if getIsMoving(vehicle, getEffectState(vehicle, effectKey), dt)
            and math.random() < RMS_Utils.getFrameChance(dt, CLUNK_MEAN_SECONDS / effect.value / 60) then
            sample.volumeScale = keepLoadedSample(sample).volumeScale * effect.value
            RMS_SoundManager.playSample(sample)
        end
    end
    return {
        apply = function(vehicle) startFrameUpdate(vehicle, effectKey, update) end,
        remove = function(vehicle) stopFrameUpdate(vehicle, effectKey) end
    }
end

-- each gate turns a reading of the machine into the share of the noise
local NOISE_GATES = {
    boost = function(_, _, reading) return math.clamp((reading.boost - TURBO_BOOST_START) / (1 - TURBO_BOOST_START), 0, 1) end,
    speed = function(_, _, reading) return math.clamp((reading.speed - 0.2) / 1.8, 0, 1) end,
    pto = function(_, _, reading) return reading.pto.isActive and reading.pto.rpm > 0 and 1 or 0 end,
    harvest = function(vehicle) return vehicle.getIsTurnedOn ~= nil and vehicle:getIsTurnedOn() and 1 or 0 end,
    steer = function(vehicle, noise) return getIsSteeringMoving(vehicle, noise) and 1 or 0 end,
    hot = function(_, _, reading) return reading.hot end
}

---Returns the pitch of a noise by its cause
-- @param string sampleName sample
-- @param table reading reading of the machine
-- @param float gate share of the noise, 0 to 1
-- @return float pitch pitch offset
local function getNoisePitch(sampleName, reading, gate)
    local speedPitch = SPEED_PITCH[sampleName]
    if KNOCK_RECORDING_RPM[sampleName] ~= nil then
        return reading.lastRpm / KNOCK_RECORDING_RPM[sampleName] - 1
    elseif sampleName == "turboWhine" then
        local boost = math.clamp((reading.boost - TURBO_BOOST_START) / (1 - TURBO_BOOST_START), 0, 1)
        return (0.20 * boost + 0.16 * (reading.rpm ^ 1.20) * boost + 0.03 * reading.load * boost) * gate
    elseif speedPitch ~= nil then
        local speed = math.clamp(reading.speed / speedPitch[1], 0, 1)
        return (speedPitch[2] * (speed ^ speedPitch[3]) + speedPitch[4] * reading.load * speed) * gate
    elseif FIXED_PITCH[sampleName] then
        return 0
    end
    local intensity = (0.30 + 0.70 * reading.rpm) * (0.65 + 0.35 * reading.load) * (0.70 + 0.30 * reading.hot)
    return 0.24 * (reading.rpm ^ 1.35) + 0.04 * intensity * reading.rpm
end

---Reads the engine speed, load and heat a noise follows, as shares
-- @param table vehicle vehicle
-- @param table motor motor
-- @param string? gateName gate of the noise
-- @param float crankRpm engine speed the starter gives (rpm), 0 while it does not turn the engine
-- @param float dt time of the step (ms)
-- @return table reading reading of the machine
local function readNoiseCause(vehicle, motor, gateName, crankRpm, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local reading = { dt = dt, lastRpm = math.max(motor:getLastModulatedMotorRpm(), crankRpm),
        load = math.clamp(RMS_Utils.getEngineLoadShare(vehicle), 0, 1),
        boost = math.clamp(motor.lastTurboScale, 0, 1), hot = math.clamp((spec.coolantTemp - 70) / 40, 0, 1),
        speed = vehicle:getLastSpeed() / 3.6 }
    local rpm = reading.lastRpm
    if gateName == "pto" then
        reading.pto = RMS_Utils.getConnectedPtoData(vehicle)
        rpm = math.max(reading.pto.rpm, 0) * motor:getPtoMotorRpmRatio()
    end
    reading.rpm = math.clamp((rpm - motor.minRpm) / math.max(motor.maxRpm - motor.minRpm, 1), 0, 1)
    return reading
end

---Creates the handler of a worn part sounding while the engine runs, or while the starter turns a part the crankshaft drives, gated by what moves it
-- @param string effectKey effect
-- @param string sampleName sample
-- @param string? gateName gate of the noise, nil while the engine runs
-- @return table handler apply and remove
local function newEngineNoiseHandler(effectKey, sampleName, gateName)
    ---Plays the noise at the volume and pitch of its cause
    -- @param table vehicle vehicle
    -- @param float dt time of the step (ms)
    local function update(vehicle, dt)
        local spec = vehicle.spec_RealisticMechanicalSystems
        local sample = spec.samples[sampleName]
        if sample == nil then
            return
        end
        local noise = getEffectState(vehicle, effectKey)
        local crankSpeed = 0
        if CRANK_DRIVEN_NOISES[sampleName] and RMS_Start.getIsCranking(vehicle) then
            crankSpeed = RMS_Electrical.getCrankingSpeed(vehicle)
        end
        if not vehicle:getIsMotorStarted() and crankSpeed <= 0 then
            silenceNoise(sample)
            noise.gate = nil
            return
        end

        local motor = vehicle.spec_motorized.motor
        local reading = readNoiseCause(vehicle, motor, gateName, RMS_Electrical.getCrankingRpm(vehicle, crankSpeed), dt)
        local volume = math.clamp(spec.faultEffects[effectKey].value, 0, 2)
        local gate = 1
        if gateName ~= nil then
            gate = easeNoiseGate(noise, NOISE_GATES[gateName](vehicle, noise, reading), dt)
            volume = volume * gate
        end
        if volume <= NOISE_MIN_VOLUME then
            if gateName == nil or gate <= 0.001 then
                silenceNoise(sample)
                noise.gate = nil
                return
            end
            volume = NOISE_MIN_VOLUME
        end

        sample.volumeScale = keepLoadedSample(sample).volumeScale * volume
        sample.loops = 0
        RMS_SoundManager.setSamplePlaying(sample, true)
        RMS_SoundManager.setSampleVolumeOffset(sample, 0)
        RMS_SoundManager.setSamplePitchOffset(sample, getNoisePitch(sampleName, reading, gate))
    end

    return {
        apply = function(vehicle) startFrameUpdate(vehicle, effectKey, update) end,
        remove = function(vehicle)
            local sample = vehicle.spec_RealisticMechanicalSystems.samples[sampleName]
            if sample ~= nil then
                silenceNoise(sample)
            end
            stopFrameUpdate(vehicle, effectKey)
        end
    }
end

-- effect id, sample, gate: what lets the noise be heard
for _, noise in ipairs({
    { "ENGINE_KNOCKING_NOISE_SYMPTOM", "engineKnock" },
    { "VALVE_TRAIN_NOISE_SYMPTOM", "valveClatter" },
    { "TURBO_WHISTLE_NOISE_SYMPTOM", "turboWhine", "boost" },
    { "FAN_CLUTCH_NOISE_SYMPTOM", "fanClutchRoar" },
    { "FAN_BLADE_NOISE_SYMPTOM", "fanBladeImbalance" },
    { "TRACK_CLATTER_NOISE_SYMPTOM", "trackClatter", "speed" },
    { "WHEEL_HUB_BEARING_NOISE_SYMPTOM", "hubBearingRumble", "speed" },
    { "WHEEL_SEIZURE_GRIND_NOISE_SYMPTOM", "lockedWheelGrind", "speed" },
    { "PTO_BEARING_NOISE_SYMPTOM", "ptoBearingNoise", "pto" },
    { "GEAR_WHINE_NOISE_SYMPTOM", "gearWhineNoise", "speed" },
    { "GEARBOX_BEARING_NOISE_SYMPTOM", "gearboxBearingNoise", "speed" },
    { "PISTON_SLAP_NOISE_SYMPTOM", "pistonSlap" },
    { "INJECTOR_KNOCK_NOISE_SYMPTOM", "injectorKnock" },
    { "HIGH_PRESSURE_PUMP_NOISE_SYMPTOM", "highPressurePump" },
    { "BELT_SQUEAL_NOISE_SYMPTOM", "accessoryBelt" },
    { "WATER_PUMP_BEARING_NOISE_SYMPTOM", "waterPumpBearing" },
    { "TRANSMISSION_PUMP_NOISE_SYMPTOM", "transmissionPump" },
    { "HYDROSTATIC_WHINE_NOISE_SYMPTOM", "hydrostaticWhine", "speed" },
    { "HYDRAULIC_PUMP_NOISE_SYMPTOM", "hydraulicPump" },
    { "COOLANT_STEAM_NOISE_SYMPTOM", "coolantSteam", "hot" },
    { "GAS_LEAK_NOISE_SYMPTOM", "gasLeak" },
    { "PARK_BRAKE_DRAG_NOISE_SYMPTOM", "parkBrakeDrag", "speed" },
    { "STEERING_ORBITROL_NOISE_SYMPTOM", "steeringOrbitrol", "steer" },
    { "TRACK_ROLLER_NOISE_SYMPTOM", "trackRoller", "speed" },
    { "PTO_SPLINES_NOISE_SYMPTOM", "ptoSplines", "pto" },
    { "HARVEST_BEARING_NOISE_SYMPTOM", "ptoBearingNoise", "harvest" },
    { "HEADER_BELT_SQUEAL_NOISE_SYMPTOM", "headerBelt", "harvest" },
    { "ELECTRIC_MOTOR_BEARING_NOISE_SYMPTOM", "electricMotorBearing", "speed" }
}) do
    RMS_Breakdowns.EFFECT_HANDLERS[noise[1]] = newEngineNoiseHandler(noise[1], noise[2], noise[3])
end

-- circuit = {effect of the pump's faults, sample}
local AERATION_WHINES = { gearboxOil = { "TRANSMISSION_PUMP_NOISE_SYMPTOM", "transmissionPump" },
    hydraulicOil = { "HYDRAULIC_PUMP_NOISE_SYMPTOM", "hydraulicPump" } }
local AERATION_WHINE_VOLUME = 0.8

---Makes a pump whine while it draws air, its faults aside
-- @param table vehicle vehicle
function RMS_Breakdowns.updateAerationWhines(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    for circuit, whine in pairs(AERATION_WHINES) do
        local sample = spec.samples[whine[2]]
        if sample ~= nil and spec.faultEffects[whine[1]] == nil then
            local isWhining = spec.pickupUncovered[circuit] == true and vehicle:getIsMotorStarted()
            if isWhining then
                sample.volumeScale = keepLoadedSample(sample).volumeScale * AERATION_WHINE_VOLUME
                sample.loops = 0
                RMS_SoundManager.setSamplePlaying(sample, true)
            elseif spec.aerationWhining[circuit] then
                silenceNoise(sample)
            end
            spec.aerationWhining[circuit] = isWhining
        else
            spec.aerationWhining[circuit] = false
        end
    end
end

---Makes the slip clutch of a header heard while it slips
-- @param table vehicle vehicle
function RMS_Breakdowns.updateHeaderSlip(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local sample = spec.samples.headerSlipClutch
    if sample == nil then
        return
    end
    local isSlipping = spec.isHeaderSlipping and vehicle:getIsMotorStarted()
    if isSlipping then
        keepLoadedSample(sample)
        sample.loops = 0
        RMS_SoundManager.setSamplePlaying(sample, true)
    elseif spec.isHeaderSlipHeard then
        silenceNoise(sample)
    end
    spec.isHeaderSlipHeard = isSlipping
end

RMS_Breakdowns.EFFECT_HANDLERS.STEERING_LINKAGE_NOISE_SYMPTOM = newClunkHandler("STEERING_LINKAGE_NOISE_SYMPTOM",
    "steeringLinkage", getIsSteeringMoving)
RMS_Breakdowns.EFFECT_HANDLERS.STEERING_KNUCKLE_NOISE_SYMPTOM = newClunkHandler("STEERING_KNUCKLE_NOISE_SYMPTOM",
    "steeringKnuckle", getIsSteeringMoving)
RMS_Breakdowns.EFFECT_HANDLERS.LOADER_PINS_NOISE_SYMPTOM = newClunkHandler("LOADER_PINS_NOISE_SYMPTOM", "loaderPins",
    getIsLoaderMoving)
RMS_Breakdowns.EFFECT_HANDLERS.FRONT_AXLE_SHAFT_NOISE_SYMPTOM = newClunkHandler("FRONT_AXLE_SHAFT_NOISE_SYMPTOM",
    "frontAxleShaft", getIsFrontDriveTakenUp)
RMS_Breakdowns.EFFECT_HANDLERS.CAB_DAMPER_NOISE_SYMPTOM = newClunkHandler("CAB_DAMPER_NOISE_SYMPTOM", "cabDamper",
    getIsCabBumping)

---Creates the handler of a part bursting, heard once, never again from a save or a join
-- @param string effectKey effect
-- @param string sampleName sample
-- @param function getIsDriven tells whether the part is driven
-- @return table handler apply and remove
local function newBurstSoundHandler(effectKey, sampleName, getIsDriven)
    return {
        apply = function(vehicle, _, _, isRestoring)
            local burst = getEffectState(vehicle, effectKey)
            if burst.status == "IDLE" then
                burst.status = "BURST"
                if not isRestoring and getIsDriven(vehicle) then
                    RMS_SoundManager.playSample(vehicle.spec_RealisticMechanicalSystems.samples[sampleName])
                end
            end
        end,
        remove = function(vehicle) stopFrameUpdate(vehicle, effectKey) end
    }
end

RMS_Breakdowns.EFFECT_HANDLERS.HOSE_BURST_NOISE_SYMPTOM = newBurstSoundHandler("HOSE_BURST_NOISE_SYMPTOM", "hoseBurst",
    function(vehicle) return vehicle:getIsMotorStarted() end)
RMS_Breakdowns.EFFECT_HANDLERS.HEADER_SHAFT_BREAK_NOISE_SYMPTOM = newBurstSoundHandler("HEADER_SHAFT_BREAK_NOISE_SYMPTOM",
    "headerShaftBreak", function(vehicle) return vehicle:getIsMotorStarted() end)
RMS_Breakdowns.EFFECT_HANDLERS.PTO_SHAFT_BREAK_NOISE_SYMPTOM = newBurstSoundHandler("PTO_SHAFT_BREAK_NOISE_SYMPTOM", "ptoShaftBreak",
    function(vehicle)
        local ptoData = RMS_Utils.getConnectedPtoData(vehicle)
        return ptoData.isActive and ptoData.rpm > 0
    end)

---Drops the variator pressure by chance, parameters {duration in ms}
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updatePressureDrop(vehicle, dt)
    if not vehicle:getIsMotorStarted() or vehicle:getLastSpeed() <= 1 then
        return
    end
    local drop = getEffectState(vehicle, "CVT_PRESSURE_DROP_ODDS")
    local effect = vehicle.spec_RealisticMechanicalSystems.faultEffects.CVT_PRESSURE_DROP_ODDS
    if drop.timer > 0 then
        drop.timer = math.max(drop.timer - dt, 0)
    elseif vehicle.isServer and math.random() < RMS_Utils.getFrameChance(dt, effect.value) then
        drop.timer = math.max(effect.parameters.duration - dt, 0)
        RMS_Breakdowns.setEffectSeen(vehicle, "CVT_PRESSURE_DROP_ODDS")
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.CVT_PRESSURE_DROP_ODDS = {
    apply = function(vehicle)
        if vehicle:getMotor().minForwardGearRatio ~= nil then
            startFrameUpdate(vehicle, "CVT_PRESSURE_DROP_ODDS", updatePressureDrop)
        end
    end,
    remove = function(vehicle) stopFrameUpdate(vehicle, "CVT_PRESSURE_DROP_ODDS") end
}

---Stalls the engine by chance, the effect value a mean time in minutes; a helper drives on
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateEngineStalls(vehicle, dt)
    local effect = vehicle.spec_RealisticMechanicalSystems.faultEffects.ENGINE_STALLS_ODDS
    if vehicle.isServer and vehicle:getIsMotorStarted() and not vehicle:getIsAIActive()
        and math.random() < RMS_Utils.getFrameChance(dt, effect.value) then
        vehicle:stopMotor()
        RMS_EffectSyncEvent.send(vehicle, "ENGINE_STALLS_ODDS", "STALLED")
        showWarning(vehicle, "rms_fault_engine_stalled_message", 5000)
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.ENGINE_STALLS_ODDS = {
    apply = function(vehicle) startFrameUpdate(vehicle, "ENGINE_STALLS_ODDS", updateEngineStalls) end,
    remove = function(vehicle) stopFrameUpdate(vehicle, "ENGINE_STALLS_ODDS") end
}

RMS_Breakdowns.STOP_MESSAGES = {
    CRUISE_CONTROL_PARK_BRAKE = "rms_drivetrain_warning_parkbrake",
    CRUISE_CONTROL_UNAVAILABLE = "rms_fault_cruise_control_unavailable_message",
    PTO_AUTO_DISENGAGE_ODDS = "rms_fault_pto_auto_disengage_message",
    FRONT_PTO_AUTO_DISENGAGE_ODDS = "rms_fault_front_pto_auto_disengage_message",
    PTO_CLUTCH_SLIP_SYMPTOM = "rms_fault_pto_clutch_slip_message",
    FRONT_PTO_CLUTCH_SLIP_SYMPTOM = "rms_fault_front_pto_clutch_slip_message",
    HARVEST_BLOCKAGE_ODDS = "rms_fault_harvest_blockage_message",
    METAL_DETECTOR_TRIP_ODDS = "rms_fault_metal_detector_trip_message",
    HARVEST_FAILURE = "rms_fault_harvest_failure_message"
}

-- a harvester sounds as an organ stops or slows
RMS_Breakdowns.SHAFT_ALARMS = { HARVEST_BLOCKAGE_ODDS = true, METAL_DETECTOR_TRIP_ODDS = true, HARVEST_FAILURE = true,
    CHOPPER_FAILURE = true }

---Sounds the alarm in the cab of a harvester
-- @param table vehicle vehicle
function RMS_Breakdowns.soundShaftAlarm(vehicle)
    RMS_SoundManager.playSample(vehicle.spec_RealisticMechanicalSystems.samples.alarm)
end

---Creates the handler of a PTO engaged electrically dropping out, the effect value a mean time in s between two drops
-- @param string effectKey effect
-- @param string side rear or front
-- @return table handler apply and remove
local function newPtoDropHandler(effectKey, side)
    ---Drops the PTO by chance while it turns
    -- @param table vehicle vehicle
    -- @param float dt time of the step (ms)
    local function update(vehicle, dt)
        local effect = vehicle.spec_RealisticMechanicalSystems.faultEffects[effectKey]
        if vehicle.isServer and RMS_Utils.getHasElectricPtoEngagement(vehicle) and RMS_Utils.getConnectedPtoData(vehicle, side).isActive
            and math.random() < RMS_Utils.getFrameChance(dt, effect.value / 60) then
            RMS_Utils.setConnectedPtoConsumersTurnedOn(vehicle, false, side)
            RMS_Breakdowns.setEffectSeen(vehicle, effectKey)
            showWarning(vehicle, RMS_Breakdowns.STOP_MESSAGES[effectKey], 4000)
            RMS_EffectSyncEvent.send(vehicle, effectKey, "DISENGAGED")
        end
    end
    return {
        apply = function(vehicle) startFrameUpdate(vehicle, effectKey, update) end,
        remove = function(vehicle) stopFrameUpdate(vehicle, effectKey) end
    }
end

---Creates the handler of a worn PTO clutch engaged by hand, slipping under more torque than it holds, the effect value the
-- share of the engine torque it no longer holds
-- @param string effectKey effect
-- @param string side rear or front
-- @return table handler apply and remove
local function newPtoSlipHandler(effectKey, side)
    ---Stops the implements of the side once the clutch has slipped too long
    -- @param table vehicle vehicle
    -- @param float dt time of the step (ms)
    local function update(vehicle, dt)
        if not vehicle.isServer or RMS_Utils.getHasElectricPtoEngagement(vehicle) then
            return
        end
        local spec = vehicle.spec_RealisticMechanicalSystems
        local slip = getEffectState(vehicle, effectKey)
        local held = 1 - spec.faultEffects[effectKey].value
        if RMS_Utils.getPtoNativeCapacityData(vehicle, spec.ptoSides[side].demandTorque) <= held then
            slip.timer = 0
            return
        end
        slip.timer = slip.timer + dt
        if slip.timer >= RMS_Config.SYSTEMS.PTO.CLUTCH_SLIP_STALL_MS then
            slip.timer = 0
            RMS_Utils.setConnectedPtoConsumersTurnedOn(vehicle, false, side)
            RMS_Breakdowns.setEffectSeen(vehicle, effectKey)
            showWarning(vehicle, RMS_Breakdowns.STOP_MESSAGES[effectKey], 4000)
            RMS_EffectSyncEvent.send(vehicle, effectKey, "STALLED")
        end
    end
    return {
        apply = function(vehicle) startFrameUpdate(vehicle, effectKey, update) end,
        remove = function(vehicle) stopFrameUpdate(vehicle, effectKey) end
    }
end

---Creates the handler of a broken PTO, holding its consumers off
-- @param string effectKey effect
-- @param string side rear or front
-- @return table handler apply and remove
local function newPtoFailureHandler(effectKey, side)
    ---Holds the consumers of the PTO off
    -- @param table vehicle vehicle
    local function update(vehicle)
        if vehicle.isServer then
            -- the shaft asked to turn stays still
            if RMS_Utils.getConnectedPtoData(vehicle, side).isActive then
                RMS_Breakdowns.setEffectSeen(vehicle, effectKey)
            end
            RMS_Utils.setConnectedPtoConsumersTurnedOn(vehicle, false, side)
        end
    end
    return {
        apply = function(vehicle) startFrameUpdate(vehicle, effectKey, update) end,
        remove = function(vehicle) stopFrameUpdate(vehicle, effectKey) end
    }
end

RMS_Breakdowns.EFFECT_HANDLERS.PTO_AUTO_DISENGAGE_ODDS = newPtoDropHandler("PTO_AUTO_DISENGAGE_ODDS", "rear")
RMS_Breakdowns.EFFECT_HANDLERS.PTO_CLUTCH_SLIP_SYMPTOM = newPtoSlipHandler("PTO_CLUTCH_SLIP_SYMPTOM", "rear")
RMS_Breakdowns.EFFECT_HANDLERS.FRONT_PTO_CLUTCH_SLIP_SYMPTOM = newPtoSlipHandler("FRONT_PTO_CLUTCH_SLIP_SYMPTOM", "front")
RMS_Breakdowns.EFFECT_HANDLERS.PTO_FAILURE_SYMPTOM = newPtoFailureHandler("PTO_FAILURE_SYMPTOM", "rear")
RMS_Breakdowns.EFFECT_HANDLERS.FRONT_PTO_AUTO_DISENGAGE_ODDS = newPtoDropHandler("FRONT_PTO_AUTO_DISENGAGE_ODDS", "front")
RMS_Breakdowns.EFFECT_HANDLERS.FRONT_PTO_FAILURE = newPtoFailureHandler("FRONT_PTO_FAILURE", "front")
RMS_Breakdowns.EFFECT_HANDLERS.PTO_STUCK_ENGAGED_ODDS = {}
RMS_Breakdowns.EFFECT_HANDLERS.PTO_ENGAGEMENT_BLOCKED_ODDS = {}

---Lowers the threshing of a combine by a loss
-- @param table vehicle vehicle
-- @param float loss share of the threshing lost
local function setThreshingLoss(vehicle, loss)
    local spec_combine = vehicle.spec_combine
    if spec_combine == nil then
        return
    end
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.baseThreshingScale = spec.baseThreshingScale or spec_combine.threshingScale
    spec_combine.threshingScale = spec.baseThreshingScale * (1 - loss)
end

RMS_Breakdowns.EFFECT_HANDLERS.HARVEST_GRAIN_LOSS = {
    apply = function(vehicle, effect)
        setThreshingLoss(vehicle, math.clamp(effect.value, 0, RMS_Config.SYSTEMS.HARVEST.MAX_GRAIN_LOSS))
    end,
    remove = function(vehicle) setThreshingLoss(vehicle, 0) end
}

---Creates the applicator stopping the harvest by chance while crop feeds the machine, the effect value a mean time in minutes
-- @param string effectKey effect
-- @param boolean isBlockage true when the crop blocks the machine
-- @return table handler apply and remove
local function newHarvestStopHandler(effectKey, isBlockage)
    ---Stops the harvest by chance
    -- @param table vehicle vehicle
    -- @param float dt time of the step (ms)
    local function update(vehicle, dt)
        local spec = vehicle.spec_RealisticMechanicalSystems
        local state = spec.harvestState
        if vehicle.isServer and vehicle:getIsTurnedOn() and state ~= nil and (state.tonPerHour or 0) > 0
            and math.random() < RMS_Utils.getFrameChance(dt, spec.faultEffects[effectKey].value) then
            vehicle:setIsTurnedOn(false)
            if isBlockage then
                RealisticMechanicalSystems.onHeaderBlocked(vehicle)
            end
            RMS_Breakdowns.soundShaftAlarm(vehicle)
            showWarning(vehicle, RMS_Breakdowns.STOP_MESSAGES[effectKey], 4000)
            RMS_EffectSyncEvent.send(vehicle, effectKey, "STOPPED")
        end
    end
    return {
        apply = function(vehicle) startFrameUpdate(vehicle, effectKey, update) end,
        remove = function(vehicle) stopFrameUpdate(vehicle, effectKey) end
    }
end

RMS_Breakdowns.EFFECT_HANDLERS.HARVEST_BLOCKAGE_ODDS = newHarvestStopHandler("HARVEST_BLOCKAGE_ODDS", true)
RMS_Breakdowns.EFFECT_HANDLERS.METAL_DETECTOR_TRIP_ODDS = newHarvestStopHandler("METAL_DETECTOR_TRIP_ODDS", false)

---Stops the harvest on the alarm as the organ breaks
-- @param table vehicle vehicle
local function stopHarvest(vehicle)
    if vehicle.isServer and vehicle:getIsTurnedOn() then
        vehicle:setIsTurnedOn(false)
        RMS_Breakdowns.soundShaftAlarm(vehicle)
        showWarning(vehicle, RMS_Breakdowns.STOP_MESSAGES.HARVEST_FAILURE, 4000)
        RMS_EffectSyncEvent.send(vehicle, "HARVEST_FAILURE", "STOPPED")
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.HARVEST_FAILURE = {
    apply = function(vehicle) startFrameUpdate(vehicle, "HARVEST_FAILURE", stopHarvest) end,
    remove = function(vehicle) stopFrameUpdate(vehicle, "HARVEST_FAILURE") end
}

---Returns the crop in the combine, its grain tank first, then its last cut
-- @param table vehicle vehicle
-- @return table? fruitDesc crop
local function getCombineFruit(vehicle)
    local spec_combine = vehicle.spec_combine
    local fillType = vehicle:getFillUnitFillType(spec_combine.bufferFillUnitIndex or spec_combine.fillUnitIndex)
    local fruitType = g_fruitTypeManager:getFruitTypeIndexByFillTypeIndex(fillType)
    if fruitType == nil or fruitType == FruitType.UNKNOWN then
        fruitType = spec_combine.lastValidInputFruitType
    end
    return g_fruitTypeManager:getFruitTypeByIndex(fruitType)
end

---Tells whether a broken chopper meets a crop the game lays in a swath
-- @param table vehicle vehicle
-- @return boolean isLocked true for such a crop
local function getIsChopperLocked(vehicle)
    local spec = getLoadedSpec(vehicle)
    if spec == nil or spec.faultEffects.CHOPPER_FAILURE == nil or not vehicle.spec_combine.swath.isAvailable then
        return false
    end
    local fruitDesc = getCombineFruit(vehicle)
    return fruitDesc ~= nil and fruitDesc.hasWindrow == true
end

---Holds a broken chopper still: straw in a swath, or falling unchopped
-- @param table vehicle vehicle
local function updateChopperFailure(vehicle)
    local spec_combine = vehicle.spec_combine
    local state = RMS_Breakdowns.getEffectState(vehicle, "CHOPPER_FAILURE")
    if spec_combine == nil or not vehicle:getIsTurnedOn() then
        state.status, state.isStill = "IDLE", nil
        return
    end
    -- the game starts the chopper drive each time the threshing starts
    if vehicle.isClient and not state.isStill then
        state.isStill = true
        g_animationManager:stopAnimations(spec_combine.chopperAnimationNodes)
        g_soundManager:stopSample(spec_combine.samples.chopperStart)
        g_soundManager:stopSample(spec_combine.samples.chopperWork)
    end
    local fruitDesc = getCombineFruit(vehicle)
    if not vehicle.isServer or fruitDesc == nil then
        return
    end
    local isSwath = getIsChopperLocked(vehicle)
    if isSwath and not spec_combine.isSwathActive then
        vehicle:setIsSwathActive(true)
    end
    if state.status == "IDLE" then
        state.status = "ALARMED"
        RMS_Breakdowns.soundShaftAlarm(vehicle)
        RMS_EffectSyncEvent.send(vehicle, "CHOPPER_FAILURE", "BROKEN")
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.CHOPPER_FAILURE = {
    apply = function(vehicle) startFrameUpdate(vehicle, "CHOPPER_FAILURE", updateChopperFailure) end,
    remove = function(vehicle) stopFrameUpdate(vehicle, "CHOPPER_FAILURE") end
}

---Lets the straw of a broken chopper fall unchopped, stubble unshredded
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param table workArea work area
-- @param any ... further arguments of the game's function
-- @return any ... what the game's function returns, 0 and 0 with a broken chopper
function RMS_Breakdowns.processCombineChopperArea(vehicle, superFunc, workArea, ...)
    if vehicle.spec_RealisticMechanicalSystems.faultEffects.CHOPPER_FAILURE == nil then
        return superFunc(vehicle, workArea, ...)
    end
    local spec_combine = vehicle.spec_combine
    if not spec_combine.isSwathActive then
        local parameters = spec_combine.workAreaParameters
        parameters.droppedLiters = parameters.litersToDrop
    end
    return 0, 0
end

---Keeps the swath of a broken chopper, whoever asks to chop again
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param boolean isSwathActive new state
-- @param boolean? noEventSend true when the change came over the network
-- @param any ... further arguments of the game's function
-- @return any ... what the game's function returns
function RMS_Breakdowns.setIsSwathActive(vehicle, superFunc, isSwathActive, noEventSend, ...)
    if not isSwathActive and not noEventSend and getIsChopperLocked(vehicle) then
        return
    end
    return superFunc(vehicle, isSwathActive, noEventSend, ...)
end

---Tells the driver who asks to chop that the chopper is broken
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param any ... arguments of the game's function
-- @return any ... what the game's function returns
function RMS_Breakdowns.actionEventToggleChopper(vehicle, superFunc, ...)
    if vehicle.spec_combine.isSwathActive and getIsChopperLocked(vehicle) then
        showWarning(vehicle, "rms_fault_chopper_failure_message", 4000)
        return
    end
    return superFunc(vehicle, ...)
end

Combine.actionEventToggleChopper = Utils.overwrittenFunction(Combine.actionEventToggleChopper, RMS_Breakdowns.actionEventToggleChopper)

---Tells whether a vehicle is on the ISOBUS of the machine that tows it, by its own cable or through other implements
-- @param table vehicle vehicle
-- @param table rootVehicle machine that tows it
-- @param table? followed vehicles already followed, against a loop
-- @return boolean isOnBus true when it is
local function getIsOnIsobus(vehicle, rootVehicle, followed)
    if vehicle == rootVehicle then
        return true
    end
    followed = followed or {}
    local spec = vehicle.spec_connectionHoses
    if spec == nil or followed[vehicle] then
        return false
    end
    followed[vehicle] = true
    for _, hose in ipairs(spec.hoseNodes) do
        if hose.type ~= nil and string.lower(hose.type) == "isobus" then
            local target, owner, laid = hose.targetHose, hose.connectedObject, {}
            -- a cable laid along an implement goes on with the hose that implement lays towards its own machine
            while target ~= nil and target.isSkipNode and not laid[target] do
                laid[target] = true
                local laidHose = target.parentHose
                target = laidHose ~= nil and laidHose.targetHose or nil
                owner = laidHose ~= nil and laidHose.connectedObject or nil
            end
            if target ~= nil and not target.isSkipNode and owner ~= nil and getIsOnIsobus(owner, rootVehicle, followed) then
                return true
            end
        end
    end
    return false
end

---Tells whether a vehicle carries an ISOBUS cable, plugged or not
-- @param table vehicle vehicle
-- @return boolean hasCable true when it does
local function getHasIsobusCable(vehicle)
    local spec = vehicle.spec_connectionHoses
    for _, hose in ipairs(spec ~= nil and spec.hoseNodes or {}) do
        if hose.type ~= nil and string.lower(hose.type) == "isobus" then
            return true
        end
    end
    return false
end

---Returns why a machine may not be turned on, whatever asks for it: a broken harvest, a dead ISOBUS it is on, or a failed
-- header clutch
-- @param table vehicle vehicle turned on
-- @param table rootVehicle root vehicle
-- @param table effects active effects of the root vehicle
-- @return string? reason l10n key, nil when not blocked
local function getTurnOnBlock(vehicle, rootVehicle, effects)
    if vehicle == rootVehicle then
        if effects.HARVEST_FAILURE ~= nil then
            return "rms_fault_harvest_failure_message"
        end
        -- the game threshes only with its header turning: a failed header clutch holds the harvester too
        local combine = vehicle.spec_combine
        if effects.HEADER_ENGAGE_BLOCKED ~= nil and combine ~= nil then
            for cutter, _ in pairs(combine.attachedCutters) do
                if cutter ~= vehicle and cutter.spec_cutter ~= nil then
                    return "rms_fault_header_engage_blocked_message"
                end
            end
        end
        return nil
    end
    if effects.ISOBUS_IMPLEMENT_BLOCKED ~= nil and getIsOnIsobus(vehicle, rootVehicle) then
        return "rms_fault_isobus_blocked_message"
    end
    if effects.HEADER_ENGAGE_BLOCKED ~= nil and vehicle.spec_cutter ~= nil then
        return "rms_fault_header_engage_blocked_message"
    end
    return nil
end

---Warns the driver who asked for a turn on that it is refused, once a request
-- @param table rootVehicle root vehicle
-- @param table spec RMS specialization of the root vehicle
-- @param string refusal l10n key
local function warnTurnOnRefusal(rootVehicle, spec, refusal)
    local attempt = spec.turnOnAttempt
    if attempt ~= nil and not attempt.isWarned then
        attempt.isWarned = true
        showWarning(rootVehicle, refusal, 4000)
    end
end

---Returns why a turn on is refused: a broken harvest, a dead ISOBUS, a failed header clutch or a PTO engagement that slips
-- @param table vehicle vehicle turned on
-- @param table rootVehicle root vehicle
-- @param table spec RMS specialization of the root vehicle
-- @return string? reason l10n key, nil when not refused
local function getTurnOnRefusal(vehicle, rootVehicle, spec)
    local effects = spec.faultEffects
    local block = getTurnOnBlock(vehicle, rootVehicle, effects)
    if block ~= nil then
        return block
    end
    local attempt, engagement = spec.turnOnAttempt, effects.PTO_ENGAGEMENT_BLOCKED_ODDS
    if engagement == nil or attempt == nil or not RMS_Utils.getConnectedPtoData(rootVehicle, "rear").connectedVehicles[vehicle] then
        return nil
    end
    if attempt.isRefused == nil then
        attempt.isRefused = math.random() < engagement.value
        if attempt.isRefused then
            RMS_EffectSyncEvent.sendSeen(rootVehicle, "PTO_ENGAGEMENT_BLOCKED_ODDS")
        end
    end
    return attempt.isRefused and "rms_fault_pto_engagement_blocked_message" or nil
end

---
function RMS_Breakdowns.getCanBeTurnedOn(vehicle, superFunc)
    local canBeTurnedOn, warning = superFunc(vehicle)
    if canBeTurnedOn and not vehicle:getIsTurnedOn() and RMS_Hitch.getTurnOnRefusal(vehicle) ~= nil then
        return false, warning
    end
    local rootVehicle = vehicle.rootVehicle
    local spec = getLoadedSpec(rootVehicle)
    if not canBeTurnedOn or spec == nil or vehicle:getIsTurnedOn() then
        return canBeTurnedOn, warning
    end
    local refusal = getTurnOnRefusal(vehicle, rootVehicle, spec)
    if refusal == nil then
        return canBeTurnedOn, warning
    end
    warnTurnOnRefusal(rootVehicle, spec, refusal)
    return false, warning
end

---Runs a turn on the driver asks for, which a worn engagement may refuse once
-- @param table vehicle vehicle
-- @param function turnOn turn on of the game
-- @return any result what the turn on returns
local function withTurnOnAttempt(vehicle, turnOn)
    local spec = vehicle.rootVehicle.spec_RealisticMechanicalSystems
    if spec == nil then
        return turnOn()
    end
    spec.turnOnAttempt = {}
    local result = turnOn()
    spec.turnOnAttempt = nil
    return result
end

---Runs the turn on key as a turn on attempt
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param string actionName input action
-- @param float inputValue input value
-- @param any callbackState callback state
-- @param boolean isAnalog true for an analog input
-- @return any result what the game's function returns
function RMS_Breakdowns.actionEventTurnOn(vehicle, superFunc, actionName, inputValue, callbackState, isAnalog)
    return withTurnOnAttempt(vehicle, function() return superFunc(vehicle, actionName, inputValue, callbackState, isAnalog) end)
end

---Runs the controller turn on as a turn on attempt
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param any direction direction of the controller
-- @return any result what the game's function returns
function RMS_Breakdowns.actionControllerTurnOnEvent(vehicle, superFunc, direction)
    return withTurnOnAttempt(vehicle, function() return superFunc(vehicle, direction) end)
end

-- the machine whose turn on the network event under way carries
local networkTurnOnVehicle = nil

---Returns the machine an implement, or the implement carrying it, is being hitched to, from the first step of the hitch
-- until its cables are plugged
-- @param table vehicle vehicle
-- @return table? hitchRoot root vehicle of the machine it is hitched to, nil when no hitch is under way
local function getHitchRoot(vehicle)
    if vehicle.rmsHitchRoot ~= nil then
        return vehicle.rmsHitchRoot
    end
    local attacherVehicle = vehicle.getAttacherVehicle ~= nil and vehicle:getAttacherVehicle() or nil
    return attacherVehicle ~= nil and getHitchRoot(attacherVehicle) or nil
end

---Tells whether a turn on asked during a hitch waits for its end: a machine that a dead ISOBUS or a failed header clutch of
-- the machine it is hitched to may block, its cables not yet plugged
-- @param table vehicle vehicle
-- @return boolean isHeld true when it waits
local function getIsTurnOnHeld(vehicle)
    local canBeBlocked = vehicle.spec_cutter ~= nil or getHasIsobusCable(vehicle)
    local hitchRoot = canBeBlocked and getHitchRoot(vehicle) or nil
    local spec = hitchRoot ~= nil and getLoadedSpec(hitchRoot) or nil
    return spec ~= nil and (spec.faultEffects.ISOBUS_IMPLEMENT_BLOCKED ~= nil or spec.faultEffects.HEADER_ENGAGE_BLOCKED ~= nil)
end

---
function RMS_Breakdowns.setIsTurnedOn(vehicle, superFunc, isTurnedOn, noEventSend)
    if not isTurnedOn then
        -- an order to stop cancels a turn on still waiting for the end of the hitch
        vehicle.rmsHeldTurnOn = nil
    end
    -- the server judges every order, a player every order of its own and obeys the server's
    local isJudged = vehicle.isServer or vehicle ~= networkTurnOnVehicle
    if isTurnedOn and isJudged and not vehicle:getIsTurnedOn() and RMS_Hitch.getTurnOnRefusal(vehicle) ~= nil then
        if vehicle.isServer and noEventSend then
            g_server:broadcastEvent(SetTurnedOnEvent.new(vehicle, false), nil, nil, vehicle)
        end
        return
    end
    local rootVehicle = vehicle.rootVehicle
    local spec = getLoadedSpec(rootVehicle)
    local isStart = isTurnedOn and spec ~= nil and not vehicle:getIsTurnedOn()
    local block = isStart and getTurnOnBlock(vehicle, rootVehicle, spec.faultEffects) or nil
    if block ~= nil and isJudged then
        warnTurnOnRefusal(rootVehicle, spec, block)
        if vehicle.isServer and noEventSend then
            -- players who did not know the fault yet turned it on already: they turn it off again
            g_server:broadcastEvent(SetTurnedOnEvent.new(vehicle, false), nil, nil, vehicle)
        end
        return
    end
    if isTurnedOn and not vehicle:getIsTurnedOn() and isJudged and getIsTurnOnHeld(vehicle) then
        -- asked during its hitch, before its cable is plugged: it waits for the end of the hitch, and starts only if allowed
        vehicle.rmsHeldTurnOn = { noEventSend = noEventSend, isAsked = spec ~= nil and spec.turnOnAttempt ~= nil }
        return
    end
    local stuck = spec ~= nil and spec.faultEffects.PTO_STUCK_ENGAGED_ODDS or nil
    if stuck ~= nil and not isTurnedOn and not noEventSend and vehicle:getIsTurnedOn() and rootVehicle:getIsMotorStarted()
        and RMS_Utils.getConnectedPtoData(rootVehicle, "rear").connectedVehicles[vehicle] and math.random() < stuck.value then
        RMS_EffectSyncEvent.sendSeen(rootVehicle, "PTO_STUCK_ENGAGED_ODDS")
        showWarning(rootVehicle, "rms_fault_pto_stuck_engaged_message", 4000)
        return
    end
    local result = superFunc(vehicle, isTurnedOn, noEventSend)
    if isStart and vehicle ~= rootVehicle and vehicle.isServer and noEventSend and vehicle ~= networkTurnOnVehicle and vehicle:getIsTurnedOn()
        and (vehicle.spec_cutter ~= nil or getIsOnIsobus(vehicle, rootVehicle)) then
        -- players who still knew a fault just repaired refused it from their machine that drives it: they turn it on
        g_server:broadcastEvent(SetTurnedOnEvent.new(vehicle, true), nil, nil, vehicle)
    end
    return result
end

---
function RMS_Breakdowns.runSetTurnedOnEvent(event, superFunc, connection)
    local vehicle = event.object
    if not connection:getIsServer() and event.isTurnedOn and vehicle ~= nil and not vehicle:getIsTurnedOn() then
        local rootVehicle = vehicle.rootVehicle
        local spec = getLoadedSpec(rootVehicle)
        if RMS_Hitch.getTurnOnRefusal(vehicle) ~= nil or spec ~= nil and getTurnOnBlock(vehicle, rootVehicle, spec.faultEffects) ~= nil then
            g_server:broadcastEvent(SetTurnedOnEvent.new(vehicle, false), nil, nil, vehicle)
            return
        end
    end
    local previous = networkTurnOnVehicle
    networkTurnOnVehicle = event.object
    local result = superFunc(event, connection)
    networkTurnOnVehicle = previous
    return result
end

---Lets the turn ons held during a hitch through the turn on, the cables now plugged, or drops them when the hitch ends
-- @param table vehicle vehicle
-- @param boolean isReleased true to let them through, false to drop them
local function releaseHeldTurnOns(vehicle, isReleased)
    local held = vehicle.rmsHeldTurnOn
    vehicle.rmsHeldTurnOn = nil
    if held ~= nil and isReleased and not vehicle:getIsTurnedOn() then
        local function turnOn() return vehicle:setIsTurnedOn(true, held.noEventSend) end
        -- a turn on the driver asked is still his request: a refusal tells him why
        if held.isAsked then
            withTurnOnAttempt(vehicle, turnOn)
        else
            turnOn()
        end
    end
    for _, attached in ipairs(vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or {}) do
        if attached.object ~= nil then
            releaseHeldTurnOns(attached.object, isReleased)
        end
    end
end

---Turns off a machine and the implements it carries that a dead ISOBUS or a failed header clutch blocks, on each machine
-- of the game; the server sends the state it keeps
-- @param table vehicle vehicle
-- @param table rootVehicle root vehicle
-- @param table effects active effects of the root vehicle
local function settleAttachedTurnOn(vehicle, rootVehicle, effects)
    if vehicle.getIsTurnedOn ~= nil and vehicle:getIsTurnedOn() then
        if getTurnOnBlock(vehicle, rootVehicle, effects) ~= nil then
            -- turned off as the game does it, past a stuck PTO, which only holds against the driver
            vehicle:setIsTurnedOn(false, true)
            if vehicle.isServer then
                g_server:broadcastEvent(SetTurnedOnEvent.new(vehicle, false), nil, nil, vehicle)
            end
        elseif vehicle.isServer and (vehicle.spec_cutter ~= nil or getIsOnIsobus(vehicle, rootVehicle)) then
            -- players who still knew a fault just repaired turned it off: they turn it on again
            g_server:broadcastEvent(SetTurnedOnEvent.new(vehicle, true), nil, nil, vehicle)
        end
    end
    for _, attached in ipairs(vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or {}) do
        if attached.object ~= nil then
            settleAttachedTurnOn(attached.object, rootVehicle, effects)
        end
    end
end

---Marks an implement as being hitched from the first step of its hitch: a turn on asked before its cables are plugged waits
-- @param table vehicle implement hitched
-- @param function superFunc original function
-- @param table attacherVehicle machine it is hitched to
-- @param integer inputJointDescIndex input attacher joint of the implement
-- @param integer jointDescIndex attacher joint of the machine
-- @param boolean? loadFromSavegame true when attached by the loading of a game
-- @return any result what the game's function returns
function RMS_Breakdowns.preAttach(vehicle, superFunc, attacherVehicle, inputJointDescIndex, jointDescIndex, loadFromSavegame)
    vehicle.rmsHitchRoot = attacherVehicle.rootVehicle
    return superFunc(vehicle, attacherVehicle, inputJointDescIndex, jointDescIndex, loadFromSavegame)
end

---Ends the hitch, its cables plugged: releases the held turn ons, then turns off what a fault blocks
-- @param table vehicle machine the implement is attached to
-- @param function superFunc original function
-- @param table implement attached implement of the game
-- @return any result what the game's function returns
function RMS_Breakdowns.postAttachImplement(vehicle, superFunc, implement)
    local result = superFunc(vehicle, implement)
    local object = implement.object
    if object ~= nil then
        object.rmsHitchRoot = nil
        releaseHeldTurnOns(object, true)
        local rootVehicle = vehicle.rootVehicle
        local spec = getLoadedSpec(rootVehicle)
        if spec ~= nil and not implement.loadFromSavegame then
            settleAttachedTurnOn(object, rootVehicle, spec.faultEffects)
        end
    end
    return result
end

---Ends a hitch the detach interrupts, its held turn ons dropped: a detached implement stays off
-- @param table vehicle implement detached
-- @param function superFunc original function
-- @param table attacherVehicle machine it was attached to
-- @param table implement attached implement of the game
-- @return any result what the game's function returns
function RMS_Breakdowns.preDetach(vehicle, superFunc, attacherVehicle, implement)
    vehicle.rmsHitchRoot = nil
    releaseHeldTurnOns(vehicle, false)
    return superFunc(vehicle, attacherVehicle, implement)
end

---Stops a helper at field work whose machine must run and may not: a broken harvest, a dead ISOBUS or a failed header clutch, instead of
-- driving the field without working (TurnOnVehicle lets it go on when the implement may not be turned on)
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param boolean isTurning true while the helper turns
-- @return boolean canContinue true when the helper may go on
-- @return boolean? stopAI true to stop the helper
-- @return table? stopReason message of the stop
function RMS_Breakdowns.getCanAIImplementContinueWork(vehicle, superFunc, isTurning)
    local canContinue, stopAI, stopReason = superFunc(vehicle, isTurning)
    if not canContinue or not vehicle:getAIRequiresTurnOn() or not vehicle:getIsAIImplementInLine() or vehicle:getIsTurnedOn() then
        return canContinue, stopAI, stopReason
    end
    local rootVehicle = vehicle.rootVehicle
    local spec = getLoadedSpec(rootVehicle)
    if spec ~= nil and getTurnOnBlock(vehicle, rootVehicle, spec.faultEffects) ~= nil then
        return false, true, AIMessageErrorVehicleBroken.new()
    end
    return canContinue, stopAI, stopReason
end

TurnOnVehicle.getCanAIImplementContinueWork = Utils.overwrittenFunction(TurnOnVehicle.getCanAIImplementContinueWork,
    RMS_Breakdowns.getCanAIImplementContinueWork)
Attachable.preAttach = Utils.overwrittenFunction(Attachable.preAttach, RMS_Breakdowns.preAttach)
AttacherJoints.postAttachImplement = Utils.overwrittenFunction(AttacherJoints.postAttachImplement, RMS_Breakdowns.postAttachImplement)
Attachable.preDetach = Utils.overwrittenFunction(Attachable.preDetach, RMS_Breakdowns.preDetach)
TurnOnVehicle.getCanBeTurnedOn = Utils.overwrittenFunction(TurnOnVehicle.getCanBeTurnedOn, RMS_Breakdowns.getCanBeTurnedOn)
SetTurnedOnEvent.run = Utils.overwrittenFunction(SetTurnedOnEvent.run, RMS_Breakdowns.runSetTurnedOnEvent)
TurnOnVehicle.setIsTurnedOn = Utils.overwrittenFunction(TurnOnVehicle.setIsTurnedOn, RMS_Breakdowns.setIsTurnedOn)
TurnOnVehicle.actionEventTurnOn = Utils.overwrittenFunction(TurnOnVehicle.actionEventTurnOn, RMS_Breakdowns.actionEventTurnOn)
TurnOnVehicle.actionEventTurnOnAll = Utils.overwrittenFunction(TurnOnVehicle.actionEventTurnOnAll, RMS_Breakdowns.actionEventTurnOn)
TurnOnVehicle.actionControllerTurnOnEvent = Utils.overwrittenFunction(TurnOnVehicle.actionControllerTurnOnEvent,
    RMS_Breakdowns.actionControllerTurnOnEvent)

---Keeps the shaft file of the game, which names its joints
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param table powerTakeOff power take off
-- @param string xmlFilename file of the shaft
-- @return any ... what the game's function returns
function RMS_Breakdowns.loadPowerTakeOffFromConfigFile(vehicle, superFunc, powerTakeOff, xmlFilename)
    powerTakeOff.rmsShaftModel = xmlFilename:match("([^/\\]+)%.xml$")
    return superFunc(vehicle, powerTakeOff, xmlFilename)
end

PowerTakeOffs.loadPowerTakeOffFromConfigFile = Utils.overwrittenFunction(PowerTakeOffs.loadPowerTakeOffFromConfigFile,
    RMS_Breakdowns.loadPowerTakeOffFromConfigFile)

---Blocks the AI helper from starting a vehicle whose engine cannot run
-- @param table self vehicle
-- @param function superFunc original function
-- @param any ... arguments of the game's function
-- @return boolean canStart true when the helper may start
function RMS_Breakdowns.getCanStartAIVehicle(self, superFunc, ...)
    if not superFunc(self, ...) then
        return false
    end

    return self:getIsMotorStarted() or not RMS_Start.getIsColdBlocked(self)
end

---Ends the grind of a refused shift, parameters {duration in ms}
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateShiftGrind(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local grind = getEffectState(vehicle, "GEAR_SHIFT_FAILURE_ODDS")
    local effect = spec.faultEffects.GEAR_SHIFT_FAILURE_ODDS
    if grind.status == "FAILED" and vehicle:getIsMotorStarted() then
        grind.timer = grind.timer + dt
        if grind.timer > effect.parameters.duration then
            grind.status, grind.timer = "IDLE", 0
        end
    end
end

RMS_Breakdowns.EFFECT_HANDLERS.GEAR_SHIFT_FAILURE_ODDS = {
    apply = function(vehicle) startFrameUpdate(vehicle, "GEAR_SHIFT_FAILURE_ODDS", updateShiftGrind) end,
    remove = function(vehicle) stopFrameUpdate(vehicle, "GEAR_SHIFT_FAILURE_ODDS") end
}

---Returns the shift failure effect and its grind state
-- @param table motor motor
-- @return table? effect shift failure effect, nil without one
-- @return table? grind state of the grind
local function getShiftGrind(motor)
    local vehicle = motor.vehicle
    local spec = getLoadedSpec(vehicle)
    local effect = spec ~= nil and spec.faultEffects.GEAR_SHIFT_FAILURE_ODDS or nil
    return effect, effect ~= nil and getEffectState(vehicle, "GEAR_SHIFT_FAILURE_ODDS") or nil
end

---Starts the grind of a refused shift, with its sound
-- @param table vehicle vehicle
-- @param table grind state of the grind
-- @param float duration duration sent to the clients (ms)
local function startShiftGrind(vehicle, grind, duration)
    grind.status, grind.timer = "FAILED", 0
    RMS_Breakdowns.setEffectSeen(vehicle, "GEAR_SHIFT_FAILURE_ODDS")
    RMS_SoundManager.playSample(vehicle.spec_RealisticMechanicalSystems.samples.gearGrind)
    RMS_EffectSyncEvent.send(vehicle, "GEAR_SHIFT_FAILURE_ODDS", "FAILED", duration)
end

---Tells whether a gear or a gear range asked is refused: while the box grinds, or by chance
-- @param table motor motor
-- @param boolean? isGroup true for a range, refused at the chance of the failures reaching the ranges
-- @return boolean isRefused true when refused
local function getIsShiftRefused(motor, isGroup)
    local effect, grind = getShiftGrind(motor)
    if effect == nil then
        return false
    elseif grind.status == "FAILED" then
        return true
    end
    local odds = effect.value
    if isGroup then
        odds = effect.groupOdds
    end
    if motor.vehicle.isServer and odds ~= nil and math.random() < odds then
        startShiftGrind(motor.vehicle, grind, 0)
        return true
    end
    return false
end

VehicleMotor.shiftGear = Utils.overwrittenFunction(VehicleMotor.shiftGear, function(self, superFunc, up)
    if not getIsShiftRefused(self) then
        return superFunc(self, up)
    end
end)

VehicleMotor.selectGear = Utils.overwrittenFunction(VehicleMotor.selectGear, function(self, superFunc, gearIndex, activation)
    local effect, grind = getShiftGrind(self)
    if effect ~= nil and (grind.status == "FAILED" or activation and getIsShiftRefused(self)) then
        return
    end
    return superFunc(self, gearIndex, activation)
end)

local STANDSTILL_SPEED = 0.0003 -- m/ms

---
VehicleMotor.updateGear = Utils.overwrittenFunction(VehicleMotor.updateGear, function(self, superFunc, acceleratorPedal, brakePedal, dt)
    local effect, grind = getShiftGrind(self)
    if effect == nil then
        return superFunc(self, acceleratorPedal, brakePedal, dt)
    end
    local isMidShift = self.gear == 0 and self.gearChangeTimer > 0
    local wasGrinding = grind.status == "FAILED"
    local holdsGroups = effect.groupOdds ~= nil and self.groupType == VehicleMotor.TRANSMISSION_TYPE.POWERSHIFT
        and (wasGrinding or effect.groupOdds >= 1)
    local update = { motor = self, gearChangeTime = self.gearChangeTime, isGearShifted = false, isGroupShifted = false,
        isGroupRefused = false, isGearForced = false, holdsGroups = holdsGroups }
    runningGearUpdate = update
    local acceleratorPedalOut, brakePedalOut = superFunc(self, acceleratorPedal, brakePedal, dt)
    runningGearUpdate = nil
    -- the gear forced back in after a refused group engaged at once, the engine still pulling
    if update.isGearForced then
        self.gearChangeTime = update.gearChangeTime
        if acceleratorPedal * self.currentDirection > 0 then
            acceleratorPedalOut = acceleratorPedal
        end
    end
    -- a shift through neutral the box refuses takes as long as the grind; none passes during a grind
    local isGrinding = wasGrinding or update.isGroupRefused
    if self.gear == 0 and self.gearChangeTimer > 0 and not isMidShift then
        if not isGrinding and self.vehicle.isServer and math.random() < effect.value then
            local duration = effect.parameters.duration
            self.gearChangeTimer, self.autoGearChangeTimer = duration, duration
            startShiftGrind(self.vehicle, grind, duration)
        end
        if isGrinding or effect.value >= 1 then
            self.targetGear = self.previousGear
        end
    end
    return acceleratorPedalOut, brakePedalOut
end)

---
VehicleMotor.findGearChangeTargetGearPrediction = Utils.overwrittenFunction(VehicleMotor.findGearChangeTargetGearPrediction,
    function(self, superFunc, curGear, gears, gearSign, ...)
        if getLoadedSpec(self.vehicle) == nil then
            return superFunc(self, curGear, gears, gearSign, ...)
        end
        -- the game divides by the best power of the gears, none when the limit leaves nothing in the current one
        local differentialRpm = math.max(self.differentialRotSpeed * gearSign, 0.0001) * 30 / math.pi
        local clutchRpm = differentialRpm * math.abs(gears[curGear].ratio * self:getGearRatioMultiplier())
        if RMS_Breakdowns.getTorqueLimit(self.vehicle) * getSpeedCapShare(self.vehicle, clutchRpm) == 0 then
            return curGear
        end
        -- every gear is kept in during a grind, an instant shift refused by chance
        local effect, grind = getShiftGrind(self)
        if effect ~= nil and grind.status == "FAILED" then
            return curGear
        end
        local newGear = superFunc(self, curGear, gears, gearSign, ...)
        local update = getGearUpdate(self)
        -- a gear the game picks again in the same call, or in a group just shifted, belongs to the same shift
        local isSameShift = update ~= nil and (update.isGearShifted or update.isGroupShifted)
        if newGear ~= curGear and self.gearChangeTime == 0 and not isSameShift then
            if getIsShiftRefused(self) then
                return curGear
            elseif update ~= nil then
                update.isGearShifted = true
            end
        end
        return newGear
    end)

---
VehicleMotor.getUseAutomaticGroupShifting = Utils.overwrittenFunction(VehicleMotor.getUseAutomaticGroupShifting,
    function(self, superFunc)
        -- the game asks no group again while the box grinds or no longer shifts its ranges
        local update = getGearUpdate(self)
        return not (update ~= nil and update.holdsGroups) and superFunc(self)
    end)

---
VehicleMotor.getBestStartGear = Utils.overwrittenFunction(VehicleMotor.getBestStartGear, function(self, superFunc, gears)
    -- at the end of its life an instant box starts in the gear it has
    local effect = getShiftGrind(self)
    if effect ~= nil and effect.value >= 1 and self.gearChangeTime == 0 and math.abs(self.vehicle.lastSpeed) < STANDSTILL_SPEED then
        return self.targetGear, self.activeGearGroupIndex
    end
    return superFunc(self, gears)
end)

---
VehicleMotor.setGearGroup = Utils.overwrittenFunction(VehicleMotor.setGearGroup, function(self, superFunc, groupIndex, isLocked)
    local effect = getShiftGrind(self)
    if effect == nil or effect.groupOdds == nil or self.groupType ~= VehicleMotor.TRANSMISSION_TYPE.POWERSHIFT
        or groupIndex == 0 or groupIndex == self.activeGearGroupIndex then
        return superFunc(self, groupIndex, isLocked)
    end
    -- the game picks its group freely at a standstill, and with the instant gear it just took, in the same shift
    local update = getGearUpdate(self)
    local isFree = update ~= nil and (math.abs(self.vehicle.lastSpeed) < STANDSTILL_SPEED or update.isGearShifted)
    if not isFree and getIsShiftRefused(self, true) then
        if update ~= nil then
            update.isGroupRefused = true
            -- in its top gear the game forces that gear back in after the range, through no neutral
            if groupIndex > self.activeGearGroupIndex and self.gear == #self.currentGears then
                update.isGearForced = true
                self.gearChangeTime = 0
            end
        end
        return
    end
    superFunc(self, groupIndex, isLocked)
    if update ~= nil then
        update.isGroupShifted = true
    end
end)

---Throws the gear out under load by chance, parameters {duration in ms}
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateGearRejection(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local effect = spec.faultEffects.GEAR_REJECTION_ODDS
    if not vehicle:getIsMotorStarted() then
        return
    end
    local rejection = getEffectState(vehicle, "GEAR_REJECTION_ODDS")
    local motor = vehicle.spec_motorized.motor
    if rejection.status == "REJECTED" then
        motor.targetGear = 0
        rejection.timer = rejection.timer + dt
        if vehicle.isServer and rejection.timer >= effect.parameters.duration then
            rejection.status, rejection.timer = "IDLE", 0
            RMS_SoundManager.playSample(spec.samples.gearGrind)
            RMS_EffectSyncEvent.send(vehicle, "GEAR_REJECTION_ODDS", "IDLE")
        end
    elseif vehicle.isServer and RMS_Utils.getEngineLoadShare(vehicle) > 0.8
        and math.random() < RMS_Utils.getFrameChance(dt, effect.value) then
        RMS_Breakdowns.rejectGear(vehicle, rejection)
        RMS_EffectSyncEvent.send(vehicle, "GEAR_REJECTION_ODDS", "REJECTED")
    end
end

---Throws the gear out to neutral, with its sound and warning
-- @param table vehicle vehicle
-- @param table rejection state of the rejection
function RMS_Breakdowns.rejectGear(vehicle, rejection)
    rejection.status, rejection.timer = "REJECTED", 0
    vehicle:getMotor():setGear(0, false)
    RMS_SoundManager.playSample(vehicle.spec_RealisticMechanicalSystems.samples.gearDisengage)
    showWarning(vehicle, "rms_fault_gear_disengage_message", 3000)
end

RMS_Breakdowns.EFFECT_HANDLERS.GEAR_REJECTION_ODDS = {
    apply = function(vehicle) startFrameUpdate(vehicle, "GEAR_REJECTION_ODDS", updateGearRejection) end,
    remove = function(vehicle) stopFrameUpdate(vehicle, "GEAR_REJECTION_ODDS") end
}

---Flickers the lit lights by chance, then gives them back, parameters {duration in ms}
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateLightsFlicker(vehicle, dt)
    local effect = vehicle.spec_RealisticMechanicalSystems.faultEffects.LIGHTS_FLICKER_ODDS
    if not vehicle:getIsMotorStarted() or vehicle.spec_lights == nil then
        return
    end
    local flicker = getEffectState(vehicle, "LIGHTS_FLICKER_ODDS")
    if flicker.status == "FLICKING" then
        if flicker.timer < effect.parameters.duration then
            flicker.timer = flicker.timer + dt
            vehicle:setLightsTypesMask(math.random(0, vehicle.spec_lights.maxLightStateMask), true, true)
        else
            flicker.status, flicker.timer = "IDLE", 0
            vehicle:setLightsTypesMask(flicker.mask, true, true)
        end
    elseif vehicle.isServer and math.random() < RMS_Utils.getFrameChance(dt, effect.value)
        and vehicle:getLightsTypesMask() ~= 0 then
        RMS_Breakdowns.startLightsFlicker(flicker, vehicle:getLightsTypesMask())
        RMS_EffectSyncEvent.send(vehicle, "LIGHTS_FLICKER_ODDS", "FLICKING", flicker.mask)
    end
end

---Starts a flicker, the lights the driver had on kept to give back
-- @param table flicker state of the flicker
-- @param integer mask light types mask the driver had on
function RMS_Breakdowns.startLightsFlicker(flicker, mask)
    flicker.status, flicker.timer, flicker.mask = "FLICKING", 0, mask
end

RMS_Breakdowns.EFFECT_HANDLERS.LIGHTS_FLICKER_ODDS = {
    apply = function(vehicle) startFrameUpdate(vehicle, "LIGHTS_FLICKER_ODDS", updateLightsFlicker) end,
    remove = function(vehicle) stopFrameUpdate(vehicle, "LIGHTS_FLICKER_ODDS") end
}

---Returns the text refusing a start
-- @param table vehicle vehicle
-- @return string? reason text key, nil when nothing of the kind stands in the way
function RMS_Breakdowns.getStartBlockReason(vehicle)
    local reason = RMS_BatteryCharger.getStartBlockReason(vehicle)
    if reason ~= nil then
        return reason
    end

    if vehicle.spec_RealisticMechanicalSystems.batteryIsolated and vehicle:getIsControlled() and not vehicle:getIsAIActive() then
        return "rms_battery_isolator_open"
    end
    return nil
end

---Returns why the engine may not run: an RMS refusal, else the game's warning
-- @param table self vehicle
-- @param function superFunc original function
-- @return string? warning warning text, nil without one
function RMS_Breakdowns.getMotorNotAllowedWarning(self, superFunc)
    local spec = self.spec_RealisticMechanicalSystems
    local reason = nil
    -- warnings stack; the run check shows the service one
    if spec.isUntracked or not self:getIsInWorkshop() then
        reason = RMS_Breakdowns.getStartBlockReason(self) or RMS_Electrical.getDeadBatteryWarning(self)
    end
    return reason ~= nil and g_i18n:getText(reason) or RMS_AdBlue.callWithoutTank(self, superFunc)
end

---
function RMS_Breakdowns.getCanMotorRun(self, superFunc)
    if self.spec_RealisticMechanicalSystems.isUntracked then
        return superFunc(self)
    elseif self:getIsInWorkshop() then
        if self:getIsActiveForInput(true) then
            g_currentMission:showBlinkingWarning(RMS_Utils.getServiceUnderWayText(self), 2000)
        end
        return false
    end
    local failure = self.spec_RealisticMechanicalSystems.faultEffects.ENGINE_FAILURE_SYMPTOM
    local canRun = RMS_Breakdowns.getStartBlockReason(self) == nil and (failure == nil or failure.parameters.starter)
        and RMS_AdBlue.callWithoutTank(self, superFunc)
    return RMS_Start.takeKeyStart(self, canRun)
end
