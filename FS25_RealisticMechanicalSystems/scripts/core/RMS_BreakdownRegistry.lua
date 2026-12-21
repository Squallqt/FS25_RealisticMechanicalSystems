-- Copyright © 2026 Squallqt. All rights reserved.

---Breakdown definitions

RMS_Breakdowns.DASHBOARD = { ENGINE = "engine", WARNING = "warning", TRANSMISSION = "transmission", BRAKES = "brakes", BATTERY = "battery",
    COOLANT = "coolant", SERVICE = "service", OIL = "oil", PREHEAT = "preheat", TRACTION_BATTERY = "tractionBattery",
    LIMITED_POWER = "limitedPower", DPF = "dpf", GEARBOX = "gearbox", PTO = "pto", FRONT_DRIVE = "frontDrive", DIFF_LOCK = "diffLock" }

RMS_Breakdowns.FAULT_SYMBOLS = { gearbox = true, pto = true, frontDrive = true, diffLock = true }

RMS_Breakdowns.COLORS = { DEFAULT = Dashboard.COLORS.GREY, COOL = { 0.0097, 0.4287, 0.6445, 1 }, WARNING = { 1, 0.4287, 0.0006, 1 },
    CRITICAL = { 0.8069, 0.0097, 0.0097, 1 } }

local color = RMS_Breakdowns.COLORS
local db = RMS_Breakdowns.DASHBOARD

-- the colour of several lamps sharing a slot is the highest of them
RMS_Breakdowns.COLOR_RANK = { [color.DEFAULT] = 0, [color.COOL] = 1, [color.WARNING] = 2, [color.CRITICAL] = 3 }

local hasAddonGearbox = RMS_Utils.hasAddonGearbox

---Tells whether the machine runs on electricity alone, as found on load
-- @param table vehicle vehicle
-- @return boolean isElectric true for an electric vehicle
local function getIsElectricMachine(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.isElectricMachine
end

---Tells whether a powershift gearbox or range applies
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it applies
local function isPowershiftBreakdownApplicable(vehicle)
    return not hasAddonGearbox(vehicle) and not getIsElectricMachine(vehicle) and RMS_Utils.getIsPowershift(vehicle:getMotor())
end

---Tells whether powershift clutches apply, a truck's robotised gearbox the game shifts alike left out
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when they apply
local function isPowershiftClutchBreakdownApplicable(vehicle)
    return isPowershiftBreakdownApplicable(vehicle) and not vehicle.spec_RealisticMechanicalSystems.isTruck
end

local SKID_STEER_CATEGORIES = { SKIDSTEERVEHICLES = true }

---Tells whether a wheel runs inside a track
-- @param table wheel wheel
-- @return boolean isTrackWheel true inside a track
local function getIsTrackWheel(wheel)
    return wheel.physics.tireType == WheelsUtil.getTireType("crawler")
end

---Tells whether a tyre runs outside the tracks
-- @param table vehicle vehicle
-- @return boolean hasRoadWheel true with one
local function getHasRoadWheel(vehicle)
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        if not getIsTrackWheel(wheel) then
            return true
        end
    end
    return false
end

---Tells whether a tyre outside the tracks steers
-- @param table vehicle vehicle
-- @return boolean hasSteeredWheel true with one
local function getHasSteeredRoadWheel(vehicle)
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        if not getIsTrackWheel(wheel) and RMS_Drivetrain.getIsWheelSteerable(wheel) then
            return true
        end
    end
    return false
end

---Tells whether the machine turns by bending at its central joint
-- @param table vehicle vehicle
-- @return boolean isArticulated true when it bends
local function getIsArticulated(vehicle)
    return vehicle.spec_articulatedAxis ~= nil and vehicle.spec_articulatedAxis.componentJoint ~= nil
end

---Tells whether a steering wheel turns the machine
-- @param table vehicle vehicle
-- @return boolean hasSteeringWheel true with one
local function getHasSteeringWheel(vehicle)
    return vehicle.spec_motorbike == nil and not RMS_Drivetrain.getIsInCategories(vehicle, SKID_STEER_CATEGORIES)
end

---Tells whether a steered axle carries knuckles and tie rods
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it carries them
local function isSteeredAxleBreakdownApplicable(vehicle)
    return getHasSteeringWheel(vehicle) and getHasSteeredRoadWheel(vehicle)
end

---Tells whether a hydraulic steering unit turns the machine
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when one turns it
local function isSteeringUnitBreakdownApplicable(vehicle)
    return getHasSteeringWheel(vehicle) and (getHasSteeredRoadWheel(vehicle) or getIsArticulated(vehicle))
end

---Returns the steering gear of a road vehicle, its cylinder included
-- @param table vehicle vehicle
-- @return string? variant box or rack, nil for a steering cylinder
local function getSteeringGearVariant(vehicle)
    if vehicle.spec_RealisticMechanicalSystems.isTruck then
        return "box"
    elseif RMS_Drivetrain.getIsRoadVehicleCategory(vehicle) then
        return "rack"
    end
    return nil
end

---Tells whether service brakes act on tyres or behind steered tracks
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when they apply
local function isServiceBrakeBreakdownApplicable(vehicle)
    return getHasRoadWheel(vehicle) or getIsArticulated(vehicle)
end

---Tells whether the machine runs on tracks
-- @param table vehicle vehicle
-- @return boolean fitsMachine true on tracks
local function isCrawlerBreakdownApplicable(vehicle)
    return vehicle.spec_crawlers ~= nil and #vehicle.spec_crawlers.crawlers > 0
end

---Returns the arm a loader axis moves on a machine that is no loader
-- @param table vehicle vehicle
-- @return string? variant mast, boom, arm or blade, nil for a loader
local function getLoaderVariant(vehicle)
    if RMS_Drivetrain.getIsInCategories(vehicle, { FORKLIFTS = true }) then
        return "mast"
    elseif RMS_Drivetrain.getIsInCategories(vehicle, { FORESTRYHARVESTERS = true, FORESTRYFORWARDERS = true }) then
        return "boom"
    elseif RMS_Drivetrain.getIsInCategories(vehicle, { FORAGEMIXERS = true }) then
        return "arm"
    elseif vehicle.spec_leveler ~= nil then
        return "blade"
    end
    return nil
end

---Tells whether the machine moves a front loader arm
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it moves one
local function isFrontLoaderPivotBreakdownApplicable(vehicle)
    local spec = vehicle.spec_cylindered
    for _, tool in ipairs(spec ~= nil and spec.movingTools or {}) do
        if tool.axis == "AXIS_FRONTLOADER_ARM" then
            return true
        end
    end
    return false
end

---Tells whether a differential splits the drive between two wheels
-- @param table vehicle vehicle
-- @return boolean fitsMachine true with one
local function isWheelDifferentialBreakdownApplicable(vehicle)
    local motorized = vehicle.spec_motorized
    if vehicle.spec_motorbike ~= nil then
        return false
    end
    for _, differential in ipairs(motorized.differentials) do
        if differential.diffIndex1IsWheel and differential.diffIndex2IsWheel then
            return true
        end
    end
    return false
end

---Tells whether the machine carries a trailer hitch
-- @param table vehicle vehicle
-- @return boolean fitsMachine true with one
local function isTrailerBrakeValveApplicable(vehicle)
    local spec = vehicle.spec_attacherJoints
    if spec == nil then
        return false
    end
    for _, joint in pairs(spec.attacherJoints) do
        local jointType = joint.jointType
        if jointType == AttacherJoints.JOINTTYPE_TRAILER
            or jointType == AttacherJoints.JOINTTYPE_TRAILERLOW
            or jointType == AttacherJoints.JOINTTYPE_SEMITRAILER then
            return true
        end
    end
    return false
end

---Tells whether the cab rides on a suspension
-- @param table vehicle vehicle
-- @return boolean fitsMachine true on a suspension
local function isCabSuspensionApplicable(vehicle)
    local spec = vehicle.spec_suspensions
    for _, suspension in ipairs(spec ~= nil and spec.suspensionNodes or {}) do
        if suspension.isRotational and not suspension.useCharacterTorso then
            return true
        end
    end
    return false
end

---Tells whether a gearbox with its own oil carries a filter
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it carries one
local function isTransmissionFilterApplicable(vehicle)
    if getIsElectricMachine(vehicle) or RMS_Fluids.getSumpCircuit(vehicle, "hydraulicOil") == "gearboxOil" then
        return false
    end
    return RMS_Utils.getIsPowershift(vehicle:getMotor()) or RMS_Utils.hasSteplessGearbox(vehicle)
end

local systems = RealisticMechanicalSystems.SYSTEMS

-- parts price of each stage in % of REPAIR_REFERENCE_VALUE, a stage with ways one per way
local stagePartPrices = {
    ECU_BREAKDOWN = { 0.6191, 0.6191, 0.6191, 0.6191 },
    POWER_CABLE_CONNECTION_FAILURE = { 0.0, 0.0, 0.06206, 0.1225 },
    STARTER_RELAY_FAILURE = { 0.0238 },
    PREHEAT_RELAY_FAILURE = { 0.01727 },
    LOW_BEAM_FAILURE = { 0.00818 },
    HIGH_BEAM_FAILURE = { 0.00818 },
    FRONT_WORK_LIGHTS_FAILURE = { 0.00818 },
    REAR_WORK_LIGHTS_FAILURE = { 0.00818 },
    BEACON_LIGHTS_FAILURE = { 0.002836 },
    TURN_LIGHTS_FAILURE = { 0.003938 },
    BATTERY_PLATE_SULFATE = { 0.1175, 0.1175, 0.1175, 0.1175 },
    GLOW_PLUG_FAILURE = { 0.04384, 0.04384, 0.04384, 0.04384 },
    ALTERNATOR = { 0.3748, 0.3748, 0.3748, 0.3748 },
    STARTER_FAILURE = { 0.2537, 0.2537, 0.2537, 0.2537 },
    INVERTER_MALFUNCTION = { 13.82, 13.82, 13.82, 13.82 },
    DCDC_CONVERTER_FAILURE = { 2.686, 2.686, 2.686, 2.686 },
    ONBOARD_CHARGER_FAILURE = { 6.188, 6.188, 6.188, 6.188 },
    HV_INSULATION_LOSS = { 2.138, 2.138, 2.138, 2.138 },
    TURBOCHARGER_SHAFT_PLAY = { 0.5706, 0.5706, 0.5706, 0.5706 },
    OIL_PUMP_WEAR = { 0.1823, 0.1823, 0.3587, 0.3587 },
    PISTONS = { 0.5621, 0.93, 0.93, 1.106 },
    PISTON_RINGS = { 0.2382, 0.6061, 0.93, 0.93 },
    CYLINDER_LINERS = { 0.5621, 0.93, 0.93, 0.93 },
    INLET_VALVES = { 0.1386, 0.1386, 0.1386, 1.371 },
    EXHAUST_VALVES = { 0.1361, 0.1361, 0.1361, 1.371 },
    VALVE_GUIDES_SEALS = { 0.128, 0.128, 0.128, 0.8534 },
    CYLINDER_HEAD = { 1.705, 1.705, 1.705, 1.705 },
    CYLINDER_HEAD_GASKET = { 0.4442, 0.4442, 0.4442, 1.17 },
    MAIN_BEARINGS = { 0.07768, 0.07768, 0.07768, 0.6997 },
    CONROD_BEARINGS = { 0.09872, 0.09872, 0.09872, 0.6695 },
    OIL_PAN_GASKET_LEAK = { 0.07198, 0.07198, 0.07198, 0.07198 },
    CRANKSHAFT_SEAL_LEAK = { 0.04476, 0.04476, 0.04476, 0.04476 },
    ELECTRIC_MOTOR_BEARING_WEAR = { 20.23, 20.23, 20.23, 20.23 },
    ELECTRIC_MOTOR_WINDING_FAULT = { 20.23, 20.23, 20.23, 20.23 },
    MOTOR_POSITION_SENSOR_FAULT = { 0.4285, 0.4285, 0.4285, 0.4285 },
    MANUAL_GEARBOX_CLUTCH_WEAR = { 0.1129, 0.1129, 0.1571, 0.1571 },
    MANUAL_GEARBOX_SYNCHRO_WEAR = { 0.191, 0.191, 0.191, 0.191 },
    GEARBOX_BEARING_FAILURE = { 0.1101, 0.1101, 0.1101, 0.4272 },
    POWERSHIFT_CLUTCH_FAILURE = { 0.3538, 0.3538, 0.6181, 0.8147 },
    POWERSHIFT_REVERSER_FAILURE = { 0.3538, 0.3538, 0.4588, 0.4841 },
    TRANSMISSION_CONTROL_FAILURE = { 0.1427, 0.1427, 0.54, 0.54 },
    TRANSMISSION_SENSOR_FAILURE = { 0.02213, 0.02213 },
    CVT_SENSOR_FAILURE = { 0.02213, 0.02213 },
    TRANSMISSION_PUMP_MALFUNCTION = { 1.073, 1.073, 1.073, 1.585 },
    HYDROSTATIC_UNIT_MALFUNCTION = { 5.929, 5.929, 5.929, 5.929 },
    CVT_HYDRAULIC_RATIO_VALVE_WEAR = { 0.1427, 0.1427, 1.129, 2.458 },
    TRANSMISSION_OIL_LEAK = { 0.02483, 0.02483, 0.02483, 1.098 },
    TRANSMISSION_OIL_COOLER_MALFUNCTION = { 0.4872, 0.4872, 0.6305, 0.6305 },
    TRANSMISSION_FILTER_CLOGGING = { 0.02529, 0.02529, 0.02529, 0.02529 },
    REAR_BEVEL_GEAR_FAILURE = { 1.11, 1.11, 1.11, 1.22 },
    FINAL_DRIVE_FAILURE = { 0.5334, 0.5334, 1.063, 2.367 },
    DIFFERENTIAL_FAILURE = { 0.2859, 0.2859, 0.396, 1.819 },
    FRONT_AXLE_SHAFT_WEAR = { 0.2213, 0.2213, 0.2213, 0.2213 },
    AXLE_BEARING_WEAR = { 0.1101, 0.1101, 0.1101, 1.22 },
    DIFF_LOCK_CONTROL_FAILURE = { 0.2459 },
    FOUR_WD_CONTROL_FAILURE = { 0.1427 },
    REDUCER_GEAR_WEAR = { 4.079, 4.079, 4.079, 4.079 },
    CVT_ADDON_DAMAGE = { 0.1427, 1.265, 2.451, 14.95 },
    HYDRAULIC_PUMP_WEAR = { 1.073, 1.073, 1.073, 1.122 },
    HYDRAULIC_SPOOL_VALVE_MALFUNCTION = { 0.01559, 0.01559, 0.5716, 0.5953 },
    LIFT_VALVE_FAILURE = { 0.7745 },
    LIFT_POSITION_SENSOR_FAILURE = { 0.07243 },
    LOADER_CONTROL_FAILURE = { 0.1001, 0.1001, 0.6351, 0.6351 },
    HYDRAULIC_CYLINDER_SEAL_WEAR = { 0.08889, 0.08889, 0.08889, 0.5593 },
    HYDRAULIC_QUICK_COUPLER_FAILURE = { 0.01869, 0.01869, 0.01869, 0.01869 },
    HYDRAULIC_HOSE_EXTERNAL_LEAK = { 0.04035, 0.04035, 0.04035, 0.04035 },
    HYDRAULIC_FILTER_CLOGGING = { 0.02375, 0.02375, 0.02375, 0.02375 },
    HYDRAULIC_OIL_COOLER_MALFUNCTION = { 0.4872, 0.4872, 0.4872, 0.6543 },
    PTO_CLUTCH_WEAR = { 0.1657, 0.1657, 0.4345, 1.53 },
    PTO_OUTPUT_BEARING_WEAR = { 0.06241, 0.06241, 0.2368, 0.4839 },
    PTO_OUTPUT_SEAL_LEAK = { 0.08538, 0.08538, 0.08538, 1.158 },
    PTO_ENGAGEMENT_SOLENOID_FAILURE = { 0.1427, 0.1427, 0.1427, 0.1427 },
    PTO_ENGAGEMENT_SWITCH_FAILURE = { 0.004688, 0.004688, 0.004688, 0.004688 },
    PTO_OUTPUT_SHAFT_FAILURE = { 0.4283 },
    PTO_SPEED_SENSOR_FAILURE = { 0.02213 },
    PTO_BRAKE_FAILURE = { 0.03205 },
    FRONT_PTO_CLUTCH_FAILURE = { 0.2787, 0.2787, 0.8322, 0.8322 },
    BRAKE_DISC_WEAR = { 0.02298, 0.02298, 0.0854, 0.1687 },
    BRAKE_CONTROL_FAILURE = { { 0.08516, 0.001883 }, { 0.08516, 0.001883 }, { 0.08516, 1.124 }, { 0.08516, 1.124 } },
    TRAILER_BRAKE_VALVE_FAILURE = { 0.2023, 0.2023, 0.2023, 0.2023 },
    PARK_BRAKE_MALFUNCTION = { 0.05056, 0.05056, 0.05056, 0.05056 },
    PARK_BRAKE_CONTROL_FAILURE = { 0.1427 },
    FRONT_SUSPENSION_SENSOR_FAILURE = { 0.07243 },
    FRONT_SUSPENSION_CYLINDER_LEAK = { 0.08889, 0.08889 },
    GUIDANCE_ANGLE_SENSOR_FAILURE = { 0.07243 },
    ARMREST_LEVER_FAILURE = { 0.004688 },
    ISOBUS_CONTROLLER_FAILURE = { 0.1427 },
    HEADER_ENGAGE_FAILURE = { 0.1427 },
    UNLOADING_AUGER_SOLENOID_FAILURE = { 0.1427 },
    WHEEL_HUB_BEARING_WEAR = { 0.06082, 0.06082, 0.06082, 0.3099 },
    STEERING_LINKAGE_PLAY = { 0.126, 0.126, 0.2436, 0.2436 },
    STEERING_KNUCKLE_PIVOT_WEAR = { 0.02471, 0.02471, 0.1459, 0.8786 },
    STEERING_ORBITROL_MALFUNCTION = { 0.5496, 0.5496, 0.5496, 0.5496 },
    STEERING_CYLINDER_LEAK = { { 0.2965, 0.01118 }, { 0.2965, 0.01118 }, { 0.2965, 0.01118 }, { 0.2965, 0.2965 } },
    LOADER_PIVOT_PIN_WEAR = { 0.04924, 0.04924, 0.04924, 0.04924 },
    CAB_SUSPENSION_DAMPER_LEAK = { 0.09783, 0.09783, 0.09783, 0.09783 },
    TRACK_ROLLER_BEARING_WEAR = { 0.2884, 0.2884, 0.2884, 0.5769 },
    TRACK_TENSIONER_WEAR = { 0.08889, 0.08889, 0.4239, 0.4239 },
    THERMOSTAT_STICKING = { 0.0367, 0.0367, 0.0367, 0.0367 },
    COOLANT_HOSE_FAILURE = { 0.03974, 0.03974, 0.05674, 0.05674 },
    EXPANSION_TANK_FAILURE = { 0.1243, 0.1243, 0.1243, 0.1243 },
    ACCESSORY_BELT_FAILURE = { 0.07894, 0.07894, 0.07894, 0.07894 },
    FAN_BLADE_FAILURE = { 0.2838, 0.2838, 0.2838, 0.7579 },
    ELECTRIC_COOLING_FAN_FAILURE = { 0.2382, 0.2382, 0.2382, 0.2382 },
    FAN_CLUTCH_WEAR = { 0.3866, 0.3866, 0.3866, 0.3866 },
    COOLANT_PUMP_FAILURE = { 0.2228, 0.2228, 0.2228, 0.2228 },
    THERMAL_WATER_PUMP = { 0.2228, 0.2228, 0.2228, 0.2228 },
    RADIATOR_CORE = { 0.4892, 0.4892, 0.4892, 0.4892 },
    FUEL_PUMP_WEAR = { 0.02944, 0.02944, 0.02944, 0.02944 },
    FUEL_INJECTOR_WEAR = { 0.1834, 0.1834, 0.2602, 0.2602 },
    HIGH_PRESSURE_PUMP_MALFUNCTION = { 1.057, 1.057, 1.072, 1.802 },
    FUEL_FILTER_PLUGGED = { 0.01432, 0.01432, 0.01432, 0.01432 },
    FUEL_LINE_AIR_INTAKE = { 0.02487, 0.02487, 0.02487, 0.02487 },
    MECHANICAL_INJECTION_PUMP_MALFUNCTION = { 1.219, 1.219, 1.219, 1.219 },
    FUEL_METERING_VALVE_FAILURE = { 0.1858, 0.1858, 0.1858, 0.1858 },
    RAIL_PRESSURE_SENSOR_FAILURE = { 0.1665, 0.1665, 0.1665 },
    RAIL_PRESSURE_LIMITER_FAILURE = { 0.1474, 0.1474, 0.1474, 0.1474 },
    GAS_PRESSURE_REGULATOR_FAILURE = { 1.468, 1.468, 1.468, 1.468 },
    GAS_SHUTOFF_SOLENOID_FAILURE = { 0.1427, 0.1427, 0.1427, 0.1427 },
    GAS_FILTER_CLOGGING = { 0.1086, 0.1086, 0.1086, 0.1086 },
    GAS_LINE_LEAK = { 0.04035, 0.04035, 0.04035, 0.04035 },
    GAS_INJECTOR_MALFUNCTION = { 1.303, 1.303, 1.303, 1.303 },
    SPARK_PLUG_WEAR = { 0.1167, 0.1167, 0.1167, 0.1167 },
    ADBLUE_PUMP_FAILURE = { 0.2912 },
    ADBLUE_DOSER_FAILURE = { 0.2182 },
    ADBLUE_FILTER_CLOGGING = { 0.02477, 0.02477, 0.02477, 0.02477 },
    NOX_SENSOR_FAILURE = { 0.1907 },
    PARTICULATE_FILTER_FAILURE = { 1.957, 1.957, 1.957, 1.957 },
    PARTICULATE_FILTER_SOOT_OVERLOAD = { 0.0, 0.1548 },
    PARTICULATE_FILTER_ASH = { 0.2748 },
    TRACTION_BATTERY_CELL_FAULT = { 45.88, 45.88, 45.88, 45.88 },
    HV_CONTACTOR_FAILURE = { 0.3363, 0.3363, 0.3363, 0.3363 },
    HARVEST_DRIVE_BELT_WEAR = { 0.0185, 0.0185, 0.02774, 0.03699 },
    HARVEST_DRIVE_BEARING_WEAR = { 0.04624, 0.04624, 0.06936, 0.09248 },
    HEADER_DRIVE_BELT_WEAR = { 0.04625, 0.04625, 0.06938, 0.0925 },
    HEADER_SLIP_CLUTCH_WEAR = { 0.111, 0.111, 0.1665, 0.222 },
    HEADER_DRIVE_SHAFT_WEAR = { 0.02775, 0.02775, 0.04163, 0.0555 },
    FEEDER_CHAIN_WEAR = { 0.185, 0.185, 0.2774, 0.3699 },
    FEED_ACCELERATOR_WEAR = { 0.1387, 0.1387, 0.2081, 0.2774 },
    THRESHING_BAR_WEAR = { 0.7399, 0.7399, 1.11, 1.48 },
    CONCAVE_WEAR = { 0.4162, 0.4162, 0.6243, 0.8323 },
    SEPARATION_WEAR = { 0.2774, 0.2774, 0.4162, 0.5549 },
    CLEANING_SIEVE_WEAR = { 0.185, 0.185, 0.2774, 0.3699 },
    GRAIN_ELEVATOR_WEAR = { 0.1387, 0.1387, 0.2081, 0.2774 },
    STRAW_CHOPPER_WEAR = { 0.3052, 0.3052, 0.4578, 0.6104 },
    FEED_ROLL_WEAR = { 0.05549, 0.05549, 0.08323, 0.111 },
    METAL_DETECTOR_FAILURE = { 0.09248, 0.09248, 0.09248 },
    CUTTERHEAD_WEAR = { 0.4624, 0.4624, 0.6936, 0.9248 },
    FORAGE_KNIFE_WEAR = { 0.3329, 0.3329, 0.4994, 0.6659 },
    SHEAR_BAR_WEAR = { 0.1572, 0.1572, 0.2358, 0.3144 },
    CROP_PROCESSOR_WEAR = { 0.8323, 0.8323, 1.249, 1.665 },
    CROP_ACCELERATOR_WEAR = { 0.09248, 0.09248, 0.1387, 0.185 },
    DISCHARGE_SPOUT_WEAR = { 0.1387, 0.1387, 0.2081, 0.2774 },
    BEET_TOPPER_WEAR = { 0.3052, 0.3052, 0.4578, 0.6104 },
    LIFTING_SHARE_WEAR = { 0.2774, 0.2774, 0.4162, 0.5549 },
    BEET_CLEANING_WEAR = { 0.4162, 0.4162, 0.6243, 0.8323 },
    ROOT_ELEVATOR_WEAR = { 0.185, 0.185, 0.2774, 0.3699 },
    HOPPER_FLOOR_WEAR = { 0.1387, 0.1387, 0.2081, 0.2774 },
    SIEVE_WEB_WEAR = { 0.185, 0.185, 0.2774, 0.3699 },
    HAULM_SEPARATOR_WEAR = { 0.4162, 0.4162, 0.6243, 0.8323 },
    PICKING_UNIT_WEAR = { 0.3329, 0.3329, 0.4994, 0.6659 },
    SPINDLE_MOISTENER_WEAR = { 0.0185, 0.0185, 0.02774, 0.03699 },
    COTTON_FAN_WEAR = { 0.185, 0.185, 0.2774, 0.3699 },
    MODULE_BUILDER_WEAR = { 0.0185, 0.0185, 0.02774, 0.03699 },
    BASE_CUTTER_WEAR = { 0.3329, 0.3329, 0.4994, 0.6659 },
    CANE_FEED_ROLL_WEAR = { 0.05549, 0.05549, 0.08323, 0.111 },
    CANE_CHOPPER_WEAR = { 0.3329, 0.3329, 0.4994, 0.6659 },
    CANE_EXTRACTOR_WEAR = { 0.09248, 0.09248, 0.1387, 0.185 },
    CANE_ELEVATOR_WEAR = { 0.1387, 0.1387, 0.2081, 0.2774 },
    SHAKER_WEAR = { 0.7399, 0.7399, 1.11, 1.48 },
    CATCHING_SCALE_WEAR = { 0.1387, 0.1387, 0.2081, 0.2774 },
    BUCKET_CONVEYOR_WEAR = { 0.1387, 0.1387, 0.2081, 0.2774 },
    CLEANING_FAN_WEAR = { 0.185, 0.185, 0.2774, 0.3699 },
    DESTEMMER_WEAR = { 0.185, 0.185, 0.2774, 0.3699 },
    VEGETABLE_PICKER_WEAR = { 0.7399, 0.7399, 1.11, 1.48 },
    VEGETABLE_CLEANING_WEAR = { 0.185, 0.185, 0.2774, 0.3699 },
    VEGETABLE_ELEVATOR_WEAR = { 0.1387, 0.1387, 0.2081, 0.2774 },
}

---Tells whether the machine carries hydraulics
-- @param table vehicle vehicle
-- @return boolean fitsMachine true with hydraulics
local function isHydraulicBreakdownApplicable(vehicle)
    return RMS_Utils.hasHydraulicCapability(vehicle)
end

---Tells whether the machine carries a hydraulic lift
-- @param table vehicle vehicle
-- @return boolean fitsMachine true with one
local function isHydraulicLiftBreakdownApplicable(vehicle)
    return isHydraulicBreakdownApplicable(vehicle) and RMS_Utils.hasHydraulicLiftCapability(vehicle)
end

---Tells whether a hitch lift applies, a car's tow hitch the game lowers alike left out
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it applies
local function isHitchLiftBreakdownApplicable(vehicle)
    return isHydraulicLiftBreakdownApplicable(vehicle) and not RMS_Drivetrain.getIsRoadVehicleCategory(vehicle)
end

---Returns header for a lift that only ever raises a harvesting header
-- @param table vehicle vehicle
-- @return string? variant header, nil for any other lift
local function getLiftVariant(vehicle)
    local carriesHeader = false
    for _, jointDesc in pairs(vehicle.spec_attacherJoints ~= nil and vehicle.spec_attacherJoints.attacherJoints or {}) do
        if RMS_Utils.getIsHydraulicLiftJoint(jointDesc) then
            if jointDesc.jointType ~= AttacherJoints.JOINTTYPE_CUTTER
                and jointDesc.jointType ~= AttacherJoints.JOINTTYPE_CUTTERHARVESTER then
                return nil
            end
            carriesHeader = true
        end
    end
    return carriesHeader and "header" or nil
end

---Tells whether the machine carries hydraulic hoses
-- @param table vehicle vehicle
-- @return boolean fitsMachine true with hoses
local function isHydraulicHoseBreakdownApplicable(vehicle)
    return isHydraulicBreakdownApplicable(vehicle) and RMS_Utils.hasHydraulicHoseCapability(vehicle)
end

---Tells whether the machine carries a controllable hydraulic function
-- @param table vehicle vehicle
-- @return boolean fitsMachine true with one
local function isHydraulicActuatorBreakdownApplicable(vehicle)
    return isHydraulicBreakdownApplicable(vehicle) and RMS_Utils.hasHydraulicControllableTargetCapability(vehicle)
end

---Tells whether the PTO system wears
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it wears
local function isPtoBreakdownApplicable(vehicle)
    return RMS_Utils.getHasWearablePto(vehicle)
end

---Tells whether a tractor applies its park brake itself
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it does
local function getHasAutomaticParkBrake(vehicle)
    return RMS_Drivetrain.getIsInCategories(vehicle, RMS_Fluids.TRACTOR_CATEGORIES) and RMS_Drivetrain.getHasAutomaticParkBrake(vehicle)
end

---Tells whether a tractor of a full bus rides on a front axle suspension that steers
-- @param table vehicle vehicle
-- @return boolean fitsMachine true on one
local function isFrontSuspensionApplicable(vehicle)
    return RMS_DiagnosticTool.getHasFullBus(vehicle) and RMS_Drivetrain.getIsInCategories(vehicle, RMS_Fluids.TRACTOR_CATEGORIES)
        and not getIsArticulated(vehicle) and getHasSteeredRoadWheel(vehicle)
end

---Tells whether a machine of a full bus steers on the guidance of the game
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it does
local function isGuidanceApplicable(vehicle)
    return vehicle.spec_aiAutomaticSteering ~= nil and RMS_DiagnosticTool.getHasFullBus(vehicle)
end

---Tells whether a tractor of a full bus commands its hydraulic functions from the levers of its armrest
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it does
local function isArmrestLeverApplicable(vehicle)
    return RMS_DiagnosticTool.getHasFullBus(vehicle) and RMS_Drivetrain.getIsInCategories(vehicle, RMS_Fluids.TRACTOR_CATEGORIES)
        and isHydraulicActuatorBreakdownApplicable(vehicle)
end

---Tells whether the machine offers an ISOBUS socket to its implements
-- @param table vehicle vehicle
-- @return boolean fitsMachine true with one
local function isIsobusApplicable(vehicle)
    return RMS_DiagnosticTool.getHasIsobusSocket(vehicle)
end

---Tells whether a harvester with controllers engages a header
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it does
local function isHeaderEngageApplicable(vehicle)
    if RMS_Drivetrain.getHarvestKind(vehicle) == nil or not RMS_DiagnosticTool.getHasControllers(vehicle) then
        return false
    end
    for _, jointDesc in pairs(vehicle.spec_attacherJoints ~= nil and vehicle.spec_attacherJoints.attacherJoints or {}) do
        if jointDesc.jointType == AttacherJoints.JOINTTYPE_CUTTER or jointDesc.jointType == AttacherJoints.JOINTTYPE_CUTTERHARVESTER then
            return true
        end
    end
    return false
end

---Tells whether a combine with controllers swings out an unloading auger
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it does
local function isUnloadingAugerApplicable(vehicle)
    return vehicle.spec_pipe ~= nil and RMS_Drivetrain.getHarvestKind(vehicle) == "grain"
        and RMS_DiagnosticTool.getHasControllers(vehicle)
end

---Tells whether an electric machine drives through a reducer
-- @param table vehicle vehicle
-- @return boolean fitsMachine true through a reducer
local function isReducerBreakdownApplicable(vehicle)
    return getIsElectricMachine(vehicle) and vehicle:getMotor().minForwardGearRatio ~= nil
end

---Tells whether the machine carries a variator RMS manages
-- @param table vehicle vehicle
-- @return boolean fitsMachine true with one
local function isVariatorBreakdownApplicable(vehicle)
    return not hasAddonGearbox(vehicle) and RMS_Utils.hasSteplessGearbox(vehicle)
end

---Returns true
-- @return boolean isTrue true
local function always() return true end
---Returns false
-- @return boolean isTrue false
local function never() return false end
---Tells whether the machine has a combustion engine
-- @param table vehicle vehicle
-- @return boolean hasEngine true with one
local function getHasEngine(vehicle) return not getIsElectricMachine(vehicle) end
---Tells whether the engine drives an accessory belt
-- @param table vehicle vehicle
-- @return boolean hasBelt true with one
local function getHasEngineBelt(vehicle) return getHasEngine(vehicle) and vehicle.spec_motorbike == nil end
---Tells whether the machine has a park brake
-- @param table vehicle vehicle
-- @return boolean hasParkBrake true with one
local function getHasParkBrake(vehicle) return vehicle.spec_motorbike == nil end
---Tells whether the engine has an ECU
-- @param table vehicle vehicle
-- @return boolean hasEcu true with one
local function getHasEcu(vehicle) return RMS_Utils.getUsesEngineECUProfile(vehicle) end
---Tells whether the engine is a diesel
-- @param table vehicle vehicle
-- @return boolean isDiesel true for a diesel
local function getIsDiesel(vehicle) return RMS_Preheat.isDieselVehicle(vehicle) end
---Tells whether RMS runs the drivetrain
-- @param table vehicle vehicle
-- @return boolean hasDrivetrain true when RMS runs it
local function getHasDrivetrain(vehicle) return RMS_Drivetrain.getIsAvailable(vehicle) end
---Tells whether the engine protection applies
-- @param table vehicle vehicle
-- @return boolean hasProtection true when it applies
local function getHasThermalProtection(vehicle) return RMS_Thermal.getUsesEngineProtection(vehicle) end

---Tells whether the engine draws through an air filter
-- @param table vehicle vehicle
-- @return boolean hasAirFilter true with one
local function getHasAirFilter(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    return spec.blowOutApplies and not spec.isElectricMachine
end

---Tells whether the engine is turbocharged
-- @param table vehicle vehicle
-- @return boolean isTurbocharged true when turbocharged
local function getHasTurbocharger(vehicle)
    return getHasEngineBelt(vehicle) and vehicle:getMotor().peakMotorPower >= RMS_Config.MACHINE.TURBO_MIN_POWER_KW
end

---Tells whether the fan runs on a clutch
-- @param table vehicle vehicle
-- @return boolean hasClutch true on a clutch
local function getHasFanClutch(vehicle)
    local drive = RMS_Utils.getFanDrive(vehicle)
    return vehicle.spec_motorbike == nil and (drive == "VISCOUS" or drive == "ELECTRONIC")
end

---Tells whether the fan clutch drives the fan, the cooling at its fullest
-- @param table vehicle vehicle
-- @return boolean isDriving true while it drives it
local function getIsFanDriven(vehicle)
    return vehicle:getIsMotorStarted() and vehicle.spec_RealisticMechanicalSystems.thermostatOpening >= RMS_Config.THERMAL.FULL_COOLING_OPENING
end

---Tells whether the engine controller drives the fan
-- @param table vehicle vehicle
-- @return boolean isPiloted true when it drives it
local function getHasPilotedFan(vehicle)
    return RMS_Utils.getFanDrive(vehicle) == "ELECTRONIC"
end

---Tells whether the lights run through a power distribution unit
-- @param table vehicle vehicle
-- @return boolean hasUnit true through one
local function getHasPowerDistribution(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.year >= 2000 and vehicle.spec_lights ~= nil
end

---Tells whether the exhaust carries a particulate filter
-- @param table vehicle vehicle
-- @return boolean hasFilter true with one
local function getHasParticulateFilter(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.hasParticulateFilter == true
end

---Tells whether the workshop may regenerate the particulate filter: neither full of ash nor known to have failed
-- @param table vehicle vehicle
-- @return boolean isHeld true when it may
local function getIsParticulateFilterHeld(vehicle)
    local breakdowns = vehicle.spec_RealisticMechanicalSystems.machineFaults
    local failure = breakdowns.PARTICULATE_FILTER_FAILURE
    return breakdowns.PARTICULATE_FILTER_ASH == nil and (failure == nil or not failure.isVisible)
end

---Returns the test of a light circuit lit by bulbs
-- @param string circuit effect of the circuit failure
-- @return function test tells whether a vehicle carries the circuit with bulbs
local function getCarriesBulbs(circuit)
    return function(vehicle)
        return vehicle.spec_RealisticMechanicalSystems.year < RMS_Config.ELECTRICAL.LED_YEARS[circuit]
            and RMS_Breakdowns.getCarriesLightCircuit(vehicle, circuit)
    end
end

---Returns the test of a light circuit switched on
-- @param string circuit effect of the circuit failure
-- @return function test tells whether the circuit of a vehicle is switched on
local function getIsCircuitLit(circuit)
    return function(vehicle) return RMS_Breakdowns.getIsLightCircuitLit(vehicle, circuit) end
end

---Tells whether the last preheat began within the fault flash time
-- @param table vehicle vehicle
-- @return boolean isFlashing true within the flash time
local function getIsPreheatFaultFlashing(vehicle)
    local startTime = vehicle.spec_RealisticMechanicalSystems.preheatStartTime
    return startTime ~= 0 and g_currentMission.time - startTime < RMS_Config.PREHEAT.FAULT_FLASH_DURATION_MS
end

---Tells whether the fault flash time of the last preheat is over
-- @param table vehicle vehicle
-- @return boolean isOver true once it is over
local function getIsPreheatFaultFlashOver(vehicle) return not getIsPreheatFaultFlashing(vehicle) end

---Tells whether the engine runs at full load
-- @param table vehicle vehicle
-- @return boolean isAtFullLoad true above 95 % load
local function getIsAtFullLoad(vehicle)
    return vehicle:getIsMotorStarted() and RMS_Utils.getEngineLoadShare(vehicle) > 0.95
end

---Tells whether the engine runs below half load
-- @param table vehicle vehicle
-- @return boolean isBelowHalf true at half load or less
local function getIsBelowHalfLoad(vehicle)
    return vehicle:getIsMotorStarted() and RMS_Utils.getEngineLoadShare(vehicle) <= 0.5
end

---Tells whether the engine burns a fill type
-- @param table vehicle vehicle
-- @param string fillTypeName fill type name
-- @return boolean burnsFuel true when it burns it
local function getBurnsFuel(vehicle, fillTypeName)
    return vehicle.spec_motorized.consumersByFillTypeName[fillTypeName] ~= nil
end

---Tells whether the engine burns methane
-- @param table vehicle vehicle
-- @return boolean burnsMethane true when it burns methane
local function getBurnsMethane(vehicle) return getBurnsFuel(vehicle, "METHANE") end
---Tells whether the engine uses AdBlue
-- @param table vehicle vehicle
-- @return boolean fitsMachine true when it uses AdBlue
local function isAdBlueApplicable(vehicle) return getBurnsFuel(vehicle, "DEF") end
---Tells whether the engine runs on diesel fuel
-- @param table vehicle vehicle
-- @return boolean hasDieselFuel true on diesel fuel
local function getHasDieselFuelSystem(vehicle) return getIsDiesel(vehicle) and not getBurnsMethane(vehicle) end
---Tells whether a diesel injects by common rail
-- @param table vehicle vehicle
-- @return boolean hasCommonRail true by common rail
local function getHasCommonRail(vehicle) return getIsDiesel(vehicle) and getHasEcu(vehicle) end
---Tells whether a diesel injects by a mechanical pump
-- @param table vehicle vehicle
-- @return boolean hasPump true by a mechanical pump
local function getHasInjectionPump(vehicle) return getHasDieselFuelSystem(vehicle) and not getHasEcu(vehicle) end

---Tells whether a diesel has a high pressure pump
-- @param table vehicle vehicle
-- @return boolean hasPump true with one
local function getHasHighPressurePump(vehicle)
    return getHasDieselFuelSystem(vehicle) and getHasEcu(vehicle)
end

---Tells whether an engine drives a gearbox RMS manages
-- @param table vehicle vehicle
-- @return boolean hasGearbox true with one
local function getHasGearbox(vehicle)
    return not hasAddonGearbox(vehicle) and getHasEngine(vehicle)
end

---Tells whether the gearbox carries its own pump
-- @param table vehicle vehicle
-- @return boolean hasPump true with one
local function getHasTransmissionPump(vehicle)
    local motor = getHasGearbox(vehicle) and vehicle:getMotor()
    return motor and (motor.minForwardGearRatio ~= nil or RMS_Utils.getIsPowershift(motor))
end

---Tells whether a powershift gearbox carries shift sensors
-- @param table vehicle vehicle
-- @return boolean hasSensors true with them
local function getHasShiftSensors(vehicle)
    local motor = getHasGearbox(vehicle) and getHasEcu(vehicle) and vehicle:getMotor()
    return motor and RMS_Utils.getIsPowershift(motor)
end

---Tells whether the machine has a clutch pedal
-- @param table vehicle vehicle
-- @return boolean hasPedal true with one
local function getHasClutchPedal(vehicle)
    local motor = not hasAddonGearbox(vehicle) and not RMS_Drivetrain.getIsMachineCategory(vehicle) and vehicle:getMotor()
    return motor and motor.minForwardGearRatio == nil
end

---Tells whether a manual gearbox carries synchronizers
-- @param table vehicle vehicle
-- @return boolean hasSynchronizers true with them
local function getHasSynchronizers(vehicle)
    local motor = vehicle.spec_motorbike == nil and getHasClutchPedal(vehicle) and vehicle:getMotor()
    return motor and motor.gearType ~= VehicleMotor.TRANSMISSION_TYPE.POWERSHIFT
end

---Tells whether a variator carries sensors, read by its controller
-- @param table vehicle vehicle
-- @return boolean fitsMachine true with them
local function isVariatorSensorApplicable(vehicle)
    return isVariatorBreakdownApplicable(vehicle) and RMS_DiagnosticTool.getHasControllers(vehicle)
end

---Tells whether the front axle may be engaged
-- @param table vehicle vehicle
-- @return boolean hasFrontDrive true when it may
local function getHasFrontDrive(vehicle)
    return getHasDrivetrain(vehicle) and RMS_Drivetrain.getHasCenterDifferential(vehicle)
end

---Tells whether the hitch lift carries a position sensor
-- @param table vehicle vehicle
-- @return boolean hasSensor true with one
local function getHasLiftSensor(vehicle)
    return isHitchLiftBreakdownApplicable(vehicle) and vehicle.spec_RealisticMechanicalSystems.year >= 2000
end

---Tells whether the PTO engages electrically
-- @param table vehicle vehicle
-- @return boolean isElectric true when it does
local function getHasElectricPtoEngagement(vehicle)
    return isPtoBreakdownApplicable(vehicle) and RMS_Utils.getHasElectricPtoEngagement(vehicle)
end

---Tells whether the PTO carries a speed sensor
-- @param table vehicle vehicle
-- @return boolean? hasSensor true with one
local function getHasPtoSpeedSensor(vehicle) return isPtoBreakdownApplicable(vehicle) and getHasEcu(vehicle) end
---Tells whether the machine carries a front PTO
-- @param table vehicle vehicle
-- @return boolean hasFrontPto true with one
local function getHasFrontPto(vehicle) return isPtoBreakdownApplicable(vehicle) and RMS_Utils.getFrontPtoOutput(vehicle) ~= nil end

---Tells whether a steering cylinder turns the machine
-- @param table vehicle vehicle
-- @return boolean hasCylinder true when one turns it
local function getHasSteeringCylinder(vehicle)
    return isSteeringUnitBreakdownApplicable(vehicle) and getSteeringGearVariant(vehicle) == nil
end

---Tells whether the machine rolls
-- @param table vehicle vehicle
-- @return boolean isRolling true while it rolls
local function getIsRolling(vehicle) return vehicle:getLastSpeed() > 0.01 end
---Tells whether the engine runs
-- @param table vehicle vehicle
-- @return boolean isStarted true while it runs
local function getIsMotorStarted(vehicle) return vehicle:getIsMotorStarted() end

---Tells whether the engine is stopped
-- @param table vehicle vehicle
-- @return boolean isStopped true when it is
local function getIsMotorStopped(vehicle) return not vehicle:getIsMotorStarted() end
---Tells whether the PTO turns
-- @param table vehicle vehicle
-- @return boolean isTurning true while it turns
local function getIsPtoTurning(vehicle) return vehicle.spec_RealisticMechanicalSystems.isPtoTurning end
---Tells whether the front PTO turns
-- @param table vehicle vehicle
-- @return boolean isTurning true while it turns
local function getIsFrontPtoTurning(vehicle) return RMS_Utils.getConnectedPtoData(vehicle, "front").isActive end
---Tells whether a driveshaft covers the rear PTO
-- @param table vehicle vehicle
-- @return boolean isCovered true with one
local function getIsRearPtoCovered(vehicle) return next(RMS_Utils.getConnectedPtoData(vehicle, "rear").connectedVehicles) ~= nil end

---Tells whether the lift holds or moves an implement
-- @param table vehicle vehicle
-- @return boolean isWorking true while it does
local function getIsLiftWorking(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    return spec.hasRaisedImplement or spec.isHydraulicLiftMoving
end

---Tells whether the hydraulics work
-- @param table vehicle vehicle
-- @return boolean isWorking true while they work
local function getIsHydraulicsWorking(vehicle)
    return vehicle:getIsMotorStarted() and vehicle.spec_RealisticMechanicalSystems.isHydraulicActive
end

---Returns the wear test of a hydraulic part, none while blocked in its second way
-- @param string faultId breakdown
-- @return function test tells whether the part of a vehicle wears
local function getWearsWhileFlowing(faultId)
    return function(vehicle)
        local breakdown = vehicle.spec_RealisticMechanicalSystems.machineFaults[faultId]
        return (breakdown == nil or breakdown.branch ~= 2) and getIsHydraulicsWorking(vehicle)
    end
end

RMS_Breakdowns.DEFINITIONS = {}

local MINOR = "rms_fault_severity_minor"
local MODERATE = "rms_fault_severity_moderate"
local MAJOR = "rms_fault_severity_major"
local CRITICAL = "rms_fault_severity_critical"
local PERMANENT = "rms_fault_severity_permanent"
local REDUCED_POWER = "rms_fault_severity_reduce_power"
local SEVERITIES = { MINOR, MODERATE, MAJOR, CRITICAL }
-- share of the time from the first sign to the failure each stage lasts but the last
local STAGE_PROGRESS = { 4 / 7, 2 / 7, 1 / 7 }

local AGGREGATIONS = {}
for aggregation, groupedEffects in pairs({
    min = { "ALTERNATOR_HEALTH_CHANGE", "BATTERY_HEALTH_CHANGE", "BRAKE_FORCE_CHANGE", "CAB_DAMPING_CHANGE",
        "CHARGE_ACCEPTANCE_CHANGE", "CVT_PRESSURE_DROP_ODDS", "ENGINE_HESITATION_ODDS", "ENGINE_LIMP_SYMPTOM",
        "ENGINE_STALLS_ODDS", "ENGINE_THERMAL_TORQUE_LIMIT", "FAN_CLUTCH_CHANGE", "FRONT_PTO_AUTO_DISENGAGE_ODDS",
        "GEAR_REJECTION_ODDS", "HARVEST_BLOCKAGE_ODDS", "HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM", "HYDRAULIC_SPEED_CHANGE",
        "LIGHTS_FLICKER_ODDS", "LOADER_CONTROL_SYMPTOM", "METAL_DETECTOR_TRIP_ODDS", "PTO_AUTO_DISENGAGE_ODDS", "RADIATOR_HEALTH_CHANGE",
        "STARTER_HEALTH_CHANGE", "THERMOSTAT_HEALTH_CHANGE", "THERMOSTAT_STUCK_SYMPTOM", "TRAILER_BRAKE_FAILURE" },
    max = { "BELT_SQUEAL_NOISE_SYMPTOM", "BRAKE_PULL_SYMPTOM", "CAB_DAMPER_NOISE_SYMPTOM", "COOLANT_LEAK_RATE",
        "COOLANT_STEAM_NOISE_SYMPTOM", "CVT_MAX_RATIO_CHANGE", "CVT_SLIP_SYMPTOM", "DRIVE_LOSS_SYMPTOM",
        "ELECTRICAL_CONTACT_RESISTANCE_SYMPTOM", "ELECTRIC_MOTOR_BEARING_NOISE_SYMPTOM", "ENGINE_HARD_START_CHANGE", "ENGINE_OIL_LEAK_RATE",
        "ENGINE_KNOCKING_NOISE_SYMPTOM", "EXHAUST_OIL", "EXHAUST_SOOT", "EXHAUST_UNBURNT", "FAN_BLADE_NOISE_SYMPTOM",
        "FAN_CLUTCH_NOISE_SYMPTOM", "FRONT_AXLE_SHAFT_NOISE_SYMPTOM", "FRONT_PTO_CLUTCH_SLIP_SYMPTOM", "FRONT_SUSPENSION_LOCKED",
        "FRONT_SUSPENSION_SETTLED", "GAS_LEAK_NOISE_SYMPTOM", "GEARBOX_BEARING_NOISE_SYMPTOM",
        "GEAR_SHIFT_FAILURE_ODDS", "GEAR_WHINE_NOISE_SYMPTOM", "GLOW_PLUG_COLD_IDLE_SYMPTOM", "GLOW_PLUG_FAILURE",
        "GLOW_PLUG_HARD_START_CHANGE", "GUIDANCE_BLOCKED", "HARVEST_BEARING_NOISE_SYMPTOM", "HARVEST_THROUGHPUT_LIMIT", "HEADER_BELT_SQUEAL_NOISE_SYMPTOM", "HEADER_ENGAGE_BLOCKED",
        "HEADER_SHAFT_BREAK_NOISE_SYMPTOM", "HIGH_PRESSURE_PUMP_NOISE_SYMPTOM", "HOSE_BURST_NOISE_SYMPTOM", "HYDRAULIC_FLUID_LEAK_RATE",
        "HYDRAULIC_HOLD_DRIFT_SYMPTOM", "HYDRAULIC_PUMP_NOISE_SYMPTOM", "HYDROSTATIC_WHINE_NOISE_SYMPTOM", "IDLE_HUNTING_SYMPTOM",
        "INJECTOR_KNOCK_NOISE_SYMPTOM", "ISOBUS_IMPLEMENT_BLOCKED", "LOADER_PINS_NOISE_SYMPTOM", "MAX_SPEED_CHANGE", "PARK_BRAKE_AUTO_FAILURE", "PARK_BRAKE_DRAG_SYMPTOM",
        "PARK_BRAKE_DRAG_NOISE_SYMPTOM", "PISTON_SLAP_NOISE_SYMPTOM", "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM",
        "PTO_BEARING_NOISE_SYMPTOM", "PTO_CLUTCH_SLIP_SYMPTOM", "PTO_ENGAGEMENT_BLOCKED_ODDS", "PTO_SHAFT_BREAK_NOISE_SYMPTOM",
        "PTO_SPLINES_NOISE_SYMPTOM",
        "PTO_STUCK_ENGAGED_ODDS", "STEERING_KNUCKLE_NOISE_SYMPTOM", "STEERING_LINKAGE_NOISE_SYMPTOM",
        "STEERING_ORBITROL_NOISE_SYMPTOM", "STEERING_PLAY_SYMPTOM", "STEERING_STATIC_BIAS_SYMPTOM", "STEERING_WHEEL_FREE_SYMPTOM",
        "TRACK_CLATTER_NOISE_SYMPTOM", "TRACK_ROLLER_NOISE_SYMPTOM", "TRANSMISSION_OIL_LEAK_RATE",
        "TRANSMISSION_PUMP_NOISE_SYMPTOM", "TRANSMISSION_SLIP_SYMPTOM", "TURBO_WHISTLE_NOISE_SYMPTOM", "UNLOADING_AUGER_BLOCKED", "VALVE_TRAIN_NOISE_SYMPTOM",
        "WATER_PUMP_BEARING_NOISE_SYMPTOM", "WHEEL_HUB_BEARING_NOISE_SYMPTOM", "WHEEL_SEIZURE_SYMPTOM",
        "WHEEL_SEIZURE_GRIND_NOISE_SYMPTOM" },
    sum = { "ELECTRICAL_LEAKAGE_SYMPTOM", "ENGINE_HEAT_CHANGE", "ENGINE_TORQUE_CHANGE",
        "FUEL_CONSUMPTION_CHANGE", "HARVEST_GRAIN_LOSS", "HARVEST_POWER_DEMAND", "HYDRAULIC_HEAT_CHANGE",
        "OIL_PRESSURE_LOSS", "TRACTION_BATTERY_CAPACITY_CHANGE", "TRANSMISSION_HEAT_CHANGE" },
    any = { "ARMREST_FUNCTION_BLOCKED", "BEACON_LIGHTS_FAILURE", "CHOPPER_FAILURE", "DIFF_LOCK_ENGAGE_FAILURE", "DIFF_LOCK_STUCK_ENGAGED",
        "ENGINE_FAILURE_SYMPTOM", "FOUR_WD_ENGAGE_FAILURE", "FOUR_WD_STUCK_ENGAGED", "FRONT_PTO_FAILURE",
        "FRONT_WORK_LIGHTS_FAILURE", "HARVEST_FAILURE", "HIGH_BEAM_FAILURE", "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM",
        "LIFT_CONTROL_FAILURE", "LIGHTS_FAILURE_SYMPTOM", "LOW_BEAM_FAILURE", "NOX_MONITORING_FAILURE",
        "PARTICULATE_FILTER_BLOCKED", "PTO_FAILURE_SYMPTOM", "REAR_WORK_LIGHTS_FAILURE", "SCR_DOSING_FAILURE",
        "TURN_LIGHTS_FAILURE" }
}) do
    for _, effectKey in ipairs(groupedEffects) do
        AGGREGATIONS[effectKey] = aggregation
    end
end

---Returns an engine failure effect, parameters {starter, stopsWorker}
-- @param table? parameters fields over the default ones
-- @return table effect effect of the stage
local function stopEngine(parameters)
    local stop = { starter = false, stopsWorker = true }
    for key, value in pairs(parameters or {}) do
        stop[key] = value
    end
    return { "ENGINE_FAILURE_SYMPTOM", 1.0, stop }
end

---Returns the text key of a stage, rms_fault_<texts>[_<variant>][_branch<n>]_stage<i>_description
-- @param string texts text name of the breakdown
-- @param string? variant variant
-- @param integer? branch way
-- @param integer index stage
-- @return string key l10n key
local function getStageText(texts, variant, branch, index)
    return string.format("rms_fault_%s%s%s_stage%d_description", texts, variant ~= nil and "_" .. variant or "",
        branch ~= nil and "_branch" .. branch or "", index)
end

---Returns the text keys of a stage, one per way
-- @param table shape shape of the breakdown
-- @param string? variant variant
-- @param integer index stage
-- @return table texts l10n key by way
local function getBranchTexts(shape, variant, index)
    local texts = {}
    for branch = 1, shape.branches do
        texts[branch] = getStageText(shape.texts, variant, branch, index)
    end
    return texts
end

---Returns what a stage shows to a check on foot
-- @param table shape shape of the breakdown
-- @param integer index stage
-- @param boolean|string|table shown true for the text of each way, the name of a text, or either by way
-- @param boolean stopsUse true when the machine is not to be used
-- @return table hints inspection hints
local function getHints(shape, index, shown, stopsUse)
    local hints = {}
    for slot = 0, shape.branches or 0 do
        local text = shown
        if type(shown) == "table" then
            text = shown[slot]
        end
        if text == true then
            text = shape.hints[slot] ~= nil and string.format("%s_stage%d", shape.hints[slot], index)
        end
        if text then
            table.insert(hints, { textKey = "rms_footcheck_hint_" .. text, branch = slot > 0 and slot or nil, stopsUse = stopsUse })
        end
    end
    return hints
end

---Builds a stage, declared {effect..., lamps = {lamp...}, hint, serviced, stage overrides}
-- @param string id breakdown
-- @param table shape shape of the breakdown
-- @param integer index stage
-- @param integer count number of stages
-- @param table declared stage as declared
-- @return table stage stage
local function buildStage(id, shape, index, count, declared)
    local firstBranch = shape.branches ~= nil and 1 or nil
    local stage = {
        severity = declared.severity or SEVERITIES[index],
        description = declared.description or (shape.isPartFault and getStageText(shape.texts, nil, firstBranch, index) or ""),
        discoveryChance = declared.discoveryChance or (shape.isPartFault and 1.0 or 0.0),
        durationShare = declared.durationShare
            or ((shape.isPartFault and index < count) and STAGE_PROGRESS[index] * shape.progress or 0),
        repairPrice = stagePartPrices[id] ~= nil and stagePartPrices[id][index] or 0.0,
        renews = declared.renews,
        effects = {}
    }
    -- effect={effectKey, value, parameters, branch=, easesTo=}, easesTo the value at the end of the stage in place of the next one
    for _, effect in ipairs(declared) do
        table.insert(stage.effects, { id = effect[1], value = effect[2], aggregation = AGGREGATIONS[effect[1]],
            parameters = effect[3] ~= nil and RMS_Utils.cloneTable(effect[3]) or nil, branch = effect.branch, easesTo = effect.easesTo })
    end
    if declared.lamps ~= nil then
        stage.indicators = {}
        -- lamp={dashboard, color, litWhen, darkWhen, branch=, blink=}
        for _, lamp in ipairs(declared.lamps) do
            table.insert(stage.indicators, { id = lamp[1], color = lamp[2], litWhen = lamp[3] or true, darkWhen = lamp[4] or false,
                branch = lamp.branch, blinkWhileActive = lamp.blink })
        end
    end
    if declared.hint ~= nil then
        stage.inspection = getHints(shape, index, declared.hint, stage.severity == CRITICAL and not shape.remainsUsable)
    end
    -- true, or the way, a maintenance finds though nothing shows on foot
    stage.serviced = declared.serviced
    if shape.branches ~= nil and shape.isPartFault then
        stage.branchDescriptions = declared.branchDescriptions or getBranchTexts(shape, nil, index)
    end
    if shape.electric then
        stage.electricDescription = string.format("rms_fault_%s_electric_stage%d_description", shape.texts, index)
    end
    if shape.variantParts ~= nil then
        stage.variantDescriptions = {}
        for variant in pairs(shape.variantParts) do
            stage.variantDescriptions[variant] = shape.branches ~= nil and getBranchTexts(shape, variant, index)
                or getStageText(shape.texts, variant, nil, index)
        end
    end
    return stage
end

---Returns the applicability test of a breakdown, false on a system switched off
-- @param string system system name
-- @param function fitsMachine test of the breakdown
-- @return function test tells whether the breakdown applies to a vehicle
local function getIsApplicableInSystem(system, fitsMachine)
    local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, system)
    return function(vehicle)
        return vehicle.spec_RealisticMechanicalSystems.systems[systemId].enabled and fitsMachine(vehicle) == true
    end
end

---Returns the text key of a part
-- @param string name part
-- @return string key l10n key
local function getPartText(name)
    return "rms_fault_part_" .. name
end

---Adds a breakdown to the registry, def {texts, progress, hints, remainsUsable, electric, entry fields}
-- @param string id breakdown
-- @param table def definition
-- @param table stages stages as declared
local function defineFault(id, def, stages)
    local entry = {
        isPartFault = def.isPartFault ~= false,
        system = def.system,
        part = getPartText(def.part),
        fitsMachine = def.system ~= nil and getIsApplicableInSystem(def.system, def.fitsMachine) or def.fitsMachine,
        isAdBlueFault = def.fitsMachine == isAdBlueApplicable,
        getCanWorsen = def.getCanWorsen,
        isCanRepair = def.isCanRepair,
        isCanQuickFix = def.isCanQuickFix ~= false,
        rampSteps = def.rampSteps,
        causes = def.causes,
        component = def.component,
        branches = def.branches,
        getNameVariant = def.getNameVariant,
        variantParts = {},
        wearsWhile = def.wearsWhile,
        wearsWhileDriven = def.wearsWhileDriven,
        wearsByCausesOnly = def.wearsByCausesOnly,
        wearsUnseen = def.wearsUnseen,
        seenBy = def.seenBy,
        getIsCovered = def.getIsCovered,
        stages = {}
    }
    local shape = {
        isPartFault = entry.isPartFault,
        texts = def.texts or string.lower(id),
        progress = def.progress or 1,
        branches = def.branches,
        electric = def.electric,
        variantParts = def.variantParts,
        -- hints[0] names the hint of a part failing a single way
        hints = type(def.hints) == "table" and def.hints or { [0] = def.hints or string.lower(id) },
        remainsUsable = def.remainsUsable
    }
    for index, declared in ipairs(stages) do
        entry.stages[index] = buildStage(id, shape, index, #stages, declared)
    end
    for variant, name in pairs(def.variantParts or {}) do
        entry.variantParts[variant] = getPartText(name)
    end
    RMS_Breakdowns.DEFINITIONS[id] = entry
end

defineFault("COLD_ENGINE_BLOCK", {
    isPartFault = false, system = systems.ENGINE, part = "engine", fitsMachine = getHasEngine, getCanWorsen = never
}, {
    { { "ENGINE_HARD_START_CHANGE", 0 }, severity = PERMANENT }
})

-- way 2: an injection pump stopped by its cable keeps running
local deadBatteryStop = stopEngine()
deadBatteryStop.branch = 1
-- the key still reaches the start, where the starter finds too little voltage
local weakBatteryStop = stopEngine({ starter = true })
weakBatteryStop.branch = 1

-- stage 1 too weak to crank, stage 2 nothing feeds the circuit
defineFault("DEAD_BATTERY_CIRCUIT", {
    isPartFault = false, system = systems.ELECTRICAL, part = "battery", fitsMachine = always, getCanWorsen = never,
        branches = 2
}, {
    { weakBatteryStop, severity = PERMANENT, lamps = { { db.BATTERY, color.CRITICAL } } },
    { deadBatteryStop, { "LIGHTS_FAILURE_SYMPTOM", 1.0 }, severity = PERMANENT,
        lamps = { { db.BATTERY, color.CRITICAL } } }
})

defineFault("COLD_TRACTION_BATTERY", {
    isPartFault = false, system = systems.FUEL, part = "traction_battery", fitsMachine = getIsElectricMachine,
        getCanWorsen = never
}, {
    { { "FUEL_CONSUMPTION_CHANGE", 0.1 }, { "ENGINE_TORQUE_CHANGE", -0.05 }, severity = REDUCED_POWER },
    { { "FUEL_CONSUMPTION_CHANGE", 0.25 }, { "ENGINE_TORQUE_CHANGE", -0.1 }, severity = REDUCED_POWER,
        lamps = { { db.TRACTION_BATTERY, color.COOL }, { db.LIMITED_POWER, color.WARNING } } },
    { { "FUEL_CONSUMPTION_CHANGE", 0.5 }, { "ENGINE_TORQUE_CHANGE", -0.25 }, severity = REDUCED_POWER,
        lamps = { { db.TRACTION_BATTERY, color.COOL }, { db.LIMITED_POWER, color.WARNING } } },
    { { "FUEL_CONSUMPTION_CHANGE", 1.0 }, { "ENGINE_TORQUE_CHANGE", -0.4 }, severity = REDUCED_POWER,
        lamps = { { db.TRACTION_BATTERY, color.COOL }, { db.LIMITED_POWER, color.WARNING } } }
})

defineFault("AIRFILTER_CLOGGING", {
    isPartFault = false, system = systems.ENGINE, part = "vehicle", fitsMachine = getHasAirFilter,
        getCanWorsen = never
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.03 }, { "FUEL_CONSUMPTION_CHANGE", 0.03 } },
    { { "ENGINE_TORQUE_CHANGE", -0.06 }, { "FUEL_CONSUMPTION_CHANGE", 0.06 } },
    { { "ENGINE_TORQUE_CHANGE", -0.09 }, { "FUEL_CONSUMPTION_CHANGE", 0.09 }, { "ENGINE_HEAT_CHANGE", 0.05 },
        lamps = { { db.ENGINE, color.WARNING } } }
})

-- its way is the defectBranch of the defective filter
defineFault("MAINTENANCE_DEFECTIVE_SUPPLIES", {
    isPartFault = false, part = "consumables", fitsMachine = always, getCanWorsen = never, branches = 2
}, {
    { severity = "" }
})

defineFault("ENGINE_THERMAL_PROTECTION", {
    isPartFault = false, system = systems.ENGINE, part = "vehicle", fitsMachine = getHasThermalProtection,
        getCanWorsen = never
}, {
    { { "ENGINE_THERMAL_TORQUE_LIMIT", 0.8 }, severity = REDUCED_POWER, description = "rms_fault_overheat_protection_stage1_description",
        lamps = { { db.WARNING, color.WARNING }, { db.LIMITED_POWER, color.WARNING } } },
    { { "ENGINE_THERMAL_TORQUE_LIMIT", 0.5 }, severity = REDUCED_POWER, description = "rms_fault_overheat_protection_stage2_description",
        lamps = { { db.WARNING, color.CRITICAL }, { db.LIMITED_POWER, color.WARNING } } }
})

defineFault("ECU_BREAKDOWN", {
    system = systems.ELECTRICAL, part = "ecu", fitsMachine = getHasEcu,
        causes = { primary = { "ohf" }, secondary = { "vf" } }, component = "SOLID_STATE_CONTROLLER", seenBy = "measure"
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.09 }, { "EXHAUST_SOOT", 0.25 },
        lamps = { { db.ENGINE, color.WARNING, getIsAtFullLoad, getIsBelowHalfLoad } } },
    { { "ENGINE_TORQUE_CHANGE", -0.22 }, { "FUEL_CONSUMPTION_CHANGE", 0.09 }, { "EXHAUST_SOOT", 0.45 },
        lamps = { { db.ENGINE, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.33 }, { "FUEL_CONSUMPTION_CHANGE", 0.25 }, { "ENGINE_STALLS_ODDS", 10.0 },
        { "ENGINE_HARD_START_CHANGE", 2 }, { "EXHAUST_SOOT", 0.8 }, lamps = { { db.ENGINE, color.CRITICAL } } },
    { stopEngine({ starter = true }), lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("POWER_CABLE_CONNECTION_FAILURE", {
    system = systems.ELECTRICAL, part = "power_cables_and_grounds", fitsMachine = getHasPowerDistribution,
        causes = { primary = { "wef", "vf" }, secondary = {} }, component = "ELECTRO_MECHANICAL", progress = 0.9,
        electric = true
}, {
    { { "LIGHTS_FLICKER_ODDS", 1.0, { duration = 200 } },
        { "ENGINE_HARD_START_CHANGE", 3 }, { "ELECTRICAL_CONTACT_RESISTANCE_SYMPTOM", 1 },
        { "ELECTRICAL_LEAKAGE_SYMPTOM", 1 } },
    { { "LIGHTS_FLICKER_ODDS", 0.33, { duration = 300 } },
        { "ENGINE_STALLS_ODDS", 30.0 }, { "ENGINE_HARD_START_CHANGE", 5 },
        { "ELECTRICAL_CONTACT_RESISTANCE_SYMPTOM", 2 }, { "ELECTRICAL_LEAKAGE_SYMPTOM", 2 }, hint = true },
    { { "ENGINE_TORQUE_CHANGE", -0.09 }, { "LIGHTS_FAILURE_SYMPTOM", 1.0 }, { "ENGINE_STALLS_ODDS", 20.0 },
        { "ENGINE_HARD_START_CHANGE", 8 }, { "ELECTRICAL_CONTACT_RESISTANCE_SYMPTOM", 4 },
        { "ELECTRICAL_LEAKAGE_SYMPTOM", 4 }, hint = true },
    { { "LIGHTS_FAILURE_SYMPTOM", 1.0 }, { "ELECTRICAL_LEAKAGE_SYMPTOM", 8 }, stopEngine(), hint = true }
})

defineFault("STARTER_RELAY_FAILURE", {
    system = systems.ELECTRICAL, part = "starter_relay", fitsMachine = getHasEngine,
        causes = { primary = { "shf" }, secondary = {} }, component = "ELECTRO_MECHANICAL"
}, {
    { { "STARTER_HEALTH_CHANGE", -1.0, { stopsWorker = true } }, { "ENGINE_HARD_START_CHANGE", 1 }, severity = CRITICAL }
})

defineFault("PREHEAT_RELAY_FAILURE", {
    system = systems.ELECTRICAL, part = "preheat_relay", fitsMachine = getIsDiesel,
        causes = { primary = {}, secondary = {} }, component = "ELECTRO_MECHANICAL", seenBy = "measure"
}, {
    { { "GLOW_PLUG_FAILURE", 4 }, { "GLOW_PLUG_HARD_START_CHANGE", 8, { blockStart = true } },
        { "GLOW_PLUG_COLD_IDLE_SYMPTOM", 0.1, { period = 1500 } }, severity = MAJOR,
        lamps = { { db.PREHEAT, color.WARNING, getIsPreheatFaultFlashing, getIsPreheatFaultFlashOver, blink = true } } }
})

defineFault("LOW_BEAM_FAILURE", {
    system = systems.ELECTRICAL, part = "low_beam_bulbs", fitsMachine = getCarriesBulbs("LOW_BEAM_FAILURE"),
        wearsWhile = getIsCircuitLit("LOW_BEAM_FAILURE"), causes = { primary = {}, secondary = {} },
        component = "HALOGEN_H7", seenBy = "measure"
}, {
    { { "LOW_BEAM_FAILURE", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("HIGH_BEAM_FAILURE", {
    system = systems.ELECTRICAL, part = "high_beam_bulbs", fitsMachine = getCarriesBulbs("HIGH_BEAM_FAILURE"),
        wearsWhile = getIsCircuitLit("HIGH_BEAM_FAILURE"), causes = { primary = {}, secondary = {} },
        component = "HALOGEN_H7", seenBy = "measure"
}, {
    { { "HIGH_BEAM_FAILURE", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("FRONT_WORK_LIGHTS_FAILURE", {
    system = systems.ELECTRICAL, part = "front_work_light_bulbs",
        fitsMachine = getCarriesBulbs("FRONT_WORK_LIGHTS_FAILURE"),
        wearsWhile = getIsCircuitLit("FRONT_WORK_LIGHTS_FAILURE"), causes = { primary = {}, secondary = {} },
        component = "HALOGEN_H3", seenBy = "measure"
}, {
    { { "FRONT_WORK_LIGHTS_FAILURE", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("REAR_WORK_LIGHTS_FAILURE", {
    system = systems.ELECTRICAL, part = "rear_work_light_bulbs",
        fitsMachine = getCarriesBulbs("REAR_WORK_LIGHTS_FAILURE"),
        wearsWhile = getIsCircuitLit("REAR_WORK_LIGHTS_FAILURE"), causes = { primary = {}, secondary = {} },
        component = "HALOGEN_H3", seenBy = "measure"
}, {
    { { "REAR_WORK_LIGHTS_FAILURE", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("BEACON_LIGHTS_FAILURE", {
    system = systems.ELECTRICAL, part = "beacon_bulb", fitsMachine = getCarriesBulbs("BEACON_LIGHTS_FAILURE"),
        wearsWhile = getIsCircuitLit("BEACON_LIGHTS_FAILURE"), causes = { primary = {}, secondary = {} },
        component = "HALOGEN_H1", seenBy = "measure"
}, {
    { { "BEACON_LIGHTS_FAILURE", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("TURN_LIGHTS_FAILURE", {
    system = systems.ELECTRICAL, part = "turn_signal_bulbs", fitsMachine = getCarriesBulbs("TURN_LIGHTS_FAILURE"),
        wearsWhile = getIsCircuitLit("TURN_LIGHTS_FAILURE"), causes = { primary = {}, secondary = {} }, component = "P21W", seenBy = "measure"
}, {
    { { "TURN_LIGHTS_FAILURE", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("ISOBUS_CONTROLLER_FAILURE", {
    system = systems.ELECTRICAL, part = "isobus_controller", fitsMachine = isIsobusApplicable,
        causes = { primary = {}, secondary = {} }, component = "SOLID_STATE_CONTROLLER", seenBy = "measure"
}, {
    { { "ISOBUS_IMPLEMENT_BLOCKED", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("BATTERY_PLATE_SULFATE", {
    system = systems.ELECTRICAL, part = "battery", fitsMachine = always,
        causes = { primary = {}, secondary = {} }, component = "STARTER_BATTERY", wearsByCausesOnly = true,
        progress = 1.4, electric = true
}, {
    { { "BATTERY_HEALTH_CHANGE", -0.2 } },
    { { "BATTERY_HEALTH_CHANGE", -0.5 }, { "ENGINE_HARD_START_CHANGE", 3 } },
    { { "BATTERY_HEALTH_CHANGE", -0.75 }, { "ENGINE_HARD_START_CHANGE", 6 } },
    { { "BATTERY_HEALTH_CHANGE", -1.0 }, { "ENGINE_HARD_START_CHANGE", 9 } }
})

defineFault("GLOW_PLUG_FAILURE", {
    system = systems.ELECTRICAL, part = "glow_plugs", fitsMachine = getIsDiesel,
        causes = { primary = {}, secondary = {} }, component = "ELECTRO_MECHANICAL"
}, {
    { { "GLOW_PLUG_FAILURE", 1 }, { "GLOW_PLUG_HARD_START_CHANGE", 2 } },
    { { "GLOW_PLUG_FAILURE", 2 }, { "GLOW_PLUG_HARD_START_CHANGE", 4 },
        { "GLOW_PLUG_COLD_IDLE_SYMPTOM", 0.05, { period = 1800 } } },
    { { "GLOW_PLUG_FAILURE", 3 }, { "GLOW_PLUG_HARD_START_CHANGE", 8 },
        { "GLOW_PLUG_COLD_IDLE_SYMPTOM", 0.1, { period = 1500 } } },
    { { "GLOW_PLUG_FAILURE", 4 }, { "GLOW_PLUG_HARD_START_CHANGE", 8, { blockStart = true } },
        { "GLOW_PLUG_COLD_IDLE_SYMPTOM", 0.1, { period = 1500 } } }
})

defineFault("ALTERNATOR", {
    system = systems.ELECTRICAL, part = "alternator", fitsMachine = getHasEngine,
        causes = { primary = { "ohf" }, secondary = { "vf" } }, component = "DC_MOTOR",
        branches = 2, progress = 1.1
}, {
    { { "ALTERNATOR_HEALTH_CHANGE", -0.2 }, { "ELECTRICAL_LEAKAGE_SYMPTOM", 1, branch = 2 } },
    { { "ALTERNATOR_HEALTH_CHANGE", -0.5 }, { "ELECTRICAL_LEAKAGE_SYMPTOM", 2, branch = 2 } },
    { { "ALTERNATOR_HEALTH_CHANGE", -0.7 }, { "ELECTRICAL_LEAKAGE_SYMPTOM", 4, branch = 2 }, serviced = 1 },
    { { "ALTERNATOR_HEALTH_CHANGE", -1.0 }, { "ELECTRICAL_LEAKAGE_SYMPTOM", 8, branch = 2 }, serviced = 1 }
})

defineFault("STARTER_FAILURE", {
    system = systems.ELECTRICAL, part = "starter", fitsMachine = getHasEngine,
        causes = { primary = { "shf" }, secondary = {} }, component = "DC_MOTOR", progress = 1.1
}, {
    { { "STARTER_HEALTH_CHANGE", -0.2 }, { "ENGINE_HARD_START_CHANGE", 1 } },
    { { "STARTER_HEALTH_CHANGE", -0.4 }, { "ENGINE_HARD_START_CHANGE", 1 } },
    { { "STARTER_HEALTH_CHANGE", -0.55, easesTo = -0.58 }, { "ENGINE_HARD_START_CHANGE", 1 } },
    { { "STARTER_HEALTH_CHANGE", -1.0, { stopsWorker = true } }, { "ENGINE_HARD_START_CHANGE", 1 } }
})

defineFault("INVERTER_MALFUNCTION", {
    system = systems.ELECTRICAL, part = "inverter", fitsMachine = getIsElectricMachine,
        causes = { primary = { "ohf" }, secondary = { "wef", "vf" } }, component = "SOLID_STATE_CONTROLLER", seenBy = "measure"
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.1 } },
    { { "ENGINE_TORQUE_CHANGE", -0.2 }, { "FUEL_CONSUMPTION_CHANGE", 0.1 }, lamps = { { db.ENGINE, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.35 }, { "FUEL_CONSUMPTION_CHANGE", 0.2 }, { "ENGINE_STALLS_ODDS", 10.0 },
        lamps = { { db.ENGINE, color.CRITICAL } } },
    { stopEngine(), lamps = { { db.ENGINE, color.CRITICAL }, { db.WARNING, color.CRITICAL } } }
})

defineFault("DCDC_CONVERTER_FAILURE", {
    system = systems.ELECTRICAL, part = "dcdc_converter", fitsMachine = getIsElectricMachine,
        causes = { primary = { "ohf" }, secondary = { "vf" } }, component = "SOLID_STATE_CONTROLLER", progress = 1.1
}, {
    { { "ALTERNATOR_HEALTH_CHANGE", -0.2 } },
    { { "ALTERNATOR_HEALTH_CHANGE", -0.5 } },
    { { "ALTERNATOR_HEALTH_CHANGE", -0.7 } },
    { { "ALTERNATOR_HEALTH_CHANGE", -1.0 } }
})

defineFault("ONBOARD_CHARGER_FAILURE", {
    system = systems.ELECTRICAL, part = "onboard_charger", fitsMachine = getIsElectricMachine,
        causes = { primary = { "wef" }, secondary = {} }, component = "SOLID_STATE_CONTROLLER", progress = 1.1,
        seenBy = "measure"
}, {
    { { "CHARGE_ACCEPTANCE_CHANGE", -0.35 } },
    { { "CHARGE_ACCEPTANCE_CHANGE", -0.65 }, lamps = { { db.TRACTION_BATTERY, color.WARNING } } },
    { { "CHARGE_ACCEPTANCE_CHANGE", -0.9 }, lamps = { { db.TRACTION_BATTERY, color.CRITICAL } } },
    { { "CHARGE_ACCEPTANCE_CHANGE", -1.0 }, lamps = { { db.TRACTION_BATTERY, color.CRITICAL } } }
})

defineFault("HV_INSULATION_LOSS", {
    system = systems.ELECTRICAL, part = "hv_wiring", fitsMachine = getIsElectricMachine,
        causes = { primary = { "wef" }, secondary = { "vf" } }, component = "TRANSFORMER", progress = 0.9, seenBy = "measure"
}, {
    { lamps = { { db.WARNING, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.15 }, lamps = { { db.WARNING, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.3 }, { "ENGINE_STALLS_ODDS", 20.0 }, lamps = { { db.WARNING, color.CRITICAL } } },
    { stopEngine(), lamps = { { db.WARNING, color.CRITICAL } } }
})

defineFault("TURBOCHARGER_SHAFT_PLAY", {
    system = systems.ENGINE, part = "turbocharger", fitsMachine = getHasTurbocharger,
        causes = { primary = { "hmf", "mlf" }, secondary = { "sf", "cmf" } },
        component = "CENTRIFUGAL_COMPRESSOR", texts = "turbocharger_wear", progress = 1.1, seenBy = "measure"
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.1 }, { "TURBO_WHISTLE_NOISE_SYMPTOM", 0.25 }, { "EXHAUST_SOOT", 0.2 } },
    { { "ENGINE_TORQUE_CHANGE", -0.22 }, { "FUEL_CONSUMPTION_CHANGE", 0.09 }, { "TURBO_WHISTLE_NOISE_SYMPTOM", 0.35 },
        { "EXHAUST_SOOT", 0.4 }, { "EXHAUST_OIL", 0.25 }, lamps = { { db.ENGINE, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.35 }, { "FUEL_CONSUMPTION_CHANGE", 0.2 }, { "ENGINE_STALLS_ODDS", 10.0 },
        { "TURBO_WHISTLE_NOISE_SYMPTOM", 0.6 }, { "EXHAUST_SOOT", 0.65 }, { "EXHAUST_OIL", 0.5 },
        lamps = { { db.ENGINE, color.CRITICAL } }, serviced = true },
    { { "ENGINE_TORQUE_CHANGE", -0.5 }, { "FUEL_CONSUMPTION_CHANGE", 0.3 }, { "ENGINE_STALLS_ODDS", 10.0 },
        { "EXHAUST_SOOT", 0.9 }, { "EXHAUST_OIL", 0.7 },
        lamps = { { db.ENGINE, color.CRITICAL }, { db.WARNING, color.CRITICAL } }, serviced = true }
})

defineFault("OIL_PUMP_WEAR", {
    system = systems.ENGINE, part = "oil_pump", fitsMachine = getHasEngine,
        causes = { primary = { "sf" }, secondary = {} }, component = "LUBRICATOR_PUMP", progress = 1.3,
        rampSteps = RMS_Config.FLUIDS.OIL_PRESSURE.WEAR_STEPS
}, {
    { { "OIL_PRESSURE_LOSS", 0.1 } },
    { { "OIL_PRESSURE_LOSS", 0.4 } },
    { renews = { "MAIN_BEARINGS", "CONROD_BEARINGS" }, { "OIL_PRESSURE_LOSS", 1.2 } },
    { renews = { "MAIN_BEARINGS", "CONROD_BEARINGS" }, { "OIL_PRESSURE_LOSS", 15 }, stopEngine({ starter = true }) }
})

defineFault("PISTONS", {
    system = systems.ENGINE, part = "pistons", fitsMachine = getHasEngine,
        causes = { primary = { "sf", "cmf", "hmf" }, secondary = { "mlf", "lf" } }, component = "ENGINE_PISTON",
        branches = 2, progress = 1.4
}, {
    { renews = { "CYLINDER_LINERS", "PISTON_RINGS" } },
    { renews = { "CYLINDER_LINERS", "PISTON_RINGS", "CYLINDER_HEAD_GASKET" },
        { "EXHAUST_OIL", 0.2 }, { "PISTON_SLAP_NOISE_SYMPTOM", 0.5 } },
    { renews = { "CYLINDER_LINERS", "PISTON_RINGS", "CYLINDER_HEAD_GASKET" },
        { "EXHAUST_OIL", 0.4 }, { "ENGINE_TORQUE_CHANGE", -0.09 }, { "ENGINE_HARD_START_CHANGE", 3 },
        { "PISTON_SLAP_NOISE_SYMPTOM", 0.8 } },
    { renews = { "CYLINDER_LINERS", "PISTON_RINGS", "CYLINDER_HEAD_GASKET", "MAIN_BEARINGS", "CONROD_BEARINGS" },
        stopEngine({ starter = true }) }
})

defineFault("PISTON_RINGS", {
    system = systems.ENGINE, part = "piston_rings", fitsMachine = getHasEngine,
        causes = { primary = { "sf", "cmf", "hmf" }, secondary = { "mlf", "lf" } }, component = "ENGINE_PISTON",
        branches = 3, progress = 1.4
}, {
    { },
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "ENGINE_TORQUE_CHANGE", -0.04, branch = 1 }, { "ENGINE_HARD_START_CHANGE", 3, branch = 1 },
        { "FUEL_CONSUMPTION_CHANGE", 0.05, branch = 1 }, { "ENGINE_TORQUE_CHANGE", -0.04, branch = 3 },
        { "ENGINE_HARD_START_CHANGE", 3, branch = 3 }, { "FUEL_CONSUMPTION_CHANGE", 0.05, branch = 3 },
        { "EXHAUST_OIL", 0.2, branch = 2 } },
    { renews = { "PISTONS", "CYLINDER_LINERS", "CYLINDER_HEAD_GASKET" },
        { "ENGINE_TORQUE_CHANGE", -0.09, branch = 1 }, { "ENGINE_HARD_START_CHANGE", 6, branch = 1 },
        { "FUEL_CONSUMPTION_CHANGE", 0.1, branch = 1 }, { "ENGINE_TORQUE_CHANGE", -0.09, branch = 3 },
        { "ENGINE_HARD_START_CHANGE", 6, branch = 3 }, { "FUEL_CONSUMPTION_CHANGE", 0.1, branch = 3 },
        { "EXHAUST_OIL", 0.4, branch = 2 } },
    { renews = { "PISTONS", "CYLINDER_LINERS", "CYLINDER_HEAD_GASKET" },
        { "ENGINE_TORQUE_CHANGE", -0.22, branch = 1 }, { "ENGINE_HARD_START_CHANGE", 9, branch = 1 },
        { "FUEL_CONSUMPTION_CHANGE", 0.2, branch = 1 }, { "ENGINE_TORQUE_CHANGE", -0.22, branch = 3 },
        { "ENGINE_HARD_START_CHANGE", 9, branch = 3 }, { "FUEL_CONSUMPTION_CHANGE", 0.2, branch = 3 },
        { "EXHAUST_OIL", 0.65, branch = 2 }, { "EXHAUST_OIL", 0.65, branch = 3 } }
})

defineFault("CYLINDER_LINERS", {
    system = systems.ENGINE, part = "cylinder_liners", fitsMachine = getHasEngine,
        causes = { primary = { "sf", "cmf", "hmf" }, secondary = { "mlf", "lf" } }, component = "CYLINDER_LINER",
        branches = 2, progress = 1.4
}, {
    { renews = { "PISTONS", "PISTON_RINGS" } },
    { renews = { "PISTONS", "PISTON_RINGS", "CYLINDER_HEAD_GASKET" },
        { "EXHAUST_OIL", 0.25, branch = 1 }, { "ENGINE_TORQUE_CHANGE", -0.04, branch = 1 },
        { "COOLANT_LEAK_RATE", 0.08, branch = 2 }, { "PISTON_SLAP_NOISE_SYMPTOM", 0.5, branch = 1 }, serviced = 2 },
    { renews = { "PISTONS", "PISTON_RINGS", "CYLINDER_HEAD_GASKET" },
        { "EXHAUST_OIL", 0.5, branch = 1 }, { "ENGINE_TORQUE_CHANGE", -0.09, branch = 1 },
        { "COOLANT_LEAK_RATE", 0.25, branch = 2 }, { "EXHAUST_UNBURNT", 0.3, branch = 2 },
        { "PISTON_SLAP_NOISE_SYMPTOM", 0.8, branch = 1 }, serviced = 2 },
    { renews = { "PISTONS", "PISTON_RINGS", "CYLINDER_HEAD_GASKET" },
        { "ENGINE_FAILURE_SYMPTOM", 1.0, { stopsWorker = true, starter = true }, branch = 1 },
        { "COOLANT_LEAK_RATE", 0.8, branch = 2 }, { "EXHAUST_UNBURNT", 0.5, branch = 2 }, serviced = 2 }
})

defineFault("INLET_VALVES", {
    system = systems.ENGINE, part = "inlet_valves", fitsMachine = getHasEngine,
        causes = { primary = { "sf", "cmf" }, secondary = { "hmf", "mlf" } }, component = "ENGINE_VALVE",
        branches = 2, progress = 1.4
}, {
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "ENGINE_TORQUE_CHANGE", -0.04 }, { "FUEL_CONSUMPTION_CHANGE", 0.05 } },
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "ENGINE_TORQUE_CHANGE", -0.09 }, { "FUEL_CONSUMPTION_CHANGE", 0.1 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 } } },
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "ENGINE_TORQUE_CHANGE", -0.22 }, { "FUEL_CONSUMPTION_CHANGE", 0.2 },
        { "ENGINE_HESITATION_ODDS", 0.15, { amplitude = 1.0, duration = 500, motorLoad = 0.5 } },
        { "ENGINE_STALLS_ODDS", 10.0 } },
    { renews = { "CYLINDER_HEAD_GASKET", "PISTONS", "CYLINDER_LINERS", "PISTON_RINGS", "CYLINDER_HEAD" },
        { "ENGINE_TORQUE_CHANGE", -0.22, branch = 1 },
        { "ENGINE_HESITATION_ODDS", 0.15, { amplitude = 1.0, duration = 500, motorLoad = 0.5 }, branch = 1 },
        { "ENGINE_STALLS_ODDS", 10.0, branch = 1 }, { "FUEL_CONSUMPTION_CHANGE", 0.2, branch = 1 },
        { "ENGINE_FAILURE_SYMPTOM", 1.0, { stopsWorker = true, starter = true }, branch = 2 } }
})

defineFault("EXHAUST_VALVES", {
    system = systems.ENGINE, part = "exhaust_valves", fitsMachine = getHasEngine,
        causes = { primary = { "sf", "cmf" }, secondary = { "hmf", "mlf" } }, component = "ENGINE_VALVE",
        branches = 2, progress = 1.4
}, {
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "ENGINE_TORQUE_CHANGE", -0.04 }, { "FUEL_CONSUMPTION_CHANGE", 0.05 } },
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "ENGINE_TORQUE_CHANGE", -0.09 }, { "FUEL_CONSUMPTION_CHANGE", 0.1 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 } } },
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "ENGINE_TORQUE_CHANGE", -0.22 }, { "FUEL_CONSUMPTION_CHANGE", 0.2 },
        { "ENGINE_HESITATION_ODDS", 0.15, { amplitude = 1.0, duration = 500, motorLoad = 0.5 } },
        { "ENGINE_STALLS_ODDS", 10.0 } },
    { renews = { "CYLINDER_HEAD_GASKET", "PISTONS", "CYLINDER_LINERS", "PISTON_RINGS", "CYLINDER_HEAD" },
        { "ENGINE_TORQUE_CHANGE", -0.22, branch = 1 },
        { "ENGINE_HESITATION_ODDS", 0.15, { amplitude = 1.0, duration = 500, motorLoad = 0.5 }, branch = 1 },
        { "ENGINE_STALLS_ODDS", 10.0, branch = 1 }, { "FUEL_CONSUMPTION_CHANGE", 0.2, branch = 1 },
        { "ENGINE_FAILURE_SYMPTOM", 1.0, { stopsWorker = true, starter = true }, branch = 2 } }
})

defineFault("VALVE_GUIDES_SEALS", {
    system = systems.ENGINE, part = "valve_guides_seals", fitsMachine = getHasEngine,
        causes = { primary = { "sf", "cmf" }, secondary = { "hmf", "mlf" } }, component = "ENGINE_VALVE",
        branches = 2, progress = 1.4
}, {
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "VALVE_TRAIN_NOISE_SYMPTOM", 0.5, branch = 1 }, { "EXHAUST_OIL", 0.2 } },
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "VALVE_TRAIN_NOISE_SYMPTOM", 0.7, branch = 1 }, { "EXHAUST_OIL", 0.4 } },
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "VALVE_TRAIN_NOISE_SYMPTOM", 1.0, branch = 1 }, { "EXHAUST_OIL", 0.65 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 }, branch = 1 },
        { "ENGINE_TORQUE_CHANGE", -0.09, branch = 1 } },
    { renews = { "CYLINDER_HEAD_GASKET" },
        { "VALVE_TRAIN_NOISE_SYMPTOM", 1.0, branch = 1 }, { "EXHAUST_OIL", 0.65 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 }, branch = 1 },
        { "ENGINE_TORQUE_CHANGE", -0.09, branch = 1 } }
})

defineFault("CYLINDER_HEAD", {
    system = systems.ENGINE, part = "cylinder_head", fitsMachine = getHasEngine, wearsByCausesOnly = true,
        causes = { primary = { "hmf" }, secondary = {} }, component = "HEAT_EXCHANGER", branches = 3, progress = 1.4,
        hints = { [2] = "cylinder_head" }
}, {
    { },
    { { "ENGINE_TORQUE_CHANGE", -0.04, branch = 1 }, { "ENGINE_HARD_START_CHANGE", 3, branch = 1 },
        { "COOLANT_LEAK_RATE", 0.08, branch = 1 }, { "COOLANT_LEAK_RATE", 0.08, branch = 2 },
        { "COOLANT_LEAK_RATE", 0.08, branch = 3 }, hint = true },
    { { "ENGINE_TORQUE_CHANGE", -0.09, branch = 1 }, { "ENGINE_HARD_START_CHANGE", 6, branch = 1 },
        { "COOLANT_LEAK_RATE", 0.25, branch = 1 }, { "COOLANT_LEAK_RATE", 0.25, branch = 2 },
        { "COOLANT_LEAK_RATE", 0.25, branch = 3 }, { "EXHAUST_UNBURNT", 0.3, branch = 1 }, hint = true },
    { { "ENGINE_TORQUE_CHANGE", -0.22, branch = 1 }, { "ENGINE_HARD_START_CHANGE", 9, branch = 1 },
        { "COOLANT_LEAK_RATE", 0.8, branch = 1 }, { "COOLANT_LEAK_RATE", 0.8, branch = 2 },
        { "COOLANT_LEAK_RATE", 0.8, branch = 3 }, { "EXHAUST_UNBURNT", 0.5, branch = 1 }, hint = true }
})

defineFault("CYLINDER_HEAD_GASKET", {
    system = systems.ENGINE, part = "cylinder_head_gasket", fitsMachine = getHasEngine,
        causes = { primary = { "hmf" }, secondary = { "sf" } }, component = "ENGINE_HEAD_GASKET", branches = 3,
        progress = 1.4, hints = { [2] = "cylinder_head_gasket" }
}, {
    { },
    { { "ENGINE_TORQUE_CHANGE", -0.04, branch = 1 }, { "ENGINE_HARD_START_CHANGE", 3, branch = 1 },
        { "COOLANT_LEAK_RATE", 0.08, branch = 1 }, { "COOLANT_LEAK_RATE", 0.08, branch = 2 },
        { "COOLANT_LEAK_RATE", 0.08, branch = 3 }, hint = true },
    { { "ENGINE_TORQUE_CHANGE", -0.09, branch = 1 }, { "ENGINE_HARD_START_CHANGE", 6, branch = 1 },
        { "COOLANT_LEAK_RATE", 0.25, branch = 1 }, { "COOLANT_LEAK_RATE", 0.25, branch = 2 },
        { "COOLANT_LEAK_RATE", 0.25, branch = 3 }, { "EXHAUST_UNBURNT", 0.3, branch = 1 }, hint = true },
    { renews = { "CYLINDER_HEAD" },
        { "ENGINE_TORQUE_CHANGE", -0.22, branch = 1 }, { "ENGINE_HARD_START_CHANGE", 9, branch = 1 },
        { "COOLANT_LEAK_RATE", 0.8, branch = 1 }, { "COOLANT_LEAK_RATE", 0.8, branch = 2 },
        { "COOLANT_LEAK_RATE", 0.8, branch = 3 }, { "EXHAUST_UNBURNT", 0.5, branch = 1 }, hint = true }
})

defineFault("MAIN_BEARINGS", {
    system = systems.ENGINE, part = "main_bearings", fitsMachine = getHasEngine,
        causes = { primary = { "hmf" }, secondary = { "sf", "mlf" } }, component = "SLEEVE_BEARING", branches = 2,
        progress = 1.4, rampSteps = RMS_Config.FLUIDS.OIL_PRESSURE.WEAR_STEPS
}, {
    { { "OIL_PRESSURE_LOSS", 0.1 } },
    { { "OIL_PRESSURE_LOSS", 0.4 } },
    { { "OIL_PRESSURE_LOSS", 1.2 }, { "ENGINE_KNOCKING_NOISE_SYMPTOM", 0.8 } },
    { { "OIL_PRESSURE_LOSS", 15 }, stopEngine({ starter = true }) }
})

defineFault("CONROD_BEARINGS", {
    system = systems.ENGINE, part = "conrod_bearings", fitsMachine = getHasEngine,
        causes = { primary = { "hmf" }, secondary = { "sf", "mlf" } }, component = "SLEEVE_BEARING", branches = 2,
        progress = 1.4, rampSteps = RMS_Config.FLUIDS.OIL_PRESSURE.WEAR_STEPS
}, {
    { { "OIL_PRESSURE_LOSS", 0.1 } },
    { { "OIL_PRESSURE_LOSS", 0.4 } },
    { { "OIL_PRESSURE_LOSS", 1.2 }, { "ENGINE_KNOCKING_NOISE_SYMPTOM", 0.8 } },
    { { "OIL_PRESSURE_LOSS", 15 }, stopEngine({ starter = true }) }
})

defineFault("OIL_PAN_GASKET_LEAK", {
    system = systems.ENGINE, part = "oil_pan_gasket", fitsMachine = getHasEngine, getCanWorsen = getIsMotorStarted,
        causes = { primary = { "hmf" }, secondary = {} }, component = "O_RING", texts = "engine_oil_leak", progress = 0.8,
        wearsUnseen = true
}, {
    { { "ENGINE_OIL_LEAK_RATE", 0.02 }, hint = true },
    { { "ENGINE_OIL_LEAK_RATE", 0.08 }, hint = true },
    { { "ENGINE_OIL_LEAK_RATE", 0.25 }, hint = true },
    { { "ENGINE_OIL_LEAK_RATE", 0.8 }, hint = true }
})

defineFault("CRANKSHAFT_SEAL_LEAK", {
    system = systems.ENGINE, part = "crankshaft_seal", fitsMachine = getHasEngine, getCanWorsen = getIsMotorStarted,
        causes = { primary = { "hmf" }, secondary = {} }, component = "MECHANICAL_SEAL", texts = "engine_oil_leak", progress = 0.8,
        wearsUnseen = true
}, {
    { { "ENGINE_OIL_LEAK_RATE", 0.02 }, hint = true },
    { { "ENGINE_OIL_LEAK_RATE", 0.08 }, hint = true },
    { { "ENGINE_OIL_LEAK_RATE", 0.25 }, hint = true },
    { { "ENGINE_OIL_LEAK_RATE", 0.8 }, hint = true }
})

defineFault("ELECTRIC_MOTOR_BEARING_WEAR", {
    system = systems.ENGINE, part = "electric_motor_bearings", fitsMachine = getIsElectricMachine,
        causes = { primary = {}, secondary = { "hmf" } }, component = "BALL_BEARING", progress = 1.2, seenBy = "measure"
}, {
    { { "ELECTRIC_MOTOR_BEARING_NOISE_SYMPTOM", 1.0 }, { "FUEL_CONSUMPTION_CHANGE", 0.03 } },
    { { "ELECTRIC_MOTOR_BEARING_NOISE_SYMPTOM", 1.5 }, { "FUEL_CONSUMPTION_CHANGE", 0.06 },
        { "ENGINE_TORQUE_CHANGE", -0.05 } },
    { { "ELECTRIC_MOTOR_BEARING_NOISE_SYMPTOM", 2.0 }, { "FUEL_CONSUMPTION_CHANGE", 0.1 },
        { "ENGINE_TORQUE_CHANGE", -0.12 }, { "ENGINE_HEAT_CHANGE", 0.1 } },
    { stopEngine(), lamps = { { db.ENGINE, color.CRITICAL }, { db.WARNING, color.CRITICAL } } }
})

defineFault("ELECTRIC_MOTOR_WINDING_FAULT", {
    system = systems.ENGINE, part = "electric_motor_windings", fitsMachine = getIsElectricMachine,
        causes = { primary = { "hmf" }, secondary = { "mlf" } }, component = "AC_MOTOR", progress = 1.3, seenBy = "measure"
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.08 }, { "ENGINE_HEAT_CHANGE", 0.05 } },
    { { "ENGINE_TORQUE_CHANGE", -0.18 }, { "FUEL_CONSUMPTION_CHANGE", 0.08 }, { "ENGINE_HEAT_CHANGE", 0.1 },
        lamps = { { db.ENGINE, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.3 }, { "FUEL_CONSUMPTION_CHANGE", 0.15 }, { "ENGINE_STALLS_ODDS", 15.0 },
        { "ENGINE_HEAT_CHANGE", 0.2 }, lamps = { { db.ENGINE, color.CRITICAL } } },
    { stopEngine(), lamps = { { db.ENGINE, color.CRITICAL }, { db.WARNING, color.CRITICAL } } }
})

defineFault("MOTOR_POSITION_SENSOR_FAULT", {
    system = systems.ENGINE, part = "motor_position_sensor", fitsMachine = getIsElectricMachine,
        causes = { primary = { "hmf" }, secondary = {} }, component = "TRANSDUCER", seenBy = "measure"
}, {
    { { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.4, duration = 300, motorLoad = 0.2 } } },
    { { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 0.6, duration = 400, motorLoad = 0.2 } },
        { "ENGINE_TORQUE_CHANGE", -0.1 }, lamps = { { db.ENGINE, color.WARNING } } },
    { { "ENGINE_HESITATION_ODDS", 0.1, { amplitude = 0.8, duration = 500, motorLoad = 0.2 } },
        { "ENGINE_TORQUE_CHANGE", -0.2 }, { "ENGINE_STALLS_ODDS", 10.0 }, lamps = { { db.ENGINE, color.CRITICAL } } },
    { stopEngine(), lamps = { { db.ENGINE, color.CRITICAL }, { db.WARNING, color.CRITICAL } } }
})

defineFault("MANUAL_GEARBOX_CLUTCH_WEAR", {
    system = systems.TRANSMISSION, part = "clutch", fitsMachine = getHasClutchPedal, getCanWorsen = getIsRolling,
        causes = { primary = { "lf" }, secondary = { "pof", "sf" } }, component = "FRICTION_CLUTCH", branches = 2,
        texts = "transmission_slip"
}, {
    { { "TRANSMISSION_SLIP_SYMPTOM", 0.2, branch = 1 },
        { "GEAR_SHIFT_FAILURE_ODDS", 0.1, { duration = 1500 }, branch = 2 },
        description = "rms_fault_transmission_slip_stage1_description",
        branchDescriptions = { "rms_fault_transmission_slip_stage1_description", "rms_fault_manual_gearbox_clutch_wear_branch2_stage1_description" } },
    { { "TRANSMISSION_SLIP_SYMPTOM", 0.4, branch = 1 }, { "FUEL_CONSUMPTION_CHANGE", 0.2, branch = 1 },
        { "GEAR_SHIFT_FAILURE_ODDS", 0.2, { duration = 1800 }, branch = 2 },
        description = "rms_fault_transmission_slip_stage2_description",
        branchDescriptions = { "rms_fault_transmission_slip_stage2_description", "rms_fault_manual_gearbox_clutch_wear_branch2_stage2_description" } },
    { { "TRANSMISSION_SLIP_SYMPTOM", 0.6, branch = 1 }, { "FUEL_CONSUMPTION_CHANGE", 0.5, branch = 1 },
        { "GEAR_SHIFT_FAILURE_ODDS", 0.5, { duration = 2200 }, branch = 2 },
        description = "rms_fault_transmission_slip_stage3_description",
        branchDescriptions = { "rms_fault_transmission_slip_stage3_description", "rms_fault_manual_gearbox_clutch_wear_branch2_stage3_description" } },
    { { "TRANSMISSION_SLIP_SYMPTOM", 1.0, { stopsWorker = true }, branch = 1 },
        { "GEAR_SHIFT_FAILURE_ODDS", 1.0, { stopsWorker = true, duration = 2200 }, branch = 2 },
        description = "rms_fault_transmission_slip_stage4_description",
        branchDescriptions = { "rms_fault_transmission_slip_stage4_description", "rms_fault_manual_gearbox_clutch_wear_branch2_stage4_description" } }
})

defineFault("MANUAL_GEARBOX_SYNCHRO_WEAR", {
    system = systems.TRANSMISSION, part = "synchronizer", fitsMachine = getHasSynchronizers,
        getCanWorsen = getIsRolling, causes = { primary = { "lf", "pof" }, secondary = { "sf" } },
        component = "FRICTION_CLUTCH", texts = "transmission_synchronizer_malfunction", progress = 1.3
}, {
    { { "GEAR_SHIFT_FAILURE_ODDS", 0.1, { duration = 1500 } },
        { "GEAR_REJECTION_ODDS", 20.0, { duration = 2000 } } },
    { { "GEAR_SHIFT_FAILURE_ODDS", 0.2, { duration = 1800 } },
        { "GEAR_REJECTION_ODDS", 10.0, { duration = 2000 } } },
    { { "GEAR_SHIFT_FAILURE_ODDS", 0.5, { duration = 2200 } },
        { "GEAR_REJECTION_ODDS", 3.0, { duration = 2000 } } },
    { { "GEAR_SHIFT_FAILURE_ODDS", 1.0, { stopsWorker = true, duration = 2200 } } }
})

defineFault("GEARBOX_BEARING_FAILURE", {
    system = systems.TRANSMISSION, part = "gearbox_bearings", fitsMachine = getHasGearbox,
        getCanWorsen = getIsRolling, causes = { primary = { "pof" }, secondary = { "sf", "hfbf" } },
        component = "ROLLER_BEARING", progress = 1.3
}, {
    { { "GEARBOX_BEARING_NOISE_SYMPTOM", 0.3 } },
    { { "GEARBOX_BEARING_NOISE_SYMPTOM", 0.8 } },
    { { "GEARBOX_BEARING_NOISE_SYMPTOM", 1.0 } },
    { { "DRIVE_LOSS_SYMPTOM", 1, { stopsWorker = true } } }
})

defineFault("POWERSHIFT_CLUTCH_FAILURE", {
    system = systems.TRANSMISSION, part = "powershift_clutches", fitsMachine = isPowershiftClutchBreakdownApplicable,
        getCanWorsen = getIsRolling, causes = { primary = {}, secondary = { "pof", "sf", "ctf", "hfbf" } },
        component = "POWERSHIFT_REPLACEMENT_BUDGET", branches = 2, progress = 1.1, seenBy = "event"
}, {
    { { "TRANSMISSION_SLIP_SYMPTOM", 0.2, branch = 1 },
        { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.2, branch = 2 } },
    { { "TRANSMISSION_SLIP_SYMPTOM", 0.4, branch = 1 },
        { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.5, branch = 2 },
        lamps = { { db.GEARBOX, color.WARNING } } },
    { { "TRANSMISSION_SLIP_SYMPTOM", 0.6, branch = 1 },
        { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.99, branch = 2 },
        lamps = { { db.GEARBOX, color.CRITICAL } } },
    { { "TRANSMISSION_SLIP_SYMPTOM", 1.0, { stopsWorker = true }, branch = 1 },
        { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 1.0, { stopsWorker = true }, branch = 2 },
        { "DRIVE_LOSS_SYMPTOM", 1, { stopsWorker = true } }, lamps = { { db.GEARBOX, color.CRITICAL } } }
})

defineFault("POWERSHIFT_REVERSER_FAILURE", {
    system = systems.TRANSMISSION, part = "powershift_reverser", fitsMachine = isPowershiftClutchBreakdownApplicable,
        getCanWorsen = getIsRolling, causes = { primary = {}, secondary = { "pof", "sf", "ctf", "hfbf" } },
        component = "POWERSHIFT_REPLACEMENT_BUDGET", branches = 2, progress = 1.1, seenBy = "event"
}, {
    { { "TRANSMISSION_SLIP_SYMPTOM", 0.2, branch = 1 },
        { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.2, branch = 2 } },
    { { "TRANSMISSION_SLIP_SYMPTOM", 0.4, branch = 1 },
        { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.5, branch = 2 },
        lamps = { { db.GEARBOX, color.WARNING } } },
    { { "TRANSMISSION_SLIP_SYMPTOM", 0.6, branch = 1 },
        { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.99, branch = 2 },
        lamps = { { db.GEARBOX, color.CRITICAL } } },
    { { "TRANSMISSION_SLIP_SYMPTOM", 1.0, { stopsWorker = true }, branch = 1 },
        { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 1.0, { stopsWorker = true }, branch = 2 },
        { "DRIVE_LOSS_SYMPTOM", 1, { stopsWorker = true } }, lamps = { { db.GEARBOX, color.CRITICAL } } }
})

defineFault("TRANSMISSION_CONTROL_FAILURE", {
    system = systems.TRANSMISSION, part = "transmission_control", fitsMachine = isPowershiftBreakdownApplicable,
        getCanWorsen = getIsRolling, causes = { primary = {}, secondary = { "pof", "sf", "ctf", "hfbf" } },
        component = "POWERSHIFT_REPLACEMENT_BUDGET", branches = 2, progress = 1.1, seenBy = "event"
}, {
    { { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.2, branch = 1 },
        { "GEAR_SHIFT_FAILURE_ODDS", 0.1, { duration = 1500, groups = true }, branch = 2 } },
    { { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.5, branch = 1 },
        { "GEAR_SHIFT_FAILURE_ODDS", 0.2, { duration = 1800, groups = true }, branch = 2 },
        lamps = { { db.GEARBOX, color.WARNING } } },
    { { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.99, branch = 1 },
        { "GEAR_SHIFT_FAILURE_ODDS", 0.5, { duration = 2200, groups = true }, branch = 2 },
        lamps = { { db.GEARBOX, color.CRITICAL } } },
    { { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 1.0, { stopsWorker = true }, branch = 1 },
        { "GEAR_SHIFT_FAILURE_ODDS", 1.0, { stopsWorker = true, duration = 2200, groups = true }, branch = 2 },
        lamps = { { db.GEARBOX, color.CRITICAL } } }
})

defineFault("TRANSMISSION_SENSOR_FAILURE", {
    system = systems.TRANSMISSION, part = "transmission_sensors", fitsMachine = getHasShiftSensors,
        getCanWorsen = getIsRolling, causes = { primary = { "hotf" }, secondary = { "ctf" } }, component = "TRANSDUCER",
        branches = 2, seenBy = "measure"
}, {
    { { "GEAR_SHIFT_FAILURE_ODDS", 0.2, { duration = 1800, groups = true }, branch = 1 },
        { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.5, branch = 2 },
        severity = MODERATE, lamps = { { db.GEARBOX, color.WARNING } } },
    { { "GEAR_SHIFT_FAILURE_ODDS", 0.5, { duration = 2200, groups = true }, branch = 1 },
        { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.99, branch = 2 },
        severity = CRITICAL, lamps = { { db.GEARBOX, color.CRITICAL } } }
})

defineFault("CVT_SENSOR_FAILURE", {
    system = systems.TRANSMISSION, part = "transmission_sensors", fitsMachine = isVariatorSensorApplicable,
        getCanWorsen = getIsRolling, causes = { primary = { "hotf" }, secondary = { "ctf" } }, component = "TRANSDUCER",
        branches = 2, seenBy = "measure"
}, {
    { { "CVT_MAX_RATIO_CHANGE", 0.4 }, severity = MODERATE, lamps = { { db.GEARBOX, color.WARNING } } },
    { { "CVT_MAX_RATIO_CHANGE", 0.8 }, severity = CRITICAL, lamps = { { db.GEARBOX, color.CRITICAL } } }
})

defineFault("TRANSMISSION_PUMP_MALFUNCTION", {
    system = systems.TRANSMISSION, part = "transmission_pump", fitsMachine = getHasTransmissionPump,
        getCanWorsen = getIsRolling, causes = { primary = {}, secondary = { "pof", "sf", "ctf", "hfbf" } },
        component = "POWERSHIFT_REPLACEMENT_BUDGET", progress = 1.1, seenBy = "measure"
}, {
    { { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.2 },
        { "CVT_PRESSURE_DROP_ODDS", 2.0, { duration = 200 } },
        { "TRANSMISSION_PUMP_NOISE_SYMPTOM", 0.3 } },
    { { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.5 },
        { "CVT_PRESSURE_DROP_ODDS", 1.0, { duration = 250 } },
        { "TRANSMISSION_PUMP_NOISE_SYMPTOM", 0.5 }, lamps = { { db.GEARBOX, color.WARNING } } },
    { { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 0.99 },
        { "CVT_PRESSURE_DROP_ODDS", 0.5, { duration = 300 } },
        { "TRANSMISSION_PUMP_NOISE_SYMPTOM", 0.8 }, lamps = { { db.GEARBOX, color.CRITICAL } } },
    { { "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM", 1.0, { stopsWorker = true } },
        { "CVT_PRESSURE_DROP_ODDS", 0.1, { duration = 300 } },
        { "DRIVE_LOSS_SYMPTOM", 1, { stopsWorker = true } }, { "TRANSMISSION_PUMP_NOISE_SYMPTOM", 1.0 },
        lamps = { { db.GEARBOX, color.CRITICAL } } }
})

defineFault("HYDROSTATIC_UNIT_MALFUNCTION", {
    system = systems.TRANSMISSION, part = "hydrostatic_unit", fitsMachine = isVariatorBreakdownApplicable,
        getCanWorsen = getIsRolling, causes = { primary = { "lf" }, secondary = { "hotf", "pof" } },
        component = "CVT_REPLACEMENT_BUDGET", progress = 1.2, seenBy = "event"
}, {
    { { "CVT_SLIP_SYMPTOM", 0.1 }, { "TRANSMISSION_HEAT_CHANGE", 0.05 }, { "CVT_MAX_RATIO_CHANGE", 0.3 },
        { "HYDROSTATIC_WHINE_NOISE_SYMPTOM", 0.3 } },
    { { "CVT_SLIP_SYMPTOM", 0.2 }, { "FUEL_CONSUMPTION_CHANGE", 0.2 }, { "TRANSMISSION_HEAT_CHANGE", 0.1 },
        { "CVT_MAX_RATIO_CHANGE", 0.4 }, { "HYDROSTATIC_WHINE_NOISE_SYMPTOM", 0.5 },
        lamps = { { db.GEARBOX, color.WARNING } } },
    { { "CVT_SLIP_SYMPTOM", 0.5 }, { "FUEL_CONSUMPTION_CHANGE", 0.25 }, { "TRANSMISSION_HEAT_CHANGE", 0.15 },
        { "CVT_MAX_RATIO_CHANGE", 0.5 }, { "HYDROSTATIC_WHINE_NOISE_SYMPTOM", 0.8 },
        lamps = { { db.GEARBOX, color.CRITICAL } } },
    { { "CVT_SLIP_SYMPTOM", 1.0, { stopsWorker = true } }, { "CVT_MAX_RATIO_CHANGE", 0.8 },
        { "DRIVE_LOSS_SYMPTOM", 1, { stopsWorker = true } }, { "HYDROSTATIC_WHINE_NOISE_SYMPTOM", 1.0 },
        lamps = { { db.GEARBOX, color.CRITICAL } } }
})

defineFault("CVT_HYDRAULIC_RATIO_VALVE_WEAR", {
    system = systems.TRANSMISSION, part = "cvt_hydraulic_control_valve", fitsMachine = isVariatorBreakdownApplicable,
        getCanWorsen = getIsRolling, causes = { primary = { "hotf" }, secondary = { "ctf", "sf", "hfbf" } },
        component = "CVT_REPLACEMENT_BUDGET", texts = "hydraulic_control_valve_malfunction", progress = 1.1, seenBy = "event"
}, {
    { { "CVT_PRESSURE_DROP_ODDS", 2.0, { duration = 200 } },
        { "ENGINE_TORQUE_CHANGE", -0.05 }, { "CVT_MAX_RATIO_CHANGE", 0.3 } },
    { { "CVT_PRESSURE_DROP_ODDS", 1.0, { duration = 250 } },
        { "ENGINE_TORQUE_CHANGE", -0.1 }, { "TRANSMISSION_HEAT_CHANGE", 0.05 }, { "CVT_MAX_RATIO_CHANGE", 0.4 },
        lamps = { { db.GEARBOX, color.WARNING } } },
    { { "CVT_PRESSURE_DROP_ODDS", 0.5, { duration = 300 } },
        { "ENGINE_TORQUE_CHANGE", -0.2 }, { "TRANSMISSION_HEAT_CHANGE", 0.1 }, { "CVT_MAX_RATIO_CHANGE", 0.5 },
        lamps = { { db.GEARBOX, color.CRITICAL } } },
    { { "CVT_MAX_RATIO_CHANGE", 0.8 }, { "TRANSMISSION_HEAT_CHANGE", 0.15 }, { "ENGINE_TORQUE_CHANGE", -0.3 },
        { "CVT_PRESSURE_DROP_ODDS", 0.1, { duration = 300 } },
        { "ENGINE_LIMP_SYMPTOM", -0.2, { stopsWorker = true } },
        lamps = { { db.GEARBOX, color.CRITICAL } } }
})

defineFault("TRANSMISSION_OIL_LEAK", {
    system = systems.TRANSMISSION, part = "transmission_seal", fitsMachine = always, getCanWorsen = getIsMotorStarted,
        causes = { primary = { "hotf", "ctf" }, secondary = {} }, component = "O_RING", progress = 0.8
}, {
    { { "TRANSMISSION_OIL_LEAK_RATE", 0.02 }, hint = true },
    { { "TRANSMISSION_OIL_LEAK_RATE", 0.08 }, hint = true },
    { { "TRANSMISSION_OIL_LEAK_RATE", 0.25 }, hint = true },
    { { "TRANSMISSION_OIL_LEAK_RATE", 0.8 }, hint = true }
})

defineFault("TRANSMISSION_OIL_COOLER_MALFUNCTION", {
    system = systems.TRANSMISSION, part = "transmission_oil_cooler", fitsMachine = isVariatorBreakdownApplicable,
        getCanWorsen = getIsMotorStarted, causes = { primary = {}, secondary = {} }, component = "CONTROL_VALVE",
        progress = 1.3
}, {
    { { "TRANSMISSION_HEAT_CHANGE", 0.05 } },
    { { "TRANSMISSION_HEAT_CHANGE", 0.1 } },
    { { "TRANSMISSION_HEAT_CHANGE", 0.15 } },
    { { "TRANSMISSION_HEAT_CHANGE", 0.2 } }
})

defineFault("TRANSMISSION_FILTER_CLOGGING", {
    system = systems.TRANSMISSION, part = "transmission_filter", fitsMachine = isTransmissionFilterApplicable
}, {
    { durationShare = 0, lamps = { { db.TRANSMISSION, color.WARNING } } },
    { durationShare = 0, lamps = { { db.TRANSMISSION, color.WARNING } } },
    { durationShare = 0, lamps = { { db.TRANSMISSION, color.CRITICAL } } },
    { lamps = { { db.TRANSMISSION, color.CRITICAL } } }
})

defineFault("REAR_BEVEL_GEAR_FAILURE", {
    system = systems.TRANSMISSION, part = "rear_bevel_gear", fitsMachine = isWheelDifferentialBreakdownApplicable,
        causes = { primary = { "pof" }, secondary = { "sf", "hfbf" } }, component = "GEAR", progress = 1.2
}, {
    { { "GEAR_WHINE_NOISE_SYMPTOM", 0.3 } },
    { { "GEAR_WHINE_NOISE_SYMPTOM", 0.8 } },
    { { "GEAR_WHINE_NOISE_SYMPTOM", 1.0 } },
    { { "DRIVE_LOSS_SYMPTOM", 1, { stopsWorker = true } } }
})

defineFault("FINAL_DRIVE_FAILURE", {
    system = systems.TRANSMISSION, part = "final_drives", fitsMachine = isWheelDifferentialBreakdownApplicable,
        causes = { primary = { "pof" }, secondary = { "sf", "hfbf" } }, component = "GEAR", progress = 1.2
}, {
    { { "GEAR_WHINE_NOISE_SYMPTOM", 0.3 } },
    { { "GEAR_WHINE_NOISE_SYMPTOM", 0.8 } },
    { { "GEAR_WHINE_NOISE_SYMPTOM", 1.0 } },
    { { "DRIVE_LOSS_SYMPTOM", 1, { stopsWorker = true } } }
})

defineFault("DIFFERENTIAL_FAILURE", {
    system = systems.TRANSMISSION, part = "differential", fitsMachine = isWheelDifferentialBreakdownApplicable,
        causes = { primary = { "pof" }, secondary = { "sf", "hfbf" } }, component = "GEAR", progress = 1.2
}, {
    { { "GEAR_WHINE_NOISE_SYMPTOM", 0.3 } },
    { { "GEAR_WHINE_NOISE_SYMPTOM", 0.8 } },
    { { "GEAR_WHINE_NOISE_SYMPTOM", 1.0 } },
    { { "DRIVE_LOSS_SYMPTOM", 1, { stopsWorker = true } } }
})

defineFault("FRONT_AXLE_SHAFT_WEAR", {
    system = systems.TRANSMISSION, part = "front_axle_shaft", fitsMachine = getHasFrontDrive,
        getCanWorsen = getIsRolling, causes = { primary = { "pof", "dwf" }, secondary = { "sf" } },
        component = "COUPLING", progress = 1.2
}, {
    { { "FRONT_AXLE_SHAFT_NOISE_SYMPTOM", 0.3 }, serviced = true },
    { { "FRONT_AXLE_SHAFT_NOISE_SYMPTOM", 0.5 }, serviced = true },
    { { "FRONT_AXLE_SHAFT_NOISE_SYMPTOM", 0.8 }, serviced = true },
    { { "FOUR_WD_ENGAGE_FAILURE", 1 }, hint = true }
})

defineFault("AXLE_BEARING_WEAR", {
    system = systems.TRANSMISSION, part = "axle_bearings", fitsMachine = isWheelDifferentialBreakdownApplicable,
        causes = { primary = { "pof" }, secondary = { "sf", "hfbf" } }, component = "ROLLER_BEARING",
        progress = 1.2
}, {
    { { "GEAR_WHINE_NOISE_SYMPTOM", 0.3 }, serviced = true },
    { { "GEAR_WHINE_NOISE_SYMPTOM", 0.5 }, serviced = true },
    { { "GEAR_WHINE_NOISE_SYMPTOM", 0.8 }, serviced = true },
    { { "DRIVE_LOSS_SYMPTOM", 1, { stopsWorker = true } }, serviced = true }
})

defineFault("DIFF_LOCK_CONTROL_FAILURE", {
    system = systems.TRANSMISSION, part = "diff_lock_control", fitsMachine = getHasDrivetrain,
        causes = { primary = { "hotf" }, secondary = { "ctf", "sf", "hfbf" } }, component = "SOLENOID_VALVE", branches = 2,
        seenBy = "measure"
}, {
    { { "DIFF_LOCK_ENGAGE_FAILURE", 1, branch = 1 }, { "DIFF_LOCK_STUCK_ENGAGED", 1, branch = 2 }, severity = MAJOR,
        lamps = { { db.DIFF_LOCK, color.CRITICAL } } }
})

defineFault("FOUR_WD_CONTROL_FAILURE", {
    system = systems.TRANSMISSION, part = "four_wd_control", fitsMachine = getHasFrontDrive,
        causes = { primary = { "hotf" }, secondary = { "ctf", "sf", "hfbf" } }, component = "SOLENOID_VALVE", branches = 2,
        seenBy = "measure"
}, {
    { { "FOUR_WD_ENGAGE_FAILURE", 1, branch = 1 }, { "FOUR_WD_STUCK_ENGAGED", 1, branch = 2 }, severity = MAJOR,
        lamps = { { db.FRONT_DRIVE, color.CRITICAL } } }
})

defineFault("REDUCER_GEAR_WEAR", {
    system = systems.TRANSMISSION, part = "reducer", fitsMachine = isReducerBreakdownApplicable,
        causes = { primary = { "pof" }, secondary = { "sf", "hfbf" } }, component = "GEAR", progress = 1.2
}, {
    { { "GEAR_WHINE_NOISE_SYMPTOM", 1.0 } },
    { { "GEAR_WHINE_NOISE_SYMPTOM", 1.5 }, { "FUEL_CONSUMPTION_CHANGE", 0.05 }, { "TRANSMISSION_HEAT_CHANGE", 0.05 } },
    { { "GEAR_WHINE_NOISE_SYMPTOM", 2.0 }, { "FUEL_CONSUMPTION_CHANGE", 0.1 }, { "ENGINE_TORQUE_CHANGE", -0.1 },
        { "TRANSMISSION_HEAT_CHANGE", 0.15 } },
    { { "DRIVE_LOSS_SYMPTOM", 1, { stopsWorker = true } } }
})

defineFault("CVT_ADDON_DAMAGE", {
    system = systems.TRANSMISSION, part = "cvt", fitsMachine = hasAddonGearbox, getCanWorsen = never, isCanQuickFix = false,
        progress = 1.4
}, {
    { },
    { lamps = { { db.GEARBOX, color.WARNING } } },
    { lamps = { { db.GEARBOX, color.CRITICAL } } },
    { { "CVT_SLIP_SYMPTOM", 1.0, { stopsWorker = true } }, lamps = { { db.GEARBOX, color.CRITICAL } } }
})

defineFault("HYDRAULIC_PUMP_WEAR", {
    system = systems.HYDRAULICS, part = "hydraulic_pump", fitsMachine = isHydraulicBreakdownApplicable,
        getCanWorsen = getWearsWhileFlowing("HYDRAULIC_PUMP_WEAR"),
        causes = { primary = { "cof", "hof", "sf" }, secondary = { "hfbf" } }, component = "CENTRIFUGAL_PUMP",
        branches = 2, progress = 1.1, seenBy = "measure"
}, {
    { { "HYDRAULIC_SPEED_CHANGE", -0.15, branch = 1 },
        { "HYDRAULIC_SPEED_CHANGE", -1.0, { stopsWorker = true }, branch = 2 },
        { "HYDRAULIC_PUMP_NOISE_SYMPTOM", 0.3, branch = 1 },
        description = "rms_fault_hydraulic_pump_wear_stage1_description",
        lamps = { { db.WARNING, color.CRITICAL, getIsMotorStarted, getIsMotorStopped, branch = 2 } },
        branchDescriptions = { "rms_fault_hydraulic_pump_wear_stage1_description", "rms_fault_hydraulic_pump_wear_branch2_stage1_description" } },
    { { "HYDRAULIC_SPEED_CHANGE", -0.3, branch = 1 },
        { "HYDRAULIC_SPEED_CHANGE", -1.0, { stopsWorker = true }, branch = 2 },
        { "HYDRAULIC_PUMP_NOISE_SYMPTOM", 0.5, branch = 1 },
        description = "rms_fault_hydraulic_pump_wear_stage2_description",
        lamps = { { db.WARNING, color.CRITICAL, getIsMotorStarted, getIsMotorStopped, branch = 2 } },
        branchDescriptions = { "rms_fault_hydraulic_pump_wear_stage2_description", "rms_fault_hydraulic_pump_wear_branch2_stage1_description" } },
    { { "HYDRAULIC_SPEED_CHANGE", -0.75, branch = 1 },
        { "HYDRAULIC_SPEED_CHANGE", -1.0, { stopsWorker = true }, branch = 2 },
        { "HYDRAULIC_PUMP_NOISE_SYMPTOM", 0.8, branch = 1 },
        description = "rms_fault_hydraulic_pump_wear_stage3_description",
        lamps = { { db.WARNING, color.CRITICAL, getIsMotorStarted, getIsMotorStopped, branch = 2 } },
        branchDescriptions = { "rms_fault_hydraulic_pump_wear_stage3_description", "rms_fault_hydraulic_pump_wear_branch2_stage1_description" } },
    { { "HYDRAULIC_SPEED_CHANGE", -1.0, { stopsWorker = true }, branch = 1 },
        { "HYDRAULIC_SPEED_CHANGE", -1.0, { stopsWorker = true }, branch = 2 },
        { "HYDRAULIC_PUMP_NOISE_SYMPTOM", 1.0, branch = 1 },
        description = "rms_fault_hydraulic_pump_wear_stage4_description",
        lamps = { { db.WARNING, color.CRITICAL, getIsMotorStarted, getIsMotorStopped } },
        branchDescriptions = { "rms_fault_hydraulic_pump_wear_stage4_description", "rms_fault_hydraulic_pump_wear_branch2_stage1_description" } }
})

defineFault("HYDRAULIC_SPOOL_VALVE_MALFUNCTION", {
    system = systems.HYDRAULICS, part = "hydraulic_spool_valve", fitsMachine = isHydraulicActuatorBreakdownApplicable,
        getCanWorsen = getWearsWhileFlowing("HYDRAULIC_SPOOL_VALVE_MALFUNCTION"),
        causes = { primary = { "of", "sf" }, secondary = { "hfbf" } }, component = "CONTROL_VALVE", branches = 2,
        texts = "hydraulic_spool_valve", progress = 1.1, seenBy = "event"
}, {
    { { "HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM", -0.1, branch = 1 },
        { "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM", 1, branch = 2 },
        description = "rms_fault_hydraulic_spool_valve_stage1_description",
        branchDescriptions = { "rms_fault_hydraulic_spool_valve_stage1_description", "rms_fault_hydraulic_spool_valve_malfunction_branch2_stage1_description" } },
    { { "HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM", -0.2, branch = 1 },
        { "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM", 1, branch = 2 },
        description = "rms_fault_hydraulic_spool_valve_stage2_description", lamps = { { db.WARNING, color.WARNING } },
        branchDescriptions = { "rms_fault_hydraulic_spool_valve_stage2_description", "rms_fault_hydraulic_spool_valve_malfunction_branch2_stage1_description" } },
    { { "HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM", -0.35, branch = 1 },
        { "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM", 1, branch = 2 },
        description = "rms_fault_hydraulic_spool_valve_stage3_description", lamps = { { db.WARNING, color.CRITICAL } },
        branchDescriptions = { "rms_fault_hydraulic_spool_valve_stage3_description", "rms_fault_hydraulic_spool_valve_malfunction_branch2_stage1_description" } },
    { { "HYDRAULIC_FUNCTION_ERRATIC_SYMPTOM", -0.5, branch = 1 },
        { "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM", 1, branch = 2 },
        description = "rms_fault_hydraulic_spool_valve_stage4_description", lamps = { { db.WARNING, color.CRITICAL } },
        branchDescriptions = { "rms_fault_hydraulic_spool_valve_stage4_description", "rms_fault_hydraulic_spool_valve_malfunction_branch2_stage1_description" } }
})

defineFault("ARMREST_LEVER_FAILURE", {
    system = systems.HYDRAULICS, part = "armrest_lever_sensor", fitsMachine = isArmrestLeverApplicable,
        causes = { primary = {}, secondary = {} }, component = "TRANSDUCER", seenBy = "measure"
}, {
    { { "ARMREST_FUNCTION_BLOCKED", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("LIFT_VALVE_FAILURE", {
    system = systems.HYDRAULICS, part = "lift_valve", fitsMachine = isHitchLiftBreakdownApplicable,
        getNameVariant = getLiftVariant, variantParts = { header = "header_lift_valve" },
        causes = { primary = { "of", "sf" }, secondary = { "hfbf" } }, component = "SOLENOID_VALVE", branches = 2,
        seenBy = "measure"
}, {
    { { "HYDRAULIC_HOLD_DRIFT_SYMPTOM", 0.05, branch = 1 },
        { "LIFT_CONTROL_FAILURE", 1, branch = 2 }, severity = MAJOR, lamps = { { db.WARNING, color.CRITICAL } } }
})

defineFault("LIFT_POSITION_SENSOR_FAILURE", {
    system = systems.HYDRAULICS, part = "lift_position_sensor", fitsMachine = getHasLiftSensor,
        getNameVariant = getLiftVariant, variantParts = { header = "header_height_sensor" },
        causes = { primary = {}, secondary = {} }, component = "TRANSDUCER", seenBy = "measure"
}, {
    { { "HYDRAULIC_HOLD_DRIFT_SYMPTOM", 0.05 }, severity = MAJOR,
        lamps = { { db.WARNING, color.CRITICAL } } }
})

defineFault("LOADER_CONTROL_FAILURE", {
    system = systems.HYDRAULICS, part = "loader_control", fitsMachine = isFrontLoaderPivotBreakdownApplicable,
        getCanWorsen = getIsMotorStarted, getNameVariant = getLoaderVariant,
        variantParts = { arm = "milling_arm_control", blade = "blade_arm_control", boom = "boom_control", mast = "mast_control" },
        causes = { primary = { "of" }, secondary = { "vf" } }, component = "ELECTRO_MECHANICAL", progress = 1.1,
        seenBy = "measure"
}, {
    { { "LOADER_CONTROL_SYMPTOM", -0.25 } },
    { { "LOADER_CONTROL_SYMPTOM", -0.5 }, lamps = { { db.WARNING, color.WARNING } } },
    { { "LOADER_CONTROL_SYMPTOM", -0.75 }, lamps = { { db.WARNING, color.CRITICAL } } },
    { { "LOADER_CONTROL_SYMPTOM", -1 }, lamps = { { db.WARNING, color.CRITICAL } } }
})

defineFault("HYDRAULIC_CYLINDER_SEAL_WEAR", {
    system = systems.HYDRAULICS, part = "hydraulic_cylinder", fitsMachine = isHydraulicLiftBreakdownApplicable,
        getCanWorsen = getIsLiftWorking, causes = { primary = { "hlf", "of", "vf" }, secondary = { "hfbf" } },
        component = "O_RING", branches = 2, progress = 0.6, hints = { [2] = "hydraulic_cylinder_leak_rod_seal" }
}, {
    { { "HYDRAULIC_HOLD_DRIFT_SYMPTOM", 0.01, branch = 1 },
        { "HYDRAULIC_FLUID_LEAK_RATE", 0.02, branch = 2 },
        description = "rms_fault_hydraulic_cylinder_seal_wear_stage1_description",
        branchDescriptions = { "rms_fault_hydraulic_cylinder_seal_wear_stage1_description", "rms_fault_hydraulic_cylinder_seal_wear_branch2_stage1_description" }, hint = true },
    { { "HYDRAULIC_HOLD_DRIFT_SYMPTOM", 0.03, branch = 1 },
        { "HYDRAULIC_FLUID_LEAK_RATE", 0.08, branch = 2 },
        description = "rms_fault_hydraulic_cylinder_seal_wear_stage2_description",
        branchDescriptions = { "rms_fault_hydraulic_cylinder_seal_wear_stage2_description", "rms_fault_hydraulic_cylinder_seal_wear_branch2_stage2_description" }, hint = true },
    { { "HYDRAULIC_HOLD_DRIFT_SYMPTOM", 0.05, branch = 1 },
        { "HYDRAULIC_FLUID_LEAK_RATE", 0.25, branch = 2 },
        description = "rms_fault_hydraulic_cylinder_seal_wear_stage3_description",
        branchDescriptions = { "rms_fault_hydraulic_cylinder_seal_wear_stage3_description", "rms_fault_hydraulic_cylinder_seal_wear_branch2_stage3_description" }, hint = true },
    { { "HYDRAULIC_HOLD_DRIFT_SYMPTOM", 1.0, branch = 1 },
        { "HYDRAULIC_FLUID_LEAK_RATE", 0.8, branch = 2 },
        description = "rms_fault_hydraulic_cylinder_seal_wear_stage4_description",
        branchDescriptions = { "rms_fault_hydraulic_cylinder_seal_wear_stage4_description", "rms_fault_hydraulic_cylinder_seal_wear_branch2_stage4_description" }, hint = true }
})

defineFault("HYDRAULIC_QUICK_COUPLER_FAILURE", {
    system = systems.HYDRAULICS, part = "hydraulic_quick_couplers",
        fitsMachine = isHydraulicActuatorBreakdownApplicable,
        getCanWorsen = getWearsWhileFlowing("HYDRAULIC_QUICK_COUPLER_FAILURE"),
        causes = { primary = { "hlf", "vf" }, secondary = {} }, component = "O_RING", branches = 2, progress = 0.8,
        hints = { [1] = "hydraulic_quick_coupler_leak" }
}, {
    { { "HYDRAULIC_FLUID_LEAK_RATE", 0.02, branch = 1 }, { "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM", 1, branch = 2 }, hint = true },
    { { "HYDRAULIC_FLUID_LEAK_RATE", 0.08, branch = 1 }, { "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM", 1, branch = 2 },
        branchDescriptions = { "rms_fault_hydraulic_quick_coupler_failure_branch1_stage2_description", "rms_fault_hydraulic_quick_coupler_failure_branch2_stage1_description" }, hint = true },
    { { "HYDRAULIC_FLUID_LEAK_RATE", 0.25, branch = 1 }, { "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM", 1, branch = 2 },
        branchDescriptions = { "rms_fault_hydraulic_quick_coupler_failure_branch1_stage3_description", "rms_fault_hydraulic_quick_coupler_failure_branch2_stage1_description" }, hint = true },
    { { "HYDRAULIC_FLUID_LEAK_RATE", 0.8, branch = 1 }, { "HYDRAULIC_FUNCTION_BLOCKED_SYMPTOM", 1, branch = 2 },
        branchDescriptions = { "rms_fault_hydraulic_quick_coupler_failure_branch1_stage4_description", "rms_fault_hydraulic_quick_coupler_failure_branch2_stage1_description" }, hint = true }
})

defineFault("HYDRAULIC_HOSE_EXTERNAL_LEAK", {
    system = systems.HYDRAULICS, part = "hydraulic_hose", fitsMachine = isHydraulicHoseBreakdownApplicable,
        getCanWorsen = getIsHydraulicsWorking, causes = { primary = { "hlf", "vf" }, secondary = {} },
        component = "RUBBER_DIAPHRAGM", progress = 0.8
}, {
    { { "HYDRAULIC_SPEED_CHANGE", -0.05 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.02 }, hint = true },
    { { "HYDRAULIC_SPEED_CHANGE", -0.1 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.08 }, hint = true },
    { { "HYDRAULIC_SPEED_CHANGE", -0.2 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.25 }, hint = true },
    { { "HYDRAULIC_SPEED_CHANGE", -0.35 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.8 }, { "HOSE_BURST_NOISE_SYMPTOM", 1.0 },
        hint = true }
})

defineFault("HYDRAULIC_FILTER_CLOGGING", {
    system = systems.HYDRAULICS, part = "hydraulic_filter", fitsMachine = isHydraulicBreakdownApplicable
}, {
    { { "HYDRAULIC_SPEED_CHANGE", -0.1 }, durationShare = 0 },
    { { "HYDRAULIC_SPEED_CHANGE", -0.25 }, durationShare = 0, lamps = { { db.WARNING, color.WARNING } } },
    { { "HYDRAULIC_SPEED_CHANGE", -0.45 }, durationShare = 0, lamps = { { db.WARNING, color.CRITICAL } } },
    { { "HYDRAULIC_SPEED_CHANGE", -0.7 }, lamps = { { db.WARNING, color.CRITICAL } } }
})

defineFault("HYDRAULIC_OIL_COOLER_MALFUNCTION", {
    system = systems.HYDRAULICS, part = "hydraulic_oil_cooler", fitsMachine = isHydraulicBreakdownApplicable,
        getCanWorsen = getIsHydraulicsWorking, causes = { primary = { "hof", "sf", "of" }, secondary = { "vf" } },
        component = "HEAT_EXCHANGER", branches = 2, progress = 0.9, hints = { [2] = "hydraulic_oil_cooler_leak" }
}, {
    { { "HYDRAULIC_HEAT_CHANGE", 0.05, branch = 1 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.02, branch = 2 },
        description = "rms_fault_hydraulic_oil_cooler_malfunction_stage1_description",
        branchDescriptions = { "rms_fault_hydraulic_oil_cooler_malfunction_stage1_description", "rms_fault_hydraulic_oil_cooler_malfunction_branch2_stage1_description" }, hint = true },
    { { "HYDRAULIC_HEAT_CHANGE", 0.1, branch = 1 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.08, branch = 2 },
        description = "rms_fault_hydraulic_oil_cooler_malfunction_stage2_description",
        branchDescriptions = { "rms_fault_hydraulic_oil_cooler_malfunction_stage2_description", "rms_fault_hydraulic_oil_cooler_malfunction_branch2_stage2_description" }, hint = true },
    { { "HYDRAULIC_HEAT_CHANGE", 0.15, branch = 1 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.25, branch = 2 },
        description = "rms_fault_hydraulic_oil_cooler_malfunction_stage3_description",
        branchDescriptions = { "rms_fault_hydraulic_oil_cooler_malfunction_stage3_description", "rms_fault_hydraulic_oil_cooler_malfunction_branch2_stage3_description" }, hint = true },
    { { "HYDRAULIC_HEAT_CHANGE", 0.2, branch = 1 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.8, branch = 2 },
        description = "rms_fault_hydraulic_oil_cooler_malfunction_stage4_description",
        branchDescriptions = { "rms_fault_hydraulic_oil_cooler_malfunction_stage4_description", "rms_fault_hydraulic_oil_cooler_malfunction_branch2_stage4_description" }, hint = true }
})

defineFault("PTO_CLUTCH_WEAR", {
    system = systems.PTO, part = "pto_clutch", fitsMachine = isPtoBreakdownApplicable, getCanWorsen = getIsPtoTurning,
        causes = { primary = { "plf", "pef" }, secondary = { "sf" } }, component = "FRICTION_CLUTCH", branches = 2,
        seenBy = "event"
}, {
    { { "PTO_AUTO_DISENGAGE_ODDS", 40, branch = 1 }, { "PTO_CLUTCH_SLIP_SYMPTOM", 0.2, branch = 1 },
        description = "rms_fault_pto_clutch_wear_stage1_description",
        lamps = { { db.PTO, color.WARNING, branch = 1 } }, serviced = 2,
        branchDescriptions = { "rms_fault_pto_clutch_wear_stage1_description", "rms_fault_pto_clutch_wear_branch2_stage1_description" } },
    { { "PTO_AUTO_DISENGAGE_ODDS", 20, branch = 1 }, { "PTO_CLUTCH_SLIP_SYMPTOM", 0.4, branch = 1 },
        description = "rms_fault_pto_clutch_wear_stage2_description",
        lamps = { { db.PTO, color.WARNING, branch = 1 } }, serviced = 2,
        branchDescriptions = { "rms_fault_pto_clutch_wear_stage2_description", "rms_fault_pto_clutch_wear_branch2_stage2_description" } },
    { { "PTO_AUTO_DISENGAGE_ODDS", 10, branch = 1 }, { "PTO_CLUTCH_SLIP_SYMPTOM", 0.6, branch = 1 },
        { "PTO_STUCK_ENGAGED_ODDS", 0.5, branch = 2 },
        description = "rms_fault_pto_clutch_wear_stage3_description", lamps = { { db.PTO, color.CRITICAL } },
        branchDescriptions = { "rms_fault_pto_clutch_wear_stage3_description", "rms_fault_pto_clutch_wear_branch2_stage3_description" } },
    { { "PTO_FAILURE_SYMPTOM", 1.0, { stopsWorker = true }, branch = 1 },
        { "PTO_STUCK_ENGAGED_ODDS", 1.0, { stopsWorker = true }, branch = 2 },
        description = "rms_fault_pto_clutch_wear_stage4_description", lamps = { { db.PTO, color.CRITICAL } },
        branchDescriptions = { "rms_fault_pto_clutch_wear_stage4_description", "rms_fault_pto_clutch_wear_branch2_stage4_description" } }
})

defineFault("PTO_OUTPUT_BEARING_WEAR", {
    system = systems.PTO, part = "pto_output_bearing", fitsMachine = isPtoBreakdownApplicable,
        getCanWorsen = getIsPtoTurning, causes = { primary = { "plf", "sf" }, secondary = { "pef" } },
        component = "PTO_OUTPUT_SHARED_BUDGET", progress = 1.2
}, {
    { { "PTO_BEARING_NOISE_SYMPTOM", 0.7 } },
    { { "PTO_BEARING_NOISE_SYMPTOM", 1.2 } },
    { { "PTO_BEARING_NOISE_SYMPTOM", 1.7 } },
    { { "PTO_FAILURE_SYMPTOM", 1.0, { stopsWorker = true } }, { "PTO_SHAFT_BREAK_NOISE_SYMPTOM", 1.0 } }
})

defineFault("PTO_OUTPUT_SEAL_LEAK", {
    system = systems.PTO, part = "pto_output_seal", fitsMachine = isPtoBreakdownApplicable,
        getCanWorsen = getIsMotorStarted, causes = { primary = { "plf" }, secondary = { "sf" } },
        component = "MECHANICAL_SEAL", progress = 0.8
}, {
    { { "TRANSMISSION_OIL_LEAK_RATE", 0.01 }, hint = true },
    { { "TRANSMISSION_OIL_LEAK_RATE", 0.04 }, hint = true },
    { { "TRANSMISSION_OIL_LEAK_RATE", 0.12 }, hint = true },
    { { "TRANSMISSION_OIL_LEAK_RATE", 0.4 }, hint = true }
})

defineFault("PTO_ENGAGEMENT_SOLENOID_FAILURE", {
    system = systems.PTO, part = "pto_engagement_solenoid", fitsMachine = getHasElectricPtoEngagement,
        getCanWorsen = getIsMotorStarted, causes = { primary = { "sf" }, secondary = {} },
        component = "PTO_CONTROL_SHARED_BUDGET", branches = 2, progress = 1.1, seenBy = "event"
}, {
    { { "PTO_AUTO_DISENGAGE_ODDS", 40, branch = 1 },
        { "PTO_ENGAGEMENT_BLOCKED_ODDS", 0.1, branch = 2 }, lamps = { { db.PTO, color.WARNING } } },
    { { "PTO_AUTO_DISENGAGE_ODDS", 20, branch = 1 },
        { "PTO_ENGAGEMENT_BLOCKED_ODDS", 0.3, branch = 2 }, lamps = { { db.PTO, color.WARNING } } },
    { { "PTO_AUTO_DISENGAGE_ODDS", 10, branch = 1 },
        { "PTO_ENGAGEMENT_BLOCKED_ODDS", 0.6, branch = 2 }, lamps = { { db.PTO, color.CRITICAL } } },
    { { "PTO_FAILURE_SYMPTOM", 1.0, { stopsWorker = true }, branch = 1 }, { "PTO_FAILURE_SYMPTOM", 1.0, { stopsWorker = true }, branch = 2 },
        lamps = { { db.PTO, color.CRITICAL } } }
})

defineFault("PTO_ENGAGEMENT_SWITCH_FAILURE", {
    system = systems.PTO, part = "pto_engagement_switch", fitsMachine = getHasElectricPtoEngagement,
        getCanWorsen = getIsMotorStarted, causes = { primary = { "sf" }, secondary = {} },
        component = "PTO_CONTROL_SHARED_BUDGET", branches = 2, progress = 1.1, seenBy = "event"
}, {
    { { "PTO_AUTO_DISENGAGE_ODDS", 40, branch = 1 },
        { "PTO_ENGAGEMENT_BLOCKED_ODDS", 0.1, branch = 2 }, lamps = { { db.PTO, color.WARNING } } },
    { { "PTO_AUTO_DISENGAGE_ODDS", 20, branch = 1 },
        { "PTO_ENGAGEMENT_BLOCKED_ODDS", 0.3, branch = 2 }, lamps = { { db.PTO, color.WARNING } } },
    { { "PTO_AUTO_DISENGAGE_ODDS", 10, branch = 1 },
        { "PTO_ENGAGEMENT_BLOCKED_ODDS", 0.6, branch = 2 }, lamps = { { db.PTO, color.CRITICAL } } },
    { { "PTO_FAILURE_SYMPTOM", 1.0, { stopsWorker = true }, branch = 1 }, { "PTO_FAILURE_SYMPTOM", 1.0, { stopsWorker = true }, branch = 2 },
        lamps = { { db.PTO, color.CRITICAL } } }
})

defineFault("PTO_OUTPUT_SHAFT_FAILURE", {
    system = systems.PTO, part = "pto_output_shaft", fitsMachine = isPtoBreakdownApplicable,
        causes = { primary = { "plf", "sf", "prf" }, secondary = { "pef" } }, component = "PTO_OUTPUT_SHARED_BUDGET", branches = 2,
        hints = { [1] = "pto_output_shaft_splines", [2] = "pto_output_shaft_broken" },
        getIsCovered = getIsRearPtoCovered, seenBy = "event"
}, {
    { { "PTO_FAILURE_SYMPTOM", 1.0, { stopsWorker = true }, branch = 1 }, { "PTO_FAILURE_SYMPTOM", 1.0, { stopsWorker = true }, branch = 2 },
        { "PTO_SPLINES_NOISE_SYMPTOM", 1.0, branch = 1 }, { "PTO_SHAFT_BREAK_NOISE_SYMPTOM", 1.0, branch = 2 },
        severity = CRITICAL, lamps = { { db.PTO, color.CRITICAL } }, hint = true }
})

defineFault("PTO_SPEED_SENSOR_FAILURE", {
    system = systems.PTO, part = "pto_speed_sensor", fitsMachine = getHasPtoSpeedSensor,
        causes = { primary = {}, secondary = {} }, component = "TRANSDUCER", seenBy = "measure"
}, {
    { { "PTO_FAILURE_SYMPTOM", 1.0, { stopsWorker = true } }, severity = CRITICAL, lamps = { { db.PTO, color.CRITICAL } } }
})

defineFault("PTO_BRAKE_FAILURE", {
    system = systems.PTO, part = "pto_brake", fitsMachine = isPtoBreakdownApplicable,
        causes = { primary = {}, secondary = {} }, component = "PTO_BRAKE_SERVICE_PROXY", seenBy = "event"
}, {
    { { "PTO_FAILURE_SYMPTOM", 1.0, { stopsWorker = true } }, severity = CRITICAL, lamps = { { db.PTO, color.CRITICAL } } }
})

defineFault("FRONT_PTO_CLUTCH_FAILURE", {
    system = systems.PTO, part = "front_pto_clutch", fitsMachine = getHasFrontPto,
        getCanWorsen = getIsFrontPtoTurning, causes = { primary = { "pef" }, secondary = { "plf", "sf" } },
        component = "FRICTION_CLUTCH", seenBy = "event"
}, {
    { { "FRONT_PTO_AUTO_DISENGAGE_ODDS", 40 }, { "FRONT_PTO_CLUTCH_SLIP_SYMPTOM", 0.2 }, lamps = { { db.PTO, color.WARNING } } },
    { { "FRONT_PTO_AUTO_DISENGAGE_ODDS", 20 }, { "FRONT_PTO_CLUTCH_SLIP_SYMPTOM", 0.4 }, lamps = { { db.PTO, color.WARNING } } },
    { { "FRONT_PTO_AUTO_DISENGAGE_ODDS", 10 }, { "FRONT_PTO_CLUTCH_SLIP_SYMPTOM", 0.6 }, lamps = { { db.PTO, color.CRITICAL } } },
    { { "FRONT_PTO_FAILURE", 1.0, { stopsWorker = true } }, lamps = { { db.PTO, color.CRITICAL } } }
})

defineFault("BRAKE_DISC_WEAR", {
    system = systems.CHASSIS, part = "brake_discs", fitsMachine = isServiceBrakeBreakdownApplicable,
        getCanWorsen = always, causes = { primary = { "bmf" }, secondary = {} }, component = "BRAKE_SERVICE_BUDGET",
        progress = 0.9
}, {
    { { "BRAKE_FORCE_CHANGE", -0.29 } },
    { { "BRAKE_FORCE_CHANGE", -0.5 } },
    { { "BRAKE_FORCE_CHANGE", -0.56 } },
    { { "BRAKE_FORCE_CHANGE", -1.0, { stopsWorker = true } } }
})

defineFault("BRAKE_CONTROL_FAILURE", {
    system = systems.CHASSIS, part = "brake_control", fitsMachine = isServiceBrakeBreakdownApplicable,
        getCanWorsen = getIsRolling, causes = { primary = { "bmf" }, secondary = {} }, component = "BRAKE_SERVICE_BUDGET",
        branches = 2, progress = 0.9
}, {
    { { "BRAKE_PULL_SYMPTOM", 0.2, branch = 1 }, { "BRAKE_FORCE_CHANGE", -0.29, branch = 2 }, serviced = true },
    { { "BRAKE_PULL_SYMPTOM", 0.5, branch = 1 }, { "BRAKE_FORCE_CHANGE", -0.5, branch = 2 },
        lamps = { { db.BRAKES, color.CRITICAL, branch = 2 } }, serviced = true },
    { { "BRAKE_PULL_SYMPTOM", 1.2, branch = 1 }, { "BRAKE_FORCE_CHANGE", -0.56, branch = 2 },
        lamps = { { db.BRAKES, color.CRITICAL, branch = 2 } }, serviced = true },
    { { "BRAKE_PULL_SYMPTOM", 1.2, branch = 1 }, { "BRAKE_FORCE_CHANGE", -0.5, { isSilent = true }, branch = 1 },
        { "BRAKE_FORCE_CHANGE", -1.0, { stopsWorker = true }, branch = 2 },
        lamps = { { db.BRAKES, color.CRITICAL, branch = 2 } }, serviced = true }
})

defineFault("TRAILER_BRAKE_VALVE_FAILURE", {
    system = systems.CHASSIS, part = "trailer_brake_valve", fitsMachine = isTrailerBrakeValveApplicable,
        getCanWorsen = getIsRolling, causes = { primary = {}, secondary = {} }, component = "TRAILER_BRAKE_VALVE",
        progress = 0.9, seenBy = "measure"
}, {
    { { "TRAILER_BRAKE_FAILURE", -0.29 }, serviced = true },
    { { "TRAILER_BRAKE_FAILURE", -0.5 }, lamps = { { db.BRAKES, color.WARNING } }, serviced = true },
    { { "TRAILER_BRAKE_FAILURE", -0.56 }, lamps = { { db.BRAKES, color.WARNING } }, serviced = true },
    { { "TRAILER_BRAKE_FAILURE", -1.0 }, lamps = { { db.BRAKES, color.WARNING } }, serviced = true }
})

defineFault("PARK_BRAKE_MALFUNCTION", {
    system = systems.CHASSIS, part = "park_brake", fitsMachine = getHasParkBrake,
        causes = { primary = { "pbf" }, secondary = {} }, component = "FRICTION_CLUTCH", progress = 0.9
}, {
    { { "PARK_BRAKE_DRAG_SYMPTOM", 0.1 }, { "PARK_BRAKE_DRAG_NOISE_SYMPTOM", 0.3 } },
    { { "PARK_BRAKE_DRAG_SYMPTOM", 0.25 }, { "PARK_BRAKE_DRAG_NOISE_SYMPTOM", 0.5 } },
    { { "PARK_BRAKE_DRAG_SYMPTOM", 0.5 }, { "PARK_BRAKE_DRAG_NOISE_SYMPTOM", 0.8 } },
    { { "PARK_BRAKE_DRAG_SYMPTOM", 1.0, { stopsWorker = true } }, { "PARK_BRAKE_DRAG_NOISE_SYMPTOM", 1.0 } }
})

defineFault("PARK_BRAKE_CONTROL_FAILURE", {
    system = systems.CHASSIS, part = "park_brake_control", fitsMachine = getHasAutomaticParkBrake,
        causes = { primary = {}, secondary = {} }, component = "SOLENOID_VALVE", seenBy = "measure"
}, {
    { { "PARK_BRAKE_AUTO_FAILURE", 1 }, severity = MAJOR, lamps = { { db.BRAKES, color.WARNING } } }
})

defineFault("WHEEL_HUB_BEARING_WEAR", {
    system = systems.CHASSIS, part = "wheel_hub_bearing", fitsMachine = getHasRoadWheel, getCanWorsen = getIsRolling,
        causes = { primary = { "vf", "tif" }, secondary = { "lubf" } }, component = "ROLLER_BEARING", progress = 1.2
}, {
    { { "WHEEL_HUB_BEARING_NOISE_SYMPTOM", 1.0 }, { "MAX_SPEED_CHANGE", 0.05 }, { "ENGINE_TORQUE_CHANGE", -0.03 } },
    { { "WHEEL_HUB_BEARING_NOISE_SYMPTOM", 1.5 }, { "MAX_SPEED_CHANGE", 0.1 }, { "ENGINE_TORQUE_CHANGE", -0.05 } },
    { { "WHEEL_HUB_BEARING_NOISE_SYMPTOM", 2.0 }, { "MAX_SPEED_CHANGE", 0.2 }, { "ENGINE_TORQUE_CHANGE", -0.07 },
        { "WHEEL_SEIZURE_GRIND_NOISE_SYMPTOM", 0.3 } },
    { { "WHEEL_SEIZURE_GRIND_NOISE_SYMPTOM", 2.5 }, { "WHEEL_SEIZURE_SYMPTOM", 1.0, { stopsWorker = true } } }
})

defineFault("STEERING_LINKAGE_PLAY", {
    system = systems.CHASSIS, part = "steering_linkage", fitsMachine = isSteeredAxleBreakdownApplicable,
        getCanWorsen = getIsRolling, causes = { primary = { "slf", "tif" }, secondary = { "vf", "lubf" } },
        component = "STEERING_COMPONENT_BUDGET", progress = 1.2
}, {
    { { "STEERING_STATIC_BIAS_SYMPTOM", 0.2 }, { "STEERING_PLAY_SYMPTOM", 0.5 }, { "STEERING_LINKAGE_NOISE_SYMPTOM", 0.3 } },
    { { "STEERING_STATIC_BIAS_SYMPTOM", 0.5 }, { "STEERING_PLAY_SYMPTOM", 1.2 }, { "STEERING_LINKAGE_NOISE_SYMPTOM", 0.5 } },
    { { "STEERING_STATIC_BIAS_SYMPTOM", 1.2 }, { "STEERING_PLAY_SYMPTOM", 2.5 }, { "STEERING_LINKAGE_NOISE_SYMPTOM", 0.8 } },
    { { "STEERING_WHEEL_FREE_SYMPTOM", 1.0, { stopsWorker = true } }, { "STEERING_LINKAGE_NOISE_SYMPTOM", 1.0 }, hint = true }
})

defineFault("STEERING_KNUCKLE_PIVOT_WEAR", {
    system = systems.CHASSIS, part = "steering_knuckle_pivot", fitsMachine = isSteeredAxleBreakdownApplicable,
        getCanWorsen = getIsRolling, causes = { primary = { "slf", "tif" }, secondary = { "vf", "lubf" } },
        component = "STEERING_COMPONENT_BUDGET", progress = 1.2
}, {
    { { "STEERING_PLAY_SYMPTOM", 0.5 }, { "STEERING_KNUCKLE_NOISE_SYMPTOM", 0.3 }, serviced = true },
    { { "STEERING_PLAY_SYMPTOM", 1.2 }, { "STEERING_KNUCKLE_NOISE_SYMPTOM", 0.5 }, serviced = true },
    { { "STEERING_PLAY_SYMPTOM", 2.5 }, { "STEERING_KNUCKLE_NOISE_SYMPTOM", 0.8 }, serviced = true },
    { { "STEERING_PLAY_SYMPTOM", 2.5 }, { "STEERING_KNUCKLE_NOISE_SYMPTOM", 1.0 }, serviced = true }
})

defineFault("STEERING_ORBITROL_MALFUNCTION", {
    system = systems.CHASSIS, part = "steering_orbitrol", fitsMachine = isSteeringUnitBreakdownApplicable,
        getCanWorsen = getIsRolling, getNameVariant = getSteeringGearVariant,
        variantParts = { box = "steering_box", rack = "steering_rack" },
        causes = { primary = { "slf", "tif" }, secondary = { "vf", "lubf" } }, component = "STEERING_COMPONENT_BUDGET",
        progress = 1.2
}, {
    { { "STEERING_PLAY_SYMPTOM", 0.5 }, { "STEERING_ORBITROL_NOISE_SYMPTOM", 0.3 }, serviced = true },
    { { "STEERING_PLAY_SYMPTOM", 1.2 }, { "STEERING_ORBITROL_NOISE_SYMPTOM", 0.5 }, serviced = true },
    { { "STEERING_PLAY_SYMPTOM", 2.5 }, { "STEERING_ORBITROL_NOISE_SYMPTOM", 0.8 }, serviced = true },
    { { "STEERING_PLAY_SYMPTOM", 2.5 }, { "STEERING_ORBITROL_NOISE_SYMPTOM", 1.0 }, serviced = true }
})

defineFault("STEERING_CYLINDER_LEAK", {
    system = systems.CHASSIS, part = "steering_cylinder", fitsMachine = getHasSteeringCylinder,
        getCanWorsen = getIsRolling, causes = { primary = {}, secondary = {} }, component = "STEERING_COMPONENT_BUDGET",
        branches = 2, progress = 1.2, hints = { [2] = "steering_cylinder_leak_rod_seal" }
}, {
    { { "STEERING_STATIC_BIAS_SYMPTOM", 0.2, branch = 1 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.02, branch = 2 }, hint = true, serviced = 1 },
    { { "STEERING_STATIC_BIAS_SYMPTOM", 0.5, branch = 1 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.08, branch = 2 }, hint = true, serviced = 1 },
    { { "STEERING_STATIC_BIAS_SYMPTOM", 1.2, branch = 1 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.25, branch = 2 }, hint = true, serviced = 1 },
    { { "STEERING_WHEEL_FREE_SYMPTOM", 1.0, { stopsWorker = true }, branch = 1 }, { "HYDRAULIC_FLUID_LEAK_RATE", 0.8, branch = 2 },
        hint = true, serviced = 1 }
})

defineFault("GUIDANCE_ANGLE_SENSOR_FAILURE", {
    system = systems.CHASSIS, part = "guidance_angle_sensor", fitsMachine = isGuidanceApplicable,
        causes = { primary = {}, secondary = {} }, component = "TRANSDUCER", seenBy = "measure"
}, {
    { { "GUIDANCE_BLOCKED", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("LOADER_PIVOT_PIN_WEAR", {
    system = systems.CHASSIS, part = "loader_pins_and_bushings", fitsMachine = isFrontLoaderPivotBreakdownApplicable,
        getCanWorsen = getIsRolling, getNameVariant = getLoaderVariant,
        variantParts = { arm = "milling_arm_pins_and_bushings", blade = "blade_arm_pins_and_bushings", boom = "boom_pins_and_bushings", mast = "mast_pins_and_bushings" },
        causes = { primary = {}, secondary = {} }, component = "PIN", progress = 1.2
}, {
    { { "LOADER_PINS_NOISE_SYMPTOM", 0.3 }, serviced = true },
    { { "LOADER_PINS_NOISE_SYMPTOM", 0.5 }, serviced = true },
    { { "LOADER_PINS_NOISE_SYMPTOM", 0.8 }, serviced = true },
    { { "LOADER_PINS_NOISE_SYMPTOM", 1.0 }, serviced = true }
})

defineFault("CAB_SUSPENSION_DAMPER_LEAK", {
    system = systems.CHASSIS, part = "cab_suspension", fitsMachine = isCabSuspensionApplicable,
        getCanWorsen = getIsRolling, causes = { primary = { "vf" }, secondary = { "tif" } }, component = "MECHANICAL_SEAL",
        progress = 1.2, remainsUsable = true
}, {
    { { "CAB_DAMPING_CHANGE", -0.3 }, hint = true },
    { { "CAB_DAMPING_CHANGE", -0.55 }, hint = true },
    { { "CAB_DAMPING_CHANGE", -0.8 }, { "CAB_DAMPER_NOISE_SYMPTOM", 0.8 }, hint = true },
    { { "CAB_DAMPING_CHANGE", -0.95 }, { "CAB_DAMPER_NOISE_SYMPTOM", 1.0 }, hint = true }
})

defineFault("FRONT_SUSPENSION_SENSOR_FAILURE", {
    system = systems.CHASSIS, part = "front_suspension_sensor", fitsMachine = isFrontSuspensionApplicable,
        causes = { primary = {}, secondary = {} }, component = "TRANSDUCER", seenBy = "measure"
}, {
    { { "FRONT_SUSPENSION_LOCKED", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("FRONT_SUSPENSION_CYLINDER_LEAK", {
    system = systems.CHASSIS, part = "front_suspension_cylinder", fitsMachine = isFrontSuspensionApplicable,
        getCanWorsen = getIsRolling, causes = { primary = { "vf" }, secondary = { "tif" } }, component = "MECHANICAL_SEAL",
        progress = 1.2, seenBy = "measure"
}, {
    { { "FRONT_SUSPENSION_SETTLED", 1, { whileParked = true } }, hint = true },
    { { "FRONT_SUSPENSION_SETTLED", 1 }, lamps = { { db.WARNING, color.WARNING } }, hint = "front_suspension_cylinder_leak_stage1" }
})

defineFault("TRACK_ROLLER_BEARING_WEAR", {
    system = systems.CHASSIS, part = "track_rollers", fitsMachine = isCrawlerBreakdownApplicable,
        getCanWorsen = getIsRolling, causes = { primary = {}, secondary = {} }, component = "ROLLER_BEARING",
        progress = 1.2
}, {
    { { "TRACK_ROLLER_NOISE_SYMPTOM", 1.0 }, { "MAX_SPEED_CHANGE", 0.05 }, { "ENGINE_TORQUE_CHANGE", -0.03 }, serviced = true },
    { { "TRACK_ROLLER_NOISE_SYMPTOM", 1.5 }, { "MAX_SPEED_CHANGE", 0.1 }, { "ENGINE_TORQUE_CHANGE", -0.05 }, serviced = true },
    { { "TRACK_ROLLER_NOISE_SYMPTOM", 2.0 }, { "MAX_SPEED_CHANGE", 0.2 }, { "ENGINE_TORQUE_CHANGE", -0.07 },
        { "WHEEL_SEIZURE_GRIND_NOISE_SYMPTOM", 0.3 }, serviced = true },
    { { "WHEEL_SEIZURE_GRIND_NOISE_SYMPTOM", 2.5 }, { "WHEEL_SEIZURE_SYMPTOM", 1.0, { stopsWorker = true } },
        hint = true }
})

defineFault("TRACK_TENSIONER_WEAR", {
    system = systems.CHASSIS, part = "track_tensioner", fitsMachine = isCrawlerBreakdownApplicable,
        getCanWorsen = getIsRolling, causes = { primary = {}, secondary = {} }, component = "O_RING", progress = 1.3
}, {
    { { "STEERING_STATIC_BIAS_SYMPTOM", 0.2 }, { "TRACK_CLATTER_NOISE_SYMPTOM", 1.0 },
        { "WHEEL_SEIZURE_GRIND_NOISE_SYMPTOM", 0.5 }, { "MAX_SPEED_CHANGE", 0.03 } },
    { { "STEERING_STATIC_BIAS_SYMPTOM", 0.5 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 400, motorLoad = 0.2 } },
        { "ENGINE_TORQUE_CHANGE", -0.05 }, { "TRACK_CLATTER_NOISE_SYMPTOM", 1.5 },
        { "WHEEL_SEIZURE_GRIND_NOISE_SYMPTOM", 1.0 }, { "MAX_SPEED_CHANGE", 0.06 }, serviced = true },
    { { "STEERING_STATIC_BIAS_SYMPTOM", 1.5 },
        { "ENGINE_HESITATION_ODDS", 0.1, { amplitude = 0.6, duration = 500, motorLoad = 0.2 } },
        { "ENGINE_TORQUE_CHANGE", -0.1 }, { "TRACK_CLATTER_NOISE_SYMPTOM", 2.0 },
        { "WHEEL_SEIZURE_GRIND_NOISE_SYMPTOM", 2.0 }, { "MAX_SPEED_CHANGE", 0.15 }, hint = true },
    { { "WHEEL_SEIZURE_GRIND_NOISE_SYMPTOM", 2.5 }, { "WHEEL_SEIZURE_SYMPTOM", 1.0, { stopsWorker = true } },
        hint = true }
})

defineFault("THERMOSTAT_STICKING", {
    system = systems.COOLING, part = "thermostat", fitsMachine = getHasEngine,
        causes = { primary = {}, secondary = { "sf" } }, component = "CONTROL_VALVE", branches = 2, progress = 1.4
}, {
    { { "THERMOSTAT_STUCK_SYMPTOM", -1.0, { stuckPosition = 1.0 }, branch = 1 },
        { "THERMOSTAT_HEALTH_CHANGE", -0.3, branch = 2 } },
    { { "THERMOSTAT_STUCK_SYMPTOM", -1.0, { stuckPosition = 1.0 }, branch = 1 },
        { "THERMOSTAT_HEALTH_CHANGE", -0.6, branch = 2 } },
    { { "THERMOSTAT_STUCK_SYMPTOM", -1.0, { stuckPosition = 1.0 }, branch = 1 },
        { "THERMOSTAT_HEALTH_CHANGE", -0.8, branch = 2 } },
    { { "THERMOSTAT_STUCK_SYMPTOM", -1.0, { stuckPosition = 1.0 }, branch = 1 },
        { "THERMOSTAT_STUCK_SYMPTOM", -1.0, { stuckPosition = 0.0 }, branch = 2 } }
})

defineFault("COOLANT_HOSE_FAILURE", {
    system = systems.COOLING, part = "coolant_hoses", fitsMachine = always,
        causes = { primary = { "ohf" }, secondary = {} }, component = "HYDRAULIC_GASKET", branches = 2, progress = 0.6,
        hints = { [1] = "coolant_leak", [2] = "coolant_hose_crushed" }
}, {
    { { "COOLANT_LEAK_RATE", 0.02, branch = 1 }, { "RADIATOR_HEALTH_CHANGE", -0.2, branch = 2 },
        { "COOLANT_STEAM_NOISE_SYMPTOM", 0.3, branch = 1 }, hint = { true } },
    { { "COOLANT_LEAK_RATE", 0.08, branch = 1 }, { "RADIATOR_HEALTH_CHANGE", -0.4, branch = 2 },
        { "COOLANT_STEAM_NOISE_SYMPTOM", 0.5, branch = 1 }, hint = { true } },
    { { "COOLANT_LEAK_RATE", 0.25, branch = 1 }, { "RADIATOR_HEALTH_CHANGE", -0.6, branch = 2 },
        { "COOLANT_STEAM_NOISE_SYMPTOM", 0.8, branch = 1 }, hint = true },
    { { "COOLANT_LEAK_RATE", 0.8, branch = 1 }, { "RADIATOR_HEALTH_CHANGE", -0.85, branch = 2 },
        { "COOLANT_STEAM_NOISE_SYMPTOM", 1.0, branch = 1 }, hint = true }
})

defineFault("EXPANSION_TANK_FAILURE", {
    system = systems.COOLING, part = "expansion_tank", fitsMachine = always,
        causes = { primary = { "ohf" }, secondary = {} }, component = "HYDRAULIC_GASKET", branches = 2, progress = 0.6,
        hints = { [1] = "expansion_tank_crack", [2] = "coolant_leak" }
}, {
    { { "COOLANT_LEAK_RATE", 0.02, branch = 1 }, { "COOLANT_LEAK_RATE", 0.02, branch = 2 }, hint = true },
    { { "COOLANT_LEAK_RATE", 0.08, branch = 1 }, { "COOLANT_LEAK_RATE", 0.08, branch = 2 }, hint = true },
    { { "COOLANT_LEAK_RATE", 0.25, branch = 1 }, { "COOLANT_LEAK_RATE", 0.25, branch = 2 }, hint = true },
    { { "COOLANT_LEAK_RATE", 0.8, branch = 1 }, { "COOLANT_LEAK_RATE", 0.8, branch = 2 }, hint = true }
})

defineFault("ACCESSORY_BELT_FAILURE", {
    system = systems.COOLING, part = "accessory_belt_kit", fitsMachine = getHasEngineBelt,
        causes = { primary = { "ohf" }, secondary = { "vf" } }, component = "DRIVE_BELT", progress = 1.1
}, {
    { { "ALTERNATOR_HEALTH_CHANGE", -0.2 }, { "RADIATOR_HEALTH_CHANGE", -0.2 }, { "BELT_SQUEAL_NOISE_SYMPTOM", 0.3 } },
    { { "ALTERNATOR_HEALTH_CHANGE", -0.5 }, { "RADIATOR_HEALTH_CHANGE", -0.4 }, { "BELT_SQUEAL_NOISE_SYMPTOM", 0.5 }, hint = true },
    { { "ALTERNATOR_HEALTH_CHANGE", -0.7 }, { "RADIATOR_HEALTH_CHANGE", -0.6 }, { "BELT_SQUEAL_NOISE_SYMPTOM", 0.8 }, hint = true },
    { { "ALTERNATOR_HEALTH_CHANGE", -1.0 }, { "RADIATOR_HEALTH_CHANGE", -0.85 }, hint = true }
})

defineFault("FAN_BLADE_FAILURE", {
    system = systems.COOLING, part = "fan_blade", fitsMachine = getHasEngine,
        causes = { primary = {}, secondary = { "ohf", "sf" } }, component = "IMPELLER", progress = 0.9
}, {
    { { "FAN_CLUTCH_CHANGE", -0.1 }, { "FAN_BLADE_NOISE_SYMPTOM", 0.3 } },
    { { "FAN_CLUTCH_CHANGE", -0.2 }, { "FAN_BLADE_NOISE_SYMPTOM", 0.5 } },
    { { "FAN_CLUTCH_CHANGE", -0.3 }, { "FAN_BLADE_NOISE_SYMPTOM", 0.8 } },
    { { "FAN_CLUTCH_CHANGE", -0.5 }, { "FAN_BLADE_NOISE_SYMPTOM", 1.0 }, renews = { "RADIATOR_CORE" }, hint = true }
})

defineFault("ELECTRIC_COOLING_FAN_FAILURE", {
    system = systems.COOLING, part = "electric_cooling_fan", fitsMachine = getIsElectricMachine,
        causes = { primary = {}, secondary = { "ohf", "sf" } }, component = "DC_MOTOR", progress = 1.2
}, {
    { { "FAN_CLUTCH_CHANGE", -0.1 } },
    { { "FAN_CLUTCH_CHANGE", -0.2 } },
    { { "FAN_CLUTCH_CHANGE", -0.3 } },
    { { "FAN_CLUTCH_CHANGE", -0.5 } }
})

defineFault("FAN_CLUTCH_WEAR", {
    system = systems.COOLING, part = "fan_clutch", fitsMachine = getHasFanClutch,
        causes = { primary = {}, secondary = { "ohf", "sf" } }, component = "MAGNETIC_CLUTCH", progress = 0.9,
        wearsWhileDriven = getIsFanDriven, seenBy = "measure"
}, {
    { { "FAN_CLUTCH_CHANGE", -0.1 }, { "FAN_CLUTCH_NOISE_SYMPTOM", 0.6 } },
    { { "FAN_CLUTCH_CHANGE", -0.2 }, { "FAN_CLUTCH_NOISE_SYMPTOM", 0.8 },
        lamps = { { db.ENGINE, color.WARNING, getHasPilotedFan } } },
    { { "FAN_CLUTCH_CHANGE", -0.3 }, { "FAN_CLUTCH_NOISE_SYMPTOM", 1.0 },
        lamps = { { db.ENGINE, color.WARNING, getHasPilotedFan } } },
    { { "FAN_CLUTCH_CHANGE", -0.5 }, lamps = { { db.ENGINE, color.CRITICAL, getHasPilotedFan } } }
})

defineFault("COOLANT_PUMP_FAILURE", {
    system = systems.COOLING, part = "coolant_pump", fitsMachine = getIsElectricMachine,
        causes = { primary = {}, secondary = { "ohf", "sf" } }, component = "CENTRIFUGAL_PUMP", progress = 1.2
}, {
    { { "RADIATOR_HEALTH_CHANGE", -0.2 } },
    { { "RADIATOR_HEALTH_CHANGE", -0.4 } },
    { { "RADIATOR_HEALTH_CHANGE", -0.6 } },
    { { "RADIATOR_HEALTH_CHANGE", -0.85 } }
})

defineFault("THERMAL_WATER_PUMP", {
    system = systems.COOLING, part = "thermal_water_pump", fitsMachine = getHasEngine,
        causes = { primary = { "sf" }, secondary = {} }, component = "ENGINE_WATER_PUMP", branches = 3, progress = 1.2,
        hints = { [2] = "thermal_water_pump" }
}, {
    { { "RADIATOR_HEALTH_CHANGE", -0.2, branch = 1 }, { "COOLANT_LEAK_RATE", 0.02, branch = 2 }, hint = true },
    { { "RADIATOR_HEALTH_CHANGE", -0.4, branch = 1 }, { "COOLANT_LEAK_RATE", 0.08, branch = 2 },
        { "WATER_PUMP_BEARING_NOISE_SYMPTOM", 0.5, branch = 3 }, hint = true },
    { { "RADIATOR_HEALTH_CHANGE", -0.6, branch = 1 }, { "COOLANT_LEAK_RATE", 0.25, branch = 2 },
        { "WATER_PUMP_BEARING_NOISE_SYMPTOM", 0.8, branch = 3 }, { "COOLANT_LEAK_RATE", 0.02, branch = 3 },
        hint = { [2] = true, [3] = "thermal_water_pump_stage1" } },
    { { "RADIATOR_HEALTH_CHANGE", -0.85, branch = 1 }, { "COOLANT_LEAK_RATE", 0.8, branch = 2 },
        { "RADIATOR_HEALTH_CHANGE", -1.0, branch = 3 }, { "BELT_SQUEAL_NOISE_SYMPTOM", 1.0, branch = 3 },
        { "COOLANT_LEAK_RATE", 0.02, branch = 3 }, hint = { [2] = true, [3] = "thermal_water_pump_seized" } }
})

defineFault("RADIATOR_CORE", {
    system = systems.COOLING, part = "radiator_core", fitsMachine = always,
        causes = { primary = { "sf" }, secondary = {} }, component = "HEAT_EXCHANGER", branches = 2, progress = 0.6,
        hints = { [2] = "radiator_core" }
}, {
    { { "RADIATOR_HEALTH_CHANGE", -0.2, branch = 1 }, { "COOLANT_LEAK_RATE", 0.02, branch = 2 }, hint = true },
    { { "RADIATOR_HEALTH_CHANGE", -0.4, branch = 1 }, { "COOLANT_LEAK_RATE", 0.08, branch = 2 }, hint = true },
    { { "RADIATOR_HEALTH_CHANGE", -0.6, branch = 1 }, { "COOLANT_LEAK_RATE", 0.25, branch = 2 }, hint = true },
    { { "RADIATOR_HEALTH_CHANGE", -0.85, branch = 1 }, { "COOLANT_LEAK_RATE", 0.8, branch = 2 }, hint = true }
})

defineFault("FUEL_PUMP_WEAR", {
    system = systems.FUEL, part = "fuel_pump", fitsMachine = getHasDieselFuelSystem,
        causes = { primary = {}, secondary = { "sf" } }, component = "CENTRIFUGAL_PUMP", progress = 1.1, seenBy = "measure"
}, {
    { { "IDLE_HUNTING_SYMPTOM", 0.05, { period = 1800 } }, { "ENGINE_TORQUE_CHANGE", -0.05 },
        { "FUEL_CONSUMPTION_CHANGE", 0.05 }, { "ENGINE_HARD_START_CHANGE", 2 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 } } },
    { { "IDLE_HUNTING_SYMPTOM", 0.08, { period = 1600 } }, { "ENGINE_TORQUE_CHANGE", -0.09 },
        { "FUEL_CONSUMPTION_CHANGE", 0.1 }, { "ENGINE_STALLS_ODDS", 20.0 }, { "ENGINE_HARD_START_CHANGE", 4 },
        { "EXHAUST_UNBURNT", 0.2 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 400, motorLoad = 0.7 } },
        lamps = { { db.ENGINE, color.WARNING, getIsAtFullLoad, false } } },
    { { "IDLE_HUNTING_SYMPTOM", 0.1, { period = 1500 } }, { "ENGINE_TORQUE_CHANGE", -0.22 },
        { "FUEL_CONSUMPTION_CHANGE", 0.15 }, { "ENGINE_STALLS_ODDS", 10.0 }, { "ENGINE_HARD_START_CHANGE", 6 },
        { "EXHAUST_UNBURNT", 0.3 }, { "EXHAUST_SOOT", 0.15 },
        { "ENGINE_HESITATION_ODDS", 0.15, { amplitude = 1.0, duration = 500, motorLoad = 0.5 } },
        lamps = { { db.ENGINE, color.WARNING } } },
    { stopEngine({ starter = true }), lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("FUEL_INJECTOR_WEAR", {
    system = systems.FUEL, part = "fuel_injectors", fitsMachine = getHasDieselFuelSystem,
        causes = { primary = { "fdf", "ffbf" }, secondary = {} }, component = "SOLENOID_VALVE", progress = 1.1, seenBy = "measure"
}, {
    { { "IDLE_HUNTING_SYMPTOM", 0.05, { period = 1800 } }, { "ENGINE_TORQUE_CHANGE", -0.09 },
        { "FUEL_CONSUMPTION_CHANGE", 0.09 }, { "EXHAUST_SOOT", 0.2 }, { "EXHAUST_UNBURNT", 0.15 },
        { "ENGINE_HESITATION_ODDS", 0.4, { amplitude = 0.6, duration = 300, motorLoad = 0.9 } },
        { "INJECTOR_KNOCK_NOISE_SYMPTOM", 0.3 } },
    { { "IDLE_HUNTING_SYMPTOM", 0.08, { period = 1500 } }, { "ENGINE_TORQUE_CHANGE", -0.17 },
        { "FUEL_CONSUMPTION_CHANGE", 0.15 }, { "ENGINE_STALLS_ODDS", 30.0 }, { "EXHAUST_SOOT", 0.4 },
        { "EXHAUST_UNBURNT", 0.3 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.8, duration = 400, motorLoad = 0.8 } },
        { "INJECTOR_KNOCK_NOISE_SYMPTOM", 0.5 }, lamps = { { db.ENGINE, color.WARNING } } },
    { { "IDLE_HUNTING_SYMPTOM", 0.1, { period = 1800 } }, { "ENGINE_TORQUE_CHANGE", -0.33 },
        { "FUEL_CONSUMPTION_CHANGE", 0.25 }, { "ENGINE_HARD_START_CHANGE", 6 }, { "EXHAUST_SOOT", 0.7 },
        { "EXHAUST_UNBURNT", 0.5 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 500, motorLoad = 0.7 } },
        { "INJECTOR_KNOCK_NOISE_SYMPTOM", 0.8 }, lamps = { { db.ENGINE, color.CRITICAL } } },
    { stopEngine({ starter = true }), { "INJECTOR_KNOCK_NOISE_SYMPTOM", 1.0 }, lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("HIGH_PRESSURE_PUMP_MALFUNCTION", {
    system = systems.FUEL, part = "high_pressure_pump", fitsMachine = getHasHighPressurePump,
        causes = { primary = { "sf", "hpf", "fdf", "ffbf" }, secondary = {} }, component = "HIGH_PRESSURE_INJECTION_BUDGET", progress = 1.1,
        seenBy = "measure"
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.05 }, { "ENGINE_HARD_START_CHANGE", 2 }, { "HIGH_PRESSURE_PUMP_NOISE_SYMPTOM", 0.3 } },
    { { "ENGINE_TORQUE_CHANGE", -0.17 }, { "ENGINE_HARD_START_CHANGE", 4 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 } },
        { "HIGH_PRESSURE_PUMP_NOISE_SYMPTOM", 0.5 }, lamps = { { db.ENGINE, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.3 }, { "ENGINE_HARD_START_CHANGE", 6 }, { "ENGINE_STALLS_ODDS", 10.0 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 400, motorLoad = 0.7 } },
        { "HIGH_PRESSURE_PUMP_NOISE_SYMPTOM", 0.8 }, lamps = { { db.ENGINE, color.CRITICAL } } },
    { stopEngine({ starter = true }), { "HIGH_PRESSURE_PUMP_NOISE_SYMPTOM", 1.0 }, lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("FUEL_FILTER_PLUGGED", {
    system = systems.FUEL, part = "fuel_filter", fitsMachine = getHasDieselFuelSystem
}, {
    { { "ENGINE_HESITATION_ODDS", 0.4, { amplitude = 0.6, duration = 300, motorLoad = 0.9 } },
        { "ENGINE_TORQUE_CHANGE", -0.03 }, durationShare = 0.0 },
    { { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.7, duration = 400, motorLoad = 0.9 } },
        { "ENGINE_TORQUE_CHANGE", -0.09 }, { "ENGINE_STALLS_ODDS", 30.0 }, { "EXHAUST_UNBURNT", 0.15 },
        durationShare = 0.0 },
    { { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 0.7, duration = 500, motorLoad = 0.9 } },
        { "ENGINE_TORQUE_CHANGE", -0.09 }, { "ENGINE_STALLS_ODDS", 20.0 }, { "EXHAUST_UNBURNT", 0.25 },
        { "EXHAUST_SOOT", 0.15 }, durationShare = 0.0 },
    { stopEngine({ starter = true }) }
})

defineFault("FUEL_LINE_AIR_INTAKE", {
    system = systems.FUEL, part = "fuel_line", fitsMachine = getHasDieselFuelSystem,
        causes = { primary = {}, secondary = { "sf" } }, component = "O_RING", branches = 2, progress = 0.8,
        hints = { [1] = "fuel_line_air_intake", [2] = "fuel_line_pinched" }
}, {
    { { "ENGINE_HARD_START_CHANGE", 1, branch = 1 }, { "ENGINE_STALLS_ODDS", 40.0, branch = 2 } },
    { { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.5 }, branch = 1 },
        { "ENGINE_HARD_START_CHANGE", 2, branch = 1 }, { "ENGINE_STALLS_ODDS", 20.0, branch = 1 },
        { "EXHAUST_UNBURNT", 0.2, branch = 1 }, { "ENGINE_STALLS_ODDS", 20.0, branch = 2 } },
    { { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 0.7, duration = 500, motorLoad = 0.5 }, branch = 1 },
        { "ENGINE_HARD_START_CHANGE", 3, branch = 1 }, { "ENGINE_STALLS_ODDS", 10.0, branch = 1 },
        { "EXHAUST_UNBURNT", 0.35, branch = 1 }, { "ENGINE_STALLS_ODDS", 10.0, branch = 2 }, hint = { [2] = true } },
    { { "ENGINE_FAILURE_SYMPTOM", 1.0, { stopsWorker = true, starter = true }, branch = 1 },
        { "ENGINE_FAILURE_SYMPTOM", 1.0, { stopsWorker = true, starter = true }, branch = 2 }, hint = true }
})

defineFault("MECHANICAL_INJECTION_PUMP_MALFUNCTION", {
    system = systems.FUEL, part = "mechanical_injection_pump", fitsMachine = getHasInjectionPump,
        causes = { primary = { "sf", "hpf", "fdf", "ffbf" }, secondary = {} }, component = "LUBRICATOR_PUMP", progress = 1.1
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.05 }, { "ENGINE_HARD_START_CHANGE", 2 }, { "INJECTOR_KNOCK_NOISE_SYMPTOM", 0.3 } },
    { { "ENGINE_TORQUE_CHANGE", -0.17 }, { "ENGINE_HARD_START_CHANGE", 4 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 } },
        { "INJECTOR_KNOCK_NOISE_SYMPTOM", 0.5 } },
    { { "ENGINE_TORQUE_CHANGE", -0.3 }, { "ENGINE_HARD_START_CHANGE", 6 }, { "ENGINE_STALLS_ODDS", 10.0 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 400, motorLoad = 0.7 } },
        { "INJECTOR_KNOCK_NOISE_SYMPTOM", 0.8 } },
    { stopEngine({ starter = true }), { "INJECTOR_KNOCK_NOISE_SYMPTOM", 1.0 } }
})

defineFault("FUEL_METERING_VALVE_FAILURE", {
    system = systems.FUEL, part = "fuel_metering_valve", fitsMachine = getHasCommonRail,
        causes = { primary = { "sf" }, secondary = {} }, component = "HIGH_PRESSURE_INJECTION_BUDGET", progress = 1.1,
        seenBy = "measure"
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.05 }, { "ENGINE_HARD_START_CHANGE", 2 } },
    { { "ENGINE_TORQUE_CHANGE", -0.17 }, { "ENGINE_HARD_START_CHANGE", 4 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 } },
        lamps = { { db.ENGINE, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.3 }, { "ENGINE_HARD_START_CHANGE", 6 }, { "ENGINE_STALLS_ODDS", 10.0 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 400, motorLoad = 0.7 } },
        lamps = { { db.ENGINE, color.CRITICAL } } },
    { stopEngine({ starter = true }), lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("RAIL_PRESSURE_SENSOR_FAILURE", {
    system = systems.FUEL, part = "rail_pressure_sensor", fitsMachine = getHasCommonRail,
        causes = { primary = { "sf" }, secondary = {} }, component = "HIGH_PRESSURE_INJECTION_BUDGET", progress = 1.1,
        seenBy = "measure"
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.05 }, { "ENGINE_HARD_START_CHANGE", 2 } },
    { { "ENGINE_TORQUE_CHANGE", -0.17 }, { "ENGINE_HARD_START_CHANGE", 4 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 } },
        lamps = { { db.ENGINE, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.3 }, { "ENGINE_HARD_START_CHANGE", 6 }, { "ENGINE_STALLS_ODDS", 10.0 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 400, motorLoad = 0.7 } },
        severity = CRITICAL, lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("RAIL_PRESSURE_LIMITER_FAILURE", {
    system = systems.FUEL, part = "rail_pressure_limiter", fitsMachine = getHasCommonRail,
        causes = { primary = { "sf" }, secondary = {} }, component = "RELIEF_VALVE", progress = 1.1, seenBy = "measure"
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.05 }, { "ENGINE_HARD_START_CHANGE", 2 } },
    { { "ENGINE_TORQUE_CHANGE", -0.17 }, { "ENGINE_HARD_START_CHANGE", 4 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 } },
        lamps = { { db.ENGINE, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.3 }, { "ENGINE_HARD_START_CHANGE", 6 }, { "ENGINE_STALLS_ODDS", 10.0 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 400, motorLoad = 0.7 } },
        lamps = { { db.ENGINE, color.CRITICAL } } },
    { stopEngine({ starter = true }), lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("GAS_PRESSURE_REGULATOR_FAILURE", {
    system = systems.FUEL, part = "gas_pressure_regulator", fitsMachine = getBurnsMethane,
        causes = { primary = { "sf" }, secondary = {} }, component = "RUBBER_DIAPHRAGM", progress = 1.1, seenBy = "measure"
}, {
    { { "ENGINE_TORQUE_CHANGE", -0.05 }, { "ENGINE_HARD_START_CHANGE", 2 } },
    { { "ENGINE_TORQUE_CHANGE", -0.17 }, { "ENGINE_HARD_START_CHANGE", 4 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 } },
        lamps = { { db.ENGINE, color.WARNING } } },
    { { "ENGINE_TORQUE_CHANGE", -0.3 }, { "ENGINE_HARD_START_CHANGE", 6 }, { "ENGINE_STALLS_ODDS", 10.0 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 400, motorLoad = 0.7 } },
        lamps = { { db.ENGINE, color.CRITICAL } } },
    { stopEngine({ starter = true }), lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("GAS_SHUTOFF_SOLENOID_FAILURE", {
    system = systems.FUEL, part = "gas_shutoff_solenoid", fitsMachine = getBurnsMethane,
        causes = { primary = {}, secondary = { "sf" } }, component = "SOLENOID_VALVE", progress = 1.1, seenBy = "measure"
}, {
    { { "ENGINE_HARD_START_CHANGE", 2 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.8 } } },
    { { "ENGINE_STALLS_ODDS", 20.0 }, { "ENGINE_HARD_START_CHANGE", 4 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 400, motorLoad = 0.7 } },
        lamps = { { db.ENGINE, color.WARNING, getIsAtFullLoad, false } } },
    { { "ENGINE_STALLS_ODDS", 10.0 }, { "ENGINE_HARD_START_CHANGE", 6 },
        { "ENGINE_HESITATION_ODDS", 0.15, { amplitude = 1.0, duration = 500, motorLoad = 0.5 } },
        lamps = { { db.ENGINE, color.WARNING } } },
    { stopEngine({ starter = true }), lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("GAS_FILTER_CLOGGING", {
    system = systems.FUEL, part = "gas_filter", fitsMachine = getBurnsMethane,
        causes = { primary = {}, secondary = { "sf" } }, component = "FILTER_STRAINER", progress = 0.35
}, {
    { { "ENGINE_HESITATION_ODDS", 0.4, { amplitude = 0.6, duration = 300, motorLoad = 0.9 } },
        { "ENGINE_TORQUE_CHANGE", -0.03 } },
    { { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.7, duration = 400, motorLoad = 0.9 } },
        { "ENGINE_TORQUE_CHANGE", -0.09 }, { "ENGINE_STALLS_ODDS", 30.0 }, { "EXHAUST_UNBURNT", 0.15 } },
    { { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 0.7, duration = 500, motorLoad = 0.9 } },
        { "ENGINE_TORQUE_CHANGE", -0.09 }, { "ENGINE_STALLS_ODDS", 20.0 }, { "EXHAUST_UNBURNT", 0.25 },
        { "EXHAUST_SOOT", 0.15 } },
    { stopEngine({ starter = true }) }
})

defineFault("GAS_LINE_LEAK", {
    system = systems.FUEL, part = "gas_lines", fitsMachine = getBurnsMethane,
        causes = { primary = {}, secondary = { "sf" } }, component = "O_RING", progress = 0.8
}, {
    { { "ENGINE_HARD_START_CHANGE", 1 }, { "GAS_LEAK_NOISE_SYMPTOM", 0.3 } },
    { { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.6, duration = 300, motorLoad = 0.5 } },
        { "ENGINE_HARD_START_CHANGE", 2 }, { "ENGINE_STALLS_ODDS", 20.0 }, { "EXHAUST_UNBURNT", 0.2 },
        { "GAS_LEAK_NOISE_SYMPTOM", 0.5 } },
    { { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 0.7, duration = 500, motorLoad = 0.5 } },
        { "ENGINE_HARD_START_CHANGE", 3 }, { "ENGINE_STALLS_ODDS", 10.0 }, { "EXHAUST_UNBURNT", 0.35 },
        { "GAS_LEAK_NOISE_SYMPTOM", 0.8 } },
    { stopEngine({ starter = true }), { "GAS_LEAK_NOISE_SYMPTOM", 1.0 } }
})

defineFault("GAS_INJECTOR_MALFUNCTION", {
    system = systems.FUEL, part = "gas_injectors", fitsMachine = getBurnsMethane,
        causes = { primary = {}, secondary = {} }, component = "SOLENOID_VALVE", progress = 1.1, seenBy = "measure"
}, {
    { { "IDLE_HUNTING_SYMPTOM", 0.05, { period = 1800 } }, { "ENGINE_TORQUE_CHANGE", -0.09 },
        { "FUEL_CONSUMPTION_CHANGE", 0.09 }, { "EXHAUST_SOOT", 0.2 }, { "EXHAUST_UNBURNT", 0.15 },
        { "ENGINE_HESITATION_ODDS", 0.4, { amplitude = 0.6, duration = 300, motorLoad = 0.9 } } },
    { { "IDLE_HUNTING_SYMPTOM", 0.08, { period = 1500 } }, { "ENGINE_TORQUE_CHANGE", -0.17 },
        { "FUEL_CONSUMPTION_CHANGE", 0.15 }, { "ENGINE_STALLS_ODDS", 30.0 }, { "EXHAUST_SOOT", 0.4 },
        { "EXHAUST_UNBURNT", 0.3 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.8, duration = 400, motorLoad = 0.8 } },
        lamps = { { db.ENGINE, color.WARNING } } },
    { { "IDLE_HUNTING_SYMPTOM", 0.1, { period = 1800 } }, { "ENGINE_TORQUE_CHANGE", -0.33 },
        { "FUEL_CONSUMPTION_CHANGE", 0.25 }, { "ENGINE_HARD_START_CHANGE", 6 }, { "EXHAUST_SOOT", 0.7 },
        { "EXHAUST_UNBURNT", 0.5 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 500, motorLoad = 0.7 } },
        lamps = { { db.ENGINE, color.CRITICAL } } },
    { stopEngine({ starter = true }), lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("SPARK_PLUG_WEAR", {
    system = systems.ELECTRICAL, part = "spark_plugs", fitsMachine = getBurnsMethane, seenBy = "measure"
}, {
    { { "IDLE_HUNTING_SYMPTOM", 0.05, { period = 1800 } }, { "ENGINE_TORQUE_CHANGE", -0.09 },
        { "FUEL_CONSUMPTION_CHANGE", 0.09 }, { "EXHAUST_UNBURNT", 0.15 },
        { "ENGINE_HESITATION_ODDS", 0.4, { amplitude = 0.6, duration = 300, motorLoad = 0.9 } },
        durationShare = 0 },
    { { "IDLE_HUNTING_SYMPTOM", 0.08, { period = 1500 } }, { "ENGINE_TORQUE_CHANGE", -0.17 },
        { "FUEL_CONSUMPTION_CHANGE", 0.15 }, { "ENGINE_STALLS_ODDS", 30.0 }, { "EXHAUST_UNBURNT", 0.3 },
        { "ENGINE_HESITATION_ODDS", 0.3, { amplitude = 0.8, duration = 400, motorLoad = 0.8 } },
        durationShare = 0, lamps = { { db.ENGINE, color.WARNING } } },
    { { "IDLE_HUNTING_SYMPTOM", 0.1, { period = 1800 } }, { "ENGINE_TORQUE_CHANGE", -0.33 },
        { "FUEL_CONSUMPTION_CHANGE", 0.25 }, { "ENGINE_HARD_START_CHANGE", 6 }, { "EXHAUST_UNBURNT", 0.5 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 500, motorLoad = 0.7 } },
        durationShare = 0, lamps = { { db.ENGINE, color.CRITICAL } } },
    { { "IDLE_HUNTING_SYMPTOM", 0.1, { period = 1800 } }, { "ENGINE_TORQUE_CHANGE", -0.33 },
        { "FUEL_CONSUMPTION_CHANGE", 0.25 }, { "ENGINE_HARD_START_CHANGE", 12 }, { "ENGINE_STALLS_ODDS", 30.0 },
        { "EXHAUST_UNBURNT", 0.5 },
        { "ENGINE_HESITATION_ODDS", 0.2, { amplitude = 1.0, duration = 500, motorLoad = 0.7 } },
        lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("ADBLUE_PUMP_FAILURE", {
    system = systems.FUEL, part = "adblue_pump", fitsMachine = isAdBlueApplicable,
        causes = { primary = {}, secondary = { "sf" } }, component = "ADBLUE_MODULE_SERVICE_PROXY", seenBy = "measure"
}, {
    { { "SCR_DOSING_FAILURE", 1 }, durationShare = 4 / 7, lamps = { { db.ENGINE, color.WARNING } } }
})

defineFault("ADBLUE_DOSER_FAILURE", {
    system = systems.FUEL, part = "adblue_doser", fitsMachine = isAdBlueApplicable,
        causes = { primary = {}, secondary = {} }, component = "ADBLUE_DOSER_SERVICE_PROXY", seenBy = "measure"
}, {
    { { "SCR_DOSING_FAILURE", 1 }, durationShare = 4 / 7, lamps = { { db.ENGINE, color.WARNING } } }
})

defineFault("ADBLUE_FILTER_CLOGGING", {
    system = systems.FUEL, part = "adblue_filter", fitsMachine = isAdBlueApplicable, seenBy = "measure"
}, {
    { durationShare = 0 },
    { durationShare = 0, lamps = { { db.ENGINE, color.WARNING } } },
    { { "SCR_DOSING_FAILURE", 1 }, durationShare = 0, lamps = { { db.ENGINE, color.WARNING } } },
    { { "SCR_DOSING_FAILURE", 1 }, lamps = { { db.ENGINE, color.CRITICAL } } }
})

defineFault("NOX_SENSOR_FAILURE", {
    system = systems.FUEL, part = "nox_sensor", fitsMachine = isAdBlueApplicable,
        causes = { primary = { "sf" }, secondary = {} }, component = "NOX_TRANSDUCER_PROXY", seenBy = "measure"
}, {
    { { "NOX_MONITORING_FAILURE", 1 }, durationShare = 4 / 7, lamps = { { db.ENGINE, color.WARNING } } }
})

defineFault("PARTICULATE_FILTER_FAILURE", {
    system = systems.FUEL, part = "particulate_filter", fitsMachine = getHasParticulateFilter,
        causes = { primary = {}, secondary = {} }, component = "DPF_FILTER_STRAINER_PROXY", branches = 2, seenBy = "measure"
}, {
    { { "EXHAUST_SOOT", 0.2, branch = 1 } },
    { { "EXHAUST_SOOT", 0.4, branch = 1 }, lamps = { { db.DPF, color.WARNING } } },
    { { "EXHAUST_SOOT", 0.7, branch = 1 }, { "PARTICULATE_FILTER_BLOCKED", 1, branch = 2 },
        lamps = { { db.DPF, color.WARNING } } },
    { { "EXHAUST_SOOT", 0.7, branch = 1 }, { "PARTICULATE_FILTER_BLOCKED", 1, branch = 2 },
        lamps = { { db.DPF, color.CRITICAL } } }
})

defineFault("PARTICULATE_FILTER_SOOT_OVERLOAD", {
    isPartFault = false, system = systems.FUEL, part = "particulate_filter", fitsMachine = getHasParticulateFilter,
        isCanRepair = getIsParticulateFilterHeld
}, {
    { severity = MAJOR, description = "rms_fault_particulate_filter_soot_overload_stage1_description",
        discoveryChance = 1.0, lamps = { { db.DPF, color.WARNING }, { db.ENGINE, color.WARNING } } },
    { severity = CRITICAL, description = "rms_fault_particulate_filter_soot_overload_stage2_description",
        discoveryChance = 1.0, lamps = { { db.DPF, color.CRITICAL }, { db.ENGINE, color.CRITICAL } } }
})

defineFault("PARTICULATE_FILTER_ASH", {
    isPartFault = false, system = systems.FUEL, part = "particulate_filter", fitsMachine = getHasParticulateFilter
}, {
    { { "PARTICULATE_FILTER_BLOCKED", 1 }, severity = CRITICAL, description = "rms_fault_particulate_filter_ash_stage1_description",
        discoveryChance = 1.0, lamps = { { db.DPF, color.CRITICAL } } }
})

defineFault("TRACTION_BATTERY_CELL_FAULT", {
    system = systems.FUEL, part = "traction_battery", fitsMachine = getIsElectricMachine,
        causes = { primary = { "ddf", "bhf" }, secondary = {} }, component = "TRACTION_BATTERY", progress = 1.4,
        seenBy = "measure"
}, {
    { { "TRACTION_BATTERY_CAPACITY_CHANGE", -0.05 } },
    { { "TRACTION_BATTERY_CAPACITY_CHANGE", -0.12 }, { "ENGINE_TORQUE_CHANGE", -0.1 },
        lamps = { { db.TRACTION_BATTERY, color.WARNING } } },
    { { "TRACTION_BATTERY_CAPACITY_CHANGE", -0.25 }, { "ENGINE_TORQUE_CHANGE", -0.25 },
        { "ENGINE_STALLS_ODDS", 15.0 }, lamps = { { db.TRACTION_BATTERY, color.CRITICAL } } },
    { { "TRACTION_BATTERY_CAPACITY_CHANGE", -0.25 }, stopEngine(),
        lamps = { { db.TRACTION_BATTERY, color.CRITICAL }, { db.WARNING, color.CRITICAL } } }
})

defineFault("HV_CONTACTOR_FAILURE", {
    system = systems.FUEL, part = "hv_contactor", fitsMachine = getIsElectricMachine,
        causes = { primary = {}, secondary = {} }, component = "CIRCUIT_BREAKER", progress = 1.1, seenBy = "measure"
}, {
    { { "ENGINE_STALLS_ODDS", 60.0 } },
    { { "ENGINE_STALLS_ODDS", 30.0 }, lamps = { { db.TRACTION_BATTERY, color.WARNING } } },
    { { "ENGINE_STALLS_ODDS", 10.0 }, lamps = { { db.TRACTION_BATTERY, color.CRITICAL } } },
    { stopEngine(), lamps = { { db.TRACTION_BATTERY, color.CRITICAL } } }
})

---Tells whether the harvest runs
-- @param table vehicle vehicle
-- @return boolean isRunning true while it runs
local function isHarvestRunning(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.isHarvestRunning == true
end

---Returns the test of a harvester of one of the kinds
-- @param string ... harvest kinds
-- @return function test tells whether a vehicle is a harvester of one of them
local function forHarvestKinds(...)
    local kinds = {}
    for _, kind in ipairs({...}) do
        kinds[kind] = true
    end
    return function(vehicle)
        return kinds[RMS_Drivetrain.getHarvestKind(vehicle)] == true
    end
end

local isAnyHarvester = forHarvestKinds("grain", "forage", "beet", "potato", "cotton", "sugarcane", "grape", "vegetable")
local isGrainHarvester = forHarvestKinds("grain")
local isForageHarvester = forHarvestKinds("forage")
local isBeetHarvester = forHarvestKinds("beet")
local isRootHarvester = forHarvestKinds("beet", "potato")
local isPotatoHarvester = forHarvestKinds("potato")
local isCottonHarvester = forHarvestKinds("cotton")
local isSugarcaneHarvester = forHarvestKinds("sugarcane")
local isGrapeHarvester = forHarvestKinds("grape")
local isVegetableHarvester = forHarvestKinds("vegetable")

---Tells whether a beet harvester carries its topper itself, an attached head carrying its own
-- @param table vehicle vehicle
-- @return boolean isOrgan true when it carries it
local function isBeetHeadOrgan(vehicle)
    return isBeetHarvester(vehicle) and vehicle.spec_cutter ~= nil
end

---Tells whether a root harvester carries its lifting shares itself
-- @param table vehicle vehicle
-- @return boolean isOrgan true when it carries them
local function isLiftingShareOrgan(vehicle)
    return isRootHarvester(vehicle) and vehicle.spec_cutter ~= nil
end

---Tells whether a combine carries a straw chopper
-- @param table vehicle vehicle
-- @return boolean isOrgan true with one
local function isStrawChopperOrgan(vehicle)
    return isGrainHarvester(vehicle) and vehicle.spec_combine.chopper.isAvailable == true
end

local isHeaderHarvester = forHarvestKinds("grain", "forage")

---Tells whether the machine drives a header hitched to its feeder house
-- @param table vehicle vehicle
-- @return boolean isOrgan true when it drives one
local function isHeaderDriveOrgan(vehicle)
    if not isHeaderHarvester(vehicle) or vehicle.spec_attacherJoints == nil then
        return false
    end
    for _, joint in pairs(vehicle.spec_attacherJoints.attacherJoints) do
        if joint.jointType == AttacherJoints.JOINTTYPE_CUTTER or joint.jointType == AttacherJoints.JOINTTYPE_CUTTERHARVESTER then
            return true
        end
    end
    return false
end

---Tells whether the header turns
-- @param table vehicle vehicle
-- @return boolean isTurning true while it turns
local function getIsHeaderTurning(vehicle)
    if RMS_Utils.getIsSelfPropelledMower(vehicle) then
        return vehicle:getIsMotorStarted() and vehicle:getIsTurnedOn()
    end
    local drive = vehicle.spec_RealisticMechanicalSystems.headerDrive
    return drive ~= nil and drive.isTurning == true
end

---Returns the stages of a harvest organ by its symptom profile
-- @param string profile symptom profile
-- @return table stages stages as declared
local function getHarvestSymptoms(profile)
    ---Returns a throughput limit effect
    -- @param float value share of the throughput lost
    -- @return table effect effect
    local function throughput(value) return { "HARVEST_THROUGHPUT_LIMIT", value } end
    ---Returns a header belt squeal effect
    -- @param float value volume
    -- @return table effect effect
    local function squeal(value) return { "HEADER_BELT_SQUEAL_NOISE_SYMPTOM", value } end
    ---Returns a blockage effect
    -- @param float minutes mean time between two blockages (min)
    -- @return table effect effect
    local function blockage(minutes) return { "HARVEST_BLOCKAGE_ODDS", minutes } end
    ---Returns a grain loss effect
    -- @param float value share of the grain lost
    -- @return table effect effect
    local function grainLoss(value) return { "HARVEST_GRAIN_LOSS", value } end
    ---Returns a power demand effect
    -- @param float value share of power added
    -- @return table effect effect
    local function powerDemand(value) return { "HARVEST_POWER_DEMAND", value } end
    ---Returns a bearing noise effect
    -- @param float value volume
    -- @return table effect effect
    local function bearingNoise(value) return { "HARVEST_BEARING_NOISE_SYMPTOM", value } end
    ---Returns the effect stopping the harvest
    -- @return table effect effect
    local function stop() return { "HARVEST_FAILURE", 1.0 } end

    if profile == "feed" then
        return { { throughput(0.10) }, { throughput(0.15), blockage(30) }, { throughput(0.25), blockage(10) }, { stop() } }
    elseif profile == "loss" then
        return { { grainLoss(0.01) }, { grainLoss(0.02) }, { grainLoss(0.04), blockage(20) }, { stop() } }
    elseif profile == "flow" then
        return { { throughput(0.10) }, { throughput(0.15), grainLoss(0.01) }, { throughput(0.25), blockage(10) }, { stop() } }
    elseif profile == "chopper" then
        return { { powerDemand(0.03) }, { powerDemand(0.06) }, { powerDemand(0.10) }, { { "CHOPPER_FAILURE", 1.0 } } }
    elseif profile == "cutting" then
        return { { powerDemand(0.05) }, { powerDemand(0.10) }, { powerDemand(0.15), blockage(20) }, { stop() } }
    elseif profile == "basecut" then
        return { { throughput(0.11) }, { throughput(0.22) }, { throughput(0.33), blockage(20) }, { stop() } }
    elseif profile == "blower" then
        return { { throughput(0.05) }, { blockage(30) }, { blockage(10), grainLoss(0.01) }, { stop() } }
    elseif profile == "drive" then
        return { { throughput(0.05) }, { blockage(30) }, { throughput(0.15), blockage(10) }, { stop() } }
    elseif profile == "belt" then
        return { { throughput(0.05), squeal(0.3) }, { blockage(30), squeal(0.5) }, { throughput(0.15), blockage(10), squeal(0.8) }, { stop() } }
    elseif profile == "bearing" then
        return { { bearingNoise(0.7) }, { bearingNoise(1.2) }, { bearingNoise(1.7) }, { bearingNoise(1.7), stop() } }
    elseif profile == "driveline" then
        local bang = { "HEADER_SHAFT_BREAK_NOISE_SYMPTOM", 1.0 }
        return { { bearingNoise(0.7) }, { bearingNoise(1.2) }, { bearingNoise(1.7) }, { bearingNoise(1.7), stop(), bang } }
    elseif profile == "detector" then
        return { { { "METAL_DETECTOR_TRIP_ODDS", 30 } }, { { "METAL_DETECTOR_TRIP_ODDS", 10 } }, { stop() } }
    end
    -- the shares profile
    return { { grainLoss(0.01) }, { grainLoss(0.02), powerDemand(0.05) }, { grainLoss(0.04), powerDemand(0.10) }, { stop() } }
end

---Adds a harvest organ to the registry, def {part, fitsMachine, component, causes, symptoms, texts, shown by stage, ...}
-- @param string id breakdown
-- @param table def definition
local function addHarvestOrgan(id, def)
    local stages = getHarvestSymptoms(def.symptoms)
    for index, stage in ipairs(stages) do
        stage.lamps = def.lamps
        stage.hint = def.shown ~= nil and def.shown[index] or nil
    end
    defineFault(id, { system = systems.HARVEST, part = def.part, fitsMachine = def.fitsMachine,
        getCanWorsen = def.getCanWorsen or isHarvestRunning, causes = def.causes, component = def.component, texts = def.texts,
        progress = def.progress, wearsWhileDriven = def.wearsWhileDriven, wearsByCausesOnly = def.wearsByCausesOnly,
        seenBy = def.seenBy, remainsUsable = def.remainsUsable }, stages)
end

---Returns the causes of a harvest organ, harvest effort first
-- @param table primary primary causes
-- @param table? secondary secondary causes
-- @return table causes primary and secondary causes
local function causes(primary, secondary)
    table.insert(primary, 1, "hef")
    return { primary = primary, secondary = secondary or {} }
end

addHarvestOrgan("HARVEST_DRIVE_BELT_WEAR", { part = "harvest_drive_belts", fitsMachine = isAnyHarvester, component = "DRIVE_BELT",
    causes = causes({ "hwf" }), symptoms = "drive", texts = "harvest_drive_belt_wear",
    shown = { [2] = true, [3] = true, [4] = true } })
addHarvestOrgan("HARVEST_DRIVE_BEARING_WEAR", { part = "harvest_drive_bearings", fitsMachine = isAnyHarvester, component = "ROLLER_BEARING",
    causes = causes({ "lubf" }), symptoms = "bearing", texts = "harvest_drive_bearing_wear", progress = 1.2 })

addHarvestOrgan("HEADER_DRIVE_BELT_WEAR", { part = "header_drive_belt", fitsMachine = isHeaderDriveOrgan, component = "DRIVE_BELT",
    causes = { primary = {}, secondary = {} }, symptoms = "belt", texts = "header_drive_belt_wear",
    getCanWorsen = getIsHeaderTurning, wearsWhileDriven = getIsHeaderTurning, shown = { [2] = true, [3] = true, [4] = true } })
addHarvestOrgan("HEADER_SLIP_CLUTCH_WEAR", { part = "header_slip_clutch", fitsMachine = isHeaderDriveOrgan, component = "FRICTION_CLUTCH",
    causes = { primary = { "hdef", "hdlf" }, secondary = {} }, symptoms = "drive", texts = "header_slip_clutch_wear",
    getCanWorsen = getIsHeaderTurning, wearsByCausesOnly = true })
addHarvestOrgan("HEADER_DRIVE_SHAFT_WEAR", { part = "header_drive_shaft",
    fitsMachine = function(vehicle) return RMS_Utils.getIsSelfPropelledMower(vehicle) or isHeaderDriveOrgan(vehicle) end,
    component = "PTO_OUTPUT_SHARED_BUDGET", causes = { primary = { "hdlf" }, secondary = {} }, symptoms = "driveline",
    texts = "header_drive_shaft_wear", progress = 1.2, getCanWorsen = getIsHeaderTurning, wearsWhileDriven = getIsHeaderTurning,
    shown = { [4] = true } })

addHarvestOrgan("FEEDER_CHAIN_WEAR", { part = "feeder_chain", fitsMachine = isGrainHarvester, component = "FEEDER_CHAIN",
    causes = causes({ "hstf", "lubf" }), symptoms = "feed", texts = "feeder_chain_wear" })
addHarvestOrgan("FEED_ACCELERATOR_WEAR", { part = "feed_accelerator", fitsMachine = isGrainHarvester, component = "FEED_ACCELERATOR",
    causes = causes({ "hstf" }), symptoms = "feed", texts = "feed_accelerator_wear" })
addHarvestOrgan("THRESHING_BAR_WEAR", { part = "threshing_bars", fitsMachine = isGrainHarvester, component = "THRESHING_BARS",
    causes = causes({ "hstf", "hrf" }), symptoms = "loss", texts = "threshing_bar_wear" })
addHarvestOrgan("CONCAVE_WEAR", { part = "concave", fitsMachine = isGrainHarvester, component = "CONCAVE",
    causes = causes({ "hstf", "hrf" }), symptoms = "loss", texts = "concave_wear" })
addHarvestOrgan("SEPARATION_WEAR", { part = "separation", fitsMachine = isGrainHarvester, component = "SEPARATION_ELEMENTS",
    causes = causes({ "hwf" }), symptoms = "loss", texts = "separation_wear" })
addHarvestOrgan("CLEANING_SIEVE_WEAR", { part = "cleaning_sieves", fitsMachine = isGrainHarvester, component = "CLEANING_SIEVES",
    causes = causes({}, { "hwf" }), symptoms = "loss", texts = "cleaning_sieve_wear" })
addHarvestOrgan("GRAIN_ELEVATOR_WEAR", { part = "grain_elevators", fitsMachine = isGrainHarvester, component = "GRAIN_ELEVATOR",
    causes = causes({ "hgf" }, { "lubf" }), symptoms = "flow", texts = "grain_elevator_wear" })
addHarvestOrgan("STRAW_CHOPPER_WEAR", { part = "straw_chopper", fitsMachine = isStrawChopperOrgan, component = "STRAW_CHOPPER_KNIVES",
    causes = causes({ "hsf", "hwf" }, { "hstf" }), symptoms = "chopper", texts = "straw_chopper_wear",
    shown = { [3] = true, [4] = true }, remainsUsable = true })

addHarvestOrgan("FEED_ROLL_WEAR", { part = "feed_rolls", fitsMachine = isForageHarvester, component = "FEED_ROLLS",
    causes = causes({ "hstf" }), symptoms = "feed", texts = "feed_roll_wear" })
addHarvestOrgan("METAL_DETECTOR_FAILURE", { part = "metal_detector", fitsMachine = isForageHarvester, component = "TRANSDUCER",
    causes = causes({}), symptoms = "detector", texts = "metal_detector_failure", seenBy = "measure",
    lamps = { { db.WARNING, color.WARNING } } })

defineFault("HEADER_ENGAGE_FAILURE", {
    system = systems.HARVEST, part = "header_engage_clutch", fitsMachine = isHeaderEngageApplicable,
        causes = { primary = {}, secondary = {} }, component = "SOLENOID_VALVE", seenBy = "measure"
}, {
    { { "HEADER_ENGAGE_BLOCKED", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})

defineFault("UNLOADING_AUGER_SOLENOID_FAILURE", {
    system = systems.HARVEST, part = "unloading_auger_solenoid", fitsMachine = isUnloadingAugerApplicable,
        causes = { primary = {}, secondary = {} }, component = "SOLENOID_VALVE", seenBy = "measure"
}, {
    { { "UNLOADING_AUGER_BLOCKED", 1 }, severity = MAJOR, lamps = { { db.WARNING, color.WARNING } } }
})
addHarvestOrgan("CUTTERHEAD_WEAR", { part = "cutterhead", fitsMachine = isForageHarvester, component = "CUTTERHEAD",
    causes = causes({ "hstf" }), symptoms = "cutting", texts = "cutterhead_wear" })
addHarvestOrgan("FORAGE_KNIFE_WEAR", { part = "forage_knives", fitsMachine = isForageHarvester, component = "FORAGE_KNIVES",
    causes = causes({ "hstf" }), symptoms = "cutting", texts = "forage_knife_wear" })
addHarvestOrgan("SHEAR_BAR_WEAR", { part = "shear_bar", fitsMachine = isForageHarvester, component = "SHEAR_BAR",
    causes = causes({ "hstf" }), symptoms = "cutting", texts = "shear_bar_wear" })
addHarvestOrgan("CROP_PROCESSOR_WEAR", { part = "crop_processor", fitsMachine = isForageHarvester, component = "CROP_PROCESSOR",
    causes = causes({ "hgf" }), symptoms = "cutting", texts = "crop_processor_wear" })
addHarvestOrgan("CROP_ACCELERATOR_WEAR", { part = "crop_accelerator", fitsMachine = isForageHarvester, component = "CROP_ACCELERATOR",
    causes = causes({ "hgf" }), symptoms = "blower", texts = "crop_accelerator_wear" })
addHarvestOrgan("DISCHARGE_SPOUT_WEAR", { part = "discharge_spout", fitsMachine = isForageHarvester, component = "DISCHARGE_SPOUT",
    causes = causes({ "hgf" }), symptoms = "blower", texts = "discharge_spout_wear", shown = { [3] = true, [4] = true } })

addHarvestOrgan("BEET_TOPPER_WEAR", { part = "beet_topper", fitsMachine = isBeetHeadOrgan, component = "STRAW_CHOPPER_KNIVES",
    causes = causes({ "hstf" }), symptoms = "loss", texts = "harvest_pickup_wear", shown = { [4] = "broken_part" } })
addHarvestOrgan("LIFTING_SHARE_WEAR", { part = "lifting_shares", fitsMachine = isLiftingShareOrgan, component = "SEPARATION_ELEMENTS",
    causes = causes({ "hstf" }), symptoms = "shares", texts = "lifting_share_wear", shown = { [3] = true, [4] = true } })
addHarvestOrgan("BEET_CLEANING_WEAR", { part = "beet_cleaning", fitsMachine = isBeetHarvester, component = "CONCAVE",
    causes = causes({ "hstf" }, { "hwf" }), symptoms = "loss", texts = "harvest_cleaning_wear",
    shown = { [3] = true, [4] = true } })
addHarvestOrgan("ROOT_ELEVATOR_WEAR", { part = "root_elevator", fitsMachine = isBeetHarvester, component = "FEEDER_CHAIN",
    causes = causes({ "hstf" }, { "lubf" }), symptoms = "feed", texts = "harvest_conveyor_wear", shown = { [4] = "broken_part" } })
addHarvestOrgan("HOPPER_FLOOR_WEAR", { part = "hopper_floor", fitsMachine = isRootHarvester, component = "GRAIN_ELEVATOR",
    causes = causes({}, { "lubf" }), symptoms = "flow", texts = "harvest_unloading_wear" })
addHarvestOrgan("SIEVE_WEB_WEAR", { part = "sieve_webs", fitsMachine = isPotatoHarvester, component = "FEEDER_CHAIN",
    causes = causes({ "hstf" }, { "lubf" }), symptoms = "feed", texts = "harvest_conveyor_wear", shown = { [4] = "broken_part" } })
addHarvestOrgan("HAULM_SEPARATOR_WEAR", { part = "haulm_separator", fitsMachine = isPotatoHarvester, component = "CONCAVE",
    causes = causes({ "hstf" }, { "hwf" }), symptoms = "loss", texts = "harvest_cleaning_wear" })

addHarvestOrgan("PICKING_UNIT_WEAR", { part = "picking_units", fitsMachine = isCottonHarvester, component = "FORAGE_KNIVES",
    causes = causes({}), symptoms = "loss", texts = "harvest_pickup_wear" })
addHarvestOrgan("SPINDLE_MOISTENER_WEAR", { part = "spindle_moistener", fitsMachine = isCottonHarvester, component = "DRIVE_BELT",
    causes = causes({}), symptoms = "loss", texts = "harvest_pickup_wear" })
addHarvestOrgan("COTTON_FAN_WEAR", { part = "cotton_fan", fitsMachine = isCottonHarvester, component = "CLEANING_SIEVES",
    causes = causes({}), symptoms = "loss", texts = "harvest_cleaning_wear" })
addHarvestOrgan("MODULE_BUILDER_WEAR", { part = "module_builder", fitsMachine = isCottonHarvester, component = "DRIVE_BELT",
    causes = causes({}), symptoms = "flow", texts = "harvest_unloading_wear" })

addHarvestOrgan("BASE_CUTTER_WEAR", { part = "base_cutters", fitsMachine = isSugarcaneHarvester, component = "FORAGE_KNIVES",
    causes = causes({ "hstf" }), symptoms = "basecut", texts = "base_cutter_wear", shown = { [3] = true, [4] = true } })
addHarvestOrgan("CANE_FEED_ROLL_WEAR", { part = "cane_feed_rolls", fitsMachine = isSugarcaneHarvester, component = "FEED_ROLLS",
    causes = causes({ "hstf" }), symptoms = "feed", texts = "feed_roll_wear" })
addHarvestOrgan("CANE_CHOPPER_WEAR", { part = "cane_chopper", fitsMachine = isSugarcaneHarvester, component = "FORAGE_KNIVES",
    causes = causes({}), symptoms = "cutting", texts = "forage_knife_wear" })
addHarvestOrgan("CANE_EXTRACTOR_WEAR", { part = "cane_extractor", fitsMachine = isSugarcaneHarvester, component = "CROP_ACCELERATOR",
    causes = causes({}), symptoms = "loss", texts = "harvest_cleaning_wear" })
addHarvestOrgan("CANE_ELEVATOR_WEAR", { part = "cane_elevator", fitsMachine = isSugarcaneHarvester, component = "GRAIN_ELEVATOR",
    causes = causes({}, { "lubf" }), symptoms = "feed", texts = "harvest_conveyor_wear", shown = { [4] = "broken_part" } })

addHarvestOrgan("SHAKER_WEAR", { part = "shaker", fitsMachine = isGrapeHarvester, component = "THRESHING_BARS",
    causes = causes({}), symptoms = "loss", texts = "harvest_pickup_wear", shown = { [4] = "broken_part" } })
addHarvestOrgan("CATCHING_SCALE_WEAR", { part = "catching_scales", fitsMachine = isGrapeHarvester, component = "GRAIN_ELEVATOR",
    causes = causes({}), symptoms = "loss", texts = "harvest_pickup_wear", shown = { [4] = "broken_part" } })
addHarvestOrgan("BUCKET_CONVEYOR_WEAR", { part = "bucket_conveyors", fitsMachine = isGrapeHarvester, component = "GRAIN_ELEVATOR",
    causes = causes({}, { "lubf" }), symptoms = "feed", texts = "harvest_conveyor_wear" })
addHarvestOrgan("CLEANING_FAN_WEAR", { part = "cleaning_fans", fitsMachine = isGrapeHarvester, component = "CLEANING_SIEVES",
    causes = causes({}), symptoms = "loss", texts = "harvest_cleaning_wear" })
addHarvestOrgan("DESTEMMER_WEAR", { part = "destemmer", fitsMachine = isGrapeHarvester, component = "CLEANING_SIEVES",
    causes = causes({}), symptoms = "loss", texts = "harvest_cleaning_wear" })

addHarvestOrgan("VEGETABLE_PICKER_WEAR", { part = "vegetable_picker", fitsMachine = isVegetableHarvester, component = "THRESHING_BARS",
    causes = causes({}), symptoms = "loss", texts = "harvest_pickup_wear", shown = { [4] = "broken_part" } })
addHarvestOrgan("VEGETABLE_CLEANING_WEAR", { part = "vegetable_cleaning", fitsMachine = isVegetableHarvester, component = "CLEANING_SIEVES",
    causes = causes({}), symptoms = "loss", texts = "harvest_cleaning_wear" })
addHarvestOrgan("VEGETABLE_ELEVATOR_WEAR", { part = "vegetable_elevators", fitsMachine = isVegetableHarvester, component = "GRAIN_ELEVATOR",
    causes = causes({}, { "lubf" }), symptoms = "feed", texts = "harvest_conveyor_wear", shown = { [4] = "broken_part" } })
