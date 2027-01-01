-- Copyright © 2026 Squallqt. All rights reserved.

---RMS vehicle specialization
RealisticMechanicalSystems = {
    STATUS = {
        READY = 'rms_machine_state_ready',
        INSPECTION = 'rms_machine_state_inspection',
        MAINTENANCE = 'rms_machine_state_maintenance',
        REPAIR = 'rms_machine_state_repair',
        REFILL = 'rms_machine_state_refill',
        OVERHAUL = 'rms_machine_state_overhaul',
        BODYWORK = 'button_repaint',
        REMAP = 'rms_machine_state_remap',
        TYRES = 'rms_machine_state_tyres'
    },

    LOG_DIAGNOSTIC_READING = 'rms_diagnostic_log_title',
    LOG_DIAGNOSTIC_CLEAR = 'rms_diagnostic_clear_log_title',

    STATES = {
        EXCELLENT = 'rms_machine_state_excellent',
        GOOD = 'rms_machine_state_good',
        FAIR = 'rms_machine_state_fair',
        BAD = 'rms_machine_state_bad',
        TERRIBLE = 'rms_machine_state_terrible',
        UNKNOWN = 'rms_machine_state_unknown',
        UP_TO_DATE = "rms_machine_state_up_to_date",
        DUE_SOON = "rms_machine_state_due_soon",
        OVERDUE = "rms_machine_state_overdue",
    },

    SYNC_GROUP = {
        STATE = 1,
        SERVICE_CONTEXT = 2,
        TELEMETRY = 4,
        THERMAL = 8,
        ELECTRICAL = 16,
        FIELDCARE = 32,
        WEAR = 64,
        BREAKDOWNS = 128,
        SERVICE_PROGRESS = 256,
        DRIVETRAIN = 512,
        RESALE = 1024,
        FAULT_MEMORY = 2048
    },

    SYSTEMS = {
        ENGINE = "rms_machine_system_engine",
        TRANSMISSION = "rms_machine_system_transmission",
        HYDRAULICS = "rms_machine_system_hydraulics",
        COOLING = "rms_machine_system_cooling",
        ELECTRICAL = "rms_machine_system_electrical",
        CHASSIS = "rms_machine_system_chassis",
        FUEL = "rms_machine_system_fuel",
        PTO = "rms_machine_system_pto",
        HARVEST = "rms_machine_system_harvest"
    },

    FAULT_ORIGINS = {
        RANDOM = 1,
        DEFECTIVE_PARTS = 2,
        MAKESHIFT = 3
    },

    WORKSHOP = {
    DEALER  = "rms_machine_workshop_dealer",
    MOBILE  = "rms_machine_workshop_mobile",
    OWN     = "rms_machine_workshop_own",
    },

    PART_QUALITIES = {
    OEM         = "rms_machine_part_types_oem",
    USED        = "rms_machine_part_types_used",
    AFTERMARKET = "rms_machine_part_types_aftermarket",
    },

    INSPECTION_LEVELS = {
    STANDARD = "rms_machine_inspection_standard",
    VISUAL   = "rms_machine_inspection_visual",
    COMPLETE = "rms_machine_inspection_complete",
    },

    MAINTENANCE_LEVELS = {
    STANDARD = "rms_machine_maintenance_standard",
    EXTENDED = "rms_machine_maintenance_extended",
    PREVENTIVE = "rms_machine_maintenance_preventive",
    },

    REPAIR_METHODS = {
    LOW    = "rms_machine_repair_type_fix",
    MEDIUM = "rms_machine_repair_type_replacement",
    HIGH = "rms_machine_repair_type_advanced",
    },

    OVERHAUL_EXTENTS = {
    PARTIAL = "rms_machine_overhaul_partial",
    FULL    = "rms_machine_overhaul_full",
    },
}

MessageType.RMS_VEHICLE_RESALE_CHANGED = nextMessageTypeId()
MessageType.RMS_VEHICLE_SERVICE_CHANGED = nextMessageTypeId()

RealisticMechanicalSystems.SYSTEMS_ORDER = {
    RealisticMechanicalSystems.SYSTEMS.ENGINE,
    RealisticMechanicalSystems.SYSTEMS.TRANSMISSION,
    RealisticMechanicalSystems.SYSTEMS.HYDRAULICS,
    RealisticMechanicalSystems.SYSTEMS.COOLING,
    RealisticMechanicalSystems.SYSTEMS.ELECTRICAL,
    RealisticMechanicalSystems.SYSTEMS.CHASSIS,
    RealisticMechanicalSystems.SYSTEMS.FUEL,
    RealisticMechanicalSystems.SYSTEMS.PTO,
    RealisticMechanicalSystems.SYSTEMS.HARVEST
}

RealisticMechanicalSystems.SERVICE_CLOCKS = {
    { key = "engine", progressKey = "engineServiceIntervals", maintenanceLevel = "STANDARD", circuits = { "crankcaseOil" }, systems = { "engine", "fuel" } },
    { key = "transmission", progressKey = "transmissionServiceIntervals", maintenanceLevel = "EXTENDED", circuits = { "gearboxOil" }, systems = { "transmission", "pto" } },
    { key = "hydraulic", progressKey = "hydraulicServiceIntervals", maintenanceLevel = "EXTENDED", circuits = { "hydraulicOil" }, systems = { "hydraulics" } },
    { key = "coolant", progressKey = "coolantServiceIntervals", maintenanceLevel = "PREVENTIVE", circuits = { "coolant" }, systems = { "cooling" } }
}

RealisticMechanicalSystems.SERVICE_CHECKS = { "ACCESSORY_BELT_FAILURE", "HARVEST_DRIVE_BELT_WEAR", "HEADER_DRIVE_BELT_WEAR",
    "LOW_BEAM_FAILURE", "HIGH_BEAM_FAILURE", "TURN_LIGHTS_FAILURE", "FRONT_WORK_LIGHTS_FAILURE", "REAR_WORK_LIGHTS_FAILURE",
    "BEACON_LIGHTS_FAILURE", "FUEL_FILTER_PLUGGED", "HYDRAULIC_FILTER_CLOGGING", "TRANSMISSION_FILTER_CLOGGING",
    "ADBLUE_FILTER_CLOGGING", "GAS_FILTER_CLOGGING", "BATTERY_PLATE_SULFATE", "STEERING_LINKAGE_PLAY", "HYDRAULIC_QUICK_COUPLER_FAILURE" }

-- the harvest organs among them are renewed and billed when worn
RealisticMechanicalSystems.MAJOR_SERVICE_CHECKS = { "INLET_VALVES", "EXHAUST_VALVES", "FUEL_INJECTOR_WEAR", "THERMOSTAT_STICKING",
    "FEEDER_CHAIN_WEAR", "FEED_ACCELERATOR_WEAR", "THRESHING_BAR_WEAR", "CONCAVE_WEAR", "SEPARATION_WEAR", "CLEANING_SIEVE_WEAR",
    "GRAIN_ELEVATOR_WEAR", "STRAW_CHOPPER_WEAR", "FEED_ROLL_WEAR", "CUTTERHEAD_WEAR", "FORAGE_KNIFE_WEAR", "SHEAR_BAR_WEAR",
    "CROP_PROCESSOR_WEAR", "CROP_ACCELERATOR_WEAR", "DISCHARGE_SPOUT_WEAR", "BEET_TOPPER_WEAR", "LIFTING_SHARE_WEAR",
    "BEET_CLEANING_WEAR", "ROOT_ELEVATOR_WEAR", "HOPPER_FLOOR_WEAR", "SIEVE_WEB_WEAR", "HAULM_SEPARATOR_WEAR", "PICKING_UNIT_WEAR",
    "COTTON_FAN_WEAR", "BASE_CUTTER_WEAR", "CANE_FEED_ROLL_WEAR", "CANE_CHOPPER_WEAR", "CANE_EXTRACTOR_WEAR", "CANE_ELEVATOR_WEAR",
    "SHAKER_WEAR", "CATCHING_SCALE_WEAR", "BUCKET_CONVEYOR_WEAR", "CLEANING_FAN_WEAR", "DESTEMMER_WEAR", "VEGETABLE_PICKER_WEAR",
    "VEGETABLE_CLEANING_WEAR", "VEGETABLE_ELEVATOR_WEAR" }

RealisticMechanicalSystems.PART_QUALITIES_ORDER = {
    RealisticMechanicalSystems.PART_QUALITIES.USED,
    RealisticMechanicalSystems.PART_QUALITIES.AFTERMARKET,
    RealisticMechanicalSystems.PART_QUALITIES.OEM
}

RealisticMechanicalSystems.modDirectory = g_currentModDirectory

---Tells whether a value is a number that is neither nan nor infinite
-- @param any value value
-- @return boolean isFinite true for a finite number
function RealisticMechanicalSystems.isFiniteNumber(value)
    return type(value) == "number" and value - value == 0
end

---Returns the savegame key of the specialization
-- @param table savegame savegame
-- @return string key key of the specialization
function RealisticMechanicalSystems.getSavegameKey(savegame)
    return savegame.key .. ".RealisticMechanicalSystems"
end

---Tells whether a vehicle is lent by a contract
-- @param table? vehicle vehicle
-- @return boolean isMission true when lent
function RealisticMechanicalSystems.isMissionVehicle(vehicle)
    return vehicle ~= nil and vehicle.propertyState == VehiclePropertyState.MISSION
end

---Returns a finite number from a value, else the fallback or 0, within finite bounds
-- @param any value value
-- @param any fallback value when the first is not finite
-- @param any minValue lower bound, none when not finite
-- @param any maxValue upper bound, none when not finite
-- @return float number finite number
function RealisticMechanicalSystems.toFiniteNumber(value, fallback, minValue, maxValue)
    local isFinite = RealisticMechanicalSystems.isFiniteNumber
    local number = tonumber(value)
    if not isFinite(number) then
        number = tonumber(fallback)
        if not isFinite(number) then
            number = 0
        end
    end
    local lower, upper = tonumber(minValue), tonumber(maxValue)
    if isFinite(lower) and number < lower then
        number = lower
    end
    if isFinite(upper) and number > upper then
        number = upper
    end
    return number
end

source(g_currentModDirectory .. "scripts/core/RMS_Thermal.lua")
source(g_currentModDirectory .. "scripts/core/RMS_Electrical.lua")
source(g_currentModDirectory .. "scripts/core/RMS_Preheat.lua")
source(g_currentModDirectory .. "scripts/core/RMS_Exhaust.lua")
source(g_currentModDirectory .. "scripts/core/RMS_AdBlue.lua")
source(g_currentModDirectory .. "scripts/core/RMS_TripFuel.lua")
source(g_currentModDirectory .. "scripts/core/RMS_Breakdowns.lua")
source(g_currentModDirectory .. "scripts/core/RMS_Start.lua")
source(g_currentModDirectory .. "scripts/core/RMS_Consumables.lua")
source(g_currentModDirectory .. "scripts/core/RMS_Greasing.lua")
source(g_currentModDirectory .. "scripts/core/RMS_Drivetrain.lua")
source(g_currentModDirectory .. "scripts/core/RMS_Steering.lua")
source(g_currentModDirectory .. "scripts/core/RMS_ElectricDrive.lua")
source(g_currentModDirectory .. "scripts/RMS_CabDisplays.lua")

-- the short name each wear cause is saved under, system by system
RealisticMechanicalSystems.WEAR_CAUSE_ALIASES = {
    overdueServiceCause = "sf",
    fullLoadCause = "mlf", coldEngineCause = "cmf", hotEngineCause = "hmf",
    hardPullCause = "pof", luggingCause = "lf",
    drivetrainWindupFactor = "dwf", coldGearboxCause = "ctf", hotGearboxCause = "hotf",
    heavyLiftCause = "hlf", hydraulicUseCause = "of", coldHydraulicCause = "cof", hotOilFactor = "hof", vibrationCause = "vf",
    filterBypassFactor = "hfbf", transmissionFilterBypassFactor = "tfbf",
    overheatCause = "ohf",
    weatherCause = "wef", starterHeatFactor = "shf",
    steeringLoadCause = "slf", brakedMassCause = "bmf", parkBrakeDragFactor = "pbf", terrainImpactFactor = "tif", greasingCause = "lubf",
    fuelDirtFactor = "fdf", fuelFilterBypassFactor = "ffbf", coldFuelCause = "cff", injectionCause = "hpf",
    deepDischargeFactor = "ddf", batteryHeatFactor = "bhf",
    ptoLoadFactor = "plf", ptoEngagementFactor = "pef", ptoRaisedFactor = "prf",
    harvestEffortFactor = "hef", harvestGrainFactor = "hgf", harvestStrawFactor = "hsf", harvestStoneFactor = "hstf",
    harvestRiceFactor = "hrf", harvestWetFactor = "hwf", headerEngagementFactor = "hdef", headerLubricationFactor = "hdlf"
}

-- the clutch of each PTO side
RealisticMechanicalSystems.PTO_CLUTCHES = { rear = "PTO_CLUTCH_WEAR", front = "FRONT_PTO_CLUTCH_FAILURE" }

-- refused parts: abused, or fitted not new original; index saved
RealisticMechanicalSystems.WARRANTY_ABUSES = { "impact", "heat", "low_level", "fuel_dry", "park_brake", "pto_engagement",
    "stones", "starter", "pto_angle", "windup", "filter", "trailer", "aftermarket_part", "used_part", "oil", "header_engagement",
    "oil_pressure" }
RealisticMechanicalSystems.WARRANTY_ABUSE = {}
for code, reason in ipairs(RealisticMechanicalSystems.WARRANTY_ABUSES) do
    RealisticMechanicalSystems.WARRANTY_ABUSE[reason] = code
end

---Tells whether a warranty reason refuses the fault it is given for
-- @param string? reason warranty reason
-- @return boolean isRefusal true for an overdue service or an abuse
function RealisticMechanicalSystems.getIsWarrantyRefusal(reason)
    return reason == "overdue" or RealisticMechanicalSystems.WARRANTY_ABUSE[reason] ~= nil
end

RealisticMechanicalSystems.WEAR_CAUSE_KEYS = {}
for _, alias in pairs(RealisticMechanicalSystems.WEAR_CAUSE_ALIASES) do
    RealisticMechanicalSystems.WEAR_CAUSE_KEYS[alias] = true
end

local hasAddonGearbox = RMS_Utils.hasAddonGearbox

---Sets the exclusion, the user's choice over the rule
-- @param table spec RMS specialization of the vehicle
local function refreshExclusionState(spec)
    if spec.playerExclusion ~= nil then
        spec.isUntracked = spec.playerExclusion
    else
        spec.isUntracked = spec.isExcludedByRule
    end
end
RealisticMechanicalSystems.refreshExclusionState = refreshExclusionState

RealisticMechanicalSystems.SYNC_GROUP_ALL = 4095

---Flags one or more sync groups dirty on the vehicle
-- @param table? vehicle vehicle
-- @param integer groupBits SYNC_GROUP bits
function RealisticMechanicalSystems.raiseRMSDirty(vehicle, groupBits)
    local spec = vehicle ~= nil and vehicle.spec_RealisticMechanicalSystems or nil
    if spec == nil or not vehicle.isServer or spec.rmsDirtyFlag == nil then
        return
    end

    for connection, mask in pairs(spec.rmsPendingByConnection) do
        spec.rmsPendingByConnection[connection] = bit32.bor(mask, groupBits)
    end

    vehicle:raiseDirtyFlags(spec.rmsDirtyFlag)
end

---
function RealisticMechanicalSystems:onRegisterDashboardValueTypes()
    RMS_CabDisplays.register(self)
end

---Sets the user exclusion flag and replicates it
-- @param boolean isExcluded true to exclude the vehicle
function RealisticMechanicalSystems:setRMSUserExcluded(isExcluded)
    local spec = self.spec_RealisticMechanicalSystems
    if spec.playerExclusion == isExcluded then
        return
    end

    spec.playerExclusion = isExcluded
    spec.networkResaleValue = nil
    refreshExclusionState(spec)
    if not spec.isUntracked then
        RealisticMechanicalSystems.trackMachine(self)
    else
        if self.isClient then
            RMS_Exhaust.reset(self)
        end
        RMS_Drivetrain.releaseControl(self)
        spec.isThermalNoticePending = false
        spec.isDriveRequestHeld = false
        if spec.appliedTractionShare ~= nil then
            spec.appliedTractionShare = nil
            self:updateMotorProperties()
        end
    end

    self:updateFaultEffects()
    RMS_TyreWear.refresh(self)
    RealisticMechanicalSystems.raiseRMSDirty(self, RealisticMechanicalSystems.SYNC_GROUP_ALL)
    if self.isServer then
        RMS_TrackingChoiceEvent.sendToClients(self, spec.playerExclusion)
    end
end

---Returns the time scale of the mission, 1 when unset or not positive
-- @return float timeScale time scale
local function getClockSpeed()
    local timeScale = g_currentMission.missionInfo.timeScale or 1
    return timeScale > 0 and timeScale or 1
end
RealisticMechanicalSystems.getClockSpeed = getClockSpeed

local SYSTEM_SYNC_EPSILON = 0.001
local OVERLOAD_FACTOR_ALIASES_BY_SYSTEM = {
    engine = { "mlf", "hmf", "lf" },
    transmission = { "pof", "lf", "hotf" },
    harvest = { "hef" }
}

---Returns the breakdown fields the clients show, as one comparable string
-- @param table breakdowns breakdowns by id
-- @return string text fields of every breakdown
local function getFaultsSignature(breakdowns)
    local entries = {}
    for id, breakdown in pairs(breakdowns) do
        table.insert(entries, string.format("%s,%d,%d,%d,%d,%d,%d", id, breakdown.stage,
            breakdown.isVisible and 1 or 0, breakdown.isPickedForRepair and 1 or 0, breakdown.isActive and 1 or 0,
            breakdown.source, breakdown.usedPartHours or 0))
    end
    table.sort(entries)
    return table.concat(entries, ";")
end

---Tells whether two numbers differ past a tolerance, nil reading 0
-- @param any last value sent
-- @param any current value now
-- @param float tolerance tolerance
-- @return boolean hasMoved true past the tolerance
local function hasNumberMoved(last, current, tolerance)
    local sanitize = RealisticMechanicalSystems.toFiniteNumber
    return math.abs(sanitize(last, 0) - sanitize(current, 0)) > tolerance
end

---Returns a value a sync group watches, a spec field or read by a function
-- @param string|function source spec field, or function reading the value
-- @param float? tolerance a number moves past it, no tolerance compares as is
-- @return table watched read function and tolerance
local function watch(source, tolerance)
    local read = source
    if type(source) ~= "function" then
        read = function(_, spec) return spec[source] end
    end
    return { read = read, tolerance = tolerance }
end

---Returns the condition and switch of each system
-- @param table _ vehicle
-- @param table spec RMS specialization of the vehicle
-- @return table systems condition and switch by system
local function readSystemsSync(_, spec)
    local systems = {}
    for systemId, systemEntry in pairs(spec.systems) do
        systems[systemId] = { condition = systemEntry.condition, enabled = systemEntry.enabled }
    end
    return systems
end

---Tells whether a system changed
-- @param table? last systems sent
-- @param table current systems now
-- @return boolean hasMoved true when one changed
local function haveSystemsMoved(last, current)
    if last == nil then
        return true
    end
    for systemId, now in pairs(current) do
        local before = last[systemId]
        if before.enabled ~= now.enabled or hasNumberMoved(before.condition, now.condition, SYSTEM_SYNC_EPSILON) then
            return true
        end
    end
    return false
end

-- sync groups in update order, each with the values it watches
local syncGroups = nil

-- the same groups by their bit
local syncGroupsByBit = {}

---Returns the leaks that owe fluid, their liters sent with the level of the circuit they drain
-- @param table _ vehicle
-- @param table spec RMS specialization of the vehicle
-- @return string ids breakdowns joined by semicolons
local function readOwingLeaks(_, spec)
    local ids = {}
    for faultId, debt in pairs(spec.fluidLeakLossDebt) do
        if debt > 0 then
            table.insert(ids, faultId)
        end
    end
    table.sort(ids)
    return table.concat(ids, ";")
end

---Builds the sync groups once the fluids and filters are known
-- @return table groups sync groups in update order
local function getSyncGroups()
    if syncGroups ~= nil then
        return syncGroups
    end
    local GROUP = RealisticMechanicalSystems.SYNC_GROUP
    ---Watches a map of the spec as text
    -- @param string field spec field
    -- @return table watched read function
    local function mapText(field)
        return watch(function(_, spec) return RMS_Utils.numbersToText(spec[field]) end)
    end

    local fieldcare = {
        watch("radiatorDirt", 0.005), watch("airFilterDirt", 0.005), watch("airFilterResidue", 0.005),
        watch("greaseShare", 0.005), watch("greasingDuePoints"), watch("engineOilLevel", 0.005),
        watch("coolantLevel", 0.005), watch("transmissionOilLevel", 0.005), watch("hydraulicFluidLevel", 0.005),
        watch(readOwingLeaks), watch("fieldInspectionSoundActive")
    }
    for _, circuit in ipairs(RMS_Fluids.PICKUP_CIRCUITS) do
        table.insert(fieldcare, watch(function(_, spec) return spec.pickupUncovered[circuit] == true end))
    end
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        table.insert(fieldcare, watch(filter.stateKey, 0.005))
    end
    for _, circuit in ipairs(RMS_Fluids.CIRCUIT_ORDER) do
        table.insert(fieldcare, watch(function(vehicle) return RMS_Fluids.getCompatibility(vehicle, circuit) end, 0.0001))
    end

    syncGroups = {
        { group = GROUP.STATE, watches = { watch("currentState") } },
        { group = GROUP.SERVICE_CONTEXT, watches = {
            watch("serviceChoice"), watch("serviceDetail"), watch("workshopKind"), watch("serviceReadsFaultCodes"),
            watch(function(_, spec) return RMS_Utils.serializeInvoice(spec.pendingServiceInvoice) end) } },
        { group = GROUP.TELEMETRY, watches = {
            watch("workedMs", 60000.0), watch("_fuelUsageRaw", 0.3),
            watch("engineWorkShare", 0.01), watch("motorDemand", 0.01),
            watch("engineTorqueCap", 0.01), watch("engineRpmCap", 0.5),
            watch("drivenWheelSlip", 0.01),
            watch(function(_, spec) return spec.fuelReading.isParticulateFilterRegenerating end),
            watch(RMS_DiagnosticTool.getRegenerationState), watch(RMS_DiagnosticTool.getRegenerationProgress, 0.01),
            watch("tripFuelLitres", 0.5), watch("tripEngineTime", 60000.0), watch("tripWorkFuelLitres", 0.5),
            watch("tripWorkedHectares", 0.01) } },
        { group = GROUP.THERMAL, prepare = function(vehicle) RMS_Thermal.getEngineTemperature(vehicle) end, watches = {
            watch("rawHydraulicTemperature", 0.05), watch("tractionBatteryTempC", 0.05), watch("isTractionBatteryCut"),
            watch("rawCoolantTemp", 0.05),
            watch("rawGearboxOilTemp", 0.05) } },
        { group = GROUP.ELECTRICAL, watches = {
            watch("batteryCharge", 0.01), watch("batteryIsolated"), watch("circuitVoltage", 0.01), watch("startState"),
            watch("chargeWarning"), watch("voltageWarning"),
            watch("preheatLampTestActive"), watch("preheatWasRequired"), watch("preheatColdStartFaultSeverity"), watch("isStarterHot") } },
        { group = GROUP.FIELDCARE, watches = fieldcare },
        { group = GROUP.WEAR, watches = {
            watch("engineServiceIntervals", 0.001), watch("engineOilAge", 0.001), watch("transmissionServiceIntervals", 0.001), watch("coolantServiceIntervals", 0.001),
            watch("hydraulicServiceIntervals", 0.001), mapText("serviceCalendar"), mapText("partWarranty"), mapText("usedPartWarranty"),
            watch("warrantyPlan"), watch("warrantyVoided"), watch("remapMotor"), watch("remapAge"), watch("remapByDealer"), watch("machineCondition", 0.001),
            watch("isHeaderSlipping"), watch("isPtoShaftBent"),
            { read = readSystemsSync, hasMoved = haveSystemsMoved } } },
        { group = GROUP.BREAKDOWNS, watches = {
            watch(function(_, spec) return getFaultsSignature(spec.machineFaults) end), mapText("preventiveParts"),
            watch(function(_, spec) return RealisticMechanicalSystems.getSeenBreakdownsText(spec) end) } },
        { group = GROUP.SERVICE_PROGRESS, watches = {
            watch("serviceWorkDone", 500.0), watch("serviceStepsDone"), watch("serviceWorkTime", 500.0) } }
    }
    for _, entry in ipairs(syncGroups) do
        syncGroupsByBit[entry.group] = entry
    end
    return syncGroups
end

---Reads the values a sync group watches
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table entry sync group
-- @return table values values in the order of its watches
local function readSyncGroup(vehicle, spec, entry)
    local values = {}
    for index, watched in ipairs(entry.watches) do
        values[index] = watched.read(vehicle, spec)
    end
    return values
end

---Tells whether a watched value moved since it was last sent
-- @param table watched watched value
-- @param any last value sent
-- @param any current value now
-- @return boolean hasMoved true when it moved
local function hasWatchMoved(watched, last, current)
    if watched.hasMoved ~= nil then
        return watched.hasMoved(last, current)
    elseif watched.tolerance ~= nil then
        return hasNumberMoved(last, current, watched.tolerance)
    end
    return last ~= current
end

---Raises a sync group when one of its values moved since it was sent
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param integer group SYNC_GROUP bit
-- @return boolean isRaised true when raised
local function markGroupDirty(vehicle, spec, group)
    getSyncGroups()
    local entry = syncGroupsByBit[group]
    if entry.prepare ~= nil then
        entry.prepare(vehicle)
    end
    -- a first receiver resets it (onWriteStream)
    spec.rmsLastSync = spec.rmsLastSync or {}
    local sent = spec.rmsLastSync
    local last = sent[group] or {}
    local values = readSyncGroup(vehicle, spec, entry)
    for index, watched in ipairs(entry.watches) do
        if hasWatchMoved(watched, last[index], values[index]) then
            RealisticMechanicalSystems.raiseRMSDirty(vehicle, group)
            sent[group] = values
            return true
        end
    end
    return false
end

---Raises every sync group whose values moved
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
function RealisticMechanicalSystems.markSyncGroupsDirty(vehicle, spec)
    if next(spec.rmsPendingByConnection) == nil then
        RMS_Thermal.getEngineTemperature(vehicle)
        return
    end
    for _, entry in ipairs(getSyncGroups()) do
        markGroupDirty(vehicle, spec, entry.group)
    end
end

---Takes the current values as sent, so a loaded vehicle raises nothing
-- @param table vehicle vehicle
function RealisticMechanicalSystems.storeSyncBaseline(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local sent = {}
    for _, entry in ipairs(getSyncGroups()) do
        sent[entry.group] = readSyncGroup(vehicle, spec, entry)
    end
    spec.rmsLastSync = sent
end

---Flags every group a finished or cancelled service touches
-- @param table vehicle vehicle
function RealisticMechanicalSystems.raiseServiceGroups(vehicle)
    local GROUP = RealisticMechanicalSystems.SYNC_GROUP
    for _, group in ipairs({ GROUP.STATE, GROUP.SERVICE_CONTEXT, GROUP.WEAR, GROUP.BREAKDOWNS, GROUP.SERVICE_PROGRESS }) do
        markGroupDirty(vehicle, vehicle.spec_RealisticMechanicalSystems, group)
    end
end

-- savegame attributes of a vehicle: name, type, content, default
local SAVEGAME_ATTRIBUTES = {
    { "userExclusion", "BOOL", "User decision overriding the automatic exclusion, absent when the user has no opinion" },
    { "engineServiceIntervals", "FLOAT", "Intervals the engine oil clock has run, 0 just serviced" },
    { "transmissionServiceIntervals", "FLOAT", "Intervals the transmission oil clock has run" },
    { "coolantServiceIntervals", "FLOAT", "Intervals the coolant clock has run" },
    { "hydraulicServiceIntervals", "FLOAT", "Intervals the separate hydraulic oil clock has run" },
    { "serviceCalendar", "STRING", "Calendar start ages by service circuit" },
    { "warrantyPlan", "INT", "Factory warranty plan" },
    { "partWarranty", "STRING", "Dealer part warranty expiry ages" },
    { "usedPartWarranty", "STRING", "Used part warranty expiry ages" },
    { "warrantyVoided", "BOOL", "Warranty lost to an engine remap" },
    { "remapMotor", "INT", "Engine configuration remapped, 0 on stock software" },
    { "remapAge", "INT", "Machine age in months at the remap" },
    { "remapByDealer", "BOOL", "Remap by the dealer, factory software" },
    { "breakdowns", "STRING", "Breakdowns on the machine, encoded" },
    { "faultMemory", "STRING", "Stored controller fault codes" },
    { "state", "STRING", "Service under way, ready when none" },
    { "workedMs", "FLOAT", "Working time counted by RMS, in ms" },
    { "coolantTemp", "FLOAT", "Engine coolant temperature, in degrees" },
    { "gearboxOilTemp", "FLOAT", "Transmission oil temperature, in degrees" },
    { "hydraulicTemperature", "FLOAT", "Separate hydraulic oil temperature, in degrees" },
    { "batteryCharge", "FLOAT", "Battery charge, 1 full" },
    { "batteryFlatDays", "FLOAT", "Consecutive calendar days with an empty battery, a game month lasting a calendar month", 0 },
    { "batteryIsolated", "BOOL", "Battery isolator open", false },
    { "tractionBatteryTempC", "FLOAT", "Traction battery temperature of an electric vehicle" },
    { "isTractionBatteryCut", "BOOL", "Traction cut by a hot traction battery, until it cools", false },
    { "radiatorDirt", "FLOAT", "Radiator clogging, 1 fully clogged" },
    { "fanRunningSinceReversal", "FLOAT", "Engine running time since the last fan reversal, in ms" },
    { "airFilterDirt", "FLOAT", "Air filter clogging level" },
    { "airFilterResidue", "FLOAT", "Air filter clogging a blow out cannot remove" },
    { "engineOilLevel", "FLOAT", "Engine oil level" },
    { "coolantLevel", "FLOAT", "Coolant level" },
    { "transmissionOilLevel", "FLOAT", "Transmission oil level" },
    { "hydraulicFluidLevel", "FLOAT", "Hydraulic fluid level" },
    { "engineOilCompatibility", "FLOAT", "Engine oil mixture compatibility" },
    { "coolantCompatibility", "FLOAT", "Coolant mixture compatibility" },
    { "transmissionOilCompatibility", "FLOAT", "Transmission oil mixture compatibility" },
    { "hydraulicFluidCompatibility", "FLOAT", "Hydraulic fluid mixture compatibility" },
    { "engineOilSuitedShare", "FLOAT", "Share of the engine oil its manual asks for" },
    { "engineOilWinterGrade", "FLOAT", "Winter grade of the engine oil, mixed by the litre, 0 until the machine is read" },
    { "engineOilAge", "FLOAT", "Intervals the engine oil has aged at the pace of the fuel burnt, 0 when fresh" },
    { "fluidLeakLossDebt", "STRING", "Unreplenished fluid loss by leak" },
    { "pendingFluidRequirements", "STRING", "Physical fluid reserved for the running service" },
    { "wetStackingLevel", "FLOAT", "Wet stacking deposit level" },
    { "particulateFilterLevel", "FLOAT", "Particulate filter soot level, 1 calling a regeneration" },
    { "particulateFilterAsh", "FLOAT", "Particulate filter ash, 1 calling a cleaning" },
    { "particulateFilterOilAsh", "FLOAT", "Part of the filter ash left by an unsuited engine oil" },
    { "scrInducementHours", "FLOAT", "Engine hours since an AdBlue fault was confirmed" },
    { "particulateFilterOverloaded", "BOOL", "Whether the particulate filter overload is shown as a breakdown" },
    { "greasing", "STRING", "Grease points due, hours elapsed and hours late per interval, then the worked day" },
    { "serviceChoice", "STRING", "First choice of the running service" },
    { "serviceDetail", "STRING", "Second choice of the running service" },
    { "workshopKind", "STRING", "Workshop doing the running service" },
    { "serviceReadsFaultCodes", "BOOL", "Whether the workshop of the running service reads the fault codes" },
    { "handledFaults", "STRING", "Breakdowns the running service repairs" },
    { "agreedPrice", "FLOAT", "Price of the running service" },
    { "pendingServiceInvoice", "STRING", "Invoice lines of the running service" },
    { "faultsToInspect", "STRING", "Breakdowns the running inspection has yet to find" },
    { "faultsToRepair", "STRING", "Breakdowns the running repair has yet to clear" },
    { "pendingPreventiveParts", "STRING", "Worn parts the running repair replaces in prevention, with their donor hours" },
    { "serviceStepsDone", "INT", "Step the running service is at" },
    { "serviceWorkTime", "FLOAT", "Length of the running service, in ms" },
    { "serviceWorkDone", "FLOAT", "Time the running service has run, in ms" },
    { "pendingServiceIntervalsStart", "STRING", "Intervals of the service clocks at the start of the running service" },
    { "pendingServiceIntervalsTarget", "STRING", "Intervals of the service clocks the running service restores" },
    { "partWear", "STRING", "Wear of each part" },
    { "partCauses", "STRING", "Wear each cause put on each part since it was fitted" },
    { "partAbuse", "STRING", "Abuse that last wore each part, refusing its warranty" },
    { "pickupAirTime", "STRING", "Seconds each pump has drawn air, or the engine has run short of oil pressure, since its part was fitted" },
    { "causeWear", "STRING", "Wear gathered by each cause, system by system" },
    { "pendingOverhaulPartStart", "STRING", "Wear of each part at the start of the running overhaul" },
    { "pendingOverhaulPartTarget", "STRING", "Wear the running overhaul brings each part to" },
    { "driveMode", "INT", "Drivetrain mode (0=4x2, 1=4WD, 2=AUTO)" },
    { "diffLockRequested", "BOOL", "Differential lock requested" },
    { "tripStartKilometers", "FLOAT", "Odometer reading at the last trip meter reset (km)" },
    { "tripFuelLitres", "FLOAT", "Fuel burnt since the trip meter reset (l)" },
    { "tripEngineTime", "FLOAT", "Engine running time since the trip meter reset (ms)" },
    { "tripWorkFuelLitres", "FLOAT", "Fuel burnt with an implement at work since the reset (l)" },
    { "tripWorkedHectares", "FLOAT", "Ground worked since the trip meter reset (ha)" },
    { "rearPtoEngagementCount", "INT", "Engagements of the rear PTO clutch since it was fitted" },
    { "frontPtoEngagementCount", "INT", "Engagements of the front PTO clutch since it was fitted" },
    { "headerStartCount", "INT", "Header starts since its slip clutch was fitted" }
}

-- savegame attributes of a maintenance log entry
local LOG_ENTRY_ATTRIBUTES = {
    { "id", "INT", "Number of the entry" },
    { "type", "STRING", "Kind of service" },
    { "price", "FLOAT", "Price paid" },
    { "date", "STRING", "Day, month and year of the service" },
    { "location", "STRING", "Workshop of the service" },
    { "firstChoice", "STRING", "First choice of the service" },
    { "secondChoice", "STRING", "Second choice of the service" },
    { "isVisible", "STRING", "Whether the record shows the entry" },
    { "isCompleted", "BOOL", "Whether the service ran to its end" },
    { "invoice", "STRING", "Invoice Lines" }
}

-- savegame attributes of the machine as a log entry found it
local LOG_CONDITION_ATTRIBUTES = {
    { "operatingHours", "FLOAT", "Hours on the meter" },
    { "odometerKilometers", "FLOAT", "Odometer Reading (km)" },
    { "age", "FLOAT", "Age of the machine in months" },
    { "condition", "FLOAT", "Overall condition" },
    { "serviceProgress", "FLOAT", "Progress toward the next service, 1 when due" },
    { "faultsThen", "STRING", "Breakdowns on the machine, encoded" },
    { "faultsTreated", "STRING", "Breakdowns chosen for repair" },
    { "effectsThen", "STRING", "Effects the breakdowns had" },
    { "systems", "STRING", "Condition and switch of each system" },
    { "partWear", "STRING", "Wear of each part" },
    { "batteryCharge", "FLOAT", "Battery charge, 1 full" },
    { "wearExcess", "FLOAT", "Wear over the normal wear" },
    { "wearCauses", "STRING", "Share of each cause of wear" }
}

---Finishes the running service at once
-- @param table vehicle vehicle
function RealisticMechanicalSystems.finishServiceNow(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local timeLeft = RealisticMechanicalSystems.getServiceTimeLeft(spec)
    vehicle:updateWorkshopService(math.ceil(timeLeft / getClockSpeed()) + 1, true)

    if spec.currentState ~= RealisticMechanicalSystems.STATUS.READY then
        spec.serviceWorkDone = spec.serviceWorkTime
        vehicle:finishWorkshopService()
    end
end

---
function RealisticMechanicalSystems.initSpecialization()
    local schema = Vehicle.xmlSchema
    local savegame = Vehicle.xmlSchemaSavegame
    ---Registers savegame attributes under a path
    -- @param string path XML path
    -- @param table attributes name, type, content and default of each attribute
    local function register(path, attributes)
        for _, attribute in ipairs(attributes) do
            savegame:register(XMLValueType[attribute[2]], path .. "#" .. attribute[1], attribute[3], attribute[4])
        end
    end

    schema:setXMLSpecializationType("RealisticMechanicalSystems")
    local base = "vehicles.vehicle(?).RealisticMechanicalSystems"
    register(base, SAVEGAME_ATTRIBUTES)
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        savegame:register(XMLValueType.FLOAT, base .. "#" .. filter.stateKey, "Filter clogging, 1 when its change falls due")
    end
    local entry = base .. ".serviceRecords.entry(?)"
    register(entry, LOG_ENTRY_ATTRIBUTES)
    register(entry .. ".stateThen", LOG_CONDITION_ATTRIBUTES)
    RMS_CabDisplays.registerXMLPaths(schema)
    schema:setXMLSpecializationType()

    RMS_Thermal.registerReversibleFan()
    RealisticMechanicalSystems.registerWarrantyConfiguration()
end

---
function RealisticMechanicalSystems.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onReadStream", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onWriteStream", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onReadUpdateStream", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onWriteUpdateStream", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onUpdate", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onUpdateTick", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onPostUpdate", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onVehiclePhysicsUpdate", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onStartMotor", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onStopMotor", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onLeaveVehicle", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onDeactivate", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onPreRegisterActionEvents", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onRegisterActionEvents", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "saveToXMLFile", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onDelete", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onPostLoad", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onRegisterDashboardValueTypes", RealisticMechanicalSystems)
    SpecializationUtil.registerEventListener(vehicleType, "onSaleItemSet", RealisticMechanicalSystems)
end

---
function RealisticMechanicalSystems.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getIsTabbable", RealisticMechanicalSystems.getIsTabbable)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "repaintVehicle", RMS_Bodywork.repaintVehicle)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getCanMotorRun", RMS_Breakdowns.getCanMotorRun)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getRequiresPower", RMS_DiagnosticTool.getRequiresPower)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getMotorNotAllowedWarning", RMS_Breakdowns.getMotorNotAllowedWarning)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getCanStartAIVehicle", RMS_Breakdowns.getCanStartAIVehicle)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "setMotorState", RMS_Start.setMotorState)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "startMotor", RMS_Start.startMotor)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "stopMotor", RMS_Start.stopMotor)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "updateDamageAmount", RealisticMechanicalSystems.updateDamageAmount)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "setLightsTypesMask", RMS_Breakdowns.setLightsTypesMask)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "setBeaconLightsVisibility", RMS_Breakdowns.setBeaconLightsVisibility)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "setTurnLightState", RMS_Breakdowns.setTurnLightState)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getIsActiveForLights", RMS_Breakdowns.getIsActiveForLights)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getSpeedLimit", RMS_Breakdowns.getSpeedLimitOverwrite)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getCruiseControlSpeed", RealisticMechanicalSystems.getCruiseControlSpeed)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "updateVehiclePhysics", RMS_Breakdowns.updateVehiclePhysics)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "updateVehiclePhysics", RMS_Drivetrain.updateVehiclePhysics)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "updateVehiclePhysics", RMS_TowBar.updateVehiclePhysics)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "updateConsumers", RMS_Breakdowns.updateConsumersOverwrite)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "updateConsumers", RMS_TripFuel.updateConsumers)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getSellPrice", RealisticMechanicalSystems.getSellPrice)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "updateMotorTemperature", RealisticMechanicalSystems.updateMotorTemperature)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "onPlayerEnterVehicle", RealisticMechanicalSystems.onPlayerEnterVehicle)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "addToPhysics", RMS_Drivetrain.addToPhysics)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "brake", RMS_Drivetrain.brake)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getIsActive", RMS_TowBar.getIsActive)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "addCutterArea", RealisticMechanicalSystems.addCutterArea)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "processCombineChopperArea", RMS_Breakdowns.processCombineChopperArea)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "setIsSwathActive", RMS_Breakdowns.setIsSwathActive)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "updateSteeringAngle", RMS_Steering.updateSteeringAngle)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "updateArticulatedAxisRotation", RMS_Steering.updateArticulatedAxisRotation)
end

---
function RealisticMechanicalSystems.registerFunctions(vehicleType)
    SpecializationUtil.registerFunction(vehicleType, "runRoundStep", RealisticMechanicalSystems.runRoundStep)
    SpecializationUtil.registerFunction(vehicleType, "setRMSUserExcluded", RealisticMechanicalSystems.setRMSUserExcluded)

    -- only crab steering registers the articulation hook
    if vehicleType.functions.updateArticulatedAxisRotation == nil
            and SpecializationUtil.hasSpecialization(ArticulatedAxis, vehicleType.specializations) then
        SpecializationUtil.registerFunction(vehicleType, "updateArticulatedAxisRotation", RMS_Steering.passArticulatedAxisRotation)
    end

    SpecializationUtil.registerFunction(vehicleType, "updateFaultEffects", RealisticMechanicalSystems.updateFaultEffects)
    SpecializationUtil.registerFunction(vehicleType, "updateFaultLamps", RealisticMechanicalSystems.updateFaultLamps)
    
    SpecializationUtil.registerFunction(vehicleType, "drawPartFailures", RealisticMechanicalSystems.drawPartFailures)
    SpecializationUtil.registerFunction(vehicleType, "addMachineFault", RealisticMechanicalSystems.addMachineFault)
    SpecializationUtil.registerFunction(vehicleType, "pauseMachineFault", RealisticMechanicalSystems.pauseMachineFault)
    SpecializationUtil.registerFunction(vehicleType, "removeMachineFaults", RealisticMechanicalSystems.removeMachineFaults)
    SpecializationUtil.registerFunction(vehicleType, "getHasMachineFault", RealisticMechanicalSystems.getHasMachineFault)
    SpecializationUtil.registerFunction(vehicleType, "updateMachineFaults", RealisticMechanicalSystems.updateMachineFaults)
    SpecializationUtil.registerFunction(vehicleType, "setMachineFaultStage", RealisticMechanicalSystems.setMachineFaultStage)
    SpecializationUtil.registerFunction(vehicleType, "getMachineFaults", RealisticMechanicalSystems.getMachineFaults)
    SpecializationUtil.registerFunction(vehicleType, "processWornParts", RealisticMechanicalSystems.processWornParts)
    
    SpecializationUtil.registerFunction(vehicleType, "beginWorkshopService", RealisticMechanicalSystems.beginWorkshopService)
    SpecializationUtil.registerFunction(vehicleType, "updateWorkshopService", RealisticMechanicalSystems.updateWorkshopService)
    SpecializationUtil.registerFunction(vehicleType, "finishWorkshopService", RealisticMechanicalSystems.finishWorkshopService)
    SpecializationUtil.registerFunction(vehicleType, "abortWorkshopService", RealisticMechanicalSystems.abortWorkshopService)

    SpecializationUtil.registerFunction(vehicleType, "getOverallCondition", RealisticMechanicalSystems.getOverallCondition)
    SpecializationUtil.registerFunction(vehicleType, "advanceServiceClocks", RealisticMechanicalSystems.advanceServiceClocks)
    SpecializationUtil.registerFunction(vehicleType, "refreshOverallCondition", RealisticMechanicalSystems.refreshOverallCondition)

    SpecializationUtil.registerFunction(vehicleType, "updateSystemWear", RealisticMechanicalSystems.updateSystemWear)
    SpecializationUtil.registerFunction(vehicleType, "wearEngine", RealisticMechanicalSystems.wearEngine)
    SpecializationUtil.registerFunction(vehicleType, "wearTransmission", RealisticMechanicalSystems.wearTransmission)
    SpecializationUtil.registerFunction(vehicleType, "wearHydraulics", RealisticMechanicalSystems.wearHydraulics)
    SpecializationUtil.registerFunction(vehicleType, "wearPto", RealisticMechanicalSystems.wearPto)
    SpecializationUtil.registerFunction(vehicleType, "wearHarvest", RealisticMechanicalSystems.wearHarvest)
    SpecializationUtil.registerFunction(vehicleType, "wearCooling", RealisticMechanicalSystems.wearCooling)
    SpecializationUtil.registerFunction(vehicleType, "wearElectrical", RealisticMechanicalSystems.wearElectrical)
    SpecializationUtil.registerFunction(vehicleType, "wearChassis", RealisticMechanicalSystems.wearChassis)
    SpecializationUtil.registerFunction(vehicleType, "wearFuel", RealisticMechanicalSystems.wearFuel)
    SpecializationUtil.registerFunction(vehicleType, "updateDirectFailures", RealisticMechanicalSystems.updateDirectFailures)
    SpecializationUtil.registerFunction(vehicleType, "wearSystemAtOnce", RealisticMechanicalSystems.wearSystemAtOnce)
    
    SpecializationUtil.registerFunction(vehicleType, "getIsInWorkshop", RealisticMechanicalSystems.getIsInWorkshop)
    SpecializationUtil.registerFunction(vehicleType, "isSheltered", RealisticMechanicalSystems.isSheltered)
    SpecializationUtil.registerFunction(vehicleType, "onShelterRaycast", RealisticMechanicalSystems.onShelterRaycast)
    SpecializationUtil.registerFunction(vehicleType, "getWorkshopStatus", RealisticMechanicalSystems.getWorkshopStatus)
    
    SpecializationUtil.registerFunction(vehicleType, "advanceTemperatures", RMS_Thermal.advanceTemperatures)
    SpecializationUtil.registerFunction(vehicleType, "advanceEngineHeat", RMS_Thermal.advanceEngineHeat)
    SpecializationUtil.registerFunction(vehicleType, "advanceGearboxHeat", RMS_Thermal.advanceGearboxHeat)
    SpecializationUtil.registerFunction(vehicleType, "smoothTemperatures", RMS_Thermal.smoothTemperatures)
     
    SpecializationUtil.registerFunction(vehicleType, "advanceBattery", RMS_Electrical.advanceBattery)
    SpecializationUtil.registerFunction(vehicleType, "syncDeadBattery", RMS_Electrical.syncDeadBattery)
    SpecializationUtil.registerFunction(vehicleType, "connectPowerSource", RMS_Electrical.connectPowerSource)
    SpecializationUtil.registerFunction(vehicleType, "disconnectPowerSource", RMS_Electrical.disconnectPowerSource)
    
    SpecializationUtil.registerFunction(vehicleType, "updateDrivetrain", RMS_Drivetrain.updateDrivetrain)

    SpecializationUtil.registerFunction(vehicleType, "clogRadiator", RMS_Consumables.clogRadiator)
    SpecializationUtil.registerFunction(vehicleType, "updateAirFilterClogging", RMS_Consumables.updateAirFilterClogging)
    SpecializationUtil.registerFunction(vehicleType, "updateFilterClogging", RMS_Consumables.updateFilterClogging)
    SpecializationUtil.registerFunction(vehicleType, "cleanRadiatorAndAirFilter", RMS_Consumables.cleanRadiatorAndAirFilter)
    SpecializationUtil.registerFunction(vehicleType, "updateFluidLevels", RMS_Consumables.updateFluidLevels)
    SpecializationUtil.registerFunction(vehicleType, "beginFieldInspection", RMS_Consumables.beginFieldInspection)
    SpecializationUtil.registerFunction(vehicleType, "setFieldInspectionPlayerActive", RMS_Consumables.setFieldInspectionPlayerActive)
    SpecializationUtil.registerFunction(vehicleType, "updateFieldInspectionSound", RMS_Consumables.updateFieldInspectionSound)

    SpecializationUtil.registerFunction(vehicleType, "updateAiWorkerSpeed", RealisticMechanicalSystems.updateAiWorkerSpeed)
    SpecializationUtil.registerFunction(vehicleType, "updateAiWorkerBlocked", RealisticMechanicalSystems.updateAiWorkerBlocked)
    SpecializationUtil.registerFunction(vehicleType, "getIsWarrantyCovered", RealisticMechanicalSystems.getIsWarrantyCovered)
    SpecializationUtil.registerFunction(vehicleType, "getWarrantyLimits", RealisticMechanicalSystems.getWarrantyLimits)
    SpecializationUtil.registerFunction(vehicleType, "getIsUsedPartWarrantyCovered", RealisticMechanicalSystems.getIsUsedPartWarrantyCovered)
    SpecializationUtil.registerFunction(vehicleType, "getUsedPartOfferSummary", RealisticMechanicalSystems.getUsedPartOfferSummary)
    SpecializationUtil.registerFunction(vehicleType, "getIsWarrantyServiceOverdue", RealisticMechanicalSystems.getIsWarrantyServiceOverdue)
    SpecializationUtil.registerFunction(vehicleType, "isLeaseMaintenanceCovered", RealisticMechanicalSystems.isLeaseMaintenanceCovered)

    SpecializationUtil.registerFunction(vehicleType, "getWorkshopPrice", RealisticMechanicalSystems.getWorkshopPrice)
    SpecializationUtil.registerFunction(vehicleType, "getWorkshopDuration", RealisticMechanicalSystems.getWorkshopDuration)
    SpecializationUtil.registerFunction(vehicleType, "getWorkshopFinishTime", RealisticMechanicalSystems.getWorkshopFinishTime)
    SpecializationUtil.registerFunction(vehicleType, "getFaultRepairPrice", RealisticMechanicalSystems.getFaultRepairPrice)
    SpecializationUtil.registerFunction(vehicleType, "getRepairPriceLines", RealisticMechanicalSystems.getRepairPriceLines)
    SpecializationUtil.registerFunction(vehicleType, "getMaintenancePriceLines", RealisticMechanicalSystems.getMaintenancePriceLines)
    SpecializationUtil.registerFunction(vehicleType, "getOverhaulPriceLines", RealisticMechanicalSystems.getOverhaulPriceLines)
    
    SpecializationUtil.registerFunction(vehicleType, "recordServiceEntry", RealisticMechanicalSystems.recordServiceEntry)
    SpecializationUtil.registerFunction(vehicleType, "getReportedCondition", RealisticMechanicalSystems.getReportedCondition)
    SpecializationUtil.registerFunction(vehicleType, "getInspectionReportAge", RealisticMechanicalSystems.getInspectionReportAge)
    SpecializationUtil.registerFunction(vehicleType, "getNewestMaintenanceDate", RealisticMechanicalSystems.getNewestMaintenanceDate)
    SpecializationUtil.registerFunction(vehicleType, "getServiceReferenceInterval", RealisticMechanicalSystems.getServiceReferenceInterval)
    SpecializationUtil.registerFunction(vehicleType, "getServiceClocks", RealisticMechanicalSystems.getServiceClocks)
    SpecializationUtil.registerFunction(vehicleType, "getServiceClockHours", RealisticMechanicalSystems.getServiceClockHours)
    SpecializationUtil.registerFunction(vehicleType, "readServiceClock", RealisticMechanicalSystems.readServiceClock)
    SpecializationUtil.registerFunction(vehicleType, "getNextService", RealisticMechanicalSystems.getNextService)
    SpecializationUtil.registerFunction(vehicleType, "getMaintenanceTypes", RealisticMechanicalSystems.getMaintenanceTypes)
    SpecializationUtil.registerFunction(vehicleType, "getMaintenanceLevelInterval", RealisticMechanicalSystems.getMaintenanceLevelInterval)
    SpecializationUtil.registerFunction(vehicleType, "readMaintenanceLevel", RealisticMechanicalSystems.readMaintenanceLevel)
    SpecializationUtil.registerFunction(vehicleType, "getNewestServiceChoices", RealisticMechanicalSystems.getNewestServiceChoices)
    SpecializationUtil.registerFunction(vehicleType, "getPerformedServiceCount", RealisticMechanicalSystems.getPerformedServiceCount)
    
end

---
function RealisticMechanicalSystems:onLeaveVehicle(wasEntered)
    local spec = self.spec_RealisticMechanicalSystems
    spec.shownWarning, spec.shownWarningTime = "", 0

    RMS_Start.onLeaveVehicle(self)
    RMS_Drivetrain.onDriverLeft(self, wasEntered)
end

---
function RealisticMechanicalSystems:onDeactivate()
    RMS_Drivetrain.refreshParkBrakePedal(self)
end

---
function RealisticMechanicalSystems:onPreRegisterActionEvents(isActiveForInput, isActiveForInputIgnoreSelection)
    if self.isClient then
        self:clearActionEventsTable(self.spec_RealisticMechanicalSystems.towBarActionEvents)
        if isActiveForInputIgnoreSelection then
            RMS_TowBar.registerActionEvents(self)
        end
    end
end

---Names the odometer key by what it does: pressed, it shows the trip; held on the trip, it resets it
-- @param table spec RMS specialization of the vehicle
local function updateOdometerHelp(spec)
    g_inputBinding:setActionEventText(spec.odometerActionEvents[InputAction.RMS_TOGGLE_ODOMETER].actionEventId,
        g_i18n:getText(spec.odometerShowsTrip and "rms_trip_reset" or "input_RMS_TOGGLE_ODOMETER"))
    RMS_HeldKeys.set(InputAction.RMS_TOGGLE_ODOMETER, spec.odometerShowsTrip)
end

---
function RealisticMechanicalSystems:onRegisterActionEvents(isActiveForInput, isActiveForInputIgnoreSelection)
    if not self.isClient then
        return
    end

    local spec = self.spec_RealisticMechanicalSystems
    self:clearActionEventsTable(spec.odometerActionEvents)
    self:clearActionEventsTable(spec.fanActionEvents)

    RMS_Drivetrain.registerActionEvents(self, isActiveForInputIgnoreSelection)

    if not isActiveForInputIgnoreSelection then
        return
    end

    if not spec.isUntracked and self.spec_drivable ~= nil then
        local _, odometerEventId = self:addActionEvent(spec.odometerActionEvents, InputAction.RMS_TOGGLE_ODOMETER, self,
            RealisticMechanicalSystems.onOdometerAction, true, true, true, true, nil)
        if odometerEventId ~= nil then
            updateOdometerHelp(spec)
            g_inputBinding:setActionEventTextPriority(odometerEventId, GS_PRIO_HIGH)
            g_inputBinding:setActionEventTextVisibility(odometerEventId, true)
        end
    end

    if not spec.isUntracked and spec.hasReversibleFan then
        local _, fanEventId = self:addActionEvent(spec.fanActionEvents, InputAction.RMS_REVERSE_FAN, self,
            RealisticMechanicalSystems.onReverseFanAction, false, true, false, true, nil)
        if fanEventId ~= nil then
            g_inputBinding:setActionEventText(fanEventId, g_i18n:getText("input_RMS_REVERSE_FAN"))
            g_inputBinding:setActionEventTextPriority(fanEventId, GS_PRIO_HIGH)
            g_inputBinding:setActionEventTextVisibility(fanEventId, true)
        end
    end
end

---Runs the fan reversal key, with its switch click
function RealisticMechanicalSystems:onReverseFanAction()
    RMS_SoundManager.playSample(self.spec_RealisticMechanicalSystems.samples.fanReversalSwitch)
    RMS_FanReversalEvent.send(self)
end

---Runs the odometer key: a press switches odometer and trip, a hold resets the trip
-- @param string actionName input action
-- @param float inputValue input value, 0 on release
function RealisticMechanicalSystems:onOdometerAction(actionName, inputValue)
    local spec = self.spec_RealisticMechanicalSystems
    if inputValue == 0 then
        if not spec.odometerHoldHandled then
            spec.odometerShowsTrip = not spec.odometerShowsTrip
            updateOdometerHelp(spec)
        end
        spec.odometerHoldTime = 0
        spec.odometerHoldHandled = false
        return
    end

    spec.odometerHoldTime = spec.odometerHoldTime + g_currentDt
    if spec.odometerShowsTrip and not spec.odometerHoldHandled and spec.odometerHoldTime >= 1000 then
        spec.odometerHoldHandled = true
        RealisticMechanicalSystems.resetTripMeter(self)
    end
end

---Resets the trip meter and its fuel averages, on every machine
-- @param table vehicle vehicle
-- @param boolean? noEventSend true to send no event
function RealisticMechanicalSystems.resetTripMeter(vehicle, noEventSend)
    vehicle.spec_RealisticMechanicalSystems.tripStartKilometers = RMS_Utils.getOdometerKilometers(vehicle)
    RMS_TripFuel.reset(vehicle.spec_RealisticMechanicalSystems)
    RMS_TripResetEvent.sendEvent(vehicle, noEventSend)
end

---Returns the hours an owner of a care runs a machine between two preventive maintenances
-- @param table vehicle vehicle
-- @param string care care of the owner
-- @return float period hours between them
local function getPreventivePeriod(vehicle, care)
    return RMS_Config.MACHINE.USED_VEHICLE_HISTORY.OWNERS[care].serviceIntervals
        * vehicle:getMaintenanceLevelInterval(RealisticMechanicalSystems.MAINTENANCE_LEVELS.PREVENTIVE)
end

---Dates the last change of each fluid of a used machine, made by its owner at the first limit reached
-- @param table vehicle vehicle
-- @param string care care of the owner
-- @param float hours operating hours
-- @return float sinceService hours run since the newest change
local function seedServiceClocks(vehicle, care, hours)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local serviceIntervals = RMS_Config.MACHINE.USED_VEHICLE_HISTORY.OWNERS[care].serviceIntervals
    local months = math.max(vehicle.age, 1)
    local hoursPerMonth = hours / months
    local sinceService = hours
    for _, clock in ipairs(vehicle:getServiceClocks()) do
        local _, interval = vehicle:getServiceClockHours(clock)
        local period = math.min(clock.months, interval / hoursPerMonth) * serviceIntervals
        -- whole services counted in the unit of each limit, a remainder of the months would round
        local servicesDone = math.max(math.floor(hours / (interval * serviceIntervals)), math.floor(months / (clock.months * serviceIntervals)))
        local monthsRun = math.max(months - servicesDone * period, 0)
        spec[clock.progressKey] = monthsRun * hoursPerMonth / interval
        if clock.key == "engine" then
            spec.engineOilAge = spec[clock.progressKey]
            spec.serviceCalendar.engineOil = math.max(vehicle.age - math.floor(monthsRun), 0)
        end
        spec.serviceCalendar[clock.key] = math.max(vehicle.age - math.floor(monthsRun), 0)
        sinceService = math.min(sinceService, monthsRun * hoursPerMonth)
    end
    return sinceService
end

---Returns the causes that wear a machine beyond the normal rate under an owner of a care
-- @param table vehicle vehicle
-- @param string care care of the owner
-- @return table causes wear rate by cause alias, by system
local function getHistoryCauses(vehicle, care)
    local history = RMS_Config.MACHINE.USED_VEHICLE_HISTORY
    local owner = history.OWNERS[care]
    local causes = {}
    for systemId in pairs(history.BASE_RATES) do
        causes[systemId] = {}
        for alias, value in pairs(history.WORK_CAUSES[systemId] or {}) do
            causes[systemId][alias] = value
        end
    end
    if vehicle.spec_RealisticMechanicalSystems.needsGreasing then
        causes.chassis.lubf = owner.greasingWear
    end
    if owner.serviceIntervals > 1 then
        for _, clock in ipairs(vehicle:getServiceClocks()) do
            for _, systemId in ipairs(clock.systems) do
                causes[systemId].sf = RealisticMechanicalSystems.getMeanServiceWear(systemId, owner.serviceIntervals)
            end
        end
    end
    return causes
end

---Returns the wear statistics of a machine after hours under an owner of a care
-- @param table vehicle vehicle
-- @param string care care of the owner
-- @param float hours operating hours
-- @return table causeWear wear statistics by system
function RealisticMechanicalSystems.getHistoryStats(vehicle, care, hours)
    local C, spec = RMS_Config.MACHINE, vehicle.spec_RealisticMechanicalSystems
    local scale = hours / C.LIFE_METER_HOURS / spec.reliability
    local causeWear = {}
    for systemId, causes in pairs(getHistoryCauses(vehicle, care)) do
        local stats = { total = 0 }
        if spec.systems[systemId].enabled then
            stats.total = C.USED_VEHICLE_HISTORY.BASE_RATES[systemId] * scale
            for alias, value in pairs(causes) do
                stats[alias] = value * scale
                stats.total = stats.total + stats[alias]
            end
        end
        causeWear[systemId] = stats
    end
    return causeWear
end

---Returns the wear rate of a part of a used machine
-- @param table spec RMS specialization of the vehicle
-- @param table causes wear rate by cause alias, by system
-- @param string systemId key of the system
-- @param integer index part of the system
-- @param string partId part
-- @return float rate wear per hour
local function getHistoryWearRate(spec, causes, systemId, index, partId)
    local history = RMS_Config.MACHINE.USED_VEHICLE_HISTORY
    local entry = RMS_Breakdowns.DEFINITIONS[partId]
    local baseShare = 1
    if entry.wearsByCausesOnly then
        baseShare = 0
    elseif entry.wearsWhile ~= nil then
        baseShare = history.LIT_SHARE
    end
    local rate = history.BASE_RATES[systemId] * baseShare
    local shares = spec.partCauseShares[systemId]
    for alias, value in pairs(causes[systemId]) do
        rate = rate + value * (shares[alias] ~= nil and shares[alias][index] or baseShare)
    end
    return rate / RMS_Config.MACHINE.LIFE_METER_HOURS / spec.reliability
end

---Draws the life of a part from its component law
-- @param string partId part
-- @return float life life in part wear
local function drawPartLife(partId)
    local C = RMS_Config.MACHINE
    local life = C.COMPONENT_LIVES[RMS_Breakdowns.DEFINITIONS[partId].component]
    return life.scale / C.MACHINE_LIFE_HOURS * (-math.log(1 - math.random())) ^ (1 / life.shape)
end

---Returns the wear of the battery of a used machine, replaced at each failure
-- @param table vehicle vehicle
-- @return float wear wear since its last replacement
local function getUsedBatteryWear(vehicle)
    local wear = vehicle.age / RMS_Config.ELECTRICAL.BATTERY_LIFE_MONTHS
    local life = drawPartLife("BATTERY_PLATE_SULFATE")
    while wear > life do
        wear = wear - life
        life = drawPartLife("BATTERY_PLATE_SULFATE")
    end
    return wear
end

---Returns the wear of a lit part without record
-- @param table vehicle vehicle
-- @param string partId part
-- @return float wear wear since its last failure
function RealisticMechanicalSystems.getUnrecordedLitPartWear(vehicle, partId)
    local C = RMS_Config.MACHINE
    local wear = vehicle:getOperatingTime() / 3600000 * C.USED_VEHICLE_HISTORY.LIT_SHARE / C.LIFE_METER_HOURS
        / vehicle.spec_RealisticMechanicalSystems.reliability
    local life = drawPartLife(partId)
    while wear > life do
        wear = wear - life
        life = drawPartLife(partId)
    end
    return wear
end

---Adds a breakdown at the stage its elapsed time reached
-- @param table vehicle vehicle
-- @param string partId part
-- @param float elapsed time since the failure (ms)
local function addAgedBreakdown(vehicle, partId, elapsed)
    local stages = RMS_Breakdowns.DEFINITIONS[partId].stages
    local stage = 1
    local duration = RealisticMechanicalSystems.getStageDuration(stages[stage])
    while duration ~= nil and stages[stage + 1] ~= nil and elapsed >= duration do
        elapsed = elapsed - duration
        stage = stage + 1
        duration = RealisticMechanicalSystems.getStageDuration(stages[stage])
    end
    vehicle:addMachineFault(partId, stage, { stageTime = duration ~= nil and elapsed or 0,
        isVisible = stage == #stages and stages[stage].discoveryChance > 0 })
end

---Seeds a used machine from its hours and the care of its owner
-- @param table vehicle vehicle
-- @param string care care of the owner
-- @param boolean withBreakdowns false for a contract machine, lent in working order
function RealisticMechanicalSystems.initializeUsedVehicle(vehicle, care, withBreakdowns)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local C = RMS_Config.MACHINE
    local hours = vehicle:getOperatingTime() / 3600000

    local sinceService, preventivePeriod = seedServiceClocks(vehicle, care, hours), getPreventivePeriod(vehicle, care)

    local parts, causes = {}, getHistoryCauses(vehicle, care)
    for systemId, systemParts in pairs(spec.systemParts) do
        for index, partId in ipairs(systemParts) do
            parts[partId] = { rate = getHistoryWearRate(spec, causes, systemId, index, partId), age = 0, life = drawPartLife(partId),
                renewal = { partId } }
            for _, group in ipairs(C.RENEWAL_GROUPS) do
                if table.hasElement(group.parts, partId) then
                    parts[partId].renewal = group.parts
                    break
                end
            end
        end
    end

    local time, nextPreventive = 0, preventivePeriod
    while time < hours do
        local failedId, step = nil, math.min(hours, nextPreventive) - time
        for partId, part in pairs(parts) do
            if part.rate > 0 and (part.life - part.age) / part.rate < step then
                failedId, step = partId, (part.life - part.age) / part.rate
            end
        end
        for _, part in pairs(parts) do
            part.age = part.age + part.rate * step
        end
        time = time + step
        if failedId ~= nil then
            parts[failedId].failedAt = time
            for _, partId in ipairs(parts[failedId].renewal) do
                if parts[partId] ~= nil then
                    parts[partId].age, parts[partId].life = 0, drawPartLife(partId)
                end
            end
        elseif time >= nextPreventive then
            for _, partId in ipairs(RealisticMechanicalSystems.MAJOR_SERVICE_CHECKS) do
                local part = parts[partId]
                if part ~= nil and RMS_Utils.getIsPartWorn(partId, part.age) then
                    part.age, part.life = 0, drawPartLife(partId)
                end
            end
            nextPreventive = nextPreventive + preventivePeriod
        end
    end

    for systemId, systemParts in pairs(spec.systemParts) do
        for _, partId in ipairs(systemParts) do
            RealisticMechanicalSystems.setFittedPartWear(spec, partId,
                partId == "BATTERY_PLATE_SULFATE" and getUsedBatteryWear(vehicle) or parts[partId].age)
            spec.partAbuse[partId] = nil
        end
        RealisticMechanicalSystems.refreshSystemCondition(spec, systemId)
    end
    spec.causeWear = RealisticMechanicalSystems.getHistoryStats(vehicle, care, hours)
    vehicle:refreshOverallCondition()
    vehicle:setDamageAmount(0.0, true)

    if withBreakdowns then
        vehicle:removeMachineFaults()
        if care == "neglected" then
            for partId, part in pairs(parts) do
                if part.failedAt ~= nil and hours - part.failedAt <= sinceService then
                    addAgedBreakdown(vehicle, partId, (hours - part.failedAt) * 3600000)
                end
            end
        end
    end
end

---Returns the wear of each part of a machine at its hours under an owner of a care
-- @param table vehicle vehicle
-- @param float hours operating hours
-- @param string care care of the owner
-- @return table wear wear by part id
local function getAverageMachineWear(vehicle, hours, care)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local preventivePeriod = getPreventivePeriod(vehicle, care)

    local wear, causes = {}, getHistoryCauses(vehicle, care)
    for systemId, systemParts in pairs(spec.systemParts) do
        for index, partId in ipairs(systemParts) do
            local rate = getHistoryWearRate(spec, causes, systemId, index, partId)
            local renewedAt = 0
            if table.hasElement(RealisticMechanicalSystems.MAJOR_SERVICE_CHECKS, partId) then
                for due = preventivePeriod, hours, preventivePeriod do
                    if RMS_Utils.getIsPartWorn(partId, rate * (due - renewedAt)) then
                        renewedAt = due
                    end
                end
            end
            -- a battery is replaced at each failure, its mean age in place levels off
            local C = RMS_Config.ELECTRICAL
            wear[partId] = partId == "BATTERY_PLATE_SULFATE" and math.min(vehicle.age, C.BATTERY_IN_PLACE_AGE_MONTHS) / C.BATTERY_LIFE_MONTHS
                or rate * (hours - renewedAt)
        end
    end
    return wear
end

---Returns the price of the parts worn beyond an average machine, those wearing unseen left out
-- @param table vehicle vehicle
-- @param float hours operating hours
-- @param table partsDone true by part a repair already renews
-- @return float price price
function RealisticMechanicalSystems.getCatchUpPrice(vehicle, hours, partsDone)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local average = getAverageMachineWear(vehicle, hours, "irregular")
    local price = 0
    for partId, averageWear in pairs(average) do
        local ahead = spec.partWear[partId] - averageWear
        if ahead > 0 and spec.machineFaults[partId] == nil and not partsDone[partId]
            and not RMS_Breakdowns.DEFINITIONS[partId].wearsUnseen then
            price = price + RealisticMechanicalSystems.getPartReplacementPrice(vehicle, partId) * math.min(ahead, 1)
        end
    end
    return price
end

---Adds or removes a breakdown as the vehicle state asks
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param boolean isPresent true to have it
local function setBreakdownPresent(vehicle, faultId, isPresent)
    local getHasMachineFault = vehicle:getHasMachineFault(faultId)
    if isPresent and not getHasMachineFault then
        vehicle:addMachineFault(faultId)
    elseif not isPresent and getHasMachineFault then
        vehicle:removeMachineFaults({ faultId })
    end
end

---Puts a breakdown at the stage the vehicle asks, 0 removing it
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param integer stage stage
local function setBreakdownStage(vehicle, faultId, stage)
    local getHasMachineFault = vehicle:getHasMachineFault(faultId)
    if stage <= 0 then
        if getHasMachineFault then
            vehicle:removeMachineFaults({ faultId })
        end
    elseif not getHasMachineFault then
        vehicle:addMachineFault(faultId, stage)
    elseif vehicle:getMachineFaults()[faultId].stage ~= stage then
        vehicle:setMachineFaultStage(faultId, stage)
    end
end

---Tells whether an active effect carries a flag in its extra data
-- @param table spec RMS specialization of the vehicle
-- @param string flag flag
-- @return boolean hasFlag true when one carries it
local function hasEffectFlag(spec, flag)
    for _, effect in pairs(spec.faultEffects) do
        if effect.parameters ~= nil and effect.parameters[flag] then
            return true
        end
    end
    return false
end

---Tells whether a vehicle is owned, leased or lent by an existing farm
-- @param table vehicle vehicle
-- @return boolean isFarmVehicle true for such a vehicle
local function getIsFarmVehicle(vehicle)
    local PROPERTY = VehiclePropertyState
    local state = vehicle.propertyState
    if state ~= PROPERTY.OWNED and state ~= PROPERTY.LEASED and state ~= PROPERTY.MISSION then
        return false
    end
    local farmId = vehicle:getOwnerFarmId()
    return farmId ~= nil and farmId ~= FarmManager.SPECTATOR_FARM_ID and g_farmManager:getFarmById(farmId) ~= nil
end

---Removes the breakdowns the parts of this vehicle cannot have
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function removeInapplicableBreakdowns(vehicle, spec)
    local listedFaults = {}
    for faultId in pairs(spec.machineFaults) do
        if not RMS_Breakdowns.DEFINITIONS[faultId].fitsMachine(vehicle) then
            table.insert(listedFaults, faultId)
        end
    end
    if #listedFaults > 0 then
        vehicle:removeMachineFaults(listedFaults)
    end
end

---Seeds a vehicle new to RMS from its hours and damage
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function initializeNewToRMS(vehicle, spec)
    spec.isNewToRMS = false
    local isMission = RealisticMechanicalSystems.isMissionVehicle(vehicle)
    local isUsed = vehicle:getFormattedOperatingTime() > 0.01
    if isUsed and not spec.isUntracked then
        local care = isMission and "careful" or RMS_Utils.getOwnerCare(vehicle:getDamageAmount())
        RealisticMechanicalSystems.initializeUsedVehicle(vehicle, care, not isMission)
    end
    if (not isUsed or isMission) and (spec.serviceRecords == nil or #spec.serviceRecords == 0) then
        local TYPES = RealisticMechanicalSystems.INSPECTION_LEVELS
        vehicle:recordServiceEntry(RealisticMechanicalSystems.STATUS.INSPECTION, isMission and TYPES.STANDARD or TYPES.COMPLETE,
            "NONE", 0)
    end
end

---Reads what the model of a machine says of it: make, year, electrics and exhaust
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function readMachineIdentity(vehicle, spec)
    spec.reliability = RealisticMechanicalSystems.getMakeReliability(vehicle)
    local model = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    if model ~= nil then
        spec.year, spec.yearSource = RMS_ProductionYear.getVehicleYear(vehicle, model)
        spec.electricalRating = RMS_Electrical.resolveRating(vehicle)
    end
    spec.hasParticulateFilter = RMS_Exhaust.getHasParticulateFilter(vehicle)
    spec.hasExhaustTreatment = RMS_AdBlue.getHasExhaustTreatment(vehicle)
end

---Puts a farm vehicle under RMS once, its data read and checked
-- @param table vehicle vehicle
local function trackMachine(vehicle)
    if RMS_Main.vehicles[vehicle.uniqueId] ~= nil or not getIsFarmVehicle(vehicle) then
        return
    end
    RMS_Main.addVehicle(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    readMachineIdentity(vehicle, spec)
    if vehicle.isServer then
        RMS_Drivetrain.analyzeLayout(vehicle)
        -- the oil it came with is the dealer's, the unsuited engine oil poured since of the reference grade, a wrong fluid of none
        if spec.engineOilWinterGrade == 0 then
            local dealer, oil = RMS_FluidWorkshop.getDealerWinterGrade(vehicle), RMS_Fluids.getCompatibility(vehicle, "crankcaseOil")
            local unsuited = oil > 0 and math.clamp((oil - spec.engineOilSuitedShare) / oil, 0, 1) or 0
            spec.engineOilWinterGrade = dealer + (RMS_Config.FLUIDS.REFERENCE_WINTER_GRADE - dealer) * unsuited
        end
        -- a saved unsuited share on an engine that takes every oil
        if spec.engineOilSuitedShare < 1 and not RMS_Fluids.getNeedsLowAshOil(vehicle) then
            local share = RMS_Fluids.getEngineOilIntervalShare(vehicle)
            spec.engineServiceIntervals = spec.engineServiceIntervals * share
            spec.engineOilAge = spec.engineOilAge * share
            spec.engineOilSuitedShare = 1
        end
    end
    RealisticMechanicalSystems.buildSystemParts(vehicle)

    if vehicle.isServer then
        vehicle:refreshOverallCondition()
        removeInapplicableBreakdowns(vehicle, spec)
        RMS_FaultMemory.dropWithoutControllers(vehicle)
        RMS_FaultMemory.dropWithoutAdBlue(vehicle)
        if spec.isNewToRMS then
            initializeNewToRMS(vehicle, spec)
        end
        RMS_Drivetrain.resolveParkBrakeKind(vehicle)
    end
end
RealisticMechanicalSystems.trackMachine = trackMachine

---Keeps the cold engine breakdown at -10 deg C or less
-- @param table vehicle vehicle
local function syncColdEngine(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not vehicle.isServer then
        return
    end
    setBreakdownPresent(vehicle, "COLD_ENGINE_BLOCK", spec.rawCoolantTemp <= -10)
end

---Stages the air filter breakdown by its clogging
-- @param table vehicle vehicle
local function syncAirFilterStage(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not vehicle.isServer then
        return
    end
    local stage = 0
    for index, clogging in ipairs(RMS_Config.UPKEEP.AIR_FILTER_STAGES) do
        if spec.airFilterDirt >= clogging then
            stage = index
        end
    end
    setBreakdownStage(vehicle, "AIRFILTER_CLOGGING", stage)
end

---Stops the route driver of another mod as on its own error, its loops reset
-- @param table vehicle vehicle
local function stopRouteDriver(vehicle)
    local driver = vehicle.ad
    local module, stop = driver ~= nil and driver.stateModule or nil, vehicle.stopAutoDrive
    if module == nil or stop == nil or module.isActive == nil or not module:isActive() then
        return
    end
    driver.isStoppingWithError = true
    if module.setLoopsDone ~= nil then
        module:setLoopsDone(0)
    end
    stop(vehicle)
end

---Stops the AI worker and a route driver a breakdown forbids, or a stopped engine its battery cannot start
-- @param table vehicle vehicle
local function stopForbiddenWorkers(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not vehicle.isServer then
        return
    end
    -- an engine stopped by its cable runs on a dead battery, but nothing restarts it; one starting finishes its start
    local motorState = vehicle:getMotorState()
    local isStranded = (motorState == MotorState.OFF or motorState == MotorState.IGNITION) and RMS_Electrical.getIsBatteryTooWeak(vehicle)
    if not isStranded and not hasEffectFlag(spec, "stopsWorker") then
        return
    end

    stopRouteDriver(vehicle)
    if vehicle.stopCurrentAIJob ~= nil and vehicle:getIsAIActive() then
        local message = AIMessageErrorVehicleBroken.new()
        vehicle:stopCurrentAIJob(message)
    end
end

---Returns the wear a cold engine adds, at any load, by the winter grade of its oil
-- @param table vehicle vehicle
-- @return float stress extra wear, 0 when warm, stopped or driven by a helper
local function getColdEngineStress(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not vehicle:getIsMotorStarted() or vehicle:getIsAIActive() then
        return 0
    end
    return RMS_Utils.getColdWearFactor(spec.rawCoolantTemp, RMS_Config.SYSTEMS.ENGINE.COLD_TEMPERATURE,
        RMS_Config.FLUIDS.REFERENCE_WINTER_GRADE - spec.engineOilWinterGrade)
end
RealisticMechanicalSystems.getColdEngineStress = getColdEngineStress

-- delay before the same blinking warning shows again, in ms
local BLINKING_WARNING_REPEAT_MS = 180000

---Returns the overheating warning of the engine, the gearbox or a separate hydraulic oil
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @return string? message l10n key, nil without a warning
local function getThermalWarning(vehicle, spec)
    local ENGINE = RMS_Config.SYSTEMS.ENGINE
    if spec.coolantTemp >= ENGINE.HOT_WARNING and RMS_Utils.getEngineLoadShare(vehicle) > ENGINE.HOT_WARNING_LOAD then
        return "rms_machine_overheat_engine_message"
    end
    -- the first gearbox alert, before its oil lamp
    if spec.gearboxOilTemp >= RMS_Config.SYSTEMS.TRANSMISSION.HOT_WARNING then
        return "rms_machine_overheat_transmission_message"
    end
    return RealisticMechanicalSystems.getIsHydraulicOilHot(vehicle) and "rms_machine_overheat_hydraulic_message" or nil
end

---Blinks an overheating warning, again after a delay
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function syncHeatWarning(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not vehicle.isClient then
        return
    end
    spec.shownWarningTime = math.max(spec.shownWarningTime - dt, 0)

    local message = nil
    if vehicle:getIsMotorStarted() and vehicle:getIsActiveForInput(true) and not vehicle:getIsAIActive() and not spec.isElectricMachine
        and not vehicle:getIsInWorkshop() then
        message = getThermalWarning(vehicle, spec)
    end

    local isNew = spec.shownWarningTime == 0 or spec.shownWarning ~= message
    if message ~= nil and isNew then
        g_currentMission:showBlinkingWarning(g_i18n:getText(message), 3600)
        spec.shownWarning = message
        spec.shownWarningTime = BLINKING_WARNING_REPEAT_MS
    end
end

---Tells the owner once that a machine nobody sits in loses power to overheating
-- @param table vehicle vehicle
local function syncThermalNotice(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not spec.isThermalNoticePending then
        return
    end
    spec.isThermalNoticePending = false
    if spec.faultEffects.ENGINE_THERMAL_TORQUE_LIMIT ~= nil and vehicle:getOwnerFarmId() == g_currentMission:getFarmId() then
        g_currentMission.hud:addSideNotification(RMS_Breakdowns.COLORS.WARNING, string.format(g_i18n:getText("rms_hud_vehicle_notification"),
            vehicle:getFullName(), g_i18n:getText("rms_fault_overheat_protection_stage1_message")))
    end
end

---Tells the driver while the PTO shaft of a towed implement bends past its continuous angle
-- @param table vehicle vehicle
local function syncShaftWarning(vehicle)
    if vehicle.isClient and vehicle.spec_RealisticMechanicalSystems.isPtoShaftBent then
        RMS_Breakdowns.showWarning(vehicle, "rms_pto_shaft_bent_message", 500)
    end
end

---Copies the fuel use the server measures to the clients, shown as is
-- @param table vehicle vehicle
local function shareFuelUse(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local motorized = vehicle.spec_motorized
    if vehicle.isServer then
        local isRunning = vehicle:getIsMotorStarted()
        spec._fuelUsageRaw = isRunning and RealisticMechanicalSystems.toFiniteNumber(motorized.lastFuelUsage, 0, 0, 10000) or 0
    else
        motorized.lastFuelUsage = spec._fuelUsageRaw
    end
end

---Stages the CVT addon breakdown from its damage: 60 % then each 10 %
-- @param table vehicle vehicle
local function syncAddonGearbox(vehicle)
    if not hasAddonGearbox(vehicle) then
        return
    end
    if not vehicle.isServer then
        return
    end
    local damage = vehicle.spec_CVTaddon.CVTdamage
    local stage = 0
    for index, limit in ipairs({ 60.0, 70.0, 80.0, 90.0 }) do
        if damage > limit then
            stage = index
        end
    end
    setBreakdownStage(vehicle, "CVT_ADDON_DAMAGE", stage)
end

---Refreshes how far the drive is overloaded, by the rate it wears at
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
local function updateOverloadLevel(vehicle, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local CORE = RMS_Config.MACHINE
    local isRunning = vehicle:getIsMotorStarted()
    local lastStress = spec.lastOverloadStress

    local highestRate = 0
    for systemTitle, aliases in pairs(OVERLOAD_FACTOR_ALIASES_BY_SYSTEM) do
        local stats = spec.causeWear[systemTitle]
        local stress = 0
        for _, alias in ipairs(aliases) do
            stress = stress + (stats[alias] or 0)
        end
        stress = stress * 10.0
        if isRunning and lastStress[systemTitle] ~= nil then
            highestRate = math.max(highestRate, (stress - lastStress[systemTitle]) * 3600000 / dt)
        end
        lastStress[systemTitle] = stress
    end
    spec.overloadLevel = highestRate * CORE.LIFE_METER_HOURS * CORE.REFERENCE_SYSTEMS_WEAR / CORE.OVERLOAD_WEAR_RATE
end

---
function RealisticMechanicalSystems:onUpdate(dt, ...)
    local spec = self.spec_RealisticMechanicalSystems
    self:updateFieldInspectionSound()
    if self.isClient then
        RMS_TowBar.updateActionEvents(self)
    end
    if spec.isUntracked then return end

    RMS_Thermal.shareEngineTemperature(self)
    RMS_Bodywork.syncPreview(self)

    if self.isServer then
        RealisticMechanicalSystems.updateEngineDemand(self, dt)
    end
    RealisticMechanicalSystems.updateEngineLugging(self)
    if self.isServer then
        RMS_Steering.updateTerrainImpacts(self, dt)
        RMS_Thermal.updateFanReversal(self, dt)
    end
    RMS_Start.update(self, dt)
    RMS_Breakdowns.updateStarter(self, dt)

    local updateDelay = RMS_Config.UPDATE_STEP_MS
    spec.stepWait = spec.stepWait + dt

    if spec.stepWait < updateDelay then
        return
    end

    -- discard missed sample intervals
    spec.stepWait = spec.stepWait % updateDelay
    local updateDt = updateDelay

    trackMachine(self)

    if self.isServer and RMS_Main.vehicles[self.uniqueId] == nil and self:getIsControlled() then
        self:advanceTemperatures(updateDt)
        self:advanceBattery(updateDt)
        self:syncDeadBattery()
    end

    self:smoothTemperatures(updateDt)

    if self.isServer then
        RMS_Fluids.updatePickups(self, updateDt)
    end
    RMS_Fluids.updateOilPressure(self, updateDt)
    if self.isClient then
        RMS_Breakdowns.updateAerationWhines(self)
        RMS_Breakdowns.updateHeaderSlip(self)
    end

    shareFuelUse(self)

    if spec.isElectricMachine then
        RMS_ElectricDrive.syncColdBattery(self)
        RMS_ElectricDrive.syncHotDrive(self)
    else
        syncColdEngine(self)
    end

    syncAirFilterStage(self)

    if self.isServer then
        RMS_Consumables.syncFilterBreakdowns(self)
    end

    syncAddonGearbox(self)
    
    syncHeatWarning(self, updateDt)
    syncShaftWarning(self)

    syncThermalNotice(self)

    RMS_AdBlue.updateMessages(self)

    stopForbiddenWorkers(self)

    self:updateDrivetrain(updateDt)

    if self.isServer and self.getDamageAmount ~= nil and self:getDamageAmount() ~= 0 then self:setDamageAmount(0.0, true) end
    
    self:updateAiWorkerSpeed(updateDt)
    self:updateAiWorkerBlocked(updateDt)

    if self.isClient then
        RMS_Exhaust.update(self)
    end

    for _, applyEffect in pairs(spec.frameUpdates) do
        applyEffect(self, updateDt)
    end
end

---
function RealisticMechanicalSystems:onPostUpdate(dt, ...)
    local spec = self.spec_RealisticMechanicalSystems
    if not self.isClient or spec.isUntracked then return end

    RMS_Exhaust.applyShader(self, dt)
end

---
function RealisticMechanicalSystems:onStartMotor()
    local spec = self.spec_RealisticMechanicalSystems
    RMS_Breakdowns.onStarterCaught(self)
    RMS_Start.onStartMotor(self)
    if self.isClient and not spec.isUntracked then
        RMS_Exhaust.update(self)
        if spec.isElectricMachine then
            RMS_SoundManager.playSample(spec.samples.hvContactor)
        end
    end
end

---
function RealisticMechanicalSystems:onVehiclePhysicsUpdate(acceleratorPedal, brakePedal, automaticBrake, currentSpeed)
    RMS_Drivetrain.onVehiclePhysicsUpdate(self, brakePedal, automaticBrake, currentSpeed)
end

---
function RealisticMechanicalSystems:onStopMotor()
    local spec = self.spec_RealisticMechanicalSystems
    if self.isClient and not spec.isUntracked and spec.isElectricMachine then
        RMS_SoundManager.playSample(spec.samples.hvContactor)
    end
    RMS_Drivetrain.refreshParkBrakePedal(self)
    if self.spec_lights ~= nil and RMS_Breakdowns.getLoadedSpec(self) ~= nil and RMS_Electrical.getKeepsLightsOff(self) then
        if self:getLightsTypesMask() ~= 0 then
            self:setLightsTypesMask(0, true, not self.isServer)
        end
        if self:getBeaconLightsVisibility() then
            self:setBeaconLightsVisibility(false, true, not self.isServer)
        end
        local turnLightState = self:getTurnLightState()
        if turnLightState ~= Lights.TURNLIGHT_OFF and turnLightState ~= Lights.TURNLIGHT_HAZARD then
            self:setTurnLightState(Lights.TURNLIGHT_OFF, true, not self.isServer)
        end
    end
end

-- the wear update of each system, in order
local SYSTEM_WEAR_UPDATES = { "wearEngine", "wearTransmission", "wearHydraulics", "wearPto",
    "wearHarvest", "wearCooling", "wearElectrical", "wearChassis", "wearFuel" }

---Tells the clients a lent machine now belongs to its farm
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function syncPropertyState(vehicle, spec)
    if vehicle.isServer and spec.syncedPropertyState ~= vehicle.propertyState then
        if spec.syncedPropertyState ~= nil then
            RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.STATE)
        end
        spec.syncedPropertyState = vehicle.propertyState
    end
end

---Runs the vehicle simulation step: state, wear, thermal, electrical, services
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:runRoundStep(dt)
    local spec = self.spec_RealisticMechanicalSystems
    if spec.isUntracked then return end
    syncPropertyState(self, spec)

    local gameTime = self:getOperatingTime()
    if spec.workedMs <= 0 and gameTime > 0 then
        spec.workedMs = gameTime
    end
    local isRunning = self:getMotorState() == MotorState.ON
    local engineRunMs = isRunning and dt or 0
    if isRunning then
        spec.workedMs = spec.workedMs + dt
    end

    self:advanceTemperatures(dt)
    self:advanceBattery(dt)
    self:syncDeadBattery()

    if self:getIsInWorkshop() then
        self:updateWorkshopService(dt)
    else
        local isOperating = self:getIsOperating()
        local isMissionVehicle = RealisticMechanicalSystems.isMissionVehicle(self)
        if not isMissionVehicle then
            self:clogRadiator(dt, isOperating)
        end

        if isOperating and not isMissionVehicle then
            self:updateAirFilterClogging(dt)
            self:updateMachineFaults(dt)
            self:drawPartFailures()
        elseif spec.starterTurns and not isMissionVehicle then
            self:drawPartFailures()
        end

        self:advanceServiceClocks(dt)
        for _, updateSystem in ipairs(SYSTEM_WEAR_UPDATES) do
            self[updateSystem](self, dt)
        end
        self:updateDirectFailures()
        self:refreshOverallCondition()
        self:processWornParts()
        if not isMissionVehicle then
            RMS_Greasing.updateMachine(self, engineRunMs)
            self:updateFluidLevels(engineRunMs)
            self:updateFilterClogging(engineRunMs)
        end
        updateOverloadLevel(self, dt)
    end

    if spec.isElectricMachine then
        RMS_ElectricDrive.applyBatteryCapacity(self)
    end

    spec.faultMemoryTimer = spec.faultMemoryTimer - dt
    if spec.faultMemoryTimer <= 0 then
        spec.faultMemoryTimer = 1000
        RealisticMechanicalSystems.updateSeenBreakdowns(self)
        -- the controllers record codes only while the machine is switched on
        if self:getMotorState() ~= MotorState.OFF then
            RMS_FaultMemory.update(self)
        end
    end

    RealisticMechanicalSystems.markSyncGroupsDirty(self, spec)
    -- priced when asked, followed while the workshop screen lists it, sent to the other players on an interval
    spec.resaleSyncTimer = spec.resaleSyncTimer - dt
    if spec.resaleSyncTimer <= RMS_Config.RESALE_SYNC_MS - RMS_Config.RESALE_SHOWN_MS and RMS_Main.getIsWorkshopShowing(self)
        or spec.resaleSyncTimer <= 0 and g_currentMission.missionDynamicInfo.isMultiplayer then
        spec.resaleSyncTimer = RMS_Config.RESALE_SYNC_MS
        RealisticMechanicalSystems.updateResalePrice(self)
    end
end

---Replaces the game's damage with the RMS condition
-- @param table wearable vehicle
-- @param function superFunc original function
-- @param float dt time of the step (ms)
-- @return float damage 0 on a vehicle RMS tracks, else what the game's function returns
function RealisticMechanicalSystems.updateDamageAmount(wearable, superFunc, dt)
    -- RMS wears the machine itself, the game damage stays at 0
    return wearable.spec_RealisticMechanicalSystems.isUntracked and superFunc(wearable, dt) or 0
end

---Flags the resale quote dirty on a payment change
-- @param table self vehicle
function RealisticMechanicalSystems.updateResalePrice(self)
    local spec = self.spec_RealisticMechanicalSystems
    local value = RMS_Utils.getMarketValue(self)
    spec.networkResaleValue = value
    local price = self:getPrice()
    local menuValue = math.min(math.floor(value), price)
    local dealerValue = math.min(math.floor(value * EconomyManager.DIRECT_SELL_MULTIPLIER), price)
    if spec._lastSyncResale_menu ~= menuValue or spec._lastSyncResale_dealer ~= dealerValue then
        spec._lastSyncResale_menu = menuValue
        spec._lastSyncResale_dealer = dealerValue
        RealisticMechanicalSystems.raiseRMSDirty(self, RealisticMechanicalSystems.SYNC_GROUP.RESALE)
        g_messageCenter:publish(MessageType.RMS_VEHICLE_RESALE_CHANGED, self)
    end
end

---Replaces the game's sell price by the RMS market value
-- @param table self vehicle
-- @param function superFunc original function
-- @return float sellPrice sell price
function RealisticMechanicalSystems.getSellPrice(self, superFunc)
    if not self.spec_RealisticMechanicalSystems.isUntracked then
        if not self.isServer and self.spec_RealisticMechanicalSystems.syncedSellPrice ~= nil then
            return self.spec_RealisticMechanicalSystems.syncedSellPrice
        end
        return RMS_Utils.getMarketValue(self)
    end
    return superFunc(self)
end

---Keeps the native engine state while RMS alone advances its temperature
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param float dt time of the step (ms)
-- @return any ... what the game's function returns, on a vehicle RMS leaves alone
function RealisticMechanicalSystems.updateMotorTemperature(vehicle, superFunc, dt)
    if vehicle.spec_RealisticMechanicalSystems.isUntracked or hasAddonGearbox(vehicle) then
        return superFunc(vehicle, dt)
    end
    RMS_Thermal.getEngineTemperature(vehicle)
    RMS_Thermal.syncEngineProtection(vehicle)
end

---Keeps the engine temperature through the entry of a player
-- @param table self vehicle
-- @param function superFunc original function
-- @param any ... arguments of the game's function
-- @return any ... what the game's function returns, on a vehicle RMS leaves alone
function RealisticMechanicalSystems.onPlayerEnterVehicle(self, superFunc, ...)
    local spec = self.spec_RealisticMechanicalSystems
    if spec.isUntracked or hasAddonGearbox(self) then
        return superFunc(self, ...)
    end

    local temperature = RMS_Thermal.getEngineTemperature(self)
    superFunc(self, ...)
    RMS_Thermal.setEngineTemperature(self, temperature)
end

---Returns the overall condition level
-- @return float condition condition
function RealisticMechanicalSystems:getOverallCondition()
    return self.spec_RealisticMechanicalSystems.machineCondition
end

---Called on a hit of the roof raycast above the vehicle
function RealisticMechanicalSystems:onShelterRaycast()
    self.spec_RealisticMechanicalSystems.roofRaycastHit = true
end

---Tells whether the vehicle is indoors as the map paints it, or under a roof once parked
-- @return boolean isSheltered true indoors or under a roof
function RealisticMechanicalSystems:isSheltered()
    local spec = self.spec_RealisticMechanicalSystems
    local x, y, z = getWorldTranslation(self.rootNode)
    local mission = g_currentMission

    if mission.indoorMask:getIsIndoorAtWorldPosition(x, z) then
        return true
    end
    if self.rootVehicle:getLastSpeed(true) > RMS_Config.ROOF_STATIONARY_SPEED_LIMIT then
        spec.roofWasStationary, spec.roofLastRaycastTime, spec.roofRaycastResult = false, nil, nil
        return false
    end

    local now = mission.time
    local isDue = not spec.roofWasStationary or now - spec.roofLastRaycastTime >= RMS_Config.ROOF_RAYCAST_INTERVAL
    spec.roofWasStationary = true
    if isDue then
        spec.roofLastRaycastTime = now
        spec.roofRaycastHit = false
        raycastClosest(x, y + RMS_Config.ROOF_RAYCAST_START_OFFSET, z, 0, 1, 0, RMS_Config.ROOF_RAYCAST_DISTANCE,
            "onShelterRaycast", self, CollisionFlag.STATIC_OBJECT + CollisionFlag.BUILDING)
        spec.roofRaycastResult = spec.roofRaycastHit
    end
    return spec.roofRaycastResult
end

---Tells whether a service is running on the vehicle
-- @return boolean isInWorkshop true while one runs
function RealisticMechanicalSystems:getIsInWorkshop()
    return self.spec_RealisticMechanicalSystems.currentState ~= RealisticMechanicalSystems.STATUS.READY
end

---Returns the current status of the vehicle
-- @return string status RealisticMechanicalSystems.STATUS
function RealisticMechanicalSystems:getWorkshopStatus()
    return self.spec_RealisticMechanicalSystems.currentState
end

---Returns the active breakdowns of the vehicle
-- @return table breakdowns state by breakdown id
function RealisticMechanicalSystems:getMachineFaults()
    return self.spec_RealisticMechanicalSystems.machineFaults
end

---Returns the reliability multiplier of the brand of a vehicle
-- @param table? vehicle vehicle
-- @param table? storeItem store item, read without a vehicle
-- @return float reliability multiplier, 1 for a brand without one
function RealisticMechanicalSystems.getMakeReliability(vehicle, storeItem)
    local brandIndex = vehicle ~= nil and vehicle:getBrand() or storeItem.brandIndex
    local index = RMS_Config.BRAND_RELIABILITY[g_brandManager:getBrandByIndex(brandIndex).name]
    return index ~= nil and index / RMS_Config.BRAND_RELIABILITY_MEAN or 1
end

source(g_currentModDirectory .. "scripts/core/RMS_SpecSaveLoad.lua")
source(g_currentModDirectory .. "scripts/core/RMS_SpecStreams.lua")
source(g_currentModDirectory .. "scripts/core/RMS_SpecVehicleState.lua")
source(g_currentModDirectory .. "scripts/core/RMS_SpecWear.lua")
source(g_currentModDirectory .. "scripts/core/RMS_SpecBreakdowns.lua")
source(g_currentModDirectory .. "scripts/core/RMS_SpecService.lua")
source(g_currentModDirectory .. "scripts/core/RMS_SpecAiWorker.lua")
source(g_currentModDirectory .. "scripts/core/RMS_SpecConsole.lua")
