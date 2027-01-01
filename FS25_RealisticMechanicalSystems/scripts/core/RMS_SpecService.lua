-- Copyright © 2026 Squallqt. All rights reserved.

---Vehicle workshop services

local logDebug = RMS_Utils.createLogger("[RMS_SPEC]")
local getClockSpeed = RealisticMechanicalSystems.getClockSpeed

---Tells whether the workshop can repair a fault now: it has an operation for it, and the fault allows it
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @return boolean canRepair true when it can
function RealisticMechanicalSystems.getCanRepairFault(vehicle, faultId)
    local isCanRepair = RMS_Breakdowns.DEFINITIONS[faultId].isCanRepair
    return RMS_Config.SERVICES.REPAIR_OPERATIONS[faultId] ~= nil and (isCanRepair == nil or isCanRepair(vehicle))
end

---Tells whether the player picked a known fault the workshop can repair, a quick fix taking a running part only
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param string firstChoice RealisticMechanicalSystems.REPAIR_METHODS
-- @return boolean isPicked true when picked for it
function RealisticMechanicalSystems.getIsPickedForRepair(vehicle, faultId, firstChoice)
    local R = RealisticMechanicalSystems
    local breakdown = vehicle:getMachineFaults()[faultId]
    if not (breakdown.isPickedForRepair and breakdown.isVisible and R.getCanRepairFault(vehicle, faultId)) then
        return false
    end
    if firstChoice == R.REPAIR_METHODS.LOW then
        -- a state has no part to patch up, and another mod keeps the symptoms of its own wear
        local definition = RMS_Breakdowns.DEFINITIONS[faultId]
        return breakdown.isActive and definition.isPartFault and definition.isCanQuickFix
    end
    return firstChoice == R.REPAIR_METHODS.MEDIUM or firstChoice == R.REPAIR_METHODS.HIGH
end

---Tells whether a picked fault is in a repair, warranty ones always
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param string firstChoice RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? workshopKind workshop
-- @return boolean isInRepair true when in the repair
local function getIsFaultInRepair(vehicle, faultId, firstChoice, workshopKind)
    local R = RealisticMechanicalSystems
    return R.getIsPickedForRepair(vehicle, faultId, firstChoice)
        or R.getIsPickedForRepair(vehicle, faultId, R.REPAIR_METHODS.MEDIUM) and vehicle:getIsWarrantyCovered(workshopKind, faultId)
end

---Returns the method and parts of a fault: a standard job for a state, which fits no part, the warranty's if covered
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param string firstChoice RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? secondChoice RealisticMechanicalSystems.PART_QUALITIES
-- @param string? workshopKind workshop
-- @return string repairMethod RealisticMechanicalSystems.REPAIR_METHODS
-- @return string? partQuality RealisticMechanicalSystems.PART_QUALITIES
function RealisticMechanicalSystems.getFaultRepairOptions(vehicle, faultId, firstChoice, secondChoice, workshopKind)
    if not RMS_Breakdowns.DEFINITIONS[faultId].isPartFault or vehicle:getIsWarrantyCovered(workshopKind, faultId) then
        return RealisticMechanicalSystems.REPAIR_METHODS.MEDIUM, RealisticMechanicalSystems.PART_QUALITIES.OEM
    end
    return firstChoice, secondChoice
end

---Returns the faults a repair puts right, in the order it works on them
-- @param table vehicle vehicle
-- @param string firstChoice RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? workshopKind workshop
-- @param boolean? takesEveryFault true to take every fault the workshop can repair, known and picked or not
-- @return table ids breakdown ids
function RealisticMechanicalSystems.getRepairQueue(vehicle, firstChoice, workshopKind, takesEveryFault)
    local ids = {}
    for id in pairs(vehicle:getMachineFaults()) do
        if getIsFaultInRepair(vehicle, id, firstChoice, workshopKind)
            or takesEveryFault and RealisticMechanicalSystems.getCanRepairFault(vehicle, id) then
            table.insert(ids, id)
        end
    end
    table.sort(ids)
    return ids
end

---Returns the rebuild kit a part belongs to, the first that lists it
-- @param string partId part
-- @return table? group key, price share and parts of the kit
function RealisticMechanicalSystems.getRenewalGroup(partId)
    for _, group in ipairs(RMS_Config.MACHINE.RENEWAL_GROUPS) do
        if table.hasElement(group.parts, partId) then
            return group
        end
    end
    return nil
end

---Lists the worn parts picked for a preventive replacement, by id
-- @param table vehicle vehicle
-- @return table parts ids still listed by the last complete report
function RealisticMechanicalSystems.getPreventiveParts(vehicle)
    local picked, parts = vehicle.spec_RealisticMechanicalSystems.preventiveParts, {}
    for _, entry in ipairs(RMS_Utils.getInspectedWornParts(vehicle)) do
        if picked[entry.partId] ~= nil then
            table.insert(parts, entry.partId)
        end
    end
    table.sort(parts)
    return parts
end

---Picks a fault or a worn part for the repair, or puts it back
-- @param table vehicle vehicle
-- @param string partId breakdown or part
-- @param boolean isPreventive true for a worn part
-- @param boolean isPicked true to pick it
-- @param integer? donorHours work hours of the donor machine of a picked worn part, 0 for none
function RealisticMechanicalSystems.setRepairPick(vehicle, partId, isPreventive, isPicked, donorHours)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if isPreventive then
        spec.preventiveParts[partId] = isPicked and donorHours or nil
    elseif spec.machineFaults[partId] ~= nil then
        spec.machineFaults[partId].isPickedForRepair = isPicked
    end
    RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.BREAKDOWNS)
end

---Picks a worn part for a preventive replacement, or puts it back
-- @param table vehicle vehicle
-- @param string partId part
function RealisticMechanicalSystems.togglePreventivePart(vehicle, partId)
    local isPicked = vehicle.spec_RealisticMechanicalSystems.preventiveParts[partId] == nil
    -- a used part offered for it comes from a donor drawn once
    RMS_RepairPickEvent.send(vehicle, partId, true, isPicked, isPicked and (RealisticMechanicalSystems.drawUsedPartDonorHours(partId) or 0) or nil)
end

---Picks a known fault for the repair, or puts it back
-- @param table vehicle vehicle
-- @param string faultId breakdown
function RealisticMechanicalSystems.toggleRepairFault(vehicle, faultId)
    RMS_RepairPickEvent.send(vehicle, faultId, false, not vehicle:getMachineFaults()[faultId].isPickedForRepair)
end

---Lists the parts a repair of a fault fits, the fault's own first
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param integer stage stage of the breakdown
-- @param string repairMethod RealisticMechanicalSystems.REPAIR_METHODS
-- @param table partWear wear of each tracked part before this fault's repair
-- @param function isBroken tells whether a part still waits for the repair of its own fault
-- @return table parts part ids
function RealisticMechanicalSystems.getRepairFittedParts(vehicle, faultId, stage, repairMethod, partWear, isBroken)
    local parts = { faultId }
    ---Adds a tracked part that waits for no repair of its own, once
    -- @param string partId part
    local function fit(partId)
        if partWear[partId] ~= nil and not isBroken(partId) and not table.hasElement(parts, partId) then
            table.insert(parts, partId)
        end
    end
    local definition = RMS_Breakdowns.DEFINITIONS[faultId]
    for _, partId in ipairs(definition.stages[stage].renews or {}) do
        fit(partId)
    end
    if repairMethod == RealisticMechanicalSystems.REPAIR_METHODS.HIGH then
        local group = RealisticMechanicalSystems.getRenewalGroup(faultId)
        for _, partId in ipairs(group ~= nil and group.parts or {}) do
            fit(partId)
        end
        local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, definition.system)
        for _, partId in ipairs(vehicle.spec_RealisticMechanicalSystems.systemParts[systemId]) do
            if not RMS_Breakdowns.DEFINITIONS[partId].wearsUnseen and RMS_Utils.getIsPartWorn(partId, partWear[partId]) then
                fit(partId)
            end
        end
    end
    return parts
end

---Lists the parts a repair replaces beside each fault's own part
-- @param table vehicle vehicle
-- @param string firstChoice RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? secondChoice RealisticMechanicalSystems.PART_QUALITIES
-- @param string? workshopKind workshop
-- @param boolean? takesEveryFault true to repair every fault the workshop can
-- @return table parts breakdown ids by the fault whose repair replaces them, each part listed once
function RealisticMechanicalSystems.getRepairReplacedParts(vehicle, firstChoice, secondChoice, workshopKind, takesEveryFault)
    local R = RealisticMechanicalSystems
    local spec = vehicle.spec_RealisticMechanicalSystems
    local partWear, listed, replaced = RMS_Utils.copyEntries(spec.partWear), {}, {}
    local queue = R.getRepairQueue(vehicle, firstChoice, workshopKind, takesEveryFault)
    local waiting = {}
    for id in pairs(spec.machineFaults) do
        waiting[id] = true
    end
    ---Tells whether a part still waits for the repair of its own fault
    -- @param string partId part
    -- @return boolean isBroken true while it waits
    local function isBroken(partId)
        return waiting[partId] == true
    end
    for _, id in ipairs(queue) do
        listed[id] = true
    end

    for _, id in ipairs(queue) do
        local fault = spec.machineFaults[id]
        local repairMethod, partQuality = R.getFaultRepairOptions(vehicle, id, firstChoice, secondChoice, workshopKind)
        replaced[id] = {}
        if repairMethod ~= R.REPAIR_METHODS.LOW then
            waiting[id] = nil
            local wear = partQuality == R.PART_QUALITIES.USED and fault.usedPartHours ~= nil
                and fault.usedPartHours / RMS_Config.MACHINE.MACHINE_LIFE_HOURS or 0
            for _, partId in ipairs(R.getRepairFittedParts(vehicle, id, fault.stage, repairMethod, partWear, isBroken)) do
                if partWear[partId] ~= nil then
                    partWear[partId] = wear
                end
                if not listed[partId] then
                    listed[partId] = true
                    table.insert(replaced[id], partId)
                end
            end
        end
    end
    return replaced
end

---Returns the parts a maintenance renews: due filters, worn harvest parts in a major one
-- @param table vehicle vehicle
-- @param string maintenanceLevel RealisticMechanicalSystems.MAINTENANCE_LEVELS
-- @return table ids breakdown ids
local function getRenewedParts(vehicle, maintenanceLevel)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local ids = {}
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        if filter.hours ~= nil and RMS_Consumables.getHasFilter(vehicle, filter) and RMS_Consumables.getIsFilterDue(vehicle, filter) then
            table.insert(ids, filter.faultId)
        end
    end
    if maintenanceLevel ~= RealisticMechanicalSystems.MAINTENANCE_LEVELS.PREVENTIVE then
        return ids
    end
    for _, partId in ipairs(RealisticMechanicalSystems.MAJOR_SERVICE_CHECKS) do
        local wear = spec.partWear[partId]
        if wear ~= nil and RMS_Breakdowns.DEFINITIONS[partId].system == RealisticMechanicalSystems.SYSTEMS.HARVEST
            and RMS_Utils.getIsPartWorn(partId, wear) then
            table.insert(ids, partId)
        end
    end
    return ids
end

local AGRICULTURAL_PRICE_FACTORS = { labour = 1, filters = 1, parts = 1 }

---Returns the price or labour scale of a machine by its power and family
-- @param table vehicle vehicle
-- @param float exponent exponent of the power
-- @param string factorKey labour, filters or parts
-- @return float scale scale
local function getSizeScale(vehicle, exponent, factorKey)
    local C = RMS_Config.SERVICES
    local factors = C.PROFILE_PRICE_FACTORS[RMS_Fluids.getProfileName(vehicle)] or AGRICULTURAL_PRICE_FACTORS
    return (RMS_Fluids.getEnginePower(vehicle) / C.REFERENCE_POWER) ^ exponent * factors[factorKey]
end

---Returns labour hours scaled to the machine
-- @param table vehicle vehicle
-- @param float hours labour hours of the reference machine
-- @return float hours labour hours
local function getLabourHours(vehicle, hours)
    return hours * getSizeScale(vehicle, RMS_Config.SERVICES.LABOUR_POWER_EXPONENT, "labour")
end

---Returns the labour hours of a repair of a fault
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param string repairMethod RealisticMechanicalSystems.REPAIR_METHODS
-- @return float hours labour hours, 0 for a fault without an operation
function RealisticMechanicalSystems.getRepairLabourHours(vehicle, faultId, repairMethod)
    local C = RMS_Config.SERVICES
    local operation = C.REPAIR_OPERATIONS[faultId]
    if operation == nil then return 0 end
    local hours = operation.hours
    if repairMethod == RealisticMechanicalSystems.REPAIR_METHODS.LOW then
        hours = math.min(hours, C.QUICK_FIX_LABOUR_HOURS)
    end
    return getLabourHours(vehicle, hours)
end

---Returns the work done together a part belongs to, nil for a part worked on alone
-- @param string partId part
-- @return table? work work of RMS_Config.SERVICES.JOINT_WORKS
local function getJointWork(partId)
    for _, work in ipairs(RMS_Config.SERVICES.JOINT_WORKS) do
        if table.hasElement(work.parts, partId) then
            return work
        end
    end
    return nil
end

---Returns the hours of a work done together on the reference machine, the opening it shares included
-- @param table work work of RMS_Config.SERVICES.JOINT_WORKS
-- @return float hours labour hours
local function getJointWorkHours(work)
    local hours = 0
    for _, partId in ipairs(work.parts) do
        hours = math.max(hours, RMS_Config.SERVICES.REPAIR_OPERATIONS[partId].hours)
    end
    return hours
end

---Returns the labour hours of jobs on parts, a work done together counted once and the opening it shares once; a quick fix
-- opens nothing and keeps its own hours
-- @param table vehicle vehicle
-- @param table jobs RealisticMechanicalSystems.REPAIR_METHODS by part
-- @return float hours labour hours
local function getJointLabourHours(vehicle, jobs)
    local R = RealisticMechanicalSystems
    local works, hours = {}, 0
    for partId, repairMethod in pairs(jobs) do
        local work = repairMethod ~= R.REPAIR_METHODS.LOW and getJointWork(partId) or nil
        if work == nil then
            hours = hours + R.getRepairLabourHours(vehicle, partId, repairMethod)
        else
            works[work] = true
            if work.opening ~= nil then
                works[getJointWork(work.opening)] = true
            end
        end
    end
    for work in pairs(works) do
        local own = getJointWorkHours(work) - (work.opening ~= nil and getJointWorkHours(getJointWork(work.opening)) or 0)
        hours = hours + getLabourHours(vehicle, own)
    end
    return hours
end

---Returns the jobs of a repair: the method of each fault, what an advanced repair renews, and the worn parts it replaces in
-- prevention
-- @param table vehicle vehicle
-- @param table ids breakdowns repaired
-- @param string firstChoice RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? secondChoice RealisticMechanicalSystems.PART_QUALITIES
-- @param string? workshopKind workshop
-- @param boolean withPreventive true to add the worn parts replaced in prevention
-- @return table jobs RealisticMechanicalSystems.REPAIR_METHODS by part
local function getRepairJobs(vehicle, ids, firstChoice, secondChoice, workshopKind, withPreventive)
    local R = RealisticMechanicalSystems
    local jobs = {}
    for _, id in ipairs(ids) do
        jobs[id] = R.getFaultRepairOptions(vehicle, id, firstChoice, secondChoice, workshopKind)
    end
    local breakdowns = vehicle:getMachineFaults()
    for _, id in ipairs(ids) do
        if jobs[id] == R.REPAIR_METHODS.HIGH then
            local parts = R.getRepairFittedParts(vehicle, id, breakdowns[id].stage, R.REPAIR_METHODS.HIGH,
                vehicle.spec_RealisticMechanicalSystems.partWear, function(partId) return breakdowns[partId] ~= nil end)
            for _, partId in ipairs(parts) do
                jobs[partId] = jobs[partId] or R.REPAIR_METHODS.MEDIUM
            end
        end
    end
    if withPreventive and firstChoice ~= R.REPAIR_METHODS.LOW then
        local fitted = {}
        for _, parts in pairs(R.getRepairReplacedParts(vehicle, firstChoice, secondChoice, workshopKind)) do
            for _, partId in ipairs(parts) do
                fitted[partId] = true
            end
        end
        for _, id in ipairs(R.getPreventiveParts(vehicle)) do
            if not fitted[id] then
                jobs[id] = R.REPAIR_METHODS.MEDIUM
            end
        end
    end
    return jobs
end

---Returns what an overhaul works on, the declared fault of a CVT Addon gearbox included
-- @param table vehicle vehicle
-- @param table? systemKeys true by key of the systems covered, nil for every system
-- @return table parts true by part or fault
local function getOverhauledParts(vehicle, systemKeys)
    local parts = {}
    for systemId, systemParts in pairs(vehicle.spec_RealisticMechanicalSystems.systemParts) do
        if systemKeys == nil or systemKeys[systemId] then
            for _, partId in ipairs(systemParts) do
                parts[partId] = true
            end
        end
    end
    for partId, assemblyId in pairs(RMS_Config.SERVICES.OVERHAUL_ASSEMBLIES) do
        if parts[assemblyId] then
            parts[partId] = nil
        end
    end
    local addonFault = vehicle:getMachineFaults().CVT_ADDON_DAMAGE
    if (systemKeys == nil or systemKeys.transmission) and addonFault ~= nil and addonFault.isVisible then
        parts.CVT_ADDON_DAMAGE = true
    end
    return parts
end

---Returns the real work hours of a service
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param string? workshopKind workshop of a repair, whose warranty sets the method of its faults
-- @return float hours work hours
function RealisticMechanicalSystems.getServiceWorkHours(vehicle, serviceKind, firstChoice, secondChoice, workshopKind)
    local C, states = RMS_Config.SERVICES, RealisticMechanicalSystems.STATUS
    if serviceKind == states.INSPECTION then
        local key = RMS_Utils.getEnumKey(RealisticMechanicalSystems.INSPECTION_LEVELS, firstChoice)
        return getLabourHours(vehicle, C.INSPECTION_HOURS[key])
    elseif serviceKind == states.MAINTENANCE then
        local key = RMS_Utils.getEnumKey(RealisticMechanicalSystems.MAINTENANCE_LEVELS, firstChoice)
        local hours = getLabourHours(vehicle, C.MAINTENANCE_LABOUR_HOURS[key])
        for _, partId in ipairs(getRenewedParts(vehicle, firstChoice)) do
            hours = hours + RealisticMechanicalSystems.getRepairLabourHours(vehicle, partId, RealisticMechanicalSystems.REPAIR_METHODS.MEDIUM)
        end
        return hours + RMS_TyreWorkshop.getCheckHours(vehicle)
    elseif serviceKind == states.REPAIR then
        local ids = RealisticMechanicalSystems.getRepairQueue(vehicle, firstChoice, workshopKind)
        return getJointLabourHours(vehicle, getRepairJobs(vehicle, ids, firstChoice, secondChoice, workshopKind, true))
    elseif serviceKind == states.OVERHAUL then
        local jobs = {}
        for partId in pairs(getOverhauledParts(vehicle, RMS_Utils.getOverhaulSystemKeys(firstChoice, secondChoice))) do
            jobs[partId] = RealisticMechanicalSystems.REPAIR_METHODS.MEDIUM
        end
        return getJointLabourHours(vehicle, jobs)
    elseif serviceKind == states.BODYWORK then
        return (RMS_Bodywork.getDurationMs(vehicle, firstChoice) or 0) / 3600000
    elseif serviceKind == states.REMAP then
        return RMS_EngineRemap.getDurationHours(firstChoice)
    elseif serviceKind == states.TYRES then
        return RMS_TyreWorkshop.getWorkHours(vehicle, firstChoice, secondChoice)
    elseif serviceKind == states.REFILL then
        return C.REFILL_TIME / 3600000
    end
    return 0
end

local IMMEDIATE_SETTINGS = {
    [RealisticMechanicalSystems.STATUS.INSPECTION] = "IMMEDIATE_INSPECTION",
    [RealisticMechanicalSystems.STATUS.MAINTENANCE] = "IMMEDIATE_MAINTENANCE_REPAIR",
    [RealisticMechanicalSystems.STATUS.REPAIR] = "IMMEDIATE_MAINTENANCE_REPAIR",
    [RealisticMechanicalSystems.STATUS.OVERHAUL] = "IMMEDIATE_OVERHAUL",
    [RealisticMechanicalSystems.STATUS.BODYWORK] = "IMMEDIATE_BODYWORK",
    [RealisticMechanicalSystems.STATUS.REMAP] = "IMMEDIATE_REMAP",
    [RealisticMechanicalSystems.STATUS.TYRES] = "IMMEDIATE_TYRES",
    [RealisticMechanicalSystems.STATUS.REFILL] = "IMMEDIATE_REFILL"
}

---Tells whether the settings finish a service at once
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @return boolean isInstant true when finished at once
function RealisticMechanicalSystems.getIsServiceInstant(serviceKind)
    local setting = IMMEDIATE_SETTINGS[serviceKind]
    return setting ~= nil and RMS_Config.SERVICES[setting]
end

---Finishes every running service the settings make instant
function RealisticMechanicalSystems.finishInstantServices()
    if not g_currentMission:getIsServer() then
        return
    end
    for _, vehicle in pairs(RMS_Main.vehicles) do
        local spec = vehicle.spec_RealisticMechanicalSystems
        if RealisticMechanicalSystems.getIsServiceInstant(spec.currentState) and not spec.isUntracked then
            RealisticMechanicalSystems.finishServiceNow(vehicle)
            RealisticMechanicalSystems.raiseServiceGroups(vehicle)
        end
    end
end

---Returns the hours work keeps a machine at the workshop: a first opening day whole, the rest as short as the months of the game
-- @param float hours work hours
-- @return float hours hours at the workshop
local function getWorkshopStayHours(hours)
    local C = RMS_Config.WORKSHOPS
    local dayHours = C.CLOSING_HOUR - C.OPENING_HOUR
    if hours <= dayHours then
        return hours
    end
    return dayHours + (hours - dayHours) * g_currentMission.environment.daysPerPeriod / C.LONGEST_MONTH_DAYS
end

---Returns the work duration of a service, a second when instant
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param string? workshopKind workshop
-- @return float duration duration (ms)
local function getServiceWorkDurationMs(vehicle, serviceKind, firstChoice, secondChoice, workshopKind)
    local hours = RealisticMechanicalSystems.getServiceWorkHours(vehicle, serviceKind, firstChoice, secondChoice, workshopKind)
    if hours <= 0 then
        return 0
    end
    return RealisticMechanicalSystems.getIsServiceInstant(serviceKind) and 1000 or getWorkshopStayHours(hours) * 3600000
end

-- lists a running service fills, emptied when it starts or ends
local PENDING_SERVICE_LISTS = { "handledFaults", "faultsToInspect", "faultsToRepair", "pendingPreventiveParts",
    "pendingServiceClockStart",
    "pendingServiceClockTarget", "pendingOverhaulPartStart", "pendingOverhaulPartTarget", "pendingFluidRequirements" }

---Clears the state a running service keeps
-- @param table spec RMS specialization of the vehicle
local function clearRunningService(spec)
    for _, field in ipairs(PENDING_SERVICE_LISTS) do
        spec[field] = {}
    end
    spec.serviceChoice, spec.serviceDetail, spec.agreedPrice, spec.pendingServiceInvoice = nil, nil, nil, nil
    spec.serviceStepsDone, spec.serviceWorkTime, spec.serviceWorkDone = 0, 0, 0
end

---Returns the share of the running service already done
-- @param table spec RMS specialization of the vehicle
-- @return float share share, 0 to 1
local function getServiceShareDone(spec)
    if spec.serviceWorkTime <= 0 then
        return 0
    end
    return math.clamp(spec.serviceWorkDone / spec.serviceWorkTime, 0, 1)
end

---Returns the time the running service still takes
-- @param table spec RMS specialization of the vehicle
-- @return float timeLeft time left (ms)
local function getServiceTimeLeft(spec)
    return spec.serviceWorkTime - spec.serviceWorkDone
end
RealisticMechanicalSystems.getServiceTimeLeft = getServiceTimeLeft

---Returns the sumps a service clock covers
-- @param table vehicle vehicle
-- @param table clock service clock
-- @return table sumps true by sump
local function getServiceClockSumps(vehicle, clock)
    local sumps = {}
    for _, circuit in ipairs(clock.circuits) do
        local sump = RMS_Fluids.getSumpCircuit(vehicle, circuit)
        if RMS_Fluids.getCapacity(vehicle, sump) > 0 then
            sumps[sump] = true
        end
    end

    return sumps
end

---Returns the clocks a service renews, their start and target levels
-- @param table vehicle vehicle
-- @param table requirements fluid requirements of the service
-- @return table startLevels start level by clock key
-- @return table targetLevels target level by clock key
local function collectServiceClockTargets(vehicle, requirements)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local changedSumps = {}
    for _, requirement in ipairs(requirements) do
        if requirement.mode == "replace" then
            changedSumps[requirement.circuit] = true
        end
    end

    local startLevels, targetLevels = {}, {}
    for _, clock in ipairs(vehicle:getServiceClocks()) do
        local isChanged = true
        for sump in pairs(getServiceClockSumps(vehicle, clock)) do
            isChanged = isChanged and changedSumps[sump] == true
        end

        if isChanged then
            startLevels[clock.key] = spec[clock.progressKey]
            targetLevels[clock.key] = 0 -- fresh oil
        end
    end

    return startLevels, targetLevels
end

---Moves the renewed clocks toward their target by the progress
-- @param table spec RMS specialization of the vehicle
-- @param float ratio progress, 0 to 1
local function applyPendingServiceClockInterpolation(spec, ratio)
    for _, clock in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        local startLevel = spec.pendingServiceClockStart[clock.key]
        local renewedLevel = spec.pendingServiceClockTarget[clock.key]
        if startLevel ~= nil and renewedLevel ~= nil then
            spec[clock.progressKey] = startLevel + (renewedLevel - startLevel) * ratio
        end
    end
end

---Returns the parts of the running overhaul in the order its work fits them
-- @param table spec RMS specialization of the vehicle
-- @return table parts part ids
local function getOverhaulPartOrder(spec)
    local parts = {}
    for _, systemTitle in ipairs(RealisticMechanicalSystems.SYSTEMS_ORDER) do
        for _, partId in ipairs(spec.systemParts[RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, systemTitle)] or {}) do
            if spec.pendingOverhaulPartStart[partId] ~= nil then
                table.insert(parts, partId)
            end
        end
    end
    return parts
end

---Fits the overhauled parts one after the other by the progress
-- @param table spec RMS specialization of the vehicle
-- @param float ratio progress, 0 to 1
-- @return table fitted true by part fitted
local function applyPendingOverhaulPartInterpolation(spec, ratio)
    local parts, fitted = getOverhaulPartOrder(spec), {}
    for index, partId in ipairs(parts) do
        if ratio >= index / #parts then
            spec.partWear[partId] = spec.pendingOverhaulPartTarget[partId]
            fitted[partId] = true
        else
            spec.partWear[partId] = spec.pendingOverhaulPartStart[partId]
        end
    end
    for systemId in pairs(spec.systemParts) do
        RealisticMechanicalSystems.refreshSystemCondition(spec, systemId)
    end
    return fitted
end

---Lists the systems the adjustments of a major service reach
-- @param table vehicle vehicle
-- @return table systemKeys keys of the systems
function RealisticMechanicalSystems.getMajorServiceSystems(vehicle)
    local systems = vehicle.spec_RealisticMechanicalSystems.systems
    local systemKeys = {}
    for _, faultId in ipairs(RealisticMechanicalSystems.MAJOR_SERVICE_CHECKS) do
        local breakdown = RMS_Breakdowns.DEFINITIONS[faultId]
        local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, breakdown.system)
        if breakdown.fitsMachine(vehicle) and systems[systemId].enabled and not table.hasElement(systemKeys, systemId) then
            table.insert(systemKeys, systemId)
        end
    end
    return systemKeys
end

---Skips a vehicle in the tab selection while its service runs
-- @param function superFunc original function
-- @return boolean isTabbable false while its service runs
function RealisticMechanicalSystems:getIsTabbable(superFunc)
    local spec = self.spec_RealisticMechanicalSystems
    if not spec.isUntracked and self:getIsInWorkshop() then
        return false
    end
    return superFunc(self)
end

---Tells whether a workshop takes a machine in for a service now
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string workshopKind workshop
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @return boolean isTaken true when it does
local function getIsServiceTaken(vehicle, serviceKind, workshopKind, firstChoice, secondChoice)
    local STATUS = RealisticMechanicalSystems.STATUS
    if vehicle:getIsInWorkshop() or not RMS_Main:getIsWorkshopOpen(workshopKind) then
        return false
    elseif serviceKind == STATUS.OVERHAUL then
        return RMS_Utils.getIsOverhaulUseful(vehicle, firstChoice, secondChoice)
    elseif serviceKind == STATUS.BODYWORK then
        return RMS_Bodywork.isAllowed(vehicle, workshopKind, firstChoice, secondChoice)
    elseif serviceKind == STATUS.REMAP then
        return RMS_EngineRemap.getAvailability(vehicle, workshopKind, firstChoice)
    elseif serviceKind == STATUS.TYRES then
        return RMS_TyreWear.getIsFollowed(vehicle) and RMS_TyreWorkshop.getIsJobUseful(vehicle, firstChoice, secondChoice)
    end
    return true
end

---Lists what a service works on, step by step
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function prepareServiceSteps(vehicle, spec)
    local R = RealisticMechanicalSystems
    local serviceKind, firstChoice, secondChoice = spec.currentState, spec.serviceChoice, spec.serviceDetail
    if serviceKind == R.STATUS.INSPECTION or serviceKind == R.STATUS.MAINTENANCE then
        for faultId, fault in pairs(vehicle:getMachineFaults()) do
            if not fault.isVisible then
                table.insert(spec.faultsToInspect, faultId)
            end
        end
    elseif serviceKind == R.STATUS.REPAIR then
        spec.faultsToRepair = R.getRepairQueue(vehicle, firstChoice, spec.workshopKind)
        for _, line in ipairs(vehicle:getRepairPriceLines(firstChoice, secondChoice, spec.workshopKind)) do
            if line.isPreventive then
                spec.pendingPreventiveParts[line.faultId] = spec.preventiveParts[line.faultId]
            end
        end
    elseif serviceKind == R.STATUS.OVERHAUL then
        local systemKeys = RMS_Utils.getOverhaulSystemKeys(firstChoice, secondChoice)
        for systemId in pairs(spec.systems) do
            if systemKeys == nil or systemKeys[systemId] then
                for _, partId in ipairs(spec.systemParts[systemId]) do
                    spec.pendingOverhaulPartStart[partId] = spec.partWear[partId]
                    spec.pendingOverhaulPartTarget[partId] = 0
                end
            end
        end
    end
    spec.pendingFluidRequirements = RMS_Fluids.getServiceRequirements(vehicle, serviceKind, firstChoice, secondChoice, spec.faultsToRepair)
    spec.pendingServiceClockStart, spec.pendingServiceClockTarget = collectServiceClockTargets(vehicle, spec.pendingFluidRequirements)
end

---Starts a service: the machine stops, its work is listed, timed and priced
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string workshopKind workshop
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param boolean readsCodes true when the workshop reads the fault codes
-- @return boolean isStarted true when the service runs
function RealisticMechanicalSystems:beginWorkshopService(serviceKind, workshopKind, firstChoice, secondChoice, readsCodes)
    if not getIsServiceTaken(self, serviceKind, workshopKind, firstChoice, secondChoice) then
        return false
    end
    local R, spec = RealisticMechanicalSystems, self.spec_RealisticMechanicalSystems
    local duration = getServiceWorkDurationMs(self, serviceKind, firstChoice, secondChoice, workshopKind)
    if self:getIsOperating() then
        self:stopMotor()
    end
    RMS_Main.settleVehicle(self)

    clearRunningService(spec)
    spec.workshopKind, spec.serviceReadsFaultCodes = workshopKind, readsCodes
    if duration > 0 then
        spec.currentState, spec.serviceChoice, spec.serviceDetail = serviceKind, firstChoice, secondChoice
        prepareServiceSteps(self, spec)
        -- an overhaul ordered without its invoice is priced in the log
        if serviceKind ~= R.STATUS.OVERHAUL then
            spec.agreedPrice = self:getWorkshopPrice(serviceKind, firstChoice, secondChoice)
        end
        spec.serviceStepTime, spec.serviceWorkTime = RMS_Thermal.getWorldTimeMS(), duration
        logDebug(string.format("%s: %s for %.2f h", self:getFullName(), serviceKind, duration / 3600000))
        g_messageCenter:publish(MessageType.RMS_VEHICLE_SERVICE_CHANGED, self)
    end

    R.raiseRMSDirty(self, R.SYNC_GROUP.STATE + R.SYNC_GROUP.SERVICE_PROGRESS + R.SYNC_GROUP.SERVICE_CONTEXT)
    if serviceKind == R.STATUS.BODYWORK then
        spec.bodyworkPreviewFinalized = false
        RMS_Bodywork.syncPreview(self)
    end
    return self:getIsInWorkshop()
end

---Repairs one fault of the queue: fits its parts, or puts a state back to new by removing its fault
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param string faultId breakdown
-- @param string firstChoice RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? secondChoice RealisticMechanicalSystems.PART_QUALITIES
local function processPendingRepairStep(vehicle, spec, faultId, firstChoice, secondChoice)
    if vehicle:getMachineFaults()[faultId] == nil then
        return
    end
    firstChoice, secondChoice = RealisticMechanicalSystems.getFaultRepairOptions(vehicle, faultId, firstChoice, secondChoice, spec.workshopKind)
    local qualityKey = RMS_Utils.getEnumKey(RealisticMechanicalSystems.PART_QUALITIES, secondChoice)

    table.insert(spec.handledFaults, faultId)
    if not RMS_Breakdowns.DEFINITIONS[faultId].isPartFault then
        vehicle:removeMachineFaults({ faultId })
        return
    end

    local C = RMS_Config.SERVICES
    local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, RMS_Breakdowns.DEFINITIONS[faultId].system)

    if firstChoice == RealisticMechanicalSystems.REPAIR_METHODS.LOW then
        vehicle:pauseMachineFault(faultId, RealisticMechanicalSystems.drawWorkDelay(RMS_Config.MACHINE.QUICK_FIX_HOURS))
    else
        local R = RealisticMechanicalSystems
        local fault = vehicle:getMachineFaults()[faultId]
        local stage, donorHours = fault.stage, fault.usedPartHours
        -- as the quote bills it: a cover pays the fault's own part, the factory warranty also what the fault broke,
        -- the farm pays the other parts its stage breaks that no cover of their own pays, and they get their cover
        local isUsedCovered = R.getIsUsedPartWarrantyCovered(vehicle, faultId, firstChoice, secondChoice)
        local isCovered = isUsedCovered or vehicle:getIsWarrantyCovered(spec.workshopKind, faultId)
        local isAllCovered = isCovered and not isUsedCovered and R.getIsWithinWarrantyLimits(vehicle)
        ---Tells whether the farm pays a part this repair fits
        -- @param string partId part
        -- @return boolean isPaid true when the farm pays it
        local function getIsPartPaid(partId)
            if not isCovered then return true end
            local expiry = spec.partWarranty[partId]
            return not isAllCovered and partId ~= faultId and (expiry == nil or vehicle.age >= expiry)
        end
        vehicle:removeMachineFaults({ faultId })

        local wear = 0
        if secondChoice == RealisticMechanicalSystems.PART_QUALITIES.USED and donorHours ~= nil then
            wear = donorHours / RMS_Config.MACHINE.MACHINE_LIFE_HOURS
        end
        local renewedParts = RealisticMechanicalSystems.getRepairFittedParts(vehicle, faultId, stage, firstChoice, spec.partWear,
            function(partId) return vehicle:getHasMachineFault(partId) end)
        for _, partId in ipairs(renewedParts) do
            RealisticMechanicalSystems.recordPartWarranty(vehicle, partId, secondChoice, getIsPartPaid(partId), donorHours)
            RealisticMechanicalSystems.markFittedPart(vehicle, partId, secondChoice)
            if spec.partWear[partId] ~= nil then
                RealisticMechanicalSystems.setFittedPartWear(spec, partId, wear)
            end
        end
        RealisticMechanicalSystems.refreshSystemCondition(spec, systemId)
        if faultId == "CVT_ADDON_DAMAGE" then
            vehicle.spec_CVTaddon.CVTdamage = wear * 100
        end

        if RMS_Consumables.getFilterOfBreakdown(faultId) ~= nil then
            RMS_Consumables.renewFilters(vehicle, faultId)
        elseif math.random() < C.DEFECTIVE_PART_CHANCES[qualityKey] then
            vehicle:addMachineFault(faultId, stage, { isActive = false, source = RealisticMechanicalSystems.FAULT_ORIGINS.DEFECTIVE_PARTS })
        end
    end
end

---Fits a worn part replaced in prevention, as a repair fits a part
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param string partId part
-- @param string partQuality RealisticMechanicalSystems.PART_QUALITIES
-- @param integer donorHours work hours of the donor machine of a used part, 0 for none
local function fitPreventivePart(vehicle, spec, partId, partQuality, donorHours)
    local R, C = RealisticMechanicalSystems, RMS_Config.SERVICES
    local donor = donorHours > 0 and donorHours or nil
    local wear = partQuality == R.PART_QUALITIES.USED and donor ~= nil and donor / RMS_Config.MACHINE.MACHINE_LIFE_HOURS or 0
    R.recordPartWarranty(vehicle, partId, partQuality, true, donor)
    R.markFittedPart(vehicle, partId, partQuality)
    if spec.partWear[partId] ~= nil then
        R.setFittedPartWear(spec, partId, wear)
    end
    R.refreshSystemCondition(spec, RMS_Utils.getSystemId(R.SYSTEMS, RMS_Breakdowns.DEFINITIONS[partId].system))
    if RMS_Consumables.getFilterOfBreakdown(partId) ~= nil then
        RMS_Consumables.renewFilters(vehicle, partId)
    elseif math.random() < C.DEFECTIVE_PART_CHANCES[RMS_Utils.getEnumKey(R.PART_QUALITIES, partQuality)] then
        vehicle:addMachineFault(partId, 1, { isActive = false, source = R.FAULT_ORIGINS.DEFECTIVE_PARTS })
    end
end

---Fits a part an overhaul renews at the wear of its target
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param string partId part
-- @param float wear wear it comes back to
local function fitOverhauledPart(vehicle, spec, partId, wear)
    if wear == 0 then
        RealisticMechanicalSystems.setFittedPartWear(spec, partId, wear)
        RealisticMechanicalSystems.markFittedPart(vehicle, partId, RealisticMechanicalSystems.PART_QUALITIES.OEM)
    else
        spec.partAbuse[partId] = nil
    end
    RealisticMechanicalSystems.recordPartWarranty(vehicle, partId, RealisticMechanicalSystems.PART_QUALITIES.OEM, true)
end

---Renews the filters and spark plugs of the systems an overhaul covers
-- @param table vehicle vehicle
-- @param table? systemKeys true by key of the systems covered, nil for every system
local function renewOverhaulFilters(vehicle, systemKeys)
    for key in pairs(vehicle.spec_RealisticMechanicalSystems.systems) do
        if systemKeys == nil or systemKeys[key] then
            RMS_Consumables.renewFilters(vehicle, nil, nil, key)
        end
    end
end

---Tells whether the running overhaul brings every part of a system back to new
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
-- @return boolean isRenewed true when it does
local function getIsSystemRenewedByOverhaul(spec, systemId)
    local parts = spec.systemParts[systemId]
    for _, partId in ipairs(parts) do
        if spec.pendingOverhaulPartTarget[partId] ~= 0 then
            return false
        end
    end
    return parts[1] ~= nil
end

---Starts the wear history of a system made new again
-- @param table spec RMS specialization of the vehicle
-- @param string systemId key of the system
local function clearSystemWearHistory(spec, systemId)
    spec.causeWear[systemId] = { total = 0 }
    spec.lastOverloadStress[systemId] = nil
end

---Repairs the faults of the systems an overhaul makes new, renews their filters and spark plugs
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table? systemKeys true by key of the systems, nil for every system
-- @return table repairedIds breakdowns repaired
local function finishOverhauledSystems(vehicle, spec, systemKeys)
    if RMS_Utils.hasAddonGearbox(vehicle) and (systemKeys == nil or systemKeys.transmission) then
        vehicle.spec_CVTaddon.CVTdamage = 0
    end
    if systemKeys == nil or systemKeys.engine then
        spec.airFilterDirt, spec.airFilterResidue = 0, 0
    end
    if systemKeys == nil or systemKeys.cooling then
        spec.radiatorDirt = 0
    end

    local repairedIds = {}
    for faultId in pairs(spec.machineFaults) do
        local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, RMS_Breakdowns.DEFINITIONS[faultId].system)
        if RealisticMechanicalSystems.getCanRepairFault(vehicle, faultId) and (systemKeys == nil or systemKeys[systemId]) then
            table.insert(repairedIds, faultId)
        end
    end
    if #repairedIds > 0 then
        vehicle:removeMachineFaults(repairedIds)
    end
    -- a filter whose fault it repairs is changed, as a repair changes it
    for _, faultId in ipairs(repairedIds) do
        if RMS_Consumables.getFilterOfBreakdown(faultId) ~= nil then
            RMS_Consumables.renewFilters(vehicle, faultId)
        end
    end
    renewOverhaulFilters(vehicle, systemKeys)
    if systemKeys == nil or systemKeys.fuel then
        RMS_Breakdowns.cleanParticulateFilter(vehicle)
    end
    return repairedIds
end

---Takes the steps of a list the work has reached
-- @param table spec RMS specialization of the vehicle
-- @param table faultIds faults of the list
-- @param function takeStep called with each fault reached
local function takeReachedSteps(spec, faultIds, takeStep)
    local reached = math.floor(getServiceShareDone(spec) * #faultIds)
    for step = spec.serviceStepsDone + 1, reached do
        spec.serviceStepsDone = step
        takeStep(faultIds[step])
    end
end

---Looks for a hidden fault, as the service under way can
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param string faultId breakdown
-- @return boolean isFound true when it shows now
local function lookForFault(vehicle, spec, faultId)
    local R = RealisticMechanicalSystems
    local fault = vehicle:getMachineFaults()[faultId]
    if fault == nil or fault.isVisible then
        return false
    end
    local share = 1
    if spec.currentState == R.STATUS.INSPECTION then
        share = R.getInspectionDetectionShare(spec.serviceChoice, R.getBreakdownNeedsDiagnosticTool(faultId))
    elseif not R.getMaintenanceChecksBreakdown(faultId, fault, spec.serviceChoice, spec.serviceReadsFaultCodes) then
        share = 0
    end
    local isSeen = math.random() < RMS_Breakdowns.DEFINITIONS[faultId].stages[fault.stage].discoveryChance * share
    if isSeen and (fault.isActive or R.getInspectionFindsDormant(spec.serviceChoice)) then
        fault.isVisible = true
        table.insert(spec.handledFaults, faultId)
        return true
    end
    return false
end

---Advances the running service, within the opening hours of its workshop
-- @param float dt time of the step (ms)
-- @param boolean? ignoreWorkshopHours true to work outside the opening hours
function RealisticMechanicalSystems:updateWorkshopService(dt, ignoreWorkshopHours)
    if not self:getIsInWorkshop() then
        return
    end
    local R, spec = RealisticMechanicalSystems, self.spec_RealisticMechanicalSystems
    local now = RMS_Thermal.getWorldTimeMS()
    local workTime = dt * getClockSpeed()
    if not ignoreWorkshopHours then
        -- the first step begins with the job, not with the round before it
        workTime = math.min(workTime, now - spec.serviceStepTime)
        if not RMS_Main:getIsWorkshopAlwaysOpen(spec.workshopKind) then
            workTime = RMS_Main.getWorkshopOpenTime(now, workTime)
        end
    end
    if workTime <= 0 then
        return
    end
    spec.serviceWorkDone = math.min(spec.serviceWorkDone + workTime, spec.serviceWorkTime)
    spec.serviceStepTime = now

    local isAnyFound = false
    takeReachedSteps(spec, spec.faultsToInspect, function(faultId)
        isAnyFound = lookForFault(self, spec, faultId) or isAnyFound
    end)
    if isAnyFound then
        R.raiseRMSDirty(self, R.SYNC_GROUP.BREAKDOWNS)
    end
    takeReachedSteps(spec, spec.faultsToRepair, function(faultId)
        processPendingRepairStep(self, spec, faultId, spec.serviceChoice, spec.serviceDetail)
    end)

    if spec.currentState == R.STATUS.MAINTENANCE or spec.currentState == R.STATUS.OVERHAUL then
        applyPendingServiceClockInterpolation(spec, getServiceShareDone(spec))
    end
    if spec.currentState == R.STATUS.OVERHAUL then
        applyPendingOverhaulPartInterpolation(spec, getServiceShareDone(spec))
    end
    if spec.currentState == R.STATUS.REPAIR or spec.currentState == R.STATUS.OVERHAUL then
        self:refreshOverallCondition()
    end

    if getServiceTimeLeft(spec) <= 0 then
        self:finishWorkshopService()
    end
end

---Tells whether only a diagnostic tool reads a breakdown
-- @param string faultId breakdown
-- @return boolean needsTool true when only a tool reads it
function RealisticMechanicalSystems.getBreakdownNeedsDiagnosticTool(faultId)
    local operation = RMS_Config.SERVICES.REPAIR_OPERATIONS[faultId]
    return operation ~= nil and RMS_Config.SERVICES.INSPECTION_TOOL_CATEGORIES[operation.category] == true
end

---Returns the share of its detection chance a fault keeps under an inspection
-- @param string inspectionType inspection level
-- @param boolean needsTool true when only a diagnostic tool reads the fault
-- @return float share share of the chance
function RealisticMechanicalSystems.getInspectionDetectionShare(inspectionType, needsTool)
    if needsTool and inspectionType == RealisticMechanicalSystems.INSPECTION_LEVELS.VISUAL then
        return 0
    end
    return 1
end

---Tells whether an inspection also looks for the dormant faults
-- @param string? inspectionType inspection level
-- @return boolean findsDormant true for a complete inspection
function RealisticMechanicalSystems.getInspectionFindsDormant(inspectionType)
    return inspectionType == RealisticMechanicalSystems.INSPECTION_LEVELS.COMPLETE
end

---Tells whether a maintenance looks for a fault: by what it shows, by what its level checks, or by its code
-- @param string faultId breakdown
-- @param table breakdown state of the breakdown
-- @param string maintenanceLevel maintenance level
-- @param boolean readsCodes true when the workshop reads the fault codes
-- @return boolean isChecked true when the maintenance looks for it
function RealisticMechanicalSystems.getMaintenanceChecksBreakdown(faultId, breakdown, maintenanceLevel, readsCodes)
    local R = RealisticMechanicalSystems
    local serviced = RMS_Breakdowns.DEFINITIONS[faultId].stages[breakdown.stage].serviced
    if #R.getBreakdownFieldHints(faultId, breakdown) > 0
        or serviced ~= nil and breakdown.isActive and (serviced == true or serviced == breakdown.branch) then
        return true
    elseif R.getBreakdownNeedsDiagnosticTool(faultId) then
        return readsCodes
    end
    return table.hasElement(R.SERVICE_CHECKS, faultId)
        or maintenanceLevel == R.MAINTENANCE_LEVELS.PREVENTIVE and table.hasElement(R.MAJOR_SERVICE_CHECKS, faultId)
end

local TELLTALE_YEARS = { engine = 1990, transmission = 1990, brakes = 1980, battery = 1950, coolant = 1950, warning = 1990,
    service = 1970, oil = 0, coolantLevel = 1981 }
local POWERSHIFT_OIL_LAMP_YEAR = 1969

---Tells whether every gear and range of a machine shifts under load, a truck's robotised gearbox left out
-- @param table vehicle vehicle
-- @return boolean isFullPowershift true for such a gearbox
local function getIsFullPowershift(vehicle)
    local POWERSHIFT = VehicleMotor.TRANSMISSION_TYPE.POWERSHIFT
    local motor = vehicle:getMotor()
    return motor.gearType == POWERSHIFT and (motor.gearGroups == nil or motor.groupType == POWERSHIFT)
        and not vehicle.spec_RealisticMechanicalSystems.isTruck
end

---Tells whether the dashboard of a machine carries a telltale
-- @param table vehicle vehicle
-- @param string telltaleId telltale
-- @return boolean isFitted true when it carries it
function RealisticMechanicalSystems.getIsTelltaleFitted(vehicle, telltaleId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if telltaleId == "preheat" then
        return spec.isDieselVehicle
    elseif telltaleId == "dpf" then
        return spec.hasParticulateFilter == true
    elseif telltaleId == "tractionBattery" or telltaleId == "limitedPower" then
        return spec.isElectricMachine
    elseif telltaleId == "fanReversal" then
        return spec.hasReversibleFan
    elseif telltaleId == "gearbox" then
        return RMS_Utils.getHasDashboardScreen(vehicle) and RealisticMechanicalSystems.getIsTelltaleFitted(vehicle, "transmission")
    elseif telltaleId == "pto" then
        return RMS_Utils.getHasDashboardScreen(vehicle) and RMS_Utils.getHasPtoDisplay(vehicle)
    elseif telltaleId == "diffLock" or telltaleId == "frontDrive" then
        return RMS_Utils.getHasDashboardScreen(vehicle) and RMS_Drivetrain.getIsAvailable(vehicle)
            and (telltaleId == "diffLock" or RMS_Drivetrain.getHasCenterDifferential(vehicle))
    elseif telltaleId == "oil" and RMS_Fluids.getCapacity(vehicle, "crankcaseOil") <= 0 then
        return false
    elseif telltaleId == "transmission" then
        if RMS_Drivetrain.getIsRoadVehicleCategory(vehicle) and not spec.isTruck then
            return false
        elseif spec.year >= POWERSHIFT_OIL_LAMP_YEAR and getIsFullPowershift(vehicle) then
            return true
        end
    end
    return TELLTALE_YEARS[telltaleId] <= spec.year
end

---Returns the telltale a fault lights, the warning when the dashboard has no other for it
-- @param table vehicle vehicle
-- @param string telltaleId telltale the fault declares
-- @return string telltaleId telltale it lights
function RealisticMechanicalSystems.getFaultTelltale(vehicle, telltaleId)
    -- the transmission telltale shows its oil temperature alone
    if telltaleId == "transmission"
        or RMS_Breakdowns.FAULT_SYMBOLS[telltaleId] and not RealisticMechanicalSystems.getIsTelltaleFitted(vehicle, telltaleId) then
        return "warning"
    end
    return telltaleId
end

---Tells whether the coolant level sensor of a machine reads a low level
-- @param table vehicle vehicle
-- @return boolean isLow true once the expansion tank is down to its minimum
function RealisticMechanicalSystems.getIsCoolantLevelLow(vehicle)
    return RealisticMechanicalSystems.getIsTelltaleFitted(vehicle, "coolantLevel")
        and vehicle.spec_RealisticMechanicalSystems.coolantLevel <= 1 - RMS_Config.THERMAL.COOLANT_RESERVE
end

---Tells whether the gearbox oil is hot enough to light its lamp
-- @param table vehicle vehicle
-- @return boolean isHot true when it is
function RealisticMechanicalSystems.getIsGearboxOilHot(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.gearboxOilTemp > RMS_Config.SYSTEMS.TRANSMISSION.OIL_LAMP_TEMP
end

---Tells whether a hydraulic oil apart from the gearbox's is hot enough to warn the driver
-- @param table vehicle vehicle
-- @return boolean isHot true when it is
function RealisticMechanicalSystems.getIsHydraulicOilHot(vehicle)
    local temperature = vehicle.spec_RealisticMechanicalSystems.hydraulicTemperature
    return temperature ~= nil and temperature > RMS_Config.SYSTEMS.HYDRAULICS.HOT_TEMPERATURE
end

---Tells whether the controllers of a machine read a low hydraulic oil level
-- @param table vehicle vehicle
-- @return boolean isLow true under the minimum mark
function RealisticMechanicalSystems.getIsHydraulicOilLow(vehicle)
    return vehicle.spec_RealisticMechanicalSystems.systems.hydraulics.enabled
        and RMS_Fluids.getLevel(vehicle, "hydraulicOil") < RMS_Config.FLUIDS.LEVEL_MIN_MARK
        and RMS_DiagnosticTool.getHasControllers(vehicle)
end

---Tells whether the controllers saw a breakdown: seeing it now, or its code kept in their memory
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @return boolean isSeen true when they saw it
local function getIsSeenByControllers(vehicle, faultId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec.seenBreakdowns[faultId] then
        return true
    end
    for _, entry in ipairs(RMS_FaultMemory.getEntries(vehicle)) do
        if entry.faultId == faultId then
            return true
        end
    end
    return false
end

---Tells whether a machine lights a telltale for an unidentified fault
-- @param table vehicle vehicle
-- @return boolean hasWarning true when it lights one
function RealisticMechanicalSystems.getHasUnidentifiedWarning(vehicle)
    for faultId, breakdown in pairs(vehicle:getMachineFaults()) do
        local definition = RMS_Breakdowns.DEFINITIONS[faultId]
        if definition.isPartFault and breakdown.isActive and not breakdown.isVisible
            and (definition.seenBy == nil or getIsSeenByControllers(vehicle, faultId)) then
            for _, indicator in ipairs(RMS_Utils.getBranchItems(definition.stages[breakdown.stage].indicators, breakdown)) do
                local lampId = RealisticMechanicalSystems.getFaultTelltale(vehicle, indicator.id)
                if RealisticMechanicalSystems.getIsTelltaleFitted(vehicle, lampId) then
                    return true
                end
            end
        end
    end
    return false
end

---Tells whether a maintenance level fits a new air filter
-- @param string? maintenanceLevel maintenance level
-- @return boolean renewsFilter true above the standard level
function RealisticMechanicalSystems.getMaintenanceRenewsAirFilter(maintenanceLevel)
    return maintenanceLevel ~= RealisticMechanicalSystems.MAINTENANCE_LEVELS.STANDARD
end

---Ends a maintenance: worn parts of a major one, filters, and the faults it found that stay
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function finishMaintenance(vehicle, spec)
    local R = RealisticMechanicalSystems
    local level, quality = spec.serviceChoice, spec.serviceDetail
    if level == R.MAINTENANCE_LEVELS.PREVENTIVE then
        local fittedQuality = quality == R.PART_QUALITIES.OEM and quality or R.PART_QUALITIES.AFTERMARKET
        for _, partId in ipairs(R.MAJOR_SERVICE_CHECKS) do
            local definition = RMS_Breakdowns.DEFINITIONS[partId]
            if definition.fitsMachine(vehicle) and RMS_Utils.getIsPartWorn(partId, spec.partWear[partId]) then
                R.setFittedPartWear(spec, partId, 0)
                R.markFittedPart(vehicle, partId, fittedQuality)
                R.recordPartWarranty(vehicle, partId, quality, not vehicle:isLeaseMaintenanceCovered(spec.workshopKind))
                R.refreshSystemCondition(spec, RMS_Utils.getSystemId(R.SYSTEMS, definition.system))
            end
        end
        vehicle:refreshOverallCondition()
    end

    RMS_TyreWorkshop.setPressures(vehicle)
    RMS_Consumables.renewFilters(vehicle, nil, level)
    if math.random() < RMS_Config.SERVICES.DEFECTIVE_PART_CHANCES[RMS_Utils.getEnumKey(R.PART_QUALITIES, quality)] then
        RMS_Consumables.addDefectiveFilter(vehicle, level)
    end

    local remaining = {}
    for _, faultId in ipairs(spec.handledFaults) do
        if vehicle:getHasMachineFault(faultId) then
            table.insert(remaining, faultId)
        end
    end
    spec.handledFaults = remaining
end

---Ends a repair: the faults left, the codes of the controllers, then the parts replaced in prevention
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function finishRepair(vehicle, spec)
    for step = spec.serviceStepsDone + 1, #spec.faultsToRepair do
        spec.serviceStepsDone = step
        processPendingRepairStep(vehicle, spec, spec.faultsToRepair[step], spec.serviceChoice, spec.serviceDetail)
    end
    if spec.serviceReadsFaultCodes and RMS_FaultMemory.hasEntries(vehicle) then
        RMS_FaultMemory.update(vehicle, true)
        RMS_FaultMemory.clearInactive(vehicle, nil)
    end

    local partIds = {}
    for partId in pairs(spec.pendingPreventiveParts) do
        table.insert(partIds, partId)
    end
    table.sort(partIds)
    for _, partId in ipairs(partIds) do
        fitPreventivePart(vehicle, spec, partId, spec.serviceDetail, spec.pendingPreventiveParts[partId])
        spec.preventiveParts[partId] = nil
    end
    vehicle:refreshOverallCondition()
end

---Ends an overhaul: its parts fitted, the wear history and the faults of its systems cleared
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function finishOverhaul(vehicle, spec)
    applyPendingOverhaulPartInterpolation(spec, 1)
    for partId, wear in pairs(spec.pendingOverhaulPartTarget) do
        fitOverhauledPart(vehicle, spec, partId, wear)
    end
    for systemId in pairs(spec.systemParts) do
        if getIsSystemRenewedByOverhaul(spec, systemId) then
            clearSystemWearHistory(spec, systemId)
        end
    end
    vehicle:refreshOverallCondition()
    spec.handledFaults = finishOverhauledSystems(vehicle, spec,
        RMS_Utils.getOverhaulSystemKeys(spec.serviceChoice, spec.serviceDetail))
end

---Ends a bodywork: the colours ordered, then the paint as new
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @return boolean isPainted false when the colours could not be applied
local function finishBodywork(vehicle, spec)
    RMS_Bodywork.restorePreview(vehicle, true)
    local isFull = spec.serviceChoice == RMS_Bodywork.FULL
    if isFull and not RMS_Bodywork.applyColors(vehicle, spec.serviceDetail) then
        Logging.warning("RMS: Bodywork color application failed for %s; service cancelled", tostring(vehicle.configFileName))
        return false
    end
    RMS_Bodywork.clearWear(vehicle)
    if isFull then
        RMS_BodyworkColorEvent.sendToClients(vehicle, spec.serviceDetail)
    end
    return true
end

---Cleans what a maintenance cleans and greases
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function cleanMaintainedMachine(vehicle, spec)
    spec.radiatorDirt = 0
    if RealisticMechanicalSystems.getMaintenanceRenewsAirFilter(spec.serviceChoice) then
        spec.airFilterResidue = 0
    end
    spec.airFilterDirt = spec.airFilterResidue
    RMS_Greasing.greaseAll(vehicle)
end

---Returns the line telling the owner how a service ended
-- @param table vehicle vehicle
-- @param string textKey l10n key of the line
-- @return string text line
local function getServiceNotice(vehicle, textKey)
    local service = RMS_Utils.formatServiceState(vehicle:getWorkshopStatus())
    return string.format(g_i18n:getText("rms_hud_vehicle_notification"), vehicle:getFullName(),
        string.format(g_i18n:getText(textKey), service))
end

---Returns what an inspection tells the owner of the faults known
-- @param table vehicle vehicle
-- @return string text line
local function getFindingsNotice(vehicle)
    local count = 0
    for _, fault in pairs(vehicle:getMachineFaults()) do
        if fault.isVisible then
            count = count + 1
        end
    end
    if count > 0 then
        return string.format(g_i18n:getText("rms_machine_inspection_issues_detected_notification"), count)
    end
    return g_i18n:getText("rms_machine_inspection_no_issues_detected_notification")
end

---Frees the machine once its service is over and sends its state to the players
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param integer groups sync groups to send beside those of the service
local function leaveWorkshop(vehicle, spec, groups)
    local R = RealisticMechanicalSystems
    spec.currentState = R.STATUS.READY
    clearRunningService(spec)
    R.raiseRMSDirty(vehicle, R.SYNC_GROUP.STATE + R.SYNC_GROUP.SERVICE_PROGRESS + R.SYNC_GROUP.SERVICE_CONTEXT + groups)
    g_messageCenter:publish(MessageType.RMS_VEHICLE_SERVICE_CHANGED, vehicle)
end

---Ends the running service: its result, its log entry, and the machine back to its owner
function RealisticMechanicalSystems:finishWorkshopService()
    local R, spec = RealisticMechanicalSystems, self.spec_RealisticMechanicalSystems
    local STATUS, serviceKind = R.STATUS, spec.currentState
    applyPendingServiceClockInterpolation(spec, 1)
    for key in pairs(spec.pendingServiceClockTarget) do
        spec.serviceCalendar[key] = self.age
    end

    if serviceKind == STATUS.MAINTENANCE then
        finishMaintenance(self, spec)
    elseif serviceKind == STATUS.OVERHAUL then
        finishOverhaul(self, spec)
    elseif serviceKind == STATUS.REPAIR then
        finishRepair(self, spec)
    elseif serviceKind == STATUS.REMAP then
        RMS_EngineRemap.complete(self, spec.serviceChoice)
    elseif serviceKind == STATUS.TYRES then
        RMS_TyreWorkshop.fit(self, spec.serviceChoice, spec.serviceDetail)
    elseif serviceKind == STATUS.BODYWORK and not finishBodywork(self, spec) then
        self:abortWorkshopService()
        return
    end
    self:updateFaultEffects()
    local entry = self:recordServiceEntry(serviceKind, spec.serviceChoice, spec.serviceDetail, spec.agreedPrice, true, spec.pendingServiceInvoice)
    entry.isVisible = true

    -- a machine serviced at a workshop comes back washed
    if spec.workshopKind ~= R.WORKSHOP.MOBILE and (serviceKind == STATUS.MAINTENANCE or serviceKind == STATUS.REPAIR
        or serviceKind == STATUS.OVERHAUL or serviceKind == STATUS.BODYWORK) then
        self:setDirtAmount(0)
    end
    RMS_Fluids.applyServiceRequirements(self, spec.pendingFluidRequirements)
    if serviceKind == STATUS.MAINTENANCE then
        cleanMaintainedMachine(self, spec)
    end

    local notice = getServiceNotice(self, "rms_machine_maintenance_complete_notification")
    if serviceKind == STATUS.INSPECTION or serviceKind == STATUS.MAINTENANCE then
        notice = notice .. ". " .. getFindingsNotice(self)
    end
    if self:getOwnerFarmId() == g_currentMission:getFarmId() then
        g_currentMission.hud:addSideNotification({1, 1, 1, 1}, notice)
        RMS_SoundManager.playSample(RMS_Main.samples.serviceDone2D)
    end
    leaveWorkshop(self, spec, 0)
    RMS_WorkshopStatusEvent.send(self, notice, entry)
end

---Keeps what an overhaul stopped on its way has fitted: its parts, the systems it finished and their oil
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function keepOverhauledParts(vehicle, spec)
    local fitted, finishedKeys = applyPendingOverhaulPartInterpolation(spec, getServiceShareDone(spec)), {}
    for partId in pairs(fitted) do
        fitOverhauledPart(vehicle, spec, partId, spec.pendingOverhaulPartTarget[partId])
    end
    for systemId, parts in pairs(spec.systemParts) do
        local isFinished = parts[1] ~= nil
        for _, partId in ipairs(parts) do
            isFinished = isFinished and fitted[partId] == true
        end
        if isFinished then
            if getIsSystemRenewedByOverhaul(spec, systemId) then
                clearSystemWearHistory(spec, systemId)
            end
            finishedKeys[systemId] = true
        end
    end
    vehicle:refreshOverallCondition()
    local handledFaults = next(finishedKeys) ~= nil and finishOverhauledSystems(vehicle, spec, finishedKeys) or {}

    -- faults of the replaced parts
    local partFaults = {}
    for partId in pairs(fitted) do
        if spec.machineFaults[partId] ~= nil and RealisticMechanicalSystems.getCanRepairFault(vehicle, partId) then
            table.insert(partFaults, partId)
            table.insert(handledFaults, partId)
        end
    end
    if #partFaults > 0 then
        vehicle:removeMachineFaults(partFaults)
    end
    for _, faultId in ipairs(partFaults) do
        if RMS_Consumables.getFilterOfBreakdown(faultId) ~= nil then
            RMS_Consumables.renewFilters(vehicle, faultId)
        end
    end
    spec.handledFaults = handledFaults

    -- oil of the finished systems, paid at the start; the clocks put back after it keep theirs fresh
    local finishedSumps, finishedFluids = {}, {}
    for systemId in pairs(finishedKeys) do
        local circuit = RMS_Fluids.SYSTEM_TO_CIRCUIT[systemId]
        if circuit ~= nil then
            finishedSumps[RMS_Fluids.getSumpCircuit(vehicle, circuit)] = true
        end
    end
    for _, requirement in ipairs(spec.pendingFluidRequirements) do
        if finishedSumps[requirement.circuit] then
            table.insert(finishedFluids, requirement)
        end
    end
    RMS_Fluids.applyServiceRequirements(vehicle, finishedFluids)
    local _, clockTargets = collectServiceClockTargets(vehicle, finishedFluids)
    for key, target in pairs(clockTargets) do
        spec.pendingServiceClockStart[key] = target
        spec.serviceCalendar[key] = vehicle.age
    end
end

---Stops the running service before its end, the log keeping it as not completed
function RealisticMechanicalSystems:abortWorkshopService()
    RMS_Main.settleVehicle(self)
    if not self:getIsInWorkshop() then
        return
    end
    local R, spec = RealisticMechanicalSystems, self.spec_RealisticMechanicalSystems
    if spec.currentState == R.STATUS.BODYWORK then
        RMS_Bodywork.restorePreview(self, true)
    elseif spec.currentState == R.STATUS.OVERHAUL then
        keepOverhauledParts(self, spec)
    end
    -- work cancelled leaves the service clocks as it found them
    for _, clock in ipairs(R.SERVICE_CLOCKS) do
        spec[clock.progressKey] = spec.pendingServiceClockStart[clock.key] or spec[clock.progressKey]
    end
    self:updateFaultEffects()
    local entry = self:recordServiceEntry(spec.currentState, spec.serviceChoice, spec.serviceDetail, spec.agreedPrice, false,
        spec.pendingServiceInvoice)
    entry.isVisible = true

    local notice = getServiceNotice(self, "rms_machine_maintenance_cancelled_notification")
    if self:getOwnerFarmId() == g_currentMission:getFarmId() then
        g_currentMission.hud:addSideNotification({1, 1, 1, 1}, notice)
    end
    RMS_LogEntrySyncEvent.sendToClients(self, entry)
    leaveWorkshop(self, spec, R.SYNC_GROUP.WEAR)
    RMS_WorkshopStatusEvent.send(self, notice)
end

---Returns the work hours of a machine
-- @param table vehicle vehicle
-- @return float hours work hours
local function getRealOperatingHours(vehicle)
    local countedHours = vehicle.spec_RealisticMechanicalSystems.workedMs / (60 * 60 * 1000)
    if countedHours <= 0 then
        countedHours = vehicle:getFormattedOperatingTime()
    end
    return countedHours
end
RealisticMechanicalSystems.getRealOperatingHours = getRealOperatingHours

---Returns the wear beyond the normal rate and its share by cause
-- @param table causeWear wear statistics by system
-- @return float? excess wear beyond the normal rate, nil without normal wear
-- @return table causes share by cause alias
local function getWearExcess(causeWear)
    local normal, causes = 0, {}
    for systemId, weight in pairs(RMS_Config.MACHINE.CONDITION_SHARES) do
        local stats = causeWear[systemId]
        normal = normal + weight * stats.total
        for alias in pairs(RealisticMechanicalSystems.WEAR_CAUSE_KEYS) do
            local wear = weight * (stats[alias] or 0)
            normal = normal - wear
            causes[alias] = (causes[alias] or 0) + wear
        end
    end
    if normal <= 0 then
        return nil, {}
    end

    local excess = 0
    for alias, wear in pairs(causes) do
        causes[alias] = wear / normal
        excess = excess + causes[alias]
    end
    return excess, causes
end
RealisticMechanicalSystems.getWearExcess = getWearExcess

---Adds a service to the log, with the machine as it stands
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param float? price price, nil to price the service
-- @param boolean? isCompleted false for a service not completed
-- @param table? invoice invoice of the service
-- @return table entry log entry
function RealisticMechanicalSystems:recordServiceEntry(serviceKind, firstChoice, secondChoice, price, isCompleted, invoice)
    local spec = self.spec_RealisticMechanicalSystems
    local wearExcess, wearCauses = getWearExcess(spec.causeWear)
    local nextService = self:getNextService()
    local machine = {
        age = self.age, operatingHours = getRealOperatingHours(self), odometerKilometers = RMS_Utils.getOdometerKilometers(self),
        condition = self:getOverallCondition(), systems = RMS_Utils.copySystemStates(spec.systems),
        partWear = RMS_Utils.copyEntries(spec.partWear), wearExcess = wearExcess, wearCauses = wearCauses,
        serviceProgress = nextService ~= nil and 1 - nextService.shareLeft or 0, batteryCharge = spec.batteryCharge,
        faultsThen = RMS_Utils.cloneTable(self:getMachineFaults()), effectsThen = RMS_Utils.copyEntries(spec.faultEffects),
        faultsTreated = RMS_Utils.copyEntries(spec.handledFaults)
    }
    local environment = g_currentMission.environment
    local entry = {
        id = #spec.serviceRecords + 1, type = serviceKind, location = spec.workshopKind,
        date = { day = environment.currentDayInPeriod, month = environment.currentPeriod, year = environment.currentYear },
        firstChoice = firstChoice, secondChoice = secondChoice or "NONE",
        price = price or self:getWorkshopPrice(serviceKind, firstChoice, secondChoice), invoice = RMS_Utils.cloneTable(invoice),
        isCompleted = isCompleted ~= false, isVisible = false, stateThen = machine
    }
    table.insert(spec.serviceRecords, entry)
    return entry
end


---Tells whether a log entry carries an inspection report
-- @param table entry log entry
-- @return boolean hasReport true when it carries one
function RealisticMechanicalSystems.getHasReport(entry)
    local R, level = RealisticMechanicalSystems, entry.firstChoice
    local isReporting = entry.type == R.STATUS.OVERHAUL or entry.type == R.STATUS.MAINTENANCE or entry.type == R.STATUS.INSPECTION
    return isReporting and entry.isCompleted and level ~= "NONE" and level ~= R.INSPECTION_LEVELS.VISUAL
end

---Tells whether a log entry holds a complete inspection report
-- @param table entry log entry
-- @return boolean isComplete true for a complete inspection or an overhaul
function RealisticMechanicalSystems.getIsFullReport(entry)
    return entry.firstChoice == RealisticMechanicalSystems.INSPECTION_LEVELS.COMPLETE or entry.type == RealisticMechanicalSystems.STATUS.OVERHAUL
end

local REPORT_VALIDITY_SHARE = 0.5

---Returns the age of a report and whether it no longer holds
-- @param table vehicle vehicle
-- @param table report log entry with a report
-- @return float hours work hours since the report
-- @return boolean isOutdated true when it no longer holds
local function getReportAge(vehicle, report)
    local data = report.stateThen
    local hours = math.max(getRealOperatingHours(vehicle) - data.operatingHours, 0)
    local months = math.huge
    for _, clock in ipairs(vehicle:getServiceClocks()) do
        months = math.min(months, clock.months)
    end
    local isOutdated = hours >= vehicle:getServiceReferenceInterval() * REPORT_VALIDITY_SHARE
        or vehicle.age - data.age >= months * REPORT_VALIDITY_SHARE
    local reported = data.faultsThen
    for id, breakdown in pairs(vehicle:getMachineFaults()) do
        isOutdated = isOutdated or (breakdown.isVisible and not (reported[id] ~= nil and reported[id].isVisible))
    end
    return hours, isOutdated
end

---Returns the report the screens and the other mods read their figures from: the last one, or a complete one before it while both hold
-- @return table? report log entry, nil without a report
-- @return float? hours work hours since this report
-- @return boolean isOutdated true when this report no longer holds
function RealisticMechanicalSystems:getReferenceReport()
    local log = self.spec_RealisticMechanicalSystems.serviceRecords
    local newest, newestHours = nil, nil
    for index = #log, 1, -1 do
        local entry = log[index]
        local isFull = RealisticMechanicalSystems.getIsFullReport(entry)
        if RealisticMechanicalSystems.getHasReport(entry) and (newest == nil or isFull) then
            local hours, isOutdated = getReportAge(self, entry)
            if isFull and not isOutdated or newest == nil and isOutdated then
                return entry, hours, isOutdated
            elseif isFull then
                break
            end
            newest, newestHours = entry, hours
        end
    end
    return newest, newestHours, false
end

---Returns the newest complete report with part wear and its age
-- @return table? report log entry, nil without one
-- @return float? hours work hours since the report
function RealisticMechanicalSystems:getPartsReport()
    local log = self.spec_RealisticMechanicalSystems.serviceRecords
    for index = #log, 1, -1 do
        local entry = log[index]
        if RealisticMechanicalSystems.getHasReport(entry) and RealisticMechanicalSystems.getIsFullReport(entry)
            and next(entry.stateThen.partWear) ~= nil then
            return entry, (getReportAge(self, entry))
        end
    end
    return nil
end

---Returns the condition the reference report recorded
-- @return float condition condition, 0 without a log, 1 without a report
-- @return boolean? isComplete true from a complete report, nil without a report
-- @return boolean isOutdated true when this report no longer holds
function RealisticMechanicalSystems:getReportedCondition()
    if #self.spec_RealisticMechanicalSystems.serviceRecords == 0 then
        return 0, nil, false
    end

    local report, _, isOutdated = RealisticMechanicalSystems.getReferenceReport(self)
    if report ~= nil then
        return report.stateThen.condition, RealisticMechanicalSystems.getIsFullReport(report), isOutdated
    end
    return 1.0, nil, false
end

---Tells how old the newest inspection report is, and whether it still holds
-- @return float? hours report age in hour-meter units, nil without report
-- @return boolean isOutdated true when it no longer holds
function RealisticMechanicalSystems:getInspectionReportAge()
    local log = self.spec_RealisticMechanicalSystems.serviceRecords
    for index = #log, 1, -1 do
        if RealisticMechanicalSystems.getHasReport(log[index]) then
            return getReportAge(self, log[index])
        end
    end
    return nil, false
end

---Tells whether a log entry is a maintenance carried out, or an overhaul that changed an oil
-- @param table entry log entry
-- @return boolean isMaintenance true for either
local function getIsMaintenanceDone(entry)
    local STATUS = RealisticMechanicalSystems.STATUS
    if entry.type ~= STATUS.OVERHAUL then
        return entry.type == STATUS.MAINTENANCE and entry.isCompleted
    end
    for _, line in ipairs(entry.invoice or {}) do
        if line.kind == "fluid" and line.mode == "replace" and line.key ~= "coolant" then
            return entry.isCompleted
        end
    end
    return false
end

---Returns the date of the newest maintenance carried out
-- @return table? date day, month and year, nil without one
function RealisticMechanicalSystems:getNewestMaintenanceDate()
    local log = self.spec_RealisticMechanicalSystems.serviceRecords
    for index = #log, 1, -1 do
        if getIsMaintenanceDone(log[index]) then
            return log[index].date
        end
    end
    return nil
end

---Returns the service reference interval the player selected
-- @return float hours interval in hour meter units
function RealisticMechanicalSystems:getServiceReferenceInterval()
    return RMS_Config.MACHINE.SERVICE_INTERVAL_HOURS
end

---Returns the programmed hours of each clock, by the year of the machine
-- @param table vehicle vehicle
-- @return table program real hours by key of the clock
function RealisticMechanicalSystems.getServiceProgram(vehicle)
    local year, eras = vehicle.spec_RealisticMechanicalSystems.year, RMS_Config.SERVICE_HOURS_BY_YEAR
    for _, era in ipairs(eras) do
        if year < era.before then return era end
    end
    return eras[#eras]
end

---Returns the progress past which an overdue clock starts wearing a system it serves
-- @param table clock service clock
-- @return float progress intervals run, the lowest start of wear among its systems
local function getNeglectedProgress(clock)
    local progress = math.huge
    for _, systemId in ipairs(clock.systems) do
        local knee = RMS_Config.MACHINE.OVERDUE_SERVICE_KNEE[systemId]
        if knee ~= nil then
            progress = math.min(progress, knee[1])
        end
    end
    return progress
end

---Returns the service clocks of the circuits present, a common sump once
-- @return table clocks service clocks
function RealisticMechanicalSystems:getServiceClocks()
    local spec = self.spec_RealisticMechanicalSystems
    local program = RealisticMechanicalSystems.getServiceProgram(self)
    if spec.serviceClocks ~= nil and spec.serviceClocksCapacities == spec.fluidCapacities and spec.serviceClocksProgram == program
        and spec.serviceClocksFilename == self.configFileName then return spec.serviceClocks end
    local clocks, bySump = {}, {}
    for _, definition in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        local hours, months = program[definition.key], RMS_Config.SERVICE_MONTHS[definition.key]
        for sump in pairs(getServiceClockSumps(self, definition)) do
            local clock = bySump[sump]
            if clock == nil then
                clock = RMS_Utils.copyEntries(definition)
                clock.programHours = hours
                clock.months = months
                clock.circuits = {sump}
                clock.systems = RMS_Utils.copyEntries(definition.systems)
                bySump[sump] = clock
                table.insert(clocks, clock)
            else
                clock.programHours = math.min(clock.programHours, hours)
                clock.months = math.min(clock.months, months)
                for _, systemId in ipairs(definition.systems) do table.insert(clock.systems, systemId) end
            end
        end
    end
    for _, clock in ipairs(clocks) do
        clock.neglectedProgress = getNeglectedProgress(clock)
        -- a missing calendar date must not reset hourly progress
        if spec.serviceCalendar[clock.key] == nil then spec.serviceCalendar[clock.key] = self.age end
    end
    spec.serviceCalendar.engineOil = spec.serviceCalendar.engineOil or spec.serviceCalendar.engine
    spec.serviceClocks = clocks
    spec.serviceClocksFilename = self.configFileName
    spec.serviceClocksCapacities = spec.fluidCapacities
    spec.serviceClocksProgram = program
    return clocks
end

---Returns the hours a clock ran and its interval, in hour meter units
-- @param table clock service clock
-- @return float used hours run
-- @return float interval interval
function RealisticMechanicalSystems:getServiceClockHours(clock)
    local spec = self.spec_RealisticMechanicalSystems
    local interval = RMS_Utils.getServiceIntervalHours(clock.programHours, self:getServiceReferenceInterval())
    return spec[clock.progressKey] * interval, interval
end

---Returns how far the engine oil has aged, the furthest of its age at the pace of the fuel burnt and its months
-- @param table vehicle vehicle
-- @return float progress intervals run
function RealisticMechanicalSystems.getEngineOilAgeProgress(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local clock = vehicle:getServiceClocks()[1]
    return math.max(spec.engineOilAge, (vehicle.age - spec.serviceCalendar.engineOil) / clock.months)
end

---Reads where a clock stands, the furthest of its hours and its months
-- @param table clock service clock
-- @return table reading clock, hours run and interval, months run and limit, progress, overdue and neglected past the wear
function RealisticMechanicalSystems:readServiceClock(clock)
    local used, interval = self:getServiceClockHours(clock)
    local monthsRun = math.max(self.age - self.spec_RealisticMechanicalSystems.serviceCalendar[clock.key], 0)
    local progress = math.max(used / interval, monthsRun / clock.months)
    return {clock = clock, used = used, interval = interval, monthsRun = monthsRun, months = clock.months,
        progress = progress, overdue = progress >= 1, isNeglected = progress > clock.neglectedProgress}
end

local MAINTENANCE_LEVEL_KEYS = { "STANDARD", "EXTENDED", "PREVENTIVE" }
local MAINTENANCE_LEVEL_RANKS = { STANDARD = 1, EXTENDED = 2, PREVENTIVE = 3 }

---Reads the service clocks with the time left on each at the pace of the machine
-- @param table vehicle vehicle
-- @return table? pace readings, the first falling due, the shortest hours and months between two services, the fewest hours left,
-- the months an hour counts for, and half the time between two services, nil without a clock
local function readServicePace(vehicle)
    local readings, first = {}, nil
    local interval, months, fewestHoursLeft = math.huge, math.huge, math.huge
    -- hours count as months at the pace of the machine, endless before its first hour
    local hours = getRealOperatingHours(vehicle)
    local monthsPerHour = hours > 0 and math.max(vehicle.age, 1) / hours or math.huge
    for _, clock in ipairs(vehicle:getServiceClocks()) do
        local reading = vehicle:readServiceClock(clock)
        reading.hoursLeft, reading.calendarLeft = reading.interval - reading.used, reading.months - reading.monthsRun
        reading.monthsLeft = math.min(reading.calendarLeft, reading.hoursLeft * monthsPerHour)
        interval, months = math.min(interval, reading.interval), math.min(months, reading.months)
        fewestHoursLeft = math.min(fewestHoursLeft, reading.hoursLeft)
        table.insert(readings, reading)
        if first == nil or reading.monthsLeft < first.monthsLeft then
            first = reading
        end
    end
    if first == nil then
        return nil
    end
    return { readings = readings, first = first, interval = interval, months = months, fewestHoursLeft = fewestHoursLeft,
        monthsPerHour = monthsPerHour, halfSpacing = math.min(months, interval * monthsPerHour) / 2 }
end

---Reads the next service: the clock falling due first, with those due nearer it than the service after
-- @return table? service maintenance level, interval, time left in its leading limit and at the pace of the machine, nil without a clock
function RealisticMechanicalSystems:getNextService()
    local pace = readServicePace(self)
    if pace == nil then
        return nil
    end
    local first, interval, months = pace.first, pace.interval, pace.months
    local halfway = math.max(first.monthsLeft, 0) + pace.halfSpacing
    local rank = MAINTENANCE_LEVEL_RANKS[first.clock.maintenanceLevel]
    for _, reading in ipairs(pace.readings) do
        if reading.monthsLeft < halfway then
            rank = math.max(rank, MAINTENANCE_LEVEL_RANKS[reading.clock.maintenanceLevel])
        end
    end
    local isByDate = first.calendarLeft < first.hoursLeft * pace.monthsPerHour
    local timeLeft = isByDate and first.calendarLeft or first.hoursLeft
    return { maintenanceLevel = RealisticMechanicalSystems.MAINTENANCE_LEVELS[MAINTENANCE_LEVEL_KEYS[rank]], interval = interval,
        months = months, hoursRun = interval - pace.fewestHoursLeft, isByDate = isByDate, timeLeft = timeLeft, monthsLeft = first.monthsLeft,
        shareLeft = timeLeft / (isByDate and months or interval), isOverdue = first.overdue }
end

---Tells whether the change of a circuit falls due nearer a service done now than the service after
-- @param table vehicle vehicle
-- @param string circuit fluid circuit holding the oil
-- @return boolean isDue true when it does
function RealisticMechanicalSystems.getIsFluidChangeDue(vehicle, circuit)
    local pace = readServicePace(vehicle)
    if pace == nil then
        return false
    end
    for _, reading in ipairs(pace.readings) do
        if table.hasElement(reading.clock.circuits, circuit) then
            return reading.monthsLeft < pace.halfSpacing
        end
    end
    return false
end

---Returns the maintenance levels the machine may take
-- @return table types RealisticMechanicalSystems.MAINTENANCE_LEVELS values
function RealisticMechanicalSystems:getMaintenanceTypes()
    local clocks = self:getServiceClocks()
    local minimum = clocks[1] ~= nil and clocks[1].maintenanceLevel or "STANDARD"
    local result, include = {}, false
    for _, key in ipairs(MAINTENANCE_LEVEL_KEYS) do
        include = include or key == minimum
        if include then table.insert(result, RealisticMechanicalSystems.MAINTENANCE_LEVELS[key]) end
    end
    return result
end

---Returns the hours between two maintenances of a level
-- @param string maintenanceLevel RealisticMechanicalSystems.MAINTENANCE_LEVELS
-- @return float hours interval in the hour meter's units
function RealisticMechanicalSystems:getMaintenanceLevelInterval(maintenanceLevel)
    local program = RealisticMechanicalSystems.getServiceProgram(self)
    local held, programmed = math.huge, math.huge
    for _, definition in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        if RealisticMechanicalSystems.MAINTENANCE_LEVELS[definition.maintenanceLevel] == maintenanceLevel then
            local hours = program[definition.key]
            programmed = math.min(programmed, hours)
            if next(getServiceClockSumps(self, definition)) ~= nil then
                held = math.min(held, hours)
            end
        end
    end
    return RMS_Utils.getServiceIntervalHours(held < math.huge and held or programmed, self:getServiceReferenceInterval())
end

---Reads the clock a maintenance level is the first to change, the furthest along of them
-- @param string maintenanceLevel RealisticMechanicalSystems.MAINTENANCE_LEVELS
-- @return table? reading clock reading, nil without a clock of this level
function RealisticMechanicalSystems:readMaintenanceLevel(maintenanceLevel)
    local result = nil
    for _, clock in ipairs(self:getServiceClocks()) do
        if RealisticMechanicalSystems.MAINTENANCE_LEVELS[clock.maintenanceLevel] == maintenanceLevel then
            local reading = self:readServiceClock(clock)
            if result == nil or reading.progress > result.progress then
                result = reading
            end
        end
    end
    return result
end

---Returns the options of the newest service
-- @return string? firstChoice first option of the service
-- @return string? secondChoice second option of the service
function RealisticMechanicalSystems:getNewestServiceChoices()
    local log = self.spec_RealisticMechanicalSystems.serviceRecords
    local newest = log[#log]
    if newest == nil then
        return RealisticMechanicalSystems.INSPECTION_LEVELS.STANDARD, "NONE"
    end
    return newest.firstChoice, newest.secondChoice
end

---Counts the services of one type the log holds as run to their end
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @return integer count services completed
function RealisticMechanicalSystems:getPerformedServiceCount(serviceKind)
    local count = 0
    for _, entry in ipairs(self.spec_RealisticMechanicalSystems.serviceRecords) do
        if entry.type == serviceKind and entry.isCompleted then
            count = count + 1
        end
    end
    return count
end


RealisticMechanicalSystems.WARRANTY_CONFIGURATION = "rmsWarranty"
RealisticMechanicalSystems.WARRANTY_PLANS = {
    { months = 24, hours = 2000, rate = 0 },
    { months = 36, hours = 2500, rate = 0.016 },
    { months = 48, hours = 3500, rate = 0.026 }
}

---Returns the limits of a warranty plan
-- @param integer index plan
-- @return integer months limit in months
-- @return integer hours hour meter limit, whole hours of play
function RealisticMechanicalSystems.getWarrantyPlan(index)
    local plan = RealisticMechanicalSystems.WARRANTY_PLANS[index]
    return plan.months, math.floor(RMS_Utils.getMeterHours(plan.hours) + 0.5)
end

---Returns the months and hours of the warranty plan of the machine
-- @return integer months limit in months
-- @return integer hours hour meter limit
function RealisticMechanicalSystems:getWarrantyLimits()
    return RealisticMechanicalSystems.getWarrantyPlan(self.spec_RealisticMechanicalSystems.warrantyPlan)
end

---Tells whether the machine is still under its plan's months and hours
-- @param table vehicle vehicle
-- @return boolean isWithin true under both
function RealisticMechanicalSystems.getIsWithinWarrantyLimits(vehicle)
    local months, hours = vehicle:getWarrantyLimits()
    return vehicle.age < months and RealisticMechanicalSystems.getRealOperatingHours(vehicle) < hours
end

---Tells whether the greasing of a fault's part is late or its service neglected, overdue past the wear it starts
-- @param string faultId breakdown
-- @return boolean isOverdue true when late or neglected
function RealisticMechanicalSystems:getIsWarrantyServiceOverdue(faultId)
    local entry = RMS_Breakdowns.DEFINITIONS[faultId]
    local causes = entry.causes
    if causes ~= nil and (table.hasElement(causes.primary, "lubf") or table.hasElement(causes.secondary, "lubf"))
        and RMS_Greasing.getStatus(self) == "late" then
        return true
    end
    local drive = self.spec_RealisticMechanicalSystems.headerDrive
    local header = drive ~= nil and drive.header or nil
    if header ~= nil and causes ~= nil and (table.hasElement(causes.primary, "hdlf") or table.hasElement(causes.secondary, "hdlf"))
        and RMS_Greasing.getSpec(header) ~= nil and (RMS_Greasing.getStatus(header) == "late" or RMS_Greasing.getIsLimiterSeized(header)) then
        return true
    end
    local system = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, entry.system)
    for _, clock in ipairs(self:getServiceClocks()) do
        if table.hasElement(clock.systems, system) and self:readServiceClock(clock).isNeglected then
            return true
        end
    end
    return false
end

---Tells whether the warranty repairs one fault or the picked ones
-- @param string? workshopKind workshop
-- @param string? faultId one fault, nil for the faults picked
-- @return boolean isCovered true when covered
-- @return string reason factory or part when covered, else the faults' shared reason or "expired"
function RealisticMechanicalSystems:getIsWarrantyCovered(workshopKind, faultId)
    local R, spec = RealisticMechanicalSystems, self.spec_RealisticMechanicalSystems
    if self.propertyState == VehiclePropertyState.LEASED then return false, "lease" end
    if spec.warrantyVoided then return false, "remapped" end
    local factory = R.getIsWithinWarrantyLimits(self)
    if faultId == nil then
        local picked, covered, reason = 0, 0, nil
        for id in pairs(self:getMachineFaults()) do
            if R.getIsPickedForRepair(self, id, R.REPAIR_METHODS.MEDIUM) then
                picked = picked + 1
                local isCovered, faultReason = self:getIsWarrantyCovered(workshopKind, id)
                if isCovered then
                    covered = covered + 1
                else
                    reason = (reason == nil or reason == faultReason) and faultReason or "expired"
                end
            end
        end
        if picked > 0 then
            if covered == picked then return true, factory and "factory" or "part" end
            return false, covered > 0 and "partial" or reason
        end
        if not factory then return false, "expired" end
        if workshopKind == R.WORKSHOP.OWN then return false, "own" end
        return true, "factory"
    end
    local fault = self:getMachineFaults()[faultId]
    local expiry = spec.partWarranty[faultId]
    local part = expiry ~= nil and self.age < expiry
    if not factory and not part then return false, "expired" end
    if fault ~= nil and fault.warrantyServiceOverdue then return false, "overdue" end
    if fault ~= nil and fault.warrantyAbuse ~= nil then return false, R.WARRANTY_ABUSES[fault.warrantyAbuse] end
    if workshopKind == R.WORKSHOP.OWN then return false, "own" end
    return true, part and "part" or "factory"
end

---Records the cover of a fitted part, none for a filter
-- @param table vehicle vehicle
-- @param string partId part
-- @param string? partQuality RealisticMechanicalSystems.PART_QUALITIES
-- @param boolean isPaid true when the farm pays the part
-- @param integer? donorHours work hours of the offered donor machine
function RealisticMechanicalSystems.recordPartWarranty(vehicle, partId, partQuality, isPaid, donorHours)
    local R, spec = RealisticMechanicalSystems, vehicle.spec_RealisticMechanicalSystems
    spec.pickupAirTime[partId] = nil
    if RMS_Consumables.getFilterOfBreakdown(partId) ~= nil then return end
    if partQuality == R.PART_QUALITIES.USED and donorHours ~= nil and R.getIsUsedPartGuaranteed(partId, donorHours) then
        if isPaid then spec.usedPartWarranty[partId] = vehicle.age + 3 end
    else
        spec.usedPartWarranty[partId] = nil
    end
    if isPaid then
        local isDealerOriginal = spec.workshopKind == R.WORKSHOP.DEALER and partQuality == R.PART_QUALITIES.OEM
        spec.partWarranty[partId] = isDealerOriginal and vehicle.age + 12 or nil
    end
end

---Marks a fitted part not new original, out of the warranty
-- @param table vehicle vehicle
-- @param string partId part
-- @param string? partQuality RealisticMechanicalSystems.PART_QUALITIES
function RealisticMechanicalSystems.markFittedPart(vehicle, partId, partQuality)
    local R = RealisticMechanicalSystems
    local abuse = partQuality == R.PART_QUALITIES.AFTERMARKET and "aftermarket_part" or partQuality == R.PART_QUALITIES.USED and "used_part" or nil
    local isFilter = RMS_Consumables.getFilterOfBreakdown(partId) ~= nil
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.partAbuse[partId] = not isFilter and R.WARRANTY_ABUSE[abuse] or nil
    if partId == "BATTERY_PLATE_SULFATE" then
        spec.batteryCharge, spec.batteryFlatDays = 1, 0
        spec.batteryAgeStamp = vehicle.age
    end
end

---Draws the donor machine of the used part of a fault, none for a filter or a state
-- @param string faultId breakdown
-- @return integer? hours work hours of the donor machine, nil for a filter or a state, which fits no part
function RealisticMechanicalSystems.drawUsedPartDonorHours(faultId)
    if RMS_Breakdowns.DEFINITIONS[faultId].isPartFault and RMS_Consumables.getFilterOfBreakdown(faultId) == nil then
        local donors = RMS_Config.SERVICES.USED_PART_DONOR_HOURS
        return donors[math.random(#donors)]
    end
end

---Returns the donor hours of a used part on the game's hour meter
-- @param integer donorHours work hours of the donor machine
-- @return integer hours on the game's hour meter
function RealisticMechanicalSystems.getUsedPartMeterHours(donorHours)
    return math.floor(RMS_Utils.getMeterHours(donorHours) + 0.5)
end

---Tells whether a used part comes with the breaker's cover
-- @param string partId part
-- @param integer donorHours work hours of the donor machine
-- @return boolean isGuaranteed true with the cover
function RealisticMechanicalSystems.getIsUsedPartGuaranteed(partId, donorHours)
    return RMS_Breakdowns.DEFINITIONS[partId].system ~= RealisticMechanicalSystems.SYSTEMS.ENGINE
        or donorHours <= RMS_Config.MACHINE.MACHINE_LIFE_HOURS / 2
end

---Tells whether the breaker's cover pays a used part again
-- @param string faultId breakdown
-- @param string repairMethod RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? partQuality RealisticMechanicalSystems.PART_QUALITIES
-- @return boolean isCovered true when it pays
function RealisticMechanicalSystems:getIsUsedPartWarrantyCovered(faultId, repairMethod, partQuality)
    local R = RealisticMechanicalSystems
    if partQuality ~= R.PART_QUALITIES.USED or repairMethod ~= R.REPAIR_METHODS.MEDIUM then return false end
    local fault = self:getMachineFaults()[faultId]
    -- the breaker covers its own used part, not one an abuse wore
    if fault ~= nil and fault.warrantyAbuse ~= nil and fault.warrantyAbuse ~= R.WARRANTY_ABUSE.used_part then return false end
    local expiry = self.spec_RealisticMechanicalSystems.usedPartWarranty[faultId]
    return expiry ~= nil and self.age < expiry
end

---Sums up the used parts offered for the faults the player repairs
-- @param string repairMethod RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? workshopKind workshop
-- @return integer? minimum lowest donor, game meter hours
-- @return integer? maximum highest donor, game meter hours
-- @return integer count used parts offered
-- @return integer guaranteed used parts with the breaker's cover
function RealisticMechanicalSystems:getUsedPartOfferSummary(repairMethod, workshopKind)
    local minimum, maximum, count, guaranteed = nil, nil, 0, 0
    for id, fault in pairs(self:getMachineFaults()) do
        if fault.usedPartHours ~= nil and RealisticMechanicalSystems.getIsPickedForRepair(self, id, repairMethod)
            and not self:getIsWarrantyCovered(workshopKind, id) then
            local hours = RealisticMechanicalSystems.getUsedPartMeterHours(fault.usedPartHours)
            minimum, maximum = math.min(minimum or hours, hours), math.max(maximum or hours, hours)
            count = count + 1
            if RealisticMechanicalSystems.getIsUsedPartGuaranteed(id, fault.usedPartHours) then guaranteed = guaranteed + 1 end
        end
    end
    if repairMethod ~= RealisticMechanicalSystems.REPAIR_METHODS.LOW then
        for _, id in ipairs(RealisticMechanicalSystems.getPreventiveParts(self)) do
            local donorHours = self.spec_RealisticMechanicalSystems.preventiveParts[id]
            if donorHours > 0 then
                local hours = RealisticMechanicalSystems.getUsedPartMeterHours(donorHours)
                minimum, maximum = math.min(minimum or hours, hours), math.max(maximum or hours, hours)
                count = count + 1
                if RealisticMechanicalSystems.getIsUsedPartGuaranteed(id, donorHours) then guaranteed = guaranteed + 1 end
            end
        end
    end
    return minimum, maximum, count, guaranteed
end

---Returns the name of a warranty plan
-- @param integer index plan
-- @return string name name
function RealisticMechanicalSystems.getWarrantyConfigurationName(index)
    local months, hours = RealisticMechanicalSystems.getWarrantyPlan(index)
    local key = index == 1 and "rms_warranty_base" or "rms_warranty_extension"
    return string.format(g_i18n:getText(key), months, g_i18n:formatNumber(hours, 0))
end

---Registers the warranty plans as a store option, priced and kept off leases and used offers
function RealisticMechanicalSystems.registerWarrantyConfiguration()
    local R = RealisticMechanicalSystems
    local name = R.WARRANTY_CONFIGURATION
    g_vehicleConfigurationManager:addConfigurationType(name, g_i18n:getText("rms_garage_warranty_title"), nil, VehicleConfigurationItem)
    ConfigurationUtil.getConfigurationsFromXML = Utils.overwrittenFunction(ConfigurationUtil.getConfigurationsFromXML,
        function(manager, superFunc, xmlFile, key, baseDir, customEnvironment, isMod, storeItem)
            local configurations, defaults = superFunc(manager, xmlFile, key, baseDir, customEnvironment, isMod, storeItem)
            if manager ~= g_vehicleConfigurationManager or not R.getIsStoreItemTracked(xmlFile, customEnvironment) then
                return configurations, defaults
            end
            local items = {}
            for index in ipairs(R.WARRANTY_PLANS) do
                local item = VehicleConfigurationItem.new(name)
                item.name, item.index, item.saveId = R.getWarrantyConfigurationName(index), index, tostring(index)
                item.isDefault = index == 1
                items[index] = item
            end
            configurations, defaults = configurations or {}, defaults or {}
            configurations[name], defaults[name] = items, 1
            return configurations, defaults
        end)
    EconomyManager.getBuyPrice = Utils.overwrittenFunction(EconomyManager.getBuyPrice,
        function(manager, superFunc, storeItem, configurations, saleItem)
            local price, upgrades = superFunc(manager, storeItem, configurations, saleItem)
            if saleItem == nil and configurations ~= nil and storeItem.configurations ~= nil and storeItem.configurations[name] ~= nil then
                local plan = R.WARRANTY_PLANS[configurations[name] or 1]
                local premium = price * plan.rate
                return price + premium, upgrades + premium
            end
            return price, upgrades
        end)
    ShopConfigScreen.processStoreItemConfigurationOption = Utils.overwrittenFunction(ShopConfigScreen.processStoreItemConfigurationOption,
        function(screen, superFunc, storeItem, configName, items, vehicle, isSubConfigOption, saleItem)
            if configName == name then
                if vehicle ~= nil or saleItem ~= nil or screen.saleItem ~= nil then return nil end
                for index, item in ipairs(items) do item.name = R.getWarrantyConfigurationName(index) end
            end
            return superFunc(screen, storeItem, configName, items, vehicle, isSubConfigOption, saleItem)
        end)
    ShopConfigScreen.setConfigPrice = Utils.overwrittenFunction(ShopConfigScreen.setConfigPrice,
        function(screen, superFunc, configName, index, element, vehicle)
            if configName ~= name then return superFunc(screen, configName, index, element, vehicle) end
            local configurations = RMS_Utils.copyEntries(screen.configurations)
            configurations[name] = 1
            local base = g_currentMission.economyManager:getBuyPrice(screen.storeItem, configurations)
            element:setText("+" .. g_i18n:formatMoney(base * R.WARRANTY_PLANS[index].rate))
            element:setVisible(true)
        end)
    ShopConfigScreen.updateData = Utils.appendedFunction(ShopConfigScreen.updateData,
        function(screen, storeItem, vehicle, saleItem)
            local element = screen.configurationToListElement[name]
            if vehicle == nil and saleItem == nil and element ~= nil then
                screen:setConfigPrice(name, screen.configurations[name], element:getDescendantByName("price"), vehicle)
            end
        end)
    ShopConfigScreen.onClickLease = Utils.overwrittenFunction(ShopConfigScreen.onClickLease,
        function(screen, superFunc)
            if (screen.configurations[name] or 1) ~= 1 then
                screen.configurations[name] = 1
                screen:updateDisplay(screen.storeItem, screen.vehicle, screen.saleItem, true)
            end
            return superFunc(screen)
        end)
    BuyVehicleData.buy = Utils.overwrittenFunction(BuyVehicleData.buy,
        function(data, superFunc, ...)
            if data.configurations[name] ~= nil and (data.leaseVehicle or data.saleItem ~= nil) then
                data.configurations[name] = 1
                data.boughtConfigurations[name] = {true}
            end
            return superFunc(data, ...)
        end)
    BuyVehicleData.setLeaseVehicle = Utils.appendedFunction(BuyVehicleData.setLeaseVehicle,
        function(data, leased)
            if leased and data.configurations[name] ~= nil then
                data.configurations[name] = 1
                data.boughtConfigurations[name] = {true}
            end
        end)
end

---Tells whether the lease pays a maintenance
-- @param string? workshopKind workshop
-- @return boolean isCovered true at the dealer or the mobile workshop
function RealisticMechanicalSystems:isLeaseMaintenanceCovered(workshopKind)
    return self.propertyState == VehiclePropertyState.LEASED
        and (workshopKind == RealisticMechanicalSystems.WORKSHOP.DEALER or workshopKind == RealisticMechanicalSystems.WORKSHOP.MOBILE)
end

---Returns a price in game money, rounded up to ten
-- @param float realPrice price before the conversion to game money
-- @return float price billed price
local function getBilledPrice(realPrice)
    local cents = math.floor(RMS_Utils.getGamePrice(realPrice) * 100 + 0.5)
    return math.ceil(cents / 1000) * 10
end
RealisticMechanicalSystems.getBilledPrice = getBilledPrice

---Returns the price of labour hours at a workshop
-- @param float hours labour hours
-- @param string workshopKind workshop
-- @return float price billed price
local function getLabourPrice(hours, workshopKind)
    local share = workshopKind == RealisticMechanicalSystems.WORKSHOP.OWN and RMS_Config.WORKSHOPS.OWN_LABOUR_SHARE or 1
    return getBilledPrice(hours * RMS_Config.SERVICES.LABOUR_RATE * share)
end
RealisticMechanicalSystems.getLabourPrice = getLabourPrice

---Returns the call-out a workshop bills for coming to the farm
-- @param string workshopKind workshop
-- @return float price billed price, 0 for a workshop the machine goes to
function RealisticMechanicalSystems.getCallOutPrice(workshopKind)
    if workshopKind ~= RealisticMechanicalSystems.WORKSHOP.MOBILE then
        return 0
    end
    return getLabourPrice(RMS_Config.SERVICES.MOBILE_CALL_OUT_HOURS, workshopKind)
end

---Returns the parts share of a stage, by its way when it has several
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param integer stage stage of the breakdown
-- @return float share share of the reference value (%)
local function getStagePartsShare(vehicle, faultId, stage)
    local share = RMS_Breakdowns.DEFINITIONS[faultId].stages[stage].repairPrice
    if type(share) ~= "table" then
        return share
    end
    local breakdown = vehicle:getMachineFaults()[faultId]
    if breakdown ~= nil then
        return share[breakdown.branch]
    end
    local total = 0
    for _, value in ipairs(share) do
        total = total + value
    end
    return total / #share
end

---Returns the billed price of a share of the reference value, in parts of a quality
-- @param table vehicle vehicle
-- @param float share share of the reference value (%)
-- @param string partQuality RealisticMechanicalSystems.PART_QUALITIES
-- @return float price billed price
local function getPartsPrice(vehicle, share, partQuality)
    local C = RMS_Config.SERVICES
    return getBilledPrice(share / 100 * C.REPAIR_REFERENCE_VALUE * getSizeScale(vehicle, C.PARTS_POWER_EXPONENT, "parts")
        * C.PART_PRICE_FACTORS[RMS_Utils.getEnumKey(RealisticMechanicalSystems.PART_QUALITIES, partQuality)])
end

---Returns the parts price of a fault at a stage
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param integer stage stage of the breakdown
-- @param string partQuality RealisticMechanicalSystems.PART_QUALITIES
-- @return float price billed price
local function getBreakdownPartsPrice(vehicle, faultId, stage, partQuality)
    return getPartsPrice(vehicle, getStagePartsShare(vehicle, faultId, stage), partQuality)
end

---Returns the parts and labour price of a fault at a stage
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param integer stage stage of the breakdown
-- @param string repairMethod RealisticMechanicalSystems.REPAIR_METHODS
-- @param string partQuality RealisticMechanicalSystems.PART_QUALITIES
-- @param string workshopKind workshop
-- @return float price billed price
local function getBreakdownLinePrice(vehicle, faultId, stage, repairMethod, partQuality, workshopKind)
    return getBreakdownPartsPrice(vehicle, faultId, stage, partQuality)
        + getLabourPrice(RealisticMechanicalSystems.getRepairLabourHours(vehicle, faultId, repairMethod), workshopKind)
end

local NO_ORDER = { carriers = {}, fitted = {}, index = {}, types = {} }

---Returns which fault of an order bills each part, a part several faults break being fitted once
-- @param table vehicle vehicle
-- @param table ids breakdowns of the order, in their order
-- @param string firstChoice RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? secondChoice RealisticMechanicalSystems.PART_QUALITIES
-- @param string? workshopKind workshop
-- @return table order carriers (fault by part), fitted (parts set by fault), index (place by fault) and types (repair by fault)
local function getPartCarriers(vehicle, ids, firstChoice, secondChoice, workshopKind)
    local R, spec = RealisticMechanicalSystems, vehicle.spec_RealisticMechanicalSystems
    local isWithinFactoryWarranty = R.getIsWithinWarrantyLimits(vehicle)
    local carriers, ranks, replaced, fitted, index, types = {}, {}, {}, {}, {}, {}
    for position, id in ipairs(ids) do
        types[id] = R.getFaultRepairOptions(vehicle, id, firstChoice, secondChoice, workshopKind)
        replaced[id] = types[id] ~= R.REPAIR_METHODS.LOW
        fitted[id], index[id] = {}, position
    end
    -- a broken part left out of the order waits for its own repair, which bills it
    for id in pairs(spec.machineFaults) do
        if not replaced[id] then
            carriers[id], ranks[id] = id, math.huge
        end
    end
    for _, id in ipairs(ids) do
        if replaced[id] then
            local isFactoryCovered = isWithinFactoryWarranty and vehicle:getIsWarrantyCovered(workshopKind, id)
            local stage = RMS_Breakdowns.DEFINITIONS[id].stages[spec.machineFaults[id].stage]
            local parts = { id, unpack(stage.renews or {}) }
            for _, partId in ipairs(parts) do
                -- the factory warranty pays for what a covered fault breaks, else a part goes with its own fault
                local rank = isFactoryCovered and 2 or partId == id and 1 or 0
                if spec.partWear[partId] ~= nil then
                    fitted[id][partId] = true
                    if ranks[partId] == nil or rank > ranks[partId] then
                        carriers[partId], ranks[partId] = id, rank
                    end
                end
            end
        end
    end
    return { carriers = carriers, fitted = fitted, index = index, types = types }
end

---Tells whether a fault later in the order leaves its part to a kit an earlier fault fits: its advanced repair uses that kit
-- @param table order order of the repair
-- @param string faultId fault that fits the kit
-- @param table group kit fitted
-- @param string carrierId fault that owns the part
-- @return boolean isFittedWithKit true when the kit bills the part, false when the part's own fault bills it
local function getIsFittedWithKit(order, faultId, group, carrierId)
    local R = RealisticMechanicalSystems
    local carrierGroup = R.getRenewalGroup(carrierId)
    return order.index[carrierId] ~= nil and order.index[carrierId] > order.index[faultId]
        and order.types[carrierId] == R.REPAIR_METHODS.HIGH and carrierGroup ~= nil
        and (carrierGroup == group or table.hasElement(group.parts, carrierGroup.parts[1]))
end

---Tells whether a fault pays a part another fault of the order owns: both fit the same kit, the first one pays it
-- @param table order order of the repair
-- @param string faultId fault priced
-- @param string carrierId fault that owns the part
-- @return boolean isPaying true when the fault priced pays it
local function getIsPayingSharedKit(order, faultId, carrierId)
    local carriers, fitted, index = order.carriers, order.fitted, order.index
    return carriers[faultId] == faultId and carriers[carrierId] == carrierId and fitted[carrierId] ~= nil
        and fitted[carrierId][faultId] == true and index[faultId] < index[carrierId]
end

---Returns the parts a repair fits, split in the fault's own, its kit and the worn ones
-- @param string faultId breakdown
-- @param integer stage stage of the breakdown
-- @param table added parts its repair replaces beyond the fault's own part, as the quote lists them
-- @return table own the fault's part and those its stage broke
-- @return table kit parts of its rebuild kit
-- @return table worn other worn parts
local function getAddedParts(faultId, stage, added)
    local renews = RMS_Breakdowns.DEFINITIONS[faultId].stages[stage].renews or {}
    local group = RealisticMechanicalSystems.getRenewalGroup(faultId)
    local own, kit, worn = { faultId }, {}, {}
    for _, partId in ipairs(added) do
        if table.hasElement(renews, partId) then
            table.insert(own, partId)
        else
            table.insert((group ~= nil and table.hasElement(group.parts, partId)) and kit or worn, partId)
        end
    end
    return own, kit, worn
end

---Returns the costs of one fault of an order: labour, its parts, kit and worn parts
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param integer stage stage of the breakdown
-- @param string repairMethod RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? partQuality RealisticMechanicalSystems.PART_QUALITIES
-- @param string workshopKind workshop
-- @param table added parts its repair replaces beyond its own, as the quote lists them
-- @param table rebuilt kits an earlier fault of the order already paid
-- @param table order order of the repair, from getPartCarriers
-- @return table costs labourHours, labour, parts, kit, worn, others, ownParts, kitParts, wornParts, partQuality, repairMethod
local function getBreakdownCosts(vehicle, faultId, stage, repairMethod, partQuality, workshopKind, added, rebuilt, order)
    local R = RealisticMechanicalSystems
    local hours = R.getRepairLabourHours(vehicle, faultId, repairMethod)
    local share = getStagePartsShare(vehicle, faultId, stage)
    local carriers = order.carriers
    ---Tells whether another fault of the order pays a part
    -- @param string partId part
    -- @return boolean isPaidElsewhere true when another fault pays it
    local function getIsPaidElsewhere(partId)
        local carrier = carriers[partId]
        return carrier ~= nil and carrier ~= faultId and not getIsPayingSharedKit(order, faultId, carrier)
    end
    -- the parts its stage fits besides its own, those another part's cover leaves to pay
    local spec = vehicle.spec_RealisticMechanicalSystems
    local ownShare, othersShare, uncoveredShare = getStagePartsShare(vehicle, faultId, 1), 0, 0
    -- a quick fix fits no part
    if repairMethod ~= R.REPAIR_METHODS.LOW then
        for _, partId in ipairs(RMS_Breakdowns.DEFINITIONS[faultId].stages[stage].renews or {}) do
            if spec.partWear[partId] ~= nil and not getIsPaidElsewhere(partId) then
                local expiry = spec.partWarranty[partId]
                othersShare = othersShare + getStagePartsShare(vehicle, partId, 1)
                if expiry == nil or vehicle.age >= expiry then
                    uncoveredShare = uncoveredShare + getStagePartsShare(vehicle, partId, 1)
                end
            end
        end
        for _, partId in ipairs({ faultId, unpack(RMS_Breakdowns.DEFINITIONS[faultId].stages[stage].renews or {}) }) do
            if getIsPaidElsewhere(partId) then
                share = math.max(share - getStagePartsShare(vehicle, partId, 1), 0)
            end
        end
    end
    local costs = { labourHours = hours, labour = getLabourPrice(hours, workshopKind), kit = 0, worn = 0, partQuality = partQuality,
        repairMethod = repairMethod }
    costs.ownParts, costs.kitParts, costs.wornParts = getAddedParts(faultId, stage, added)
    -- a quick fix fits no part
    if repairMethod == R.REPAIR_METHODS.LOW then
        costs.parts, costs.others = 0, 0
        return costs
    end
    -- the stage price shared out between its parts, as their own prices weigh
    local fittedShare = ownShare + othersShare
    costs.others = getPartsPrice(vehicle, fittedShare > 0 and share * uncoveredShare / fittedShare or 0, partQuality)
    if repairMethod ~= R.REPAIR_METHODS.HIGH then
        costs.parts = getPartsPrice(vehicle, share, partQuality)
        return costs
    end
    -- a kit an earlier fault paid only adds what this stage broke beyond it
    local group = R.getRenewalGroup(faultId)
    local kitShare = group ~= nil and group.price or 0
    local partsShare = rebuilt[group] and math.max(share - kitShare, 0) or share
    costs.parts = getPartsPrice(vehicle, partsShare, partQuality)
    if group ~= nil and not rebuilt[group] then
        rebuilt[group] = true
        local paidInKit = {}
        for _, other in ipairs(RMS_Config.MACHINE.RENEWAL_GROUPS) do
            -- the engine kit holds the head kit
            if other ~= group and table.hasElement(group.parts, other.parts[1]) then
                if rebuilt[other] then
                    kitShare = kitShare - other.price
                    for _, partId in ipairs(other.parts) do
                        paidInKit[partId] = true
                    end
                end
                rebuilt[other] = true
            end
        end
        -- a part another fault owns leaves the kit, unless that fault comes later and its advanced repair uses this kit:
        -- a covered fault is repaired without the kit and bills its own part, which its cover pays
        for _, partId in ipairs(group.parts) do
            if not paidInKit[partId] and getIsPaidElsewhere(partId) and not getIsFittedWithKit(order, faultId, group, carriers[partId]) then
                kitShare = kitShare - getStagePartsShare(vehicle, partId, 1)
            end
        end
        costs.kit = getPartsPrice(vehicle, math.max(kitShare - share, 0), partQuality)
    end
    local wornShare = 0
    for _, partId in ipairs(costs.wornParts) do
        wornShare = wornShare + getStagePartsShare(vehicle, partId, 1)
    end
    costs.worn = getPartsPrice(vehicle, wornShare, partQuality)
    return costs
end

---Returns what the farm pays of a fault's costs, after any warranty
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param table costs costs of the fault
-- @param string repairMethod RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? partQuality RealisticMechanicalSystems.PART_QUALITIES
-- @param string workshopKind workshop
-- @return float price price paid
local function getPaidPrice(vehicle, faultId, costs, repairMethod, partQuality, workshopKind)
    local R = RealisticMechanicalSystems
    if R.getIsUsedPartWarrantyCovered(vehicle, faultId, repairMethod, partQuality) then
        return costs.labour + costs.others
    end
    if vehicle:getIsWarrantyCovered(workshopKind, faultId) then
        -- the cover of one fitted part pays that part alone, the factory warranty what the fault broke
        return R.getIsWithinWarrantyLimits(vehicle) and 0 or costs.others
    end
    return costs.labour + costs.parts + costs.kit + costs.worn
end

---Returns the share of the reference value an overhaul's parts cost, each part and kit fitted once, a powershift gearbox whole
-- @param table vehicle vehicle
-- @param table? systemKeys true by key of the systems covered, nil for every system
-- @return float share share of the reference value (%)
local function getOverhaulPartsShare(vehicle, systemKeys)
    local remaining, share = getOverhauledParts(vehicle, systemKeys), 0
    -- the engine kit, last of the list, holds the parts of the head kit
    local groups = RMS_Config.MACHINE.RENEWAL_GROUPS
    for index = #groups, 1, -1 do
        local isWhole = true
        for _, partId in ipairs(groups[index].parts) do
            isWhole = isWhole and remaining[partId] == true
        end
        if isWhole then
            share = share + groups[index].price
            for _, partId in ipairs(groups[index].parts) do
                remaining[partId] = nil
            end
        end
    end
    local gearbox = RMS_Config.SERVICES.OVERHAUL_POWERSHIFT_GEARBOX
    if remaining.POWERSHIFT_CLUTCH_FAILURE then
        share = share + gearbox.price
        for _, partId in ipairs(gearbox.parts) do
            remaining[partId] = nil
        end
    end
    local addonFault = vehicle:getMachineFaults().CVT_ADDON_DAMAGE
    for partId in pairs(remaining) do
        share = share + getStagePartsShare(vehicle, partId, partId == "CVT_ADDON_DAMAGE" and addonFault.stage or 1)
    end
    return share
end

---Returns the price lines of an overhaul, one by system chosen
-- @param string firstChoice RealisticMechanicalSystems.OVERHAUL_EXTENTS
-- @param string? secondChoice names of the systems chosen, joined by commas
-- @param string? workshopKind workshop
-- @return table lines system (nil for the whole machine), price, parts, labour and hours of each line
function RealisticMechanicalSystems:getOverhaulPriceLines(firstChoice, secondChoice, workshopKind)
    local R = RealisticMechanicalSystems
    local scopes = {}
    if firstChoice == R.OVERHAUL_EXTENTS.PARTIAL then
        for _, systemTitle in ipairs(RMS_Utils.getOverhaulSystemNames(secondChoice)) do
            table.insert(scopes, { system = systemTitle, keys = { [RMS_Utils.getSystemId(R.SYSTEMS, systemTitle)] = true } })
        end
    else
        table.insert(scopes, {})
    end
    local lines, total = {}, 0
    for _, scope in ipairs(scopes) do
        local share = getOverhaulPartsShare(self, scope.keys)
        if share > 0 then
            local hours = R.getServiceWorkHours(self, R.STATUS.OVERHAUL, firstChoice, scope.system)
            local line = { system = scope.system, hours = hours, parts = getPartsPrice(self, share, R.PART_QUALITIES.OEM),
                labour = getLabourPrice(hours, workshopKind) }
            line.price = math.max(line.parts + line.labour, 100)
            total = total + line.price
            table.insert(lines, line)
        end
    end
    local price = self:getPrice()
    if total > price then
        local left = price
        for index, line in ipairs(lines) do
            line.price = index < #lines and math.floor(line.price * price / total) or left
            left = left - line.price
        end
    end
    return lines
end

---Adds up the prices of lines
-- @param table lines price lines
-- @return float total total
local function getTotalPrice(lines)
    local total = 0
    for _, line in ipairs(lines) do
        total = total + line.price
    end
    return total
end

---Returns the price of a service
-- @param string? serviceKind RealisticMechanicalSystems.STATUS of the service, nil for the running one
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param string? otherWorkshop workshop, nil for the vehicle's
-- @param boolean? takesEveryFault true to price every fault the workshop can repair, the preventive parts left out
-- @return float price price
function RealisticMechanicalSystems:getWorkshopPrice(serviceKind, firstChoice, secondChoice, otherWorkshop, takesEveryFault)
    local R, spec = RealisticMechanicalSystems, self.spec_RealisticMechanicalSystems
    serviceKind = serviceKind or spec.currentState
    local workshopKind = otherWorkshop or spec.workshopKind
    if serviceKind == R.STATUS.REPAIR then
        return getTotalPrice(self:getRepairPriceLines(firstChoice, secondChoice, workshopKind, takesEveryFault)) + R.getCallOutPrice(workshopKind)
    elseif serviceKind == R.STATUS.MAINTENANCE then
        return getTotalPrice(self:getMaintenancePriceLines(firstChoice, secondChoice, workshopKind))
    elseif serviceKind == R.STATUS.OVERHAUL then
        return getTotalPrice(self:getOverhaulPriceLines(firstChoice, secondChoice, workshopKind))
    elseif serviceKind == R.STATUS.INSPECTION then
        return getLabourPrice(R.getServiceWorkHours(self, serviceKind, firstChoice), workshopKind) + R.getCallOutPrice(workshopKind)
    elseif serviceKind == R.STATUS.BODYWORK then
        return RMS_Bodywork.getPrice(self, firstChoice or spec.serviceChoice, workshopKind) or 0
    elseif serviceKind == R.STATUS.REMAP then
        return RMS_EngineRemap.getPrice(self, firstChoice or spec.serviceChoice)
    elseif serviceKind == R.STATUS.TYRES then
        local choice, job = firstChoice or spec.serviceChoice, firstChoice == nil and spec.serviceDetail or secondChoice
        return RMS_TyreWorkshop.getPrice(self, choice, workshopKind, job) + R.getCallOutPrice(workshopKind)
    end
    return 0
end

---Returns the labour, the call-out and the filters of a maintenance
-- @param string? firstChoice maintenance level
-- @param string? secondChoice RealisticMechanicalSystems.PART_QUALITIES
-- @param string? otherWorkshop workshop, nil for the vehicle's
-- @param boolean? isFullPrice true to price what a lease pays
-- @return table lines kind and price of each line
function RealisticMechanicalSystems:getMaintenancePriceLines(firstChoice, secondChoice, otherWorkshop, isFullPrice)
    local C = RMS_Config.SERVICES
    local key = RMS_Utils.getEnumKey(RealisticMechanicalSystems.MAINTENANCE_LEVELS, firstChoice)
    local partKey = RMS_Utils.getEnumKey(RealisticMechanicalSystems.PART_QUALITIES, secondChoice)
    local workshopKind = otherWorkshop or self.spec_RealisticMechanicalSystems.workshopKind
    local billedShare = (not isFullPrice and self:isLeaseMaintenanceCovered(workshopKind)) and 0 or 1
    local lines = {}
    if workshopKind ~= RealisticMechanicalSystems.WORKSHOP.OWN then
        table.insert(lines, { kind = "labour", price = billedShare * getLabourPrice(
            RealisticMechanicalSystems.getServiceWorkHours(self, RealisticMechanicalSystems.STATUS.MAINTENANCE, firstChoice), workshopKind) })
    end
    local callOut = RealisticMechanicalSystems.getCallOutPrice(workshopKind)
    if callOut > 0 then
        table.insert(lines, { kind = "callOut", price = billedShare * callOut })
    end
    table.insert(lines, { kind = "filters", price = billedShare * getBilledPrice(C.MAINTENANCE_FILTER_PRICES[key]
        * getSizeScale(self, C.PARTS_POWER_EXPONENT, "filters") * C.PART_PRICE_FACTORS[partKey]) })
    for _, partId in ipairs(getRenewedParts(self, firstChoice)) do
        table.insert(lines, { kind = "repair", key = partId, price = billedShare * getBreakdownPartsPrice(self, partId, 1, secondChoice) })
    end
    return lines
end

---Spreads hours over lines, as their own labour weighs
-- @param table lines lines of the repair
-- @param float hours labour hours
local function spreadLabourHours(lines, hours)
    local own = 0
    for _, line in ipairs(lines) do
        own = own + line.labourHours
    end
    for _, line in ipairs(lines) do
        line.labourHours = own > 0 and hours * line.labourHours / own or hours / #lines
    end
end

---Shares the labour of a repair between its lines, a work done together counted once: the warranty pays the hours its faults
-- would take alone, the first fault it does not cover the hours left, the worn parts replaced in prevention what they add
-- @param table vehicle vehicle
-- @param table lines lines of the repair, each with its own labour hours
-- @param table ids breakdowns repaired
-- @param string firstChoice RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? secondChoice RealisticMechanicalSystems.PART_QUALITIES
-- @param string workshopKind workshop
local function shareJointLabour(vehicle, lines, ids, firstChoice, secondChoice, workshopKind)
    local jobs = getRepairJobs(vehicle, ids, firstChoice, secondChoice, workshopKind, false)
    local coveredJobs, covered, uncovered, preventive = {}, {}, {}, {}
    for _, line in ipairs(lines) do
        if line.isPreventive then
            table.insert(preventive, line)
        elseif line.warranty and line.warrantyReason ~= "used" then
            coveredJobs[line.faultId] = jobs[line.faultId]
            table.insert(covered, line)
        else
            table.insert(uncovered, line)
        end
    end
    local faultHours, coveredHours = getJointLabourHours(vehicle, jobs), getJointLabourHours(vehicle, coveredJobs)
    spreadLabourHours(covered, coveredHours)
    for index, line in ipairs(uncovered) do
        line.labourHours = index == 1 and faultHours - coveredHours or 0
    end
    if #preventive > 0 then
        for _, line in ipairs(preventive) do
            jobs[line.faultId] = RealisticMechanicalSystems.REPAIR_METHODS.MEDIUM
        end
        spreadLabourHours(preventive, getJointLabourHours(vehicle, jobs) - faultHours)
    end
end

---Returns the price of each breakdown a repair puts right
-- @param string firstChoice RealisticMechanicalSystems.REPAIR_METHODS
-- @param string? secondChoice RealisticMechanicalSystems.PART_QUALITIES
-- @param string? otherWorkshop workshop, nil for the vehicle's
-- @param boolean? takesEveryFault true to price every fault the workshop can repair, the preventive parts left out
-- @return table lines costs of each repaired breakdown sorted by id, then of the preventive parts
function RealisticMechanicalSystems:getRepairPriceLines(firstChoice, secondChoice, otherWorkshop, takesEveryFault)
    local R = RealisticMechanicalSystems
    local workshopKind = otherWorkshop or self.spec_RealisticMechanicalSystems.workshopKind
    local ids = R.getRepairQueue(self, firstChoice, workshopKind, takesEveryFault)
    local order = getPartCarriers(self, ids, firstChoice, secondChoice, workshopKind)
    local replaced, rebuilt, lines = R.getRepairReplacedParts(self, firstChoice, secondChoice, workshopKind, takesEveryFault), {}, {}
    for _, id in ipairs(ids) do
        local repairMethod, partQuality = R.getFaultRepairOptions(self, id, firstChoice, secondChoice, workshopKind)
        local isCovered, reason = self:getIsWarrantyCovered(workshopKind, id)
        if R.getIsUsedPartWarrantyCovered(self, id, repairMethod, partQuality) then
            isCovered, reason = true, "used"
        end
        local costs = getBreakdownCosts(self, id, self:getMachineFaults()[id].stage, repairMethod, partQuality, workshopKind,
            replaced[id], rebuilt, order)
        costs.faultId, costs.warranty, costs.warrantyReason = id, isCovered, reason
        table.insert(lines, costs)
    end
    if firstChoice ~= R.REPAIR_METHODS.LOW and not takesEveryFault then
        local fitted = {}
        for _, parts in pairs(replaced) do
            for _, partId in ipairs(parts) do
                fitted[partId] = true
            end
        end
        for _, id in ipairs(R.getPreventiveParts(self)) do
            if not fitted[id] then
                local costs = getBreakdownCosts(self, id, 1, R.REPAIR_METHODS.MEDIUM, secondChoice, workshopKind, {}, {}, NO_ORDER)
                costs.faultId, costs.isPreventive, costs.warranty = id, true, false
                table.insert(lines, costs)
            end
        end
    end

    shareJointLabour(self, lines, ids, firstChoice, secondChoice, workshopKind)
    for _, costs in ipairs(lines) do
        costs.labour = getLabourPrice(costs.labourHours, workshopKind)
        if costs.isPreventive then
            costs.gross = costs.labour + costs.parts
            costs.price = costs.gross
        else
            costs.gross = costs.labour + costs.parts + costs.kit + costs.worn
            costs.price = getPaidPrice(self, costs.faultId, costs, costs.repairMethod, costs.partQuality, workshopKind)
        end
    end
    return lines
end

---Returns the price of repairing one breakdown at a stage with a part type
-- @param string faultId breakdown
-- @param integer faultStage stage of the breakdown
-- @param string? partQuality RealisticMechanicalSystems.PART_QUALITIES
-- @param string? otherWorkshop workshop, nil for the vehicle's
-- @param string? repairMethod RealisticMechanicalSystems.REPAIR_METHODS, a replacement when nil
-- @return float price price paid
function RealisticMechanicalSystems:getFaultRepairPrice(faultId, faultStage, partQuality, otherWorkshop, repairMethod)
    local workshopKind = otherWorkshop or self.spec_RealisticMechanicalSystems.workshopKind
    repairMethod = repairMethod or RealisticMechanicalSystems.REPAIR_METHODS.MEDIUM
    local added = RealisticMechanicalSystems.getRepairFittedParts(self, faultId, faultStage, repairMethod,
        self.spec_RealisticMechanicalSystems.partWear, function(partId) return self:getMachineFaults()[partId] ~= nil end)
    table.remove(added, 1)
    local costs = getBreakdownCosts(self, faultId, faultStage, repairMethod, partQuality, workshopKind, added, {}, NO_ORDER)
    return getPaidPrice(self, faultId, costs, repairMethod, partQuality, workshopKind)
end

---Returns the dealer price of a new original part fitted
-- @param string partId part
-- @return float price price
function RealisticMechanicalSystems:getPartReplacementPrice(partId)
    return getBreakdownLinePrice(self, partId, 1, RealisticMechanicalSystems.REPAIR_METHODS.MEDIUM, RealisticMechanicalSystems.PART_QUALITIES.OEM,
        RealisticMechanicalSystems.WORKSHOP.DEALER)
end

---Returns the time a service duration counts from, the last step of a running service
-- @param table spec RMS specialization of the vehicle
-- @return float time world time (ms)
local function getServiceCountStart(spec)
    if spec.currentState ~= RealisticMechanicalSystems.STATUS.READY then
        return spec.serviceStepTime
    end
    return RMS_Thermal.getWorldTimeMS()
end

---Returns the hours a work takes on the clock, the hours the workshop is closed counted
-- @param float hour hour of the day it begins at
-- @param float workHours hours of work
-- @return float hours hours on the clock
local function getClockHours(hour, workHours)
    local C = RMS_Config.WORKSHOPS
    local hours = workHours
    if hour < C.OPENING_HOUR then
        hours, hour = hours + C.OPENING_HOUR - hour, C.OPENING_HOUR
    elseif hour >= C.CLOSING_HOUR then
        hours, hour = hours + 24 - hour + C.OPENING_HOUR, C.OPENING_HOUR
    end
    local openHours = C.CLOSING_HOUR - C.OPENING_HOUR
    local left = workHours - (C.CLOSING_HOUR - hour)
    while left > 0 do
        hours, left = hours + 24 - openHours, left - openHours
    end
    return hours
end

---Returns the hours on the clock a service takes from the time it counts from, the hours its workshop is closed counted
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param string? otherWorkshop workshop, nil for the vehicle's
-- @return float duration hours from getServiceCountStart
local function getCountedDuration(vehicle, serviceKind, firstChoice, secondChoice, otherWorkshop)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if serviceKind == RealisticMechanicalSystems.STATUS.READY then
        return 0
    end
    local workshopKind = otherWorkshop or spec.workshopKind
    local workTime = vehicle:getIsInWorkshop() and getServiceTimeLeft(spec)
        or getServiceWorkDurationMs(vehicle, serviceKind, firstChoice, secondChoice, workshopKind)
    if workTime <= 0 then
        return 0
    elseif RMS_Main:getIsWorkshopAlwaysOpen(workshopKind) then
        return workTime / 3600000
    end
    return getClockHours(getServiceCountStart(spec) / 3600000 % 24, workTime / 3600000)
end

---Returns how long a service keeps the machine from now, the hours its workshop is closed counted
-- @param string? serviceKind RealisticMechanicalSystems.STATUS of the service, nil for the running one
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param string? otherWorkshop workshop, nil for the vehicle's
-- @return float duration hours the service takes on the clock
function RealisticMechanicalSystems:getWorkshopDuration(serviceKind, firstChoice, secondChoice, otherWorkshop)
    local spec = self.spec_RealisticMechanicalSystems
    local duration = getCountedDuration(self, serviceKind or spec.currentState, firstChoice, secondChoice, otherWorkshop)
    -- a closed workshop takes no step, the clock runs on
    return math.max(duration - (RMS_Thermal.getWorldTimeMS() - getServiceCountStart(spec)) / 3600000, 0)
end

---Returns when a service would end
-- @param string? serviceKind RealisticMechanicalSystems.STATUS of the service, nil for the running one
-- @param string? firstChoice first option of the service, nil for the newest service's
-- @param string? secondChoice second option of the service, nil for the newest service's
-- @param string? otherWorkshop workshop, nil for the vehicle's
-- @return float hour hour of the day the service ends
-- @return integer? days days from today, nil for a ready vehicle
function RealisticMechanicalSystems:getWorkshopFinishTime(serviceKind, firstChoice, secondChoice, otherWorkshop)
    local spec, environment = self.spec_RealisticMechanicalSystems, g_currentMission.environment
    serviceKind = serviceKind or spec.currentState
    if serviceKind == RealisticMechanicalSystems.STATUS.READY then
        return 0
    end
    local newestFirst, newestSecond = self:getNewestServiceChoices()
    local duration = getCountedDuration(self, serviceKind, firstChoice or newestFirst, secondChoice or newestSecond, otherWorkshop)
    if duration <= 0 then
        return environment.dayTime / 3600000, 0
    end
    local finish = getServiceCountStart(spec) / 3600000 + duration
    return finish % 24, math.floor(finish / 24) - environment.currentMonotonicDay
end
