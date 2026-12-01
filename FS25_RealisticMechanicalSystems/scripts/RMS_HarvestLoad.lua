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

---Returns the power the engine gives to move a harvester and to slip its driven wheels, after its ground drive
-- @param table vehicle self-propelled harvester
-- @return float power power (kW)
function RMS_HarvestLoad.getPropulsionPower(vehicle)
    local hard = vehicle.spec_RealisticMechanicalSystems.avgGroundSurfaceFactor
    local C = RMS_Config.CORE.HARVEST_FACTOR_DATA
    local _, slope, _ = localDirectionToWorld(vehicle.rootNode, 0, 0, 1)
    local direction = vehicle.movingDirection
    local resistance = C.FIELD_RESISTANCE + (C.ROAD_RESISTANCE - C.FIELD_RESISTANCE) * hard
    local force = vehicle:getTotalMass() * (9.81 * (resistance + slope * direction) + vehicle.lastSpeedAcceleration * 1000000 * direction)
    local wheelPower = math.max(force * math.abs(vehicle.lastSpeedReal) * 1000, 0) + RealisticMechanicalSystems.getDrivenWheelSlipPower(vehicle)
    if wheelPower == 0 then
        return 0
    end
    local share = wheelPower / vehicle:getMotor().peakMotorPower
    local efficiency = RMS_Utils.interpolate(C.FIELD_DRIVE_EFFICIENCY, share) * (1 - hard)
        + RMS_Utils.interpolate(C.ROAD_DRIVE_EFFICIENCY, share) * hard
    return wheelPower / efficiency
end

---Returns the power of the harvesting parts of a self-propelled harvester out of the crop
-- @param table vehicle vehicle
-- @return float? power power (kW), nil on a machine RMS has no measure for
-- @return boolean hasAccessories true when the power holds the engine's own accessories
function RMS_HarvestLoad.getOrganPower(vehicle)
    local spec = vehicle.spec_rmsHarvestLoad
    local state = vehicle.spec_RealisticMechanicalSystems.harvestState
    if spec == nil or state == nil or state.emptyKw == nil then
        return nil, false
    end
    local C = RMS_Config.CORE.HARVEST_FACTOR_DATA
    local isGrain = state.kind == "grain"
    local isThreshing = vehicle:getIsTurnedOn()
    local power = 0
    if isThreshing then
        power = state.emptyKw
    end
    if isGrain or not isThreshing then
        for cutter in pairs(vehicle.spec_combine.attachedCutters) do
            if cutter:getIsTurnedOn() then
                local width = spec.headerWidths[cutter]
                if width == nil then
                    width = RMS_Utils.getWorkingWidth(cutter)
                    spec.headerWidths[cutter] = width
                end
                power = power + C.HEADER_POWER * width
            end
        end
    end
    if isGrain and vehicle.getDischargeState ~= nil and vehicle:getDischargeState() ~= Dischargeable.DISCHARGE_STATE_OFF then
        power = power + C.UNLOADING_SHARE * vehicle:getMotor().peakMotorPower
    end
    return power, isGrain and isThreshing
end

---Returns the harvest power over the rated engine power
-- @param table harvester harvester
-- @return float? load harvest load, 0 while the harvesting mod counts nothing, nil to keep no harvest load
-- @return boolean? isFromMod true for the figure of the harvesting mod, which smooths it itself
-- @return float? motionLoad load of moving the machine, 0 when the harvest load holds it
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
    local motion = state.isWholeMachine and 0 or RMS_HarvestLoad.getPropulsionPower(harvester)
    return state.powerKw * RMS_Fluids.KW_TO_HP / state.enginePowerHp, false, motion * RMS_Fluids.KW_TO_HP / state.enginePowerHp
end

---Follows the harvest load: the figure of the harvesting mod, else the machine filling and emptying with the crop
-- @param table harvester harvester
-- @param float dt time since the last tick (ms)
local function updateHarvestLoad(harvester, dt)
    local spec = harvester.spec_rmsHarvestLoad
    local load, isFromMod, motionLoad = RMS_HarvestLoad.getHarvestLoad(harvester)
    if load == nil or not harvester:getIsTurnedOn() then
        spec.measuredLoad, spec.cropLoad, spec.askedLoad = nil, nil, nil
        return
    end
    local state = harvester.spec_RealisticMechanicalSystems ~= nil and harvester.spec_RealisticMechanicalSystems.harvestState or nil
    spec.holdsAccessories = harvester.rootVehicle == harvester and (isFromMod or state.kind == "grain")
    spec.isMotionApart = harvester.rootVehicle == harvester and not isFromMod and not state.isWholeMachine
    local C = RMS_Config.CORE.HARVEST_FACTOR_DATA
    local step = dt * 0.001 / C.FILL_TIME
    if isFromMod and load > 0 then
        spec.measuredLoad, spec.cropLoad, spec.askedLoad = nil, load, load
        return
    end
    if not isFromMod then
        spec.measuredLoad = (spec.measuredLoad or 0) * (1 - C.LOAD_TICK_SHARE) + load * C.LOAD_TICK_SHARE
    end
    -- the crop fills and empties the machine, moving it costs at once
    local crop = spec.cropLoad or 0
    crop = crop + math.clamp((spec.measuredLoad or 0) - crop, -step, step)
    spec.cropLoad = crop > 0 and crop or nil
    spec.askedLoad = spec.cropLoad ~= nil and spec.cropLoad + (motionLoad or 0) or nil
end

---Called on update tick
-- @param float dt time since the last tick (ms)
function RMS_HarvestLoad:onUpdateTick(dt)
    updateHarvestLoad(self, dt)
end

---Returns the harvest load of an engine, its harvesters' together
-- @param table vehicle motorized vehicle
-- @return float? load harvest load over the rated engine power, nil while no harvest loads the engine
-- @return boolean holdsAccessories true when the load holds the engine's accessories
-- @return boolean holdsMotion true when the load holds moving the machine
function RMS_HarvestLoad.getEngineLoad(vehicle)
    local load, holdsAccessories, holdsMotion = nil, true, true
    for _, child in ipairs(vehicle.childVehicles) do
        local spec = child.spec_rmsHarvestLoad
        if spec ~= nil and spec.askedLoad ~= nil then
            local isMotionApart = child == vehicle and spec.isMotionApart
            load = (load or 0) + (isMotionApart and spec.cropLoad or spec.askedLoad)
            holdsAccessories = holdsAccessories and spec.holdsAccessories
            holdsMotion = holdsMotion and not isMotionApart
        end
    end
    return load, holdsAccessories, holdsMotion
end
