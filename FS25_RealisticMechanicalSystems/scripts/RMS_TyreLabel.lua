-- Copyright © 2026 Squallqt. All rights reserved.

---Make, model and size of a tyre as its sidewall reads
RMS_TyreLabel = {}

local RIM_DECIMALS = { ["16_1"] = "16.1", ["15_3"] = "15.3" }
local METRIC_WIDTH = 100 -- mm

---Takes the rim off the end of a size
-- @param string size name of the size
-- @return string? section what comes before the rim, nil without a rim
-- @return string? rim rim diameter (in)
-- @return boolean? isRadial true for a radial tyre
local function splitRim(size)
    local section, letter, rim = string.match(size, "^(.-)_*(L?R)(%d+_?%d*)$")
    if section ~= nil then
        return section .. string.sub(letter, 1, -2), string.gsub(rim, "_", "."), true
    end
    local whole, decimal
    section, whole, decimal = string.match(size, "^(.-)_+(%d%d)_(%d)$")
    if section ~= nil and (decimal == "5" and whole ~= "00" and whole ~= "50" or RIM_DECIMALS[whole .. "_" .. decimal] ~= nil) then
        return section, whole .. "." .. decimal, false
    end
    -- drawings of one size carry a number after it
    section, rim = string.match(size, "^(%d+x%d+)_(%d%d)_%d$")
    if section == nil then
        section, rim = string.match(size, "^(.-)_+(%d+)$")
    end
    return section, rim, false
end

---Writes the section of a tyre: its width, then its series or its width in inches
-- @param string section section in the name of the size
-- @return string text section
local function formatSection(section)
    local text = string.gsub(section, "X", "x")
    local width, series = string.match(text, "^(%d+)_+(%d+)$")
    if width ~= nil and tonumber(width) >= METRIC_WIDTH then
        return width .. "/" .. series
    end
    local diameter, rest = string.match(text, "^(%d+)__(%d+_?%d*)$")
    if diameter ~= nil then
        text = diameter .. "x" .. rest
    end
    return (string.gsub(string.gsub(text, "__", "/"), "_", "."))
end

---Returns the size of a tyre as its sidewall reads
-- @param string? name name of the file of the tyre
-- @return string? text size, nil for a name that is not a size
function RMS_TyreLabel.getSizeText(name)
    local size = string.gsub(name or "", "^%a*_", "")
    if string.find(size, "_L?R%d+$") == nil then
        size = string.gsub(size, "_%a+%d*$", "")
    end
    size = string.gsub(size, "AS$", "")
    local section, rim, isRadial = splitRim(size)
    if section == nil or string.find(section, "^%d") == nil then
        return nil
    end
    return formatSection(section) .. (isRadial and " R" or "-") .. rim
end

local modelsByPath = {}

---Returns the model of a tyre
-- @param string? path file of the tyre
-- @return string? model name of the model, nil for a tyre without any
local function getModel(path)
    if path ~= nil and modelsByPath[path] == nil then
        local xmlFile = XMLFile.load("rmsTyre", path)
        modelsByPath[path] = xmlFile:getString("wheel.metadata#name", "")
        xmlFile:delete()
    end
    return modelsByPath[path or ""]
end

---Returns the make, the model and the size of a tyre
-- @param table tyre visual wheel and tyre of RMS_TyreWear
-- @return string text label, empty for a tyre that tells nothing
function RMS_TyreLabel.getText(tyre)
    local path = tyre.visualWheel.externalXMLFilename
    local make, size = string.match(path or "", "([^/]+)/[^/]+/([^/]+)%.xml$")
    local brand = make ~= nil and g_brandManager:getBrandByName(make) or nil
    local words = {}
    if brand ~= nil then
        table.insert(words, brand.title)
    end
    local model = getModel(path)
    if not string.isNilOrWhitespace(model) then
        table.insert(words, model)
    end
    local text, sizeText = table.concat(words, " "), RMS_TyreLabel.getSizeText(size)
    if sizeText == nil then
        return text
    end
    return text ~= "" and string.format("%s · %s", text, sizeText) or sizeText
end
