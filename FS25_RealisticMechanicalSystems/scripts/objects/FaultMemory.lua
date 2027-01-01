-- Copyright © 2026 Squallqt. All rights reserved.

---Stores the fault codes recorded by the controllers of a machine
RMS_FaultMemory = {}

local ECUS = RMS_Config.DIAGNOSTIC.ECUS
local ECU_ORDER = {}
for index, ecu in ipairs(ECUS) do
    ECU_ORDER[ecu] = index
end

local MAX_COUNT = 126
local SPN_BITS = 19
local FMI_BITS = 5
local MAX_FLOAT32 = 3.4028234663852886e38

---
local function getKey(ecu, spn, fmi)
    return string.format("%s %d %d", ecu, spn, fmi)
end

---
local function markDirty(vehicle)
    RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.FAULT_MEMORY)
end

---
local function captureFreeze(vehicle, spec)
    local env = g_currentMission.environment
    return {
        year = env.currentYear,
        period = env.currentPeriod,
        day = env.currentDayInPeriod,
        minute = env.currentHour * 60 + env.currentMinute,
        hours = RMS_Utils.getHourMeter(vehicle),
        rpm = math.floor(RMS_DiagnosticTool.getEngineSpeed(vehicle) + 0.5),
        load = math.floor(RMS_DiagnosticTool.getEngineLoad(vehicle) * 100 + 0.5),
        coolant = spec.coolantTemp,
        speed = vehicle:getLastSpeed(),
        oilPressure = RMS_DiagnosticTool.getOilPressure(vehicle),
        battery = spec.isElectricMachine and spec.tractionBatteryTempC or nil
    }
end

---
local function isInRange(value, minimum, maximum)
    return value ~= nil and value >= minimum and value <= maximum
end

---
local function isIntegerInRange(value, minimum, maximum)
    return isInRange(value, minimum, maximum) and value % 1 == 0
end

---
local function cleanFreeze(freeze)
    if isIntegerInRange(freeze.year, 1, 4294967295)
        and isIntegerInRange(freeze.period, 1, Environment.PERIODS_IN_YEAR)
        and isIntegerInRange(freeze.day, 1, Environment.MAX_DAYS_PER_PERIOD)
        and isIntegerInRange(freeze.minute, 0, 1439)
        and isInRange(freeze.hours, 0, MAX_FLOAT32)
        and isIntegerInRange(freeze.rpm, 0, 65535)
        and isIntegerInRange(freeze.load, 0, 100)
        and isInRange(freeze.coolant, -273.15, MAX_FLOAT32)
        and isInRange(freeze.speed, 0, MAX_FLOAT32)
        and (freeze.oilPressure == nil or isInRange(freeze.oilPressure, 0, MAX_FLOAT32))
        and (freeze.battery == nil or isInRange(freeze.battery, -273.15, MAX_FLOAT32)) then
        return freeze
    end
    return nil
end

---Records the codes currently reported by the controllers on the server
-- @param table vehicle machine
-- @param boolean? isWorkshop true for a workshop, which reads the controllers without current too
function RMS_FaultMemory.update(vehicle, isWorkshop)
    if not vehicle.isServer or not RMS_DiagnosticTool.getHasControllers(vehicle) then
        return
    end
    local codes = RMS_DiagnosticTool.readFaultCodes(vehicle, isWorkshop)
    if codes == nil then
        return
    end

    local spec = vehicle.spec_RealisticMechanicalSystems
    local memory = spec.faultMemory
    local seen = {}
    local changed = false
    -- without current, a workshop reclassifies the stored codes and stores none
    local mayStore = not isWorkshop or RMS_DiagnosticTool.getIsPowered(vehicle)
    for _, code in ipairs(codes) do
        local key = code.spn ~= nil and getKey(code.ecu, code.spn, code.fmi) or nil
        local entry = key ~= nil and memory ~= nil and memory[key] or nil
        if key ~= nil then
            seen[key] = true
        end
        if key ~= nil and entry == nil and mayStore then
            if memory == nil then
                memory = {}
                spec.faultMemory = memory
            end
            memory[key] = {
                ecu = code.ecu, spn = code.spn, fmi = code.fmi, faultId = code.faultId,
                isCritical = code.isCritical, isActive = true, count = 1,
                freeze = captureFreeze(vehicle, spec)
            }
            changed = true
        elseif entry ~= nil and (not entry.isActive or entry.faultId ~= code.faultId or entry.isCritical ~= code.isCritical) then
            if not entry.isActive then
                entry.count = math.min(entry.count + 1, MAX_COUNT)
                entry.isActive = true
                entry.freeze = captureFreeze(vehicle, spec)
            end
            entry.faultId = code.faultId
            entry.isCritical = code.isCritical
            changed = true
        end
    end

    if memory ~= nil then
        for key, entry in pairs(memory) do
            if entry.isActive and not seen[key] then
                entry.isActive = false
                changed = true
            end
        end
    end
    if changed then
        markDirty(vehicle)
    end
end

---Tells whether the controllers of a machine store any code
-- @param table vehicle machine
-- @return boolean hasEntries true when a code is stored
function RMS_FaultMemory.hasEntries(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.faultMemory ~= nil
end

---Returns the stored faults in controller, SPN and FMI order
-- @param table vehicle machine
-- @return table entries ordered fault entries
function RMS_FaultMemory.getEntries(vehicle)
    local entries = {}
    local memory = vehicle.spec_RealisticMechanicalSystems.faultMemory
    if memory ~= nil then
        for _, entry in pairs(memory) do
            table.insert(entries, entry)
        end
        table.sort(entries, function(a, b)
            if a.ecu ~= b.ecu then
                return ECU_ORDER[a.ecu] < ECU_ORDER[b.ecu]
            end
            if a.spn ~= b.spn then
                return a.spn < b.spn
            end
            return a.fmi < b.fmi
        end)
    end
    return entries
end

---Clears inactive faults from the requested controllers on the server
-- @param table vehicle machine
-- @param string? ecu controller, nil for all
-- @return integer count number cleared
function RMS_FaultMemory.clearInactive(vehicle, ecu)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local memory = spec.faultMemory
    if not vehicle.isServer or memory == nil then
        return 0
    end
    -- the kept codes go into a new memory, which tells its readers the memory changed
    local count, kept = 0, {}
    for key, entry in pairs(memory) do
        if not entry.isActive and (ecu == nil or entry.ecu == ecu) then
            count = count + 1
        else
            kept[key] = entry
        end
    end
    if count > 0 then
        spec.faultMemory = next(kept) ~= nil and kept or nil
        markDirty(vehicle)
        RMS_DiagnosticTool.forgetClearedCodes(vehicle)
    end
    return count
end

---Forgets the codes of a machine without controllers, on the server
-- @param table vehicle machine
function RMS_FaultMemory.dropWithoutControllers(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec.faultMemory ~= nil and not RMS_DiagnosticTool.getHasControllers(vehicle) then
        spec.faultMemory = nil
        markDirty(vehicle)
    end
end

---Forgets the AdBlue codes of a machine without AdBlue, on the server
-- @param table vehicle machine
function RMS_FaultMemory.dropWithoutAdBlue(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec.faultMemory == nil or RMS_Fluids.getTankFillUnitIndex(vehicle, "adBlue") ~= nil then
        return
    end
    local hasDropped, kept = false, {}
    for key, entry in pairs(spec.faultMemory) do
        local definition = RMS_Breakdowns.DEFINITIONS[entry.faultId]
        if entry.faultId == RMS_AdBlue.FAULT_ID or definition ~= nil and definition.isAdBlueFault then
            hasDropped = true
        else
            kept[key] = entry
        end
    end
    if hasDropped then
        spec.faultMemory = next(kept) ~= nil and kept or nil
        markDirty(vehicle)
    end
end

---Formats the memory for the vehicle's savegame
-- @param table vehicle machine
-- @return string text stored faults
function RMS_FaultMemory.serialize(vehicle)
    local rows = {}
    for index, entry in ipairs(RMS_FaultMemory.getEntries(vehicle)) do
        local row = string.format("%s %d.%02d %s %s %s %d |", entry.ecu, entry.spn, entry.fmi, entry.faultId,
            entry.isCritical and "critical" or "warning", entry.isActive and "active" or "inactive", entry.count)
        local freeze = entry.freeze
        if freeze ~= nil then
            row = row .. string.format(" %d %d %d %d %.17g %d %d %.17g %.17g",
                freeze.year, freeze.period, freeze.day, freeze.minute, freeze.hours,
                freeze.rpm, freeze.load, freeze.coolant, freeze.speed)
            if freeze.oilPressure ~= nil then
                row = row .. string.format(" oilPressure=%.17g", freeze.oilPressure)
            end
            if freeze.battery ~= nil then
                row = row .. string.format(" battery=%.17g", freeze.battery)
            end
        end
        rows[index] = row
    end
    return table.concat(rows, "; ")
end

---
local function readSavedFreeze(text)
    local year, period, day, minute, hours, rpm, load, coolant, speed, extra = text:match(
        "^%s*(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)(.*)$")
    if year == nil then
        return nil
    end
    local readings = {}
    for token in extra:gmatch("%S+") do
        local name, value = token:match("^(%a+)=(%S+)$")
        if name ~= "oilPressure" and name ~= "battery" or tonumber(value) == nil then
            return nil
        end
        readings[name] = tonumber(value)
    end
    return cleanFreeze({
        year = tonumber(year), period = tonumber(period), day = tonumber(day), minute = tonumber(minute),
        hours = tonumber(hours), rpm = tonumber(rpm), load = tonumber(load), coolant = tonumber(coolant),
        speed = tonumber(speed), oilPressure = readings.oilPressure, battery = readings.battery
    })
end

---Reads and cleans the faults stored in the savegame
-- @param string text saved faults
-- @return table? memory entries keyed by code, nil when empty
function RMS_FaultMemory.deserialize(text)
    local memory = {}
    for row in text:gmatch("[^;]+") do
        local ecu, spn, fmi, id, severity, state, count, freeze = row:match(
            "^%s*([%w_]+) (%d+)%.(%d+) ([%w_]+) (%a+) (%a+) (%d+) |(.*)$")
        spn, fmi, count = tonumber(spn), tonumber(fmi), tonumber(count)
        if ecu ~= nil and ECU_ORDER[ecu] ~= nil and RMS_Config.DIAGNOSTIC.FAULT_CODES[id] ~= nil
            and spn < 2 ^ SPN_BITS and fmi < 2 ^ FMI_BITS and count >= 1 and count <= MAX_COUNT
            and (severity == "critical" or severity == "warning") and (state == "active" or state == "inactive") then
            memory[getKey(ecu, spn, fmi)] = {
                ecu = ecu, spn = spn, fmi = fmi, faultId = id,
                isCritical = severity == "critical", isActive = state == "active", count = count,
                freeze = readSavedFreeze(freeze)
            }
        end
    end
    if next(memory) ~= nil then
        return memory
    end
    return nil
end

---
local function writeFreezeStream(streamId, freeze)
    if streamWriteBool(streamId, freeze ~= nil) then
        streamWriteUInt32(streamId, freeze.year)
        streamWriteUIntN(streamId, freeze.period, 4)
        streamWriteUIntN(streamId, freeze.day, 5)
        streamWriteUIntN(streamId, freeze.minute, 11)
        streamWriteFloat32(streamId, freeze.hours)
        streamWriteUInt16(streamId, freeze.rpm)
        streamWriteUIntN(streamId, freeze.load, 7)
        streamWriteFloat32(streamId, freeze.coolant)
        streamWriteFloat32(streamId, freeze.speed)
        if streamWriteBool(streamId, freeze.oilPressure ~= nil) then
            streamWriteFloat32(streamId, freeze.oilPressure)
        end
        if streamWriteBool(streamId, freeze.battery ~= nil) then
            streamWriteFloat32(streamId, freeze.battery)
        end
    end
end

---Writes a populated memory to the vehicle stream
-- @param table vehicle machine
-- @param integer streamId stream id
function RMS_FaultMemory.writeStream(vehicle, streamId)
    local entries = RMS_FaultMemory.getEntries(vehicle)
    streamWriteUInt32(streamId, #entries)
    for _, entry in ipairs(entries) do
        streamWriteUInt8(streamId, ECU_ORDER[entry.ecu])
        streamWriteUIntN(streamId, entry.spn, SPN_BITS)
        streamWriteUIntN(streamId, entry.fmi, FMI_BITS)
        streamWriteString(streamId, entry.faultId)
        streamWriteBool(streamId, entry.isCritical)
        streamWriteBool(streamId, entry.isActive)
        streamWriteUIntN(streamId, entry.count, 7)
        writeFreezeStream(streamId, entry.freeze)
    end
end

---
local function readFreezeStream(streamId)
    if not streamReadBool(streamId) then
        return nil
    end
    return cleanFreeze({
        year = streamReadUInt32(streamId),
        period = streamReadUIntN(streamId, 4),
        day = streamReadUIntN(streamId, 5),
        minute = streamReadUIntN(streamId, 11),
        hours = streamReadFloat32(streamId),
        rpm = streamReadUInt16(streamId),
        load = streamReadUIntN(streamId, 7),
        coolant = streamReadFloat32(streamId),
        speed = streamReadFloat32(streamId),
        oilPressure = streamReadBool(streamId) and streamReadFloat32(streamId) or nil,
        battery = streamReadBool(streamId) and streamReadFloat32(streamId) or nil
    })
end

---Reads a populated memory from the server
-- @param integer streamId stream id
-- @return table memory entries keyed by code
function RMS_FaultMemory.readStream(streamId)
    local memory = {}
    for _ = 1, streamReadUInt32(streamId) do
        local ecu = ECUS[streamReadUInt8(streamId)]
        local spn = streamReadUIntN(streamId, SPN_BITS)
        local fmi = streamReadUIntN(streamId, FMI_BITS)
        memory[getKey(ecu, spn, fmi)] = {
            ecu = ecu, spn = spn, fmi = fmi, faultId = streamReadString(streamId),
            isCritical = streamReadBool(streamId), isActive = streamReadBool(streamId), count = streamReadUIntN(streamId, 7),
            freeze = readFreezeStream(streamId)
        }
    end
    return memory
end
