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

---Returns the torque the engine turns besides its friction
-- @param table vehicle vehicle
-- @param table motor motor
-- @param float rotSpeed engine speed (rad/s)
-- @param float? organTorque torque of the harvesting parts out of the crop (kNm), nil on a machine RMS has no measure for
-- @return float torque torque (kNm)
-- @return float motionTorque torque of moving a harvester (kNm), 0 on other machines
local function getWorkTorque(vehicle, motor, rotSpeed, organTorque)
    local skipped = {}
    local torque, motionTorque = 0, 0
    if organTorque ~= nil then
        skipped[vehicle] = true
        for cutter in pairs(vehicle.spec_combine.attachedCutters) do
            skipped[cutter] = true
        end
        motionTorque = RMS_HarvestLoad.getPropulsionPower(vehicle) / rotSpeed
        torque = organTorque + motionTorque
    elseif not getIsSleeping(vehicle.rootNode) then
        local pedal = math.abs(motor.lastAcceleratorPedal)
        local damping = (motor:getDampingRateFullThrottle() * pedal + motor:getDampingRateZeroThrottleClutchEngaged() * (1 - pedal))
            * motor:getMotorRotSpeed()
        torque = math.max(motor.lastMotorAppliedTorque - motor.lastMotorExternalTorque - damping, 0)
    end
    local ptoTorque = 0
    for _, child in ipairs(vehicle.childVehicles) do
        if child.getConsumedPtoTorque ~= nil and not skipped[child] then
            local childTorque, multiplier = child:getConsumedPtoTorque(nil, true)
            ptoTorque = ptoTorque + childTorque * multiplier
        end
    end
    return torque + ptoTorque / motor:getPtoMotorRpmRatio(), motionTorque
end

---Stores the engine load with its friction and accessories, the work of the engine and the load at stock power
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems.updateDynamicMotorLoad(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local motor = vehicle:getMotor()
    local rpm = motor:getLastRealMotorRpm()
    local load = 0
    spec.workMotorLoad = 0
    if vehicle:getIsMotorStarted() and rpm > 0 then
        local rotSpeed = rpm * math.pi / 30
        local curve = motor:getTorqueCurveValue(rpm)
        local organPower, hasAccessories = RMS_HarvestLoad.getOrganPower(vehicle)
        local harvestPower, harvestHoldsAccessories, harvestHoldsMotion = RMS_HarvestLoad.getEnginePower(vehicle)
        local isHarvester = organPower ~= nil
        local harvestRotSpeed = (isHarvester or harvestPower ~= nil) and getHarvestRotSpeed(motor, rotSpeed) or nil
        local torque, motionTorque = getWorkTorque(vehicle, motor, rotSpeed, isHarvester and organPower / harvestRotSpeed or nil)
        local harvestTorque = harvestPower ~= nil and harvestPower / harvestRotSpeed or 0
        local harvestMotion = harvestPower ~= nil and not harvestHoldsMotion and motionTorque or 0
        local work = math.max(torque, harvestTorque + harvestMotion)
        spec.workMotorLoad = curve > 0 and work / curve or 0
        if motor.rawLoadPercentage == -1 and (not isHarvester or work <= 0) then
            load = 0
        elseif spec.isElectricVehicle then
            -- the ground drive of a harvester takes at most what the engine has left, only the crop pulls it down
            local driven = isHarvester and math.max(math.min(work, curve), torque - motionTorque, harvestTorque) or work
            load = curve > 0 and driven / curve or (work > 0 and 1 or 0)
        else
            local friction, accessoryTorque = RMS_Utils.getEngineLossTorque(motor, rpm)
            local accessories = hasAccessories and 0 or accessoryTorque
            local harvestAccessories = harvestHoldsAccessories and 0 or accessoryTorque
            local machineLoad = (torque + accessories + friction) / (curve + friction)
            local harvestLoad = (harvestTorque + harvestMotion + harvestAccessories + friction) / (curve + friction)
            -- the ground drive takes at most what the engine has left, only the crop pulls it down
            local cropTorque = math.max(isHarvester and torque - motionTorque + accessories or 0, harvestTorque + harvestAccessories)
            load = math.max(math.min(math.max(machineLoad, harvestLoad), 1), (cropTorque + friction) / (curve + friction))
        end
    end
    local tau = load == 0 and RMS_Config.SYSTEMS.HARVEST.SHOWN_LOAD_STOP_TAU or RMS_Config.SYSTEMS.ENGINE.SHOWN_LOAD_TAU
    spec.motorDemand = spec.motorDemand + (load - spec.motorDemand) * (1 - math.exp(-dt * 0.001 / tau))
    spec.dynamicMotorLoad = RealisticMechanicalSystems.sanitizeNumber(RMS_EngineRemap.getStockLoad(vehicle, RMS_Utils.getMotorLoad(vehicle)),
        0, 0, 1.5)
end

---Stores whether the starter turns the engine
-- @param table vehicle vehicle
local function updateStarterState(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.isCranking = not spec.isElectricVehicle and RMS_Start.getIsCranking(vehicle)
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
        local physicsWheel = wheel ~= nil and wheel.physics or nil
        if physicsWheel ~= nil and physicsWheel.wheelShapeCreated and physicsWheel.hasGroundContact and physicsWheel.radius > 0 then
            local axleSpeed = getWheelShapeAxleSpeed(wheel.node, physicsWheel.wheelShape)
            callback(physicsWheel, math.abs(axleSpeed * physicsWheel.radius))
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
local function updateWheelSlip(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local wheelSpeed = spec.drivenWheelSpeed
    local groundSpeed = math.abs(vehicle.lastSpeedReal * 1000)
    local longitudinalSlipIntensity = wheelSpeed > 0.0001 and math.clamp((wheelSpeed - groundSpeed) / wheelSpeed, 0, 1) or 0

    -- a lone spike of the physics left out, a lasting slip kept
    local previousSlip = spec._wheelSlipPreviousSample
    local olderSlip = spec._wheelSlipOlderSample
    spec._wheelSlipPreviousSample = longitudinalSlipIntensity
    spec._wheelSlipOlderSample = previousSlip
    spec.wheelSlipIntensity = longitudinalSlipIntensity + previousSlip + olderSlip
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
    forEachDrivenWheel(vehicle, function(physicsWheel, speed)
        speedSum, wheelCount = speedSum + speed, wheelCount + 1
        local slipSpeed = speed - groundSpeed
        if slipSpeed > 0 then
            local traction = T.scale * (1 - math.exp(-T.mobility * mobility)) * (1 - math.exp(-T.slip * slipSpeed / speed)) + T.base
            slipPower = slipPower + traction * physicsWheel:getTireLoad() * 9.81 * slipSpeed
        end
    end)
    return wheelCount > 0 and speedSum / wheelCount or 0, slipPower
end

---Stores the tyre friction and the share of hard ground under the wheels
-- @param table vehicle vehicle
local function updateWheelGroundState(vehicle)
    local spec_wheels = vehicle.spec_wheels
    local spec = vehicle.spec_RealisticMechanicalSystems

    local frictionSum = 0
    local frictionCount = 0
    local surfaceFactorSum = 0
    local groundedWheelCount = 0
    for _, wheel in ipairs(spec_wheels.wheels) do
        local physics = wheel.physics
        if physics.hasGroundContact then
            groundedWheelCount = groundedWheelCount + 1

            local coeff = physics.tireGroundFrictionCoeff
            if coeff > 0 then
                frictionSum = frictionSum + coeff
                frictionCount = frictionCount + 1
            end

            local densityType = physics.densityType or FieldGroundType.NONE
            local groundDepth = math.clamp(physics.groundDepth, 0, 1)
            local groundType = WheelsUtil.getGroundType(
                densityType ~= FieldGroundType.NONE,
                physics.contact ~= WheelContactType.GROUND,
                groundDepth
            )
            if groundType == WheelsUtil.GROUND_ROAD then
                surfaceFactorSum = surfaceFactorSum + 1
            elseif groundType == WheelsUtil.GROUND_HARD_TERRAIN then
                surfaceFactorSum = surfaceFactorSum + (1 - groundDepth)
            end
        end
    end

    spec.avgTireGroundFrictionCoeff = frictionCount > 0 and frictionSum / frictionCount or 0
    spec.avgGroundSurfaceFactor = groundedWheelCount > 0 and surfaceFactorSum / groundedWheelCount or 0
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

---Tells whether a joint type hitches a trailer
-- @param integer jointTypeId AttacherJoints joint type
-- @return boolean isTrailer true for a trailer joint
local function isTrailerJointType(jointTypeId)
    return jointTypeId == AttacherJoints.JOINTTYPE_TRAILER
        or jointTypeId == AttacherJoints.JOINTTYPE_TRAILERLOW
        or jointTypeId == AttacherJoints.JOINTTYPE_TRAILERCAR
        or jointTypeId == AttacherJoints.JOINTTYPE_SEMITRAILERCAR
end

---Tells whether a hitch moves since the last update
-- @param table vehicle vehicle
-- @param any moveKey key of the hitch
-- @param table jointDesc attacher joint
-- @param table nextMoveAlphaCache positions of this update by key
-- @return boolean isMoving true while it moves
local function getMoveState(vehicle, moveKey, jointDesc, nextMoveAlphaCache)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local moveAlpha = jointDesc.moveAlpha or 0
    local prevMoveAlpha = spec.hydraulicsMoveAlphaCache[moveKey]
    nextMoveAlphaCache[moveKey] = moveAlpha

    if prevMoveAlpha ~= nil then
        return math.abs(moveAlpha - prevMoveAlpha) > 0.0001
    end

    local isMovingRaw = jointDesc.isMoving == true
    return isMovingRaw and moveAlpha > 0.001 and moveAlpha < 0.999
end

---Returns whether the cylinders, the joint control and a hammer work
-- @param table vehicle vehicle
-- @return boolean isCylinderedMoving true while a cylinder moves
-- @return boolean isAttacherJointControlMoving true while the joint control moves
-- @return boolean isHydraulicHammerActive true while a hammer works
local function getHydraulicMotionFlags(vehicle)
    local isCylinderedMoving = false
    local isAttacherJointControlMoving = false
    local isHydraulicHammerActive = false

    if vehicle.spec_cylindered ~= nil then
        local cylinderedSpec = vehicle.spec_cylindered
        isCylinderedMoving = RMS_Utils.hasHydraulicActuatorCapability(vehicle)
            and (cylinderedSpec.movingToolNeedsSound == true or cylinderedSpec.movingPartNeedsSound == true)
    end

    if vehicle.spec_attacherJointControl ~= nil then
        isAttacherJointControlMoving = vehicle.spec_attacherJointControl.nextHeightDampingUpdateTime > g_time
    end

    if vehicle.spec_hydraulicHammer ~= nil and vehicle.getIsTurnedOn ~= nil then
        isHydraulicHammerActive = vehicle:getIsTurnedOn()
    end

    return isCylinderedMoving, isAttacherJointControlMoving, isHydraulicHammerActive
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

---Stores the lifted and raising masses and the hydraulic activity of the implements
-- @param table vehicle vehicle
-- @param float elapsed time since the last reading (ms)
local function updateImplementChainState(vehicle, elapsed)
    local spec = vehicle.spec_RealisticMechanicalSystems

    spec.liftedMass = 0
    spec.raisingMass = 0
    spec.isImplementLifted = false
    spec.isImplementLowered = false
    spec.isHydraulicActive = false
    spec.isHydraulicLiftMoving = false
    spec.hydraulicLiftMassByJoint = {}

    local nextMoveAlphaCache = {}
    local nextLiftRatioCache = {}
    local implements = {}
    local liftBranches = {}
    local loads = {}
    local visited = {}
    local maxCutterArea = 0

    ---Notes the load, lift and hydraulics of an implement and of what it carries, each once
    -- @param table vehicleObj implement
    -- @param table? parentObj vehicle it hangs on
    -- @param table? jointDesc attacher joint of the parent
    -- @param integer? jointDescIndex index of the joint
    -- @param boolean isHead true for the vehicle itself
    -- @param table? liftBranch lifted mass the implement adds to, nil to start one
    local function collectImplementState(vehicleObj, parentObj, jointDesc, jointDescIndex, isHead, liftBranch)
        if visited[vehicleObj] then
            return
        end

        visited[vehicleObj] = true
        local supportWheelLoad = getWheelSupportLoad(vehicleObj)
        local isMoving = false
        if isHead then
            if vehicleObj.spec_attacherJoints ~= nil then
                for index, headJointDesc in pairs(vehicleObj.spec_attacherJoints.attacherJoints) do
                    if RMS_Utils.getIsHydraulicLiftJoint(headJointDesc) then
                        isMoving = isMoving or getMoveState(vehicleObj, "__head:" .. tostring(index), headJointDesc, nextMoveAlphaCache)
                    end
                end
            end
        else
            local moveKey = string.format("%s:%s", tostring(vehicleObj), tostring(jointDescIndex))
            if RMS_Utils.getIsHydraulicLiftJoint(jointDesc) then
                isMoving = getMoveState(vehicle, moveKey, jointDesc, nextMoveAlphaCache)
            end
        end

        local isCylinderedMoving, isAttacherJointControlMoving, isHydraulicHammerActive = getHydraulicMotionFlags(vehicleObj)
        local isLowered = false

        if vehicleObj.getIsLowered ~= nil then
            isLowered = vehicleObj:getIsLowered(false)
        elseif jointDesc ~= nil then
            isLowered = jointDesc.moveDown == true
        end

        if vehicleObj.spec_cutter ~= nil and vehicleObj.spec_cutter.workAreaParameters ~= nil then
            maxCutterArea = math.max(maxCutterArea, tonumber(vehicleObj.spec_cutter.workAreaParameters.lastArea) or 0)
        end

        local implementData = {
            mass = vehicleObj:getTotalMass(true),
            jointTypeId = isHead and 0 or jointDesc.jointType,
            isLowered = isLowered,
            isMoving = isMoving,
            isCylinderedMoving = isCylinderedMoving,
            isAttacherJointControlMoving = isAttacherJointControlMoving,
            isHydraulicHammerActive = isHydraulicHammerActive
        }
        table.insert(implements, implementData)

        if not isHead then
            if parentObj == vehicle then
                liftBranch = {
                    root = vehicleObj,
                    mass = 0,
                    supportLoad = 0,
                    jointTypeId = implementData.jointTypeId,
                    jointDesc = jointDesc,
                    isMoving = isMoving,
                    isLowered = isLowered
                }
                table.insert(liftBranches, liftBranch)
            end

            if parentObj == vehicle or not vehicleObj.spec_attachable.isHardAttached then
                liftBranch.mass = liftBranch.mass + implementData.mass
            end
            liftBranch.supportLoad = liftBranch.supportLoad + supportWheelLoad
        end

        if isHead or not isTrailerJointType(liftBranch.jointTypeId) then
            if not isHead then
                loads[#loads + 1] = { node = vehicleObj.rootNode, mass = implementData.mass, branch = liftBranch }
            end
            local mountAttacher = vehicleObj.spec_dynamicMountAttacher
            if mountAttacher ~= nil then
                for object in pairs(mountAttacher.dynamicMountedObjects) do
                    local node = object.nodeId or object.rootNode
                    loads[#loads + 1] = { node = node, mass = getMass(node) }
                end
            end
        end

        local attachedImplements = vehicleObj.getAttachedImplements ~= nil and vehicleObj:getAttachedImplements() or nil
        if attachedImplements ~= nil then
            for _, implementData in pairs(attachedImplements) do
                local childObj = implementData.object
                if childObj ~= nil then
                    local childJointDesc = vehicleObj.spec_attacherJoints.attacherJoints[implementData.jointDescIndex]
                    collectImplementState(childObj, vehicleObj, childJointDesc, implementData.jointDescIndex, false, liftBranch)
                end
            end
        end
    end

    collectImplementState(vehicle, nil, nil, nil, true, nil)
    
    for _, impl in ipairs(implements) do
        if impl.isLowered then
            spec.isImplementLowered = true
        end
        if impl.isMoving or impl.isCylinderedMoving or impl.isAttacherJointControlMoving or impl.isHydraulicHammerActive then
            spec.isHydraulicActive = true
        end
        if impl.isMoving then
            spec.isHydraulicLiftMoving = true
        end
    end

    local lockedHookLiftContainer = RMS_Utils.getLockedHookLiftContainer(vehicle)
    for _, branch in ipairs(liftBranches) do
        if not isTrailerJointType(branch.jointTypeId) and branch.root ~= lockedHookLiftContainer then
            local carriedRatio = branch.mass > 0 and math.clamp((branch.mass - branch.supportLoad) / branch.mass, 0, 1) or 0
            local liftRatioState = spec.hydraulicsLiftRatioCache[branch.root] or {
                interpolated = 0,
                applied = 0
            }

            local maxInterpolationStep = elapsed * HYDRAULIC_LIFT_RATIO_INTERPOLATION_RATE
            local interpolationDelta = math.clamp(
                carriedRatio - liftRatioState.interpolated,
                -maxInterpolationStep,
                maxInterpolationStep
            )
            liftRatioState.interpolated = math.clamp(
                liftRatioState.interpolated + interpolationDelta,
                0,
                1
            )

            if math.abs(liftRatioState.interpolated - liftRatioState.applied) > HYDRAULIC_LIFT_RATIO_DEADBAND then
                liftRatioState.applied = liftRatioState.interpolated
            end

            nextLiftRatioCache[branch.root] = liftRatioState

            if not branch.isLowered then
                local liftedBranchMass = branch.mass * liftRatioState.applied
                spec.liftedMass = spec.liftedMass + liftedBranchMass
                if branch.isMoving then
                    spec.raisingMass = spec.raisingMass + liftedBranchMass
                end
                spec.isImplementLifted = spec.isImplementLifted or liftRatioState.applied > 0
                if branch.jointDesc ~= nil and RMS_Utils.getIsHydraulicLiftJoint(branch.jointDesc) then
                    spec.hydraulicLiftMassByJoint[branch.jointDesc] = liftedBranchMass
                end
            end
        end
    end

    local isOnField = vehicle:getIsOnField()
    local lastSpeed = vehicle:getLastSpeed()
    local isTurnedOn = vehicle.getIsTurnedOn == nil or vehicle:getIsTurnedOn()

    updateRisingLoads(vehicle, loads, elapsed)
    for _, load in ipairs(loads) do
        local isWeighedByHitch = load.branch ~= nil and load.branch.isMoving
        if spec.isHydraulicActive and not isWeighedByHitch and spec.risingLoads[load.node] then
            spec.raisingMass = spec.raisingMass + load.mass
        end
    end

    spec.hydraulicsMoveAlphaCache = nextMoveAlphaCache
    spec.hydraulicsLiftRatioCache = nextLiftRatioCache
    spec.hasDebris = maxCutterArea > 0 and isOnField and lastSpeed >= 0.5 and isTurnedOn
end


local SUSPENSION_STROKE_RATE_MAX = 15 -- suspension travels per second

---Stores the chassis vibration from the stroke speed of the suspensions and the driving speed
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateChassisVibState(vehicle, dt)
    local vibState = vehicle.spec_RealisticMechanicalSystems.chassisVibState
    local prevSuspension = vibState.prevSuspension
    local speed = vehicle:getLastSpeed()

    local strokeRateSum, groundedCount = 0, 0
    for wheelIndex, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local physics = wheel.physics
        local length = physics.netInfo.suspensionLength
        local stroke = math.abs(length - (prevSuspension[wheelIndex] or length))
        prevSuspension[wheelIndex] = length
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
    vibState.signal = signal
    vibState.smoothed = vibState.smoothed + (signal - vibState.smoothed) * dt / (300 + dt)
end

---Stores the steering angle, its travel rate and the steered axle load
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateChassisSteeringState(vehicle, dt)
    local steerState = vehicle.spec_RealisticMechanicalSystems.chassisSteerState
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
    steerState.travelRate = math.abs(position - steerState.position) / (dt * 0.001)
    steerState.position = position

    local drivable = vehicle.spec_drivable
    steerState.angleMagnitude = angle
    steerState.inputMagnitude = drivable ~= nil and math.abs(drivable.axisSide) or 0
    steerState.groundContact = groundContact
    steerState.axleLoadRatio = restLoad > 0 and math.min(tireLoad / restLoad, C.STEER_LOAD_AXLE_RATIO_MAX) or 1
end

---Stores the braking and the power to mass ratios
-- @param table vehicle vehicle
local function updateChassisBrakingState(vehicle)
    local brakeState = vehicle.spec_RealisticMechanicalSystems.chassisBrakeState
    local totalMass = vehicle:getTotalMass()
    local horsepower = math.max(vehicle:getMotor().peakMotorPower * RMS_Fluids.KW_TO_HP, 0.001)
    brakeState.trailerMass = math.max(totalMass - vehicle:getTotalMass(true), 0)
    brakeState.hpTrailerMassRatio = horsepower / math.max(brakeState.trailerMass, 0.01)
    brakeState.hpGrossMassRatio = horsepower / math.max(totalMass, 0.01)
    -- the park brake hold left out of the pedal
    brakeState.pedal = math.clamp(RMS_Drivetrain.getGameBrakePedal(vehicle), 0, 1)
    brakeState.isBraking = RMS_Drivetrain.getIsDriverBraking(vehicle)
end

---Stores the fuel level, the idle time and the exhaust deposits
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateFuelState(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local fuelState = spec.fuelState

    ---Returns the share of the fuel left
    -- @return float level level, 0 to 1
    local function resolveFuelLevel()
        local fuelFillUnit = vehicle:getConsumerFillUnitIndex(FillType.DIESEL)

        if fuelFillUnit == nil then
            for _, consumer in pairs(vehicle.spec_motorized.consumers) do
                local fillType = consumer.fillType
                if fillType == FillType.METHANE or fillType == FillType.ELECTRICCHARGE then
                    fuelFillUnit = consumer.fillUnitIndex
                    break
                end
            end
        end

        if fuelFillUnit ~= nil then
            local fuelLiters = vehicle:getFillUnitFillLevel(fuelFillUnit) or 0
            local fuelCapacity = vehicle:getFillUnitCapacity(fuelFillUnit) or 0
            return fuelCapacity > 0 and (fuelLiters / fuelCapacity) or 0
        end

        return 0
    end

    fuelState.level = resolveFuelLevel()
    if spec.isElectricVehicle then
        return
    end

    if vehicle:getIsMotorStarted() then
        local environmentTemp = RMS_Utils.getAmbientTemperature()

        fuelState.temperature = math.max(RealisticMechanicalSystems.sanitizeNumber(spec.rawEngineTemperature, environmentTemp, -80, 160) / 3.6, environmentTemp)

        local motorLoad = RMS_Utils.getMotorLoad(vehicle)
        local idleTimer = fuelState.idleTimer
        local isIdle = RealisticMechanicalSystems.getIsIdling(vehicle)

        if isIdle then
            local deposit = RMS_Config.SYSTEMS.FUEL
            idleTimer = math.min(idleTimer + dt / 1000, deposit.IDLE_DEPOSIT_START_S + deposit.IDLE_DEPOSIT_BUILD_S)
        else
            idleTimer = 0
        end

        fuelState.idleTimer = idleTimer
        fuelState.wetStackingLevel = RMS_Exhaust.calculateWetStackingLevel({
            currentLevel = fuelState.wetStackingLevel,
            idleTimer = idleTimer,
            load = motorLoad,
            dt = dt,
            engineTemperature = spec.rawEngineTemperature,
            isIdle = isIdle,
            isDiesel = spec.isDieselVehicle
        })
        fuelState.particulateFilterAsh, fuelState.particulateFilterOilAsh = RMS_Exhaust.calculateParticulateFilterAsh({
            ash = fuelState.particulateFilterAsh,
            oilAsh = fuelState.particulateFilterOilAsh,
            isStageV = spec.hasParticulateFilter == true,
            suitedShare = spec.engineOilSuitedShare,
            dt = dt
        })
        fuelState.particulateFilterLevel, fuelState.particulateFilterRegenerationMs, fuelState.isParticulateFilterRegenerating =
            RMS_Exhaust.calculateParticulateFilterLoad({
                currentLevel = fuelState.particulateFilterLevel,
                regenerationMs = fuelState.particulateFilterRegenerationMs,
                ash = fuelState.particulateFilterAsh,
                isStageV = spec.hasParticulateFilter == true,
                isBlocked = spec.activeEffects.PARTICULATE_FILTER_BLOCKED ~= nil,
                isForced = fuelState.isForcedRegeneration,
                load = motorLoad,
                coolantTemperature = spec.rawEngineTemperature,
                dt = dt
            })
        -- a forced regeneration ends with the regeneration, finished or stopped by a cold engine
        fuelState.isForcedRegeneration = fuelState.isForcedRegeneration and fuelState.isParticulateFilterRegenerating
    else
        fuelState.temperature = 0
        fuelState.idleTimer = 0
        fuelState.particulateFilterRegenerationMs = 0
        fuelState.isParticulateFilterRegenerating = false
        fuelState.isForcedRegeneration = false
    end
end

---Stores the PTO power, its engagements and the shaft angles
-- @param table vehicle vehicle
local function updatePtoState(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not spec.systems.pto.enabled then
        spec.isPtoActive = false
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
            side.isTurning = false
        end
        return
    end

    local ptoData = RMS_Utils.getConnectedPtoData(vehicle)

    spec.isPtoActive = ptoData.isActive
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
        side.isTurning = driven.isTurning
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
    if spec == nil or spec.isExcludedVehicle or self.smoothedLoadPercentage < 0 then
        return superFunc(self)
    end
    return RMS_Utils.getMotorLoad(self.vehicle)
end)

local STEADY_READING_TIME = 200 -- ms

---
function RealisticMechanicalSystems:onUpdateTick(dt)
    local spec = self.spec_RealisticMechanicalSystems
    if not self.isServer or spec.isExcludedVehicle then
        return
    end
    updatePtoState(self)
    updateStarterState(self)
    updateDrivenWheelSpeed(self)
    -- slip and strokes tremble from tick to tick, read over a longer stretch
    spec.steadyReadingTimer = spec.steadyReadingTimer + dt
    spec.steadyReadingElapsed = spec.steadyReadingElapsed + dt
    if spec.steadyReadingTimer >= STEADY_READING_TIME then
        updateWheelSlip(self)
        updateChassisVibState(self, spec.steadyReadingElapsed)
        spec.steadyReadingTimer, spec.steadyReadingElapsed = spec.steadyReadingTimer % STEADY_READING_TIME, 0
    end
    updateChassisSteeringState(self, dt)
    updateChassisBrakingState(self)
    -- costly readings that change slowly
    spec.implementReadingTime = spec.implementReadingTime + dt
    if spec.implementReadingTime >= LOAD_RISE_TIME then
        updateWheelGroundState(self)
        updateImplementChainState(self, spec.implementReadingTime)
        spec.isUnderRoof = self:isUnderRoof()
        spec.implementReadingTime = 0
    end
    updateFuelState(self, dt)
    RMS_Breakdowns.updateParticulateFilterOverload(self)
    RMS_Breakdowns.updateEngineDerate(self, dt)
end
