-- Copyright © 2026 Squallqt. All rights reserved.

---Diagnostic page: known breakdowns, the ones picked and their estimate
RMS_WorkshopDiagnosticFrame = {}

local RMS_WorkshopDiagnosticFrame_mt = Class(RMS_WorkshopDiagnosticFrame, RMS_WorkshopPage)

-- quote list in reference pixels
local QUOTE_WIDTH, QUOTE_HEIGHT = 316, 288
-- a fault row: its description, shortened beside its warranty
local ROW_WIDTH, DESCRIPTION_WIDTH, DESCRIPTION_COVERED = 683, 547, 390
local COVER_NAMES = { factory = "rms_garage_quote_cover_factory", part = "rms_garage_quote_cover_part" }

local READING_ROWS = {
    { label = "rms_garage_label_condition", icon = "rms_workshopRowConditionIcon", text = "conditionLabel", color = "conditionTint" },
    { label = "rms_garage_label_service", icon = "rms_workshopRowMaintenanceIcon", text = "serviceTime", color = "serviceColor" }
}

---Creates the page
-- @return table self instance of the page
function RMS_WorkshopDiagnosticFrame.new()
    return RMS_WorkshopPage.new(RMS_WorkshopDiagnosticFrame_mt)
end

---Wires both lists
-- @param table dialog workshop dialog
function RMS_WorkshopDiagnosticFrame:initialize(dialog)
    RMS_WorkshopDiagnosticFrame:superClass().initialize(self, dialog)
    for _, list in ipairs({ self.knownFaultList, self.diagnosticQuoteList }) do
        list:setDataSource(self)
        list:setDelegate(self)
    end
    self.lastCheckColor = { unpack(self.diagnosticLastInspection.textColor) }
    self.emptyHintColor = { unpack(self.breakdownEmptyHint.textColor) }
    RMS_Utils.fitIcon(self.breakdownEmptyIcon)
    self.readingRows = RMS_Utils.cloneTemplate(self.readingRowTemplate, #READING_ROWS)
    for index, entry in ipairs(READING_ROWS) do
        local icon = self.readingRows[index]:getDescendantByName("icon")
        icon:applyProfile(entry.icon)
        RMS_Utils.fitIcon(icon)
    end
end

---Writes the reading, the breakdowns and the estimate
-- @param table state state of the workshop dialog
function RMS_WorkshopDiagnosticFrame:refresh(state)
    local vehicle = self.vehicle
    self.isInWorkshop = state.isInWorkshop
    self.statusBar:setStatus(state)
    RMS_Utils.setVehicleIdentity(vehicle, self.diagnosticVehicleImage, self.diagnosticVehicleBrand, self.diagnosticVehicleName)

    local reading = RMS_Utils.getInspectionReading(vehicle)
    local nextService = vehicle:getNextService()
    reading.serviceTime = nextService ~= nil and RMS_Utils.formatServiceTime(nextService, true) or ""
    reading.serviceColor = { RMS_Utils.getServiceColor(nextService ~= nil and 1 - nextService.shareLeft or 0) }
    self.diagnosticLastInspection:setText(reading.ageText)
    self.diagnosticLastInspection:setTextColor(unpack(reading.isOutdated and RMS_Breakdowns.COLORS.WARNING or self.lastCheckColor))
    for index, entry in ipairs(READING_ROWS) do
        local row = self.readingRows[index]
        RMS_Utils.writeRow(row, g_i18n:getText(entry.label), reading[entry.text])
        row:getDescendantByName("value"):setTextColor(unpack(reading[entry.color]))
    end

    self.listedFaults = RMS_Utils.getRepairableBreakdownIds(vehicle)
    self.wornParts = RMS_Utils.getInspectedWornParts(vehicle)
    RMS_Utils.reloadListTemplates(self.knownFaultList)
    local isEmpty = #self.listedFaults == 0
    local isWarning = RealisticMechanicalSystems.getHasUnidentifiedWarning(vehicle)
    self.knownFaultList:setVisible(not isEmpty)
    self.breakdownInfoRow:setVisible(not isEmpty)
    self.breakdownEmptyPanel:setVisible(isEmpty)
    self.breakdownEmptyTitle:setText(g_i18n:getText(isWarning and "rms_garage_faults_warning_title" or "rms_garage_faults_none_title"))
    self.breakdownEmptyHint:setText(g_i18n:getText(isWarning and "rms_garage_faults_warning_hint" or "rms_garage_faults_none_hint"))
    self.breakdownEmptyHint:setTextColor(unpack(isWarning and RMS_Breakdowns.COLORS.WARNING or self.emptyHintColor))

    self:updateEstimate()
    RMS_Utils.fitValuePills(self)
end

---Writes the quote of the picked faults, a medium repair with OEM parts
function RMS_WorkshopDiagnosticFrame:updateEstimate()
    local R, vehicle, workshopKind = RealisticMechanicalSystems, self.vehicle, self.workshopKind
    local REPAIR, OEM = R.REPAIR_METHODS.MEDIUM, R.PART_QUALITIES.OEM
    local readsCodes = RMS_FluidWorkshop.getDiagnosticToolRefusal(vehicle, workshopKind, self.dialog.sellingPoint) == nil
    local invoice = RMS_FluidWorkshop.getTransactionInvoice(vehicle, R.STATUS.REPAIR, workshopKind, REPAIR, OEM, readsCodes)
    local groups = RMS_FluidWorkshop.getQuoteGroups(vehicle, R.STATUS.REPAIR, REPAIR, OEM, invoice, workshopKind)
    local height
    self.quoteLines, height = RMS_FluidWorkshop.getQuoteRows(groups)
    RMS_Utils.reloadListTemplates(self.diagnosticQuoteList)
    self.diagnosticQuoteList:setVisible(#self.quoteLines > 0)
    self.diagnosticQuoteSliderBox:setVisible(height > QUOTE_HEIGHT)
    self.diagnosticQuoteOptions:setText(RMS_Utils.formatServiceOption(vehicle, R.STATUS.REPAIR, REPAIR, workshopKind) .. " · "
        .. g_i18n:getText(RMS_Utils.getSystemLabel(vehicle, OEM)))

    local price = RMS_FluidWorkshop.getTransactionPrice(vehicle, R.STATUS.REPAIR, workshopKind, REPAIR, OEM)
    self.diagnosticTotal:setText(g_i18n:formatMoney(price, 0, true, false))
    self.diagnosticConfigureButton:setDisabled(#self.quoteLines == 0 or self.isInWorkshop)
end

---
function RMS_WorkshopDiagnosticFrame:getNumberOfItemsInSection(list)
    if list == self.diagnosticQuoteList then
        return #self.quoteLines
    end
    -- the worn parts follow the faults under their title
    return #self.listedFaults + (#self.wornParts > 0 and #self.wornParts + 1 or 0)
end

---
function RMS_WorkshopDiagnosticFrame:getCellTypeForItemInSection(list, _section, index)
    if list == self.diagnosticQuoteList then
        return RMS_FluidWorkshop.getQuoteCellType(self.quoteLines[index])
    elseif index <= #self.listedFaults then
        return "quoteLineTemplate"
    end
    return index == #self.listedFaults + 1 and "wornTitleTemplate" or "wornRowTemplate"
end

---
function RMS_WorkshopDiagnosticFrame:populateCellForItemInSection(list, _section, index, cell)
    if list == self.diagnosticQuoteList then
        RMS_FluidWorkshop.populateQuoteCell(cell, self.quoteLines[index], self.diagnosticQuoteList.size[1] / QUOTE_WIDTH, QUOTE_WIDTH)
        return
    elseif index > #self.listedFaults then
        local worn = self.wornParts[index - #self.listedFaults - 1]
        if worn ~= nil then
            local isPicked = self.vehicle.spec_RealisticMechanicalSystems.preventiveParts[worn.partId] ~= nil
            local toggle = cell:getAttribute("wornSelect")
            RMS_Utils.mirrorSelectionToChildren(toggle, cell)
            toggle:setSelected(isPicked)
            cell:getAttribute("wornSurface").getIsSelected = function()
                return cell:getIsSelected()
            end
            cell:getAttribute("wornName"):setDisabled(not isPicked)
            cell:getAttribute("wornDetail"):setDisabled(not isPicked)
            local color = { RMS_Utils.getReverseScaleColor(3, 1, 1, 2, 3, false) }
            cell:getAttribute("wornIcon"):setImageColor(nil, unpack(color))
            cell:getAttribute("wornName"):setText(worn.title)
            local risk = cell:getAttribute("wornRisk")
            risk:setText(worn.severity)
            risk:setTextColor(unpack(color))
            cell:getAttribute("wornDetail"):setText(worn.text)
        end
        return
    end

    local vehicle, id = self.vehicle, self.listedFaults[index]
    local breakdown = vehicle:getMachineFaults()[id]
    local stageText, descriptionText = RMS_Utils.getBreakdownTexts(vehicle, id, breakdown)
    local price = vehicle:getFaultRepairPrice(id, breakdown.stage, RealisticMechanicalSystems.PART_QUALITIES.OEM, self.workshopKind)
    local isPicked = breakdown.isPickedForRepair

    RMS_Utils.applyScrollSpeed(cell)
    local stage = cell:getAttribute("rms_findingStage")
    stage:setText(stageText)
    stage:setTextColor(unpack(RMS_Utils.COLOR.STAGE[breakdown.stage]))
    cell:getAttribute("rms_findingName"):setText(RMS_Utils.getBreakdownPartName(id, vehicle))
    cell:getAttribute("rms_findingPrice"):setText(g_i18n:formatMoney(price, 0, true, false))
    local description = cell:getAttribute("rms_findingDisc")
    local isCovered, reason = vehicle:getIsWarrantyCovered(self.workshopKind, id)
    local cover = cell:getAttribute("rms_tableBreakdownCover")
    cover:setVisible(isCovered)
    cover:setText(isCovered and g_i18n:getText(COVER_NAMES[reason]) or "")
    description:setSize((isCovered and DESCRIPTION_COVERED or DESCRIPTION_WIDTH)
        * self.knownFaultList.size[1] / ROW_WIDTH, nil)
    description:setText(descriptionText, nil, nil, not isPicked)

    local toggle = cell:getAttribute("rms_findingPick")
    -- a light box on a dark row, a dark one on a highlighted row
    RMS_Utils.mirrorSelectionToChildren(toggle, cell)
    toggle:setSelected(isPicked)
    cell:getAttribute("surface").getIsSelected = function()
        return cell:getIsSelected()
    end
    for _, name in ipairs({ "rms_findingName", "rms_tableBreakdownSeparator", "rms_findingStage", "rms_findingPrice" }) do
        cell:getAttribute(name):setDisabled(not isPicked)
    end
    description:setDisabled(not isPicked)
end

---Picks a breakdown or a worn part for repair, or puts it back
-- @param table _list breakdown list
-- @param integer _section section
-- @param integer index row clicked
function RMS_WorkshopDiagnosticFrame:onBreakdownClick(_list, _section, index)
    if self.isInWorkshop then
        return
    end
    local worn = self.wornParts[index - #self.listedFaults - 1]
    if index > #self.listedFaults then
        if worn ~= nil then
            RealisticMechanicalSystems.togglePreventivePart(self.vehicle, worn.partId)
            self.dialog:refresh()
        end
        return
    end
    RealisticMechanicalSystems.toggleRepairFault(self.vehicle, self.listedFaults[index])
    self.dialog:refresh()
end

---Opens the repair of the picked breakdowns
function RMS_WorkshopDiagnosticFrame:onOrderRepair()
    self.dialog:selectService(RealisticMechanicalSystems.STATUS.REPAIR)
end

---Button the page puts in the bar: the one under its estimate
-- @return string? text text of the button
-- @return boolean isDisabled true with nothing to repair
function RMS_WorkshopDiagnosticFrame:getAction()
    return g_i18n:getText("rms_garage_button_configure_repair"), self.diagnosticConfigureButton:getIsDisabled()
end

---
function RMS_WorkshopDiagnosticFrame:onAction()
    self:onOrderRepair()
end

---Columns of rows the focus moves over: the breakdown list, then the estimate button
-- @return table columns columns of rows of elements
function RMS_WorkshopDiagnosticFrame:getFocusColumns()
    return { { { self.knownFaultList } }, { { self.diagnosticConfigureButton } } }
end
