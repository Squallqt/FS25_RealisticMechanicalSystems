-- Copyright © 2026 Squallqt. All rights reserved.

---Vehicle state measurements

---Returns the engine speed the harvest power turns into torque at, never under the speed its parts are made for
-- @param table motor motor
-- @param float rotSpeed engine speed (rad/s)
-- @return float rotSpeed engine speed of the harvesting parts (rad/s)
local function getHarvestRotSpeed(motor, rotSpeed)
    local heldRpm = motor:getRequiredMotorRpmRange()
    local workRotSpeed = heldRpm > motor.minRpm and heldRpm * math.pi / 30 or motor.peakMotorPowerRotSpeed
    return math.max(rotSpeed, workRotSpeed)
end

---Returns the force the brakes of a vehicle alone put on the ground
-- @param table vehicle vehicle with wheels
-- @param float? pedal brake pedal of every wheel, nil for the one each wheel on the ground has
-- @param boolean? isOnGround true to leave out the wheels in the air whatever the pedal
-- @return float force force (kN)
function RealisticMechanicalSystems.getOwnBrakingForce(vehicle, pedal, isOnGround)
    local force, brakeForce = 0, vehicle:getBrakeForce()
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        if wheel.physics.hasGroundContact or pedal ~= nil and not isOnGround then
            force = force + brakeForce * (pedal or wheel.brakePedal) * wheel.physics.brakeFactor / wheel.physics.radius
        end
    end
    return force
end

---Returns the force the brakes of a vehicle and of what it tows put on the ground
-- @param table vehicle vehicle
-- @param float? pedal brake pedal of every wheel, nil for the one each wheel on the ground has
-- @return float force force (kN)
function RealisticMechanicalSystems.getBrakingForce(vehicle, pedal)
    local force = 0
    for _, child in ipairs(vehicle.childVehicles) do
        if child.spec_wheels ~= nil then
            force = force + RealisticMechanicalSystems.getOwnBrakingForce(child, pedal)
        end
    end
    return force
end

---Returns the force the tyres, gearbox and axles of a vehicle and of what it tows oppose that the physics leaves out
-- @param table vehicle vehicle
-- @return float force force (kN)
function RealisticMechanicalSystems.getMissingDragForce(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local C = RMS_Config.SYSTEMS.ENGINE.DRIVE_RESISTANCE
    local hard = spec.avgGroundSurfaceFactor
    local mass = vehicle:getTotalMass()
    local ownMass = vehicle:getTotalMass(true)
    local ownShare = spec.isElectricMachine and C.ELECTRIC or RMS_Utils.hasSteplessGearbox(vehicle) and C.STEPLESS or C.GEARED
    return 9.81 * ((ownMass * ownShare + (mass - ownMass) * C.TOWED) * hard + mass * C.FIELD * (1 - hard))
end

---Returns the drag of the tyres, gearbox and axles the physics leaves out, less what a slope pushes
-- @param table vehicle vehicle
-- @param float push torque the physics gives the wheels (kNm), under 0 while they drive the engine
-- @param float rotSpeed engine speed (rad/s)
-- @return float drag torque (kNm)
local function getMissingDrag(vehicle, push, rotSpeed)
    local force = RealisticMechanicalSystems.getMissingDragForce(vehicle)
    local travel = math.abs(vehicle.lastSpeedReal) * 1000 / rotSpeed -- m per radian of the engine
    if push < 0 then
        return math.max((force - RealisticMechanicalSystems.getBrakingForce(vehicle)) * travel + push, 0)
    end
    return force * travel
end

---Stores the pedal sent to the physics and returns the one its torque answers to
-- @param table vehicle vehicle
-- @return float pedal accelerator pedal
local function readTorquePedal(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    -- the physics does not step on every update, and a step takes the pedal sent two updates before its torque is read
    if g_physicsDtNonInterpolated > 0 then
        spec.torquePedal = spec.previousSentPedal
    end
    spec.previousSentPedal = spec.sentPedal
    spec.sentPedal = vehicle.spec_motorized.lastControlParameters.acceleratorPedal or 0
    return spec.torquePedal
end

---Returns the torque moving a machine the physics drives, and what its engine loses
-- @param table vehicle vehicle
-- @param table motor motor
-- @param float rotSpeed engine speed (rad/s)
-- @param float curve torque the engine can give at its speed (kNm)
-- @param float accessories torque of the accessories (kNm)
-- @param float ptoTorque torque of the driven tools (kNm)
-- @return float driveTorque torque moving the machine (kNm)
-- @return float loss torque lost besides the friction (kNm)
local function getDriveTorque(vehicle, motor, rotSpeed, curve, accessories, ptoTorque)
    local pedal = readTorquePedal(vehicle)
    if curve <= 0 then
        return 0, 0
    end

    local motorRotSpeed = motor:getMotorRotSpeed()
    local fullDamping = motor:getDampingRateFullThrottle() * motorRotSpeed
    local push, drag, given = 0, 0, ptoTorque
    if not getIsSleeping(vehicle.rootNode) then
        -- the physics gives its torque for the engine speed its step started at
        local available = motor.lastMotorAvailableTorque
        local applied = available > 0 and motor.lastMotorAppliedTorque / available * motor:getTorque(1) or 0
        given = applied - motor.lastMotorExternalTorque + ptoTorque
        push = applied - motor.lastMotorExternalTorque - fullDamping * pedal
            - motor:getDampingRateZeroThrottleClutchEngaged() * motorRotSpeed * (1 - pedal)
        if pedal > 0 then
            local mostDrag = RMS_Config.SYSTEMS.ENGINE.MAX_LOSS_SHARE * (curve - accessories)
            drag = math.min(getMissingDrag(vehicle, push, rotSpeed), mostDrag)
        end
    end

    -- the accessories and the drag only take what the wheels and the tools leave
    local driveTorque = math.max(push, 0)
    local possible = curve - fullDamping
    local used = possible > 0 and (driveTorque + ptoTorque) / possible or given / curve
    -- wheels that turn the engine help it with the tools
    if push < 0 then
        used = math.min(used, given / curve)
    end
    local reserve = math.clamp(1 - used, 0, 1)
    return driveTorque + drag * reserve, curve * (1 - reserve) + accessories * reserve - driveTorque - ptoTorque
end

---Returns the torque the engine turns besides its friction and losses
-- @param table vehicle vehicle
-- @param table motor motor
-- @param float rotSpeed engine speed (rad/s)
-- @param float curve torque the engine can give at its speed (kNm)
-- @param float accessories torque of the accessories (kNm)
-- @param float? organTorque torque of the harvesting parts out of the crop (kNm), nil on a machine RMS has no measure for
-- @return float torque torque (kNm)
-- @return float driveTorque part of it moving the machine (kNm)
-- @return float loss torque lost besides the friction (kNm)
local function getWorkTorque(vehicle, motor, rotSpeed, curve, accessories, organTorque)
    local skipped = {}
    if organTorque ~= nil then
        skipped[vehicle] = true
        for cutter in pairs(vehicle.spec_combine.attachedCutters) do
            skipped[cutter] = true
        end
    end
    local ptoTorque = 0
    for _, child in ipairs(vehicle.childVehicles) do
        if child.getConsumedPtoTorque ~= nil and not skipped[child] then
            local childTorque, multiplier = child:getConsumedPtoTorque(nil, true)
            ptoTorque = ptoTorque + childTorque * multiplier
        end
    end
    ptoTorque = ptoTorque / motor:getPtoMotorRpmRatio()
    if organTorque ~= nil then
        local motionTorque = RMS_HarvestLoad.getPropulsionPower(vehicle) / rotSpeed
        return organTorque + motionTorque + ptoTorque, motionTorque, accessories
    end
    local driveTorque, loss = getDriveTorque(vehicle, motor, rotSpeed, curve, accessories, ptoTorque)
    return driveTorque + ptoTorque, driveTorque, loss
end

---Returns the load moving a harvester, by the share the physics moves it with
-- @param table motor motor
-- @param float workLoad work of the engine
-- @return float driveLoad load of the drive
local function getHarvesterDriveLoad(motor, workLoad)
    local applied = motor:getMotorAppliedTorque()
    return applied > 0 and math.min(workLoad, 1) * math.clamp(1 - motor:getMotorExternalTorque() / applied, 0, 1) or 0
end

---Stores the engine load with its friction and accessories, the work of the engine, of its drive, and the load at stock power
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems.updateEngineDemand(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local motor = vehicle:getMotor()
    local rpm = motor:getLastRealMotorRpm()
    local load, hasDemand = 0, false
    spec.workMotorLoad = 0
    spec.driveMotorLoad = 0
    if vehicle:getIsMotorStarted() and rpm > 0 then
        local rotSpeed = rpm * math.pi / 30
        local curve = RMS_Breakdowns.getUncappedTorque(motor, rpm)
        local organPower, hasAccessories = RMS_HarvestLoad.getOrganPower(vehicle)
        local harvestPower, harvestHoldsAccessories, harvestHoldsMotion = RMS_HarvestLoad.getEnginePower(vehicle)
        local isHarvester = organPower ~= nil
        local harvestRotSpeed = (isHarvester or harvestPower ~= nil) and getHarvestRotSpeed(motor, rotSpeed) or nil
        local friction, accessoryTorque = 0, 0
        if not spec.isElectricMachine then
            friction, accessoryTorque = RMS_Utils.getEngineLossTorque(motor, rpm)
            accessoryTorque = math.min(accessoryTorque, RMS_Config.SYSTEMS.ENGINE.MAX_LOSS_SHARE * curve)
        end
        local torque, driveTorque, loss = getWorkTorque(vehicle, motor, rotSpeed, curve, hasAccessories and 0 or accessoryTorque,
            isHarvester and organPower / harvestRotSpeed or nil)
        local motionTorque = isHarvester and driveTorque or 0
        local harvestTorque = harvestPower ~= nil and harvestPower / harvestRotSpeed or 0
        local harvestMotion = harvestPower ~= nil and not harvestHoldsMotion and motionTorque or 0
        local work = math.max(torque, harvestTorque + harvestMotion)
        spec.workMotorLoad = curve > 0 and work / curve or 0
        spec.driveMotorLoad = isHarvester and getHarvesterDriveLoad(motor, spec.workMotorLoad) or curve > 0 and driveTorque / curve or 0
        hasDemand = motor.rawLoadPercentage ~= -1 or isHarvester and work > 0
        if hasDemand and spec.isElectricMachine then
            -- the ground drive takes at most what the engine has left, only the crop pulls it down
            local cropTorque = math.max(isHarvester and torque - motionTorque or 0, harvestTorque)
            load = curve > 0 and math.max(math.min(work + loss, curve), cropTorque) / curve or (work > 0 and 1 or 0)
        elseif hasDemand then
            local harvestAccessories = harvestHoldsAccessories and 0 or accessoryTorque
            local machineLoad = (torque + loss + friction) / (curve + friction)
            local harvestLoad = (harvestTorque + harvestMotion + harvestAccessories + friction) / (curve + friction)
            -- the ground drive takes at most what the engine has left, only the crop pulls it down
            local cropTorque = math.max(isHarvester and torque - motionTorque + loss or 0, harvestTorque + harvestAccessories)
            load = math.max(math.min(math.max(machineLoad, harvestLoad), 1), (cropTorque + friction) / (curve + friction))
        end
    end
    local tau = hasDemand and RMS_Config.SYSTEMS.ENGINE.SHOWN_LOAD_TAU or RMS_Config.SYSTEMS.HARVEST.SHOWN_LOAD_STOP_TAU
    spec.motorDemand = spec.motorDemand + (load - spec.motorDemand) * (1 - math.exp(-dt * 0.001 / tau))
    spec.engineWorkShare = RealisticMechanicalSystems.toFiniteNumber(RMS_EngineRemap.getStockLoad(vehicle, RMS_Utils.getEngineLoadShare(vehicle)),
        0, 0, 1.5)
end

---Stores whether the starter turns the engine
-- @param table vehicle vehicle
local function readStarter(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.starterTurns = not spec.isElectricMachine and RMS_Start.getIsCranking(vehicle)
end

---Calls a function on each driven wheel touching the ground
-- @param table vehicle vehicle
-- @param function callback called with the physics of the wheel and its ground speed (m/s)
local function forEachDrivenWheel(vehicle, callback)
    local spec_wheels = vehicle.spec_wheels
    ---Calls the function on a driven wheel touching the ground
    -- @param integer wheelIndex wheel
    local function visitWheel(wheelIndex)
        local wheel = spec_wheels.wheels[wheelIndex]
        local wheelPhysics = wheel ~= nil and wheel.physics or nil
        if wheelPhysics ~= nil and wheelPhysics.wheelShapeCreated and wheelPhysics.hasGroundContact and wheelPhysics.radius > 0 then
            local axleSpeed = getWheelShapeAxleSpeed(wheel.node, wheelPhysics.wheelShape)
            callback(wheelPhysics, math.abs(axleSpeed * wheelPhysics.radius))
        end
    end

    local layout = RMS_Drivetrain.getState(vehicle).layout
    if RMS_Drivetrain.getIsAvailable(vehicle) and layout ~= nil then
        for _, wheelIndex in ipairs(layout.primaryWheelIndices) do
            visitWheel(wheelIndex)
        end

        if RMS_Drivetrain.getIsFrontAxleDriven(vehicle) then
            for _, wheelIndex in ipairs(layout.engageableWheelIndices) do
                visitWheel(wheelIndex)
            end
        end
    else
        local differentials = vehicle.spec_motorized.differentials
        if next(differentials) ~= nil then
            local addedWheels = {}
            for _, differential in ipairs(differentials) do
                if differential.diffIndex1IsWheel and not addedWheels[differential.diffIndex1] then
                    addedWheels[differential.diffIndex1] = true
                    visitWheel(differential.diffIndex1)
                end
                if differential.diffIndex2IsWheel and not addedWheels[differential.diffIndex2] then
                    addedWheels[differential.diffIndex2] = true
                    visitWheel(differential.diffIndex2)
                end
            end
        else
            for wheelIndex, wheel in ipairs(spec_wheels.wheels) do
                if wheel.physics.driveMode ~= 0 then
                    visitWheel(wheelIndex)
                end
            end
        end
    end
end

---Stores the mean speed of the driven wheels
-- @param table vehicle vehicle
local function updateDrivenWheelSpeed(vehicle)
    local speedSum, wheelCount = 0, 0
    forEachDrivenWheel(vehicle, function(_, speed)
        speedSum, wheelCount = speedSum + speed, wheelCount + 1
    end)
    vehicle.spec_RealisticMechanicalSystems.drivenWheelSpeed = wheelCount > 0 and speedSum / wheelCount or 0
end

---Stores the slip of the driven wheels, a single spike filtered out
-- @param table vehicle vehicle
local function readWheelSlip(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local wheelSpeed = spec.drivenWheelSpeed
    local groundSpeed = math.abs(vehicle.lastSpeedReal * 1000)
    local longitudinalSlipIntensity = wheelSpeed > 0.0001 and math.clamp((wheelSpeed - groundSpeed) / wheelSpeed, 0, 1) or 0

    -- a lone spike of the physics left out, a lasting slip kept
    local previousSlip = spec._wheelSlipPreviousSample
    local olderSlip = spec._wheelSlipOlderSample
    spec._wheelSlipPreviousSample = longitudinalSlipIntensity
    spec._wheelSlipOlderSample = previousSlip
    spec.drivenWheelSlip = longitudinalSlipIntensity + previousSlip + olderSlip
        - math.min(longitudinalSlipIntensity, previousSlip, olderSlip)
        - math.max(longitudinalSlipIntensity, previousSlip, olderSlip)
end

---Returns the ground speed of the driven wheels and the power their tyres spend slipping
-- @param table vehicle vehicle
-- @return float speed mean ground speed of the driven wheels (m/s)
-- @return float slipPower power (kW)
function RealisticMechanicalSystems.getDrivenWheelMotion(vehicle)
    local C = RMS_Config.SYSTEMS.CHASSIS
    local T = C.GROSS_TRACTION
    local mobility = C.FIELD_MOBILITY + (C.HARD_MOBILITY - C.FIELD_MOBILITY) * vehicle.spec_RealisticMechanicalSystems.avgGroundSurfaceFactor
    local groundSpeed = math.abs(vehicle.lastSpeedReal * 1000)
    local speedSum, wheelCount, slipPower = 0, 0, 0
    forEachDrivenWheel(vehicle, function(wheelPhysics, speed)
        speedSum, wheelCount = speedSum + speed, wheelCount + 1
        local slipSpeed = speed - groundSpeed
        if slipSpeed > 0 then
            local traction = T.scale * (1 - math.exp(-T.mobility * mobility)) * (1 - math.exp(-T.slip * slipSpeed / speed)) + T.base
            slipPower = slipPower + traction * wheelPhysics:getTireLoad() * 9.81 * slipSpeed
        end
    end)
    return wheelCount > 0 and speedSum / wheelCount or 0, slipPower
end

---Returns how hard the ground is under the wheels of a vehicle
-- @param table vehicle vehicle with wheels
-- @return float hardness 0 in a field or in the air, 1 on a road
function RealisticMechanicalSystems.getGroundHardness(vehicle)
    local sum, count = 0, 0
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local physics = wheel.physics
        if physics.hasGroundContact then
            count = count + 1
            local densityType = physics.densityType or FieldGroundType.NONE
            local groundDepth = math.clamp(physics.groundDepth, 0, 1)
            local groundType = WheelsUtil.getGroundType(
                densityType ~= FieldGroundType.NONE,
                physics.contact ~= WheelContactType.GROUND,
                groundDepth
            )
            if groundType == WheelsUtil.GROUND_ROAD then
                sum = sum + 1
            elseif groundType == WheelsUtil.GROUND_HARD_TERRAIN then
                sum = sum + (1 - groundDepth)
            end
        end
    end
    return count > 0 and sum / count or 0
end

---Stores the tyre friction and the share of hard ground under the wheels
-- @param table vehicle vehicle
local function updateWheelGroundState(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems

    local frictionSum = 0
    local frictionCount = 0
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local coeff = wheel.physics.tireGroundFrictionCoeff
        if wheel.physics.hasGroundContact and coeff > 0 then
            frictionSum = frictionSum + coeff
            frictionCount = frictionCount + 1
        end
    end

    spec.meanTyreGrip = frictionCount > 0 and frictionSum / frictionCount or 0
    spec.avgGroundSurfaceFactor = RealisticMechanicalSystems.getGroundHardness(vehicle)
end

local HYDRAULIC_LIFT_RATIO_DEADBAND = 0.05
local LOAD_RISE_SPEED = 0.02 -- m/s
local LOAD_RISE_TIME = 500 -- ms
local HYDRAULIC_LIFT_RATIO_INTERPOLATION_RATE = 1 / 1000

---Returns the load the wheels of a vehicle carry on the ground
-- @param table vehicle vehicle
-- @return float load load on the wheels
local function getWheelSupportLoad(vehicle)
    local supportWheelLoad = 0

    if vehicle.spec_wheels ~= nil then
        for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
            if wheel.physics.hasGroundContact then
                supportWheelLoad = supportWheelLoad + wheel.physics:getTireLoad()
            end
        end
    end

    return supportWheelLoad
end

---Tells whether a joint hitches a trailer
-- @param table jointDesc attacher joint
-- @return boolean isTrailer true for a trailer joint
local function getIsTrailerJoint(jointDesc)
    local kind = jointDesc.jointType
    return kind == AttacherJoints.JOINTTYPE_TRAILER or kind == AttacherJoints.JOINTTYPE_TRAILERLOW
        or kind == AttacherJoints.JOINTTYPE_TRAILERCAR or kind == AttacherJoints.JOINTTYPE_SEMITRAILERCAR
end

---Tells whether a hitch moved since the last reading, by the game's own flag without an earlier one
-- @param table vehicle vehicle
-- @param string hitchKey key of the hitch
-- @param table jointDesc attacher joint
-- @param table positions positions of this reading by key
-- @return boolean isMoving true when it moved
local function getIsHitchMoving(vehicle, hitchKey, jointDesc, positions)
    local position = jointDesc.moveAlpha or 0
    local last = vehicle.spec_RealisticMechanicalSystems.hitchPositions[hitchKey]
    positions[hitchKey] = position
    if last == nil then
        return jointDesc.isMoving == true and position > 0.001 and position < 0.999
    end
    return math.abs(position - last) > 0.0001
end

---Returns whether the cylinders, the joint control and a hammer work
-- @param table vehicle vehicle
-- @return boolean areCylindersMoving true while a cylinder moves
-- @return boolean isAttacherJointControlMoving true while the joint control moves
-- @return boolean isHydraulicHammerActive true while a hammer works
local function getHydraulicMotionFlags(vehicle)
    local areCylindersMoving = false
    local isAttacherJointControlMoving = false
    local isHydraulicHammerActive = false

    if vehicle.spec_cylindered ~= nil then
        local cylinderedSpec = vehicle.spec_cylindered
        areCylindersMoving = RMS_Utils.hasHydraulicActuatorCapability(vehicle)
            and (cylinderedSpec.movingToolNeedsSound == true or cylinderedSpec.movingPartNeedsSound == true)
    end

    if vehicle.spec_attacherJointControl ~= nil then
        isAttacherJointControlMoving = vehicle.spec_attacherJointControl.nextHeightDampingUpdateTime > g_time
    end

    if vehicle.spec_hydraulicHammer ~= nil and vehicle.getIsTurnedOn ~= nil then
        isHydraulicHammerActive = vehicle:getIsTurnedOn()
    end

    return areCylindersMoving, isAttacherJointControlMoving, isHydraulicHammerActive
end

---Stores the loads on their way up, over a stretch a load bouncing on its forks does not climb
-- @param table vehicle vehicle
-- @param table loads loads the machine carries, by node and mass
-- @param float elapsed time since the last reading (ms)
local function updateRisingLoads(vehicle, loads, elapsed)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local heights, risingLoads = {}, {}
    for _, load in ipairs(loads) do
        local _, height, _ = localToLocal(load.node, vehicle.rootNode, 0, 0, 0)
        local previousHeight = spec.loadHeightCache[load.node]
        heights[load.node] = height
        risingLoads[load.node] = previousHeight ~= nil and height - previousHeight > LOAD_RISE_SPEED * elapsed * 0.001
    end
    spec.loadHeightCache, spec.risingLoads = heights, risingLoads
end

---Tells whether an implement is down, by its own word or its joint's
-- @param table object implement
-- @param table? jointDesc attacher joint it hangs on
-- @return boolean? isDown true when down
local function getIsDown(object, jointDesc)
    if object.getIsLowered ~= nil then
        return object:getIsLowered(false)
    end
    return jointDesc ~= nil and jointDesc.moveDown == true
end

---Returns the area a header cut last, 0 on other machines
-- @param table object machine or implement
-- @return float area area
local function getLastCutArea(object)
    local cutter = object.spec_cutter
    if cutter == nil or cutter.workAreaParameters == nil then
        return 0
    end
    return tonumber(cutter.workAreaParameters.lastArea) or 0
end

---Adds what a machine or an implement holds up: itself, and the objects mounted on it
-- @param table loads loads by node and mass
-- @param table object machine or implement
-- @param table? lift lift that raises it, nil for the machine itself
-- @param float mass mass of the implement (t)
local function addLoads(loads, object, lift, mass)
    if lift ~= nil then
        table.insert(loads, { node = object.rootNode, mass = mass, lift = lift })
    end
    if object.spec_dynamicMountAttacher ~= nil then
        for mounted in pairs(object.spec_dynamicMountAttacher.dynamicMountedObjects) do
            local node = mounted.nodeId or mounted.rootNode
            table.insert(loads, { node = node, mass = getMass(node) })
        end
    end
end

---Reads the hydraulics, the lifts and the loads of a machine and of all it carries
-- @param table vehicle vehicle
-- @return table reading isDown, isActive, isLiftMoving, cutArea, positions by hitch, lifts and loads
local function readCarriedMachines(vehicle)
    local reading = { isDown = false, isActive = false, isLiftMoving = false, cutArea = 0, positions = {}, lifts = {}, loads = {} }
    local visited = {}
    ---Reads the machine itself or an implement, then what hangs on it, each once
    -- @param table object machine or implement
    -- @param table? carrier what it hangs on, nil for the machine itself
    -- @param integer? jointIndex index of the joint of the carrier
    -- @param table? lift lift of the machine that raises it
    local function visit(object, carrier, jointIndex, lift)
        if visited[object] then
            return
        end
        visited[object] = true

        local joints = object.spec_attacherJoints ~= nil and object.spec_attacherJoints.attacherJoints or {}
        local jointDesc = carrier ~= nil and carrier.spec_attacherJoints.attacherJoints[jointIndex] or nil
        local isMoving = false
        if carrier == nil then
            for index, ownJoint in pairs(joints) do
                if RMS_Utils.getIsHydraulicLiftJoint(ownJoint) then
                    isMoving = isMoving or getIsHitchMoving(vehicle, "own:" .. index, ownJoint, reading.positions)
                end
            end
        elseif RMS_Utils.getIsHydraulicLiftJoint(jointDesc) then
            isMoving = getIsHitchMoving(vehicle, tostring(object) .. ":" .. jointIndex, jointDesc, reading.positions)
        end

        local isDown, mass = getIsDown(object, jointDesc), object:getTotalMass(true)
        local isCylinderMoving, isJointControlMoving, isHammering = getHydraulicMotionFlags(object)
        if isDown then
            reading.isDown = true
        end
        if isMoving then
            reading.isLiftMoving = true
        end
        if isMoving or isCylinderMoving or isJointControlMoving or isHammering then
            reading.isActive = true
        end
        reading.cutArea = math.max(reading.cutArea, getLastCutArea(object))

        if carrier ~= nil then
            if carrier == vehicle then
                lift = { root = object, jointDesc = jointDesc, mass = 0, supportLoad = 0, isMoving = isMoving, isDown = isDown }
                table.insert(reading.lifts, lift)
            end
            if carrier == vehicle or not object.spec_attachable.isHardAttached then
                lift.mass = lift.mass + mass
            end
            lift.supportLoad = lift.supportLoad + getWheelSupportLoad(object)
        end
        if lift == nil or not getIsTrailerJoint(lift.jointDesc) then
            addLoads(reading.loads, object, lift, mass)
        end

        if object.getAttachedImplements ~= nil then
            for _, attached in pairs(object:getAttachedImplements()) do
                if attached.object ~= nil then
                    visit(attached.object, object, attached.jointDescIndex, lift)
                end
            end
        end
    end
    visit(vehicle, nil, nil, nil)
    return reading
end

---Moves the share of its mass a hitch carries toward the reading, applied once past a deadband
-- @param table spec RMS specialization of the vehicle
-- @param table lift lift read
-- @param float elapsed time since the last reading (ms)
-- @return table state share followed and share applied
local function followLiftShare(spec, lift, elapsed)
    local state = spec.hydraulicsLiftRatioCache[lift.root] or { followed = 0, applied = 0 }
    local carried = lift.mass > 0 and math.clamp((lift.mass - lift.supportLoad) / lift.mass, 0, 1) or 0
    local step = elapsed * HYDRAULIC_LIFT_RATIO_INTERPOLATION_RATE
    state.followed = math.clamp(state.followed + math.clamp(carried - state.followed, -step, step), 0, 1)
    if math.abs(state.followed - state.applied) > HYDRAULIC_LIFT_RATIO_DEADBAND then
        state.applied = state.followed
    end
    return state
end

---Stores the lifted and raising masses, the hydraulic activity and the crop dust of the implements
-- @param table vehicle vehicle
-- @param float elapsed time since the last reading (ms)
local function updateCarriedMachines(vehicle, elapsed)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local reading = readCarriedMachines(vehicle)
    spec.isHydraulicActive, spec.isHydraulicLiftMoving = reading.isActive, reading.isLiftMoving
    spec.hasRaisedImplement, spec.hasLoweredImplement = false, reading.isDown
    spec.hitchedMass, spec.raisingMass, spec.hydraulicLiftMassByJoint = 0, 0, {}

    local lockedContainer, shares = RMS_Utils.getLockedHookLiftContainer(vehicle), {}
    for _, lift in ipairs(reading.lifts) do
        if lift.root ~= lockedContainer and not getIsTrailerJoint(lift.jointDesc) then
            local share = followLiftShare(spec, lift, elapsed)
            shares[lift.root] = share
            if not lift.isDown then
                local mass = lift.mass * share.applied
                spec.hitchedMass = spec.hitchedMass + mass
                spec.raisingMass = spec.raisingMass + (lift.isMoving and mass or 0)
                spec.hasRaisedImplement = spec.hasRaisedImplement or share.applied > 0
                if RMS_Utils.getIsHydraulicLiftJoint(lift.jointDesc) then
                    spec.hydraulicLiftMassByJoint[lift.jointDesc] = mass
                end
            end
        end
    end

    updateRisingLoads(vehicle, reading.loads, elapsed)
    for _, load in ipairs(reading.loads) do
        local isWeighedByHitch = load.lift ~= nil and load.lift.isMoving
        if spec.isHydraulicActive and not isWeighedByHitch and spec.risingLoads[load.node] then
            spec.raisingMass = spec.raisingMass + load.mass
        end
    end

    spec.hitchPositions, spec.hydraulicsLiftRatioCache = reading.positions, shares
    spec.raisesCropDust = reading.cutArea > 0 and vehicle:getIsOnField() and vehicle:getLastSpeed() >= 0.5
        and (vehicle.getIsTurnedOn == nil or vehicle:getIsTurnedOn())
end


local SUSPENSION_STROKE_RATE_MAX = 15 -- suspension travels per second

---Stores the chassis vibration from the stroke speed of the suspensions and the driving speed
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function readVibration(vehicle, dt)
    local vibrationNow = vehicle.spec_RealisticMechanicalSystems.vibrationReading
    local lastStrokes = vibrationNow.lastStrokes
    local speed = vehicle:getLastSpeed()

    local strokeRateSum, groundedCount = 0, 0
    for wheelIndex, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local physics = wheel.physics
        local length = physics.netInfo.suspensionLength
        local stroke = math.abs(length - (lastStrokes[wheelIndex] or length))
        lastStrokes[wheelIndex] = length
        if physics.hasGroundContact then
            groundedCount = groundedCount + 1
            if physics.suspTravel > 0.0001 then
                strokeRateSum = strokeRateSum + math.min(stroke / physics.suspTravel / (dt * 0.001), SUSPENSION_STROKE_RATE_MAX)
            end
        end
    end

    local signal = 0
    if speed > 0.003 and groundedCount > 0 then
        signal = strokeRateSum / groundedCount * math.clamp(speed, 0, 50) / 50
    end
    vibrationNow.signal = signal
    vibrationNow.smoothed = vibrationNow.smoothed + (signal - vibrationNow.smoothed) * dt / (300 + dt)
end

---Stores the steering angle, its travel rate and the steered axle load
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function readSteering(vehicle, dt)
    local steerNow = vehicle.spec_RealisticMechanicalSystems.steeringReading
    local C = RMS_Config.SYSTEMS.CHASSIS

    local angle, tireLoad, restLoad, groundContact = 0, 0, 0, 0
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local physics = wheel.physics
        if RMS_Drivetrain.getIsWheelSteerable(wheel) then
            angle = math.max(angle, math.abs(physics.steeringAngle))
            tireLoad = tireLoad + physics:getTireLoad()
            restLoad = restLoad + physics.restLoad
        end
        if physics.hasGroundContact then
            groundContact = 1
        end
    end

    local articulatedAxis = vehicle.spec_articulatedAxis
    if articulatedAxis ~= nil and articulatedAxis.componentJoint ~= nil then
        angle = math.max(angle, math.abs(articulatedAxis.curRot))
    end

    local lock = vehicle.rotatedTime >= 0 and vehicle.maxRotTime or -vehicle.minRotTime
    local position = lock > 0 and vehicle.rotatedTime / lock or 0
    steerNow.travelRate = math.abs(position - steerNow.position) / (dt * 0.001)
    steerNow.position = position

    local drivable = vehicle.spec_drivable
    steerNow.angleMagnitude = angle
    steerNow.inputMagnitude = drivable ~= nil and math.abs(drivable.axisSide) or 0
    steerNow.groundContact = groundContact
    steerNow.axleLoadRatio = restLoad > 0 and math.min(tireLoad / restLoad, C.STEER_LOAD_AXLE_RATIO_MAX) or 1
end

---Stores the braking and the power to mass ratios
-- @param table vehicle vehicle
local function readBrakes(vehicle)
    local brakeNow = vehicle.spec_RealisticMechanicalSystems.brakeReading
    local totalMass = vehicle:getTotalMass()
    local horsepower = math.max(vehicle:getMotor().peakMotorPower * RMS_Fluids.KW_TO_HP, 0.001)
    brakeNow.towedMass = math.max(totalMass - vehicle:getTotalMass(true), 0)
    brakeNow.hpTrailerMassRatio = horsepower / math.max(brakeNow.towedMass, 0.01)
    brakeNow.hpGrossMassRatio = horsepower / math.max(totalMass, 0.01)
    -- the park brake hold left out of the pedal
    brakeNow.pedal = math.clamp(RMS_Drivetrain.getGameBrakePedal(vehicle), 0, 1)
    brakeNow.isBraking = RMS_Drivetrain.getIsDriverBraking(vehicle)
end

---Returns the share of the fuel left, the diesel tank read before methane or a traction battery
-- @param table vehicle vehicle
-- @return float share share, 0 to 1
local function getFuelShare(vehicle)
    local unitIndex = vehicle:getConsumerFillUnitIndex(FillType.DIESEL)
    if unitIndex == nil then
        for _, consumer in pairs(vehicle.spec_motorized.consumers) do
            if consumer.fillType == FillType.ELECTRICCHARGE or consumer.fillType == FillType.METHANE then
                unitIndex = consumer.fillUnitIndex
                break
            end
        end
    end
    local capacity = unitIndex ~= nil and vehicle:getFillUnitCapacity(unitIndex) or 0
    return capacity > 0 and vehicle:getFillUnitFillLevel(unitIndex) / capacity or 0
end

---Stores the fuel level, the idle time and the exhaust deposits
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function readFuelAndExhaust(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local fuelReading = spec.fuelReading

    fuelReading.level = getFuelShare(vehicle)
    if spec.isElectricMachine then
        return
    end

    if vehicle:getIsMotorStarted() then
        local outdoorAirTemp = RMS_Utils.getAmbientTemperature()

        fuelReading.temperature = math.max(RealisticMechanicalSystems.toFiniteNumber(spec.rawCoolantTemp, outdoorAirTemp, -80, 160) / 3.6, outdoorAirTemp)

        local motorLoad = RMS_Utils.getEngineLoadShare(vehicle)
        local idleSeconds = fuelReading.idleSeconds
        local isIdle = RealisticMechanicalSystems.getIsIdling(vehicle)

        if isIdle then
            local deposit = RMS_Config.SYSTEMS.FUEL
            idleSeconds = math.min(idleSeconds + dt / 1000, deposit.IDLE_DEPOSIT_START_S + deposit.IDLE_DEPOSIT_BUILD_S)
        else
            idleSeconds = 0
        end

        fuelReading.idleSeconds = idleSeconds
        fuelReading.wetStackingLevel = RMS_Exhaust.calculateWetStackingLevel({
            depositLevel = fuelReading.wetStackingLevel,
            idleSeconds = idleSeconds,
            load = motorLoad,
            dt = dt,
            coolantTemp = spec.rawCoolantTemp,
            isIdle = isIdle,
            isDiesel = spec.isDieselVehicle
        })
        fuelReading.particulateFilterAsh, fuelReading.particulateFilterOilAsh = RMS_Exhaust.calculateParticulateFilterAsh({
            ash = fuelReading.particulateFilterAsh,
            oilAsh = fuelReading.particulateFilterOilAsh,
            isStageV = spec.hasParticulateFilter == true,
            suitedShare = spec.engineOilSuitedShare,
            dt = dt
        })
        fuelReading.particulateFilterLevel, fuelReading.particulateFilterRegenerationMs, fuelReading.isParticulateFilterRegenerating =
            RMS_Exhaust.calculateParticulateFilterLoad({
                depositLevel = fuelReading.particulateFilterLevel,
                regenerationMs = fuelReading.particulateFilterRegenerationMs,
                ash = fuelReading.particulateFilterAsh,
                isStageV = spec.hasParticulateFilter == true,
                isBlocked = spec.faultEffects.PARTICULATE_FILTER_BLOCKED ~= nil,
                isForced = fuelReading.isForcedRegeneration,
                load = motorLoad,
                coolantTemperature = spec.rawCoolantTemp,
                dt = dt
            })
        -- a forced regeneration ends with the regeneration, finished or stopped by a cold engine
        fuelReading.isForcedRegeneration = fuelReading.isForcedRegeneration and fuelReading.isParticulateFilterRegenerating
    else
        fuelReading.temperature = 0
        fuelReading.idleSeconds = 0
        fuelReading.particulateFilterRegenerationMs = 0
        fuelReading.isParticulateFilterRegenerating = false
        fuelReading.isForcedRegeneration = false
    end
end

---Stores the PTO power, its engagements and the shaft angles
-- @param table vehicle vehicle
local function updatePtoState(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not spec.systems.pto.enabled then
        spec.isPtoTurning = false
        spec.ptoTorque = 0
        spec.ptoRpm = 0
        spec.ptoPower = 0
        spec.ptoUtilization = 0
        spec.ptoShaftAngle, spec.frontPtoShaftAngle = 0, 0
        spec.ptoShaftLimit = RMS_Config.MACHINE.DIRECT_FAILURES.PTO_SHAFT_ANGLE.limit
        spec.frontPtoShaftLimit = spec.ptoShaftLimit
        spec.ptoShaftWear = 0
        spec.isPtoShaftBent = false
        for _, side in pairs(spec.ptoSides) do
            side.isTurning, side.demandTorque = false, 0
        end
        return
    end

    local ptoData = RMS_Utils.getConnectedPtoData(vehicle)

    spec.isPtoTurning = ptoData.isActive
    spec.ptoTorque = math.max(ptoData.torque, 0)
    spec.ptoRpm = math.max(ptoData.rpm, 0)
    spec.ptoPower = math.max(ptoData.power, 0)
    spec.ptoUtilization = RMS_Utils.getPtoNativeCapacityData(vehicle, spec.ptoTorque)

    local isAIActive = vehicle:getIsAIActive()
    for name, driven in pairs(ptoData.sides) do
        local side = spec.ptoSides[name]
        -- an implement started on a PTO already turning engages no clutch
        if driven.wearsClutch and not side.isTurning then
            local wear, isShock = RMS_Utils.getPtoEngagementWear(vehicle, name, driven.torque, isAIActive and 0 or spec.ptoLastRpmShare)
            side.engagementCount = side.engagementCount + 1
            side.engagementWear = side.engagementWear + wear
            side.isShock = side.isShock or isShock
        end
        side.isTurning, side.demandTorque = driven.isTurning, driven.demandTorque
    end
    spec.ptoShaftAngle = isAIActive and 0 or ptoData.rearShaft.angle
    spec.ptoShaftLimit = ptoData.rearShaft.limit
    spec.frontPtoShaftAngle = isAIActive and 0 or ptoData.frontShaft.angle
    spec.frontPtoShaftLimit = ptoData.frontShaft.limit
    spec.ptoShaftWear = isAIActive and 0 or ptoData.shaftWear
    spec.isPtoShaftBent = not isAIActive and math.max(ptoData.rearShaft.crossAngle, ptoData.frontShaft.crossAngle)
        > RMS_Config.SYSTEMS.PTO.SHAFT_CONTINUOUS_ANGLE

    local motor = vehicle:getMotor()
    spec.ptoLastRpmShare = math.max(RMS_Utils.getMotorRpmShareAboveIdle(vehicle)
        - (RMS_Breakdowns.getImplementHeldRpm(vehicle) - motor.minRpm) / (motor.maxRpm - motor.minRpm), 0)
end

---Returns the speed where the torque curve gives the torque asked, at the lowest the speed where it reaches its peak
-- @param table curve torque curve
-- @param float rpm engine speed (rpm)
-- @param float demand torque asked against the torque at that speed
-- @return float luggedRpm lugged speed (rpm)
local function getLuggedRpm(curve, rpm, demand)
    local upperRpm, upperTorque = rpm, curve:get(rpm)
    local asked = demand * upperTorque
    for index = #curve.keyframes, 1, -1 do
        local keyframe = curve.keyframes[index]
        if keyframe.time < upperRpm then
            if keyframe[1] <= upperTorque then
                return upperRpm
            end
            if keyframe[1] >= asked then
                return upperRpm - (upperRpm - keyframe.time) * (asked - upperTorque) / (keyframe[1] - upperTorque)
            end
            upperRpm, upperTorque = keyframe.time, keyframe[1]
        end
    end
    return upperRpm
end

---Lugs the engine down its torque curve while it is asked more than its full load
-- @param table vehicle vehicle
function RealisticMechanicalSystems.updateEngineLugging(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.rpmDrop = 0
    if vehicle:getIsMotorStarted() and spec.motorDemand > 1 then
        local motor = vehicle:getMotor()
        local rpm = motor:getLastRealMotorRpm()
        spec.rpmDrop = rpm - getLuggedRpm(motor:getTorqueCurve(), rpm, spec.motorDemand)
    end
end

VehicleMotor.getLastModulatedMotorRpm = Utils.overwrittenFunction(VehicleMotor.getLastModulatedMotorRpm, function(self, superFunc)
    local spec = RMS_Breakdowns.getLoadedSpec(self.vehicle)
    return superFunc(self) - (spec ~= nil and spec.rpmDrop or 0)
end)

VehicleMotor.getSmoothLoadPercentage = Utils.overwrittenFunction(VehicleMotor.getSmoothLoadPercentage, function(self, superFunc)
    local spec = RMS_Breakdowns.getLoadedSpec(self.vehicle)
    if spec == nil or spec.isUntracked or self.smoothedLoadPercentage < 0 then
        return superFunc(self)
    end
    return RMS_Utils.getEngineLoadShare(self.vehicle)
end)

local STEADY_READING_TIME = 200 -- ms

---
function RealisticMechanicalSystems:onUpdateTick(dt)
    local spec = self.spec_RealisticMechanicalSystems
    if not self.isServer or spec.isUntracked then
        return
    end
    updatePtoState(self)
    readStarter(self)
    updateDrivenWheelSpeed(self)
    -- slip and strokes tremble from tick to tick, read over a longer stretch
    spec.steadyReadingTimer = spec.steadyReadingTimer + dt
    spec.steadyReadingElapsed = spec.steadyReadingElapsed + dt
    if spec.steadyReadingTimer >= STEADY_READING_TIME then
        readWheelSlip(self)
        readVibration(self, spec.steadyReadingElapsed)
        spec.steadyReadingTimer, spec.steadyReadingElapsed = spec.steadyReadingTimer % STEADY_READING_TIME, 0
    end
    readSteering(self, dt)
    readBrakes(self)
    -- costly readings that change slowly
    spec.implementReadingTime = spec.implementReadingTime + dt
    if spec.implementReadingTime >= LOAD_RISE_TIME then
        updateWheelGroundState(self)
        updateCarriedMachines(self, spec.implementReadingTime)
        spec.isSheltered = self:isSheltered()
        spec.implementReadingTime = 0
    end
    readFuelAndExhaust(self, dt)
    RMS_Breakdowns.updateParticulateFilterOverload(self)
    RMS_Breakdowns.updateEngineDerate(self, dt)
end
