-- Copyright © 2026 Squallqt. All rights reserved.

local LAMP_LIFE_FACTOR = 2

---Configuration of the mod: tuned values and the settings the savegame keeps
RMS_Config = {
    CONFIG_VERSION = 1,

    DEBUG = false,

    ON_UPDATE_DELAY = 100,

    UPDATE_VEHICLE_STATE_DELAY_ONE = 50,
    UPDATE_VEHICLE_STATE_DELAY_TWO = 200,
    UPDATE_VEHICLE_STATE_DELAY_THREE = 500,
    ROOF_RAYCAST_INTERVAL = 5000,
    ROOF_RAYCAST_DISTANCE = 40,
    ROOF_RAYCAST_START_OFFSET = 1,
    ROOF_STATIONARY_SPEED_LIMIT = 0.5,
    
    CORE_UPDATE_DELAY = 250,
    META_UPDATE_DELAY = 30000,

    CORE = {
        REFERENCE_SERVICE_WEAR = 0.1,
        REFERENCE_SYSTEMS_WEAR = 0.01,
        BASE_SERVICE_WEAR = 0.05,
        BASE_SYSTEMS_WEAR = 0.01,

        SERVICE_EXPIRED_THRESHOLD = 0.5,
        DUE_SOON_RATIO = 0.8,
        SERVICE_EXPIRED_KNEE = { engine = { 1.3, 1.7 }, transmission = { 1.3, 1.7 }, hydraulics = { 1.3, 1.7 },
            cooling = { 1.3, 1.7 } },
        SERVICE_EXPIRED_DOUBLING = 0.4,
        OUTDOOR_LIFE_SHARE_PER_YEAR = { TRACTOR = 0.0149, COMBINE = 0.087 },

        SYSTEM_WEIGHTS = { engine = 0.22, transmission = 0.16, hydraulics = 0.12, cooling = 0.12, electrical = 0.10, chassis = 0.10,
            fuel = 0.08, pto = 0.06, harvest = 0.13 },

        OVERLOAD_WEAR_RATE = 0.048,

        HEAT_HALVING_K = 10,
        DAYS_PER_MONTH = 30.4,

        LUGGING_RPM_RANGE_THRESHOLD = 0.25,

        ENGINE_FACTOR_DATA = {
            MOTOR_IDLING_MULTIPLIER = 0.5,
            SERVICE_EXPIRED_MULTIPLIER = 1.0,
            SERVICE_EXPIRED_MAX = 6,
            MOTOR_IDLING_THRESHOLD = 0.05,
            MOTOR_OVERLOADED_THRESHOLD = 1.0,
            SHOWN_LOAD_TAU = 0.45,
            FRICTION_TORQUE = { { 850, 0.06 }, { 1000, 0.07 }, { 1200, 0.07 }, { 1300, 0.08 }, { 1500, 0.08 }, { 1600, 0.09 },
                { 1700, 0.09 }, { 1800, 0.10 }, { 1900, 0.10 }, { 2000, 0.11 }, { 2100, 0.12 } }, -- rpm, share of the peak torque
            ACCESSORY_TORQUE = 0.07,
            VARIATOR_DROOP = 0.04,
            VARIATOR_DROOP_RATE = 2,
            VARIATOR_DROOP_LOAD = 0.97,
            VARIATOR_DROOP_RELEASE_TIME = 1,
            VARIATOR_DROOP_SPEED_MARGIN = 0.3,
            VARIATOR_DROOP_MIN_SPEED = 2,
            TORQUE_LIFE_EXPONENT = 10 / 3,
            LUGGING_MULTIPLIER = 3.0,
            LUGGING_MOTORLOAD_THRESHOLD = 0.80,
            COLD_MOTOR_TEMP_THRESHOLD = 55,
            COLD_MOTOR_WEAR_SLOPE = 0.032,
            COLD_MOTOR_MEASURED_MIN = 18,
            OVERHEAT_MOTOR_THRESHOLD = 94,
            OVERHEAT_MOTOR_WARNING = 105,
            OVERHEAT_MOTOR_WARNING_LOAD = 0.3,
            AIR_FILTER_CLOGGING_MULTIPLIER = 0.8,
            AIR_FILTER_CLOGGING_THRESHOLD = 0.5
        },

        TRANSMISSION_FACTOR_DATA = {
            TRANSMISSION_IDLING_MULTIPLIER = 0.5,
            SERVICE_EXPIRED_MULTIPLIER = 1.0,
            SERVICE_EXPIRED_MAX = 4,
            TORQUE_LIFE_EXPONENT = 4,
            LUGGING_MULTIPLIER = 10.0,
            LUGGING_MOTORLOAD_THRESHOLD = 0.80,
            WHEEL_SLIP_MULTIPLIER = 10.0,
            WHEEL_SLIP_THRESHOLD = 0.12,
            COLD_TRANSMISSION_THRESHOLD = 10,
            OVERHEAT_TRANSMISSION_THRESHOLD = 93,
            OVERHEAT_TRANSMISSION_WARNING = 95,
            OIL_LAMP_TEMP = 105,
        },

        HYDRAULICS_FACTOR_DATA = {
            SERVICE_EXPIRED_MULTIPLIER = 1.0,
            SERVICE_EXPIRED_MAX = 3,
            PUMP_WEAR_RATE = 0.5,
            COLD_OIL_THRESHOLD = -5,
            HOT_OIL_THRESHOLD = 82,
            VIB_FULL_LIFT_MASS_RATIO = 0.33,
            FILTER_BYPASS_STAGE = 2,
            FILTER_BYPASS_MULTIPLIER = 1.6
        },

        PTO_FACTOR_DATA = {
            SERVICE_EXPIRED_MULTIPLIER = 0.28,
            SERVICE_EXPIRED_MAX = 0.73,
            LOAD_FACTOR_THRESHOLD = 0.60,
            LOAD_FACTOR_FULL_EFFECT = 0.90,
            LOAD_FACTOR_MULTIPLIER = 2.9,
            OVERLOAD_FACTOR_FULL_EFFECT = 1.20,
            OVERLOAD_FACTOR_MULTIPLIER = 6.1,
            SHAFT_ANGLE_REFERENCE = 5,
            SHAFT_CONTINUOUS_ANGLE = 25,
            SHAFT_CROSS_LIFE = { { 3, 422 }, { 5, 300 }, { 7, 221 }, { 10, 150 }, { 12, 121 },
                { 15, 90 }, { 17, 74 }, { 20, 53 }, { 22, 41 }, { 25, 27 } },
            SHAFT_TORQUE_EXPONENT = 3,
            SHAFT_WIDE_BOTH_ENDS = { walterscheidWWZ = true, walterscheidW_SC25 = true },
            ENGAGEMENT_SHOCK_RPM_THRESHOLD = 0.25,
            ENGAGEMENT_MIN_SIZE = 0.25
        },

        HARVEST_FACTOR_DATA = {
            BASE_RATE = 1 / 0.65,
            CHOPPER_SHARE = 0.20,
            SMALL_GRAIN = { a = 20, c = 3.6 },
            ENGINE_MOG_ENERGY = 7.8,
            THRESHING_SHARE = 0.20,
            THRESHING_HEADER_SHARE = 0.104,
            UNLOADING_SHARE = 0.18,
            MAIZE = { a = 35, c = 1.6 },
            FORAGE = { a = 6, c = 3.3 },
            WILTED_FORAGE = { a = 6, c = 4.0 },
            WIDTH_POWER = { beet = { b = 4.2, draft = 5.6 }, potato = { b = 10.7, draft = 11.6 }, cotton = { b = 9.3, draft = 0 } },
            MOG_PER_GRAIN = { WHEAT = 1.23, BARLEY = 1.24, OAT = 1.24, CANOLA = 1.40, SOYBEAN = 1.0, SORGHUM = 0.6, RICE = 1.7,
                RICELONGGRAIN = 1.7 },
            FORAGE_DRY_MATTER = 0.35,
            WHOLE_PLANT_STRAW_RATIO = 0.5,
            STONE_CUT_HEIGHT = 0.20,
            CHOPPER_ENERGY = 1.75,
            WET_MULTIPLIER = 1.0,
            RICE_MULTIPLIER = 0.5,
            MAX_GRAIN_LOSS = 0.15,
            MIN_CUTTING_SPEED = 0.5,
            LOAD_TICK_SHARE = 0.05,
            FILL_TIME = 7,
            SHOWN_LOAD_STOP_TAU = 0.2,
            FIELD_RESISTANCE = 0.085,
            ROAD_RESISTANCE = 0.020,
            FIELD_DRIVE_EFFICIENCY = { { 0.034, 0.33 }, { 0.068, 0.41 }, { 0.108, 0.47 }, { 0.149, 0.50 }, { 0.189, 0.52 } }, -- share of the engine
            ROAD_DRIVE_EFFICIENCY = { { 0.047, 0.26 }, { 0.068, 0.32 }, { 0.108, 0.37 }, { 0.162, 0.40 }, { 0.230, 0.44 }, { 0.324, 0.47 } },
            HEADER_POWER = 1.0,
            KINDS = {
                HARVESTERS = "grain", RICEHARVESTERS = "grain", FORAGEHARVESTERS = "forage",
                BEETHARVESTERS = "beet", POTATOHARVESTING = "potato", COTTONHARVESTERS = "cotton",
                SUGARCANEHARVESTERS = "sugarcane", GRAPEHARVESTERS = "grape", OLIVEHARVESTERS = "grape",
                VEGETABLEHARVESTERS = "vegetable", GREENBEANHARVESTERS = "vegetable", PEAHARVESTERS = "vegetable",
                SPINACHHARVESTERS = "vegetable"
            }
        },

        TOOL_POWER = {
            SOIL = {
                plough = { F = 0.70, A = 652, B = 0, C = 5.1, depth = 20.3, typicalSpeed = 7.0 },
                subsoiler = { F = 0.70, A = 226, B = 0, C = 1.8, spacing = 0.762, depth = 38.1, typicalSpeed = 7.2 },
                chisel = { F = 0.85, A = 123, B = 7.3, C = 0, spacing = 0.305, depth = 16.5, typicalSpeed = 8.0 },
                fieldCultivator = { F = 0.85, A = 32, B = 1.9, C = 0, spacing = 0.152, depth = 10.2, typicalSpeed = 11.0 },
                disc = { F = 0.88, A = 216, B = 11.2, C = 0, depth = 12.7, typicalSpeed = 10.0 },
                roller = { F = 1.0, A = 600, B = 0, C = 0, depth = 1 },
                hoe = { F = 0.85, A = 140, B = 7.0, C = 0, spacing = 0.75, depth = 7.6, typicalSpeed = 8.0 },
                tineWeeder = { F = 1.0, A = 250, B = 0, C = 0, depth = 1 },
                pneumaticDrill = { F = 1.0, A = 3700, B = 0, C = 0, depth = 1 },
                drillNarrow = { F = 1.0, A = 400, B = 0, C = 0, spacing = 0.125, depth = 1 },
                drillMedium = { F = 1.0, A = 300, B = 0, C = 0, spacing = 0.125, depth = 1 },
                drillWide = { F = 1.0, A = 200, B = 0, C = 0, spacing = 0.125, depth = 1 },
                vegetableNarrow = { F = 1.0, A = 400, B = 0, C = 0, spacing = 0.1875, depth = 1 },
                vegetableMedium = { F = 1.0, A = 300, B = 0, C = 0, spacing = 0.1875, depth = 1 },
                vegetableWide = { F = 1.0, A = 200, B = 0, C = 0, spacing = 0.1875, depth = 1 },
                planterMounted = { F = 1.0, A = 500, B = 0, C = 0, spacing = 0.75, depth = 1 },
                planterDrawn = { F = 1.0, A = 900, B = 0, C = 0, spacing = 0.75, depth = 1 }
            }, -- draft N per unit and cm, spacing m, depth cm, speed km/h
            DRILL_WIDTHS = { 2.4, 3.7 }, -- m
            ENGINE_TO_DRAWBAR = 0.648,
            ROTOR = { EMPTY = 2.65, PER_SPEED = 2.66 }, -- kW per m, per m and m/s
            WIDTH_POWER = { mower = 5.0, tedder = 1.5, windrower = 2.0, mulcher = 10 }, -- kW per m
            SQUARE_BALER = { BASE = 4, PER_TON = 1.3, STRAW_MULTIPLIER = 1.2, PEAK_SHARE = 0.2704, DECAY = 0.277, PERIOD = 1304 },
            ROUND_BALER = { EMPTY = 5, START = 20, FULL = { GRASS_WINDROW = 45, DRYGRASS_WINDROW = 35, STRAW = 40 } }, -- kW
            INTAKE_WINDOW = 2000, -- ms
            FORAGE_WAGON = { EMPTY = 3.4, BASE = 17.2, PER_DRY_TON = 4.0, UNLOADING = 18.8 },
            DRY_MATTER = { GRASS_WINDROW = 0.35, DRYGRASS_WINDROW = 0.86, STRAW = 0.86 },
            MIXER = { EMPTY = 12.8, PER_TON = 7.5 },
            SPREADER_PER_KG_MIN = 0.0312,
            MANURE_SPREADER_PER_TON = 0.2, -- kWh per t
            SPRAYER_PRESSURE = 3, -- bar
            SPRAYER_PUMP_EFFICIENCY = 0.86,
            SEED_FAN = 7.3,
            STRAW_BLOWER = 37
        },

        HEADER_DRIVE = {
            SLIP_EFFORT = 2,
            START_INERTIA_RATIO = 9,
            ENGAGEMENT_TIME_S = 0.2,
            HELD_RPM_MARGIN = 150,
            SEIZE_DAYS = 14
        },

        COOLING_FACTOR_DATA = {
            COOLING_IDLING_MULTIPLIER = 0.5,
            SERVICE_EXPIRED_MULTIPLIER = 1.0,
            SERVICE_EXPIRED_MAX = 4,
            HIGH_COOLING_FACTOR_MULTIPLIER = 1.5,
            HIGH_COOLING_FACTOR_THRESHOLD = 0.95,
            HIGH_COOLING_TEMP_MARGIN = 3,
            OVERHEAT_FACTOR_THRESHOLD = 100,
            ELECTRIC_OVERHEAT_MULTIPLIER = 50.0,
            COLD_SHOCK_FACTOR_MULTIPLIER = 30.0,
            COLD_SHOCK_FACTOR_THRESHOLD = 50
        },

        ELECTRICAL_FACTOR_DATA = {
            CRANKING_STRESS_MULTIPLIER = 5.0,
            VIB_FACTOR_THRESHOLD = 0.03,
            VIB_FACTOR_MAX_SIGNAL = 0.07,
            VIB_FACTOR_MULTIPLIER = 0.25
        },

        CHASSIS_FACTOR_DATA = {
            GROSS_TRACTION = { scale = 0.88, mobility = 0.1, slip = 7.5, base = 0.04 },
            FIELD_MOBILITY = 55,
            HARD_MOBILITY = 80,
            CHASSIS_IDLING_MULTIPLIER = 0.5,
            VIB_FACTOR_THRESHOLD = 0.03,
            VIB_FACTOR_MAX_SIGNAL = 0.07,
            VIB_FACTOR_MULTIPLIER = 1.0,
            VIB_FATIGUE_EXPONENT = 3,
            STEER_LOAD_FACTOR_MULTIPLIER = 1.33,
            STEER_LOCK_MULTIPLIER = 1.0,
            STEER_LOAD_SPEED_THRESHOLD = 4.0,
            STEER_LOAD_RATE_DEADZONE = 0.02,
            STEER_LOAD_AXLE_RATIO_MAX = 3.0,
            STEER_PLAY_KICK_GAIN = 3.0,
            STEER_PLAY_FULL_SPEED = 30.0,
            STEER_PLAY_RECENTER_TIME = 0.6,
            STEER_STOP_BLEND = 4.0,
            STEER_SHIMMY_MIN_PLAY = 2.0,
            STEER_SHIMMY_SPEED_MIN = 25.0,
            STEER_SHIMMY_SPEED_PEAK = 35.0,
            STEER_SHIMMY_SPEED_MAX = 45.0,
            STEER_SHIMMY_FREQUENCY = 6.0,
            STEER_SHIMMY_SHARE = 0.4,
            STEER_FREE_FLUTTER_ANGLE = 12.0,
            STEER_FREE_FLUTTER_SPEED_MIN = 8.0,
            STEER_FREE_FLUTTER_SPEED_MAX = 25.0,
            STEER_FREE_ARTICULATION_PLAY = 6.0,
            TERRAIN_IMPACT_MIN_SPEED_LOSS = 10.0,
            TERRAIN_IMPACT_DAMAGE_PER_KMH = 1 / 120000,
            TERRAIN_IMPACT_MAX_DAMAGE = 1 / 2400,
            BRAKE_MASS_FACTOR_MULTIPLIER = 4.5,
            BRAKE_MASS_SPEED_THRESHOLD = 2.0,
            BRAKE_PEDAL_THRESHOLD = 0.15,
            HEAVY_TRAILER_MASS_RATIO_THRESHOLD = 4.5,
            HEAVY_TRAILER_MASS_RATIO_FULL_EFFECT = 6,
            HEAVY_TRAILER_TRUCK_MASS_RATIO_THRESHOLD = 6.0,
            HEAVY_TRAILER_TRUCK_MASS_RATIO_FULL_EFFECT = 3.0,
        },

        FUEL_FACTOR_DATA = {
            LOW_FUEL_FACTOR_MULTIPLIER = 4.0,
            LOW_FUEL_THRESHOLD = 0.20,
            COLD_FUEL_THRESHOLD = 5,
            IDLE_DEPOSIT_SPEED_THRESHOLD = 0.5,
            IDLE_DEPOSIT_LOAD_THRESHOLD = 0.3,
            IDLE_DEPOSIT_FACTOR_MULTIPLIER = 0.8,
            IDLE_DEPOSIT_FACTOR_TIMER_THRESHOLD = 60,
            IDLE_DEPOSIT_FACTOR_MAX_TIMER = 360,
            HIGH_PRESSURE_FACTOR_MULTIPLIER = 1.0,
            HIGH_PRESSURE_FACTOR_THRESHOLD = 0.8,
        },

        DIRECT_FAILURES = {
            ENGINE_HEAT = { limit = 115, release = 105 },
            TRANSMISSION_HEAT = { limit = 110, release = 95 },
            HYDRAULIC_HEAT = { limit = 104, release = 82 },
            PTO_SHAFT_ANGLE = { limit = 35, release = 25 },
            PTO_SHAFT_ANGLE_TURNING = { limit = 45, release = 25 },
            PTO_SHAFT_ANGLE_WIDE = { limit = 80, release = 25 },
        },

        REPEAT_BREAKDOWN_TIME = 1.3 * 3600000,
        USED_VEHICLE_HISTORY = {
            DAMAGE_MIN = 0.2,
            DAMAGE_MAX = 0.6,
            LIT_SHARE = 0.5,
            BASE_RATES = { engine = 1, transmission = 1, hydraulics = 0.5, cooling = 1, electrical = 1, chassis = 1, fuel = 1, pto = 1, harvest = 1 },
            WORK_CAUSES = { hydraulics = { of = 0.5 }, pto = { plf = 0.24 } },
            OWNERS = {
                careful = { serviceIntervals = 1, airFilterWear = 0, greasingWear = 0 },
                irregular = { serviceIntervals = 1, airFilterWear = 0.064, greasingWear = 0.14 },
                neglected = { serviceIntervals = 2, airFilterWear = 0.419, greasingWear = 1.333 },
            },
        },
        RESALE = {
            CLASSES = {
                TRACTOR_SMALL  = { c1 = 0.981, c2 = 0.093, c3 = 0.0058, hoursPerYear = 400 },
                TRACTOR_MEDIUM = { c1 = 0.942, c2 = 0.100, c3 = 0.0008, hoursPerYear = 400 },
                TRACTOR_LARGE  = { c1 = 0.976, c2 = 0.119, c3 = 0.0019, hoursPerYear = 400 },
                COMBINE        = { c1 = 1.132, c2 = 0.165, c3 = 0.0079, hoursPerYear = 300 },
                OTHER_HARVEST  = { c1 = 0.791, c2 = 0.091, c3 = 0,      hoursPerYear = 300 },
                OTHER_VEHICLE  = { c1 = 0.786, c2 = 0.063, c3 = 0.0033, hoursPerYear = 400 },
            },
            TRACTOR_MEDIUM_POWER = 80,
            TRACTOR_LARGE_POWER = 150,
            LIFE_HOURS = {
                HARVESTERS = 3000, FORAGEHARVESTERS = 4000, BEETHARVESTERS = 1500, BEETLOADING = 1500, POTATOHARVESTING = 2500,
                COTTONHARVESTERS = 3000, VEGETABLEHARVESTERS = 3000, SPINACHHARVESTERS = 3000, RICEHARVESTERS = 3000,
                RICEPLANTERS = 3000, PEAHARVESTERS = 3000, GREENBEANHARVESTERS = 3000, GRAPEHARVESTERS = 3000,
                OLIVEHARVESTERS = 3000, SUGARCANEHARVESTERS = 3000, MOWERS = 3000, COMBINEWINDROWER = 3000,
                BALERSROUND = 3000, BALERSSQUARE = 3000,
            },
            NEW_PRICE_POWER = 160,
            NEW_PRICES = {
                TRACTOR          = { price = 149668, exponent = 1.02, economicLife = 15 },
                HARVESTER        = { price = 99716,  exponent = 1.27, economicLife = 12 },
                FORAGE_HARVESTER = { price = 171065, exponent = 0.68, economicLife = 12 },
                WHEEL_LOADER     = { price = 161877, exponent = 0.81, economicLife = 12 },
                TELEHANDLER      = { price = 147966, exponent = 0.12, economicLife = 12 },
                SPRAYER          = { price = 195918, exponent = 0.83, economicLife = 12 },
                TRUCK            = { price = 25920,  exponent = 1.31, economicLife = 12 },
                CAR              = { price = 35890,  exponent = 0.56, economicLife = 12 },
            },
            NEW_PRICE_CATEGORIES = {
                TRACTORSS = "TRACTOR", TRACTORSM = "TRACTOR", TRACTORSL = "TRACTOR", HARVESTERS = "HARVESTER",
                FORAGEHARVESTERS = "FORAGE_HARVESTER", FRONTLOADERVEHICLES = "WHEEL_LOADER", WHEELLOADERVEHICLES = "WHEEL_LOADER",
                TELELOADERVEHICLES = "TELEHANDLER", SPRAYERS = "SPRAYER", TRUCKS = "TRUCK", CARS = "CAR",
            },
            PROFILE_CLASSES = {
                HARVESTER = "COMBINE", FORAGE_HARVESTER = "COMBINE", ROOT_HARVESTER = "COMBINE",
                SPECIALTY_HARVESTER = "COMBINE", SUGARCANE_HARVESTER = "COMBINE", MOWER = "OTHER_HARVEST",
                SPRAYER = "OTHER_VEHICLE", LOADER_COMPACT = "OTHER_VEHICLE", WHEEL_LOADER = "OTHER_VEHICLE",
                TELEHANDLER = "OTHER_VEHICLE", FORESTRY = "OTHER_VEHICLE", ROAD_LIGHT = "OTHER_VEHICLE",
                ROAD_HEAVY = "OTHER_VEHICLE", ROAD = "OTHER_VEHICLE",
            },
            NEW_SHARE = 0.85,
            MIN_SHARE = 0.03,
        },

        CONCURRENT_BREAKDOWN_LIMIT_PER_VEHICLE = 15,

        AI_WORKER = {
            MIN_SPEED = 5,
            SLOW_DOWN_LEVEL = 0.5,
            RESUME_LEVEL = 0.25,
            SLOW_DOWN_RATE = 1.0,
            RESUME_RATE = 0.5,
            RELEASE_MARGIN = 3,
            OVERLOAD_SMOOTHING = 2,
            BLOCKED_SECONDS = 20,
            BLOCKED_DISTANCE = 1
        },
        WORN_PART_RAMP_START = 0.34,
        WORN_PART_SYMPTOMS = {
            { effect = "ENGINE_TORQUE_MODIFIER", system = "ENGINE", amplitude = -0.30, exponent = 3, aggregation = "sum",
                combustion = { "PISTON_RINGS", "CYLINDER_LINERS", "PISTONS", "INLET_VALVES", "EXHAUST_VALVES",
                    "CYLINDER_HEAD_GASKET", "CYLINDER_HEAD", "TURBOCHARGER_MALFUNCTION" },
                electric = { "ELECTRIC_MOTOR_BEARING_WEAR", "ELECTRIC_MOTOR_WINDING_FAULT" } },
            { effect = "EXHAUST_OIL", system = "ENGINE", amplitude = 0.55, exponent = 2, aggregation = "max",
                combustion = { "PISTON_RINGS", "CYLINDER_LINERS", "PISTONS", "VALVE_GUIDES_SEALS", "TURBOCHARGER_MALFUNCTION" } },
            { effect = "FUEL_CONSUMPTION_MODIFIER", system = "FUEL", amplitude = 0.60, exponent = 3, aggregation = "sum",
                combustion = { "FUEL_INJECTOR_MALFUNCTION", "PISTON_RINGS", "CYLINDER_LINERS", "PISTONS", "INLET_VALVES", "EXHAUST_VALVES" },
                electric = { "ELECTRIC_MOTOR_BEARING_WEAR", "ELECTRIC_MOTOR_WINDING_FAULT" } },
            { effect = "ENGINE_HARD_START_MODIFIER", system = "ENGINE", amplitude = 6, exponent = 3, aggregation = "max",
                combustion = { "BATTERY_SULFATION", "STARTER_FAILURE", "PISTON_RINGS", "CYLINDER_LINERS", "PISTONS",
                    "INLET_VALVES", "EXHAUST_VALVES", "CYLINDER_HEAD_GASKET", "CYLINDER_HEAD" } },
            { effect = "TRANSMISSION_SLIP_EFFECT", system = "TRANSMISSION", amplitude = 0.30, exponent = 3, aggregation = "max",
                combustion = { "MANUAL_TRANSMISSION_CLUTCH_WEAR" } },
            { effect = "POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_EFFECT", system = "TRANSMISSION", amplitude = 0.30, exponent = 3,
                aggregation = "max",
                combustion = { "TRANSMISSION_PUMP_MALFUNCTION" } },
            { effect = "CVT_MAX_RATIO_MODIFIER", system = "TRANSMISSION", amplitude = 0.30, exponent = 3, aggregation = "max",
                combustion = { "CVT_HYDRAULIC_CONTROL_VALVE_MALFUNCTION" } },
            { effect = "HYDRAULIC_SPEED_MODIFIER", system = "HYDRAULICS", amplitude = -0.30, exponent = 3, aggregation = "min",
                combustion = { "HYDRAULIC_PUMP_MALFUNCTION" }, electric = { "HYDRAULIC_PUMP_MALFUNCTION" } },
            { effect = "BRAKE_FORCE_MODIFIER", system = "CHASSIS", amplitude = -0.60, exponent = 3, aggregation = "min",
                combustion = { "BRAKE_DISC_WEAR" }, electric = { "BRAKE_DISC_WEAR" } },
            { effect = "STEERING_PLAY_EFFECT", system = "CHASSIS", amplitude = 1.5, exponent = 3, rampStart = 0.67, aggregation = "max",
                combustion = { "STEERING_LINKAGE_WEAR", "STEERING_KNUCKLE_PIVOT_WEAR", "STEERING_ORBITROL_MALFUNCTION" },
                electric = { "STEERING_LINKAGE_WEAR", "STEERING_KNUCKLE_PIVOT_WEAR", "STEERING_ORBITROL_MALFUNCTION" } },
            { effect = "RADIATOR_HEALTH_MODIFIER", system = "COOLING", amplitude = -0.20, exponent = 3, aggregation = "min",
                combustion = { "RADIATOR_CORE" }, electric = { "RADIATOR_CORE" } },
            { effect = "BATTERY_HEALTH_MODIFIER", system = "ELECTRICAL", amplitude = -0.60, exponent = 3, aggregation = "min",
                combustion = { "BATTERY_SULFATION" }, electric = { "BATTERY_SULFATION" } },
            { effect = "ALTERNATOR_HEALTH_MODIFIER", system = "ELECTRICAL", amplitude = -0.60, exponent = 3, aggregation = "min",
                combustion = { "ALTERNATOR" } },
            { effect = "ELECTRICAL_LEAKAGE_EFFECT", system = "ELECTRICAL", amplitude = 1, exponent = 3, aggregation = "sum",
                electric = { "POWER_CABLE_CONNECTION_FAILURE" } },
            { effect = "HARVEST_GRAIN_LOSS", system = "HARVEST", amplitude = 0.03, exponent = 3, aggregation = "sum",
                combustion = { "THRESHING_BAR_WEAR", "CONCAVE_WEAR", "SEPARATION_WEAR", "CLEANING_SIEVE_WEAR" } },
            { effect = "HARVEST_POWER_DEMAND", system = "HARVEST", amplitude = 0.15, exponent = 3, aggregation = "sum",
                combustion = { "FORAGE_KNIFE_WEAR", "SHEAR_BAR_WEAR" } },
        },
        RENEWAL_GROUPS = {
            { key = "head", price = 0.8469,
                parts = { "INLET_VALVES", "EXHAUST_VALVES", "VALVE_GUIDES_SEALS", "CYLINDER_HEAD_GASKET" } },
            { key = "engine", price = 1.509,
                parts = { "PISTONS", "PISTON_RINGS", "CYLINDER_LINERS", "MAIN_BEARINGS", "CONROD_BEARINGS",
                    "INLET_VALVES", "EXHAUST_VALVES", "VALVE_GUIDES_SEALS", "CYLINDER_HEAD_GASKET" } },
        },


        TURBO_MIN_POWER_KW = 56,
        PETROL_ABOVE_MAX_RPM = 5500,

        BASE_BREAKDOWN_PROGRESS_TIME = 1 * 3600000,
        SECONDARY_CAUSE_SHARE = 0.35,

        MACHINE_LIFE_HOURS = 12000,
        CLUTCH_B10_ENGAGEMENTS = 25000,
        COMPONENT_LIVES = {
            BALL_BEARING           = { shape = 2, scale = 26245 },
            ROLLER_BEARING         = { shape = 2, scale = 30342 },
            PTO_OUTPUT_SHARED_BUDGET = { shape = 2, scale = 42910 },
            PTO_CONTROL_SHARED_BUDGET = { shape = 1.1, scale = 75000 * (2 ^ (1 / 1.1)) },
            PTO_BRAKE_SERVICE_PROXY = { shape = 2, scale = 74863 },
            BRAKE_SERVICE_BUDGET   = { shape = 2, scale = 74863 },
            STEERING_COMPONENT_BUDGET = { shape = 2, scale = 65172 },
            HIGH_PRESSURE_INJECTION_BUDGET = { shape = 2, scale = 45564 },
            ADBLUE_MODULE_SERVICE_PROXY = { shape = 1.1, scale = 15000 },
            ADBLUE_DOSER_SERVICE_PROXY = { shape = 1.1, scale = 35000 },
            NOX_TRANSDUCER_PROXY = { shape = 1.0, scale = 20000 },
            DPF_FILTER_STRAINER_PROXY = { shape = 1.0, scale = 5000000 },
            TRAILER_BRAKE_VALVE    = { shape = 0.71, scale = 113460.41 },
            DRIVE_BELT             = { shape = 2, scale = 20794 },
            FRICTION_CLUTCH        = { shape = 2, scale = 52936 },
            MAGNETIC_CLUTCH        = { shape = 1.0, scale = 150000 },
            RUBBER_DIAPHRAGM       = { shape = 2, scale = 29081 },
            FILTER_STRAINER        = { shape = 1.0, scale = 5000000 },
            HYDRAULIC_GASKET       = { shape = 2, scale = 32879 },
            GEAR                   = { shape = 2.0, scale = 75000 },
            COUPLING               = { shape = 2.0, scale = 75000 },
            RELIEF_VALVE           = { shape = 2, scale = 34641 },
            MECHANICAL_SEAL        = { shape = 2, scale = 20059 },
            O_RING                 = { shape = 2, scale = 15893 },
            PIN                    = { shape = 2, scale = 32586 },
            LUBRICATOR_PUMP        = { shape = 2, scale = 26307 },
            CIRCUIT_BREAKER        = { shape = 1.5, scale = 100000 },
            CENTRIFUGAL_COMPRESSOR = { shape = 2, scale = 55361 },
            AC_MOTOR               = { shape = 2, scale = 42823 },
            DC_MOTOR               = { shape = 2, scale = 28252 },
            CENTRIFUGAL_PUMP      = { shape = 2, scale = 22809 },
            TRANSFORMER           = { shape = 1.1, scale = 200000 },
            SOLID_STATE_CONTROLLER = { shape = 0.7, scale = 100000 },
            CONTROL_VALVE          = { shape = 1.0, scale = 100000 },
            SOLENOID_VALVE         = { shape = 1.1, scale = 75000 },
            TRANSDUCER             = { shape = 1.0, scale = 20000 },
            ELECTRO_MECHANICAL     = { shape = 1.0, scale = 25000 },
            HALOGEN_H7             = { shape = 6.8348, scale = 550 * LAMP_LIFE_FACTOR },
            HALOGEN_H3             = { shape = 7.1912, scale = 650 * LAMP_LIFE_FACTOR },
            HALOGEN_H1             = { shape = 7.1912, scale = 650 * LAMP_LIFE_FACTOR },
            P21W                   = { shape = 5.0370, scale = 500 * LAMP_LIFE_FACTOR },
            HEAT_EXCHANGER         = { shape = 2, scale = 28252 },
            IMPELLER               = { shape = 2.5, scale = 150000 },
            STARTER_BATTERY        = { shape = 2, scale = 13541 },
            TRACTION_BATTERY       = { shape = 1.0, scale = 800000 },
            ENGINE_PISTON          = { shape = 2, scale = 38105 },
            CYLINDER_LINER         = { shape = 2, scale = 50306 },
            ENGINE_VALVE           = { shape = 2, scale = 22690 },
            ENGINE_HEAD_GASKET     = { shape = 2, scale = 20588 },
            SLEEVE_BEARING         = { shape = 2, scale = 28864 },
            ENGINE_WATER_PUMP      = { shape = 2, scale = 12128 },
            POWERSHIFT_REPLACEMENT_BUDGET = { shape = 2, scale = 52613 },
            CVT_REPLACEMENT_BUDGET = { shape = 2, scale = 29408 },
            FEEDER_CHAIN           = { shape = 2.5, scale = 9000 },
            FEED_ACCELERATOR       = { shape = 2.5, scale = 9000 },
            THRESHING_BARS         = { shape = 3.0, scale = 7200 },
            CONCAVE                = { shape = 3.0, scale = 14400 },
            SEPARATION_ELEMENTS    = { shape = 2.5, scale = 14400 },
            CLEANING_SIEVES        = { shape = 2.0, scale = 18000 },
            GRAIN_ELEVATOR         = { shape = 2.5, scale = 12000 },
            STRAW_CHOPPER_KNIVES   = { shape = 2.5, scale = 4800 },
            FEED_ROLLS             = { shape = 2.5, scale = 8600 },
            CUTTERHEAD             = { shape = 3.0, scale = 12000 },
            FORAGE_KNIVES          = { shape = 3.0, scale = 4300 },
            SHEAR_BAR              = { shape = 3.0, scale = 6020 },
            CROP_PROCESSOR         = { shape = 2.5, scale = 5160 },
            CROP_ACCELERATOR       = { shape = 2.5, scale = 6450 },
            DISCHARGE_SPOUT        = { shape = 2.5, scale = 8600 },
        },
        RISK_HORIZON_WEAR = 0.1,
        RISK_RATIO_MODERATE = 7,
        RISK_RATIO_HIGH = 14,
        WORN_PART_RISK_RATIO = 2,
        WORN_PART_FAILED_SHARE = 0.1,
    },

    WORKSHOP = {
        DEALER_ALWAYS_AVAILABLE = false,
        MOBILE_ALWAYS_AVAILABLE = true,
        OWN_ALWAYS_AVAILABLE = true,
        OPEN_HOUR = 8,  
        CLOSE_HOUR = 19, 
        PRICE_MULTIPLIERS = {
            DEALER = 1.0,
            MOBILE = 1.2,
            OWN    = 0.8,
        },

        MOBILE_WORKSHOP_RESTRICTIONS_ENABLED = true,

    },
    MAINTENANCE = {
        INSTANT_INSPECTION = false,
        INSTANT_MAINTENANCE_REPAIR = false,
        INSTANT_BODYWORK = false,
        INSTANT_OVERHAUL = false,
        INSTANT_REMAP = false,

        REFILL_TIME = 0.25 * 3600000,
        INSPECTION_TIME = 1 * 3600000,
        INSPECTION_TIME_MULTIPLIERS = {
            STANDARD = 1.0,
            VISUAL   = 0.1,
            COMPLETE = 4.0,
        },
        REPAIR_TIME_MULTIPLIERS = {
            LOW    = 0.2,
            MEDIUM = 1.0,
            HIGH   = 2.0,
        },
        REPAIR_OPERATIONS = {
            ECU_MALFUNCTION = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            POWER_CABLE_CONNECTION_FAILURE = {hours = 1.1, category = "diagnostic"},
            BATTERY_SULFATION = {hours = 0.8, category = "external"},
            GLOW_PLUG_FAILURE = {hours = 0.8, category = "mechanical"},
            STARTER_RELAY_FAILURE = {hours = 0.7, category = "external"},
            PREHEAT_RELAY_FAILURE = {hours = 0.7, category = "mechanical"},
            LOW_BEAM_FAILURE = {hours = 0.8, category = "external"},
            HIGH_BEAM_FAILURE = {hours = 0.8, category = "external"},
            FRONT_WORK_LIGHTS_FAILURE = {hours = 0.8, category = "external"},
            REAR_WORK_LIGHTS_FAILURE = {hours = 0.8, category = "external"},
            BEACON_LIGHTS_FAILURE = {hours = 0.8, category = "external"},
            TURN_LIGHTS_FAILURE = {hours = 0.8, category = "external"},
            ALTERNATOR = { hours = 1.4, category = "mechanical" },
            STARTER_FAILURE = {hours = 2.1, category = "mechanical"},
            INVERTER_MALFUNCTION = {hours = 4.3, category = "highVoltage", mobileRequirement = "MOBILE_HIGH_VOLTAGE"},
            DCDC_CONVERTER_FAILURE = {hours = 1.5, category = "highVoltage", mobileRequirement = "MOBILE_HIGH_VOLTAGE"},
            ONBOARD_CHARGER_FAILURE = {hours = 1.5, category = "highVoltage", mobileRequirement = "MOBILE_HIGH_VOLTAGE"},
            HV_INSULATION_LOSS = {hours = 4.3, category = "highVoltage", mobileRequirement = "MOBILE_HIGH_VOLTAGE"},
            TURBOCHARGER_MALFUNCTION = {hours = 4.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            OIL_PUMP_MALFUNCTION = {hours = 2, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            PISTONS = { hours = 27, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            PISTON_RINGS = { hours = 27, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            CYLINDER_LINERS = { hours = 27, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            INLET_VALVES = { hours = 14, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            EXHAUST_VALVES = { hours = 14, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            VALVE_GUIDES_SEALS = { hours = 14, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            CYLINDER_HEAD = { hours = 7, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            CYLINDER_HEAD_GASKET = { hours = 7, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            MAIN_BEARINGS = { hours = 27, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            CONROD_BEARINGS = { hours = 27, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            ELECTRIC_MOTOR_BEARING_WEAR = {hours = 9.5, category = "highVoltage", mobileRequirement = "MOBILE_HIGH_VOLTAGE"},
            ELECTRIC_MOTOR_WINDING_FAULT = {hours = 9.5, category = "highVoltage", mobileRequirement = "MOBILE_HIGH_VOLTAGE"},
            MOTOR_POSITION_SENSOR_FAULT = {hours = 1.6, category = "highVoltage", mobileRequirement = "MOBILE_HIGH_VOLTAGE"},
            MANUAL_TRANSMISSION_CLUTCH_WEAR = {hours = 18, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            MANUAL_TRANSMISSION_SYNCHRONIZER_MALFUNCTION = {hours = 18, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            TRANSMISSION_PUMP_MALFUNCTION = {hours = 1.8, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            HYDROSTATIC_UNIT_MALFUNCTION = {hours = 24, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            CVT_HYDRAULIC_CONTROL_VALVE_MALFUNCTION = {hours = 4, category = "transmission", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            TRANSMISSION_OIL_COOLER_MALFUNCTION = {hours = 2.6, category = "mechanical"},
            TRANSMISSION_OIL_LEAK = {hours = 4, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            CVT_ADDON_MALFUNCTION = {hours = 4, category = "transmission", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            REDUCER_GEAR_WEAR = {hours = 12, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            HYDRAULIC_PUMP_MALFUNCTION = {hours = 1.8, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            HYDRAULIC_CYLINDER_INTERNAL_LEAK = {hours = 2, category = "mechanical"},
            HYDRAULIC_HOSE_EXTERNAL_LEAK = {hours = 0.9, category = "external"},
            HYDRAULIC_FILTER_CLOGGING = {hours = 0.8, category = "external"},
            TRANSMISSION_FILTER_CLOGGING = {hours = 0.8, category = "external"},
            HYDRAULIC_OIL_COOLER_MALFUNCTION = {hours = 2.6, category = "mechanical"},
            HYDRAULIC_SPOOL_VALVE_MALFUNCTION = {hours = 1.4, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            PTO_CLUTCH_WEAR = {hours = 9.5, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            PTO_OUTPUT_BEARING_WEAR = {hours = 1.5, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            PTO_OUTPUT_SEAL_LEAK = {hours = 4, category = "mechanical"},
            PTO_ENGAGEMENT_SOLENOID_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            PTO_OUTPUT_SHAFT_FAILURE = {hours = 9.5, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            PTO_ENGAGEMENT_SWITCH_FAILURE = {hours = 0.8, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            PTO_SPEED_SENSOR_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            PTO_BRAKE_FAILURE = {hours = 4, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            FRONT_PTO_CLUTCH_FAILURE = {hours = 9.5, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            HARVEST_DRIVE_BELT_WEAR = {hours = 1, category = "mechanical"},
            HARVEST_DRIVE_BEARING_WEAR = {hours = 1.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            HEADER_DRIVE_BELT_WEAR = {hours = 1, category = "mechanical"},
            HEADER_SLIP_CLUTCH_WEAR = {hours = 1.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            HEADER_DRIVE_SHAFT_WEAR = {hours = 1.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            FEEDER_CHAIN_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            FEED_ACCELERATOR_WEAR = {hours = 4.3, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            THRESHING_BAR_WEAR = {hours = 9.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            CONCAVE_WEAR = {hours = 9.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            SEPARATION_WEAR = {hours = 9.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            CLEANING_SIEVE_WEAR = {hours = 4.3, category = "mechanical"},
            GRAIN_ELEVATOR_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            STRAW_CHOPPER_WEAR = {hours = 4.3, category = "mechanical"},
            FEED_ROLL_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            METAL_DETECTOR_FAILURE = {hours = 1.8, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            CUTTERHEAD_WEAR = {hours = 9.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            FORAGE_KNIFE_WEAR = {hours = 2.4, category = "mechanical"},
            SHEAR_BAR_WEAR = {hours = 2.4, category = "mechanical"},
            CROP_PROCESSOR_WEAR = {hours = 9.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            CROP_ACCELERATOR_WEAR = {hours = 4.3, category = "mechanical"},
            DISCHARGE_SPOUT_WEAR = {hours = 2.4, category = "mechanical"},
            BEET_TOPPER_WEAR = {hours = 4.3, category = "mechanical"},
            LIFTING_SHARE_WEAR = {hours = 2.4, category = "mechanical"},
            BEET_CLEANING_WEAR = {hours = 9.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            ROOT_ELEVATOR_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            HOPPER_FLOOR_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            SIEVE_WEB_WEAR = {hours = 4.3, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            HAULM_SEPARATOR_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            PICKING_UNIT_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            SPINDLE_MOISTENER_WEAR = {hours = 2.4, category = "mechanical"},
            COTTON_FAN_WEAR = {hours = 4.3, category = "mechanical"},
            MODULE_BUILDER_WEAR = {hours = 4.3, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            BASE_CUTTER_WEAR = {hours = 4.3, category = "mechanical"},
            CANE_FEED_ROLL_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            CANE_CHOPPER_WEAR = {hours = 4.3, category = "mechanical"},
            CANE_EXTRACTOR_WEAR = {hours = 4.3, category = "mechanical"},
            CANE_ELEVATOR_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            SHAKER_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            CATCHING_SCALE_WEAR = {hours = 4.3, category = "mechanical"},
            BUCKET_CONVEYOR_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            CLEANING_FAN_WEAR = {hours = 4.3, category = "mechanical"},
            DESTEMMER_WEAR = {hours = 4.3, category = "mechanical"},
            VEGETABLE_PICKER_WEAR = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            VEGETABLE_CLEANING_WEAR = {hours = 4.3, category = "mechanical"},
            VEGETABLE_ELEVATOR_WEAR = {hours = 4.3, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            BRAKE_DISC_WEAR = {hours = 2.4, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            BRAKE_CONTROL_FAILURE = {hours = 2.2, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            TRAILER_BRAKE_VALVE_FAILURE = {hours = 1.2, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            PARK_BRAKE_MALFUNCTION = {hours = 1, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            PARK_BRAKE_CONTROL_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            FRONT_SUSPENSION_SENSOR_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            FRONT_SUSPENSION_CYLINDER_LEAK = {hours = 2, category = "mechanical"},
            GUIDANCE_ANGLE_SENSOR_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            ARMREST_LEVER_FAILURE = {hours = 0.8, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            ISOBUS_CONTROLLER_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            HEADER_ENGAGE_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            UNLOADING_AUGER_SOLENOID_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            WHEEL_HUB_BEARING_WEAR = {hours = 1.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            STEERING_LINKAGE_WEAR = {hours = 1.7, category = "external"},
            STEERING_KNUCKLE_PIVOT_WEAR = {hours = 1.6, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            STEERING_ORBITROL_MALFUNCTION = {hours = 2.35, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            STEERING_CYLINDER_LEAK = {hours = 2, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            LOADER_PIVOT_PIN_WEAR = {hours = 1.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            CAB_SUSPENSION_DAMPER_LEAK = {hours = 0.7, category = "mechanical"},
            TRACK_ROLLER_BEARING_WEAR = {hours = 1.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            TRACK_TENSIONER_MALFUNCTION = {hours = 2, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            THERMOSTAT_MALFUNCTION = {hours = 1.9, category = "mechanical"},
            COOLANT_HOSE_FAILURE = {hours = 0.9, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            EXPANSION_TANK_FAILURE = {hours = 2.6, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            ACCESSORY_BELT_FAILURE = {hours = 1.2, category = "mechanical"},
            FAN_BLADE_FAILURE = {hours = 1.5, category = "mechanical"},
            ELECTRIC_COOLING_FAN_FAILURE = {hours = 1.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            FAN_CLUTCH_FAILURE = {hours = 1.5, category = "mechanical"},
            COOLANT_PUMP_FAILURE = {hours = 2.6, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            THERMAL_WATER_PUMP = { hours = 2.6, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            RADIATOR_CORE = { hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK" },
            FUEL_PUMP_MALFUNCTION = {hours = 2, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            FUEL_INJECTOR_MALFUNCTION = {hours = 4, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            HIGH_PRESSURE_PUMP_MALFUNCTION = {hours = 3.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            FUEL_FILTER_CLOGGING = {hours = 0.8, category = "external"},
            ADBLUE_FILTER_CLOGGING = {hours = 0.8, category = "external"},
            FUEL_LINE_AIR_LEAK = {hours = 0.9, category = "external"},
            MECHANICAL_INJECTION_PUMP_MALFUNCTION = {hours = 2, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            FUEL_METERING_VALVE_FAILURE = {hours = 2, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            RAIL_PRESSURE_SENSOR_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            RAIL_PRESSURE_LIMITER_FAILURE = {hours = 1.6, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            GAS_PRESSURE_REGULATOR_FAILURE = {hours = 0.8, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            GAS_SHUTOFF_SOLENOID_FAILURE = {hours = 1.5, category = "external"},
            GAS_FILTER_CLOGGING = {hours = 0.8, category = "external"},
            GAS_LINE_LEAK = {hours = 0.9, category = "external"},
            GAS_INJECTOR_MALFUNCTION = {hours = 4, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            SPARK_PLUG_WEAR = {hours = 0.8, category = "mechanical"},
            ADBLUE_PUMP_FAILURE = {hours = 2, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            ADBLUE_DOSER_FAILURE = {hours = 1.6, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            NOX_SENSOR_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            PARTICULATE_FILTER_FAILURE = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            PARTICULATE_FILTER_SOOT_OVERLOAD = {hours = 1.4, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            PARTICULATE_FILTER_ASH = {hours = 6.5, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            TRACTION_BATTERY_CELL_FAULT = {hours = 9.5, category = "highVoltage", mobileRequirement = "MOBILE_HIGH_VOLTAGE"},
            HV_CONTACTOR_FAILURE = {hours = 1.4, category = "highVoltage", mobileRequirement = "MOBILE_HIGH_VOLTAGE"},
            GEARBOX_BEARING_FAILURE = {hours = 18, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            POWERSHIFT_CLUTCH_FAILURE = {hours = 18, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            POWERSHIFT_REVERSER_FAILURE = {hours = 18, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            TRANSMISSION_CONTROL_FAILURE = {hours = 1.5, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            TRANSMISSION_SENSOR_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            CVT_SENSOR_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            FRONT_AXLE_SHAFT_WEAR = {hours = 1.5, category = "external"},
            AXLE_BEARING_WEAR = {hours = 9.5, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            REAR_BEVEL_GEAR_FAILURE = {hours = 12, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            FINAL_DRIVE_FAILURE = {hours = 12, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            DIFFERENTIAL_FAILURE = {hours = 12, category = "transmission", mobileRequirement = "MOBILE_HEAVY_WORK"},
            DIFF_LOCK_CONTROL_FAILURE = {hours = 1.4, category = "transmission", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            FOUR_WD_CONTROL_FAILURE = {hours = 1.4, category = "transmission", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            LIFT_VALVE_FAILURE = {hours = 1.4, category = "mechanical", mobileRequirement = "MOBILE_HEAVY_WORK"},
            LIFT_POSITION_SENSOR_FAILURE = {hours = 1.5, category = "mechanical"},
            LOADER_CONTROL_FAILURE = {hours = 1.5, category = "diagnostic", mobileRequirement = "MOBILE_DIAGNOSTIC"},
            HYDRAULIC_QUICK_COUPLER_FAILURE = {hours = 0.5, category = "external"},
        },
        OVERHAUL_TIME = 24 * 3600000,
        OVERHAUL_TIME_MULTIPLIERS = {
            STANDARD = 1.0,
            PARTIAL  = 1.2,
            FULL     = 2.0,
        },

        INSPECTION_DETECTION_CHANCE_MULTIPLIERS = {
            STANDARD = 1.0,
            VISUAL   = 0.8,
            COMPLETE = 1.0,
        },
        INSPECTION_TOOL_CATEGORIES = { diagnostic = true, highVoltage = true },

        OVERHAUL_CONDITION_TARGETS = {
            STANDARD = 0.75,
            PARTIAL  = 0.75,
            FULL     = 1.0,
        },

        PARTS_BREAKDOWN_CHANCES = {
            OEM         = 0.0,
            USED        = 0.06,
            AFTERMARKET = 0.03,
        },

        USED_PART_DONOR_HOURS = {
            2000, 2192, 2200, 4422, 6120, 6273, 6483, 6494, 6766, 6956, 8000, 8025, 8200, 10156, 10477, 11700, 12480
        },

        PARTS_PRICE_MULTIPLIERS = {
            OEM         = 1.0,
            USED        = 0.5,
            AFTERMARKET = 0.66,
        },
        REFERENCE_POWER = 160,
        LABOUR_RATE = 90,
        LABOUR_POWER_EXPONENT = 0.4,
        PARTS_POWER_EXPONENT = 0.6,
        PROFILE_PRICE_FACTORS = {
            ROAD_LIGHT = { labour = 0.3,  filters = 0.2, parts = 0.5  },
            ROAD_HEAVY = { labour = 0.55, filters = 0.2, parts = 0.75 },
        },
        MAINTENANCE_LABOUR_HOURS = {
            STANDARD   = 2.5,
            EXTENDED   = 5.0,
            PREVENTIVE = 8.0,
        },
        MAINTENANCE_FILTER_PRICES = {
            STANDARD   = 350,
            EXTENDED   = 550,
            PREVENTIVE = 700,
        },
        REPAIR_REFERENCE_VALUE = 163100,

        REPAIR_PRICE_MULTIPLIERS = {
            LOW    = 0.2,
            MEDIUM = 1.0,
            HIGH   = 1.0,
        },
        OVERHAUL_PRICE_MULTIPLIERS = {
            STANDARD = 0.625,
            PARTIAL  = 0.75,
            FULL     = 1.0,
        },
        OVERHAUL_ASSEMBLIES = {
            ELECTRIC_MOTOR_BEARING_WEAR = "ELECTRIC_MOTOR_WINDING_FAULT",
            PARTICULATE_FILTER_ASH      = "PARTICULATE_FILTER_FAILURE",
        },
        OVERHAUL_MAX_PRICE_RATIO = 1.0,
    },
    THERMAL = {
        TAU = 5000,
        PID_TARGET_TEMP = 90,
        TELLTALE = { WARNING = 99, CRITICAL = 110 },
        COOLANT_RESERVE = 0.11,
        OIL_GAUGE_MAX = 150,
        ENGINE_PROTECTION = {
            START_TEMP = 110,
            SEVERE_TEMP = 115,
            RELEASE_TEMP = 107,
            SEVERE_RELEASE_TEMP = 112,
        },
        FAN_AIRFLOW_EXPONENT = 0.39,
        FAN_DRIVE_YEARS = { VISCOUS = 1992, ELECTRONIC = 2006 },
        REVERSIBLE_FAN = { KIT_PRICE = 2176, REVERSAL_MS = 15000, AUTO_INTERVAL_MS = 1200000, MIN_YEAR = 2007, AUTO_MIN_YEAR = 2008,
            DUST_CATEGORIES = { TRACTORSS = true, TRACTORSM = true, TRACTORSL = true }, DUST_EMIT_SCALE = 0.2, DUST_VELOCITY_SCALE = 0,
            DUST_FACE_STEP = 0.05, DUST_FACE_ALIGNMENT = 0.9 },
        PROFILES = {
            diesel = {
                warmup = {
                    power = { 0, 1 / 3, 2 / 3, 1 },
                    climates = {
                        { ambient = 0, cooling = 0.00159200378482027,
                            heat = { 0.1194, 0.193839492462645, 0.207207189634561, 0.280168086068943 } },
                        { ambient = 10, cooling = 0.00178584873723889,
                            heat = { 0.117866, 0.183692665311297, 0.197328232968797, 0.256371523588326 } },
                        { ambient = 20, cooling = 0.0022334592320928,
                            heat = { 0.127307, 0.186364516906941, 0.19606598642592, 0.265217056918726 } },
                    },
                },
                activeResponseRate = 1.15,
                heatIdle = 0.0025000000000000001,
                heatLoad = 0.12633658888290838,
                heatRpm = 0.001,
                heatDrive = 0,
                heatExternal = 0,
                heatHydraulic = 0,
                heatSpeed = 0,
                heatChargeCapacityShare = 0,
                passiveCooling = 0.00035,
                speedCooling = 0.00014999999999999999,
                forcedCooling = 0.0027000000000000001,
                regulatedMin = 82,
                regulatedMax = 97,
                boilingPoint = 122,
                faultHeatScale = 0.12365389417419846,
            },
            evDrive = {
                heatIdle = 0,
                heatLoad = 0.027,
                heatRpm = 0.002,
                heatDrive = 0,
                heatExternal = 0,
                heatHydraulic = 0,
                heatSpeed = 0,
                heatChargeCapacityShare = 0,
                passiveCooling = 0.00038508176697774738,
                speedCooling = 0.0001,
                forcedCooling = 0.0011999999999999999,
                regulatedMin = 50,
                regulatedMax = 65,
                faultHeatScale = 0.064444444444444443,
            },
            separateTrans = {
                activeResponseRate = 1.30,
                heatIdle = 0.0011,
                heatLoad = 0,
                heatRpm = 0.0019,
                heatDrive = 0.0185,
                heatExternal = 0.0107,
                heatHydraulic = 0,
                heatSpeed = 0.0193,
                heatChargeCapacityShare = 0,
                passiveCooling = 0.00012836058899258246,
                speedCooling = 5.0000000000000002e-05,
                forcedCooling = 0.00072,
                regulatedMin = 45,
                regulatedMax = 90,
                faultHeatScale = 0.029877854333903376,
            },
            commonOil = {
                activeResponseRate = 1.30,
                heatIdle = 0.0011,
                heatLoad = 0,
                heatRpm = 0.0019,
                heatDrive = 0.0185,
                heatExternal = 0.0107,
                heatHydraulic = 0.00025,
                heatSpeed = 0.0193,
                heatChargeCapacityShare = 0,
                passiveCooling = 0.00012836058899258246,
                speedCooling = 5.0000000000000002e-05,
                forcedCooling = 0.00072,
                regulatedMin = 45,
                regulatedMax = 90,
                faultHeatScale = 0.029877854333903376,
            },
            hydraulic = {
                activeResponseRate = 1.30,
                heatIdle = 0.002,
                heatLoad = 0,
                heatRpm = 0.002,
                heatDrive = 0,
                heatExternal = 0,
                heatHydraulic = 0.025000000000000001,
                heatSpeed = 0,
                heatChargeCapacityShare = 0,
                passiveCooling = 0.00012836058899258246,
                speedCooling = 5.0000000000000002e-05,
                forcedCooling = 0.001,
                regulatedMin = 45,
                regulatedMax = 70,
                faultHeatScale = 0.19333333333333336,
            },
            battery = {
                heatIdle = 0,
                heatLoad = 0.0013888888888888889,
                heatRpm = 0.00027777777777777778,
                heatDrive = 0,
                heatExternal = 0,
                heatHydraulic = 0,
                heatSpeed = 0,
                heatChargeCapacityShare = 14.184023258336397,
                passiveCooling = 4.6296296296296294e-05,
                speedCooling = 5.0000000000000004e-06,
                forcedCooling = 0,
                regulatedMin = 0,
                regulatedMax = 1,
                faultHeatScale = 0,
            },
        }
    },

    FIELD_CARE = {
        CLEANING_SPEED = 0.05,
        AIR_FILTER_BREAKDOWN_THRESHOLD = 0.5,
        AIR_FILTER_BLOWOUT_RESIDUE_SHARE = 0.25,
        AIR_FILTER_REPLACEMENT_RESIDUE = 0.35,
        FILTER_STAGE_THRESHOLDS = { 1.0, 4 / 3, 5 / 3, 2.0 },
        FUEL_FILTER_LOW_FUEL_MULTIPLIER = 3.0,
        HYDRAULIC_FILTER_ACTIVE_MULTIPLIER = 2.0,
        ADBLUE_FILTER_SERVICE_INTERVALS = 6,
        SPARK_PLUG_HOURS = 900,
        VISUAL_INSPECTION_DURATION = 5000,
        RAYCAST_DISTANCE = 5.0,
        JUMPER_CABLES_MAX_CONNECTION_DISTANCE = 12.0,
    },

    GREASING = {
        DAY_HOURS = 10,
        TOWING_MIN_SPEED = 1,
        STROKE_ML = 0.46,
        STROKES_PER_POINT = 3,
        CARTRIDGE_ML = 420,
        GREASE_L10_INTERVALS = 2.7,
        DRY_WEAR_FACTOR = 26,
        FAMILIES = {
            TRACTOR_SMALL = { { points = 3, hours = 50 } },
            TRACTOR_MEDIUM = { { points = 13, hours = 100 } },
            TRACTOR_LARGE = { { points = 19, hours = 100 } },
            TELEHANDLER = { { points = 19, hours = 50 } },
            YARD_LOADER = { { points = 17 } },
            WHEEL_LOADER = { { points = 22, hours = 50 }, { points = 1, hours = 250 } },
            SKID_STEER = { { points = 20 } },
            FORKLIFT = { { points = 20, hours = 50 } },
            COMBINE = { { points = 10 }, { points = 24, hours = 50 }, { points = 12, hours = 100 }, { points = 8, hours = 500 } },
            FORAGE_HARVESTER = { { points = 13, hours = 100 }, { points = 17, hours = 250 } },
            WINDROWER = { { points = 8, hours = 50 } },
            SELF_PROPELLED_MOWER = { { points = 8, hours = 50 }, { points = 3, hours = 50, isDriveline = true } },
            SUGARCANE_HARVESTER = { { points = 53 }, { points = 19, hours = 250 } },
            FORWARDER = { { points = 46 }, { points = 2, hours = 125 }, { points = 1, hours = 250 }, { points = 9, hours = 500 },
                { points = 2, hours = 1000 } },
            GRAPE_HARVESTER = { { points = 27 } },
            BEET_HARVESTER = { { points = 42, hours = 50 }, { points = 25, hours = 100 }, { points = 53, hours = 200 },
                { points = 9, hours = 500 } },
            BEET_LOADER = { { points = 22, hours = 100 }, { points = 37, hours = 200 } },
            SPRAYER = { { points = 22 }, { points = 3, hours = 50 } },
            IMP_BALER_ROUND = { { points = 18 } },
            IMP_BALER_SQUARE = { { points = 23, hours = 50 }, { points = 27, hours = 200 } },
            IMP_BALER_SMALL = { { points = 16 }, { points = 8, hours = 50 } },
            IMP_LOADER_WAGON = { { points = 8 }, { points = 10, hours = 50 }, { points = 6, months = 1, organ = "tandem" },
                { points = 4, months = 3, organ = "chassis", perWheel = 1 }, { points = 2, months = 6, organ = "chassis" } },
            IMP_WRAPPER = { { points = 11, bales = 200 }, { points = 2, bales = 500 }, { points = 4, bales = 1000 } },
            IMP_MOWER = { { points = 11, hours = 50 } },
            IMP_MOWER_BUTTERFLY = { { points = 26, hours = 50 } },
            IMP_RAKE = { { points = 8 } },
            IMP_ROTARY_RAKE = { { points = 3 }, { points = 5, perRotor = 1 }, { points = 2, perRotor = 1, organ = "rotors" } },
            IMP_BELT_MERGER = { { points = 50, hours = 50 }, { points = 4, hours = 200 } },
            IMP_TEDDER = { { points = 1, unitWidth = 1.07, units = 8 }, { points = 4 } },
            IMP_BALE_LOADER = { { points = 22, hours = 50 } },
            IMP_MIXER = { { points = 15, hours = 40 }, { points = 6, hours = 40, organ = "chassis" },
                { points = 12, hours = 40, organ = "tandem" } },
            IMP_BEDDER = { { points = 5, hours = 50 } },
            IMP_MULCHER = { { points = 4 } },
            IMP_CRANE = { { points = 9 }, { points = 14, hours = 50 } },
            IMP_GRAPPLE = { { points = 8 } },
            IMP_STUMP_CUTTER = { { points = 4 } },
            IMP_PLOW = { { points = 5 }, { points = 1, hours = 100 } },
            IMP_CULTIVATOR = { { points = 5, hours = 50 } },
            IMP_CULTIVATOR_FOLDING = { { points = 5, hours = 50 }, { points = 8, hours = 50 },
                { points = 6, hours = 50, organ = "chassis" } },
            IMP_CULTIVATOR_WIDE = { { points = 5, hours = 50 }, { points = 16, hours = 50 },
                { points = 6, hours = 50, organ = "chassis" } },
            IMP_DISC_HARROW_TRAILED = { { points = 28, hours = 50 } },
            IMP_DISC_HARROW_WIDE = { { points = 36, hours = 50 } },
            IMP_DISC_HARROW_MOUNTED = { { points = 11, hours = 50 } },
            IMP_DISC_HARROW_RIGID = { { points = 7, hours = 50 } },
            IMP_POWER_HARROW = { { points = 4 }, { points = 8, hours = 50 } },
            IMP_ROLLER_RIGID = { { points = 6, hours = 50 } },
            IMP_ROLLER_MEDIUM = { { points = 12 }, { points = 10, hours = 50 } },
            IMP_ROLLER = { { points = 20, hours = 50 } },
            IMP_ROLLER_HUGE = { { points = 30, hours = 50 } },
            IMP_SILO_ROLLER = { { points = 4, hours = 50 } },
            IMP_GRASSLAND_ROLLER = { { points = 6 }, { points = 10, hours = 50 }, { points = 2, hours = 200 } },
            IMP_SEEDER = { { points = 48, noticeRows = 36, rowPoints = 1, rowWidth = 0.254 }, { points = 8, hours = 30 } },
            IMP_PLANTER = { { points = 70, noticeRows = 12, rowPoints = 5, rowWidth = 0.762 }, { points = 4, hours = 50 } },
            IMP_SEED_TANK = { { points = 4, hours = 100 } },
            IMP_CUTTER = { { points = 1 }, { points = 1, hours = 100 }, { points = 2, hours = 250 }, { points = 3, hours = 500 },
                { points = 3, hours = 50, isDriveline = true } },
            IMP_CUTTER_DOUBLE_KNIFE = { { points = 2 }, { points = 1, hours = 100 }, { points = 2, hours = 250 }, { points = 3, hours = 500 },
                { points = 3, hours = 50, isDriveline = true } },
            IMP_WINDROWER_HEADER = { { points = 1 }, { points = 1, hours = 100 }, { points = 2, hours = 250 }, { points = 3, hours = 500 } },
            IMP_CORN_HEADER = { { points = 2 }, { points = 4, hours = 50 } },
            IMP_BEET_HARVESTER = { { points = 18 }, { points = 37, hours = 40 } },
            IMP_POTATO_HARVESTER = { { points = 1 }, { points = 27, hours = 40 }, { points = 23, hours = 100 }, { points = 22, months = 12 } },
            IMP_POTATO_ONE_ROW = { { points = 1 }, { points = 10, hours = 40 }, { points = 14, hours = 100 }, { points = 12, months = 12 } },
            IMP_FERTILIZER_TRAILED = { { points = 17 }, { points = 1, organ = "chassis" }, { points = 3, hours = 60 } },
            IMP_MANURE_SPREADER = { { points = 8 }, { points = 10, hours = 50 }, { points = 6, months = 1, organ = "tandem" },
                { points = 4, months = 3, organ = "chassis", perWheel = 1 }, { points = 2, months = 6, organ = "chassis" } },
            IMP_SPRAYER_TRAILED = { { points = 2, hours = 50 }, { points = 7, hours = 100 } },
            IMP_SPRAYER_MOUNTED = { { points = 2, hours = 100 } },
            IMP_SLURRY_BAR = { { points = 7, hours = 50 } },
            IMP_TRAILER_TIPPING = { { points = 4, months = 1, organ = "chassis" }, { points = 6, months = 1, organ = "tandem" },
                { points = 4, months = 3, organ = "chassis", perWheel = 1 }, { points = 3, months = 3, organ = "chassis" },
                { points = 9, months = 3 }, { points = 2, months = 6, organ = "chassis" } },
            IMP_TRAILER_THREEWAY = { { points = 5, months = 1, organ = "chassis" }, { points = 6, months = 1, organ = "tandem" },
                { points = 20, months = 1 }, { points = 4, months = 2 }, { points = 4, months = 3, organ = "chassis", perWheel = 2 },
                { points = 1, months = 3, organ = "chassis" }, { points = 3, months = 6, organ = "chassis" } },
            IMP_TRAILER = { { points = 6, months = 1, organ = "tandem" }, { points = 4, months = 3, organ = "chassis", perWheel = 1 },
                { points = 2, months = 6, organ = "chassis" } },
            IMP_ANIMAL_TRAILER = { { points = 4, months = 3, organ = "chassis", perWheel = 2 }, { points = 1, months = 3, organ = "chassis" },
                { points = 11, months = 3 }, { points = 1, months = 6, organ = "chassis" }, { points = 8, months = 6 } },
            IMP_AUGER_WAGON = { { points = 4 } },
            IMP_FRONT_LOADER = { { points = 22 } },
            IMP_LOADER_TOOL = { { points = 6, perArm = 3 } },
            IMP_ROTOR_BUCKET = { { points = 5 } },
            IMP_ROTOR_FEEDER = { { points = 10, hours = 15 } },
            IMP_HYDRAULIC_HAMMER = { { points = 2 } },
            IMP_ONION_TOPPER = { { points = 4 }, { points = 6, perArm = 3 } },
            IMP_ONION_LIFTER = { { points = 4 } },
            IMP_PELLET_HARVESTER = { { points = 30, hours = 50 }, { points = 11, hours = 200 } },
            IMP_BLADE = { { points = 7 } },
            IMP_AUGER = { { points = 9 } },
        },
        CARDAN = { { points = 2, isDriveline = true }, { points = 2, hours = 40, isDriveline = true } },
        SPECIALIZATION_FAMILIES = { spec_treeSaw = "IMP_MULCHER", spec_hydraulicHammer = "IMP_HYDRAULIC_HAMMER" },
        CARDAN_INCLUDED = { IMP_BEET_HARVESTER = true, IMP_CUTTER = true, IMP_CUTTER_DOUBLE_KNIFE = true, IMP_WINDROWER_HEADER = true },
        SMALL_BALE_WIDTH = 0.5,
        CATEGORY_FAMILIES = {
            TRACTORSS = "TRACTOR_SMALL",
            TRACTORSM = "TRACTOR_MEDIUM",
            TELELOADERVEHICLES = "TELEHANDLER",
            FRONTLOADERVEHICLES = "YARD_LOADER",
            WHEELLOADERVEHICLES = "WHEEL_LOADER",
            SKIDSTEERVEHICLES = "SKID_STEER",
            FORKLIFTS = "FORKLIFT",
            HARVESTERS = "COMBINE",
            FORAGEHARVESTERS = "FORAGE_HARVESTER",
            COMBINEWINDROWER = "WINDROWER",
            SUGARCANEHARVESTERS = "SUGARCANE_HARVESTER",
            FORESTRYFORWARDERS = "FORWARDER",
            GRAPEHARVESTERS = "GRAPE_HARVESTER",
            OLIVEHARVESTERS = "GRAPE_HARVESTER",
            BEETHARVESTERS = "BEET_HARVESTER",
            BEETLOADING = "BEET_LOADER",
            SPRAYERS = "SPRAYER",
            TRACTORSL = "TRACTOR_LARGE",
            FORESTRYHARVESTERS = "FORWARDER",
            FORESTRYEXCAVATORS = "WHEEL_LOADER",
            COTTONHARVESTERS = "COMBINE",
            RICEHARVESTERS = "COMBINE",
            PEAHARVESTERS = "COMBINE",
            GREENBEANHARVESTERS = "COMBINE",
            SPINACHHARVESTERS = "WINDROWER",
            MOWERS = "WINDROWER",
            FORAGEMIXERS = "TELEHANDLER",
            POTATOHARVESTING = "BEET_LOADER",
            VEGETABLEHARVESTERS = "BEET_LOADER",
            SLURRYTANKS = "BEET_LOADER",
            RICEPLANTERS = "TRACTOR_SMALL",
            BALERSROUND = "IMP_BALER_ROUND",
            WOODCHIPPERS = "IMP_MULCHER",
        },
        IMPLEMENT_CATEGORY_FAMILIES = {
            BALERS = "IMP_BALER_ROUND",
            BALERSROUND = "IMP_BALER_ROUND",
            BALERSSQUARE = { smallBales = "IMP_BALER_SMALL", bigBales = "IMP_BALER_SQUARE" },
            BALEWRAPPERS = "IMP_WRAPPER",
            BALINGMISC = { pellets = "IMP_PELLET_HARVESTER" },
            MOWERS = { byWidth = { { 5, "IMP_MOWER" }, { math.huge, "IMP_MOWER_BUTTERFLY" } } },
            TEDDERS = "IMP_TEDDER",
            WINDROWERS = { belts = "IMP_BELT_MERGER", rotors = "IMP_ROTARY_RAKE", wheels = "IMP_RAKE" },
            LOADERWAGONS = "IMP_LOADER_WAGON",
            BALELOADERS = { baleLoader = "IMP_BALE_LOADER", flatbed = "IMP_TRAILER" },
            FORAGEMIXERS = "IMP_MIXER",
            STRAWBLOWERS = "IMP_BEDDER",
            MULCHERS = "IMP_MULCHER",
            FORESTRYMULCHERS = "IMP_MULCHER",
            BEETHARVESTERCUTTERS = "IMP_MULCHER",
            WOODCHIPPERS = "IMP_MULCHER",
            WOODTRANSPORT = { moving = "IMP_CRANE", fixed = "IMP_TRAILER" },
            FORESTRYEXCAVATORTOOLS = "IMP_GRAPPLE",
            FORESTRYSTUMPCUTTERS = "IMP_STUMP_CUTTER",
            FORESTRYPLANTERS = "IMP_GRAPPLE",
            FORESTRYWINCHES = "IMP_MULCHER",
            PLOWS = "IMP_PLOW",
            CULTIVATORS = { byWidth = { { 4.5, "IMP_CULTIVATOR" }, { 9, "IMP_CULTIVATOR_FOLDING" }, { math.huge, "IMP_CULTIVATOR_WIDE" } } },
            SUBSOILERS = { byWidth = { { 4.5, "IMP_CULTIVATOR" }, { 9, "IMP_CULTIVATOR_FOLDING" }, { math.huge, "IMP_CULTIVATOR_WIDE" } } },
            WEEDERS = { byWidth = { { 4.5, "IMP_CULTIVATOR" }, { 9, "IMP_CULTIVATOR_FOLDING" }, { math.huge, "IMP_CULTIVATOR_WIDE" } } },
            DISCHARROWS = { trailed = { byWidth = { { 9, "IMP_DISC_HARROW_TRAILED" }, { math.huge, "IMP_DISC_HARROW_WIDE" } } },
                mounted = { byWidth = { { 3.5, "IMP_DISC_HARROW_RIGID" }, { math.huge, "IMP_DISC_HARROW_MOUNTED" } },
                    unknown = "IMP_DISC_HARROW_MOUNTED" } },
            POWERHARROWS = "IMP_POWER_HARROW",
            SPADERS = "IMP_POWER_HARROW",
            VEGETABLEPLANTERS = "IMP_POWER_HARROW",
            ROLLERS = { byWidth = { { 6.5, "IMP_ROLLER_RIGID" }, { 13, "IMP_ROLLER_MEDIUM" }, { 20, "IMP_ROLLER" }, { math.huge, "IMP_ROLLER_HUGE" } },
                unknown = "IMP_ROLLER" },
            SILOCOMPACTION = "IMP_SILO_ROLLER",
            GRASSLANDCARE = "IMP_GRASSLAND_ROLLER",
            SEEDERS = "IMP_SEEDER",
            PLANTERS = "IMP_PLANTER",
            POTATOPLANTING = "IMP_PLANTER",
            ONIONPLANTING = "IMP_PLANTER",
            SUGARCANEPLANTERS = "IMP_PLANTER",
            SEEDTANKS = "IMP_SEED_TANK",
            CUTTERS = { byWidth = { { 12, "IMP_CUTTER" }, { math.huge, "IMP_CUTTER_DOUBLE_KNIFE" } } },
            COMBINEWINDROWER = "IMP_WINDROWER_HEADER",
            HARVESTERS = "IMP_CUTTER",
            CORNHEADERS = "IMP_CORN_HEADER",
            FORAGEHARVESTERCUTTERS = "IMP_CORN_HEADER",
            SPECIALHEADERS = "IMP_CORN_HEADER",
            FORAGEHARVESTERS = "FORAGE_HARVESTER",
            BEETHARVESTERS = "IMP_BEET_HARVESTER",
            ONIONHARVESTING = { byPto = { onionTopper = "IMP_ONION_TOPPER", onionLifter = "IMP_ONION_LIFTER" } },
            POTATOHARVESTING = { byWidth = { { 1, "IMP_POTATO_ONE_ROW" }, { math.huge, "IMP_POTATO_HARVESTER" } }, unknown = "IMP_POTATO_HARVESTER" },
            VEGETABLEHARVESTERS = { byWidth = { { 1, "IMP_POTATO_ONE_ROW" }, { math.huge, "IMP_POTATO_HARVESTER" } },
                unknown = "IMP_POTATO_HARVESTER" },
            STONEPICKERS = "IMP_MULCHER",
            FERTILIZERSPREADERS = { trailed = "IMP_FERTILIZER_TRAILED", mounted = "IMP_FERTILIZER_MOUNTED" },
            MANURESPREADERS = "IMP_MANURE_SPREADER",
            SPRAYERS = { trailed = "IMP_SPRAYER_TRAILED", mounted = "IMP_SPRAYER_MOUNTED" },
            GRAPETOOLS = { trailed = "IMP_SPRAYER_TRAILED", mounted = "IMP_SPRAYER_MOUNTED" },
            SLURRYTOOLS = "IMP_SLURRY_BAR",
            SLURRYTANKS = "IMP_TRAILER",
            SLURRYTRANSPORT = "IMP_TRAILER",
            BARRELS = "IMP_TRAILER",
            TRAILERS = { threeWay = "IMP_TRAILER_THREEWAY", rear = "IMP_TRAILER_TIPPING" },
            TRAILERSCHANGINGSYSTEM = "IMP_TRAILER_TIPPING",
            TRAILERSFLATBED = "IMP_TRAILER",
            TRAILERSSEMI = "IMP_TRAILER",
            LOWLOADERS = "IMP_TRAILER",
            CUTTERTRAILERS = "IMP_TRAILER",
            FORAGEHARVESTERCUTTERTRAILERS = "IMP_TRAILER",
            GRAPETRAILERS = "IMP_TRAILER",
            SUGARCANETRANSPORT = "IMP_TRAILER",
            COTTONTRANSPORT = "IMP_TRAILER",
            ANIMALTRANSPORT = "IMP_ANIMAL_TRAILER",
            AUGERWAGONS = "IMP_AUGER_WAGON",
            FRONTLOADERS = "IMP_FRONT_LOADER",
            FRONTLOADERTOOLS = { rotor = "IMP_ROTOR_BUCKET", hydraulic = "IMP_LOADER_TOOL" },
            TELELOADERTOOLS = { rotor = "IMP_ROTOR_BUCKET", hydraulic = "IMP_LOADER_TOOL" },
            WHEELLOADERTOOLS = { rotor = "IMP_ROTOR_BUCKET", hydraulic = "IMP_LOADER_TOOL" },
            SKIDSTEERTOOLS = { rotor = "IMP_ROTOR_BUCKET", hydraulic = "IMP_LOADER_TOOL" },
            LEVELER = "IMP_BLADE",
            WINTEREQUIPMENT = { moving = "IMP_BLADE" },
            WEIGHTS = { hydraulic = "IMP_LOADER_TOOL", fixed = false },
            PALLETS = false,
            BIGBAGS = false,
            BELTS = "IMP_AUGER",
        },
    },

    FLUIDS = {
        ENGINE_OIL_CONSUMPTION_PER_INTERVAL = 0.15 / 1.45,
        ENGINE_OIL_WEAR_CONSUMPTION = 13.5,
        ENGINE_OIL_LOAD_SHARE = 1.5,

        LEVEL_MIN_MARK = 0.85,
        LEVEL_LOW = 0.70,
        LEVEL_VERY_LOW = 0.50,
        LEVEL_CRITICALLY_LOW = 0.30,
        PICKUP_MIN_MARK_ANGLE = 30,
        PICKUP_STAGE_SECONDS = 60,
        PICKUP_SMOOTHING_SECONDS = 0.5,
        PICKUP_HYSTERESIS_ANGLE = 3,
        PICKUP_HYDRAULIC_SPEED = 0.5,
        UNSUITED_ENGINE_OIL_INTERVAL = 0.5,

        OIL_PRESSURE = {
            IDLE_KPA = 210,
            REFERENCE_TEMP = 100,
            RELIEF_KPA = 345,
            VISCOSITY_40 = 105.6,
            VISCOSITY_100 = 15.6,
            SWITCH_KPA = 49,
            ECU_IDLE_KPA = 150,
            ECU_HIGH_KPA = 250,
            ECU_HIGH_RPM_RATIO = 2,
            ECU_SEVERE_KPA = 100,
            ECU_CONFIRM_MS = 2000,
            WEAR_STEPS = 100,
        },
    },

    DRIVETRAIN = {
        ENABLED = true,

        OPEN_AXLE_SPEED_RATIO = 4.0,
        LOCKED_AXLE_SPEED_RATIO = 0,
        LOCKED_TWIN_TRACK_SPEED_RATIO = 1.0,

        DRIVE_MANAGEMENT_MIN_YEAR = 1993,
        TRACTOR_CATEGORIES = {
            TRACTORSS = true,
            TRACTORSM = true,
            TRACTORSL = true
        },
        STEERING_LOCK_MARGIN = 1,
        AUTO_DISENGAGE_SPEED = 20,
        AUTO_DISENGAGE_STEER_ANGLE = 25,
        AUTO_HYSTERESIS_MS = 250,
        DIFF_LOCK_RELEASE_SPEED = 20,
        DIFF_LOCK_RELEASE_STEER_ANGLE = 15,

        WINDUP_STEER_THRESHOLD = 0.12,
        WINDUP_FRICTION_THRESHOLD = 0.85,
        WINDUP_4WD_FACTOR = 0.15,
        WINDUP_4WD_MAX_STRESS = 0.18,
        WINDUP_ACCUMULATION_RATE = 0.09,
        WINDUP_RELEASE_RATE = 0.25,
        WINDUP_GEAR_EXPONENT = 4,
        WINDUP_INSTANT_DAMAGE = 1 / 4000,
        WINDUP_4WD_WARNING_THRESHOLD = 0.05,
        WINDUP_WARNING_THRESHOLD = 0.22,
        WINDUP_CRITICAL_THRESHOLD = 0.44,

        EXCLUDED_CATEGORIES = {
            CARS = true,
            TRUCKS = true
        },
        MACHINE_CATEGORIES = {
            FRONTLOADERVEHICLES = true,
            TELELOADERVEHICLES = true,
            WHEELLOADERVEHICLES = true,
            SKIDSTEERVEHICLES = true,
            FORKLIFTS = true,
            FORESTRYHARVESTERS = true,
            FORESTRYFORWARDERS = true,
            FORESTRYEXCAVATORS = true
        },

        PARKBRAKE_ENABLED = true,
        PARKBRAKE_AUTO_MIN_YEAR = 2010,
        FRONT_SUSPENSION_SETTLE_MS = 10000,
        FRONT_SUSPENSION_LEVEL_MS = 5000,
        PARKBRAKE_AUTO_STANDSTILL_MS = 45000,
        PARKBRAKE_LEVER_HOLD = 0.5,
        PARKBRAKE_AIR_HOLD = 1.0,
        PARKBRAKE_ROLLING_RESISTANCE = 0.03, 
        PARKBRAKE_DRAG_WEAR_MULTIPLIER = 5.0 
    },

    EXHAUST = {
        ENABLED = true,

        SOOT_TINT = {0.020, 0.020, 0.025},
        OIL_TINT = {0.050, 0.090, 0.350},
        UNBURNT_TINT = {0.980, 0.980, 0.980},
        VAPOUR_TINT = {0.920, 0.930, 0.950},
        CLEAN_TINT = {0.780, 0.780, 0.780},

        K_SOOT = 1.50,
        K_OIL = 1.20,
        K_UNBURNT = 1.00,
        OPACITY_FLOOR = 0.03,

        DEF_SOOT_FACTOR = 0.20,
        METHANE_SOOT_FACTOR = 0.10,
        AFTERTREATMENT_FAULT_FLOOR = 0.35,

        FLOW_BOOST_GAIN = 0.60,

        PLUME_EMIT_SHAPE = "particles/exhaust/plumeEmitShape.i3d",
        PLUME_SPRITES = "soft",
        PLUME_DIRECTORY = "particles/exhaust/",
        PLUME_FILE = "plume.i3d",
        PLUME_HEAT_FILE = "heat.i3d",

        PUFF = {
            OVERLAP_TARGET = 5,
            RATE_MIN = 8,
            RATE_MAX = 720,
            THIN_LEVEL_MAX = 6,
            EXIT_SPEED_MIN = 2.0,
            EXIT_SPEED_FULL = 30.0,
            SPREAD_SHARE = 0.02,
            PIPE_DIAMETER_PER_SQRT_KW = 0.009,
            PIPE_DIAMETER_MIN = 0.06,
            PIPE_DIAMETER_MAX = 0.16,
            SPRITE_GAS_RATIO = 1.65,
            SEEN_EDGE = 0.82, -- share of a sprite's half-width where the smoke texture falls to a tenth of its peak
            LIGHT_SHARE = 0.32, -- light a fully opaque sprite stops over its visible disc
            RADIUS_SHARE = 0.45,
            SIZE_MAX = 8.0,
            JET_SPREAD = 0.22,
            JET_CROSS_SPREAD = 0.10,
            JET_PROFILE_STEP_MS = 50,
            GROWTH_BASE = 0.18,
            GROWTH_PER_WIND = 0.15,
            GROWTH_FIT_SHARE = 0.35,
            GROWTH_FIT_MIN_MS = 400,
            GROWTH_FIT_LEVEL_MIN_MS = 20,
            GROWTH_FIT_MAX_MS = 4000,
            RISE_SPEED = 0.40,
            REFERENCE_SIZE = 0.50,
            LIFE_MIN = 800,
            LIFE_MAX = 8000,
            TAU_VISIBLE = 0.02,
            SPRITE_ALPHA_GAIN = 1.60,
            ALPHA_EPSILON = 0.03,
            FADE_OUT_MS = 300,
            BASE_DAMPING = 1.20,
            DAMPING_CROSS_SPEED = 2.0,
            DAMPING_FLOOR_SHARE = 0.30,
            SURFACE_SPREAD = 0.06,
            SURFACE_FLOW_SHARE = 0.85,
            SURFACE_PUSH_SPEED = 1.5,
            ROOF_PROBE_MIN_RADIUS = 0.30,
            SHELTER_WIND_SHARE = 0.15,
            SHELTER_RADIUS = 8.0,
            SHELTER_CHECK_MS = 200,
            SHELTER_TAU = 400,
            LEE_SEARCH_DISTANCE = 40,
            LEE_PROBE_HEIGHT = 30,
            LEE_MIN_WIND = 0.5,
            LEE_WIND_SHARE = 0.25,
            LEE_FULL_HEIGHTS = 2,
            LEE_RECOVERY_HEIGHTS = 10,
            LEE_TOP_BLEND = 1.5,
            LEE_GROUND_FALLBACK = 2.5,
            INSIDE_HIT_DISTANCE = 0.001,
            POOL_MAX = 400
        },

        EGT = {
            RISE_BY_LOAD = { { 0.135, 130 }, { 0.325, 270 }, { 1, 365 }, { 1.5, 435 } }, -- engine load, K over the air
            REGENERATION_C = 550,
            LINE_TAU = 75000,
            LINE_COOLING_TAU = 390000,
            DILUTION_EXPONENT = 1.30
        },

        HEAT = {
            AIR_REFRACTIVITY = 2.77e-4,
            PATH_FACTOR = 4,
            GAIN = 2.5,
            MIN_DEFLECTION = 1.25e-4,
            CONVECTION_SHARE = 0.5,
            SORT_DISTANCE = 20000,
            TURN_MS = 125,
            EDDY_SPREAD = 20, -- m
            SEEN_EDGE = 0.91, -- share of a sprite's half-width where the shader's gas falls to a tenth
            CLIP_DISTANCE = 80,
            POOL_MAX = 200
        },

        TURBULENCE = {
            BASE = 0.35,
            PER_WIND = 0.30,
            VERTICAL_SHARE = 0.60,
            OCTAVES = {
                {wavelength = 4.0, frequency = 0.35, weight = 1.00},
                {wavelength = 1.7, frequency = 0.70, weight = 0.55},
                {wavelength = 0.7, frequency = 1.40, weight = 0.30}
            }
        },

        VAPOUR = {
            START_C = 8,
            FULL_C = -10,
            K = 1.10,
            HUMIDITY_BASE = 0.60,
            HUMIDITY_WEATHER = 0.40,
            IDLE_SHARE = 0.55,
            COLD_ENGINE_BOOST = 0.40,
            EVAPORATION_WARM_MS = 300,
            EVAPORATION_COLD_MS = 1400
        },

        BURST_DECAY_TAU = 350,
        BURST_EMIT_GAIN = 0.50,
        BURST_SPEED_GAIN = 0.50,
        BURST_TAU_GAIN = 0.50,
        BURST_REFRACTORY = 2000,
        BURST_SLOW_TAU = 250,
        BURST_LATCH_RESET = 0.50,
        BURST_EDGE = {
            BOOST_DEFICIT = 0.30,
            UNBURNT = 0.08,
            WET_STACKING = 0.06,
            PREHEAT = 0.20,
            FAULT = 0.10
        },

        TUNE_INTERVAL = 80,

        PLUME_CLIP_DISTANCE = 150,

        TINT_TAU = 900,
        RISE_TAU = 250,
        SOOT_RISE_TAU = 150,

        SOOT_FALL_TAU = 350,
        BURST_RISE_TAU = 40,
        FALL_TAU = 1200,
        VAPOUR_TAU = 1500,

        ERA_BREAKDOWN_FLOOR = 0.60,

        ERA_FACTORS = {
            {2001, 1.00},
            {2006, 0.70},
            {2011, 0.40},
            {2014, 0.25},
            {9999, 0.18}
        },

        UNBURNT_ERA_FACTORS = {
            {2001, 1.00},
            {2006, 0.90},
            {2011, 0.80},
            {2014, 0.70},
            {9999, 0.60}
        },

        STAGE_V = {
            OUTER_POWER_YEAR = 2019,
            MID_POWER_YEAR = 2020,
            MIN_POWER_KW = 19,
            MID_POWER_MIN_KW = 56,
            MID_POWER_MAX_KW = 130,
            SOOT_FACTOR = 0.15
        },
        STAGE_IV = {
            MIN_POWER_KW = 56,
            HIGH_POWER_MIN_KW = 130,
            MAX_POWER_KW = 560,
            HIGH_POWER_YEAR = 2013,
            MID_POWER_YEAR = 2014
        },
        ADBLUE = {
            BRAND_RATIOS = {
                JOHNDEERE = 0.0311,
                FENDT = 0.0651,
                MASSEYFERGUSON = 0.0706,
                NEWHOLLAND = 0.0817,
                CASEIH = 0.0633,
                CLAAS = 0.0632,
                VALTRA = 0.0655,
                DEUTZFAHR = 0.0419,
                KUBOTA = 0.0380,
                JCB = 0.0620,
                MCCORMICK = 0.0480,
                MERCEDES = 0.0220,
                MERCEDESBENZ = 0.0220,
                MERCEDESBENZTRUCKS = 0.0220
            },
            DEFAULT_RATIO = 0.0586,
            WARNING_LEVEL = 0.10,
            INDUCEMENT_LEVEL = 0.025,
            EMPTY_BLINK_FACTOR = 0.5,
            GAUGE_COLOR = { 0.0075, 0.1248, 0.4508, 1 }
        },
        PARTICULATE_FILTER = {
            FILL_HOURS = 28,
            PASSIVE_LOAD = 0.40,
            REGENERATION_MS = 1500000,
            REGENERATION_COOLANT = 70,
            FORCED_REGENERATION_COOLANT = 60,
            REGENERATION_RPM_SHARE = 1500 / 2100,
            DERATE_LEVEL = 1.14,
            SERVICE_LEVEL = 1.44,
            DERATE_RPM = 1500,
            ASH_CLEANING_HOURS = 5500,
            UNSUITED_OIL_ASH = 1.5
        },
        SCR_INDUCEMENT = {
            DOSING = { LOW_HOURS = 10, SEVERE_HOURS = 20 },
            MONITORING = { LOW_HOURS = 36, SEVERE_HOURS = 100 },
            LOW_TORQUE = 0.75,
            SEVERE_TORQUE = 0.5,
            SEVERE_RPM = 0.6,
            TORQUE_STEP_PER_MINUTE = 0.01
        },
        SOOT = {
            FUEL_IDLE_SHARE = 0.25,
            LOAD_THRESHOLD = 0.80,
            LOAD_FULL = 1.05,
            LOAD_MAX = 0.35,
            WET_STACKING_MAX = 0.35,
            BOOST_DEFICIT_THRESHOLD = 0.45,
            BOOST_DEFICIT_FULL = 0.75,
            TRANSIENT_MAX = 0.50,
            AIR_FILTER_KNEE = 0.50,
            AIR_FILTER_MAX = 0.30,
            SERVICE_THRESHOLD = 1.0,
            SERVICE_FULL = 2.0,
            SERVICE_MAX = 0.10,
            BREAKDOWN_MAX = 1.00
        },

        OIL = {
            IDLE_LOAD_THRESHOLD = 0.30,
            IDLE_BOOST = 1.60,
            BREAKDOWN_MAX = 1.00
        },

        UNBURNT = {
            COLD_THRESHOLD_C = 50,
            COLD_FULL_C = -10,
            COLD_MAX = 0.50,
            CRANKING_BOOST = 2.00,
            PREHEAT_FAULT_MAX = 0.40,
            BREAKDOWN_MAX = 1.00
        }
    },

    PREHEAT = {
        LAMP_TEST_DURATION_MS = 1000,
        FAULT_FLASH_DURATION_MS = 60000,
        START_ASSIST_TEMPERATURE_C = 5,
        ACTIVATION_TEMPERATURE_C = 25,
        WAIT_TIME_CURVE = {
            {-15, 15000},
            {-10, 10000},
            {-5, 5000},
            {0, 4000},
            {5, 2500},
            {20, 2500},
            {25, 0}
        }
    },

    ELECTRICAL = {
        RATING = {
            POWER_RANGE_HP = { 20, 705 },
            YEAR_RANGE = { 1970, 2026 },
            ALTERNATOR_A = { base = 80.7, powerExponent = 0.53, decadeFactor = 1.27 },
            BATTERY_AH = { base = 124.6, powerExponent = 0.60, decadeFactor = 0.93 },
            STARTER_KW = { base = 2.93, powerExponent = 0.44, decadeFactor = 1 },
            ALTERNATOR_STEP_A = 5,
            BATTERY_STEP_AH = 10,
            TELEHANDLER_ALTERNATOR_A = 90,
            SYSTEM_24V_FAMILIES = { FORESTRY = true, ROAD_HEAVY = true, ROOT_HARVESTER = true },
            WHEEL_LOADER_24V_ABOVE_HP = 110,
            BATTERY_24V_AH = 180,
            ROAD_LIGHT = { alternatorA = 140, batteryCapacityAh = 68, starterKw = 2.0, glowPlugs = 4 }
        },
        OCV_CURVE = { { 0, 11.7 }, { 0.25, 12.0 }, { 0.5, 12.2 }, { 0.75, 12.4 }, { 1, 12.6 } },
        REGULATED_VOLTAGE_V = 14.0,
        MIN_CRANKING_VOLTAGE_V = 7.2,
        INTERNAL_RESISTANCE_CURVE = { { -18, 0.51 }, { -10, 0.49 }, { 0, 0.46 }, { 25, 0.30 } },
        EMPTY_RESISTANCE_FACTOR = 2.0,
        CRANKING_DRAG_CURVE = { { -19, 0.65 }, { 22, 1 } },
        CRANKING_RPM = 250,
        FIRING_CRANKING_SPEED = 0.4,
        INACCESSIBLE_CHARGE_CURVE = { { -18, 0.54 }, { -12, 0.44 }, { -7, 0.34 }, { -1, 0.27 }, { 2, 0.21 }, { 10, 0.12 }, { 27, 0 } },
        CHARGE_ACCEPTANCE_BULK = 1.5,
        CHARGE_ACCEPTANCE_TOPPING = 0.04,
        CHARGE_TOPPING_SOC = 0.80,
        ALTERNATOR_IDLE_FACTOR = 2 / 3,
        BASE_LOAD_ECU_A = 15,
        BASE_LOAD_A = 8,
        CAB_FAN_A = 14,
        AIR_CONDITIONING_A = 4,
        AIR_CONDITIONING_MIN_TEMP_C = 20,
        ROAD_LIGHTS_A = 9,
        LAMP_VOLTAGE_V = 12,
        WORK_LAMPS_BEFORE_1990 = 2,
        WORK_LAMPS_BEFORE_2012 = 6,
        WORK_LAMPS_BY_POWER = { { 100, 4 }, { 170, 6 }, { 300, 8 }, { 400, 10 }, { math.huge, 12 } },
        WORK_LAMPS_HARVESTER_FACTOR = 2,
        WORK_LAMP_HALOGEN_W = 55,
        WORK_LAMP_LED_W = 45,
        BEACON_HALOGEN_A = 5.5,
        BEACON_LED_W = 10,
        TURN_LAMPS_PER_SIDE = 2,
        TURN_LAMP_BULB_W = 21,
        TURN_LAMP_LED_W = 4,
        TURN_LIGHT_DUTY = 0.5,
        LED_YEARS = { LOW_BEAM_FAILURE = 2017, HIGH_BEAM_FAILURE = 2017, FRONT_WORK_LIGHTS_FAILURE = 2015,
            REAR_WORK_LIGHTS_FAILURE = 2015, BEACON_LIGHTS_FAILURE = 2017, TURN_LIGHTS_FAILURE = 2016 },
        STARTER_CURRENT_CURVE = { { -20, 165 }, { 0, 145 } },
        STARTER_HEAT_LIMIT_S = { Car = 10, Tractor4 = 30, Tractor6 = 30, Heavy = 30 },
        STARTER_REST_PER_CRANK = 4,
        STARTER_GIVE_UP_SHARE = 20 / 30,
        STARTER_PERMISSIBLE_RISE_K = 105,
        GLOW_PLUG_A = 12,
        GLOW_PLUGS_BY_POWER = { { 130, 4 }, { math.huge, 6 } },
        STANDBY_A = 0.05,
        LEAKAGE_FAULT_A = 0.1,
        SELF_DISCHARGE_PER_YEAR = 0.25,
        SELF_DISCHARGE_REFERENCE_TEMP_C = 20,
        SELF_DISCHARGE_DOUBLING_C = 10,
        BATTERY_LIFE_MONTHS = 66,
        BATTERY_IN_PLACE_AGE_MONTHS = 42,
        BATTERY_FLAT_GRACE_DAYS = 3,
        BATTERY_FLAT_STAGE_DAYS = 7,
        BATTERY_FLAT_SOC = 0.12,
        CABLE_STOP_BEFORE_YEAR = 1990,
        CIRCUIT_ADMISSIBLE_DROP_V = 0.7,
        JUMPER_CABLE_RESISTANCE_OHM = 0.00625,
        CHARGE_WARNING_SHARE = 0.5,
        VOLTAGE_WARNING_MIN_RPM = 512,
        VOLTAGE_WARNING_HIGH_RPM = 1500,
        VOLTAGE_WARNING_IDLE_V = 11.2,
        VOLTAGE_WARNING_HIGH_V = 12.5,
        VOLTAGE_WARNING_24V = 24,
        VOLTAGE_WARNING_DELAY_MS = 5000,
        SYSTEM_VOLTAGE_TAU_MS = 250
    },

    DIAGNOSTIC = {
        LICENCE_PRICE = 595,
        SCAN_DURATION_MS = 120000,
        CVT_CONTROLLERS_YEAR = 1996,
        FULL_BUS_YEAR = 2006,
        SLIP_LIMIT_RATIO = 0.7,
        ACTUATION = {
            PREHEAT_MS = 15000,
            FUEL_PRIMING_MS = 40000,
            FUEL_PRIMING_PRESSURE = 150,
            FUEL_RUNNING_PRESSURE = 80,
            FUEL_RUNNING_LOW_PRESSURE = 70,
            ADBLUE_PRESSURE = 900,
        },
        ECUS = { "ENGINE", "INVERTER", "TRACTION_BATTERY", "CONVERTER", "CHARGER", "TRANSMISSION", "TRACTOR", "HITCH", "HEADER", "VALVES",
            "BRAKES", "SUSPENSION", "STEERING", "LIGHTING", "ARMREST", "ISOBUS", "METAL_DETECTOR", "DASHBOARD" },
        FAULT_CODES = {
            ECU_MALFUNCTION = { ecu = "ENGINE", spn = 523612, warning = 12, critical = 12 },
            AIRFILTER_CLOGGING = { ecu = "ENGINE", spn = 107, warning = 0, critical = 0 },
            TURBOCHARGER_MALFUNCTION = { ecu = "ENGINE", spn = 102, warning = 1, critical = 1 },
            OIL_PRESSURE = { ecu = "ENGINE", spn = 100, warning = 17, critical = 1 },
            COOLANT_TEMPERATURE = { ecu = "ENGINE", spn = 110, warning = 15, critical = 16 },
            COOLANT_TEMPERATURE_SEVERE = { ecu = "ENGINE", spn = 110, warning = 0, critical = 0 },
            COOLANT_LEVEL = { ecu = "ENGINE", spn = 111, warning = 17, critical = 17 },
            DRIVE_OVERHEAT = { ecu = "INVERTER", spn = 5873, warning = 31, critical = 31 },
            TRACTION_BATTERY_TEMPERATURE = { ecu = "TRACTION_BATTERY", spn = 9119, warning = 15, critical = 15 },
            TRACTION_BATTERY_TEMPERATURE_LIMIT = { ecu = "TRACTION_BATTERY", spn = 9119, warning = 16, critical = 16 },
            TRACTION_BATTERY_TEMPERATURE_SEVERE = { ecu = "TRACTION_BATTERY", spn = 9119, warning = 0, critical = 0 },
            FUEL_INJECTOR_MALFUNCTION = { ecu = "ENGINE", spn = 1323, cylinders = 3, warning = 12, critical = 12 },
            SPARK_PLUG_WEAR = { ecu = "ENGINE", spn = 1323, cylinders = 3, warning = 12, critical = 12 },
            GAS_INJECTOR_MALFUNCTION = { ecu = "ENGINE", spn = 1323, cylinders = 3, warning = 12, critical = 12 },
            GAS_PRESSURE_REGULATOR_FAILURE = { ecu = "ENGINE", spn = 1390, warning = 18, critical = 1 },
            GAS_SHUTOFF_SOLENOID_FAILURE = { ecu = "ENGINE", spn = 632, warning = 7, critical = 7 },
            FAN_CLUTCH_FAILURE = { ecu = "ENGINE", spn = 1639, warning = 18, critical = 18 },
            HIGH_PRESSURE_PUMP_MALFUNCTION = { ecu = "ENGINE", spn = 157, warning = 18, critical = 1 },
            FUEL_PUMP_MALFUNCTION = { ecu = "ENGINE", spn = 94, warning = 1, critical = 1 },
            FUEL_METERING_VALVE_FAILURE = { ecu = "ENGINE", spn = 157, warning = 18, critical = 1 },
            RAIL_PRESSURE_SENSOR_FAILURE = { ecu = "ENGINE", spn = 157, warning = 3, critical = 4 },
            RAIL_PRESSURE_LIMITER_FAILURE = { ecu = "ENGINE", spn = 523470, warning = 7, critical = 7 },
            ADBLUE_PUMP_FAILURE = { ecu = "ENGINE", spn = 4375, warning = 5, critical = 4 },
            ADBLUE_DOSER_FAILURE = { ecu = "ENGINE", spn = 3361, warning = 3, critical = 4 },
            NOX_SENSOR_FAILURE = { ecu = "ENGINE", spn = 3216, warning = 2, critical = 4 },
            ADBLUE_FILTER_CLOGGING = { ecu = "ENGINE", spn = 4334, warning = 18, critical = 1 },
            ADBLUE_TANK_LEVEL = { ecu = "ENGINE", spn = 1761, warning = 17, critical = 18 },
            PARTICULATE_FILTER_FAILURE = { branches = {
                [1] = { ecu = "ENGINE", spn = 3251, warning = 1, critical = 1 },
                [2] = { ecu = "ENGINE", spn = 3251, warning = 0, critical = 0 } } },
            PARTICULATE_FILTER_SOOT_OVERLOAD = { ecu = "ENGINE", spn = 524135, warning = 14, critical = 0 },
            PARTICULATE_FILTER_ASH = { ecu = "ENGINE", spn = 3251, warning = 0, critical = 0 },
            CHARGING_OUTPUT = { ecu = "DASHBOARD", spn = 167, warning = 18, critical = 1 },
            LOW_VOLTAGE_HIGH_RPM = { ecu = "DASHBOARD", spn = 168, warning = 17, critical = 17 },
            LOW_VOLTAGE_IDLE = { ecu = "DASHBOARD", spn = 168, warning = 18, critical = 18 },
            PREHEAT_RELAY_FAILURE = { ecu = "ENGINE", spn = 676, warning = 5, critical = 5 },
            TRANSMISSION_PUMP_MALFUNCTION = { ecu = "TRANSMISSION", spn = 127, warning = 18, critical = 1 },
            HYDROSTATIC_UNIT_MALFUNCTION = { ecu = "TRANSMISSION", spn = 526, warning = 7, critical = 7 },
            CVT_HYDRAULIC_CONTROL_VALVE_MALFUNCTION = { ecu = "TRANSMISSION", spn = 526, warning = 7, critical = 7 },
            CVT_ADDON_MALFUNCTION = { ecu = "TRANSMISSION", spn = 526, warning = 7, critical = 7 },
            TRANSMISSION_OIL_TEMPERATURE = { ecu = "TRANSMISSION", spn = 177, warning = 16, critical = 16 },
            HYDRAULIC_PUMP_MALFUNCTION = { ecu = "TRACTOR", spn = 1762, warning = 18, critical = 1 },
            HYDRAULIC_OIL_TEMPERATURE = { ecu = "TRACTOR", spn = 1638, warning = 16, critical = 16 },
            HYDRAULIC_OIL_LEVEL = { ecu = "TRACTOR", spn = 2602, warning = 18, critical = 18 },
            HYDRAULIC_FILTER_CLOGGING = { ecu = "TRACTOR", spn = 1713, warning = 31, critical = 31 },
            PTO_ENGAGEMENT_SOLENOID_FAILURE = { branches = { [1] = { ecu = "TRACTOR", spn = 2910, warning = 5, critical = 5 },
                [2] = { ecu = "TRACTOR", spn = 2910, warning = 7, critical = 7 } } },
            PTO_ENGAGEMENT_SWITCH_FAILURE = { ecu = "TRACTOR", spn = 1894, warning = 2, critical = 2 },
            PTO_CLUTCH_WEAR = { ecu = "TRACTOR", spn = 1883, warning = 7, critical = 7 },
            FRONT_PTO_CLUTCH_FAILURE = { ecu = "TRACTOR", spn = 1882, warning = 7, critical = 7 },
            PTO_OUTPUT_SHAFT_FAILURE = { ecu = "TRACTOR", spn = 1883, warning = 7, critical = 7 },
            PTO_BRAKE_FAILURE = { ecu = "TRACTOR", spn = 1883, warning = 7, critical = 7 },
            PTO_SPEED_SENSOR_FAILURE = { ecu = "TRACTOR", spn = 186, warning = 2, critical = 2 },
            BRAKE_CONTROL_FAILURE = { branches = { [2] = { ecus = { "BRAKES", "TRACTOR" }, spn = 116, warning = 1, critical = 1 } } },
            TRAILER_BRAKE_VALVE_FAILURE = { ecu = "BRAKES", spn = 1058, warning = 18, critical = 18 },
            LOW_BEAM_FAILURE = { ecu = "LIGHTING", spn = 2350, warning = 5, critical = 5 },
            HIGH_BEAM_FAILURE = { ecu = "LIGHTING", spn = 2348, warning = 5, critical = 5 },
            FRONT_WORK_LIGHTS_FAILURE = { ecu = "LIGHTING", spn = 2354, warning = 5, critical = 5 },
            REAR_WORK_LIGHTS_FAILURE = { ecu = "LIGHTING", spn = 2362, warning = 5, critical = 5 },
            BEACON_LIGHTS_FAILURE = { ecu = "LIGHTING", spn = 2386, warning = 5, critical = 5 },
            TURN_LIGHTS_FAILURE = { ecu = "LIGHTING", spn = 2368, warning = 5, critical = 5 },
            METAL_DETECTOR_FAILURE = { ecu = "METAL_DETECTOR", spn = 300502, warning = 14, critical = 14 },
            PARK_BRAKE_CONTROL_FAILURE = { ecus = { "BRAKES", "TRANSMISSION" }, spn = 619, warning = 5, critical = 5 },
            FRONT_SUSPENSION_SENSOR_FAILURE = { ecu = "SUSPENSION", spn = 1721, warning = 2, critical = 2 },
            FRONT_SUSPENSION_CYLINDER_LEAK = { ecu = "SUSPENSION", spn = 523902, warning = 7, critical = 7 },
            GUIDANCE_ANGLE_SENSOR_FAILURE = { ecu = "STEERING", spn = 523822, warning = 2, critical = 2 },
            ARMREST_LEVER_FAILURE = { ecu = "ARMREST", spn = 524105, warning = 3, critical = 3 },
            ISOBUS_CONTROLLER_FAILURE = { ecu = "ISOBUS", spn = 629, warning = 12, critical = 12 },
            HEADER_ENGAGE_FAILURE = { ecu = "HEADER", spn = 1498, warning = 5, critical = 5 },
            UNLOADING_AUGER_SOLENOID_FAILURE = { ecu = "TRACTOR", spn = 3102, warning = 5, critical = 5 },
            INVERTER_MALFUNCTION = { ecu = "INVERTER", spn = 9109, warning = 12, critical = 12 },
            ELECTRIC_MOTOR_WINDING_FAULT = { ecu = "INVERTER", spn = 9115, warning = 16, critical = 0 },
            ELECTRIC_MOTOR_BEARING_WEAR = { ecu = "INVERTER", spn = 9059, warning = 16, critical = 0 },
            MOTOR_POSITION_SENSOR_FAULT = { ecu = "INVERTER", spn = 9067, warning = 2, critical = 2 },
            DCDC_CONVERTER_FAILURE = { ecu = "CONVERTER", spn = 8585, warning = 18, critical = 1 },
            ONBOARD_CHARGER_FAILURE = { ecu = "CHARGER", spn = 4993, warning = 18, critical = 1 },
            HV_INSULATION_LOSS = { ecu = "TRACTION_BATTERY", spn = 8432, warning = 18, critical = 1 },
            TRACTION_BATTERY_CELL_FAULT = { ecu = "TRACTION_BATTERY", spn = 5923, warning = 18, critical = 1 },
            HV_CONTACTOR_FAILURE = { ecu = "TRACTION_BATTERY", spn = 8091, warning = 7, critical = 7 },
            ENGINE_THERMAL_PROTECTION = { ecu = "ENGINE", spn = 110, warning = 16, critical = 0 },
            POWERSHIFT_CLUTCH_FAILURE = { ecu = "TRANSMISSION", spn = 526, warning = 7, critical = 7 },
            POWERSHIFT_REVERSER_FAILURE = { ecu = "TRANSMISSION", spn = 526, warning = 7, critical = 7 },
            TRANSMISSION_CONTROL_FAILURE = { ecu = "TRANSMISSION", spn = 4217, warning = 7, critical = 7 },
            TRANSMISSION_SENSOR_FAILURE = { ecu = "TRANSMISSION", spn = 191, warning = 2, critical = 5,
                branches = { [2] = { ecu = "TRANSMISSION", spn = 127, warning = 3, critical = 5 } } },
            CVT_SENSOR_FAILURE = { ecu = "TRANSMISSION", spn = 191, warning = 2, critical = 5,
                branches = { [2] = { ecu = "TRANSMISSION", spn = 127, warning = 3, critical = 5 } } },
            FOUR_WD_CONTROL_FAILURE = { ecu = "TRACTOR", spn = 2612, warning = 7, critical = 7 },
            DIFF_LOCK_CONTROL_FAILURE = { ecu = "TRACTOR", spn = 569, warning = 7, critical = 7 },
            LIFT_VALVE_FAILURE = { ecu = "HITCH", spn = 4084, warning = 7, critical = 7,
                variants = { header = { ecu = "HEADER", spn = 1519, warning = 5, critical = 5 } } },
            LIFT_POSITION_SENSOR_FAILURE = { ecu = "HITCH", spn = 1873, warning = 2, critical = 2,
                variants = { header = { ecu = "HEADER", spn = 1534, warning = 4, critical = 4 } } },
            HYDRAULIC_SPOOL_VALVE_MALFUNCTION = { ecu = "VALVES", spn = 4084, warning = 18, critical = 18 },
            LOADER_CONTROL_FAILURE = { ecu = "TRACTOR", spn = 2660, warning = 14, critical = 4 },
        },
        COOLING_PARTS = { "ACCESSORY_BELT_FAILURE", "RADIATOR_CORE", "FAN_CLUTCH_FAILURE", "FAN_BLADE_FAILURE",
            "ELECTRIC_COOLING_FAN_FAILURE", "THERMAL_WATER_PUMP", "COOLANT_PUMP_FAILURE", "COOLANT_HOSE_FAILURE" },
        TROUBLESHOOTING = {
            [100] = { checks = { "engineOil", "engineTemperature" },
                parts = { "OIL_PUMP_MALFUNCTION", "MAIN_BEARINGS", "CONROD_BEARINGS" } },
            [107] = { checks = { "airFilter" }, parts = {} },
            [110] = { checks = { "radiator", "engineLoad", "coolant", "airFilter" },
                parts = { "ACCESSORY_BELT_FAILURE", { "THERMOSTAT_MALFUNCTION", branch = 2 } }, hasCoolingParts = true },
            [111] = { checks = { "coolant" },
                parts = { "RADIATOR_CORE", "COOLANT_HOSE_FAILURE", "EXPANSION_TANK_FAILURE", "THERMAL_WATER_PUMP",
                    "CYLINDER_HEAD_GASKET", "CYLINDER_HEAD", "CYLINDER_LINERS" } },
            [167] = { checks = {}, parts = { "ACCESSORY_BELT_FAILURE", "ALTERNATOR" } },
            [168] = { checks = { "lights", "engineSpeed", "voltage" },
                parts = { "POWER_CABLE_CONNECTION_FAILURE", "BATTERY_SULFATION", "ALTERNATOR", "DCDC_CONVERTER_FAILURE",
                    "ACCESSORY_BELT_FAILURE" } },
            [177] = { checks = { "engineLoad", "radiator", "transmissionOil" },
                parts = { "TRANSMISSION_OIL_COOLER_MALFUNCTION", "CVT_HYDRAULIC_CONTROL_VALVE_MALFUNCTION",
                    "HYDROSTATIC_UNIT_MALFUNCTION" },
                commonSumpParts = { "HYDRAULIC_OIL_COOLER_MALFUNCTION" }, hasCoolingParts = true },
            [1638] = { checks = { "radiator", "hydraulicFluid" }, parts = { "HYDRAULIC_OIL_COOLER_MALFUNCTION" }, hasCoolingParts = true },
            [2602] = { checks = { "hydraulicFluid" },
                parts = { "HYDRAULIC_QUICK_COUPLER_FAILURE", "HYDRAULIC_HOSE_EXTERNAL_LEAK", "HYDRAULIC_CYLINDER_INTERNAL_LEAK",
                    "STEERING_CYLINDER_LEAK", "HYDRAULIC_OIL_COOLER_MALFUNCTION" },
                commonSumpParts = { "TRANSMISSION_OIL_LEAK", "PTO_OUTPUT_SEAL_LEAK" } },
            [5873] = { checks = { "engineLoad", "radiator", "coolant" },
                parts = { "ELECTRIC_MOTOR_BEARING_WEAR", "ELECTRIC_MOTOR_WINDING_FAULT" }, hasCoolingParts = true, isCoolingFirst = true },
            [9119] = { checks = { "engineLoad", "charging" }, parts = {} }
        },
        SYMPTOMS = {
            { name = "hard_start", ecus = { "ENGINE" }, checks = { "engineTemperature", "voltage" },
                effects = { "ENGINE_HARD_START_MODIFIER", "GLOW_PLUG_HARD_START_MODIFIER", "ENGINE_FAILURE" },
                systems = { "ENGINE", "FUEL", "ELECTRICAL" } },
            { name = "irregular", ecus = { "ENGINE" }, checks = {},
                effects = { "ENGINE_STALLS_CHANCE", "ENGINE_HESITATION_CHANCE", "IDLE_HUNTING_EFFECT", "GLOW_PLUG_COLD_IDLE_EFFECT" },
                systems = { "ENGINE", "FUEL", "ELECTRICAL" } },
            { name = "power", ecus = { "ENGINE" }, checks = { "engineLoad", "airFilter", "engineTemperature", "adBlue" },
                effects = { "ENGINE_TORQUE_MODIFIER", "PARTICULATE_FILTER_BLOCKED" }, listedEffects = { "SCR_DOSING_FAILURE", "NOX_MONITORING_FAILURE" },
                systems = { "ENGINE", "FUEL", "ELECTRICAL" }, parts = { { "PARTICULATE_FILTER_SOOT_OVERLOAD" }, { "PARTICULATE_FILTER_ASH" } } },
            { name = "white_smoke", ecus = { "ENGINE" }, checks = { "engineTemperature" },
                effects = { "EXHAUST_UNBURNT", "GLOW_PLUG_FAILURE" }, systems = { "ENGINE", "FUEL", "ELECTRICAL" },
                parts = { { "THERMOSTAT_MALFUNCTION", branch = 1 } } },
            { name = "black_smoke", ecus = { "ENGINE" }, checks = { "engineLoad", "airFilter" },
                effects = { "EXHAUST_SOOT" }, systems = { "ENGINE", "FUEL", "ELECTRICAL" } },
            { name = "oil_consumption", ecus = { "ENGINE" }, checks = { "engineOil" },
                effects = { "EXHAUST_OIL" }, systems = { "ENGINE", "FUEL", "ELECTRICAL" } },
            { name = "fuel_consumption", ecus = { "ENGINE" }, checks = { "engineLoad", "airFilter" },
                effects = { "FUEL_CONSUMPTION_MODIFIER" }, systems = { "ENGINE", "FUEL", "ELECTRICAL" } },
            { name = "knock", ecus = { "ENGINE" }, checks = { "engineOil" },
                effects = { "ENGINE_KNOCKING_NOISE_EFFECT", "INJECTOR_KNOCK_NOISE_EFFECT", "PISTON_SLAP_NOISE_EFFECT" },
                systems = { "ENGINE", "FUEL", "ELECTRICAL" } },
            { name = "overheat", ecus = { "ENGINE" }, guide = 110, effects = { "ENGINE_HEAT_MODIFIER", "RADIATOR_HEALTH_MODIFIER",
                "FAN_CLUTCH_MODIFIER", "COOLANT_LEAK_RATE", "THERMOSTAT_HEALTH_MODIFIER", "THERMOSTAT_STUCK_EFFECT" } },
            { name = "oil_pressure", ecus = { "ENGINE" }, guide = 100, effects = { "OIL_PRESSURE_LOSS" } },
            { name = "starter", ecus = { "DASHBOARD" }, checks = { "voltage" },
                effects = { "STARTER_HEALTH_MODIFIER", "BATTERY_HEALTH_MODIFIER", "ELECTRICAL_CONTACT_RESISTANCE_EFFECT" },
                systems = { "ELECTRICAL" } },
            { name = "charging", ecus = { "DASHBOARD" }, guide = 168, effects = { "ALTERNATOR_HEALTH_MODIFIER", "BATTERY_HEALTH_MODIFIER",
                "ELECTRICAL_CONTACT_RESISTANCE_EFFECT", "ELECTRICAL_LEAKAGE_EFFECT" } },
            { name = "slip", ecus = { "TRANSMISSION" }, checks = {},
                effects = { "TRANSMISSION_SLIP_EFFECT", "CVT_SLIP_EFFECT", "DRIVE_LOSS_EFFECT" }, systems = { "TRANSMISSION" } },
            { name = "transmission_hot", ecus = { "TRANSMISSION" }, guide = 177, effects = { "TRANSMISSION_HEAT_MODIFIER",
                "HYDRAULIC_HEAT_MODIFIER", "TRANSMISSION_OIL_LEAK_RATE", "HYDRAULIC_FLUID_LEAK_RATE", "RADIATOR_HEALTH_MODIFIER",
                "FAN_CLUTCH_MODIFIER" } },
            { name = "hydraulics", ecus = { "TRACTOR" }, checks = {},
                effects = { "HYDRAULIC_SPEED_MODIFIER", "HYDRAULIC_FUNCTION_BLOCKED_EFFECT", "HYDRAULIC_FUNCTION_ERRATIC_EFFECT",
                    "ARMREST_FUNCTION_BLOCKED" },
                systems = { "HYDRAULICS" } },
            { name = "hydraulic_hot", ecus = { "TRACTOR" }, guide = 1638, effects = { "HYDRAULIC_HEAT_MODIFIER",
                "HYDRAULIC_FLUID_LEAK_RATE", "RADIATOR_HEALTH_MODIFIER", "FAN_CLUTCH_MODIFIER" } },
            { name = "hitch", ecus = { "HITCH", "TRACTOR" }, checks = {},
                effects = { "LIFT_CONTROL_FAILURE", "HYDRAULIC_SPEED_MODIFIER" },
                listedEffects = { "HYDRAULIC_FUNCTION_BLOCKED_EFFECT", "HYDRAULIC_FUNCTION_ERRATIC_EFFECT", "ARMREST_FUNCTION_BLOCKED" },
                systems = { "HYDRAULICS" } }
        }
    },

    ELECTRIC_DRIVE = {
        MOTOR_STANDSTILL_MULTIPLIER = 0,
        TORQUE_LIFE_EXPONENT = 3,
        OVERLOAD_HEATING_K = 10,
        OVERLOAD_HEATING_SHARE = 0.15,
        DEEP_DISCHARGE_THRESHOLD = 0.15,
        DEEP_DISCHARGE_MULTIPLIER = 3.0,
        BATTERY_HEAT_THRESHOLD = 30,
        BATTERY_HEAT_STEP_K = 15,
        BATTERY_HEAT_FACTOR = 4.53,

        THERMAL = {
            PID_TARGET_TEMP = 60,
            OVERHEAT_THRESHOLD = 70,
            OVERHEAT_FULL_EFFECT = 100,
            TELLTALE = { WARNING = 75, CRITICAL = 80 },
            DERATE = { START = 80, CUT = 100 }
        },
        BATTERY_COLD_STAGES = { 10, 0, -10, -20 },
        BATTERY_HOT = { WARNING = 45, START = 50, CUT = 55, RESUME = 50 },

        BATTERY_CAPACITY_FADE = 0.20,
        CHARGE_ACCEPTANCE_CURVE = { { -10, 0.2 }, { 0, 0.5 }, { 10, 1.0 } },
        CHARGE_SLICE = 0.001
    },

    BRANDS = {
        FENDT = 1.2,
        JOHNDEERE = 1.2,
        VOLVO = 1.1,
        KOMATSU = 1.1,
        PONSSE = 1.1,
        ROTTNE = 1.1,
        CATERPILLAR = 1.1,
        KENWORTH = 1.1,
        PETERBILT = 1.1,
        SCHLUETER = 1.1,
        CLAAS = 1.1,
        ROPA = 1.1,
        HOLMER = 1.1,
        MACK = 1.1,
        KRONE = 1.1,
        KUBOTA = 1.1,
        MAN = 1.1,
        CHALLENGER = 1.1,
        AGCO = 1.1,
        MERCEDES = 1.1,
        MERCEDESBENZ = 1.1,
        MERCEDESBENZTRUCKS = 1.1,
        KRAMER = 1.1,
        VALTRA = 1.2,
        LINDNER = 1.1,
        GMC = 1.1,
        CASEIH = 1.1,
        NEWHOLLAND = 1.1,
        SDF = 1.1,
        MASSEYFERGUSON = 1.2,
        JCB = 1.1,
        DEUTZFAHR = 1.1,
        STEYR = 1.1,
        VERSATILE = 1.1,
        INTERNATIONAL = 1.1,
        FORD = 1.1,
        RENAULT = 1.1,
        INTERNATIONALHARVESTER = 1.1,
        FIAT = 1.1,
        LANDINI = 1.1,
        SAME = 1.1,
        MCCORMICK = 1.1,
        ARMATRAC = 1.1,
        MAHINDRA = 1.1,
        STARA = 1.1,
        PTZKIROWEC = 1.1,
        MTZ = 1.1,
        SKODA = 1.1,
        BUEHRER = 1.1,
        LTZ = 1.1,
        PORSCHEDIESEL = 1.1,
        OLIVER = 1.1,
        ALLISCHALMERS = 1.1,
    },

    SERVICE_REFERENCE_HOURS = 500,
    SERVICE_ACCESS_PROFILES = {
        SIMPLE = {label = "rms_service_access_easy", shopLabel = "rms_shop_service_access_easy", tier = 1},
        STANDARD = {label = "rms_service_access_average", shopLabel = "rms_shop_service_access_average", tier = 2},
        COMPLEX = {label = "rms_service_access_demanding", shopLabel = "rms_shop_service_access_demanding", tier = 3}
    },
    SERVICE_PROGRAM = {
        engine = { hours = 500, months = 12 },
        transmission = { hours = 1000, months = 24 },
        hydraulic = { hours = 1000, months = 24 },
        coolant = { hours = 2000, months = 24 }
    },
    ENGINE_OIL_HOURS_BY_YEAR = {
        { before = 1960, hours = 100 },
        { before = 1980, hours = 220 },
        { before = 2000, hours = 250 },
        { before = 2010, hours = 400 }
    }
}

RMS_Config.savegameFile = "realisticMechanicalSystems.xml"

---Prints a settings file message while debugging
-- @param string text format of the message
-- @param any ... values of the format
local function logSettingsDebug(text, ...)
    if RMS_Config.DEBUG then
        print("[RMS_CFG] " .. string.format(text, ...))
    end
end

RMS_Config.SHARED_SETTINGS = {
    { group = "CORE", field = "BASE_SERVICE_WEAR", isFloat = true },
    { group = "CORE", field = "BASE_SYSTEMS_WEAR", isFloat = true },
    { group = "MAINTENANCE", field = "INSTANT_INSPECTION" },
    { group = "MAINTENANCE", field = "INSTANT_MAINTENANCE_REPAIR" },
    { group = "MAINTENANCE", field = "INSTANT_BODYWORK" },
    { group = "MAINTENANCE", field = "INSTANT_OVERHAUL" },
    { group = "MAINTENANCE", field = "INSTANT_REMAP" },
    { group = "WORKSHOP", field = "DEALER_ALWAYS_AVAILABLE" },
    { group = "WORKSHOP", field = "MOBILE_ALWAYS_AVAILABLE" },
    { group = "WORKSHOP", field = "OWN_ALWAYS_AVAILABLE" },
    { group = "WORKSHOP", field = "MOBILE_WORKSHOP_RESTRICTIONS_ENABLED" },
    { group = "WORKSHOP", field = "OPEN_HOUR", isFloat = true },
    { group = "WORKSHOP", field = "CLOSE_HOUR", isFloat = true },
    { group = "DRIVETRAIN", field = "ENABLED", element = "DRIVETRAIN_ENABLED" },
    { group = "DRIVETRAIN", field = "PARKBRAKE_ENABLED", element = "DRIVETRAIN_PARKBRAKE_ENABLED" },
    { field = "DEBUG", element = "DEBUG_MODE" }
}

RMS_Config.PLAYER_SETTINGS = {
    { group = "EXHAUST", field = "ENABLED", element = "EXHAUST_SMOKE_ENABLED" }
}
RMS_Config.playerFile = "player.xml"

local modName = g_currentModName

---Returns the table of the configuration holding a setting
-- @param table setting entry of RMS_Config.SHARED_SETTINGS or RMS_Config.PLAYER_SETTINGS
-- @return table table table holding the setting
function RMS_Config.getSettingTable(setting)
    return setting.group ~= nil and RMS_Config[setting.group] or RMS_Config
end

---Writes settings under the root of a settings file
-- @param integer xmlFile settings file
-- @param string root root of the file
-- @param table settings settings to write
local function writeSettings(xmlFile, root, settings)
    for _, setting in ipairs(settings) do
        local key, value = root .. "." .. (setting.element or setting.field), RMS_Config.getSettingTable(setting)[setting.field]
        if setting.isFloat then
            setXMLFloat(xmlFile, key, value)
        else
            setXMLBool(xmlFile, key, value)
        end
    end
end

---Reads settings under the root of a settings file, a missing one keeping its value
-- @param integer xmlFile settings file
-- @param string root root of the file
-- @param table settings settings to read
local function readSettings(xmlFile, root, settings)
    for _, setting in ipairs(settings) do
        local key, value = root .. "." .. (setting.element or setting.field), nil
        if setting.isFloat then
            value = getXMLFloat(xmlFile, key)
        else
            value = getXMLBool(xmlFile, key)
        end
        if value ~= nil then
            RMS_Config.getSettingTable(setting)[setting.field] = value
        end
    end
end

---Writes the settings file
-- @param string xmlFileName path of the file
local function writeConfigFile(xmlFileName)
    local xmlFile = createXMLFile("realisticMechanicalSystems", xmlFileName, "realisticMechanicalSystems")
    if xmlFile == 0 then
        logSettingsDebug("SAVE ERROR - createXMLFile failed")
        return
    end

    local root = "realisticMechanicalSystems"
    setXMLInt(xmlFile, root .. "#saveVersion", RMS_Config.CONFIG_VERSION)
    writeSettings(xmlFile, root, RMS_Config.SHARED_SETTINGS)
    RMS_Welcome.saveToXMLFile(xmlFile, root .. ".welcome")

    saveXMLFile(xmlFile)
    delete(xmlFile)
end

---Writes the savegame settings file, on the server
function RMS_Config.saveToXMLFile()
    if not g_currentMission:getIsServer() then
        return
    end

    local savegameFolderPath = g_currentMission.missionInfo.savegameDirectory
    if savegameFolderPath == nil then
        savegameFolderPath = ('%ssavegame%d'):format(getUserProfileAppPath(), g_currentMission.missionInfo.savegameIndex)
    end

    writeConfigFile(savegameFolderPath .. "/" .. RMS_Config.savegameFile)
end

---Reads the savegame settings file
function RMS_Config.loadFromXMLFile()
    local savegameFolderPath = g_currentMission.missionInfo.savegameDirectory
    if savegameFolderPath == nil then
        savegameFolderPath = ('%ssavegame%d'):format(getUserProfileAppPath(), g_currentMission.missionInfo.savegameIndex)
    end

    local xmlFileName = savegameFolderPath .. "/" .. RMS_Config.savegameFile
    if not fileExists(xmlFileName) then
        return
    end

    local xmlFile = loadXMLFile("realisticMechanicalSystems", xmlFileName)
    if xmlFile == 0 then
        logSettingsDebug("LOAD ERROR - loadXMLFile failed")
        return
    end

    local root = "realisticMechanicalSystems"
    RMS_Config.loadedConfigVersion = getXMLInt(xmlFile, root .. "#saveVersion") or 0
    logSettingsDebug("LOAD VERSION %s CURRENT %s", RMS_Config.loadedConfigVersion, RMS_Config.CONFIG_VERSION)
    readSettings(xmlFile, root, RMS_Config.SHARED_SETTINGS)

    if g_currentMission:getIsServer() then
        RMS_Welcome.loadFromXMLFile(xmlFile, root .. ".welcome")
    end

    RMS_Config.applyLoadedVersion()
    delete(xmlFile)
end

---Writes the settings of the local player in his profile
function RMS_Config.savePlayerSettings()
    local folder = getUserProfileAppPath() .. "modSettings"
    if not fileExists(folder) then
        createFolder(folder)
    end
    folder = folder .. "/" .. modName
    if not fileExists(folder) then
        createFolder(folder)
    end

    local xmlFile = createXMLFile("realisticMechanicalSystems", folder .. "/" .. RMS_Config.playerFile, "realisticMechanicalSystems")
    if xmlFile == 0 then
        logSettingsDebug("SAVE ERROR - createXMLFile failed for the player settings")
        return
    end
    writeSettings(xmlFile, "realisticMechanicalSystems", RMS_Config.PLAYER_SETTINGS)
    saveXMLFile(xmlFile)
    delete(xmlFile)
end

---Reads the settings of the local player from his profile
function RMS_Config.loadPlayerSettings()
    local xmlFileName = getUserProfileAppPath() .. "modSettings/" .. modName .. "/" .. RMS_Config.playerFile
    if not fileExists(xmlFileName) then
        return
    end

    local xmlFile = loadXMLFile("realisticMechanicalSystems", xmlFileName)
    if xmlFile == 0 then
        logSettingsDebug("LOAD ERROR - loadXMLFile failed for the player settings")
        return
    end
    readSettings(xmlFile, "realisticMechanicalSystems", RMS_Config.PLAYER_SETTINGS)
    delete(xmlFile)
end

---Compares a loaded settings file with the current configuration format
function RMS_Config.applyLoadedVersion()
    local loadedVersion = RMS_Config.loadedConfigVersion
    local currentVersion = RMS_Config.CONFIG_VERSION
    if loadedVersion > currentVersion then
        Logging.warning("RMS: settings file version %d is newer than supported %d", loadedVersion, currentVersion)
    end
end
