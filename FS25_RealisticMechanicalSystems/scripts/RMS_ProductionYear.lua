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

---Returns the year and the English name the vehicle file declares
-- @param string xmlFilename vehicle file
-- @return integer? year year declared
-- @return string? name English name
local function getDeclaredData(xmlFilename)
    local xmlFile = XMLFile.load("RMS_ProductionYear", xmlFilename)
    local year = tonumber(xmlFile:getString("vehicle.storeData.year"))
    local name = xmlFile:getString("vehicle.storeData.name.en") or xmlFile:getString("vehicle.storeData.name")
    local params = xmlFile:getString("vehicle.storeData.name#params")
    xmlFile:delete()

    local seriesName = name ~= nil and RMS_ProductionYear.SERIES_NAMES[string.match(name, "^%$l10n_(.+)$") or ""] or nil
    if seriesName ~= nil then
        local values = {}
        for value in string.gmatch(params or "", "[^|]+") do
            table.insert(values, value)
        end
        name = string.format(seriesName, unpack(values))
    end
    return year, name
end

---Returns the key of a DLC machine, by brand and English shop name
-- @param table storeItem store item
-- @param string? name English name
-- @return string? key key in the year table
local function getDlcNameKey(storeItem, name)
    local brand = g_brandManager:getBrandByIndex(storeItem.brandIndex)
    if name == nil or string.find(name, "^%$l10n_") ~= nil then
        return nil
    end

    local brandPart = string.gsub(string.lower(brand.name), "[^%w]", "")
    local namePart = string.gsub(string.lower(name), "[^%w]", "")
    return "pdlc:" .. brandPart .. "|" .. namePart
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
        local declaredYear, name = getDeclaredData(storeItem.xmlFilename)
        entry = { year = declaredYear, source = SOURCE.FILE }
        if entry.year == nil then
            local referenceKey = key
            if string.find(storeItem.baseDir, "pdlc") ~= nil then
                referenceKey = getDlcNameKey(storeItem, name)
            end
            entry.year = referenceKey ~= nil and RMS_ProductionYearData[referenceKey] or nil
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

---Returns the production year, raised to the SCR era with AdBlue
-- @param table storeItem store item
-- @param boolean usesDef true when the machine burns AdBlue
-- @return integer year production year
-- @return string source RMS_ProductionYear.SOURCE of the year
function RMS_ProductionYear.getRaisedYear(storeItem, usesDef)
    local year, source = RMS_ProductionYear.getYear(storeItem)
    if usesDef and year < RMS_ProductionYear.SCR_MIN_YEAR then
        return RMS_ProductionYear.SCR_MIN_YEAR, source
    end

    return year, source
end

---Returns the vehicle year, raised to the SCR era with AdBlue
-- @param table vehicle vehicle
-- @param table storeItem store item
-- @return integer year production year
-- @return string source RMS_ProductionYear.SOURCE of the year
function RMS_ProductionYear.getVehicleYear(vehicle, storeItem)
    return RMS_ProductionYear.getRaisedYear(storeItem, vehicle.spec_motorized.consumersByFillTypeName.DEF ~= nil)
end
