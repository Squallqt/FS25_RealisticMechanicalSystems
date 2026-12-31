-- Copyright © 2026 Squallqt. All rights reserved.

---Vehicle network streams

-- [connection][packet number][vehicle] = sync groups the packet carried
local unacknowledgedGroups = setmetatable({}, { __mode = "k" })

---Notes the groups an update packet carried, to send them again when it is lost
-- @param table vehicle vehicle
-- @param Connection connection connection the packet goes to
-- @param integer groups sync groups carried, one bit each
local function rememberSentGroups(vehicle, connection, groups)
    local packets = unacknowledgedGroups[connection] or {}
    unacknowledgedGroups[connection] = packets
    local packet = packets[connection.lastSeqSent] or setmetatable({}, { __mode = "k" })
    packets[connection.lastSeqSent] = packet
    packet[vehicle] = bit32.bor(packet[vehicle] or 0, groups)
end

---Sends again the groups of an update packet the network lost
-- @param table _ mission
-- @param Connection connection connection of the packet
-- @param integer packetId packet lost
function RealisticMechanicalSystems.onConnectionPacketLost(_, connection, packetId)
    local packets = unacknowledgedGroups[connection]
    local packet = packets ~= nil and packets[packetId] or nil
    if packet == nil then
        return
    end
    packets[packetId] = nil
    for vehicle, groups in pairs(packet) do
        local spec = vehicle.spec_RealisticMechanicalSystems
        local pending = spec.rmsPendingByConnection[connection]
        if pending ~= nil then
            spec.rmsPendingByConnection[connection] = bit32.bor(pending, groups)
            vehicle:raiseDirtyFlags(spec.rmsDirtyFlag)
        end
    end
end

---Forgets the groups of an update packet the client received
-- @param table _ mission
-- @param Connection connection connection of the packet
-- @param integer packetId packet received
function RealisticMechanicalSystems.onConnectionPacketSent(_, connection, packetId)
    local packets = unacknowledgedGroups[connection]
    if packets ~= nil then
        packets[packetId] = nil
    end
end

FSBaseMission.onConnectionPacketLost = Utils.appendedFunction(FSBaseMission.onConnectionPacketLost, RealisticMechanicalSystems.onConnectionPacketLost)
FSBaseMission.onConnectionPacketSent = Utils.appendedFunction(FSBaseMission.onConnectionPacketSent, RealisticMechanicalSystems.onConnectionPacketSent)

---Writes the details of the current or pending service
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function writeServiceContext(spec, streamId)
    streamWriteString(streamId, spec.serviceChoice or "")
    streamWriteString(streamId, spec.serviceDetail or "")
    streamWriteString(streamId, spec.workshopKind)
    streamWriteBool(streamId, spec.serviceReadsFaultCodes)
    streamWriteFloat32(streamId, RealisticMechanicalSystems.toFiniteNumber(spec.agreedPrice, 0, 0))
    streamWriteString(streamId, RMS_Utils.serializeInvoice(spec.pendingServiceInvoice))
end

---Reads the same service details on join and on update
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function readServiceContext(spec, streamId)
    spec.serviceChoice = streamReadString(streamId)
    spec.serviceDetail = streamReadString(streamId)
    spec.workshopKind = streamReadString(streamId)
    spec.serviceReadsFaultCodes = streamReadBool(streamId)
    spec.agreedPrice = streamReadFloat32(streamId)
    spec.pendingServiceInvoice = RMS_Utils.deserializeInvoice(streamReadString(streamId))
    if spec.serviceChoice == "" then spec.serviceChoice = nil end
    if spec.serviceDetail == "" then spec.serviceDetail = nil end
end

---Writes the resale price
-- @param integer streamId stream id
-- @param float value resale price
local function writeResalePrice(streamId, value)
    streamWriteString(streamId, string.format("%.17g", value))
end

---Reads the resale price and announces it when it changes
-- @param table vehicle vehicle
-- @param integer streamId stream id
local function readResalePrice(vehicle, streamId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local sellPrice = tonumber(streamReadString(streamId))
    if sellPrice ~= spec.syncedSellPrice then
        spec.syncedSellPrice = sellPrice
        g_messageCenter:publish(MessageType.RMS_VEHICLE_RESALE_CHANGED, vehicle)
    end
end

---Writes the hydraulic and traction battery temperatures, each when the machine has one, and the cut of a hot battery
-- @param table vehicle vehicle
-- @param integer streamId stream id
local function writeOptionalThermalState(vehicle, streamId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local hasHydraulicTemperature = RMS_Thermal.getHasSeparateHydraulicCircuit(spec)
    if streamWriteBool(streamId, hasHydraulicTemperature) then
        streamWriteFloat32(streamId, spec.rawHydraulicTemperature)
    end
    if streamWriteBool(streamId, spec.isElectricMachine) then
        streamWriteFloat32(streamId, spec.tractionBatteryTempC)
        streamWriteBool(streamId, spec.isTractionBatteryCut)
    end
end

---Reads the hydraulic and traction battery temperatures and the cut of a hot battery
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
-- @param boolean? initializeDisplay true to set the shown temperatures too
local function readOptionalThermalState(spec, streamId, initializeDisplay)
    if streamReadBool(streamId) then
        local hydraulicTemp = streamReadFloat32(streamId)
        spec.rawHydraulicTemperature = hydraulicTemp
        if initializeDisplay or spec.hydraulicTemperature == nil then spec.hydraulicTemperature = hydraulicTemp end
    else
        spec.rawHydraulicTemperature, spec.hydraulicTemperature = nil, nil
    end
    if streamReadBool(streamId) then
        spec.tractionBatteryTempC = streamReadFloat32(streamId)
        spec.isTractionBatteryCut = streamReadBool(streamId)
    else
        spec.tractionBatteryTempC, spec.isTractionBatteryCut = nil, nil
    end
end

---Writes the radiator, filters, greasing and fluids
-- @param table self vehicle
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function writeFieldcareState(self, spec, streamId)
    streamWriteFloat32(streamId, spec.radiatorDirt)
    streamWriteFloat32(streamId, spec.fanReversalTime)
    streamWriteFloat32(streamId, spec.airFilterDirt)
    streamWriteFloat32(streamId, spec.airFilterResidue)
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        if streamWriteBool(streamId, RMS_Consumables.getHasFilter(self, filter)) then
            streamWriteFloat32(streamId, spec[filter.stateKey])
        end
    end
    streamWriteString(streamId, RMS_Greasing.serialize(self))
    streamWriteFloat32(streamId, spec.engineOilLevel)
    streamWriteFloat32(streamId, spec.coolantLevel)
    streamWriteFloat32(streamId, spec.transmissionOilLevel)
    streamWriteFloat32(streamId, spec.hydraulicFluidLevel)
    for _, circuit in ipairs(RMS_Fluids.CIRCUIT_ORDER) do
        streamWriteFloat32(streamId, spec.fluidCompatibility[circuit])
    end
    streamWriteFloat32(streamId, spec.engineOilSuitedShare)
    streamWriteString(streamId, RMS_Fluids.serializeLeakDebt(spec.fluidLeakLossDebt))
    -- uncovered pickups are computed on the server only
    for _, circuit in ipairs(RMS_Fluids.PICKUP_CIRCUITS) do
        streamWriteBool(streamId, spec.pickupUncovered[circuit] == true)
    end
end

---Reads the radiator, filters, greasing and fluids
-- @param table self vehicle
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
-- @param boolean isUpdate true for updates after joining
local function readFieldcareState(self, spec, streamId, isUpdate)
    spec.radiatorDirt = streamReadFloat32(streamId)
    local fanReversalTime = streamReadFloat32(streamId)
    if isUpdate then
        RMS_Thermal.setFanReversalTime(self, fanReversalTime)
    else
        spec.fanReversalTime = fanReversalTime
    end
    spec.airFilterDirt = streamReadFloat32(streamId)
    spec.airFilterResidue = streamReadFloat32(streamId)
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        if streamReadBool(streamId) then
            spec[filter.stateKey] = streamReadFloat32(streamId)
        end
    end
    RMS_Greasing.deserialize(self, streamReadString(streamId))
    spec.engineOilLevel = streamReadFloat32(streamId)
    spec.coolantLevel = streamReadFloat32(streamId)
    spec.transmissionOilLevel = streamReadFloat32(streamId)
    spec.hydraulicFluidLevel = streamReadFloat32(streamId)
    for _, circuit in ipairs(RMS_Fluids.CIRCUIT_ORDER) do
        spec.fluidCompatibility[circuit] = streamReadFloat32(streamId)
    end
    spec.engineOilSuitedShare = streamReadFloat32(streamId)
    spec.fluidLeakLossDebt = RMS_Fluids.deserializeLeakDebt(streamReadString(streamId))
    for _, circuit in ipairs(RMS_Fluids.PICKUP_CIRCUITS) do
        spec.pickupUncovered[circuit] = streamReadBool(streamId)
    end
    RMS_Fluids.updateEffects(self)
end

local partIds, partIndices

---Returns every part the mod knows, in the same order for each player
-- @return table ids part ids
-- @return table indices position by part id
local function getPartOrder()
    if partIds == nil then
        partIds, partIndices = {}, {}
        for partId in pairs(RMS_Breakdowns.DEFINITIONS) do
            table.insert(partIds, partId)
        end
        table.sort(partIds)
        for index, partId in ipairs(partIds) do
            partIndices[partId] = index
        end
    end
    return partIds, partIndices
end

---Writes the wear of each part
-- @param integer streamId stream id
-- @param table partWear wear by part id
local function writePartWear(streamId, partWear)
    local _, indices = getPartOrder()
    local count = 0
    for _ in pairs(partWear) do
        count = count + 1
    end
    streamWriteUInt16(streamId, count)
    for partId, wear in pairs(partWear) do
        streamWriteUInt16(streamId, indices[partId])
        streamWriteFloat32(streamId, wear)
    end
end

---Reads the wear of each part
-- @param integer streamId stream id
-- @return table partWear wear by part id
local function readPartWear(streamId)
    local ids = getPartOrder()
    local partWear = {}
    for _ = 1, streamReadUInt16(streamId) do
        local partId = ids[streamReadUInt16(streamId)]
        partWear[partId] = streamReadFloat32(streamId)
    end
    return partWear
end

---Writes the service clocks, warranty, remap, condition and part wear
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function writeWearState(spec, streamId)
    for _, clock in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        streamWriteFloat32(streamId, spec[clock.progressKey])
    end
    streamWriteFloat32(streamId, spec.engineOilAge)
    streamWriteString(streamId, RMS_Utils.numbersToText(spec.serviceCalendar))
    streamWriteUInt8(streamId, spec.warrantyPlan)
    streamWriteString(streamId, RMS_Utils.numbersToText(spec.partWarranty))
    streamWriteString(streamId, RMS_Utils.numbersToText(spec.usedPartWarranty))
    streamWriteBool(streamId, spec.warrantyVoided)
    streamWriteUInt8(streamId, spec.remapMotor)
    streamWriteInt32(streamId, spec.remapAge)
    streamWriteBool(streamId, spec.remapByDealer)
    streamWriteFloat32(streamId, spec.machineCondition)
    streamWriteString(streamId, RMS_Utils.systemsToText(spec.systems))
    writePartWear(streamId, spec.partWear)
end

---Reads the service clocks, warranty, remap, condition and part wear
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function readWearState(spec, streamId)
    for _, clock in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        spec[clock.progressKey] = streamReadFloat32(streamId)
    end
    spec.engineOilAge = streamReadFloat32(streamId)
    spec.serviceCalendar = RMS_Utils.numbersFromText(streamReadString(streamId))
    spec.warrantyPlan = streamReadUInt8(streamId)
    spec.partWarranty = RMS_Utils.numbersFromText(streamReadString(streamId))
    spec.usedPartWarranty = RMS_Utils.numbersFromText(streamReadString(streamId))
    spec.warrantyVoided = streamReadBool(streamId)
    spec.remapMotor = streamReadUInt8(streamId)
    spec.remapAge = streamReadInt32(streamId)
    spec.remapByDealer = streamReadBool(streamId)
    spec.remapGain = nil
    spec.machineCondition = streamReadFloat32(streamId)
    local loadedSystems = RMS_Utils.systemsFromText(streamReadString(streamId))
    for sysKey, sysData in pairs(loadedSystems) do
        spec.systems[sysKey].condition = sysData.condition
        spec.systems[sysKey].enabled = sysData.enabled
    end
    spec.partWear = readPartWear(streamId)
end

---Writes the engine, oil and traction battery temperatures
-- @param table self vehicle
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function writeThermalState(self, spec, streamId)
    streamWriteFloat32(streamId, RMS_Thermal.getEngineTemperature(self))
    streamWriteFloat32(streamId, spec.rawGearboxOilTemp)
    writeOptionalThermalState(self, streamId)
end

local TRIP_FUEL = { "tripFuelLitres", "tripEngineTime", "tripWorkFuelLitres", "tripWorkedHectares" }

---Writes the torque and speed caps of the derates
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function writeDerate(spec, streamId)
    streamWriteFloat32(streamId, spec.engineTorqueCap)
    if streamWriteBool(streamId, spec.engineRpmCap ~= nil) then
        streamWriteFloat32(streamId, spec.engineRpmCap)
    end
end

---Reads the torque and speed caps of the derates
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function readDerate(spec, streamId)
    spec.engineTorqueCap = streamReadFloat32(streamId)
    spec.engineRpmCap = streamReadBool(streamId) and streamReadFloat32(streamId) or nil
end

---Writes the trip fuel and work counters
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function writeTripFuel(spec, streamId)
    for _, name in ipairs(TRIP_FUEL) do
        streamWriteFloat32(streamId, RealisticMechanicalSystems.toFiniteNumber(spec[name], 0, 0))
    end
end

---Reads the trip fuel and work counters
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function readTripFuel(spec, streamId)
    for _, name in ipairs(TRIP_FUEL) do
        spec[name] = streamReadFloat32(streamId)
    end
end

---Writes the battery, the system voltage and the start state
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream id
local function writeElectricalState(spec, streamId)
    streamWriteFloat32(streamId, spec.batteryCharge)
    streamWriteBool(streamId, spec.batteryIsolated)
    streamWriteFloat32(streamId, RealisticMechanicalSystems.toFiniteNumber(spec.circuitVoltage, 12.6, 0, 30))
    streamWriteUInt8(streamId, spec.startState)
    streamWriteBool(streamId, spec.preheatLampTestActive)
    streamWriteBool(streamId, spec.preheatWasRequired)
    streamWriteUInt8(streamId, spec.preheatColdStartFaultSeverity)
    streamWriteBool(streamId, spec.isStarterHot)
    streamWriteUIntN(streamId, spec.chargeWarning, 2)
    streamWriteUIntN(streamId, spec.voltageWarning, 2)
end

---Reads the electrical state the server sends
-- @param table spec RMS specialization of the vehicle
-- @param integer streamId stream
local function readElectricalState(spec, streamId)
    spec.batteryCharge = streamReadFloat32(streamId)
    spec.batteryIsolated = streamReadBool(streamId)
    spec.circuitVoltage = streamReadFloat32(streamId)
    spec.startState = streamReadUInt8(streamId)
    spec.preheatLampTestActive = streamReadBool(streamId)
    spec.preheatWasRequired = streamReadBool(streamId)
    spec.preheatColdStartFaultSeverity = streamReadUInt8(streamId)
    spec.isStarterHot = streamReadBool(streamId)
    spec.chargeWarning = streamReadUIntN(streamId, 2)
    spec.voltageWarning = streamReadUIntN(streamId, 2)
end


---
local function writeFaultMemory(vehicle, spec, streamId)
    if streamWriteBool(streamId, spec.faultMemory ~= nil) then
        RMS_FaultMemory.writeStream(vehicle, streamId)
    end
end

---
local function readFaultMemory(spec, streamId)
    spec.faultMemory = streamReadBool(streamId) and RMS_FaultMemory.readStream(streamId) or nil
end

---
function RealisticMechanicalSystems:onWriteStream(streamId, connection)
    local spec = self.spec_RealisticMechanicalSystems
    if next(spec.rmsPendingByConnection) == nil then
        -- a first receiver resets the last state sent
        spec.rmsLastSync = nil
    end
    -- the price joins the first stream, the players already here told once it moved
    if not spec.isUntracked then
        RealisticMechanicalSystems.updateResalePrice(self)
    end
    spec.rmsPendingByConnection[connection] = 0

    if streamWriteBool(streamId, spec.playerExclusion ~= nil) then
        streamWriteBool(streamId, spec.playerExclusion)
    end
    streamWriteBool(streamId, spec.isUntracked)
    writeFaultMemory(self, spec, streamId)
    if spec.isUntracked then return end

    -- state
    streamWriteString(streamId, spec.currentState)

    -- service context
    writeServiceContext(spec, streamId)

    -- telemetry
    streamWriteFloat32(streamId, spec.workedMs)
    streamWriteFloat32(streamId, spec._fuelUsageRaw)
    streamWriteFloat32(streamId, spec.engineWorkShare)
    streamWriteFloat32(streamId, spec.motorDemand)
    writeDerate(spec, streamId)

    -- thermal state
    writeThermalState(self, spec, streamId)

    -- electrical state
    writeElectricalState(spec, streamId)

    -- field care
    writeFieldcareState(self, spec, streamId)
    streamWriteBool(streamId, spec.fieldInspectionSoundActive)

    -- wear
    writeWearState(spec, streamId)
    streamWriteBool(streamId, spec.isHeaderSlipping)
    streamWriteBool(streamId, spec.isPtoShaftBent)

    -- breakdowns
    streamWriteString(streamId, RMS_Utils.faultsToText(spec.machineFaults))
    streamWriteString(streamId, RMS_Utils.numbersToText(spec.preventiveParts))
    streamWriteString(streamId, RealisticMechanicalSystems.getSeenBreakdownsText(spec))

    -- service progress
    streamWriteInt32(streamId, spec.serviceStepsDone)
    streamWriteFloat32(streamId, RealisticMechanicalSystems.toFiniteNumber(spec.serviceWorkTime, 0, 0))
    streamWriteFloat32(streamId, RealisticMechanicalSystems.toFiniteNumber(spec.serviceWorkDone, 0, 0))

    -- maintenance log
    local logCount = #spec.serviceRecords
    streamWriteUInt16(streamId, logCount)
    for i = 1, logCount do
        local entry = spec.serviceRecords[i]
        streamWriteString(streamId, RMS_Utils.serializeMaintenanceLogEntry(entry))
    end

    -- drivetrain
    RMS_Drivetrain.writeStreamState(self, streamId)

    -- exhaust deposits
    streamWriteFloat32(streamId, spec.fuelReading.wetStackingLevel)
    streamWriteFloat32(streamId, spec.fuelReading.particulateFilterLevel)
    streamWriteFloat32(streamId, spec.fuelReading.particulateFilterAsh)
    streamWriteBool(streamId, spec.fuelReading.isParticulateFilterRegenerating)
    streamWriteFloat32(streamId, spec.fuelReading.particulateFilterRegenerationMs)
    streamWriteBool(streamId, spec.fuelReading.isForcedRegeneration)

    -- resale price
    writeResalePrice(streamId, spec.networkResaleValue)

    -- the game sends its odometer only with a cruise control
    streamWriteFloat32(streamId, (RMS_Utils.getOdometerKilometers(self) or 0) - spec.tripStartKilometers)
    writeTripFuel(spec, streamId)
end

---Reads the choice of the players to leave a machine out, none when they made no choice
-- @param integer streamId stream id
-- @return boolean? isExcluded choice of the players
local function readPlayerChoice(streamId)
    if streamReadBool(streamId) then
        return streamReadBool(streamId)
    end
    return nil
end

---
function RealisticMechanicalSystems:onReadStream(streamId, connection)
    local spec = self.spec_RealisticMechanicalSystems
    spec.playerExclusion = readPlayerChoice(streamId)
    spec.isUntracked = streamReadBool(streamId)
    readFaultMemory(spec, streamId)
    if spec.isUntracked then
        return
    end

    -- state
    spec.currentState = streamReadString(streamId)

    -- service context
    readServiceContext(spec, streamId)

    -- telemetry
    spec.workedMs = streamReadFloat32(streamId)
    local syncFuelRaw = streamReadFloat32(streamId)
    spec._fuelUsageRaw = syncFuelRaw
    spec.engineWorkShare = streamReadFloat32(streamId)
    spec.motorDemand = streamReadFloat32(streamId)
    readDerate(spec, streamId)
    self.spec_motorized.lastFuelUsage = syncFuelRaw

    -- thermal state
    RMS_Thermal.setEngineTemperature(self, streamReadFloat32(streamId))
    spec.rawGearboxOilTemp = streamReadFloat32(streamId)
    spec.gearboxOilTemp = spec.rawGearboxOilTemp
    readOptionalThermalState(spec, streamId, true)

    readElectricalState(spec, streamId)

    -- field care
    readFieldcareState(self, spec, streamId, false)
    spec.fieldInspectionSoundActive = streamReadBool(streamId)
    if spec.fieldInspectionSoundActive then
        self:raiseActive()
    end

    -- wear
    readWearState(spec, streamId)
    spec.isHeaderSlipping = streamReadBool(streamId)
    spec.isPtoShaftBent = streamReadBool(streamId)

    -- breakdowns
    spec.machineFaults = RMS_Utils.faultsFromText(streamReadString(streamId))
    spec.preventiveParts = RMS_Utils.numbersFromText(streamReadString(streamId))
    spec.seenBreakdowns = RealisticMechanicalSystems.readSeenBreakdowns(streamReadString(streamId))

    -- service progress
    spec.serviceStepsDone = streamReadInt32(streamId)
    spec.serviceWorkTime = streamReadFloat32(streamId)
    spec.serviceWorkDone = streamReadFloat32(streamId)
    spec.serviceStepTime = RMS_Thermal.getWorldTimeMS()

    -- maintenance log
    local logCount = streamReadUInt16(streamId)
    spec.serviceRecords = {}
    for i = 1, logCount do
        table.insert(spec.serviceRecords, RMS_Utils.deserializeMaintenanceLogEntry(streamReadString(streamId)))
    end

    -- drivetrain
    RMS_Drivetrain.readStreamState(self, streamId, true)

    -- exhaust deposits
    spec.fuelReading.wetStackingLevel = streamReadFloat32(streamId)
    spec.fuelReading.particulateFilterLevel = streamReadFloat32(streamId)
    spec.fuelReading.particulateFilterAsh = streamReadFloat32(streamId)
    spec.fuelReading.isParticulateFilterRegenerating = streamReadBool(streamId)
    spec.fuelReading.particulateFilterRegenerationMs = streamReadFloat32(streamId)
    spec.fuelReading.isForcedRegeneration = streamReadBool(streamId)

    -- resale price
    readResalePrice(self, streamId)

    -- trip meter
    spec.tripStartKilometers = (RMS_Utils.getOdometerKilometers(self) or 0) - streamReadFloat32(streamId)
    readTripFuel(spec, streamId)

    self:updateFaultEffects(true)
    if spec.isElectricMachine then
        RMS_ElectricDrive.applyBatteryCapacity(self)
    end

    -- parked vehicles do not update on join
    RealisticMechanicalSystems.trackMachine(self)
end

---
function RealisticMechanicalSystems:onWriteUpdateStream(streamId, connection, dirtyMask)
    local spec = self.spec_RealisticMechanicalSystems

    if not connection:getIsServer() then
        local pending = spec.rmsPendingByConnection[connection] or 0
        spec.rmsPendingByConnection[connection] = 0
        if pending ~= 0 then
            rememberSentGroups(self, connection, pending)
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.STATE) ~= 0) then
            streamWriteString(streamId, spec.currentState)
            VehiclePropertyState.writeStream(streamId, self.propertyState)
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.SERVICE_CONTEXT) ~= 0) then
            writeServiceContext(spec, streamId)
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.TELEMETRY) ~= 0) then
            streamWriteFloat32(streamId, spec.workedMs)
            streamWriteFloat32(streamId, spec._fuelUsageRaw)
            streamWriteFloat32(streamId, spec.engineWorkShare)
            streamWriteFloat32(streamId, spec.motorDemand)
            writeDerate(spec, streamId)
            streamWriteFloat32(streamId, RealisticMechanicalSystems.toFiniteNumber(spec.drivenWheelSlip, 0, 0, 1))
            streamWriteFloat32(streamId, spec.fuelReading.wetStackingLevel)
            streamWriteFloat32(streamId, spec.fuelReading.particulateFilterLevel)
            streamWriteFloat32(streamId, spec.fuelReading.particulateFilterAsh)
            streamWriteBool(streamId, spec.fuelReading.isParticulateFilterRegenerating)
            streamWriteFloat32(streamId, spec.fuelReading.particulateFilterRegenerationMs)
            streamWriteBool(streamId, spec.fuelReading.isForcedRegeneration)
            writeTripFuel(spec, streamId)
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.THERMAL) ~= 0) then
            writeThermalState(self, spec, streamId)
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.ELECTRICAL) ~= 0) then
            writeElectricalState(spec, streamId)
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.FIELDCARE) ~= 0) then
            writeFieldcareState(self, spec, streamId)
            streamWriteBool(streamId, spec.fieldInspectionSoundActive)
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.WEAR) ~= 0) then
            writeWearState(spec, streamId)
            streamWriteBool(streamId, spec.isHeaderSlipping)
            streamWriteBool(streamId, spec.isPtoShaftBent)
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.BREAKDOWNS) ~= 0) then
            streamWriteString(streamId, RMS_Utils.faultsToText(spec.machineFaults))
            streamWriteString(streamId, RMS_Utils.numbersToText(spec.preventiveParts))
            streamWriteString(streamId, RealisticMechanicalSystems.getSeenBreakdownsText(spec))
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.SERVICE_PROGRESS) ~= 0) then
            streamWriteInt32(streamId, spec.serviceStepsDone)
            streamWriteFloat32(streamId, RealisticMechanicalSystems.toFiniteNumber(spec.serviceWorkTime, 0, 0))
            streamWriteFloat32(streamId, RealisticMechanicalSystems.toFiniteNumber(spec.serviceWorkDone, 0, 0))
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.DRIVETRAIN) ~= 0) then
            RMS_Drivetrain.writeStreamState(self, streamId)
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.RESALE) ~= 0) then
            writeResalePrice(streamId, spec.networkResaleValue or RMS_Utils.getMarketValue(self))
        end

        if streamWriteBool(streamId, bit32.band(pending, RealisticMechanicalSystems.SYNC_GROUP.FAULT_MEMORY) ~= 0) then
            writeFaultMemory(self, spec, streamId)
        end
    end
end

---
function RealisticMechanicalSystems:onReadUpdateStream(streamId, timestamp, connection)
    local spec = self.spec_RealisticMechanicalSystems

    if connection:getIsServer() then
        -- state
        if streamReadBool(streamId) then
            local previousState = spec.currentState
            spec.currentState = streamReadString(streamId)
            self.propertyState = VehiclePropertyState.readStream(streamId)
            if spec.currentState ~= previousState then
                g_messageCenter:publish(MessageType.RMS_VEHICLE_SERVICE_CHANGED, self)
            end
        end

        -- service context
        if streamReadBool(streamId) then
            readServiceContext(spec, streamId)
            RMS_Bodywork.syncPreview(self)
        end

        -- telemetry
        if streamReadBool(streamId) then
            spec.workedMs = streamReadFloat32(streamId)
            spec._fuelUsageRaw = streamReadFloat32(streamId)
            spec.engineWorkShare = streamReadFloat32(streamId)
            spec.motorDemand = streamReadFloat32(streamId)
            readDerate(spec, streamId)
            spec.drivenWheelSlip = streamReadFloat32(streamId)
            spec.fuelReading.wetStackingLevel = streamReadFloat32(streamId)
            spec.fuelReading.particulateFilterLevel = streamReadFloat32(streamId)
            spec.fuelReading.particulateFilterAsh = streamReadFloat32(streamId)
            spec.fuelReading.isParticulateFilterRegenerating = streamReadBool(streamId)
            spec.fuelReading.particulateFilterRegenerationMs = streamReadFloat32(streamId)
            spec.fuelReading.isForcedRegeneration = streamReadBool(streamId)
            readTripFuel(spec, streamId)
        end

        -- thermal state
        if streamReadBool(streamId) then
            RMS_Thermal.setEngineTemperature(self, streamReadFloat32(streamId))
            spec.rawGearboxOilTemp = streamReadFloat32(streamId)
            readOptionalThermalState(spec, streamId, false)
        end

        if streamReadBool(streamId) then
            local wasIsolated = spec.batteryIsolated
            readElectricalState(spec, streamId)
            if spec.batteryIsolated ~= wasIsolated then
                RMS_Electrical.playBatteryIsolatorSound(self)
            end
        end

        -- field care
        if streamReadBool(streamId) then
            readFieldcareState(self, spec, streamId, true)
            local wasInspected = spec.fieldInspectionSoundActive
            spec.fieldInspectionSoundActive = streamReadBool(streamId)
            if spec.fieldInspectionSoundActive ~= wasInspected then
                self:raiseActive()
            end
        end

        -- wear
        if streamReadBool(streamId) then
            readWearState(spec, streamId)
            spec.isHeaderSlipping = streamReadBool(streamId)
            spec.isPtoShaftBent = streamReadBool(streamId)
        end

        -- breakdowns
        if streamReadBool(streamId) then
            spec.machineFaults = RMS_Utils.faultsFromText(streamReadString(streamId))
            spec.preventiveParts = RMS_Utils.numbersFromText(streamReadString(streamId))
            spec.seenBreakdowns = RealisticMechanicalSystems.readSeenBreakdowns(streamReadString(streamId))
            self:updateFaultEffects()
        end

        -- service progress
        if streamReadBool(streamId) then
            spec.serviceStepsDone = streamReadInt32(streamId)
            spec.serviceWorkTime = streamReadFloat32(streamId)
            spec.serviceWorkDone = streamReadFloat32(streamId)
            spec.serviceStepTime = RMS_Thermal.getWorldTimeMS()
        end

        -- drivetrain
        if streamReadBool(streamId) then
            RMS_Drivetrain.readStreamState(self, streamId)
        end

        -- resale price
        if streamReadBool(streamId) then
            readResalePrice(self, streamId)
        end

        if streamReadBool(streamId) then
            readFaultMemory(spec, streamId)
        end
    end
end
