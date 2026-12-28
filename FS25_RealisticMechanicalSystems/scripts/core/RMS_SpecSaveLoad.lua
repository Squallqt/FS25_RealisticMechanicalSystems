-- Copyright © 2026 Squallqt. All rights reserved.

---Vehicle savegame persistence

local getIsElectricMachine = RMS_Utils.getIsElectricMachine
local refreshExclusionState = RealisticMechanicalSystems.refreshExclusionState

---Keeps the ids of a list that name a breakdown the mod still has
-- @param table ids breakdown or part ids
-- @return table known ids the registry has
local function keepKnownIds(ids)
    local known = {}
    for _, id in ipairs(ids) do
        if RMS_Breakdowns.DEFINITIONS[id] ~= nil then
            table.insert(known, id)
        end
    end
    return known
end

---Keeps the entries of a map keyed by a breakdown the mod still has
-- @param table map values by breakdown or part id
-- @return table known entries the registry has
local function keepKnownKeys(map)
    local known = {}
    for id, value in pairs(map) do
        if RMS_Breakdowns.DEFINITIONS[id] ~= nil then
            known[id] = value
        end
    end
    return known
end

---Keeps the lines of a logged bill whose fault or part the mod still has, with the parts it still has
-- @param table? invoice lines of the bill, nil for a log entry without one
-- @return table? known lines
local function keepKnownInvoiceLines(invoice)
    if invoice == nil then
        return nil
    end
    local known = {}
    for _, line in ipairs(invoice) do
        if (line.kind ~= "repair" and line.kind ~= "preventive") or RMS_Breakdowns.DEFINITIONS[line.key] ~= nil then
            if line.ownParts ~= nil then
                line.ownParts, line.kitParts, line.wornParts = keepKnownIds(line.ownParts), keepKnownIds(line.kitParts), keepKnownIds(line.wornParts)
            end
            table.insert(known, line)
        end
    end
    return known
end

---Keeps the systems the mod knows, leaving out one an older version had
-- @param table systems state by system key
-- @return table known state by known system key
local function keepKnownSystems(systems)
    local known = {}
    for systemId, state in pairs(systems) do
        if RealisticMechanicalSystems.SYSTEMS[string.upper(systemId)] ~= nil then
            known[systemId] = state
        end
    end
    return known
end

---Keeps the causes of wear the mod counts
-- @param table causes values by cause alias
-- @return table known values by known cause alias
local function keepKnownCauses(causes)
    local known = {}
    for alias, value in pairs(causes) do
        if alias == "base" or RealisticMechanicalSystems.WEAR_CAUSE_KEYS[alias] then
            known[alias] = value
        end
    end
    return known
end

---Returns the wear statistics as one map keyed system.cause, numbers only
-- @param table? causeWear wear statistics by system
-- @return table flat numbers by system.cause
local function listCauseWear(causeWear)
    local flat = {}
    for systemId, stats in pairs(type(causeWear) == "table" and causeWear or {}) do
        for statKey, value in pairs(stats) do
            flat[systemId .. "." .. statKey] = value
        end
    end
    return flat
end

---Puts flattened wear statistics back under their systems, keeping the systems onLoad made and the causes the mod counts
-- @param table spec RMS specialization of the vehicle
-- @param table savedWear numbers by system.cause
local function restoreCauseWear(spec, savedWear)
    for name, number in pairs(savedWear) do
        local systemId, statKey = string.match(name, "([^%.]+)%.(.+)")
        local stats = spec.causeWear[systemId]
        if stats ~= nil and (stats[statKey] ~= nil or RealisticMechanicalSystems.WEAR_CAUSE_KEYS[statKey]) then
            stats[statKey] = number
        end
    end
end

---Returns the wear each cause put on each part, as text
-- @param table partCauseWear wear by cause alias, base for no cause, by part
-- @return string text wear of each part
local function serializePartCauses(partCauseWear)
    local entries = {}
    for partId, causes in pairs(partCauseWear) do
        local values = {}
        for alias, wear in pairs(causes) do
            table.insert(values, string.format("%s:%.6f", alias, wear))
        end
        table.sort(values)
        table.insert(entries, partId .. "|" .. table.concat(values, ","))
    end
    table.sort(entries)
    return table.concat(entries, ";")
end

---Reads the wear serializePartCauses wrote, the wear of a cause the mod does not count read as normal wear
-- @param string text wear of each part
-- @return table partCauseWear wear by cause alias, base for no cause, by part
local function deserializePartCauses(text)
    local partCauseWear = {}
    for partId, values in string.gmatch(text, "([^|;]+)|([^;]*)") do
        local causes = {}
        for alias, wear in string.gmatch(values, "(%w+):([^,]+)") do
            local key = RealisticMechanicalSystems.WEAR_CAUSE_KEYS[alias] and alias or "base"
            causes[key] = (causes[key] or 0) + (tonumber(wear) or 0)
        end
        partCauseWear[partId] = causes
    end
    return partCauseWear
end

---Tells whether a machine is left out of the switch between vehicles
-- @param table xmlFile file of the vehicle
-- @return boolean isAuxiliary true when left out
local function getIsAuxiliaryMachine(xmlFile)
    return not xmlFile:getValue("vehicle.enterable#isTabbable", true)
end

---Tells whether a machine is towed
-- @param table vehicle vehicle
-- @return boolean isTowed true with an input attacher joint
local function getIsTowedMachine(vehicle)
    return vehicle.getInputAttacherJoints ~= nil and #vehicle:getInputAttacherJoints() > 0
end

---Tells whether RMS tracks a store item once bought
-- @param table xmlFile file of the store item
-- @param string? customEnvironment mod of the store item
-- @return boolean isTracked true when RMS tracks it
function RealisticMechanicalSystems.getIsStoreItemTracked(xmlFile, customEnvironment)
    local vehicleType = g_vehicleTypeManager:getTypeByName(xmlFile:getValue("vehicle#type"), customEnvironment)
    if vehicleType == nil or vehicleType.specializationsByName.RealisticMechanicalSystems == nil then
        return false
    end

    return not getIsAuxiliaryMachine(xmlFile)
        and not xmlFile:hasProperty("vehicle.attachable.inputAttacherJoints.inputAttacherJoint(0)")
        and not xmlFile:hasProperty("vehicle.attachable.inputAttacherJointConfigurations.inputAttacherJointConfiguration(0).inputAttacherJoint(0)")
end

---Returns why RMS leaves a vehicle out, as the text key the fleet menu shows
-- @param table vehicle vehicle
-- @return string? reasonKey l10n key, nil when RMS tracks the vehicle
function RealisticMechanicalSystems.getExclusionReason(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec == nil then
        local implementSpec = vehicle.spec_rmsImplementGreasing
        if implementSpec == nil then
            return "rms_page_reason_unsupported"
        end
        return implementSpec.isUntracked and "rms_page_reason_user" or "rms_page_reason_ungreased"
    end

    if not spec.isUntracked then
        return nil
    elseif spec.playerExclusion then
        return "rms_page_reason_user"
    elseif getIsTowedMachine(vehicle) then
        return "rms_page_reason_towed"
    end
    return "rms_page_reason_auxiliary"
end

---Tells whether a player may include or exclude a vehicle
-- @param table vehicle machine or implement
-- @param boolean isExcluded true to exclude it
-- @param Connection? connection player connection, nil for the local player
-- @return boolean canSet true when the player may
function RealisticMechanicalSystems.getCanSetUserExclusion(vehicle, isExcluded, connection)
    if isExcluded and vehicle.getIsInWorkshop ~= nil and vehicle:getIsInWorkshop() then
        return false
    end

    if connection == nil then
        return g_currentMission:getIsServer() or g_currentMission.isMasterUser == true
    end
    return RMS_Utils.getIsAdminConnection(connection)
end

RealisticMechanicalSystems.SAMPLE_NAMES = {
    "starterRelayClick", "batteryClicking", "preheatRelay", "preheatRelayOutside",
    "hvContactor", "alarm", "warning", "gearGrind", "gearDisengage", "powershiftClunk", "brakes",
    "parkBrakeLeverApply", "parkBrakeLeverRelease", "parkBrakeAutoApply", "parkBrakeAutoRelease", "parkBrakeSwitchOn",
    "parkBrakeSwitchOff", "fanReversalSwitch", "fanReversal", "parkBrakeTruckApply", "parkBrakeTruckRelease",
    "engineKnock", "pistonSlap", "valveClatter", "injectorKnock", "highPressurePump", "turboWhine", "fanClutchRoar", "fanBladeImbalance",
    "accessoryBelt", "headerBelt", "headerSlipClutch", "headerShaftBreak", "waterPumpBearing", "gearWhineNoise", "gearboxBearingNoise", "transmissionPump", "hydrostaticWhine",
    "hydraulicPump", "coolantSteam", "gasLeak", "parkBrakeDrag", "steeringLinkage", "steeringKnuckle", "steeringOrbitrol",
    "hubBearingRumble", "lockedWheelGrind", "trackRoller", "trackClatter", "loaderPins", "frontAxleShaft", "cabDamper", "ptoBearingNoise", "ptoSplines",
    "electricMotorBearing", "hoseBurst", "ptoShaftBreak", "inspection", "batteryIsolator"
}

---Tells whether the vehicle sits in the trucks store category
-- @param table vehicle vehicle
-- @return boolean isTruck true for a truck
local function getIsTruck(vehicle)
    return RMS_Drivetrain.getMainCategory(vehicle) == "TRUCKS"
end


-- log entry attributes in saved order
local LOG_ENTRY_XML = {
    { name = "id" },
    { name = "type" },
    { name = "price", default = 0 },
    { name = "date", write = function(entry) return RMS_Utils.dateToText(entry.date) end,
        read = function(value) return RMS_Utils.dateFromText(value) end },
    { name = "location", default = "UNKNOWN" },
    { name = "firstChoice", default = "NONE" },
    { name = "secondChoice", default = "NONE" },
    { name = "isVisible", default = true,
        write = function(entry) return tostring(RMS_Utils.readSavedFlag(entry.isVisible, true)) end,
        read = function(value) return RMS_Utils.readSavedFlag(value, true) end },
    { name = "isCompleted", default = true,
        write = function(entry) return RMS_Utils.readSavedFlag(entry.isCompleted, true) end,
        read = function(value) return RMS_Utils.readSavedFlag(value, true) end },
    { name = "invoice",
        write = function(entry) return entry.invoice ~= nil and RMS_Utils.serializeInvoice(entry.invoice) or nil end,
        read = function(value) return keepKnownInvoiceLines(RMS_Utils.deserializeInvoice(value)) end }
}

-- attributes of the machine as a log entry found it, in saved order
local LOG_CONDITION_XML = {
    { name = "operatingHours", default = 0 },
    { name = "odometerKilometers" },
    { name = "age", default = 0 },
    { name = "condition", default = 1 },
    { name = "serviceProgress", default = 0 },
    { name = "systems", default = "",
        write = function(data) return RMS_Utils.systemsToText(RMS_Utils.copySystemStates(data.systems)) end,
        read = function(value) return keepKnownSystems(RMS_Utils.copySystemStates(RMS_Utils.systemsFromText(value))) end },
    { name = "partWear", default = "",
        write = function(data) return RMS_Utils.numbersToText(data.partWear) end,
        read = function(value) return keepKnownKeys(RMS_Utils.numbersFromText(value)) end },
    { name = "batteryCharge", default = 1, read = function(value) return math.clamp(value, 0, 1) end },
    { name = "wearExcess" },
    { name = "wearCauses", default = "",
        write = function(data) return data.wearExcess ~= nil and RMS_Utils.serializeWearCauses(data.wearCauses) or nil end,
        read = function(value) return RMS_Utils.deserializeWearCauses(value) end },
    { name = "faultsThen", default = "",
        write = function(data) return data.faultsThen and RMS_Utils.faultsToText(data.faultsThen) or nil end,
        read = function(value) return RMS_Utils.faultsFromText(value) or {} end },
    { name = "faultsTreated", default = "",
        write = function(data)
            local selected = data.faultsTreated
            return selected and #selected > 0 and table.concat(selected, ",") or nil
        end,
        read = function(value) return keepKnownIds(RMS_Utils.splitCommaList(value)) end },
    { name = "effectsThen", default = "",
        write = function(data) return data.effectsThen and RMS_Utils.effectsToText(data.effectsThen) or nil end,
        read = function(value) return RMS_Utils.effectsFromText(value) end }
}

---Writes the attributes of a log entry or of its condition data
-- @param table xmlFile savegame file
-- @param string path key of the entry
-- @param table holder log entry or its condition data
-- @param table fields attributes to write
local function writeLogFields(xmlFile, path, holder, fields)
    for _, field in ipairs(fields) do
        local value
        if field.write ~= nil then
            value = field.write(holder)
        else
            value = holder[field.name]
            if value == nil then
                value = field.default
            end
        end
        if value ~= nil then
            xmlFile:setValue(path .. "#" .. field.name, value)
        end
    end
end

---Reads the attributes of a log entry or of its condition data
-- @param table xmlFile savegame file
-- @param string path key of the entry
-- @param table holder log entry or its condition data
-- @param table fields attributes to read
local function readLogFields(xmlFile, path, holder, fields)
    for _, field in ipairs(fields) do
        local value = xmlFile:getValue(path .. "#" .. field.name, field.default)
        if field.read ~= nil then
            value = field.read(value)
        end
        holder[field.name] = value
    end
end

---Writes the service under way
-- @param table spec RMS specialization of the vehicle
-- @param table xmlFile savegame file
-- @param string key key of the specialization
local function saveRunningService(spec, xmlFile, key)
    xmlFile:setValue(key .. "#state", spec.currentState)
    xmlFile:setValue(key .. "#serviceChoice", spec.serviceChoice or "")
    xmlFile:setValue(key .. "#serviceDetail", spec.serviceDetail or "")
    xmlFile:setValue(key .. "#workshopKind", spec.workshopKind)
    xmlFile:setValue(key .. "#serviceReadsFaultCodes", spec.serviceReadsFaultCodes)
    xmlFile:setValue(key .. "#handledFaults", table.concat(spec.handledFaults, ","))
    xmlFile:setValue(key .. "#agreedPrice", RMS_Utils.optionalToNumber(spec.agreedPrice))
    xmlFile:setValue(key .. "#pendingServiceInvoice", RMS_Utils.serializeInvoice(spec.pendingServiceInvoice))
    xmlFile:setValue(key .. "#faultsToInspect", table.concat(spec.faultsToInspect, ","))
    xmlFile:setValue(key .. "#faultsToRepair", table.concat(spec.faultsToRepair, ","))
    xmlFile:setValue(key .. "#pendingPreventiveParts", RMS_Utils.numbersToText(spec.pendingPreventiveParts))
    xmlFile:setValue(key .. "#pendingFluidRequirements", RMS_Fluids.serializeServiceRequirements(spec.pendingFluidRequirements))
    xmlFile:setValue(key .. "#serviceStepsDone", spec.serviceStepsDone)
    xmlFile:setValue(key .. "#serviceWorkTime", spec.serviceWorkTime)
    xmlFile:setValue(key .. "#serviceWorkDone", spec.serviceWorkDone)
    xmlFile:setValue(key .. "#pendingServiceIntervalsStart", RMS_Utils.numbersToText(spec.pendingServiceClockStart))
    xmlFile:setValue(key .. "#pendingServiceIntervalsTarget", RMS_Utils.numbersToText(spec.pendingServiceClockTarget))
    xmlFile:setValue(key .. "#pendingOverhaulPartStart", RMS_Utils.numbersToText(spec.pendingOverhaulPartStart))
    xmlFile:setValue(key .. "#pendingOverhaulPartTarget", RMS_Utils.numbersToText(spec.pendingOverhaulPartTarget))
end

---
function RealisticMechanicalSystems:saveToXMLFile(xmlFile, key, usedModNames)
    local spec = self.spec_RealisticMechanicalSystems
    if not spec.isNewToRMS then
        -- catch up only within the current mission clock
        if self.isServer and not spec.isUntracked and not self:getIsMotorStarted() then
            self:advanceTemperatures(1)
        end
        if spec.playerExclusion ~= nil then
            xmlFile:setValue(key .. "#userExclusion", spec.playerExclusion)
        end
        local gameTime = self:getOperatingTime()
        if spec.workedMs <= 0 and gameTime > 0 then
            spec.workedMs = gameTime
        end
        for _, clock in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
            xmlFile:setValue(key .. "#" .. clock.progressKey, spec[clock.progressKey])
        end
        xmlFile:setValue(key .. "#serviceCalendar", RMS_Utils.numbersToText(spec.serviceCalendar))
        xmlFile:setValue(key .. "#warrantyPlan", spec.warrantyPlan)
        xmlFile:setValue(key .. "#partWarranty", RMS_Utils.numbersToText(spec.partWarranty))
        xmlFile:setValue(key .. "#usedPartWarranty", RMS_Utils.numbersToText(spec.usedPartWarranty))
        xmlFile:setValue(key .. "#warrantyVoided", spec.warrantyVoided)
        xmlFile:setValue(key .. "#remapMotor", spec.remapMotor)
        xmlFile:setValue(key .. "#remapAge", spec.remapAge)
        xmlFile:setValue(key .. "#remapByDealer", spec.remapByDealer)
        xmlFile:setValue(key .. "#workedMs", spec.workedMs)
        xmlFile:setValue(key .. "#breakdowns", RMS_Utils.faultsToText(spec.machineFaults))
        if spec.faultMemory ~= nil then
            xmlFile:setValue(key .. "#faultMemory", RMS_FaultMemory.serialize(self))
        end
        xmlFile:setValue(key .. "#coolantTemp", RMS_Thermal.getEngineTemperature(self))
        xmlFile:setValue(key .. "#gearboxOilTemp", spec.rawGearboxOilTemp)
        if RMS_Thermal.getHasSeparateHydraulicCircuit(spec) then
            xmlFile:setValue(key .. "#hydraulicTemperature", spec.rawHydraulicTemperature)
        end
        xmlFile:setValue(key .. "#batteryCharge", spec.batteryCharge)
        xmlFile:setValue(key .. "#batteryFlatDays", spec.batteryFlatDays)
        xmlFile:setValue(key .. "#batteryIsolated", spec.batteryIsolated)
        if spec.isElectricMachine then
            xmlFile:setValue(key .. "#tractionBatteryTempC", spec.tractionBatteryTempC)
            xmlFile:setValue(key .. "#isTractionBatteryCut", spec.isTractionBatteryCut)
        end
        xmlFile:setValue(key .. "#radiatorDirt", spec.radiatorDirt)
        xmlFile:setValue(key .. "#fanRunningSinceReversal", spec.fanRunningSinceReversal)
        xmlFile:setValue(key .. "#airFilterDirt", spec.airFilterDirt)
        xmlFile:setValue(key .. "#airFilterResidue", spec.airFilterResidue)
        for _, filter in ipairs(RMS_Consumables.FILTERS) do
            if RMS_Consumables.getHasFilter(self, filter) then
                xmlFile:setValue(key .. "#" .. filter.stateKey, spec[filter.stateKey])
            end
        end
        xmlFile:setValue(key .. "#engineOilLevel", spec.engineOilLevel)
        xmlFile:setValue(key .. "#coolantLevel", spec.coolantLevel)
        xmlFile:setValue(key .. "#transmissionOilLevel", spec.transmissionOilLevel)
        xmlFile:setValue(key .. "#hydraulicFluidLevel", spec.hydraulicFluidLevel)
        xmlFile:setValue(key .. "#engineOilCompatibility", spec.fluidCompatibility.crankcaseOil)
        xmlFile:setValue(key .. "#coolantCompatibility", spec.fluidCompatibility.coolant)
        xmlFile:setValue(key .. "#transmissionOilCompatibility", spec.fluidCompatibility.gearboxOil)
        xmlFile:setValue(key .. "#hydraulicFluidCompatibility", spec.fluidCompatibility.hydraulicOil)
        xmlFile:setValue(key .. "#engineOilSuitedShare", spec.engineOilSuitedShare)
        xmlFile:setValue(key .. "#engineOilWinterGrade", spec.engineOilWinterGrade)
        xmlFile:setValue(key .. "#engineOilAge", spec.engineOilAge)
        xmlFile:setValue(key .. "#fluidLeakLossDebt", RMS_Fluids.serializeLeakDebt(spec.fluidLeakLossDebt))
        xmlFile:setValue(key .. "#wetStackingLevel", spec.fuelReading.wetStackingLevel)
        xmlFile:setValue(key .. "#particulateFilterLevel", spec.fuelReading.particulateFilterLevel)
        xmlFile:setValue(key .. "#particulateFilterAsh", spec.fuelReading.particulateFilterAsh)
        xmlFile:setValue(key .. "#particulateFilterOilAsh", spec.fuelReading.particulateFilterOilAsh)
        xmlFile:setValue(key .. "#scrInducementHours", spec.scrInducementHours)
        xmlFile:setValue(key .. "#particulateFilterOverloaded", spec.fuelReading.isParticulateFilterOverloaded)
        xmlFile:setValue(key .. "#greasing", RMS_Greasing.serialize(self))
        xmlFile:setValue(key .. "#partWear", RMS_Utils.numbersToText(spec.partWear))
        xmlFile:setValue(key .. "#partCauses", serializePartCauses(spec.partCauseWear))
        xmlFile:setValue(key .. "#partAbuse", RMS_Utils.numbersToText(spec.partAbuse))
        xmlFile:setValue(key .. "#pickupAirTime", RMS_Utils.numbersToText(spec.pickupAirTime))
        xmlFile:setValue(key .. "#causeWear", RMS_Utils.numbersToText(listCauseWear(spec.causeWear)))
        for side, clutchId in pairs(RealisticMechanicalSystems.PTO_CLUTCHES) do
            if spec.partWear[clutchId] ~= nil then
                xmlFile:setValue(key .. "#" .. side .. "PtoEngagementCount", spec.ptoSides[side].engagementCount)
            end
        end
        if spec.headerDrive ~= nil then
            xmlFile:setValue(key .. "#headerStartCount", spec.headerDrive.starts)
        end
        if spec.currentState ~= RealisticMechanicalSystems.STATUS.READY then
            saveRunningService(spec, xmlFile, key)
        end

        RMS_Drivetrain.saveToXMLFile(self, xmlFile, key)
        xmlFile:setValue(key .. "#tripStartKilometers", spec.tripStartKilometers)
        for _, name in ipairs({ "tripFuelLitres", "tripEngineTime", "tripWorkFuelLitres", "tripWorkedHectares" }) do
            xmlFile:setValue(key .. "#" .. name, spec[name])
        end

        for index, entry in ipairs(spec.serviceRecords) do
            local entryKey = string.format("%s.serviceRecords.entry(%d)", key, index - 1)
            writeLogFields(xmlFile, entryKey, entry, LOG_ENTRY_XML)
            writeLogFields(xmlFile, entryKey .. ".stateThen", entry.stateThen, LOG_CONDITION_XML)
        end
    end
end

local SYSTEM_KEYS = { "engine", "transmission", "hydraulics", "cooling", "electrical", "chassis", "fuel", "pto", "harvest" }

---
function RealisticMechanicalSystems:onLoad(savegame)
    local spec = self.spec_RealisticMechanicalSystems
    spec.isUntracked = false
    spec.isExcludedByRule = false
    spec.isElectricMachine = false
    spec.isTruck = getIsTruck(self)
    spec.needsGreasing = false
    spec.blowOutApplies = false
    -- where its engine is, read here as the game loads the smoke of an exhaust on the clients only
    spec.exhaustNode = self.xmlFile:getValue("vehicle.motorized.exhaustEffects.exhaustEffect(0)#node", nil, self.components, self.i3dMappings)

    for _, clock in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        spec[clock.progressKey] = 0
    end
    spec.serviceCalendar = {}
    spec.warrantyPlan = 1
    spec.partWarranty = {}
    spec.usedPartWarranty = {}
    spec.preventiveParts = {}
    spec.partAbuse = {}
    spec.pickupAirTime = {}
    spec.pickupUncovered = {}
    spec.oilPressure = 0
    spec.oilPressureAlert = 0
    spec.oilPressureAlertTimer = 0
    spec.aerationWhining = {}
    spec.warrantyVoided = false
    spec.remapMotor = 0
    spec.remapAge = 0
    spec.remapByDealer = false
    spec.machineCondition = 1

    spec.workedMs = self:getOperatingTime()

    -- every system new, the harvest one off until a harvester enables it
    spec.systems, spec.causeWear = {}, {}
    for _, systemId in ipairs(SYSTEM_KEYS) do
        spec.systems[systemId] = { name = RealisticMechanicalSystems.SYSTEMS[string.upper(systemId)], condition = 1.0,
            enabled = systemId ~= "harvest" }
        spec.causeWear[systemId] = { total = 0 }
    end

    spec.airFilterDirt = 0.0
    spec.airFilterResidue = 0.0
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        spec[filter.stateKey] = 0.0
    end

    spec.engineOilLevel = 1.0
    spec.coolantLevel = 1.0
    spec.transmissionOilLevel = 1.0
    spec.hydraulicFluidLevel = 1.0
    spec.fluidCapacities = {}
    spec.fluidCompatibility = {
        crankcaseOil = 1.0,
        coolant = 1.0,
        gearboxOil = 1.0,
        hydraulicOil = 1.0
    }
    spec.engineOilSuitedShare = 1
    spec.engineOilWinterGrade = 0
    spec.engineOilAge = 0
    spec.fluidLeakLossDebt = {}
    spec.pendingFluidRequirements = {}
    spec.coolantLeakRate = 0
    spec.engineOilLeakRate = 0
    spec.transmissionOilLeakRate = 0
    spec.hydraulicFluidLeakRate = 0
    spec.oilPressureLoss = 0

    spec.faultEngineHeat = 0
    spec.faultGearboxHeat = 0
    spec.extraHydraulicHeat = 0
    spec.fluidEngineHeat = 0
    spec.fluidTransmissionHeat = 0
    spec.fluidHydraulicHeat = 0
    spec.fluidHydraulicSpeedModifier = 0

    spec.reliability = 1.0
    spec.year = RMS_ProductionYear.DEFAULT_YEAR
    spec.yearSource = RMS_ProductionYear.SOURCE.UNKNOWN

    spec.machineFaults = {}
    spec.faultEffects = {}
    spec.faultLamps = {}
    spec.seenBreakdowns = {}
    spec.frameUpdates = {}
    spec.effectStates = {}

    spec.serviceRecords = {}

    spec._fuelUsageRaw  = 0
    spec.shownWarning = ""
    spec.shownWarningTime = 0
    spec.isThermalNoticePending = false

    RMS_Start.prepareState(self)
    RMS_Exhaust.prepareState(self)

    spec.drivetrainActionEvents = {}
    RMS_Drivetrain.prepareState(self)

    spec.odometerActionEvents = {}
    spec.fanActionEvents = {}
    spec.towBarActionEvents = {}
    spec.tripStartKilometers = 0
    RMS_TripFuel.reset(spec)
    spec.odometerShowsTrip = false
    spec.odometerHoldTime = 0
    spec.odometerHoldHandled = false

    spec.radiatorDirt = 0.0
    spec.greaseShare = 1.0
    spec.fieldInspectionSoundActive = false
    spec.fieldInspectionActivePlayers = {}

    spec.batteryCharge = 1.0
    spec.batteryFlatDays = 0
    spec.chargeWarning = 0
    spec.voltageWarning = 0
    spec.voltageWarningThreshold = 0
    spec.voltageWarningMs = 0
    spec.batteryShare = 1.0
    spec.batteryIsolated = false
    spec.circuitResistanceFactor = 0
    spec.circuitLeakageFactor = 0
    spec.tractionBatteryTempC = 20
    spec.isTractionBatteryCut = false
    spec.circuitVoltage = 12.6
    spec.alternatorShare = 1.0
    spec.starterHealth = 1.0
    spec.starterHeatK = 0
    spec.isStarterHot = false
    spec.parkBrakeDrag = 0

    spec.coolantTemp = -99
    spec.rawCoolantTemp = -99
    spec.radiatorShare = 1.0
    spec.fanClutchShare = 1.0
    spec.hasReversibleFan = self.configurations[RMS_Thermal.REVERSIBLE_FAN] == 2
    if savegame == nil and self.age == 0 and self.propertyState == VehiclePropertyState.OWNED then
        local plan = self.configurations[RealisticMechanicalSystems.WARRANTY_CONFIGURATION] or 1
        spec.warrantyPlan = plan
        -- machine value without the extension
        self.price = self.price / (1 + RealisticMechanicalSystems.WARRANTY_PLANS[plan].rate)
    end
    spec.fanReversalTime = 0
    spec.hoodDustStrength = 0
    spec.fanRunningSinceReversal = 0
    spec.thermostatOpening = 0.0
    spec.thermostatShare = 1.0

    spec.gearboxOilTemp = -99
    spec.rawGearboxOilTemp = -99
    spec.gearboxThermostatOpening = 0.0
    spec.overloadLevel = 0
    spec.lastOverloadStress = {}
    spec.aiWorkerOverload = 0
    spec.aiWorkerBlockedMs = 0

    spec.systemWearNow = {}
    spec.systemWearRateNow = {}
    spec.radiatorCloggingRate = 0
    spec.airFilterCloggingRate = 0
    spec.isRaisingDust = false
    spec.engineHeatBalance = {}
    spec.transmissionHeatBalance = {}

    spec.isSheltered = true
    spec.roofRaycastHit = false
    spec.roofWasStationary = false
    spec.engineWorkShare = 0
    spec.workMotorLoad = 0
    spec.driveMotorLoad = 0
    spec.motorDemand = 0
    spec.sentPedal = 0
    spec.previousSentPedal = 0
    spec.torquePedal = 0
    spec.rpmDrop = 0
    spec.starterTurns = false
    spec.drivenWheelSlip = 0
    spec.drivenWheelSpeed = 0
    spec.steadyReadingTimer = 0
    spec.steadyReadingElapsed = 0
    spec._wheelSlipPreviousSample = 0
    spec._wheelSlipOlderSample = 0
    spec.meanTyreGrip = 0
    spec.avgGroundSurfaceFactor = 0
    spec.hasRaisedImplement = false
    spec.hasLoweredImplement = false
    spec.hitchedMass = 0
    spec.raisingMass = 0
    spec.loadHeightCache = {}
    spec.risingLoads = {}
    spec.implementReadingTime = 0
    spec.hitchPositions = {}
    spec.hydraulicsLiftRatioCache = {}
    spec.hydraulicLiftMassByJoint = {}
    spec.isHydraulicActive = false
    spec.isHydraulicLiftMoving = false
    spec.isPtoTurning = false
    spec.ptoTorque = 0
    spec.ptoRpm = 0
    spec.ptoPower = 0
    spec.ptoUtilization = 0
    spec.ptoSides = {}
    for side in pairs(RealisticMechanicalSystems.PTO_CLUTCHES) do
        spec.ptoSides[side] = { isTurning = false, engagementCount = 0, engagementWear = 0, isShock = false, demandTorque = 0 }
    end
    spec.ptoLastRpmShare = 0
    spec.ptoShaftAngle = 0
    spec.ptoShaftLimit = RMS_Config.MACHINE.DIRECT_FAILURES.PTO_SHAFT_ANGLE.limit
    spec.frontPtoShaftAngle = 0
    spec.frontPtoShaftLimit = RMS_Config.MACHINE.DIRECT_FAILURES.PTO_SHAFT_ANGLE.limit
    spec.ptoShaftWear = 0
    spec.isHeaderSlipping = false
    spec.isPtoShaftBent = false
    spec.vibrationReading = {
        lastStrokes = {},
        smoothed = 0,
        signal = 0
    }
    spec.terrainImpacts = {
        heldSpeed = 0,
        speedLoss = 0,
        count = 0,
        lastSpeedLoss = 0
    }
    spec.steeringReading = {
        position = 0,
        travelRate = 0,
        angleMagnitude = 0,
        inputMagnitude = 0,
        groundContact = 0,
        axleLoadRatio = 1
    }
    spec.brakeReading = {
        pedal = 0,
        towedMass = 0,
        hpTrailerMassRatio = 1000,
        hpGrossMassRatio = 1000,
        isBraking = false
    }
    spec.fuelReading = {
        level = 0,
        temperature = 0,
        idleSeconds = 0,
        wetStackingLevel = 0,
        particulateFilterLevel = 0,
        particulateFilterAsh = 0,
        particulateFilterOilAsh = 0,
        particulateFilterRegenerationMs = 0,
        isParticulateFilterRegenerating = false,
        isForcedRegeneration = false,
        isParticulateFilterOverloaded = false,
        isParticulateFilterBlocked = false
    }
    spec.scrInducementHours = 0
    spec.engineTorqueCap = 1
    spec.isEngineDerated = false
    spec.raisesCropDust = false

    spec.stepWait = RMS_Config.UPDATE_STEP_MS
    spec.currentState = RealisticMechanicalSystems.STATUS.READY
    spec.workshopKind = RealisticMechanicalSystems.WORKSHOP.DEALER
    spec.serviceReadsFaultCodes = true
    spec.handledFaults = {}
    spec.faultsToInspect = {}
    spec.faultsToRepair = {}
    spec.pendingPreventiveParts = {}
    spec.serviceStepsDone = 0
    spec.serviceWorkTime = 0
    spec.serviceWorkDone = 0
    spec.pendingServiceClockStart = {}
    spec.pendingServiceClockTarget = {}
    spec.pendingOverhaulPartStart = {}
    spec.pendingOverhaulPartTarget = {}

    if self.isServer then
        spec.faultMemoryTimer = 0
        spec.resaleSyncTimer = 0
        spec.rmsDirtyFlag = self:getNextDirtyFlag()
        spec.rmsPendingByConnection = {}
    end
end

---Counts the causes of wear the mod does not know as normal wear
-- @param table data condition data of a log entry
local function countUnknownCausesAsNormal(data)
    local causes = keepKnownCauses(data.wearCauses)
    local unknownShare = 0
    for alias, share in pairs(data.wearCauses) do
        if causes[alias] == nil then
            unknownShare = unknownShare + share
        end
    end
    if unknownShare > 0 then
        for alias, share in pairs(causes) do
            causes[alias] = share / (1 + unknownShare)
        end
        data.wearExcess = (data.wearExcess - unknownShare) / (1 + unknownShare)
        data.wearCauses = causes
    end
end

---Returns the ids of a comma separated list that name a breakdown the mod still has
-- @param string text ids
-- @return table ids ids
local function splitSavedIds(text)
    return keepKnownIds(RMS_Utils.splitCommaList(text))
end

---Reads the saved RMS state of a vehicle
-- @param table self vehicle
-- @param table xmlFile savegame file
-- @param string key key of the specialization
-- @param string vehicleKey key of the vehicle
-- @param float gameOperatingTime operating time of the vehicle (ms)
local function loadSavedState(self, xmlFile, key, vehicleKey, gameOperatingTime)
    RMS_OldSaves.convertMachine(xmlFile.handle, key)
    local spec = self.spec_RealisticMechanicalSystems
    for _, clock in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        spec[clock.progressKey] = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#" .. clock.progressKey, 0), 0, 0)
    end
    spec.serviceCalendar = RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#serviceCalendar", ""))
    spec.warrantyPlan = xmlFile:getValue(key .. "#warrantyPlan", 1)
    spec.partWarranty = keepKnownKeys(RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#partWarranty", "")))
    spec.usedPartWarranty = keepKnownKeys(RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#usedPartWarranty", "")))
    spec.warrantyVoided = xmlFile:getValue(key .. "#warrantyVoided", false)
    spec.remapMotor = xmlFile:getValue(key .. "#remapMotor", 0)
    spec.remapAge = xmlFile:getValue(key .. "#remapAge", 0)
    spec.remapByDealer = xmlFile:getValue(key .. "#remapByDealer", false)
    RMS_EngineRemap.validateLoadedEngine(self)
    local savedAge = xmlFile:getValue(vehicleKey .. "#age", 0)
    for _, clock in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        if spec.serviceCalendar[clock.key] == nil then
            spec.serviceCalendar[clock.key] = savedAge
        end
    end
    spec.currentState = xmlFile:getValue(key .. "#state", spec.currentState)
    if RMS_Utils.getEnumKey(RealisticMechanicalSystems.STATUS, spec.currentState) == nil then
        spec.currentState = RealisticMechanicalSystems.STATUS.READY
    end
    spec.serviceStepTime = RMS_Thermal.getWorldTimeMS()
    
    spec.workedMs = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#workedMs"), gameOperatingTime, 0)

    spec.machineFaults = RMS_Utils.faultsFromText(xmlFile:getValue(key .. "#breakdowns", ""))
    local faultMemory = xmlFile:getValue(key .. "#faultMemory")
    spec.faultMemory = faultMemory ~= nil and RMS_FaultMemory.deserialize(faultMemory) or nil

    spec.coolantTemp = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#coolantTemp", spec.coolantTemp), 20)
    spec.gearboxOilTemp = RealisticMechanicalSystems.toFiniteNumber(
        xmlFile:getValue(key .. "#gearboxOilTemp", spec.gearboxOilTemp),
        spec.coolantTemp
    )
    spec.rawHydraulicTemperature = xmlFile:getValue(key .. "#hydraulicTemperature")
    spec.batteryCharge = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#batteryCharge", spec.batteryCharge), 1.0, 0, 1)
    spec.batteryFlatDays = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#batteryFlatDays", 0), 0, 0)
    spec.batteryIsolated = xmlFile:getValue(key .. "#batteryIsolated", spec.batteryIsolated)
    spec.tractionBatteryTempC = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#tractionBatteryTempC", spec.tractionBatteryTempC), 20)
    spec.isTractionBatteryCut = xmlFile:getValue(key .. "#isTractionBatteryCut", spec.isTractionBatteryCut)
    spec.radiatorDirt = math.clamp(xmlFile:getValue(key .. "#radiatorDirt", spec.radiatorDirt), 0, 1)
    spec.fanRunningSinceReversal = math.clamp(xmlFile:getValue(key .. "#fanRunningSinceReversal", spec.fanRunningSinceReversal), 0,
        RMS_Config.THERMAL.REVERSIBLE_FAN.AUTO_INTERVAL_MS)
    spec.airFilterDirt = math.clamp(xmlFile:getValue(key .. "#airFilterDirt", spec.airFilterDirt), 0, 1)
    spec.airFilterResidue = math.clamp(xmlFile:getValue(key .. "#airFilterResidue", spec.airFilterResidue), 0, spec.airFilterDirt)
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        spec[filter.stateKey] = xmlFile:getValue(key .. "#" .. filter.stateKey, spec[filter.stateKey])
    end
    spec.engineOilLevel = math.clamp(xmlFile:getValue(key .. "#engineOilLevel", spec.engineOilLevel), 0.0, 1.0)
    spec.coolantLevel = math.clamp(xmlFile:getValue(key .. "#coolantLevel", spec.coolantLevel), 0.0, 1.0)
    spec.transmissionOilLevel = math.clamp(xmlFile:getValue(key .. "#transmissionOilLevel", spec.transmissionOilLevel), 0.0, 1.0)
    spec.hydraulicFluidLevel = math.clamp(xmlFile:getValue(key .. "#hydraulicFluidLevel", spec.hydraulicFluidLevel), 0.0, 1.0)
    spec.fluidCompatibility = {
        crankcaseOil = math.clamp(xmlFile:getValue(key .. "#engineOilCompatibility", 1), 0, 1),
        coolant = math.clamp(xmlFile:getValue(key .. "#coolantCompatibility", 1), 0, 1),
        gearboxOil = math.clamp(xmlFile:getValue(key .. "#transmissionOilCompatibility", 1), 0, 1),
        hydraulicOil = math.clamp(xmlFile:getValue(key .. "#hydraulicFluidCompatibility", 1), 0, 1)
    }
    spec.engineOilSuitedShare = math.clamp(xmlFile:getValue(key .. "#engineOilSuitedShare", 1), 0, 1)
    spec.engineOilWinterGrade = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#engineOilWinterGrade", 0), 0, 0)
    spec.engineOilAge = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#engineOilAge", spec.engineServiceIntervals),
        spec.engineServiceIntervals, 0)
    spec.fluidLeakLossDebt = keepKnownKeys(RMS_Fluids.deserializeLeakDebt(xmlFile:getValue(key .. "#fluidLeakLossDebt", "")))
    spec.pendingFluidRequirements = RMS_Fluids.deserializeServiceRequirements(xmlFile:getValue(key .. "#pendingFluidRequirements", ""))
    spec.fuelReading.wetStackingLevel = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#wetStackingLevel", spec.fuelReading.wetStackingLevel), 0, 0, 1)
    spec.fuelReading.particulateFilterLevel = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#particulateFilterLevel", 0), 0, 0,
        RMS_Config.EXHAUST.PARTICULATE_FILTER.SERVICE_LEVEL)
    spec.fuelReading.particulateFilterAsh = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#particulateFilterAsh", 0), 0, 0, 1)
    spec.fuelReading.particulateFilterOilAsh = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#particulateFilterOilAsh", 0), 0, 0, 1)
    spec.scrInducementHours = RealisticMechanicalSystems.toFiniteNumber(xmlFile:getValue(key .. "#scrInducementHours", 0), 0, 0)
    spec.fuelReading.isParticulateFilterOverloaded = xmlFile:getValue(key .. "#particulateFilterOverloaded", false)
    RMS_Greasing.deserialize(self, xmlFile:getValue(key .. "#greasing"))
    for side in pairs(RealisticMechanicalSystems.PTO_CLUTCHES) do
        spec.ptoSides[side].engagementCount = xmlFile:getValue(key .. "#" .. side .. "PtoEngagementCount", 0)
    end
    spec.loadedHeaderStarts = xmlFile:getValue(key .. "#headerStartCount", 0)
    spec.serviceChoice = xmlFile:getValue(key .. "#serviceChoice", spec.serviceChoice)
    spec.serviceDetail = xmlFile:getValue(key .. "#serviceDetail", spec.serviceDetail)
    -- an empty choice is saved as an empty text
    for _, field in ipairs({ "serviceChoice", "serviceDetail" }) do
        if spec[field] == "" then
            spec[field] = nil
        end
    end
    RMS_Drivetrain.loadFromSavegame(self, xmlFile, key)
    spec.tripStartKilometers = xmlFile:getValue(key .. "#tripStartKilometers", spec.tripStartKilometers)
    for _, name in ipairs({ "tripFuelLitres", "tripEngineTime", "tripWorkFuelLitres", "tripWorkedHectares" }) do
        spec[name] = xmlFile:getValue(key .. "#" .. name, spec[name])
    end
    spec.workshopKind = xmlFile:getValue(key .. "#workshopKind", spec.workshopKind)
    -- missing, the dealer alone reads the codes, with its own tool
    spec.serviceReadsFaultCodes = xmlFile:getValue(key .. "#serviceReadsFaultCodes", spec.workshopKind == RealisticMechanicalSystems.WORKSHOP.DEALER)
    spec.agreedPrice = RMS_Utils.optionalFromNumber(xmlFile:getValue(key .. "#agreedPrice", spec.agreedPrice))
    spec.pendingServiceInvoice = RMS_Utils.deserializeInvoice(xmlFile:getValue(key .. "#pendingServiceInvoice"))
    spec.handledFaults = splitSavedIds(xmlFile:getValue(key .. "#handledFaults", ""))
    spec.faultsToInspect = splitSavedIds(xmlFile:getValue(key .. "#faultsToInspect", ""))
    spec.faultsToRepair = splitSavedIds(xmlFile:getValue(key .. "#faultsToRepair", ""))
    spec.pendingPreventiveParts = keepKnownKeys(RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#pendingPreventiveParts", "")))

    spec.serviceStepsDone = xmlFile:getValue(key .. "#serviceStepsDone", spec.serviceStepsDone)
    spec.serviceWorkTime = xmlFile:getValue(key .. "#serviceWorkTime", spec.serviceWorkTime)
    spec.serviceWorkDone = xmlFile:getValue(key .. "#serviceWorkDone", spec.serviceWorkDone)
    spec.pendingServiceClockStart = RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#pendingServiceIntervalsStart", ""))
    spec.pendingServiceClockTarget = RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#pendingServiceIntervalsTarget", ""))
    spec.pendingOverhaulPartStart = keepKnownKeys(RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#pendingOverhaulPartStart", "")))
    spec.pendingOverhaulPartTarget = keepKnownKeys(RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#pendingOverhaulPartTarget", "")))
    spec.partWear = keepKnownKeys(RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#partWear", "")))
    spec.partCauseWear = keepKnownKeys(deserializePartCauses(xmlFile:getValue(key .. "#partCauses", "")))
    spec.partAbuse = keepKnownKeys(RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#partAbuse", "")))
    spec.pickupAirTime = keepKnownKeys(RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#pickupAirTime", "")))
    restoreCauseWear(spec, RMS_Utils.numbersFromText(xmlFile:getValue(key .. "#causeWear", "")))

    spec.serviceRecords = {}
    local index = 0
    while xmlFile:hasProperty(string.format("%s.serviceRecords.entry(%d)", key, index)) do
        local entryKey = string.format("%s.serviceRecords.entry(%d)", key, index)
        index = index + 1
        local conditionKey = entryKey .. ".stateThen"
        if xmlFile:hasProperty(conditionKey) then
            local entry = { stateThen = {} }
            readLogFields(xmlFile, entryKey, entry, LOG_ENTRY_XML)
            readLogFields(xmlFile, conditionKey, entry.stateThen, LOG_CONDITION_XML)
            countUnknownCausesAsNormal(entry.stateThen)
            table.insert(spec.serviceRecords, entry)
        end
    end
end

---Loads the sounds of a machine, those of its starter by its family
-- @param table vehicle vehicle
-- @return table samples samples by name
local function loadMachineSamples(vehicle)
    local directory = RealisticMechanicalSystems.modDirectory
    local xmlFile = loadXMLFile("rmsSounds", directory .. "sounds/rms_sounds.xml")
    local samples = {}
    ---Loads one sound of the file
    -- @param string name name of the sample
    -- @param string source sound of the file
    -- @param integer loops loops, 0 without an end
    -- @param table? target machine whose volume factor applies
    local function add(name, source, loops, target)
        samples[name] = g_soundManager:loadSampleFromXML(xmlFile, "sounds", source, directory, vehicle.components, loops,
            AudioGroup.VEHICLE, vehicle.i3dMappings, target)
    end
    for _, name in ipairs(RealisticMechanicalSystems.SAMPLE_NAMES) do
        add(name, name, 1, vehicle)
    end
    if not vehicle.spec_RealisticMechanicalSystems.isElectricMachine then
        local starter = "starter" .. RMS_Breakdowns.getStarterFamily(vehicle)
        -- no target: a machine's volume factor balances its own sounds only
        add("starterIntro", starter .. "Intro", 1)
        add("starter", starter, 0)
        add("starterCatch", starter .. "Catch", 1)
    end
    delete(xmlFile)
    return samples
end

---
function RealisticMechanicalSystems:onPostLoad(savegame)
    local spec = self.spec_RealisticMechanicalSystems
    local gameOperatingTime = self:getOperatingTime()
    local savedKey = savegame ~= nil and RealisticMechanicalSystems.getSavegameKey(savegame) or nil
    spec.isElectricMachine = getIsElectricMachine(self)

    spec.isExcludedByRule = getIsAuxiliaryMachine(self.xmlFile) or getIsTowedMachine(self)
    spec.playerExclusion = nil
    if savegame ~= nil then
        spec.playerExclusion = savegame.xmlFile:getValue(savedKey .. "#userExclusion")
    end
    refreshExclusionState(spec)
    -- a machine the rule leaves out keeps no state, a saved one dropped
    local isLeftOut = spec.isExcludedByRule and spec.playerExclusion == nil
    spec.isNewToRMS = isLeftOut or savegame == nil or not savegame.xmlFile:hasProperty(savedKey)

    spec.workedMs = gameOperatingTime
    if savegame ~= nil and not isLeftOut then
        loadSavedState(self, savegame.xmlFile, savedKey, savegame.key, gameOperatingTime)
    end
    if spec.workedMs <= 0 then
        spec.workedMs = gameOperatingTime
    end

    spec.footInspection, spec.isSheltered = {}, self:isSheltered()
    spec.samples = self.isClient and loadMachineSamples(self) or {}

    RMS_Thermal.initializeEngineTemperature(self)
    spec.rawGearboxOilTemp = spec.gearboxOilTemp

    spec.isDieselVehicle = RMS_Preheat.isDieselVehicle(self)
    spec.hitchPositions = {}
    spec.hydraulicsLiftRatioCache = {}

    local capacities = RMS_Fluids.resolveCapacities(self)
    local isHarvester = RMS_Drivetrain.getHarvestKind(self) ~= nil
    spec.systems.hydraulics.enabled = RMS_Utils.hasHydraulicCapability(self) and capacities.hydraulicOil > 0
    spec.systems.pto.enabled = RMS_Utils.getHasWearablePto(self)
    spec.systems.harvest.enabled = isHarvester or RMS_Utils.getIsSelfPropelledMower(self)
    RealisticMechanicalSystems.buildSystemParts(self, true)
    self:refreshOverallCondition()
    if RMS_Breakdowns.DEFINITIONS.HEADER_DRIVE_BELT_WEAR.fitsMachine(self) then
        spec.headerDrive = RealisticMechanicalSystems.newHeaderDrive(spec.loadedHeaderStarts)
    end
    RMS_Fluids.initializeVehicle(self)
    RealisticMechanicalSystems.getServiceClocks(self)
    if RMS_Thermal.getHasSeparateHydraulicCircuit(spec) then
        spec.rawHydraulicTemperature = RealisticMechanicalSystems.toFiniteNumber(spec.rawHydraulicTemperature, spec.rawGearboxOilTemp)
        spec.hydraulicTemperature = spec.rawHydraulicTemperature
    else
        spec.rawHydraulicTemperature = nil
        spec.hydraulicTemperature = nil
    end
    spec._thermalEngineWorldTime, spec._thermalOilWorldTime, spec._thermalBatteryWorldTime = nil, nil, nil
    spec._thermalEngineAmbient, spec._thermalOilAmbient, spec._thermalBatteryAmbient = nil, nil, nil
    if spec.isElectricMachine then
        RMS_ElectricDrive.initBatteryCapacity(self)
    end
    local isRoadVehicle = RMS_Drivetrain.getIsRoadVehicleCategory(self)
    RMS_Greasing.initialize(self)
    spec.blowOutApplies = not isRoadVehicle

    RealisticMechanicalSystems.storeSyncBaseline(self)

    RMS_Electrical.initializeVehicle(self)

    self:updateFaultEffects(true)
    -- after the effects, which set the battery health
    self:syncDeadBattery()
end

local SALE_STATE_KEY = "vehicles.vehicle(0)"
RealisticMechanicalSystems.SALE_STATE_KEY = SALE_STATE_KEY .. ".RealisticMechanicalSystems"

---Writes the RMS state of a vehicle to a string, its tyres and tracks with it
-- @param table vehicle vehicle
-- @param boolean isMachineFollowed true for a machine RMS tracks
-- @return string state RMS state saved
function RealisticMechanicalSystems.saveStateToMemory(vehicle, isMachineFollowed)
    local xmlFile = XMLFile.create("rmsSaleState", "", "vehicles", Vehicle.xmlSchemaSavegame)
    if isMachineFollowed then
        RealisticMechanicalSystems.saveToXMLFile(vehicle, xmlFile, RealisticMechanicalSystems.SALE_STATE_KEY, {})
    end
    if vehicle.spec_rmsTyreWear ~= nil then
        RMS_TyreWear.saveToXMLFile(vehicle, xmlFile, RMS_TyreWear.SALE_STATE_KEY, {})
    end
    local state = saveXMLFileToMemory(xmlFile.handle)
    xmlFile:delete()
    return state
end

---Gives a bought used offer the RMS state of the machine a player sold
-- @param table saleItem used offer bought
function RealisticMechanicalSystems:onSaleItemSet(saleItem)
    if not self.isServer or saleItem.rmsState == nil then
        return
    end
    local spec = self.spec_RealisticMechanicalSystems
    local xmlFile = XMLFile.wrap(loadXMLFileFromMemory("rmsSaleState", saleItem.rmsState), Vehicle.xmlSchemaSavegame)
    local key = RealisticMechanicalSystems.SALE_STATE_KEY
    -- an offer may carry its tyres and tracks alone
    if not xmlFile:hasProperty(key) then
        xmlFile:delete()
        return
    end
    spec.playerExclusion = xmlFile:getValue(key .. "#userExclusion")
    refreshExclusionState(spec)
    loadSavedState(self, xmlFile, key, SALE_STATE_KEY, saleItem.operatingTime)
    xmlFile:delete()
    RealisticMechanicalSystems.buildSystemParts(self, true)
    self:refreshOverallCondition()
    if spec.headerDrive ~= nil then
        spec.headerDrive.starts = spec.loadedHeaderStarts
    end
    spec.isNewToRMS = false
    self:updateFaultEffects()
    RealisticMechanicalSystems.raiseRMSDirty(self, RealisticMechanicalSystems.SYNC_GROUP_ALL)
end

---
function RealisticMechanicalSystems:onDelete()
    local spec = self.spec_RealisticMechanicalSystems

    if self.isClient then
        RMS_Exhaust.reset(self)
        RMS_Thermal.deleteHoodDust(spec)
    end

    if spec.samples then
        g_soundManager:deleteSamples(spec.samples)
    end

    RMS_Electrical.leavePartner(self)
    RMS_Main.removeVehicle(self)
end
