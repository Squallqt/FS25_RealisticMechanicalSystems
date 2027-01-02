-- Copyright © 2026 Squallqt. All rights reserved.

---Drivetrain and park brake control
RMS_Drivetrain = {}

RMS_Drivetrain.MODE = {
    TWO_WD  = 0,
    FOUR_WD = 1,
    AUTO    = 2
}

RMS_Drivetrain.PARK_KIND = {
    LEVER     = 0,
    AUTOMATIC = 1,
    AIR_VALVE = 2
}

local PARK_THROTTLE_THRESHOLD = 0.2
local PARK_STANDSTILL_KMH = 1.0
local PARK_STILL_KMH = 0.2
local PARK_SETTLE_MS = 1000
local PARK_LOCK_PEDAL = 10

local WORN_BRAKES_LOSS = 0.29 -- share of the braking lost from which a cruise control gets less of it
local SPENT_BRAKES_LOSS = 0.5 -- share of the braking lost from which the engine alone holds it back
local CRUISE_DECELERATION = 1.39 -- m/s^2, the most the engine slows a cruise control by
local DIRECTION_CHANGE_SPEED = 0.0003 -- m/ms, below which a pedal changes direction
local TRACK_STEER_INPUT_EPSILON = 0.001
local AXLE_RATIO_MIN_SPEED = 0.05 -- rad/s
local AXLE_RATIO_MAX = 99
local DIFF_LOCK_RELEASE_KMH = 10

local toFiniteNumber = RealisticMechanicalSystems.toFiniteNumber

---Returns the drivetrain settings
-- @return table config drivetrain settings
local function getConfig()
    return RMS_Config.DRIVETRAIN
end

---Returns what a table gives the first store category of an item it names
-- @param table storeItem store item
-- @param table values value by upper case category name
-- @return any? value value of that category, nil when the table names none
-- @return string? categoryName that category
function RMS_Drivetrain.getStoreItemCategoryValue(storeItem, values)
    for _, categoryName in ipairs(storeItem.categoryNames) do
        if values[categoryName] ~= nil then
            return values[categoryName], categoryName
        end
    end
    return nil
end

---Returns what a table gives the first store category of a vehicle it names
-- @param table vehicle vehicle
-- @param table values value by upper case category name
-- @return any? value value of that category, nil when the table names none or without a store item
function RMS_Drivetrain.getCategoryValue(vehicle, values)
    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    if storeItem == nil then
        return nil
    end
    return (RMS_Drivetrain.getStoreItemCategoryValue(storeItem, values))
end

---Returns the store categories of a vehicle
-- @param table vehicle vehicle
-- @return table names upper case category names, empty without a store item
function RMS_Drivetrain.getStoreCategoryNames(vehicle)
    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    return storeItem ~= nil and storeItem.categoryNames or {}
end

---Returns the main store category of a vehicle, the first the game lists
-- @param table vehicle vehicle
-- @return string? categoryName upper case category name, nil without a store item
function RMS_Drivetrain.getMainCategory(vehicle)
    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    return storeItem ~= nil and storeItem.categoryName or nil
end

---Tells whether a store item sits in one of the store categories
-- @param table storeItem store item
-- @param table categories true by upper case category name
-- @return boolean isInCategories true in one of them
function RMS_Drivetrain.getIsStoreItemInCategories(storeItem, categories)
    return RMS_Drivetrain.getStoreItemCategoryValue(storeItem, categories) ~= nil
end

---Tells whether the vehicle sits in one of the store categories
-- @param table vehicle vehicle
-- @param table categories true by upper case category name
-- @return boolean isInCategories true in one of them
function RMS_Drivetrain.getIsInCategories(vehicle, categories)
    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    return storeItem ~= nil and RMS_Drivetrain.getIsStoreItemInCategories(storeItem, categories)
end

---Tells whether the vehicle sits in one of the excluded road categories
-- @param table vehicle vehicle
-- @return boolean isRoadVehicle true in one of them
function RMS_Drivetrain.getIsRoadVehicleCategory(vehicle)
    return RMS_Drivetrain.getIsInCategories(vehicle, getConfig().EXCLUDED_CATEGORIES)
end

---Tells whether the vehicle sits in one of the machine categories
-- @param table vehicle vehicle
-- @return boolean isMachine true in one of them
function RMS_Drivetrain.getIsMachineCategory(vehicle)
    return RMS_Drivetrain.getIsInCategories(vehicle, getConfig().MACHINE_CATEGORIES)
end

---Returns the harvest organ set of a self-propelled harvester
-- @param table vehicle vehicle
-- @return string? kind organ set, nil for any other vehicle
function RMS_Drivetrain.getHarvestKind(vehicle)
    if vehicle.spec_combine == nil or vehicle.spec_motorized == nil then
        return nil
    end
    return RMS_Drivetrain.getCategoryValue(vehicle, RMS_Config.SYSTEMS.HARVEST.KINDS)
end

---Tells whether a wheel steers, on its rotation range or its rotation speed
-- @param table wheel wheel
-- @return boolean isSteerable true when it steers
function RMS_Drivetrain.getIsWheelSteerable(wheel)
    local physics = wheel.physics
    if math.abs(physics.rotMax - physics.rotMin) > 0.01 then
        return true
    end
    return math.abs(physics.rotSpeed) > 0.001
end

---Returns the position of a wheel along the machine
-- @param table wheel wheel
-- @return float z position along the machine
local function getWheelLocalZ(wheel)
    return wheel.physics.positionZ
end

---Returns the axle speed of a wheel, 0 without the wheel or before its shape exists
-- @param table? wheel wheel
-- @return float speed axle speed (rad/s)
local function getWheelAxleSpeed(wheel)
    if wheel == nil or not wheel.physics.wheelShapeCreated then
        return 0
    end
    return getWheelShapeAxleSpeed(wheel.node, wheel.physics.wheelShape)
end

---Collects the wheels a differential drives, through the graph
-- @param table differentials differentials of the vehicle
-- @param integer diffIndex0 differential, counted from 0
-- @param table wheelIndices wheels collected
-- @param table visited differentials already followed
local function collectWheelIndices(differentials, diffIndex0, wheelIndices, visited)
    local physicsIndex = diffIndex0 + 1
    if physicsIndex < 1 or visited[physicsIndex] then return end
    local differential = differentials[physicsIndex]
    if differential == nil then return end
    visited[physicsIndex] = true

    if differential.diffIndex1IsWheel then
        wheelIndices[#wheelIndices + 1] = differential.diffIndex1
    else
        collectWheelIndices(differentials, differential.diffIndex1, wheelIndices, visited)
    end
    if differential.diffIndex2IsWheel then
        wheelIndices[#wheelIndices + 1] = differential.diffIndex2
    else
        collectWheelIndices(differentials, differential.diffIndex2, wheelIndices, visited)
    end
end

---Returns the wheels one output of a differential drives
-- @param table differentials differentials of the vehicle
-- @param integer outputIndex wheel, or differential counted from 0
-- @param boolean outputIsWheel true for a wheel
-- @return table wheelIndices wheels it drives
local function getOutputWheelIndices(differentials, outputIndex, outputIsWheel)
    local wheelIndices = {}
    if outputIsWheel then
        wheelIndices[1] = outputIndex
    else
        collectWheelIndices(differentials, outputIndex, wheelIndices, {})
    end
    return wheelIndices
end

---Returns the mean world position of wheels
-- @param table vehicle vehicle
-- @param table wheelIndices wheels
-- @return float x world x
-- @return float y world y
-- @return float z world z
local function getWheelsWorldPosition(vehicle, wheelIndices)
    local x, y, z = 0, 0, 0
    for _, wheelIndex in ipairs(wheelIndices) do
        local wx, wy, wz = getWorldTranslation(vehicle:getWheelFromWheelIndex(wheelIndex).driveNode)
        x, y, z = x + wx, y + wy, z + wz
    end
    local count = #wheelIndices
    return x / count, y / count, z / count
end

---Tells whether the two outputs of a differential sit side by side, seen from the part carrying the first one
-- @param table vehicle vehicle
-- @param table wheels1 wheels of the first output
-- @param table wheels2 wheels of the second output
-- @return boolean isAcross true when one output is beside the other
local function getIsAcross(vehicle, wheels1, wheels2)
    if #wheels1 == 0 or #wheels2 == 0 then
        return false
    end
    local x1, y1, z1 = getWheelsWorldPosition(vehicle, wheels1)
    local x2, y2, z2 = getWheelsWorldPosition(vehicle, wheels2)
    local dx, _, dz = worldDirectionToLocal(vehicle:getWheelFromWheelIndex(wheels1[1]).node, x2 - x1, y2 - y1, z2 - z1)
    return math.abs(dx) > math.abs(dz)
end

---Returns the share of steered wheels and the mean position of an axle
-- @param table vehicle vehicle
-- @param table wheelIndices wheels of the axle
-- @return float steeredShare share of steered wheels
-- @return float z mean position along the machine
local function getAxleScore(vehicle, wheelIndices)
    local steerableCount, zSum, count = 0, 0, 0
    for _, wheelIndex in ipairs(wheelIndices) do
        local wheel = vehicle:getWheelFromWheelIndex(wheelIndex)
        if wheel ~= nil then
            count = count + 1
            zSum = zSum + getWheelLocalZ(wheel)
            if RMS_Drivetrain.getIsWheelSteerable(wheel) then
                steerableCount = steerableCount + 1
            end
        end
    end
    if count == 0 then
        return 0, 0
    end
    return steerableCount / count, zSum / count
end

---Tells whether the machine runs on two tracks
-- @param table vehicle vehicle
-- @return boolean isTwinTrack true on two tracks
local function getIsTwinTrack(vehicle)
    local spec_crawlers = vehicle.spec_crawlers
    local crawlers = spec_crawlers ~= nil and spec_crawlers.crawlers or nil
    if crawlers == nil or #crawlers ~= 2 then
        return false
    end

    local wheels = vehicle.spec_wheels.wheels
    if #wheels == 0 then
        return false
    end

    local crawlerTireType = WheelsUtil.getTireType("crawler")
    if crawlerTireType == nil then
        return false
    end

    for _, wheel in ipairs(wheels) do
        if wheel.physics.tireType ~= crawlerTireType then
            return false
        end
    end

    return true
end

---Tells whether the machine steers by its articulated frame
-- @param table vehicle vehicle
-- @return boolean isArticulated true with an articulated frame
local function getIsRigidAllWheelDrive(vehicle)
    local articulatedAxis = vehicle.spec_articulatedAxis
    return articulatedAxis ~= nil and articulatedAxis.componentJoint ~= nil
end

---Returns the center, primary axle and lockable differentials of a vehicle
-- @param table vehicle vehicle
-- @return table? layout layout, nil without a differential RMS can drive
function RMS_Drivetrain.buildLayout(vehicle)
    local differentials = vehicle.spec_motorized.differentials
    if next(differentials) == nil then
        return nil
    end

    local isTwinTrack = getIsTwinTrack(vehicle)
    local isRigidAllWheelDrive = not isTwinTrack and getIsRigidAllWheelDrive(vehicle)
    local layout = {
        differentialCount = #differentials,
        isTwinTrack = isTwinTrack,
        isPermanentAllWheelDrive = false,
        originals = {},
        centerIdx0 = nil,
        isCenterSharedByGrip = false,
        primaryIdx0 = nil,
        engageableWheelIndices = {},
        primaryWheelIndices = {}
    }

    local referencedAsChild = {}
    for _, differential in ipairs(differentials) do
        if not differential.diffIndex1IsWheel then
            referencedAsChild[differential.diffIndex1 + 1] = true
        end
        if not differential.diffIndex2IsWheel then
            referencedAsChild[differential.diffIndex2 + 1] = true
        end
    end

    local C = getConfig()
    local lockedSpeedRatio = isTwinTrack and C.LOCKED_TWIN_TRACK_SPEED_RATIO or C.LOCKED_AXLE_SPEED_RATIO
    local rootCount = 0
    local mixedRootIdx0 = nil
    for i, differential in ipairs(differentials) do
        local idx0 = i - 1
        local wheels1 = getOutputWheelIndices(differentials, differential.diffIndex1, differential.diffIndex1IsWheel)
        local wheels2 = getOutputWheelIndices(differentials, differential.diffIndex2, differential.diffIndex2IsWheel)
        local isLockable
        if isTwinTrack then
            -- on two tracks, the lock holds pairs of wheels only
            isLockable = differential.diffIndex1IsWheel and differential.diffIndex2IsWheel
        else
            isLockable = getIsAcross(vehicle, wheels1, wheels2)
        end
        layout.originals[idx0] = {
            torqueRatio = differential.torqueRatio,
            maxSpeedRatio = differential.maxSpeedRatio,
            diffIndex1 = differential.diffIndex1,
            diffIndex1IsWheel = differential.diffIndex1IsWheel,
            diffIndex2 = differential.diffIndex2,
            diffIndex2IsWheel = differential.diffIndex2IsWheel,
            wheels1 = wheels1,
            wheels2 = wheels2,
            isLockable = isLockable,
            lockedSpeedRatio = lockedSpeedRatio
        }

        local isInterAxle = not differential.diffIndex1IsWheel and not differential.diffIndex2IsWheel
        if not referencedAsChild[i] then
            rootCount = rootCount + 1
            local isMixedRoot = differential.diffIndex1IsWheel ~= differential.diffIndex2IsWheel
            if isMixedRoot and mixedRootIdx0 == nil then
                mixedRootIdx0 = idx0
            elseif isInterAxle and layout.centerIdx0 == nil then
                layout.centerIdx0 = idx0
            end
        end
    end

    if isTwinTrack or isRigidAllWheelDrive then
        layout.centerIdx0 = nil
    end

    if rootCount == 1 and mixedRootIdx0 ~= nil and not isTwinTrack then
        layout.isPermanentAllWheelDrive = true
        layout.centerIdx0 = nil
    elseif layout.centerIdx0 ~= nil then
        local center = layout.originals[layout.centerIdx0]
        local out1Idx0, out2Idx0 = center.diffIndex1, center.diffIndex2
        local out1Wheels, out2Wheels = center.wheels1, center.wheels2
        layout.isCenterSharedByGrip = RMS_Drivetrain.getIsInCategories(vehicle, C.TRACTOR_CATEGORIES)

        local steer1, z1 = getAxleScore(vehicle, out1Wheels)
        local steer2, z2 = getAxleScore(vehicle, out2Wheels)

        local out1IsEngageable
        if steer1 ~= steer2 then
            out1IsEngageable = steer1 > steer2
        else
            out1IsEngageable = z1 > z2 -- Vehicle forward axis is +Z
        end

        if out1IsEngageable then
            layout.primaryIdx0 = out2Idx0
            layout.engageableWheelIndices, layout.primaryWheelIndices = out1Wheels, out2Wheels
        else
            layout.primaryIdx0 = out1Idx0
            layout.engageableWheelIndices, layout.primaryWheelIndices = out2Wheels, out1Wheels
        end
    else
        for idx0 = 0, layout.differentialCount - 1 do
            if layout.originals[idx0].isLockable then
                layout.primaryIdx0 = layout.primaryIdx0 or idx0
                collectWheelIndices(differentials, idx0, layout.primaryWheelIndices, {})
            end
        end
        if layout.primaryIdx0 == nil then
            return nil
        end
    end

    return layout
end

---Creates the drivetrain state on the vehicle spec
-- @param table vehicle vehicle
function RMS_Drivetrain.prepareState(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.drivetrain = {
        layout = nil,
        layoutAnalyzed = false,
        hasControl = false,
        hasCenterDiff = false,
        driveMode = RMS_Drivetrain.MODE.TWO_WD,
        autoEngaged = false,
        diffLockRequested = false,
        diffLockEngaged = false,
        parkBrake = true,
        parkKind = RMS_Drivetrain.PARK_KIND.LEVER,
        windupStress = 0,
        windupWearFactor = 0,
        windupActive = false,
        _windupDamageLatched = false,
        _appliedMode = nil,
        _appliedTorqueRatios = {},
        _appliedSpeedRatios = {},
        _activeDifferentialIndices = nil,
        _activeFourWheelDrive = nil,
        _graphManaged = false,
        _wasAddedToPhysics = false,
        _autoConditionTimer = 0,
        _windupWarningCooldown = 0,
        _parkWarningCooldown = 0,
        _parkStandstillMs = 0,
        _parkSettleMs = 0,
        _parkWasAIActive = false,
        _parkGamePedal = 1,
        isDriverBraking = false
    }
end

---Returns the drivetrain state of a vehicle
-- @param table vehicle vehicle
-- @return table state drivetrain state
function RMS_Drivetrain.getState(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.drivetrain
end

---Tells whether the drivetrain system runs on this vehicle
-- @param table vehicle vehicle
-- @return boolean isAvailable true when it runs
function RMS_Drivetrain.getIsAvailable(vehicle)
    return RMS_Drivetrain.getState(vehicle).hasControl and getConfig().ENABLED
end

---Tells whether the vehicle carries a center differential
-- @param table vehicle vehicle
-- @return boolean hasCenterDiff true with one
function RMS_Drivetrain.getHasCenterDifferential(vehicle)
    return RMS_Drivetrain.getState(vehicle).hasCenterDiff
end

---Builds the drivetrain layout once the wheels exist
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @return boolean hasLayout true once a layout exists
local function ensureLayout(vehicle, state)
    if state.layoutAnalyzed then
        return state.layout ~= nil
    end
    if #vehicle.spec_wheels.wheels == 0 then
        return false
    end
    state.layoutAnalyzed = true

    if RMS_Drivetrain.getIsRoadVehicleCategory(vehicle) then
        state.layout = nil
        state.hasControl = false
        state.hasCenterDiff = false
        RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.DRIVETRAIN)
        return false
    end

    state.layout = RMS_Drivetrain.buildLayout(vehicle)
    local isPermanentAllWheelDrive = state.layout ~= nil and state.layout.isPermanentAllWheelDrive
    state.hasControl = state.layout ~= nil and not isPermanentAllWheelDrive
    state.hasCenterDiff = state.layout ~= nil and state.layout.centerIdx0 ~= nil
    if isPermanentAllWheelDrive then
        state.driveMode = RMS_Drivetrain.MODE.FOUR_WD
        state.autoEngaged = false
        state.diffLockRequested = false
        state.diffLockEngaged = false
    end
    RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.DRIVETRAIN)
    return state.layout ~= nil
end

---Builds the drivetrain layout of a vehicle the physics did not build it for
-- @param table vehicle vehicle
function RMS_Drivetrain.analyzeLayout(vehicle)
    ensureLayout(vehicle, RMS_Drivetrain.getState(vehicle))
end

---Tells whether electronics run the front axle and diff lock
-- @param table vehicle vehicle
-- @return boolean hasDriveManagement true with electronics
function RMS_Drivetrain.getHasDriveManagement(vehicle)
    local C = getConfig()
    return vehicle.spec_RealisticMechanicalSystems.year >= C.DRIVE_MANAGEMENT_MIN_YEAR
        and RMS_Drivetrain.getIsInCategories(vehicle, C.TRACTOR_CATEGORIES)
end

---Tells whether the drive mode selector offers AUTO
-- @param table vehicle vehicle
-- @return boolean hasAutoMode true when it offers AUTO
function RMS_Drivetrain.getHasAutoMode(vehicle)
    return RMS_Drivetrain.getHasCenterDifferential(vehicle) and RMS_Drivetrain.getHasDriveManagement(vehicle)
end

---Keeps whether the driver brakes
-- @param table vehicle vehicle
-- @param float brakePedal brake pedal
-- @param boolean automaticBrake true when the game brakes by itself
-- @param float currentSpeed speed (m/ms)
function RMS_Drivetrain.onVehiclePhysicsUpdate(vehicle, brakePedal, automaticBrake, currentSpeed)
    RMS_Drivetrain.getState(vehicle).isDriverBraking = not automaticBrake and math.abs(brakePedal) > 0
        and math.abs(currentSpeed) > DIRECTION_CHANGE_SPEED
end

---Tells whether the driver brakes the machine, as the game lights its brake lights
-- @param table vehicle vehicle
-- @return boolean isBraking true while the driver brakes
function RMS_Drivetrain.getIsDriverBraking(vehicle)
    return RMS_Drivetrain.getState(vehicle).isDriverBraking == true
end
local getIsDriverBraking = RMS_Drivetrain.getIsDriverBraking

---Returns the brake pedal the driver of a towed machine presses, read as the game reads it with the engine off
-- @param table vehicle towed vehicle
-- @return float pedal brake pedal, 0 to 1
local function getTowedDriverBrakePedal(vehicle)
    if not vehicle:getIsControlled() then
        return 0
    end
    local axisForward = vehicle.spec_drivable.axisForward
    if vehicle:getIsManualDirectionChangeActive() then
        return math.max(-axisForward, 0)
    elseif vehicle.movingDirection ~= 0 and math.sign(axisForward) ~= vehicle.movingDirection then
        return math.abs(axisForward)
    end
    return 0
end

---Returns the steering angle of the machine
-- @param table vehicle vehicle
-- @return float angle steering angle (rad)
local function getSteeringAngle(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.steeringReading.angleMagnitude
end

---Returns the full steering lock of the machine
-- @param table vehicle vehicle
-- @return float lock steering lock (rad)
local function getSteeringLock(vehicle)
    local lock = 0
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        if RMS_Drivetrain.getIsWheelSteerable(wheel) then
            lock = math.max(lock, math.abs(wheel.physics.rotMax), math.abs(wheel.physics.rotMin))
        end
    end
    local articulatedAxis = vehicle.spec_articulatedAxis
    if articulatedAxis ~= nil and articulatedAxis.componentJoint ~= nil then
        lock = math.max(lock, math.abs(articulatedAxis.rotMax), math.abs(articulatedAxis.rotMin))
    end
    return lock
end

---Returns the steering angle past which a function releases, short of the full lock
-- @param table vehicle vehicle
-- @param float degrees angle set (deg)
-- @return float limit steering angle (rad)
local function getSteeringLimit(vehicle, degrees)
    local limit = math.rad(degrees)
    local lock = getSteeringLock(vehicle) - math.rad(getConfig().STEERING_LOCK_MARGIN)
    return lock > 0 and math.min(limit, lock) or limit
end

---Tells whether the front axle is driven, the faults counted
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @return boolean isDriven true when driven, or without an axle to engage
local function getEffectiveFourWheelDrive(vehicle, state)
    if not state.hasCenterDiff then
        return true
    end
    local effects = vehicle.spec_RealisticMechanicalSystems.faultEffects
    if effects.FOUR_WD_STUCK_ENGAGED ~= nil then
        return true
    elseif effects.FOUR_WD_ENGAGE_FAILURE ~= nil then
        return false
    end
    local actuated = RMS_DiagnosticTool.getActuatedState(vehicle, "FRONT_DRIVE")
    if actuated ~= nil then
        return actuated
    end
    if state.diffLockEngaged and RMS_Drivetrain.getHasDriveManagement(vehicle) then
        return true
    end
    if state.driveMode == RMS_Drivetrain.MODE.FOUR_WD then
        return true
    elseif state.driveMode == RMS_Drivetrain.MODE.AUTO then
        return state.autoEngaged
    end
    return false
end

---Tells whether the front axle is driven
-- @param table vehicle vehicle
-- @return boolean isDriven true when driven
function RMS_Drivetrain.getIsFrontAxleDriven(vehicle)
    return getEffectiveFourWheelDrive(vehicle, RMS_Drivetrain.getState(vehicle))
end

---Tells whether the driver chose the diff lock or the 4WD by hand
-- @param table vehicle vehicle
-- @return boolean isChosen true when chosen by hand
function RMS_Drivetrain.getIsWindupChosen(vehicle)
    local state = RMS_Drivetrain.getState(vehicle)
    local effects = vehicle.spec_RealisticMechanicalSystems.faultEffects
    if state.diffLockEngaged then
        return state.diffLockRequested and effects.DIFF_LOCK_STUCK_ENGAGED == nil
    end
    return state.driveMode == RMS_Drivetrain.MODE.FOUR_WD and effects.FOUR_WD_STUCK_ENGAGED == nil
        and state.layout ~= nil and not state.layout.isPermanentAllWheelDrive
end

---Returns the speed ratio a differential takes, a lockable one locked or open
-- @param table original differential as the game set it
-- @param boolean lockEngaged true with the diff lock engaged
-- @return float ratio maximum speed ratio
local function getTargetSpeedRatio(original, lockEngaged)
    if original.isLockable then
        if lockEngaged then
            return original.lockedSpeedRatio
        end
        return math.max(original.maxSpeedRatio, getConfig().OPEN_AXLE_SPEED_RATIO)
    end

    return original.maxSpeedRatio
end

---Returns the differentials to install, the front axle left out in 2WD
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @param boolean useFullGraph true to install every differential
-- @param boolean isGameGraph true for the speed ratios the game set
-- @return table? plan differentials to install, nil when one cannot be built
-- @return table? sourceToNative installed differential by original one
local function buildDifferentialPlan(vehicle, state, useFullGraph, isGameGraph)
    local layout = state.layout
    local lockEngaged = state.diffLockEngaged
    local plan = {}
    local sourceToNative = {}
    local visiting = {}

    ---Adds a differential to the plan after the ones it drives
    -- @param any sourceIdx0 original differential, counted from 0
    -- @return integer? nativeIdx0 installed differential, nil when it cannot be built
    local function addSourceDifferential(sourceIdx0)
        local nativeIdx0 = sourceToNative[sourceIdx0]
        if nativeIdx0 ~= nil then
            return nativeIdx0
        end
        if visiting[sourceIdx0] then
            return nil
        end

        local original = layout.originals[sourceIdx0]
        if original == nil then
            return nil
        end
        visiting[sourceIdx0] = true

        ---Returns the wheel shape or the installed differential an output drives
        -- @param any outputIndex wheel or differential
        -- @param boolean outputIsWheel true for a wheel
        -- @return integer? output wheel shape or installed differential, nil when missing
        local function resolveOutput(outputIndex, outputIsWheel)
            if outputIsWheel then
                local wheel = vehicle:getWheelFromWheelIndex(outputIndex)
                local wheelShape = wheel ~= nil and wheel.physics.wheelShape or 0
                if wheelShape == 0 then
                    return nil
                end
                return wheelShape
            end
            return addSourceDifferential(outputIndex)
        end

        local output1 = resolveOutput(original.diffIndex1, original.diffIndex1IsWheel)
        local output2 = resolveOutput(original.diffIndex2, original.diffIndex2IsWheel)
        if output1 == nil or output2 == nil then
            return nil
        end

        nativeIdx0 = #plan
        plan[#plan + 1] = {
            output1 = output1,
            output1IsWheel = original.diffIndex1IsWheel,
            output2 = output2,
            output2IsWheel = original.diffIndex2IsWheel,
            torqueRatio = original.torqueRatio,
            maxSpeedRatio = isGameGraph and original.maxSpeedRatio or getTargetSpeedRatio(original, lockEngaged)
        }
        sourceToNative[sourceIdx0] = nativeIdx0
        visiting[sourceIdx0] = nil
        return nativeIdx0
    end

    if useFullGraph or layout.centerIdx0 == nil then
        for sourceIdx0 = 0, layout.differentialCount - 1 do
            if addSourceDifferential(sourceIdx0) == nil then
                return nil, nil
            end
        end
    elseif layout.primaryIdx0 == nil or addSourceDifferential(layout.primaryIdx0) == nil then
        return nil, nil
    end

    return plan, sourceToNative
end

---Installs a differential graph on the machine
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @param boolean useFullGraph true to install every differential
-- @param boolean isGameGraph true for the speed ratios the game set
-- @return boolean isInstalled true when installed
local function installDifferentialGraph(vehicle, state, useFullGraph, isGameGraph)
    local spec_motorized = vehicle.spec_motorized
    if spec_motorized.motorizedNode == nil or not vehicle.isAddedToPhysics then
        return false
    end

    local plan, sourceToNative = buildDifferentialPlan(vehicle, state, useFullGraph, isGameGraph)
    if plan == nil then
        return false
    end

    local node = spec_motorized.motorizedNode
    removeAllDifferentials(node)
    for _, differential in ipairs(plan) do
        addDifferential(
            node,
            differential.output1,
            differential.output1IsWheel,
            differential.output2,
            differential.output2IsWheel,
            differential.torqueRatio,
            differential.maxSpeedRatio
        )
    end
    vehicle:updateMotorProperties()

    state._appliedTorqueRatios, state._appliedSpeedRatios = {}, {}
    for sourceIdx0, nativeIdx0 in pairs(sourceToNative) do
        state._appliedTorqueRatios[sourceIdx0] = plan[nativeIdx0 + 1].torqueRatio
        state._appliedSpeedRatios[sourceIdx0] = plan[nativeIdx0 + 1].maxSpeedRatio
    end
    state._activeDifferentialIndices = sourceToNative
    state._activeFourWheelDrive = useFullGraph or state.layout.centerIdx0 == nil
    state._graphManaged = true
    return true
end

---Puts the original differential graph back
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @return boolean isRestored true when restored
local function restoreOriginalDifferentialGraph(vehicle, state)
    if not state._graphManaged then
        return true
    end

    if vehicle.isAddedToPhysics and not installDifferentialGraph(vehicle, state, true, true) then
        return false
    end

    state._activeDifferentialIndices = nil
    state._activeFourWheelDrive = nil
    state._graphManaged = false
    return true
end

---Installs the differential graph matching the current drive mode
-- @param table vehicle vehicle
-- @param boolean force true to install it again
function RMS_Drivetrain.applyState(vehicle, force)
    if not vehicle.isServer then return end

    local state = RMS_Drivetrain.getState(vehicle)
    local spec_motorized = vehicle.spec_motorized
    if not state.hasControl or state.layout == nil or spec_motorized.motorizedNode == nil then
        return
    end
    if not vehicle.isAddedToPhysics then
        return
    end

    local fourWheelDrive = getEffectiveFourWheelDrive(vehicle, state)
    if not force
        and state._graphManaged
        and state._activeFourWheelDrive == fourWheelDrive
        and state._appliedMode == fourWheelDrive then
        return
    end

    if not installDifferentialGraph(vehicle, state, fourWheelDrive, false) then
        return
    end

    state._appliedMode = fourWheelDrive
end

---Hands the drivetrain back to the game, the machine parked
-- @param table vehicle vehicle
function RMS_Drivetrain.releaseControl(vehicle)
    local state = RMS_Drivetrain.getState(vehicle)
    if not vehicle.isServer then
        return
    end

    if not state.parkBrake then
        RMS_Drivetrain.setDrivetrainState(vehicle, state.driveMode, state.diffLockRequested, true)
    end
    RMS_Drivetrain.refreshParkBrakePedal(vehicle)

    if state._graphManaged or state._appliedMode ~= nil then
        state.autoEngaged = false
        state.diffLockEngaged = false
        if restoreOriginalDifferentialGraph(vehicle, state) then
            state._appliedMode = nil
        end
    end

    state._windupDamageLatched = false
    state.windupActive = false
    state.windupStress = 0
    state.windupWearFactor = 0
    RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.DRIVETRAIN)
end

---Returns the torque wheels can pass to the ground before they slip
-- @param table vehicle vehicle
-- @param table wheelIndices wheels
-- @return float torque load times grip times radius, summed
local function getGripTorque(vehicle, wheelIndices)
    local torque = 0
    for _, wheelIndex in ipairs(wheelIndices) do
        local physics = vehicle:getWheelFromWheelIndex(wheelIndex).physics
        if physics.hasGroundContact then
            torque = torque + math.max(physics:getTireLoad(), 0) * physics.frictionScale * physics.tireGroundFrictionCoeff * physics.radius
        end
    end
    return torque
end

---Returns the torque share of the first output of a differential, by grip on the axle link of a tractor, as the game set it otherwise
-- @param table vehicle vehicle
-- @param table layout drivetrain layout
-- @param integer sourceIdx0 differential, counted from 0
-- @return float torqueRatio share of the first output
local function getTargetTorqueRatio(vehicle, layout, sourceIdx0)
    local original = layout.originals[sourceIdx0]
    if sourceIdx0 ~= layout.centerIdx0 or not layout.isCenterSharedByGrip then
        return original.torqueRatio
    end
    local grip1 = getGripTorque(vehicle, original.wheels1)
    local grip2 = getGripTorque(vehicle, original.wheels2)
    if grip1 + grip2 <= 0 then
        return original.torqueRatio
    end
    return grip1 / (grip1 + grip2)
end

---Sends the physics the share and speed ratio each installed differential takes, when they changed
-- @param table vehicle vehicle
-- @param table state drivetrain state
local function applyDifferentialTargets(vehicle, state)
    local spec_motorized = vehicle.spec_motorized
    local activeIndices = state._activeDifferentialIndices
    if spec_motorized.motorizedNode == nil or activeIndices == nil or not vehicle.isAddedToPhysics then
        return
    end

    local layout = state.layout
    local lockEngaged = state.diffLockEngaged
    for sourceIdx0, nativeIdx0 in pairs(activeIndices) do
        local torqueRatio = getTargetTorqueRatio(vehicle, layout, sourceIdx0)
        local speedRatio = getTargetSpeedRatio(layout.originals[sourceIdx0], lockEngaged)
        if torqueRatio ~= state._appliedTorqueRatios[sourceIdx0] or speedRatio ~= state._appliedSpeedRatios[sourceIdx0] then
            updateDifferential(spec_motorized.motorizedNode, nativeIdx0, torqueRatio, speedRatio)
            state._appliedTorqueRatios[sourceIdx0] = torqueRatio
            state._appliedSpeedRatios[sourceIdx0] = speedRatio
        end
    end
end

---Reapplies the managed graph and brakes after the game rebuilds physics
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @return boolean success true when added to physics
function RMS_Drivetrain.addToPhysics(vehicle, superFunc)
    local success = superFunc(vehicle)
    if not success then
        return false
    end

    local spec = vehicle.spec_RealisticMechanicalSystems
    local state = spec.drivetrain
    state._wasAddedToPhysics = vehicle.isAddedToPhysics
    RMS_Drivetrain.refreshParkBrakePedal(vehicle)

    if vehicle.isServer
        and not spec.isUntracked
        and getConfig().ENABLED
        and ensureLayout(vehicle, state)
        and state.hasControl then
        RMS_Drivetrain.applyState(vehicle, true)
        applyDifferentialTargets(vehicle, state)
    end

    return true
end

local PARK_SAMPLES = {
    [RMS_Drivetrain.PARK_KIND.LEVER]     = { [true] = "parkBrakeLeverApply", [false] = "parkBrakeLeverRelease" },
    [RMS_Drivetrain.PARK_KIND.AUTOMATIC] = { [true] = "parkBrakeAutoApply",  [false] = "parkBrakeAutoRelease" },
    [RMS_Drivetrain.PARK_KIND.AIR_VALVE] = { [true] = "parkBrakeTruckApply", [false] = "parkBrakeTruckRelease" }
}
local PARK_SWITCH_SAMPLES = { [true] = "parkBrakeSwitchOn", [false] = "parkBrakeSwitchOff" }

---Returns the throttle the driver gives
-- @param table vehicle vehicle
-- @return float throttle throttle, 0 to 1
local function getThrottle(vehicle)
    local spec_drivable = vehicle.spec_drivable
    return spec_drivable ~= nil and math.abs(spec_drivable.axisForward) or 0
end

---Tells whether the driver asks to drive
-- @param table vehicle vehicle
-- @return boolean hasDemand true on the throttle or the cruise control
local function getHasDriveDemand(vehicle)
    if vehicle.spec_drivable == nil then
        return false
    end

    return getThrottle(vehicle) > PARK_THROTTLE_THRESHOLD
        or vehicle:getCruiseControlState() ~= Drivable.CRUISECONTROL_STATE_OFF
end

---Tells whether the vehicle is towed
-- @param table vehicle vehicle
-- @return boolean isTowed true when attached or towed by a tow bar
local function getIsTowed(vehicle)
    return vehicle.getAttacherVehicle ~= nil and vehicle:getAttacherVehicle() ~= nil or RMS_TowBar.getTowingBar(vehicle) ~= nil
end

---Tells whether RMS runs the park brake of this vehicle
-- @param table vehicle vehicle
-- @return boolean isManaged true when RMS runs it
function RMS_Drivetrain.getIsParkBrakeManaged(vehicle)
    return getConfig().PARKBRAKE_ENABLED and not vehicle.spec_RealisticMechanicalSystems.isUntracked
end

---Returns the brake pedal the park brake holds by its kind
-- @param table state drivetrain state
-- @return float pedal brake pedal, 0 to 1
local function getParkBrakeHold(state)
    if state.parkKind == RMS_Drivetrain.PARK_KIND.AUTOMATIC then
        return 1
    elseif state.parkKind == RMS_Drivetrain.PARK_KIND.AIR_VALVE then
        return getConfig().PARKBRAKE_AIR_HOLD
    end
    return getConfig().PARKBRAKE_LEVER_HOLD
end

---Returns the brake pedal a dragging park brake leaves
-- @param table vehicle vehicle
-- @return float pedal brake pedal, 0 to 1
local function getParkBrakeDragPedal(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.parkBrakeDrag * getParkBrakeHold(RMS_Drivetrain.getState(vehicle))
end

---Returns the drivetrain state while RMS runs its park brake
-- @param table vehicle vehicle
-- @return table? state drivetrain state, nil otherwise
local function getActingParkState(vehicle)
    if not RMS_Drivetrain.getIsParkBrakeManaged(vehicle) or vehicle:getIsAIActive() or getIsTowed(vehicle) then
        return nil
    end

    return RMS_Drivetrain.getState(vehicle)
end

---Tells whether a gearbox holds the machine through its clutch
-- @param table motor motor
-- @return boolean hasClutch true for such a gearbox
local function getHasClutchGearbox(motor)
    return motor.minForwardGearRatio == nil and motor.gearType ~= VehicleMotor.TRANSMISSION_TYPE.POWERSHIFT
end

---Tells whether a machine carries an automatic park brake: a field machine of its era whose gearbox has no clutch to hold it
-- @param table vehicle vehicle
-- @return boolean hasAutomatic true with one
function RMS_Drivetrain.getHasAutomaticParkBrake(vehicle)
    return not RMS_Drivetrain.getIsRoadVehicleCategory(vehicle) and not getHasClutchGearbox(vehicle:getMotor())
        and vehicle.spec_RealisticMechanicalSystems.year >= getConfig().PARKBRAKE_AUTO_MIN_YEAR
end

---Tells whether the park brake applies and releases itself, its control working
-- @param table vehicle vehicle
-- @param table state drivetrain state of the vehicle
-- @return boolean isSelfActing true when it does
local function getIsParkBrakeSelfActing(vehicle, state)
    return state.parkKind == RMS_Drivetrain.PARK_KIND.AUTOMATIC
        and vehicle.spec_RealisticMechanicalSystems.faultEffects.PARK_BRAKE_AUTO_FAILURE == nil
end

---Tells whether a gear holds the machine with the engine off
-- @param table vehicle vehicle
-- @return boolean isHeld true when a gear holds it
local function getIsHeldInGear(vehicle)
    return not vehicle:getIsMotorStarted()
        and getHasClutchGearbox(vehicle:getMotor())
        and not vehicle:getIsMotorInNeutral()
end

---Tells whether only its tyres can hold the machine
-- @param table vehicle vehicle
-- @return boolean isLeftFree true without a driver, a gear or a park brake holding it
local function getIsLeftFree(vehicle)
    local state = getActingParkState(vehicle)
    if state == nil or state.parkBrake or getIsParkBrakeSelfActing(vehicle, state) or getIsHeldInGear(vehicle) then
        return false
    end

    return not vehicle:getIsControlled() or vehicle:getMotor().lowBrakeForceLocked == true
end

---Tells whether nothing holds the machine
-- @param table vehicle vehicle
-- @return boolean isRollingFree true when nothing holds it, its tyres included
function RMS_Drivetrain.getIsRollingFree(vehicle)
    return getIsLeftFree(vehicle) and RMS_Drivetrain.getState(vehicle)._parkSettleMs < PARK_SETTLE_MS
end

---Returns the brake pedal that puts a force on the ground
-- @param table vehicle vehicle
-- @param float force force of the machine and its tools (kN)
-- @return float pedal brake pedal, 0 to 1
local function getPedalOfForce(vehicle, force)
    local brakingForce = RealisticMechanicalSystems.getBrakingForce(vehicle, 1)
    return brakingForce > 0 and math.min(force / brakingForce, 1) or 0
end

---Returns the brake pedal that stands for the rolling resistance of a machine and its tools
-- @param table vehicle vehicle
-- @return float pedal brake pedal, 0 to 1
local function getRollingPedal(vehicle)
    return getPedalOfForce(vehicle, RealisticMechanicalSystems.getMissingDragForce(vehicle))
end

---Returns the brake pedal that stands for what slows a moving machine without its brakes, less what the physics holds back
-- @param table vehicle vehicle
-- @return float pedal brake pedal, 0 to 1
local function getRetardingPedal(vehicle)
    local motor = vehicle:getMotor()
    local power
    if vehicle.spec_RealisticMechanicalSystems.isElectricMachine then
        local C = RMS_Config.SYSTEMS.ENGINE
        power = motor.peakMotorPower * (C.FRICTION_TORQUE[#C.FRICTION_TORQUE][2] + C.ACCESSORY_TORQUE)
    else
        local rpm = RMS_Utils.hasSteplessGearbox(vehicle) and motor.maxRpm or motor:getLastRealMotorRpm()
        local friction, accessories = RMS_Utils.getEngineLossTorque(motor, rpm)
        power = (friction + accessories) * rpm * math.pi / 30
    end
    local heldPower = motor:getDampingRateZeroThrottleClutchEngaged() * motor:getMotorRotSpeed() ^ 2
    local force = RealisticMechanicalSystems.getMissingDragForce(vehicle) + math.max(power - heldPower, 0) / (vehicle:getLastSpeed() / 3.6)
    local _, rise = localDirectionToWorld(vehicle.rootNode, 0, 0, vehicle.movingDirection)
    local mostForce = vehicle:getTotalMass() * (CRUISE_DECELERATION + 9.81 * math.max(-rise, 0))
    return getPedalOfForce(vehicle, math.min(force, mostForce))
end

---Tells whether the game brakes a machine by itself, over its speed limit or its top speed
-- @param table vehicle vehicle
-- @return boolean isOverSpeed true over either
local function getIsOverSpeed(vehicle)
    local motor = vehicle:getMotor()
    local topSpeed = vehicle.movingDirection < 0 and motor:getMaximumBackwardSpeed() or motor:getMaximumForwardSpeed()
    return vehicle:getLastSpeed() > math.min(motor:getSpeedLimit(), topSpeed * 3.6)
end

---Returns the brake pedal a cruise control over its speed gets on failing brakes
-- @param table vehicle vehicle
-- @param float brakePedal brake pedal the game asks for
-- @return float pedal brake pedal
local function getCruiseBrakePedal(vehicle, brakePedal)
    local spec = RMS_Breakdowns.getLoadedSpec(vehicle)
    local effect = spec ~= nil and spec.faultEffects.BRAKE_FORCE_CHANGE or nil
    if effect == nil or vehicle:getCruiseControlState() == Drivable.CRUISECONTROL_STATE_OFF or vehicle:getIsAIActive()
        or not getIsOverSpeed(vehicle) then
        return brakePedal
    end
    local spentShare = math.clamp((-effect.value - WORN_BRAKES_LOSS) / (SPENT_BRAKES_LOSS - WORN_BRAKES_LOSS), 0, 1)
    return math.min(brakePedal, MathUtil.lerp(1, getRetardingPedal(vehicle), spentShare))
end

---Returns the brake pedal the park brake makes of the one the game asks for
-- @param table vehicle vehicle
-- @param float brakePedal brake pedal the game asks for
-- @return float pedal brake pedal, over 1 on a machine parked at rest
function RMS_Drivetrain.getParkBrakePedal(vehicle, brakePedal)
    if RMS_TowBar.getTowingBar(vehicle) ~= nil then
        return math.max(getTowedDriverBrakePedal(vehicle), getRollingPedal(vehicle))
    end
    local state = getActingParkState(vehicle)
    if state == nil then
        return brakePedal
    elseif RMS_Drivetrain.getIsRollingFree(vehicle) then
        return getRollingPedal(vehicle)
    end

    local pedal = state.parkBrake and math.max(brakePedal, getParkBrakeHold(state)) or brakePedal
    local isParked = state.parkBrake or not vehicle:getIsControlled()
    if isParked and pedal >= 1 and vehicle:getLastSpeed() < PARK_STANDSTILL_KMH then
        -- a full pedal lets a loaded wheel creep
        return PARK_LOCK_PEDAL
    end
    return pedal
end

---
function RMS_Drivetrain.brake(vehicle, superFunc, brakePedal, ...)
    brakePedal = getCruiseBrakePedal(vehicle, brakePedal)
    RMS_Drivetrain.getState(vehicle)._parkGamePedal = brakePedal

    return superFunc(vehicle, math.max(RMS_Drivetrain.getParkBrakePedal(vehicle, brakePedal), getParkBrakeDragPedal(vehicle)), ...)
end

---Returns the brake pedal the game asked for, the park brake left out
-- @param table vehicle vehicle
-- @return float pedal brake pedal
function RMS_Drivetrain.getGameBrakePedal(vehicle)
    return RMS_Drivetrain.getState(vehicle)._parkGamePedal
end

---
function RMS_Drivetrain.updateVehiclePhysics(vehicle, superFunc, axisForward, axisSide, doHandbrake, dt)
    if RMS_Drivetrain.getIsParkBrakeEngaged(vehicle)
        and RMS_Drivetrain.getState(vehicle).parkKind == RMS_Drivetrain.PARK_KIND.AUTOMATIC then
        axisForward = 0
        doHandbrake = true
    end

    local acceleration = superFunc(vehicle, axisForward, axisSide, doHandbrake, dt)

    if RMS_Drivetrain.getIsRollingFree(vehicle) then
        vehicle:stopVehicle()
    end

    return acceleration
end

---Locks the wheels of a machine parked at rest, the rear ones alone under a front loader: locked, those of the front axle the game blocks push it
-- @param table vehicle vehicle
local function lockWheels(vehicle)
    local joint, axleNode = RMS_TyreAir.getBlockedAxle(vehicle), nil
    for _, index in ipairs(joint ~= nil and joint.componentIndices or {}) do
        local node = vehicle.components[index].node
        axleNode = node ~= vehicle.rootNode and node or axleNode
    end
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local pedal = wheel.node == axleNode and 0 or PARK_LOCK_PEDAL
        if wheel.brakePedal ~= pedal then
            wheel:setBrakePedal(pedal)
        end
    end
end

---Passes the last brake request through the park brake again, then to the wheels and tools, that the game also brakes by itself
-- @param table vehicle vehicle
function RMS_Drivetrain.refreshParkBrakePedal(vehicle)
    if not vehicle.isServer or not vehicle.isAddedToPhysics then
        return
    end

    vehicle:brake(RMS_Drivetrain.getState(vehicle)._parkGamePedal)
    if getActingParkState(vehicle) == nil then
        return
    end

    local brakePedal = vehicle.spec_wheels.brakePedal
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        wheel:setBrakePedal(brakePedal)
    end
    if brakePedal == PARK_LOCK_PEDAL then
        lockWheels(vehicle)
    end
    SpecializationUtil.raiseEvent(vehicle, "onBrake", brakePedal)
end

---Passes every tracked machine through the park brake again
function RMS_Drivetrain.refreshAllParkBrakePedals()
    for _, vehicle in pairs(RMS_Main.vehicles) do
        RMS_Drivetrain.refreshParkBrakePedal(vehicle)
    end
end

---Plays the sound of the park brake by its kind
-- @param table vehicle vehicle
-- @param table state drivetrain state
local function playParkBrakeSound(vehicle, state)
    if not vehicle.isClient or not RMS_Drivetrain.getIsParkBrakeManaged(vehicle) then
        return
    end

    local samples = PARK_SAMPLES[state.parkKind]
    if state.parkKind == RMS_Drivetrain.PARK_KIND.AUTOMATIC and vehicle.spec_motorized.consumersByFillTypeName.AIR == nil then
        samples = PARK_SWITCH_SAMPLES
    end
    RMS_SoundManager.playSample(vehicle.spec_RealisticMechanicalSystems.samples[samples[state.parkBrake]])
end

---Resolves the park brake a vehicle carries: air valve, automatic or lever
-- @param table vehicle vehicle
function RMS_Drivetrain.resolveParkBrakeKind(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local state = spec.drivetrain
    local kind = RMS_Drivetrain.PARK_KIND.LEVER

    if RMS_Drivetrain.getIsRoadVehicleCategory(vehicle) then
        if vehicle.spec_motorized.consumersByFillTypeName.AIR ~= nil then
            kind = RMS_Drivetrain.PARK_KIND.AIR_VALVE
        end
    elseif RMS_Drivetrain.getHasAutomaticParkBrake(vehicle) then
        kind = RMS_Drivetrain.PARK_KIND.AUTOMATIC
    end

    if state.parkKind ~= kind then
        state.parkKind = kind
        RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.DRIVETRAIN)
        RMS_Drivetrain.refreshParkBrakePedal(vehicle)
    end
end

---Runs the park brake as the driver leaves
-- @param table vehicle vehicle
-- @param boolean wasEntered true when the local player sat in it
function RMS_Drivetrain.onDriverLeft(vehicle, wasEntered)
    if not RMS_Drivetrain.getIsParkBrakeManaged(vehicle) or vehicle:getIsAIActive() then
        return
    end

    local state = RMS_Drivetrain.getState(vehicle)
    local isAutomatic = getIsParkBrakeSelfActing(vehicle, state)
    if vehicle.isServer then
        if isAutomatic and not state.parkBrake and vehicle:getLastSpeed() < PARK_STANDSTILL_KMH then
            RMS_Drivetrain.setParkBrake(vehicle, true)
        end
        RMS_Drivetrain.refreshParkBrakePedal(vehicle)
    end

    if wasEntered and not isAutomatic and not state.parkBrake then
        g_currentMission:showBlinkingWarning(g_i18n:getText("rms_drivetrain_warning_parkbrake_released"), 4000)
    end
end

---Returns the wear the park brake takes from driving against it applied
-- @param table vehicle vehicle
-- @return float factor wear factor
function RMS_Drivetrain.getParkBrakeDragFactor(vehicle)
    if not RMS_Drivetrain.getIsParkBrakeEngaged(vehicle) or vehicle:getLastSpeed() < PARK_STANDSTILL_KMH then
        return 0
    end

    return getConfig().PARKBRAKE_DRAG_WEAR_MULTIPLIER
end

---Sets the drive mode, the lock request and the park brake, and syncs them
-- @param table vehicle vehicle
-- @param integer driveMode one of MODE
-- @param boolean diffLockRequested true to request the diff lock
-- @param boolean parkBrake true to apply it
function RMS_Drivetrain.setDrivetrainState(vehicle, driveMode, diffLockRequested, parkBrake)
    local state = vehicle.spec_RealisticMechanicalSystems.drivetrain
    if state.layout ~= nil and state.layout.isPermanentAllWheelDrive then
        driveMode = RMS_Drivetrain.MODE.FOUR_WD
        diffLockRequested = false
    end

    local parkChanged = state.parkBrake ~= parkBrake
    local changed = state.driveMode ~= driveMode
        or state.diffLockRequested ~= diffLockRequested
        or parkChanged
    state.driveMode = driveMode
    state.diffLockRequested = diffLockRequested
    state.parkBrake = parkBrake

    if parkChanged then
        state._parkStandstillMs = 0
        playParkBrakeSound(vehicle, state)
        RMS_Drivetrain.refreshParkBrakePedal(vehicle)
    end

    if vehicle.isServer then
        if state.driveMode ~= RMS_Drivetrain.MODE.AUTO then
            state.autoEngaged = false
            state._autoConditionTimer = 0
        end
        if changed then
            RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.DRIVETRAIN)
        end
    elseif changed then
        RMS_DrivetrainEvent.sendEvent(vehicle)
    end
end

---Sets the park brake
-- @param table vehicle vehicle
-- @param boolean engaged true to apply it
function RMS_Drivetrain.setParkBrake(vehicle, engaged)
    local state = RMS_Drivetrain.getState(vehicle)
    RMS_Drivetrain.setDrivetrainState(vehicle, state.driveMode, state.diffLockRequested, engaged)
end

---Steps to the next drive mode
-- @param table vehicle vehicle
function RMS_Drivetrain.cycleDriveMode(vehicle)
    local state = RMS_Drivetrain.getState(vehicle)
    if not state.hasCenterDiff then return end

    local nextMode
    if state.driveMode == RMS_Drivetrain.MODE.TWO_WD then
        nextMode = RMS_Drivetrain.MODE.FOUR_WD
    elseif state.driveMode == RMS_Drivetrain.MODE.FOUR_WD then
        nextMode = RMS_Drivetrain.getHasAutoMode(vehicle) and RMS_Drivetrain.MODE.AUTO or RMS_Drivetrain.MODE.TWO_WD
    else
        nextMode = RMS_Drivetrain.MODE.TWO_WD
    end

    RMS_Drivetrain.setDrivetrainState(vehicle, nextMode, state.diffLockRequested, state.parkBrake)
end

---Toggles the differential lock request
-- @param table vehicle vehicle
function RMS_Drivetrain.toggleDiffLock(vehicle)
    local state = RMS_Drivetrain.getState(vehicle)
    if not state.hasControl then return end
    RMS_Drivetrain.setDrivetrainState(vehicle, state.driveMode, not state.diffLockRequested, state.parkBrake)
end

---Toggles the park brake, an automatic one releasing on a running engine only
-- @param table vehicle vehicle
function RMS_Drivetrain.toggleParkBrake(vehicle)
    local state = RMS_Drivetrain.getState(vehicle)
    if state.parkBrake and state.parkKind == RMS_Drivetrain.PARK_KIND.AUTOMATIC and not vehicle:getIsMotorStarted() then
        g_currentMission:showBlinkingWarning(g_i18n:getText("rms_drivetrain_warning_parkbrake_engine_off"), 2500)
        return
    end
    if not state.parkBrake and vehicle.spec_drivable ~= nil then
        vehicle:setCruiseControlState(Drivable.CRUISECONTROL_STATE_OFF)
    end
    RMS_Drivetrain.setParkBrake(vehicle, not state.parkBrake)
end

---Engages or releases the front axle in AUTO
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @param float dt time of the step (ms)
local function updateAutoMode(vehicle, state, dt)
    if state.driveMode ~= RMS_Drivetrain.MODE.AUTO or not RMS_Drivetrain.getHasAutoMode(vehicle) then return end

    local C = getConfig()
    local speed = vehicle:getLastSpeed()
    local wantsEngage = getIsDriverBraking(vehicle)
        or (speed <= C.AUTO_DISENGAGE_SPEED and getSteeringAngle(vehicle) <= getSteeringLimit(vehicle, C.AUTO_DISENGAGE_STEER_ANGLE))

    if wantsEngage then
        state.autoEngaged = true
        state._autoConditionTimer = 0
    elseif state.autoEngaged then
        state._autoConditionTimer = state._autoConditionTimer + dt
        if state._autoConditionTimer >= C.AUTO_HYSTERESIS_MS then
            state.autoEngaged = false
            state._autoConditionTimer = 0
        end
    end
end

---Tells whether the diff lock may hold
-- @param table vehicle vehicle
-- @return boolean canHold true when it may hold
local function getCanHoldDiffLock(vehicle)
    local C = getConfig()
    local speed = vehicle:getLastSpeed()
    if not RMS_Drivetrain.getHasDriveManagement(vehicle) then
        return speed <= DIFF_LOCK_RELEASE_KMH
    end
    return speed <= C.DIFF_LOCK_RELEASE_SPEED
        and getSteeringAngle(vehicle) <= getSteeringLimit(vehicle, C.DIFF_LOCK_RELEASE_STEER_ANGLE)
        and not getIsDriverBraking(vehicle)
end

---Engages or releases the diff lock
-- @param table vehicle vehicle
-- @param table state drivetrain state
local function updateDiffLockState(vehicle, state)
    local effects = vehicle.spec_RealisticMechanicalSystems.faultEffects
    if effects.DIFF_LOCK_STUCK_ENGAGED ~= nil or effects.DIFF_LOCK_ENGAGE_FAILURE ~= nil then
        state.diffLockEngaged = effects.DIFF_LOCK_STUCK_ENGAGED ~= nil
        return
    end

    if state.diffLockRequested then
        local canHold = getCanHoldDiffLock(vehicle)
        if state.diffLockEngaged then
            if not canHold then
                state.diffLockEngaged = false
                RMS_Drivetrain.setDrivetrainState(vehicle, state.driveMode, false, state.parkBrake)
            end
        elseif canHold then
            state.diffLockEngaged = true
        end
    else
        state.diffLockEngaged = false
    end
end

---Tells whether the vehicle is turning
-- @param table vehicle vehicle
-- @return boolean isTurning true while turning
function RMS_Drivetrain.getIsTurning(vehicle)
    local steerNow = vehicle.spec_RealisticMechanicalSystems.steeringReading
    local steeringAngle = steerNow.angleMagnitude
    if steeringAngle > getConfig().WINDUP_STEER_THRESHOLD then
        return true
    end

    return getIsTwinTrack(vehicle)
        and steerNow.inputMagnitude > TRACK_STEER_INPUT_EPSILON
end

---Builds and releases the windup of a locked driveline
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @param table spec RMS specialization of the vehicle
-- @param float dt time of the step (ms)
local function updateWindupModel(vehicle, state, spec, dt)
    local C = getConfig()
    local fourWheelDrive = state.hasCenterDiff and getEffectiveFourWheelDrive(vehicle, state)
        and (state.driveMode ~= RMS_Drivetrain.MODE.AUTO or spec.faultEffects.FOUR_WD_STUCK_ENGAGED ~= nil)
    local windupFactor = 0

    if state.diffLockEngaged then
        windupFactor = 1.0
    elseif fourWheelDrive then
        windupFactor = C.WINDUP_4WD_FACTOR
    end

    if not state.diffLockEngaged then
        state._windupDamageLatched = false
    end

    if windupFactor <= 0 or vehicle:getIsAIActive() then
        state.windupActive = false
        state.windupStress = math.max(state.windupStress - (dt / 1000) * C.WINDUP_RELEASE_RATE, 0)
        state.windupWearFactor = 0
        return
    end

    local speed = vehicle:getLastSpeed()
    local friction = toFiniteNumber(spec.meanTyreGrip, 0, 0, 3)
    local steerNow = spec.steeringReading
    local steering = steerNow.angleMagnitude
    local trackSteeringInput = toFiniteNumber(steerNow.inputMagnitude, 0, 0, 1)
    local isTwinTrack = state.layout ~= nil and state.layout.isTwinTrack
    local isSteering = (isTwinTrack and trackSteeringInput > TRACK_STEER_INPUT_EPSILON)
        or steering > C.WINDUP_STEER_THRESHOLD
    local surfaceFactor = state.diffLockEngaged and 1 or toFiniteNumber(spec.avgGroundSurfaceFactor, 0, 0, 1)

    local isWindingUp = speed > 1.0
        and isSteering
        and surfaceFactor > 0
        and friction >= C.WINDUP_FRICTION_THRESHOLD

    state.windupActive = isWindingUp

    if isWindingUp then
        local stressLimit = state.diffLockEngaged and 1.0 or C.WINDUP_4WD_MAX_STRESS
        local steerFactor = isTwinTrack and trackSteeringInput or math.min(steering / 0.5, 1.0)
        local frictionFactor = math.min(friction / math.max(C.WINDUP_FRICTION_THRESHOLD, 0.001), 1.5)
        local speedFactor = math.min(speed / 10.0, 1.0)
        local rate = C.WINDUP_ACCUMULATION_RATE * steerFactor * frictionFactor * speedFactor * surfaceFactor * windupFactor
        if state.windupStress > stressLimit then
            state.windupStress = math.max(state.windupStress - (dt / 1000) * C.WINDUP_RELEASE_RATE, stressLimit)
        else
            state.windupStress = math.min(state.windupStress + (dt / 1000) * rate, stressLimit)
        end
    else
        local releaseBoost = 1.0 + (1.0 - surfaceFactor) + math.max(1.2 - friction, 0)
        state.windupStress = math.max(state.windupStress - (dt / 1000) * C.WINDUP_RELEASE_RATE * releaseBoost, 0)
    end

    if state.windupStress <= 0 then
        state._windupDamageLatched = false
    end

    if state.diffLockEngaged and state.windupStress >= 1.0 and not state._windupDamageLatched then
        if spec.systems.transmission.enabled then
            vehicle:wearSystemAtOnce(RealisticMechanicalSystems.SYSTEMS.TRANSMISSION, C.WINDUP_INSTANT_DAMAGE, nil,
                RMS_Drivetrain.getIsWindupChosen(vehicle) and "windup" or nil)
            state._windupDamageLatched = true
            state.windupStress = 0.5
            RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.WEAR)
        end
    end

    if state.windupStress > 0 and isWindingUp then
        state.windupWearFactor = (1 + state.windupStress) ^ C.WINDUP_GEAR_EXPONENT - 1
    else
        state.windupWearFactor = 0
    end

end

---Warns the driver of the park brake and windup
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @param float dt time of the step (ms)
local function updateLocalNotifications(vehicle, state, dt)
    if g_dedicatedServerInfo ~= nil or not vehicle:getIsActiveForInput(true) or vehicle:getIsAIActive() then
        return
    end

    state._parkWarningCooldown = math.max(state._parkWarningCooldown - dt, 0)
    if state._parkWarningCooldown <= 0
            and RMS_Drivetrain.getIsParkBrakeHeld(vehicle)
            and getThrottle(vehicle) > PARK_THROTTLE_THRESHOLD then
        g_currentMission:showBlinkingWarning(g_i18n:getText("rms_drivetrain_warning_parkbrake"), 2000)
        state._parkWarningCooldown = 4000
    end

    state._windupWarningCooldown = math.max(state._windupWarningCooldown - dt, 0)
    local C = getConfig()
    local warningThreshold = state.diffLockEngaged and C.WINDUP_WARNING_THRESHOLD or C.WINDUP_4WD_WARNING_THRESHOLD
    if state.windupActive and state.windupStress > warningThreshold and state._windupWarningCooldown <= 0 then
        local warningKey = state.diffLockEngaged and "rms_drivetrain_warning_difflock_windup" or "rms_drivetrain_warning_4wd_windup"
        g_currentMission:showBlinkingWarning(g_i18n:getText(warningKey), 2500)
        state._windupWarningCooldown = 5000
    end
end

---Applies or releases the park brake by its kind and the driver
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @param float dt time of the step (ms)
local function updateParkBrakeState(vehicle, state, dt)
    if not RMS_Drivetrain.getIsParkBrakeManaged(vehicle) then
        return
    end

    -- keeps the park brake of the other drivetrain mod released
    if vehicle.vData ~= nil and vehicle.vData.want ~= nil then
        vehicle.vData.want[13] = false
    end

    local isAIActive = vehicle:getIsAIActive()
    local wasAIActive = state._parkWasAIActive
    state._parkWasAIActive = isAIActive
    if isAIActive then
        if state.parkBrake then
            RMS_Drivetrain.setParkBrake(vehicle, false)
        end
        return
    end

    local isControlled = vehicle:getIsControlled()
    local isSelfActing = getIsParkBrakeSelfActing(vehicle, state)
    if wasAIActive and not isControlled and not state.parkBrake
            and (isSelfActing or state.parkKind ~= RMS_Drivetrain.PARK_KIND.AUTOMATIC) then
        RMS_Drivetrain.setParkBrake(vehicle, true)
        return
    end

    if not isSelfActing then
        return
    end

    local isMotorStarted = vehicle:getIsMotorStarted()
    local hasDriveDemand = isControlled and isMotorStarted and getHasDriveDemand(vehicle)
    if state.parkBrake then
        if hasDriveDemand then
            RMS_Drivetrain.setParkBrake(vehicle, false)
        end
        return
    end

    local isStanding = vehicle:getLastSpeed() < PARK_STANDSTILL_KMH
    if isStanding and not hasDriveDemand then
        state._parkStandstillMs = state._parkStandstillMs + dt
    else
        state._parkStandstillMs = 0
    end

    if isStanding and (not isControlled
            or not isMotorStarted
            or state._parkStandstillMs >= getConfig().PARKBRAKE_AUTO_STANDSTILL_MS) then
        RMS_Drivetrain.setParkBrake(vehicle, true)
    end
end

---Lets a machine left free roll until its tyres stop it, and locks one nobody drives as it comes to rest
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @param float dt time of the step (ms)
local function updateFreeRolling(vehicle, state, dt)
    local isStill = getIsLeftFree(vehicle) and vehicle:getLastSpeed() < PARK_STILL_KMH
    state._parkSettleMs = isStill and state._parkSettleMs + dt or 0

    if RMS_Drivetrain.getIsRollingFree(vehicle) then
        vehicle:wakeUp()
    end
    if not vehicle:getIsControlled() then
        vehicle:brake(state._parkGamePedal)
    end
    if vehicle.spec_wheels.brakePedal == PARK_LOCK_PEDAL then
        lockWheels(vehicle)
    end
end

---Returns the mean axle speed of wheels
-- @param table vehicle vehicle
-- @param table wheelIndices wheels
-- @return float speed mean axle speed (rad/s)
local function getWheelsAxleSpeed(vehicle, wheelIndices)
    local speed = 0
    for _, wheelIndex in ipairs(wheelIndices) do
        speed = speed + math.abs(getWheelAxleSpeed(vehicle:getWheelFromWheelIndex(wheelIndex)))
    end
    return speed / #wheelIndices
end

---Returns the speed ratio of each lockable differential and of the axle link, with the cap and torque share the physics holds
-- @param table vehicle vehicle
-- @return table ratios list of {label, ratio, cap, share}, ratio nil while the outputs barely turn
function RMS_Drivetrain.getAxleRatios(vehicle)
    local state = vehicle.spec_RealisticMechanicalSystems.drivetrain
    local layout = state.layout
    local activeIndices = state._activeDifferentialIndices
    local entries = {}
    if layout == nil or activeIndices == nil then
        return entries
    end

    for sourceIdx0 = 0, layout.differentialCount - 1 do
        local original = layout.originals[sourceIdx0]
        if (original.isLockable or sourceIdx0 == layout.centerIdx0) and activeIndices[sourceIdx0] ~= nil then
            local speed1 = getWheelsAxleSpeed(vehicle, original.wheels1)
            local speed2 = getWheelsAxleSpeed(vehicle, original.wheels2)
            local fast, slow = math.max(speed1, speed2), math.min(speed1, speed2)
            table.insert(entries, {
                label = string.format("wheels %s and %s", table.concat(original.wheels1, "+"), table.concat(original.wheels2, "+")),
                ratio = fast >= AXLE_RATIO_MIN_SPEED and math.min(fast / math.max(slow, fast / AXLE_RATIO_MAX), AXLE_RATIO_MAX) or nil,
                cap = state._appliedSpeedRatios[sourceIdx0],
                share = state._appliedTorqueRatios[sourceIdx0]
            })
        end
    end
    return entries
end

---Runs the drive modes, the lock and the windup on the managed graph
-- @param table vehicle vehicle
-- @param table state drivetrain state
-- @param table spec RMS specialization of the vehicle
-- @param float dt time of the step (ms)
local function updateManagedGraph(vehicle, state, spec, dt)
    if not ensureLayout(vehicle, state) then return end

    if not getConfig().ENABLED then
        if state._graphManaged or state._appliedMode ~= nil then
            state.autoEngaged = false
            state.diffLockEngaged = false
            if restoreOriginalDifferentialGraph(vehicle, state) then
                state._appliedMode = nil
            end
        end

        local hadWindupState = state.windupActive or state.windupStress ~= 0 or state.windupWearFactor ~= 0
        state._windupDamageLatched = false
        state.windupActive = false
        if hadWindupState then
            state.windupStress = 0
            state.windupWearFactor = 0
            RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.DRIVETRAIN)
        end
        return
    end

    local isAddedToPhysics = vehicle.isAddedToPhysics
    local physicsRestored = isAddedToPhysics and not state._wasAddedToPhysics
    state._wasAddedToPhysics = isAddedToPhysics

    local prevAutoEngaged = state.autoEngaged
    local prevDiffLockEngaged = state.diffLockEngaged
    local prevWindupActive = state.windupActive
    local prevWindupQuantized = math.floor(state.windupStress * 255 + 0.5)

    updateAutoMode(vehicle, state, dt)
    updateDiffLockState(vehicle, state)
    updateWindupModel(vehicle, state, spec, dt)
    RMS_Drivetrain.applyState(vehicle, physicsRestored)
    applyDifferentialTargets(vehicle, state)

    local windupQuantized = math.floor(state.windupStress * 255 + 0.5)
    local physicalStateChanged = prevAutoEngaged ~= state.autoEngaged
        or prevDiffLockEngaged ~= state.diffLockEngaged
        or prevWindupActive ~= state.windupActive
        or prevWindupQuantized ~= windupQuantized
    if physicalStateChanged then
        RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.DRIVETRAIN)
    end
end

---Runs the drivetrain update: park brake, differential graph, notifications
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
function RMS_Drivetrain.updateDrivetrain(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local state = spec.drivetrain

    if vehicle.isServer then
        updateParkBrakeState(vehicle, state, dt)
        updateFreeRolling(vehicle, state, dt)
        updateManagedGraph(vehicle, state, spec, dt)
    end

    updateLocalNotifications(vehicle, state, dt)
end

---Returns the wear factor the accumulated windup contributes
-- @param table vehicle vehicle
-- @return float factor wear factor
function RMS_Drivetrain.getWindupWearFactor(vehicle)
    return RMS_Drivetrain.getState(vehicle).windupWearFactor
end

---Writes the drivetrain state, with how far a slow leak has let the front axle sink
-- @param table vehicle vehicle
-- @param integer streamId stream ID
function RMS_Drivetrain.writeStreamState(vehicle, streamId)
    local state = RMS_Drivetrain.getState(vehicle)
    streamWriteBool(streamId, state.hasControl)
    streamWriteBool(streamId, state.hasCenterDiff)
    streamWriteUIntN(streamId, state.driveMode, 2)
    streamWriteBool(streamId, state.autoEngaged)
    streamWriteBool(streamId, state.diffLockRequested)
    streamWriteBool(streamId, state.diffLockEngaged)
    streamWriteBool(streamId, state.parkBrake)
    streamWriteUIntN(streamId, state.parkKind, 2)
    streamWriteBool(streamId, state.windupActive)
    streamWriteUInt8(streamId, math.floor(state.windupStress * 255 + 0.5))
    streamWriteUInt8(streamId, math.floor(RMS_Breakdowns.getFrontAxleLeakShare(vehicle) * 255 + 0.5))
end

---Reads the drivetrain state, with how far a slow leak has let the front axle sink
-- @param table vehicle vehicle
-- @param integer streamId stream ID
-- @param boolean? isArrival true on joining, playing no sound
function RMS_Drivetrain.readStreamState(vehicle, streamId, isArrival)
    local hasControl = streamReadBool(streamId)
    local hasCenterDiff = streamReadBool(streamId)
    local driveMode = streamReadUIntN(streamId, 2)
    local autoEngaged = streamReadBool(streamId)
    local diffLockRequested = streamReadBool(streamId)
    local diffLockEngaged = streamReadBool(streamId)
    local parkBrake = streamReadBool(streamId)
    local parkKind = streamReadUIntN(streamId, 2)
    local windupActive = streamReadBool(streamId)
    local windupStress = streamReadUInt8(streamId) / 255
    local frontAxleLeakShare = streamReadUInt8(streamId) / 255

    local state = RMS_Drivetrain.getState(vehicle)
    local parkChanged = state.parkBrake ~= parkBrake
    state.hasControl = hasControl
    state.hasCenterDiff = hasCenterDiff
    state.driveMode = driveMode
    state.autoEngaged = autoEngaged
    state.diffLockRequested = diffLockRequested
    state.diffLockEngaged = diffLockEngaged
    state.parkBrake = parkBrake
    state.parkKind = parkKind
    state.windupActive = windupActive
    state.windupStress = windupStress

    if parkChanged and not isArrival then
        playParkBrakeSound(vehicle, state)
    end
    RMS_Breakdowns.setFrontAxleLeakShare(vehicle, frontAxleLeakShare)
end

---Writes the drive mode and the lock request to the savegame
-- @param table vehicle vehicle
-- @param table xmlFile savegame file
-- @param string key key of the drivetrain
function RMS_Drivetrain.saveToXMLFile(vehicle, xmlFile, key)
    local state = RMS_Drivetrain.getState(vehicle)
    xmlFile:setValue(key .. "#driveMode", state.driveMode)
    xmlFile:setValue(key .. "#diffLockRequested", state.diffLockRequested)
end

---Reads the drive mode and the lock request from the savegame
-- @param table vehicle vehicle
-- @param table xmlFile savegame file
-- @param string key key of the drivetrain
function RMS_Drivetrain.loadFromSavegame(vehicle, xmlFile, key)
    local state = RMS_Drivetrain.getState(vehicle)
    state.driveMode = math.clamp(xmlFile:getValue(key .. "#driveMode", state.driveMode), 0, 2)
    state.diffLockRequested = xmlFile:getValue(key .. "#diffLockRequested", state.diffLockRequested)
end

---Input action stepping to the next drive mode
-- @param table vehicle vehicle
-- @param string actionName input action
-- @param float inputValue input value
-- @param any callbackState callback state
-- @param boolean isAnalog true for an analog input
function RMS_Drivetrain.actionToggleDriveMode(vehicle, actionName, inputValue, callbackState, isAnalog)
    if not RMS_Drivetrain.getIsAvailable(vehicle)
            or not RMS_Drivetrain.getHasCenterDifferential(vehicle) then
        return
    end
    RMS_Drivetrain.cycleDriveMode(vehicle)
end

---Input action toggling the differential lock
-- @param table vehicle vehicle
-- @param string actionName input action
-- @param float inputValue input value
-- @param any callbackState callback state
-- @param boolean isAnalog true for an analog input
function RMS_Drivetrain.actionToggleDiffLock(vehicle, actionName, inputValue, callbackState, isAnalog)
    if not RMS_Drivetrain.getIsAvailable(vehicle) then return end
    RMS_Drivetrain.toggleDiffLock(vehicle)
end

---Input action toggling the park brake
-- @param table vehicle vehicle
-- @param string actionName input action
-- @param float inputValue input value
-- @param any callbackState callback state
-- @param boolean isAnalog true for an analog input
function RMS_Drivetrain.actionToggleParkBrake(vehicle, actionName, inputValue, callbackState, isAnalog)
    if not RMS_Drivetrain.getIsParkBrakeManaged(vehicle) then return end
    RMS_Drivetrain.toggleParkBrake(vehicle)
end

---Registers the drivetrain input actions
-- @param table vehicle vehicle
-- @param boolean isActiveForInputIgnoreSelection true when the vehicle takes input, selected or not
function RMS_Drivetrain.registerActionEvents(vehicle, isActiveForInputIgnoreSelection)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local state = spec.drivetrain
    vehicle:clearActionEventsTable(spec.drivetrainActionEvents)

    local isActiveForInputWithAI = vehicle:getIsActiveForInput(false, true)
    if not isActiveForInputIgnoreSelection and not isActiveForInputWithAI then return end
    if spec.isUntracked then return end

    if getConfig().ENABLED and state.hasControl then
        if state.hasCenterDiff or not state.layoutAnalyzed then
            local _, modeEventId = vehicle:addActionEvent(spec.drivetrainActionEvents, InputAction.RMS_TOGGLE_4WD, vehicle,
                RMS_Drivetrain.actionToggleDriveMode, false, true, false, true, nil)
            if modeEventId ~= nil then
                g_inputBinding:setActionEventText(modeEventId, g_i18n:getText("input_RMS_TOGGLE_4WD"))
                g_inputBinding:setActionEventTextPriority(modeEventId, GS_PRIO_HIGH)
                g_inputBinding:setActionEventTextVisibility(modeEventId, true)
            end
        end

        local _, lockEventId = vehicle:addActionEvent(spec.drivetrainActionEvents, InputAction.RMS_TOGGLE_DIFFLOCK, vehicle,
            RMS_Drivetrain.actionToggleDiffLock, false, true, false, true, nil)
        if lockEventId ~= nil then
            g_inputBinding:setActionEventText(lockEventId, g_i18n:getText("input_RMS_TOGGLE_DIFFLOCK"))
            g_inputBinding:setActionEventTextPriority(lockEventId, GS_PRIO_HIGH)
            g_inputBinding:setActionEventTextVisibility(lockEventId, true)
        end
    end

    if isActiveForInputIgnoreSelection and RMS_Drivetrain.getIsParkBrakeManaged(vehicle) then
        local _, parkEventId = vehicle:addActionEvent(spec.drivetrainActionEvents, InputAction.RMS_TOGGLE_PARKBRAKE, vehicle,
            RMS_Drivetrain.actionToggleParkBrake, false, true, false, true, nil)
        if parkEventId ~= nil then
            g_inputBinding:setActionEventText(parkEventId, g_i18n:getText("input_RMS_TOGGLE_PARKBRAKE"))
            g_inputBinding:setActionEventTextPriority(parkEventId, GS_PRIO_HIGH)
            g_inputBinding:setActionEventTextVisibility(parkEventId, true)
        end
    end
end

---Tells whether the park brake is engaged, a tow bar releasing that of the machine it tows
-- @param table vehicle vehicle
-- @return boolean isEngaged true when engaged
function RMS_Drivetrain.getIsParkBrakeEngaged(vehicle)
    return RMS_Drivetrain.getIsParkBrakeManaged(vehicle) and RMS_Drivetrain.getState(vehicle).parkBrake
        and RMS_TowBar.getTowingBar(vehicle) == nil
end

---Tells whether only the driver releases the engaged park brake
-- @param table vehicle vehicle
-- @return boolean isHeld true when only the driver does
function RMS_Drivetrain.getIsParkBrakeHeld(vehicle)
    return RMS_Drivetrain.getIsParkBrakeEngaged(vehicle)
        and not getIsParkBrakeSelfActing(vehicle, RMS_Drivetrain.getState(vehicle))
end
