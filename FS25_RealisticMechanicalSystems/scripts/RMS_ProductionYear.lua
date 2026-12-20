-- Copyright © 2026 Squallqt. All rights reserved.

---Production year of a store item
RMS_ProductionYear = {}

RMS_ProductionYear.DEFAULT_YEAR = 2000

RMS_ProductionYear.SCR_MIN_YEAR = 2011

RMS_ProductionYear.SOURCE = { FILE = "file", REFERENCE = "reference", UNKNOWN = "unknown" }

-- English texts of the game's series name keys, params split by "|"
RMS_ProductionYear.SERIES_NAMES = {
    shopItem_seriesX = "%s Series",
    shopItem_seriesXAdd = "%s Series %s",
    shopItem_seriesXUpper = "%s SERIES"
}

local resolved = {}
local newestYear = nil

---Returns the key of a store item in the year table
-- @param table storeItem store item
-- @return string key key in the year table
local function getStoreItemKey(storeItem)
    local prefix = storeItem.customEnvironment ~= nil and storeItem.customEnvironment .. "/" or ""
    return string.lower(prefix .. string.gsub(storeItem.rawXMLFilename, "\\", "/"))
end

---Returns the year, the English name and the power the vehicle file declares
-- @param string xmlFilename vehicle file
-- @return integer? year year declared
-- @return string? name English name
-- @return float? power highest power the shop offers (hp)
local function getDeclaredData(xmlFilename)
    local xmlFile = XMLFile.load("RMS_ProductionYear", xmlFilename)
    local year = tonumber(xmlFile:getString("vehicle.storeData.year"))
    local name = xmlFile:getString("vehicle.storeData.name.en") or xmlFile:getString("vehicle.storeData.name")
    local params = xmlFile:getString("vehicle.storeData.name#params")
    local power = nil
    for _, key in xmlFile:iterator("vehicle.motorized.motorConfigurations.motorConfiguration") do
        if xmlFile:getBool(key .. "#isSelectable", true) then
            local hp = xmlFile:getFloat(key .. "#hp")
            power = hp ~= nil and math.max(power or 0, hp) or power
        end
    end
    power = power or xmlFile:getFloat("vehicle.storeData.specs.power")
    xmlFile:delete()

    local seriesName = name ~= nil and RMS_ProductionYear.SERIES_NAMES[string.match(name, "^%$l10n_(.+)$") or ""] or nil
    if seriesName ~= nil then
        local values = {}
        for value in string.gmatch(params or "", "[^|]+") do
            table.insert(values, value)
        end
        name = string.format(seriesName, unpack(values))
    end
    return year, name, power
end

---Returns a name in lower case, letters and digits only
-- @param string name name
-- @return string simpleName simple name
local function getSimpleName(name)
    return (string.gsub(string.lower(name), "[^%w]", ""))
end

---Returns the year of a DLC machine, by brand and name, else the closest in power, its brand first
-- @param table storeItem store item
-- @param table machines machines of the DLC
-- @param string? name English name
-- @param float? power highest power (hp)
-- @return integer? year production year
local function getDlcYear(storeItem, machines, name, power)
    local brandName = getSimpleName(g_brandManager:getBrandByIndex(storeItem.brandIndex).name)
    local machineName = getSimpleName(name or "")
    local hasBrand, closest, year = false, math.huge, nil
    for _, machine in ipairs(machines) do
        local isSameBrand = machine.brand == brandName
        if isSameBrand and machine.name == machineName then
            return machine.year
        end

        if power ~= nil then
            local distance = math.abs(machine.power - power)
            if isSameBrand and not hasBrand or isSameBrand == hasBrand and distance < closest then
                hasBrand, closest, year = isSameBrand, distance, machine.year
            end
        end
    end
    return year
end

---Returns the production year of a store item, caching the result
-- @param table storeItem store item
-- @return integer year production year
-- @return string source RMS_ProductionYear.SOURCE of the year
function RMS_ProductionYear.getYear(storeItem)
    local key = getStoreItemKey(storeItem)
    local entry = resolved[key]

    if entry == nil then
        local SOURCE = RMS_ProductionYear.SOURCE
        local declaredYear, name, power = getDeclaredData(storeItem.xmlFilename)
        entry = { year = declaredYear, source = SOURCE.FILE }
        if entry.year == nil then
            local dlcMachines = RMS_ProductionYearDlc[storeItem.customEnvironment or ""]
            entry.year = dlcMachines ~= nil and getDlcYear(storeItem, dlcMachines, name, power) or RMS_ProductionYearData[key]
            entry.source = SOURCE.REFERENCE
        end
        if entry.year == nil then
            entry.year, entry.source = RMS_ProductionYear.DEFAULT_YEAR, SOURCE.UNKNOWN
        end
        resolved[key] = entry
    end

    return entry.year, entry.source
end

---Returns the age of a model, counted from the newest one known
-- @param table storeItem store item
-- @return integer age age (years)
function RMS_ProductionYear.getModelAge(storeItem)
    if newestYear == nil then
        newestYear = RMS_ProductionYear.DEFAULT_YEAR
        for _, year in pairs(RMS_ProductionYearData) do
            newestYear = math.max(newestYear, year)
        end
    end
    return newestYear - RMS_ProductionYear.getYear(storeItem)
end

---Returns the production year, raised to the SCR era when the file of the machine declares AdBlue
-- @param table storeItem store item
-- @param boolean declaresDef true when the file of the machine declares AdBlue
-- @return integer year production year
-- @return string source RMS_ProductionYear.SOURCE of the year
function RMS_ProductionYear.getRaisedYear(storeItem, declaresDef)
    local year, source = RMS_ProductionYear.getYear(storeItem)
    if declaresDef and year < RMS_ProductionYear.SCR_MIN_YEAR then
        return RMS_ProductionYear.SCR_MIN_YEAR, source
    end

    return year, source
end

---Returns the vehicle year, raised to the SCR era when its file declares AdBlue
-- @param table vehicle vehicle
-- @param table storeItem store item
-- @return integer year production year
-- @return string source RMS_ProductionYear.SOURCE of the year
function RMS_ProductionYear.getVehicleYear(vehicle, storeItem)
    return RMS_ProductionYear.getRaisedYear(storeItem, vehicle.spec_motorized.rmsDeclaresAdBlue)
end

---Tells whether a mod machine is older than the AdBlue of its kind
-- @param table storeItem store item
-- @return boolean predatesAdBlue true when it is, false without a known year
function RMS_ProductionYear.getPredatesAdBlue(storeItem)
    if not storeItem.isMod then
        return false
    end
    local year, source = RMS_ProductionYear.getYear(storeItem)
    local config = RMS_Config.EXHAUST.ADBLUE
    local firstYear = RMS_Drivetrain.getStoreItemCategoryValue(storeItem, config.ROAD_FIRST_YEARS)
        or config.BRAND_FIRST_YEARS[g_brandManager:getBrandByIndex(storeItem.brandIndex).name] or config.DEFAULT_FIRST_YEAR
    return source ~= RMS_ProductionYear.SOURCE.UNKNOWN and year < firstYear
end
