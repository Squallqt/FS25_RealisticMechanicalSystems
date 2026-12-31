-- Copyright © 2026 Squallqt. All rights reserved.

---Air of the tyres of a vehicle: the pressure each needs and has, its leaks, and the squash, wear and grip that pressure gives
RMS_TyreAir = {}

RMS_TyreAir.LEAK = { TREAD = 1, STUBBLE = 2, STONE = 3 }
RMS_TyreAir.LOAD_SOURCE = { GUESS = 0, OTHER_TOOLS = 1, DRIVING = 2, STANDING = 3 }

local modDirectory = g_currentModDirectory

local LEAK, SOURCE = RMS_TyreAir.LEAK, RMS_TyreAir.LOAD_SOURCE
local MS_PER_DAY, MS_PER_HOUR, MS_PER_SECOND, SECONDS_PER_HOUR = 86400000, 3600000, 1000, 3600
local KMH_PER_METER_MS = 3600
local HUB_STEP = 0.001 -- m
local FULL_LOAD_STEP = 0.01 -- share
local SENT_PRESSURE_STEP = 0.1 -- bar
local GROUND_READ = 0.2 -- m
local PAIR_GAP = 0.15 -- m, how far from facing each other two wheels of an axle still stand
local MIN_WHEELBASE = 1 -- m
local WHOLE_SHARE = 0.5 -- load a wheel lacks over the one its tyres carry, from which it shows the whole of its squash
local LIFT_GAP = 0.05 -- share of its travel under which the game takes a lift as arrived
local CAB_STEP, DRAWN_STEP = 0.0001, 0.005 -- bar, less is no move of Variable Tire Pressure, less does not show
local CAB_AXLES = { "front", "rear" }
local CAB_LOWEST, CAB_HIGHEST = 0.6, 2.4 -- bar, as far as Variable Tire Pressure goes, by tenths
local HALF_TENTH = 0.05 -- bar
local CAB_SAFE_SPEED = 30 -- km/h, from which Variable Tire Pressure goes back to the pressures of roads
local AXLE_SWING = 2 -- times the lean its tyres give a vehicle, how far its front axle may swing
local WARNING_DURATION = 2000 -- ms
local TOOL_CARRIERS = { TRACTOR = true, TELEHANDLER = true, WHEEL_LOADER = true, LOADER_COMPACT = true }
local LOAD_BITS, LOAD_UNITS = 16, 1000 -- kg
local PRESSURE_BITS, PRESSURE_UNITS = 11, 100 -- hundredths of a bar
local SHOWN_BITS, SHOWN_UNITS = 7, 10 -- tenths of a bar
local DAY_TIME_BITS = 27 -- ms

---Returns a pressure to the tenth, the same for the server and every player
-- @param float pressure pressure (bar)
-- @return float pressure pressure (bar)
local function toTenth(pressure)
    return MathUtil.round(pressure * SHOWN_UNITS) / SHOWN_UNITS
end

---Tells whether a tyre loses its air through a hole
-- @param table tyre tyre
-- @return boolean isSlow true for a hole that empties it overnight, false for a cut or none
local function getIsSlowLeak(tyre)
    return tyre.leak == LEAK.TREAD or tyre.leak == LEAK.STUBBLE
end

---Returns how fast a hole empties the tyre it is made in: overnight, no slower than at the lowest pressure of fields, or for a cut at the flow
-- of an open valve
-- @param table tyre tyre, at its pressure of the moment
-- @return float rate pressure lost in an hour of the game (bar)
local function getLeakRate(tyre)
    if getIsSlowLeak(tyre) then
        return math.max(tyre.pressure, tyre.fieldPressures[1]) / RMS_Config.TYRES.PUNCTURE.SLOW_LEAK_HOURS
    end
    return RMS_TyrePressure.getRate(tyre.volume, RMS_TyrePressure.getPurgeFlow(tyre.volume)) * SECONDS_PER_HOUR
end

---Returns the axle whose pressure Variable Tire Pressure sets for a wheel
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @return string? axle front or rear, nil for a wheel it does not set
local function getCabAxle(vehicle, part)
    local spec = vehicle.spec_variableTirePressure
    local groups = spec ~= nil and spec.isConfigEnabled and spec._vtpTractorGroups or nil
    if groups == nil then
        return nil
    end
    if part.cabGroups ~= groups then
        part.cabGroups, part.cabAxle = groups, nil
        for _, axle in ipairs(CAB_AXLES) do
            for _, item in ipairs(groups[axle].wheelPhys) do
                if item.physics == part.wheels[1].wheel.physics and (spec.vtpAxleScope or "all") ~= (axle == "front" and "rear" or "front") then
                    part.cabAxle = axle
                end
            end
        end
    end
    return part.cabAxle
end

---Returns the pressures Variable Tire Pressure has for an axle
-- @param table vehicle vehicle
-- @param string axle front or rear
-- @return float low pressure of fields (bar)
-- @return float high pressure of roads (bar)
local function getCabRange(vehicle, axle)
    local isFront = axle == "front"
    local field = isFront and vehicle:vtpGetFieldPressureFront() or vehicle:vtpGetFieldPressureRear()
    local road = isFront and vehicle:vtpGetRoadPressureFront() or vehicle:vtpGetRoadPressureRear()
    return math.min(field, road), math.max(field, road)
end

---Returns the pressure a setting of Variable Tire Pressure takes an axle to
-- @param table vehicle vehicle
-- @param string axle front or rear
-- @return float goal pressure (bar)
-- @return boolean isRoad true for the one of roads, false for the one of fields
local function getCabGoal(vehicle, axle)
    local spec = vehicle.spec_variableTirePressure
    local state = spec._vtpAxleState ~= nil and spec._vtpAxleState[axle] or spec
    local isRoad = (state.isRoadMode == nil and spec or state).isRoadMode == true
    local low, high = getCabRange(vehicle, axle)
    return isRoad and high or low, isRoad
end

---Returns the pressure a factor of Variable Tire Pressure stands for on an axle
-- @param table vehicle vehicle
-- @param string axle front or rear
-- @param float factor factor from its one of fields to its one of roads
-- @return float pressure pressure (bar)
local function getFactorPressure(vehicle, axle, factor)
    local spec = vehicle.spec_variableTirePressure
    local field, road = spec.fieldDeformationFactor, spec.roadDeformationFactor
    local low, high = getCabRange(vehicle, axle)
    return low + (high - low) * (field ~= road and math.clamp((factor - field) / (road - field), 0, 1) or 1)
end

---Returns the pressure Variable Tire Pressure gives an axle
-- @param table vehicle vehicle
-- @param string axle front or rear
-- @return float pressure pressure (bar)
local function getAxlePressure(vehicle, axle)
    local spec = vehicle.spec_variableTirePressure
    local state = spec._vtpAxleState ~= nil and spec._vtpAxleState[axle] or spec
    if state ~= spec and spec._vtpUseUnifiedAxleBars and vehicle.isServer then
        return state.currentBar
    end
    return getFactorPressure(vehicle, axle, state.currentFactor or spec.currentFactor)
end

---Returns the pressure Variable Tire Pressure gives the tyres of a wheel
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @return float? pressure pressure (bar), nil for a wheel it does not set
local function getCabPressure(vehicle, part)
    local axle = getCabAxle(vehicle, part)
    return axle ~= nil and getAxlePressure(vehicle, axle) or nil
end

---Tells whether an axle has the pressure of its setting
-- @param table vehicle vehicle
-- @param string axle front or rear
-- @return boolean isThere false on its way, and for a pressure held between both settings
local function getIsAxleThere(vehicle, axle)
    return math.abs(getAxlePressure(vehicle, axle) - getCabGoal(vehicle, axle)) < CAB_STEP
end

---Tells whether the pressure of a tyre is set from the cab
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @return boolean isSet true with Variable Tire Pressure on its wheel
function RMS_TyreAir.getIsSetFromCab(vehicle, part)
    return getCabAxle(vehicle, part) ~= nil
end

---Tells whether a tyre calls for more air than Variable Tire Pressure gives
-- @param table tyre tyre
-- @return boolean isBeyond false until its wheel is weighed
function RMS_TyreAir.getIsBeyondCab(tyre)
    return tyre.roadPressure ~= nil and tyre.roadPressure > CAB_HIGHEST
end

---Returns the pressures Variable Tire Pressure is to have for an axle, those of its tyre that calls for the most
-- @param table vehicle vehicle
-- @param string axle front or rear
-- @return float low pressure of fields (bar)
-- @return float high pressure of roads (bar), both as it has them for an axle without a weighed tyre
local function getRightCabRange(vehicle, axle)
    local low, high = getCabRange(vehicle, axle)
    local hardest = nil
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        for _, tyre in ipairs(part.hasAir and getCabAxle(vehicle, part) == axle and part.tyres or {}) do
            if tyre.roadPressure ~= nil and (hardest == nil or tyre.roadPressure > hardest.roadPressure) then
                hardest = tyre
            end
        end
    end
    if hardest == nil then
        return low, high
    end
    high = math.clamp(hardest.roadPressure, CAB_LOWEST, CAB_HIGHEST)
    low = math.max(math.min(toTenth(low), hardest.fieldPressures[2]), hardest.fieldPressures[1], CAB_LOWEST)
    return math.min(low, high), high
end

---Returns what a workshop does to the pressure of a tyre
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part, weighed
-- @return float pressure pressure it has then (bar), the one of fields for an axle the cab has in that position
-- @return float road pressure of roads it has then (bar)
-- @return boolean isCabWrong true when Variable Tire Pressure has other pressures for its axle
function RMS_TyreAir.getWorkshopPressures(vehicle, part, tyre)
    local axle = getCabAxle(vehicle, part)
    if axle == nil then
        return tyre.roadPressure, tyre.roadPressure, false
    end
    local low, high = getCabRange(vehicle, axle)
    local rightLow, rightHigh = getRightCabRange(vehicle, axle)
    local isCabWrong = math.abs(toTenth(low) - rightLow) >= HALF_TENTH or math.abs(toTenth(high) - rightHigh) >= HALF_TENTH
    if RMS_TyreAir.getIsBeyondCab(tyre) then
        return tyre.roadPressure, tyre.roadPressure, isCabWrong
    end
    local _, isRoad = getCabGoal(vehicle, axle)
    return isRoad and rightHigh or rightLow, rightHigh, isCabWrong
end

---Returns the pressure a tyre comes back to once repaired: the one of the cab as it is, as long as it gives enough, else its one of roads
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part, weighed
-- @return float pressure pressure (bar)
function RMS_TyreAir.getRepairedPressure(vehicle, part, tyre)
    return not RMS_TyreAir.getIsBeyondCab(tyre) and getCabPressure(vehicle, part) or tyre.roadPressure
end

---Tells whether a tyre has its own air, whatever the cab sets
-- @param table tyre tyre
-- @return boolean isApart true after the inflator or a plug until the next setting, and always with a hole or once driven flat
function RMS_TyreAir.getIsApart(tyre)
    return tyre.isApart or tyre.leak ~= nil or tyre.isRuined
end

---Returns the pressure of a tyre whose load on roads is still to be known: the one of roads, less the air it lost
-- @param table tyre tyre
-- @return float? pressure pressure (bar), nil until its wheel is weighed for the first time
local function getUnsetPressure(tyre)
    return tyre.roadPressure ~= nil and math.max(tyre.roadPressure - (tyre.lostPressure or 0), 0) or nil
end

---Returns the pressure of a tyre
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return float? pressure pressure (bar), nil until its wheel is weighed for the first time
function RMS_TyreAir.getPressure(vehicle, part, tyre)
    local cabPressure = not RMS_TyreAir.getIsApart(tyre) and getCabPressure(vehicle, part) or nil
    if cabPressure ~= nil or tyre.leak == nil or tyre.pressure == nil then
        return cabPressure or tyre.pressure or getUnsetPressure(tyre)
    end
    return math.max(tyre.pressure - tyre.leakRate * math.max(RMS_Thermal.getWorldTimeMS() - tyre.leakStart, 0) / MS_PER_HOUR, 0)
end

---Gives a tyre its pressure of the moment, its leak going on from there
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @param float change pressure added (bar)
local function rebase(vehicle, part, tyre, change)
    tyre.pressure, tyre.lostPressure = math.max(RMS_TyreAir.getPressure(vehicle, part, tyre) + change, 0), nil
    tyre.leakStart = tyre.leak ~= nil and RMS_Thermal.getWorldTimeMS() or nil
end

---Leaves a tyre at the air it has, apart from Variable Tire Pressure until its next setting
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return boolean isLeaving false for a tyre apart already, and for one of a wheel the cab does not set
local function leaveCab(vehicle, part, tyre)
    if RMS_TyreAir.getIsApart(tyre) or getCabAxle(vehicle, part) == nil then
        return false
    end
    rebase(vehicle, part, tyre, 0)
    tyre.isApart = true
    return true
end

---Returns the load the tyres of a wheel carry together, those without air left out
-- @param table part tyre part of RMS_TyreWear
-- @param function getTyreLoad called with a tyre, returns the load it carries (t)
-- @return float load load (t)
local function getCarriedLoad(part, getTyreLoad)
    local load, count = 0, 0
    for _, tyre in ipairs(part.tyres) do
        local tyreLoad = getTyreLoad(tyre)
        if tyreLoad > 0 then
            load, count = load + tyreLoad, count + 1
        end
    end
    return count > 1 and load * RMS_Config.TYRES.PRESSURE.DUAL_LOAD_SHARE or load
end

---Tells whether the loads of a wheel are known, at rest and on roads
-- @param table part tyre part of RMS_TyreWear
-- @return boolean isWeighed false until it is weighed for the first time
local function getIsWeighed(part)
    return part.restLoad ~= nil and part.fullLoad ~= nil
end

---Returns the load a tyre is rated for under its wheel, twin tyres sharing it by what each may carry
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @param float? load load of the wheel (t), the heaviest on roads when nil
-- @return float load load (t)
local function getRatedLoad(part, tyre, load)
    local share = tyre.loadTable.top / part.allowedLoad
    return (load or part.fullLoad) * share / (#part.tyres > 1 and RMS_Config.TYRES.PRESSURE.DUAL_LOAD_SHARE or 1)
end

---Returns the speed a tyre is rated for on roads
-- @param table vehicle vehicle
-- @param table tyre tyre
-- @return float speed speed (km/h)
local function getRoadSpeed(vehicle, tyre)
    local C = RMS_Config.TYRES.PRESSURE
    local speed = vehicle.spec_rmsTyreWear.topSpeed or tyre.isTruckTyre and C.TRUCK_SPEED or C.TOWED_SPEED
    return math.min(speed, RMS_TyrePressure.getTopSpeed(tyre.loadTable))
end

---Returns the pressure of roads of a tyre: the one its load calls for, with some more under a trailer, within its table and a top of its own
-- @param table vehicle vehicle
-- @param table tyre tyre
-- @param float load load (t)
-- @return float pressure pressure (bar)
local function getRoadPressure(vehicle, tyre, load)
    local C, pressures = RMS_Config.TYRES, tyre.loadTable.pressures
    local pressure = RMS_TyrePressure.getPressure(tyre.loadTable, load, getRoadSpeed(vehicle, tyre))
    if not vehicle.spec_rmsTyreWear.isTrailed then
        return pressure
    end
    return math.max(math.min(pressure + C.PRESSURE.TOWED_ROAD_EXTRA, pressures[#pressures], C.PRESSURE.TOWED_ROAD_TOP), pressure)
end

---Works out the pressures the load of a wheel calls for, a tyre never weighed on roads before then having the one of roads
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
local function updateRightPressures(vehicle, part)
    local C = RMS_Config.TYRES.PRESSURE
    for _, tyre in ipairs(part.tyres) do
        local load = getRatedLoad(part, tyre)
        tyre.roadPressure = toTenth(getRoadPressure(vehicle, tyre, load))
        tyre.fieldPressures = {}
        for index, fieldSpeed in ipairs(C.FIELD_SPEEDS) do
            tyre.fieldPressures[index] = part.isRoadOnly and tyre.roadPressure
                or math.min(math.max(toTenth(RMS_TyrePressure.getPressure(tyre.loadTable, load, fieldSpeed)), C.FIELD_MIN), tyre.roadPressure)
        end
        -- some tables start higher at the lowest speed, that never needs more air
        tyre.fieldPressures[1] = math.min(tyre.fieldPressures[1], tyre.fieldPressures[2])
        if part.fullSource > SOURCE.GUESS and tyre.pressure == nil then
            tyre.pressure, tyre.lostPressure = getUnsetPressure(tyre), nil
        end
    end
end

---Returns the pressure factors of the wear of a wheel: its load against its tyres at their highest pressure, and its load against the
-- pressure they have
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param float speed speed of the vehicle (km/h)
-- @return float overload load over the one allowed at this speed
-- @return float lack load the right pressure carries over the one of the pressure they have
function RMS_TyreAir.getWearRatios(vehicle, part, speed)
    if not getIsWeighed(part) then
        return 1, 1
    end
    if vehicle.spec_rmsTyreWear.topSpeed ~= nil then
        speed = math.min(speed, getRoadSpeed(vehicle, part.tyres[1]))
    end
    local highest = getCarriedLoad(part, function(tyre)
        return RMS_TyrePressure.getLoad(tyre.loadTable, tyre.loadTable.pressures[#tyre.loadTable.pressures], speed)
    end)
    local needed = getCarriedLoad(part, function(tyre)
        return RMS_TyrePressure.getLoad(tyre.loadTable, RMS_TyrePressure.getPressure(tyre.loadTable, getRatedLoad(part, tyre), speed), speed)
    end)
    local carried = getCarriedLoad(part, function(tyre)
        return RMS_TyrePressure.getLoad(tyre.loadTable, RMS_TyreAir.getPressure(vehicle, part, tyre), speed)
    end)
    -- a wheel without any air is lost as soon as it rolls
    return part.restLoad / highest, carried > 0 and needed / carried * part.restLoad / math.max(part.fullLoad, part.restLoad) or 1
end

---Returns how the pressure of the tyres of a wheel changes its grip in a field
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @return float share grip over the one at the pressure of roads
function RMS_TyreAir.getGripShare(vehicle, part)
    local C = RMS_Config.TYRES.PRESSURE.TRACTION
    ---Returns the pull of a tractor at a pressure
    -- @param float pressure pressure (bar)
    -- @return float pull pull (kN)
    local function getPull(pressure)
        return C.limit - C.slope * math.clamp(pressure, C.low, C.high)
    end
    if not getIsWeighed(part) then
        return 1
    end
    local share = 0
    for _, tyre in ipairs(part.tyres) do
        share = share + getPull(RMS_TyreAir.getPressure(vehicle, part, tyre)) / getPull(tyre.roadPressure) / #part.tyres
    end
    return share
end

---Returns the lowest radius the air of a wheel leaves it: its rim laid on the folded tyre, by its lower edge once it leans
-- @param table part tyre part of RMS_TyreWear
-- @return float radius radius (m), the one of the wheel for a sidewall too low to fold
local function getFlatRadius(part)
    local C, physics = RMS_Config.TYRES.SQUASH, part.wheels[1].wheel.physics
    local radius = 0
    for _, tyre in ipairs(part.tyres) do
        local _, axleY = localDirectionToWorld(tyre.visualPart.node, 1, 0, 0)
        local slope = math.abs(axleY) / math.max(math.sqrt(1 - axleY * axleY), 0.2)
        local lug = (1 - RMS_TyreWear.getTreadLost(part)) * tyre.shape.height
        radius = math.max(radius, tyre.shape.rim + C.flange + C.fold + lug + C.halfRim * tyre.visualWheel.width * slope
            + tyre.visualPart.initialDeformation)
    end
    return math.min(radius, physics.radiusOriginal)
end

---Returns how much lower than drawn by the game the air of its tyres puts a wheel
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear, weighed
-- @return float drop drop (m), infinite without any air, negative over the pressure of roads
local function getDrop(vehicle, part)
    local tyre = part.tyres[1]
    local C, speed = RMS_Config.TYRES.SQUASH, getRoadSpeed(vehicle, tyre)
    local carried = getCarriedLoad(part, function(other)
        return RMS_TyrePressure.getStandingLoad(other.loadTable, RMS_TyreAir.getPressure(vehicle, part, other), speed)
    end)
    if carried <= 0 then
        return math.huge
    end
    local right = getCarriedLoad(part, function(other)
        return RMS_TyrePressure.getStandingLoad(other.loadTable, other.roadPressure, speed)
    end)
    local squash = C.share * (tyre.visualWheel.radius - tyre.shape.rim) * part.restLoad
    -- the share of its squash the game leaves out shows as its air goes
    local hidden = C.WHOLE_KINDS[part.kind] and math.max(squash / right - tyre.visualPart.initialDeformation, 0) or 0
    return squash * (1 / carried - 1 / right) + hidden * math.clamp((right / carried - 1) / WHOLE_SHARE, 0, 1)
end

---Returns how much lower than its radius the air of its tyres is to put the hub of a wheel
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @return float drop drop (m), negative to stand higher
local function getTargetDrop(vehicle, part)
    if not getIsWeighed(part) then
        return 0
    end
    local rise = math.huge
    for _, tyre in ipairs(part.tyres) do
        -- higher than the squash the game draws, its tyre would leave the ground
        rise = math.min(rise, tyre.visualPart.initialDeformation)
    end
    local drop = math.max(getDrop(vehicle, part), -rise)
    return math.abs(drop) < HUB_STEP and 0 or math.min(drop, part.wheels[1].wheel.physics.radiusOriginal - getFlatRadius(part))
end

---Returns the joint of the front axle the game blocks under a front loader, on the server
-- @param table vehicle vehicle
-- @return table? joint component joint, nil on a front axle that swings
function RMS_TyreAir.getBlockedAxle(vehicle)
    local spec = vehicle.spec_frontloaderAttacher
    if not vehicle.isServer or spec == nil or spec.rotLimit == nil then
        return nil
    end
    for _, implement in ipairs(vehicle:getAttachedImplements()) do
        if vehicle:getAttacherJointByJointDescIndex(implement.jointDescIndex).jointType == AttacherJoints.JOINTTYPE_ATTACHABLEFRONTLOADER then
            return vehicle.componentJoints[spec.frontAxisJoint]
        end
    end
    return nil
end

---Lets the front axle the game blocks under a front loader swing as its tyres make a vehicle lean, on the server
-- @param table vehicle vehicle
function RMS_TyreAir.freeAxle(vehicle)
    local joint = RMS_TyreAir.getBlockedAxle(vehicle)
    if joint == nil then
        return
    end
    local lean = 0
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        if part.partner ~= nil and part.side > 0 then
            lean = math.max(lean, math.atan(math.abs(part.drop - part.partner.drop) / (part.side - part.partner.side)))
        end
    end
    for axis = 1, 3 do
        local limit = math.min(lean * AXLE_SWING, vehicle.spec_frontloaderAttacher.rotLimit[axis])
        vehicle:setComponentJointRotLimit(joint, axis, -limit, limit)
    end
end

---Moves the hub of a wheel with the air of its tyres and squashes them as much
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param float drop height it comes down by once its load presses it (m), negative to stand higher than its radius
local function setDrop(vehicle, part, drop)
    if drop ~= part.drop then
        part.drop = drop
        vehicle:raiseActive()
        if vehicle.isServer and vehicle.isAddedToPhysics then
            vehicle:wakeUp()
            RMS_TyreAir.freeAxle(vehicle)
        end
    end
    RMS_TyreLook.raise(part, math.max(-drop, 0))
    RMS_TyreLook.squash(part, math.max(drop, 0))
end

---Follows the air of the wheels of a vehicle while it moves, each coming down or up at the pace of its tyres
local Follower = {}
local Follower_mt = { __index = Follower }

---Loads the noise of the air a tyre loses, where it stands
-- @param table vehicle vehicle
-- @param table tyre leaking tyre
-- @return table sample sample
local function loadLeakSample(vehicle, tyre)
    local soundsFile = loadXMLFile("rmsSounds", modDirectory .. "sounds/rms_sounds.xml")
    local source = g_soundManager:loadSampleFromXML(soundsFile, "sounds", getIsSlowLeak(tyre) and "tyreLeak" or "tyreCut", modDirectory,
        vehicle.components, 0, AudioGroup.VEHICLE, vehicle.i3dMappings)
    delete(soundsFile)
    local sample = g_soundManager:cloneSample(source, tyre.visualPart.node)
    g_soundManager:deleteSample(source)
    return sample
end

---Makes the leaks of a wheel heard while they last
-- @param table part tyre part of RMS_TyreWear
-- @return boolean isLeaking false once its tyres with a hole are empty
function Follower:followLeaks(part)
    local isLeaking = false
    for _, tyre in ipairs(part.tyres) do
        local isHeard = tyre.leak ~= nil and RMS_TyreAir.getPressure(self.vehicle, part, tyre) > 0
        if isHeard and self.vehicle.isClient and self.samples[tyre] == nil then
            self.samples[tyre] = loadLeakSample(self.vehicle, tyre)
            g_soundManager:playSample(self.samples[tyre])
        elseif not isHeard and self.samples[tyre] ~= nil then
            g_soundManager:deleteSample(self.samples[tyre])
            self.samples[tyre] = nil
        end
        isLeaking = isLeaking or isHeard
    end
    return isLeaking
end

---
function Follower:update(dt)
    local reach = RMS_Config.TYRES.SQUASH.speed * dt / MS_PER_SECOND
    for part in pairs(self.parts) do
        local gap = getTargetDrop(self.vehicle, part) - part.drop
        local isStep = math.abs(gap) >= HUB_STEP
        setDrop(self.vehicle, part, part.drop + (isStep and math.clamp(gap, -reach, reach) or 0))
        if not self:followLeaks(part) and not isStep then
            self.parts[part] = nil
        end
    end
    if next(self.parts) == nil then
        RMS_TyreAir.release(self.vehicle)
    end
end

---Follows the air of a wheel from now on, until it is settled
-- @param table vehicle vehicle
-- @param table? part tyre part of RMS_TyreWear, every one of the vehicle when nil
function RMS_TyreAir.follow(vehicle, part)
    local spec = vehicle.spec_rmsTyreWear
    if spec.airFollower == nil then
        spec.airFollower = setmetatable({ vehicle = vehicle, parts = {}, samples = {} }, Follower_mt)
        g_currentMission:addUpdateable(spec.airFollower)
    end
    if part ~= nil then
        spec.airFollower.parts[part] = true
        return
    end
    for _, other in ipairs(spec.parts) do
        spec.airFollower.parts[other] = other.hasAir or nil
    end
end

---Leaves the air of a vehicle as it is
-- @param table vehicle vehicle
function RMS_TyreAir.release(vehicle)
    local spec = vehicle.spec_rmsTyreWear
    if spec.airFollower ~= nil then
        g_currentMission:removeUpdateable(spec.airFollower)
        g_soundManager:deleteSamples(spec.airFollower.samples)
        spec.airFollower = nil
    end
end

---Puts the wheels of a vehicle at the height of their air at once
-- @param table vehicle vehicle
function RMS_TyreAir.settle(vehicle)
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        if part.hasAir then
            setDrop(vehicle, part, getTargetDrop(vehicle, part))
            part.wheels[1].wheel.physics.rmsSquash = part.drop
        end
    end
end

---Has Variable Tire Pressure draw the wheels it sets
-- @param table vehicle vehicle
-- @param boolean isRound true as at its pressure of roads, false at the one it shows
local function drawFromCab(vehicle, isRound)
    local spec = vehicle.spec_variableTirePressure
    for axle, group in pairs(spec ~= nil and spec.isConfigEnabled and spec._vtpTractorGroups or {}) do
        local state = spec._vtpAxleState ~= nil and spec._vtpAxleState[axle] or spec
        vehicle:vtpApplyPressure(true, isRound and spec.roadDeformationFactor or state.currentFactor, group.wheelPhys, group.tireVisualParts,
            isRound or state.isRoadMode)
    end
end

---Takes the wheels of a vehicle back from the drawing of Variable Tire Pressure once it is followed again
-- @param table vehicle vehicle
-- @param boolean isFollowed false for a vehicle left out
function RMS_TyreAir.takeFromCab(vehicle, isFollowed)
    local spec = vehicle.spec_rmsTyreWear
    if not isFollowed or spec.isAirFollowed ~= false then
        return
    end
    drawFromCab(vehicle, true)
    for _, part in ipairs(spec.parts) do
        if part.hasAir then
            -- its own squash stays on a tyre until the wheel moves
            RMS_TyreLook.drawLoad(part)
        end
    end
end

---Follows the air of a vehicle, or gives its wheels back to the game once it is left out
-- @param table vehicle vehicle
-- @param boolean isFollowed false for a vehicle left out
function RMS_TyreAir.refresh(vehicle, isFollowed)
    local spec = vehicle.spec_rmsTyreWear
    if isFollowed and spec.hasAir then
        RMS_TyreAir.follow(vehicle)
    else
        RMS_TyreAir.release(vehicle)
    end
    if spec.isAirFollowed == isFollowed then
        return
    end
    spec.isAirFollowed = isFollowed
    for _, part in ipairs(spec.parts) do
        if part.hasAir then
            if not isFollowed then
                setDrop(vehicle, part, 0)
            end
            -- the grip Variable Tire Pressure adds comes and goes with the following
            part.wheels[1].wheel.physics.isFrictionDirty = true
        end
    end
    if not isFollowed then
        drawFromCab(vehicle, false)
    end
end

---Returns the wheels and tyres of a list of Variable Tire Pressure that RMS does not draw
-- @param table vehicle vehicle
-- @param table wheels wheels of Variable Tire Pressure
-- @param table visualParts tyres of the game on them
-- @return table left wheels and visualParts left to it
local function getWheelsLeft(vehicle, wheels, visualParts)
    local spec = vehicle.spec_rmsTyreWear
    local left = spec.wheelsLeft[wheels]
    if left == nil then
        left = { wheels = {}, visualParts = {} }
        spec.wheelsLeft[wheels] = left
        for _, item in ipairs(wheels) do
            if item.physics.rmsPart == nil then
                table.insert(left.wheels, item)
            end
        end
        local isDrawn = {}
        for _, part in ipairs(spec.parts) do
            for _, tyre in ipairs(part.hasAir and part.tyres or {}) do
                isDrawn[tyre.visualPart] = true
            end
        end
        for _, visualPart in ipairs(visualParts) do
            if not isDrawn[visualPart] then
                table.insert(left.visualParts, visualPart)
            end
        end
    end
    return left
end

---Gives the screens of Variable Tire Pressure the pressure of an axle, that they do not follow by themselves
-- @param table vehicle vehicle
-- @param string axle front or rear
-- @param float pressure pressure of the axle (bar)
local function tellScreens(vehicle, axle, pressure)
    local spec = vehicle.spec_variableTirePressure
    local state = spec._vtpAxleState ~= nil and spec._vtpAxleState[axle] or nil
    if state ~= nil and not (spec._vtpUseUnifiedAxleBars and vehicle.isServer) then
        state.currentBar, state.targetBar = pressure, (getCabGoal(vehicle, axle))
    end
end

---
function RMS_TyreAir.applyCabPressure(vehicle, superFunc, isForced, factor, wheels, visualParts, ...)
    local spec, cab = vehicle.spec_rmsTyreWear, vehicle.spec_variableTirePressure
    local groups, scope = cab._vtpTractorGroups, cab.vtpAxleScope or "all"
    if not spec.isAirFollowed or groups == nil then
        superFunc(vehicle, isForced, factor, wheels, visualParts, ...)
        return
    end
    -- it knows the axle it leaves out by its own list
    local group = scope ~= "all" and groups[scope] or nil
    if group == nil or wheels == nil or wheels == group.wheelPhys then
        local left = getWheelsLeft(vehicle, wheels or group ~= nil and group.wheelPhys or cab._wheelPhys,
            visualParts or group ~= nil and group.tireVisualParts or cab.tireVisualParts)
        if #left.wheels > 0 then
            superFunc(vehicle, isForced, factor, left.wheels, left.visualParts, ...)
        end
    end
    for axle, other in pairs(groups) do
        if (group == nil or other == group) and (wheels == nil or wheels == other.wheelPhys) then
            local pressure = getAxlePressure(vehicle, axle)
            tellScreens(vehicle, axle, pressure)
            if math.abs(pressure - (spec.drawnPressures[axle] or 0)) >= DRAWN_STEP then
                spec.drawnPressures[axle] = pressure
                for _, item in ipairs(other.wheelPhys) do
                    if item.physics.rmsPart ~= nil then
                        RMS_TyreAir.follow(vehicle, item.physics.rmsPart)
                    end
                end
            end
        end
    end
end

---Tells whether the key of Variable Tire Pressure works, and asks the player for the engine when it does not
-- @param table vehicle vehicle its player drives
-- @return boolean isRunning false with the engine stopped
function RMS_TyreAir.getIsCabRunning(vehicle)
    if not RMS_TyreWear.getIsFollowed(vehicle) or vehicle.getIsMotorStarted == nil or vehicle:getIsMotorStarted() then
        return true
    end
    if not vehicle.spec_variableTirePressure._vtpNetworkApply then
        g_currentMission:showBlinkingWarning(g_i18n:getText("warning_motorNotStarted"), WARNING_DURATION)
    end
    return false
end

---Adds air to a tyre or lets some out, on the server
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @param float change pressure added (bar), negative to let air out
function RMS_TyreAir.addAir(vehicle, part, tyre, change)
    local isLeaving = leaveCab(vehicle, part, tyre)
    rebase(vehicle, part, tyre, change)
    if isLeaving then
        RMS_TyreWear.share(vehicle)
    else
        RMS_TyreAir.shareStep(vehicle, part, tyre)
    end
end

---Moves the air of a tyre as the server does, on a client, no further than the step the server sends next
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @param float change pressure added (bar), negative to let air out
function RMS_TyreAir.foreseeAir(vehicle, part, tyre, change)
    leaveCab(vehicle, part, tyre)
    local foreseen = tyre.foreseen or 0
    tyre.foreseen = math.clamp(foreseen + change, -SENT_PRESSURE_STEP, SENT_PRESSURE_STEP)
    rebase(vehicle, part, tyre, tyre.foreseen - foreseen)
    RMS_TyreAir.follow(vehicle, part)
end

---Sends the pressure of a tyre once it moved by a step, on the server
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
function RMS_TyreAir.shareStep(vehicle, part, tyre)
    local pressure = RMS_TyreAir.getPressure(vehicle, part, tyre)
    RMS_TyreAir.follow(vehicle, part)
    if tyre.sentPressure == nil or math.abs(pressure - tyre.sentPressure) >= SENT_PRESSURE_STEP then
        RMS_TyreWear.share(vehicle)
    end
end

---Makes a hole in a tyre, on the server
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @param integer leak RMS_TyreAir.LEAK
function RMS_TyreAir.puncture(vehicle, part, tyre, leak)
    leaveCab(vehicle, part, tyre)
    rebase(vehicle, part, tyre, 0)
    tyre.leak, tyre.leakStart, tyre.isPlugged = leak, RMS_Thermal.getWorldTimeMS(), false
    tyre.leakRate = getLeakRate(tyre)
    RMS_TyreWear.share(vehicle)
end

---Tells whether a tyre may be repaired
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return boolean isRepairable false for a cut, a tyre driven flat, one too old, and one without a hole
function RMS_TyreAir.getIsRepairable(vehicle, part, tyre)
    return (getIsSlowLeak(tyre) or tyre.isPlugged) and not tyre.isRuined and not RMS_TyreWear.getIsCracked(vehicle, part)
end

---Tells whether a tyre is to be replaced for a cut or for having been driven flat, whatever its tread
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return boolean isLost true for such a tyre, and for one too old to be repaired
function RMS_TyreAir.getIsLost(vehicle, part, tyre)
    return tyre.isRuined or tyre.leak == LEAK.STONE or getIsSlowLeak(tyre) and RMS_TyreWear.getIsCracked(vehicle, part)
end

---Closes the hole of a tyre, on the server
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @param boolean isPlugged true for a plug, that lasts until a workshop repairs the tyre
function RMS_TyreAir.closeHole(vehicle, part, tyre, isPlugged)
    if tyre.leak ~= nil then
        rebase(vehicle, part, tyre, 0)
        tyre.isApart = getCabAxle(vehicle, part) ~= nil
    end
    tyre.leak, tyre.leakRate, tyre.leakStart, tyre.isPlugged = nil, nil, nil, isPlugged
end

---Returns the pressure of roads of a tyre fitted or checked by a workshop
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return float? pressure pressure (bar), nil while its load on roads is only guessed: it follows the right one until then
local function getWorkshopPressure(part, tyre)
    return part.fullSource > SOURCE.GUESS and tyre.roadPressure or nil
end

---Gives a tyre the pressure of roads, or back the one of the cab as long as it gives enough, on the server
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
function RMS_TyreAir.setRoadPressure(vehicle, part, tyre)
    tyre.pressure, tyre.lostPressure = getWorkshopPressure(part, tyre), nil
    tyre.isApart = getCabAxle(vehicle, part) ~= nil and RMS_TyreAir.getIsBeyondCab(tyre)
end

---Has Variable Tire Pressure move both axles by a single factor, each between its own pressures, on the server
-- @param table vehicle vehicle
-- @param boolean isRoad true with both at their pressure of roads, false at the one of fields
local function joinAxles(vehicle, isRoad)
    local spec = vehicle.spec_variableTirePressure
    vehicle:vtpResetTractorAxleSplit(false)
    spec._vtpUseUnifiedAxleBars, spec.isRoadMode = false, isRoad
    local factor = vehicle:vtpComputeTargetFactor()
    spec.currentFactor, spec.targetFactor, spec.transitionStartFactor = factor, factor, factor
    spec._vtpActiveTransitionTimeMs, spec.transitionTimer = spec.inflateTimeMs, spec.inflateTimeMs
    vehicle:raiseDirtyFlags(spec.dirtyFlag)
end

---Tells whether an axle has its pressure of roads or goes to it, whatever setting it is told to be in
-- @param table vehicle vehicle
-- @param string axle front or rear
-- @return boolean isRising false in fields, on its way there and for a pressure held short of it
local function getIsRising(vehicle, axle)
    local spec, _, high = vehicle.spec_variableTirePressure, getCabRange(vehicle, axle)
    local state = spec._vtpAxleState ~= nil and spec._vtpAxleState[axle] or spec
    local goal = state.targetBar
    if state == spec or not spec._vtpUseUnifiedAxleBars then
        goal = getFactorPressure(vehicle, axle, state.targetFactor or spec.targetFactor)
    end
    return goal == nil or math.abs(goal - high) < CAB_STEP
end

---Has Variable Tire Pressure take both axles to their pressure of roads at the speed of its safety, that misses those it does not read as in fields
-- @param table vehicle vehicle
local function raiseAxles(vehicle)
    local spec = vehicle.spec_variableTirePressure
    if vehicle:getRootVehicle():getLastSpeed() < (spec.autoInflateSpeedKmh or CAB_SAFE_SPEED)
        or getIsRising(vehicle, "front") and getIsRising(vehicle, "rear") then
        return
    end
    spec._vtpManualHold = false
    if spec._vtpAxleState == nil or spec._vtpUseUnifiedAxleBars then
        -- it leaves a vehicle told to be on roads as it is
        spec.isRoadMode = false
        vehicle:vtpSetRoadMode(true, false)
        return
    end
    for _, axle in ipairs(CAB_AXLES) do
        spec._vtpAxleState[axle].manualHold = false
    end
    vehicle:vtpSetTractorBothAxlesToMode(true)
    spec.isRoadMode = true
end

---Keeps the axles of Variable Tire Pressure right: both at their pressure of roads at speed, and joined once they have the one of the same setting
-- @param table vehicle vehicle
local function followAxles(vehicle)
    local spec = vehicle.spec_variableTirePressure
    if spec == nil or not spec.isConfigEnabled or spec._vtpTractorGroups == nil then
        return
    end
    raiseAxles(vehicle)
    if spec._vtpAxleState == nil then
        return
    end
    local _, isFrontRoad = getCabGoal(vehicle, "front")
    local _, isRearRoad = getCabGoal(vehicle, "rear")
    if isFrontRoad == isRearRoad and getIsAxleThere(vehicle, "front") and getIsAxleThere(vehicle, "rear") then
        joinAxles(vehicle, isFrontRoad)
    end
end

---Returns the factor of Variable Tire Pressure that stands for a pressure on an axle
-- @param table vehicle vehicle
-- @param string axle front or rear
-- @param float pressure pressure (bar)
-- @return float factor factor
local function getPressureFactor(vehicle, axle, pressure)
    local spec = vehicle.spec_variableTirePressure
    local low, high = getCabRange(vehicle, axle)
    local share = high > low and math.clamp((pressure - low) / (high - low), 0, 1) or 1
    return spec.fieldDeformationFactor + (spec.roadDeformationFactor - spec.fieldDeformationFactor) * share
end

---Returns the state of an axle of Variable Tire Pressure as it is, there or on its way, by its factor
-- @param table vehicle vehicle
-- @param string axle front or rear
-- @return table state state
local function readCabState(vehicle, axle)
    local spec = vehicle.spec_variableTirePressure
    local state, _, isRoad = spec._vtpAxleState ~= nil and spec._vtpAxleState[axle] or nil, getCabGoal(vehicle, axle)
    if state == nil then
        return { isRoadMode = isRoad, timer = spec.transitionTimer, timeMs = spec._vtpActiveTransitionTimeMs or 0,
            currentFactor = spec.currentFactor, startFactor = spec.transitionStartFactor, targetFactor = spec.targetFactor }
    end
    local copy = { isRoadMode = isRoad, timer = state.timer, timeMs = state.timeMs, currentFactor = state.currentFactor,
        startFactor = state.startFactor, targetFactor = state.targetFactor }
    if spec._vtpUseUnifiedAxleBars then
        copy.currentFactor = getPressureFactor(vehicle, axle, state.currentBar)
        copy.startFactor, copy.targetFactor = getPressureFactor(vehicle, axle, state.startBar), getPressureFactor(vehicle, axle, state.targetBar)
    end
    return copy
end

---Gives Variable Tire Pressure the right pressures for the axles of tyres a workshop set, the other axle left as it is, on the server
-- @param table vehicle vehicle
-- @param table items part and tyre of each
function RMS_TyreAir.setCab(vehicle, items)
    local spec, ranges, isRoad, isSet = vehicle.spec_variableTirePressure, {}, {}, {}
    for _, item in ipairs(items) do
        local axle = item.part.hasAir and getCabAxle(vehicle, item.part) or nil
        if axle ~= nil and ranges[axle] == nil then
            ranges[axle], isSet[axle] = { getRightCabRange(vehicle, axle) }, true
            isRoad[axle] = select(2, getCabGoal(vehicle, axle))
        end
    end
    if next(ranges) == nil then
        return
    end
    local left, leftState, isLeftThere = nil, nil, true
    for index, axle in ipairs(CAB_AXLES) do
        local other, scope = CAB_AXLES[3 - index], spec.vtpAxleScope or "all"
        local hasWheels = #spec._vtpTractorGroups[axle].wheelPhys > 0
        if not isSet[axle] and hasWheels and (scope == "all" or scope == axle) then
            left, leftState, isLeftThere = axle, readCabState(vehicle, axle), getIsAxleThere(vehicle, axle)
            isRoad[axle] = leftState.isRoadMode
        elseif not isSet[axle] then
            isRoad[axle] = isRoad[other]
        end
        -- an axle without wheels goes with the other one, that it would tell apart
        ranges[axle] = ranges[axle] or not hasWheels and ranges[other] or { getCabRange(vehicle, axle) }
    end

    vehicle:vtpResetTractorAxleSplit(false)
    spec._vtpManualHold = left ~= nil and spec._vtpManualHold
    for _, specialization in ipairs(vehicle.specializations) do
        if specialization.VTPConfigEvent ~= nil then
            specialization.VTPConfigEvent.sendEvent(vehicle, "setPressureAxle", ranges.front[2], ranges.front[1], ranges.rear[2], ranges.rear[1])
        end
    end
    local isVehicleRoad = isRoad.front
    if isRoad.front ~= isRoad.rear then
        -- the only setting its savegame keeps
        isVehicleRoad = spec.isRoadMode == true
    end
    joinAxles(vehicle, isVehicleRoad)
    if isRoad.front ~= isRoad.rear or not isLeftThere then
        local states = {}
        for _, axle in ipairs(CAB_AXLES) do
            local factor = vehicle:vtpComputeTargetFactorForMode(isRoad[axle], axle)
            states[axle] = axle == left and leftState or { isRoadMode = isRoad[axle], timer = spec.inflateTimeMs, timeMs = spec.inflateTimeMs,
                currentFactor = factor, startFactor = factor, targetFactor = factor }
        end
        spec._vtpAxleState, spec.tractorAxleSplitActive = states, true
    end

    -- a tyre with a hole on such an axle stays as it is too
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        local axle = part.hasAir and getCabAxle(vehicle, part) or nil
        if axle ~= nil and isSet[axle] then
            part.cabPressure, part.isCabRoad, part.cabGoal = getAxlePressure(vehicle, axle), isRoad[axle], nil
        end
    end
end

---Has the load of roads of a wheel weighed again
-- @param table part tyre part of RMS_TyreWear
local function reweigh(part)
    part.fullSource, part.roadLoad = math.min(part.fullSource, SOURCE.OTHER_TOOLS), nil
end

---Fits whole tyres on a wheel, at the pressure a workshop gives them, on the server
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
function RMS_TyreAir.renew(vehicle, part)
    for _, tyre in ipairs(part.tyres) do
        tyre.leak, tyre.leakRate, tyre.leakStart, tyre.isRuined, tyre.isPlugged = nil, nil, nil, false, false
        RMS_TyreAir.setRoadPressure(vehicle, part, tyre)
    end
end

---Has the load of roads of the wheels that share the one of a wheel weighed again, its tyres having changed, on the server
-- @param table part tyre part of RMS_TyreWear, with air
function RMS_TyreAir.reweighSupport(part)
    for _, other in ipairs(part.support.parts) do
        reweigh(other)
    end
end

---Takes the air the tyres of a vehicle lose in a month, more as their rubber ages, but for those the cab keeps up, on the server
-- @param table vehicle vehicle
function RMS_TyreAir.loseMonth(vehicle)
    local spec = vehicle.spec_rmsTyreWear
    for _, part in ipairs(spec.parts) do
        local loss = RMS_Config.TYRES.PRESSURE.MONTHLY_LOSS * (1 + math.clamp((vehicle.age - part.fittedAge) / spec.ageLimit, 0, 1))
        for _, tyre in ipairs(part.hasAir and part.tyres or {}) do
            local isSetFromCab = not RMS_TyreAir.getIsApart(tyre) and getCabAxle(vehicle, part) ~= nil
            if not isSetFromCab and tyre.pressure == nil then
                tyre.lostPressure = (tyre.lostPressure or 0) + loss
            elseif not isSetFromCab then
                rebase(vehicle, part, tyre, -loss)
            end
        end
    end
end

---Returns what lies under a tyre that is pierced
-- @param table physics physics of the wheel
-- @param table tyre tyre
-- @param boolean isLikely false for a draw only stones make a hole of
-- @return integer? leak RMS_TyreAir.LEAK, nil without a hole
local function readGround(physics, tyre, isLikely)
    local x, _, z = getWorldTranslation(tyre.visualPart.node)
    local reach = GROUND_READ / 2
    if FSDensityMapUtil.getStoneArea(x - reach, z - reach, x + reach, z - reach, x - reach, z + reach) ~= 0 then
        return LEAK.STONE
    elseif not isLikely then
        return nil
    end
    local ground = FieldState.new()
    ground:update(x, z)
    local fruitType = g_fruitTypeManager:getFruitTypeByIndex(ground.fruitTypeIndex)
    local isStubble = fruitType ~= nil and fruitType.cutStates[ground.growthState] and ground.stubbleShredLevel == 0 and physics:getIsOnField()
    return isStubble and LEAK.STUBBLE or LEAK.TREAD
end

---Returns how long a tyre rolls between two holes, away from stones
-- @param table vehicle vehicle
-- @return float hours time on its hour meter (h)
function RMS_TyreAir.getPunctureHours(vehicle)
    return RMS_Config.TYRES.PUNCTURE.WORK_HOURS / RMS_Utils.getWorkHours(1, vehicle.spec_rmsTyreWear.categoryName)
end

---Draws the holes the tyres of a wheel take as they roll, on the server
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param float meterHours time its roll stands for on the hour meter (h)
function RMS_TyreAir.drawPunctures(vehicle, part, meterHours)
    local C = RMS_Config.TYRES.PUNCTURE
    local chance, physics = meterHours / RMS_TyreAir.getPunctureHours(vehicle), part.wheels[1].wheel.physics
    for _, tyre in ipairs(getIsWeighed(part) and part.tyres or {}) do
        local draw = tyre.leak == nil and not tyre.isRuined and math.random() or 1
        if draw < chance * C.STONE_FACTOR then
            local leak = readGround(physics, tyre, draw < chance)
            if leak ~= nil then
                RMS_TyreAir.puncture(vehicle, part, tyre, leak)
            end
        end
    end
end

---Loses the tyres of a wheel that roll without air, none of them carrying it, on the server
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
function RMS_TyreAir.ruinFlat(vehicle, part)
    for _, tyre in ipairs(part.tyres) do
        if RMS_TyreAir.getPressure(vehicle, part, tyre) ~= 0 then
            return
        end
    end
    local isNew = false
    for _, tyre in ipairs(part.tyres) do
        isNew = isNew or not tyre.isRuined
        tyre.isRuined = true
    end
    if isNew then
        RMS_TyreWear.share(vehicle)
    end
end

---Tells whether a setting from the cab changes the air of a tyre that has its own
-- @param table tyre tyre
-- @return boolean isFillable false for a tyre at the pressure of the cab, a cut one and one driven flat
local function getIsFillable(tyre)
    return RMS_TyreAir.getIsApart(tyre) and tyre.leak ~= LEAK.STONE and not tyre.isRuined
end

---Takes the tyres that have their own air along with a setting of Variable Tire Pressure, to end with it, on the server
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear, on a wheel it sets
local function followCab(vehicle, part)
    local lastPressure, wasRoad, wasMoving = part.cabPressure, part.isCabRoad, part.cabGoal ~= nil
    local pressure, goal, isRoad = getCabPressure(vehicle, part), getCabGoal(vehicle, part.cabAxle)
    local left = math.abs(goal - pressure)
    local isMoving = lastPressure ~= nil and math.abs(pressure - lastPressure) >= CAB_STEP
    local isDone = wasMoving and not isMoving
        or left < CAB_STEP and (isMoving or wasMoving or lastPressure ~= nil and isRoad ~= wasRoad)
    part.cabPressure, part.isCabRoad, part.cabGoal = pressure, isRoad, isMoving and not isDone and goal or nil
    if not isMoving and not isDone then
        return
    end
    for _, tyre in ipairs(part.tyres) do
        if getIsFillable(tyre) then
            local air = RMS_TyreAir.getPressure(vehicle, part, tyre)
            if isDone then
                rebase(vehicle, part, tyre, pressure - air)
                tyre.isApart = false
                RMS_TyreWear.share(vehicle)
            else
                rebase(vehicle, part, tyre, (goal - air) * (1 - left / math.max(math.abs(goal - lastPressure), left)))
                RMS_TyreAir.shareStep(vehicle, part, tyre)
            end
        end
    end
end

---Returns the air of a tyre as a savegame keeps it: at the end of the setting under way, and still in it without Variable Tire Pressure
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return table air values of the tyre
function RMS_TyreAir.getSavedAir(vehicle, part, tyre)
    local isApart = RMS_TyreAir.getIsApart(tyre)
    local pressure = part.cabGoal or not isApart and getCabPressure(vehicle, part) or nil
    if pressure == nil or isApart and not getIsFillable(tyre) then
        return tyre
    end
    return setmetatable({ pressure = pressure, isApart = false, leakStart = tyre.leak ~= nil and RMS_Thermal.getWorldTimeMS() or nil },
        { __index = tyre })
end

---Tells whether a tool of a vehicle is at work or on its way, by where its attacher stands: the game tells a tool it loads raised as moving
-- until it is lowered once
-- @param table vehicle vehicle
-- @return boolean isDown true while an attacher that lowers is not all the way up
local function getIsToolDown(vehicle)
    for _, implement in ipairs(vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or {}) do
        local joint = vehicle:getAttacherJointByJointDescIndex(implement.jointDescIndex)
        local isUp = not joint.moveDown and math.abs((joint.moveAlpha or 0) - (joint.upperAlpha or 0)) < LIFT_GAP
        if joint.allowsLowering and implement.object:getActiveInputAttacherJoint().allowsLowering and not isUp then
            return true
        end
    end
    return false
end

---Tells whether a machine stands on its tool, a wheel of it in the air: the others then tell nothing of its load on roads
-- @param table vehicle vehicle
-- @param table loads load by part (t)
-- @return boolean isPropped true for such a machine, never for a trailer or an implement, whose wheels may hang on roads
local function getIsPropped(vehicle, loads)
    for _, load in pairs(vehicle.spec_rmsTyreWear.topSpeed ~= nil and loads or {}) do
        if load == 0 then
            return true
        end
    end
    return false
end

---Returns where the weight of a part of a vehicle lies
-- @param table vehicle vehicle
-- @param entityId node component
-- @return float place place along the vehicle (m), forward positive
local function getMassPlace(vehicle, node)
    local _, _, place = localToLocal(node, vehicle.rootNode, getCenterOfMass(node))
    return place
end

---Reads the weight of a vehicle, its tools left out, a towed one full of the heaviest load it takes whatever it holds
-- @param table vehicle vehicle
-- @return float mass weight now (t)
-- @return float cargo weight of its load, its fuel left out (t)
-- @return float full weight once full (t), as now for a vehicle without a tank
-- @return boolean hasCargo true for a vehicle with a tank for a load
-- @return float tankPlace place along the vehicle where its load weighs (m)
local function readMasses(vehicle)
    local mass, fuelUnits = vehicle:getTotalMass(true), {}
    for _, consumer in ipairs(vehicle.spec_motorized ~= nil and vehicle.spec_motorized.consumers or {}) do
        fuelUnits[consumer.fillUnitIndex] = true
    end
    local isTowed, full, cargo, hasCargo, tankMass, tankPlace = vehicle.spec_rmsTyreWear.topSpeed == nil, mass, 0, false, 0, 0
    for index, unit in ipairs(vehicle.spec_fillUnit ~= nil and vehicle.spec_fillUnit.fillUnits or {}) do
        if unit.updateMass and unit.fillMassNode ~= nil and unit.capacity > 0 and unit.capacity < math.huge then
            local isLoaded = unit.fillType ~= FillType.UNKNOWN
            local loadedDensity = isLoaded and g_fillTypeManager:getFillTypeByIndex(unit.fillType).massPerLiter or 0
            local density = loadedDensity
            if isTowed or not isLoaded then
                for fillType in pairs(unit.supportedFillTypes) do
                    density = math.max(density, g_fillTypeManager:getFillTypeByIndex(fillType).massPerLiter)
                end
            end
            full = full + unit.capacity * density - unit.fillLevel * loadedDensity
            tankMass = tankMass + unit.capacity * density
            if tankMass > 0 then
                tankPlace = tankPlace + (getMassPlace(vehicle, unit.fillMassNode) - tankPlace) * unit.capacity * density / tankMass
            end
            if not fuelUnits[index] then
                cargo, hasCargo = cargo + unit.fillLevel * loadedDensity, true
            end
        end
    end
    if hasCargo and vehicle.maxComponentMass < math.huge then
        -- the game never lets a vehicle weigh more than this, and the tank of a trailer may be too small to reach it
        full = isTowed and math.min(full, vehicle.maxComponentMass) or vehicle.maxComponentMass
    end
    return mass, cargo, full, hasCargo, tankPlace
end

---Reads the weight of the tools a towed vehicle carries, those the game weighs with it left out
-- @param table vehicle vehicle
-- @return float mass their weight (t)
-- @return float moment their weight by its place along the vehicle (t m)
local function readCarriedTools(vehicle)
    local mass, moment = 0, 0
    for _, implement in ipairs(vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or {}) do
        local tool = implement.object
        local joint = tool:getActiveInputAttacherJoint()
        if joint.allowsLowering and not RMS_Utils.getIsTowingJoint(joint.jointType) and not tool.spec_attachable.isHardAttached then
            local _, _, place = worldToLocal(vehicle.rootNode, tool:getOverallCenterOfMass())
            local toolMass = tool:getTotalMass(true)
            mass, moment = mass + toolMass, moment + toolMass * place
        end
    end
    return mass, moment
end

---Returns the share of its load a machine weighs by itself, without the tools a tractor or a loader carries
-- @param table vehicle vehicle
-- @param float mass weight of the machine (t)
-- @return float? share share, nil for a machine the player adds nothing to
local function getOwnShare(vehicle, mass)
    local tools, isCarrier = 0, vehicle.getAttachedImplements ~= nil and TOOL_CARRIERS[RMS_Fluids.getProfileName(vehicle)]
    for _, implement in ipairs(isCarrier and vehicle:getAttachedImplements() or {}) do
        tools = tools + (implement.object:getActiveInputAttacherJoint().allowsLowering and implement.object:getTotalMass(true) or 0)
    end
    return tools > 0 and mass / (mass + tools) or nil
end

---Works out the speed the load of a wheel allows on roads, its tyres at their highest pressure, those the vehicle alone overloads left out
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param float load load of the wheel (t)
-- @param float? ownShare share of its load the vehicle weighs by itself
-- @return boolean isChanged true once a tyre is overloaded, or no longer
local function updateAllowedSpeed(vehicle, part, load, ownShare)
    local isChanged = false
    for _, tyre in ipairs(part.tyres) do
        local speed, allowedSpeed = getRoadSpeed(vehicle, tyre), nil
        if ownShare ~= nil and RMS_TyrePressure.getAllowedSpeed(tyre.loadTable, getRatedLoad(part, tyre, load * ownShare)) >= speed then
            allowedSpeed = RMS_TyrePressure.getAllowedSpeed(tyre.loadTable, getRatedLoad(part, tyre, load))
            allowedSpeed = allowedSpeed < speed and allowedSpeed or nil
        end
        isChanged = isChanged or allowedSpeed ~= tyre.allowedSpeed
        tyre.allowedSpeed = allowedSpeed
    end
    return isChanged
end

---Returns where a trailer hangs on its hitch, the first one made for towing while another holds it or none
-- @param table vehicle vehicle
-- @return float? place place along the vehicle (m), nil for a vehicle without such a hitch
-- @return boolean isOnHitch true while it is towed by it
local function getHitchPlace(vehicle)
    if not vehicle.spec_rmsTyreWear.isTrailed then
        return nil, false
    end
    local hitch = vehicle:getActiveInputAttacherJoint()
    local isOnHitch = hitch ~= nil and RMS_Utils.getIsTowingJoint(hitch.jointType)
    if not isOnHitch then
        for _, joint in ipairs(vehicle:getInputAttacherJoints()) do
            if RMS_Utils.getIsTowingJoint(joint.jointType) then
                hitch = joint
                break
            end
        end
    end
    local _, _, place = localToLocal(hitch.node, vehicle.rootNode, 0, 0, 0)
    return place, isOnHitch
end

---Returns how far from its hitch the wheels of a trailer carry it
-- @param table vehicle vehicle
-- @param float? hitchPlace place of getHitchPlace
-- @return float? reach distance (m), nil for a vehicle that stands on more than its hitch and a single support
local function getTrailerReach(vehicle, hitchPlace)
    local support = vehicle.spec_rmsTyreWear.mainSupport
    local reach = support ~= nil and hitchPlace ~= nil and hitchPlace - support.place or 0
    return reach >= MIN_WHEELBASE and reach or nil
end

---Tells whether a towed vehicle leans on its stand
-- @param table vehicle vehicle
-- @return boolean isAlone false behind another vehicle, and for one that is not towed
local function getIsAlone(vehicle)
    return vehicle.spec_rmsTyreWear.topSpeed == nil and vehicle.spec_attachable ~= nil and vehicle:getAttacherVehicle() == nil
end

---Reads what tells the loads of a vehicle on roads, those of the only support of a trailer coming from its weight around its hitch
-- @param table vehicle vehicle
-- @return table weights weight once full (t), growth of the loads until then, share of getOwnShare or without the cargo of a trailer, hasCargo,
-- isAlone, support of a trailer and its load by ton its tyres may carry
local function readWeights(vehicle)
    local spec = vehicle.spec_rmsTyreWear
    local mass, cargo, full, hasCargo, tankPlace = readMasses(vehicle)
    if spec.topSpeed ~= nil then
        return { full = full, growth = full / mass, ownShare = getOwnShare(vehicle, mass), isAlone = false }
    end
    local toolMass, toolMoment = readCarriedTools(vehicle)
    local weights = { full = full, growth = (full + toolMass) / (mass + toolMass), ownShare = cargo > 0 and 1 - cargo / (mass + toolMass) or nil,
        hasCargo = hasCargo, isAlone = getIsAlone(vehicle) }
    local hitchPlace = getHitchPlace(vehicle)
    local reach = getTrailerReach(vehicle, hitchPlace)
    if reach ~= nil then
        local _, _, massPlace = worldToLocal(vehicle.rootNode, vehicle:getOverallCenterOfMass())
        local moment = (full + toolMass) * hitchPlace - mass * massPlace - (full - mass) * tankPlace - toolMoment
        weights.support = spec.mainSupport
        weights.supportShare = math.max(moment / reach, 0) / spec.mainSupport.allowedLoad
    end
    return weights
end

---Returns the load of a wheel on roads once its vehicle is full
-- @param table weights weights of readWeights
-- @param table part tyre part of RMS_TyreWear
-- @param float load load it carries now (t)
-- @return float load load (t)
local function getFullLoad(weights, part, load)
    if part.support ~= weights.support then
        return load * weights.growth
    end
    local share = weights.supportShare * part.allowedLoad
    -- bales are no part of the weight of a trailer
    return (weights.hasCargo or weights.isAlone) and share or math.max(share, load)
end

---Works out the pressures of wheels weighed at rest. Until its load of roads is read, the one at rest stands for it, or on a wheel that hangs and
-- under a machine propped on its tool the share of the weight its tyres may carry
-- @param table vehicle vehicle
-- @param table parts tyre parts of RMS_TyreWear
function RMS_TyreAir.rate(vehicle, parts)
    if #parts == 0 then
        return
    end
    local weights, restLoads, allowedLoad = readWeights(vehicle), {}, 0
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        if part.hasAir then
            restLoads[part], allowedLoad = part.restLoad, allowedLoad + part.allowedLoad
        end
    end
    local isPropped = getIsPropped(vehicle, restLoads)
    for _, part in ipairs(parts) do
        if part.fullSource == SOURCE.GUESS then
            local isLeftOut = (isPropped or part.restLoad == 0) and part.support ~= weights.support
            part.fullLoad = isLeftOut and weights.full * part.allowedLoad / allowedLoad or getFullLoad(weights, part, part.restLoad)
        end
        updateRightPressures(vehicle, part)
        updateAllowedSpeed(vehicle, part, part.restLoad, weights.ownShare)
    end
end

---Pairs the wheels that face each other on an axle, weighed together
-- @param table parts parts of RMS_TyreWear
function RMS_TyreAir.pairWheels(parts)
    for _, part in ipairs(parts) do
        for _, other in ipairs(part.hasAir and part.partner == nil and parts or {}) do
            if other.hasAir and other.partner == nil and other.axle == part.axle and other.side * part.side < 0
                and math.abs(other.side + part.side) < PAIR_GAP then
                part.partner, other.partner = other, part
                break
            end
        end
    end
end

---Tells whether two wheels have the same tyres
-- @param table part tyre part of RMS_TyreWear
-- @param table other tyre part of another wheel
-- @return boolean isSame true for the same tyres, as many on each wheel
local function getHasSameTyres(part, other)
    for index = 1, math.max(#part.tyres, #other.tyres) do
        local first, second = part.tyres[index], other.tyres[index]
        if first == nil or second == nil or first.visualWheel.externalXMLFilename ~= second.visualWheel.externalXMLFilename
            or first.visualWheel.radius ~= second.visualWheel.radius or first.visualWheel.width ~= second.visualWheel.width then
            return false
        end
    end
    return true
end

---Tells whether an axle stands close behind another under the same tyres, a suspension sharing their load
-- @param table front parts of the axle in front
-- @param table rear parts of the axle behind it
-- @return boolean isBogie true for two axles of a bogie
local function getIsBogie(front, rear)
    local first, second = front[1], rear[1]
    return #front == 2 and #rear == 2 and first.partner == front[2] and second.partner == rear[2]
        and first.place - second.place < RMS_Config.TYRES.PRESSURE.BOGIE_GAP and math.abs(math.abs(first.side) - math.abs(second.side)) < PAIR_GAP
        and getHasSameTyres(first, front[2]) and getHasSameTyres(first, second) and getHasSameTyres(first, rear[2])
end

---Lists the axles and the bogies a vehicle stands on, and finds the only one that carries a trailer, wheels too small for it left out
-- @param table vehicle vehicle
function RMS_TyreAir.findSupports(vehicle)
    local spec, axles, hasTrack = vehicle.spec_rmsTyreWear, {}, false
    spec.isTrailed = false
    for _, joint in ipairs(spec.topSpeed == nil and vehicle.spec_attachable ~= nil and vehicle:getInputAttacherJoints() or {}) do
        spec.isTrailed = spec.isTrailed or RMS_Utils.getIsTowingJoint(joint.jointType)
    end
    for _, part in ipairs(spec.parts) do
        hasTrack = hasTrack or part.isTrack == true
        if part.hasAir then
            if #axles == 0 or axles[#axles][1].axle ~= part.axle then
                table.insert(axles, {})
            end
            table.insert(axles[#axles], part)
        end
    end

    -- the two axles of a short machine share nothing
    local hasBogies = spec.topSpeed == nil or spec.axleCount > 2
    spec.supports, spec.mainSupport = {}, nil
    for index, axle in ipairs(axles) do
        local support = spec.supports[#spec.supports]
        if index == 1 or not hasBogies or not getIsBogie(axles[index - 1], axle) then
            support = { parts = {}, axleCount = 0, place = 0, allowedLoad = 0 }
            table.insert(spec.supports, support)
        end
        support.axleCount = support.axleCount + 1
        for _, part in ipairs(axle) do
            table.insert(support.parts, part)
            support.place = support.place + (part.place - support.place) / #support.parts
            support.allowedLoad = support.allowedLoad + part.allowedLoad
            part.support = support
        end
    end

    local strongest, count = 0, 0
    for _, support in ipairs(spec.supports) do
        strongest = math.max(strongest, support.allowedLoad)
    end
    for _, support in ipairs(spec.supports) do
        if support.allowedLoad >= strongest * RMS_Config.TYRES.PRESSURE.SUPPORT_SHARE then
            count, spec.mainSupport = count + 1, support
        end
    end
    if count > 1 or hasTrack then
        spec.mainSupport = nil
    end
end

---Gives the wheels of each bogie the same load, the one a level trailer has on its hitch
-- @param table vehicle vehicle
-- @param table loads load by part (t)
local function shareLoads(vehicle, loads)
    local spec = vehicle.spec_rmsTyreWear
    for _, support in ipairs(spec.supports) do
        if support.axleCount > 1 then
            local hitchPlace, isOnHitch = nil, false
            if support == spec.mainSupport then
                hitchPlace, isOnHitch = getHitchPlace(vehicle)
            end
            local reach, sum = isOnHitch and getTrailerReach(vehicle, hitchPlace) or nil, 0
            for _, part in ipairs(support.parts) do
                sum = sum + loads[part] * (reach ~= nil and (hitchPlace - part.place) / reach or 1)
            end
            for _, part in ipairs(support.parts) do
                loads[part] = sum / #support.parts
            end
        end
    end
end

---Reads the load of each wheel with air, a wheel and the one that faces it carrying half their axle, those of a bogie the same
-- @param table vehicle vehicle
-- @return table? loads load by part (t), nil while the wheels do not stand yet
local function readLoads(vehicle)
    local loads = {}
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        if part.hasAir then
            local physics = part.wheels[1].wheel.physics
            if not physics.wheelShapeCreated then
                -- the game only looks at the wheels of a vehicle in use
                if g_updateLoopIndex - physics.wheelShapeCreationFrameIndex <= 2 then
                    return nil
                end
                physics.wheelShapeCreated = true
            end
            loads[part] = math.max(physics:getTireLoad(), 0)
        end
    end
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        if part.partner ~= nil and part.side > 0 then
            local load = (loads[part] + loads[part.partner]) / 2
            loads[part], loads[part.partner] = load, load
        end
    end
    shareLoads(vehicle, loads)
    return loads
end

---Returns a weighing that starts
-- @return table weighing time and sum of the loads by part so far
local function newWeighing()
    return { time = 0, sums = {}, low = math.huge, high = -math.huge }
end

---Adds loads to a weighing
-- @param table weighing weighing
-- @param table loads load by part (t)
-- @param float elapsed time they stand for (ms)
-- @param float speed speed (km/h)
local function addLoads(weighing, loads, elapsed, speed)
    weighing.time, weighing.low, weighing.high = weighing.time + elapsed, math.min(weighing.low, speed), math.max(weighing.high, speed)
    for part, load in pairs(loads) do
        weighing.sums[part] = (weighing.sums[part] or 0) + load * elapsed
    end
end

---Weighs a vehicle at rest: the last seconds before it leaves, or the first ones a vehicle never weighed stands still
-- @param table vehicle vehicle
-- @param table loads load by part (t)
-- @param float elapsed time since the last step (ms)
-- @param boolean isResting true at rest
-- @param boolean isSteady true when its wheels carry what they did a step ago
-- @return boolean isChanged true once its loads at rest are taken
local function weighRest(vehicle, loads, elapsed, isResting, isSteady)
    local spec, C = vehicle.spec_rmsTyreWear, RMS_Config.TYRES.PRESSURE
    if isResting and (isSteady or spec.isRestWeighed) then
        table.insert(spec.restLoads, { loads = loads, elapsed = elapsed })
        while (#spec.restLoads - 1) * RMS_Config.TYRES.STEP_MS >= C.REST_MS do
            table.remove(spec.restLoads, 1)
        end
    elseif isResting then
        -- a vehicle just set down still bounces
        spec.restLoads = {}
    end
    local isFull = #spec.restLoads * RMS_Config.TYRES.STEP_MS >= C.REST_MS
    if not isFull or isResting and spec.isRestWeighed then
        spec.restLoads = isResting and spec.restLoads or {}
        return false
    end
    local weighing, guessedParts = newWeighing(), {}
    for _, sample in ipairs(spec.restLoads) do
        addLoads(weighing, sample.loads, sample.elapsed, 0)
    end
    for part, sum in pairs(weighing.sums) do
        part.restLoad = sum / weighing.time
        if part.fullSource == SOURCE.GUESS then
            table.insert(guessedParts, part)
        end
    end
    RMS_TyreAir.rate(vehicle, guessedParts)
    spec.isRestWeighed = true
    spec.restLoads = isResting and spec.restLoads or {}
    return true
end

---Returns the slope of the ground from the first to the last axle a vehicle stands on, that shifts its weight
-- @param table vehicle vehicle
-- @param table loads load by part (t)
-- @return float slope slope, 0 for a vehicle on a single axle or in the air
local function getSlope(vehicle, loads)
    local first, last = nil, nil
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        if (loads[part] or 0) > 0 then
            first, last = first or part, part
        end
    end
    local length = first ~= nil and first.place - last.place or 0
    if length < MIN_WHEELBASE then
        return 0
    end

    ---Returns the height of the ground under a wheel
    -- @param table part tyre part of RMS_TyreWear
    -- @return float height height in the world (m)
    local function getGroundHeight(part)
        local wheel = part.wheels[1].wheel
        local _, hubY = getWorldTranslation(wheel.driveNode)
        return hubY - wheel.physics.radius + wheel.physics.rmsSquash
    end
    return math.abs(getGroundHeight(first) - getGroundHeight(last)) / length
end

---Tells whether the wheels of a vehicle carry what they did a step ago: it neither lands nor pitches
-- @param table spec specialization of the vehicle
-- @param table loads load by part (t)
-- @return boolean isSteady false on the first step
local function getIsSteady(spec, loads)
    local total, change = 0, 0
    for part, load in pairs(loads) do
        total, change = total + load, change + math.abs(load - (spec.lastLoads ~= nil and spec.lastLoads[part] or math.huge))
    end
    spec.lastLoads = loads
    return change <= total * RMS_Config.TYRES.PRESSURE.STEADY_SHARE
end

---Weighs a vehicle with its tools raised, on flat ground, keeping the heaviest load of each wheel since its last tool: as it stands, or once as it
-- drives when it left without having been weighed, a towed vehicle only behind another
-- @param table vehicle vehicle
-- @param table loads load by part (t)
-- @param float elapsed time since the last step (ms)
-- @param float speed speed (km/h)
-- @param boolean isResting true at rest
-- @param boolean isSteady true when its wheels carry what they did a step ago
-- @return boolean isChanged true once a load of roads changed
local function weighRoad(vehicle, loads, elapsed, speed, isResting, isSteady)
    local spec, C = vehicle.spec_rmsTyreWear, RMS_Config.TYRES.PRESSURE
    local source, isUseful = isResting and SOURCE.STANDING or SOURCE.DRIVING, isResting and isSteady and not getIsPropped(vehicle, loads)
    for part, load in pairs(loads) do
        isUseful = isUseful or not isResting and load > 0 and part.fullSource < source
    end
    if not isUseful or getIsToolDown(vehicle) or getSlope(vehicle, loads) > C.FLAT_SLOPE then
        spec.roadLoads = nil
        return false
    end
    local weighing, isAlone = spec.roadLoads, getIsAlone(vehicle)
    if weighing == nil or weighing.isResting ~= isResting or weighing.isAlone ~= isAlone
        or math.max(weighing.high, speed) - math.min(weighing.low, speed) > C.CRUISE_SPREAD then
        weighing = newWeighing()
        weighing.isResting, weighing.isAlone = isResting, isAlone
        spec.roadLoads = weighing
    end
    addLoads(weighing, loads, elapsed, speed)
    if weighing.time < (isResting and C.REST_MS or C.CRUISE_MS) then
        return false
    end
    spec.roadLoads = nil
    local weights, isChanged = readWeights(vehicle), false
    for part, sum in pairs(weighing.sums) do
        local load = sum / weighing.time
        local fullLoad = getFullLoad(weights, part, load)
        -- a wheel that hangs tells nothing
        if load > 0 and not weights.isAlone and (source > part.fullSource or isResting and fullLoad > part.fullLoad * (1 + FULL_LOAD_STEP)) then
            isChanged = true
            part.fullSource, part.fullLoad = source, fullLoad
            updateRightPressures(vehicle, part)
        end
        if part.roadLoad == nil or math.abs(load - part.roadLoad) > part.roadLoad * FULL_LOAD_STEP then
            part.roadLoad = load
            isChanged = updateAllowedSpeed(vehicle, part, load, weights.ownShare) or isChanged
        end
    end
    return isChanged
end

---Weighs the wheels of a vehicle and follows the settings of Variable Tire Pressure, on the server
-- @param table vehicle vehicle
-- @param float elapsed time since the last step (ms)
function RMS_TyreAir.advance(vehicle, elapsed)
    local spec = vehicle.spec_rmsTyreWear
    if not spec.hasAir then
        return
    end
    local speed, loads = math.abs(vehicle.lastSpeedReal) * KMH_PER_METER_MS, readLoads(vehicle)
    if loads ~= nil then
        local isResting = math.abs(vehicle.lastSpeedReal) * MS_PER_SECOND < RMS_Config.TYRES.ROLLING_SPEED
        local isSteady = getIsSteady(spec, loads)
        local isRestChanged = weighRest(vehicle, loads, elapsed, isResting, isSteady)
        local isRoadChanged = weighRoad(vehicle, loads, elapsed, speed, isResting, isSteady)
        if isRestChanged or isRoadChanged then
            RMS_TyreWear.share(vehicle)
        end
    end
    followAxles(vehicle)
    for _, part in ipairs(spec.parts) do
        if part.hasAir and getCabAxle(vehicle, part) ~= nil then
            followCab(vehicle, part)
        end
    end
end

---Has the loads of roads of a vehicle weighed again, its tools having changed
-- @param table vehicle vehicle
function RMS_TyreAir.onToolChanged(vehicle)
    for _, part in ipairs(vehicle.spec_rmsTyreWear.parts) do
        reweigh(part)
    end
    vehicle.spec_rmsTyreWear.roadLoads = nil
end

---Sends a value known or not
-- @param integer streamId stream id
-- @param float? value value, nil while unknown
-- @param integer bits bits of the value
-- @param float units steps of the value by unit
local function writeOptional(streamId, value, bits, units)
    if streamWriteBool(streamId, value ~= nil) then
        streamWriteUIntN(streamId, math.clamp(MathUtil.round(value * units), 0, 2 ^ bits - 1), bits)
    end
end

---Receives a value of writeOptional
-- @param integer streamId stream id
-- @param integer bits bits of the value
-- @param float units steps of the value by unit
-- @return float? value value, nil while unknown
local function readOptional(streamId, bits, units)
    return streamReadBool(streamId) and streamReadUIntN(streamId, bits) / units or nil
end

---Sends the air of a wheel
-- @param integer streamId stream id
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
function RMS_TyreAir.write(streamId, vehicle, part)
    writeOptional(streamId, part.restLoad, LOAD_BITS, LOAD_UNITS)
    writeOptional(streamId, part.fullLoad, LOAD_BITS, LOAD_UNITS)
    for _, tyre in ipairs(part.tyres) do
        -- the pressure of a leaking tyre goes with the time it was read at, so that every player follows it on the clock of the world
        writeOptional(streamId, tyre.leak ~= nil and tyre.pressure or RMS_TyreAir.getPressure(vehicle, part, tyre), PRESSURE_BITS, PRESSURE_UNITS)
        writeOptional(streamId, tyre.roadPressure, SHOWN_BITS, SHOWN_UNITS)
        for index = 1, #RMS_Config.TYRES.PRESSURE.FIELD_SPEEDS do
            writeOptional(streamId, tyre.fieldPressures[index], SHOWN_BITS, SHOWN_UNITS)
        end
        writeOptional(streamId, tyre.allowedSpeed, SHOWN_BITS, 1)
        streamWriteUIntN(streamId, tyre.leak or 0, 2)
        if tyre.leak ~= nil then
            streamWriteFloat32(streamId, tyre.leakRate)
            streamWriteInt32(streamId, math.floor(tyre.leakStart / MS_PER_DAY))
            streamWriteUIntN(streamId, math.floor(tyre.leakStart % MS_PER_DAY), DAY_TIME_BITS)
        end
        streamWriteBool(streamId, tyre.isRuined)
        streamWriteBool(streamId, tyre.isPlugged)
        streamWriteBool(streamId, tyre.isApart)
    end
end

---Receives the air of a wheel
-- @param integer streamId stream id
-- @param table? part tyre part of RMS_TyreWear, nil for a wheel this game does not have
-- @param integer tyreCount tyres sent
function RMS_TyreAir.read(streamId, part, tyreCount)
    part = part or { tyres = {} }
    part.restLoad = readOptional(streamId, LOAD_BITS, LOAD_UNITS)
    part.fullLoad = readOptional(streamId, LOAD_BITS, LOAD_UNITS)
    for index = 1, tyreCount do
        local tyre = part.tyres[index] or {}
        tyre.pressure, tyre.foreseen = readOptional(streamId, PRESSURE_BITS, PRESSURE_UNITS), 0
        tyre.roadPressure, tyre.fieldPressures = readOptional(streamId, SHOWN_BITS, SHOWN_UNITS), {}
        for place = 1, #RMS_Config.TYRES.PRESSURE.FIELD_SPEEDS do
            tyre.fieldPressures[place] = readOptional(streamId, SHOWN_BITS, SHOWN_UNITS)
        end
        tyre.allowedSpeed = readOptional(streamId, SHOWN_BITS, 1)
        local leak = streamReadUIntN(streamId, 2)
        tyre.leak = leak > 0 and leak or nil
        if tyre.leak ~= nil then
            tyre.leakRate = streamReadFloat32(streamId)
            tyre.leakStart = streamReadInt32(streamId) * MS_PER_DAY + streamReadUIntN(streamId, DAY_TIME_BITS)
        end
        tyre.isRuined = streamReadBool(streamId)
        tyre.isPlugged = streamReadBool(streamId)
        tyre.isApart = streamReadBool(streamId)
    end
end

local isFrictionWrapped = false

---Hides the grip Variable Tire Pressure adds to the wheels RMS follows, their pressure already giving it
function RMS_TyreAir.wrapFriction()
    if isFrictionWrapped then
        return
    end
    isFrictionWrapped = true
    WheelPhysics.updateTireFriction = Utils.overwrittenFunction(WheelPhysics.updateTireFriction, function(physics, superFunc)
        local bonus = physics.__vtpGripMul
        if bonus == nil or not RMS_TyreWear.getIsFollowed(physics.vehicle) then
            superFunc(physics)
            return
        end
        physics.__vtpGripMul = nil
        superFunc(physics)
        physics.__vtpGripMul = bonus
    end)
end

---Lets the hub of a wheel down as far as its load presses its tyre, that still carries some of it without air: a wheel the others hold up stays
-- on the ground
-- @param table physics physics of the wheel
-- @param float dt time of the frame (ms)
local function press(physics, dt)
    local part, C = physics.rmsPart, RMS_Config.TYRES.SQUASH
    local squash = part.drop
    if squash > 0 then
        local excess = physics:getTireLoad() - physics.wheel:getMass() - C.carcass * (part.restLoad or 0)
        local reach = C.speed * dt / MS_PER_SECOND
        -- half of the way its spring needs to shed that load, a full one bounces
        squash = math.clamp(physics.rmsSquash + math.clamp(excess * 9.81 / math.max(physics.spring, 1) / 2, -reach, reach), 0, squash)
    end
    physics.rmsSquash = squash
    physics.isPositionDirty = physics.isPositionDirty or squash == 0 and physics.rmsLaidSquash ~= 0
        or math.abs(squash - physics.rmsLaidSquash) >= HUB_STEP
end

---
WheelPhysics.postUpdate = Utils.prependedFunction(WheelPhysics.postUpdate, function(physics, dt)
    local part = physics.rmsPart
    if part ~= nil and physics.wheelShapeCreated and (part.drop ~= 0 or physics.rmsLaidSquash ~= 0) then
        press(physics, dt)
    end
end)

---
WheelPhysics.updateBase = Utils.overwrittenFunction(WheelPhysics.updateBase, function(physics, superFunc)
    local deltaY = physics.deltaY
    physics.rmsLaidSquash = physics.rmsSquash or 0
    -- the tread keeps its length: the wheel stands higher in its vehicle instead of growing smaller
    physics.deltaY = deltaY + physics.rmsLaidSquash
    superFunc(physics)
    physics.deltaY = deltaY
end)
