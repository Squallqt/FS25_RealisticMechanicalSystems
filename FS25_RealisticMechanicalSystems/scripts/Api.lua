-- Copyright © 2026 Squallqt. All rights reserved.

---Readings other mods may take from RMS: what the player already knows of a machine
RMS_Api = {}

RMS_Api.VERSION = 1

RMS_Api.LAMPS = {
    engineOil = "oil", battery = "battery", coolant = "coolant", engine = "engine", brakes = "brakes", parkBrake = "parkBrake",
    preheat = "preheat", particulateFilter = "dpf", adBlue = "adBlue", service = "service", gearboxOil = "transmission",
    gearbox = "gearbox", pto = "pto", frontDrive = "frontDrive", diffLock = "diffLock", fanReversal = "fanReversal",
    tractionBattery = "tractionBattery", limitedPower = "limitedPower", warning = "warning"
}

local TYRE_JOBS = {
    [RMS_TyreWorkshop.JOB.NEW] = "replace", [RMS_TyreWorkshop.JOB.REPAIR] = "repair", [RMS_TyreWorkshop.JOB.PRESSURE] = "inflate"
}

---Returns the state of a machine RMS follows
-- @param table vehicle vehicle
-- @return table? spec RMS specialization of the vehicle, nil while it loads or without RMS
local function getTrackedSpec(vehicle)
    local spec = RMS_Breakdowns.getLoadedSpec(vehicle)
    return spec ~= nil and not spec.isUntracked and spec or nil
end

---Tells whether RMS follows a machine
-- @param table vehicle vehicle
-- @return boolean isTracked true when it does
function RMS_Api.getIsTracked(vehicle)
    return getTrackedSpec(vehicle) ~= nil
end

---Returns the lamps a machine carries, blinking with its dashboard while that one is drawn
-- @param table vehicle vehicle
-- @return table? lamps "OFF", "AMBER", "RED", "GREEN" or "BLUE" by RMS_Api.LAMPS name, nil on a machine RMS does not follow
function RMS_Api.getLamps(vehicle)
    if getTrackedSpec(vehicle) == nil then
        return nil
    end
    local colors, lamps = RMS_Hud.readShownLamps(vehicle), {}
    for name, id in pairs(RMS_Api.LAMPS) do
        lamps[name] = colors[id]
    end
    return lamps
end

---Returns the gauges a machine shows now, none without power
-- @param table vehicle vehicle
-- @return table? gauges coolantTemperature and gearboxOilTemperature (°C), voltage (V), engineLoad (0 to 1), each nil when not shown
function RMS_Api.getGauges(vehicle)
    local spec = getTrackedSpec(vehicle)
    if spec == nil then
        return nil
    end
    local gauges, motorState = {}, vehicle:getMotorState()
    if not RMS_Hud.getIsPowered(motorState, RMS_Electrical.getIsUnpowered(vehicle)) then
        return gauges
    end
    gauges.coolantTemperature = spec.coolantTemp
    if RMS_Hud.getHasScreen(vehicle) then
        gauges.voltage = RMS_Electrical.getCircuitVoltage(vehicle)
        gauges.engineLoad = motorState == MotorState.ON and RMS_Utils.getEngineLoadShare(vehicle) or 0
    end
    if RMS_Hud.getHasReading(vehicle, "transmission") then
        gauges.gearboxOilTemperature = RMS_Hud.getGearboxOilTemperature(spec)
    end
    return gauges
end

---Returns the drivetrain of a machine, with or without power
-- @param table vehicle vehicle
-- @return table? drivetrain fourWheelDrive, differentialLock, isAutomatic and parkBrake, each nil on a machine without it
function RMS_Api.getDrivetrain(vehicle)
    if getTrackedSpec(vehicle) == nil then
        return nil
    end
    local drivetrain = {}
    if RMS_Drivetrain.getIsAvailable(vehicle) then
        local state = RMS_Drivetrain.getState(vehicle)
        drivetrain.differentialLock, drivetrain.isAutomatic = state.diffLockEngaged, state.driveMode == RMS_Drivetrain.MODE.AUTO
        if RMS_Drivetrain.getHasCenterDifferential(vehicle) then
            drivetrain.fourWheelDrive = RMS_Drivetrain.getIsFrontAxleDriven(vehicle)
        end
    end
    if RMS_Drivetrain.getIsParkBrakeManaged(vehicle) then
        drivetrain.parkBrake = RMS_Drivetrain.getIsParkBrakeEngaged(vehicle)
    end
    return drivetrain
end

---Returns the condition the workshop shows, read in the last complete inspection while it holds, else in the last one
-- @param table vehicle vehicle
-- @return table? report condition (0 to 1), text, isComplete, systems (condition by system), hours of work since and isOutdated
function RMS_Api.getReportedCondition(vehicle)
    local spec = getTrackedSpec(vehicle)
    if spec == nil then
        return nil
    end
    local report, hours, isOutdated = RealisticMechanicalSystems.getReferenceReport(vehicle)
    if report == nil then
        return nil
    end
    local isComplete, systems = RealisticMechanicalSystems.getIsFullReport(report), {}
    for systemId in pairs(spec.systems) do
        local system = report.stateThen.systems[systemId]
        if system ~= nil and system.enabled ~= false and RealisticMechanicalSystems.getIsSystemFollowed(spec, systemId) then
            systems[systemId] = RMS_Utils.getConditionRingRatio(system.condition, isComplete)
        end
    end
    local condition = report.stateThen.condition
    return { condition = RMS_Utils.getConditionRingRatio(condition, isComplete), text = RMS_Utils.describeCondition(condition, isComplete),
        isComplete = isComplete, systems = systems, hours = hours, isOutdated = isOutdated }
end

---Returns the breakdowns the player found on a machine
-- @param table vehicle vehicle
-- @return table? faults name, stageText, stage and stageCount of each, nil on a machine RMS does not follow
function RMS_Api.getKnownFaults(vehicle)
    if getTrackedSpec(vehicle) == nil then
        return nil
    end
    local faults = {}
    for faultId, fault in pairs(vehicle:getMachineFaults()) do
        local definition = RMS_Breakdowns.DEFINITIONS[faultId]
        if fault.isVisible and definition.isPartFault then
            local stageText = RMS_Utils.getBreakdownTexts(vehicle, faultId, fault)
            table.insert(faults, { name = RMS_Utils.getBreakdownPartName(faultId, vehicle), stageText = stageText, stage = fault.stage,
                stageCount = #definition.stages })
        end
    end
    return faults
end

---Returns when the next service of a machine falls due
-- @param table vehicle vehicle
-- @return table? service text, isOverdue, and hoursLeft or monthsLeft, the limit reached first, negative once overdue
function RMS_Api.getNextService(vehicle)
    local service = getTrackedSpec(vehicle) ~= nil and vehicle:getNextService() or nil
    if service == nil then
        return nil
    end
    return { text = RMS_Utils.formatNextService(vehicle, service, true), isOverdue = service.isOverdue,
        hoursLeft = not service.isByDate and service.timeLeft or nil, monthsLeft = service.isByDate and service.timeLeft or nil }
end

---Returns the greasing of a machine or an implement
-- @param table vehicle machine or implement
-- @return table? greasing duePoints, totalPoints and status "done", "due" or "late", nil without grease points
function RMS_Api.getGreasing(vehicle)
    local spec = RMS_Greasing.getSpec(vehicle)
    if spec == nil or spec.isUntracked or not spec.needsGreasing then
        return nil
    end
    return { duePoints = RMS_Greasing.getDuePoints(vehicle), totalPoints = RMS_Greasing.getTotalPoints(vehicle),
        status = RMS_Greasing.getStatus(vehicle) }
end

---Returns the state of the tyres and tracks of a machine or an implement, the most worn of each axle
-- @param table vehicle machine or implement
-- @return table tyres name, position, isTrack, text and job (replace, repair, inflate or nil) of each, empty without tyre wear
function RMS_Api.getTyres(vehicle)
    local tyres = {}
    for _, reading in ipairs(RMS_TyreWorkshop.readGroups(vehicle)) do
        table.insert(tyres, { name = reading.name, position = reading.position, isTrack = reading.isTrack,
            text = g_i18n:getText(reading.status), job = TYRE_JOBS[reading.job] })
    end
    return tyres
end

---Returns the work a workshop does on a machine
-- @param table vehicle vehicle
-- @return table? work text and hoursLeft (hours on the clock), nil on a machine out of the workshop
function RMS_Api.getWorkshop(vehicle)
    if getTrackedSpec(vehicle) == nil or not vehicle:getIsInWorkshop() then
        return nil
    end
    return { text = RMS_Utils.formatServiceState(vehicle:getWorkshopStatus()), hoursLeft = vehicle:getWorkshopDuration() }
end

---Returns the peak power of an engine, the loss of a breakdown or a worn part left out
-- @param table vehicle vehicle
-- @return float? power power its software and its derates leave now (kW), nil on a machine RMS does not follow
-- @return float? stockPower power with the stock software (kW)
function RMS_Api.getEnginePower(vehicle)
    local spec = getTrackedSpec(vehicle)
    if spec == nil then
        return nil, nil
    end
    local motor = vehicle:getMotor()
    local stockPower = motor.peakMotorPower
    local power = stockPower * RMS_EngineRemap.getTorqueFactor(vehicle) * RMS_Breakdowns.getTorqueLimit(vehicle)
    if spec.engineRpmCap ~= nil then
        power = math.min(power, RMS_Utils.getCurvePeakPower(motor) / RMS_Breakdowns.getFaultTorqueShare(vehicle))
    end
    return power, stockPower
end
