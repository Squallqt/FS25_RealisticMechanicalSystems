-- Copyright © 2026 Squallqt. All rights reserved.

---Workshop stock allocation, quote and service transaction, run on the server
RMS_FluidWorkshop = {}

RMS_FluidWorkshop.RESULT = {
    OK = "OK",
    MOBILE_DIAGNOSTIC = "MOBILE_DIAGNOSTIC",
    MOBILE_DIAGNOSTIC_BUSY = "MOBILE_DIAGNOSTIC_BUSY",
    MOBILE_HEAVY_WORK = "MOBILE_HEAVY_WORK",
    MOBILE_HIGH_VOLTAGE = "MOBILE_HIGH_VOLTAGE",
    INVALID = "INVALID",
    WORKSHOP_NOT_FOUND = "WORKSHOP_NOT_FOUND",
    STOCK_INSUFFICIENT = "STOCK_INSUFFICIENT",
    PRICE_UNAVAILABLE = "PRICE_UNAVAILABLE",
    NOT_ENOUGH_MONEY = "NOT_ENOUGH_MONEY",
    SERVICE_REFUSED = "SERVICE_REFUSED",
    CONSUMPTION_FAILED = "CONSUMPTION_FAILED",
    REMAP_TOP = "REMAP_TOP",
    REMAP_BY_TUNER = "REMAP_BY_TUNER",
    REMAP_BY_DEALER = "REMAP_BY_DEALER",
    REMAP_LEASED = "REMAP_LEASED",
    REMAP_NOT_ELIGIBLE = "REMAP_NOT_ELIGIBLE"
}

RMS_FluidWorkshop.sellingPoints = {}

RMS_FluidWorkshop.RESULT_TEXT_KEYS = {
    WORKSHOP_NOT_FOUND = "rms_fluid_service_workshop_not_found",
    STOCK_INSUFFICIENT = "rms_fluid_service_stock_insufficient",
    PRICE_UNAVAILABLE = "rms_fluid_service_price_unavailable",
    NOT_ENOUGH_MONEY = "shop_messageNotEnoughMoneyToBuy",
    SERVICE_REFUSED = "rms_fluid_service_refused",
    CONSUMPTION_FAILED = "rms_fluid_service_consumption_failed",
    MOBILE_DIAGNOSTIC = "rms_mobile_workshop_diagnostic_required",
    MOBILE_DIAGNOSTIC_BUSY = "rms_mobile_workshop_diagnostic_busy",
    MOBILE_HEAVY_WORK = "rms_mobile_workshop_heavy_work_required",
    MOBILE_HIGH_VOLTAGE = "rms_mobile_workshop_high_voltage_required",
    REMAP_TOP = "rms_remap_refusal_top",
    REMAP_BY_TUNER = "rms_remap_refusal_restore_tuner",
    REMAP_BY_DEALER = "rms_remap_refusal_restore_dealer",
    REMAP_LEASED = "rms_remap_refusal_leased",
    REMAP_NOT_ELIGIBLE = "rms_remap_refusal_not_eligible",
    INVALID = "rms_fluid_service_refused"
}

RMS_FluidWorkshop.REMAP_REFUSALS = { top = "REMAP_TOP", byTuner = "REMAP_BY_TUNER", byDealer = "REMAP_BY_DEALER", leased = "REMAP_LEASED",
    notEligible = "REMAP_NOT_ELIGIBLE" }

---Returns the share of a repair fluid the warranty does not supply
-- @param table vehicle vehicle
-- @param table requirement fluid requirement
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @return float share share, 0 to 1
function RMS_FluidWorkshop.getUncoveredFluidShare(vehicle, requirement, serviceKind, workshopKind)
    if serviceKind ~= RealisticMechanicalSystems.STATUS.REPAIR then return 1 end
    local ids = requirement.listedFaults
    if #ids == 0 then return vehicle:getIsWarrantyCovered(workshopKind) and 0 or 1 end
    local total, uncovered = 0, 0
    for _, id in ipairs(ids) do
        local debt = vehicle.spec_RealisticMechanicalSystems.fluidLeakLossDebt[id] or 0
        total = total + debt
        if not vehicle:getIsWarrantyCovered(workshopKind, id) then uncovered = uncovered + debt end
    end
    return total > 0 and uncovered / total or 0
end

---Returns the fluid lines the warranty does not supply
-- @param table vehicle vehicle
-- @param table requirements fluid requirements
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @return table lines fluid lines left to the stock
local function getStockRequirements(vehicle, requirements, serviceKind, workshopKind)
    local result = {}
    for _, requirement in ipairs(requirements) do
        local share = RMS_FluidWorkshop.getUncoveredFluidShare(vehicle, requirement, serviceKind, workshopKind)
        if share > 0 then
            local line = RMS_Utils.copyEntries(requirement)
            line.liters = requirement.liters * share
            table.insert(result, line)
        end
    end
    return result
end

---Tells whether a workshop tops the fluids up
-- @param string? workshopKind workshop
-- @return boolean isOffered true at the dealer
function RMS_FluidWorkshop.getIsTopUpOffered(workshopKind)
    return workshopKind == RealisticMechanicalSystems.WORKSHOP.DEALER
end

---Tells whether an overhaul works on a system carrying a high voltage fault
-- @param table vehicle vehicle
-- @param string? firstChoice extent of the overhaul
-- @param string? secondChoice systems of an overhaul of some, joined by commas
-- @return boolean isHighVoltage true for such an overhaul
local function getIsHighVoltageOverhaul(vehicle, firstChoice, secondChoice)
    local systemKeys = RMS_Utils.getOverhaulSystemKeys(firstChoice, secondChoice)
    for id, operation in pairs(RMS_Config.SERVICES.REPAIR_OPERATIONS) do
        local definition = RMS_Breakdowns.DEFINITIONS[id]
        if operation.mobileRequirement == "MOBILE_HIGH_VOLTAGE" and definition.fitsMachine(vehicle)
            and (systemKeys == nil or systemKeys[RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, definition.system)]) then
            return true
        end
    end
    return false
end

---Tells whether a workshop may run a service, else why and on which operation
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @param string? firstChoice first option of the service
-- @param string? secondChoice system of a partial overhaul
-- @param string? diagnosticRefusal why the workshop cannot read the controllers, from getDiagnosticToolRefusal
-- @return boolean isAllowed true when the workshop may run it
-- @return string? reason requirement the workshop lacks
-- @return string? operation option or part key the reason is about
function RMS_FluidWorkshop.getWorkshopAvailability(vehicle, serviceKind, workshopKind, firstChoice, secondChoice, diagnosticRefusal)
    local workshops = RealisticMechanicalSystems.WORKSHOP
    if serviceKind == RealisticMechanicalSystems.STATUS.REMAP then
        local isAllowed, refusal = RMS_EngineRemap.getAvailability(vehicle, workshopKind, firstChoice)
        if refusal ~= nil then return false, RMS_FluidWorkshop.REMAP_REFUSALS[refusal] end
        return isAllowed, not isAllowed and "INVALID" or nil
    end
    if workshopKind ~= workshops.MOBILE and workshopKind ~= workshops.OWN
        or not RMS_Config.WORKSHOPS.MOBILE_LIMITS_ENABLED then
        return true
    end
    local isMobile = workshopKind == workshops.MOBILE
    local states = RealisticMechanicalSystems.STATUS
    if serviceKind == states.MAINTENANCE then return true end
    if serviceKind == states.OVERHAUL then
        if isMobile then return false, "MOBILE_HEAVY_WORK", firstChoice end
        if getIsHighVoltageOverhaul(vehicle, firstChoice, secondChoice) then return false, "MOBILE_HIGH_VOLTAGE", firstChoice end
        return true
    end
    if serviceKind == states.INSPECTION then
        local types = RealisticMechanicalSystems.INSPECTION_LEVELS
        if diagnosticRefusal ~= nil and (firstChoice == types.STANDARD or firstChoice == types.COMPLETE) then
            return false, diagnosticRefusal, firstChoice
        end
        return true
    end
    if serviceKind == states.REPAIR then
        for _, id in ipairs(RealisticMechanicalSystems.getRepairQueue(vehicle, firstChoice, workshopKind)) do
            local requirement = RMS_Config.SERVICES.REPAIR_OPERATIONS[id].mobileRequirement
            local refusal = requirement == "MOBILE_DIAGNOSTIC" and diagnosticRefusal
                or requirement ~= "MOBILE_DIAGNOSTIC" and (requirement == "MOBILE_HIGH_VOLTAGE" or requirement ~= nil and isMobile) and requirement
                or nil
            if refusal ~= nil then
                return false, refusal, RMS_Utils.getBreakdownPartKey(vehicle, RMS_Breakdowns.DEFINITIONS[id])
            end
        end
    end
    return true
end

local DIAGNOSTIC_ADVICE = { MOBILE_DIAGNOSTIC = "rms_workshop_diagnostic_missing", MOBILE_DIAGNOSTIC_BUSY = "rms_workshop_diagnostic_busy" }

---Returns the text of what a workshop lacks to run a service, empty when it may
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param string? diagnosticRefusal why the workshop cannot read the controllers, from getDiagnosticToolRefusal
-- @return string text restriction
function RMS_FluidWorkshop.getWorkshopRestrictionText(vehicle, serviceKind, workshopKind, firstChoice, secondChoice, diagnosticRefusal)
    local allowed, reason, operation = RMS_FluidWorkshop.getWorkshopAvailability(vehicle, serviceKind, workshopKind, firstChoice,
        secondChoice, diagnosticRefusal)
    if allowed then return "" end
    local advice = DIAGNOSTIC_ADVICE[reason]
    return string.format(g_i18n:getText(advice ~= nil and "rms_workshop_diagnostic_blocked" or "rms_mobile_workshop_operation_blocked"),
        g_i18n:getText(operation or serviceKind), g_i18n:getText(RMS_FluidWorkshop.RESULT_TEXT_KEYS[reason]),
        advice ~= nil and g_i18n:getText(advice) or nil)
end

---Returns the exact fluid requirements used by a workshop transaction
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @return table requirements fluid requirements
function RMS_FluidWorkshop.getTransactionRequirements(vehicle, serviceKind, workshopKind, firstChoice, secondChoice)
    local faultsTreated = serviceKind == RealisticMechanicalSystems.STATUS.REPAIR
        and RealisticMechanicalSystems.getRepairQueue(vehicle, firstChoice, workshopKind) or {}
    return RMS_Fluids.getServiceRequirements(vehicle, serviceKind, firstChoice, secondChoice, faultsTreated)
end

-- Four decimals preserve volumes above EPSILON (0.0001 L)
local MAX_LITER_DECIMAL_PLACES = 4

---Formats a fluid quantity without rounding a small positive volume to zero
-- @param float? liters liters
-- @return string text formatted liters
function RMS_FluidWorkshop.formatLiters(liters)
    local value = math.max(tonumber(liters) or 0, 0)
    local decimalPlaces = 1

    while decimalPlaces < MAX_LITER_DECIMAL_PLACES and value > 0
        and math.floor(value * (10 ^ decimalPlaces)) == 0 do
        decimalPlaces = decimalPlaces + 1
    end

    return g_i18n:formatNumber(value, decimalPlaces)
end

local MODE_TEXT_KEYS = {
    topUp = "rms_fluid_mode_top_up",
    replace = "rms_fluid_mode_replace",
    repair = "rms_fluid_mode_repair"
}

---Formats one fluid operation as its circuit, liters and performed operation
-- @param table vehicle vehicle
-- @param string circuit fluid circuit
-- @param float liters liters
-- @param string? mode "topUp", "replace" or "repair"
-- @param boolean? compact true for the short name of the circuit
-- @return string text formatted operation
function RMS_FluidWorkshop.formatRequirement(vehicle, circuit, liters, mode, compact)
    return string.format(
        "%s %s %s (%s)",
        g_i18n:getText(RMS_Fluids.getCircuitTextKey(vehicle, circuit, compact)),
        RMS_FluidWorkshop.formatLiters(liters),
        g_i18n:getText("unit_literShort"),
        g_i18n:getText(MODE_TEXT_KEYS[mode] or "rms_fluid_mode_top_up")
    )
end

---Shows a localized service transaction failure, with what to do when the workshop lacks a diagnostic PC
-- @param string result RMS_FluidWorkshop.RESULT
function RMS_FluidWorkshop.showResult(result)
    local key = RMS_FluidWorkshop.RESULT_TEXT_KEYS[result]
    if key == nil then
        return
    end
    local text, advice = g_i18n:getText(key), DIAGNOSTIC_ADVICE[result]
    if advice ~= nil then
        text = text .. "\n" .. g_i18n:getText(advice)
    end
    InfoDialog.show(text)
end

---Tells whether the mobile workshop runs from its screen, without a selling point
-- @param string? workshopKind workshop
-- @return boolean isScreenOnly true for such a workshop
local function getIsScreenOnlyMobileWorkshop(workshopKind)
    return workshopKind == RealisticMechanicalSystems.WORKSHOP.MOBILE
        and g_modIsLoaded["FS25_mobileWorkshop"] == true
end

---Returns the root vehicle of an object
-- @param table? object object
-- @return table? vehicle root vehicle
local function getRootVehicle(object)
    if object == nil then
        return nil
    end
    if object.getRootVehicle ~= nil then
        return object:getRootVehicle()
    end
    return object.rootVehicle or object
end

---Resolves a trigger shape through its compound to the object the game registered
-- @param entityId shapeId shape in the trigger
-- @return table? object object registered
local function getObjectFromShape(shapeId)
    if not entityExists(shapeId) then
        return nil
    end
    local nodeToObject = g_currentMission.nodeToObject
    while shapeId ~= 0 do
        local object = nodeToObject[shapeId]
        if object ~= nil then
            return object
        end
        shapeId = getParent(shapeId)
    end
    return nil
end

---Returns the object a workshop zone stands on: its building, or the vehicle carrying a mobile workshop
-- @param table sellingPoint selling point of the workshop
-- @return table? object placeable or vehicle
function RMS_FluidWorkshop.getSellingPointObject(sellingPoint)
    if sellingPoint.owningPlaceable ~= nil then
        return sellingPoint.owningPlaceable
    end
    -- a workshop deleted while its screen is open has lost its zone
    return sellingPoint.sellTriggerNode ~= nil and getObjectFromShape(sellingPoint.sellTriggerNode) or nil
end

---Returns the workshop zone standing on an object
-- @param table object placeable or vehicle
-- @return table? sellingPoint selling point of the workshop, nil without one
function RMS_FluidWorkshop.getObjectSellingPoint(object)
    for _, sellingPoint in ipairs(RMS_FluidWorkshop.sellingPoints) do
        if RMS_FluidWorkshop.getSellingPointObject(sellingPoint) == object then
            return sellingPoint
        end
    end
    return nil
end

---Tells whether a vehicle touches the native workshop vehicle zone
-- @param table vehicle vehicle
-- @param table sellingPoint selling point of the workshop
-- @return boolean isInside true when it touches the zone
function RMS_FluidWorkshop.getIsVehicleInSellingPoint(vehicle, sellingPoint)
    local targetRoot = vehicle:getRootVehicle()
    for shapeId, inRange in pairs(sellingPoint.vehicleShapesInRange) do
        if inRange and getRootVehicle(getObjectFromShape(shapeId)) == targetRoot then
            return true
        end
    end
    return false
end

---Finds the workshop selling point containing the vehicle
-- @param table vehicle vehicle
-- @param string? workshopKind workshop
-- @param table? preferred selling point tried first
-- @return table? sellingPoint selling point
function RMS_FluidWorkshop.findSellingPoint(vehicle, workshopKind, preferred)
    ---Tells whether a selling point is a workshop of the type looked for
    -- @param table sellingPoint selling point
    -- @return boolean isMatch true for that type
    local function matchesWorkshopType(sellingPoint)
        return workshopKind == RealisticMechanicalSystems.WORKSHOP.DEALER and not sellingPoint.ownWorkshop
            or workshopKind == RealisticMechanicalSystems.WORKSHOP.OWN and sellingPoint.ownWorkshop and not sellingPoint.mobileWorkshop
            or workshopKind == RealisticMechanicalSystems.WORKSHOP.MOBILE and sellingPoint.mobileWorkshop
    end

    if preferred ~= nil and matchesWorkshopType(preferred) then
        return RMS_FluidWorkshop.getIsVehicleInSellingPoint(vehicle, preferred) and preferred or nil
    end

    for _, sellingPoint in ipairs(RMS_FluidWorkshop.sellingPoints) do
        if matchesWorkshopType(sellingPoint) and RMS_FluidWorkshop.getIsVehicleInSellingPoint(vehicle, sellingPoint) then
            return sellingPoint
        end
    end
    return nil
end

---Returns why a workshop cannot read the controllers of a machine: no trolley carrying a PC in its zone, or in reach for a mobile workshop without a zone
-- @param table vehicle machine
-- @param string? workshopKind workshop
-- @param table? sellingPoint selling point of the workshop open, nil for the one the vehicle stands in
-- @return string? refusal RESULT of the missing PC, nil when the workshop reads them
function RMS_FluidWorkshop.getDiagnosticToolRefusal(vehicle, workshopKind, sellingPoint)
    local workshops = RealisticMechanicalSystems.WORKSHOP
    if workshopKind ~= workshops.MOBILE and workshopKind ~= workshops.OWN
        or not RMS_Config.WORKSHOPS.MOBILE_LIMITS_ENABLED or not RMS_DiagnosticTool.getHasControllers(vehicle) then
        return nil
    end
    local objects = {}
    local zone = RMS_FluidWorkshop.findSellingPoint(vehicle, workshopKind, sellingPoint)
    if zone ~= nil then
        for shapeId, inRange in pairs(zone.vehicleShapesInRange) do
            local object = inRange and getObjectFromShape(shapeId) or nil
            if object ~= nil then
                objects[object] = true
            end
        end
    elseif getIsScreenOnlyMobileWorkshop(workshopKind) then
        for _, object in pairs(g_currentMission.vehicleSystem.vehicles) do
            if object[RMS_DiagnosticTool.SPEC_TABLE_NAME] ~= nil
                and RMS_BatteryCharger.getDistanceToMachine(object, vehicle) <= RMS_BatteryCharger.MAX_DISTANCE then
                objects[object] = true
            end
        end
    end
    local refusal = "MOBILE_DIAGNOSTIC"
    for object in pairs(objects) do
        local spec = object[RMS_DiagnosticTool.SPEC_TABLE_NAME]
        if spec ~= nil and spec.hasPc and object:getOwnerFarmId() == vehicle:getOwnerFarmId() and RMS_BatteryCharger.getIsAlive(object) then
            local target = RMS_DiagnosticTool.getTarget(object)
            if target == nil or target == vehicle then
                return nil
            end
            refusal = "MOBILE_DIAGNOSTIC_BUSY"
        end
    end
    return refusal
end

---Collects the farm's containers in the native workshop vehicle zone
-- @param table vehicle vehicle
-- @param table? sellingPoint selling point of the workshop
-- @param integer farmId farm
-- @return table containers containers in the zone
function RMS_FluidWorkshop.collectContainers(vehicle, sellingPoint, farmId)
    local containers = {}
    local seen = {}

    for shapeId, inRange in pairs(sellingPoint ~= nil and sellingPoint.vehicleShapesInRange or {}) do
        local object = inRange and getObjectFromShape(shapeId) or nil
        if object ~= nil and not seen[object] then
            seen[object] = true
            local spec = object[RMS_FluidContainer.SPEC_TABLE_NAME]
            if spec ~= nil and object:getOwnerFarmId() == farmId
                and not object.isDeleted and not object.isDeleting and not object.markedForDeletion and not spec.isCarried then
                local distance = calcDistanceFrom(object.rootNode, vehicle.rootNode)
                local productKey = object:getRMSFluidProductKey()
                local networkId = NetworkUtil.getObjectId(object) or 0
                for index = 1, object:getRMSFluidSlotCount() do
                    local liters = object:getRMSFluidLiters(index)
                    if liters > RMS_Fluids.EPSILON then
                        table.insert(containers, {
                            object = object,
                            index = index,
                            productKey = productKey,
                            available = liters,
                            percentage = object:getRMSFluidPercentage(index),
                            distance = distance,
                            networkId = networkId
                        })
                    end
                end
            end
        end
    end
    return containers
end

---Allocates the fluids from the containers in the zone, the emptiest and nearest first
-- @param table vehicle vehicle
-- @param table? sellingPoint selling point of the workshop
-- @param integer farmId farm
-- @param table requirements fluid lines to supply
-- @return table? allocations liters per container, nil on shortage
-- @return table shortages missing liters by circuit
function RMS_FluidWorkshop.allocateStock(vehicle, sellingPoint, farmId, requirements)
    local allocations = {}
    local shortages = {}
    if #requirements == 0 then
        return allocations, shortages
    end
    local containers = RMS_FluidWorkshop.collectContainers(vehicle, sellingPoint, farmId)

    for _, requirement in ipairs(requirements) do
        local candidates = {}
        for _, container in ipairs(containers) do
            if container.available > RMS_Fluids.EPSILON
                and RMS_Fluids.getIsProductCompatible(container.productKey, requirement.circuit)
                and RMS_Fluids.getIsProductSuited(vehicle, container.productKey, requirement.circuit) then
                table.insert(candidates, container)
            end
        end

        table.sort(candidates, function(a, b)
            if math.abs(a.percentage - b.percentage) > RMS_Fluids.EPSILON then
                return a.percentage < b.percentage
            end
            if math.abs(a.distance - b.distance) > RMS_Fluids.EPSILON then
                return a.distance < b.distance
            end
            if a.networkId ~= b.networkId then
                return a.networkId < b.networkId
            end
            return a.index < b.index
        end)

        local remaining = requirement.liters
        for _, container in ipairs(candidates) do
            if remaining <= RMS_Fluids.EPSILON then
                break
            end
            local amount = math.min(container.available, remaining)
            table.insert(allocations, {
                container = container.object,
                index = container.index,
                liters = amount,
                productKey = container.productKey,
                circuit = requirement.circuit
            })
            container.available = container.available - amount
            remaining = remaining - amount
        end

        if remaining > RMS_Fluids.EPSILON then
            shortages[requirement.circuit] = (shortages[requirement.circuit] or 0) + remaining
        end
    end
    return next(shortages) == nil and allocations or nil, shortages
end

---Tells whether the workshop supplies the fluids itself
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @return boolean isSupplied true when it supplies them
local function getIsFluidSupplied(vehicle, serviceKind, workshopKind)
    return workshopKind == RealisticMechanicalSystems.WORKSHOP.DEALER
        or serviceKind == RealisticMechanicalSystems.STATUS.MAINTENANCE and vehicle:isLeaseMaintenanceCovered(workshopKind)
end

---Tells whether a workshop takes the fluids of an order from the farm's stock
-- @param table vehicle vehicle
-- @param string? workshopKind workshop
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @return boolean drawsStock true when it takes them from the stock
function RMS_FluidWorkshop.getDrawsStock(vehicle, workshopKind, serviceKind)
    return not getIsFluidSupplied(vehicle, serviceKind, workshopKind)
end

---Tells whether the order needs fluid from the farm's stock
-- @param table vehicle vehicle
-- @param string? workshopKind workshop
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param table requirements fluid requirements
-- @return boolean needsStock true when it needs the stock
function RMS_FluidWorkshop.getNeedsStock(vehicle, workshopKind, serviceKind, requirements)
    if getIsFluidSupplied(vehicle, serviceKind, workshopKind) then
        return false
    end
    for _, requirement in ipairs(requirements) do
        if RMS_FluidWorkshop.getUncoveredFluidShare(vehicle, requirement, serviceKind, workshopKind) > 0 then
            return true
        end
    end
    return false
end

---Tells what a farm or mobile workshop zone lacks to run a service
-- @param table vehicle vehicle
-- @param table? sellingPoint selling point of the workshop
-- @param string? workshopKind workshop
-- @param table jobs in their order, each { serviceKind, requirements }
-- @return table shortages missing liters by circuit
function RMS_FluidWorkshop.getStockShortages(vehicle, sellingPoint, workshopKind, jobs)
    local lines = {}
    for _, job in ipairs(jobs) do
        if not getIsFluidSupplied(vehicle, job.serviceKind, workshopKind) then
            for _, line in ipairs(getStockRequirements(vehicle, job.requirements, job.serviceKind, workshopKind)) do
                table.insert(lines, line)
            end
        end
    end
    if #lines == 0 then
        return {}
    end
    local _, shortages = RMS_FluidWorkshop.allocateStock(vehicle,
        RMS_FluidWorkshop.findSellingPoint(vehicle, workshopKind, sellingPoint), vehicle:getOwnerFarmId(), lines)
    return shortages
end

---Returns the dealer price per litre of a circuit, from its cheapest drum
-- @param table vehicle vehicle
-- @param string circuit fluid circuit
-- @return float? price price per litre, nil without a drum
-- @return string? productKey product of that drum
local function getDealerPricePerLiter(vehicle, circuit)
    local cheapestPerLiter, cheapestProduct = nil, nil
    for productKey, product in pairs(RMS_Fluids.PRODUCTS) do
        if product.compatibleCircuits[circuit]
            and RMS_Fluids.getIsProductSuited(vehicle, productKey, circuit) then
            for _, capacity in ipairs(product.capacities) do
                if capacity >= 200 then
                    local perLiter = product.storePrices[capacity] / capacity
                    if cheapestPerLiter == nil or perLiter < cheapestPerLiter then
                        cheapestPerLiter, cheapestProduct = perLiter, productKey
                    end
                end
            end
        end
    end
    return cheapestPerLiter ~= nil and RMS_Utils.getGamePrice(cheapestPerLiter) or nil, cheapestProduct
end

---Returns the winter grade of the engine oil the dealer pours in a machine
-- @param table vehicle vehicle
-- @return float grade winter grade
function RMS_FluidWorkshop.getDealerWinterGrade(vehicle)
    local _, productKey = getDealerPricePerLiter(vehicle, "crankcaseOil")
    return RMS_Fluids.getWinterGrade(productKey)
end

---Sets the winter grade of the engine oil a service pours: the drums it draws from, the dealer's oil for the rest
-- @param table vehicle vehicle
-- @param table requirements fluid requirements of the running service
-- @param table allocations litres drawn from the drums of the farm
local function setPouredWinterGrade(vehicle, requirements, allocations)
    local liters = 0
    for _, requirement in ipairs(requirements) do
        if requirement.circuit == "crankcaseOil" then
            liters = liters + requirement.liters
        end
    end

    local grade = RMS_FluidWorkshop.getDealerWinterGrade(vehicle)
    local poured = grade
    for _, allocation in ipairs(allocations) do
        if allocation.circuit == "crankcaseOil" then
            poured = poured + (RMS_Fluids.getWinterGrade(allocation.productKey) - grade) * allocation.liters / liters
        end
    end
    for _, requirement in ipairs(requirements) do
        if requirement.circuit == "crankcaseOil" then
            requirement.winterGrade = poured
        end
    end
end

---Returns the dealer price of the reserved fluids
-- @param table vehicle vehicle
-- @param table requirements fluid requirements
-- @return float? price price, nil when a circuit has no price
function RMS_FluidWorkshop.getDealerFluidPrice(vehicle, requirements)
    local total = 0
    for circuit, liters in pairs(RMS_Fluids.getRequiredLitersByCircuit(requirements)) do
        local pricePerLiter = getDealerPricePerLiter(vehicle, circuit)
        if pricePerLiter == nil then
            return nil
        end
        total = total + liters * pricePerLiter
    end
    return total
end

---Builds the invoice lines of a service
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param float workPrice price of the service, fluids left out
-- @param table requirements fluid requirements
-- @param boolean isFluidBilled true when the fluids are billed
-- @param boolean readsCodes true when the workshop reads the fault codes
-- @return table lines kind, key, mode, liters and price of each line
function RMS_FluidWorkshop.buildInvoice(vehicle, serviceKind, workshopKind, firstChoice, secondChoice, workPrice, requirements, isFluidBilled,
    readsCodes)
    local lines = {}
    local callOut = (serviceKind == RealisticMechanicalSystems.STATUS.INSPECTION or serviceKind == RealisticMechanicalSystems.STATUS.REPAIR
        or serviceKind == RealisticMechanicalSystems.STATUS.TYRES) and RealisticMechanicalSystems.getCallOutPrice(workshopKind) or 0

    if serviceKind == RealisticMechanicalSystems.STATUS.REPAIR then
        for _, repairLine in ipairs(vehicle:getRepairPriceLines(firstChoice, secondChoice, workshopKind)) do
            table.insert(lines, { kind = repairLine.isPreventive and "preventive" or "repair", key = repairLine.faultId, liters = 0,
                price = repairLine.price,
                warrantyReason = repairLine.warrantyReason, labour = repairLine.labour, hours = repairLine.labourHours,
                parts = repairLine.parts, kit = repairLine.kit, worn = repairLine.worn, gross = repairLine.gross,
                partQuality = repairLine.partQuality, repairMethod = repairLine.repairMethod, ownParts = repairLine.ownParts,
                kitParts = repairLine.kitParts, wornParts = repairLine.wornParts, months = repairLine.warrantyReason == "part"
                    and vehicle.spec_RealisticMechanicalSystems.partWarranty[repairLine.faultId] - vehicle.age or nil })
        end
        if readsCodes and RMS_FaultMemory.hasEntries(vehicle) then
            table.insert(lines, { kind = "clearCodes", key = "", liters = 0, price = 0 })
        end
    elseif serviceKind == RealisticMechanicalSystems.STATUS.OVERHAUL then
        for _, overhaulLine in ipairs(vehicle:getOverhaulPriceLines(firstChoice, secondChoice, workshopKind)) do
            table.insert(lines, { kind = "overhaul", key = overhaulLine.system or "", liters = 0, price = overhaulLine.price,
                labour = overhaulLine.labour, hours = overhaulLine.hours, parts = overhaulLine.parts, kit = 0, worn = 0,
                gross = overhaulLine.price, partQuality = RealisticMechanicalSystems.PART_QUALITIES.OEM, repairMethod = firstChoice, ownParts = {},
                kitParts = {}, wornParts = {} })
        end
    elseif serviceKind == RealisticMechanicalSystems.STATUS.MAINTENANCE then
        for _, maintenanceLine in ipairs(vehicle:getMaintenancePriceLines(firstChoice, secondChoice, workshopKind)) do
            table.insert(lines, { kind = maintenanceLine.kind, key = maintenanceLine.key or "", liters = 0, price = maintenanceLine.price })
        end
    elseif serviceKind == RealisticMechanicalSystems.STATUS.TYRES then
        for _, tyreLine in ipairs(RMS_TyreWorkshop.getPriceLines(vehicle, firstChoice, workshopKind, secondChoice)) do
            table.insert(lines, { kind = "tyres", key = tyreLine.group, mode = tyreLine.mode, liters = 0, price = tyreLine.price, labour = tyreLine.labour,
                hours = tyreLine.hours, parts = tyreLine.parts, kit = 0, worn = 0, gross = tyreLine.price, ownParts = {}, kitParts = {},
                wornParts = {} })
        end
    elseif serviceKind ~= RealisticMechanicalSystems.STATUS.REFILL then
        table.insert(lines, { kind = "service", key = "", liters = 0, price = workPrice - callOut })
    end
    if callOut > 0 then
        table.insert(lines, { kind = "callOut", key = "", liters = 0, price = callOut })
    end

    for _, requirement in ipairs(requirements) do
        local liters = requirement.liters
        table.insert(lines, {
            kind = "fluid",
            key = requirement.circuit,
            mode = requirement.mode,
            liters = liters,
            price = isFluidBilled and liters * RMS_FluidWorkshop.getUncoveredFluidShare(
                vehicle, requirement, serviceKind, workshopKind) * getDealerPricePerLiter(vehicle, requirement.circuit) or 0
        })
    end

    return lines
end

---Returns the price of the service, fluids left out
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @return float price price
local function getTransactionServicePrice(vehicle, serviceKind, workshopKind, firstChoice, secondChoice)
    if serviceKind == RealisticMechanicalSystems.STATUS.REFILL then
        return 0
    end
    return math.max(vehicle:getWorkshopPrice(serviceKind, firstChoice, secondChoice, workshopKind), 0)
end

---Tells whether the dealer bills the fluids
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @return boolean isBilled true when the fluids are billed
local function getIsFluidBilled(vehicle, serviceKind, workshopKind)
    return workshopKind == RealisticMechanicalSystems.WORKSHOP.DEALER
        and not (serviceKind == RealisticMechanicalSystems.STATUS.REPAIR and vehicle:getIsWarrantyCovered(workshopKind))
        and not (serviceKind == RealisticMechanicalSystems.STATUS.MAINTENANCE and vehicle:isLeaseMaintenanceCovered(workshopKind))
end

---Returns the displayed transaction price, dealer fluids included
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @return float? price price, nil when a fluid has no dealer price
function RMS_FluidWorkshop.getTransactionPrice(vehicle, serviceKind, workshopKind, firstChoice, secondChoice)
    local workPrice = getTransactionServicePrice(vehicle, serviceKind, workshopKind, firstChoice, secondChoice)
    if not getIsFluidBilled(vehicle, serviceKind, workshopKind) then
        return workPrice
    end

    local requirements = RMS_FluidWorkshop.getTransactionRequirements(vehicle, serviceKind, workshopKind, firstChoice, secondChoice)
    if RMS_FluidWorkshop.getDealerFluidPrice(vehicle, requirements) == nil then return nil end
    local total = 0
    -- only the dealer bills the fluids, and it reads the fault codes with its own tool
    for _, line in ipairs(RMS_FluidWorkshop.buildInvoice(vehicle, serviceKind, workshopKind, firstChoice, secondChoice,
        workPrice, requirements, true, true)) do total = total + line.price end
    return total
end

---Returns the bill a service would charge, line by line
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param boolean readsCodes true when the workshop reads the fault codes
-- @param table? requirements fluid requirements the server counted, the vehicle's own when nil
-- @return table? lines invoice lines, nil when the price is unknown
function RMS_FluidWorkshop.getTransactionInvoice(vehicle, serviceKind, workshopKind, firstChoice, secondChoice, readsCodes, requirements)
    requirements = requirements or RMS_FluidWorkshop.getTransactionRequirements(vehicle, serviceKind, workshopKind, firstChoice, secondChoice)
    local isFluidBilled = getIsFluidBilled(vehicle, serviceKind, workshopKind)
    if isFluidBilled and RMS_FluidWorkshop.getDealerFluidPrice(vehicle, requirements) == nil then
        return nil
    end
    return RMS_FluidWorkshop.buildInvoice(vehicle, serviceKind, workshopKind, firstChoice, secondChoice,
        getTransactionServicePrice(vehicle, serviceKind, workshopKind, firstChoice, secondChoice), requirements, isFluidBilled, readsCodes)
end

local WARRANTY_STATUS = {
    factory = "rms_garage_quote_warranty_covered", part = "rms_garage_quote_warranty_covered", used = "rms_garage_quote_warranty_used",
    expired = "rms_garage_quote_warranty_expired", own = "rms_garage_quote_warranty_own", lease = "rms_garage_quote_warranty_lease",
    remapped = "rms_garage_quote_warranty_remapped"
}
local WARRANTY_PAYS = { factory = true, part = true, used = true }
-- reasons the warranty repairs the part for, its own way
local COVERING = { factory = true, part = true }
local WARRANTY_LABELS = { factory = "rms_garage_quote_warranty_label_factory", part = "rms_garage_quote_warranty_label_part" }

---Returns what the warranty does for a repaired part
-- @param string reason warranty reason of its line
-- @return string status words that follow the warranty label
-- @return boolean isCovered true when the warranty pays for the part
-- @return string label the warranty the status speaks of
function RMS_FluidWorkshop.getWarrantyStatus(reason)
    local label = g_i18n:getText(WARRANTY_LABELS[reason] or "rms_garage_quote_warranty_label")
    if RealisticMechanicalSystems.getIsWarrantyRefusal(reason) then
        return string.format(g_i18n:getText("rms_garage_quote_warranty_refused"), g_i18n:getText("rms_warranty_" .. reason)), false, label
    end
    return g_i18n:getText(WARRANTY_STATUS[reason]), WARRANTY_PAYS[reason] == true, label
end

local COVER_NAMES = { factory = "rms_garage_quote_cover_factory", part = "rms_garage_quote_cover_part", used = "rms_garage_quote_cover_used" }

local CONSUMABLE_QUALITY_KEYS = { USED = "rms_machine_consumable_types_used", AFTERMARKET = "rms_machine_consumable_types_aftermarket",
    OEM = "rms_machine_consumable_types_oem" }

---Returns the text key of a quality of filters and fluids, nil for none
-- @param string? partQuality RealisticMechanicalSystems.PART_QUALITIES
-- @return string? textKey l10n key
function RMS_FluidWorkshop.getConsumableQualityKey(partQuality)
    return CONSUMABLE_QUALITY_KEYS[RMS_Utils.getEnumKey(RealisticMechanicalSystems.PART_QUALITIES, partQuality) or ""]
end

---Returns the labour text of a quote line, its hours to a tenth under ten, to a hundredth under a tenth
-- @param float hours labour hours
-- @return string text labour
function RMS_FluidWorkshop.formatLabour(hours)
    return string.format(g_i18n:getText("rms_garage_quote_labour"), g_i18n:formatNumber(hours, hours < 0.1 and 2 or hours < 10 and 1 or 0))
end

---Adds to a repair group what its fault costs, then its warranty
-- @param table vehicle vehicle
-- @param table group quote group
-- @param table line invoice line of the fault
-- @param float price price of the line
local function addRepairLines(vehicle, group, line, price)
    local R = RealisticMechanicalSystems
    ---Adds a priced line under the group
    -- @param string label label of the line
    -- @param float? amount price of the line
    -- @param boolean? isCovered true when the warranty pays it
    local function sub(label, amount, isCovered)
        table.insert(group.lines, { kind = "sub", label = label, price = amount, isCovered = isCovered })
    end
    ---Adds a bullet per part under the group
    -- @param table parts parts
    local function bullets(parts)
        for _, partId in ipairs(parts) do
            table.insert(group.lines, { kind = "bullet", label = RMS_Utils.getBreakdownPartName(partId, vehicle) })
        end
    end
    local reason = line.warrantyReason
    -- a bill logged before the quote split its costs keeps its price alone
    if line.labour ~= nil then
        local quality = g_i18n:getText(RMS_Utils.getSystemLabel(vehicle, line.partQuality))
        if line.labour > 0 then
            sub(RMS_FluidWorkshop.formatLabour(line.hours), line.labour)
        end
        -- a quick fix fits no part, nor does a state but for its flat rate
        local isQuickFix = line.repairMethod == R.REPAIR_METHODS.LOW
        if not isQuickFix and not RMS_Breakdowns.DEFINITIONS[line.key].isPartFault then
            if line.parts > 0 then
                sub(g_i18n:getText("rms_record_invoice_workshop_flat_rate"), line.parts)
            end
        elseif not isQuickFix then
            sub(string.format(g_i18n:getText(line.kind == "preventive" and "rms_garage_quote_preventive" or "rms_garage_quote_parts_fault"), quality),
                line.parts)
            bullets(line.ownParts)
            if #line.kitParts > 0 then
                local kit = R.getRenewalGroup(line.key)
                sub(string.format(g_i18n:getText("rms_garage_quote_rebuild_" .. kit.key), quality), line.kit)
                bullets(line.kitParts)
            end
            if #line.wornParts > 0 then
                sub(string.format(g_i18n:getText("rms_garage_quote_worn_parts"), quality), line.worn)
                bullets(line.wornParts)
            end
        end
        local covered = line.gross - price
        if COVER_NAMES[reason] ~= nil and covered > 0 then
            group.isFree = price <= 0
            local name = g_i18n:getText(COVER_NAMES[reason])
            if reason == "part" and line.months ~= nil then
                name = string.format("%s · %s", name, string.format(g_i18n:getText(line.months == 1 and "rms_service_month"
                    or "rms_service_months"), line.months))
            end
            sub(name, -covered, true)
            local key = reason == "used" and "rms_garage_quote_cover_part_only" or "rms_garage_quote_cover_full"
            table.insert(group.lines, { kind = "note", label = g_i18n:getText(key), isCovered = key == "rms_garage_quote_cover_full" })
            return
        end
    end
    if reason ~= nil and reason ~= "expired" and (WARRANTY_STATUS[reason] ~= nil or R.getIsWarrantyRefusal(reason)) then
        local status, isCovered, label = RMS_FluidWorkshop.getWarrantyStatus(reason)
        group.isFree = isCovered and price <= 0
        table.insert(group.lines, { kind = "note", label = label .. " " .. status, isCovered = isCovered, isWarning = not isCovered })
    end
end

---Builds the quote of a service from its bill, as each page shows it
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param table? invoice bill of the service
-- @param string? workshopKind workshop that does or did the work
-- @return table groups label, price, isFree and lines (kind sub, bullet or note) of each group
function RMS_FluidWorkshop.getQuoteGroups(vehicle, serviceKind, firstChoice, secondChoice, invoice, workshopKind)
    local R = RealisticMechanicalSystems
    local groups, maintenance, fluids = {}, nil, nil
    local hasCovered, hasPaid = false, false
    for _, line in ipairs(invoice or {}) do
        if line.kind == "repair" then
            hasCovered = hasCovered or COVERING[line.warrantyReason] == true
            hasPaid = hasPaid or COVERING[line.warrantyReason] == nil
        end
    end
    for _, line in ipairs(invoice or {}) do
        local price = line.price
        if (line.kind == "repair" or line.kind == "preventive") and serviceKind == R.STATUS.REPAIR then
            local group = { label = RMS_Utils.getBreakdownPartName(line.key, vehicle), price = price, lines = {} }
            -- the terms the warranty imposes go under the part, its name keeps the whole head
            if hasCovered and hasPaid and COVERING[line.warrantyReason] then
                local terms = g_i18n:getText(R.REPAIR_METHODS.MEDIUM)
                if RMS_Breakdowns.DEFINITIONS[line.key].isPartFault then
                    terms = string.format("%s · %s", terms, g_i18n:getText(R.PART_QUALITIES.OEM))
                end
                table.insert(group.lines, { kind = "note", label = terms })
            end
            table.insert(groups, group)
            addRepairLines(vehicle, group, line, price)
        elseif line.kind == "labour" or line.kind == "filters" or line.kind == "repair" then
            if maintenance == nil then
                maintenance = { label = RMS_Utils.formatServiceOption(vehicle, serviceKind, firstChoice, workshopKind), price = 0, lines = {} }
                table.insert(groups, maintenance)
            end
            maintenance.price = maintenance.price + price
            if line.kind == "labour" then
                table.insert(maintenance.lines, { kind = "sub", label = RMS_FluidWorkshop.formatLabour(R.getServiceWorkHours(vehicle, serviceKind, firstChoice)),
                    price = price })
                if RMS_TyreWorkshop.getCheckHours(vehicle) > 0 then
                    table.insert(maintenance.lines, { kind = "bullet", label = g_i18n:getText("rms_tyre_quote_check") })
                end
                if RMS_TyreWorkshop.getIsLeaking(vehicle) then
                    table.insert(maintenance.lines, { isAlert = true, label = g_i18n:getText("rms_tyre_quote_leaking") })
                end
            elseif line.kind == "filters" then
                local qualityKey = RMS_FluidWorkshop.getConsumableQualityKey(secondChoice)
                table.insert(maintenance.lines, { kind = "sub", price = price, label = qualityKey ~= nil
                    and string.format(g_i18n:getText("rms_garage_quote_filters"), g_i18n:getText(qualityKey)) or g_i18n:getText("rms_record_invoice_filters") })
                for _, name in ipairs(RMS_WorkshopOrders.getFittedFilters(vehicle, firstChoice)) do
                    table.insert(maintenance.lines, { kind = "bullet", label = name })
                end
            else
                table.insert(maintenance.lines, { kind = "sub", label = RMS_Utils.getBreakdownPartName(line.key, vehicle), price = price })
            end
        elseif line.kind == "fluid" then
            if fluids == nil then
                fluids = { label = g_i18n:getText("rms_garage_section_fluids"), lines = {}, priced = 0 }
                table.insert(groups, fluids)
            end
            table.insert(fluids.lines, { kind = "sub", label = RMS_FluidWorkshop.formatRequirement(vehicle, line.key, line.liters, line.mode, true),
                price = price > 0 and price or nil, circuit = line.key })
            if price > 0 then
                fluids.price, fluids.priced = (fluids.price or 0) + price, fluids.priced + 1
            end
        elseif line.kind == "overhaul" then
            local group = { label = line.key ~= "" and g_i18n:getText(RMS_Utils.getSystemLabel(vehicle, line.key))
                or g_i18n:getText(firstChoice), price = price, lines = { { kind = "sub", label = RMS_FluidWorkshop.formatLabour(line.hours) } } }
            -- the spark plugs are no tracked part, the quote names them apart
            local plugs = RMS_Consumables.getFilterOfBreakdown("SPARK_PLUG_WEAR")
            if (line.key == "" or line.key == R.SYSTEMS.ELECTRICAL) and RMS_Consumables.getHasFilter(vehicle, plugs) then
                table.insert(group.lines, { kind = "bullet", label = RMS_Utils.getBreakdownPartName("SPARK_PLUG_WEAR", vehicle) })
            end
            table.insert(groups, group)
        elseif line.kind == "tyres" then
            table.insert(groups, RMS_TyreWorkshop.getQuoteGroup(line))
        elseif line.kind == "service" then
            local labelKey = (serviceKind == R.STATUS.BODYWORK or serviceKind == R.STATUS.REMAP) and firstChoice or "rms_record_invoice_workshop_flat_rate"
            table.insert(groups, { label = g_i18n:getText(labelKey), price = price, lines = {} })
        elseif line.kind == "callOut" then
            table.insert(groups, { label = g_i18n:getText("rms_garage_quote_call_out"), price = price, lines = {} })
        elseif line.kind == "clearCodes" then
            table.insert(groups, { label = g_i18n:getText("rms_diagnostic_clear_log_title"), value = g_i18n:getText("rms_garage_quote_included"), lines = {} })
        end
    end
    -- a flat rate alone repeats the price
    if #groups == 1 and invoice[1].kind == "service" then
        return {}
    end
    -- a fluid billed alone or by a repair leaves its amount to its head
    if fluids ~= nil and (fluids.priced == 1 or serviceKind == R.STATUS.REPAIR) then
        for _, line in ipairs(fluids.lines) do
            line.price = nil
        end
    end
    return groups
end

-- quote rows in reference pixels, as in their list templates
local QUOTE_HEAD, QUOTE_HEAD_GAP, QUOTE_LINE, QUOTE_NOTE = 20, 7, 17, 16
local QUOTE_INDENT, QUOTE_NOTE_X, QUOTE_BULLET_TEXT, QUOTE_AMOUNT, QUOTE_GAP = 12, 24, 37, 62, 6
-- textColor of rms_workshopRecapQuoteName

---Tells whether a quote line is drawn as a note: a bullet or a sentence
-- @param table line quote line
-- @return boolean isNote true for a note
local function getIsQuoteNote(line)
    return line.kind == "bullet" or line.kind == "note" or line.note ~= nil
end

---Lays the groups of a quote out as the rows of its list
-- @param table groups quote groups
-- @return table rows heads and lines of the groups, in order
-- @return float height height of the rows in reference pixels
function RMS_FluidWorkshop.getQuoteRows(groups)
    local rows, height = {}, 0
    for index, group in ipairs(groups) do
        table.insert(rows, { isHeading = true, isFirst = index == 1, label = group.label, price = group.price, value = group.value,
            isLoss = group.isLoss, isFree = group.isFree })
        height = height + QUOTE_HEAD + (index == 1 and 0 or QUOTE_HEAD_GAP)
        for _, line in ipairs(group.lines) do
            table.insert(rows, line)
            height = height + (getIsQuoteNote(line) and QUOTE_NOTE or QUOTE_LINE)
        end
    end
    return rows, height
end

---Returns the list template that draws a row of a quote
-- @param table? row row of the quote
-- @return string cellType name of the template
function RMS_FluidWorkshop.getQuoteCellType(row)
    if row == nil then
        return "quoteLine"
    elseif row.isHeading then
        return row.isFirst and "quoteHead" or "quoteHeadGap"
    elseif row.isAlert then
        return "quoteAlert"
    end
    return getIsQuoteNote(row) and "quoteNote" or "quoteLine"
end

---Writes a row of a quote into its list cell
-- @param table cell cell to fill
-- @param table row row of the quote
-- @param float ux screen width of a reference pixel
-- @param float width width of the rows in reference pixels
function RMS_FluidWorkshop.populateQuoteCell(cell, row, ux, width)
    local green = RMS_Utils.COLOR.HIGHLIGHT
    if row.isAlert then
        cell:getAttribute("quoteAlertText"):setText(row.label)
        return
    elseif getIsQuoteNote(row) then
        local note, isBullet = cell:getAttribute("quoteNoteText"), row.kind == "bullet"
        local textX = isBullet and QUOTE_BULLET_TEXT or QUOTE_NOTE_X
        cell:getAttribute("quoteNoteBullet"):setVisible(isBullet)
        note:setPosition(textX * ux, nil)
        note:setSize((width - textX) * ux, nil)
        -- a list reuses its cells: each colour is set each time
        note:setTextColor(unpack(row.isCovered and green or row.isWarning and RMS_Breakdowns.COLORS.WARNING or RMS_Utils.COLOR.QUOTE_LINE))
        note:setText(row.label or row.note)
        return
    end
    local name, amount = cell:getAttribute("quoteName"), cell:getAttribute("quoteAmount")
    local nameX = row.isHeading and 0 or QUOTE_INDENT
    if row.isHeading and not row.isFirst then
        cell:getAttribute("quoteRule"):setSize(width * ux, nil)
    end
    if row.isHeading then
        amount:setTextColor(unpack(row.isLoss and RMS_Utils.COLOR.ALERT or row.isFree and green or RMS_Utils.COLOR.TEXT))
    else
        name:setTextColor(unpack(row.isCovered and green or RMS_Utils.COLOR.QUOTE_LINE))
        amount:setTextColor(unpack((row.isCovered or row.isFree) and green or RMS_Utils.COLOR.QUOTE_LINE))
    end
    local amountRoom = (row.isHeading or row.price ~= nil or row.value ~= nil) and QUOTE_AMOUNT + QUOTE_GAP or 0
    name:setSize((width - nameX - amountRoom) * ux, nil)
    name:setText(row.label)
    amount:setPosition((width - QUOTE_AMOUNT) * ux, nil)
    amount:setText(row.value or row.price ~= nil and g_i18n:formatMoney(row.price, 0, true, false) or "")
end

---Starts, consumes and charges one service as a single server transaction
-- @param table vehicle vehicle
-- @param table? sellingPoint selling point of the workshop
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? workshopKind workshop
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param integer requestingFarmId farm ordering the service
-- @return boolean isStarted true once started
-- @return string result RMS_FluidWorkshop.RESULT
function RMS_FluidWorkshop.tryStartService(vehicle, sellingPoint, serviceKind, workshopKind, firstChoice, secondChoice, requestingFarmId)
    if RealisticMechanicalSystems.isMissionVehicle(vehicle)
        or vehicle:getWorkshopStatus() ~= RealisticMechanicalSystems.STATUS.READY then
        return false, RMS_FluidWorkshop.RESULT.SERVICE_REFUSED
    end

    if requestingFarmId ~= vehicle:getOwnerFarmId() then
        return false, RMS_FluidWorkshop.RESULT.SERVICE_REFUSED
    end

    if serviceKind == RealisticMechanicalSystems.STATUS.BODYWORK
        and not RMS_Bodywork.isAllowed(vehicle, workshopKind, firstChoice, secondChoice) then
        return false, RMS_FluidWorkshop.RESULT.SERVICE_REFUSED
    end

    sellingPoint = RMS_FluidWorkshop.findSellingPoint(vehicle, workshopKind, sellingPoint)
    if sellingPoint == nil and not getIsScreenOnlyMobileWorkshop(workshopKind) then
        return false, RMS_FluidWorkshop.RESULT.WORKSHOP_NOT_FOUND
    end

    local diagnosticRefusal = RMS_FluidWorkshop.getDiagnosticToolRefusal(vehicle, workshopKind, sellingPoint)
    local readsCodes = diagnosticRefusal == nil
    local isAllowed, refusal = RMS_FluidWorkshop.getWorkshopAvailability(vehicle, serviceKind, workshopKind, firstChoice, secondChoice,
        diagnosticRefusal)
    if not isAllowed then return false, RMS_FluidWorkshop.RESULT[refusal] end

    local farmId = vehicle:getOwnerFarmId()
    local requirements = RMS_FluidWorkshop.getTransactionRequirements(vehicle, serviceKind, workshopKind, firstChoice, secondChoice)
    local allocations = {}
    local isFluidBilled = getIsFluidBilled(vehicle, serviceKind, workshopKind)

    if getIsFluidSupplied(vehicle, serviceKind, workshopKind) then
        if isFluidBilled then
            if RMS_FluidWorkshop.getDealerFluidPrice(vehicle, requirements) == nil then
                return false, RMS_FluidWorkshop.RESULT.PRICE_UNAVAILABLE
            end
        end
    else
        allocations = RMS_FluidWorkshop.allocateStock(vehicle, sellingPoint, farmId,
            getStockRequirements(vehicle, requirements, serviceKind, workshopKind))
        if allocations == nil then
            return false, RMS_FluidWorkshop.RESULT.STOCK_INSUFFICIENT
        end
    end

    local workPrice = getTransactionServicePrice(vehicle, serviceKind, workshopKind, firstChoice, secondChoice)
    local totalPrice = 0
    local invoice = RMS_FluidWorkshop.buildInvoice(vehicle, serviceKind, workshopKind, firstChoice, secondChoice,
        workPrice, requirements, isFluidBilled, readsCodes)
    for _, line in ipairs(invoice) do totalPrice = totalPrice + line.price end
    if totalPrice > 0 and g_currentMission:getMoney(farmId) < totalPrice then
        return false, RMS_FluidWorkshop.RESULT.NOT_ENOUGH_MONEY
    end

    local touched = {}
    for _, allocation in ipairs(allocations) do
        if not touched[allocation.container] then
            touched[allocation.container] = true
            allocation.container:beginRMSFluidTransaction()
        end
    end

    local started = vehicle:beginWorkshopService(serviceKind, workshopKind, firstChoice, secondChoice, readsCodes)
    if not started then
        for container in pairs(touched) do
            container:endRMSFluidTransaction(false)
        end
        return false, RMS_FluidWorkshop.RESULT.SERVICE_REFUSED
    end

    if RMS_Fluids.serializeServiceRequirements(requirements)
        ~= RMS_Fluids.serializeServiceRequirements(vehicle.spec_RealisticMechanicalSystems.pendingFluidRequirements) then
        for container in pairs(touched) do
            container:endRMSFluidTransaction(false)
        end
        vehicle:abortWorkshopService()
        return false, RMS_FluidWorkshop.RESULT.SERVICE_REFUSED
    end

    local consumed = {}
    local consumptionSucceeded = true
    for _, allocation in ipairs(allocations) do
        local removed = allocation.container:removeRMSFluidLiters(allocation.liters, allocation.index)
        table.insert(consumed, {
            container = allocation.container,
            index = allocation.index,
            liters = removed
        })
        if math.abs(removed - allocation.liters) > RMS_Fluids.EPSILON then
            consumptionSucceeded = false
            break
        end
    end

    if not consumptionSucceeded then
        for _, entry in ipairs(consumed) do
            entry.container:restoreRMSFluidLiters(entry.liters, entry.index)
        end
        for container in pairs(touched) do
            container:endRMSFluidTransaction(false)
        end
        vehicle:abortWorkshopService()
        return false, RMS_FluidWorkshop.RESULT.CONSUMPTION_FAILED
    end

    for container in pairs(touched) do
        container:endRMSFluidTransaction(true)
    end
    setPouredWinterGrade(vehicle, vehicle.spec_RealisticMechanicalSystems.pendingFluidRequirements, allocations)
    vehicle.spec_RealisticMechanicalSystems.agreedPrice = totalPrice
    vehicle.spec_RealisticMechanicalSystems.pendingServiceInvoice = invoice
    if totalPrice > 0 then
        g_currentMission:addMoney(-totalPrice, farmId, MoneyType.VEHICLE_RUNNING_COSTS, true, true)
    end
    return true, RMS_FluidWorkshop.RESULT.OK
end

VehicleSellingPoint.load = Utils.appendedFunction(VehicleSellingPoint.load, function(self)
    table.insert(RMS_FluidWorkshop.sellingPoints, self)
end)

VehicleSellingPoint.delete = Utils.appendedFunction(VehicleSellingPoint.delete, function(self)
    for index, sellingPoint in ipairs(RMS_FluidWorkshop.sellingPoints) do
        if sellingPoint == self then
            table.remove(RMS_FluidWorkshop.sellingPoints, index)
            return
        end
    end
end)
