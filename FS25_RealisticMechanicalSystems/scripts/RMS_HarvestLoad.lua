-- Copyright © 2026 Squallqt. All rights reserved.

---Load of the harvesters on the engine
RMS_HarvestLoad = {}

---Checks if all prerequisite specializations are loaded
-- @param table specializations specializations
-- @return boolean hasPrerequisite true if all prerequisite specializations are loaded
function RMS_HarvestLoad.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Combine, specializations)
end

---Registers the event listeners
-- @param table vehicleType vehicle type
function RMS_HarvestLoad.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", RMS_HarvestLoad)
    SpecializationUtil.registerEventListener(vehicleType, "onUpdateTick", RMS_HarvestLoad)
end

---Called on loading
-- @param table? savegame savegame
function RMS_HarvestLoad:onLoad(savegame)
    if not self.isServer or not RMS_Drivetrain.getIsInCategories(self, RMS_Config.CORE.HARVEST_FACTOR_DATA.KINDS) then
        SpecializationUtil.removeEventListener(self, "onUpdateTick", RMS_HarvestLoad)
    end
    self.spec_rmsHarvestLoad.headerWidths = setmetatable({}, { __mode = "k" })
end

---Returns the power the engine gives to move a harvester, after its ground drive
-- @param table vehicle self-propelled harvester
-- @return float power power (kW)
function RMS_HarvestLoad.getPropulsionPower(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local C = RMS_Config.CORE.HARVEST_FACTOR_DATA
    local R = C.MOTION_RESISTANCE
    local slip = R.SLIP * spec.wheelSlipIntensity
    local tilled = 1 / R.TILLED_BN + R.BASE + slip / math.sqrt(R.TILLED_BN)
    local hard = 1 / R.HARD_BN + R.BASE + slip / math.sqrt(R.HARD_BN)
    local _, slope, _ = localDirectionToWorld(vehicle.rootNode, 0, 0, 1)
    local direction = vehicle.movingDirection
    local force = vehicle:getTotalMass() * (9.81 * (tilled + (hard - tilled) * spec.avgGroundSurfaceFactor + slope * direction)
        + vehicle.lastSpeedAcceleration * 1000000 * direction)
    return math.max(force * math.abs(vehicle.lastSpeedReal) * 1000, 0) / C.DRIVE_EFFICIENCY
end

---Returns the power of the harvesting parts of a self-propelled harvester running empty
-- @param table vehicle vehicle
-- @return float? power power (kW), nil on a machine RMS has no measure for
function RMS_HarvestLoad.getOrganPower(vehicle)
    local spec = vehicle.spec_rmsHarvestLoad
    local state = vehicle.spec_RealisticMechanicalSystems.harvestState
    if spec == nil or state == nil or state.emptyKw == nil then
        return nil
    end
    if vehicle:getIsTurnedOn() then
        return state.emptyKw
    end
    local power = 0
    for cutter in pairs(vehicle.spec_combine.attachedCutters) do
        if cutter:getIsTurnedOn() then
            local width = spec.headerWidths[cutter]
            if width == nil then
                width = RMS_Utils.getWorkingWidth(cutter)
                spec.headerWidths[cutter] = width
            end
            power = power + RMS_Config.CORE.HARVEST_FACTOR_DATA.HEADER_POWER * width
        end
    end
    return power
end

---Returns the harvest power over the rated engine power
-- @param table harvester harvester
-- @return float? load harvest load, 0 while the harvesting mod counts nothing, nil to keep no harvest load
-- @return boolean? isFromMod true for the figure of the harvesting mod, which smooths it itself
function RMS_HarvestLoad.getHarvestLoad(harvester)
    local rootSpec = harvester.rootVehicle.spec_RealisticMechanicalSystems
    if rootSpec == nil or rootSpec.isExcludedVehicle then
        return nil
    end
    local api = RMS_Utils.getHarvestModApi()
    if api ~= nil and api.isRHMActive(harvester) and not RMS_Utils.getIsHarvestModArcade() then
        return api.getEngineLoad(harvester) / 100, true
    end
    local spec = harvester.spec_RealisticMechanicalSystems
    local state = spec ~= nil and spec.harvestState or nil
    if state == nil or state.powerKw == nil then
        return nil
    end
    local power = state.isWholeMachine and state.powerKw or state.powerKw + RMS_HarvestLoad.getPropulsionPower(harvester)
    return power * RMS_Fluids.KW_TO_HP / state.enginePowerHp, false
end

---Follows the harvest load: the figure of the harvesting mod, else the machine filling and emptying with the crop
-- @param table harvester harvester
-- @param float dt time since the last tick (ms)
local function updateHarvestLoad(harvester, dt)
    local spec = harvester.spec_rmsHarvestLoad
    local load, isFromMod = RMS_HarvestLoad.getHarvestLoad(harvester)
    spec.isFromMod = isFromMod == true and load > 0
    if load == nil or not harvester:getIsTurnedOn() then
        spec.measuredLoad, spec.askedLoad = nil, nil
        return
    end
    local C = RMS_Config.CORE.HARVEST_FACTOR_DATA
    local step = dt * 0.001 / C.FILL_TIME
    if spec.isFromMod then
        spec.measuredLoad, spec.askedLoad = nil, load
        return
    end
    if not isFromMod then
        spec.measuredLoad = (spec.measuredLoad or 0) * (1 - C.LOAD_TICK_SHARE) + load * C.LOAD_TICK_SHARE
    end
    local asked = spec.askedLoad or 0
    asked = asked + math.clamp((spec.measuredLoad or 0) - asked, -step, step)
    spec.askedLoad = asked > 0 and asked or nil
end

---Called on update tick
-- @param float dt time since the last tick (ms)
function RMS_HarvestLoad:onUpdateTick(dt)
    updateHarvestLoad(self, dt)
end

---Returns the harvest load of an engine, its harvesters' together
-- @param table vehicle motorized vehicle
-- @return float? load harvest load over the rated engine power, nil while no harvest loads the engine
-- @return boolean isFromMod true while the harvesting mod counts it
function RMS_HarvestLoad.getEngineLoad(vehicle)
    local load, isFromMod = nil, false
    for _, child in ipairs(vehicle.childVehicles) do
        local spec = child.spec_rmsHarvestLoad
        if spec ~= nil and spec.askedLoad ~= nil then
            load = (load or 0) + spec.askedLoad
            isFromMod = isFromMod or spec.isFromMod
        end
    end
    return load, isFromMod
end
