-- Copyright © 2026 Squallqt. All rights reserved.

---Former names and service gauges of a savegame, moved to the current ones in the file being read
RMS_OldSaves = {}

-- attributes of a machine, by the name they were saved under
local MACHINE_ATTRIBUTES = {
    airFilterClogging = "airFilterDirt", radiatorClogging = "radiatorDirt", engineTemperature = "coolantTemp",
    transmissionTemperature = "gearboxOilTemp", factorStats = "causeWear", realOperatingTime = "workedMs", batterySoc = "batteryCharge",
    serviceOptionOne = "serviceChoice", serviceOptionTwo = "serviceDetail", workshopType = "workshopKind",
    pendingInspectionQueue = "faultsToInspect", pendingRepairQueue = "faultsToRepair", pendingSelectedBreakdowns = "handledFaults",
    pendingServicePrice = "agreedPrice", pendingProgressStepIndex = "serviceStepsDone", pendingProgressTotalTime = "serviceWorkTime",
    pendingProgressElapsedTime = "serviceWorkDone",
    state = "state", breakdowns = "breakdowns", faultMemory = "faultMemory", partWear = "partWear", partCauses = "partCauses",
    partAbuse = "partAbuse", partWarranty = "partWarranty", usedPartWarranty = "usedPartWarranty", pickupAirTime = "pickupAirTime",
    fluidLeakLossDebt = "fluidLeakLossDebt", pendingFluidRequirements = "pendingFluidRequirements",
    pendingPreventiveParts = "pendingPreventiveParts", pendingServiceInvoice = "pendingServiceInvoice",
    pendingOverhaulPartStart = "pendingOverhaulPartStart", pendingOverhaulPartTarget = "pendingOverhaulPartTarget"
}

-- service gauges, 1 just serviced and 0.5 at the due date, by the clock that replaced each
local SERVICE_GAUGES = {
    service = "engineServiceIntervals", transmissionService = "transmissionServiceIntervals",
    coolantService = "coolantServiceIntervals", hydraulicService = "hydraulicServiceIntervals"
}
local SERVICE_GAUGE_MAPS = {
    pendingServiceClockStart = "pendingServiceIntervalsStart", pendingServiceClockTarget = "pendingServiceIntervalsTarget"
}

local RECORD_ATTRIBUTES = {
    id = "id", type = "type", price = "price", date = "date", location = "location", isVisible = "isVisible", isCompleted = "isCompleted",
    invoice = "invoice", optionOne = "firstChoice", optionTwo = "secondChoice"
}
local RECORD_STATE_ATTRIBUTES = {
    operatingHours = "operatingHours", odometerKilometers = "odometerKilometers", age = "age", condition = "condition",
    serviceProgress = "serviceProgress", systems = "systems", partWear = "partWear", wearExcess = "wearExcess", wearCauses = "wearCauses",
    batterySoc = "batteryCharge", activeBreakdowns = "faultsThen", activeEffects = "effectsThen", selectedBreakdowns = "faultsTreated"
}

-- words of the saved values
local WORDS = {
    BATTERY_SULFATION = "BATTERY_PLATE_SULFATE", COLD_ENGINE = "COLD_ENGINE_BLOCK", CVT_ADDON_MALFUNCTION = "CVT_ADDON_DAMAGE",
    CVT_HYDRAULIC_CONTROL_VALVE_MALFUNCTION = "CVT_HYDRAULIC_RATIO_VALVE_WEAR", DEAD_BATTERY = "DEAD_BATTERY_CIRCUIT",
    ECU_MALFUNCTION = "ECU_BREAKDOWN", FAN_CLUTCH_FAILURE = "FAN_CLUTCH_WEAR", FUEL_FILTER_CLOGGING = "FUEL_FILTER_PLUGGED",
    FUEL_INJECTOR_MALFUNCTION = "FUEL_INJECTOR_WEAR", FUEL_LINE_AIR_LEAK = "FUEL_LINE_AIR_INTAKE", FUEL_PUMP_MALFUNCTION = "FUEL_PUMP_WEAR",
    HYDRAULIC_CYLINDER_INTERNAL_LEAK = "HYDRAULIC_CYLINDER_SEAL_WEAR", HYDRAULIC_PUMP_MALFUNCTION = "HYDRAULIC_PUMP_WEAR",
    MAINTENANCE_WITH_POOR_QUALITY_CONSUMABLES = "MAINTENANCE_DEFECTIVE_SUPPLIES",
    MANUAL_TRANSMISSION_CLUTCH_WEAR = "MANUAL_GEARBOX_CLUTCH_WEAR",
    MANUAL_TRANSMISSION_SYNCHRONIZER_MALFUNCTION = "MANUAL_GEARBOX_SYNCHRO_WEAR", OIL_PUMP_MALFUNCTION = "OIL_PUMP_WEAR",
    STEERING_LINKAGE_WEAR = "STEERING_LINKAGE_PLAY", THERMOSTAT_MALFUNCTION = "THERMOSTAT_STICKING",
    TRACK_TENSIONER_MALFUNCTION = "TRACK_TENSIONER_WEAR", TURBOCHARGER_MALFUNCTION = "TURBOCHARGER_SHAFT_PLAY",
    ENGINE_FAILURE = "ENGINE_FAILURE_SYMPTOM", LIGHTS_FAILURE = "LIGHTS_FAILURE_SYMPTOM", PTO_FAILURE = "PTO_FAILURE_SYMPTOM",
    engineOil = "crankcaseOil", transmissionOil = "gearboxOil", hydraulicFluid = "hydraulicOil",
    rms_spec_part_types_premium = "NONE"
}

---Returns a saved word under its current name
-- @param string word word
-- @return string word current word
local function getCurrentWord(word)
    local known = WORDS[word]
    if known ~= nil then
        return known
    end
    return (word:gsub("^rms_spec_", "rms_machine_"):gsub("_MODIFIER$", "_CHANGE"):gsub("_EFFECT$", "_SYMPTOM"):gsub("_CHANCE$", "_ODDS"))
end

---Returns a saved value with each of its words under its current name
-- @param string value saved value
-- @return string value current value
local function getCurrentValue(value)
    return (string.gsub(value, "[%w_]+", getCurrentWord))
end

---Returns the intervals run a service gauge stands for
-- @param float gauge gauge
-- @return float intervals intervals run
local function getIntervals(gauge)
    return (1 - gauge) / 0.5
end

---Returns the intervals a service clock takes from its gauge, within the span the gauge could show
-- @param string value gauge
-- @return string intervals intervals run
local function getClockIntervals(value)
    return tostring(math.clamp(getIntervals(tonumber(value) or 1), 0, 2))
end

---Returns the intervals of several service clocks from their gauges
-- @param string value gauges by clock
-- @return string intervals intervals by clock
local function getClockIntervalMap(value)
    local intervals = {}
    for clock, gauge in pairs(RMS_Utils.numbersFromText(value)) do
        intervals[clock] = math.clamp(getIntervals(gauge), 0, 2)
    end
    return RMS_Utils.numbersToText(intervals)
end

---Moves attributes from an element to another under their current names
-- @param integer handle XML file
-- @param string from path of the element read
-- @param string to path of the element written
-- @param table names current name by saved name
-- @param function getValue returns the value to write for a saved value
local function moveAttributes(handle, from, to, names, getValue)
    for old, new in pairs(names) do
        local value = getXMLString(handle, from .. "#" .. old)
        if value ~= nil then
            if from ~= to or old ~= new then
                removeXMLProperty(handle, from .. "#" .. old)
            end
            setXMLString(handle, to .. "#" .. new, getValue(value))
        end
    end
end

---Puts the saved state of a machine under the current names, in the file being read
-- @param integer handle XML file
-- @param string key key of the specialization
function RMS_OldSaves.convertMachine(handle, key)
    moveAttributes(handle, key, key, MACHINE_ATTRIBUTES, getCurrentValue)
    moveAttributes(handle, key, key, SERVICE_GAUGES, getClockIntervals)
    moveAttributes(handle, key, key, SERVICE_GAUGE_MAPS, getClockIntervalMap)

    local index = 0
    while hasXMLProperty(handle, string.format("%s.maintenanceLog.entry(%d)", key, index)) do
        local from = string.format("%s.maintenanceLog.entry(%d)", key, index)
        local to = string.format("%s.serviceRecords.entry(%d)", key, index)
        moveAttributes(handle, from, to, RECORD_ATTRIBUTES, getCurrentValue)
        moveAttributes(handle, from .. ".conditionData", to .. ".stateThen", RECORD_STATE_ATTRIBUTES, getCurrentValue)
        moveAttributes(handle, from .. ".conditionData", to .. ".stateThen", { service = "serviceProgress" }, function(value)
            return tostring(getIntervals(tonumber(value) or 1))
        end)
        index = index + 1
    end
    if index > 0 then
        removeXMLProperty(handle, key .. ".maintenanceLog")
    end
end

---Returns the RMS state a used offer carries under the current names
-- @param string state saved state
-- @param string key key of the specialization in the state
-- @return string state current state
function RMS_OldSaves.convertSale(state, key)
    local handle = loadXMLFileFromMemory("rmsOldSaleState", state)
    RMS_OldSaves.convertMachine(handle, key)
    local current = saveXMLFileToMemory(handle)
    delete(handle)
    return current
end

---Puts the saved state of a battery charger under the current names, in the file being read
-- @param integer handle XML file
-- @param string key key of the specialization
function RMS_OldSaves.convertCharger(handle, key)
    moveAttributes(handle, key, key, { cooldownMs = "restMs" }, getCurrentValue)
end
