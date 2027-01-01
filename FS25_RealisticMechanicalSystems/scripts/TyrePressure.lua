-- Copyright © 2026 Squallqt. All rights reserved.

---Load a tyre carries by pressure and speed, and the pressure a load calls for
RMS_TyrePressure = {}

local KG_PER_TON = 1000
local TENTH_ROUNDING = 0.000001 -- bar
local LAWS = {
    [true] = { TRACTOR = "TRACTOR", HARVESTER = "HARVESTER", INDUSTRIAL = "INDUSTRIAL", BLOCK = "INDUSTRIAL", TRAILER = "IMPLEMENT" },
    [false] = { TRACTOR = "TRACTOR_BIAS", HARVESTER = "HARVESTER", INDUSTRIAL = "INDUSTRIAL", BLOCK = "INDUSTRIAL", TRAILER = "IMPLEMENT_BIAS" }
} -- by radial tyre, then by kind of tyre

---Returns a value read on a curve, held at both of its ends
-- @param table places places of its points, rising
-- @param table values values of its points
-- @param float place place read
-- @return float value value
local function readCurve(places, values, place)
    for index = 2, #places do
        if place <= places[index] then
            local share = math.max((place - places[index - 1]) / (places[index] - places[index - 1]), 0)
            return values[index - 1] + (values[index] - values[index - 1]) * share
        end
    end
    return values[#values]
end

---Returns values by speed as a curve
-- @param table valuesBySpeed value by speed (km/h)
-- @return table speeds speeds, rising (km/h)
-- @return table values values of these speeds
local function getSpeedCurve(valuesBySpeed)
    local speeds, values = {}, {}
    for speed in pairs(valuesBySpeed) do
        table.insert(speeds, speed)
    end
    table.sort(speeds)
    for index, speed in ipairs(speeds) do
        values[index] = valuesBySpeed[speed]
    end
    return speeds, values
end

local tablesByName

---Returns the load table of a tyre of the game, whatever the case its file is written in
-- @param string? path file of the tyre
-- @return table? entry table in RMS_TyreLoadData, nil for a tyre it does not have
local function getEntry(path)
    if tablesByName == nil then
        tablesByName = {}
        for make, models in pairs(RMS_TyreLoadData.tyres) do
            for model, sizes in pairs(models) do
                for size, entry in pairs(sizes) do
                    tablesByName[string.lower(string.format("%s/%s/%s", make, model, size))] = entry
                end
            end
        end
    end
    local make, model, size = string.match(path or "", "([^/]+)/([^/]+)/([^/]+)%.xml$")
    if size == nil then
        return nil
    end
    local entry = tablesByName[string.lower(string.format("%s/%s/%s", make, model, size))]
    if entry ~= nil and entry.pressures ~= nil then
        return entry
    end
    -- a truck size has one table for every make
    for truckSize, truckEntry in pairs(RMS_TyreLoadData.truckSizes) do
        if string.lower(size) == string.lower(truckSize) then
            return truckEntry
        end
    end
    return entry
end

---Returns the load table of a tyre: the one of its maker, else the law of its family from the load its size carries
-- @param table visualWheel visual wheel of the tyre
-- @param string kind kind of tyre
-- @param string? roadLaw law of a road tyre, TRUCK or UTILITY, nil for the one of its kind
-- @param float sizeLoad load its size carries at 10 km/h (t)
-- @return table loadTable highest load at 10 km/h and loads at 30 km/h (t), their pressures (bar), share and lowest pressure by speed, exponent of
-- the load under the first pressure
function RMS_TyrePressure.getLoadTable(visualWheel, kind, roadLaw, sizeLoad)
    local entry, path = getEntry(visualWheel.externalXMLFilename), visualWheel.externalXMLFilename or ""
    local isRadial = string.match(path, "__%d+_?%d?%.xml$") == nil
    local lawName = roadLaw or LAWS[isRadial][kind] or "IMPLEMENT_BIAS"
    local law = RMS_TyreLoadData.laws[entry ~= nil and entry.law or lawName]
    local loadTable = { exponent = law.exponent }
    if entry ~= nil and entry.pressures ~= nil then
        loadTable.top, loadTable.pressures, loadTable.loads = entry.top / KG_PER_TON, entry.pressures, {}
        for index, load in ipairs(entry.loads) do
            loadTable.loads[index] = load / KG_PER_TON
        end
        loadTable.speeds, loadTable.shares = getSpeedCurve(RMS_TyreLoadData.speeds[entry.speeds])
        loadTable.minimums = {}
        for index, speed in ipairs(loadTable.speeds) do
            loadTable.minimums[index] = entry.minimums ~= nil and entry.minimums[speed] or entry.pressures[1]
        end
        return loadTable
    end

    loadTable.top = sizeLoad * (roadLaw == "TRUCK" and RMS_Config.TYRES.PRESSURE.TRUCK_LOAD_SCALE or 1)
    loadTable.pressures, loadTable.loads = { law.pressure }, { loadTable.top / law.top }
    loadTable.speeds, loadTable.shares = getSpeedCurve(law.speeds)
    loadTable.minimums = {}
    for index, speed in ipairs(loadTable.speeds) do
        loadTable.minimums[index] = law.minimums[speed] * law.pressure
    end
    return loadTable
end

---Returns the share of its load at 30 km/h a tyre carries at a speed, going on down past the last one of its table and the one of a trailer
-- @param table loadTable load table of the tyre
-- @param float speed speed (km/h)
-- @return float share share
local function getSpeedShare(loadTable, speed)
    local C = RMS_Config.TYRES.PRESSURE
    local beyond = math.max(speed - math.max(RMS_TyrePressure.getTopSpeed(loadTable), C.TOWED_SPEED), 0)
    return readCurve(loadTable.speeds, loadTable.shares, speed) - C.SPEED_LOSS * beyond
end

---Returns the load a tyre carries, none without air
-- @param table loadTable load table of the tyre
-- @param float pressure pressure (bar)
-- @param float speed speed (km/h)
-- @return float load load (t)
function RMS_TyrePressure.getLoad(loadTable, pressure, speed)
    local first = loadTable.pressures[1]
    local load = pressure < first and loadTable.loads[1] * (pressure / first) ^ loadTable.exponent
        or readCurve(loadTable.pressures, loadTable.loads, pressure)
    return load * getSpeedShare(loadTable, speed)
end

---Returns the load a tyre stands under at a squash, going on past the highest pressure of its table, that allows no more
-- @param table loadTable load table of the tyre
-- @param float pressure pressure (bar)
-- @param float speed speed (km/h)
-- @return float load load (t)
function RMS_TyrePressure.getStandingLoad(loadTable, pressure, speed)
    local highest = loadTable.pressures[#loadTable.pressures]
    return RMS_TyrePressure.getLoad(loadTable, pressure, speed) * math.max(pressure / highest, 1) ^ loadTable.exponent
end

---Returns the lowest pressure a load calls for, to the tenth of a bar above, within the table
-- @param table loadTable load table of the tyre
-- @param float load load (t)
-- @param float speed speed (km/h)
-- @return float pressure pressure (bar)
function RMS_TyrePressure.getPressure(loadTable, load, speed)
    local needed, first = load / getSpeedShare(loadTable, speed), loadTable.pressures[1]
    local pressure = needed < loadTable.loads[1] and first * (needed / loadTable.loads[1]) ^ (1 / loadTable.exponent)
        or readCurve(loadTable.loads, loadTable.pressures, needed)
    local lowest = loadTable.minimums[#loadTable.minimums]
    for index, lineSpeed in ipairs(loadTable.speeds) do
        if speed <= lineSpeed then
            lowest = loadTable.minimums[index]
            break
        end
    end
    return math.clamp(math.ceil(pressure * 10 - TENTH_ROUNDING) / 10, lowest, loadTable.pressures[#loadTable.pressures])
end

---Returns the fastest speed of the table of a tyre
-- @param table loadTable load table of the tyre
-- @return float speed speed (km/h)
function RMS_TyrePressure.getTopSpeed(loadTable)
    return loadTable.speeds[#loadTable.speeds]
end

---Returns the fastest speed a tyre carries a load at, at its highest pressure
-- @param table loadTable load table of the tyre
-- @param float load load (t)
-- @return float speed speed of its table (km/h), 0 for a load none of them allows
function RMS_TyrePressure.getAllowedSpeed(loadTable, load)
    for index = #loadTable.speeds, 1, -1 do
        if load <= loadTable.loads[#loadTable.loads] * loadTable.shares[index] then
            return loadTable.speeds[index]
        end
    end
    return 0
end

---Returns the air a tyre holds
-- @param table visualWheel visual wheel of the tyre
-- @return float volume volume (l)
function RMS_TyrePressure.getVolume(visualWheel)
    local C = RMS_Config.TYRES.AIR.VOLUME
    return C.scale * visualWheel.radius ^ C.radius * visualWheel.width ^ C.width
end

---Returns how fast the pressure of a tyre moves
-- @param float volume air it holds (l)
-- @param float flow free air that goes in or out (l/min)
-- @return float rate rate (bar/s)
function RMS_TyrePressure.getRate(volume, flow)
    return flow * RMS_Config.TYRES.AIR.ATMOSPHERE / volume / 60
end

---Returns the free air that leaves a tyre through its open valve
-- @param float volume air it holds (l)
-- @return float flow flow (l/min)
function RMS_TyrePressure.getPurgeFlow(volume)
    local C = RMS_Config.TYRES.AIR.PURGE
    return C.flow * (volume / C.volume) ^ C.exponent
end

---Returns the free air a hose lets through from its source to a tyre
-- @param float pressure pressure of the tyre (bar)
-- @param float sourcePressure pressure of the source (bar)
-- @return float flow flow (l/min), 0 once both pressures are the same
function RMS_TyrePressure.getHoseFlow(pressure, sourcePressure)
    local C = RMS_Config.TYRES.AIR
    local ratio = (pressure + C.ATMOSPHERE) / (sourcePressure + C.ATMOSPHERE)
    return C.COMPRESSOR_FLOW * math.sqrt(1 - math.clamp((ratio - C.CRITICAL_RATIO) / (1 - C.CRITICAL_RATIO), 0, 1) ^ 2)
end

---Returns what the open valve of a tyre lets through, for each bar before it
-- @param float volume air it holds (l)
-- @return float flow free air (l/min) by absolute bar
function RMS_TyrePressure.getValveFlow(volume)
    local C = RMS_Config.TYRES.AIR
    return RMS_TyrePressure.getPurgeFlow(volume) / (C.PURGE.pressure + C.ATMOSPHERE)
end
