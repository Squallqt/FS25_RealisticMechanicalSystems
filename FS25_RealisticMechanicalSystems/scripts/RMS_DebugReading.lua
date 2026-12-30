-- Copyright © 2026 Squallqt. All rights reserved.

---Debug reading of a vehicle: built on the server, sent to the debug window
RMS_DebugReading = {}

local SEP = "  ·  "
local THIN_WINTER_GRADE = 10
local MIN_SHOWN_SHARE = 0.005
local MIN_SHOWN_LEAN = math.tan(math.rad(0.5))

local SYSTEMS = {
    {key = "engine", name = "Engine", electricName = "Electric motor", electricWord = "electric motor"},
    {key = "transmission", name = "Transmission", word = "transmission"},
    {key = "hydraulics", name = "Hydraulics", word = "hydraulic"},
    {key = "cooling", name = "Cooling"},
    {key = "electrical", name = "Electrical"},
    {key = "chassis", name = "Chassis"},
    {key = "fuel", name = "Fuel", electricName = "Traction battery", word = "fuel"},
    {key = "pto", name = "PTO", word = "pto"},
    {key = "harvest", name = "Harvest", word = "harvest"}
}

RMS_DebugReading.GROUPS = {"Electrical", "Starting", "Fluids", "Exhaust", "Traction battery", "Engine and heat", "Filters and dirt", "Drive",
    "Around", "Work", "Service", "Warranty"}

RMS_DebugReading.ROW = {ITEMS = 1, CHART = 2, GAUGES = 3, CLOCK = 4, TABLE = 5}
local ROW = RMS_DebugReading.ROW

RMS_DebugReading.TONE = {NONE = 0, ALERT = 1, CRITICAL = 2, COLD = 3}
local TONE = RMS_DebugReading.TONE
RMS_DebugReading.STATE = {IDLE = 0, RUNNING = 1, ALERT = 2, CRITICAL = 3}
local STATE = RMS_DebugReading.STATE

RMS_DebugReading.LAMP = {RED = 1, AMBER = 2, BLUE = 3, GREEN = 4}

local ACRONYMS = {cvt = "CVT", ecu = "ECU", nox = "NOx", adblue = "AdBlue", hv = "HV", dcdc = "DC/DC", pto = "PTO", ["4wd"] = "4WD"}

---Returns a number rounded, its thousands grouped by commas
-- @param float value number
-- @return string text grouped number
local function grouped(value)
    local text = tostring(math.floor(value + 0.5))
    while true do
        local replaced, count = text:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        text = replaced
        if count == 0 then
            return text
        end
    end
end

---Returns a share as a whole percentage
-- @param float value share, 0 to 1
-- @return string text percentage
local function pct(value)
    return string.format("%d %%", math.floor(value * 100 + 0.5))
end

---Returns yes or no
-- @param any value truth value
-- @return string text "yes" or "no"
local function yesNo(value)
    return value and "yes" or "no"
end

---Returns the words of a text key, its prefixes left out
-- @param string key text key
-- @return string text words of the key
local function plainKey(key)
    local words = tostring(key):gsub("^rms_machine_", ""):gsub("^%a+_types?_", ""):gsub("^%a+_", "")
    return (words:gsub("_", " "))
end

---Returns a heat flow in deg C per minute from deg C per ms, never -0.0
-- @param float value heat flow (deg C per ms)
-- @return float flow heat flow (deg C per minute)
local function perMinute(value)
    local rounded = math.floor((value or 0) * 600 + 0.5) / 10
    return rounded == 0 and 0 or rounded
end

---Returns a temperature text, no reading before the first one
-- @param float value temperature (deg C), -99 before the first reading
-- @return string text temperature
local function temperature(value)
    return value == -99 and "no reading yet" or string.format("%.1f °C", value)
end

---Returns the power to mass text of a braking basis
-- @param float ratio power to mass (hp per tonne)
-- @param string basis "gcw" for the whole train, else the towed mass
-- @return string text power to mass
local function getPowerToMass(ratio, basis)
    return string.format("%.1f hp per tonne %s", ratio, basis == "gcw" and "in all" or "towed")
end

---Returns an item of a row
-- @param string label label
-- @param any value value
-- @param boolean? isAlert true when something is wrong there
-- @return table item item of a row
local function item(label, value, isAlert)
    return {label = label, value = value, tone = isAlert and TONE.ALERT or TONE.NONE}
end

---Returns the item of a temperature
-- @param float value temperature (deg C), -99 before the first reading
-- @param boolean isHot true past its warning
-- @param float? coldLimit temperature under which it wears cold (deg C)
-- @return table item item of a row
local function temperatureItem(value, isHot, coldLimit)
    local entry = item("temperature", temperature(value), isHot)
    if not isHot and value ~= -99 and value < (coldLimit or -math.huge) then
        entry.tone = TONE.COLD
    end
    return entry
end

---Returns a row of items
-- @param string label label of the row
-- @param table items items of the row
-- @return table row row of items
local function itemsRow(label, items)
    return {label = label, kind = ROW.ITEMS, items = items}
end

---Returns the name of the current weather
-- @return string name weather, lower case
local function getWeatherName()
    return WeatherType.getName(RMS_Main.weatherNow):lower()
end

---Returns the temperature of the oil the hydraulics run on
-- @param table spec RMS specialization of the vehicle
-- @return float temperature temperature (deg C)
local function getHydraulicOilTemperature(spec)
    if RMS_Thermal.getHasSeparateHydraulicCircuit(spec) then
        return spec.rawHydraulicTemperature
    end
    return spec.rawGearboxOilTemp
end

local PTO_CLUTCH_SLIPS = { { side = "rear", effectKey = "PTO_CLUTCH_SLIP_SYMPTOM" },
    { side = "front", effectKey = "FRONT_PTO_CLUTCH_SLIP_SYMPTOM" } }

---Returns what a worn PTO clutch still holds against what its side asks, both of the PTO capacity of the engine
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table clutch side and slip effect of the clutch
-- @param table effect slip effect
-- @return string text reading
local function getPtoClutchHold(vehicle, spec, clutch, effect)
    if RMS_Utils.getHasElectricPtoEngagement(vehicle) then
        return "engaged electrically, drops out instead of slipping"
    end
    local asked = RMS_Utils.getPtoNativeCapacityData(vehicle, spec.ptoSides[clutch.side].demandTorque)
    local slipMs = RMS_Breakdowns.getEffectState(vehicle, clutch.effectKey).timer
    return string.format("holds %s, asked %s, slipping %.1f of %.0f s", pct(1 - effect.value), pct(asked), slipMs / 1000,
        RMS_Config.SYSTEMS.PTO.CLUTCH_SLIP_STALL_MS / 1000)
end

---Returns the engagements each PTO clutch took since it was fitted
-- @param table spec RMS specialization of the vehicle
-- @return string text engagements
local function getPtoEngagements(spec)
    local text = string.format("%d rear", spec.ptoSides.rear.engagementCount)
    if spec.partWear[RealisticMechanicalSystems.PTO_CLUTCHES.front] ~= nil then
        text = string.format("%s, %d front", text, spec.ptoSides.front.engagementCount)
    end
    return text .. " since fitted"
end

-- alias={name, short name, measure(factors, spec, vehicle, system)}
local CAUSES = {
    sf = {"Service overdue", "service", function(_, _, vehicle, systemId) return string.format("service %.2f intervals",
        RealisticMechanicalSystems.getSystemServiceIntervals(vehicle, systemId)) end},
    mlf = {"Engine load", "load", function(f) return pct(f.engineWorkShare) .. " load" end},
    cmf = {"Cold engine worked", "cold", function(f) return string.format("%.0f °C engine", f.coolantTemp) end},
    hmf = {"Engine overheating", "overheating", function(f) return string.format("%.0f °C engine", f.coolantTemp) end},
    pof = {"Pull overload", "pull", function(f) return pct(f.driveTorqueRatio) .. " of rated torque" end},
    lf = {"Lugging", "lugging", function(_, _, vehicle) return string.format("%.0f rpm", RMS_Utils.getMotorRpm(vehicle)) end},
    dwf = {"Driveline windup", "windup", function(_, spec) return pct(spec.drivetrain.windupStress) .. " windup" end},
    ctf = {"Cold transmission oil", "cold oil", function(_, spec) return string.format("%.0f °C oil", spec.gearboxOilTemp) end},
    hotf = {"Hot transmission oil", "hot oil", function(_, spec) return string.format("%.0f °C oil", spec.gearboxOilTemp) end},
    hlf = {"Heavy lift", "heavy lift", function(_, spec) return string.format("lifting %.1f t", spec.raisingMass) end},
    vf = {"Vibration", "vibration", function(f) return string.format("bumps %.2f", f.vibrationSignal) end},
    cof = {"Cold hydraulic oil", "cold oil", function(_, spec) return string.format("%.0f °C oil", getHydraulicOilTemperature(spec)) end},
    hof = {"Hot hydraulic oil", "hot oil", function(_, spec) return string.format("%.0f °C oil", getHydraulicOilTemperature(spec)) end},
    hfbf = {"Hydraulic filter bypass", "filter bypass", function(_, spec) return "filter " .. pct(spec.hydraulicFilterClogging) end},
    tfbf = {"Gearbox filter bypass", "filter bypass", function(_, spec) return "filter " .. pct(spec.transmissionFilterClogging) end},
    ohf = {"Overheating", "overheating", function(_, spec) return string.format("%.0f °C engine", spec.coolantTemp) end},
    wef = {"Weather exposure", "weather", function() return "weather " .. getWeatherName() end},
    shf = {"Starter heat", "starter heat", function(_, spec) return string.format("%.0f K over rest", spec.starterHeatK) end},
    lubf = {"Greasing late", "greasing", function(_, spec) return pct(1 - spec.greaseShare) .. " of an interval late" end},
    slf = {"Steering load", "steering", function(f) return pct(f.steerTravelRate) .. " of the lock a second" end},
    tif = {"Impacts", "impacts", function(f) return string.format("%d %s", f.impactCount, f.impactCount == 1 and "impact" or "impacts") end},
    bmf = {"Braking mass", "braking", function(f) return getPowerToMass(f.brakedMassRatio, f.brakeMassBasis) end},
    pbf = {"Driving on the park brake", "park brake", function(_, _, vehicle) return string.format("%.1f km/h", vehicle:getLastSpeed()) end},
    fdf = {"Dirty fuel", "fuel dirt", function(f) return pct(f.fuelLevel) .. " fuel" end},
    ffbf = {"Fuel filter bypass", "filter bypass", function(_, spec) return "filter " .. pct(spec.fuelFilterClogging) end},
    cff = {"Cold fuel", "cold fuel", function(f) return string.format("%.0f °C fuel", f.tankTemperature) end},
    hpf = {"High injection pressure", "injection", function(f) return "fuel " .. pct(f.engineWorkShare) .. " of the stock full delivery" end},
    ddf = {"Deep discharge", "discharge", function(f) return pct(f.fuelLevel) .. " charge" end},
    bhf = {"Pack heat", "pack heat", function(_, spec) return string.format("%.0f °C pack", spec.tractionBatteryTempC) end},
    plf = {"PTO load", "PTO load", function(_, spec) return pct(spec.ptoUtilization) .. " wear load" end},
    pef = {"PTO engagements", "engagements", function(_, spec) return getPtoEngagements(spec) end},
    prf = {"PTO shaft angle", "shaft angle", function(_, spec)
        local warning = spec.isPtoShaftBent and ", too bent" or ""
        if spec.frontPtoShaftAngle / spec.frontPtoShaftLimit > spec.ptoShaftAngle / spec.ptoShaftLimit then
            return string.format("front joint %.0f of %.0f deg%s", spec.frontPtoShaftAngle, spec.frontPtoShaftLimit, warning)
        end
        return string.format("rear joint %.0f of %.0f deg%s", spec.ptoShaftAngle, spec.ptoShaftLimit, warning) end},
    hef = {"Harvest overload", "overload", function(f) return "effort " .. pct(f.harvestEffort) end},
    hgf = {"Grain flow", "grain flow", function(f) return "flow " .. pct(f.harvestGrain) end},
    hsf = {"Chopper load", "chopper", function(f) return "load " .. pct(f.harvestChopper) end},
    hstf = {"Stones", "stones", function(f) return string.format("stone wear x%.2f", 1 + f.harvestStone) end},
    hrf = {"Rice", "rice", function() return "abrasive rice straw" end},
    hwf = {"Wet crop", "wet crop", function(f) return f.harvestSource == "rh" and "crop too damp" or "rain on the crop" end},
    hdef = {"Header starts", "header starts", function(_, spec)
        return string.format("%d starts", spec.headerDrive ~= nil and spec.headerDrive.starts or 0) end},
    hdlf = {"Header greasing late", "header greasing", function(f) return pct(f.headerGreasingLate or 0) .. " of an interval late" end}
}

local SOURCES = {"wear", "poor parts", "quick fix"}

---Returns the name of a part, the system word left out
-- @param string partId part or breakdown
-- @param string? systemWord word of the system to leave out
-- @return string name name of the part
function RMS_DebugReading.getPartName(partId, systemWord)
    local key = RMS_Breakdowns.DEFINITIONS[partId].part:gsub("^rms_fault_part_", "")
    if systemWord ~= nil then
        local prefix = systemWord:gsub(" ", "_") .. "_"
        if key:sub(1, #prefix) == prefix then
            key = key:sub(#prefix + 1)
        end
    end
    key = key:gsub("four_wd", "4wd")
    local words = {}
    for word in key:gmatch("[^_]+") do
        table.insert(words, ACRONYMS[word] or word)
    end
    local name = table.concat(words, " ")
    return name:sub(1, 1):upper() .. name:sub(2)
end

---Returns the name of a system, its electric name on an electric machine
-- @param table system system of the reading
-- @param boolean isElectric true on an electric machine
-- @return string name name of the system
local function getSystemName(system, isElectric)
    return isElectric and system.electricName or system.name
end

---Returns the gearbox of a machine as the breakdowns and the diagnostic tool tell it
-- @param table vehicle vehicle
-- @return string? gearbox gearbox, nil without gears
local function getGearbox(vehicle)
    local motor = vehicle:getMotor()
    if RMS_Utils.hasAddonGearbox(vehicle) or RMS_Utils.hasSteplessGearbox(vehicle) then
        return "CVT"
    elseif RMS_Utils.getIsPowershift(motor) then
        return "powershift"
    elseif motor.forwardGears ~= nil then
        return "stepped gearbox"
    end
    return nil
end

---Returns the year, family, gearbox and energy of a machine
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @return table kind words of the kind
local function getKind(vehicle, spec)
    local profile = RMS_Fluids.getProfileName(vehicle)
    local kind = {tostring(spec.year), profile:sub(1, 1) .. (profile:sub(2):lower():gsub("_", " "))}
    local gearbox = getGearbox(vehicle)
    if gearbox ~= nil and not spec.isElectricMachine then
        table.insert(kind, gearbox)
    end
    if spec.isElectricMachine then
        table.insert(kind, "electric")
    else
        local energy = vehicle.spec_motorized.consumersByFillTypeName.METHANE ~= nil and "methane"
            or spec.isDieselVehicle and "diesel" or "petrol"
        table.insert(kind, energy .. (spec.hasParticulateFilter and " Stage V" or ""))
    end
    return kind
end

---Returns the faults a machine had, quick fixes left out
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @return integer count number of faults
local function countFaults(vehicle, spec)
    local R = RealisticMechanicalSystems
    local count = 0
    for _, entry in ipairs(spec.serviceRecords) do
        if entry.type == R.STATUS.REPAIR or entry.type == R.STATUS.OVERHAUL then
            count = count + #entry.stateThen.faultsTreated
        end
    end
    for _, breakdown in pairs(vehicle:getMachineFaults()) do
        if breakdown.source ~= R.FAULT_ORIGINS.MAKESHIFT then
            count = count + 1
        end
    end
    return count
end

---Returns the power the torque curve gives at a speed
-- @param table motor motor of the vehicle
-- @param float rpm engine speed (rpm)
-- @return float power power (kW)
local function getCurvePower(motor, rpm)
    return motor:getTorqueCurveValue(rpm) * rpm * math.pi / 30
end

---Returns the power of the shop, the peak of the game's torque curve and, engine running, what the curve gives at its speed
-- @param table vehicle vehicle
-- @return string text power text
local function getPowerText(vehicle)
    local motor = vehicle:getMotor()
    local hp = RMS_Fluids.KW_TO_HP
    local text = string.format("shop %.0f hp" .. SEP .. "curve %.0f hp at %.0f rpm", RMS_Fluids.getEnginePower(vehicle),
        motor.peakMotorPower * hp, motor.peakMotorPowerRotSpeed * 30 / math.pi)
    if vehicle:getIsMotorStarted() then
        local rpm = motor:getLastRealMotorRpm()
        text = text .. SEP .. string.format("available now %.0f hp at %.0f rpm", getCurvePower(motor, rpm) * hp, rpm)
    end
    return text
end

---Returns the remap state text
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @return string text remap state
local function getRemapText(vehicle, spec)
    if not RMS_EngineRemap.getIsEligible(vehicle) and not RMS_EngineRemap.getIsRemapped(vehicle) then
        return RMS_Utils.getUsesEngineECUProfile(vehicle) and "not offered (not owned)" or "not offered (no engine control unit)"
    end
    local stockHp = RMS_EngineRemap.getStockPeaks(vehicle)
    local gain = RMS_EngineRemap.getGain(vehicle)
    if not RMS_EngineRemap.getIsRemapped(vehicle) then
        return string.format("stock %.0f hp" .. SEP .. "a remap would give %.0f hp (+%.0f %%)%s", stockHp, stockHp * (1 + gain), gain * 100,
            spec.warrantyVoided and SEP .. "warranty lost to an earlier remap" or "")
    end
    return string.format("remapped %.0f hp, stock %.0f hp (+%.0f %%)" .. SEP .. "at age %d months" .. SEP .. "free restore until age %d months",
        stockHp * (1 + gain), stockHp, gain * 100, spec.remapAge, RMS_EngineRemap.getFreeRestoreUntil(vehicle))
end

---Reads the name, kind, vitals and facts of a machine
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table reading reading being built
local function readHeader(vehicle, spec, reading)
    local R = RealisticMechanicalSystems
    reading.name = vehicle:getFullName()
    reading.kind = getKind(vehicle, spec)

    local lifeUsed = R.getRealOperatingHours(vehicle) / RMS_Config.MACHINE.LIFE_METER_HOURS
    local isTractor = string.find(RMS_Fluids.getVehicleCategory(vehicle), "^TRACTORS") ~= nil
    reading.vitals = {
        condition = pct(vehicle:getOverallCondition()),
        lifeUsed = pct(lifeUsed),
        reliability = string.format("%.2f", spec.reliability),
        faults = tostring(countFaults(vehicle, spec)),
        faultsNote = not isTractor and "" or spec.isElectricMachine and "an electric tractor sees about 10 in its life"
            or "a tractor sees about 16 in its life"
    }

    reading.facts = {
        {"Hour meter", string.format("%.1f h of play" .. SEP .. "= %s h of work", vehicle:getFormattedOperatingTime(),
            grouped(lifeUsed * RMS_Config.MACHINE.MACHINE_LIFE_HOURS))},
        {"Power", getPowerText(vehicle)},
        {"Remap", getRemapText(vehicle, spec)}
    }
end

---Reads the service clocks, greasing, build and report
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table groups groups of the machine view by title
local function readService(vehicle, spec, groups)
    local R = RealisticMechanicalSystems
    local rows = {}
    local names = {engine = "Engine oil", transmission = "Transmission", hydraulic = "Hydraulic", coolant = "Coolant"}
    for _, clock in ipairs(vehicle:getServiceClocks()) do
        local reading = vehicle:readServiceClock(clock)
        local left = string.format("%.1f h or %d months left", reading.interval - reading.used, reading.months - reading.monthsRun)
        if reading.overdue then
            left = string.format("overdue by %.2f intervals%s", reading.progress - 1, reading.isNeglected and ", neglected" or "")
        end
        local start = spec.pendingServiceClockStart[clock.key]
        table.insert(rows, {label = names[clock.key], kind = ROW.CLOCK, remaining = RMS_Utils.getIntervalShareLeft(reading.progress),
            overdue = reading.overdue, left = left, renewed = start ~= nil
            and string.format("this service: interval run %s → %s", pct(start), pct(spec.pendingServiceClockTarget[clock.key])) or ""})
    end
    local nextService = vehicle:getNextService()
    if nextService ~= nil then
        table.insert(rows, itemsRow("Next service", {item("level", plainKey(nextService.maintenanceLevel)),
            item("left", string.format(nextService.isByDate and "%d months" or "%.1f h", nextService.timeLeft)),
            item("at its pace", string.format("%.1f months", nextService.monthsLeft)),
            item("counter", string.format("%.1f / %.1f h", nextService.hoursRun, nextService.interval))}))
    end
    if spec.needsGreasing then
        local duePoints = spec.greasingDuePoints or 0
        table.insert(rows, itemsRow("Greasing", {item("points due", tostring(duePoints), duePoints > 0),
            item("late", pct(1 - spec.greaseShare) .. " of an interval"), item("day worked", yesNo(RMS_Greasing.getIsWorkedToday(vehicle)))}))
    else
        table.insert(rows, itemsRow("Greasing", {item("", "not needed")}))
    end

    local SOURCE = RMS_ProductionYear.SOURCE
    local provenance = "unknown (default)"
    if spec.yearSource == SOURCE.FILE then
        provenance = "vehicle file"
    elseif spec.yearSource == SOURCE.REFERENCE then
        provenance = "RMS reference"
    end
    local built = {item("year", tostring(spec.year)), item("dated by", provenance)}
    if not spec.isElectricMachine then
        local program = R.getServiceProgram(vehicle)
        table.insert(built, item("engine / gearbox / coolant every",
            string.format("%d / %d / %d h", program.engine, program.transmission, program.coolant)))
    end
    table.insert(rows, itemsRow("Built", built))
    local controllers = {}
    for _, ecu in ipairs(RMS_DiagnosticTool.getControllers(vehicle)) do
        table.insert(controllers, (ecu:lower():gsub("_", " ")))
    end
    table.insert(rows, itemsRow("Controllers", {item("scanned", #controllers > 0 and table.concat(controllers, ", ") or "none"),
        item("full bus", yesNo(RMS_DiagnosticTool.getHasFullBus(vehicle))),
        item("ISOBUS socket", yesNo(RMS_DiagnosticTool.getHasIsobusSocket(vehicle))),
        item("front axle", RMS_Breakdowns.getFrontAxleState(vehicle))}))

    local report = R.getReferenceReport(vehicle)
    if report ~= nil then
        local hours, isOutdated = vehicle:getInspectionReportAge()
        local kind = report.type == R.STATUS.INSPECTION and plainKey(report.firstChoice) .. " inspection" or plainKey(report.type)
        table.insert(rows, itemsRow("Report", {item(kind, string.format("%.1f h ago%s", hours, isOutdated and " (out of date)" or ""), isOutdated)}))
    else
        table.insert(rows, itemsRow("Report", {item("", "none")}))
    end
    groups["Service"] = {rows = rows}
end

---Returns the shares of normal wear and of each cause in a system
-- @param table stats wear statistics of the system
-- @return table shares {name, share}, normal first, then every cause
local function getSystemShares(stats)
    local total = stats.total or 0
    local causes = 0
    local merged = {}
    for alias, wear in pairs(stats) do
        if CAUSES[alias] ~= nil and type(wear) == "number" and wear > 0 then
            causes = causes + wear
            local name = CAUSES[alias][2]
            merged[name] = (merged[name] or 0) + wear
        end
    end
    local whole = math.max(total, causes)
    local list = {}
    for name, wear in pairs(merged) do
        table.insert(list, {name = name, share = whole > 0 and wear / whole or 0})
    end
    table.sort(list, function(a, b)
        if a.share ~= b.share then return a.share > b.share end
        return a.name < b.name
    end)
    local shares = {{name = "normal", share = whole > 0 and (whole - causes) / whole or 0}}
    for _, entry in ipairs(list) do
        table.insert(shares, entry)
    end
    return shares
end

---Returns the causes of the wear of a part
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
-- @param integer index part of the system
-- @param string partId part
-- @param table shares shares of the system
-- @return table causes {cause, share}, cause the index of its name in the system shares
local function getPartCauses(spec, systemId, index, partId, shares)
    local record = RealisticMechanicalSystems.getPartCauseWear(spec, systemId, index, partId)
    local byName, total = {}, 0
    for alias, wear in pairs(record) do
        if wear > 0 then
            -- hydraulic work completes the normal rate, as the system counts it
            local name = CAUSES[alias] ~= nil and CAUSES[alias][2] or "normal"
            byName[name] = (byName[name] or 0) + wear
            total = total + wear
        end
    end
    local causes = {}
    if total <= 0 then
        return causes
    end
    for position, entry in ipairs(shares) do
        if byName[entry.name] ~= nil then
            table.insert(causes, {cause = position, share = byName[entry.name] / total})
            byName[entry.name] = nil
        end
    end
    for name, wear in pairs(byName) do
        table.insert(shares, {name = name, share = 0})
        table.insert(causes, {cause = #shares, share = wear / total})
    end
    return causes
end

---Tells whether a system of a machine is read: it wears and has parts
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
-- @return boolean isRead true when it is
local function getIsSystemRead(spec, systemId)
    local parts = spec.systemParts[systemId]
    return parts ~= nil and #parts > 0 and spec.systems[systemId].enabled
end

---Returns the parts of the systems read
-- @param table spec RMS specialization of the vehicle
-- @return table parts true by part
local function getReadParts(spec)
    local parts = {}
    for _, system in ipairs(SYSTEMS) do
        if getIsSystemRead(spec, system.key) then
            for _, partId in ipairs(spec.systemParts[system.key]) do
                parts[partId] = true
            end
        end
    end
    return parts
end

---Returns the cover a part still has
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param string partId part
-- @return string text cover and the age it ends at, empty without one
local function getPartCover(vehicle, spec, partId)
    if vehicle.age < (spec.partWarranty[partId] or 0) then
        return string.format("cover %d mo", spec.partWarranty[partId])
    elseif vehicle.age < (spec.usedPartWarranty[partId] or 0) then
        return string.format("used %d mo", spec.usedPartWarranty[partId])
    end
    return ""
end

---Returns the wear the running overhaul takes a part from and to
-- @param table spec RMS specialization of the vehicle
-- @param string partId part
-- @return string text wear before and after, empty for a part it leaves
local function getPartRenewal(spec, partId)
    local start = spec.pendingOverhaulPartStart[partId]
    return start ~= nil and string.format("%s → %s", pct(start), pct(spec.pendingOverhaulPartTarget[partId])) or ""
end

---Reads the systems, their parts and the wear under way
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table reading reading being built
local function readSystems(vehicle, spec, reading)
    local rateScale = 100 / RMS_Config.MACHINE.LIFE_METER_HOURS
    reading.systems, reading.wearNow, reading.absent = {}, {}, {}
    for _, system in ipairs(SYSTEMS) do
        local parts, name = spec.systemParts[system.key], getSystemName(system, spec.isElectricMachine)
        if not getIsSystemRead(spec, system.key) then
            table.insert(reading.absent, name)
        else
            local word = spec.isElectricMachine and system.electricWord or system.word
            local stats = spec.causeWear[system.key] or {}
            local shares = getSystemShares(stats)
            local rows, order = {}, {}
            for index, partId in ipairs(parts) do
                local wear = spec.partWear[partId]
                local breakdown = spec.machineFaults[partId]
                local b10 = RMS_Utils.getPartB10Wear(partId)
                local row = {
                    name = RMS_DebugReading.getPartName(partId, word),
                    wear = wear,
                    chance = RMS_Utils.getPartFailureChance(partId, wear, wear + RMS_Utils.getPartRiskHorizon(partId)),
                    isWorn = RMS_Utils.getIsPartWorn(partId, wear),
                    stage = breakdown ~= nil and breakdown.stage or 0,
                    tick = b10 <= 1 and b10 or -1,
                    strain = (spec.partStrain[partId] or 0) > 0,
                    causes = getPartCauses(spec, system.key, index, partId, shares),
                    cover = getPartCover(vehicle, spec, partId),
                    renewed = getPartRenewal(spec, partId)
                }
                order[row] = index
                table.insert(rows, row)
            end
            table.sort(rows, function(a, b)
                if a.stage ~= b.stage then return a.stage > b.stage end
                if a.isWorn ~= b.isWorn then return a.isWorn end
                if a.chance ~= b.chance then return a.chance > b.chance end
                if a.wear ~= b.wear then return a.wear > b.wear end
                return order[a] < order[b]
            end)

            local factors = spec.systemWearNow[system.key]
            table.insert(reading.systems, {
                name = name,
                condition = spec.systems[system.key].condition,
                risk = RMS_Utils.getSystemRiskRatio(vehicle, system.key, spec.partWear),
                wearing = (spec.systemWearRateNow[system.key] or 0) * rateScale,
                normal = rateScale / spec.reliability,
                wearTaken = stats.total or 0,
                shares = shares,
                parts = rows
            })

            if factors ~= nil then
                local causes = {}
                for factorName, value in pairs(factors) do
                    local alias = RealisticMechanicalSystems.WEAR_CAUSE_ALIASES[factorName]
                    if alias ~= nil and value > 0 and CAUSES[alias] ~= nil then
                        local cause = CAUSES[alias]
                        table.insert(causes, {label = cause[1], measure = cause[3](factors, spec, vehicle, system.key),
                            rate = value * rateScale / spec.reliability, isAlert = alias == "prf" and spec.isPtoShaftBent})
                    end
                end
                if #causes > 0 then
                    table.sort(causes, function(a, b) return a.rate > b.rate end)
                    table.insert(reading.wearNow, {system = name, causes = causes})
                end
            end
        end
    end
    local normal = rateScale / spec.reliability
    reading.legend = {fullAfter = 100 / normal, horizon = RMS_Config.MACHINE.RISK_HORIZON_WEAR * 100 / normal}
end

---Returns the name of a fault
-- @param string faultId breakdown
-- @param string? systemWord word of the system to leave out
-- @return string name name of the fault
local function getFaultName(faultId, systemWord)
    local definition = RMS_Breakdowns.DEFINITIONS[faultId]
    if definition.system == nil or definition.part == "rms_fault_part_vehicle" then
        return faultId:sub(1, 1) .. faultId:sub(2):lower():gsub("_", " ")
    end
    return RMS_DebugReading.getPartName(faultId, systemWord)
end

---Returns the system name and word of a breakdown
-- @param table definition definition of the breakdown
-- @param boolean isElectric true on an electric machine
-- @return string name name of the system
-- @return string? word word of the system
local function getBreakdownSystem(definition, isElectric)
    for _, system in ipairs(SYSTEMS) do
        if RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, definition.system) == system.key then
            return getSystemName(system, isElectric), isElectric and system.electricWord or system.word
        end
    end
    return "Machine", nil
end

local ABUSE_READINGS = {
    impact = "hit by a collision", heat = "heat past the warning", low_level = "oil too low",
    fuel_dry = "tank run dry", park_brake = "parking brake on", pto_engagement = "PTO engaged high",
    stones = "stones", starter = "starter held", pto_angle = "PTO shaft angle", windup = "lock or 4WD on hard ground",
    filter = "clogged filter", trailer = "trailer too heavy", aftermarket_part = "aftermarket part fitted", used_part = "used part fitted",
    oil = "unsuited engine oil", header_engagement = "header started above idle", oil_pressure = "oil pressure too low",
}

---Returns what the controllers make of a breakdown they see
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param string faultId breakdown
-- @param table breakdown state of the breakdown
-- @param table definition definition of the breakdown
-- @return string text reading
local function getControllerReading(vehicle, spec, faultId, breakdown, definition)
    if not RMS_DiagnosticTool.getIsFaultControllerCarried(vehicle, faultId, breakdown) then
        return "no controller sees it on this machine: no lamp, no code"
    end
    local isEvent = definition.seenBy == "event"
    if spec.seenBreakdowns[faultId] then
        return isEvent and "its controller saw it happen: lamp and code until the engine stops"
            or "its controller sees it: lamp and code"
    end
    if #RMS_Utils.getBranchItems(definition.stages[breakdown.stage].indicators, breakdown) == 0 then
        return "its controller does not see it at this severity"
    end
    return isEvent and "its controller waits to see it happen" or "its controller does not see it now"
end

---Returns the name of a lamp of the dashboard
-- @param string id lamp of RMS_Hud.INDICATOR_ORDER
-- @return string name name
function RMS_DebugReading.getLampName(id)
    return (id:gsub("(%l)(%u)", "%1 %2"):lower())
end

---Reads the faults, lamps, codes and effects
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table reading reading being built
-- @return table? readCodes codes the controllers report, nil without power
local function readFaults(vehicle, spec, reading)
    local R = RealisticMechanicalSystems
    local isInWorkshop = spec.currentState ~= R.STATUS.READY
    reading.faults = {}
    for faultId, breakdown in pairs(vehicle:getMachineFaults()) do
        local definition = RMS_Breakdowns.DEFINITIONS[faultId]
        local systemTitle, word = getBreakdownSystem(definition, spec.isElectricMachine)
        local stageCount = #definition.stages
        local flags, notes = {}, {}
        if breakdown.warrantyServiceOverdue then table.insert(notes, "warranty refused: service overdue when fault occurred") end
        if breakdown.warrantyAbuse ~= nil then
            table.insert(notes, "warranty refused: " .. ABUSE_READINGS[R.WARRANTY_ABUSES[breakdown.warrantyAbuse]])
        end
        if breakdown.usedPartHours ~= nil then
            table.insert(flags, string.format("donor %d h", RealisticMechanicalSystems.getUsedPartMeterHours(breakdown.usedPartHours)))
        end
        local defective = faultId == "MAINTENANCE_DEFECTIVE_SUPPLIES" and RMS_Consumables.getDefectiveFilter(vehicle) or nil
        if defective ~= nil then
            table.insert(notes, RMS_DebugReading.getPartName(defective.faultId) .. " defective, its circuit wears as in bypass until changed")
        elseif breakdown.branch ~= nil and breakdown.branch > 0 then
            table.insert(flags, "way " .. breakdown.branch)
        end
        table.insert(flags, breakdown.isVisible and "seen" or "hidden")
        table.insert(flags, SOURCES[breakdown.source])
        if definition.seenBy ~= nil then
            table.insert(notes, getControllerReading(vehicle, spec, faultId, breakdown, definition))
        end
        table.insert(flags, breakdown.isPickedForRepair and "selected for repair" or "not selected")

        local progress = R.getStageProgress(definition, breakdown)
        local nextText
        if isInWorkshop then
            nextText = "held while in the workshop"
        elseif not breakdown.isActive then
            nextText = string.format("resumes in %.1f h", breakdown.resumeDelay / 3600000)
        elseif breakdown.stage >= stageCount then
            nextText = "at its worst"
        else
            local duration = R.getStageDuration(definition.stages[breakdown.stage])
            if duration == nil then
                nextText = "does not progress"
            else
                local left = (duration - breakdown.stageTime) / (1 + (spec.partStrain[faultId] or 0)) / 3600000
                nextText = string.format(left < 10 and "%s to severity %d in %.1f h" or "%s to severity %d in %.0f h", pct(progress), breakdown.stage + 1, left)
            end
        end
        table.insert(reading.faults, {
            name = getFaultName(faultId, word),
            system = systemTitle,
            stage = breakdown.stage,
            stages = stageCount,
            progress = progress,
            next = nextText,
            isSeen = breakdown.isVisible == true,
            flags = flags,
            notes = notes
        })
    end
    table.sort(reading.faults, function(a, b) return a.name < b.name end)

    local colors, LAMP = RMS_Breakdowns.COLORS, RMS_DebugReading.LAMP
    local lampOf = {[colors.CRITICAL] = LAMP.RED, [colors.WARNING] = LAMP.AMBER, [colors.COOL] = LAMP.BLUE, [RMS_Hud.GAME_GREEN_TINT] = LAMP.GREEN}
    local lampColors = RMS_Hud.getLampColors(vehicle, vehicle:getMotorState(), RMS_Hud.getCvtFaultColor(vehicle), vehicle:getNextService(), {}, {})
    local lamps = {}
    for _, id in ipairs(RMS_Hud.INDICATOR_ORDER) do
        if lampColors[id] ~= colors.DEFAULT and R.getIsTelltaleFitted(vehicle, id) then
            table.insert(lamps, {id = id, text = RMS_DebugReading.getLampName(id),
                color = lampOf[RMS_Hud.getLitLampColor(id, lampColors[id], vehicle)]})
        end
    end
    local readCodes, powerFault = RMS_DiagnosticTool.readFaultCodes(vehicle)
    local codes = {}
    if readCodes == nil then
        table.insert(codes, ({ power = "unreadable, battery cut off", current = "unreadable, wiring cut", battery = "unreadable, battery empty" })[powerFault])
    end
    for _, definition in ipairs(RMS_DiagnosticTool.ACTUATIONS) do
        local isOn = RMS_DiagnosticTool.getActuatedState(vehicle, definition.id)
        if isOn ~= nil then
            table.insert(codes, string.format("PC test, %s %s%s", definition.id:lower():gsub("_", " "), isOn and "on" or "off",
                RMS_DiagnosticTool.getActuationAnswers(vehicle, definition) and "" or ", not answering"))
        end
    end
    for _, entry in ipairs(RMS_FaultMemory.getEntries(vehicle)) do
        local breakdown = spec.machineFaults[entry.faultId]
        table.insert(codes, string.format("%s SPN %d FMI %d, %s x%d%s", entry.ecu:lower():gsub("_", " "), entry.spn, entry.fmi,
            entry.isActive and "active" or "inactive", entry.count,
            (breakdown == nil or breakdown.isVisible) and "" or " (hidden)"))
    end
    for _, entry in ipairs(readCodes or {}) do
        if entry.spn == nil then
            local breakdown = spec.machineFaults[entry.faultId]
            table.insert(codes, getBreakdownSystem(RMS_Breakdowns.DEFINITIONS[entry.faultId], spec.isElectricMachine) .. " lamp, no code"
                .. ((breakdown == nil or breakdown.isVisible) and "" or " (hidden)"))
        end
    end
    local effects = {}
    for effectKey, effect in pairs(spec.faultEffects) do
        if type(effect.value) == "number" then
            local key = effectKey:lower():gsub("_change$", ""):gsub("_symptom$", ""):gsub("_odds$", "_chance")
            local words = {}
            for word in key:gmatch("[^_]+") do
                table.insert(words, ACRONYMS[word] or word)
            end
            local rounded = math.floor(effect.value * 100 + 0.5) / 100
            table.insert(effects, item(table.concat(words, " "), string.format("%.2f", rounded == 0 and 0 or rounded)))
        end
    end
    table.sort(effects, function(a, b) return a.label < b.label end)
    local state = #codes > 0 and STATE.ALERT or STATE.IDLE
    for _, lamp in ipairs(lamps) do
        if lamp.color == LAMP.RED then
            state = STATE.CRITICAL
        elseif lamp.color == LAMP.AMBER then
            state = math.max(state, STATE.ALERT)
        end
    end
    reading.alerts = {state = state, lamps = lamps, codes = codes, effects = effects}
    return readCodes
end

---Reads the workshop work under way
-- @param table spec RMS specialization of the vehicle
-- @param table reading reading being built
local function readWork(spec, reading)
    local R = RealisticMechanicalSystems
    reading.work = {isActive = false, title = "", chips = {}, price = "", progress = 0, progressText = "", repairs = {}, inspections = {}, renewed = {}}
    if spec.currentState == R.STATUS.READY then
        return
    end
    local work = reading.work
    local places = {[R.WORKSHOP.DEALER] = "at the dealer", [R.WORKSHOP.MOBILE] = "mobile workshop", [R.WORKSHOP.OWN] = "farm workshop"}
    local state = plainKey(spec.currentState)
    work.isActive = true
    work.title = state:sub(1, 1):upper() .. state:sub(2)
    table.insert(work.chips, places[spec.workshopKind])
    for index, option in ipairs({spec.serviceChoice, spec.serviceDetail}) do
        if option ~= nil and option ~= "" and option ~= "NONE" then
            -- the colors of a repaint travel as a code
            local isColors = spec.currentState == R.STATUS.BODYWORK and index == 2
            for name in string.gmatch(isColors and "new colors" or option, "[^,]+") do
                table.insert(work.chips, isColors and name or plainKey(name))
            end
        end
    end
    work.progress = spec.serviceWorkTime > 0 and spec.serviceWorkDone / spec.serviceWorkTime or 0
    local queue = spec.currentState == R.STATUS.REPAIR and spec.faultsToRepair
        or (spec.currentState == R.STATUS.INSPECTION or spec.currentState == R.STATUS.MAINTENANCE) and spec.faultsToInspect or {}
    local done = #queue > 0 and string.format(SEP .. "%d of %d done", spec.serviceStepsDone, #queue) or ""
    work.progressText = string.format("%s" .. SEP .. "%.1f h left%s", pct(work.progress),
        (spec.serviceWorkTime - spec.serviceWorkDone) / 3600000, done)
    work.price = g_i18n:formatMoney(spec.agreedPrice or 0)
    for _, faultId in ipairs(spec.faultsToRepair) do
        table.insert(work.repairs, getFaultName(faultId))
    end
    for _, faultId in ipairs(spec.faultsToInspect) do
        table.insert(work.inspections, getFaultName(faultId))
    end
    -- the other parts tell it on their own line
    local readParts = getReadParts(spec)
    for partId in pairs(spec.pendingOverhaulPartStart) do
        if not readParts[partId] then
            table.insert(work.renewed, item(RMS_DebugReading.getPartName(partId), getPartRenewal(spec, partId)))
        end
    end
    table.sort(work.renewed, function(a, b) return a.label < b.label end)
end

---Reads where the draft and the PTO power of an implement at work come from
-- @param table tool implement
-- @param table items items of the implement
local function readEffortSources(tool, items)
    local powerConsumer = tool.spec_powerConsumer
    if powerConsumer == nil then
        return
    end
    -- a tool the game gives no draft gets the one of RMS once in the ground
    local isDraftRealistic = RMS_ToolPower.getDraftFamily(tool) ~= nil
    if powerConsumer.forceNode ~= nil and (isDraftRealistic or powerConsumer.maxForce > 0) then
        table.insert(items, item("draft from", isDraftRealistic and "RMS" or "the game"))
    end
    if powerConsumer.ptoRpm > 0 then
        table.insert(items, item("PTO from", RMS_ToolPower.getRealisticPtoPower(tool) ~= nil and "RMS" or "the game"))
    end
end

---Reads the implements attached, their greasing, their effort and their couplings, through the chain
-- @param table vehicle vehicle
-- @param table tools implements read
-- @return table tools implements read
local function readTools(vehicle, tools)
    if vehicle.getAttachedImplements == nil then
        return tools
    end
    for _, implement in ipairs(vehicle:getAttachedImplements()) do
        local tool = implement.object
        local greasing, items = tool.spec_rmsImplementGreasing, {}
        if greasing ~= nil and greasing.needsGreasing then
            local wearFactor = RMS_Greasing.getWearFactor(tool)
            items = {item("points due", tostring(greasing.greasingDuePoints), greasing.greasingDuePoints > 0),
                item("late", pct(1 - greasing.greaseShare)), item("wears", string.format("×%.2f", wearFactor), wearFactor > 1),
                item("day worked", yesNo(RMS_Greasing.getIsWorkedToday(tool)))}
        end
        readEffortSources(tool, items)
        for _, coupling in ipairs(RMS_Hitch.readCouplings(tool)) do
            local count = coupling.wanted ~= nil and string.format(" %d/%d", coupling.joined, coupling.wanted) or ""
            table.insert(items, item(coupling.name, (coupling.isPlugged and "plugged" or "unplugged") .. count, not coupling.isPlugged))
        end
        table.insert(tools, {name = tool:getFullName(), items = items})
        readTools(tool, tools)
    end
    return tools
end

---Returns the state of the reversible fan and of the dust it blows
-- @param table spec RMS specialization of the vehicle
-- @return string text state of the fan
local function getReversibleFanText(spec)
    local fan = RMS_Config.THERMAL.REVERSIBLE_FAN
    if spec.fanReversalTime > 0 then
        local dust = spec.hoodDust
        if dust and dust.isEmitting then
            return "reversing, dust " .. pct(getEmitCountScale(dust.geometry))
        end
        return "reversing"
    end
    return string.format("next in %d min", math.ceil((fan.AUTO_INTERVAL_MS - spec.fanRunningSinceReversal) / 60000))
end

---Returns a row charting heat flows
-- @param string label label of the row
-- @param float net net heat flow (deg C per ms)
-- @param table flows heat flows
-- @return table row chart row
local function chartRow(label, net, flows)
    return {label = label, kind = ROW.CHART, net = perMinute(net), unit = "°C/min", flows = flows}
end

---Returns a heat flow of a chart
-- @param string name name of the flow
-- @param float value heat flow (deg C per ms)
-- @param boolean? isCooling true for what takes the heat away
-- @return table flow flow of the chart
local function flow(name, value, isCooling)
    return {name = name, value = perMinute(value), isCooling = isCooling == true}
end

---Returns how the heat limits an electric drive or its traction battery
-- @param float temperature temperature (deg C)
-- @param float warning temperature of the warning (deg C)
-- @param float start temperature the limit starts at (deg C)
-- @param float share share of power left, 0 to 1
-- @param boolean isCut true while the heat cuts the traction
-- @return string text limit
local function getHeatLimitText(temperature, warning, start, share, isCut)
    if isCut then
        return "cut"
    elseif temperature > start then
        return pct(share) .. " of power"
    elseif temperature > warning then
        return "warning"
    end
    return "none"
end

---Reads the engine, gearbox and hydraulic temperatures, the engine oil pressure and the heat flows
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table groups groups of the machine view by title
local function readHeat(vehicle, spec, groups)
    local rows, C = {}, RMS_Config.SYSTEMS
    local heat, isHot = spec.engineHeatBalance, RMS_Thermal.getCoolantTelltaleState(spec) ~= nil
    if spec.isElectricMachine then
        local drive = RMS_Config.ELECTRIC_DRIVE.THERMAL
        local driveShare = RMS_ElectricDrive.getHotDriveShare(spec)
        table.insert(rows, itemsRow("Motor", {temperatureItem(spec.coolantTemp, isHot), item("fan", pct(heat.fan or 0)),
            item("heat limit", getHeatLimitText(spec.coolantTemp, drive.TELLTALE.WARNING, drive.DERATE.START, driveShare,
                driveShare == 0), spec.coolantTemp > drive.TELLTALE.WARNING),
            item("traction", pct(RMS_ElectricDrive.getTractionShare(vehicle)) .. (spec.isDriveRequestHeld and ", waits for the pedal" or ""))}))
        table.insert(rows, chartRow("Heat", (heat.heatSum or 0) - (heat.coolingSum or 0),
            {flow("motor", heat.heatSum), flow("cooling", -(heat.coolingSum or 0), true)}))
    else
        local engine = {temperatureItem(spec.coolantTemp, isHot, C.ENGINE.COLD_TEMPERATURE), item("thermostat", pct(spec.thermostatOpening)),
            item("fan", pct(heat.fan or 0))}
        if spec.hasReversibleFan then
            table.insert(engine, item("reversible fan", getReversibleFanText(spec)))
        end
        if RMS_Fluids.hasCircuit(vehicle, "crankcaseOil") then
            table.insert(engine, item("oil pressure", string.format("%.0f kPa", spec.oilPressure), spec.oilPressureAlert > 0))
            if vehicle:getIsMotorStarted() then
                table.insert(engine, item("oil lamp", string.format("lights under %.0f kPa", RMS_Fluids.getOilPressureLampThreshold(vehicle))))
            end
            local starved = spec.pickupAirTime[RMS_Fluids.PICKUP_PARTS.crankcaseOil] or 0
            if starved > 0 then
                table.insert(engine, item("ran without oil", string.format("%.1f s", starved)))
            end
        end
        table.insert(rows, itemsRow("Engine", engine))
        table.insert(rows, chartRow("Heat", (heat.heatSum or 0) - (heat.coolingSum or 0), {flow("engine", heat.heatSum),
            flow("radiator", -(heat.radiatorFlowCooling or 0), true), flow("driving", -(heat.drivingCooling or 0), true),
            flow("air", -(heat.stillAirCooling or 0), true)}))
    end

    local isCommon = spec.hasCommonSump
    if spec.fluidCapacities.gearboxOil > 0 and (spec.systems.transmission.enabled or isCommon and spec.systems.hydraulics.enabled) then
        local oil = spec.transmissionHeatBalance
        local gearsHeat = (oil.heatSum or 0) - (oil.idleHeat or 0) - (oil.ptoHeat or 0) - (oil.hydraulicHeat or 0)
        local items = {temperatureItem(spec.rawGearboxOilTemp, RealisticMechanicalSystems.getIsGearboxOilHot(vehicle),
            C.TRANSMISSION.COLD_TEMPERATURE)}
        if spec.rawGearboxOilTemp ~= -99 then
            table.insert(items, item("gauge", temperature(spec.gearboxOilTemp)))
        end
        table.insert(items, item("thermostat", pct(spec.gearboxThermostatOpening)))
        if isCommon then
            table.insert(items, item("sump", "shared with the hydraulics"))
        end
        table.insert(rows, itemsRow("Gearbox oil", items))
        table.insert(rows, chartRow("Oil heat", (oil.heatSum or 0) - (oil.coolingSum or 0), {flow("idling", oil.idleHeat),
            flow("gears", gearsHeat), flow("PTO", oil.ptoHeat), flow("hydraulics", oil.hydraulicHeat), flow("cooler", -(oil.coolerCooling or 0), true),
            flow("driving", -(oil.drivingCooling or 0), true), flow("air", -(oil.stillAirCooling or 0), true)}))
    end
    if RMS_Thermal.getHasSeparateHydraulicCircuit(spec) then
        local items = {temperatureItem(spec.rawHydraulicTemperature, RealisticMechanicalSystems.getIsHydraulicOilHot(vehicle),
            C.HYDRAULICS.COLD_TEMPERATURE)}
        if spec.rawHydraulicTemperature ~= -99 then
            table.insert(items, item("gauge", temperature(spec.hydraulicTemperature)))
        end
        table.insert(rows, itemsRow("Hydraulic oil", items))
    end
    groups["Engine and heat"] = {rows = rows}
end

---Returns the lean of the oil in the sumps, across the machine or along it, whichever is the steeper
-- @param table vehicle vehicle
-- @return float slope tangent of the lean, positive when the oil runs to the left or to the front, 0 when neither way leans
-- @return string text angle, then the side the oil runs to
local function getSumpLean(vehicle)
    local lean, slope, side = RMS_Fluids.getSumpLean(vehicle), 0, ""
    local _, sideY = localDirectionToWorld(vehicle.rootNode, 1, 0, 0)
    local _, frontY = localDirectionToWorld(vehicle.rootNode, 0, 0, 1)
    local isAcross = math.abs(sideY) >= math.abs(frontY)
    local rise = isAcross and sideY or frontY
    if math.abs(rise) > MIN_SHOWN_LEAN then
        local isFirst = rise < 0
        slope = isFirst and lean or -lean
        side = isAcross and (isFirst and " left" or " right") or (isFirst and " front" or " rear")
    end
    return slope, string.format("%.0f°%s", math.deg(math.atan(lean)), side)
end

---Reads the fluid levels, losses, filters and dirt
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table groups groups of the machine view by title
-- @return float slope slope of the oil in the sumps, as getSumpLean gives it
local function readFluids(vehicle, spec, groups)
    ---Returns the notes of a pump, the lean it stays covered to and the air it drew, and whether it draws air
    -- @param string circuit fluid circuit
    -- @return table notes notes of the pump
    -- @return boolean isAir true while it draws air
    local function pickup(circuit)
        local partId = RMS_Fluids.PICKUP_PARTS[circuit]
        if not RMS_Fluids.hasCircuit(vehicle, circuit) or not RMS_Breakdowns.DEFINITIONS[partId].fitsMachine(vehicle) then
            return {}, false
        end
        local notes = {}
        local isAir = spec.pickupUncovered[circuit] == true
        if isAir then
            table.insert(notes, "DRAWS AIR")
        else
            local margin = math.deg(math.atan(math.max(RMS_Fluids.getPickupMargin(RMS_Fluids.getLevel(vehicle, circuit)), 0)))
            table.insert(notes, string.format("covered to %.0f°", margin))
        end
        -- the engine counter is read with the oil pressure in readHeat
        if circuit ~= "crankcaseOil" and (spec.pickupAirTime[partId] or 0) > 0 then
            table.insert(notes, string.format("air %.0f s", spec.pickupAirTime[partId]))
        end
        return notes, isAir
    end
    ---Returns a gauge row
    -- @param string label label of the row
    -- @param float share share filled, 0 to 1
    -- @param table? notes notes of the row
    -- @param boolean? isAlert true to show it as an alert
    -- @return table row gauge row
    local function gauge(label, share, notes, isAlert)
        return {label = label, share = share, value = pct(share), note = table.concat(notes or {}, SEP), alert = isAlert == true}
    end
    ---Notes the share of a circuit filled with a product it is not made for
    -- @param table notes notes of the circuit
    -- @param string circuit fluid circuit
    -- @return table notes notes of the circuit
    local function noteWrongFluid(notes, circuit)
        local share = 1 - RMS_Fluids.getCompatibility(vehicle, circuit)
        if share >= MIN_SHOWN_SHARE then
            table.insert(notes, pct(share) .. " wrong fluid")
        end
        return notes
    end
    local gauges = {}
    local mixture = {}
    if RMS_Fluids.hasCircuit(vehicle, "crankcaseOil") then
        local notes, isAir = pickup("crankcaseOil")
        if RMS_Fluids.getNeedsLowAshOil(vehicle) then
            table.insert(notes, pct(spec.engineOilSuitedShare) .. " suited")
        end
        table.insert(gauges, gauge("engine oil", spec.engineOilLevel, noteWrongFluid(notes, "crankcaseOil"), isAir))
        local reference = RMS_Config.FLUIDS.REFERENCE_WINTER_GRADE
        local oilShare = RMS_Fluids.getCompatibility(vehicle, "crankcaseOil")
        local thinShare = (reference - spec.engineOilWinterGrade) / (reference - THIN_WINTER_GRADE)
        for _, part in ipairs({{THIN_WINTER_GRADE, thinShare}, {reference, 1 - thinShare}}) do
            if part[2] >= MIN_SHOWN_SHARE then
                table.insert(mixture, item(string.format("%dW-40", part[1]), pct(part[2] * oilShare)))
            end
        end
        table.insert(mixture, item("aged", string.format("%.2f intervals", RealisticMechanicalSystems.getEngineOilAgeProgress(vehicle))))
    end
    if spec.systems.cooling.enabled then
        table.insert(gauges, gauge("coolant", spec.coolantLevel, noteWrongFluid({}, "coolant")))
    end
    if spec.systems.transmission.enabled then
        local notes, isAir = pickup("gearboxOil")
        noteWrongFluid(notes, "gearboxOil")
        table.insert(gauges, gauge("transmission", spec.transmissionOilLevel, notes, isAir))
    end
    if spec.systems.hydraulics.enabled then
        local notes, isAir = pickup("hydraulicOil")
        noteWrongFluid(notes, "hydraulicOil")
        table.insert(gauges, gauge("hydraulic", RMS_Fluids.getLevel(vehicle, "hydraulicOil"), notes, isAir))
    end
    local slope, lean = getSumpLean(vehicle)
    local rows = {{label = "Levels", kind = ROW.GAUGES, gauges = gauges}, itemsRow("", {item("oil leans", lean)})}
    if #mixture > 0 then
        table.insert(rows, itemsRow("Engine oil", mixture))
    end

    local losses = {}
    if not vehicle:getIsMotorStarted() then
        table.insert(losses, item("", "none, " .. (spec.isElectricMachine and "motor off" or "engine stopped")))
    else
        if spec.systems.engine.enabled and not spec.isElectricMachine then
            table.insert(losses, item("oil burnt", string.format("%.2f L/h of play",
                RMS_Consumables.getEngineOilBurnRate(vehicle) * RMS_Fluids.getCapacity(vehicle, "crankcaseOil"))))
        end
        for _, leak in ipairs({{"engine oil", "crankcaseOil", spec.engineOilLeakRate}, {"coolant", "coolant", spec.coolantLeakRate},
            {"transmission", "gearboxOil", spec.transmissionOilLeakRate}, {"hydraulic", "hydraulicOil", spec.hydraulicFluidLeakRate}}) do
            if leak[3] > 0 then
                table.insert(losses, item(leak[1] .. " leak", string.format("%.2f L/h of play", leak[3] * RMS_Fluids.getCapacity(vehicle, leak[2])), true))
            end
        end
        if #losses == 0 then
            table.insert(losses, item("", "no leak"))
        end
    end
    table.insert(rows, itemsRow("Losses", losses))
    groups["Fluids"] = {rows = rows}

    local filters = {}
    if not spec.isElectricMachine then
        local air = gauge("air", spec.airFilterDirt)
        air.note = "residue " .. pct(spec.airFilterResidue)
        table.insert(filters, air)
    end
    table.insert(filters, gauge("radiator", spec.radiatorDirt))
    if not spec.isElectricMachine then
        table.insert(filters, gauge("fuel", spec.fuelFilterClogging))
    end
    table.insert(filters, gauge("hydraulic", spec.hydraulicFilterClogging))
    for _, filter in ipairs({{"TRANSMISSION_FILTER_CLOGGING", "transmission"}, {"ADBLUE_FILTER_CLOGGING", "AdBlue"},
        {"SPARK_PLUG_WEAR", "spark plugs"}}) do
        local entry = RMS_Consumables.getFilterOfBreakdown(filter[1])
        if RMS_Consumables.getHasFilter(vehicle, entry) then
            table.insert(filters, gauge(filter[2], spec[entry.stateKey]))
        end
    end
    local dirt = vehicle.spec_washable ~= nil and pct(vehicle:getDirtAmount()) or "never dirty"
    groups["Filters and dirt"] = {rows = {{label = "Filters", kind = ROW.GAUGES, gauges = filters, caption = "clogged"},
        itemsRow("Dirt", {item("machine", dirt), item("debris", yesNo(spec.raisesCropDust)),
            item("clogging rate", string.format("×%.1f", math.max(spec.radiatorCloggingRate, spec.airFilterCloggingRate)))})}}
    return slope
end

---Returns the smoke and exhaust gas rows
-- @param table spec RMS specialization of the vehicle
-- @return table smoke smoke row
-- @return table gas exhaust gas row
local function readExhaustRows(spec)
    local smoke = spec.exhaustSmoke
    local smokeItems = {item("", "no smoke")}
    if smoke.isActive then
        smokeItems = {item("black", pct(smoke.soot)), item("blue", pct(smoke.oil)), item("white", pct(smoke.unburnt)),
            item("opacity", pct(smoke.opacity)), item("vapour", pct(smoke.vapourOpacity or 0))}
    end
    -- shimmer: light deflection at the outlet, in mrad
    local gasItems = {item("", "no plume")}
    if smoke.isActive and smoke.gasTemperature ~= nil then
        gasItems = {item("temperature", string.format("%.0f °C", smoke.gasTemperature)), item("speed", string.format("%.1f m/s", smoke.exitSpeed)),
            item("shimmer", string.format("%.2f mrad", smoke.heatDeflection * 1000)), item("wind", string.format("%.1f m/s", smoke.windSpeed)),
            item("sheltered", pct(smoke.pipeShelter))}
    elseif smoke.gasTemperature ~= nil then
        gasItems = {item("", smoke.hasRunUnseen and "out of range" or "engine stopped"), item("line", string.format("%.0f °C", smoke.gasTemperature)),
            item("shimmer", string.format("%.2f mrad", smoke.heatDeflection * 1000))}
    end
    return itemsRow("Smoke", smokeItems), itemsRow("Exhaust gas", gasItems)
end

---Reads the exhaust, or the traction battery of an electric machine
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table groups groups of the machine view by title
local function readExhaust(vehicle, spec, groups)
    if spec.isElectricMachine then
        -- native electric consumption is kWh/h, equivalent to kW
        local packIndex = vehicle:getConsumerFillUnitIndex(FillType.ELECTRICCHARGE)
        local energy, capacity = vehicle:getFillUnitFillLevel(packIndex), vehicle:getFillUnitCapacity(packIndex)
        local hot = RMS_Config.ELECTRIC_DRIVE.BATTERY_HOT
        groups["Traction battery"] = {rows = {
            itemsRow("Pack", {item("charge", pct(energy / capacity)), item("energy", string.format("%.1f of %.1f kWh", energy, capacity)),
                item("drawing", vehicle:getIsMotorStarted() and string.format("%.0f kW", vehicle.spec_motorized.lastFuelUsage) or "nothing")}),
            itemsRow("Pack health", {item("capacity left", pct(RMS_ElectricDrive.getCapacityFactor(vehicle))),
                item("temperature", string.format("%.0f °C", spec.tractionBatteryTempC)),
                item("heat limit", getHeatLimitText(spec.tractionBatteryTempC, hot.WARNING, hot.START,
                    RMS_ElectricDrive.getHotBatteryShare(spec), spec.isTractionBatteryCut),
                    spec.isTractionBatteryCut or spec.tractionBatteryTempC > hot.WARNING),
                item("charging", yesNo(RMS_ElectricDrive.getIsCharging(vehicle)))})}}
        return
    end
    local smokeRow, gasRow = readExhaustRows(spec)
    local rows = {smokeRow, gasRow}
    if spec.hasParticulateFilter then
        table.insert(rows, itemsRow("DPF", {item("soot", pct(spec.fuelReading.particulateFilterLevel)),
            item("ash", pct(spec.fuelReading.particulateFilterAsh)), item("regenerating", yesNo(spec.fuelReading.isParticulateFilterRegenerating)),
            item("forced", yesNo(spec.fuelReading.isForcedRegeneration)),
            item("progress", pct(RMS_DiagnosticTool.getRegenerationProgress(vehicle))),
            item("derated", yesNo(spec.isEngineDerated), spec.isEngineDerated)}))
    end
    local defIndex = vehicle:getConsumerFillUnitIndex(FillType.DEF)
    if defIndex ~= nil then
        local tank = RMS_AdBlue.getInducement(vehicle)
        local cause = tank ~= nil and string.lower(tank) .. " tank"
            or spec.scrInducementHours > 0 and string.format("dosing fault, %.1f h", spec.scrInducementHours) or "none"
        table.insert(rows, itemsRow("AdBlue", {item("tank", pct(vehicle:getFillUnitFillLevelPercentage(defIndex))),
            item("per diesel", string.format("%.1f %%", RMS_AdBlue.getRatio(vehicle) * 100)), item("derate", cause, cause ~= "none"),
            item("low tank", RMS_AdBlue.getHasInducement(vehicle) and "derates" or "warns only")}))
    end
    groups["Exhaust"] = {rows = rows}
end

---Returns the row of the battery posts and of the length each cable plugged in takes
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @return table row row
local function readPosts(vehicle, spec)
    local posts, partner = RMS_BatteryPosts.get(vehicle), spec.linkedPowerSource
    local charger, tool = RMS_BatteryCharger.getConnectedCharger(vehicle), RMS_DiagnosticTool.getConnectedTool(vehicle)
    ---Returns the text of the length of a cable
    -- @param float? length length it takes (m), nil for none plugged in
    -- @param table kind kind of cable
    -- @return string text text
    local function getText(length, kind)
        return length ~= nil and string.format("%.2f / %.1f m", length, kind.length) or "none"
    end
    return itemsRow("Posts", {item("side", posts.sideName),
        item("jumper cable", getText(partner ~= nil and RMS_BatteryPosts.getLengthBetween(vehicle, partner) or nil, RMS_Hose.KINDS.JUMPER)),
        item("charger lead", getText(charger ~= nil and RMS_BatteryCharger.getLeadLength(charger, vehicle) or nil, RMS_Hose.KINDS.CHARGER)),
        item("PC cable", getText(tool ~= nil and RMS_DiagnosticTool.getCableLength(tool, vehicle) or nil, RMS_Hose.KINDS.DIAGNOSTIC))})
end

---Reads the battery, charging, rest, draw, currents and resistance
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table groups groups of the machine view by title
-- @param table lamps lamps lit on the dashboard
-- @param table? readCodes codes the controllers report, nil without power
local function readElectrical(vehicle, spec, groups, lamps, readCodes)
    local rating = spec.electricalRating
    local capacity = rating.ratedCapacityAh * spec.batteryShare
    local age = spec.partWear.BATTERY_PLATE_SULFATE
    local label = spec.isElectricMachine and "12 V battery" or "Battery"
    local balance = spec.electricalBalance
    local battery = {item("voltage", string.format("%.1f V", spec.circuitVoltage)),
        item("charge", string.format("%s (%.0f Ah)", pct(spec.batteryCharge), spec.batteryCharge * capacity)),
        item("health", string.format("%s (%.0f / %.0f Ah)", pct(spec.batteryShare), capacity, rating.ratedCapacityAh)),
        item("age", age ~= nil and string.format("%.1f months", age * RMS_Config.ELECTRICAL.BATTERY_LIFE_MONTHS) or "—"),
        item("flat", string.format("%.2f days", spec.batteryFlatDays), spec.batteryFlatDays > 0)}
    if balance ~= nil then
        -- suppress negative zero after rounding
        local batteryA = math.floor(balance.batteryA * 10 + 0.5) / 10
        table.insert(battery, item("current", string.format("%+.1f A", batteryA == 0 and 0 or batteryA)))
    end
    local rows = {itemsRow(label, battery), readPosts(vehicle, spec)}
    groups["Electrical"] = {rows = rows}

    local codes = {}
    for _, code in ipairs(readCodes or {}) do
        if code.spn == 167 or code.spn == 168 or code.spn == 8585 then
            table.insert(codes, string.format("%d.%02d", code.spn, code.fmi))
        end
    end
    local threshold = spec.voltageWarningThreshold
    local on = false
    for _, lamp in ipairs(lamps) do
        if lamp.text == "battery" then
            on = true
            break
        end
    end
    local output = balance ~= nil and string.format("%.1f / %.1f A", balance.generatorA, balance.healthyGeneratorA) or "—"
    table.insert(rows, itemsRow("Charging", {item("lamp", on and "on" or "off", on),
        item(spec.isElectricMachine and "converter" or "alternator", output, spec.chargeWarning > 0),
        item("low voltage", spec.voltageWarning > 0 and "on" or "off", spec.voltageWarning > 0),
        item("threshold", threshold > 0 and string.format("%.1f V", threshold) or "—"),
        item("timer", string.format("%.2f / %.0f s", spec.voltageWarningMs / 1000, RMS_Config.ELECTRICAL.VOLTAGE_WARNING_DELAY_MS / 1000)),
        item("code", #codes > 0 and table.concat(codes, ", ") or "—", #codes > 0)}))
    if balance == nil then
        return
    end
    table.insert(rows, itemsRow("At rest", {item("voltage", string.format("%.2f V", RMS_Electrical.getRestingVoltage(rating, spec.batteryCharge))),
        item("ambient", string.format("%.0f °C", balance.airTempC)),
        item("cold holds back", pct(balance.floorSoc) .. (balance.reachSoc < balance.floorSoc and ", given under a starting aid" or ""))}))
    local partner = spec.linkedPowerSource
    table.insert(rows, itemsRow("Parked draw", {item("draw", string.format("%.0f mA", (spec.batteryIsolated and 0 or RMS_Electrical.getRestingDraw(spec)) * 1000)),
        item("isolator", spec.batteryIsolated and "open" or "closed"), item("cables", partner ~= nil and "to " .. partner:getFullName() or "none"),
        item("charger", balance.chargerOutA > 0 and string.format("%.1f A", balance.chargerOutA) or "none")}))
    local loads = balance.loads
    local currents = {item(spec.isElectricMachine and "converter" or "alternator", string.format("up to %.1f A", balance.generatorA)),
        item("base", string.format("%.1f A", loads.base)), item("cab", string.format("%.1f A", loads.cab)),
        item("lights", string.format("%.1f A", loads.lights))}
    if not spec.isElectricMachine then
        table.insert(currents, item("starter", string.format("%.1f A", loads.starter)))
        table.insert(currents, item("preheat", string.format("%.1f A", loads.preheat)))
    end
    table.insert(rows, itemsRow("Currents", currents))
    if not spec.isElectricMachine then
        table.insert(rows, itemsRow("Resistance", {item("battery", string.format("%.1f mOhm", balance.resistanceOhm * 1000)),
            item("circuit", string.format("%.1f mOhm", balance.circuitOhm * 1000))}))
    end
end

---Reads the last start, the start sequence and the preheat
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table groups groups of the machine view by title
local function readStarting(vehicle, spec, groups)
    if spec.isElectricMachine then
        return
    end
    local rows = {}
    if spec.electricalBalance ~= nil then
        table.insert(rows, itemsRow("Last start", {item("under the starter", string.format("%.1f V", RMS_Electrical.getStartingVoltage(vehicle))),
            item("cranking speed", pct(RMS_Electrical.getCrankingSpeed(vehicle))), item("starter", RMS_Breakdowns.getStarterFamily(vehicle))}))
    end
    local need = RMS_Start.getCrankNeed(vehicle)
    table.insert(rows, itemsRow("Start", {item("state", string.format("%s for %.1f s", RMS_Start.STATE_NAME[spec.startState], spec.startTimerMs / 1000)),
        item("starter heat", string.format("%.0f K%s", spec.starterHeatK, spec.isStarterHot and ", too hot to crank" or ""), spec.isStarterHot),
        item("cranked", string.format("%.1f of %s s", spec.crankProgressS, need == nil and "0.0" or need == math.huge and "never" or string.format("%.1f", need)))}))
    if RMS_Preheat.isDieselVehicle(vehicle) then
        local glowFault, coldStartFault = RMS_Preheat.getGlowPlugFailureSeverity(vehicle), spec.preheatColdStartFaultSeverity
        table.insert(rows, itemsRow("Preheat", {item("needed", string.format("%.1f s", spec.preheatRequiredMs / 1000)),
            item("left", string.format("%.1f s", spec.preheatRemainingMs / 1000)), item("lamp test", spec.preheatLampTestActive and "on" or "over"),
            item("glow fault", tostring(glowFault), glowFault > 0), item("cold start fault", tostring(coldStartFault), coldStartFault > 0)}))
    end
    groups["Starting"] = {rows = rows}
end

---Returns the gear text of a motor
-- @param table motor motor of the vehicle
-- @return string text gear
local function getGear(motor)
    if motor.forwardGears == nil and motor.backwardGears == nil then
        local directions = {D = "forward", R = "reverse", N = "neutral"}
        return directions[motor:getGearToDisplay(false)]
    end
    local group, hasGroups = motor:getGearGroupToDisplay(false)
    local shifting = motor.gearShiftMode == VehicleMotor.SHIFT_MODE_AUTOMATIC and "automatic shifting"
        or motor.gearShiftMode == VehicleMotor.SHIFT_MODE_MANUAL_CLUTCH and "manual with clutch" or "manual shifting"
    return string.format("%s%s, %s", motor:getGearToDisplay(false), hasGroups and " in range " .. group or "", shifting)
end

---Returns the draft force of the implements pulling in the ground behind a vehicle
-- @param table vehicle vehicle the implements hang on
-- @return float maxForce draft force at full power (kN)
-- @return float force draft force at the power multiplier (kN)
local function getActiveDraft(vehicle)
    local maxForce, force = 0, 0
    if vehicle.getAttachedImplements == nil then
        return maxForce, force
    end
    for _, implement in pairs(vehicle:getAttachedImplements()) do
        local object = implement.object
        local powerConsumer = object.spec_powerConsumer
        if powerConsumer ~= nil and powerConsumer.maxForce > 0 and powerConsumer.forceNode ~= nil
            and object.movingDirection == powerConsumer.forceDir and math.abs(object.lastSpeedReal) > 0.0001 then
            local multiplier = object:getPowerMultiplier()
            if multiplier > 0.001 then
                maxForce = maxForce + powerConsumer.maxForce
                force = force + powerConsumer.maxForce * multiplier
            end
        end
        local childMaxForce, childForce = getActiveDraft(object)
        maxForce, force = maxForce + childMaxForce, force + childForce
    end
    return maxForce, force
end

---Reads the air of a wheel, twin tyres by the one that has the least
-- @param table vehicle vehicle
-- @param table part tyre or track of RMS_TyreWear
-- @return table pressure item of its pressure over the one of roads, a dash on a wheel without air
-- @return table items its pressures of fields, its loads, its hole or the chance of one, and what the cab does with it, empty without air
local function readTyreAir(vehicle, part)
    local lowest, least, hole, cab = nil, math.huge, nil, nil
    for _, tyre in ipairs(part.hasAir and part.tyres or {}) do
        local pressure = RMS_TyreAir.getPressure(vehicle, part, tyre)
        if pressure ~= nil and pressure < least then
            lowest, least = tyre, pressure
        end
        hole = tyre.isRuined and "driven flat" or tyre.leak == RMS_TyreAir.LEAK.STONE and "cut" or tyre.leak ~= nil and "slow leak"
            or tyre.isPlugged and "plugged" or hole
        if RMS_TyreAir.getIsSetFromCab(vehicle, part) then
            cab = RMS_TyreAir.getIsApart(tyre) and "apart" or cab or "set"
        end
    end
    if lowest == nil or part.restLoad == nil or part.fullLoad == nil then
        return item("bar/road", "-"), {}
    end
    local items = {
        item("field", part.isRoadOnly and "-" or string.format("%.1f-%.1f bar", lowest.fieldPressures[1], lowest.fieldPressures[2])),
        item("rest/road", string.format("%.1f/%.1f t", part.restLoad, part.fullLoad)),
        item("hole", hole or string.format("1 in %.0f h", RMS_TyreAir.getPunctureHours(vehicle)), hole ~= nil)}
    if cab ~= nil then
        table.insert(items, item("cab", cab))
    end
    return item("bar/road", string.format("%.1f/%.1f", least, lowest.roadPressure)), items
end

---Reads each tyre and track of a vehicle and of what it tows
-- @param table vehicle vehicle
-- @return table tyres tyres and tracks
local function readTyres(vehicle)
    local tyres = {}
    for _, child in ipairs(vehicle:getChildVehicles()) do
        local tyreSpec = child.spec_rmsTyreWear
        for _, part in ipairs(tyreSpec ~= nil and RMS_TyreWear.getIsFollowed(child) and tyreSpec.parts or {}) do
            local left = 1 - RMS_TyreWear.getTreadLost(part)
            local entry, state = part.wheels[1], RMS_TyreWorkshop.readPart(child, part)
            local pressure, air = readTyreAir(child, part)
            table.insert(tyres, {
                vehicle = NetworkUtil.getObjectId(child),
                key = part.key,
                owner = child ~= vehicle and child:getName() or "",
                place = part.position .. " " .. part.key,
                kind = string.lower(string.gsub(part.kind, "_", " ")),
                tread = part.height ~= nil and string.format("%.1f of %.1f mm", left * part.height, part.height) or pct(left),
                left = math.max(1 - part.wear, 0),
                tone = (state.isDue or state.air ~= nil and state.air.level == 2) and TONE.CRITICAL
                    or (state.status ~= RMS_TyreWorkshop.STATUS.GOOD or state.air ~= nil and state.air.level == 1) and TONE.ALERT or TONE.NONE,
                items = {item("wear", pct(part.wear)), item("on roads", pct(part.roadShare)), item("now", string.format("x%.1f", part.wearFactor or 0)),
                    item("grip", pct(entry ~= nil and entry.gripShare or 1)),
                    item("radius", string.format("-%.0f mm", entry ~= nil and entry.lostHeight or 0)),
                    item("rubber mo", string.format("%d/%d", child.age - part.fittedAge, tyreSpec.ageLimit)), pressure},
                air = air
            })
        end
    end
    return tyres
end

---Reads the motor, load, drive train, tow bar, axles, traction, chassis and overload
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table groups groups of the machine view by title
local function readDrive(vehicle, spec, groups)
    local rows = {}
    local isRunning = vehicle:getIsMotorStarted()
    local stopped = spec.isElectricMachine and "motor off" or "engine stopped"
    local motor = vehicle:getMotor()
    local rpm = motor:getLastRealMotorRpm()
    local fullPower = RMS_Breakdowns.getUncappedTorque(motor, rpm) * rpm * math.pi / 30
    local drivePower = spec.driveMotorLoad * fullPower
    local otherPower = (spec.workMotorLoad - spec.driveMotorLoad) * fullPower
    table.insert(rows, itemsRow("Motor", {item("speed", string.format("%.1f km/h", vehicle:getLastSpeed())),
        item(spec.isElectricMachine and "motor" or "engine", string.format("%.0f rpm", motor:getLastModulatedMotorRpm())), item("gear", getGear(motor)),
        item("to the transmission", string.format("%.0f kW", drivePower)), item("to PTO and hydraulics", string.format("%.0f kW", otherPower))}))
    table.insert(rows, itemsRow("Load", isRunning and {item("RMS", pct(spec.engineWorkShare)), item("game", pct(motor.smoothedLoadPercentage)),
        item("asked", pct(spec.motorDemand)), item("moving and driven parts", pct(spec.workMotorLoad))}
        or {item("", stopped)}))

    local drive = spec.drivetrain
    local modes = {[RMS_Drivetrain.MODE.TWO_WD] = "2WD", [RMS_Drivetrain.MODE.FOUR_WD] = "4WD", [RMS_Drivetrain.MODE.AUTO] = "auto"}
    if RMS_Drivetrain.getIsAvailable(vehicle) then
        local mode = RMS_Drivetrain.getHasCenterDifferential(vehicle) and modes[drive.driveMode] or "no selector"
        table.insert(rows, itemsRow("Drive train", {item("mode", mode), item("4WD", RMS_Drivetrain.getIsFrontAxleDriven(vehicle) and "engaged" or "off"),
            item("diff lock", drive.diffLockEngaged and "on" or "off"), item("windup", pct(drive.windupStress))}))
    else
        table.insert(rows, itemsRow("Drive train", {item("", RMS_Config.DRIVETRAIN.ENABLED and "permanent drive, left to the game"
            or "left to the game, option off")}))
    end
    local kinds = {[RMS_Drivetrain.PARK_KIND.LEVER] = "lever", [RMS_Drivetrain.PARK_KIND.AUTOMATIC] = "automatic",
        [RMS_Drivetrain.PARK_KIND.AIR_VALVE] = "air"}
    local parkBrake = not drive.parkBrake and "off" or RMS_Drivetrain.getIsParkBrakeEngaged(vehicle) and "on" or "released by the bar"
    table.insert(rows, itemsRow("Park brake", RMS_Drivetrain.getIsParkBrakeManaged(vehicle)
        and {item("brake", parkBrake), item("kind", kinds[drive.parkKind])} or {item("", "left to the game, option off")}))
    local bar = RMS_TowBar.getLinkingBar(vehicle)
    if bar ~= nil then
        local barSpec = bar[RMS_TowBar.SPEC_TABLE_NAME]
        local other = bar:getRootVehicle()
        if other == vehicle then
            other = barSpec.link.vehicle:getRootVehicle()
        end
        table.insert(rows, itemsRow("Tow bar", {item("other end", other:getFullName()),
            item("towed", barSpec.towedVehicle ~= nil and barSpec.towedVehicle:getFullName() or "nobody"),
            item("bar", string.format("%.0f kg", getMass(bar.rootNode) * 1000))}))
    end
    local axles = {}
    for _, axle in ipairs(RMS_Drivetrain.getAxleRatios(vehicle)) do
        table.insert(axles, {label = axle.label, cells = {axle.ratio ~= nil and string.format("%.2f", axle.ratio) or "standing",
            axle.cap > 0 and string.format("%.2f", axle.cap) or "held", string.format("%.0f/%.0f %%", axle.share * 100, (1 - axle.share) * 100)}})
    end
    if #axles > 0 then
        table.insert(rows, {label = "Axles", kind = ROW.TABLE, heads = {"ratio to 1", "up to", "torque"}, lines = axles})
    end
    local draftLimit, draftForce = getActiveDraft(vehicle)
    table.insert(rows, itemsRow("Traction", {item("tool draft", draftLimit > 0
        and string.format("%.1f of %.1f kN", draftForce, draftLimit) or "no tool pulling"),
        item("slip", pct(spec.drivenWheelSlip)), item("ground grip", string.format("%.2f", spec.meanTyreGrip))}))
    local chassis = spec.systemWearNow.chassis or {}
    local impacts = spec.terrainImpacts.count
    table.insert(rows, itemsRow("Chassis", {item("impacts", impacts == 0 and "none"
        or string.format("%d, last -%.1f km/h", impacts, spec.terrainImpacts.lastSpeedLoss)),
        item("steering play", string.format("%.1f°", chassis.steerPlay or 0)), item("pull", string.format("%.1f°", chassis.steerPull or 0))}))

    local slowDownLevel = RMS_Config.MACHINE.AI_WORKER.SLOW_DOWN_LEVEL
    table.insert(rows, itemsRow("Overload", {item("", spec.overloadLevel > 0
        and pct(spec.overloadLevel / slowDownLevel) .. " of what slows a helper" or "none", spec.overloadLevel > slowDownLevel)}))
    groups["Drive"] = {rows = rows}
end

---Reads the harvest, header drive, PTO, attached tools, trip and worker
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table groups groups of the machine view by title
local function readWorkRows(vehicle, spec, groups)
    local rows = {}
    if spec.systems.harvest.enabled and not RMS_Utils.getIsSelfPropelledMower(vehicle) then
        local state = spec.harvestState or {}
        local effect = spec.faultEffects.HARVEST_GRAIN_LOSS
        local loss = math.clamp(effect ~= nil and effect.value or 0, 0, RMS_Config.SYSTEMS.HARVEST.MAX_GRAIN_LOSS)
        local harvestLoad = vehicle.spec_rmsHarvestLoad
        local load = harvestLoad ~= nil and harvestLoad.cropLoad or nil
        if load ~= nil and harvestLoad.isMotionApart then
            load = load + RMS_HarvestLoad.getPropulsionPower(vehicle) * RMS_Fluids.KW_TO_HP / state.enginePowerHp
        end
        local items = {item("kind", state.kind or RMS_Drivetrain.getHarvestKind(vehicle)),
            item("measured by", state.source == "rh" and "Realistic Harvesting" or "RMS"),
            item("engine carries", load ~= nil and pct(load) or "no harvest")}
        if spec.isHarvestRunning then
            table.insert(items, item("crop", tostring(state.crop):lower()))
            table.insert(items, item("flow", string.format("%.0f t/h", state.tonPerHour)))
            if state.source == "rms" and state.powerKw ~= nil then
                table.insert(items, item("harvest power", string.format("%.0f kW in the crop, %.0f kW turning empty", state.powerKw,
                    state.emptyKw)))
            end
            table.insert(items, item("rotary", string.format("%.0f kW", state.rotaryKw)))
            table.insert(items, item("work", pct(state.effort) .. " of full"))
            table.insert(items, item("chopper", string.format("%.0f kW", state.chopperKw)))
        else
            table.insert(items, item("state", "stopped"))
        end
        table.insert(items, item("harvested", string.format("%.0f t", state.tons or 0)))
        table.insert(items, item("grain lost to wear", string.format("%.1f %%", loss * 100)))
        table.insert(rows, itemsRow("Harvest", items))
    end
    local drive = spec.headerDrive
    if drive ~= nil then
        local header = drive.header
        local items = {item("header", header ~= nil and header:getFullName() or "none")}
        if header ~= nil then
            table.insert(items, item("driven", drive.isTurning and string.format("%.0f kW", drive.powerW / 1000) or "stopped"))
        end
        table.insert(items, item("starts", string.format("%d since the slip clutch was fitted", drive.starts)))
        if drive.starts > 0 then
            table.insert(items, item("last start", string.format("%s speed, %.0f kJ", pct(drive.lastStartShare), drive.lastStartJ / 1000)))
        end
        local isSeized = header ~= nil and RMS_Greasing.getIsLimiterSeized(header)
        table.insert(items, item("slip clutch", isSeized and "seized, grease the header" or "holds", isSeized))
        table.insert(rows, itemsRow("Header drive", items))
    end
    local hasPtoDisplay = RMS_Utils.getHasDashboardScreen(vehicle) and RMS_Utils.getHasPtoDisplay(vehicle)
    if hasPtoDisplay or spec.systems.pto.enabled then
        local items = {}
        if hasPtoDisplay then
            local isTurning, rpm = RMS_Utils.getPtoDisplay(vehicle)
            table.insert(items, item("state", isTurning and "on" or "off"))
            table.insert(items, item("speed", rpm ~= nil and string.format("%.0f rpm", rpm) or "-"))
        end
        if spec.systems.pto.enabled then
            local motor = vehicle:getMotor()
            local motorRpm = motor:getLastRealMotorRpm()
            local askedTorque = PowerConsumer.getTotalConsumedPtoTorque(vehicle)
            local asked = askedTorque / motor:getPtoMotorRpmRatio() * motorRpm * math.pi / 30
            local available = getCurvePower(motor, motorRpm)
            table.insert(items, item("asks", string.format("%.0f kW at the tools' set speeds", spec.ptoPower)))
            table.insert(items, item("at engine speed", available > 0
                and string.format("%.0f kW = %s of the power available", asked, pct(asked / available))
                or string.format("%.0f kW, no power available", asked)))
            table.insert(items, item("wear load", pct(spec.ptoUtilization)))
            table.insert(items, item("engagements", getPtoEngagements(spec)))
            for _, clutch in ipairs(PTO_CLUTCH_SLIPS) do
                local effect = spec.faultEffects[clutch.effectKey]
                if effect ~= nil then
                    table.insert(items, item(clutch.side .. " clutch", getPtoClutchHold(vehicle, spec, clutch, effect), true))
                end
            end
        end
        table.insert(rows, itemsRow("PTO", items))
    end
    local unit = RMS_TripFuel.getUnit(vehicle)
    table.insert(rows, itemsRow("Trip", {
        item("burnt", string.format("%.1f %s in %.1f h", spec.tripFuelLitres, unit, spec.tripEngineTime / 3600000)),
        item("worked", string.format("%.2f ha with %.1f %s", spec.tripWorkedHectares, spec.tripWorkFuelLitres, unit)),
        item("width", string.format("%.1f m", spec.tripWorkingWidth or 0))}))
    if vehicle:getIsAIActive() then
        table.insert(rows, itemsRow("Worker", {item("overload", string.format("%.2f", spec.aiWorkerOverload)),
            item("speed limit", spec.aiWorkerSpeedLimit ~= nil and string.format("%.1f km/h", spec.aiWorkerSpeedLimit) or "none"),
            item("throttle without moving", string.format("%.0f of %d s", spec.aiWorkerBlockedMs / 1000, RMS_Config.MACHINE.AI_WORKER.BLOCKED_SECONDS))}))
    end
    local addon = vehicle.spec_CVTaddon
    if RMS_Utils.hasAddonGearbox(vehicle) then
        table.insert(rows, itemsRow("CVT Addon", {item("damage", string.format("%.4f", addon.CVTdamage or 0)),
            item("damage warning", addon.forDBL_warndamage == 1 and "on" or "off"), item("heat warning", addon.forDBL_warnheat == 1 and "on" or "off"),
            item("high pressure", addon.forDBL_highpressure == 1 and "on" or "off")}))
    end
    groups["Work"] = {rows = rows}
end

---Reads the surroundings and the lights
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table groups groups of the machine view by title
local function readAround(vehicle, spec, groups)
    local rows = {itemsRow("Around", {item("place", vehicle:getIsOnField() and "on a field" or "off field"), item("dust", yesNo(spec.isRaisingDust)),
        item("ground wet", pct(g_currentMission.environment.weather:getGroundWetness())), item("roof", spec.isSheltered and "under a roof" or "outdoors"),
        item("weather", getWeatherName())})}
    if vehicle.spec_lights ~= nil then
        local mask, lit = vehicle:getLightsTypesMask(), {}
        for _, light in ipairs({{Lights.LIGHT_TYPE_DEFAULT, "road"}, {Lights.LIGHT_TYPE_WORK_BACK, "work back"},
            {Lights.LIGHT_TYPE_WORK_FRONT, "work front"}, {Lights.LIGHT_TYPE_HIGHBEAM, "high beam"}}) do
            if math.floor(mask / 2 ^ light[1]) % 2 == 1 then
                table.insert(lit, light[2])
            end
        end
        if vehicle:getBeaconLightsVisibility() then
            table.insert(lit, "beacon")
        end
        local turns = {[Lights.TURNLIGHT_LEFT] = "left signal", [Lights.TURNLIGHT_RIGHT] = "right signal", [Lights.TURNLIGHT_HAZARD] = "hazards"}
        if turns[vehicle:getTurnLightState()] ~= nil then
            table.insert(lit, turns[vehicle:getTurnLightState()])
        end
        local out = {}
        for partId in pairs(spec.machineFaults) do
            if partId:find("LIGHTS_FAILURE_SYMPTOM", 1, true) or partId:find("BEAM_FAILURE", 1, true) then
                table.insert(out, RMS_DebugReading.getPartName(partId))
            end
        end
        table.sort(out)
        table.insert(rows, itemsRow("Lights", {item("lit", #lit > 0 and table.concat(lit, ", ") or "off"),
            item("out", #out > 0 and table.concat(out, ", ") or "none")}))
    end
    groups["Around"] = {rows = rows}
end

---Reads the warranty and the part covers
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table groups groups of the machine view by title
local function readWarranty(vehicle, spec, groups)
    local months, hours = vehicle:getWarrantyLimits()
    local state = RealisticMechanicalSystems.getIsWithinWarrantyLimits(vehicle) and "active" or "expired"
    if vehicle.propertyState == VehiclePropertyState.LEASED then state = "lease" end
    if spec.warrantyVoided then state = "lost to a remap" end
    local readParts = getReadParts(spec)
    local rows = {itemsRow("Warranty", {item("plan", (spec.warrantyPlan == 1 and "factory" or "extension") .. ", " .. state),
        item("until age", string.format("%d months", months)), item("until meter", string.format("%d h of play", hours))})}
    for _, cover in ipairs({{"Part cover", spec.partWarranty, ""}, {"Used cover", spec.usedPartWarranty, ", parts only"}}) do
        local ids = {}
        for id, expiry in pairs(cover[2]) do
            -- the other parts tell it on their own line
            if vehicle.age < expiry and not readParts[id] then table.insert(ids, id) end
        end
        table.sort(ids)
        for _, id in ipairs(ids) do
            table.insert(rows, itemsRow(cover[1], {item(RMS_DebugReading.getPartName(id), string.format("until age %d months%s", cover[2][id], cover[3]))}))
        end
    end
    groups["Warranty"] = {rows = rows}
end

---Tells whether the machine or a tool it carries works
-- @param table vehicle vehicle
-- @return boolean isWorking true while one does
local function getIsWorking(vehicle)
    for _, child in ipairs(vehicle:getChildVehicles()) do
        if RMS_Greasing.getIsWorking(child) then
            return true
        end
    end
    return false
end

---Returns the state of a group: something wrong in it, running or at rest
-- @param table rows rows of the group
-- @param boolean isRunning true while what it reads runs
-- @return integer state RMS_DebugReading.STATE
local function getGroupState(rows, isRunning)
    for _, row in ipairs(rows) do
        for _, entry in ipairs(row.items or row.gauges or {}) do
            if entry.tone == TONE.ALERT or entry.alert then
                return STATE.ALERT
            end
        end
    end
    return isRunning and STATE.RUNNING or STATE.IDLE
end

---Reads the machine, group by group
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table reading reading being built
-- @param table? readCodes codes the controllers report, nil without power
local function readMachine(vehicle, spec, reading, readCodes)
    local groups = {}
    readHeat(vehicle, spec, groups)
    readAround(vehicle, spec, groups)
    readService(vehicle, spec, groups)
    reading.lean = readFluids(vehicle, spec, groups)
    readWarranty(vehicle, spec, groups)
    readExhaust(vehicle, spec, groups)
    readElectrical(vehicle, spec, groups, reading.alerts.lamps, readCodes)
    readStarting(vehicle, spec, groups)
    readDrive(vehicle, spec, groups)
    readWorkRows(vehicle, spec, groups)
    local isStarted, balance = vehicle:getIsMotorStarted(), spec.electricalBalance
    local isRunning = {["Starting"] = spec.startState ~= RMS_Start.STATE.IDLE, ["Drive"] = vehicle:getLastSpeed() > 0.5, ["Around"] = false,
        ["Work"] = isStarted and getIsWorking(vehicle), ["Traction battery"] = isStarted or RMS_ElectricDrive.getIsCharging(vehicle),
        ["Electrical"] = isStarted or balance ~= nil and balance.chargerOutA > 0}
    reading.machine = {}
    for _, title in ipairs(RMS_DebugReading.GROUPS) do
        local read = groups[title]
        if read ~= nil then
            local isGroupRunning = isRunning[title]
            if isGroupRunning == nil then
                isGroupRunning = isStarted
            end
            table.insert(reading.machine, {title = title, state = getGroupState(read.rows, isGroupRunning), rows = read.rows})
        end
    end
    reading.isRunning, reading.isElectric = isStarted, spec.isElectricMachine == true
    reading.trace = {engine = spec.coolantTemp, oil = spec.rawGearboxOilTemp or -99, load = isStarted and spec.engineWorkShare or 0}
    reading.tyres, reading.tools = readTyres(vehicle), readTools(vehicle, {})
    reading.hitch = #reading.tools > 0 and (spec.raisingMass > 0 and string.format("lifting %.1f t", spec.raisingMass)
        or spec.hasLoweredImplement and "lowered" or "raised") or ""
end

---Returns the reading of a machine
-- @param table vehicle vehicle
-- @return table reading reading
function RMS_DebugReading.read(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local reading = {}
    readHeader(vehicle, spec, reading)
    readSystems(vehicle, spec, reading)
    local readCodes = readFaults(vehicle, spec, reading)
    readWork(spec, reading)
    readMachine(vehicle, spec, reading, readCodes)
    return reading
end

---Finds a row of the machine view by its group and label
-- @param table reading reading
-- @param string title title of the group
-- @param string label label of the row
-- @return table? row row, nil when not found
-- @return table? group group of the row
-- @return integer? index index of the row in its group
function RMS_DebugReading.findRow(reading, title, label)
    for _, group in ipairs(reading.machine) do
        if group.title == title then
            for index, row in ipairs(group.rows) do
                if row.label == label then
                    return row, group, index
                end
            end
        end
    end
    return nil
end

---Puts the exhaust and the radiator dust this computer draws in a reading
-- @param table vehicle vehicle
-- @param table reading reading
function RMS_DebugReading.useLocalEffects(vehicle, reading)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec.isElectricMachine then
        return
    end
    for _, row in ipairs({readExhaustRows(spec)}) do
        local _, group, index = RMS_DebugReading.findRow(reading, "Exhaust", row.label)
        group.rows[index] = row
    end
    if spec.fanReversalTime > 0 then
        for _, entry in ipairs(RMS_DebugReading.findRow(reading, "Engine and heat", "Engine").items) do
            if entry.label == "reversible fan" then
                entry.value = getReversibleFanText(spec)
            end
        end
    end
end

-- Fixed field order; field names are not sent
local ROWS = {list = {fields = {{1, "string"}, {2, "string"}}}}
local STRINGS = {list = "string"}
local ITEMS = {list = {fields = {{"label", "string"}, {"value", "string"}, {"tone", "byte"}}}}
local SCHEMA = {fields = {
    {"name", "string"},
    {"kind", STRINGS},
    {"vitals", {fields = {{"condition", "string"}, {"lifeUsed", "string"}, {"reliability", "string"}, {"faults", "string"},
        {"faultsNote", "string"}}}},
    {"facts", ROWS},
    {"legend", {fields = {{"fullAfter", "float"}, {"horizon", "float"}}}},
    {"isRunning", "bool"},
    {"isElectric", "bool"},
    {"lean", "float"},
    {"trace", {fields = {{"engine", "float"}, {"oil", "float"}, {"load", "float"}}}},
    {"systems", {list = {fields = {{"name", "string"}, {"condition", "float"}, {"risk", "float"}, {"wearing", "float"}, {"normal", "float"},
        {"wearTaken", "float"}, {"shares", {list = {fields = {{"name", "string"}, {"share", "float"}}}}},
        {"parts", {list = {fields = {{"name", "string"}, {"wear", "float"}, {"chance", "float"}, {"isWorn", "bool"}, {"stage", "byte"},
        {"tick", "float"}, {"strain", "bool"}, {"causes", {list = {fields = {{"cause", "byte"}, {"share", "float"}}}}}, {"cover", "string"},
        {"renewed", "string"}}}}}}}}},
    {"absent", STRINGS},
    {"wearNow", {list = {fields = {{"system", "string"},
        {"causes", {list = {fields = {{"label", "string"}, {"measure", "string"}, {"rate", "float"}, {"isAlert", "bool"}}}}}}}}},
    {"faults", {list = {fields = {{"name", "string"}, {"system", "string"}, {"stage", "byte"}, {"stages", "byte"}, {"progress", "float"},
        {"next", "string"}, {"isSeen", "bool"}, {"flags", STRINGS}, {"notes", STRINGS}}}}},
    {"alerts", {fields = {{"state", "byte"}, {"lamps", {list = {fields = {{"id", "string"}, {"text", "string"}, {"color", "byte"}}}}},
        {"codes", STRINGS}, {"effects", ITEMS}}}},
    {"work", {fields = {{"isActive", "bool"}, {"title", "string"}, {"chips", STRINGS}, {"price", "string"}, {"progress", "float"},
        {"progressText", "string"}, {"repairs", STRINGS}, {"inspections", STRINGS}, {"renewed", ITEMS}}}},
    {"tyres", {list = {fields = {{"vehicle", "object"}, {"key", "string"}, {"owner", "string"}, {"place", "string"}, {"kind", "string"},
        {"tread", "string"}, {"left", "float"}, {"tone", "byte"}, {"items", ITEMS}, {"air", ITEMS}}}}},
    {"tools", {list = {fields = {{"name", "string"}, {"items", ITEMS}}}}},
    {"hitch", "string"},
    {"machine", {list = {fields = {{"title", "string"}, {"state", "byte"},
        {"rows", {list = {fields = {{"label", "string"}, {"kind", "byte"}, {"items", ITEMS}, {"net", "float"}, {"unit", "string"},
        {"flows", {list = {fields = {{"name", "string"}, {"value", "float"}, {"isCooling", "bool"}}}}},
        {"gauges", {list = {fields = {{"label", "string"}, {"share", "float"}, {"value", "string"}, {"note", "string"}, {"alert", "bool"}}}}},
        {"caption", "string"}, {"remaining", "float"}, {"left", "string"}, {"overdue", "bool"}, {"renewed", "string"}, {"heads", STRINGS},
        {"lines", {list = {fields = {{"label", "string"}, {"cells", STRINGS}}}}}}}}}}}}}
}}

local EMPTY = {string = "", float = 0, byte = 0}

---Writes a value by its schema
-- @param integer streamId stream id
-- @param any schema schema of the value
-- @param any value value
local function writeValue(streamId, schema, value)
    if schema == "string" or schema == "float" or schema == "byte" then
        if value == nil then
            value = EMPTY[schema]
        end
        if schema == "string" then
            streamWriteString(streamId, value)
        elseif schema == "float" then
            streamWriteFloat32(streamId, value)
        else
            streamWriteUInt8(streamId, value)
        end
    elseif schema == "bool" then
        streamWriteBool(streamId, value == true)
    elseif schema == "object" then
        NetworkUtil.writeNodeObjectId(streamId, value)
    elseif schema.list ~= nil then
        value = value or {}
        streamWriteUInt16(streamId, #value)
        for _, entry in ipairs(value) do
            writeValue(streamId, schema.list, entry)
        end
    else
        value = value or {}
        for _, field in ipairs(schema.fields) do
            writeValue(streamId, field[2], value[field[1]])
        end
    end
end

---Reads a value by its schema
-- @param integer streamId stream id
-- @param any schema schema of the value
-- @return any value value
local function readValue(streamId, schema)
    if schema == "string" then
        return streamReadString(streamId)
    elseif schema == "float" then
        return streamReadFloat32(streamId)
    elseif schema == "bool" then
        return streamReadBool(streamId)
    elseif schema == "byte" then
        return streamReadUInt8(streamId)
    elseif schema == "object" then
        return NetworkUtil.readNodeObjectId(streamId)
    elseif schema.list ~= nil then
        local entries = {}
        for index = 1, streamReadUInt16(streamId) do
            entries[index] = readValue(streamId, schema.list)
        end
        return entries
    end
    local value = {}
    for _, field in ipairs(schema.fields) do
        value[field[1]] = readValue(streamId, field[2])
    end
    return value
end

---Writes a reading to a stream
-- @param integer streamId stream id
-- @param table reading reading
function RMS_DebugReading.writeStream(streamId, reading)
    writeValue(streamId, SCHEMA, reading)
end

---Reads a reading from a stream
-- @param integer streamId stream id
-- @return table reading reading
function RMS_DebugReading.readStream(streamId)
    return readValue(streamId, SCHEMA)
end
