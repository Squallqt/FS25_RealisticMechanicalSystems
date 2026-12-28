-- Copyright © 2026 Squallqt. All rights reserved.

---Draft and PTO power of the tools, by family
RMS_ToolPower = {}

local ROTOR_CATEGORIES = { POWERHARROWS = true, SPADERS = true }
local FORESTRY_MULCHER_CATEGORIES = { FORESTRYMULCHERS = true }
local CULTIVATOR_CATEGORIES = { CULTIVATORS = true }
local SEED_TANK_CATEGORIES = { SEEDTANKS = true }
local SPREADER_CATEGORIES = { FERTILIZERSPREADERS = true }
local SPRAYER_CATEGORIES = { SPRAYERS = true }
local MANURE_SPREADER_CATEGORIES = { MANURESPREADERS = true }
local RICE_PLANTER_CATEGORIES = { RICEPLANTERS = true }
local SEEDING_KINDS = { SEEDERS = "drill", PLANTERS = "planter", POTATOPLANTING = "planter", VEGETABLEPLANTERS = "vegetable" }

local baleMassPerLiter = {}

---
function RMS_ToolPower.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(PowerConsumer, specializations)
end

---
function RMS_ToolPower.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getConsumedPtoTorque", RMS_ToolPower.getConsumedPtoTorque)
end

---
function RMS_ToolPower.registerEventListeners(vehicleType)
    SpecializationUtil.registerEventListener(vehicleType, "onLoad", RMS_ToolPower)
    SpecializationUtil.registerEventListener(vehicleType, "onPostAttach", RMS_ToolPower)
    SpecializationUtil.registerEventListener(vehicleType, "onUpdate", RMS_ToolPower)
    SpecializationUtil.registerEventListener(vehicleType, "onWorkModeChanged", RMS_ToolPower)
end

---
function RMS_ToolPower:onLoad(savegame)
    local spec = self.spec_rmsToolPower
    spec.width = RMS_Utils.getWorkingWidth(self)
    spec.isRotor = RMS_Drivetrain.getIsInCategories(self, ROTOR_CATEGORIES)
        or self.spec_cultivator ~= nil and self.spec_cultivator.isPowerHarrow
    spec.isForestryMulcher = RMS_Drivetrain.getIsInCategories(self, FORESTRY_MULCHER_CATEGORIES)
    spec.isCultivator = RMS_Drivetrain.getIsInCategories(self, CULTIVATOR_CATEGORIES)
    spec.isSeedTank = RMS_Drivetrain.getIsInCategories(self, SEED_TANK_CATEGORIES)
    spec.hasSeedFan = self.spec_sowingMachine ~= nil and not spec.isRotor and not RMS_Drivetrain.getIsInCategories(self, RICE_PLANTER_CATEGORIES)
    local storeItem = g_storeManager:getItemByXMLFilename(self.configFileName)
    spec.seedingKind = RMS_Drivetrain.getCategoryValue(self, SEEDING_KINDS)
    local neededPower = storeItem ~= nil and storeItem.specs.neededPower or nil
    spec.shopPowerHp = neededPower ~= nil and (neededPower.config[self.configurations.powerConsumer or 1] or neededPower.base) or nil
    spec.depths = {}
    spec.intake = { samples = {}, liters = 0 }
    spec.ptoPower = nil
    if self.spec_sprayer ~= nil then
        spec.sprayerKind = RMS_Drivetrain.getIsInCategories(self, SPREADER_CATEGORIES) and "solid"
            or RMS_Drivetrain.getIsInCategories(self, SPRAYER_CATEGORIES) and "liquid"
            or RMS_Drivetrain.getIsInCategories(self, MANURE_SPREADER_CATEGORIES) and "manure" or nil
    end
    if self.spec_forageWagon ~= nil then
        local C = RMS_Config.MACHINE.TOOL_POWER
        spec.fullIntake = self.spec_forageWagon.maxPickupLitersPerSecond
            * g_fillTypeManager:getFillTypeByIndex(FillType.GRASS_WINDROW).massPerLiter * C.DRY_MATTER.GRASS_WINDROW
        spec.wagonSize = spec.shopPowerHp ~= nil and spec.shopPowerHp > 0 and spec.shopPowerHp / C.FORAGE_WAGON.SHOP_POWER or 1
    end
end

---Tells whether a tool asks the effort of a real one, the setting leaving alone what has its own engine
-- @param table vehicle vehicle
-- @return boolean isRealistic false on an implement with the setting off, or on a vehicle the player left out of RMS
local function getIsRealistic(vehicle)
    local machineSpec, implementSpec = vehicle.spec_RealisticMechanicalSystems, vehicle.spec_rmsImplementGreasing
    if machineSpec ~= nil and machineSpec.playerExclusion or implementSpec ~= nil and implementSpec.isUntracked then
        return false
    end
    return vehicle.spec_motorized ~= nil or RMS_Config.MACHINE.REALISTIC_TOOL_POWER
end

---Returns the hitch a tool hangs by
-- @param table vehicle vehicle
-- @return table? joint input attacher joint, nil on a tool detached or never attached
local function getHitch(vehicle)
    return vehicle.spec_attachable ~= nil and vehicle:getActiveInputAttacherJoint() or nil
end

---Returns the soil family of the tool's draft, nil when the game's draft stays
-- @param table vehicle vehicle
-- @return string? family family of TOOL_POWER.SOIL
local function getSoilFamily(vehicle)
    local spec = vehicle.spec_rmsToolPower
    if vehicle.spec_plow ~= nil and not spec.isRotor and not spec.isForestryMulcher then
        return "plough"
    end
    local cultivator = vehicle.spec_cultivator
    if cultivator ~= nil and not spec.isRotor and not spec.isForestryMulcher then
        if cultivator.isSubsoiler then
            return "subsoiler"
        elseif cultivator.useDeepMode then
            return "chisel"
        end
        return spec.isCultivator and "fieldCultivator" or "disc"
    end
    -- a rotor or a mulcher pulls only the roller behind it
    if vehicle.spec_roller ~= nil or spec.isRotor or spec.isForestryMulcher or vehicle.spec_mulcher ~= nil then
        return "roller"
    end
    if vehicle.spec_weeder ~= nil then
        return vehicle.spec_weeder.isHoeWeeder and "hoe" or "tineWeeder"
    end
    if spec.seedingKind == "planter" then
        local joint = getHitch(vehicle)
        return joint ~= nil and joint.jointType == AttacherJoints.JOINTTYPE_IMPLEMENT and "planterMounted" or "planterDrawn"
    elseif spec.seedingKind == "drill" and vehicle.spec_powerConsumer.ptoRpm > 0 then
        return "pneumaticDrill"
    elseif spec.seedingKind ~= nil then
        local widths = RMS_Config.MACHINE.TOOL_POWER.DRILL_WIDTHS
        return spec.seedingKind .. (spec.width < widths[1] and "Narrow" or spec.width <= widths[2] and "Medium" or "Wide")
    end
    return nil
end

---Returns the working units of a family, tines or metres
-- @param table family soil family
-- @param float width working width (m)
-- @return float units units
local function getUnits(family, width)
    return family.spacing ~= nil and width / family.spacing or width
end

---Returns the depth a family works, bounded by the shop power
-- @param table vehicle vehicle
-- @param string name family name
-- @return float depth depth (cm)
local function getDepth(vehicle, name)
    local spec = vehicle.spec_rmsToolPower
    local depth = spec.depths[name]
    if depth == nil then
        local C = RMS_Config.MACHINE.TOOL_POWER
        local family = C.SOIL[name]
        depth = family.depth
        if spec.shopPowerHp ~= nil and spec.shopPowerHp > 0 and family.depth > 1 then
            local v = family.typicalSpeed
            local draft = spec.shopPowerHp / RMS_Fluids.KW_TO_HP * C.ENGINE_TO_DRAWBAR / (v / 3.6) * 1000
            depth = math.min(depth, draft / (family.F * (family.A + family.B * v + family.C * v * v) * getUnits(family, spec.width)))
        end
        spec.depths[name] = depth
    end
    return depth
end

---Returns the litres per second a fill unit took in over a window
-- @param table vehicle vehicle
-- @param integer fillUnitIndex fill unit
-- @param float window window (ms)
-- @return float rate rate (l/s)
local function getIntakeRate(vehicle, fillUnitIndex, window)
    local intake = vehicle.spec_rmsToolPower.intake
    local level = vehicle:getFillUnitFillLevel(fillUnitIndex)
    local gain = intake.lastLevel ~= nil and math.max(level - intake.lastLevel, 0) or 0
    intake.lastLevel = level
    local samples = intake.samples
    samples[#samples + 1] = { g_time, intake.liters }
    intake.liters = intake.liters + gain
    while samples[1][1] < g_time - window do
        table.remove(samples, 1)
    end
    -- between two totals, a window without intake gives exactly 0
    return (intake.liters - samples[1][2]) / (window / 1000)
end

---Returns the mass of a litre baled into the game's bale of a crop
-- @param string? xmlFilename bale file
-- @param integer fillTypeIndex fill type
-- @return float massPerLiter mass (t/l), 0 when the bale holds no such crop
local function getBaleMassPerLiter(xmlFilename, fillTypeIndex)
    if xmlFilename == nil then
        return 0
    end
    local key = xmlFilename .. "|" .. fillTypeIndex
    if baleMassPerLiter[key] == nil then
        baleMassPerLiter[key] = 0
        local xmlFile = XMLFile.load("rmsBale", xmlFilename)
        xmlFile:iterate("bale.fillTypes.fillType", function(_, path)
            local capacity = xmlFile:getFloat(path .. "#capacity", 0)
            if g_fillTypeManager:getFillTypeIndexByName(xmlFile:getString(path .. "#name")) == fillTypeIndex and capacity > 0 then
                baleMassPerLiter[key] = xmlFile:getFloat(path .. "#mass", 500) / 1000 / capacity
            end
        end)
        xmlFile:delete()
    end
    return baleMassPerLiter[key]
end

---Returns the power of a baler, by ram stroke up to a full rate or by chamber filling
-- @param table vehicle vehicle
-- @return float? power power (kW), nil for a crop without a figure
local function getBalerPower(vehicle)
    local C = RMS_Config.MACHINE.TOOL_POWER
    local spec = vehicle.spec_rmsToolPower
    local baler = vehicle.spec_baler
    local fillTypeIndex = vehicle:getFillUnitFillType(baler.fillUnitIndex)
    if fillTypeIndex ~= FillType.UNKNOWN then
        spec.lastFillTypeIndex = fillTypeIndex
    end
    local fillTypeName = g_fillTypeManager:getFillTypeNameByIndex(spec.lastFillTypeIndex)
    if baler.isRoundBaler then
        local R = C.ROUND_BALER
        local rate = getIntakeRate(vehicle, baler.fillUnitIndex, C.INTAKE_WINDOW)
        if rate <= 0 then
            return R.EMPTY
        end
        local full = R.FULL[fillTypeName]
        if full == nil then
            return nil
        end
        return R.START + (full - R.START) * vehicle:getFillUnitFillLevel(baler.fillUnitIndex) / vehicle:getFillUnitCapacity(baler.fillUnitIndex)
    end

    local S = C.SQUARE_BALER
    local stroke = spec.stroke
    if stroke == nil then
        stroke = { animTime = 0, startTime = g_time, period = S.PERIOD }
        spec.stroke = stroke
    end
    local animation = vehicle.spec_turnOnVehicle.turnedOnAnimations[1]
    if animation ~= nil and animation.name ~= nil then
        local animTime = vehicle:getAnimationTime(animation.name)
        if animTime < stroke.animTime - 0.5 then
            stroke.period, stroke.startTime = g_time - stroke.startTime, g_time
        end
        stroke.animTime = animTime
    end
    local rate = getIntakeRate(vehicle, baler.fillUnitIndex, math.max(C.INTAKE_WINDOW, 2 * stroke.period))
    local tonsPerHour = rate * getBaleMassPerLiter(baler.currentBaleXMLFilename, spec.lastFillTypeIndex or FillType.UNKNOWN) * 3600
    local average = (S.BASE + S.PER_TON * math.min(tonsPerHour, S.FULL_RATE)) * (fillTypeName == "STRAW" and S.STRAW_MULTIPLIER or 1)
    return average / S.PEAK_SHARE * math.exp(-(g_time - stroke.startTime) / (S.DECAY * stroke.period))
end

---Returns the power of a forage wagon by its share of a full intake of grass and its size, or of its unloading
-- @param table vehicle vehicle
-- @return float? power power (kW), nil for a crop without a figure
local function getForageWagonPower(vehicle)
    local C = RMS_Config.MACHINE.TOOL_POWER
    local F = C.FORAGE_WAGON
    local forageWagon = vehicle.spec_forageWagon
    local rate = getIntakeRate(vehicle, forageWagon.fillUnitIndex, C.INTAKE_WINDOW)
    if vehicle.getDischargeState ~= nil and vehicle:getDischargeState() ~= Dischargeable.DISCHARGE_STATE_OFF then
        return F.UNLOADING
    elseif rate <= 0 then
        return F.EMPTY
    end
    local fillTypeIndex = forageWagon.workAreaParameters.forcedFillType
    if fillTypeIndex == FillType.UNKNOWN then
        fillTypeIndex = vehicle:getFillUnitFillType(forageWagon.fillUnitIndex)
    end
    local dryMatter = C.DRY_MATTER[g_fillTypeManager:getFillTypeNameByIndex(fillTypeIndex)]
    if dryMatter == nil then
        return nil
    end
    local intake = rate * g_fillTypeManager:getFillTypeByIndex(fillTypeIndex).massPerLiter * dryMatter
    local spec = vehicle.spec_rmsToolPower
    -- the pickup of the game has no limit, only the power stops at a full intake
    return (F.BASE + (F.FULL - F.BASE) * math.min(intake / spec.fullIntake, 1)) * spec.wagonSize
end

---Returns the power of a spreader or sprayer by what it spreads
-- @param table vehicle vehicle
-- @return float power power (kW)
local function getSprayerPower(vehicle)
    local C = RMS_Config.MACHINE.TOOL_POWER
    local kind = vehicle.spec_rmsToolPower.sprayerKind
    local litersPerMinute = vehicle.spec_sprayer.workAreaParameters.usagePerMin
    if kind == "liquid" then
        return litersPerMinute * C.SPRAYER_PRESSURE / 600 / C.SPRAYER_PUMP_EFFICIENCY
    end
    local fillType = g_fillTypeManager:getFillTypeByIndex(vehicle:getFillUnitFillType(vehicle:getSprayerFillUnitIndex()))
    local tonsPerMinute = litersPerMinute * fillType.massPerLiter
    if kind == "solid" then
        return C.SPREADER_PER_KG_MIN * tonsPerMinute * 1000
    end
    return C.MANURE_SPREADER_PER_TON * tonsPerMinute * 60
end

---Returns the PTO power of the tool's family, nil when the game's power stays
-- @param table vehicle vehicle
-- @return float? power power (kW)
local function getPtoPower(vehicle)
    local C = RMS_Config.MACHINE.TOOL_POWER
    local spec = vehicle.spec_rmsToolPower
    if vehicle.spec_baler ~= nil then
        return getBalerPower(vehicle)
    elseif vehicle.spec_forageWagon ~= nil then
        return getForageWagonPower(vehicle)
    elseif vehicle.spec_mixerWagon ~= nil then
        local tons = 0
        for _, entry in ipairs(vehicle.spec_mixerWagon.mixerWagonFillTypes) do
            tons = tons + entry.fillLevel * g_fillTypeManager:getFillTypeByIndex(next(entry.fillTypes)).massPerLiter
        end
        return C.MIXER.EMPTY + C.MIXER.PER_TON * tons
    elseif spec.sprayerKind ~= nil then
        return getSprayerPower(vehicle)
    elseif spec.isSeedTank or spec.hasSeedFan then
        return C.SEED_FAN
    elseif vehicle.spec_strawBlower ~= nil then
        return C.STRAW_BLOWER
    elseif spec.width <= 0 then
        return nil
    elseif spec.isRotor or vehicle.spec_stonePicker ~= nil then
        return spec.width * (C.ROTOR.EMPTY + C.ROTOR.PER_SPEED * math.abs(vehicle:getLastSpeed()) / 3.6)
    elseif spec.isForestryMulcher or vehicle.spec_mulcher ~= nil then
        return C.WIDTH_POWER.mulcher * spec.width
    elseif vehicle.spec_mower ~= nil and vehicle.spec_combine == nil then
        return C.WIDTH_POWER.mower * spec.width
    elseif vehicle.spec_tedder ~= nil then
        return C.WIDTH_POWER.tedder * spec.width
    elseif vehicle.spec_windrower ~= nil then
        return C.WIDTH_POWER.windrower * spec.width
    end
    return nil
end

---Returns the soil family RMS computes the draft of a tool by
-- @param table vehicle vehicle
-- @return string? family family of TOOL_POWER.SOIL, nil when the game's draft stays
function RMS_ToolPower.getDraftFamily(vehicle)
    local spec = vehicle.spec_rmsToolPower
    return spec.isRealistic and spec.width > 0 and getSoilFamily(vehicle) or nil
end

---Returns the PTO power RMS computes for a tool
-- @param table vehicle vehicle
-- @return float? power power (kW), nil when the game's power stays
function RMS_ToolPower.getRealisticPtoPower(vehicle)
    local spec = vehicle.spec_rmsToolPower
    return spec.isRealistic and spec.ptoPower or nil
end

---Switches a tool between the draft of RMS and the one of the game
-- @param table vehicle vehicle
local function refreshEffortSource(vehicle)
    local spec, powerConsumer = vehicle.spec_rmsToolPower, vehicle.spec_powerConsumer
    spec.isRealistic = getIsRealistic(vehicle)
    if spec.isRealistic then
        local joint = getHitch(vehicle)
        if joint ~= nil and powerConsumer.forceNode ~= nil and getSoilFamily(vehicle) == "plough" then
            spec.gameForceNode = spec.gameForceNode or powerConsumer.forceNode
            powerConsumer.forceNode = joint.rootNode
        end
        return
    end
    if spec.gameForce ~= nil then
        powerConsumer.maxForce, spec.gameForce = spec.gameForce, nil
    end
    if spec.gameForceNode ~= nil then
        powerConsumer.forceNode, spec.gameForceNode = spec.gameForceNode, nil
    end
end

---
function RMS_ToolPower:onPostAttach(attacherVehicle, inputJointDescIndex, jointDescIndex, loadFromSavegame)
    refreshEffortSource(self)
end

---
function RMS_ToolPower:onWorkModeChanged(workMode, oldWorkMode)
    local spec = self.spec_rmsToolPower
    if spec.gameForce ~= nil and workMode.forceScale ~= nil then
        spec.gameForce = self.spec_powerConsumer.maxForce
    end
end

---
function RMS_ToolPower:onUpdate(dt, isActiveForInput, isActiveForInputIgnoreSelection, isSelected)
    local spec = self.spec_rmsToolPower
    local powerConsumer = self.spec_powerConsumer
    if getIsRealistic(self) ~= spec.isRealistic then
        refreshEffortSource(self)
    end
    local name = RMS_ToolPower.getDraftFamily(self)
    if name ~= nil and powerConsumer.forceNode ~= nil then
        local multiplier = self:getPowerMultiplier()
        if multiplier > 0 then
            local family = RMS_Config.MACHINE.TOOL_POWER.SOIL[name]
            local speed = math.abs(self:getLastSpeed())
            local draft = family.F * (family.A + family.B * speed + family.C * speed * speed) * getUnits(family, spec.width)
                * getDepth(self, name) / 1000
            spec.gameForce = spec.gameForce or powerConsumer.maxForce
            powerConsumer.maxForce = draft / multiplier
        end
    end
    if powerConsumer.ptoRpm > 0 then
        spec.ptoPower = getPtoPower(self)
    end
end

---
function RMS_ToolPower:getConsumedPtoTorque(superFunc, expected, ignoreTurnOnPeak)
    local power = RMS_ToolPower.getRealisticPtoPower(self)
    if power == nil then
        return superFunc(self, expected, ignoreTurnOnPeak)
    end
    local powerConsumer = self.spec_powerConsumer
    if not (self:getDoConsumePtoPower() or expected == true) or powerConsumer.ptoRpm <= 0.001 then
        return 0, 1
    end
    local peak = 1
    if ignoreTurnOnPeak ~= true then
        peak = math.max(math.clamp(powerConsumer.turnOnPeakPowerTimer / powerConsumer.turnOnPeakPowerDuration, 0, 1)
            * powerConsumer.turnOnPeakPowerMultiplier, 1)
    end
    return power / (powerConsumer.ptoRpm * math.pi / 30), powerConsumer.virtualPowerMultiplicator * peak
end
