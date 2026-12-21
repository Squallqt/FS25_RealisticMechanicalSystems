-- Copyright © 2026 Squallqt. All rights reserved.

---Breakdown occurrence and progression

local logDebug = RMS_Utils.createLogger("[RMS_SPEC]")

local RAMP_STEPS = 20

---Tells whether the local player sits in a machine or in what it carries
-- @param table rootVehicle root vehicle
-- @return boolean isAboard true when the player does
local function getIsLocalPlayerAboard(rootVehicle)
    for _, vehicle in ipairs(rootVehicle:getChildVehicles()) do
        if vehicle.spec_enterable ~= nil and vehicle:getIsEntered() then
            return true
        end
    end
    return false
end

---Applies a change of the breakdowns and sends them to the players
-- @param table vehicle vehicle
local function applyFaultChange(vehicle)
    vehicle:updateFaultEffects()
    RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.BREAKDOWNS)
end

---Returns the effect a worn part gives at a wear
-- @param table symptom worn part symptom
-- @param float wear wear of the part
-- @return float value value of the effect
local function getWornPartEffect(symptom, wear)
    local start = symptom.rampStart or RMS_Config.MACHINE.WORN_PART_RAMP_START
    local exponent = symptom.exponent
    wear = math.min(wear, 0.999)
    return symptom.amplitude * math.max(0, (wear ^ exponent - start ^ exponent) / (1 - start ^ exponent))
end

---Returns the parts carrying a symptom, nil when its system is disabled
-- @param table spec RMS specialization of the vehicle
-- @param table symptom worn part symptom
-- @return table? carriers parts carrying it
local function getSymptomCarriers(spec, symptom)
    local carriers = symptom.combustion
    if spec.isElectricMachine then
        carriers = symptom.electric
    end
    if carriers == nil then
        return nil
    end
    return spec.systems[string.lower(symptom.system)].enabled and carriers or nil
end

---Returns the symptom a part carries for an effect, nil without one
-- @param table spec RMS specialization of the vehicle
-- @param string partId part
-- @param string effectKey effect
-- @return table? symptom worn part symptom
local function getCarriedSymptom(spec, partId, effectKey)
    for _, symptom in ipairs(RMS_Config.MACHINE.WORN_PART_SYMPTOMS) do
        if symptom.effect == effectKey then
            local carriers = getSymptomCarriers(spec, symptom)
            if carriers ~= nil then
                for _, carrierId in ipairs(carriers) do
                    if carrierId == partId then
                        return symptom
                    end
                end
            end
            return nil
        end
    end
    return nil
end

---Returns the effects of the worn parts
-- @param table vehicle vehicle
-- @return table effects effect values by id
local function getWornPartEffects(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local effects = {}
    for _, symptom in ipairs(RMS_Config.MACHINE.WORN_PART_SYMPTOMS) do
        local carriers = getSymptomCarriers(spec, symptom)
        if carriers ~= nil then
            local wear = 0
            for _, partId in ipairs(carriers) do
                if spec.partWear[partId] ~= nil and not vehicle:getHasMachineFault(partId) then
                    wear = math.max(wear, spec.partWear[partId])
                end
            end
            local value = getWornPartEffect(symptom, wear)
            if value ~= 0 then
                table.insert(effects, { id = symptom.effect, value = value, aggregation = symptom.aggregation,
                    share = value / symptom.amplitude })
            end
        end
    end
    return effects
end

---Draws the failure of a part from the wear it took since the last draw
-- @param table vehicle vehicle
-- @param string partId part
function RealisticMechanicalSystems.drawPartFailure(vehicle, partId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local wear = spec.partWear[partId]
    local drawnWear = math.min(spec.partDrawnWear[partId] or wear, wear)
    if wear > drawnWear and not vehicle:getHasMachineFault(partId)
        and math.random() < RMS_Utils.getPartFailureChance(partId, drawnWear, wear) then
        vehicle:addMachineFault(partId)
        logDebug(string.format("Part [%s] failed at wear %.3f", partId, wear))
    end
    spec.partDrawnWear[partId] = wear
end

---Draws the failure of every part, the battery aside: it fails on its own clock
function RealisticMechanicalSystems:drawPartFailures()
    for _, parts in pairs(self.spec_RealisticMechanicalSystems.systemParts) do
        for _, partId in ipairs(parts) do
            if partId ~= "BATTERY_PLATE_SULFATE" then
                RealisticMechanicalSystems.drawPartFailure(self, partId)
            end
        end
    end
end

---Keeps what the warranty asks about a breakdown on the day it shows
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param table fault state of the breakdown
local function recordWarrantyState(vehicle, faultId, fault)
    fault.warrantyServiceOverdue = vehicle:getIsWarrantyServiceOverdue(faultId)
    fault.warrantyAbuse = vehicle.spec_RealisticMechanicalSystems.partAbuse[faultId]
end

---Adds a breakdown, unless the machine has it already or is lent for a contract
-- @param string faultId breakdown
-- @param integer? stage stage, the first when nil
-- @param table? state fields that differ from those of a breakdown just begun
function RealisticMechanicalSystems:addMachineFault(faultId, stage, state)
    if self:getHasMachineFault(faultId) or RealisticMechanicalSystems.isMissionVehicle(self) then
        return
    end
    state = state or {}

    local definition = RMS_Breakdowns.DEFINITIONS[faultId]
    local isPutOff = state.isActive == false
    local fault = {
        stage = math.clamp(stage or 1, 1, #definition.stages),
        stageTime = state.stageTime or 0,
        isActive = not isPutOff,
        resumeDelay = isPutOff and RealisticMechanicalSystems.drawWorkDelay(RMS_Config.MACHINE.DEFECTIVE_PART_HOURS) or 0,
        isVisible = state.isVisible == true,
        isPickedForRepair = state.isPickedForRepair ~= false,
        source = state.source or RealisticMechanicalSystems.FAULT_ORIGINS.RANDOM,
        branch = 0,
        effectTargetIndex = 0
    }
    if self.isServer then
        fault.usedPartHours = RealisticMechanicalSystems.drawUsedPartDonorHours(faultId)
    end
    if not isPutOff then
        recordWarrantyState(self, faultId, fault)
    end
    if definition.branches ~= nil then
        fault.branch = state.branch or math.random(definition.branches)
    end

    self.spec_RealisticMechanicalSystems.machineFaults[faultId] = fault
    applyFaultChange(self)
end

---Puts a breakdown off for a while, as a makeshift repair does
-- @param string faultId breakdown
-- @param float delay work before it acts again (ms)
function RealisticMechanicalSystems:pauseMachineFault(faultId, delay)
    local fault = self:getMachineFaults()[faultId]
    fault.isActive = false
    fault.resumeDelay = delay
    fault.source = RealisticMechanicalSystems.FAULT_ORIGINS.MAKESHIFT
    applyFaultChange(self)
end

---Removes breakdowns
-- @param table? faultIds breakdowns, every one when nil
function RealisticMechanicalSystems:removeMachineFaults(faultIds)
    local faults = self:getMachineFaults()
    if faultIds == nil then
        faultIds = {}
        for faultId in pairs(faults) do
            table.insert(faultIds, faultId)
        end
    end

    local isChanged = false
    for _, faultId in ipairs(faultIds) do
        isChanged = isChanged or faults[faultId] ~= nil
        faults[faultId] = nil
    end
    if isChanged then
        applyFaultChange(self)
    end
end

---Tells whether the machine has a breakdown, put off or not
-- @param string faultId breakdown
-- @return boolean hasFault true when it does
function RealisticMechanicalSystems:getHasMachineFault(faultId)
    return self.spec_RealisticMechanicalSystems.machineFaults[faultId] ~= nil
end

---Moves a breakdown of the machine to a stage, held within those it has
-- @param string faultId breakdown
-- @param integer stage stage
function RealisticMechanicalSystems:setMachineFaultStage(faultId, stage)
    local fault = self:getMachineFaults()[faultId]
    stage = math.clamp(stage, 1, #RMS_Breakdowns.DEFINITIONS[faultId].stages)
    if stage ~= fault.stage then
        fault.stage = stage
        applyFaultChange(self)
    end
end

---Returns a delay drawn between two spans of work, on the hour meter of the machine
-- @param table hours shortest and longest span of work (h)
-- @return float delay delay (ms)
function RealisticMechanicalSystems.drawWorkDelay(hours)
    return RMS_Utils.getMeterHours(hours[1] + (hours[2] - hours[1]) * math.random()) * 3600000
end

---Returns the duration of a stage on the hour meter, nil when it does not progress
-- @param table stage stage of the breakdown
-- @return float? duration duration (ms)
local function getStageDuration(stage)
    if stage.durationShare <= 0 then
        return nil
    end
    return RMS_Utils.getMeterHours(RMS_Config.MACHINE.FIRST_SIGN_TO_FAILURE_HOURS * stage.durationShare) * 3600000
end
RealisticMechanicalSystems.getStageDuration = getStageDuration

---Returns the share of its stage a breakdown has run, none at the last stage
-- @param table definition definition of the breakdown
-- @param table fault state of the breakdown
-- @return float progress share, 0 to 1
local function getStageProgress(definition, fault)
    local stages = definition.stages
    local duration = stages[fault.stage + 1] ~= nil and getStageDuration(stages[fault.stage]) or nil
    if duration == nil then
        return 0
    end
    return math.clamp(fault.stageTime / duration, 0, 1)
end
RealisticMechanicalSystems.getStageProgress = getStageProgress

---Counts down a breakdown put off
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param table fault state of the breakdown
-- @param float dt time of the step (ms)
-- @return boolean isBack true when it acts again
local function countDownFault(vehicle, faultId, fault, dt)
    fault.resumeDelay = math.max(fault.resumeDelay - dt, 0)
    if fault.resumeDelay > 0 then
        return false
    end
    fault.isActive = true
    -- a makeshift repair leaves the breakdown its first record
    if fault.warrantyServiceOverdue == nil then
        recordWarrantyState(vehicle, faultId, fault)
    end
    return true
end

---Advances a breakdown through its stages
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param table fault state of the breakdown
-- @param float dt time of the step (ms)
-- @return boolean hasMoved true when its effects change
local function advanceFault(vehicle, faultId, fault, dt)
    local definition = RMS_Breakdowns.DEFINITIONS[faultId]
    local stages = definition.stages
    local duration = getStageDuration(stages[fault.stage])
    if duration == nil or (definition.getCanWorsen ~= nil and not definition.getCanWorsen(vehicle)) then
        return false
    end

    local strain = vehicle.spec_RealisticMechanicalSystems.partStrain[faultId] or 0
    fault.stageTime = fault.stageTime + dt * (1 + strain)

    -- the time past the end of a stage runs on in the next
    local hasMoved = false
    while duration ~= nil and fault.stageTime >= duration and fault.stage < #stages do
        hasMoved = true
        fault.stageTime = fault.stageTime - duration
        fault.stage = fault.stage + 1
        duration = getStageDuration(stages[fault.stage])
    end
    if duration == nil then
        fault.stageTime = 0
    end
    if hasMoved and fault.stage == #stages and stages[#stages].discoveryChance > 0 then
        fault.isVisible = true
    end

    local rampStep = math.floor(getStageProgress(definition, fault) * (definition.rampSteps or RAMP_STEPS))
    if rampStep ~= fault.rampStep then
        fault.rampStep = rampStep
        hasMoved = true
    end
    return hasMoved
end

---Counts down the breakdowns put off and advances the others
-- @param float dt time of the step (ms)
function RealisticMechanicalSystems:updateMachineFaults(dt)
    local isChanged = false
    for faultId, fault in pairs(self:getMachineFaults()) do
        local update = fault.isActive and advanceFault or countDownFault
        isChanged = update(self, faultId, fault, dt) or isChanged
    end
    if isChanged then
        applyFaultChange(self)
    end
end

---Reapplies the effects once a worn part symptom changes step
function RealisticMechanicalSystems:processWornParts()
    if not self.isServer then
        return
    end

    local steps = {}
    for _, effect in ipairs(getWornPartEffects(self)) do
        table.insert(steps, effect.id .. math.floor(effect.share * RAMP_STEPS))
    end
    local spec = self.spec_RealisticMechanicalSystems
    local signature = table.concat(steps, " ")
    if signature ~= spec.wornPartSignature then
        spec.wornPartSignature = signature
        applyFaultChange(self)
    end
end

---Returns the parameters of two engine failures together, one keeping the starter still winning
-- @param table held parameters held so far
-- @param table added parameters of the engine failure folded in
-- @return table parameters parameters of both
local function mergeEngineFailures(held, added)
    return { starter = held.starter and added.starter, stopsWorker = held.stopsWorker or added.stopsWorker }
end

-- each returns the value of both, and whether the one folded in weighs more
local AGGREGATIONS = {
    sum = function(held, added) return held + added, math.abs(added) > math.abs(held) end,
    min = function(held, added) return math.min(held, added), added < held end,
    max = function(held, added) return math.max(held, added), added > held end
}

---Folds an effect into those gathered so far, the heaviest giving its parameters; the gear ranges keep the chance of the
-- shift failures reaching them, the brake squeal that of the failures making it
-- @param table effects value, parameters, range chance and squeal chance by effect
-- @param table effect effect of a stage or of a worn part
-- @param float value value it has now
local function foldEffect(effects, effect, value)
    local held = effects[effect.id]
    if held == nil then
        held = { value = value, parameters = effect.parameters }
        effects[effect.id] = held
    elseif effect.aggregation ~= "any" then
        local isHeavier
        held.value, isHeavier = AGGREGATIONS[effect.aggregation](held.value, value)
        if isHeavier then
            held.parameters = effect.parameters
        end
    elseif effect.id == "ENGINE_FAILURE_SYMPTOM" then
        held.parameters = mergeEngineFailures(held.parameters, effect.parameters)
    end
    if effect.parameters ~= nil and effect.parameters.groups then
        held.groupOdds = math.max(held.groupOdds or 0, value)
    end
    if effect.id == "BRAKE_FORCE_CHANGE" and not (effect.parameters ~= nil and effect.parameters.isSilent) then
        held.squealOdds = math.max(held.squealOdds or 0, math.abs(value))
    end
end

---Returns the value of an effect, eased toward its value at the end of the stage, else toward the next stage, a worn part
-- carrying more
-- @param table vehicle vehicle
-- @param string faultId breakdown
-- @param table fault state of the breakdown
-- @param table effect effect of the stage
-- @param table? nextStage next stage of the breakdown
-- @param float progress share of the stage run, 0 to 1
-- @return float value value of the effect
local function getStageEffectValue(vehicle, faultId, fault, effect, nextStage, progress)
    local value = effect.value
    if progress > 0 and effect.aggregation ~= "any" then
        local target = effect.easesTo
        if target == nil and nextStage ~= nil then
            for _, nextEffect in ipairs(RMS_Utils.getBranchItems(nextStage.effects, fault)) do
                if nextEffect.id == effect.id then
                    target = nextEffect.value
                    break
                end
            end
        end
        if target ~= nil then
            value = value + (target - value) * progress
        end
    end
    local spec = vehicle.spec_RealisticMechanicalSystems
    local symptom = getCarriedSymptom(spec, faultId, effect.id)
    if symptom ~= nil then
        local wornValue = getWornPartEffect(symptom, spec.partWear[faultId] or 0)
        if math.abs(wornValue) > math.abs(value) then
            return wornValue
        end
    end
    return value
end

---Returns what a breakdown shows to a check on foot at its stage, nothing while it does not act
-- @param string faultId breakdown
-- @param table fault state of the breakdown
-- @return table hints inspection hints of its way
function RealisticMechanicalSystems.getBreakdownFieldHints(faultId, fault)
    if not fault.isActive then
        return {}
    end
    return RMS_Utils.getBranchItems(RMS_Breakdowns.DEFINITIONS[faultId].stages[fault.stage].inspection, fault)
end

---Gathers the effects of the breakdowns that act and of the worn parts
-- @param table vehicle vehicle
-- @return table effects value and parameters by effect
local function gatherEffects(vehicle)
    local effects = {}
    for faultId, fault in pairs(vehicle:getMachineFaults()) do
        if fault.isActive then
            local definition = RMS_Breakdowns.DEFINITIONS[faultId]
            local progress = getStageProgress(definition, fault)
            -- the rate a leak loss is counted at
            fault.leakRate = nil
            for _, effect in ipairs(RMS_Utils.getBranchItems(definition.stages[fault.stage].effects, fault)) do
                local value = getStageEffectValue(vehicle, faultId, fault, effect, definition.stages[fault.stage + 1], progress)
                if RMS_Fluids.LEAK_EFFECTS[effect.id] then
                    fault.leakRate = value
                end
                foldEffect(effects, effect, value)
            end
        end
    end
    for _, effect in ipairs(getWornPartEffects(vehicle)) do
        foldEffect(effects, effect, effect.value)
    end
    return effects
end

---Gathers the effects of the machine again, starts those it has and ends those it lost
-- @param boolean? isRestoring true when a savegame or a join gives the breakdowns back
function RealisticMechanicalSystems:updateFaultEffects(isRestoring)
    local spec = self.spec_RealisticMechanicalSystems
    local lastEffects = spec.faultEffects
    local effects = spec.isUntracked and {} or gatherEffects(self)
    spec.faultEffects = effects

    for effectKey, handler in pairs(RMS_Breakdowns.EFFECT_HANDLERS) do
        if effects[effectKey] ~= nil then
            if handler.apply ~= nil then
                handler.apply(self, effects[effectKey], handler, isRestoring)
            end
        elseif lastEffects[effectKey] ~= nil and handler.remove ~= nil then
            handler.remove(self, handler)
        end
    end

    if isRestoring then
        spec.isThermalNoticePending = false
    elseif self.isClient and effects.ENGINE_THERMAL_TORQUE_LIMIT ~= nil and lastEffects.ENGINE_THERMAL_TORQUE_LIMIT == nil
        and not getIsLocalPlayerAboard(self.rootVehicle) then
        spec.isThermalNoticePending = true
    end
    self:updateFaultLamps()
end

---Returns whether a lamp condition holds
-- @param any condition boolean, or function of the vehicle
-- @param table vehicle vehicle
-- @return boolean holds true when it holds
local function getConditionHolds(condition, vehicle)
    if type(condition) == "function" then
        return condition(vehicle)
    end
    return condition
end

---Returns a lamp nothing lights yet
-- @return table lamp lamp of the dashboard
local function newLamp()
    local sources = {}
    ---Returns a test that holds when a condition of one of the sources holds
    -- @param string key litWhen or darkWhen
    -- @return function test tells it for a vehicle
    local function getTest(key)
        return function(vehicle)
            for _, source in ipairs(sources) do
                if getConditionHolds(source[key], vehicle) then
                    return true
                end
            end
            return false
        end
    end
    return { color = RMS_Breakdowns.COLORS.DEFAULT, isActive = false, blinkWhileActive = false, sources = sources, seenColors = {},
        litWhen = getTest("litWhen"), darkWhen = getTest("darkWhen") }
end

---Builds the dashboard lamps again from the breakdowns that act
function RealisticMechanicalSystems:updateFaultLamps()
    local spec = self.spec_RealisticMechanicalSystems
    local rank = RMS_Breakdowns.COLOR_RANK
    local lamps = {}
    for faultId, fault in pairs(spec.isUntracked and {} or spec.machineFaults) do
        local definition = RMS_Breakdowns.DEFINITIONS[faultId]
        for _, source in ipairs(fault.isActive and RMS_Utils.getBranchItems(definition.stages[fault.stage].indicators, fault) or {}) do
            local lamp = lamps[source.id] or newLamp()
            lamps[source.id] = lamp
            lamp.blinkWhileActive = lamp.blinkWhileActive or source.blinkWhileActive == true
            -- a lamp a controller lights follows what it sees
            if definition.seenBy ~= nil then
                lamp.seenColors[faultId] = source.color
            else
                table.insert(lamp.sources, source)
                if rank[source.color] > rank[lamp.color] then
                    lamp.color = source.color
                end
            end
        end
    end
    spec.faultLamps = lamps
end

---Updates the breakdowns the controllers see, on the server
-- @param table vehicle vehicle
function RealisticMechanicalSystems.updateSeenBreakdowns(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local isSwitchedOn = vehicle:getMotorState() ~= MotorState.OFF
    local seen = {}
    for faultId, fault in pairs(vehicle:getMachineFaults()) do
        local definition = RMS_Breakdowns.DEFINITIONS[faultId]
        if definition.seenBy ~= nil and fault.isActive
            and RMS_DiagnosticTool.getIsFaultControllerCarried(vehicle, faultId, fault) then
            local lamps = RMS_Utils.getBranchItems(definition.stages[fault.stage].indicators, fault)
            -- switched off, the controllers forget what they saw happen
            local isSeen, isOut = isSwitchedOn and spec.seenBreakdowns[faultId] == true, false
            for _, lamp in ipairs(lamps) do
                isSeen = isSeen or definition.seenBy == "measure" and getConditionHolds(lamp.litWhen, vehicle)
                isOut = isOut or getConditionHolds(lamp.darkWhen, vehicle)
            end
            seen[faultId] = #lamps > 0 and isSeen and not isOut or nil
        end
    end
    spec.seenBreakdowns = seen
end

---Returns the breakdowns the controllers see, as one sorted text
-- @param table spec RMS specialization of the vehicle
-- @return string text breakdowns separated by commas
function RealisticMechanicalSystems.getSeenBreakdownsText(spec)
    local ids = {}
    for faultId in pairs(spec.seenBreakdowns) do
        table.insert(ids, faultId)
    end
    table.sort(ids)
    return table.concat(ids, ",")
end

---Returns the breakdowns the controllers see, read from their text
-- @param string text breakdowns separated by commas
-- @return table seen true by breakdown
function RealisticMechanicalSystems.readSeenBreakdowns(text)
    local seen = {}
    for _, faultId in ipairs(RMS_Utils.splitCommaList(text)) do
        seen[faultId] = true
    end
    return seen
end
