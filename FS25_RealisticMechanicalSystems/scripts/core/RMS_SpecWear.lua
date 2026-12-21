-- Copyright © 2026 Squallqt. All rights reserved.

---Vehicle part wear

local hasAddonGearbox = RMS_Utils.hasAddonGearbox
local getColdEngineStress = RealisticMechanicalSystems.getColdEngineStress
local isMissionVehicle = RealisticMechanicalSystems.isMissionVehicle
local toFiniteNumber = RealisticMechanicalSystems.toFiniteNumber


---Returns the condition of a system with its parts at a wear, those wearing unseen left out
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
-- @return float condition condition
local function readSystemCondition(spec, systemId)
    local totalWear, count = 0, 0
    for _, partId in ipairs(spec.systemParts[systemId]) do
        if not RMS_Breakdowns.DEFINITIONS[partId].wearsUnseen then
            totalWear, count = totalWear + math.min(spec.partWear[partId], 1), count + 1
        end
    end
    return math.clamp(1 - totalWear / count, 0.001, 1.0)
end

---Sets the condition of a system from the wear of its parts
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
local function refreshSystemCondition(spec, systemId)
    if #spec.systemParts[systemId] > 0 then
        spec.systems[systemId].condition = readSystemCondition(spec, systemId)
    end
end
RealisticMechanicalSystems.refreshSystemCondition = refreshSystemCondition

---Tells whether the machine has a system with parts that wear
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
-- @return boolean isFollowed true when it has
function RealisticMechanicalSystems.getIsSystemFollowed(spec, systemId)
    local parts = spec.systemParts ~= nil and spec.systemParts[systemId] or nil
    return spec.systems[systemId].enabled and (parts == nil or #parts > 0)
end

---Returns the condition of the machine, each system weighed by its share
-- @param table spec RMS specialization of the vehicle
-- @return float condition condition
function RealisticMechanicalSystems.getWeightedCondition(spec)
    local weights = RMS_Config.MACHINE.CONDITION_SHARES
    local weighted, totalWeight = 0, 0
    for systemId, system in pairs(spec.systems) do
        if RealisticMechanicalSystems.getIsSystemFollowed(spec, systemId) then
            weighted = weighted + system.condition * weights[systemId]
            totalWeight = totalWeight + weights[systemId]
        end
    end
    return totalWeight > 0 and math.clamp(weighted / totalWeight, 0.001, 1.0) or 1.0
end

---Returns the mean wear of the recorded parts of a list
-- @param table parts part ids
-- @param table recordedWear wear by part id
-- @return float wear mean wear, 0 without a recorded part
local function getMeanRecordedWear(parts, recordedWear)
    local total, count = 0, 0
    for _, partId in ipairs(parts) do
        local wear = recordedWear[partId]
        if wear ~= nil then
            total, count = total + math.min(wear, 1), count + 1
        end
    end
    return count > 0 and total / count or 0
end

---Builds the parts of each system and the share of each cause on them
-- @param table vehicle vehicle
-- @param boolean? isLoading true to keep the recorded wear of the parts the machine does not show yet
function RealisticMechanicalSystems.buildSystemParts(vehicle, isLoading)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local recordedWear = spec.partWear or {}
    spec.partWear = isLoading and RMS_Utils.copyEntries(recordedWear) or {}
    spec.partStrain = {}
    spec.partDrawnWear = {}
    spec.partCauseWear = spec.partCauseWear or {}
    spec.systemParts, spec.partCauseShares = {}, {}

    for systemId in pairs(spec.systems) do
        local parts = {}
        for partId, definition in pairs(RMS_Breakdowns.DEFINITIONS) do
            if definition.causes ~= nil and RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, definition.system) == systemId
                and definition.fitsMachine(vehicle) then
                table.insert(parts, partId)
            end
        end
        table.sort(parts)

        local meanWear = getMeanRecordedWear(parts, recordedWear)
        local weights, seenCount = {}, 0
        for index, partId in ipairs(parts) do
            if not RMS_Breakdowns.DEFINITIONS[partId].wearsUnseen then
                seenCount = seenCount + 1
            end
            local causes = RMS_Breakdowns.DEFINITIONS[partId].causes
            for _, alias in ipairs(causes.primary) do
                weights[alias] = weights[alias] or {}
                weights[alias][index] = 1
            end
            for _, alias in ipairs(causes.secondary) do
                weights[alias] = weights[alias] or {}
                weights[alias][index] = RMS_Config.MACHINE.SECONDARY_CAUSE_SHARE
            end
            spec.partWear[partId] = recordedWear[partId]
            if spec.partWear[partId] == nil then
                if RMS_Breakdowns.DEFINITIONS[partId].wearsWhile ~= nil then
                    spec.partWear[partId] = RealisticMechanicalSystems.getUnrecordedLitPartWear(vehicle, partId)
                else
                    spec.partWear[partId] = meanWear
                end
            end
        end

        -- shares as without the parts wearing unseen
        local shares = {}
        for alias, partWeights in pairs(weights) do
            local total = 0
            for index, partId in ipairs(parts) do
                if not RMS_Breakdowns.DEFINITIONS[partId].wearsUnseen then
                    total = total + (partWeights[index] or 0)
                end
            end
            shares[alias] = {}
            for index = 1, #parts do
                shares[alias][index] = (partWeights[index] or 0) * seenCount / total
            end
        end

        spec.systemParts[systemId] = parts
        spec.partCauseShares[systemId] = shares
        -- a client shows the condition the server sends
        if vehicle.isServer then
            refreshSystemCondition(spec, systemId)
        end
    end
end

---Returns the wear a service adds to a system by the intervals it has run
-- @param string systemId key of the system
-- @param float intervals intervals run
-- @param table C wear configuration
-- @return float factor extra wear, 0 until it is overdue
local function getServiceWear(systemId, intervals, C)
    if intervals <= 1 then
        return 0
    end
    local knee = RMS_Config.MACHINE.OVERDUE_SERVICE_KNEE[systemId]
    if knee == nil then
        return math.min((intervals - 1) * C.OVERDUE_SERVICE_WEAR, C.OVERDUE_SERVICE_WEAR_MAX)
    end
    local severity = math.clamp((intervals - knee[1]) / (knee[2] - knee[1]), 0, 1)
    local doublings = math.max(intervals - knee[2], 0) / RMS_Config.MACHINE.OVERDUE_SERVICE_DOUBLING
    return math.min(severity * C.OVERDUE_SERVICE_WEAR * 2 ^ doublings, C.OVERDUE_SERVICE_WEAR_MAX)
end

---Returns how far the service clock of a system has run
-- @param table vehicle vehicle
-- @param string systemId key of the system
-- @return float intervals intervals run, 0 when no circuit of the machine serves the system
function RealisticMechanicalSystems.getSystemServiceIntervals(vehicle, systemId)
    for _, clock in ipairs(vehicle:getServiceClocks()) do
        if table.hasElement(clock.systems, systemId) then
            return systemId == "engine" and RealisticMechanicalSystems.getEngineOilAgeProgress(vehicle)
                or vehicle:readServiceClock(clock).progress
        end
    end
    return 0
end

---Returns the wear an overdue service adds to a system
-- @param table vehicle vehicle
-- @param string systemId key of the system
-- @param table C wear configuration
-- @return float factor extra wear
local function getOverdueServiceWear(vehicle, systemId, C)
    return getServiceWear(systemId, RealisticMechanicalSystems.getSystemServiceIntervals(vehicle, systemId), C)
end

local MEAN_SERVICE_STEPS = 100

---Returns the mean wear of a system whose service is always done after the same intervals
-- @param string systemId key of the system
-- @param float intervals intervals run at each service
-- @return float factor extra wear, 0 for a system its service does not wear
function RealisticMechanicalSystems.getMeanServiceWear(systemId, intervals)
    local C = RMS_Config.SYSTEMS[string.upper(systemId)]
    if C.OVERDUE_SERVICE_WEAR == nil then
        return 0
    end
    local total = 0
    for step = 1, MEAN_SERVICE_STEPS do
        total = total + getServiceWear(systemId, (step - 0.5) / MEAN_SERVICE_STEPS * intervals, C)
    end
    return total / MEAN_SERVICE_STEPS
end

---Tells whether a filter is clogged past its bypass
-- @param table spec RMS specialization of the vehicle
-- @param string stateKey field of the clogging of the filter
-- @return boolean isBypassed true past its bypass
local function getIsFilterBypassed(spec, stateKey)
    return RMS_Consumables.getFilterStage(spec[stateKey]) >= RMS_Config.SYSTEMS.HYDRAULICS.FILTER_BYPASS_STAGE
end

---Returns the wear a filter bypass adds: a clogged filter opens it, a defective one lets dirt pass
-- @param table vehicle vehicle
-- @param float wearPace wear rate of the system
-- @param string? stateKey field of the clogging of the filter, the hydraulic one by default
-- @return float factor extra wear
local function getFilterBypassFactor(vehicle, wearPace, stateKey)
    stateKey = stateKey or "hydraulicFilterClogging"
    local defective = RMS_Consumables.getDefectiveFilter(vehicle)
    if not getIsFilterBypassed(vehicle.spec_RealisticMechanicalSystems, stateKey)
        and (defective == nil or defective.stateKey ~= stateKey) then
        return 0
    end
    return wearPace * RMS_Config.SYSTEMS.HYDRAULICS.FILTER_BYPASS_MULTIPLIER
end

---Returns the fuel the game burns at a share of the power and of the engine speed, as Motorized.updateConsumers counts it
-- @param float powerShare share of the power
-- @param float rpmShare share of the speed range
-- @return float factor fuel factor
local function getFuelFactor(powerShare, rpmShare)
    return 0.5 * (0.2 * (0.5 + rpmShare * 0.5) + 1.8 * powerShare)
end

---Returns the fuel the engine burns now, against what it burns at the average load of a farm engine
-- @param table vehicle vehicle
-- @return float share fuel burnt, 1 at the average load
local function getFuelBurnShare(vehicle)
    local motorized = vehicle.spec_motorized
    local motor = motorized.motor
    local rpmShare = math.clamp((motor.lastMotorRpm - motor.minRpm) / (motor.maxRpm - motor.minRpm), 0, 1)
    local powerShare = math.max(RMS_EngineRemap.getStockLoad(vehicle, motorized.smoothedLoadPercentage) * rpmShare, 0)
    return getFuelFactor(powerShare, rpmShare) / getFuelFactor(RMS_Config.FLUIDS.ENGINE_OIL_AGE.AVERAGE_LOAD, 1)
end

---Runs the hourly service clocks while the engine runs, past their due date as far as they run
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:advanceServiceClocks(dt)
    local spec = self.spec_RealisticMechanicalSystems
    if isMissionVehicle(self) or not self:getIsMotorStarted() then
        return
    end

    local hours = dt / 3600000
    for _, clock in ipairs(self:getServiceClocks()) do
        local oilShare = clock.key == "engine" and RMS_Fluids.getEngineOilIntervalShare(self) or 1
        local _, interval = self:getServiceClockHours(clock)
        spec[clock.progressKey] = spec[clock.progressKey] + hours / (interval * oilShare)
        if clock.key == "engine" then
            spec.engineOilAge = spec.engineOilAge + hours * getFuelBurnShare(self) / (interval * oilShare)
        end
    end
end

---Sets the condition of the machine, each system weighed by its share
function RealisticMechanicalSystems:refreshOverallCondition()
    local spec = self.spec_RealisticMechanicalSystems
    spec.machineCondition = RealisticMechanicalSystems.getWeightedCondition(spec)
end

---Returns the heat abuse while the red coolant lamp is lit
-- @param table _ vehicle
-- @param table spec RMS specialization of the vehicle
-- @return string? abuse "heat" under the red lamp, nil otherwise
local function getHeatAbuse(_, spec)
    return spec.coolantTemp >= RMS_Thermal.getDriveValues(spec).TELLTALE.CRITICAL and "heat" or nil
end

-- the abuse a cause's wear is, past its warning
local CAUSE_ABUSES = {
    hmf = getHeatAbuse,
    ohf = getHeatAbuse,
    hotf = function(_, spec)
        return spec.gearboxOilTemp >= RMS_Config.SYSTEMS.TRANSMISSION.HOT_WARNING
            and "heat" or nil
    end,
    pbf = function() return "park_brake" end,
    shf = function(vehicle) return RMS_Electrical.getIsStarterOverheated(vehicle) and "starter" or nil end,
    hstf = function() return "stones" end,
    dwf = function(vehicle) return RMS_Drivetrain.getIsWindupChosen(vehicle) and "windup" or nil end,
    -- a defective filter wears unwarned: only a clogged one is abuse
    hfbf = function(_, spec) return getIsFilterBypassed(spec, "hydraulicFilterClogging") and "filter" or nil end,
    tfbf = function(_, spec) return getIsFilterBypassed(spec, "transmissionFilterClogging") and "filter" or nil end,
    ffbf = function() return "filter" end,
    bmf = function() return "trailer" end,
}

---Marks the parts a cause wears with an abuse, refusing their warranty
-- @param table vehicle vehicle
-- @param string systemId key of the system
-- @param string? alias cause, nil for every part the system wears
-- @param string abuse one of WARRANTY_ABUSES
function RealisticMechanicalSystems.markCauseAbuse(vehicle, systemId, alias, abuse)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local shares = spec.partCauseShares[systemId][alias]
    for index, partId in ipairs(spec.systemParts[systemId]) do
        local baseShare = RMS_Breakdowns.DEFINITIONS[partId].wearsByCausesOnly and 0 or 1
        if (shares ~= nil and shares[index] or baseShare) > 0 then
            spec.partAbuse[partId] = RealisticMechanicalSystems.WARRANTY_ABUSE[abuse]
        end
    end
end

---Returns the cause wear of a part never recorded, the system's causes spread by its shares
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
-- @param integer index part of the system
-- @param string partId part
-- @param float wear wear of the part
-- @return table record wear by cause alias, base for no cause
local function seedPartCauseWear(spec, systemId, index, partId, wear)
    if wear <= 0 then
        return { base = 0 }
    end
    local stats = spec.causeWear[systemId]
    local shares = spec.partCauseShares[systemId]
    local baseShare = RMS_Breakdowns.DEFINITIONS[partId].wearsByCausesOnly and 0 or 1
    local record, causeTotal = {}, 0
    for alias, value in pairs(stats) do
        if RealisticMechanicalSystems.WEAR_CAUSE_KEYS[alias] and value > 0 then
            causeTotal = causeTotal + value
            local share = shares[alias] ~= nil and (shares[alias][index] or 0) or baseShare
            if share > 0 then
                record[alias] = value * share
            end
        end
    end
    record.base = math.max(stats.total - causeTotal, 0) * baseShare
    local sum = 0
    for _, value in pairs(record) do
        sum = sum + value
    end
    if sum <= 0 then
        return { base = wear }
    end
    for key, value in pairs(record) do
        record[key] = value * wear / sum
    end
    return record
end

---Returns the wear each cause put on a part, worked out once for a part never recorded
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
-- @param integer index part of the system
-- @param string partId part
-- @return table record wear by cause alias, base for no cause
function RealisticMechanicalSystems.getPartCauseWear(spec, systemId, index, partId)
    local wear = spec.partWear[partId]
    local recorded = spec.partCauseWear[partId]
    if recorded == nil then
        recorded = seedPartCauseWear(spec, systemId, index, partId, wear)
        spec.partCauseWear[partId] = recorded
        return recorded
    end
    local tracked = 0
    for _, value in pairs(recorded) do
        tracked = tracked + value
    end
    if math.abs(wear - tracked) <= 1e-6 then
        return recorded
    end
    -- an overhaul took wear off: keep the proportions
    local record = {}
    if tracked > 0 then
        for key, value in pairs(recorded) do
            record[key] = value * wear / tracked
        end
    else
        record.base = wear
    end
    return record
end
local getPartCauseWear = RealisticMechanicalSystems.getPartCauseWear

---Sets the wear of a part put on the machine, its causes and its failure draws starting from there
-- @param table spec RMS specialization of the vehicle
-- @param string partId part
-- @param float wear wear it comes with
function RealisticMechanicalSystems.setFittedPartWear(spec, partId, wear)
    spec.partWear[partId] = wear
    spec.partDrawnWear[partId] = wear
    spec.partCauseWear[partId] = { base = wear }
    for side, clutchId in pairs(RealisticMechanicalSystems.PTO_CLUTCHES) do
        if clutchId == partId then
            spec.ptoSides[side].engagementCount = 0
        end
    end
    if partId == "HEADER_SLIP_CLUTCH_WEAR" then
        spec.headerDrive.starts = 0
    end
end

---Wears the parts of a system at a rate, each cause on the parts it reaches
-- @param float dt time of the step (ms)
-- @param string systemId key of the system
-- @param float wearPace wear rate
-- @param table factors value of each cause and reading
function RealisticMechanicalSystems:updateSystemWear(dt, systemId, wearPace, factors)
    local spec = self.spec_RealisticMechanicalSystems
    local reliability = spec.reliability
    local stepInHours = dt / (60 * 60 * 1000) / RMS_Config.MACHINE.LIFE_METER_HOURS
    local isLent = isMissionVehicle(self)
    -- a lent machine does not wear; helpers ease off on its causes
    local scale = isLent and 0 or RMS_Fluids.getSystemWearMultiplier(self, systemId) / reliability * stepInHours

    local causeRates, causeTotal = {}, 0
    for key, value in pairs(factors) do
        local alias = RealisticMechanicalSystems.WEAR_CAUSE_ALIASES[key]
        if alias ~= nil and value > 0 then
            causeRates[alias] = value
            causeTotal = causeTotal + value
            local abuse = not isLent and CAUSE_ABUSES[alias] ~= nil and CAUSE_ABUSES[alias](self, spec) or nil
            if abuse ~= nil then
                RealisticMechanicalSystems.markCauseAbuse(self, systemId, alias, abuse)
            end
        end
    end
    local causeScale = causeTotal > wearPace and wearPace / causeTotal or 1
    local baseRate = math.max(wearPace - causeTotal, 0)

    local shares = spec.partCauseShares[systemId]
    for index, partId in ipairs(spec.systemParts[systemId]) do
        local entry = RMS_Breakdowns.DEFINITIONS[partId]
        local partBaseRate, baseShare = baseRate, 1
        if entry.wearsByCausesOnly then
            partBaseRate, baseShare = 0, 0
        elseif entry.wearsWhile ~= nil then
            baseShare = entry.wearsWhile(self) and 1 or 0
            partBaseRate = baseShare
        elseif entry.wearsWhileDriven ~= nil then
            partBaseRate = entry.wearsWhileDriven(self) and 1 or 0
        end
        local record = nil
        if scale > 0 then
            record = getPartCauseWear(spec, systemId, index, partId)
            spec.partCauseWear[partId] = record
        end
        local causeRate = 0
        for alias, value in pairs(causeRates) do
            local rate = value * causeScale * (shares[alias] ~= nil and shares[alias][index] or baseShare)
            causeRate = causeRate + rate
            if record ~= nil and rate > 0 then
                record[alias] = (record[alias] or 0) + rate * scale
            end
        end
        if record ~= nil then
            record.base = (record.base or 0) + partBaseRate * scale
        end
        spec.partStrain[partId] = causeRate
        spec.partWear[partId] = spec.partWear[partId] + (partBaseRate + causeRate) * scale
    end
    refreshSystemCondition(spec, systemId)

    -- without the wear of a wrong fluid, on the total as on its causes
    local systemCauses, statScale = spec.causeWear[systemId], stepInHours / reliability
    systemCauses.total = systemCauses.total + (isLent and causeTotal or wearPace) * statScale
    for alias, value in pairs(causeRates) do
        systemCauses[alias] = (systemCauses[alias] or 0) + value * statScale
    end

    spec.systemWearNow[systemId] = factors
    spec.systemWearRateNow[systemId] = wearPace / reliability
end

---Wears the parts of a system at once, the cause on the parts it reaches, sped up like their wear by the hour
-- @param string system system name
-- @param float damageAmount wear of the real machine
-- @param string factorName cause
-- @param string? abuse one of WARRANTY_ABUSES, marking the parts it wears
-- @param function? getIsReached tells whether a part is reached, nil for all
function RealisticMechanicalSystems:wearSystemAtOnce(system, damageAmount, factorName, abuse, getIsReached)
    if isMissionVehicle(self) then
        return
    end

    local spec = self.spec_RealisticMechanicalSystems
    local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, system)
    local alias = RealisticMechanicalSystems.WEAR_CAUSE_ALIASES[factorName]
    local shares = spec.partCauseShares[systemId][alias]
    local damage = damageAmount * RMS_Utils.getWorkHours(1)

    local parts, totalDamage = spec.systemParts[systemId], 0
    for index, partId in ipairs(parts) do
        local partDamage = 0
        if getIsReached == nil or getIsReached(partId) then
            local baseShare = RMS_Breakdowns.DEFINITIONS[partId].wearsByCausesOnly and 0 or 1
            partDamage = damage * (shares ~= nil and shares[index] or baseShare)
        end
        if partDamage > 0 then
            local record = getPartCauseWear(spec, systemId, index, partId)
            spec.partCauseWear[partId] = record
            local key = alias or "base"
            record[key] = (record[key] or 0) + partDamage
        end
        spec.partWear[partId] = spec.partWear[partId] + partDamage
        totalDamage = totalDamage + partDamage
        if abuse ~= nil and partDamage > 0 then
            spec.partAbuse[partId] = RealisticMechanicalSystems.WARRANTY_ABUSE[abuse]
        end
    end
    refreshSystemCondition(spec, systemId)

    local meanDamage = totalDamage / #parts
    local systemCauses = spec.causeWear[systemId]
    systemCauses.total = systemCauses.total + meanDamage
    if alias ~= nil then
        systemCauses[alias] = (systemCauses[alias] or 0) + meanDamage
    end
end

---Returns the wear of a system this update, its rate and each cause at 0
-- @param float rate base rate
-- @param table causes causes of the system
-- @return table wear rate and factors of the update
local function startWear(rate, causes)
    local wear = { rate = rate, factors = {} }
    for _, name in ipairs(causes) do
        wear.factors[name] = 0
    end
    return wear
end

---Adds a cause to the wear of a system
-- @param table wear wear of the update
-- @param string name cause
-- @param float value value of the cause
local function addCause(wear, name, value)
    wear.factors[name] = value
    wear.rate = wear.rate + value
end

---Scales the wear of a system this update, the causes added so far with it
-- @param table wear wear of the update
-- @param float multiplier multiplier
local function scaleWear(wear, multiplier)
    wear.rate = wear.rate * multiplier
    for name, value in pairs(wear.factors) do
        wear.factors[name] = value * multiplier
    end
end

---Returns the value of a cause that wears the parts it reaches most at a rate
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
-- @param string name cause
-- @param float rate wear rate of the parts it reaches most
-- @return float value value of the cause, 0 when it reaches no part
local function getCauseValue(spec, systemId, name, rate)
    local shares = spec.partCauseShares[systemId][RealisticMechanicalSystems.WEAR_CAUSE_ALIASES[name]]
    local maxShare = 0
    for _, share in pairs(shares or {}) do
        maxShare = math.max(maxShare, share)
    end
    return maxShare > 0 and rate / maxShare or 0
end

---Applies the wear of a system with its readings
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
-- @param string systemId key of the system
-- @param table wear wear of the update
-- @param table readings readings kept with the causes
local function finishWear(vehicle, dt, systemId, wear, readings)
    for name, value in pairs(readings) do
        wear.factors[name] = value
    end
    vehicle:updateSystemWear(dt, systemId, wear.rate, wear.factors)
end

---Returns the engine temperature within the range the wear reads
-- @param table spec RMS specialization of the vehicle
-- @return float temperature temperature (deg C)
local function getEngineTemperature(spec)
    return math.clamp(spec.rawCoolantTemp, -99, 160)
end

---Tells whether the engine idles on a machine standing still, turning nothing but itself
-- @param table vehicle vehicle
-- @return boolean isIdling true while it idles
local function getIsIdling(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.workMotorLoad < RMS_Config.SYSTEMS.ENGINE.IDLE_LOAD
        and vehicle:getLastSpeed() < 0.003
end
RealisticMechanicalSystems.getIsIdling = getIsIdling

---Scales the wear of an engine idling on a machine standing still to its turns, against its turns at rated speed
-- @param table vehicle vehicle
-- @param table wear wear of the update
local function scaleIdleWear(vehicle, wear)
    if getIsIdling(vehicle) then
        local ratedRpm = vehicle:getMotor().peakMotorPowerRotSpeed * 30 / math.pi
        scaleWear(wear, math.min(RMS_Utils.getMotorRpm(vehicle) / ratedRpm, 1))
    end
end

---Returns the wear rate of a machine standing outdoors, in game hours
-- @param table vehicle vehicle
-- @return float rate wear rate
local function getOutdoorWearRate(vehicle)
    local C = RMS_Config.MACHINE
    local class = C.RESALE.PROFILE_CLASSES[RMS_Fluids.getProfileName(vehicle)]
    local isHarvester = class == "COMBINE" or class == "FORAGE_HARVESTER" or class == "ROOT_HARVESTER"
    local hoursPerYear = 12 * g_currentMission.environment.daysPerPeriod * 24
    return C.OUTDOOR_LIFE_SHARE_PER_YEAR[isHarvester and "COMBINE" or "TRACTOR"] / hoursPerYear * C.LIFE_METER_HOURS
        * g_currentMission:getEffectiveTimeScale()
end

---Sets the wear of a stopped machine, ageing outdoors only
-- @param table wear wear of the update
-- @param table vehicle vehicle
local function wearStopped(wear, vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    wear.rate = spec.isSheltered and 0 or getOutdoorWearRate(vehicle)
end

---Adds the wear of the torque past rated: overload when asked more than the full load, else lugging
-- @param table vehicle vehicle
-- @param table wear wear of the update
-- @param float load engine load
-- @param float askedLoad load asked of the engine, above its full load when asked more than it gives
-- @param table C wear configuration of the system
-- @param string overloadName cause of the overload
local function addTorqueWear(vehicle, wear, load, askedLoad, C, overloadName)
    local lawWear = RMS_Utils.getLifeLawFactor(RMS_Utils.getRatedTorqueRatio(vehicle, load), C.TORQUE_LIFE_EXPONENT)
    local rated = RMS_Config.SYSTEMS.ENGINE.FULL_LOAD * RMS_EngineRemap.getOverloadRatio(vehicle)
    if askedLoad > rated or vehicle.spec_RealisticMechanicalSystems.isElectricMachine then
        addCause(wear, overloadName, lawWear)
    else
        addCause(wear, "luggingCause", lawWear)
    end
end

---Returns the top of the normal engine temperature
-- @param table spec RMS specialization of the vehicle
-- @return float temperature temperature (deg C)
local function getNormalTop(spec)
    if spec.isElectricMachine then
        return RMS_Config.THERMAL.PROFILES.evDrive.regulatedMax
    end
    return RMS_Config.SYSTEMS.ENGINE.HOT_TEMPERATURE
end

---Wears the electric motor on load and heat
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
-- @param string systemId key of the system
local function updateElectricMotorSystem(vehicle, dt, systemId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local C = RMS_Config.ELECTRIC_DRIVE
    local wear = startWear(1.0, { "fullLoadCause", "hotEngineCause" })
    local temperature = getEngineTemperature(spec)

    if vehicle:getIsMotorStarted() then
        local torque = RMS_Utils.getRatedTorqueRatio(vehicle, spec.engineWorkShare)
        addCause(wear, "fullLoadCause", RMS_Utils.getLifeLawFactor(torque, C.TORQUE_LIFE_EXPONENT))
        local overload = math.max(torque - 1, 0) / C.OVERLOAD_HEATING_SHARE * C.OVERLOAD_HEATING_K
        addCause(wear, "hotEngineCause", RMS_Utils.getHeatWearFactor(temperature + overload, getNormalTop(spec)))
        if getIsIdling(vehicle) then
            scaleWear(wear, C.MOTOR_STANDSTILL_MULTIPLIER)
        end
    else
        wearStopped(wear, vehicle)
    end

    finishWear(vehicle, dt, systemId, wear, { engineWorkShare = spec.engineWorkShare, coolantTemp = temperature })
end

local ENGINE_CAUSES = { "fullLoadCause", "luggingCause", "overdueServiceCause", "coldEngineCause", "hotEngineCause" }

---Wears the engine on load, lugging, temperature and service
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:wearEngine(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local system = spec.systems.engine
    if not system.enabled then
        return
    end
    local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, system.name)
    if spec.isElectricMachine then
        updateElectricMotorSystem(self, dt, systemId)
        return
    end

    local C = RMS_Config.SYSTEMS.ENGINE
    local wear = startWear(1.0, ENGINE_CAUSES)
    local temperature = getEngineTemperature(spec)
    if self:getIsMotorStarted() then
        addTorqueWear(self, wear, spec.engineWorkShare, RMS_EngineRemap.getStockLoad(self, spec.motorDemand), C, "fullLoadCause")

        addCause(wear, "coldEngineCause", getColdEngineStress(self))
        addCause(wear, "hotEngineCause", RMS_Utils.getHeatWearFactor(temperature, C.HOT_TEMPERATURE))

        scaleIdleWear(self, wear)
        addCause(wear, "overdueServiceCause", getOverdueServiceWear(self, "engine", C))
    else
        wearStopped(wear, self)
    end

    finishWear(self, dt, systemId, wear, { engineWorkShare = spec.engineWorkShare, coolantTemp = temperature })
end

local TRANSMISSION_CAUSES = { "overdueServiceCause", "hardPullCause", "filterBypassFactor",
    "transmissionFilterBypassFactor", "luggingCause", "drivetrainWindupFactor",
    "coldGearboxCause", "hotGearboxCause" }

---Adds the wear of the driven work of the transmission
-- @param table vehicle vehicle
-- @param table wear wear of the update
-- @param float driveLoad load of the drive
-- @param float gearboxTemp oil temperature (deg C)
local function addTransmissionWork(vehicle, wear, driveLoad, gearboxTemp)
    local C = RMS_Config.SYSTEMS.TRANSMISSION
    addTorqueWear(vehicle, wear, driveLoad, driveLoad, C, "hardPullCause")

    local windup = RMS_Drivetrain.getWindupWearFactor(vehicle)
    if windup > 0 then
        addCause(wear, "drivetrainWindupFactor", windup)
    end

    addCause(wear, "hotGearboxCause", RMS_Utils.getHeatWearFactor(gearboxTemp, C.HOT_TEMPERATURE))

    scaleIdleWear(vehicle, wear)
    addCause(wear, "overdueServiceCause", getOverdueServiceWear(vehicle, "transmission", C))
end

---Wears the transmission on pull, lugging, windup and oil
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:wearTransmission(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local system = spec.systems.transmission
    if not system.enabled then
        return
    end

    local C = RMS_Config.SYSTEMS.TRANSMISSION
    local motor = self.spec_motorized.motor
    -- other consumers load the engine, not the drive
    local applied = toFiniteNumber(motor:getMotorAppliedTorque(), 0, 0)
    local external = toFiniteNumber(motor:getMotorExternalTorque(), 0, 0)
    local driveShare = applied > 0 and math.clamp((applied - external) / applied, 0, 1) or 0
    local driveLoad = RMS_EngineRemap.getStockLoad(self, math.min(spec.workMotorLoad, 1)) * driveShare
    local gearboxTemp = math.clamp(spec.rawGearboxOilTemp, -99, 180)
    local isRunning = self:getIsMotorStarted()
    local wear = startWear(1.0, TRANSMISSION_CAUSES)

    if isRunning and not self:getIsAIActive() then
        addCause(wear, "coldGearboxCause", RMS_Utils.getColdWearFactor(gearboxTemp, C.COLD_TEMPERATURE))
    end

    -- the transmission addon owns the wear of its gearbox
    if hasAddonGearbox(self) and isRunning then
        scaleIdleWear(self, wear)
    elseif isRunning then
        addTransmissionWork(self, wear, driveLoad, gearboxTemp)
    else
        wearStopped(wear, self)
    end

    if isRunning then
        if RMS_Fluids.getSumpCircuit(self, "hydraulicOil") == "gearboxOil" then
            addCause(wear, "filterBypassFactor", getFilterBypassFactor(self, wear.rate))
        else
            addCause(wear, "transmissionFilterBypassFactor", getFilterBypassFactor(self, wear.rate, "transmissionFilterClogging"))
        end
    end

    finishWear(self, dt, RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, system.name), wear, {
        driveTorqueRatio = RMS_Utils.getRatedTorqueRatio(self, driveLoad) })
end

local HYDRAULICS_CAUSES = { "overdueServiceCause", "heavyLiftCause", "filterBypassFactor", "vibrationCause",
    "hydraulicUseCause", "coldHydraulicCause", "hotOilFactor" }

---Returns the temperature of the oil the pump works: its own circuit, or the transmission it shares
-- @param table spec RMS specialization of the vehicle
-- @return float temperature temperature (deg C)
local function getHydraulicOilTemperature(spec)
    local transmission = spec.rawGearboxOilTemp
    local temperature = RMS_Thermal.getHasSeparateHydraulicCircuit(spec) and spec.rawHydraulicTemperature or transmission
    return toFiniteNumber(temperature, transmission, -80, 180)
end

---Returns the fatigue wear past ordinary shaking, up to the hardest the game gives
-- @param float signal vibration
-- @param table C wear configuration of the system
-- @param float multiplier multiplier of the cause
-- @return float wear fatigue wear
local function getVibrationWear(signal, C, multiplier)
    local ratio = math.min(signal, C.VIBRATION_MAX) / C.VIBRATION_START
    return math.max(ratio ^ RMS_Config.SYSTEMS.CHASSIS.VIBRATION_FATIGUE_EXPONENT - 1, 0) * multiplier
end

---Wears the hydraulics on pump, lift load, vibration, cylinders and oil
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:wearHydraulics(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local system = spec.systems.hydraulics
    if not system.enabled then
        return
    end

    local C = RMS_Config.SYSTEMS.HYDRAULICS
    local vibration = RMS_Config.SYSTEMS.CHASSIS
    local mass = self:getTotalMass(true)
    local liftRatio = mass > 0 and math.max(spec.hitchedMass, 0) / mass or 0
    local vibrationSignal = spec.vibrationReading.smoothed
    local isRunning = self:getIsMotorStarted()
    local wear = startWear(0, HYDRAULICS_CAUSES)

    if isRunning then
        wear.rate = C.PUMP_WEAR_RATE
        addCause(wear, "heavyLiftCause", mass > 0 and math.min(spec.raisingMass / mass, 1) or 0)
    end

    if isRunning and spec.hasRaisedImplement and self:getLastSpeed() > 0.003 and vibrationSignal > vibration.VIBRATION_START then
        local vibrationWeight = vibration.VIBRATION_WEAR * math.min(liftRatio / C.VIBRATION_FULL_LIFT_RATIO, 1)
        addCause(wear, "vibrationCause", getVibrationWear(vibrationSignal, vibration, vibrationWeight))
    end

    if isRunning and spec.isHydraulicActive then
        addCause(wear, "hydraulicUseCause", math.max(1 - C.PUMP_WEAR_RATE, 0))
        local oilTemperature = getHydraulicOilTemperature(spec)
        if not self:getIsAIActive() then
            addCause(wear, "coldHydraulicCause", RMS_Utils.getColdWearFactor(oilTemperature, C.COLD_TEMPERATURE))
        end
        addCause(wear, "hotOilFactor", RMS_Utils.getHeatWearFactor(oilTemperature, C.HOT_TEMPERATURE))
        addCause(wear, "overdueServiceCause", getOverdueServiceWear(self, "hydraulics", C))
    end

    addCause(wear, "filterBypassFactor", getFilterBypassFactor(self, wear.rate))

    finishWear(self, dt, RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, system.name), wear, {
        vibrationSignal = vibrationSignal })
end

---Returns the share of a cause on a part
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
-- @param string partId part
-- @param string alias cause
-- @return float? share share of the cause on the part, nil when it has none
local function getPartCauseShare(spec, systemId, partId, alias)
    for index, id in ipairs(spec.systemParts[systemId]) do
        if id == partId then
            local shares = spec.partCauseShares[systemId][alias]
            return shares ~= nil and shares[index] or nil
        end
    end
    return nil
end

-- the parts an engagement of each PTO side reaches
local PTO_SIDE_REACHES = {
    rear = function(partId) return partId ~= RealisticMechanicalSystems.PTO_CLUTCHES.front end,
    front = function(partId) return partId == RealisticMechanicalSystems.PTO_CLUTCHES.front end
}

---Wears the PTO on load, a raised implement and each engagement
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:wearPto(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local system = spec.systems.pto
    if not system.enabled then
        return
    end

    local C = RMS_Config.SYSTEMS.PTO
    local wear = startWear(0, { "overdueServiceCause", "ptoLoadFactor", "ptoRaisedFactor" })

    if self:getIsMotorStarted() and spec.isPtoTurning then
        wear.rate = 1
        local utilization = spec.ptoUtilization
        if utilization > C.LOAD_FACTOR_THRESHOLD then
            addCause(wear, "ptoLoadFactor", RMS_Utils.calculatePtoLoadFactor(utilization, C))
        end
        if spec.ptoShaftWear > 0 then
            addCause(wear, "ptoRaisedFactor", spec.ptoShaftWear)
        end
        addCause(wear, "overdueServiceCause", getOverdueServiceWear(self, "pto", C))
    end

    for name, side in pairs(spec.ptoSides) do
        if side.engagementWear > 0 then
            local clutchShare = getPartCauseShare(spec, "pto", RealisticMechanicalSystems.PTO_CLUTCHES[name], "pef")
            self:wearSystemAtOnce(system.name, side.engagementWear / clutchShare, "ptoEngagementFactor",
                side.isShock and "pto_engagement" or nil, PTO_SIDE_REACHES[name])
            side.engagementWear, side.isShock = 0, false
        end
    end

    finishWear(self, dt, RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, system.name), wear, {
        isPtoTurning = spec.isPtoTurning, ptoRpm = spec.ptoRpm, ptoPower = spec.ptoPower, ptoUtilization = spec.ptoUtilization })
end

---Returns the stone multiplier and whether a pickup is attached
-- @param table spec_combine combine specialization
-- @return float stone stone multiplier
-- @return boolean isPickup true with a pickup
local function getAttachedCutterData(spec_combine)
    local stone, isPickup = 1, false
    for cutter in pairs(spec_combine.attachedCutters) do
        local spec_cutter = cutter.spec_cutter
        local isAtGround = spec_cutter == nil or spec_cutter.useWindrow == true
            or (spec_cutter.currentCutHeight or 0) <= RMS_Config.SYSTEMS.HARVEST.STONE_CUT_HEIGHT
        if cutter.getCutterStoneMultiplier ~= nil and isAtGround then
            stone = math.max(stone, cutter:getCutterStoneMultiplier())
        end
        if spec_cutter ~= nil then
            isPickup = isPickup or spec_cutter.useWindrow == true
        end
    end
    return stone, isPickup
end

---Returns the crop counted since the last measure
-- @param table spec RMS specialization of the vehicle
-- @return table input liters, crop and straw counted
local function getHarvestInput(spec)
    local now = g_currentMission.time
    spec.harvestInput = spec.harvestInput or { liters = 0, time = now, batchTime = now, countedTime = now, batchLiters = 0, batchMs = 0 }
    return spec.harvestInput
end

---Counts the crop the cutters hand over, field bonuses included
-- @param table self combine
-- @param function superFunc original function
-- @param float area area cut
-- @param float liters liters handed over
-- @param integer? inputFruitType crop cut
-- @param integer outputFillType fill type handed over
-- @param float strawRatio share of straw
-- @param any ... further arguments of the game's function
-- @return float applied area the game applied
function RealisticMechanicalSystems.addCutterArea(self, superFunc, area, liters, inputFruitType, outputFillType, strawRatio, ...)
    local applied = superFunc(self, area, liters, inputFruitType, outputFillType, strawRatio, ...)
    local spec = self.spec_RealisticMechanicalSystems
    if applied > 0 and liters > 0 then
        local input = getHarvestInput(spec)
        input.liters, input.batchTime = input.liters + liters, g_currentMission.time
        input.fruitTypeIndex = inputFruitType or g_fruitTypeManager:getFruitTypeIndexByFillTypeIndex(outputFillType)
        input.fillTypeIndex, input.strawRatio = outputFillType, math.clamp(strawRatio, 0, 1)
    end
    return applied
end

---Returns the material other than grain of a crop per tonne of grain
-- @param table fruitDesc crop
-- @return float? mogPerGrain material other than grain (t per t), nil without straw
local function getMogPerGrain(fruitDesc)
    local mogPerGrain = RMS_Config.SYSTEMS.HARVEST.MOG_PER_GRAIN
    return mogPerGrain[fruitDesc.name] or fruitDesc.windrowLiterPerSqm ~= nil and mogPerGrain.WHEAT or nil
end

---Returns the working width of a harvester's headers, its own without header
-- @param table vehicle harvester
-- @return float width width (m)
local function getHarvestWidth(vehicle)
    local cutters = vehicle.spec_combine.attachedCutters
    if next(cutters) == nil then
        return RMS_Utils.getWorkingWidth(vehicle)
    end
    local width = 0
    for cutter in pairs(cutters) do
        width = width + RMS_Utils.getWorkingWidth(cutter)
    end
    return width
end

---Returns the work of harvesting parts against their full work, reached when the harvest takes all the engine power
-- @param table vehicle harvester
-- @param float parts power of the parts (kW)
-- @param float harvest power of the whole harvest, the parts included (kW)
-- @param float engine engine power (kW)
-- @return float effort share of full work, above 1 under the torque of a lugged engine, 0 while the engine gives no torque
local function getHarvestEffort(vehicle, parts, harvest, engine)
    local motor = vehicle:getMotor()
    local rpm = motor:getLastRealMotorRpm()
    if parts <= 0 or engine <= 0 or motor:getTorqueCurveValue(rpm) <= 0 then
        return 0
    end
    if harvest <= engine then
        return parts / (engine - harvest + parts)
    end
    -- getTorqueCurveValue falls to zero at the speed limit of a derate
    local curve = motor:getTorqueCurve()
    local heldTorque = curve:get(rpm)
    return heldTorque > 0 and curve:get(rpm - vehicle.spec_RealisticMechanicalSystems.rpmDrop) / heldTorque or 0
end

---Measures the work of the crop taken in, each batch over the time since the one before, at most what the engine gives
-- @param table vehicle vehicle
-- @param table state harvest state
-- @param table input crop counted
-- @param float now time of the measure (ms)
local function measureHarvestWork(vehicle, state, input, now)
    local C = RMS_Config.SYSTEMS.HARVEST
    local spec_combine = vehicle.spec_combine
    local motor = vehicle:getMotor()
    local engineKw = math.max(motor.peakMotorPower, 1)
    local curveKw = RMS_Utils.getCurvePeakPower(motor)
    state.enginePowerHp = curveKw * RMS_Fluids.KW_TO_HP
    local delivered = input.liters
    input.liters = 0
    if delivered > 0 then
        input.batchLiters, input.batchMs, input.countedTime = delivered, input.batchTime - input.countedTime, input.batchTime
    end
    local rowMs = math.sqrt(g_currentMission:getFruitPixelsToSqm()) * 3600 / math.max(vehicle:getLastSpeed(), C.MIN_CUTTING_SPEED)
    local sinceBatch = now - input.countedTime
    local liters = vehicle:getLastSpeed() > C.MIN_CUTTING_SPEED and sinceBatch <= 2 * rowMs and input.batchLiters or 0

    local fruitTypeIndex = input.fruitTypeIndex or spec_combine.lastValidInputFruitType
    local fruitDesc = g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex)
    local stone, isPickup = getAttachedCutterData(spec_combine)
    state.stone = stone - 1
    state.crop = fruitDesc ~= nil and fruitDesc.name or nil
    state.isRice = state.crop ~= nil and string.find(state.crop, "RICE", 1, true) ~= nil

    local hours = math.max(input.batchMs, sinceBatch) / 3600000
    local strawRatio = input.strawRatio or 1
    local grainTph = 0
    local fillType = g_fillTypeManager:getFillTypeByIndex(input.fillTypeIndex)
    if liters > 0 and fruitDesc ~= nil and fillType ~= nil then
        grainTph = liters * fillType.massPerLiter / hours
    end

    local effects = vehicle.spec_RealisticMechanicalSystems.faultEffects
    local demand = 1 + (effects.HARVEST_POWER_DEMAND ~= nil and effects.HARVEST_POWER_DEMAND.value or 0)
    local isChopping = spec_combine.chopper.isAvailable and not spec_combine.isSwathActive and effects.CHOPPER_FAILURE == nil
    local rotaryKw, chopperKw, powerKw = nil, 0, nil
    state.grain, state.emptyKw, state.isWholeMachine, state.holdsAccessories = 0, nil, false, false
    if state.kind == "grain" then
        local mogPerGrain = fruitDesc ~= nil and strawRatio > C.WHOLE_PLANT_STRAW_RATIO and getMogPerGrain(fruitDesc) or nil
        local model = mogPerGrain ~= nil and C.SMALL_GRAIN or C.MAIZE
        local flow = mogPerGrain ~= nil and grainTph * mogPerGrain * strawRatio or grainTph
        rotaryKw = (model.a + model.c * flow) * demand
        local baseKw = C.THRESHING_SHARE * engineKw
        powerKw = (baseKw + (mogPerGrain ~= nil and C.ENGINE_MOG_ENERGY or model.c) * flow) * demand
        state.emptyKw, state.isWholeMachine = baseKw * (1 - C.THRESHING_HEADER_SHARE) * demand, mogPerGrain ~= nil
        state.holdsAccessories = true
        state.grain = getHarvestEffort(vehicle, model.c * flow, powerKw, curveKw)
        chopperKw = isChopping and mogPerGrain ~= nil and C.CHOPPER_ENERGY * grainTph or 0
    elseif state.kind == "forage" then
        local model = isPickup and C.WILTED_FORAGE or C.FORAGE
        local flow = grainTph * C.FORAGE_DRY_MATTER
        rotaryKw = (model.a + model.c * flow) * demand
        state.emptyKw = model.a * demand
        state.grain = getHarvestEffort(vehicle, model.c * flow, rotaryKw, curveKw)
    elseif state.kind == "sugarcane" then
        local model = C.SUGARCANE
        powerKw = (model.share * engineKw + model.c * grainTph) * demand
        state.emptyKw, state.isWholeMachine, state.holdsAccessories = model.share * engineKw * demand, true, true
    elseif C.WIDTH_POWER[state.kind] ~= nil then
        local model = C.WIDTH_POWER[state.kind]
        local width = getHarvestWidth(vehicle)
        powerKw = (model.b + (grainTph > 0 and model.draft * vehicle:getLastSpeed() / 3.6 or 0)) * width * demand
        state.emptyKw = model.b * width * demand
    end
    state.powerKw = powerKw or rotaryKw

    local effort = rotaryKw ~= nil and getHarvestEffort(vehicle, rotaryKw, state.powerKw, curveKw)
        or spec_combine.numAttachedCutters > 0 and vehicle:getCombineLoadPercentage() or 0
    local chopper = chopperKw / (C.CHOPPER_SHARE * engineKw)
    state.source, state.isWet = "rms", vehicle:getIsThreshingDuringRain()

    local api = RMS_Utils.getHarvestModApi()
    if api ~= nil and api.isActivelyHarvesting(vehicle) and not RMS_Utils.getIsHarvestModArcade() then
        local power = api.getPowerBreakdown(vehicle)
        local processHp = power.pProcess + power.pChopper + power.pSoil
        local load = api.getEngineLoad(vehicle) / 100
        if power.effectiveHp > 0 and processHp > 0 and load > 0 then
            local kwPerHp = engineKw / power.effectiveHp
            rotaryKw, chopperKw = processHp * kwPerHp, power.pChopper * kwPerHp
            effort = getHarvestEffort(vehicle, load * curveKw * processHp / power.pTotal, load * curveKw, curveKw)
            chopper = chopperKw / (C.CHOPPER_SHARE * engineKw)
            state.source, state.isWet = "rh", api.isMoistureExceeded(vehicle)
        end
    end

    if rotaryKw ~= nil then
        local harvestLoad = vehicle.spec_rmsHarvestLoad
        local asked = state.source == "rh" and harvestLoad ~= nil and harvestLoad.cropLoad or rotaryKw / engineKw
        local engineGiven = 1 / math.max(asked, 1)
        chopper = chopper * engineGiven
        rotaryKw, chopperKw = rotaryKw * engineGiven, chopperKw * engineGiven
    end

    state.effort, state.chopper = effort, chopper
    state.tonPerHour, state.rotaryKw, state.chopperKw = grainTph, rotaryKw or 0, chopperKw
    state.tons = (state.tons or 0) + (fillType ~= nil and delivered * fillType.massPerLiter or 0)
end

---Returns the header drive of a machine as it loads
-- @param integer? starts header starts saved
-- @return table drive header drive
function RealisticMechanicalSystems.newHeaderDrive(starts)
    return { isTurning = false, powerW = 0, starts = starts or 0, lastRpm = 0, lastHeldRpm = 0, lastStartShare = 0, lastStartJ = 0,
        startSlipMs = 0 }
end

---Reads the headers the machine drives and their steady power (W)
-- @param table vehicle vehicle
-- @param table drive header drive
local function readDrivenHeaders(vehicle, drive)
    drive.isTurning, drive.powerW, drive.header = false, 0, nil
    for cutter in pairs(vehicle.spec_combine.attachedCutters) do
        if cutter.getIsTurnedOn ~= nil and cutter:getIsTurnedOn() then
            drive.isTurning, drive.header = true, drive.header or cutter
            local consumer = cutter.spec_powerConsumer
            drive.powerW = drive.powerW + (consumer ~= nil and consumer.neededMaxPtoPower or 0) * 1000
        end
    end
    drive.header = drive.header or next(vehicle.spec_combine.attachedCutters)
end

---Fails a part at its worst stage
-- @param table vehicle vehicle
-- @param string partId part
local function failAtWorst(vehicle, partId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local stages = #RMS_Breakdowns.DEFINITIONS[partId].stages
    local breakdown = spec.machineFaults[partId]
    if breakdown ~= nil and breakdown.stage >= stages then
        return
    end
    if breakdown ~= nil then
        vehicle:setMachineFaultStage(partId, stages)
    else
        vehicle:addMachineFault(partId, stages)
    end
end

---Breaks the header shaft a seized slip clutch no longer spares
-- @param table vehicle vehicle
function RealisticMechanicalSystems.onHeaderBlocked(vehicle)
    local drive = vehicle.spec_RealisticMechanicalSystems.headerDrive
    if drive ~= nil and drive.header ~= nil and RMS_Greasing.getIsLimiterSeized(drive.header) then
        failAtWorst(vehicle, "HEADER_DRIVE_SHAFT_WEAR")
    end
end

---Counts a header start, its clutch slipping twice the kinetic energy of the header when the engine runs above the speed
-- held for the drives already turning
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table drive header drive
-- @param string systemId key of the system
local function startHeader(vehicle, spec, drive, systemId)
    local C = RMS_Config.MACHINE.HEADER_DRIVE
    local motor = vehicle:getMotor()
    local rpm = vehicle:getIsAIActive() and motor.minRpm or drive.lastRpm
    local speedShare = math.clamp(rpm / motor.maxRpm, 0, 1)
    drive.starts, drive.lastStartShare, drive.lastStartJ, drive.startSlipMs = drive.starts + 1, speedShare, 0, 0
    local isHigh = rpm - drive.lastHeldRpm > C.HELD_RPM_MARGIN
    if RMS_Greasing.getIsLimiterSeized(drive.header) then
        return
    end
    local share = getPartCauseShare(spec, systemId, "HEADER_SLIP_CLUTCH_WEAR", "hdef")
    if not isHigh or C.START_INERTIA_RATIO * speedShare <= C.SLIP_EFFORT or drive.powerW <= 0 or share == nil or share <= 0 then
        return
    end
    local energy = C.START_INERTIA_RATIO * drive.powerW * C.ENGAGEMENT_TIME_S * speedShare ^ 2 -- J
    drive.lastStartJ = energy
    drive.startSlipMs = energy / (C.SLIP_EFFORT * drive.powerW * speedShare / 2) * 1000
    vehicle:wearSystemAtOnce(spec.systems[systemId].name,
        RMS_Utils.getClutchEngagementWear("HEADER_SLIP_CLUTCH_WEAR", speedShare, 1) / share, "headerEngagementFactor", "header_engagement")
end

---Follows the header the machine drives: starts, slipping
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
-- @param float dt time of the step (ms)
local function updateHeaderDrive(vehicle, spec, systemId, dt)
    local drive = spec.headerDrive
    local wasTurning = drive.isTurning
    readDrivenHeaders(vehicle, drive)
    if drive.isTurning then
        if not wasTurning then
            startHeader(vehicle, spec, drive, systemId)
        else
            drive.startSlipMs = math.max(drive.startSlipMs - dt, 0)
        end
    else
        drive.startSlipMs = 0
    end
    spec.isHeaderSlipping = drive.startSlipMs > 0
    drive.lastRpm, drive.lastHeldRpm = vehicle:getMotor():getLastModulatedMotorRpm(), RMS_Breakdowns.getImplementHeldRpm(vehicle)
end

---Wears the harvest organs on the work they do, only while harvesting
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:wearHarvest(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local systemEntry = spec.systems.harvest
    if not systemEntry.enabled then
        return
    end

    local C = RMS_Config.SYSTEMS.HARVEST
    local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, systemEntry.name)
    if RMS_Utils.getIsSelfPropelledMower(self) then
        local isTurning = self:getIsMotorStarted() and self:getIsTurnedOn()
        local lubrication = isTurning and RMS_Greasing.getHeaderWearFactor(self) - 1 or 0
        self:updateSystemWear(dt, systemId, isTurning and 1 + lubrication or 0, { headerLubricationFactor = lubrication })
        return
    end
    local state = spec.harvestState
    if state == nil then
        state = { kind = RMS_Drivetrain.getHarvestKind(self) }
        spec.harvestState = state
    end

    local input = getHarvestInput(spec)
    local now = g_currentMission.time
    if now > input.time then
        measureHarvestWork(self, state, input, now)
        input.time = now
    end

    local drive = spec.headerDrive
    if drive ~= nil then
        updateHeaderDrive(self, spec, systemId, dt)
    end

    -- a header driven on its own still feeds the machine
    spec.isHarvestRunning = state.effort ~= nil and self:getIsMotorStarted() and (self:getIsTurnedOn() or state.tonPerHour > 0)
    local wearPace = 0
    local factors = { harvestEffortFactor = 0, harvestGrainFactor = 0, harvestStrawFactor = 0, harvestStoneFactor = 0,
        harvestRiceFactor = 0, harvestWetFactor = 0, greasingCause = 0, headerLubricationFactor = 0 }
    if spec.isHarvestRunning then
        local work = C.BASE_RATE * state.effort
        local cropWork = state.tonPerHour > 0 and work or 0
        local rates = {
            harvestEffortFactor = C.BASE_RATE * math.max(state.effort - 1, 0),
            harvestGrainFactor = C.BASE_RATE * math.max(state.grain - 1, 0),
            harvestStrawFactor = C.BASE_RATE * math.max(state.chopper - 1, 0),
            harvestStoneFactor = cropWork * state.stone,
            harvestRiceFactor = state.isRice and cropWork * C.RICE_MULTIPLIER or 0,
            harvestWetFactor = state.isWet and cropWork * C.WET_MULTIPLIER or 0,
            greasingCause = work * (RMS_Greasing.getWearFactor(self) - 1),
            headerLubricationFactor = drive ~= nil and drive.isTurning and RMS_Greasing.getHeaderWearFactor(drive.header) - 1 or 0
        }
        wearPace = C.BASE_RATE * math.min(state.effort, 1)
        for key, rate in pairs(rates) do
            factors[key] = getCauseValue(spec, systemId, key, rate)
            wearPace = wearPace + factors[key]
        end
        factors.harvestEffort, factors.harvestGrain, factors.harvestChopper = state.effort, state.grain, state.chopper
        local greasing = drive ~= nil and drive.header ~= nil and RMS_Greasing.getSpec(drive.header) or nil
        if greasing ~= nil then
            factors.headerGreasingLate = 1 - (greasing.greaseShare or 1)
        end
        factors.harvestStone = cropWork > 0 and state.stone or 0
        factors.harvestSource = state.source
    end

    self:updateSystemWear(dt, systemId, wearPace, factors)
end

---Returns the spec of a machine with a harvest system, also asked while loading before RMS builds the systems
-- @param table vehicle vehicle
-- @return table? spec RMS specialization of the vehicle
local function getHarvestSpec(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec == nil or spec.systems == nil or spec.isUntracked or not spec.systems.harvest.enabled then
        return nil
    end
    return spec
end

-- grain loss in percent, engine power in hp, power demand as a factor
RealisticMechanicalSystems.HARVEST_WEAR_PROVIDER = {
    getWearLoss = function(vehicle)
        local spec = getHarvestSpec(vehicle)
        if spec == nil then
            return nil
        end
        local effect = spec.faultEffects.HARVEST_GRAIN_LOSS
        return math.clamp(effect ~= nil and effect.value or 0, 0, RMS_Config.SYSTEMS.HARVEST.MAX_GRAIN_LOSS) * 100
    end,
    getEnginePowerHp = function(vehicle)
        local spec = getHarvestSpec(vehicle)
        return spec ~= nil and spec.harvestState ~= nil and spec.harvestState.enginePowerHp or nil
    end,
    getPowerDemandFactor = function(vehicle)
        local spec = getHarvestSpec(vehicle)
        if spec == nil then
            return nil
        end
        local effect = spec.faultEffects.HARVEST_POWER_DEMAND
        return 1 + (effect ~= nil and math.max(effect.value, 0) or 0)
    end
}

---Wears the cooling on overheating and service
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:wearCooling(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local system = spec.systems.cooling
    if not system.enabled then
        return
    end

    local C = RMS_Config.SYSTEMS.COOLING
    local wear = startWear(1.0, { "overdueServiceCause", "overheatCause" })
    local temperature = getEngineTemperature(spec)
    if self:getIsMotorStarted() then
        local top = spec.isElectricMachine and RMS_Config.THERMAL.PROFILES.evDrive.regulatedMax or C.HOT_TEMPERATURE
        addCause(wear, "overheatCause", RMS_Utils.getHeatWearFactor(temperature, top))

        scaleIdleWear(self, wear)
        addCause(wear, "overdueServiceCause", getOverdueServiceWear(self, "cooling", C))
    else
        wearStopped(wear, self)
    end

    finishWear(self, dt, RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, system.name), wear, {})
end

local WET_WEATHERS = { "RAIN", "SNOW", "HAIL" }

---Wears the electrics on starter heat, weather, lights, engine heat and vibration
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:wearElectrical(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local system = spec.systems.electrical
    if not system.enabled then
        return
    end

    local C = RMS_Config.SYSTEMS.ELECTRICAL
    local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, system.name)
    local vibrationNow = spec.vibrationReading
    local wear = startWear(1.0, { "starterHeatFactor", "weatherCause", "overheatCause", "vibrationCause" })

    if not spec.isSheltered then
        for _, name in ipairs(WET_WEATHERS) do
            if RMS_Main.weatherNow == WeatherType[name] then
                addCause(wear, "weatherCause", getOutdoorWearRate(self))
            end
        end
    end

    if self:getIsMotorStarted() then
        addCause(wear, "overheatCause", RMS_Utils.getHeatWearFactor(getEngineTemperature(spec), getNormalTop(spec)))
        if vibrationNow.smoothed > C.VIBRATION_START then
            addCause(wear, "vibrationCause", getVibrationWear(vibrationNow.smoothed, C, C.VIBRATION_WEAR))
        end
    else
        wearStopped(wear, self)
    end

    if spec.isElectricMachine or not RMS_Start.getIsCranking(self) then
        RMS_Electrical.updateStarterHeat(self, dt, false)
    end
    addCause(wear, "starterHeatFactor", getCauseValue(spec, systemId, "starterHeatFactor",
        RMS_Utils.getHeatWearFactor(spec.starterHeatK, RMS_Config.ELECTRICAL.STARTER_PERMISSIBLE_RISE_K)))

    finishWear(self, dt, systemId, wear, { vibrationSignal = vibrationNow.signal })
end

local CHASSIS_CAUSES = { "greasingCause", "vibrationCause", "steeringLoadCause", "brakedMassCause", "parkBrakeDragFactor" }

---Returns the brake wear of a trailer braked by a light machine, by the pedal
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table C wear configuration of the chassis
-- @return float wear brake wear
local function getBrakeMassWear(vehicle, spec, C)
    local brakeNow = spec.brakeReading
    local ratio = spec.isTruck and brakeNow.hpGrossMassRatio or brakeNow.hpTrailerMassRatio
    local threshold, fullEffect = RMS_Utils.getHeavyTrailerRatioLevels(vehicle)
    if ratio >= threshold then
        return 0
    end
    local wear = RMS_Utils.getSquaredRise(ratio, threshold, true, fullEffect) * brakeNow.pedal * C.HEAVY_LOAD_BRAKE_WEAR
    return math.min(wear, C.HEAVY_LOAD_BRAKE_WEAR)
end

---Wears the chassis on vibration, steering, braking and lubrication, a standing machine ageing as a stopped one
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:wearChassis(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local system = spec.systems.chassis
    if not system.enabled then
        return
    end

    local C = RMS_Config.SYSTEMS.CHASSIS
    local vibrationNow, steerNow, brakeNow = spec.vibrationReading, spec.steeringReading, spec.brakeReading
    local speed = self:getLastSpeed()
    local isRolling = speed > 0.003
    local wear = startWear(1.0, CHASSIS_CAUSES)

    if not self:getIsMotorStarted() or not isRolling then
        wearStopped(wear, self)
    else
        if spec.needsGreasing then
            addCause(wear, "greasingCause", RMS_Greasing.getWearFactor(self) - 1)
        end
        if vibrationNow.smoothed > C.VIBRATION_START then
            addCause(wear, "vibrationCause", getVibrationWear(vibrationNow.smoothed, C, C.VIBRATION_WEAR))
        end
        if brakeNow.towedMass > 0.1 and brakeNow.isBraking then
            addCause(wear, "brakedMassCause", getBrakeMassWear(self, spec, C))
        end
        addCause(wear, "parkBrakeDragFactor", RMS_Drivetrain.getParkBrakeDragFactor(self))
    end

    if self:getIsMotorStarted() and steerNow.groundContact > 0 and not self:getIsAIActive() then
        local isHeldOnLock = math.abs(steerNow.position) >= 1 and steerNow.inputMagnitude > 0
        local standingLoad = isRolling and 0
            or C.STEER_LOAD_WEAR * steerNow.travelRate * spec.meanTyreGrip * steerNow.axleLoadRatio
        addCause(wear, "steeringLoadCause", standingLoad + (isHeldOnLock and C.STEER_LOCK_MULTIPLIER or 0))
    end

    local effects = spec.faultEffects
    finishWear(self, dt, RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, system.name), wear, {
        vibrationSignal = vibrationNow.signal, impactCount = spec.terrainImpacts.count,
        steerPlay = effects.STEERING_PLAY_SYMPTOM ~= nil and effects.STEERING_PLAY_SYMPTOM.value or 0,
        steerPull = effects.STEERING_STATIC_BIAS_SYMPTOM ~= nil and effects.STEERING_STATIC_BIAS_SYMPTOM.value or 0,
        steerTravelRate = steerNow.travelRate,
        brakedMassRatio = spec.isTruck and brakeNow.hpGrossMassRatio or brakeNow.hpTrailerMassRatio,
        brakeMassBasis = spec.isTruck and "gcw" or "trailer" })
end

---Wears the traction battery on heat and deep discharge
-- @param table vehicle vehicle
-- @param float dt time of the step (ms)
-- @param string systemId key of the system
local function updateTractionBatterySystem(vehicle, dt, systemId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local C = RMS_Config.ELECTRIC_DRIVE
    local fuelReading = spec.fuelReading
    local wear = startWear(1.0, { "deepDischargeFactor", "batteryHeatFactor" })

    if vehicle:getIsMotorStarted() then
        local heat = (spec.tractionBatteryTempC - C.BATTERY_HEAT_THRESHOLD) / C.BATTERY_HEAT_STEP_K
        addCause(wear, "batteryHeatFactor", heat > 0 and C.BATTERY_HEAT_FACTOR ^ heat - 1 or 0)
        if fuelReading.level < C.DEEP_DISCHARGE_THRESHOLD then
            local loadShare = 1 + RMS_Utils.getSquaredRise(RMS_Utils.getEngineLoadShare(vehicle), 0.70, false)
            addCause(wear, "deepDischargeFactor", RMS_Utils.getSquaredRise(fuelReading.level, C.DEEP_DISCHARGE_THRESHOLD, true)
                * loadShare * C.DEEP_DISCHARGE_MULTIPLIER)
        end
    else
        wearStopped(wear, vehicle)
    end

    finishWear(vehicle, dt, systemId, wear, { fuelLevel = fuelReading.level })
end

local FUEL_CAUSES = { "fuelDirtFactor", "fuelFilterBypassFactor", "coldFuelCause", "injectionCause" }

---Wears the fuel system on dirty fuel, a clogged filter, cold fuel and injection
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:wearFuel(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local system = spec.systems.fuel
    if not system.enabled then
        return
    end
    local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, system.name)
    if spec.isElectricMachine then
        updateTractionBatterySystem(self, dt, systemId)
        return
    end

    local C = RMS_Config.SYSTEMS.FUEL
    local fuelReading = spec.fuelReading
    if (spec.lastFuelLevel or 0) > 0 and fuelReading.level <= 0 and not isMissionVehicle(self) then
        RealisticMechanicalSystems.markCauseAbuse(self, systemId, nil, "fuel_dry")
    end
    spec.lastFuelLevel = fuelReading.level
    local wear = startWear(1.0, FUEL_CAUSES)
    local readings = { engineWorkShare = 0, fuelLevel = 0, tankTemperature = 0 }

    if self:getIsMotorStarted() then
        local temperature = fuelReading.temperature
        readings.fuelLevel, readings.tankTemperature, readings.engineWorkShare = fuelReading.level, temperature, spec.engineWorkShare

        addCause(wear, "fuelDirtFactor", getCauseValue(spec, systemId, "fuelDirtFactor",
            math.max(RMS_Consumables.getFuelDirtShare(spec) - 1, 0)))
        if getIsFilterBypassed(spec, "fuelFilterClogging") then
            addCause(wear, "fuelFilterBypassFactor", getCauseValue(spec, systemId, "fuelFilterBypassFactor", C.FILTER_BYPASS_WEAR))
        end

        if not self:getIsAIActive() then
            addCause(wear, "coldFuelCause", RMS_Utils.getColdWearFactor(temperature, C.COLD_TEMPERATURE))
        end

        -- the fuel a stroke injects against the stock full delivery at the same speed
        local injection = RMS_Utils.getLifeLawFactor(spec.engineWorkShare, RMS_Config.SYSTEMS.ENGINE.TORQUE_LIFE_EXPONENT)
        addCause(wear, "injectionCause", getCauseValue(spec, systemId, "injectionCause", injection))
    else
        wearStopped(wear, self)
    end

    finishWear(self, dt, systemId, wear, readings)
end

---Returns the limit and release of a direct failure
-- @param string key direct failure
-- @return float limit limit that fails the part
-- @return float release release that rearms it
local function getHeatLevels(key)
    local levels = RMS_Config.MACHINE.DIRECT_FAILURES[key]
    return levels.limit, levels.release
end

-- a failure takes its limits from levels, or from getLevels when they are the machine's own
local DIRECT_FAILURES = {
    { partId = "CYLINDER_HEAD_GASKET", firstStage = 2, abuse = "heat", levels = "ENGINE_HEAT",
        read = function(spec) return getEngineTemperature(spec) end },
    { partId = "TRANSMISSION_PUMP_MALFUNCTION", abuse = "heat", levels = "TRANSMISSION_HEAT",
        read = function(spec) return math.clamp(spec.rawGearboxOilTemp, -99, 180) end },
    { partId = "HYDRAULIC_PUMP_WEAR", abuse = "heat", read = getHydraulicOilTemperature,
        getLevels = function(_, spec)
            return getHeatLevels(RMS_Thermal.getHasSeparateHydraulicCircuit(spec) and "HYDRAULIC_HEAT" or "TRANSMISSION_HEAT")
        end },
    { partId = "PTO_OUTPUT_SHAFT_FAILURE", abuse = "pto_angle", read = function(spec) return spec.ptoShaftAngle end,
        getLevels = function(_, spec) return spec.ptoShaftLimit, RMS_Config.MACHINE.DIRECT_FAILURES.PTO_SHAFT_ANGLE.release end },
    { partId = "FRONT_PTO_CLUTCH_FAILURE", abuse = "pto_angle", read = function(spec) return spec.frontPtoShaftAngle end,
        getLevels = function(_, spec) return spec.frontPtoShaftLimit, RMS_Config.MACHINE.DIRECT_FAILURES.PTO_SHAFT_ANGLE.release end },
}

---Returns the stage a part has reached after the time its pump has drawn air or its engine has run short of oil pressure
-- @param string circuit fluid circuit of the pump
-- @param float seconds time drawn or run short (s)
-- @param integer stageCount stages of the part's breakdown
-- @return integer stage stage reached, 0 for none
local function getAirDrawnStage(circuit, seconds, stageCount)
    local C = RMS_Config.FLUIDS
    if circuit ~= "crankcaseOil" then
        return math.min(math.floor(seconds / C.PICKUP_STAGE_SECONDS), stageCount)
    end
    local stage = 0
    for index, threshold in ipairs(C.STARVED_ENGINE_STAGE_SECONDS) do
        if seconds >= threshold then
            stage = index
        end
    end
    return stage
end

---Fails the part each sump starves, the crankshaft bearings for the engine, to the stage its time without oil or oil pressure has reached
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function failAirDrawingParts(vehicle, spec)
    local C = RMS_Config.FLUIDS
    for circuit, partId in pairs(RMS_Fluids.PICKUP_PARTS) do
        local definition = RMS_Breakdowns.DEFINITIONS[partId]
        local stage = getAirDrawnStage(circuit, spec.pickupAirTime[partId] or 0, #definition.stages)
        local breakdown = spec.machineFaults[partId]
        if stage > (breakdown ~= nil and breakdown.stage or 0) and definition.fitsMachine(vehicle) then
            local isStarved = circuit == "crankcaseOil" and RMS_Fluids.getLevel(vehicle, circuit) >= C.LEVEL_MIN_MARK
            spec.partAbuse[partId] = RealisticMechanicalSystems.WARRANTY_ABUSE[isStarved and "oil_pressure" or "low_level"]
            if breakdown ~= nil then
                vehicle:setMachineFaultStage(partId, stage)
            else
                vehicle:addMachineFault(partId, stage)
            end
        end
    end
end

---Fails a part a stage further, its abuse marked
-- @param table vehicle vehicle
-- @param table failure direct failure
local function failPart(vehicle, failure)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local partId = failure.partId
    local breakdown = spec.machineFaults[partId]
    if breakdown ~= nil then
        spec.partAbuse[partId] = RealisticMechanicalSystems.WARRANTY_ABUSE[failure.abuse]
        vehicle:setMachineFaultStage(partId, breakdown.stage + 1)
    elseif RMS_Breakdowns.DEFINITIONS[partId].fitsMachine(vehicle) then
        spec.partAbuse[partId] = RealisticMechanicalSystems.WARRANTY_ABUSE[failure.abuse]
        vehicle:addMachineFault(partId, failure.firstStage or 1)
    end
end

---Fails the part an abuse strains past its limit
function RealisticMechanicalSystems:updateDirectFailures()
    local spec = self.spec_RealisticMechanicalSystems
    if isMissionVehicle(self) then
        return
    end

    spec.directFailureLatches = spec.directFailureLatches or {}
    local isRunning = self:getIsMotorStarted()
    for index, failure in ipairs(DIRECT_FAILURES) do
        local value = failure.read(spec)
        local limit, release = (failure.getLevels or getHeatLevels)(failure.levels, spec)
        if isRunning and value >= limit and not spec.directFailureLatches[index] then
            spec.directFailureLatches[index] = true
            failPart(self, failure)
        elseif not isRunning or value < release then
            spec.directFailureLatches[index] = nil
        end
    end
    failAirDrawingParts(self, spec)
end
