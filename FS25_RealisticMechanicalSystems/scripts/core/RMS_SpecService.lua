-- Copyright © 2026 Squallqt. All rights reserved.

---Vehicle workshop services

local log_dbg = RMS_Utils.createLogger("[RMS_SPEC]")
local getSafeMissionTimeScale = RealisticMechanicalSystems.getSafeMissionTimeScale

---Tells whether the workshop can repair a fault now: it has an operation for it, and the fault allows it
-- @param table vehicle vehicle
-- @param string breakdownId breakdown
-- @return boolean canRepair true when it can
function RealisticMechanicalSystems.getCanRepairFault(vehicle, breakdownId)
    local isCanRepair = RMS_Breakdowns.BreakdownRegistry[breakdownId].isCanRepair
    return RMS_Config.SERVICES.REPAIR_OPERATIONS[breakdownId] ~= nil and (isCanRepair == nil or isCanRepair(vehicle))
end

---Tells whether the player picked a known fault the workshop can repair, a quick fix taking a running part only
-- @param table vehicle vehicle
-- @param string breakdownId breakdown
-- @param string optionOne RealisticMechanicalSystems.REPAIR_TYPES
-- @return boolean isPicked true when picked for it
function RealisticMechanicalSystems.getIsPickedForRepair(vehicle, breakdownId, optionOne)
    local R = RealisticMechanicalSystems
    local breakdown = vehicle:getActiveBreakdowns()[breakdownId]
    if not (breakdown.isSelectedForRepair and breakdown.isVisible and R.getCanRepairFault(vehicle, breakdownId)) then
        return false
    end
    if optionOne == R.REPAIR_TYPES.LOW then
        -- a state has no part to patch up, and another mod keeps the symptoms of its own wear
        local definition = RMS_Breakdowns.BreakdownRegistry[breakdownId]
        return breakdown.isActive and definition.isPartFault and definition.isCanQuickFix
    end
    return optionOne == R.REPAIR_TYPES.MEDIUM or optionOne == R.REPAIR_TYPES.HIGH
end

---Tells whether a picked fault is in a repair, warranty ones always
-- @param table vehicle vehicle
-- @param string breakdownId breakdown
-- @param string optionOne RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? workshopType workshop
-- @return boolean isInRepair true when in the repair
local function getIsFaultInRepair(vehicle, breakdownId, optionOne, workshopType)
    local R = RealisticMechanicalSystems
    return R.getIsPickedForRepair(vehicle, breakdownId, optionOne)
        or R.getIsPickedForRepair(vehicle, breakdownId, R.REPAIR_TYPES.MEDIUM) and vehicle:isWarrantyRepairCovered(workshopType, breakdownId)
end

---Returns the method and parts of a fault: a standard job for a state, which fits no part, the warranty's if covered
-- @param table vehicle vehicle
-- @param string breakdownId breakdown
-- @param string optionOne RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? optionTwo RealisticMechanicalSystems.PART_TYPES
-- @param string? workshopType workshop
-- @return string repairType RealisticMechanicalSystems.REPAIR_TYPES
-- @return string? partType RealisticMechanicalSystems.PART_TYPES
function RealisticMechanicalSystems.getFaultRepairOptions(vehicle, breakdownId, optionOne, optionTwo, workshopType)
    if not RMS_Breakdowns.BreakdownRegistry[breakdownId].isPartFault or vehicle:isWarrantyRepairCovered(workshopType, breakdownId) then
        return RealisticMechanicalSystems.REPAIR_TYPES.MEDIUM, RealisticMechanicalSystems.PART_TYPES.OEM
    end
    return optionOne, optionTwo
end

---Returns the faults a repair puts right, in the order it works on them
-- @param table vehicle vehicle
-- @param string optionOne RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? workshopType workshop
-- @param boolean? allBreakdowns true to take every fault the workshop can repair, known and picked or not
-- @return table ids breakdown ids
function RealisticMechanicalSystems.getRepairQueue(vehicle, optionOne, workshopType, allBreakdowns)
    local ids = {}
    for id in pairs(vehicle:getActiveBreakdowns()) do
        if getIsFaultInRepair(vehicle, id, optionOne, workshopType)
            or allBreakdowns and RealisticMechanicalSystems.getCanRepairFault(vehicle, id) then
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
    elseif spec.activeBreakdowns[partId] ~= nil then
        spec.activeBreakdowns[partId].isSelectedForRepair = isPicked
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
-- @param string breakdownId breakdown
function RealisticMechanicalSystems.toggleRepairFault(vehicle, breakdownId)
    RMS_RepairPickEvent.send(vehicle, breakdownId, false, not vehicle:getActiveBreakdowns()[breakdownId].isSelectedForRepair)
end

---Lists the parts a repair of a fault fits, the fault's own first
-- @param table vehicle vehicle
-- @param string breakdownId breakdown
-- @param integer stage stage of the breakdown
-- @param string repairType RealisticMechanicalSystems.REPAIR_TYPES
-- @param table partWear wear of each tracked part before this fault's repair
-- @param function isBroken tells whether a part still waits for the repair of its own fault
-- @return table parts part ids
function RealisticMechanicalSystems.getRepairFittedParts(vehicle, breakdownId, stage, repairType, partWear, isBroken)
    local parts = { breakdownId }
    ---Adds a tracked part that waits for no repair of its own, once
    -- @param string partId part
    local function fit(partId)
        if partWear[partId] ~= nil and not isBroken(partId) and not table.hasElement(parts, partId) then
            table.insert(parts, partId)
        end
    end
    local definition = RMS_Breakdowns.BreakdownRegistry[breakdownId]
    for _, partId in ipairs(definition.stages[stage].renews or {}) do
        fit(partId)
    end
    if repairType == RealisticMechanicalSystems.REPAIR_TYPES.HIGH then
        local group = RealisticMechanicalSystems.getRenewalGroup(breakdownId)
        for _, partId in ipairs(group ~= nil and group.parts or {}) do
            fit(partId)
        end
        local systemKey = RMS_Utils.getSystemKey(RealisticMechanicalSystems.SYSTEMS, definition.system)
        for _, partId in ipairs(vehicle.spec_RealisticMechanicalSystems.systemParts[systemKey]) do
            if RMS_Utils.getIsPartWorn(partId, partWear[partId]) then
                fit(partId)
            end
        end
    end
    return parts
end

---Lists the parts a repair replaces beside each fault's own part
-- @param table vehicle vehicle
-- @param string optionOne RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? optionTwo RealisticMechanicalSystems.PART_TYPES
-- @param string? workshopType workshop
-- @param boolean? allBreakdowns true to repair every fault the workshop can
-- @return table parts breakdown ids by the fault whose repair replaces them, each part listed once
function RealisticMechanicalSystems.getRepairReplacedParts(vehicle, optionOne, optionTwo, workshopType, allBreakdowns)
    local R = RealisticMechanicalSystems
    local spec = vehicle.spec_RealisticMechanicalSystems
    local partWear, listed, replaced = RMS_Utils.shallowCopy(spec.partWear), {}, {}
    local queue = R.getRepairQueue(vehicle, optionOne, workshopType, allBreakdowns)
    local waiting = {}
    for id in pairs(spec.activeBreakdowns) do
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
        local fault = spec.activeBreakdowns[id]
        local repairType, partType = R.getFaultRepairOptions(vehicle, id, optionOne, optionTwo, workshopType)
        replaced[id] = {}
        if repairType ~= R.REPAIR_TYPES.LOW then
            waiting[id] = nil
            local wear = partType == R.PART_TYPES.USED and fault.usedPartHours ~= nil
                and fault.usedPartHours / RMS_Config.MACHINE.MACHINE_LIFE_HOURS or 0
            for _, partId in ipairs(R.getRepairFittedParts(vehicle, id, fault.stage, repairType, partWear, isBroken)) do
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
-- @param string maintenanceType RealisticMechanicalSystems.MAINTENANCE_TYPES
-- @return table ids breakdown ids
local function getRenewedParts(vehicle, maintenanceType)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local ids = {}
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        if filter.hours ~= nil and RMS_Consumables.getHasFilter(vehicle, filter) and RMS_Consumables.getIsFilterDue(vehicle, filter) then
            table.insert(ids, filter.breakdownId)
        end
    end
    if maintenanceType ~= RealisticMechanicalSystems.MAINTENANCE_TYPES.PREVENTIVE then
        return ids
    end
    for _, partId in ipairs(RealisticMechanicalSystems.MAJOR_SERVICE_CHECKS) do
        local wear = spec.partWear[partId]
        if wear ~= nil and RMS_Breakdowns.BreakdownRegistry[partId].system == RealisticMechanicalSystems.SYSTEMS.HARVEST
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
-- @param string breakdownId breakdown
-- @param string repairType RealisticMechanicalSystems.REPAIR_TYPES
-- @return float hours labour hours, 0 for a fault without an operation
function RealisticMechanicalSystems.getRepairLabourHours(vehicle, breakdownId, repairType)
    local C = RMS_Config.SERVICES
    local operation = C.REPAIR_OPERATIONS[breakdownId]
    if operation == nil then return 0 end
    local hours = operation.hours
    if repairType == RealisticMechanicalSystems.REPAIR_TYPES.LOW then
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
-- @param table jobs RealisticMechanicalSystems.REPAIR_TYPES by part
-- @return float hours labour hours
local function getJointLabourHours(vehicle, jobs)
    local R = RealisticMechanicalSystems
    local works, hours = {}, 0
    for partId, repairType in pairs(jobs) do
        local work = repairType ~= R.REPAIR_TYPES.LOW and getJointWork(partId) or nil
        if work == nil then
            hours = hours + R.getRepairLabourHours(vehicle, partId, repairType)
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
-- @param string optionOne RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? optionTwo RealisticMechanicalSystems.PART_TYPES
-- @param string? workshopType workshop
-- @param boolean withPreventive true to add the worn parts replaced in prevention
-- @return table jobs RealisticMechanicalSystems.REPAIR_TYPES by part
local function getRepairJobs(vehicle, ids, optionOne, optionTwo, workshopType, withPreventive)
    local R = RealisticMechanicalSystems
    local jobs = {}
    for _, id in ipairs(ids) do
        jobs[id] = R.getFaultRepairOptions(vehicle, id, optionOne, optionTwo, workshopType)
    end
    local breakdowns = vehicle:getActiveBreakdowns()
    for _, id in ipairs(ids) do
        if jobs[id] == R.REPAIR_TYPES.HIGH then
            local parts = R.getRepairFittedParts(vehicle, id, breakdowns[id].stage, R.REPAIR_TYPES.HIGH,
                vehicle.spec_RealisticMechanicalSystems.partWear, function(partId) return breakdowns[partId] ~= nil end)
            for _, partId in ipairs(parts) do
                jobs[partId] = jobs[partId] or R.REPAIR_TYPES.MEDIUM
            end
        end
    end
    if withPreventive and optionOne ~= R.REPAIR_TYPES.LOW then
        local fitted = {}
        for _, parts in pairs(R.getRepairReplacedParts(vehicle, optionOne, optionTwo, workshopType)) do
            for _, partId in ipairs(parts) do
                fitted[partId] = true
            end
        end
        for _, id in ipairs(R.getPreventiveParts(vehicle)) do
            if not fitted[id] then
                jobs[id] = R.REPAIR_TYPES.MEDIUM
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
    for systemKey, systemParts in pairs(vehicle.spec_RealisticMechanicalSystems.systemParts) do
        if systemKeys == nil or systemKeys[systemKey] then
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
    local addonFault = vehicle:getActiveBreakdowns().CVT_ADDON_MALFUNCTION
    if (systemKeys == nil or systemKeys.transmission) and addonFault ~= nil and addonFault.isVisible then
        parts.CVT_ADDON_MALFUNCTION = true
    end
    return parts
end

---Returns the real work hours of a service
-- @param table vehicle vehicle
-- @param string serviceType RealisticMechanicalSystems.STATUS of the service
-- @param string? optionOne first option of the service
-- @param string? optionTwo second option of the service
-- @param string? workshopType workshop of a repair, whose warranty sets the method of its faults
-- @return float hours work hours
function RealisticMechanicalSystems.getServiceWorkHours(vehicle, serviceType, optionOne, optionTwo, workshopType)
    local C, states = RMS_Config.SERVICES, RealisticMechanicalSystems.STATUS
    if serviceType == states.INSPECTION then
        local key = RMS_Utils.getKeyByValue(RealisticMechanicalSystems.INSPECTION_TYPES, optionOne)
        return getLabourHours(vehicle, C.INSPECTION_HOURS[key])
    elseif serviceType == states.MAINTENANCE then
        local key = RMS_Utils.getKeyByValue(RealisticMechanicalSystems.MAINTENANCE_TYPES, optionOne)
        local hours = getLabourHours(vehicle, C.MAINTENANCE_LABOUR_HOURS[key])
        for _, partId in ipairs(getRenewedParts(vehicle, optionOne)) do
            hours = hours + RealisticMechanicalSystems.getRepairLabourHours(vehicle, partId, RealisticMechanicalSystems.REPAIR_TYPES.MEDIUM)
        end
        return hours
    elseif serviceType == states.REPAIR then
        local ids = RealisticMechanicalSystems.getRepairQueue(vehicle, optionOne, workshopType)
        return getJointLabourHours(vehicle, getRepairJobs(vehicle, ids, optionOne, optionTwo, workshopType, true))
    elseif serviceType == states.OVERHAUL then
        local jobs = {}
        for partId in pairs(getOverhauledParts(vehicle, RMS_Utils.getOverhaulSystemKeys(optionOne, optionTwo))) do
            jobs[partId] = RealisticMechanicalSystems.REPAIR_TYPES.MEDIUM
        end
        return getJointLabourHours(vehicle, jobs)
    elseif serviceType == states.BODYWORK then
        return (RMS_Bodywork.getDurationMs(vehicle, optionOne) or 0) / 3600000
    elseif serviceType == states.REMAP then
        return RMS_EngineRemap.getDurationHours(optionOne)
    elseif serviceType == states.REFILL then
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
    [RealisticMechanicalSystems.STATUS.REMAP] = "IMMEDIATE_REMAP"
}

---Tells whether the settings finish a service at once
-- @param string serviceType RealisticMechanicalSystems.STATUS of the service
-- @return boolean isInstant true when finished at once
function RealisticMechanicalSystems.getIsServiceInstant(serviceType)
    local setting = IMMEDIATE_SETTINGS[serviceType]
    return setting ~= nil and RMS_Config.SERVICES[setting]
end

---Finishes every running service the settings make instant
function RealisticMechanicalSystems.finishInstantServices()
    if not g_currentMission:getIsServer() then
        return
    end
    for _, vehicle in pairs(RMS_Main.vehicles) do
        local spec = vehicle.spec_RealisticMechanicalSystems
        if RealisticMechanicalSystems.getIsServiceInstant(spec.currentState) and not spec.isExcludedVehicle then
            RealisticMechanicalSystems.forceFinishService(vehicle)
            RealisticMechanicalSystems.raiseServiceLifecycleDirtyFlags(vehicle)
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
-- @param string serviceType RealisticMechanicalSystems.STATUS of the service
-- @param string? optionOne first option of the service
-- @param string? optionTwo second option of the service
-- @param string? workshopType workshop
-- @return float duration duration (ms)
local function getServiceWorkDurationMs(vehicle, serviceType, optionOne, optionTwo, workshopType)
    local hours = RealisticMechanicalSystems.getServiceWorkHours(vehicle, serviceType, optionOne, optionTwo, workshopType)
    if hours <= 0 then
        return 0
    end
    return RealisticMechanicalSystems.getIsServiceInstant(serviceType) and 1000 or getWorkshopStayHours(hours) * 3600000
end

-- lists a running service fills, emptied when it starts or ends
local PENDING_SERVICE_LISTS = { "pendingSelectedBreakdowns", "pendingInspectionQueue", "pendingRepairQueue", "pendingPreventiveParts",
    "pendingServiceClockStart",
    "pendingServiceClockTarget", "pendingOverhaulPartStart", "pendingOverhaulPartTarget", "pendingFluidRequirements" }

---Clears the state a running service keeps
-- @param table spec RMS specialization of the vehicle
local function resetPendingServiceProgress(spec)
    for _, field in ipairs(PENDING_SERVICE_LISTS) do
        spec[field] = {}
    end
    spec.pendingServicePrice, spec.pendingServiceInvoice = nil, nil
    spec.pendingProgressStepIndex, spec.pendingProgressTotalTime, spec.pendingProgressElapsedTime = 0, 0, 0
end

---Returns the time the running service still takes
-- @param table spec RMS specialization of the vehicle
-- @return float timeLeft time left (ms)
local function getServiceTimeLeft(spec)
    return spec.pendingProgressTotalTime - spec.pendingProgressElapsedTime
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
        local targetLevel = spec.pendingServiceClockTarget[clock.key]
        if startLevel ~= nil and targetLevel ~= nil then
            spec[clock.progressKey] = startLevel + (targetLevel - startLevel) * ratio
        end
    end
end

---Returns the parts of the running overhaul in the order its work fits them
-- @param table spec RMS specialization of the vehicle
-- @return table parts part ids
local function getOverhaulPartOrder(spec)
    local parts = {}
    for _, systemName in ipairs(RealisticMechanicalSystems.SYSTEMS_ORDER) do
        for _, partId in ipairs(spec.systemParts[RMS_Utils.getSystemKey(RealisticMechanicalSystems.SYSTEMS, systemName)] or {}) do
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
    for systemKey in pairs(spec.systemParts) do
        RealisticMechanicalSystems.refreshSystemCondition(spec, systemKey)
    end
    return fitted
end

---Lists the systems the adjustments of a major service reach
-- @param table vehicle vehicle
-- @return table systemKeys keys of the systems
function RealisticMechanicalSystems.getMajorServiceSystems(vehicle)
    local systems = vehicle.spec_RealisticMechanicalSystems.systems
    local systemKeys = {}
    for _, breakdownId in ipairs(RealisticMechanicalSystems.MAJOR_SERVICE_CHECKS) do
        local breakdown = RMS_Breakdowns.BreakdownRegistry[breakdownId]
        local systemKey = RMS_Utils.getSystemKey(RealisticMechanicalSystems.SYSTEMS, breakdown.system)
        if breakdown.isApplicable(vehicle) and systems[systemKey].enabled and not table.hasElement(systemKeys, systemKey) then
            table.insert(systemKeys, systemKey)
        end
    end
    return systemKeys
end

---Skips a vehicle in the tab selection while its service runs
-- @param function superFunc original function
-- @return boolean isTabbable false while its service runs
function RealisticMechanicalSystems:getIsTabbable(superFunc)
    local spec = self.spec_RealisticMechanicalSystems
    if not spec.isExcludedVehicle and self:isUnderService() then
        return false
    end
    return superFunc(self)
end

---Starts a service, building its step queues, its duration and its price
-- @param string type RealisticMechanicalSystems.STATUS of the service
-- @param string workshopType workshop
-- @param string? optionOne first option of the service
-- @param string? optionTwo second option of the service
-- @param boolean readsCodes true when the workshop reads the fault codes
-- @return boolean isStarted true when the service runs
function RealisticMechanicalSystems:initService(type, workshopType, optionOne, optionTwo, readsCodes)
    local spec = self.spec_RealisticMechanicalSystems
    local states = RealisticMechanicalSystems.STATUS
    local vehicleState = self:getCurrentStatus()
    local repairPrice = nil

    if vehicleState ~= states.READY then
        return false
    end

    if not RMS_Main:isWorkshopTypeOpen(workshopType) then
        return false
    end

    if type == states.OVERHAUL and not RMS_Utils.getIsOverhaulUseful(self, optionOne, optionTwo) then
        return false
    end
    if type == states.BODYWORK and not RMS_Bodywork.isAllowed(self, workshopType, optionOne, optionTwo) then
        return false
    end
    if type == states.REMAP and not RMS_EngineRemap.getAvailability(self, workshopType, optionOne) then
        return false
    end

    local totalTimeMs = getServiceWorkDurationMs(self, type, optionOne, optionTwo, workshopType)
    if self:getIsOperating() then
        self:stopMotor()
    end

    spec.currentState = type
    spec.workshopType = workshopType
    spec.serviceReadsFaultCodes = readsCodes
    spec.serviceOptionOne = optionOne
    spec.serviceOptionTwo = optionTwo
    if type == states.BODYWORK then
        spec.bodyworkPreviewFinalized = false
    end
    resetPendingServiceProgress(spec)

    if type == states.INSPECTION then
        repairPrice = self:getServicePrice(type, optionOne, optionTwo)
    end
    if type == states.INSPECTION or type == states.MAINTENANCE then
        for id, breakdown in pairs(self:getActiveBreakdowns()) do
            if not breakdown.isVisible then
                table.insert(spec.pendingInspectionQueue, id)
            end
        end
    end

    if type == states.MAINTENANCE then
        repairPrice = self:getServicePrice(type, optionOne, optionTwo)

    elseif type == states.REPAIR then
        spec.pendingRepairQueue = RealisticMechanicalSystems.getRepairQueue(self, optionOne, workshopType)
        spec.pendingPreventiveParts = {}
        for _, line in ipairs(self:getRepairPriceLines(optionOne, optionTwo, workshopType)) do
            if line.isPreventive then
                spec.pendingPreventiveParts[line.breakdownId] = spec.preventiveParts[line.breakdownId]
            end
        end
        repairPrice = self:getServicePrice(type, optionOne, optionTwo)

    elseif type == states.REFILL then
        repairPrice = self:getServicePrice(type, optionOne, optionTwo)

    elseif type == states.BODYWORK then
        repairPrice = RMS_Bodywork.getPrice(self, optionOne, workshopType)

    elseif type == states.REMAP then
        repairPrice = RMS_EngineRemap.getPrice(self, optionOne)

    elseif type == states.OVERHAUL then
        local systemKeys = RMS_Utils.getOverhaulSystemKeys(optionOne, optionTwo)
        for systemKey in pairs(spec.systems) do
            if systemKeys == nil or systemKeys[systemKey] then
                for _, partId in ipairs(spec.systemParts[systemKey]) do
                    spec.pendingOverhaulPartStart[partId] = spec.partWear[partId]
                    spec.pendingOverhaulPartTarget[partId] = 0
                end
            end
        end
    end

    spec.pendingSelectedBreakdowns = {}
    spec.pendingFluidRequirements = RMS_Fluids.getServiceRequirements(
        self,
        type,
        optionOne,
        optionTwo,
        spec.pendingRepairQueue
    )
    spec.pendingServiceClockStart, spec.pendingServiceClockTarget = collectServiceClockTargets(self, spec.pendingFluidRequirements)

    spec.pendingServicePrice = repairPrice

    if totalTimeMs > 0 then
        spec.serviceStepTime = RMS_Thermal.getWorldTimeMS()
        spec.pendingProgressTotalTime, spec.pendingProgressElapsedTime, spec.pendingProgressStepIndex = totalTimeMs, 0, 0
        log_dbg(string.format(
            '%s initiated for %s, will take %.2f seconds',
            spec.currentState,
            self:getFullName(),
            totalTimeMs / 1000
        ))
    else
        spec.currentState = states.READY
        resetPendingServiceProgress(spec)
    end

    RealisticMechanicalSystems.raiseRMSDirty(self, RealisticMechanicalSystems.SYNC_GROUP.STATE
        + RealisticMechanicalSystems.SYNC_GROUP.SERVICE_PROGRESS
        + RealisticMechanicalSystems.SYNC_GROUP.SERVICE_CONTEXT)
    if type == states.BODYWORK then
        RMS_Bodywork.syncPreview(self)
    end
    return spec.currentState == type
end

---Repairs one fault of the queue: fits its parts, or puts a state back to new by removing its fault
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param string breakdownId breakdown
-- @param string optionOne RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? optionTwo RealisticMechanicalSystems.PART_TYPES
local function processPendingRepairStep(vehicle, spec, breakdownId, optionOne, optionTwo)
    if vehicle:getActiveBreakdowns()[breakdownId] == nil then
        return
    end
    optionOne, optionTwo = RealisticMechanicalSystems.getFaultRepairOptions(vehicle, breakdownId, optionOne, optionTwo, spec.workshopType)
    local optionTwoKey = RMS_Utils.getKeyByValue(RealisticMechanicalSystems.PART_TYPES, optionTwo)

    table.insert(spec.pendingSelectedBreakdowns, breakdownId)
    if not RMS_Breakdowns.BreakdownRegistry[breakdownId].isPartFault then
        vehicle:removeBreakdown(breakdownId)
        return
    end

    local C = RMS_Config.SERVICES
    local systemKey = RMS_Utils.getSystemKey(RealisticMechanicalSystems.SYSTEMS, RMS_Breakdowns.BreakdownRegistry[breakdownId].system)

    if optionOne == RealisticMechanicalSystems.REPAIR_TYPES.LOW then
        vehicle:suspendBreakdown(breakdownId, RealisticMechanicalSystems.drawWorkDelay(RMS_Config.MACHINE.QUICK_FIX_HOURS))
    else
        local R = RealisticMechanicalSystems
        local fault = vehicle:getActiveBreakdowns()[breakdownId]
        local stage, donorHours = fault.stage, fault.usedPartHours
        -- as the quote bills it: a cover pays the fault's own part, the factory warranty also what the fault broke,
        -- the farm pays the other parts its stage breaks that no cover of their own pays, and they get their cover
        local isUsedCovered = R.getIsUsedPartWarrantyCovered(vehicle, breakdownId, optionOne, optionTwo)
        local isCovered = isUsedCovered or vehicle:isWarrantyRepairCovered(spec.workshopType, breakdownId)
        local isAllCovered = isCovered and not isUsedCovered and R.getIsWithinWarrantyLimits(vehicle)
        ---Tells whether the farm pays a part this repair fits
        -- @param string partId part
        -- @return boolean isPaid true when the farm pays it
        local function getIsPartPaid(partId)
            if not isCovered then return true end
            local expiry = spec.partWarranty[partId]
            return not isAllCovered and partId ~= breakdownId and (expiry == nil or vehicle.age >= expiry)
        end
        vehicle:removeBreakdown(breakdownId)

        local wear = 0
        if optionTwo == RealisticMechanicalSystems.PART_TYPES.USED and donorHours ~= nil then
            wear = donorHours / RMS_Config.MACHINE.MACHINE_LIFE_HOURS
        end
        local renewedParts = RealisticMechanicalSystems.getRepairFittedParts(vehicle, breakdownId, stage, optionOne, spec.partWear,
            function(partId) return vehicle:hasBreakdown(partId) end)
        for _, partId in ipairs(renewedParts) do
            RealisticMechanicalSystems.recordPartWarranty(vehicle, partId, optionTwo, getIsPartPaid(partId), donorHours)
            RealisticMechanicalSystems.markFittedPart(vehicle, partId, optionTwo)
            if spec.partWear[partId] ~= nil then
                RealisticMechanicalSystems.setFittedPartWear(spec, partId, wear)
            end
        end
        RealisticMechanicalSystems.refreshSystemCondition(spec, systemKey)
        if breakdownId == "CVT_ADDON_MALFUNCTION" then
            vehicle.spec_CVTaddon.CVTdamage = wear * 100
        end

        if RMS_Consumables.getFilterOfBreakdown(breakdownId) ~= nil then
            RMS_Consumables.renewFilters(vehicle, breakdownId)
        elseif math.random() < C.DEFECTIVE_PART_CHANCES[optionTwoKey] then
            vehicle:addBreakdown(breakdownId, { stage = stage, isVisible = false, isActive = false,
                source = RealisticMechanicalSystems.BREAKDOWN_SOURCES.POOR_PARTS })
        end
    end
end

---Fits a worn part replaced in prevention, as a repair fits a part
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param string partId part
-- @param string partType RealisticMechanicalSystems.PART_TYPES
-- @param integer donorHours work hours of the donor machine of a used part, 0 for none
local function fitPreventivePart(vehicle, spec, partId, partType, donorHours)
    local R, C = RealisticMechanicalSystems, RMS_Config.SERVICES
    local donor = donorHours > 0 and donorHours or nil
    local wear = partType == R.PART_TYPES.USED and donor ~= nil and donor / RMS_Config.MACHINE.MACHINE_LIFE_HOURS or 0
    R.recordPartWarranty(vehicle, partId, partType, true, donor)
    R.markFittedPart(vehicle, partId, partType)
    if spec.partWear[partId] ~= nil then
        R.setFittedPartWear(spec, partId, wear)
    end
    R.refreshSystemCondition(spec, RMS_Utils.getSystemKey(R.SYSTEMS, RMS_Breakdowns.BreakdownRegistry[partId].system))
    if RMS_Consumables.getFilterOfBreakdown(partId) ~= nil then
        RMS_Consumables.renewFilters(vehicle, partId)
    elseif math.random() < C.DEFECTIVE_PART_CHANCES[RMS_Utils.getKeyByValue(R.PART_TYPES, partType)] then
        vehicle:addBreakdown(partId, { stage = 1, isVisible = false, isActive = false, source = R.BREAKDOWN_SOURCES.POOR_PARTS })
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
        RealisticMechanicalSystems.markFittedPart(vehicle, partId, RealisticMechanicalSystems.PART_TYPES.OEM)
    else
        spec.partAbuse[partId] = nil
    end
    RealisticMechanicalSystems.recordPartWarranty(vehicle, partId, RealisticMechanicalSystems.PART_TYPES.OEM, true)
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
-- @param string systemKey key of the system
-- @return boolean isRenewed true when it does
local function getIsSystemRenewedByOverhaul(spec, systemKey)
    local parts = spec.systemParts[systemKey]
    for _, partId in ipairs(parts) do
        if spec.pendingOverhaulPartTarget[partId] ~= 0 then
            return false
        end
    end
    return parts[1] ~= nil
end

---Starts the wear history of a system made new again
-- @param table spec RMS specialization of the vehicle
-- @param string systemKey key of the system
local function clearSystemWearHistory(spec, systemKey)
    spec.factorStats[systemKey] = { total = 0 }
    spec.lastOverloadStress[systemKey] = nil
end

---Repairs the faults of the systems an overhaul makes new, renews their filters and spark plugs
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table? systemKeys true by key of the systems, nil for every system
-- @return table idsToRepair breakdowns repaired
local function finishOverhauledSystems(vehicle, spec, systemKeys)
    if RMS_Utils.hasCVTAddon(vehicle) and (systemKeys == nil or systemKeys.transmission) then
        vehicle.spec_CVTaddon.CVTdamage = 0
    end
    if systemKeys == nil or systemKeys.engine then
        spec.airFilterClogging, spec.airFilterResidue = 0, 0
    end
    if systemKeys == nil or systemKeys.cooling then
        spec.radiatorClogging = 0
    end

    local idsToRepair = {}
    for breakdownId in pairs(spec.activeBreakdowns) do
        local systemKey = RMS_Utils.getSystemKey(RealisticMechanicalSystems.SYSTEMS, RMS_Breakdowns.BreakdownRegistry[breakdownId].system)
        if RealisticMechanicalSystems.getCanRepairFault(vehicle, breakdownId) and (systemKeys == nil or systemKeys[systemKey]) then
            table.insert(idsToRepair, breakdownId)
        end
    end
    if #idsToRepair > 0 then
        vehicle:removeBreakdown(table.unpack(idsToRepair))
    end
    -- a filter whose fault it repairs is changed, as a repair changes it
    for _, breakdownId in ipairs(idsToRepair) do
        if RMS_Consumables.getFilterOfBreakdown(breakdownId) ~= nil then
            RMS_Consumables.renewFilters(vehicle, breakdownId)
        end
    end
    renewOverhaulFilters(vehicle, systemKeys)
    if systemKeys == nil or systemKeys.fuel then
        RMS_Breakdowns.cleanParticulateFilter(vehicle)
    end
    return idsToRepair
end

---Advances the running service through its step queue
-- @param float dt time of the step (ms)
-- @param boolean? ignoreWorkshopHours true to work outside the opening hours
function RealisticMechanicalSystems:processService(dt, ignoreWorkshopHours)
    local spec = self.spec_RealisticMechanicalSystems
    local states = RealisticMechanicalSystems.STATUS
    local vehicleState = self:getCurrentStatus()

    if vehicleState == states.READY then
        return
    end
    local now = RMS_Thermal.getWorldTimeMS()
    local workTime = dt * getSafeMissionTimeScale()
    if not ignoreWorkshopHours then
        -- the first step begins with the job, not with the round before it
        workTime = math.min(workTime, now - spec.serviceStepTime)
        if not RMS_Main:isWorkshopTypeAlwaysAvailable(spec.workshopType) then
            workTime = RMS_Main.getWorkshopOpenTime(now, workTime)
        end
    end
    if workTime <= 0 then
        return
    end

    spec.pendingProgressElapsedTime = math.min(spec.pendingProgressElapsedTime + workTime, spec.pendingProgressTotalTime)
    spec.serviceStepTime = now

    local serviceType = spec.currentState
    local optionOne = spec.serviceOptionOne
    local optionTwo = spec.serviceOptionTwo

    if serviceType == states.INSPECTION or serviceType == states.MAINTENANCE then
        local steps = #spec.pendingInspectionQueue
        local breakdownsRevealed = false
        if steps > 0 and spec.pendingProgressTotalTime > 0 then
            local targetStep = math.min(steps, math.floor((spec.pendingProgressElapsedTime / spec.pendingProgressTotalTime) * steps))
            while spec.pendingProgressStepIndex < targetStep do
                spec.pendingProgressStepIndex = spec.pendingProgressStepIndex + 1
                local breakdownId = spec.pendingInspectionQueue[spec.pendingProgressStepIndex]
                local breakdown = self:getActiveBreakdowns()[breakdownId]
                if breakdown ~= nil and not breakdown.isVisible then
                    local inspectionDetectionMul = 1.0
                    if serviceType == states.INSPECTION then
                        inspectionDetectionMul = RealisticMechanicalSystems.getInspectionDetectionShare(optionOne,
                            RealisticMechanicalSystems.getBreakdownNeedsDiagnosticTool(breakdownId))
                    elseif not RealisticMechanicalSystems.getMaintenanceChecksBreakdown(breakdownId, breakdown, optionOne, spec.serviceReadsFaultCodes) then
                        inspectionDetectionMul = 0
                    end
                    local chance = RMS_Breakdowns.BreakdownRegistry[breakdownId].stages[breakdown.stage].detectionChance * inspectionDetectionMul
                    if math.random() < chance then
                        if breakdown.isActive or RealisticMechanicalSystems.getInspectionFindsDormant(optionOne) then
                            breakdown.isVisible = true
                            breakdownsRevealed = true
                            table.insert(spec.pendingSelectedBreakdowns, breakdownId)
                        end
                    end
                end
            end
        end
        if breakdownsRevealed then
            RealisticMechanicalSystems.raiseRMSDirty(self, RealisticMechanicalSystems.SYNC_GROUP.BREAKDOWNS)
        end

    elseif serviceType == states.REPAIR then
        local steps = #spec.pendingRepairQueue
        if steps > 0 and spec.pendingProgressTotalTime > 0 then
            local targetStep = math.min(steps, math.floor((spec.pendingProgressElapsedTime / spec.pendingProgressTotalTime) * steps))
            while spec.pendingProgressStepIndex < targetStep do
                spec.pendingProgressStepIndex = spec.pendingProgressStepIndex + 1
                local breakdownId = spec.pendingRepairQueue[spec.pendingProgressStepIndex]
                processPendingRepairStep(self, spec, breakdownId, optionOne, optionTwo)
            end
        end

        self:updateConditionLevel()
    end

    if serviceType == states.MAINTENANCE and spec.pendingProgressTotalTime > 0 then
        local ratio = math.min(math.max(spec.pendingProgressElapsedTime / spec.pendingProgressTotalTime, 0), 1)
        applyPendingServiceClockInterpolation(spec, ratio)

    elseif serviceType == states.OVERHAUL and spec.pendingProgressTotalTime > 0 then
        local ratio = math.min(math.max(spec.pendingProgressElapsedTime / spec.pendingProgressTotalTime, 0), 1)
        applyPendingServiceClockInterpolation(spec, ratio)
        applyPendingOverhaulPartInterpolation(spec, ratio)
        self:updateConditionLevel()
    end

    if getServiceTimeLeft(spec) <= 0 then
        self:completeService()
    end
end

---Tells whether only a diagnostic tool reads a breakdown
-- @param string breakdownId breakdown
-- @return boolean needsTool true when only a tool reads it
function RealisticMechanicalSystems.getBreakdownNeedsDiagnosticTool(breakdownId)
    local operation = RMS_Config.SERVICES.REPAIR_OPERATIONS[breakdownId]
    return operation ~= nil and RMS_Config.SERVICES.INSPECTION_TOOL_CATEGORIES[operation.category] == true
end

---Returns the share of its detection chance a fault keeps under an inspection
-- @param string inspectionType inspection level
-- @param boolean needsTool true when only a diagnostic tool reads the fault
-- @return float share share of the chance
function RealisticMechanicalSystems.getInspectionDetectionShare(inspectionType, needsTool)
    if needsTool and inspectionType == RealisticMechanicalSystems.INSPECTION_TYPES.VISUAL then
        return 0
    end
    return 1
end

---Tells whether an inspection also looks for the dormant faults
-- @param string? inspectionType inspection level
-- @return boolean findsDormant true for a complete inspection
function RealisticMechanicalSystems.getInspectionFindsDormant(inspectionType)
    return inspectionType == RealisticMechanicalSystems.INSPECTION_TYPES.COMPLETE
end

---Tells whether a maintenance looks for a fault: by what it shows on foot, by what its level checks, or by its code
-- @param string breakdownId breakdown
-- @param table breakdown state of the breakdown
-- @param string maintenanceType maintenance level
-- @param boolean readsCodes true when the workshop reads the fault codes
-- @return boolean isChecked true when the maintenance looks for it
function RealisticMechanicalSystems.getMaintenanceChecksBreakdown(breakdownId, breakdown, maintenanceType, readsCodes)
    local R = RealisticMechanicalSystems
    if #R.getBreakdownFieldHints(breakdownId, breakdown) > 0 then
        return true
    elseif R.getBreakdownNeedsDiagnosticTool(breakdownId) then
        return readsCodes
    end
    return table.hasElement(R.SERVICE_CHECKS, breakdownId)
        or maintenanceType == R.MAINTENANCE_TYPES.PREVENTIVE and table.hasElement(R.MAJOR_SERVICE_CHECKS, breakdownId)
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
-- @param string indicatorId telltale
-- @return boolean isFitted true when it carries it
function RealisticMechanicalSystems.getIsTelltaleFitted(vehicle, indicatorId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if indicatorId == "preheat" then
        return spec.isDieselVehicle
    elseif indicatorId == "dpf" then
        return spec.hasParticulateFilter == true
    elseif indicatorId == "tractionBattery" or indicatorId == "limitedPower" then
        return spec.isElectricVehicle
    elseif indicatorId == "fanReversal" then
        return spec.hasReversibleFan
    elseif indicatorId == "gearbox" then
        return RMS_Utils.getHasDashboardScreen(vehicle) and RealisticMechanicalSystems.getIsTelltaleFitted(vehicle, "transmission")
    elseif indicatorId == "pto" then
        return RMS_Utils.getHasDashboardScreen(vehicle) and RMS_Utils.getHasPtoDisplay(vehicle)
    elseif indicatorId == "diffLock" or indicatorId == "frontDrive" then
        return RMS_Utils.getHasDashboardScreen(vehicle) and RMS_Drivetrain.getIsAvailable(vehicle)
            and (indicatorId == "diffLock" or RMS_Drivetrain.getHasCenterDifferential(vehicle))
    elseif indicatorId == "oil" and RMS_Fluids.getCapacity(vehicle, "engineOil") <= 0 then
        return false
    elseif indicatorId == "transmission" then
        if RMS_Drivetrain.getIsRoadVehicleCategory(vehicle) and not spec.isTruck then
            return false
        elseif spec.year >= POWERSHIFT_OIL_LAMP_YEAR and getIsFullPowershift(vehicle) then
            return true
        end
    end
    return TELLTALE_YEARS[indicatorId] <= spec.year
end

---Returns the telltale a fault lights, the warning when the dashboard has no other for it
-- @param table vehicle vehicle
-- @param string indicatorId telltale the fault declares
-- @return string indicatorId telltale it lights
function RealisticMechanicalSystems.getFaultTelltale(vehicle, indicatorId)
    -- the transmission telltale shows its oil temperature alone
    if indicatorId == "transmission"
        or RMS_Breakdowns.FAULT_SYMBOLS[indicatorId] and not RealisticMechanicalSystems.getIsTelltaleFitted(vehicle, indicatorId) then
        return "warning"
    end
    return indicatorId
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
    return vehicle.spec_RealisticMechanicalSystems.transmissionTemperature > RMS_Config.SYSTEMS.TRANSMISSION.OIL_LAMP_TEMP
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
        and RMS_Fluids.getLevel(vehicle, "hydraulicFluid") < RMS_Config.FLUIDS.LEVEL_MIN_MARK
        and RMS_DiagnosticTool.getHasControllers(vehicle)
end

---Tells whether the controllers saw a breakdown: seeing it now, or its code kept in their memory
-- @param table vehicle vehicle
-- @param string breakdownId breakdown
-- @return boolean isSeen true when they saw it
local function getIsSeenByControllers(vehicle, breakdownId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec.seenBreakdowns[breakdownId] then
        return true
    end
    for _, entry in ipairs(RMS_FaultMemory.getEntries(vehicle)) do
        if entry.breakdownId == breakdownId then
            return true
        end
    end
    return false
end

---Tells whether a machine lights a telltale for an unidentified fault
-- @param table vehicle vehicle
-- @return boolean hasWarning true when it lights one
function RealisticMechanicalSystems.getHasUnidentifiedWarning(vehicle)
    for breakdownId, breakdown in pairs(vehicle:getActiveBreakdowns()) do
        local definition = RMS_Breakdowns.BreakdownRegistry[breakdownId]
        if definition.isPartFault and breakdown.isActive and not breakdown.isVisible
            and (definition.seenBy == nil or getIsSeenByControllers(vehicle, breakdownId)) then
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
-- @param string? maintenanceType maintenance level
-- @return boolean renewsFilter true above the standard level
function RealisticMechanicalSystems.getMaintenanceRenewsAirFilter(maintenanceType)
    return maintenanceType ~= RealisticMechanicalSystems.MAINTENANCE_TYPES.STANDARD
end

---Applies the service result, writes the log entry and frees the vehicle
function RealisticMechanicalSystems:completeService()
    local spec = self.spec_RealisticMechanicalSystems
    local states = RealisticMechanicalSystems.STATUS
    local serviceType = spec.currentState
    local optionOne = spec.serviceOptionOne
    local optionTwo = spec.serviceOptionTwo
    local isMobileWorkshop = spec.workshopType == RealisticMechanicalSystems.WORKSHOP.MOBILE
    local selectedBreakdowns = RMS_Utils.shallowCopy(spec.pendingSelectedBreakdowns)

    applyPendingServiceClockInterpolation(spec, 1)
    -- Reset calendars only after a completed renewal
    for key in pairs(spec.pendingServiceClockTarget) do
        spec.serviceCalendar[key] = self.age
    end

    if serviceType == states.MAINTENANCE then
        if optionOne == RealisticMechanicalSystems.MAINTENANCE_TYPES.PREVENTIVE then
            for _, partId in ipairs(RealisticMechanicalSystems.MAJOR_SERVICE_CHECKS) do
                local definition = RMS_Breakdowns.BreakdownRegistry[partId]
                if definition.isApplicable(self) and RMS_Utils.getIsPartWorn(partId, spec.partWear[partId]) then
                    RealisticMechanicalSystems.setFittedPartWear(spec, partId, 0)
                    RealisticMechanicalSystems.markFittedPart(self, partId, optionTwo == RealisticMechanicalSystems.PART_TYPES.OEM
                        and optionTwo or RealisticMechanicalSystems.PART_TYPES.AFTERMARKET)
                    RealisticMechanicalSystems.recordPartWarranty(self, partId, optionTwo,
                        not self:isLeaseMaintenanceCovered(spec.workshopType))
                    RealisticMechanicalSystems.refreshSystemCondition(spec, RMS_Utils.getSystemKey(RealisticMechanicalSystems.SYSTEMS, definition.system))
                end
            end
            self:updateConditionLevel()
        end

        RMS_Consumables.renewFilters(self, nil, optionOne)
        local defectChance = RMS_Config.SERVICES.DEFECTIVE_PART_CHANCES[RMS_Utils.getKeyByValue(RealisticMechanicalSystems.PART_TYPES, optionTwo)]
        if math.random() < defectChance then
            RMS_Consumables.addDefectiveFilter(self, optionOne)
        end
        for index = #selectedBreakdowns, 1, -1 do
            if not self:hasBreakdown(selectedBreakdowns[index]) then
                table.remove(selectedBreakdowns, index)
            end
        end
    end

    if serviceType == states.OVERHAUL then
        applyPendingOverhaulPartInterpolation(spec, 1)
        for partId, wear in pairs(spec.pendingOverhaulPartTarget) do
            fitOverhauledPart(self, spec, partId, wear)
        end
        for systemKey in pairs(spec.systemParts) do
            if getIsSystemRenewedByOverhaul(spec, systemKey) then
                clearSystemWearHistory(spec, systemKey)
            end
        end
        self:updateConditionLevel()
        selectedBreakdowns = finishOverhauledSystems(self, spec, RMS_Utils.getOverhaulSystemKeys(optionOne, optionTwo))
    elseif serviceType == states.REPAIR then
        local repairQueue = spec.pendingRepairQueue
        while spec.pendingProgressStepIndex < #repairQueue do
            spec.pendingProgressStepIndex = spec.pendingProgressStepIndex + 1
            local breakdownId = repairQueue[spec.pendingProgressStepIndex]
            processPendingRepairStep(self, spec, breakdownId, optionOne, optionTwo)
        end
        if spec.serviceReadsFaultCodes and RMS_FaultMemory.hasEntries(self) then
            RMS_FaultMemory.update(self, true)
            RMS_FaultMemory.clearInactive(self, nil)
        end
        local preventive = {}
        for partId in pairs(spec.pendingPreventiveParts) do
            table.insert(preventive, partId)
        end
        table.sort(preventive)
        for _, partId in ipairs(preventive) do
            fitPreventivePart(self, spec, partId, optionTwo, spec.pendingPreventiveParts[partId])
            spec.preventiveParts[partId] = nil
        end

        selectedBreakdowns = RMS_Utils.shallowCopy(spec.pendingSelectedBreakdowns)
        self:updateConditionLevel()
    end

    if serviceType == states.BODYWORK then
        RMS_Bodywork.restorePreview(self, true)
        if optionOne == RMS_Bodywork.FULL and not RMS_Bodywork.applyColors(self, optionTwo) then
            Logging.warning("RMS: Bodywork color application failed for %s; service cancelled", tostring(self.configFileName))
            self:cancelService()
            return
        end
        RMS_Bodywork.clearWear(self)
        if optionOne == RMS_Bodywork.FULL then
            RMS_BodyworkColorEvent.sendToClients(self, optionTwo)
        end
    end
    if serviceType == states.REMAP then
        RMS_EngineRemap.complete(self, optionOne)
    end

    spec.pendingSelectedBreakdowns = selectedBreakdowns
    self:recalculateAndApplyEffects()
    self:addEntryToMaintenanceLog(serviceType, optionOne, optionTwo, spec.pendingServicePrice, true, spec.pendingServiceInvoice)

    local lastEntry = spec.maintenanceLog[#spec.maintenanceLog]
    lastEntry.isVisible = true

    if not isMobileWorkshop and (serviceType == states.MAINTENANCE
        or serviceType == states.REPAIR
        or serviceType == states.OVERHAUL
        or serviceType == states.BODYWORK) then
        self:setDirtAmount(0)
    end

    RMS_Fluids.applyServiceRequirements(self, spec.pendingFluidRequirements)

    if serviceType == states.MAINTENANCE then
        spec.radiatorClogging = 0
        if RealisticMechanicalSystems.getMaintenanceRenewsAirFilter(optionOne) then
            spec.airFilterClogging = 0
            spec.airFilterResidue = 0
        else
            spec.airFilterClogging = spec.airFilterResidue
        end
        RMS_Greasing.greaseAll(self)
    end

    local maintenanceCompletedText = string.format(g_i18n:getText("rms_hud_vehicle_notification"), self:getFullName(),
        string.format(g_i18n:getText("rms_spec_maintenance_complete_notification"), RMS_Utils.formatServiceState(serviceType)))

    if serviceType == states.INSPECTION or serviceType == states.MAINTENANCE then
        local foundCount = 0
        for _, breakdown in pairs(self:getActiveBreakdowns()) do
            foundCount = foundCount + (breakdown.isVisible and 1 or 0)
        end
        if foundCount == 0 then
            maintenanceCompletedText = maintenanceCompletedText .. ". " .. g_i18n:getText("rms_spec_inspection_no_issues_detected_notification")
        else
            maintenanceCompletedText = maintenanceCompletedText .. ". " .. string.format(g_i18n:getText("rms_spec_inspection_issues_detected_notification"), foundCount)
        end
    end

    if self:getOwnerFarmId() == g_currentMission:getFarmId() then
        g_currentMission.hud:addSideNotification({1, 1, 1, 1}, maintenanceCompletedText)
    end

    if g_currentMission:getFarmId() == self.ownerFarmId then
        RMS_SoundManager.playSample(RMS_Main.samples.maintenanceCompleted2D)
    end


    resetPendingServiceProgress(spec)
    spec.serviceOptionOne = nil
    spec.serviceOptionTwo = nil

    RealisticMechanicalSystems.raiseRMSDirty(self, RealisticMechanicalSystems.SYNC_GROUP.STATE
        + RealisticMechanicalSystems.SYNC_GROUP.SERVICE_PROGRESS
        + RealisticMechanicalSystems.SYNC_GROUP.SERVICE_CONTEXT)

    spec.currentState = states.READY
    RMS_VehicleChangeStatusEvent.send(self, maintenanceCompletedText, lastEntry)
end

---Aborts the running service, logging it as not completed
function RealisticMechanicalSystems:cancelService()
    local spec = self.spec_RealisticMechanicalSystems
    local states = RealisticMechanicalSystems.STATUS
    local serviceType = spec.currentState

    if serviceType == states.READY then
        return
    end

    local optionOne = spec.serviceOptionOne
    local optionTwo = spec.serviceOptionTwo
    local selectedBreakdowns = RMS_Utils.shallowCopy(spec.pendingSelectedBreakdowns)

    if serviceType == states.BODYWORK then
        RMS_Bodywork.restorePreview(self, true)
    end
    if serviceType == states.OVERHAUL then
        -- parts fitted so far
        local ratio = spec.pendingProgressTotalTime > 0 and math.clamp(spec.pendingProgressElapsedTime / spec.pendingProgressTotalTime, 0, 1) or 0
        local fitted, finishedKeys = applyPendingOverhaulPartInterpolation(spec, ratio), {}
        for partId in pairs(fitted) do
            fitOverhauledPart(self, spec, partId, spec.pendingOverhaulPartTarget[partId])
        end
        for systemKey, parts in pairs(spec.systemParts) do
            local isFinished = parts[1] ~= nil
            for _, partId in ipairs(parts) do
                isFinished = isFinished and fitted[partId] == true
            end
            if isFinished then
                if getIsSystemRenewedByOverhaul(spec, systemKey) then
                    clearSystemWearHistory(spec, systemKey)
                end
                finishedKeys[systemKey] = true
            end
        end
        self:updateConditionLevel()
        selectedBreakdowns = next(finishedKeys) ~= nil and finishOverhauledSystems(self, spec, finishedKeys) or {}
        -- faults of the replaced parts
        local partFaults = {}
        for partId in pairs(fitted) do
            if spec.activeBreakdowns[partId] ~= nil and RealisticMechanicalSystems.getCanRepairFault(self, partId) then
                table.insert(partFaults, partId)
                table.insert(selectedBreakdowns, partId)
            end
        end
        if #partFaults > 0 then
            self:removeBreakdown(table.unpack(partFaults))
        end
        for _, breakdownId in ipairs(partFaults) do
            if RMS_Consumables.getFilterOfBreakdown(breakdownId) ~= nil then
                RMS_Consumables.renewFilters(self, breakdownId)
            end
        end
        -- oil of the finished systems, paid at the start; the clock revert below keeps its clock fresh
        local finishedSumps, finishedFluids = {}, {}
        for systemKey in pairs(finishedKeys) do
            local circuit = RMS_Fluids.SYSTEM_TO_CIRCUIT[systemKey]
            if circuit ~= nil then
                finishedSumps[RMS_Fluids.getSumpCircuit(self, circuit)] = true
            end
        end
        for _, requirement in ipairs(spec.pendingFluidRequirements) do
            if finishedSumps[requirement.circuit] then
                table.insert(finishedFluids, requirement)
            end
        end
        RMS_Fluids.applyServiceRequirements(self, finishedFluids)
        local _, clockTargets = collectServiceClockTargets(self, finishedFluids)
        for key, target in pairs(clockTargets) do
            spec.pendingServiceClockStart[key] = target
            spec.serviceCalendar[key] = self.age
        end
    end

    -- work cancelled leaves the service clocks as it found them
    for _, clock in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        local start = spec.pendingServiceClockStart[clock.key]
        if start ~= nil then spec[clock.progressKey] = start end
    end
    spec.pendingSelectedBreakdowns = selectedBreakdowns
    self:recalculateAndApplyEffects()
    self:addEntryToMaintenanceLog(serviceType, optionOne, optionTwo, spec.pendingServicePrice, false, spec.pendingServiceInvoice)

    local lastEntry = spec.maintenanceLog[#spec.maintenanceLog]
    lastEntry.isVisible = true

    local cancelText = string.format(g_i18n:getText("rms_hud_vehicle_notification"), self:getFullName(),
        string.format(g_i18n:getText("rms_spec_maintenance_cancelled_notification"), RMS_Utils.formatServiceState(serviceType)))
    if self:getOwnerFarmId() == g_currentMission:getFarmId() then
        g_currentMission.hud:addSideNotification({1, 1, 1, 1}, cancelText)
    end

    RMS_LogEntrySyncEvent.sendToClients(self, lastEntry)

    spec.currentState = states.READY
    resetPendingServiceProgress(spec)
    spec.serviceOptionOne = nil
    spec.serviceOptionTwo = nil

    RealisticMechanicalSystems.raiseRMSDirty(self, RealisticMechanicalSystems.SYNC_GROUP.STATE + RealisticMechanicalSystems.SYNC_GROUP.WEAR
        + RealisticMechanicalSystems.SYNC_GROUP.SERVICE_PROGRESS
        + RealisticMechanicalSystems.SYNC_GROUP.SERVICE_CONTEXT)

    RMS_VehicleChangeStatusEvent.send(self, cancelText)
end

---Returns the work hours of a machine
-- @param table vehicle vehicle
-- @return float hours work hours
local function getRealOperatingHours(vehicle)
    local realHours = vehicle.spec_RealisticMechanicalSystems.realOperatingTime / (60 * 60 * 1000)
    if realHours <= 0 then
        realHours = vehicle:getFormattedOperatingTime()
    end
    return realHours
end
RealisticMechanicalSystems.getRealOperatingHours = getRealOperatingHours

---Returns the wear beyond the normal rate and its share by cause
-- @param table factorStats wear statistics by system
-- @return float? excess wear beyond the normal rate, nil without normal wear
-- @return table causes share by cause alias
local function getWearExcess(factorStats)
    local normal, causes = 0, {}
    for systemKey, weight in pairs(RMS_Config.MACHINE.CONDITION_SHARES) do
        local stats = factorStats[systemKey]
        normal = normal + weight * stats.total
        for alias in pairs(RealisticMechanicalSystems.FACTOR_STATS_KEYS) do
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

---Appends a log entry: options, price and condition snapshot
-- @param string maintenanceType RealisticMechanicalSystems.STATUS of the service
-- @param string? optionOne first option of the service
-- @param string? optionTwo second option of the service
-- @param float? price price, nil to price the service
-- @param boolean? isCompleted false for a service not completed
-- @param table? invoice invoice of the service
function RealisticMechanicalSystems:addEntryToMaintenanceLog(maintenanceType, optionOne, optionTwo, price, isCompleted, invoice)
    local spec = self.spec_RealisticMechanicalSystems
    local entryId = #spec.maintenanceLog + 1
    local env = g_currentMission.environment
    local selectedBreakdowns = RMS_Utils.shallowCopy(spec.pendingSelectedBreakdowns)
    local systemsSnapshot = RMS_Utils.createSystemsSnapshot(spec.systems)
    local realHours = getRealOperatingHours(self)
    local wearExcess, wearCauses = getWearExcess(spec.factorStats)

    local entry = {
        id = entryId,                     
        type = maintenanceType,
        price = price ~= nil and price or self:getServicePrice(maintenanceType, optionOne, optionTwo),
        location = spec.workshopType,
        date = { 
            day = env.currentDayInPeriod, 
            month = env.currentPeriod, 
            year = env.currentYear 
        },

        optionOne = optionOne,
        optionTwo = optionTwo or "NONE",
        isVisible = false,
        isCompleted = isCompleted ~= false,
        invoice = RMS_Utils.deepCopy(invoice),

        conditionData = {
            operatingHours = realHours,
            odometerKilometers = RMS_Utils.getOdometerKilometers(self),
            age = self.age,
            condition = self:getConditionLevel(),
            serviceProgress = self:getServiceProgress(),
            systems = systemsSnapshot,
            partWear = RMS_Utils.shallowCopy(spec.partWear),
            batterySoc = spec.batterySoc,
            activeBreakdowns = RMS_Utils.deepCopy(self:getActiveBreakdowns()),
            selectedBreakdowns = selectedBreakdowns,
            activeEffects = RMS_Utils.shallowCopy(spec.activeEffects),
            wearExcess = wearExcess,
            wearCauses = wearCauses
        }
    }

    table.insert(spec.maintenanceLog, entry)
end


---Tells whether a log entry carries an inspection report
-- @param table entry log entry
-- @return boolean hasReport true when it carries one
function RealisticMechanicalSystems.getIsLogEntryHasReport(entry)
    return (entry.type == RealisticMechanicalSystems.STATUS.INSPECTION
        or entry.type == RealisticMechanicalSystems.STATUS.MAINTENANCE
        or entry.type == RealisticMechanicalSystems.STATUS.OVERHAUL)
        and entry.optionOne ~= RealisticMechanicalSystems.INSPECTION_TYPES.VISUAL
        and entry.optionOne ~= "NONE"
        and entry.isCompleted
end

---Tells whether a log entry holds a complete inspection report
-- @param table entry log entry
-- @return boolean isComplete true for a complete inspection or an overhaul
function RealisticMechanicalSystems.getIsCompleteReport(entry)
    return entry.optionOne == RealisticMechanicalSystems.INSPECTION_TYPES.COMPLETE or entry.type == RealisticMechanicalSystems.STATUS.OVERHAUL
end

local REPORT_VALIDITY_SHARE = 0.5

---Returns the age of a report and whether it no longer holds
-- @param table vehicle vehicle
-- @param table report log entry with a report
-- @return float hours work hours since the report
-- @return boolean isOutdated true when it no longer holds
local function getReportAge(vehicle, report)
    local data = report.conditionData
    local hours = math.max(getRealOperatingHours(vehicle) - data.operatingHours, 0)
    local months = math.huge
    for _, clock in ipairs(vehicle:getServiceClocks()) do
        months = math.min(months, clock.months)
    end
    local isOutdated = hours >= vehicle:getServiceReferenceInterval() * REPORT_VALIDITY_SHARE
        or vehicle.age - data.age >= months * REPORT_VALIDITY_SHARE
    local reported = data.activeBreakdowns
    for id, breakdown in pairs(vehicle:getActiveBreakdowns()) do
        isOutdated = isOutdated or (breakdown.isVisible and not (reported[id] ~= nil and reported[id].isVisible))
    end
    return hours, isOutdated
end

---Returns the report the screens read their figures from
-- @param boolean? forService true to stop at a maintenance, for the service level
-- @return table? report log entry, nil without a report
function RealisticMechanicalSystems:getReferenceReport(forService)
    local log = self.spec_RealisticMechanicalSystems.maintenanceLog
    local newest = nil
    for index = #log, 1, -1 do
        local entry = log[index]
        if RealisticMechanicalSystems.getIsLogEntryHasReport(entry) then
            newest = newest or entry
            if RealisticMechanicalSystems.getIsCompleteReport(entry) then
                local _, isOutdated = getReportAge(self, entry)
                return isOutdated and newest or entry
            elseif forService and entry.type == RealisticMechanicalSystems.STATUS.MAINTENANCE then
                return newest
            end
        end
    end
    return newest
end

---Returns the newest complete report with part wear and its age
-- @return table? report log entry, nil without one
-- @return float? hours work hours since the report
function RealisticMechanicalSystems:getPartsReport()
    local log = self.spec_RealisticMechanicalSystems.maintenanceLog
    for index = #log, 1, -1 do
        local entry = log[index]
        if RealisticMechanicalSystems.getIsLogEntryHasReport(entry) and RealisticMechanicalSystems.getIsCompleteReport(entry)
            and next(entry.conditionData.partWear) ~= nil then
            return entry, (getReportAge(self, entry))
        end
    end
    return nil
end

---Returns the condition the reference report recorded
-- @return float condition condition, 0 without a log, 1 without a report
-- @return boolean? isComplete true from a complete report
function RealisticMechanicalSystems:getLastInspectedCondition()
    if #self.spec_RealisticMechanicalSystems.maintenanceLog == 0 then
        return 0
    end

    local report = RealisticMechanicalSystems.getReferenceReport(self)
    if report ~= nil then
        return report.conditionData.condition, RealisticMechanicalSystems.getIsCompleteReport(report)
    end
    return 1.0
end

---Returns how far the services had run when the reference report was made
-- @return float? progress intervals the most advanced service clock had run, nil without a report
-- @return boolean? isComplete true from a complete report, nil without a report
function RealisticMechanicalSystems:getLastInspectedService()
    local report = RealisticMechanicalSystems.getReferenceReport(self, true)
    if report ~= nil then
        return report.conditionData.serviceProgress, RealisticMechanicalSystems.getIsCompleteReport(report)
    end
    return nil, nil
end

---Tells how old the newest inspection report is, and whether it still holds
-- @return float? hours report age in hour-meter units, nil without report
-- @return boolean isOutdated true when it no longer holds
function RealisticMechanicalSystems:getInspectionReportAge()
    local log = self.spec_RealisticMechanicalSystems.maintenanceLog
    for index = #log, 1, -1 do
        if RealisticMechanicalSystems.getIsLogEntryHasReport(log[index]) then
            return getReportAge(self, log[index])
        end
    end
    return nil, false
end

---Returns the date of the newest maintenance or overhaul carried out
-- @return table? date day, month and year, nil without one
function RealisticMechanicalSystems:getLastMaintenanceDate()
    local STATUS, log = RealisticMechanicalSystems.STATUS, self.spec_RealisticMechanicalSystems.maintenanceLog
    for index = #log, 1, -1 do
        if (log[index].type == STATUS.MAINTENANCE or log[index].type == STATUS.OVERHAUL) and log[index].isCompleted then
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

---Returns the programmed hours of a clock, engine oil by its year
-- @param table vehicle vehicle
-- @param string key key of the clock
-- @return float hours programmed hours
function RealisticMechanicalSystems.getServiceProgramHours(vehicle, key)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if key == "engine" and spec.yearIsKnown then
        for _, step in ipairs(RMS_Config.ENGINE_OIL_HOURS_BY_YEAR) do
            if spec.year < step.before then return step.hours end
        end
    end
    return RMS_Config.SERVICE_PROGRAM[key].hours
end

---Returns the progress past which an overdue clock starts wearing a system it serves
-- @param table clock service clock
-- @return float progress intervals run, the lowest start of wear among its systems
local function getNeglectedProgress(clock)
    local progress = math.huge
    for _, systemKey in ipairs(clock.systems) do
        local knee = RMS_Config.MACHINE.OVERDUE_SERVICE_KNEE[systemKey]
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
    local engineHours = RealisticMechanicalSystems.getServiceProgramHours(self, "engine")
    if spec.serviceClocks ~= nil and spec.serviceClocksCapacities == spec.fluidCapacities and spec.serviceClocksEngineHours == engineHours
        and spec.serviceClocksFilename == self.configFileName then return spec.serviceClocks end
    local referenceHours = RMS_Config.SERVICE_REFERENCE_HOURS
    local clocks, bySump = {}, {}
    for _, definition in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        local limits = RMS_Config.SERVICE_PROGRAM[definition.key]
        local hours = RealisticMechanicalSystems.getServiceProgramHours(self, definition.key)
        for sump in pairs(getServiceClockSumps(self, definition)) do
            local clock = bySump[sump]
            if clock == nil then
                clock = RMS_Utils.shallowCopy(definition)
                clock.intervalFactor = hours / referenceHours
                clock.months = limits.months
                clock.circuits = {sump}
                clock.systems = RMS_Utils.shallowCopy(definition.systems)
                bySump[sump] = clock
                table.insert(clocks, clock)
            else
                clock.intervalFactor = math.min(clock.intervalFactor, hours / referenceHours)
                clock.months = math.min(clock.months, limits.months)
                for _, systemKey in ipairs(definition.systems) do table.insert(clock.systems, systemKey) end
            end
        end
    end
    for _, clock in ipairs(clocks) do
        clock.neglectedProgress = getNeglectedProgress(clock)
        -- a missing calendar date must not reset hourly progress
        if spec.serviceCalendar[clock.key] == nil then spec.serviceCalendar[clock.key] = self.age end
    end
    spec.serviceClocks = clocks
    spec.serviceClocksFilename = self.configFileName
    spec.serviceClocksCapacities = spec.fluidCapacities
    spec.serviceClocksEngineHours = engineHours
    return clocks
end

---Returns the hours a clock ran and its interval, in hour meter units
-- @param table clock service clock
-- @return float used hours run
-- @return float interval interval
function RealisticMechanicalSystems:getServiceClockHours(clock)
    local spec = self.spec_RealisticMechanicalSystems
    local interval = self:getServiceReferenceInterval() * clock.intervalFactor
    return spec[clock.progressKey] * interval, interval
end

---Reads where a clock stands, the furthest of its hours and its months
-- @param table clock service clock
-- @return table reading clock, hours run and interval, months run and limit, progress, overdue, neglected past the wear, months leading
function RealisticMechanicalSystems:readServiceClock(clock)
    local used, interval = self:getServiceClockHours(clock)
    local monthsRun = math.max(self.age - self.spec_RealisticMechanicalSystems.serviceCalendar[clock.key], 0)
    local hourlyShare, calendarShare = used / interval, monthsRun / clock.months
    local progress = math.max(hourlyShare, calendarShare)
    return {clock = clock, used = used, interval = interval, monthsRun = monthsRun, months = clock.months,
        progress = progress, overdue = progress >= 1, isNeglected = progress > clock.neglectedProgress,
        isCalendarLeading = calendarShare > hourlyShare}
end

---Returns how far the most advanced service clock has run
-- @return float progress intervals run, 1 at the due date, 0 without a clock
function RealisticMechanicalSystems:getServiceProgress()
    local progress = 0
    for _, clock in ipairs(self:getServiceClocks()) do
        progress = math.max(progress, self:readServiceClock(clock).progress)
    end
    return progress
end

---Tells whether another clock falls due first, sooner in hours or months and not later in the other
-- @param table reading clock reading
-- @param table other other clock reading
-- @return boolean isDueAfter true when the other falls due first
local function getIsDueAfter(reading, other)
    local hoursLeft, otherHoursLeft = reading.interval - reading.used, other.interval - other.used
    local monthsLeft, otherMonthsLeft = reading.months - reading.monthsRun, other.months - other.monthsRun
    return otherHoursLeft <= hoursLeft and otherMonthsLeft <= monthsLeft
        and (otherHoursLeft < hoursLeft or otherMonthsLeft < monthsLeft)
end

---Returns the next service to recommend: the clock falling due first, the furthest along when hours and months disagree
-- @return table? schedule clock reading and maintenance level, nil without a clock
function RealisticMechanicalSystems:getServiceSchedule()
    local readings, result = {}, nil
    local ranks = {STANDARD = 1, EXTENDED = 2, PREVENTIVE = 3}
    for _, clock in ipairs(self:getServiceClocks()) do
        local reading = self:readServiceClock(clock)
        reading.rank = ranks[clock.maintenanceType]
        table.insert(readings, reading)
    end
    for _, reading in ipairs(readings) do
        local isBeaten = false
        for _, other in ipairs(readings) do
            isBeaten = isBeaten or getIsDueAfter(reading, other)
        end
        if not isBeaten and (result == nil or reading.progress > result.progress + 0.000001
            or (math.abs(reading.progress - result.progress) <= 0.000001 and reading.rank > result.rank)) then
            result = reading
        end
    end
    if result == nil then return nil end
    -- an oil due nearer this service than the next one, in hours or in months, is changed with it
    local lightestHours, lightestMonths = math.huge, math.huge
    for _, reading in ipairs(readings) do
        lightestHours, lightestMonths = math.min(lightestHours, reading.interval), math.min(lightestMonths, reading.months)
    end
    local hoursLimit = math.max(result.interval - result.used, 0) + lightestHours / 2 + 0.000001
    local monthsLimit = math.max(result.months - result.monthsRun, 0) + lightestMonths / 2
    local requiredRank = result.rank
    for _, reading in ipairs(readings) do
        if reading.interval - reading.used <= hoursLimit or reading.months - reading.monthsRun <= monthsLimit then
            requiredRank = math.max(requiredRank, reading.rank)
        end
    end
    result.maintenanceType = RealisticMechanicalSystems.MAINTENANCE_TYPES[({"STANDARD", "EXTENDED", "PREVENTIVE"})[requiredRank]]
    return result
end

---Returns the next service clock, its hours run and interval
-- @return table? clock service clock, nil without one
-- @return float used hours run
-- @return float interval interval
function RealisticMechanicalSystems:getNextServiceClock()
    local schedule = self:getServiceSchedule()
    if schedule == nil then return nil, 0, 0 end
    return schedule.clock, schedule.used, schedule.interval
end

---Returns the hours run and interval of the next service
-- @return float used hours run
-- @return float interval interval
function RealisticMechanicalSystems:getServiceCountdown()
    local _, used, interval = self:getNextServiceClock()
    return used, interval
end

---Returns the maintenance level the next service needs
-- @return string maintenanceType RealisticMechanicalSystems.MAINTENANCE_TYPES
function RealisticMechanicalSystems:getDueMaintenanceType()
    local schedule = self:getServiceSchedule()
    return schedule ~= nil and schedule.maintenanceType or RealisticMechanicalSystems.MAINTENANCE_TYPES.STANDARD
end

---Returns the maintenance levels the machine may take
-- @return table types RealisticMechanicalSystems.MAINTENANCE_TYPES values
function RealisticMechanicalSystems:getMaintenanceTypes()
    local clocks = self:getServiceClocks()
    local minimum = clocks[1] ~= nil and clocks[1].maintenanceType or "STANDARD"
    local result, include = {}, false
    for _, key in ipairs({"STANDARD", "EXTENDED", "PREVENTIVE"}) do
        include = include or key == minimum
        if include then table.insert(result, RealisticMechanicalSystems.MAINTENANCE_TYPES[key]) end
    end
    return result
end

---Returns the hours between two maintenances of a level
-- @param string maintenanceType RealisticMechanicalSystems.MAINTENANCE_TYPES
-- @return float hours interval in the hour meter's units
function RealisticMechanicalSystems:getMaintenanceLevelInterval(maintenanceType)
    local held, programmed = math.huge, math.huge
    for _, definition in ipairs(RealisticMechanicalSystems.SERVICE_CLOCKS) do
        if RealisticMechanicalSystems.MAINTENANCE_TYPES[definition.maintenanceType] == maintenanceType then
            local hours = RealisticMechanicalSystems.getServiceProgramHours(self, definition.key)
            programmed = math.min(programmed, hours)
            if next(getServiceClockSumps(self, definition)) ~= nil then
                held = math.min(held, hours)
            end
        end
    end
    return self:getServiceReferenceInterval() * (held < math.huge and held or programmed)
        / RMS_Config.SERVICE_REFERENCE_HOURS
end

---Reads the clock a maintenance level is the first to change, the furthest along of them
-- @param string maintenanceType RealisticMechanicalSystems.MAINTENANCE_TYPES
-- @return table? reading clock reading, nil without a clock of this level
function RealisticMechanicalSystems:readMaintenanceLevel(maintenanceType)
    local result = nil
    for _, clock in ipairs(self:getServiceClocks()) do
        if RealisticMechanicalSystems.MAINTENANCE_TYPES[clock.maintenanceType] == maintenanceType then
            local reading = self:readServiceClock(clock)
            if result == nil or reading.progress > result.progress then
                result = reading
            end
        end
    end
    return result
end

---Returns the options of the newest service
-- @return string? optionOne first option of the service
-- @return string? optionTwo second option of the service
function RealisticMechanicalSystems:getLastServiceOptions()
    local spec = self.spec_RealisticMechanicalSystems
    if #spec.maintenanceLog == 0 then
        return RealisticMechanicalSystems.INSPECTION_TYPES.STANDARD, "NONE"
    else
        local lastEntry = spec.maintenanceLog[#spec.maintenanceLog]
        return lastEntry.optionOne, lastEntry.optionTwo
    end
end

---Counts the services of one type the log holds as run to their end
-- @param string serviceType RealisticMechanicalSystems.STATUS of the service
-- @return integer count services completed
function RealisticMechanicalSystems:getPerformedServiceCount(serviceType)
    local count = 0
    for _, entry in ipairs(self.spec_RealisticMechanicalSystems.maintenanceLog) do
        if entry.type == serviceType and entry.isCompleted then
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
-- @param string breakdownId breakdown
-- @return boolean isOverdue true when late or neglected
function RealisticMechanicalSystems:getIsWarrantyServiceOverdue(breakdownId)
    local entry = RMS_Breakdowns.BreakdownRegistry[breakdownId]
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
    local system = RMS_Utils.getSystemKey(RealisticMechanicalSystems.SYSTEMS, entry.system)
    for _, clock in ipairs(self:getServiceClocks()) do
        if table.hasElement(clock.systems, system) and self:readServiceClock(clock).isNeglected then
            return true
        end
    end
    return false
end

---Tells whether the warranty repairs one fault or the picked ones
-- @param string? workshopType workshop
-- @param string? breakdownId one fault, nil for the faults picked
-- @return boolean isCovered true when covered
-- @return string reason factory or part when covered, else the faults' shared reason or "expired"
function RealisticMechanicalSystems:isWarrantyRepairCovered(workshopType, breakdownId)
    local R, spec = RealisticMechanicalSystems, self.spec_RealisticMechanicalSystems
    if self.propertyState == VehiclePropertyState.LEASED then return false, "lease" end
    if spec.warrantyVoided then return false, "remapped" end
    local factory = R.getIsWithinWarrantyLimits(self)
    if breakdownId == nil then
        local picked, covered, reason = 0, 0, nil
        for id in pairs(self:getActiveBreakdowns()) do
            if R.getIsPickedForRepair(self, id, R.REPAIR_TYPES.MEDIUM) then
                picked = picked + 1
                local isCovered, faultReason = self:isWarrantyRepairCovered(workshopType, id)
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
        if workshopType == R.WORKSHOP.OWN then return false, "own" end
        return true, "factory"
    end
    local fault = self:getActiveBreakdowns()[breakdownId]
    local expiry = spec.partWarranty[breakdownId]
    local part = expiry ~= nil and self.age < expiry
    if not factory and not part then return false, "expired" end
    if fault ~= nil and fault.warrantyServiceOverdue then return false, "overdue" end
    if fault ~= nil and fault.warrantyAbuse ~= nil then return false, R.WARRANTY_ABUSES[fault.warrantyAbuse] end
    if workshopType == R.WORKSHOP.OWN then return false, "own" end
    return true, part and "part" or "factory"
end

---Records the cover of a fitted part, none for a filter
-- @param table vehicle vehicle
-- @param string partId part
-- @param string? partType RealisticMechanicalSystems.PART_TYPES
-- @param boolean isPaid true when the farm pays the part
-- @param integer? donorHours work hours of the offered donor machine
function RealisticMechanicalSystems.recordPartWarranty(vehicle, partId, partType, isPaid, donorHours)
    local R, spec = RealisticMechanicalSystems, vehicle.spec_RealisticMechanicalSystems
    spec.pickupAirTime[partId] = nil
    if RMS_Consumables.getFilterOfBreakdown(partId) ~= nil then return end
    if partType == R.PART_TYPES.USED and donorHours ~= nil and R.getIsUsedPartGuaranteed(partId, donorHours) then
        if isPaid then spec.usedPartWarranty[partId] = vehicle.age + 3 end
    else
        spec.usedPartWarranty[partId] = nil
    end
    if isPaid then
        local isDealerOriginal = spec.workshopType == R.WORKSHOP.DEALER and partType == R.PART_TYPES.OEM
        spec.partWarranty[partId] = isDealerOriginal and vehicle.age + 12 or nil
    end
end

---Marks a fitted part not new original, out of the warranty
-- @param table vehicle vehicle
-- @param string partId part
-- @param string? partType RealisticMechanicalSystems.PART_TYPES
function RealisticMechanicalSystems.markFittedPart(vehicle, partId, partType)
    local R = RealisticMechanicalSystems
    local abuse = partType == R.PART_TYPES.AFTERMARKET and "aftermarket_part" or partType == R.PART_TYPES.USED and "used_part" or nil
    local isFilter = RMS_Consumables.getFilterOfBreakdown(partId) ~= nil
    local spec = vehicle.spec_RealisticMechanicalSystems
    spec.partAbuse[partId] = not isFilter and R.WARRANTY_ABUSE[abuse] or nil
    if partId == "BATTERY_SULFATION" then
        spec.batterySoc, spec.batteryFlatDays = 1, 0
        spec.batteryAgeStamp = vehicle.age
    end
end

---Draws the donor machine of the used part of a fault, none for a filter or a state
-- @param string breakdownId breakdown
-- @return integer? hours work hours of the donor machine, nil for a filter or a state, which fits no part
function RealisticMechanicalSystems.drawUsedPartDonorHours(breakdownId)
    if RMS_Breakdowns.BreakdownRegistry[breakdownId].isPartFault and RMS_Consumables.getFilterOfBreakdown(breakdownId) == nil then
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
    return RMS_Breakdowns.BreakdownRegistry[partId].system ~= RealisticMechanicalSystems.SYSTEMS.ENGINE
        or donorHours <= RMS_Config.MACHINE.MACHINE_LIFE_HOURS / 2
end

---Tells whether the breaker's cover pays a used part again
-- @param string breakdownId breakdown
-- @param string repairType RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? partType RealisticMechanicalSystems.PART_TYPES
-- @return boolean isCovered true when it pays
function RealisticMechanicalSystems:getIsUsedPartWarrantyCovered(breakdownId, repairType, partType)
    local R = RealisticMechanicalSystems
    if partType ~= R.PART_TYPES.USED or repairType ~= R.REPAIR_TYPES.MEDIUM then return false end
    local fault = self:getActiveBreakdowns()[breakdownId]
    -- the breaker covers its own used part, not one an abuse wore
    if fault ~= nil and fault.warrantyAbuse ~= nil and fault.warrantyAbuse ~= R.WARRANTY_ABUSE.used_part then return false end
    local expiry = self.spec_RealisticMechanicalSystems.usedPartWarranty[breakdownId]
    return expiry ~= nil and self.age < expiry
end

---Sums up the used parts offered for the faults the player repairs
-- @param string repairType RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? workshopType workshop
-- @return integer? minimum lowest donor, game meter hours
-- @return integer? maximum highest donor, game meter hours
-- @return integer count used parts offered
-- @return integer guaranteed used parts with the breaker's cover
function RealisticMechanicalSystems:getUsedPartOfferSummary(repairType, workshopType)
    local minimum, maximum, count, guaranteed = nil, nil, 0, 0
    for id, fault in pairs(self:getActiveBreakdowns()) do
        if fault.usedPartHours ~= nil and RealisticMechanicalSystems.getIsPickedForRepair(self, id, repairType)
            and not self:isWarrantyRepairCovered(workshopType, id) then
            local hours = RealisticMechanicalSystems.getUsedPartMeterHours(fault.usedPartHours)
            minimum, maximum = math.min(minimum or hours, hours), math.max(maximum or hours, hours)
            count = count + 1
            if RealisticMechanicalSystems.getIsUsedPartGuaranteed(id, fault.usedPartHours) then guaranteed = guaranteed + 1 end
        end
    end
    if repairType ~= RealisticMechanicalSystems.REPAIR_TYPES.LOW then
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
    g_vehicleConfigurationManager:addConfigurationType(name, g_i18n:getText("rms_ws_warranty_title"), nil, VehicleConfigurationItem)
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
            local configurations = RMS_Utils.shallowCopy(screen.configurations)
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
-- @param string? workshopType workshop
-- @return boolean isCovered true at the dealer or the mobile workshop
function RealisticMechanicalSystems:isLeaseMaintenanceCovered(workshopType)
    return self.propertyState == VehiclePropertyState.LEASED
        and (workshopType == RealisticMechanicalSystems.WORKSHOP.DEALER or workshopType == RealisticMechanicalSystems.WORKSHOP.MOBILE)
end

---Returns a price in game money, rounded up to ten
-- @param float realPrice price before the conversion to game money
-- @return float price billed price
local function getBilledPrice(realPrice)
    local cents = math.floor(RMS_Utils.getGamePrice(realPrice) * 100 + 0.5)
    return math.ceil(cents / 1000) * 10
end

---Returns the price of labour hours at a workshop
-- @param float hours labour hours
-- @param string workshopType workshop
-- @return float price billed price
local function getLabourPrice(hours, workshopType)
    local share = workshopType == RealisticMechanicalSystems.WORKSHOP.OWN and RMS_Config.WORKSHOPS.OWN_LABOUR_SHARE or 1
    return getBilledPrice(hours * RMS_Config.SERVICES.LABOUR_RATE * share)
end

---Returns the call-out a workshop bills for coming to the farm
-- @param string workshopType workshop
-- @return float price billed price, 0 for a workshop the machine goes to
function RealisticMechanicalSystems.getCallOutPrice(workshopType)
    if workshopType ~= RealisticMechanicalSystems.WORKSHOP.MOBILE then
        return 0
    end
    return getLabourPrice(RMS_Config.SERVICES.MOBILE_CALL_OUT_HOURS, workshopType)
end

---Returns the parts share of a stage, by its way when it has several
-- @param table vehicle vehicle
-- @param string breakdownId breakdown
-- @param integer stage stage of the breakdown
-- @return float share share of the reference value (%)
local function getStagePartsShare(vehicle, breakdownId, stage)
    local share = RMS_Breakdowns.BreakdownRegistry[breakdownId].stages[stage].repairPrice
    if type(share) ~= "table" then
        return share
    end
    local breakdown = vehicle:getActiveBreakdowns()[breakdownId]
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
-- @param string partType RealisticMechanicalSystems.PART_TYPES
-- @return float price billed price
local function getPartsPrice(vehicle, share, partType)
    local C = RMS_Config.SERVICES
    return getBilledPrice(share / 100 * C.REPAIR_REFERENCE_VALUE * getSizeScale(vehicle, C.PARTS_POWER_EXPONENT, "parts")
        * C.PART_PRICE_FACTORS[RMS_Utils.getKeyByValue(RealisticMechanicalSystems.PART_TYPES, partType)])
end

---Returns the parts price of a fault at a stage
-- @param table vehicle vehicle
-- @param string breakdownId breakdown
-- @param integer stage stage of the breakdown
-- @param string partType RealisticMechanicalSystems.PART_TYPES
-- @return float price billed price
local function getBreakdownPartsPrice(vehicle, breakdownId, stage, partType)
    return getPartsPrice(vehicle, getStagePartsShare(vehicle, breakdownId, stage), partType)
end

---Returns the parts and labour price of a fault at a stage
-- @param table vehicle vehicle
-- @param string breakdownId breakdown
-- @param integer stage stage of the breakdown
-- @param string repairType RealisticMechanicalSystems.REPAIR_TYPES
-- @param string partType RealisticMechanicalSystems.PART_TYPES
-- @param string workshopType workshop
-- @return float price billed price
local function getBreakdownLinePrice(vehicle, breakdownId, stage, repairType, partType, workshopType)
    return getBreakdownPartsPrice(vehicle, breakdownId, stage, partType)
        + getLabourPrice(RealisticMechanicalSystems.getRepairLabourHours(vehicle, breakdownId, repairType), workshopType)
end

local NO_ORDER = { carriers = {}, fitted = {}, index = {}, types = {} }

---Returns which fault of an order bills each part, a part several faults break being fitted once
-- @param table vehicle vehicle
-- @param table ids breakdowns of the order, in their order
-- @param string optionOne RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? optionTwo RealisticMechanicalSystems.PART_TYPES
-- @param string? workshopType workshop
-- @return table order carriers (fault by part), fitted (parts set by fault), index (place by fault) and types (repair by fault)
local function getPartCarriers(vehicle, ids, optionOne, optionTwo, workshopType)
    local R, spec = RealisticMechanicalSystems, vehicle.spec_RealisticMechanicalSystems
    local isWithinFactoryWarranty = R.getIsWithinWarrantyLimits(vehicle)
    local carriers, ranks, replaced, fitted, index, types = {}, {}, {}, {}, {}, {}
    for position, id in ipairs(ids) do
        types[id] = R.getFaultRepairOptions(vehicle, id, optionOne, optionTwo, workshopType)
        replaced[id] = types[id] ~= R.REPAIR_TYPES.LOW
        fitted[id], index[id] = {}, position
    end
    -- a broken part left out of the order waits for its own repair, which bills it
    for id in pairs(spec.activeBreakdowns) do
        if not replaced[id] then
            carriers[id], ranks[id] = id, math.huge
        end
    end
    for _, id in ipairs(ids) do
        if replaced[id] then
            local isFactoryCovered = isWithinFactoryWarranty and vehicle:isWarrantyRepairCovered(workshopType, id)
            local stage = RMS_Breakdowns.BreakdownRegistry[id].stages[spec.activeBreakdowns[id].stage]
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
-- @param string breakdownId fault that fits the kit
-- @param table group kit fitted
-- @param string carrierId fault that owns the part
-- @return boolean isFittedWithKit true when the kit bills the part, false when the part's own fault bills it
local function getIsFittedWithKit(order, breakdownId, group, carrierId)
    local R = RealisticMechanicalSystems
    local carrierGroup = R.getRenewalGroup(carrierId)
    return order.index[carrierId] ~= nil and order.index[carrierId] > order.index[breakdownId]
        and order.types[carrierId] == R.REPAIR_TYPES.HIGH and carrierGroup ~= nil
        and (carrierGroup == group or table.hasElement(group.parts, carrierGroup.parts[1]))
end

---Tells whether a fault pays a part another fault of the order owns: both fit the same kit, the first one pays it
-- @param table order order of the repair
-- @param string breakdownId fault priced
-- @param string carrierId fault that owns the part
-- @return boolean isPaying true when the fault priced pays it
local function getIsPayingSharedKit(order, breakdownId, carrierId)
    local carriers, fitted, index = order.carriers, order.fitted, order.index
    return carriers[breakdownId] == breakdownId and carriers[carrierId] == carrierId and fitted[carrierId] ~= nil
        and fitted[carrierId][breakdownId] == true and index[breakdownId] < index[carrierId]
end

---Returns the parts a repair fits, split in the fault's own, its kit and the worn ones
-- @param string breakdownId breakdown
-- @param integer stage stage of the breakdown
-- @param table added parts its repair replaces beyond the fault's own part, as the quote lists them
-- @return table own the fault's part and those its stage broke
-- @return table kit parts of its rebuild kit
-- @return table worn other worn parts
local function getAddedParts(breakdownId, stage, added)
    local renews = RMS_Breakdowns.BreakdownRegistry[breakdownId].stages[stage].renews or {}
    local group = RealisticMechanicalSystems.getRenewalGroup(breakdownId)
    local own, kit, worn = { breakdownId }, {}, {}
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
-- @param string breakdownId breakdown
-- @param integer stage stage of the breakdown
-- @param string repairType RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? partType RealisticMechanicalSystems.PART_TYPES
-- @param string workshopType workshop
-- @param table added parts its repair replaces beyond its own, as the quote lists them
-- @param table rebuilt kits an earlier fault of the order already paid
-- @param table order order of the repair, from getPartCarriers
-- @return table costs labourHours, labour, parts, kit, worn, others, ownParts, kitParts, wornParts, partType, repairType
local function getBreakdownCosts(vehicle, breakdownId, stage, repairType, partType, workshopType, added, rebuilt, order)
    local R = RealisticMechanicalSystems
    local hours = R.getRepairLabourHours(vehicle, breakdownId, repairType)
    local share = getStagePartsShare(vehicle, breakdownId, stage)
    local carriers = order.carriers
    ---Tells whether another fault of the order pays a part
    -- @param string partId part
    -- @return boolean isPaidElsewhere true when another fault pays it
    local function getIsPaidElsewhere(partId)
        local carrier = carriers[partId]
        return carrier ~= nil and carrier ~= breakdownId and not getIsPayingSharedKit(order, breakdownId, carrier)
    end
    -- the parts its stage fits besides its own, those another part's cover leaves to pay
    local spec = vehicle.spec_RealisticMechanicalSystems
    local ownShare, othersShare, uncoveredShare = getStagePartsShare(vehicle, breakdownId, 1), 0, 0
    -- a quick fix fits no part
    if repairType ~= R.REPAIR_TYPES.LOW then
        for _, partId in ipairs(RMS_Breakdowns.BreakdownRegistry[breakdownId].stages[stage].renews or {}) do
            if spec.partWear[partId] ~= nil and not getIsPaidElsewhere(partId) then
                local expiry = spec.partWarranty[partId]
                othersShare = othersShare + getStagePartsShare(vehicle, partId, 1)
                if expiry == nil or vehicle.age >= expiry then
                    uncoveredShare = uncoveredShare + getStagePartsShare(vehicle, partId, 1)
                end
            end
        end
        for _, partId in ipairs({ breakdownId, unpack(RMS_Breakdowns.BreakdownRegistry[breakdownId].stages[stage].renews or {}) }) do
            if getIsPaidElsewhere(partId) then
                share = math.max(share - getStagePartsShare(vehicle, partId, 1), 0)
            end
        end
    end
    local costs = { labourHours = hours, labour = getLabourPrice(hours, workshopType), kit = 0, worn = 0, partType = partType,
        repairType = repairType }
    costs.ownParts, costs.kitParts, costs.wornParts = getAddedParts(breakdownId, stage, added)
    -- a quick fix fits no part
    if repairType == R.REPAIR_TYPES.LOW then
        costs.parts, costs.others = 0, 0
        return costs
    end
    -- the stage price shared out between its parts, as their own prices weigh
    local fittedShare = ownShare + othersShare
    costs.others = getPartsPrice(vehicle, fittedShare > 0 and share * uncoveredShare / fittedShare or 0, partType)
    if repairType ~= R.REPAIR_TYPES.HIGH then
        costs.parts = getPartsPrice(vehicle, share, partType)
        return costs
    end
    -- a kit an earlier fault paid only adds what this stage broke beyond it
    local group = R.getRenewalGroup(breakdownId)
    local kitShare = group ~= nil and group.price or 0
    local partsShare = rebuilt[group] and math.max(share - kitShare, 0) or share
    costs.parts = getPartsPrice(vehicle, partsShare, partType)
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
            if not paidInKit[partId] and getIsPaidElsewhere(partId) and not getIsFittedWithKit(order, breakdownId, group, carriers[partId]) then
                kitShare = kitShare - getStagePartsShare(vehicle, partId, 1)
            end
        end
        costs.kit = getPartsPrice(vehicle, math.max(kitShare - share, 0), partType)
    end
    local wornShare = 0
    for _, partId in ipairs(costs.wornParts) do
        wornShare = wornShare + getStagePartsShare(vehicle, partId, 1)
    end
    costs.worn = getPartsPrice(vehicle, wornShare, partType)
    return costs
end

---Returns what the farm pays of a fault's costs, after any warranty
-- @param table vehicle vehicle
-- @param string breakdownId breakdown
-- @param table costs costs of the fault
-- @param string repairType RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? partType RealisticMechanicalSystems.PART_TYPES
-- @param string workshopType workshop
-- @return float price price paid
local function getPaidPrice(vehicle, breakdownId, costs, repairType, partType, workshopType)
    local R = RealisticMechanicalSystems
    if R.getIsUsedPartWarrantyCovered(vehicle, breakdownId, repairType, partType) then
        return costs.labour + costs.others
    end
    if vehicle:isWarrantyRepairCovered(workshopType, breakdownId) then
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
    local addonFault = vehicle:getActiveBreakdowns().CVT_ADDON_MALFUNCTION
    for partId in pairs(remaining) do
        share = share + getStagePartsShare(vehicle, partId, partId == "CVT_ADDON_MALFUNCTION" and addonFault.stage or 1)
    end
    return share
end

---Returns the price lines of an overhaul, one by system chosen
-- @param string optionOne RealisticMechanicalSystems.OVERHAUL_TYPES
-- @param string? optionTwo names of the systems chosen, joined by commas
-- @param string? workshopType workshop
-- @return table lines system (nil for the whole machine), price, parts, labour and hours of each line
function RealisticMechanicalSystems:getOverhaulPriceLines(optionOne, optionTwo, workshopType)
    local R = RealisticMechanicalSystems
    local scopes = {}
    if optionOne == R.OVERHAUL_TYPES.PARTIAL then
        for _, systemName in ipairs(RMS_Utils.getOverhaulSystemNames(optionTwo)) do
            table.insert(scopes, { system = systemName, keys = { [RMS_Utils.getSystemKey(R.SYSTEMS, systemName)] = true } })
        end
    else
        table.insert(scopes, {})
    end
    local lines, total = {}, 0
    for _, scope in ipairs(scopes) do
        local share = getOverhaulPartsShare(self, scope.keys)
        if share > 0 then
            local hours = R.getServiceWorkHours(self, R.STATUS.OVERHAUL, optionOne, scope.system)
            local line = { system = scope.system, hours = hours, parts = getPartsPrice(self, share, R.PART_TYPES.OEM),
                labour = getLabourPrice(hours, workshopType) }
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

---Returns the price of a service
-- @param string? maintenanceType RealisticMechanicalSystems.STATUS of the service, nil for the running one
-- @param string? optionOne first option of the service
-- @param string? optionTwo second option of the service
-- @param string? workshopTypeOverride workshop, nil for the vehicle's
-- @param boolean? allBreakdowns true to price every fault the workshop can repair, the preventive parts left out
-- @return float price price
function RealisticMechanicalSystems:getServicePrice(maintenanceType, optionOne, optionTwo, workshopTypeOverride, allBreakdowns)
    if not maintenanceType then
        maintenanceType = self.spec_RealisticMechanicalSystems.currentState
    end
    if maintenanceType == RealisticMechanicalSystems.STATUS.BODYWORK then
        return RMS_Bodywork.getPrice(self, optionOne or self.spec_RealisticMechanicalSystems.serviceOptionOne,
            workshopTypeOverride or self.spec_RealisticMechanicalSystems.workshopType) or 0
    end
    if maintenanceType == RealisticMechanicalSystems.STATUS.REMAP then
        return RMS_EngineRemap.getPrice(self, optionOne or self.spec_RealisticMechanicalSystems.serviceOptionOne)
    end
    local spec = self.spec_RealisticMechanicalSystems

    if maintenanceType == RealisticMechanicalSystems.STATUS.READY then
        return 0
    end

    local workshopType = workshopTypeOverride or spec.workshopType

    if maintenanceType == RealisticMechanicalSystems.STATUS.INSPECTION then
        return getLabourPrice(RealisticMechanicalSystems.getServiceWorkHours(self, maintenanceType, optionOne), workshopType)
            + RealisticMechanicalSystems.getCallOutPrice(workshopType)

    elseif maintenanceType == RealisticMechanicalSystems.STATUS.MAINTENANCE then
        local maintenancePrice = 0
        for _, line in ipairs(self:getMaintenancePriceLines(optionOne, optionTwo, workshopType)) do
            maintenancePrice = maintenancePrice + line.price
        end
        return maintenancePrice

    elseif maintenanceType == RealisticMechanicalSystems.STATUS.OVERHAUL then
        local overhaulPrice = 0
        for _, line in ipairs(self:getOverhaulPriceLines(optionOne, optionTwo, workshopType)) do
            overhaulPrice = overhaulPrice + line.price
        end
        return overhaulPrice
    
    elseif maintenanceType == RealisticMechanicalSystems.STATUS.REPAIR then
        local repairPrice = 0
        for _, line in ipairs(self:getRepairPriceLines(optionOne, optionTwo, workshopType, allBreakdowns)) do
            repairPrice = repairPrice + line.price
        end
        return repairPrice + RealisticMechanicalSystems.getCallOutPrice(workshopType)
    end
    return 0
end

---Returns the labour, the call-out and the filters of a maintenance
-- @param string? optionOne maintenance level
-- @param string? optionTwo RealisticMechanicalSystems.PART_TYPES
-- @param string? workshopTypeOverride workshop, nil for the vehicle's
-- @param boolean? isFullPrice true to price what a lease pays
-- @return table lines kind and price of each line
function RealisticMechanicalSystems:getMaintenancePriceLines(optionOne, optionTwo, workshopTypeOverride, isFullPrice)
    local C = RMS_Config.SERVICES
    local key = RMS_Utils.getKeyByValue(RealisticMechanicalSystems.MAINTENANCE_TYPES, optionOne)
    local partKey = RMS_Utils.getKeyByValue(RealisticMechanicalSystems.PART_TYPES, optionTwo)
    local workshopType = workshopTypeOverride or self.spec_RealisticMechanicalSystems.workshopType
    local billedShare = (not isFullPrice and self:isLeaseMaintenanceCovered(workshopType)) and 0 or 1
    local lines = {}
    if workshopType ~= RealisticMechanicalSystems.WORKSHOP.OWN then
        table.insert(lines, { kind = "labour", price = billedShare * getLabourPrice(
            RealisticMechanicalSystems.getServiceWorkHours(self, RealisticMechanicalSystems.STATUS.MAINTENANCE, optionOne), workshopType) })
    end
    local callOut = RealisticMechanicalSystems.getCallOutPrice(workshopType)
    if callOut > 0 then
        table.insert(lines, { kind = "callOut", price = billedShare * callOut })
    end
    table.insert(lines, { kind = "filters", price = billedShare * getBilledPrice(C.MAINTENANCE_FILTER_PRICES[key]
        * getSizeScale(self, C.PARTS_POWER_EXPONENT, "filters") * C.PART_PRICE_FACTORS[partKey]) })
    for _, partId in ipairs(getRenewedParts(self, optionOne)) do
        table.insert(lines, { kind = "repair", key = partId, price = billedShare * getBreakdownPartsPrice(self, partId, 1, optionTwo) })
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
-- @param string optionOne RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? optionTwo RealisticMechanicalSystems.PART_TYPES
-- @param string workshopType workshop
local function shareJointLabour(vehicle, lines, ids, optionOne, optionTwo, workshopType)
    local jobs = getRepairJobs(vehicle, ids, optionOne, optionTwo, workshopType, false)
    local coveredJobs, covered, uncovered, preventive = {}, {}, {}, {}
    for _, line in ipairs(lines) do
        if line.isPreventive then
            table.insert(preventive, line)
        elseif line.warranty and line.warrantyReason ~= "used" then
            coveredJobs[line.breakdownId] = jobs[line.breakdownId]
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
            jobs[line.breakdownId] = RealisticMechanicalSystems.REPAIR_TYPES.MEDIUM
        end
        spreadLabourHours(preventive, getJointLabourHours(vehicle, jobs) - faultHours)
    end
end

---Returns the price of each breakdown a repair puts right
-- @param string optionOne RealisticMechanicalSystems.REPAIR_TYPES
-- @param string? optionTwo RealisticMechanicalSystems.PART_TYPES
-- @param string? workshopTypeOverride workshop, nil for the vehicle's
-- @param boolean? allBreakdowns true to price every fault the workshop can repair, the preventive parts left out
-- @return table lines costs of each repaired breakdown sorted by id, then of the preventive parts
function RealisticMechanicalSystems:getRepairPriceLines(optionOne, optionTwo, workshopTypeOverride, allBreakdowns)
    local R = RealisticMechanicalSystems
    local workshopType = workshopTypeOverride or self.spec_RealisticMechanicalSystems.workshopType
    local ids = R.getRepairQueue(self, optionOne, workshopType, allBreakdowns)
    local order = getPartCarriers(self, ids, optionOne, optionTwo, workshopType)
    local replaced, rebuilt, lines = R.getRepairReplacedParts(self, optionOne, optionTwo, workshopType, allBreakdowns), {}, {}
    for _, id in ipairs(ids) do
        local repairType, partType = R.getFaultRepairOptions(self, id, optionOne, optionTwo, workshopType)
        local isCovered, reason = self:isWarrantyRepairCovered(workshopType, id)
        if R.getIsUsedPartWarrantyCovered(self, id, repairType, partType) then
            isCovered, reason = true, "used"
        end
        local costs = getBreakdownCosts(self, id, self:getActiveBreakdowns()[id].stage, repairType, partType, workshopType,
            replaced[id], rebuilt, order)
        costs.breakdownId, costs.warranty, costs.warrantyReason = id, isCovered, reason
        table.insert(lines, costs)
    end
    if optionOne ~= R.REPAIR_TYPES.LOW and not allBreakdowns then
        local fitted = {}
        for _, parts in pairs(replaced) do
            for _, partId in ipairs(parts) do
                fitted[partId] = true
            end
        end
        for _, id in ipairs(R.getPreventiveParts(self)) do
            if not fitted[id] then
                local costs = getBreakdownCosts(self, id, 1, R.REPAIR_TYPES.MEDIUM, optionTwo, workshopType, {}, {}, NO_ORDER)
                costs.breakdownId, costs.isPreventive, costs.warranty = id, true, false
                table.insert(lines, costs)
            end
        end
    end

    shareJointLabour(self, lines, ids, optionOne, optionTwo, workshopType)
    for _, costs in ipairs(lines) do
        costs.labour = getLabourPrice(costs.labourHours, workshopType)
        if costs.isPreventive then
            costs.gross = costs.labour + costs.parts
            costs.price = costs.gross
        else
            costs.gross = costs.labour + costs.parts + costs.kit + costs.worn
            costs.price = getPaidPrice(self, costs.breakdownId, costs, costs.repairType, costs.partType, workshopType)
        end
    end
    return lines
end

---Returns the price of repairing one breakdown at a stage with a part type
-- @param string breakdownId breakdown
-- @param integer breakdownStage stage of the breakdown
-- @param string? partType RealisticMechanicalSystems.PART_TYPES
-- @param string? workshopTypeOverride workshop, nil for the vehicle's
-- @param string? repairType RealisticMechanicalSystems.REPAIR_TYPES, a replacement when nil
-- @return float price price paid
function RealisticMechanicalSystems:getBreakdownRepairPrice(breakdownId, breakdownStage, partType, workshopTypeOverride, repairType)
    local workshopType = workshopTypeOverride or self.spec_RealisticMechanicalSystems.workshopType
    repairType = repairType or RealisticMechanicalSystems.REPAIR_TYPES.MEDIUM
    local added = RealisticMechanicalSystems.getRepairFittedParts(self, breakdownId, breakdownStage, repairType,
        self.spec_RealisticMechanicalSystems.partWear, function(partId) return self:getActiveBreakdowns()[partId] ~= nil end)
    table.remove(added, 1)
    local costs = getBreakdownCosts(self, breakdownId, breakdownStage, repairType, partType, workshopType, added, {}, NO_ORDER)
    return getPaidPrice(self, breakdownId, costs, repairType, partType, workshopType)
end

---Returns the dealer price of a new original part fitted
-- @param string partId part
-- @return float price price
function RealisticMechanicalSystems:getPartReplacementPrice(partId)
    return getBreakdownLinePrice(self, partId, 1, RealisticMechanicalSystems.REPAIR_TYPES.MEDIUM, RealisticMechanicalSystems.PART_TYPES.OEM,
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

---Returns the calendar duration of a service, the workshop hours counted
-- @param string? maintenanceType RealisticMechanicalSystems.STATUS of the service, nil for the running one
-- @param string? optionOne first option of the service
-- @param string? optionTwo second option of the service
-- @param string? workshopTypeOverride workshop, nil for the vehicle's
-- @return float duration hours the service takes on the clock
function RealisticMechanicalSystems:getServiceDuration(maintenanceType, optionOne, optionTwo, workshopTypeOverride)
    local spec = self.spec_RealisticMechanicalSystems
    local workshopType = workshopTypeOverride or spec.workshopType

    if not maintenanceType then maintenanceType = spec.currentState end

    if maintenanceType == RealisticMechanicalSystems.STATUS.READY then
        return 0
    end

    local workDurationHours = 0

    if spec.currentState ~= RealisticMechanicalSystems.STATUS.READY then
        workDurationHours = getServiceTimeLeft(spec) / 3600000
    else
        local totalDurationMs = getServiceWorkDurationMs(self, maintenanceType, optionOne, optionTwo, workshopType)
        workDurationHours = totalDurationMs / 3600000
    end

    if workDurationHours <= 0 then
        return 0
    end

    local totalElapsedHours

    if RMS_Main:isWorkshopTypeAlwaysAvailable(workshopType) then
        totalElapsedHours = workDurationHours
    else
        local WORKSHOP_HOURS = RMS_Config.WORKSHOPS
        local currentHour = (getServiceCountStart(spec) / 3600000) % 24

        totalElapsedHours = 0
        local timeRemaining = workDurationHours

        local workStartTimeToday = math.max(currentHour, WORKSHOP_HOURS.OPENING_HOUR)

        if workStartTimeToday >= WORKSHOP_HOURS.CLOSING_HOUR then
            local hoursUntilNextOpen = (24 - currentHour) + WORKSHOP_HOURS.OPENING_HOUR
            totalElapsedHours = totalElapsedHours + hoursUntilNextOpen
            currentHour = WORKSHOP_HOURS.OPENING_HOUR
        elseif currentHour < WORKSHOP_HOURS.OPENING_HOUR then
            local hoursUntilOpen = WORKSHOP_HOURS.OPENING_HOUR - currentHour
            totalElapsedHours = totalElapsedHours + hoursUntilOpen
            currentHour = WORKSHOP_HOURS.OPENING_HOUR
        end

        while timeRemaining > 0 do
            local remainingWorkHoursToday = WORKSHOP_HOURS.CLOSING_HOUR - currentHour

            if timeRemaining <= remainingWorkHoursToday then
                totalElapsedHours = totalElapsedHours + timeRemaining
                timeRemaining = 0
            else
                totalElapsedHours = totalElapsedHours + remainingWorkHoursToday
                timeRemaining = timeRemaining - remainingWorkHoursToday

                local overnightBreak = (24 - WORKSHOP_HOURS.CLOSING_HOUR) + WORKSHOP_HOURS.OPENING_HOUR
                totalElapsedHours = totalElapsedHours + overnightBreak

                currentHour = WORKSHOP_HOURS.OPENING_HOUR
            end
        end
    end

    return totalElapsedHours
end

---Returns the in game time a service would finish at
-- @param string? maintenanceType RealisticMechanicalSystems.STATUS of the service, nil for the running one
-- @param string? optionOne first option of the service, nil for the newest service's
-- @param string? optionTwo second option of the service, nil for the newest service's
-- @param string? workshopTypeOverride workshop, nil for the vehicle's
-- @return float finishTime hour of the day the service ends
-- @return integer? days days from today, nil for a ready vehicle
function RealisticMechanicalSystems:getServiceFinishTime(maintenanceType, optionOne, optionTwo, workshopTypeOverride)
    local spec = self.spec_RealisticMechanicalSystems

    if not maintenanceType then maintenanceType = spec.currentState end
    local savedOptionOne, savedOptionTwo = self:getLastServiceOptions()
    if optionOne == nil then optionOne = savedOptionOne end
    if optionTwo == nil then optionTwo = savedOptionTwo end

    if maintenanceType == RealisticMechanicalSystems.STATUS.READY then
        return 0
    end

    local totalCalendarDuration = RealisticMechanicalSystems.getServiceDuration(self, maintenanceType, optionOne, optionTwo, workshopTypeOverride)

    if totalCalendarDuration <= 0 then
        local currentTime = (g_currentMission.environment.dayTime / 3600000) % 24
        return currentTime, 0
    end

    local finish = getServiceCountStart(spec) / 3600000 + totalCalendarDuration
    return finish % 24, math.floor(finish / 24) - g_currentMission.environment.currentMonotonicDay
end
