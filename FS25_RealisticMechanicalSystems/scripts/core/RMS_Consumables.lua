-- Copyright © 2026 Squallqt. All rights reserved.

---Vehicle consumables and field inspection
RMS_Consumables = {}

local LOW_GRADE_SUPPLIES = "MAINTENANCE_DEFECTIVE_SUPPLIES"
local OIL_SMOKE_OF_WORN_ENGINE
for _, symptom in ipairs(RMS_Config.MACHINE.WORN_PART_SYMPTOMS) do
    if symptom.effect == "EXHAUST_OIL" then
        OIL_SMOKE_OF_WORN_ENGINE = symptom.amplitude
    end
end

---Plays the inspection sound while a player inspects the machine
-- @param table vehicle vehicle
-- @param table spec RMS specialization of the vehicle
local function updateFieldInspectionSoundActive(vehicle, spec)
    local isActive = next(spec.fieldInspectionActivePlayers) ~= nil
    if spec.fieldInspectionSoundActive ~= isActive then
        spec.fieldInspectionSoundActive = isActive
        RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.FIELDCARE)
        vehicle:raiseActive()
    end
end

---Registers a player as inspecting this vehicle
-- @param table player player
-- @param boolean isActive true while the player inspects it
function RMS_Consumables:setFieldInspectionPlayerActive(player, isActive)
    local spec = self.spec_RealisticMechanicalSystems
    if isActive then
        spec.fieldInspectionActivePlayers[player] = g_time + RMS_Config.UPKEEP.WALK_AROUND_MS
    else
        spec.fieldInspectionActivePlayers[player] = nil
    end

    updateFieldInspectionSoundActive(self, spec)
end

---Drops elapsed inspections on the server and plays the sound on a client
function RMS_Consumables:updateFieldInspectionSound()
    local spec = self.spec_RealisticMechanicalSystems
    if spec.fieldInspectionSoundActive then
        self:raiseActive()
    end

    if self.isServer then
        for player, endTime in pairs(spec.fieldInspectionActivePlayers) do
            if endTime <= g_time then
                spec.fieldInspectionActivePlayers[player] = nil
            end
        end
        updateFieldInspectionSoundActive(self, spec)
    end

    if self.isClient then
        RMS_SoundManager.setSamplePlaying(spec.samples.inspection, not spec.isUntracked and spec.fieldInspectionSoundActive)
    end
end

-- weights of the ground, of raised dust and of debris
local RADIATOR_DUST = { field = 2, road = 0.5, dust = 1, debris = 2, wetnessPower = 3, cloggingPerHour = 0.35 / 9 }
local AIR_FILTER_DUST = { field = 2, road = 1, dust = 2, debris = 1, wetnessPower = 1, cloggingPerHour = 0.35 / 16 }

---Returns the dust the machine takes in, and whether it raises dust itself
-- @param table machine vehicle
-- @param table spec RMS specialization of the vehicle
-- @param table weights weights of the ground, the dust and the debris
-- @return float rate dust taken in
-- @return boolean raisesDust true when it raises dust itself
local function getDustRate(machine, spec, weights)
    local isOnField = machine:getIsOnField()
    local raisesDust = isOnField and spec.hasLoweredImplement and machine:getLastSpeed() > 0.1
    local dryness = math.max(1 - g_currentMission.environment.weather:getGroundWetness(), 0) ^ weights.wetnessPower
    local exposure = (isOnField and weights.field or weights.road) + (raisesDust and weights.dust or 0) + (spec.raisesCropDust and weights.debris or 0)
    return dryness * exposure * Washable.getIntervalMultiplier() * 2, raisesDust
end

---Blocks the radiator with the dust of the ground the machine drives on
-- @param float dt time of the step (ms)
-- @param boolean canAccumulate true while dust can settle
function RMS_Consumables:clogRadiator(dt, canAccumulate)
    local spec = self.spec_RealisticMechanicalSystems
    if not spec.blowOutApplies then
        spec.radiatorDirt = 0
        return
    end

    spec.radiatorCloggingRate = 0
    if not canAccumulate then
        return
    end

    local rate, raisesDust = getDustRate(self, spec, RADIATOR_DUST)
    spec.isRaisingDust = raisesDust
    if self:getLastSpeed() > 0.5 and spec.radiatorDirt < 1 then
        spec.radiatorCloggingRate = rate
        spec.radiatorDirt = math.min(spec.radiatorDirt + (dt / 3600000) * RADIATOR_DUST.cloggingPerHour * rate, 1)
    end
end

---Loads the air filter, part of the dust embedding past any blow out
-- @param float dt time of the step (ms)
function RMS_Consumables:updateAirFilterClogging(dt)
    local spec = self.spec_RealisticMechanicalSystems
    if not spec.blowOutApplies or spec.isElectricMachine then
        spec.airFilterDirt, spec.airFilterResidue = 0, 0
        return
    end

    spec.airFilterCloggingRate = 0
    local rate = getDustRate(self, spec, AIR_FILTER_DUST)
    if self:getLastSpeed() > 0.5 and spec.airFilterDirt < 1 then
        local load = (dt / 3600000) * AIR_FILTER_DUST.cloggingPerHour * rate
        spec.airFilterCloggingRate = rate
        spec.airFilterDirt = math.min(spec.airFilterDirt + load, 1)
        spec.airFilterResidue = math.min(spec.airFilterResidue + load * RMS_Config.UPKEEP.AIR_FILTER_BLOWOUT_RESIDUE_SHARE,
            spec.airFilterDirt)
    end
end

---Returns the share of a full clogging a blow of air clears
-- @param float dt time of the blow (ms)
-- @return float share share cleared
function RMS_Consumables.getBlownShare(dt)
    return dt / (RMS_Config.UPKEEP.BLOW_OUT_SECONDS * 1000)
end

---Blows the radiator clean and the air filter down to its embedded dust
-- @param float dt time of the blow (ms)
function RMS_Consumables:cleanRadiatorAndAirFilter(dt)
    local spec = self.spec_RealisticMechanicalSystems
    local cleared = RMS_Consumables.getBlownShare(dt)
    spec.radiatorDirt = math.max(spec.radiatorDirt - cleared, 0)
    spec.airFilterDirt = math.max(spec.airFilterDirt - cleared, spec.airFilterResidue)
    RealisticMechanicalSystems.raiseRMSDirty(self, RealisticMechanicalSystems.SYNC_GROUP.FIELDCARE)
end

---Tells whether a blow out can no longer clear the air filter
-- @param table spec RMS specialization of the vehicle
-- @return boolean isWornOut true when it can no longer
function RMS_Consumables.getIsAirFilterWornOut(spec)
    return spec.airFilterResidue >= RMS_Config.UPKEEP.AIR_FILTER_REPLACEMENT_RESIDUE
end

---Returns the loose dust of the air filter, the share a blow out removes
-- @param table spec RMS specialization of the vehicle
-- @return float dust loose dust
function RMS_Consumables.getAirFilterLooseDust(spec)
    return spec.airFilterDirt - spec.airFilterResidue
end

---Rates the blow out the air filter is due for
-- @param table spec RMS specialization of the vehicle
-- @return integer stage 0 to 3
function RMS_Consumables.getAirFilterBlowOutStage(spec)
    if RMS_Consumables.getAirFilterLooseDust(spec) <= 0.15 then
        return 0
    elseif spec.airFilterDirt >= 0.60 then
        return 3
    elseif spec.airFilterDirt >= 0.35 then
        return 2
    end

    return 1
end

---Returns the dirt of the fuel the pump draws against the mean of a tank, dirtier as the tank empties
-- @param table spec RMS specialization of the vehicle
-- @return float share dirt against the mean of a tank run from full to empty
function RMS_Consumables.getFuelDirtShare(spec)
    local C = RMS_Config.SYSTEMS.FUEL
    local dirt = C.DIRT_EMPTY + (C.DIRT_FULL - C.DIRT_EMPTY) * math.clamp(spec.fuelReading.level, 0, 1)
    return dirt / ((C.DIRT_FULL + C.DIRT_EMPTY) / 2)
end

RMS_Consumables.FILTERS = {
    {
        stateKey = "fuelFilterClogging",
        systemId = "fuel",
        faultId = "FUEL_FILTER_PLUGGED",
        getCloggingMultiplier = RMS_Consumables.getFuelDirtShare
    },
    {
        stateKey = "hydraulicFilterClogging",
        systemId = "hydraulics",
        faultId = "HYDRAULIC_FILTER_CLOGGING",
        getCloggingMultiplier = function(spec)
            return spec.isHydraulicActive and RMS_Config.UPKEEP.HYDRAULIC_FILTER_ACTIVE_MULTIPLIER or 1
        end,
        -- way of the poor consumables breakdown naming this filter
        defectBranch = 1
    },
    {
        stateKey = "transmissionFilterClogging",
        systemId = "transmission",
        faultId = "TRANSMISSION_FILTER_CLOGGING",
        getCloggingMultiplier = function(spec)
            return 1
        end,
        defectBranch = 2
    },
    {
        stateKey = "adBlueFilterClogging",
        systemId = "fuel",
        faultId = "ADBLUE_FILTER_CLOGGING",
        getCloggingMultiplier = function(spec)
            return 1 / RMS_Config.UPKEEP.ADBLUE_FILTER_SERVICE_INTERVALS
        end,
        maintenanceLevel = "PREVENTIVE"
    },
    {
        stateKey = "sparkPlugWear",
        systemId = "electrical",
        faultId = "SPARK_PLUG_WEAR",
        hours = RMS_Config.UPKEEP.SPARK_PLUG_HOURS,
        getCloggingMultiplier = function()
            return RMS_Config.SERVICE_REFERENCE_HOURS / RMS_Config.UPKEEP.SPARK_PLUG_HOURS
        end
    }
}

---Tells whether a service changes a filter now rather than at the next
-- @param table vehicle vehicle
-- @param table filter tracked filter
-- @return boolean isDue true when it changes it now
function RMS_Consumables.getIsFilterDue(vehicle, filter)
    if filter.hours == nil then
        return true
    end
    local nextService = RealisticMechanicalSystems.getServiceProgram(vehicle).engine / filter.hours
    return vehicle.spec_RealisticMechanicalSystems[filter.stateKey] + nextService > 1
end

---Returns the tracked filter a breakdown shows
-- @param string faultId breakdown
-- @return table? filter tracked filter
function RMS_Consumables.getFilterOfBreakdown(faultId)
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        if filter.faultId == faultId then
            return filter
        end
    end
    return nil
end

---Tells whether a machine carries a filter
-- @param table vehicle vehicle
-- @param table filter tracked filter
-- @return boolean hasFilter true when it carries it
function RMS_Consumables.getHasFilter(vehicle, filter)
    return vehicle.spec_RealisticMechanicalSystems.systems[filter.systemId].enabled
        and RMS_Breakdowns.DEFINITIONS[filter.faultId].fitsMachine(vehicle)
end

---Returns the stage of its breakdown a filter's clogging has reached
-- @param float clogging clogging, 0 to 1
-- @return integer stage stage, 0 for none
function RMS_Consumables.getFilterStage(clogging)
    local stage = 0
    for index, threshold in ipairs(RMS_Config.UPKEEP.FILTER_STAGE_THRESHOLDS) do
        if clogging >= threshold then
            stage = index
        end
    end
    return stage
end

---Clogs the fuel and hydraulic filters over the engine hours
-- @param float engineRunMs operating time of the step (ms)
function RMS_Consumables:updateFilterClogging(engineRunMs)
    local spec = self.spec_RealisticMechanicalSystems
    local intervals = engineRunMs / (60 * 60 * 1000) / self:getServiceReferenceInterval()
    local thresholds = RMS_Config.UPKEEP.FILTER_STAGE_THRESHOLDS

    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        if RMS_Consumables.getHasFilter(self, filter) then
            spec[filter.stateKey] = math.min(spec[filter.stateKey] + intervals * filter.getCloggingMultiplier(spec),
                thresholds[#thresholds])
        end
    end
end

---Shows each filter's clogging as its breakdown at the stage reached
-- @param table vehicle vehicle
function RMS_Consumables.syncFilterBreakdowns(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        local stage = RMS_Consumables.getHasFilter(vehicle, filter) and RMS_Consumables.getFilterStage(spec[filter.stateKey]) or 0
        local breakdown = spec.machineFaults[filter.faultId]

        if stage == 0 then
            if breakdown ~= nil then
                vehicle:removeMachineFaults({ filter.faultId })
            end
        else
            if breakdown == nil then
                vehicle:addMachineFault(filter.faultId, stage)
            elseif breakdown.stage ~= stage then
                vehicle:setMachineFaultStage(filter.faultId, stage)
            end

            breakdown = spec.machineFaults[filter.faultId]
            if breakdown ~= nil and not breakdown.isVisible
                and stage == #RMS_Breakdowns.DEFINITIONS[filter.faultId].stages then
                breakdown.isVisible = true
                RealisticMechanicalSystems.raiseRMSDirty(vehicle, RealisticMechanicalSystems.SYNC_GROUP.BREAKDOWNS)
            end
        end
    end
end

---Tells whether a maintenance changes a filter: one of its level, and due
-- @param table vehicle vehicle
-- @param table filter tracked filter
-- @param string? maintenanceLevel maintenance level, nil for any
-- @return boolean isChanged true when it changes it
local function getIsChangedBy(vehicle, filter, maintenanceLevel)
    return maintenanceLevel == nil or (filter.maintenanceLevel == nil
        or RealisticMechanicalSystems.MAINTENANCE_LEVELS[filter.maintenanceLevel] == maintenanceLevel)
        and RMS_Consumables.getIsFilterDue(vehicle, filter)
end

---Returns the defective filter a poor maintenance fitted, nil when none
-- @param table vehicle vehicle
-- @return table? filter tracked filter
function RMS_Consumables.getDefectiveFilter(vehicle)
    local breakdown = vehicle.spec_RealisticMechanicalSystems.machineFaults[LOW_GRADE_SUPPLIES]
    if breakdown ~= nil then
        for _, filter in ipairs(RMS_Consumables.FILTERS) do
            if filter.defectBranch == breakdown.branch then
                return filter
            end
        end
    end
    return nil
end

---Returns the filters a service changes that can be defective
-- @param table vehicle vehicle
-- @param string? maintenanceLevel maintenance level
-- @return table filters tracked filters
function RMS_Consumables.getDefectiveFilterCandidates(vehicle, maintenanceLevel)
    local filters = {}
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        if filter.defectBranch ~= nil and RMS_Consumables.getHasFilter(vehicle, filter)
            and getIsChangedBy(vehicle, filter, maintenanceLevel) then
            table.insert(filters, filter)
        end
    end
    return filters
end

---Fits one defective filter with a bypass among those a service changed
-- @param table vehicle vehicle
-- @param string? maintenanceLevel maintenance level
function RMS_Consumables.addDefectiveFilter(vehicle, maintenanceLevel)
    local filters = RMS_Consumables.getDefectiveFilterCandidates(vehicle, maintenanceLevel)
    if #filters > 0 then
        vehicle:addMachineFault(LOW_GRADE_SUPPLIES, 1, { branch = filters[math.random(#filters)].defectBranch })
    end
end

---Renews the filters a service changes, or the one of a breakdown
-- @param table vehicle vehicle
-- @param string? faultId breakdown of the one filter replaced, every filter when nil
-- @param string? maintenanceLevel maintenance level
-- @param string? systemId key of the one system whose filters are replaced, every system when nil
function RMS_Consumables.renewFilters(vehicle, faultId, maintenanceLevel, systemId)
    local spec = vehicle.spec_RealisticMechanicalSystems
    for _, filter in ipairs(RMS_Consumables.FILTERS) do
        if (faultId == nil or faultId == filter.faultId)
            and (systemId == nil or systemId == filter.systemId)
            and getIsChangedBy(vehicle, filter, maintenanceLevel) then
            spec[filter.stateKey] = 0
            vehicle:removeMachineFaults({ filter.faultId })
            if RMS_Consumables.getDefectiveFilter(vehicle) == filter then
                vehicle:removeMachineFaults({ LOW_GRADE_SUPPLIES })
            end
        end
    end
end

---Returns the engine oil the machine burns, worn engines more
-- @param table vehicle vehicle
-- @return float rate share of the sump per hour
function RMS_Consumables.getEngineOilBurnRate(vehicle)
    local C = RMS_Config.FLUIDS
    local spec = vehicle.spec_RealisticMechanicalSystems
    local interval = vehicle:getServiceReferenceInterval()
    local oilSmoke = spec.faultEffects.EXHAUST_OIL ~= nil and spec.faultEffects.EXHAUST_OIL.value or 0
    local worn = math.min(oilSmoke / OIL_SMOKE_OF_WORN_ENGINE, 1)
    local load = math.min(spec.engineWorkShare, 1)
    local loadFactor = (1 - C.ENGINE_OIL_LOAD_SHARE * 0.5) + C.ENGINE_OIL_LOAD_SHARE * load
    return (C.ENGINE_OIL_CONSUMPTION_PER_INTERVAL / interval) * (1 + C.ENGINE_OIL_WEAR_CONSUMPTION * worn ^ 2) * loadFactor
end

---Consumes engine oil and drains any leaking fluid over the operating time
-- @param float engineRunMs operating time of the step (ms)
function RMS_Consumables:updateFluidLevels(engineRunMs)
    local spec = self.spec_RealisticMechanicalSystems
    local hours = engineRunMs / (60 * 60 * 1000)
    if hours <= 0 then
        return
    end

    if spec.systems.engine.enabled and not spec.isElectricMachine then
        local capacity = RMS_Fluids.getCapacity(self, "crankcaseOil")
        RMS_Fluids.removeLiters(self, "crankcaseOil", RMS_Consumables.getEngineOilBurnRate(self) * hours * capacity)
        local lost = RMS_Fluids.removeLiters(self, "crankcaseOil", spec.engineOilLeakRate * hours * capacity)
        RMS_Fluids.recordLeakLoss(self, "crankcaseOil", lost)
    end

    if spec.systems.cooling.enabled then
        local lost = RMS_Fluids.removeLiters(self, "coolant", spec.coolantLeakRate * hours * RMS_Fluids.getCapacity(self, "coolant"))
        RMS_Fluids.recordLeakLoss(self, "coolant", lost)
    end

    if spec.systems.transmission.enabled then
        local lost = RMS_Fluids.removeLiters(self, "gearboxOil", spec.transmissionOilLeakRate * hours * RMS_Fluids.getCapacity(self, "gearboxOil"))
        RMS_Fluids.recordLeakLoss(self, "gearboxOil", lost)
    end

    if spec.systems.hydraulics.enabled then
        local lost = RMS_Fluids.removeLiters(self, "hydraulicOil", spec.hydraulicFluidLeakRate * hours * RMS_Fluids.getCapacity(self, "hydraulicOil"))
        RMS_Fluids.recordLeakLoss(self, "hydraulicOil", lost)
    end
end

---Starts a field inspection, engine stopped and out of any service
-- @return boolean isStarted true once started
function RMS_Consumables:beginFieldInspection()
    local spec = self.spec_RealisticMechanicalSystems
    if spec.isUntracked then
        return false
    elseif self:getIsMotorStarted() then
        g_currentMission:showBlinkingWarning(g_i18n:getText("rms_footcheck_run_engine_must_be_stopped"), 2200)
        return false
    elseif self:getWorkshopStatus() ~= RealisticMechanicalSystems.STATUS.READY then
        return false
    end

    spec.footInspection.elapsedTime = 0
    spec.footInspection.duration = RMS_Config.UPKEEP.WALK_AROUND_MS
    RMS_FieldInspectionEvent.send(self, true)
    return true
end
