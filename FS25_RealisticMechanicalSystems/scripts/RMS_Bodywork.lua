-- Copyright © 2026 Squallqt. All rights reserved.

---Paint service rules shared by the quote and the server transaction
RMS_Bodywork = {}

RMS_Bodywork.TOUCHUP = "rms_bodywork_touchup"
RMS_Bodywork.FULL = "rms_bodywork_full"
RMS_Bodywork.MIN_TOUCHUP_WEAR = 0.01
RMS_Bodywork.MAX_TOUCHUP_WEAR = 0.30
RMS_Bodywork.FULL_PRICES = { 3000, 6000, 14000 }
RMS_Bodywork.TOUCHUP_SHARE = 0.4
RMS_Bodywork.COLOR_ZONES = {"baseColor", "designColor", "rimColor"}
RMS_Bodywork.DURATION_HOURS = {
    [RMS_Bodywork.TOUCHUP] = {1, 2, 3},
    [RMS_Bodywork.FULL] = {8, 16, 24}
}
local previewParameters = {
    "colorScale", "smoothnessScale", "metalnessScale", "clearCoatSmoothness",
    "clearCoatIntensity", "porosity"
}
local previewMaps = {"detailDiffuse", "detailNormal", "detailSpecular"}

---Returns the detail map of a paint material, nil when the material is not paint
-- @param entityId node shape
-- @param integer materialIndex material of the shape
-- @return string? filename detail map, lower case
local function getPaintDetailDiffuse(node, materialIndex)
    local slotName = getMaterialSlotName(node, materialIndex)
    if type(slotName) ~= "string" or slotName == "" then
        return nil
    end

    local materialId = getMaterial(node, materialIndex)
    if materialId == nil or materialId == 0 then
        return nil
    end
    local red, green, blue = getMaterialCustomParameter(materialId, "colorScale")
    if red == nil or green == nil or blue == nil then
        return nil
    end
    local detailDiffuse = nil
    for _, mapName in ipairs(previewMaps) do
        local filename = getMaterialCustomMapFilename(materialId, mapName)
        if type(filename) ~= "string" or filename == "" then
            return nil
        end
        if mapName == "detailDiffuse" then
            detailDiffuse = filename
        end
    end
    return detailDiffuse:lower()
end

---Calls back on every painted material below a node
-- @param entityId node node searched
-- @param function callback called on each painted material
-- @param table colorSlots material slots painted, by name
local function visitPaintMaterials(node, callback, colorSlots)
    if getHasClassId(node, ClassIds.SHAPE) then
        for materialIndex = 0, getNumOfMaterials(node) - 1 do
            local detailDiffuse = getPaintDetailDiffuse(node, materialIndex)
            if detailDiffuse ~= nil then
                local slotName = getMaterialSlotName(node, materialIndex)
                if colorSlots[slotName]
                    or detailDiffuse:find("calibratedpaint_", 1, true) ~= nil
                    or detailDiffuse:find("metalpainted", 1, true) ~= nil
                    or detailDiffuse:find("plasticpainted", 1, true) ~= nil then
                    callback(node, materialIndex)
                end
            end
        end
    end
    for childIndex = 0, getNumOfChildren(node) - 1 do
        visitPaintMaterials(getChildAt(node, childIndex), callback, colorSlots)
    end
end

---Restores the original native maps and shader values
-- @param table vehicle vehicle
-- @param boolean finalized true once the repaint is over
function RMS_Bodywork.restorePreview(vehicle, finalized)
    local spec = vehicle.spec_RealisticMechanicalSystems
    for _, original in ipairs(spec.bodyworkPreviewMaterials or {}) do
        if entityExists(original.node) then
            local materialId = getMaterial(original.node, original.materialIndex)
            for _, mapName in ipairs(previewMaps) do
                local map = original.maps[mapName]
                if map ~= nil and map.filename ~= nil then
                    materialId = setMaterialCustomMapFromFile(
                        materialId, mapName, map.filename, false, map.isSRGB, false)
                end
            end
            if materialId ~= getMaterial(original.node, original.materialIndex) then
                setMaterial(original.node, materialId, original.materialIndex)
            end
            for _, parameterName in ipairs(previewParameters) do
                local values = original.parameters[parameterName]
                if values ~= nil and values[1] ~= nil then
                    setShaderParameter(original.node, parameterName,
                        values[1], values[2], values[3], values[4], false, original.materialIndex)
                end
            end
        end
    end
    spec.bodyworkPreviewMaterials = nil
    spec.bodyworkPreviewActive = false
    spec.bodyworkPreviewFinalized = finalized
    spec.bodyworkCrawlerRimApplied = nil
end

---Shows the stripped paint while a full repaint runs, the original once it does not
-- @param table vehicle vehicle
function RMS_Bodywork.syncPreview(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if not vehicle.isClient then
        return
    end
    local running = spec.currentState == RealisticMechanicalSystems.STATUS.BODYWORK
        and spec.serviceOptionOne == RMS_Bodywork.FULL
    if not running then
        if spec.bodyworkPreviewActive then
            RMS_Bodywork.restorePreview(vehicle, false)
        else
            spec.bodyworkPreviewFinalized = false
        end
        if spec.currentState == RealisticMechanicalSystems.STATUS.READY then
            RMS_Bodywork.syncCrawlerRimColor(vehicle)
        end
        return
    end
    if spec.bodyworkPreviewActive or spec.bodyworkPreviewFinalized then
        return
    end

    local colorSlots = {}
    for _, zone in ipairs(RMS_Bodywork.getColorZones(vehicle)) do
        for name in pairs(RMS_Bodywork.getColorTargetSlots(vehicle, zone)) do
            colorSlots[name] = true
        end
    end
    local strippedMaterial = VehicleMaterial.new(vehicle.baseDirectory)
    if not strippedMaterial:setTemplateName("SHARED_SILVER") then
        return
    end
    local originals = {}
    for _, component in ipairs(vehicle.components) do
        visitPaintMaterials(component.node, function(node, materialIndex)
            local materialId = getMaterial(node, materialIndex)
            local maps = {}
            for _, mapName in ipairs(previewMaps) do
                local filename = getMaterialCustomMapFilename(materialId, mapName)
                if filename ~= nil then
                    maps[mapName] = {
                        filename = filename,
                        isSRGB = getMaterialCustomMapIsSRGB(materialId, mapName)
                    }
                end
            end
            local parameters = {}
            for _, parameterName in ipairs(previewParameters) do
                parameters[parameterName] = {getShaderParameter(node, parameterName, materialIndex)}
            end
            originals[#originals + 1] = {
                node = node,
                materialIndex = materialIndex,
                maps = maps,
                parameters = parameters
            }
            strippedMaterial:applyToMaterial(node, materialIndex, false)
        end, colorSlots)
    end
    spec.bodyworkPreviewMaterials = originals
    spec.bodyworkPreviewActive = true
end

---Blocks the game's repaint on a machine RMS manages
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param any ... arguments of the game's function
-- @return any ... what the game's function returns
function RMS_Bodywork.repaintVehicle(vehicle, superFunc, ...)
    local spec = vehicle.spec_RealisticMechanicalSystems
    if spec ~= nil and not spec.isExcludedVehicle then
        return
    end
    return superFunc(vehicle, ...)
end

---Returns the volume tier of a machine size
-- @param table size width, length and height (m)
-- @return integer? tier 1 to 3, nil without a size
function RMS_Bodywork.getSizeTier(size)
    local width, length, height = size.width, size.length, size.height
    if width <= 0 or length <= 0 or height <= 0 then
        return nil
    end

    local volume = width * length * height
    if volume < 20 then
        return 1
    end
    return volume <= 100 and 2 or 3
end

---Returns the paint wear of a machine, nil without one
-- @param table vehicle vehicle
-- @return float? wear wear, 0 to 1
function RMS_Bodywork.getWear(vehicle)
    if vehicle.spec_wearable == nil then
        return nil
    end
    return vehicle:getWearTotalAmount()
end

---Returns a price in game money, rounded up to ten
-- @param float realPrice price before the economic difficulty
-- @return float price price in game money
local function getRoundedGamePrice(realPrice)
    return math.ceil(RMS_Utils.getGamePrice(realPrice) / 10) * 10
end

---Returns the price of a paint service, nil when it is not offered
-- @param table vehicle vehicle
-- @param string mode RMS_Bodywork.TOUCHUP or FULL
-- @param string? workshopType workshop
-- @return float? price price
function RMS_Bodywork.getPrice(vehicle, mode, workshopType)
    if RMS_Bodywork.DURATION_HOURS[mode] == nil or RMS_Bodywork.getSizeTier(vehicle.size) == nil then
        return nil
    end
    local currentWear = RMS_Bodywork.getWear(vehicle)
    if currentWear == nil or (mode == RMS_Bodywork.TOUCHUP
        and (currentWear < RMS_Bodywork.MIN_TOUCHUP_WEAR
            or currentWear > RMS_Bodywork.MAX_TOUCHUP_WEAR)) then
        return nil
    end
    local tier = RMS_Bodywork.getSizeTier(vehicle.size)
    local price = RMS_Bodywork.FULL_PRICES[tier]
    if mode == RMS_Bodywork.TOUCHUP then
        price = price * RMS_Bodywork.TOUCHUP_SHARE * math.sqrt(currentWear)
        -- the farm buys the paint and works at the wage of its own hand
        if workshopType == RealisticMechanicalSystems.WORKSHOP.OWN then
            price = price - RMS_Bodywork.DURATION_HOURS[mode][tier] * RMS_Config.SERVICES.LABOUR_RATE
                * (1 - RMS_Config.WORKSHOPS.OWN_LABOUR_SHARE)
        end
    end
    return getRoundedGamePrice(price)
end

---Returns the duration of a paint service in ms, by the size of the machine
-- @param table vehicle vehicle
-- @param string mode RMS_Bodywork.TOUCHUP or FULL
-- @return float? duration duration (ms), nil without a size
function RMS_Bodywork.getDurationMs(vehicle, mode)
    local tier = RMS_Bodywork.getSizeTier(vehicle.size)
    local hours = RMS_Bodywork.DURATION_HOURS[mode]
    if tier == nil or hours == nil then
        return nil
    end
    return hours[tier] * 3600000
end

---Returns the configuration index of a color selection
-- @param integer|table selection index, or custom color with its index
-- @return integer index configuration index
local function getSelectionIndex(selection)
    return type(selection) == "table" and selection.index or selection
end

---Tells whether a material slot is found below a node
-- @param entityId node node searched
-- @param string slotName material slot
-- @return boolean hasSlot true when found
local function hasMaterialSlot(node, slotName)
    if getHasClassId(node, ClassIds.SHAPE) then
        for materialIndex = 0, getNumOfMaterials(node) - 1 do
            if getMaterialSlotName(node, materialIndex) == slotName then
                return true
            end
        end
    end
    for childIndex = 0, getNumOfChildren(node) - 1 do
        if hasMaterialSlot(getChildAt(node, childIndex), slotName) then
            return true
        end
    end
    return false
end

---Tells whether a material slot is found on a machine
-- @param table vehicle vehicle
-- @param string slotName material slot
-- @return boolean hasSlot true when found
local function vehicleHasMaterialSlot(vehicle, slotName)
    for _, component in ipairs(vehicle.components) do
        if hasMaterialSlot(component.node, slotName) then
            return true
        end
    end
    return false
end

---Collects the rim material slots of a crawler
-- @param entityId node node searched
-- @param table slots slots found, by name
local function collectCrawlerRimSlots(node, slots)
    if node == nil or not entityExists(node) then
        return
    end
    if getHasClassId(node, ClassIds.SHAPE) then
        for materialIndex = 0, getNumOfMaterials(node) - 1 do
            local name = getMaterialSlotName(node, materialIndex)
            if type(name) == "string" and (name == "rim_inner_mat" or name == "rim_outer_mat"
                or name:match("_rim_inner_mat$") ~= nil or name:match("_rim_outer_mat$") ~= nil) then
                slots[name] = true
            end
        end
    end
    for childIndex = 0, getNumOfChildren(node) - 1 do
        collectCrawlerRimSlots(getChildAt(node, childIndex), slots)
    end
end

---Returns the color configurations of a store item
-- @param table? storeItem store item
-- @return table zones color configurations
local function getStoreColorZones(storeItem)
    local configurations = storeItem ~= nil and storeItem.configurations or nil
    local zones = {}
    if configurations == nil then
        return zones
    end
    for _, zone in ipairs(g_vehicleConfigurationManager:getSortedConfigurationTypes()) do
        local items = configurations[zone]
        if items ~= nil and items[1] ~= nil and items[1]:isa(VehicleConfigurationItemColor) then
            zones[#zones + 1] = zone
        end
    end
    return zones
end

---Returns the color configurations of a machine
-- @param table vehicle vehicle
-- @return table zones color configurations
function RMS_Bodywork.getColorZones(vehicle)
    return getStoreColorZones(g_storeManager:getItemByXMLFilename(vehicle.configFileName))
end

---Tells whether a color of a purchase is the one the item comes in
-- @param table storeItem store item
-- @param table configurations configurations of the purchase
-- @param table? saleItem used machine on sale
-- @param string zone color configuration
-- @param integer index color picked
-- @return boolean isSelected true for the color it comes in
local function getIsPurchaseColorSelected(storeItem, configurations, saleItem, zone, index)
    if saleItem ~= nil then
        return ConfigurationUtil.hasBoughtConfiguration(saleItem, zone, index)
    end
    if index == storeItem.defaultConfigurationIds[zone] then
        return true
    end
    for _, configSet in ipairs(storeItem.configurationSets) do
        if configSet.configurations[zone] == index
            and ConfigurationUtil.getConfigurationsMatchConfigSets(configurations, {configSet}) then
            return true
        end
    end
    return false
end

---Returns what the colors of a purchase cost under RMS
-- @param table storeItem store item
-- @param table configurations configurations of the purchase
-- @param table? saleItem used machine on sale
-- @return float? paintPrice full repaint price, 0 when every color is the one already selected, nil when RMS does not track the item
-- @return float? optionPrice price of the color options
-- @return string? paintedZone first zone repainted
function RMS_Bodywork.getPurchaseColorPrices(storeItem, configurations, saleItem)
    if storeItem.configurations == nil
        or storeItem.configurations[RealisticMechanicalSystems.WARRANTY_CONFIGURATION] == nil then
        return nil
    end
    local optionPrice, paintedZone = 0, nil
    for _, zone in ipairs(getStoreColorZones(storeItem)) do
        local index = configurations[zone]
        if index ~= nil then
            if saleItem == nil or not ConfigurationUtil.hasBoughtConfiguration(saleItem, zone, index) then
                optionPrice = optionPrice + storeItem.configurations[zone][index].price
            end
            if paintedZone == nil and not getIsPurchaseColorSelected(storeItem, configurations, saleItem, zone, index) then
                paintedZone = zone
            end
        end
    end
    if paintedZone == nil then
        return 0, optionPrice, nil
    end
    local size = StoreItemUtil.getSizeValues(storeItem.xmlFilename, "vehicle", 0, configurations)
    return getRoundedGamePrice(RMS_Bodywork.FULL_PRICES[RMS_Bodywork.getSizeTier(size)]), optionPrice, paintedZone
end

---Returns the material slots a color configuration paints
-- @param table vehicle vehicle
-- @param string zone color configuration
-- @return table slots material slots, by name
function RMS_Bodywork.getColorTargetSlots(vehicle, zone)
    local slots = {}
    local desc = g_vehicleConfigurationManager:getConfigurationDescByName(zone)
    vehicle.xmlFile:iterate(desc.configurationsKey .. ".material", function(_, materialKey)
        local name = vehicle.xmlFile:getValue(materialKey .. "#materialSlotName")
        if name ~= nil and vehicleHasMaterialSlot(vehicle, name) then
            slots[name] = true
        end
    end)
    if zone:match("^agriBumperColor%d*$") ~= nil and DefaultVehiclesConfigurations ~= nil then
        local source = DefaultVehiclesConfigurations
        local xmlFile = XMLFile.loadIfExists(
            "agriBumperDefaultVehicles", source.DEFAULT_VEHICLE_XML, source.DEFAULT_VEHICLE_SCHEMA)
        if xmlFile ~= nil then
            local key = source.getMatchingDefaultVehicleKey(
                xmlFile, vehicle.xmlFile.filename, vehicle.xmlFile.filename)
            if key ~= nil then
                local configurationsKey = desc.configurationsKey:gsub("^vehicle%.", key .. ".")
                xmlFile:iterate(configurationsKey .. ".material", function(_, materialKey)
                    local name = xmlFile:getValue(materialKey .. "#materialSlotName")
                    if name ~= nil and vehicleHasMaterialSlot(vehicle, name) then
                        slots[name] = true
                    end
                end)
            end
            xmlFile:delete()
        end
    end
    if zone == "rimColor" and vehicle.spec_wheels ~= nil then
        for _, name in ipairs({"rim_inner_mat", "rim_outer_mat"}) do
            if vehicleHasMaterialSlot(vehicle, name) then
                slots[name] = true
            end
        end
    end
    if zone == "rimColor" and vehicle.spec_crawlers ~= nil then
        for _, crawler in ipairs(vehicle.spec_crawlers.crawlers) do
            if crawler.rimMaterial == nil then
                collectCrawlerRimSlots(crawler.loadedCrawler, slots)
            end
        end
    end
    return slots
end

---Applies the selected rim color to crawler rims without their own material
-- @param table vehicle vehicle
function RMS_Bodywork.syncCrawlerRimColor(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local crawlers = vehicle.spec_crawlers
    local index = vehicle.configurations.rimColor
    if crawlers == nil or index == nil then
        return
    end
    local rimColors = vehicle.configurationData.rimColor
    local colorData = rimColors ~= nil and rimColors[index] or nil
    local color = colorData ~= nil and colorData.color or nil
    local signature = tostring(index)
    if color ~= nil then
        signature = string.format("%s:%.6f:%.6f:%.6f", index, color[1], color[2], color[3])
    end
    spec.bodyworkCrawlerRimApplied = spec.bodyworkCrawlerRimApplied or {}
    for _, crawler in ipairs(crawlers.crawlers) do
        local node = crawler.loadedCrawler
        if crawler.rimMaterial == nil and node ~= nil and entityExists(node) then
            local applied = spec.bodyworkCrawlerRimApplied[crawler]
            if applied == nil or applied.node ~= node or applied.signature ~= signature then
                local slots = {}
                collectCrawlerRimSlots(node, slots)
                if next(slots) == nil then
                    spec.bodyworkCrawlerRimApplied[crawler] = {node = node, signature = signature}
                else
                    local material = VehicleConfigurationItemColor.getMaterialByColorConfiguration(vehicle, "rimColor")
                    if material ~= nil then
                        local success = false
                        for name in pairs(slots) do
                            success = material:apply(node, name) or success
                        end
                        if success then
                            spec.bodyworkCrawlerRimApplied[crawler] = {node = node, signature = signature}
                        end
                    end
                end
            end
        end
    end
end

---Tells whether a color fits the configuration sets with the other selections
-- @param table vehicle vehicle
-- @param string zone color configuration
-- @param integer index color tried
-- @param table indices selections of the other zones
-- @param table? configurationSets configuration sets of the store item
-- @return boolean isFit true when it fits
local function matchesColorConfigurationSets(vehicle, zone, index, indices, configurationSets)
    if configurationSets == nil or next(configurationSets) == nil then
        return true
    end
    local candidate = {}
    for name, currentIndex in pairs(vehicle.configurations) do
        candidate[name] = currentIndex
    end
    for name, selection in pairs(indices) do
        local selectedIndex = getSelectionIndex(selection)
        if type(selectedIndex) == "number" and selectedIndex ~= 0 then
            candidate[name] = selectedIndex
        end
    end
    candidate[zone] = index
    return ConfigurationUtil.getConfigurationsMatchConfigSets(candidate, configurationSets)
end

---Returns the colors a zone may take
-- @param table vehicle vehicle
-- @param string zone color configuration
-- @param table indices selections of the zones
-- @return table choices index and item of each color
function RMS_Bodywork.getColorChoices(vehicle, zone, indices)
    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    local configurations = storeItem ~= nil and storeItem.configurations or nil
    local configurationSets = storeItem ~= nil and storeItem.configurationSets or nil
    local sourceItems = configurations ~= nil and configurations[zone] or nil
    local choices = {}
    for index, item in ipairs(sourceItems or {}) do
        if item.isSelectable ~= false and item.color ~= nil
            and matchesColorConfigurationSets(vehicle, zone, index, indices, configurationSets) then
            table.insert(choices, {index = index, item = item})
        end
    end
    return choices
end

---Returns the custom color choice of a zone, nil without one
-- @param table vehicle vehicle
-- @param string zone color configuration
-- @param table indices selections of the zones
-- @return table? choice index and item of the custom color
function RMS_Bodywork.getCustomColorChoice(vehicle, zone, indices)
    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    local configurations = storeItem ~= nil and storeItem.configurations or nil
    for index, item in ipairs(configurations ~= nil and configurations[zone] or {}) do
        if item.isCustomColor and item.onPostLoad ~= nil
            and matchesColorConfigurationSets(vehicle, zone, index, indices, storeItem.configurationSets) then
            return {index = index, item = item}
        end
    end
    return nil
end

---Tells whether a color has three channels between 0 and 1
-- @param any color color to check
-- @return boolean isValid true for a valid color
function RMS_Bodywork.isValidColor(color)
    if type(color) ~= "table" then
        return false
    end
    for i = 1, 3 do
        local value = color[i]
        if type(value) ~= "number" or value ~= value or value < 0 or value > 1 then
            return false
        end
    end
    return true
end

---Returns the selected colors as a string, nil when one is invalid
-- @param table vehicle vehicle
-- @param table indices selections of the zones
-- @return string? encoded encoded colors
function RMS_Bodywork.encodeColors(vehicle, indices)
    local tokens = {}
    for _, zone in ipairs(RMS_Bodywork.getColorZones(vehicle)) do
        local selection = indices[zone] or 0
        if type(selection) == "table" then
            if type(selection.index) ~= "number" or not RMS_Bodywork.isValidColor(selection.color) then
                return nil
            end
            local color = selection.color
            tokens[#tokens + 1] = string.format("%s=%d,%.6f,%.6f,%.6f",
                zone, selection.index, color[1], color[2], color[3])
        elseif type(selection) == "number" and selection >= 0 and selection == math.floor(selection) then
            tokens[#tokens + 1] = string.format("%s=%d", zone, selection)
        else
            return nil
        end
    end
    return "z;" .. table.concat(tokens, ";")
end

---Returns the color selections of a string, nil when it is invalid
-- @param string? value encoded colors
-- @return table? selections selections by zone
function RMS_Bodywork.decodeColors(value)
    if type(value) ~= "string" then
        return nil
    end
    if value:sub(1, 2) == "z;" then
        local selections = {}
        for token in value:sub(3):gmatch("[^;]+") do
            local zone, numeric = token:match("^([%w_]+)=(%d+)$")
            if zone ~= nil then
                if selections[zone] ~= nil then
                    return nil
                end
                selections[zone] = tonumber(numeric)
            else
                local index, red, green, blue
                zone, index, red, green, blue = token:match(
                    "^([%w_]+)=(%d+),([%d%.]+),([%d%.]+),([%d%.]+)$")
                if zone == nil or selections[zone] ~= nil then
                    return nil
                end
                local color = {tonumber(red), tonumber(green), tonumber(blue)}
                if not RMS_Bodywork.isValidColor(color) then
                    return nil
                end
                selections[zone] = {index = tonumber(index), color = color}
            end
        end
        return selections
    end
    local base, design, rim = value:match("^(%d+):(%d+):(%d+)$")
    if base ~= nil then
        return {baseColor = tonumber(base), designColor = tonumber(design), rimColor = tonumber(rim)}
    end
    local baseToken, designToken, rimToken = value:match("^c;([^;]+);([^;]+);([^;]+)$")
    if baseToken == nil then
        return nil
    end
    local selections = {}
    for index, token in ipairs({baseToken, designToken, rimToken}) do
        local numeric = token:match("^(%d+)$")
        local selection = numeric ~= nil and tonumber(numeric) or nil
        if selection == nil then
            local colorIndex, red, green, blue = token:match("^(%d+),([%d%.]+),([%d%.]+),([%d%.]+)$")
            selection = colorIndex ~= nil and {
                index = tonumber(colorIndex), color = {tonumber(red), tonumber(green), tonumber(blue)}
            } or nil
            if selection == nil or not RMS_Bodywork.isValidColor(selection.color) then
                return nil
            end
        end
        selections[RMS_Bodywork.COLOR_ZONES[index]] = selection
    end
    return selections
end

---Tells whether encoded colors are all offered on the machine
-- @param table vehicle vehicle
-- @param string? encoded encoded colors
-- @return boolean isValid true when all are offered
function RMS_Bodywork.validateColors(vehicle, encoded)
    local indices = RMS_Bodywork.decodeColors(encoded)
    if indices == nil then
        return false
    end
    local zones = RMS_Bodywork.getColorZones(vehicle)
    local available = {}
    for _, zone in ipairs(zones) do
        available[zone] = true
    end
    for zone, selected in pairs(indices) do
        if not available[zone] and getSelectionIndex(selected) ~= 0 then
            return false
        end
    end
    for _, zone in ipairs(zones) do
        local selected = indices[zone] or 0
        if type(selected) == "table" then
            local choice = RMS_Bodywork.getCustomColorChoice(vehicle, zone, indices)
            if choice == nil or choice.index ~= selected.index or not RMS_Bodywork.isValidColor(selected.color) then
                return false
            end
        elseif selected ~= 0 then
            local valid = false
            for _, choice in ipairs(RMS_Bodywork.getColorChoices(vehicle, zone, indices)) do
                if choice.index == selected then
                    valid = true
                    break
                end
            end
            if not valid then
                return false
            end
        end
    end
    return true
end

---Tells whether a paint service may be ordered at a workshop
-- @param table vehicle vehicle
-- @param string? workshopType workshop
-- @param string? mode RMS_Bodywork.TOUCHUP or FULL
-- @param string? encoded encoded colors of a full repaint
-- @return boolean isAllowed true when it may be ordered
function RMS_Bodywork.isAllowed(vehicle, workshopType, mode, encoded)
    local rmsSpec = vehicle.spec_RealisticMechanicalSystems
    if rmsSpec.isExcludedVehicle or rmsSpec.currentState ~= RealisticMechanicalSystems.STATUS.READY then
        return false
    end
    local wear = RMS_Bodywork.getWear(vehicle)
    if wear == nil or RMS_Bodywork.getSizeTier(vehicle.size) == nil then
        return false
    end
    if mode == RMS_Bodywork.TOUCHUP then
        return (workshopType == RealisticMechanicalSystems.WORKSHOP.OWN
            or workshopType == RealisticMechanicalSystems.WORKSHOP.DEALER)
            and wear >= RMS_Bodywork.MIN_TOUCHUP_WEAR
            and wear <= RMS_Bodywork.MAX_TOUCHUP_WEAR
            and (encoded == nil or encoded == "")
    end
    return mode == RMS_Bodywork.FULL
        and workshopType == RealisticMechanicalSystems.WORKSHOP.DEALER
        and RMS_Bodywork.validateColors(vehicle, encoded)
end

---Clears the paint wear of a machine
-- @param table vehicle vehicle
function RMS_Bodywork.clearWear(vehicle)
    local spec = vehicle.spec_wearable
    for _, nodeData in ipairs(spec ~= nil and spec.wearableNodes or {}) do
        vehicle:setNodeWearAmount(nodeData, 0, true)
    end
end

---Applies a new color to the rims and hubs
-- @param table vehicle vehicle
-- @param string zone color configuration
-- @param table? previousMaterial material of the color before
-- @param table? material material of the new color
local function refreshWheelColor(vehicle, zone, previousMaterial, material)
    local wheels = vehicle.spec_wheels
    if wheels == nil then
        return
    end
    local wheelMaterials = {
        {"rimMaterial", "rim_inner_mat"},
        {"rimMaterial", "rim_outer_mat"},
        {"innerRimMaterial", "rim_inner_mat"},
        {"outerRimMaterial", "rim_outer_mat"},
        {"additionalMaterial", "rim_additional_mat"},
        {"hubMaterial", "hub_main_mat"},
        {"hubBoltMaterial", "hub_bolt_mat"}
    }
    for _, entry in ipairs(wheelMaterials) do
        local name, slotName = entry[1], entry[2]
        local rimField = name == "rimMaterial" or name == "innerRimMaterial"
            or name == "outerRimMaterial" or name == "additionalMaterial"
        local materialKey = "vehicle.wheels." .. name
        local usesRimColor = zone == "rimColor" and rimField and material ~= nil
            and not vehicle.xmlFile:getBool(materialKey .. "#useBaseColor", false)
            and vehicle.xmlFile:getValue(materialKey .. "#useDesignColorIndex") == nil
            and (name == "rimMaterial"
                or not vehicle.xmlFile:hasProperty(materialKey)
                or vehicle.xmlFile:getBool(materialKey .. "#useRimColor", false))
        if usesRimColor or (previousMaterial ~= nil and wheels[name] == previousMaterial) then
            wheels[name] = material
        end
        if wheels[name] ~= nil then
            wheels[name]:applyToVehicle(vehicle, slotName)
        end
    end
    local hubMaterials = {
        {"material", "hub_main_mat"},
        {"boltMaterial", "hub_bolt_mat"},
        {"additionalMaterial", "hub_main_additional_mat"},
        {"boltAdditionalMaterial", "hub_bolt_additional_mat"}
    }
    for _, hub in ipairs(wheels.hubs or {}) do
        for _, entry in ipairs(hubMaterials) do
            local name, slotName = entry[1], entry[2]
            if previousMaterial ~= nil and hub[name] == previousMaterial then
                hub[name] = material
            end
            if hub[name] ~= nil then
                hub[name]:apply(hub.node, slotName)
            end
        end
    end
    for _, wheel in pairs(wheels.wheels or {}) do
        for _, visualWheel in ipairs(wheel.visualWheels or {}) do
            if previousMaterial ~= nil and visualWheel.rimMaterial == previousMaterial then
                visualWheel.rimMaterial = material
            end
            visualWheel:postLoad()
        end
    end
end

---Applies encoded colors to a machine, false when they are invalid
-- @param table vehicle vehicle
-- @param string? encoded encoded colors
-- @return boolean isApplied true once applied
function RMS_Bodywork.applyColors(vehicle, encoded)
    local indices = RMS_Bodywork.decodeColors(encoded)
    if indices == nil or not RMS_Bodywork.validateColors(vehicle, encoded) then
        return false
    end
    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    local selectedItems = {}
    local previousMaterials = {}
    local zones = RMS_Bodywork.getColorZones(vehicle)
    for _, zone in ipairs(zones) do
        local selectedIndex = getSelectionIndex(indices[zone] or 0)
        local index = selectedIndex ~= 0 and selectedIndex or vehicle.configurations[zone]
        local item = storeItem.configurations[zone][index]
        if selectedIndex ~= 0 and (item == nil or item.onPostLoad == nil) then
            return false
        end
        if item ~= nil and item.onPostLoad ~= nil then
            selectedItems[zone] = item
            if zone == "baseColor" or zone == "rimColor" or zone:match("^designColor%d*$") ~= nil then
                previousMaterials[zone] = VehicleConfigurationItemColor.getMaterialByColorConfiguration(
                    vehicle, zone)
            end
        end
    end
    for _, zone in ipairs(zones) do
        local selection = indices[zone] or 0
        local index = getSelectionIndex(selection)
        if index ~= 0 then
            if type(selection) == "table" then
                vehicle.configurationData[zone] = vehicle.configurationData[zone] or {}
                vehicle.configurationData[zone][index] = {
                    color = {selection.color[1], selection.color[2], selection.color[3]},
                    materialTemplateName = selectedItems[zone].materialTemplateName
                }
            end
            ConfigurationUtil.addBoughtConfiguration(g_vehicleConfigurationManager, vehicle, zone, index)
            ConfigurationUtil.setConfiguration(vehicle, zone, index)
        end
        if selectedItems[zone] ~= nil then
            selectedItems[zone]:onPostLoad(vehicle, index ~= 0 and index or vehicle.configurations[zone])
            if previousMaterials[zone] ~= nil then
                refreshWheelColor(vehicle, zone, previousMaterials[zone], selectedItems[zone]:getMaterial(vehicle))
            end
        end
    end
    return true
end
