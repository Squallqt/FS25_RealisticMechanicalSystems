-- Copyright © 2026 Squallqt. All rights reserved.

---Return of a leased machine: wash, overdue service and repairs billed
RMS_Leasing = {}

-- share of the deposit a full wash costs
RMS_Leasing.WASH_DEPOSIT_SHARE = 0.3

-- charges of a return, in the order of the dialog
RMS_Leasing.CHARGES = {
    { key = "lateMaintenance", label = "rms_leasereturn_overdue_maintenance_penalty" },
    { key = "repair", label = "rms_leasereturn_repair_penalty" },
    { key = "washing", label = "rms_leasereturn_washing_penalty" }
}

---Tells whether the extended leasing mod is loaded
-- @return boolean isLoaded true when it is loaded
function RMS_Leasing.getIsExtendedLeasingLoaded()
    return g_modIsLoaded["FS25_ExtendedLeasing"] == true
end

---Tells whether RMS tracks the vehicle
-- @param table vehicle vehicle
-- @return boolean isTracked true when RMS tracks it
function RMS_Leasing.isRMSVehicle(vehicle)
    return vehicle.spec_RealisticMechanicalSystems ~= nil and not vehicle.spec_RealisticMechanicalSystems.isUntracked
end

---Tells whether the vehicle is leased
-- @param table vehicle vehicle
-- @return boolean isLeased true when it is leased
function RMS_Leasing.getIsLeased(vehicle)
    return vehicle.propertyState == VehiclePropertyState.LEASED
end

---Tells whether the vehicle is both leased and tracked by RMS
-- @param table vehicle vehicle
-- @return boolean isSupported true when it is both
function RMS_Leasing.getIsFollowedLease(vehicle)
    return RMS_Leasing.isRMSVehicle(vehicle) and RMS_Leasing.getIsLeased(vehicle)
end

---Returns the deposit of the lease
-- @param table vehicle vehicle
-- @return float deposit deposit
local function getDeposit(vehicle)
    return MathUtil.round(vehicle:getPrice() * EconomyManager.DEFAULT_LEASING_DEPOSIT_FACTOR, 0)
end

---Returns the dealer price of the lightest maintenance, by how overdue it is
-- @param table vehicle vehicle
-- @return float cost cost
local function getOverdueServiceCost(vehicle)
    local rms = RealisticMechanicalSystems
    local overdue = math.clamp(vehicle:getServiceProgress() - 1, 0, 1)
    if overdue == 0 then
        return 0
    end

    local price = 0
    local maintenanceLevel = vehicle:getMaintenanceTypes()[1]
    for _, line in ipairs(vehicle:getMaintenancePriceLines(maintenanceLevel, rms.PART_QUALITIES.OEM, rms.WORKSHOP.DEALER, true)) do
        price = price + line.price
    end
    return overdue * price
end

---Returns what the machine owes on return, before any mod takes a part over
-- @param table vehicle vehicle
-- @return table costs cost by charge key
local function getCosts(vehicle)
    local rms = RealisticMechanicalSystems
    local dirt = vehicle.getDirtAmount ~= nil and vehicle:getDirtAmount() or 0
    return {
        lateMaintenance = getOverdueServiceCost(vehicle),
        repair = vehicle:getWorkshopPrice(rms.STATUS.REPAIR, rms.REPAIR_METHODS.MEDIUM, rms.PART_QUALITIES.OEM, rms.WORKSHOP.DEALER, true),
        washing = getDeposit(vehicle) * RMS_Leasing.WASH_DEPOSIT_SHARE * dirt
    }
end

---Returns what the return of a machine shows and bills, line by line
-- @param table vehicle vehicle
-- @return table breakdown total shown (display), total billed (charge) and the rows shown
function RMS_Leasing.getReturnBill(vehicle)
    local costs, isExtended = getCosts(vehicle), RMS_Leasing.getIsExtendedLeasingLoaded()
    local breakdown = {
        display = { total = 0 },
        charge = { total = 0 },
        rows = {}
    }

    for _, charge in ipairs(RMS_Leasing.CHARGES) do
        local cost = costs[charge.key]
        local billed = -cost
        -- Extended Leasing bills the wash itself
        if charge.key == "washing" and isExtended then
            billed = 0
        end
        breakdown.display.total = breakdown.display.total - cost
        breakdown.charge.total = breakdown.charge.total + billed
        table.insert(breakdown.rows, { label = charge.label, value = -cost })
    end

    -- Extended Leasing refunds the deposit itself
    if isExtended then
        local deposit = getDeposit(vehicle)
        breakdown.display.total = breakdown.display.total + deposit
        table.insert(breakdown.rows, { label = "rms_leasereturn_deposit_refund", value = deposit })
    end

    return breakdown
end

---Asks a leased RMS vehicle back through the mod dialog
-- @param table self shop controller
-- @param function superFunc original function
-- @param table storeItem store item
-- @param table soldItem item sold
-- @param boolean isDirectSell true for a direct sale
function RMS_Leasing.sellThroughShop(self, superFunc, storeItem, soldItem, isDirectSell)
    if not RMS_Leasing.getIsFollowedLease(soldItem) then
        superFunc(self, storeItem, soldItem, isDirectSell)
        return
    end

    self.isSelling, self.currentSellStoreItem, self.currentSellItem = true, storeItem, soldItem
    RMS_LeaseReturnWindow.show(soldItem, self.onSellCallback, self, isDirectSell)
end

---Bills the return charges on the server
-- @param table self sell vehicle event
-- @param function superFunc original function
-- @param Connection connection connection the event comes from
function RMS_Leasing.runSellVehicleEvent(self, superFunc, connection)
    local vehicle = self.vehicle

    -- Restore the native constant after Float32 transport
    if not connection:getIsServer() and RMS_Leasing.isRMSVehicle(vehicle)
        and vehicle.propertyState == VehiclePropertyState.OWNED then
        self.multiplier = self.isDirectSell and EconomyManager.DIRECT_SELL_MULTIPLIER or 1
    end

    if connection:getIsServer() or not RMS_Leasing.getIsFollowedLease(vehicle) then
        superFunc(self, connection)
        return
    end

    -- Read before SellVehicleEvent.run deletes the vehicle
    local farmId = vehicle:getOwnerFarmId()
    local isReturned = g_currentMission:getHasPlayerPermission(Farm.PERMISSION.SELL_VEHICLE, connection, farmId)
        and not vehicle:getIsInUse(connection)
    local total = isReturned and RMS_Leasing.getReturnBill(vehicle).charge.total or 0

    superFunc(self, connection)

    if total ~= 0 and farmId ~= FarmManager.SPECTATOR_FARM_ID then
        g_currentMission:addMoney(total, farmId, MoneyType.VEHICLE_RUNNING_COSTS, true, true)
    end
end

Mission00.load = Utils.prependedFunction(Mission00.load, function()
    ShopController.sell = Utils.overwrittenFunction(ShopController.sell, RMS_Leasing.sellThroughShop)
    SellVehicleEvent.run = Utils.overwrittenFunction(SellVehicleEvent.run, RMS_Leasing.runSellVehicleEvent)
end)
