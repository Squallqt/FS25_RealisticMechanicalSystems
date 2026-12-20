-- Copyright © 2026 Squallqt. All rights reserved.

---Sale and return of a machine: refused during a service, wash, overdue service and repairs billed on a lease return
RMS_Leasing = {}

-- share of the deposit a full wash costs
RMS_Leasing.WASH_DEPOSIT_SHARE = 0.3

-- charges of a return, in the order of the dialog
RMS_Leasing.CHARGES = {
    { key = "lateMaintenance", label = "rms_leasereturn_overdue_maintenance_penalty" },
    { key = "repair", label = "rms_leasereturn_repair_penalty" },
    { key = "tyres", label = "rms_machine_state_tyres" },
    { key = "washing", label = "rms_leasereturn_washing_penalty" }
}

-- vehicle and total of the last return shown
local shownCharge = nil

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

---Tells whether RMS bills the return of the vehicle: a leased machine it tracks, or anything leased with worn tyres
-- @param table vehicle vehicle
-- @return boolean isSupported true when it does
function RMS_Leasing.getIsFollowedLease(vehicle)
    return RMS_Leasing.getIsLeased(vehicle) and (RMS_Leasing.isRMSVehicle(vehicle) or RMS_TyreWorkshop.getLeaseCharge(vehicle) > 0)
end

---Tells whether an RMS service runs on the vehicle, which holds back its sale and its return
-- @param table vehicle vehicle
-- @return boolean isInService true while one runs
function RMS_Leasing.getIsInService(vehicle)
    return RMS_Leasing.isRMSVehicle(vehicle) and vehicle:getIsInWorkshop()
end

---Returns the deposit of the lease
-- @param table vehicle vehicle
-- @return float deposit deposit
local function getDeposit(vehicle)
    return MathUtil.round(vehicle:getPrice() * EconomyManager.DEFAULT_LEASING_DEPOSIT_FACTOR, 0)
end

---Returns how far the most advanced service clock has run
-- @param table vehicle vehicle
-- @return float progress intervals run, 1 at the due date, 0 without a clock
local function getServiceProgress(vehicle)
    local progress = 0
    for _, clock in ipairs(vehicle:getServiceClocks()) do
        progress = math.max(progress, vehicle:readServiceClock(clock).progress)
    end
    return progress
end

---Returns the dealer price of the lightest maintenance, by how overdue it is
-- @param table vehicle vehicle
-- @return float cost cost
local function getOverdueServiceCost(vehicle)
    local rms = RealisticMechanicalSystems
    local overdue = math.clamp(getServiceProgress(vehicle) - 1, 0, 1)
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

---Returns what the vehicle owes on return, before any mod takes a part over
-- @param table vehicle vehicle
-- @return table costs cost by charge key, its tyres alone on a trailer or an implement, none without tyre wear
local function getCosts(vehicle)
    local tyres = RMS_TyreWear.getIsFollowed(vehicle) and RMS_TyreWorkshop.getLeaseCharge(vehicle) or nil
    if not RMS_Leasing.isRMSVehicle(vehicle) then
        return { tyres = tyres }
    end
    local rms = RealisticMechanicalSystems
    local dirt = vehicle.getDirtAmount ~= nil and vehicle:getDirtAmount() or 0
    return {
        lateMaintenance = getOverdueServiceCost(vehicle),
        repair = vehicle:getWorkshopPrice(rms.STATUS.REPAIR, rms.REPAIR_METHODS.MEDIUM, rms.PART_QUALITIES.OEM, rms.WORKSHOP.DEALER, true),
        tyres = tyres,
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
        if cost ~= nil then
            local billed = -cost
            -- Extended Leasing bills the wash itself
            if charge.key == "washing" and isExtended then
                billed = 0
            end
            breakdown.display.total = breakdown.display.total - cost
            breakdown.charge.total = breakdown.charge.total + billed
            table.insert(breakdown.rows, { label = charge.label, value = -cost })
        end
    end

    -- Extended Leasing refunds the deposit itself
    if isExtended then
        local deposit = getDeposit(vehicle)
        breakdown.display.total = breakdown.display.total + deposit
        table.insert(breakdown.rows, { label = "rms_leasereturn_deposit_refund", value = deposit })
    end

    return breakdown
end

---
function RMS_Leasing.sellThroughShop(self, superFunc, storeItem, soldItem, isDirectSell)
    if RMS_Leasing.getIsInService(soldItem) then
        InfoDialog.show(RMS_Utils.getServiceUnderWayText(soldItem), nil, nil, DialogElement.TYPE_WARNING)
        return
    elseif not RMS_Leasing.getIsFollowedLease(soldItem) then
        shownCharge = { vehicle = soldItem, total = 0 }
        superFunc(self, storeItem, soldItem, isDirectSell)
        return
    end

    self.isSelling, self.currentSellStoreItem, self.currentSellItem = true, storeItem, soldItem
    shownCharge = { vehicle = soldItem, total = RMS_Leasing.getReturnBill(soldItem).charge.total }
    RMS_LeaseReturnWindow.show(soldItem, self.onSellCallback, self, isDirectSell)
end

---Forgets the total shown once the player declines
-- @param table _self shop controller
-- @param boolean isConfirmed true when the player sells or returns the vehicle
function RMS_Leasing.onSellAnswered(_self, isConfirmed)
    if not isConfirmed then
        shownCharge = nil
    end
end

---
function RMS_Leasing.writeSellVehicleStream(self, superFunc, streamId, connection)
    if streamWriteBool(streamId, shownCharge ~= nil and shownCharge.vehicle == self.vehicle) then
        streamWriteFloat32(streamId, shownCharge.total)
        shownCharge = nil
    end
    superFunc(self, streamId, connection)
end

---
function RMS_Leasing.readSellVehicleStream(self, superFunc, streamId, connection)
    -- ahead of the game's own part, which runs the event once read
    if streamReadBool(streamId) then
        self.rmsShownCharge = streamReadFloat32(streamId)
    end
    superFunc(self, streamId, connection)
end

---
function RMS_Leasing.runSellVehicleEvent(self, superFunc, connection)
    if connection:getIsServer() then
        superFunc(self, connection)
        return
    end

    local vehicle = self.vehicle
    local farmId = vehicle:getOwnerFarmId()
    local isAllowed = g_currentMission:getHasPlayerPermission(Farm.PERMISSION.SELL_VEHICLE, connection, farmId)
    if isAllowed and RMS_Leasing.getIsInService(vehicle) then
        local isOwned = vehicle.propertyState == VehiclePropertyState.OWNED
        connection:sendEvent(SellVehicleEvent.newServerToClient(SellVehicleEvent.SELL_VEHICLE_IN_USE, 0, self.isDirectSell, isOwned, farmId))
        return
    end

    -- the multiplier lost its exact value on the way
    if RMS_Leasing.isRMSVehicle(vehicle) and vehicle.propertyState == VehiclePropertyState.OWNED then
        self.multiplier = self.isDirectSell and EconomyManager.DIRECT_SELL_MULTIPLIER or 1
    end

    if not RMS_Leasing.getIsFollowedLease(vehicle) then
        superFunc(self, connection)
        return
    end

    -- read before the game deletes the vehicle
    local isReturned = isAllowed and not vehicle:getIsInUse(connection)
    local total = isReturned and RMS_Leasing.getReturnBill(vehicle).charge.total or 0
    -- the wear of a vehicle still rolling reaches the player late, who never pays more than shown
    total = math.max(total, self.rmsShownCharge or total)

    superFunc(self, connection)

    if total ~= 0 and farmId ~= FarmManager.SPECTATOR_FARM_ID then
        g_currentMission:addMoney(total, farmId, MoneyType.VEHICLE_RUNNING_COSTS, true, true)
    end
end

Mission00.load = Utils.prependedFunction(Mission00.load, function()
    ShopController.sell = Utils.overwrittenFunction(ShopController.sell, RMS_Leasing.sellThroughShop)
    ShopController.onSellCallback = Utils.prependedFunction(ShopController.onSellCallback, RMS_Leasing.onSellAnswered)
    SellVehicleEvent.writeStream = Utils.overwrittenFunction(SellVehicleEvent.writeStream, RMS_Leasing.writeSellVehicleStream)
    SellVehicleEvent.readStream = Utils.overwrittenFunction(SellVehicleEvent.readStream, RMS_Leasing.readSellVehicleStream)
    SellVehicleEvent.run = Utils.overwrittenFunction(SellVehicleEvent.run, RMS_Leasing.runSellVehicleEvent)
end)
