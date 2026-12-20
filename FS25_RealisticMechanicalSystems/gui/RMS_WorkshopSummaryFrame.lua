-- Copyright © 2026 Squallqt. All rights reserved.

---Summary page: vehicle, condition, service, alerts and fluids
RMS_WorkshopSummaryFrame = {}

local RMS_WorkshopSummaryFrame_mt = Class(RMS_WorkshopSummaryFrame, RMS_WorkshopPage)

---Creates the page
-- @return table self instance of the page
function RMS_WorkshopSummaryFrame.new()
    return RMS_WorkshopPage.new(RMS_WorkshopSummaryFrame_mt)
end

---Wires the condition card, builds the fact and fluid rows
-- @param table dialog workshop dialog
function RMS_WorkshopSummaryFrame:initialize(dialog)
    RMS_WorkshopSummaryFrame:superClass().initialize(self, dialog)
    self.conditionCard:initialize()
    self.noAlertColor = { unpack(self.summaryNoAlertText.textColor) }
    self.factRows = RMS_Utils.cloneTemplate(self.factRowTemplate, 4)
    self.countdownRows = RMS_Utils.cloneTemplate(self.serviceRowTemplate, 5)
    self.fluidRows = RMS_Utils.cloneTemplate(self.fluidRowTemplate, #RMS_Fluids.CIRCUIT_ORDER)
    for index, row in ipairs(self.fluidRows) do
        row:getDescendantByName("icon"):applyProfile(RMS_Fluids.CIRCUITS[RMS_Fluids.CIRCUIT_ORDER[index]].icon, true)
        row.gaugeWidth = row:getDescendantByName("gauge").size[1]
    end
end

---Hands the vehicle to the condition card too
-- @param table vehicle vehicle
-- @param string? workshopKind workshop, nil for the record alone
function RMS_WorkshopSummaryFrame:setVehicle(vehicle, workshopKind)
    RMS_WorkshopSummaryFrame:superClass().setVehicle(self, vehicle, workshopKind)
    self.conditionCard:setVehicle(vehicle)
end

---Writes every card of the page
-- @param table state state of the workshop dialog
function RMS_WorkshopSummaryFrame:refresh(state)
    self.statusBar:setStatus(state)
    self:updateVehicleCard()
    self.conditionCard:refresh()
    self:updateServiceCard()
    self:updateAlert()
    self:updateFluids()
    RMS_Utils.fitValuePills(self)
end

---Writes the identity, age, hours, distance and value of the vehicle
function RMS_WorkshopSummaryFrame:updateVehicleCard()
    local vehicle = self.vehicle
    RMS_Utils.setVehicleIdentity(vehicle, self.vehicleImage, self.vehicleBrandValue, self.recordMachineName)
    RMS_Utils.writeVehicleFacts(self.factRows, vehicle, true, self.workshopKind == RealisticMechanicalSystems.WORKSHOP.DEALER)
    for _, row in ipairs(self.factRows) do
        local icon = row:getDescendantByName("icon")
        if icon:getIsVisible() then
            RMS_Utils.fitIcon(icon)
        end
    end
end

---Writes the service ring and the figures it does not carry
function RMS_WorkshopSummaryFrame:updateServiceCard()
    local vehicle = self.vehicle
    local nextService = vehicle:getNextService()
    self.serviceShareLeft = nextService ~= nil and math.clamp(nextService.shareLeft, 0, 1) or 0
    RMS_Utils.writeServiceRing(self.serviceValueStack, nextService)
    self.countdownValue:setTextColor(RMS_Utils.getServiceColor(1 - self.serviceShareLeft))

    local newestMaintenanceDay = vehicle:getNewestMaintenanceDate()
    local rows = {
        { "rms_garage_label_reliability", RMS_Utils.describeReliability(vehicle.spec_RealisticMechanicalSystems.reliability) },
        { "rms_garage_label_service_access", RMS_Utils.formatServiceAccess(vehicle) },
        { "rms_garage_label_last_maintenance", newestMaintenanceDay ~= nil and RMS_Utils.formatMaintenanceLogDate({ date = newestMaintenanceDay })
            or g_i18n:getText("rms_machine_never") },
        { "rms_garage_label_maintenance_count", string.format("%d", vehicle:getPerformedServiceCount(RealisticMechanicalSystems.STATUS.MAINTENANCE)) },
        { "rms_garage_label_overhaul_count", string.format("%d", vehicle:getPerformedServiceCount(RealisticMechanicalSystems.STATUS.OVERHAUL)) }
    }
    for index, entry in ipairs(rows) do
        RMS_Utils.writeRow(self.countdownRows[index], g_i18n:getText(entry[1]), entry[2])
    end
    self.nextServiceValue:setText(nextService ~= nil and RMS_Utils.formatMaintenanceLevel(vehicle, nextService.maintenanceLevel, true) or "")
end

---Writes the worst known breakdown, or the fault state
function RMS_WorkshopSummaryFrame:updateAlert()
    local vehicle = self.vehicle
    local ids = RMS_Utils.getRepairableBreakdownIds(vehicle)
    local alertId = ids[1]
    self.summaryAlertRow:setVisible(alertId ~= nil)
    self.summaryNoAlertText:setVisible(alertId == nil)

    local alertsTitle = g_i18n:getText("rms_garage_section_alerts")
    if #ids > 1 then
        alertsTitle = string.format("%s · (x%d)", alertsTitle, #ids)
    end
    self.summaryAlertsTitle:setText(alertsTitle)

    if alertId == nil then
        local text, isWarning = RMS_WorkshopInterventionsFrame.getFaultStateText(vehicle)
        self.summaryNoAlertText:setText(text)
        self.summaryNoAlertText:setTextColor(unpack(isWarning and RMS_Breakdowns.COLORS.WARNING or self.noAlertColor))
        return
    end
    local breakdown = vehicle:getMachineFaults()[alertId]
    local _, descriptionText = RMS_Utils.getBreakdownTexts(vehicle, alertId, breakdown)
    local price = vehicle:getFaultRepairPrice(alertId, breakdown.stage, RealisticMechanicalSystems.PART_QUALITIES.OEM, self.workshopKind)
    RMS_Utils.fitRowValue(self.summaryAlertPart, self.summaryAlertPricePill, self.summaryAlertPrice, RMS_Utils.getBreakdownPartName(alertId, vehicle),
        g_i18n:formatMoney(price, 0, true, false))
    self.summaryAlertDescription:setText(descriptionText)
end

---Writes the level of each fluid circuit the vehicle has
function RMS_WorkshopSummaryFrame:updateFluids()
    local vehicle = self.vehicle
    local quantityFormat, unit = g_i18n:getText("rms_footcheck_fluid_quantity_format"), g_i18n:getText("unit_literShort")
    for index, row in ipairs(self.fluidRows) do
        local circuit = RMS_Fluids.CIRCUIT_ORDER[index]
        local hasCircuit = RMS_Fluids.hasCircuit(vehicle, circuit)
        row:setVisible(hasCircuit)
        if hasCircuit then
            row:getDescendantByName("title"):setText(g_i18n:getText(RMS_Fluids.getCircuitTextKey(vehicle, circuit)))
            row:getDescendantByName("value"):setText(string.format(quantityFormat, RMS_FluidWorkshop.formatLiters(RMS_Fluids.getLiters(vehicle, circuit)),
                RMS_FluidWorkshop.formatLiters(RMS_Fluids.getCapacity(vehicle, circuit)), unit))
            RMS_Utils.setLevelGauge(row:getDescendantByName("gauge"), row:getDescendantByName("under"), row.gaugeWidth,
                RMS_Fluids.getLevel(vehicle, circuit))
        end
    end
    self.fluidRowsLayout:invalidateLayout()
end

---Draws the service ring
function RMS_WorkshopSummaryFrame:onDrawServiceRing()
    RMS_ProgressRing.renderInArea(self.serviceRingArea, self.serviceShareLeft)
end

---Columns of rows the focus moves over: the condition list
-- @return table columns columns of rows of elements
function RMS_WorkshopSummaryFrame:getFocusColumns()
    return { { { self.conditionCard.stateList } } }
end

---Button the page puts in the bar: the way to the interventions
-- @return string? text text of the button
-- @return boolean isDisabled false
function RMS_WorkshopSummaryFrame:getAction()
    return g_i18n:getText("rms_garage_tab_interventions"), false
end

---Opens the interventions
function RMS_WorkshopSummaryFrame:onAction()
    self.dialog:setTab(RMS_WorkshopWindow.TAB.INTERVENTIONS)
end

---Element the focus enters the page on: the tab selector
-- @return table element tab selector
function RMS_WorkshopSummaryFrame:getFocusEntry()
    return self.dialog.tabPaging
end
