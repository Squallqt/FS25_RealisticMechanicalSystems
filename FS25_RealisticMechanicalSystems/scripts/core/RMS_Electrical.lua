-- Copyright © 2026 Squallqt. All rights reserved.

---Low-voltage electrical system
RMS_Electrical = {}

RMS_Electrical.CABLE_PULL_SPEED = 1 -- km/h of a machine that takes the jumper cables off
RMS_Electrical.CABLE_MOVE = 0.02 -- m an end of a linked machine moves by, however slowly, before the length of its cables is looked at again

local DAY_MS = 24 * 60 * 60 * 1000
local HOUR_MS = 60 * 60 * 1000
local MIN_CAPACITY_AH = 0.01
-- Substep linked batteries to limit charge-transfer overshoot
local PAIR_STEP_MS = 30000
local PAIR_MAX_STEPS = 120
local LINK_ENDS = { 2, -2 } -- m ahead of the middle of a machine, places that tell where it stands and how it is turned
local WEAK_BATTERY_STAGE = 1
local EMPTY_BATTERY_STAGE = 2

local interpolate = RMS_Utils.interpolate

---Returns the value of the first step reaching x
-- @param table steps steps {up to x, value}
-- @param float x x
-- @return any? value value, nil past the last step
local function pickStep(steps, x)
    for _, step in ipairs(steps) do
        if x <= step[1] then
            return step[2]
        end
    end
end

---Returns a value rounded to a catalogue step
-- @param float value value
-- @param float step step
-- @return float value value rounded
local function toCatalogueStep(value, step)
    return math.floor(value / step + 0.5) * step
end

---Tells whether no configuration hides a lamp of the machine
-- @param table vehicle vehicle
-- @param entityId node node of the lamp
-- @return boolean isMounted true when no configuration hides it
function RMS_Electrical.getIsLampMounted(vehicle, node)
    local isComponent = false
    while node ~= 0 and not isComponent do
        if not getVisibility(node) then
            return false
        end
        for _, component in ipairs(vehicle.components) do
            isComponent = isComponent or component.node == node
        end
        node = getParent(node)
    end
    return true
end

---Tells whether one of the lights is mounted
-- @param table vehicle vehicle
-- @param table lights lights
-- @return boolean holdsLamp true when one is mounted
local function getHoldsMountedLamp(vehicle, lights)
    for _, light in ipairs(lights) do
        if RMS_Electrical.getIsLampMounted(vehicle, light.node) then
            return true
        end
    end
    return false
end

---Tells whether the machine carries turn lights
-- @param table vehicle vehicle
-- @return boolean carriesTurnLights true with turn lights
function RMS_Electrical.getCarriesTurnLights(vehicle)
    local spec = vehicle.spec_lights
    if spec == nil then
        return false
    end
    if getHoldsMountedLamp(vehicle, spec.staticLights.turnLightsLeft) then
        return true
    end
    for _, profile in pairs(spec.realLights) do
        if getHoldsMountedLamp(vehicle, profile.turnLightsLeft) then
            return true
        end
    end
    return false
end

---Returns the number of beacons on the machine
-- @param table vehicle vehicle
-- @return integer count number of beacons
function RMS_Electrical.getMountedBeaconCount(vehicle)
    if vehicle.spec_lights == nil then
        return 0
    end
    local count = 0
    for _, beaconLight in ipairs(vehicle.spec_lights.beaconLights) do
        if beaconLight.linkNode ~= nil and RMS_Electrical.getIsLampMounted(vehicle, beaconLight.linkNode)
            or beaconLight.linkNode == nil and getHoldsMountedLamp(vehicle, beaconLight.staticLights) then
            count = count + 1
        end
    end
    return count
end

---Sizes the circuit of a machine from its family, its power and its year
-- @param table vehicle vehicle
-- @return table rating ratings of the circuit
function RMS_Electrical.resolveRating(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local C = RMS_Config.ELECTRICAL
    local law = C.RATING
    local family = RMS_Fluids.getProfileName(vehicle)
    local power = math.clamp(RMS_Fluids.getEnginePower(vehicle), law.POWER_RANGE_HP[1], law.POWER_RANGE_HP[2])
    local year = math.clamp(spec.year, law.YEAR_RANGE[1], law.YEAR_RANGE[2])

    ---Returns a rating at the power and the year of the machine
    -- @param table entry base, power exponent and decade factor of the rating
    -- @return float value rating
    local function size(entry)
        return entry.base * (power / 100) ^ entry.powerExponent * entry.decadeFactor ^ ((year - 2000) / 10)
    end

    local is24V = law.SYSTEM_24V_FAMILIES[family] or family == "WHEEL_LOADER" and power > law.WHEEL_LOADER_24V_ABOVE_HP
    local series = is24V and 2 or 1
    local rating = { seriesBatteries = series }
    if family == "ROAD_LIGHT" then
        rating.alternatorA = law.ROAD_LIGHT.alternatorA
        rating.ratedCapacityAh = law.ROAD_LIGHT.ratedCapacityAh
        rating.starterKw = law.ROAD_LIGHT.starterKw
    else
        local alternatorA = family == "TELEHANDLER" and law.TELEHANDLER_ALTERNATOR_A or size(law.ALTERNATOR_A)
        rating.alternatorA = toCatalogueStep(alternatorA / series, law.ALTERNATOR_STEP_A)
        rating.ratedCapacityAh = is24V and law.BATTERY_24V_AH or toCatalogueStep(size(law.BATTERY_AH), law.BATTERY_STEP_AH)
        rating.starterKw = size(law.STARTER_KW)
    end

    rating.hasCalculators = RMS_DiagnosticTool.getHasControllers(vehicle)
    rating.restingLoadA = (rating.hasCalculators and C.BASE_LOAD_ECU_A or C.BASE_LOAD_A) / series

    local workLamps
    if year < 1990 then
        workLamps = C.WORK_LAMPS_BEFORE_1990
    elseif year < 2012 then
        workLamps = C.WORK_LAMPS_BEFORE_2012
    else
        workLamps = pickStep(C.WORK_LAMPS_BY_POWER, power)
    end
    if family == "HARVESTER" or family == "FORAGE_HARVESTER" then
        workLamps = workLamps * C.WORK_LAMPS_HARVESTER_FACTOR
    end
    local lampW = year < C.LED_YEARS.FRONT_WORK_LIGHTS_FAILURE and C.WORK_LAMP_HALOGEN_W or C.WORK_LAMP_LED_W
    rating.workLightsSideA = workLamps / 2 * lampW / (C.LAMP_VOLTAGE_V * series)
    local beaconA = year < C.LED_YEARS.BEACON_LIGHTS_FAILURE and C.BEACON_HALOGEN_A or C.BEACON_LED_W / C.LAMP_VOLTAGE_V
    rating.beaconsA = RMS_Electrical.getMountedBeaconCount(vehicle) * beaconA / series
    local turnLampW = year < C.LED_YEARS.TURN_LIGHTS_FAILURE and C.TURN_LAMP_BULB_W or C.TURN_LAMP_LED_W
    rating.turnLightsSideA = RMS_Electrical.getCarriesTurnLights(vehicle)
        and C.TURN_LAMPS_PER_SIDE * turnLampW * C.TURN_LIGHT_DUTY / (C.LAMP_VOLTAGE_V * series) or 0
    local glowPlugs = family == "ROAD_LIGHT" and law.ROAD_LIGHT.glowPlugs or pickStep(C.GLOW_PLUGS_BY_POWER, power)
    rating.glowPlugsA = glowPlugs * C.GLOW_PLUG_A / series

    local curve, resistance, current = C.OCV_CURVE, C.INTERNAL_RESISTANCE_CURVE, C.STARTER_CURRENT_CURVE
    rating.starterRatedA = rating.starterKw * current[#current][2] / series
    rating.referenceCrankingV = (curve[#curve][2]
        - rating.starterRatedA * resistance[#resistance][2] / rating.ratedCapacityAh) * series

    return rating
end

---Returns the resting voltage of the batteries at a charge
-- @param table rating ratings of the circuit
-- @param float soc state of charge, 0 to 1
-- @return float voltage voltage (V)
local function getRestingVoltage(rating, soc)
    return interpolate(RMS_Config.ELECTRICAL.OCV_CURVE, soc) * rating.seriesBatteries
end
RMS_Electrical.getRestingVoltage = getRestingVoltage

---Sizes the circuit and settles the voltmeter on the resting voltage
-- @param table vehicle vehicle
function RMS_Electrical.initializeVehicle(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.electricalRating = RMS_Electrical.resolveRating(vehicle)

    local restingV = getRestingVoltage(spec.electricalRating, spec.batteryCharge)
    spec.circuitVoltage = restingV
end

---Returns the healthy charging output at the current speed
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param boolean isRunning true while the engine runs
-- @return float current current (A)
local function getHealthyGeneratorOutput(vehicle, spec, isRunning)
    local ratedA = spec.electricalRating.alternatorA

    if spec.isElectricMachine then
        return (isRunning or RMS_ElectricDrive.getIsCharging(vehicle)) and ratedA or 0
    end
    if not isRunning then
        return 0
    end

    local idleFactor = RMS_Config.ELECTRICAL.ALTERNATOR_IDLE_FACTOR
    return ratedA * (idleFactor + (1 - idleFactor) * RMS_Utils.getMotorRpmShareAboveIdle(vehicle))
end

---Returns the currents the consumers draw
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param boolean isRunning true while the engine runs
-- @param boolean starterTurns true while the starter turns
-- @param float airTempC ambient temperature (deg C)
-- @return table loads current of each consumer (A)
local function getLoads(vehicle, spec, isRunning, starterTurns, airTempC)
    local C = RMS_Config.ELECTRICAL
    local rating = spec.electricalRating
    local series = rating.seriesBatteries
    local loads = { base = 0, cab = 0, lights = 0, starter = 0, preheat = 0 }

    if isRunning then
        loads.base = rating.restingLoadA
        loads.cab = (C.CAB_FAN_A + (airTempC > C.AIR_CONDITIONING_MIN_TEMP_C and C.AIR_CONDITIONING_A or 0)) / series
    end

    if vehicle.spec_lights ~= nil then
        -- Light types: 0 road, 1 rear work, 2 front work
        local mask = vehicle:getLightsTypesMask()
        if mask % 2 == 1 then
            loads.lights = C.ROAD_LIGHTS_A / series
        end
        if math.floor(mask / 2) % 2 == 1 then
            loads.lights = loads.lights + rating.workLightsSideA
        end
        if math.floor(mask / 4) % 2 == 1 then
            loads.lights = loads.lights + rating.workLightsSideA
        end
        if vehicle:getBeaconLightsVisibility() then
            loads.lights = loads.lights + rating.beaconsA
        end
        local turnLightState = vehicle:getTurnLightState()
        if turnLightState == Lights.TURNLIGHT_HAZARD then
            loads.lights = loads.lights + 2 * rating.turnLightsSideA
        elseif turnLightState ~= Lights.TURNLIGHT_OFF then
            loads.lights = loads.lights + rating.turnLightsSideA
        end
    end

    if starterTurns then
        loads.starter = rating.starterKw * interpolate(C.STARTER_CURRENT_CURVE, airTempC) / series
    end
    if RMS_Preheat.isHeating(vehicle) and not starterTurns and RMS_Preheat.getGlowPlugFailureSeverity(vehicle) < 4 then
        loads.preheat = rating.glowPlugsA
    end

    loads.total = loads.base + loads.cab + loads.lights + loads.starter + loads.preheat
    return loads
end

---Returns the circuit of a machine at this instant
-- @param table vehicle vehicle
-- @param boolean? isStarting true while the starter turns
-- @return table node circuit
local function buildNode(vehicle, isStarting)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local C = RMS_Config.ELECTRICAL
    local rating = spec.electricalRating
    local airTempC = RMS_Utils.getAmbientTemperature()
    local isRunning = vehicle:getIsMotorStarted()
    local starterTurns = not spec.isElectricMachine and (isStarting or RMS_Start.getIsCranking(vehicle))
    local usableAh = math.max(rating.ratedCapacityAh * spec.batteryShare, MIN_CAPACITY_AH)

    local node = {
        rating = rating,
        airTempC = airTempC,
        isRunning = isRunning,
        starterTurns = starterTurns,
        usableAh = usableAh,
        soc = spec.batteryShare > 0 and spec.batteryCharge or 0,
        hasBattery = spec.batteryShare > 0,
        floorSoc = interpolate(C.INACCESSIBLE_CHARGE_CURVE, airTempC),
        resistanceOhm = interpolate(C.INTERNAL_RESISTANCE_CURVE, airTempC) / usableAh * rating.seriesBatteries
            * (1 + (C.EMPTY_RESISTANCE_FACTOR - 1) * (1 - spec.batteryCharge)),
        circuitOhm = spec.circuitResistanceFactor * C.CIRCUIT_ADMISSIBLE_DROP_V * rating.seriesBatteries / rating.starterRatedA,
        generatorA = 0,
        healthyGeneratorA = 0,
        chargerA = 0,
        chargerOutA = 0,
        loads = { base = 0, cab = 0, lights = 0, starter = 0, preheat = 0, total = 0 }
    }

    if not spec.batteryIsolated then
        node.loads = getLoads(vehicle, spec, isRunning, starterTurns, airTempC)
        node.healthyGeneratorA = getHealthyGeneratorOutput(vehicle, spec, isRunning)
        node.generatorA = node.healthyGeneratorA * spec.alternatorShare
        if isStarting and spec.isElectricMachine and not isRunning then
            node.loads.total = node.loads.total + rating.restingLoadA
        end
    end

    if vehicle.isServer and spec.batteryCharger ~= nil then
        node.chargerA = RMS_BatteryCharger.getAvailableCurrent(vehicle, starterTurns)
    end
    -- an external supply can recharge below the cold limit
    node.reachSoc = node.chargerA > 0 and 0 or node.floorSoc

    return node
end

---Returns the charge current the battery accepts
-- @param table node circuit
-- @return float current current (A)
local function getAcceptance(node)
    local C = RMS_Config.ELECTRICAL
    if not node.hasBattery or node.soc >= 1 then
        return 0
    end

    local rate = node.soc < C.CHARGE_TOPPING_SOC and C.CHARGE_ACCEPTANCE_BULK or C.CHARGE_ACCEPTANCE_TOPPING
    return rate * node.usableAh
end

---Solves the battery current and the voltage of a circuit
-- @param table node circuit
local function solveNode(node)
    local restingV = getRestingVoltage(node.rating, node.soc)
    local shortfallA = node.loads.total - node.generatorA - node.chargerA

    if shortfallA <= 0 then
        node.batteryA = math.min(-shortfallA, getAcceptance(node))
        local isFed = node.generatorA + node.chargerA > 0
        node.voltageV = isFed and RMS_Config.ELECTRICAL.REGULATED_VOLTAGE_V * node.rating.seriesBatteries
            or (node.hasBattery and restingV or 0)
        node.chargerOutA = math.max(node.loads.total + node.batteryA - node.generatorA, 0)
    elseif node.soc > node.reachSoc then
        node.batteryA = -shortfallA
        node.voltageV = math.max(restingV - shortfallA * (node.resistanceOhm + node.circuitOhm), 0)
        node.chargerOutA = node.chargerA
    else
        node.batteryA = 0
        node.voltageV = 0
        node.chargerOutA = node.chargerA
    end
end

---Advances the charge of a circuit over hours, through its charge stages
-- @param table node circuit
-- @param float hours hours
local function advanceNode(node, hours)
    local C = RMS_Config.ELECTRICAL

    for _ = 1, 3 do
        solveNode(node)
        if hours <= 0 or node.batteryA == 0 then
            return
        end

        local targetSoc = node.reachSoc
        if node.batteryA > 0 then
            targetSoc = node.soc < C.CHARGE_TOPPING_SOC and C.CHARGE_TOPPING_SOC or 1
        end

        local legHours = (targetSoc - node.soc) * node.usableAh / node.batteryA
        if legHours > hours then
            node.soc = node.soc + node.batteryA * hours / node.usableAh
            hours = 0
        else
            node.soc = targetSoc
            hours = hours - legHours
        end
    end

    solveNode(node)
end

---Solves the currents and voltages of two circuits linked by cables
-- @param table a first circuit
-- @param table b second circuit
local function solvePair(a, b)
    local C = RMS_Config.ELECTRICAL
    local nodes = { a, b }
    local demandA = {}
    local generatorA = a.generatorA + b.generatorA

    for index, node in ipairs(nodes) do
        node.restingV = getRestingVoltage(node.rating, node.soc)
        node.acceptA = getAcceptance(node)
        demandA[index] = node.loads.total - node.generatorA
    end
    -- a live partner can recharge below the cold limit
    local isLive = { a.soc > a.floorSoc or a.generatorA > 0, b.soc > b.floorSoc or b.generatorA > 0 }
    a.reachSoc = isLive[2] and 0 or a.floorSoc
    b.reachSoc = isLive[1] and 0 or b.floorSoc

    local totalA = demandA[1] + demandA[2]
    if totalA <= 0 and generatorA > 0 then
        local acceptA = a.acceptA + b.acceptA
        local share = acceptA > 0 and math.min(-totalA / acceptA, 1) or 0
        for _, node in ipairs(nodes) do
            node.batteryA = node.acceptA * share
            node.voltageV = C.REGULATED_VOLTAGE_V * node.rating.seriesBatteries
        end
        return
    end

    local conductance = { a.hasBattery and 1 / a.resistanceOhm or 0, b.hasBattery and 1 / b.resistanceOhm or 0 }
    local cable = 1 / C.JUMPER_CABLE_RESISTANCE_OHM
    local fixedA = { 0, 0 }
    local voltageV = { 0, 0 }

    for _ = 1, 3 do
        local m11, m22 = conductance[1] + cable, conductance[2] + cable
        local r1 = conductance[1] * a.restingV - demandA[1] - fixedA[1]
        local r2 = conductance[2] * b.restingV - demandA[2] - fixedA[2]
        local determinant = m11 * m22 - cable * cable
        if determinant <= 0 then
            voltageV[1], voltageV[2] = 0, 0
            break
        end
        voltageV[1] = (r1 * m22 + cable * r2) / determinant
        voltageV[2] = (m11 * r2 + cable * r1) / determinant

        local isSettled = true
        for index, node in ipairs(nodes) do
            if conductance[index] > 0 then
                local batteryA = conductance[index] * (voltageV[index] - node.restingV)
                if batteryA < 0 and node.soc <= node.reachSoc then
                    conductance[index], fixedA[index], isSettled = 0, 0, false
                elseif batteryA > node.acceptA then
                    conductance[index], fixedA[index], isSettled = 0, node.acceptA, false
                end
            end
        end
        if isSettled then
            break
        end
    end

    for index, node in ipairs(nodes) do
        node.batteryA = conductance[index] > 0 and conductance[index] * (voltageV[index] - node.restingV) or fixedA[index]
        node.voltageV = math.max(voltageV[index] - math.max(demandA[index], 0) * node.circuitOhm, 0)
    end
end

---Advances the charge of two linked circuits in substeps
-- @param table a first circuit
-- @param table b second circuit
-- @param float elapsedMs time elapsed (ms)
local function advancePair(a, b, elapsedMs)
    local steps = math.clamp(math.ceil(elapsedMs / PAIR_STEP_MS), 1, PAIR_MAX_STEPS)
    local stepHours = elapsedMs / HOUR_MS / steps

    for _ = 1, steps do
        solvePair(a, b)
        for _, node in ipairs({ a, b }) do
            local soc = node.soc + node.batteryA * stepHours / node.usableAh
            if node.batteryA < 0 then
                soc = math.max(soc, node.reachSoc)
            end
            node.soc = math.clamp(soc, 0, 1)
        end
    end

    solvePair(a, b)
end

---Returns the time elapsed for the circuit and the calendar days elapsed
-- @param table spec RMS specialization of the vehicle
-- @param float dt time of the step (ms)
-- @param boolean isWorking true while the circuit works
-- @return float elapsedMs time elapsed for the circuit (ms)
-- @return float days calendar days elapsed, a game month lasting a calendar month
local function getElapsed(spec, dt, isWorking)
    local worldTime = RMS_Thermal.getWorldTimeMS()
    local previousTime = spec._electricalWorldTime
    spec._electricalWorldTime = worldTime

    local worldElapsedMs = previousTime ~= nil and math.max(worldTime - previousTime, 0) or 0
    local days = worldElapsedMs / DAY_MS * RMS_Config.MACHINE.DAYS_PER_MONTH / g_currentMission.environment.daysPerPeriod

    return isWorking and dt or worldElapsedMs, days
end

---Returns the current drawn with the engine off
-- @param table spec RMS specialization of the vehicle
-- @return float current current of one battery (A)
local function getRestingDraw(spec)
    local C = RMS_Config.ELECTRICAL
    local rating = spec.electricalRating
    return ((rating.hasCalculators and C.STANDBY_A or 0) + spec.circuitLeakageFactor * C.LEAKAGE_FAULT_A) / rating.seriesBatteries
end
RMS_Electrical.getRestingDraw = getRestingDraw

---Takes the self discharge and the resting draw off the charge
-- @param table node circuit
-- @param table spec RMS specialization of the vehicle
-- @param float days calendar days elapsed
local function applyCalendarLosses(node, spec, days)
    if not node.hasBattery then
        return
    end

    local C = RMS_Config.ELECTRICAL
    local warmth = (node.airTempC - C.SELF_DISCHARGE_REFERENCE_TEMP_C) / C.SELF_DISCHARGE_DOUBLING_C
    local yearShare = days / (12 * RMS_Config.MACHINE.DAYS_PER_MONTH)
    node.soc = math.max(node.soc - C.SELF_DISCHARGE_PER_YEAR * 2 ^ warmth * yearShare / spec.batteryShare, 0)

    if not node.isRunning and not spec.batteryIsolated and node.soc > node.floorSoc then
        local drawn = getRestingDraw(spec) * days * 24 / node.usableAh
        node.soc = math.max(node.soc - drawn, node.floorSoc)
    end
end

---Ages the battery by the game months gone since the last step
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function updateBatteryAge(vehicle, spec)
    local age = vehicle.age
    local previousAge = spec.batteryAgeStamp
    spec.batteryAgeStamp = age
    local id = "BATTERY_PLATE_SULFATE"
    local wear = spec.partWear[id]
    if previousAge == nil or age <= previousAge or wear == nil or RealisticMechanicalSystems.isMissionVehicle(vehicle) then
        return
    end

    local addedWear = (age - previousAge) / RMS_Config.ELECTRICAL.BATTERY_LIFE_MONTHS
    local causes = spec.partCauseWear[id]
    if causes ~= nil then
        causes.base = (causes.base or 0) + addedWear
    end
    spec.partDrawnWear[id] = wear
    spec.partWear[id] = wear + addedWear
    RealisticMechanicalSystems.drawPartFailure(vehicle, id)
    RealisticMechanicalSystems.refreshSystemCondition(spec, "electrical")
end

---Counts the days the battery stays flat and sulfates it past its grace
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table node circuit
-- @param float days calendar days elapsed
local function updateSulfation(vehicle, spec, node, days)
    local C = RMS_Config.ELECTRICAL
    -- a charge the cold holds back is not spent
    if not node.hasBattery or node.soc > math.min(node.floorSoc, C.BATTERY_FLAT_SOC) or node.batteryA > 0 then
        spec.batteryFlatDays = 0
        return
    end
    local lastStage = #RMS_Breakdowns.DEFINITIONS.BATTERY_PLATE_SULFATE.stages
    spec.batteryFlatDays = spec.batteryFlatDays + days
    if spec.batteryFlatDays <= C.BATTERY_FLAT_GRACE_DAYS or spec.partWear.BATTERY_PLATE_SULFATE == nil then
        return
    end

    local id = "BATTERY_PLATE_SULFATE"
    local wholeStages = math.floor((spec.batteryFlatDays - C.BATTERY_FLAT_GRACE_DAYS) / C.BATTERY_FLAT_STAGE_DAYS)
    local stage = math.min(1 + wholeStages, lastStage)
    local breakdown = spec.machineFaults[id]
    if breakdown == nil then
        vehicle:addMachineFault(id, stage)
    elseif stage > breakdown.stage then
        breakdown.stageTime, breakdown.rampStep = 0, 0
        vehicle:setMachineFaultStage(id, stage)
    end
end

---Checks the charging output and confirms a sustained low circuit voltage
-- @param table vehicle vehicle
-- @param table node circuit
-- @param float dt time of the step (ms)
function RMS_Electrical.updateWarnings(vehicle, node, dt)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local C = RMS_Config.ELECTRICAL
    local hasRunningSupply = node.isRunning and not spec.batteryIsolated
    spec.chargeWarning = 0
    if hasRunningSupply and node.generatorA <= node.healthyGeneratorA * C.CHARGE_WARNING_SHARE then
        spec.chargeWarning = node.generatorA == 0 and 2 or 1
    end

    local threshold, warning = 0, 0
    if hasRunningSupply and node.rating.hasCalculators then
        local rpm = RMS_Utils.getMotorRpm(vehicle)
        if rpm > C.VOLTAGE_WARNING_MIN_RPM then
            local isHigh = rpm > C.VOLTAGE_WARNING_HIGH_RPM
            warning = isHigh and 2 or 1
            threshold = node.rating.seriesBatteries == 2 and C.VOLTAGE_WARNING_24V
                or (isHigh and C.VOLTAGE_WARNING_HIGH_V or C.VOLTAGE_WARNING_IDLE_V)
        end
    end

    spec.voltageWarningThreshold = threshold
    if threshold == 0 or node.voltageV >= threshold then
        spec.voltageWarning, spec.voltageWarningMs = 0, 0
    else
        local elapsed = math.min(spec.voltageWarningMs + dt, C.VOLTAGE_WARNING_DELAY_MS)
        spec.voltageWarningMs = elapsed
        spec.voltageWarning = elapsed >= C.VOLTAGE_WARNING_DELAY_MS and warning or 0
    end
end

---Stores the charge and the voltage and updates the battery state and warnings
-- @param table vehicle vehicle
-- @param table node circuit
-- @param table spec RMS specialization of the vehicle
-- @param float dt time of the step (ms)
-- @param float days calendar days elapsed
local function commitNode(vehicle, node, spec, dt, days)
    updateSulfation(vehicle, spec, node, days)
    spec.batteryCharge = spec.batteryShare > 0 and node.soc or 0
    spec.circuitVoltage = node.voltageV
    spec.electricalBalance = node
    RMS_Electrical.updateWarnings(vehicle, node, dt)
    -- a charger that stops feeding a battery too weak to crank leaves the lamps dark
    if RMS_Electrical.getIsUnpowered(vehicle) then
        RMS_Electrical.switchOffAllLights(vehicle, false)
    end
end

---Reads where a linked machine stands and how it is turned
-- @param table vehicle vehicle
local function readLinkPlaces(vehicle)
    local places = {}
    for index, ahead in ipairs(LINK_ENDS) do
        local x, y, z = localToWorld(vehicle.rootNode, 0, 0, ahead)
        places[index] = { x = x, y = y, z = z }
    end
    vehicle.spec_RealisticMechanicalSystems.linkPlaces = places
end

---Tells whether a linked machine moved or turned since the length of its cables was looked at
-- @param table vehicle vehicle
-- @return boolean hasMoved true once it did
local function getHasLinkMoved(vehicle)
    for index, place in ipairs(vehicle.spec_RealisticMechanicalSystems.linkPlaces) do
        local x, y, z = localToWorld(vehicle.rootNode, 0, 0, LINK_ENDS[index])
        if MathUtil.vector3Length(x - place.x, y - place.y, z - place.z) > RMS_Electrical.CABLE_MOVE then
            return true
        end
    end
    return false
end

---Tells whether the cables between two machines came off, one of them moving or too far
-- @param table vehicle vehicle
-- @param table partner machine linked
-- @return boolean isOff true once they are off
local function getIsCableOff(vehicle, partner)
    local hasMoved = getHasLinkMoved(vehicle) or getHasLinkMoved(partner)
    if hasMoved then
        readLinkPlaces(vehicle)
        readLinkPlaces(partner)
    end
    return math.abs(vehicle:getLastSpeed()) > RMS_Electrical.CABLE_PULL_SPEED
        or math.abs(partner:getLastSpeed()) > RMS_Electrical.CABLE_PULL_SPEED
        or hasMoved and RMS_BatteryPosts.getLengthBetween(vehicle, partner) > RMS_Hose.KINDS.JUMPER.length
end

---Runs a step of this circuit and of its cable partner
-- @param float dt time of the step (ms)
function RMS_Electrical:advanceBattery(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local solvedAt = g_currentMission.time
    if spec._electricalSolveStamp == solvedAt then
        return
    end

    updateBatteryAge(self, spec)
    local node = buildNode(self)
    local partner = spec.linkedPowerSource
    if partner ~= nil then
        local partnerSpec = partner.spec_RealisticMechanicalSystems
        updateBatteryAge(partner, partnerSpec)
        local partnerNode = buildNode(partner)
        local isWorking = node.isRunning or node.starterTurns or node.loads.preheat > 0
            or partnerNode.isRunning or partnerNode.starterTurns or partnerNode.loads.preheat > 0
        local lastSolve = math.max(spec._electricalSolveStamp or -math.huge, partnerSpec._electricalSolveStamp or -math.huge)
        local stepDt = math.min(solvedAt - lastSolve, dt)
        local elapsedMs, days = getElapsed(spec, stepDt, isWorking)
        local _, partnerDays = getElapsed(partnerSpec, stepDt, isWorking)

        applyCalendarLosses(node, spec, days)
        applyCalendarLosses(partnerNode, partnerSpec, partnerDays)
        advancePair(node, partnerNode, elapsedMs)
        commitNode(self, node, spec, stepDt, days)
        commitNode(partner, partnerNode, partnerSpec, stepDt, partnerDays)

        spec._electricalSolveStamp = solvedAt
        partnerSpec._electricalSolveStamp = solvedAt
        if getIsCableOff(self, partner) then
            self:disconnectPowerSource()
        end
        return
    end

    local isWorking = node.isRunning or node.starterTurns or node.loads.preheat > 0
    local elapsedMs, days = getElapsed(spec, dt, isWorking)
    applyCalendarLosses(node, spec, days)
    advanceNode(node, elapsedMs / HOUR_MS)
    commitNode(self, node, spec, dt, days)

    if spec.batteryCharger ~= nil then
        RMS_BatteryCharger.onBatteryUpdated(self, node.chargerOutA, node.batteryA)
    end
end

---Returns the voltage of the circuit solved at this instant
-- @param table vehicle vehicle
-- @param boolean? isStarting true while the starter turns
-- @return float voltage voltage (V)
local function getVoltageNow(vehicle, isStarting)
    local node = buildNode(vehicle, isStarting)
    local partner = vehicle.spec_RealisticMechanicalSystems.linkedPowerSource
    if partner ~= nil then
        solvePair(node, buildNode(partner))
    else
        solveNode(node)
    end

    return node.voltageV
end

---Returns the voltage the circuit of a machine shows, on the server and on a client
-- @param table vehicle vehicle
-- @return float voltage voltage (V), 0 with the isolator open
function RMS_Electrical.getCircuitVoltage(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    return spec.batteryIsolated and 0 or spec.circuitVoltage
end

---Returns the voltage the circuit would hold if started now
-- @param table vehicle vehicle
-- @return float voltage voltage (V), 0 with the isolator open
function RMS_Electrical.getStartingVoltage(vehicle)
    if vehicle.spec_RealisticMechanicalSystems.batteryIsolated then
        return 0
    end
    return getVoltageNow(vehicle, true)
end

---Returns the lowest voltage that still turns the starter of a machine
-- @param table vehicle vehicle
-- @return float voltage voltage (V)
function RMS_Electrical.getMinCrankingVoltage(vehicle)
    return RMS_Config.ELECTRICAL.MIN_CRANKING_VOLTAGE_V * vehicle.spec_RealisticMechanicalSystems.electricalRating.seriesBatteries
end

---Tells whether the circuit can start the machine
-- @param table vehicle vehicle
-- @return boolean canStart true when it can
function RMS_Electrical.getCanStart(vehicle)
    local voltageV = RMS_Electrical.getStartingVoltage(vehicle)
    if vehicle.spec_RealisticMechanicalSystems.isElectricMachine then
        return voltageV > 0
    end
    return voltageV >= RMS_Electrical.getMinCrankingVoltage(vehicle)
end

---Returns how fast the starter turns, against a full battery on a mild engine
-- @param table vehicle vehicle
-- @return float speed speed, 0 to 1
function RMS_Electrical.getCrankingSpeed(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local voltageV = RMS_Electrical.getStartingVoltage(vehicle)
    if voltageV < RMS_Electrical.getMinCrankingVoltage(vehicle) then
        return 0
    end

    return math.min(voltageV / spec.electricalRating.referenceCrankingV, 1)
        * interpolate(RMS_Config.ELECTRICAL.CRANKING_DRAG_CURVE, spec.rawCoolantTemp)
        * spec.starterHealth
end

---Returns the engine speed a starter turning at a cranking speed gives a combustion engine
-- @param table vehicle vehicle
-- @param float crankSpeed cranking speed, share of the reference speed
-- @return float rpm engine speed (rpm), 0 on an electric
function RMS_Electrical.getCrankingRpm(vehicle, crankSpeed)
    if vehicle.spec_RealisticMechanicalSystems.isElectricMachine then
        return 0
    end
    return crankSpeed * RMS_Config.ELECTRICAL.CRANKING_RPM
end

---Returns how long the starter may crank from rest and how fast it cools
-- @param table vehicle vehicle
-- @return float limitS cranking that brings it to its permissible rise (s)
-- @return float coolingS time constant of its cooling (s)
local function getStarterHeatTimes(vehicle)
    local C = RMS_Config.ELECTRICAL
    local limitS = C.STARTER_HEAT_LIMIT_S[RMS_Breakdowns.getStarterFamily(vehicle)]
    return limitS, limitS * C.STARTER_REST_PER_CRANK / math.log(C.STARTER_PERMISSIBLE_RISE_K / RMS_Config.MACHINE.HEAT_HALVING_K)
end

---Heats the starter while it turns, cools it at rest, and tells when its manual gives up the start
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
-- @param boolean isTurning true while the starter turns
function RMS_Electrical.updateStarterHeat(vehicle, dt, isTurning)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local C = RMS_Config.ELECTRICAL
    local limitS, coolingS = getStarterHeatTimes(vehicle)
    local referenceK = C.STARTER_PERMISSIBLE_RISE_K / (1 - math.exp(-limitS / coolingS))
    local targetK = 0
    if isTurning then
        local curve = C.STARTER_CURRENT_CURVE
        local currentRatio = interpolate(curve, RMS_Utils.getAmbientTemperature()) / curve[#curve][2]
        targetK = referenceK * currentRatio ^ 2
    end
    spec.starterHeatK = targetK + (spec.starterHeatK - targetK) * math.exp(-dt / 1000 / coolingS)
    spec.isStarterHot = spec.starterHeatK >= referenceK * (1 - math.exp(-limitS * C.STARTER_GIVE_UP_SHARE / coolingS))
end

---Tells whether the starter is hotter than cranks and rests as its manual asks ever make it
-- @param table vehicle vehicle
-- @return boolean isOverheated true past that heat
function RMS_Electrical.getIsStarterOverheated(vehicle)
    local C = RMS_Config.ELECTRICAL
    local limitS, coolingS = getStarterHeatTimes(vehicle)
    local cycleS = limitS * (1 + C.STARTER_REST_PER_CRANK)
    return vehicle.spec_RealisticMechanicalSystems.starterHeatK > C.STARTER_PERMISSIBLE_RISE_K / (1 - math.exp(-cycleS / coolingS))
end

---Tells whether a fault other than the battery cuts the current to the lamps, on the server and on a client
-- @param table vehicle vehicle
-- @return boolean isCut true when one does
function RMS_Electrical.getIsWiringCut(vehicle)
    local registry = RMS_Breakdowns.DEFINITIONS
    for faultId, breakdown in pairs(vehicle:getMachineFaults()) do
        if faultId ~= "DEAD_BATTERY_CIRCUIT" and breakdown.isActive then
            for _, effect in ipairs(RMS_Utils.getBranchItems(registry[faultId].stages[breakdown.stage].effects, breakdown)) do
                if effect.id == "LIGHTS_FAILURE_SYMPTOM" then
                    return true
                end
            end
        end
    end
    return false
end

---Tells whether no lamp nor controller of a machine gets any current, on the server and on a client
-- @param table vehicle vehicle
-- @return boolean isUnpowered true when none does
function RMS_Electrical.getIsUnpowered(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec.batteryIsolated then
        return true
    end
    if spec.faultEffects.LIGHTS_FAILURE_SYMPTOM == nil then
        return false
    end
    -- a charger feeding the circuit lights it whatever the battery can crank
    return not RMS_BatteryCharger.getIsSupplying(RMS_BatteryCharger.getConnectedCharger(vehicle), vehicle) or RMS_Electrical.getIsWiringCut(vehicle)
end

---Tells whether the lights of a machine stay off whatever asks for them
-- @param table vehicle vehicle
-- @return boolean keepsOff true when they stay off
function RMS_Electrical.getKeepsLightsOff(vehicle)
    if RMS_Electrical.getIsUnpowered(vehicle) then
        return true
    end

    -- Native and driving-mod updates reapply AI light requests
    return vehicle:getIsAIActive() and not vehicle:getIsMotorStarted() and not vehicle:getIsControlled()
end

---Puts out every lamp of a machine left without current
-- @param table vehicle vehicle
-- @param boolean? noEventSend true to send no event
function RMS_Electrical.switchOffAllLights(vehicle, noEventSend)
    if vehicle.spec_lights == nil then
        return
    end
    if vehicle:getLightsTypesMask() ~= 0 then
        vehicle:setLightsTypesMask(0, false, noEventSend)
    end
    if vehicle:getBeaconLightsVisibility() then
        vehicle:setBeaconLightsVisibility(false, true, noEventSend)
    end
    if vehicle:getTurnLightState() ~= Lights.TURNLIGHT_OFF then
        vehicle:setTurnLightState(Lights.TURNLIGHT_OFF, true, noEventSend)
    end
end

---Tells whether a machine carries a battery isolator, every RMS machine
-- @param table vehicle vehicle
-- @return boolean hasIsolator true with one
function RMS_Electrical.getHasBatteryIsolator(vehicle)
    return not vehicle.spec_RealisticMechanicalSystems.isUntracked
end

---Opens or closes the battery isolator of a machine, on the server
-- @param table vehicle vehicle
-- @param boolean isIsolated true to open it
function RMS_Electrical.setBatteryIsolated(vehicle, isIsolated)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec.batteryIsolated == isIsolated then
        return
    end

    RMS_Main.settleVehicle(vehicle)
    spec.batteryIsolated = isIsolated
    RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.ELECTRICAL)
    if isIsolated then
        RMS_Electrical.switchOffAllLights(vehicle)
    end
    RMS_Electrical.playBatteryIsolatorSound(vehicle)
end

---Returns the text refusing to move the battery isolator
-- @param table vehicle vehicle
-- @return string? reason text key, nil when the isolator may be moved
function RMS_Electrical.getBatteryIsolatorRefusal(vehicle)
    if vehicle:getMotorState() ~= MotorState.OFF then
        return "rms_battery_isolator_engine_running"
    end
    return nil
end

---Opens or closes the battery isolator a player asks for, on the server
-- @param table vehicle vehicle
-- @param boolean isIsolated true to open it
function RMS_Electrical.requestBatteryIsolated(vehicle, isIsolated)
    if RMS_Electrical.getHasBatteryIsolator(vehicle) and RMS_Electrical.getBatteryIsolatorRefusal(vehicle) == nil then
        RMS_Electrical.setBatteryIsolated(vehicle, isIsolated)
    end
end

---Plays the click of the battery isolator on the machine
-- @param table vehicle vehicle
function RMS_Electrical.playBatteryIsolatorSound(vehicle)
    if vehicle.isClient then
        RMS_SoundManager.playSample(vehicle.spec_RealisticMechanicalSystems.samples.batteryIsolator)
    end
end

---Tells whether nothing feeds the circuit of a stopped machine: no charge its battery can give, no alternator, charger or cable partner
-- @param table vehicle vehicle
-- @return boolean isDead true when nothing does
local function getIsCircuitDead(vehicle)
    local node = buildNode(vehicle)
    if node.generatorA > 0 or node.chargerA > 0 then
        return false
    end
    local partner = vehicle.spec_RealisticMechanicalSystems.linkedPowerSource
    if partner ~= nil then
        local partnerNode = buildNode(partner)
        -- the partner feeds the pair as solvePair counts it
        if partnerNode.soc > partnerNode.floorSoc or partnerNode.generatorA > 0 then
            return false
        end
    end
    return node.soc <= node.floorSoc
end

---Adds, moves or removes the dead battery breakdown: too weak to crank, or nothing feeding the circuit
function RMS_Electrical:syncDeadBattery()
    local spec = self.spec_RealisticMechanicalSystems
    if not self.isServer or spec.isUntracked then
        return
    end

    local stage
    if spec.batteryIsolated then
        stage = nil
    elseif self:getIsMotorStarted() then
        -- solved now: the last step may date from the starter's turn
        stage = getVoltageNow(self) <= 0 and EMPTY_BATTERY_STAGE or nil
    elseif getIsCircuitDead(self) then
        stage = EMPTY_BATTERY_STAGE
    elseif not RMS_Electrical.getCanStart(self) then
        stage = WEAK_BATTERY_STAGE
    end
    local breakdown = self:getMachineFaults().DEAD_BATTERY_CIRCUIT
    if breakdown == nil then
        if stage ~= nil then
            local stopsByCable = not spec.electricalRating.hasCalculators and spec.year < RMS_Config.ELECTRICAL.CABLE_STOP_BEFORE_YEAR
            self:addMachineFault("DEAD_BATTERY_CIRCUIT", stage, { branch = stopsByCable and 2 or 1 })
        end
    elseif stage == nil then
        self:removeMachineFaults({ "DEAD_BATTERY_CIRCUIT" })
    elseif breakdown.stage ~= stage then
        self:setMachineFaultStage("DEAD_BATTERY_CIRCUIT", stage)
    end
end

---Tells whether the battery is too weak to start a machine RMS follows
-- @param table vehicle vehicle
-- @return boolean isTooWeak true while it cannot start the machine
function RMS_Electrical.getIsBatteryTooWeak(vehicle)
    return not vehicle.spec_RealisticMechanicalSystems.isUntracked and vehicle:getHasMachineFault("DEAD_BATTERY_CIRCUIT")
end

---Returns the text telling the driver that the battery is too weak to start
-- @param table vehicle vehicle
-- @return string? warning text key, nil while the battery can start
function RMS_Electrical.getDeadBatteryWarning(vehicle)
    if not RMS_Electrical.getIsBatteryTooWeak(vehicle) then
        return nil
    end
    return vehicle.spec_RealisticMechanicalSystems.isElectricMachine and "rms_fault_dead_auxiliary_battery_message"
        or "rms_fault_dead_battery_message"
end

---Tells whether two vehicles may be linked by jumper cables
-- @param table firstMachine first vehicle
-- @param table secondMachine second vehicle
-- @return boolean isValid true when they may
-- @return string? reason reason of a refusal, "ELECTRIC_DONOR" for an electric donor
function RMS_Electrical.getCanPairMachines(firstMachine, secondMachine)
    local firstRoot, secondRoot = firstMachine:getRootVehicle(), secondMachine:getRootVehicle()
    local firstSpec, secondSpec = firstRoot.spec_RealisticMechanicalSystems, secondRoot.spec_RealisticMechanicalSystems
    if firstRoot == secondRoot then
        return false, "SAME"
    elseif firstSpec == nil or secondSpec == nil then
        return false, "NO_RMS"
    elseif firstSpec.batteryCharger ~= nil or secondSpec.batteryCharger ~= nil then
        return false, "CHARGER"
    elseif firstSpec.linkedPowerSource ~= nil or secondSpec.linkedPowerSource ~= nil then
        return false, "BUSY"
    elseif RMS_BatteryPosts.getLengthBetween(firstMachine, secondMachine) > RMS_Hose.KINDS.JUMPER.length then
        return false, "OUT_OF_REACH"
    elseif firstSpec.electricalRating.seriesBatteries ~= secondSpec.electricalRating.seriesBatteries then
        return false, "VOLTAGE"
    end

    local electricSpec, engineSpec = firstSpec, secondSpec
    if secondSpec.isElectricMachine then
        electricSpec, engineSpec = secondSpec, firstSpec
    end
    local isElectricDonor = electricSpec.isElectricMachine and not engineSpec.isElectricMachine
        and electricSpec.batteryCharge > engineSpec.batteryCharge
    return not isElectricDonor, isElectricDonor and "ELECTRIC_DONOR" or nil
end

---Links or unlinks two machines on both ends, their dead battery state settled at once
-- @param table vehicle vehicle
-- @param table partner other machine
-- @param boolean isLinked true to link them
local function setCableLink(vehicle, partner, isLinked)
    RMS_Main.settleVehicle(vehicle)
    RMS_Main.settleVehicle(partner)
    if not isLinked and vehicle.spec_RealisticMechanicalSystems.linkedPowerSource == nil then
        return
    end
    vehicle.spec_RealisticMechanicalSystems.linkedPowerSource = isLinked and partner or nil
    partner.spec_RealisticMechanicalSystems.linkedPowerSource = isLinked and vehicle or nil
    for _, machine in ipairs({ vehicle, partner }) do
        if isLinked then
            readLinkPlaces(machine)
        end
        machine:syncDeadBattery()
        machine:raiseActive()
    end
end

---Records the jumper cable link toward another vehicle, one getCanPairMachines accepts
-- @param table otherVehicle other machine
function RMS_Electrical:connectPowerSource(otherVehicle)
    setCableLink(self, otherVehicle:getRootVehicle(), true)
end

---Drops the jumper cable link of a vehicle, on both ends
function RMS_Electrical:disconnectPowerSource()
    local partner = self.spec_RealisticMechanicalSystems.linkedPowerSource
    if partner ~= nil then
        setCableLink(self, partner, false)
    end
end

---Unlinks the machine linked by cables to one that leaves the game
-- @param table vehicle vehicle deleted
function RMS_Electrical.leavePartner(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local partner = spec.linkedPowerSource
    if partner == nil then
        return
    end
    spec.linkedPowerSource, partner.spec_RealisticMechanicalSystems.linkedPowerSource = nil, nil
    if not partner.isDeleted then
        partner:syncDeadBattery()
        partner:raiseActive()
    end
end
