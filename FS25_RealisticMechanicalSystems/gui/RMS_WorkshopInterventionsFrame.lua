-- Copyright © 2026 Squallqt. All rights reserved.

---Interventions page: the choices, the order and its recap
RMS_WorkshopInterventionsFrame = {}

local RMS_WorkshopInterventionsFrame_mt = Class(RMS_WorkshopInterventionsFrame, RMS_WorkshopPage)

local STATUS = RealisticMechanicalSystems.STATUS
local nextStockRequestId = 0

local ACTIONS = {
    { service = STATUS.INSPECTION, label = "rms_garage_action_choice_inspection", icon = "rms_workshopActionIcon", slice = "gui.icon_vehicleDealer_search" },
    { service = STATUS.MAINTENANCE, label = "rms_garage_action_choice_maintenance", icon = "rms_workshopMaintenanceActionIcon" },
    { service = STATUS.REPAIR, label = "rms_garage_action_choice_repair", icon = "rms_workshopActionIcon", slice = "gui.contextAction_icon_repairAlert" },
    { service = STATUS.OVERHAUL, label = "rms_garage_action_choice_overhaul", icon = "rms_workshopActionIcon", slice = "gui.icon_ingameMenu_options" },
    { service = STATUS.REFILL, label = "rms_garage_action_choice_refill", icon = "rms_workshopOilActionIcon" },
    { service = STATUS.TYRES, label = STATUS.TYRES, icon = "rms_workshopTyreActionIcon" },
    { service = STATUS.BODYWORK, label = "rms_garage_action_choice_bodywork", icon = "rms_workshopActionIcon", slice = "gui.icon_vehicleDealer_machines" },
    { service = STATUS.REMAP, label = "rms_garage_action_choice_remap", icon = "rms_workshopActionIcon", slice = "gui.storeAttribute_power" }
}

-- a line of the recap sheet in reference pixels
local SHEET_WIDTH, SHEET_GAP = 348, 8
local RECAP_FIGURES = {
    { label = "rms_order_duration_text", field = "duration" },
    { label = "rms_garage_label_finish_time", field = "finish" }
}

-- table geometry in reference pixels
local TABLE_WIDTH, TABLE_HEIGHT, LABEL_WIDTH, COLUMN_GAP = 619, 472, 220, 8
local ORDER_WIDTH, NOTE_TEXT_X = 647, 26
local HEADER, FREQUENCY, ROW, BOTTOM = 112, 16, 44, 8
local MAX_ROWS, MAX_COLUMNS = 8, 3
local CELL_PROFILES = { [2] = "rms_workshopLevelCellDone", [1] = "rms_workshopLevelCellLight", [0] = "rms_workshopLevelCellNone" }
local SYSTEM_WIDTH, SYSTEM_HEIGHT, SYSTEM_GAP, SYSTEMS_PER_ROW, MAX_SYSTEMS = 148, 66, 9, 4, 8
local QUALITY_WIDTH, QUALITY_GAP, QUALITY_GAUGE_MIN = 201, 8, 0.04
local QUALITY_LAYOUTS = {
    part = { origin = 78, factory = 110, delta = 129 },
    filter = { origin = 55, delta = 71 },
    bare = { delta = 55 }
}
-- card height in px, its name's top margin kept under its last line
local QUALITY_HEIGHTS = { [QUALITY_LAYOUTS.part] = 154, [QUALITY_LAYOUTS.filter] = 96, [QUALITY_LAYOUTS.bare] = 80 }
local COLOR_ROW, COLOR_GAP = 77, 8
local COVER_TEXTS = {
    warranty = { price = "rms_order_warranty_repair_text", fluids = "rms_fluid_warranty_covered" },
    lease = { price = "rms_order_lease_service_text", fluids = "rms_fluid_lease_covered" }
}
local FLAT_RATE_NAMED = { [STATUS.BODYWORK] = true, [STATUS.REMAP] = true }
local QUOTE_WIDTH, QUOTE_LIST, QUOTE_ROW_WIDTH = 372, 166, 334

-- remap chart, in reference pixels of its area
local CHART_WIDTH, CHART_HEIGHT = 647, 278
local PLOT_LEFT, PLOT_RIGHT, PLOT_TOP, PLOT_BOTTOM = 62, 573, 16, 238
local CHART_INTERVALS = 6
local POWER_STEPS = { 10, 20, 25, 50, 100, 200, 250, 500 }
local TORQUE_STEPS = { 50, 100, 200, 250, 500, 1000, 2000 }
local RPM_STEPS = { 100, 200, 250, 500, 1000 }
local POWER_STOCK_WIDTH, POWER_REMAP_WIDTH, TORQUE_STOCK_WIDTH, TORQUE_REMAP_WIDTH = 2.4, 3, 2, 2.2
local CHART_DASH = 7
local CHART_GREY = { 0.20156, 0.20156, 0.20156, 1 }
local CHART_GRID = { 0.89627, 0.92158, 0.81485, 0.07 }
local CHART_AXIS = { 0.89627, 0.92158, 0.81485, 0.16 }
local CHART_FILL = { 0.22323, 0.40724, 0.00368, 0.16 }
local CHART_PILL_STOCK = { 0.04231, 0.04231, 0.04231, 1 }
local CHART_PILL_HEIGHT_SCALE = 1.8
local CHART_BLOCK = { 0.0123, 0.0123, 0.0123, 1 }
local LEGEND = {
    { key = "rms_remap_legend_remapped", color = RMS_Utils.COLOR.HIGHLIGHT },
    { key = "rms_remap_legend_stock", color = CHART_GREY },
    { key = "rms_remap_legend_power", color = RMS_Utils.COLOR.TEXT },
    { key = "rms_remap_legend_torque", color = RMS_Utils.COLOR.TEXT, isDashed = true }
}

---Fault state of a machine with no identified fault
-- @param table vehicle vehicle
-- @return string text fault state
-- @return boolean isWarning true while a warning has no identified fault
function RMS_WorkshopInterventionsFrame.getFaultStateText(vehicle)
    if RealisticMechanicalSystems.getHasUnidentifiedWarning(vehicle) then
        return g_i18n:getText("rms_garage_info_warning_unidentified"), true
    end
    return g_i18n:getText("rms_garage_info_no_breakdowns"), false
end

---Says why an intervention has nothing to do here
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string workshopKind workshop
-- @return string? text reason, nil when the intervention has work to do
-- @return boolean isWarning true when the reason is a warning
function RMS_WorkshopInterventionsFrame.getUnavailableText(vehicle, serviceKind, workshopKind)
    local R = RealisticMechanicalSystems
    if serviceKind == STATUS.REPAIR and #R.getRepairQueue(vehicle, R.REPAIR_METHODS.MEDIUM, workshopKind) == 0
        and #R.getPreventiveParts(vehicle) == 0 then
        if #RMS_Utils.getRepairableBreakdownIds(vehicle) > 0 then
            return g_i18n:getText("rms_garage_reason_repair_unselected"), false
        end
        return RMS_WorkshopInterventionsFrame.getFaultStateText(vehicle)
    elseif serviceKind == STATUS.OVERHAUL and #RMS_Utils.getEligibleOverhaulSystems(vehicle) == 0 then
        return g_i18n:getText("rms_garage_reason_overhaul_none"), false
    elseif serviceKind == STATUS.BODYWORK and workshopKind == RealisticMechanicalSystems.WORKSHOP.MOBILE then
        return g_i18n:getText("rms_garage_reason_bodywork_mobile"), false
    elseif serviceKind == STATUS.REFILL and not RMS_FluidWorkshop.getIsTopUpOffered(workshopKind) then
        return g_i18n:getText("rms_garage_reason_refill_dealer"), false
    elseif serviceKind == STATUS.REMAP then
        local _, refusal = RMS_EngineRemap.getAvailability(vehicle, workshopKind)
        if refusal ~= nil then
            return g_i18n:getText(RMS_FluidWorkshop.RESULT_TEXT_KEYS[RMS_FluidWorkshop.REMAP_REFUSALS[refusal]]), false
        end
    end
    return nil, false
end

---Tells whether the workshop never does an intervention, its card greyed
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string workshopKind workshop
-- @return boolean isRefused true when the workshop never does it
function RMS_WorkshopInterventionsFrame.getIsRefusedHere(vehicle, serviceKind, workshopKind)
    if serviceKind == STATUS.REPAIR or serviceKind == STATUS.OVERHAUL or serviceKind == STATUS.REMAP then
        return false
    end
    return RMS_WorkshopInterventionsFrame.getUnavailableText(vehicle, serviceKind, workshopKind) ~= nil
end

local cloneTemplate = RMS_Utils.cloneTemplate

---Gives an element back the focus callback a scrolling layout replaced, so focusing it does not scroll
-- @param table element focusable element of the order
local function keepInPlaceOnFocus(element)
    if element.scrollingFocusEnter_orig ~= nil then
        element.onFocusEnter = element.scrollingFocusEnter_orig
    end
end

local formatPower = RMS_Utils.formatPower

---Formats a torque in Nm
-- @param float nm torque (Nm)
-- @return string text formatted torque
local function formatTorque(nm)
    return string.format(g_i18n:getText("rms_remap_torque_format"), g_i18n:formatNumber(MathUtil.round(nm), 0))
end

---Formats the duration of a service, instant when the settings make it so
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param float duration duration in hours
-- @param function format formatter of a duration
-- @return string text formatted duration
local function formatServiceDuration(serviceKind, duration, format)
    if duration > 0 and RealisticMechanicalSystems.getIsServiceInstant(serviceKind) then
        return g_i18n:getText("rms_order_duration_instant")
    end
    return format(duration)
end

---Writes a price, or who pays it when the farm does not
-- @param float? price price, nil when unknown
-- @param string? coverKey "warranty" or "lease"
-- @return string text formatted price
local function formatPrice(price, coverKey)
    if price == nil then
        return g_i18n:getText("rms_fluid_service_price_unavailable")
    elseif coverKey ~= nil and price <= RMS_Fluids.EPSILON then
        return g_i18n:getText(COVER_TEXTS[coverKey].price)
    end
    return g_i18n:formatMoney(price, 0, true, false)
end

---Returns the quote group of the warranty a remap takes or a restore leaves lost
-- @param table vehicle vehicle
-- @param table offer remap offer
-- @param boolean isRestore true for a restore
-- @return table group label, value and lines of the group
local function getLostWarranty(vehicle, offer, isRestore)
    local lines = {}
    if offer.factoryTerm then
        local months, hours = vehicle:getWarrantyLimits()
        table.insert(lines, { label = string.format(g_i18n:getText("rms_garage_warranty_terms"), months, g_i18n:formatNumber(hours, 0)) })
    end
    local names, expiries = {}, {}
    for _, part in ipairs(isRestore and {} or offer.coveredParts) do
        if names[part.expiry] == nil then
            names[part.expiry] = {}
            table.insert(expiries, part.expiry)
        end
        table.insert(names[part.expiry], RMS_Utils.getBreakdownPartName(part.id, vehicle))
    end
    for _, expiry in ipairs(expiries) do
        for _, name in ipairs(names[expiry]) do
            table.insert(lines, { note = name })
        end
        table.insert(lines, { note = string.format(g_i18n:getText("rms_warranty_part"), expiry - vehicle.age) })
    end
    table.insert(lines, { note = g_i18n:getText(isRestore and "rms_remap_warranty_not_back" or "rms_remap_warranty_lost_detail") })
    return { label = g_i18n:getText("rms_garage_warranty_title"), value = g_i18n:getText("rms_remap_warranty_lost"), isLoss = not isRestore,
        lines = lines }
end

---Creates the page
-- @return table self instance of the page
function RMS_WorkshopInterventionsFrame.new()
    local self = RMS_WorkshopPage.new(RMS_WorkshopInterventionsFrame_mt)
    self.colorRows = {}
    return self
end

---
function RMS_WorkshopInterventionsFrame:delete()
    RMS_Chart.deleteDrawing(self.remapDrawing)
    self.colorTemplate:delete()
    RMS_WorkshopInterventionsFrame:superClass().delete(self)
end

---Builds the table, the cards and the rows from their templates
-- @param table dialog workshop dialog
function RMS_WorkshopInterventionsFrame:initialize(dialog)
    RMS_WorkshopInterventionsFrame:superClass().initialize(self, dialog)
    self.unitX, self.unitY = self.optionTable.size[1] / TABLE_WIDTH, self.optionTable.size[2] / TABLE_HEIGHT
    self.quoteUnitX = self.quoteBlock.size[1] / QUOTE_WIDTH
    self.restriction:setTextColor(unpack(RMS_Utils.COLOR.ALERT))

    self.tableRows = cloneTemplate(self.rowTemplate, MAX_ROWS)
    self.tableColumns = cloneTemplate(self.columnTemplate, MAX_COLUMNS)
    for _, column in ipairs(self.tableColumns) do
        column.cells = cloneTemplate(column:getDescendantByName("cell"), MAX_ROWS)
    end
    self.systemCards = cloneTemplate(self.systemTemplate, MAX_SYSTEMS)
    for index, card in ipairs(self.systemCards) do
        local row, slot = math.floor((index - 1) / SYSTEMS_PER_ROW), (index - 1) % SYSTEMS_PER_ROW
        card:setPosition(slot * (SYSTEM_WIDTH + SYSTEM_GAP) * self.unitX, -row * (SYSTEM_HEIGHT + SYSTEM_GAP) * self.unitY)
    end
    self.qualityCards = cloneTemplate(self.qualityTemplate, #RealisticMechanicalSystems.PART_QUALITIES_ORDER)
    for index, card in ipairs(self.qualityCards) do
        card:setPosition((index - 1) * (QUALITY_WIDTH + QUALITY_GAP) * self.unitX, 0)
    end
    for _, cards in ipairs({ self.systemCards, self.qualityCards }) do
        for _, card in ipairs(cards) do
            RMS_Utils.insetCardBackground(card)
        end
    end
    self.refillRows = cloneTemplate(self.refillTemplate, #RMS_Fluids.CIRCUIT_ORDER)
    for index, row in ipairs(self.refillRows) do
        row:getDescendantByName("icon"):applyProfile(RMS_Fluids.CIRCUITS[RMS_Fluids.CIRCUIT_ORDER[index]].icon, true)
        row.gaugeWidth = row:getDescendantByName("gauge").size[1]
    end
    self.colorTemplate:unlinkElement()
    self.remapTileElements = cloneTemplate(self.remapTileTemplate, 3)
    for index, tile in ipairs(self.remapTileElements) do
        tile:setPosition((index - 1) * (self.remapTiles.size[1] - tile.size[1]) / 2, 0)
    end
    self.remapNoteElements = cloneTemplate(self.remapNoteTemplate, 2)
    for index, note in ipairs(self.remapNoteElements) do
        note:setPosition((index - 1) * (self.remapNotes.size[1] - note.size[1]), 0)
    end
    self:buildRemapLegend()
    RMS_TyrePanel.buildCards(self)

    self.actionButtons = cloneTemplate(self.actionButtonTemplate, #ACTIONS)
    for index, entry in ipairs(ACTIONS) do
        local button = self.actionButtons[index]
        button:setText(g_i18n:getText(entry.label))
        local icon = button:getDescendantByName("icon")
        icon:applyProfile(entry.icon)
        if entry.slice ~= nil then
            icon:setImageSlice(nil, entry.slice)
        end
        RMS_Utils.fitIcon(icon)
    end
    RMS_Utils.fitIcon(self.readyIcon)
    RMS_Utils.fitIcon(self.refillEmptyIcon)
    self.recapFigures = cloneTemplate(self.recapFigureTemplate, #RECAP_FIGURES)

    for _, group in ipairs({ self.actionButtons, self.tableColumns, self.systemCards, self.qualityCards }) do
        for _, button in ipairs(group) do
            RMS_Utils.mirrorSelectionToChildren(button)
        end
    end
    self.quoteList:setDataSource(self)
    self.quoteList:setDelegate(self)
    self.cornerNameColor = { unpack(self.cornerName.textColor) }
    self.readyHintColor = { unpack(self.readyHint.textColor) }
    self.tableWidth = TABLE_WIDTH
end

---Lays out the remap chart legend, one stroke and name per entry
function RMS_WorkshopInterventionsFrame:buildRemapLegend()
    local swatchTemplate, textTemplate = self.remapSwatchTemplate, self.remapLegendTextTemplate
    swatchTemplate:unlinkElement()
    textTemplate:unlinkElement()
    for _, entry in ipairs(LEGEND) do
        swatchTemplate:clone(self.remapLegend).legendEntry = entry
        local text = textTemplate:clone(self.remapLegend)
        text:setText(g_i18n:getText(entry.key))
        text:setTextColor(unpack(entry.color))
    end
    swatchTemplate:delete()
    textTemplate:delete()
    self.remapLegend:invalidateLayout()
end

---Opens on no order when the vehicle changes
-- @param table vehicle vehicle
-- @param string? workshopKind workshop, nil for the record alone
function RMS_WorkshopInterventionsFrame:setVehicle(vehicle, workshopKind)
    RMS_Chart.deleteDrawing(self.remapDrawing)
    self.remapDrawing, self.remapCurve = nil, nil
    RMS_WorkshopInterventionsFrame:superClass().setVehicle(self, vehicle, workshopKind)
    self.serviceKind, self.refusedService = nil, nil
    self.stockQuote = nil
end

---Opens an intervention, or says why it has nothing to do here
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
function RMS_WorkshopInterventionsFrame:selectService(serviceKind)
    local vehicle, workshopKind = self.vehicle, self.workshopKind
    self.serviceKind, self.refusedService = nil, nil
    self.stockQuote = nil
    if RMS_WorkshopInterventionsFrame.getUnavailableText(vehicle, serviceKind, workshopKind) ~= nil then
        self.refusedService = serviceKind
        return
    end
    local order = RMS_WorkshopOrders.ORDERS[serviceKind]
    self.serviceKind = serviceKind
    self.choice = order.getDefaultChoice ~= nil and order.getDefaultChoice(vehicle, workshopKind) or nil
    self.bodyworkColors = {}
    if serviceKind == STATUS.OVERHAUL then
        self.secondChoice = RMS_Utils.getEligibleOverhaulSystems(vehicle)[1]
    elseif serviceKind == STATUS.MAINTENANCE or serviceKind == STATUS.REPAIR then
        self.secondChoice = RealisticMechanicalSystems.PART_QUALITIES.OEM
    elseif serviceKind == STATUS.TYRES then
        self.secondChoice = RMS_TyreWorkshop.getDefaultJob(vehicle, self.choice)
    else
        self.secondChoice = nil
    end
    self.resetScroll = true
end

---Returns the method and quality the open order imposes, if any
-- @return string? choice method imposed
-- @return string? quality part quality imposed
function RMS_WorkshopInterventionsFrame:getImposed()
    local order = RMS_WorkshopOrders.ORDERS[self.serviceKind]
    if order ~= nil and order.getImposed ~= nil then
        return order.getImposed(self.vehicle, self.workshopKind)
    end
end

---Whether a choice of the open order is a quick fix, which fits no part
-- @param table frame interventions page
-- @param string? choice choice of the order
-- @return boolean isQuickFix true for a quick fix
local function getIsQuickFix(frame, choice)
    return frame.serviceKind == STATUS.REPAIR and choice == RealisticMechanicalSystems.REPAIR_METHODS.LOW
end

---Second option a choice of the open order sends
-- @param string? choice choice of the order
-- @return string? secondChoice second option
function RMS_WorkshopInterventionsFrame:getOptionTwo(choice)
    if self.serviceKind == STATUS.OVERHAUL then
        return choice == RealisticMechanicalSystems.OVERHAUL_EXTENTS.PARTIAL and self.secondChoice or "NONE"
    elseif self.serviceKind == STATUS.BODYWORK then
        return choice == RMS_Bodywork.FULL and RMS_Bodywork.encodeColors(self.vehicle, self.bodyworkColors) or nil
    elseif getIsQuickFix(self, choice) then
        return "NONE"
    elseif self.serviceKind == STATUS.MAINTENANCE or self.serviceKind == STATUS.REPAIR or self.serviceKind == STATUS.TYRES then
        return self.secondChoice
    end
    return nil
end

---Writes the choices, the order and the recap
-- @param table state state of the workshop dialog
function RMS_WorkshopInterventionsFrame:refresh(state)
    self.state = state
    self.shownFluidText = nil
    self.statusBar:setStatus(state)
    -- the setting may leave the tyres out while the page is open
    if self.serviceKind == STATUS.TYRES and not RMS_TyreWear.getIsFollowed(self.vehicle) then
        self.serviceKind = nil
    end
    if self.serviceKind ~= nil and RMS_WorkshopInterventionsFrame.getUnavailableText(self.vehicle, self.serviceKind, self.workshopKind) ~= nil then
        self:selectService(self.serviceKind)
    end
    self:updateActions()
    local hasOrder = self.serviceKind ~= nil and not state.isInWorkshop
    self.readyPanel:setVisible(not hasOrder and not state.isInWorkshop)
    self.progressPanel:setVisible(state.isInWorkshop)
    self.remapPanel:setVisible(hasOrder and self.serviceKind == STATUS.REMAP)
    self.tyrePanel:setVisible(hasOrder and self.serviceKind == STATUS.TYRES)
    self.orderScroll:setVisible(hasOrder and self.serviceKind ~= STATUS.REMAP and self.serviceKind ~= STATUS.TYRES)
    self.orderSliderBox:setVisible(false)
    self.startButton:setVisible(hasOrder or self.refusedService ~= nil and not state.isInWorkshop)
    if state.isInWorkshop then
        self:updateProgress()
    elseif not hasOrder then
        self:updateReady()
    elseif self.serviceKind == STATUS.REMAP then
        self:updateRemap()
    elseif self.serviceKind == STATUS.TYRES then
        self:updateTyres()
    else
        self:updateOrder()
    end
    RMS_Utils.fitValuePills(self)
end

---Selects the open choice, greys the ones this workshop refuses
function RMS_WorkshopInterventionsFrame:updateActions()
    for index, button in ipairs(self.actionButtons) do
        local serviceKind = ACTIONS[index].service
        button:setVisible(serviceKind ~= STATUS.TYRES or RMS_TyreWear.getIsFollowed(self.vehicle))
        local isRefused = RMS_WorkshopInterventionsFrame.getIsRefusedHere(self.vehicle, serviceKind, self.workshopKind)
        local suffix = isRefused and "Refused" or ""
        button:applyProfile("rms_workshopActionChoice" .. suffix, true)
        button:getDescendantByName("background"):applyProfile("rms_workshopActionBg" .. suffix, true)
        local icon = button:getDescendantByName("icon")
        icon:setImageColor(nil, unpack(isRefused and RMS_Utils.COLOR.DISABLED or RMS_Utils.COLOR.HIGHLIGHT))
        icon:setImageColor(GuiOverlay.STATE_SELECTED, unpack(isRefused and RMS_Utils.COLOR.DISABLED or RMS_Utils.COLOR.MAIN_DARK))
        button:setDisabled(not self.state.isOpen or self.state.isInWorkshop)
        button:setSelected(not self.state.isInWorkshop and (self.serviceKind == serviceKind or self.refusedService == serviceKind))
        RMS_Utils.centerActionContent(button)
    end
    self.actionButtons[1].parent:invalidateLayout()
end

---Writes what the workshop waits for, or why a choice has nothing to do
function RMS_WorkshopInterventionsFrame:updateReady()
    local text, isWarning = nil, false
    if self.refusedService ~= nil then
        text, isWarning = RMS_WorkshopInterventionsFrame.getUnavailableText(self.vehicle, self.refusedService, self.workshopKind)
    end
    local titleKeys = { [STATUS.REPAIR] = "rms_garage_action_choice_repair", [STATUS.OVERHAUL] = "rms_garage_overhaul_unavailable",
        [STATUS.BODYWORK] = "rms_garage_action_choice_bodywork", [STATUS.REFILL] = "rms_garage_action_choice_refill",
        [STATUS.REMAP] = "rms_remap_unavailable" }
    local isRefusedHere = self.refusedService ~= nil
        and RMS_WorkshopInterventionsFrame.getIsRefusedHere(self.vehicle, self.refusedService, self.workshopKind)
    local isClosed = self.refusedService == nil and not self.state.isOpen
    if isClosed then
        text = string.format(g_i18n:getText("rms_garage_status_closed_hint"), RMS_Utils.describeFinish(RMS_Config.WORKSHOPS.OPENING_HOUR),
            RMS_Utils.describeFinish(RMS_Config.WORKSHOPS.CLOSING_HOUR))
    end
    self.readyIcon:setImageColor(nil, unpack((isRefusedHere or isClosed) and RMS_Utils.COLOR.DISABLED or RMS_Utils.COLOR.HIGHLIGHT))
    self.readyTitle:setText(g_i18n:getText(titleKeys[self.refusedService] or isClosed and "rms_garage_status_closed" or "rms_garage_status_ready_title"))
    self.readyHint:setText(text or g_i18n:getText("rms_garage_status_ready_hint"))
    self.readyHint:setTextColor(unpack(isWarning and RMS_Breakdowns.COLORS.WARNING or self.readyHintColor))
    self.startButton:setDisabled(true)
    self:writeRecap({ type = g_i18n:getText(self.state.isOpen and "rms_garage_status_open" or "rms_garage_status_closed"),
        options = g_i18n:getText(self.workshopKind), isRefused = self.refusedService ~= nil })
end

---Writes the running intervention and what it costs
function RMS_WorkshopInterventionsFrame:updateProgress()
    local vehicle = self.vehicle
    local spec = vehicle.spec_RealisticMechanicalSystems
    local options = {}
    if spec.currentState == STATUS.OVERHAUL and spec.serviceChoice == RealisticMechanicalSystems.OVERHAUL_EXTENTS.PARTIAL then
        table.insert(options, RMS_Utils.formatOverhaulSystems(vehicle, spec.serviceDetail))
    else
        if spec.serviceChoice ~= nil and spec.serviceChoice ~= "NONE" then
            table.insert(options, RMS_Utils.formatServiceOption(vehicle, spec.currentState, spec.serviceChoice, spec.workshopKind))
        end
        if spec.currentState ~= STATUS.BODYWORK and spec.serviceDetail ~= nil and spec.serviceDetail ~= "NONE" then
            table.insert(options, g_i18n:getText(RMS_Utils.getSystemLabel(vehicle, spec.serviceDetail)))
        end
    end
    local optionText = #options > 0 and table.concat(options, " · ") or "-"
    self.progressName:setText(RMS_Utils.formatServiceState(spec.currentState))
    self.progressDetail:setText(optionText)
    self:writeRecap({ type = RMS_Utils.formatServiceState(spec.currentState), options = optionText,
        priceLabel = g_i18n:getText("rms_garage_label_committed_cost"), price = g_i18n:formatMoney(spec.agreedPrice, 0, true, false),
        finish = RMS_Utils.describeFinish(vehicle:getWorkshopFinishTime()),
        quote = self:getServiceQuote(spec.currentState, spec.serviceChoice, spec.serviceDetail, spec.pendingServiceInvoice,
            spec.workshopKind, spec.serviceReadsFaultCodes) })
end

---Draws the progress of the running intervention
function RMS_WorkshopInterventionsFrame:onDrawProgressRing()
    local spec = self.vehicle.spec_RealisticMechanicalSystems
    local ratio = spec.serviceWorkTime > 0 and math.clamp(spec.serviceWorkDone / spec.serviceWorkTime, 0, 1) or 0
    local percent = math.floor(ratio * 100)
    if percent ~= self.drawnPercent then
        self.drawnPercent = percent
        self.progressValue:setText(string.format("%d %%", percent))
    end
    RMS_ProgressRing.renderInArea(self.progressRingArea, percent / 100)
end

---Returns the fluids an order needs, circuit by circuit, as one comparable text
-- @param table requirements fluid requirements of the order
-- @return string text circuit, mode, liters and breakdowns of each requirement
local function getFluidText(requirements)
    local parts = {}
    for _, requirement in ipairs(requirements) do
        table.insert(parts, string.format("%s %s %.17g %s", requirement.circuit, requirement.mode, requirement.liters,
            table.concat(requirement.listedFaults, ",")))
    end
    return table.concat(parts, ";")
end

---Tells whether the fluids the open order needs have changed since it was written
-- @return boolean isOutdated true once they have
function RMS_WorkshopInterventionsFrame:getIsOrderFluidOutdated()
    if self.shownFluidText == nil then
        return false
    end
    local requirements = RMS_FluidWorkshop.getTransactionRequirements(self.vehicle, self.serviceKind, self.workshopKind, self.choice,
        self:getOptionTwo(self.choice))
    return getFluidText(requirements) ~= self.shownFluidText
end

---Writes every part of the order the open intervention shows
function RMS_WorkshopInterventionsFrame:updateOrder()
    local vehicle, workshopKind, serviceKind = self.vehicle, self.workshopKind, self.serviceKind
    local order = RMS_WorkshopOrders.ORDERS[serviceKind]
    self.choices = order.getChoices ~= nil and order.getChoices(vehicle) or {}
    if #self.choices > 0 and RMS_Utils.getEnumKey(self.choices, self.choice) == nil then
        self.choice = self.choices[1]
    end
    if order.isChoiceLocked ~= nil and order.isChoiceLocked(vehicle, self.choice, workshopKind) then
        self.choice = order.getDefaultChoice(vehicle, workshopKind)
    end
    local imposedChoice, imposedQuality = self:getImposed()
    self.choice, self.secondChoice = imposedChoice or self.choice, imposedQuality or self.secondChoice
    if serviceKind == STATUS.OVERHAUL then
        local eligible, kept = RMS_Utils.getEligibleOverhaulSystems(vehicle), {}
        for _, name in ipairs(RMS_Utils.getOverhaulSystemNames(self.secondChoice)) do
            if RMS_Utils.getEnumKey(eligible, name) ~= nil then
                table.insert(kept, name)
            end
        end
        self.secondChoice = table.concat(kept, ",")
    end
    local secondChoice = self:getOptionTwo(self.choice)
    local hasTable = #self.choices > 0
    local diagnosticRefusal = RMS_FluidWorkshop.getDiagnosticToolRefusal(vehicle, workshopKind, self.dialog.sellingPoint)
    self.readsCodes = diagnosticRefusal == nil

    self.prompt:setVisible(order.promptKey ~= nil)
    self.prompt:setText(order.promptKey ~= nil and g_i18n:getText(order.promptKey) or "")
    self.optionTable:setVisible(hasTable)
    if hasTable then
        self:updateTable(order)
    end
    local noteKey = order.noteKey or order.getNoteKey ~= nil and order.getNoteKey(vehicle, self.choice) or nil
    self.noteBlock:setVisible(noteKey ~= nil)
    self.footer:setVisible(order.footerKeys ~= nil)
    if order.footerKeys ~= nil then
        self.footer:setText(g_i18n:getText(order.footerKeys[1]) .. " " .. g_i18n:getText(order.footerKeys[2]))
    end
    local isAllowed = RMS_FluidWorkshop.getWorkshopAvailability(vehicle, serviceKind, workshopKind, self.choice, secondChoice, diagnosticRefusal)
    local refusalKey = isAllowed and order.getRefusalKey ~= nil and order.getRefusalKey(vehicle, workshopKind, self.choice) or nil
    self.restriction:setVisible(not isAllowed or refusalKey ~= nil)
    self.restriction:setText(not isAllowed
        and RMS_FluidWorkshop.getWorkshopRestrictionText(vehicle, serviceKind, workshopKind, self.choice, secondChoice, diagnosticRefusal)
        or refusalKey ~= nil and g_i18n:getText(refusalKey) or "")

    self:updateSecondOption(order)
    self:updateRefill()
    self:updateColors()

    local coverKey = RMS_WorkshopOrders.getCoverKey(vehicle, serviceKind, self.choice, secondChoice, workshopKind)
    local price = RMS_FluidWorkshop.getTransactionPrice(vehicle, serviceKind, workshopKind, self.choice, secondChoice)
    local duration = vehicle:getWorkshopDuration(serviceKind, self.choice, secondChoice, workshopKind)
    local priceText = formatPrice(price, coverKey)
    local typeText = RMS_Utils.formatServiceState(serviceKind)
    if serviceKind == STATUS.REFILL then
        typeText = g_i18n:getText("rms_fluid_refill_work_order")
    end
    local requirements = RMS_FluidWorkshop.getTransactionRequirements(vehicle, serviceKind, workshopKind, self.choice, secondChoice)
    self.shownFluidText = getFluidText(requirements)
    self:writeRecap({
        type = typeText,
        options = self:getRecapOptions(secondChoice),
        price = priceText,
        duration = formatServiceDuration(serviceKind, duration, RMS_Utils.formatShortDuration),
        finish = RMS_Utils.describeFinish(vehicle:getWorkshopFinishTime(serviceKind, self.choice, secondChoice, workshopKind)),
        quote = self:getQuote(secondChoice, coverKey, requirements)
    })

    local isValid = self.choice ~= nil or (serviceKind == STATUS.REFILL and #requirements > 0)
    if serviceKind == STATUS.OVERHAUL then
        isValid = RMS_Utils.getIsOverhaulUseful(vehicle, self.choice, secondChoice)
    elseif serviceKind == STATUS.BODYWORK then
        isValid = RMS_Bodywork.isAllowed(vehicle, workshopKind, self.choice, secondChoice)
    end
    self.startButton:setDisabled(not isValid or not isAllowed or not self.state.isOpen or price == nil
        or self.hasStockShortage or self.isStockPending)

    self.orderScroll:invalidateLayout()
    for _, group in ipairs({ self.tableColumns, self.systemCards, self.qualityCards }) do
        for _, button in ipairs(group) do
            keepInPlaceOnFocus(button)
        end
    end
    for _, row in pairs(self.colorRows) do
        keepInPlaceOnFocus(row:getDescendantByName("button"))
    end
    if self.resetScroll then
        self.orderScroll:scrollTo(0, false)
        self.resetScroll = false
    end
    self.orderScroll:raiseSliderUpdateEvent()
    local hasSlider = self.orderSlider.needsSlider == true
    self.orderSliderBox:setVisible(hasSlider)
    local width = hasSlider and TABLE_WIDTH or ORDER_WIDTH
    if hasTable and width ~= self.tableWidth then
        self.tableWidth = width
        self:updateTable(order)
    end
    if noteKey ~= nil then
        self:updateNote(g_i18n:getText(noteKey))
    end
end

---Centers the note of the table, its icon before its text
-- @param string text text of the note
function RMS_WorkshopInterventionsFrame:updateNote(text)
    local ux, width = self.unitX, self.tableWidth
    self.noteBlock:setSize(width * ux, nil)
    self.noteText:setSize((width - NOTE_TEXT_X) * ux, nil)
    self.noteText:setText(text)
    self.noteIcon:setPosition((width * ux - self.noteText:getTextWidth()) / 2 - NOTE_TEXT_X / 2 * ux, nil)
end

---Lays the table out and writes each row and column
-- @param table order order of RMS_WorkshopOrders.ORDERS
function RMS_WorkshopInterventionsFrame:updateTable(order)
    local vehicle, choices = self.vehicle, self.choices
    local ux, uy = self.unitX, self.unitY
    local rows = order.getRows(vehicle, self.workshopKind, self.secondChoice, self.readsCodes)
    local header = HEADER + (order.getFrequency ~= nil and FREQUENCY or 0)
    local height = header + #rows * ROW + BOTTOM
    self.optionTable:setSize(self.tableWidth * ux, height * uy)

    local corner = order.getCorner(vehicle, self.workshopKind)
    self.cornerLabel:setText(g_i18n:getText(corner.label))
    self.cornerName:setText(corner.name)
    self.cornerName:setTextColor(unpack(corner.isWarning and RMS_Breakdowns.COLORS.WARNING or corner.isHighlight and self.cornerNameColor
        or RMS_Utils.COLOR.TEXT))
    self.cornerReason:setText(corner.reason)
    self.cornerReason:setTextColor(unpack(corner.isReasonWarning and RMS_Breakdowns.COLORS.WARNING or RMS_Utils.COLOR.TEXT_DIM))

    for index, element in ipairs(self.tableRows) do
        local row = rows[index]
        element:setVisible(row ~= nil)
        if row ~= nil then
            local detail = row.detailText or (row.detail ~= nil and g_i18n:getText(row.detail) or "")
            local x = row.icon ~= nil and 34 or 0
            local icon, name, detailElement = element:getDescendantByName("icon"), element:getDescendantByName("name"), element:getDescendantByName("detail")
            element:setPosition(0, -(header + (index - 1) * ROW) * uy)
            icon:setVisible(row.icon ~= nil)
            if row.icon ~= nil then
                icon:applyProfile(row.icon, true)
                icon:setPosition(0, -9 * uy)
                icon:setSize(26 * ux, 26 * uy)
            end
            name:setPosition(x * ux, -(detail ~= "" and 5 or 12) * uy)
            name:setSize((LABEL_WIDTH - x) * ux, nil)
            name:setText(row.text or g_i18n:getText(row.name))
            detailElement:setVisible(detail ~= "")
            detailElement:setPosition(x * ux, -24 * uy)
            detailElement:setSize((LABEL_WIDTH - x) * ux, nil)
            detailElement:setText(detail)
        end
    end

    local width = (self.tableWidth - LABEL_WIDTH - COLUMN_GAP * #choices) / #choices
    local imposedChoice = self:getImposed()
    for column, button in ipairs(self.tableColumns) do
        local choice = choices[column]
        button:setVisible(choice ~= nil)
        if choice ~= nil then
            local isLocked = imposedChoice ~= nil and choice ~= imposedChoice
                or order.isChoiceLocked ~= nil and order.isChoiceLocked(vehicle, choice, self.workshopKind)
            button:setDisabled(isLocked)
            local secondChoice = self:getOptionTwo(choice)
            local hasWork = self.serviceKind ~= STATUS.OVERHAUL or RMS_Utils.getIsOverhaulUseful(vehicle, choice, secondChoice)
            local price = RMS_FluidWorkshop.getTransactionPrice(vehicle, self.serviceKind, self.workshopKind, choice, secondChoice)
            local duration = vehicle:getWorkshopDuration(self.serviceKind, choice, secondChoice, self.workshopKind)
            local badgeKey = order.getBadge ~= nil and order.getBadge(vehicle, choice, secondChoice, self.workshopKind) or nil
            button:setPosition((LABEL_WIDTH + COLUMN_GAP + (column - 1) * (width + COLUMN_GAP)) * ux, 0)
            button:setSize(width * ux, height * uy)
            button:setSelected(choice == self.choice)
            button:getDescendantByName("frame"):setSize(width * ux, height * uy)
            RMS_Utils.insetCardBackground(button)
            for _, name in ipairs({ "badge", "badgeText" }) do
                local badge = button:getDescendantByName(name)
                badge:setVisible(badgeKey ~= nil)
                badge:setPosition((width / 2 - 52) * ux, nil)
            end
            button:getDescendantByName("badgeText"):setText(badgeKey ~= nil and g_i18n:getText(badgeKey) or "")
            button:getDescendantByName("frequency"):setVisible(order.getFrequency ~= nil)
            button:getDescendantByName("price"):setPosition(nil, -(header - 46) * uy)
            button:getDescendantByName("duration"):setPosition(nil, -(header - 22) * uy)
            local texts = {
                name = order.getColumnName ~= nil and order.getColumnName(vehicle, choice) or g_i18n:getText(choice),
                frequency = order.getFrequency ~= nil and order.getFrequency(vehicle, choice, choices) or "",
                price = price ~= nil and not isLocked and hasWork and g_i18n:formatMoney(price, 0, true, false) or "-",
                duration = not isLocked and hasWork and formatServiceDuration(self.serviceKind, duration, RMS_Utils.formatShortDuration) or ""
            }
            for name, text in pairs(texts) do
                local element = button:getDescendantByName(name)
                element:setSize((width - 8) * ux, nil)
                element:setText(text)
            end
            for index, cell in ipairs(button.cells) do
                local row = rows[index]
                cell:setVisible(row ~= nil)
                if row ~= nil then
                    local text, kind = row.getCell(choice)
                    local textElement = cell:getDescendantByName("text")
                    cell:setPosition(0, -(header + (index - 1) * ROW) * uy)
                    cell:setSize(width * ux, nil)
                    cell:getDescendantByName("rule"):setSize((width - 20) * ux, nil)
                    textElement:applyProfile(CELL_PROFILES[kind], true)
                    textElement:setPosition(4 * ux, -12 * uy)
                    textElement:setSize((width - 8) * ux, 20 * uy)
                    textElement:setText(text)
                end
            end
        end
    end
end

---Writes the systems of a partial overhaul, or the part qualities
-- @param table order order of RMS_WorkshopOrders.ORDERS
function RMS_WorkshopInterventionsFrame:updateSecondOption(order)
    local vehicle = self.vehicle
    local isPartial = self.serviceKind == STATUS.OVERHAUL and self.choice == RealisticMechanicalSystems.OVERHAUL_EXTENTS.PARTIAL
    local hasQualities = order.qualityPromptKey ~= nil and not getIsQuickFix(self, self.choice)
        and (self.serviceKind ~= STATUS.REPAIR or RMS_WorkshopOrders.getRepairFitsParts(vehicle))
    local promptKey = hasQualities and order.qualityPromptKey or isPartial and order.systemPromptKey or nil
    self.secondPrompt:setVisible(promptKey ~= nil)
    self.secondPrompt:setText(promptKey ~= nil and g_i18n:getText(promptKey) or "")
    self.systemRow:setVisible(isPartial)
    self.qualityRow:setVisible(hasQualities)

    if isPartial then
        local systems, eligible = RMS_Utils.getOverhaulSystems(vehicle), RMS_Utils.getEligibleOverhaulSystems(vehicle)
        local chosen = RMS_Utils.getOverhaulSystemNames(self.secondChoice)
        self.systemValues = systems
        local rowCount = math.ceil(#systems / SYSTEMS_PER_ROW)
        for index, card in ipairs(self.systemCards) do
            local system = systems[index]
            local isEligible = system ~= nil and RMS_Utils.getEnumKey(eligible, system) ~= nil
            card:setVisible(system ~= nil)
            card:setDisabled(system ~= nil and not isEligible)
            card:setSelected(system ~= nil and RMS_Utils.getEnumKey(chosen, system) ~= nil)
            card:getDescendantByName("name"):setText(system ~= nil and g_i18n:getText(RMS_Utils.getSystemLabel(vehicle, system)) or "")
            card:getDescendantByName("price"):setText(isEligible and g_i18n:formatMoney(vehicle:getWorkshopPrice(STATUS.OVERHAUL,
                RealisticMechanicalSystems.OVERHAUL_EXTENTS.PARTIAL, system, self.workshopKind), 0, true, false) or "")
        end
        self.systemRow:setSize(nil, (rowCount * SYSTEM_HEIGHT + (rowCount - 1) * SYSTEM_GAP) * self.unitY)
    end
    if hasQualities then
        self:updateQualities()
    end
end

---Returns the card of a part quality: origin, warranty, wear and factory warranty kept or lost
-- @param table frame interventions page
-- @param string quality part quality
-- @return table? info card, nil without a used part offered
local function getQualityPartInfo(frame, quality)
    local R, vehicle, workshopKind = RealisticMechanicalSystems, frame.vehicle, frame.workshopKind
    local OEM = R.PART_QUALITIES.OEM
    local newPart = g_i18n:getText("rms_garage_quality_new_part")
    if vehicle:getIsWarrantyCovered(workshopKind) then
        local monthsLeft = RMS_WorkshopOrders.getPartWarrantyMonthsLeft(vehicle, workshopKind)
        return { origin = newPart, isCovered = true, wear = 0,
            warranty = monthsLeft < math.huge and string.format(g_i18n:getText("rms_garage_quality_part_warranty"), monthsLeft)
                or g_i18n:getText("rms_garage_quality_factory_warranty") }
    end
    local minimum, maximum, count, guaranteed = R.getUsedPartOfferSummary(vehicle, frame.choice, workshopKind)
    if count == 0 then
        return nil
    end
    local isHonoured = vehicle.propertyState ~= VehiclePropertyState.LEASED and not vehicle.spec_RealisticMechanicalSystems.warrantyVoided
    local isFactoryRunning = isHonoured and R.getIsWithinWarrantyLimits(vehicle)
    local info = { origin = newPart, warranty = "rms_garage_quality_no_warranty", isCovered = false, wear = 0 }
    if quality == R.PART_QUALITIES.USED then
        info.origin = minimum == maximum and string.format(g_i18n:getText("rms_garage_quality_donor"), minimum)
            or string.format(g_i18n:getText("rms_garage_quality_donors"), minimum, maximum)
        info.wear = maximum / RMS_Config.MACHINE.LIFE_METER_HOURS
        if guaranteed == count then
            info.warranty, info.isCovered = "rms_garage_quality_used_warranty", true
        elseif guaranteed > 0 then
            info.warranty = "rms_garage_quality_partial_warranty"
        end
    elseif quality == OEM then
        local hasPart = false
        for _, line in ipairs(vehicle:getRepairPriceLines(frame.choice, quality, workshopKind)) do
            hasPart = hasPart or not line.warranty and RMS_Consumables.getFilterOfBreakdown(line.faultId) == nil
        end
        if hasPart and isHonoured and workshopKind == R.WORKSHOP.DEALER then
            info.warranty, info.isCovered = "rms_garage_quality_oem_warranty", true
        elseif hasPart and isFactoryRunning then
            info.warranty, info.isCovered = "rms_garage_quality_factory_warranty", true
        end
    end
    if isFactoryRunning and (quality ~= OEM or info.warranty ~= "rms_garage_quality_factory_warranty") then
        info.isFactoryKept = quality == OEM
        info.factory = g_i18n:getText(quality == OEM and "rms_garage_quality_factory_kept" or "rms_garage_quality_factory_lost")
    end
    info.warranty = g_i18n:getText(info.warranty)
    return info
end

local FILTER_DEFECT_KEYS = {
    [RealisticMechanicalSystems.PART_QUALITIES.USED] = "rms_garage_quality_filter_often",
    [RealisticMechanicalSystems.PART_QUALITIES.AFTERMARKET] = "rms_garage_quality_filter_sometimes",
    [RealisticMechanicalSystems.PART_QUALITIES.OEM] = "rms_garage_quality_filters_sound"
}

---Returns the card of a filter quality: how often a filter of it is defective
-- @param table frame interventions page
-- @param string quality part quality
-- @return table? info card, nil without a filter that can be defective
local function getQualityFilterInfo(frame, quality)
    if #RMS_Consumables.getDefectiveFilterCandidates(frame.vehicle, frame.choice) == 0 then
        return nil
    end
    return { origin = g_i18n:getText(FILTER_DEFECT_KEYS[quality]) }
end

---Writes the part quality cards of a maintenance or a repair
function RMS_WorkshopInterventionsFrame:updateQualities()
    local vehicle, serviceKind = self.vehicle, self.serviceKind
    local OEM = RealisticMechanicalSystems.PART_QUALITIES.OEM
    local _, imposedQuality = self:getImposed()
    local prices = {}
    for _, quality in ipairs(RealisticMechanicalSystems.PART_QUALITIES_ORDER) do
        prices[quality] = RMS_FluidWorkshop.getTransactionPrice(vehicle, serviceKind, self.workshopKind, self.choice, quality)
    end
    local isRepair = serviceKind == STATUS.REPAIR
    local infos, layouts, height = {}, {}, 0
    for index, quality in ipairs(RealisticMechanicalSystems.PART_QUALITIES_ORDER) do
        local isLocked = imposedQuality ~= nil and quality ~= imposedQuality
        if isRepair then
            infos[index] = not isLocked and getQualityPartInfo(self, quality) or nil
            layouts[index] = QUALITY_LAYOUTS.part
        else
            infos[index] = not isLocked and getQualityFilterInfo(self, quality) or nil
            layouts[index] = infos[index] ~= nil and QUALITY_LAYOUTS.filter or QUALITY_LAYOUTS.bare
        end
        height = math.max(height, QUALITY_HEIGHTS[layouts[index]])
    end
    self.qualityRow:setSize(nil, height * self.unitY)
    for index, card in ipairs(self.qualityCards) do
        local quality = RealisticMechanicalSystems.PART_QUALITIES_ORDER[index]
        local isLocked = imposedQuality ~= nil and quality ~= imposedQuality
        local price = not isLocked and prices[quality] or nil
        local delta = ""
        if quality == OEM then
            delta = g_i18n:getText("rms_garage_quality_reference")
        elseif price ~= nil and prices[OEM] ~= nil and math.abs(price - prices[OEM]) >= 0.5 then
            local gap = price - prices[OEM]
            delta = string.format(g_i18n:getText("rms_garage_quality_delta"), (gap < 0 and "-" or "+") .. g_i18n:formatMoney(math.abs(gap), 0, true, false))
        end
        local info, layout = infos[index], layouts[index]
        card:setSize(nil, height * self.unitY)
        card:getDescendantByName("frame"):setSize(nil, height * self.unitY)
        RMS_Utils.insetCardBackground(card)
        card:setSelected(quality == self.secondChoice)
        card:setDisabled(isLocked)
        card:getDescendantByName("name"):setText(g_i18n:getText(serviceKind == STATUS.MAINTENANCE and RMS_FluidWorkshop.getConsumableQualityKey(quality)
            or RMS_Utils.getSystemLabel(vehicle, quality)))
        card:getDescendantByName("price"):setText(price ~= nil and g_i18n:formatMoney(price, 0, true, false) or "-")
        for name, top in pairs(layout) do
            card:getDescendantByName(name):setPosition(nil, -top * self.unitY)
        end
        for _, name in ipairs({ "wearLabel", "wear", "gaugeTrack", "gauge", "warranty", "rule" }) do
            card:getDescendantByName(name):setVisible(layout == QUALITY_LAYOUTS.part)
        end
        card:getDescendantByName("delta"):setText(delta)

        local originElement, warrantyElement, factoryElement = card:getDescendantByName("origin"), card:getDescendantByName("warranty"),
            card:getDescendantByName("factory")
        originElement:setVisible(info ~= nil)
        originElement:setText(info ~= nil and info.origin or "")
        factoryElement:setVisible(info ~= nil and info.factory ~= nil)
        factoryElement:applyProfile(info ~= nil and info.isFactoryKept and "rms_workshopQualityWarrantyCovered" or "rms_workshopQualityWarranty", true)
        factoryElement:setText(info ~= nil and info.factory or "")
        if layout == QUALITY_LAYOUTS.part then
            local wearElement, gauge = card:getDescendantByName("wear"), card:getDescendantByName("gauge")
            warrantyElement:setVisible(info ~= nil)
            gauge:setVisible(info ~= nil and info.wear > 0)
            if info == nil then
                wearElement:setText("-")
            else
                warrantyElement:applyProfile(info.isCovered and "rms_workshopQualityWarrantyCovered" or "rms_workshopQualityWarranty", true)
                warrantyElement:setText(info.warranty)
                local condition = 1 - info.wear
                local ideal, high, mid, low = unpack(RMS_Utils.CONDITION_LEVELS)
                wearElement:setText(string.format("%d%%", math.floor(info.wear * 100 + 0.5)))
                wearElement:setTextColor(RMS_Utils.getScaleColor(condition, ideal, high, mid, low, false))
                gauge.color = { RMS_Utils.getGaugeColor(condition, ideal, high, mid, low, false) }
                gauge.gaugeWidth = gauge.gaugeWidth or gauge.size[1]
                gauge:setSize(math.clamp(info.wear, QUALITY_GAUGE_MIN, 1) * gauge.gaugeWidth, nil)
            end
        end
    end
end

---Writes the fluids a top up adds
function RMS_WorkshopInterventionsFrame:updateRefill()
    local isRefill = self.serviceKind == STATUS.REFILL
    local vehicle = self.vehicle
    local requirements = isRefill and RMS_FluidWorkshop.getTransactionRequirements(vehicle, STATUS.REFILL, self.workshopKind, nil, nil) or {}
    local litersByCircuit = RMS_Fluids.getRequiredLitersByCircuit(requirements)
    local hasRequirements = next(litersByCircuit) ~= nil
    local unit = g_i18n:getText("unit_literShort")
    self.refillEmpty:setVisible(isRefill and not hasRequirements)
    self.refillSupply:setVisible(isRefill and hasRequirements)
    self.refillSupply:setText(g_i18n:getText("rms_fluid_refill_dealer_supply"))
    self.refillRowsBox:setVisible(isRefill and hasRequirements)
    for index, row in ipairs(self.refillRows) do
        local circuit = RMS_Fluids.CIRCUIT_ORDER[index]
        local liters = litersByCircuit[circuit] or 0
        row:setVisible(liters > RMS_Fluids.EPSILON)
        if liters > RMS_Fluids.EPSILON then
            local capacity, current = RMS_Fluids.getCapacity(vehicle, circuit), RMS_Fluids.getLiters(vehicle, circuit)
            row:getDescendantByName("name"):setText(g_i18n:getText(RMS_Fluids.getCircuitTextKey(vehicle, circuit)))
            row:getDescendantByName("level"):setText(string.format(g_i18n:getText("rms_footcheck_fluid_quantity_format"),
                RMS_FluidWorkshop.formatLiters(current), RMS_FluidWorkshop.formatLiters(capacity), unit))
            row:getDescendantByName("amount"):setText(string.format("+ %s %s", RMS_FluidWorkshop.formatLiters(liters), unit))
            RMS_Utils.setLevelGauge(row:getDescendantByName("gauge"), row:getDescendantByName("under"), row.gaugeWidth,
                math.clamp(current / capacity, 0, 1))
        end
    end
    self.refillRowsBox:invalidateLayout()
end

---Writes one color zone of a repaint
-- @param string zone color configuration
-- @param table row row of the zone
-- @return boolean hasChoices true when the zone offers a color
function RMS_WorkshopInterventionsFrame:updateColorRow(zone, row)
    local vehicle, selection = self.vehicle, self.bodyworkColors[zone]
    local choices = RMS_Bodywork.getColorChoices(vehicle, zone, self.bodyworkColors)
    local customChoice = RMS_Bodywork.getCustomColorChoice(vehicle, zone, self.bodyworkColors)
    local current = vehicle.configurations[zone]
    local shown
    for _, choice in ipairs(choices) do
        if choice.index == selection or (shown == nil and choice.index == current) then
            shown = choice
        end
    end
    local isCustomSelected = type(selection) == "table" and customChoice ~= nil and customChoice.index == selection.index
    local currentCustomColor
    if customChoice ~= nil and current == customChoice.index then
        local data = vehicle.configurationData[zone]
        if data ~= nil and data[customChoice.index] ~= nil and RMS_Bodywork.isValidColor(data[customChoice.index].color) then
            currentCustomColor = data[customChoice.index].color
        end
    end
    local showCurrentCustom = currentCustomColor ~= nil and (selection == nil or selection == 0 or selection == customChoice.index)
    local uiColor = isCustomSelected and selection.color or showCurrentCustom and currentCustomColor or shown ~= nil and shown.item.uiColor or nil
    local item = (isCustomSelected or showCurrentCustom) and customChoice.item or shown ~= nil and shown.item or nil
    local material = item ~= nil and item.isMetallic and "Metallic" or item ~= nil and item.isMat and "Matte" or "Glossy"
    local hasChoices = #choices > 0 or customChoice ~= nil
    local button = row:getDescendantByName("button")
    row:setVisible(hasChoices)
    button:setDisabled(not hasChoices)
    local image = button:getDescendantByName("colorImage")
    image:setVisible(uiColor ~= nil)
    if uiColor ~= nil then
        image:setImageColor(nil, uiColor[1], uiColor[2], uiColor[3], 1)
    end
    for _, kind in ipairs({ "Metallic", "Glossy", "Matte" }) do
        button:getDescendantByName("colorImage" .. kind):setVisible(uiColor ~= nil and material == kind)
    end
    return hasChoices
end

---Writes the color zones of a full repaint at the dealer
function RMS_WorkshopInterventionsFrame:updateColors()
    local vehicle = self.vehicle
    local choosesColors = self.serviceKind == STATUS.BODYWORK and self.choice == RMS_Bodywork.FULL
        and self.workshopKind == RealisticMechanicalSystems.WORKSHOP.DEALER
    local zones = choosesColors and RMS_Bodywork.getColorZones(vehicle) or {}
    for zone, row in pairs(self.colorRows) do
        row:delete()
        self.colorRows[zone] = nil
    end
    local hasColors, shownRows = false, 0
    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    for _, zone in ipairs(zones) do
        local row = self.colorTemplate:clone(self.colorRowsBox)
        RMS_Utils.registerFocus(row)
        row:getDescendantByName("button").colorZone = zone
        self.colorRows[zone] = row
        local items = storeItem.configurations[zone]
        row:getDescendantByName("title"):setText(items ~= nil and items[1] ~= nil and items[1].overwrittenTitle
            or g_vehicleConfigurationManager:getConfigurationDescByName(zone).title)
        if self:updateColorRow(zone, row) then
            hasColors, shownRows = true, shownRows + 1
        end
    end
    self.colorsPrompt:setVisible(choosesColors)
    self.colorRowsBox:setVisible(hasColors)
    self.colorRowsBox:setSize(nil, (shownRows * COLOR_ROW + math.max(shownRows - 1, 0) * COLOR_GAP) * self.unitY)
    self.colorRowsBox:invalidateLayout()
    self.noColorPanel:setVisible(choosesColors and not hasColors)
end

---Options of the open order, as the recap names them
-- @param string? secondChoice second option
-- @return string text options
function RMS_WorkshopInterventionsFrame:getRecapOptions(secondChoice)
    local vehicle, serviceKind = self.vehicle, self.serviceKind
    if serviceKind == STATUS.REFILL then
        return g_i18n:getText("rms_fluid_refill_dealer_supply")
    end
    local options = {}
    if self.choice ~= nil then
        table.insert(options, RMS_Utils.formatServiceOption(vehicle, serviceKind, self.choice, self.workshopKind))
    end
    if serviceKind == STATUS.OVERHAUL and self.choice == RealisticMechanicalSystems.OVERHAUL_EXTENTS.PARTIAL then
        return RMS_Utils.formatOverhaulSystems(vehicle, secondChoice)
    elseif serviceKind == STATUS.MAINTENANCE and RMS_FluidWorkshop.getConsumableQualityKey(secondChoice) ~= nil then
        table.insert(options, g_i18n:getText(RMS_FluidWorkshop.getConsumableQualityKey(secondChoice)))
    elseif serviceKind == STATUS.TYRES or serviceKind == STATUS.REPAIR and RMS_WorkshopOrders.getRepairFitsParts(vehicle) and secondChoice ~= nil
        and secondChoice ~= "NONE" then
        table.insert(options, g_i18n:getText(RMS_Utils.getSystemLabel(vehicle, secondChoice)))
    end
    return #options > 0 and table.concat(options, " · ") or "-"
end

---Quote of a service from its bill; a flat rate describes its work
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string? choice first option of the service
-- @param string? secondChoice second option of the service
-- @param table? invoice bill of the service
-- @param string? workshopKind workshop
-- @param boolean readsCodes true when the workshop reads the fault codes
-- @return table groups label, price and lines of each group
function RMS_WorkshopInterventionsFrame:getServiceQuote(serviceKind, choice, secondChoice, invoice, workshopKind, readsCodes)
    local vehicle = self.vehicle
    local groups = RMS_FluidWorkshop.getQuoteGroups(vehicle, serviceKind, choice, secondChoice, invoice, workshopKind)
    -- a flat rate is described, alone or with the call-out that comes with it
    local isFlatRate = invoice ~= nil and invoice[1] ~= nil and invoice[1].kind == "service"
        and (invoice[2] == nil or invoice[2].kind == "callOut" and invoice[3] == nil)
    if not isFlatRate then
        return groups
    end
    local option = RMS_Utils.formatServiceOption(vehicle, serviceKind, choice, workshopKind)
    local label = FLAT_RATE_NAMED[serviceKind] and option or string.format("%s · %s", RMS_Utils.formatServiceState(serviceKind), option)
    local group = { label = label, price = invoice[1].price, lines = {} }
    local hours = RealisticMechanicalSystems.getServiceWorkHours(vehicle, serviceKind, choice, secondChoice, workshopKind)
    if hours > 0 then
        table.insert(group.lines, { kind = "sub", label = RMS_FluidWorkshop.formatLabour(hours) })
    end
    local order = RMS_WorkshopOrders.ORDERS[serviceKind]
    for _, row in ipairs(order.getRows ~= nil and order.getRows(vehicle, workshopKind, secondChoice, readsCodes) or {}) do
        local text, level = row.getCell(choice)
        if level > 0 then
            table.insert(group.lines, { kind = "bullet", label = string.format("%s · %s", row.name ~= nil and g_i18n:getText(row.name)
                or row.text, text) })
        end
    end
    return { group, unpack(groups, 2) }
end

---Asks for the current stock of the open order
function RMS_WorkshopInterventionsFrame:requestStock()
    local quote = self.stockQuote
    nextStockRequestId = (nextStockRequestId + 1) % 4294967296
    quote.requestId, quote.requestTime = nextStockRequestId, g_time
    quote.firstRequestId = quote.firstRequestId or nextStockRequestId
    RMS_ServiceRequestEvent.send(self.vehicle, quote.serviceKind, self.workshopKind, quote.firstChoice, quote.secondChoice,
        self.dialog.sellingPoint, quote.requestId)
end

---Asks the server again for the stock of the open order, which it checks against its own fluid levels, unless asked this frame
function RMS_WorkshopInterventionsFrame:renewStockQuote()
    local quote = self.stockQuote
    if quote ~= nil and quote.requestTime ~= g_time then
        self:requestStock()
    end
end

---Returns the shortages of the open order, nil while the server checks the stock
-- @param string? secondChoice second option
-- @param table requirements fluid requirements of the order
-- @return table? shortages liters missing by circuit
function RMS_WorkshopInterventionsFrame:getQuoteShortages(secondChoice, requirements)
    local vehicle, serviceKind, workshopKind = self.vehicle, self.serviceKind, self.workshopKind
    local sellingPoint = self.dialog.sellingPoint
    local needsStock = RMS_FluidWorkshop.getNeedsStock(vehicle, workshopKind, serviceKind, requirements)
    if g_server ~= nil and needsStock then
        return RMS_FluidWorkshop.getStockShortages(vehicle, sellingPoint, workshopKind,
            { { serviceKind = serviceKind, requirements = requirements } })
    end
    -- the fluid a leak lost is the server's to count: a client asks it about a repair even when it sees none
    local isAsked = g_server == nil and serviceKind == STATUS.REPAIR and RMS_FluidWorkshop.getDrawsStock(vehicle, workshopKind, serviceKind)
    if not needsStock and not isAsked then
        self.stockQuote = nil
        return {}
    end
    local quote, fluidText = self.stockQuote, getFluidText(requirements)
    if quote == nil or quote.serviceKind ~= serviceKind or quote.firstChoice ~= self.choice or quote.secondChoice ~= secondChoice then
        quote = { serviceKind = serviceKind, firstChoice = self.choice, secondChoice = secondChoice, fluidText = fluidText }
        self.stockQuote = quote
        self:requestStock()
    elseif quote.fluidText ~= fluidText then
        -- the last answer is kept until the next one
        quote.fluidText = fluidText
        self:requestStock()
    end
    return quote.shortages
end

---Applies a reply only to the order that asked for it, the latest it has received
-- @param integer requestId id of the stock check
-- @param table shortages liters missing by circuit
-- @param table requirements fluid requirements the server counted them on
function RMS_WorkshopInterventionsFrame:onStockQuote(requestId, shortages, requirements)
    local quote = self.stockQuote
    -- any answer about the open order counts, a later one never replaced by an earlier
    if quote == nil or requestId < quote.firstRequestId or requestId > quote.requestId or requestId <= (quote.answeredId or -1)
        or self.serviceKind ~= quote.serviceKind or self.state.isInWorkshop then
        return
    end
    quote.answeredId = requestId
    local changed = quote.shortages == nil or getFluidText(requirements) ~= getFluidText(quote.requirements)
    quote.requirements = requirements
    if not changed then
        for _, circuit in ipairs(RMS_Fluids.CIRCUIT_ORDER) do
            if quote.shortages[circuit] ~= shortages[circuit] then
                changed = true
                break
            end
        end
    end
    quote.shortages = shortages
    if changed then
        self:updateOrder()
        self.dialog:updateButtons()
    end
end

---Returns the lines of the quote of the open order, gathered by group
-- @param string? secondChoice second option
-- @param string? coverKey "warranty" or "lease"
-- @param table? requirements fluid requirements of the order
-- @return table groups label, price and lines of each group
function RMS_WorkshopInterventionsFrame:getQuote(secondChoice, coverKey, requirements)
    local vehicle, serviceKind, workshopKind = self.vehicle, self.serviceKind, self.workshopKind
    local shortages = self:getQuoteShortages(secondChoice, requirements or {})
    -- on a client, the fluids the server counted its shortages on
    local counted = self.stockQuote ~= nil and self.stockQuote.requirements or requirements
    local invoice = RMS_FluidWorkshop.getTransactionInvoice(vehicle, serviceKind, workshopKind, self.choice, secondChoice, self.readsCodes,
        counted)
    self.isStockPending = shortages == nil
    shortages = shortages or {}
    self.hasStockShortage = next(shortages) ~= nil
    local groups = self:getServiceQuote(serviceKind, self.choice, secondChoice, invoice, workshopKind, self.readsCodes)
    for _, group in ipairs(groups) do
        for index = #group.lines, 1, -1 do
            local circuit = group.lines[index].circuit
            if circuit ~= nil then
                group.isFluids = true
                if shortages[circuit] ~= nil then
                    local missingKey = circuit == "crankcaseOil" and RMS_Fluids.getNeedsLowAshOil(vehicle)
                        and "rms_fluid_stock_missing_low_ash" or "rms_fluid_stock_missing"
                    table.insert(group.lines, index + 1, { isAlert = true, label = string.format(g_i18n:getText(missingKey),
                        RMS_FluidWorkshop.formatLiters(shortages[circuit]) .. " " .. g_i18n:getText("unit_literShort")) })
                end
            end
        end
        if group.isFluids and not self.isStockPending and not self.hasStockShortage
            and (coverKey ~= nil or workshopKind ~= RealisticMechanicalSystems.WORKSHOP.DEALER) then
            table.insert(group.lines, { kind = "note", label = g_i18n:getText(coverKey ~= nil and COVER_TEXTS[coverKey].fluids
                or "rms_fluid_stock_required") })
        end
    end
    return groups
end

---Writes the recap: type, options, vehicle, price, time, quote
-- @param table recap texts and quote of the recap
function RMS_WorkshopInterventionsFrame:writeRecap(recap)
    self.recapType:setText(recap.type)
    self.recapOptions:setText(recap.options or "-")
    self.recapVehicle:setText(self.vehicle:getFullName())
    self.recapPriceLabel:setText(recap.priceLabel or g_i18n:getText("rms_order_price_text"))
    self.recapPrice:setText(recap.price or "-")
    for index, entry in ipairs(RECAP_FIGURES) do
        local figure = self.recapFigures[index]
        local label, value = figure:getDescendantByName("label"), figure:getDescendantByName("figure")
        label:setSize(figure.size[1], nil)
        label:setText(g_i18n:getText(entry.label))
        local unit = figure.size[1] / SHEET_WIDTH
        -- a pixel to spare: a box the width of its text shrinks it
        local labelWidth, gap = label:getTextWidth() + unit, SHEET_GAP * unit
        label:setSize(labelWidth, nil)
        value:setPosition(labelWidth + gap, nil)
        value:setSize(figure.size[1] - labelWidth - gap, nil)
        value:setText(recap[entry.field] or "-")
    end

    local rows, height = RMS_FluidWorkshop.getQuoteRows(recap.quote or {})
    self.quoteLines = rows
    local isEmpty = #rows == 0
    self.quoteList:setVisible(not isEmpty)
    self.quoteEmptyTitle:setVisible(isEmpty)
    self.quoteEmptyText:setVisible(isEmpty)
    self.quoteEmptyTitle:setText(g_i18n:getText(recap.isRefused and "rms_garage_quote_empty_title_refused" or "rms_garage_quote_empty_title"))
    self.quoteEmptyText:setText(g_i18n:getText(recap.isRefused and "rms_garage_quote_empty_text_refused" or "rms_garage_quote_empty_text"))
    self.quoteSliderBox:setVisible(height > QUOTE_LIST)
    RMS_Utils.reloadListTemplates(self.quoteList)
end

---
function RMS_WorkshopInterventionsFrame:getNumberOfItemsInSection()
    return #self.quoteLines
end

---
function RMS_WorkshopInterventionsFrame:getCellTypeForItemInSection(_list, _section, index)
    return RMS_FluidWorkshop.getQuoteCellType(self.quoteLines[index])
end

---
function RMS_WorkshopInterventionsFrame:populateCellForItemInSection(_list, _section, index, cell)
    RMS_FluidWorkshop.populateQuoteCell(cell, self.quoteLines[index], self.quoteUnitX, QUOTE_ROW_WIDTH)
end

---Tells whether a remap curve has the points of the one shown
-- @param table? previous curve shown, nil before the first
-- @param table curve curve of the offer
-- @return boolean isSame true when the points match
local function hasSameRemapCurve(previous, curve)
    if previous == nil or previous.peakRpm ~= curve.peakRpm or #previous.rpm ~= #curve.rpm then
        return false
    end
    for index, rpm in ipairs(curve.rpm) do
        if previous.rpm[index] ~= rpm or previous.stockHp[index] ~= curve.stockHp[index] or previous.remapHp[index] ~= curve.remapHp[index]
            or previous.stockTorque[index] ~= curve.stockTorque[index] or previous.remapTorque[index] ~= curve.remapTorque[index] then
            return false
        end
    end
    return true
end

---Writes the remap offer: figures, bench curves, notes and recap
function RMS_WorkshopInterventionsFrame:updateRemap()
    local vehicle, workshopKind, remap = self.vehicle, self.workshopKind, STATUS.REMAP
    local offer = RMS_EngineRemap.getOffer(vehicle, workshopKind)
    local isRestore = offer.option == RMS_EngineRemap.RESTORE
    local green, light = RMS_Utils.COLOR.HIGHLIGHT, RMS_Utils.COLOR.TEXT
    self.choice = offer.option
    self.remapOffer = offer
    local curve = RMS_EngineRemap.getCurve(vehicle, not isRestore and workshopKind or nil)
    if not hasSameRemapCurve(self.remapCurve, curve) then
        self.remapCurve = curve
    end

    local shownHp, otherHp, shownTorque, otherTorque = offer.remapHp, offer.stockHp, offer.remapTorque, offer.stockTorque
    if isRestore then
        shownHp, otherHp, shownTorque, otherTorque = otherHp, shownHp, otherTorque, shownTorque
    end
    local referenceFormat = g_i18n:getText(isRestore and "rms_remap_today_format" or "rms_remap_stock_format")
    local tiles = {
        { "rms_remap_max_power", formatPower(shownHp), string.format(referenceFormat, formatPower(otherHp)), isRestore and light or green },
        { "rms_remap_max_torque", formatTorque(shownTorque), string.format(referenceFormat, formatTorque(otherTorque)), isRestore and light or green }
    }
    if isRestore and offer.isDealer then
        table.insert(tiles, { "rms_garage_warranty_title", g_i18n:getText("rms_remap_warranty_lost"), "", RMS_Utils.COLOR.ALERT })
    elseif isRestore then
        local monthsLeft = math.max(offer.freeRestoreUntil - 1 - vehicle.age, 0)
        local period = (g_currentMission.environment.currentPeriod - 1 + monthsLeft) % 12 + 1
        table.insert(tiles, { "rms_remap_free_restore", string.format(g_i18n:getText("rms_remap_until_format"), g_i18n:formatPeriod(period, false)),
            string.format(g_i18n:getText("rms_remap_then_format"), g_i18n:formatMoney(offer.restorePrice, 0, true, false)), green })
    else
        table.insert(tiles, { "rms_remap_gain", string.format(g_i18n:getText("rms_remap_gain_format"), math.floor(offer.gain * 100 + 0.5)),
            -- the difference of the two figures shown, not their rounded difference
            "+" .. formatPower(MathUtil.round(offer.remapHp) - MathUtil.round(offer.stockHp)) .. " · +"
                .. formatTorque(MathUtil.round(offer.remapTorque) - MathUtil.round(offer.stockTorque)), light })
    end
    for index, tile in ipairs(self.remapTileElements) do
        local data = tiles[index]
        tile:getDescendantByName("label"):setText(g_i18n:getText(data[1]))
        local value = tile:getDescendantByName("value")
        value:setText(data[2])
        value:setTextColor(unpack(data[4]))
        tile:getDescendantByName("note"):setText(data[3])
    end

    local chartTitles = { [false] = { [false] = "rms_remap_curves_announced", [true] = "rms_remap_curves_measured" },
        [true] = { [false] = "rms_remap_curves_maker", [true] = "rms_remap_curves_dealer_measured" } }
    self.remapChartTitle:setText(g_i18n:getText(chartTitles[offer.isDealer][isRestore]))
    local notes = isRestore and { { "gui.storeAttribute_info", "rms_remap_note_restored" }, { "gui.storeAttribute_fuel", "rms_remap_note_same_fuel" } }
        or { { "gui.storeAttribute_fuel", "rms_remap_note_fuel" }, offer.isBeyondBlock and { "gui.storeAttribute_condition", "rms_remap_note_overload" }
            or { "gui.storeAttribute_info", offer.isDealer and "rms_remap_note_stock_kept_dealer" or "rms_remap_note_stock_kept" } }
    for index, note in ipairs(self.remapNoteElements) do
        note:getDescendantByName("icon"):setImageSlice(nil, notes[index][1])
        note:getDescendantByName("text"):setText(g_i18n:getText(notes[index][2]))
    end

    local price = RMS_FluidWorkshop.getTransactionPrice(vehicle, remap, workshopKind, offer.option, nil)
    local duration = vehicle:getWorkshopDuration(remap, offer.option, nil, workshopKind)
    local quote = self:getQuote(nil, nil)
    if isRestore and offer.warrantyVoided and offer.factoryTerm or not isRestore and offer.warrantyActive then
        table.insert(quote, getLostWarranty(vehicle, offer, isRestore))
    end
    self:writeRecap({
        type = isRestore and g_i18n:getText("rms_remap_restore") or RMS_Utils.formatServiceState(remap),
        options = RMS_Utils.formatServiceOption(vehicle, remap, offer.option, workshopKind),
        price = price == 0 and g_i18n:getText("rms_remap_free") or g_i18n:formatMoney(price, 0, true, false),
        duration = formatServiceDuration(remap, duration, RMS_Utils.formatShortDuration),
        finish = RMS_Utils.describeFinish(vehicle:getWorkshopFinishTime(remap, offer.option, nil, workshopKind)),
        quote = quote
    })
    self.startButton:setDisabled(not self.state.isOpen or offer.refusal ~= nil)
end

---Writes the axles, the jobs done on their tyres and the recap
function RMS_WorkshopInterventionsFrame:updateTyres()
    local vehicle, workshopKind, tyres = self.vehicle, self.workshopKind, STATUS.TYRES
    self.choices = RMS_TyreWorkshop.getChoices(vehicle)
    if RMS_Utils.getEnumKey(self.choices, self.choice) == nil then
        self.choice = RMS_TyreWorkshop.getDefaultChoice(vehicle)
    end
    if not RMS_TyreWorkshop.getIsJobUseful(vehicle, self.choice, self.secondChoice) then
        self.secondChoice = RMS_TyreWorkshop.getDefaultJob(vehicle, self.choice)
    end
    local job = self.secondChoice
    RMS_TyrePanel.writeOrder(self, vehicle, self.choice, job, function(choice, otherJob)
        return RMS_FluidWorkshop.getTransactionPrice(vehicle, tyres, workshopKind, choice, otherJob)
    end)
    local price = RMS_FluidWorkshop.getTransactionPrice(vehicle, tyres, workshopKind, self.choice, job)
    self:writeRecap({
        type = RMS_Utils.formatServiceState(tyres),
        options = self:getRecapOptions(job),
        price = g_i18n:formatMoney(price, 0, true, false),
        duration = formatServiceDuration(tyres, vehicle:getWorkshopDuration(tyres, self.choice, job, workshopKind), RMS_Utils.formatShortDuration),
        finish = RMS_Utils.describeFinish(vehicle:getWorkshopFinishTime(tyres, self.choice, job, workshopKind)),
        quote = self:getQuote(job, nil)
    })
    self.startButton:setDisabled(not self.state.isOpen)
    for _, buttons in ipairs({ self.tyreCards, { self.tyreAllButton }, self.tyreJobCards }) do
        for _, button in ipairs(buttons) do
            keepInPlaceOnFocus(button)
        end
    end
end

---
function RMS_WorkshopInterventionsFrame:onDrawTyreVehicle(element)
    RMS_TyrePanel.drawOrderVehicle(element, self.tyreView)
end

---Draws both sides of an axle
-- @param table element element of the drawing, in its card
function RMS_WorkshopInterventionsFrame:onDrawTyreSides(element)
    RMS_TyrePanel.drawOrderSides(element)
end

---Draws the stroke of a legend entry, dashed for torque
-- @param table element swatch element
function RMS_WorkshopInterventionsFrame:onDrawLegendSwatch(element)
    RMS_Chart.drawLegendSwatch(element, element.legendEntry)
end

---Returns the bottom and the step of a chart axis holding low to high in CHART_INTERVALS steps
-- @param float low lowest value
-- @param float high highest value
-- @param table steps steps to try, smallest first
-- @return float bottom bottom of the axis
-- @return float step step of the axis
local function getAxisScale(low, high, steps)
    for _, step in ipairs(steps) do
        local bottom = math.floor(low / step) * step
        if bottom + CHART_INTERVALS * step >= high then
            return bottom, step
        end
    end
    local step = steps[#steps]
    return math.floor(low / step) * step, step
end

---Draws a text of the chart
-- @param float x x (screen)
-- @param float y y (screen)
-- @param float size text size
-- @param string text text
-- @param table color rgba color
-- @param boolean isBold true for bold
-- @param integer alignment RenderText alignment
local function drawAxisText(x, y, size, text, color, isBold, alignment)
    setTextBold(isBold)
    setTextColor(color[1], color[2], color[3], color[4])
    setTextAlignment(alignment)
    renderText(x, y, size, text)
end

---Draws a text on a rounded pill centred on a point
-- @param float x centre x (screen)
-- @param float y centre y (screen)
-- @param string text text
-- @param float size text size
-- @param table background rgba color of the pill
-- @param table textColor rgba color of the text
local function drawPill(x, y, text, size, background, textColor)
    setTextBold(true)
    local width = getTextWidth(size, text) + size * 1.2 * g_screenHeight / g_screenWidth
    local height = size * CHART_PILL_HEIGHT_SCALE
    local radius = height * 0.5 * g_screenHeight / g_screenWidth
    drawFilledRect(x - width * 0.5 + radius, y - height * 0.5, width - 2 * radius, height, background[1], background[2], background[3], background[4])
    RMS_Chart.drawDisc(x - width * 0.5 + radius, y, height * g_screenHeight, background)
    RMS_Chart.drawDisc(x + width * 0.5 - radius, y, height * g_screenHeight, background)
    setTextColor(textColor[1], textColor[2], textColor[3], textColor[4])
    setTextAlignment(RenderText.ALIGN_CENTER)
    renderText(x, y, size, text)
end

---
function RMS_WorkshopInterventionsFrame:onDrawRemapChart()
    local curve, offer, area = self.remapCurve, self.remapOffer, self.remapChartArea
    local unitX, unitY = area.absSize[1] / CHART_WIDTH, area.absSize[2] / CHART_HEIGHT
    local left, top = area.absPosition[1], area.absPosition[2] + area.absSize[2]
    local px = function(value) return left + value * unitX end
    local py = function(value) return top - value * unitY end
    local pixel = unitY * g_screenHeight

    local rpms = curve.rpm
    local rpmLow = math.floor(rpms[1] / 50) * 50
    local rpmHigh = math.ceil(rpms[#rpms] / 50) * 50 + 50
    local _, rpmStep = getAxisScale(0, rpmHigh - rpmLow, RPM_STEPS)
    local powerBottom, powerStep = getAxisScale(math.min(unpack(curve.stockHp)), math.max(unpack(curve.remapHp)), POWER_STEPS)
    local torqueBottom, torqueStep = getAxisScale(math.min(unpack(curve.stockTorque)), math.max(unpack(curve.remapTorque)), TORQUE_STEPS)
    local plotHeight = PLOT_BOTTOM - PLOT_TOP
    local x = function(rpm) return px(PLOT_LEFT + (rpm - rpmLow) / (rpmHigh - rpmLow) * (PLOT_RIGHT - PLOT_LEFT)) end
    local yPower = function(hp) return py(PLOT_BOTTOM - (hp - powerBottom) / (CHART_INTERVALS * powerStep) * plotHeight) end
    local yTorque = function(nm) return py(PLOT_BOTTOM - (nm - torqueBottom) / (CHART_INTERVALS * torqueStep) * plotHeight) end

    for index = 0, CHART_INTERVALS do
        local y = py(PLOT_BOTTOM - index * plotHeight / CHART_INTERVALS)
        local color = index == 0 and CHART_AXIS or CHART_GRID
        drawFilledRect(px(PLOT_LEFT), y, px(PLOT_RIGHT) - px(PLOT_LEFT), 1 / g_screenHeight, color[1], color[2], color[3], color[4])
    end
    for rpm = math.ceil(rpmLow / 100) * 100, rpms[#rpms], 100 do
        drawFilledRect(x(rpm), py(PLOT_BOTTOM), 1 / g_screenWidth, py(PLOT_TOP) - py(PLOT_BOTTOM), CHART_GRID[1], CHART_GRID[2], CHART_GRID[3],
            CHART_GRID[4])
    end

    local bottom = area.absPosition[2]
    local width, height = area.absSize[1] * g_screenWidth, area.absSize[2] * g_screenHeight
    local drawing = self.remapDrawing
    if drawing == nil or drawing.curve ~= curve or drawing.width ~= width or drawing.height ~= height then
        RMS_Chart.deleteDrawing(drawing)
        -- points in screen pixels from the bottom left of the area
        local xs, stockPower, remapPower, stockTorque, remapTorque = {}, {}, {}, {}, {}
        for index, rpm in ipairs(rpms) do
            xs[index] = (x(rpm) - left) * g_screenWidth
            stockPower[index] = (yPower(curve.stockHp[index]) - bottom) * g_screenHeight
            remapPower[index] = (yPower(curve.remapHp[index]) - bottom) * g_screenHeight
            stockTorque[index] = (yTorque(curve.stockTorque[index]) - bottom) * g_screenHeight
            remapTorque[index] = (yTorque(curve.remapTorque[index]) - bottom) * g_screenHeight
        end
        drawing = RMS_Chart.newDrawing()
        RMS_Chart.addBand(drawing, xs, stockPower, remapPower, POWER_STOCK_WIDTH * pixel, POWER_REMAP_WIDTH * pixel, CHART_FILL)
        RMS_Chart.addStroke(drawing, xs, stockPower, POWER_STOCK_WIDTH * pixel, CHART_GREY)
        RMS_Chart.addStroke(drawing, xs, stockTorque, TORQUE_STOCK_WIDTH * pixel, CHART_GREY, CHART_DASH * pixel)
        RMS_Chart.addStroke(drawing, xs, remapPower, POWER_REMAP_WIDTH * pixel, RMS_Utils.COLOR.HIGHLIGHT)
        RMS_Chart.addStroke(drawing, xs, remapTorque, TORQUE_REMAP_WIDTH * pixel, RMS_Utils.COLOR.HIGHLIGHT, CHART_DASH * pixel)
        drawing.curve, drawing.width, drawing.height = curve, width, height
        self.remapDrawing = drawing
    end
    RMS_Chart.drawDrawing(drawing, left, bottom)

    local peakX = x(curve.peakRpm)
    local peakStock, peakRemap = yPower(offer.stockHp), yPower(offer.remapHp)
    RMS_Chart.drawDisc(peakX, peakStock, 9 * pixel, CHART_GREY)
    RMS_Chart.drawDisc(peakX, peakStock, 4.6 * pixel, CHART_BLOCK)
    RMS_Chart.drawDisc(peakX, peakRemap, 10 * pixel, RMS_Utils.COLOR.HIGHLIGHT)
    RMS_Chart.drawDisc(peakX, peakRemap, 5 * pixel, CHART_BLOCK)

    setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_MIDDLE)
    local textSize = 12 * unitY
    for index = 0, CHART_INTERVALS do
        local y = py(PLOT_BOTTOM - index * plotHeight / CHART_INTERVALS)
        local isTop = index == CHART_INTERVALS
        local power, torque = powerBottom + index * powerStep, torqueBottom + index * torqueStep
        drawAxisText(px(PLOT_LEFT - 8), y, textSize, isTop and formatPower(power) or g_i18n:formatNumber(power, 0),
            isTop and RMS_Utils.COLOR.TEXT or CHART_GREY, isTop, RenderText.ALIGN_RIGHT)
        drawAxisText(px(PLOT_RIGHT + 8), y, textSize, isTop and formatTorque(torque) or g_i18n:formatNumber(torque, 0),
            isTop and RMS_Utils.COLOR.TEXT or CHART_GREY, isTop, RenderText.ALIGN_LEFT)
    end
    local labelY = py(PLOT_BOTTOM + 17)
    for rpm = math.ceil(rpmLow / rpmStep) * rpmStep, rpmHigh - rpmStep * 0.75, rpmStep do
        drawAxisText(x(rpm), labelY, textSize, g_i18n:formatNumber(rpm, 0), CHART_GREY, false, RenderText.ALIGN_CENTER)
    end
    drawAxisText(px(PLOT_RIGHT), labelY, textSize, g_i18n:getText("unit_rpmShort"), RMS_Utils.COLOR.TEXT, true, RenderText.ALIGN_RIGHT)

    local pillSize = 13 * unitY
    local pillHeight, gap = pillSize * CHART_PILL_HEIGHT_SCALE, 4 * unitY
    local maxCenterY = self.remapLegend.absPosition[2] - gap - pillHeight * 0.5
    local remapOffset, stockOffset = 22 * unitY, 20 * unitY
    local remapY, stockY = peakRemap + remapOffset, peakStock + stockOffset
    if remapY > maxCenterY then
        remapY = peakRemap - remapOffset
    end
    if stockY > maxCenterY then
        stockY = peakStock - stockOffset
    end
    if math.abs(remapY - stockY) < pillHeight + gap then
        stockY = math.min(peakStock - stockOffset, remapY - pillHeight - gap)
    end
    drawPill(peakX, remapY, formatPower(offer.remapHp), pillSize, RMS_Utils.COLOR.HIGHLIGHT, RMS_Utils.COLOR.MAIN_DARK)
    drawPill(peakX, stockY, formatPower(offer.stockHp), pillSize, CHART_PILL_STOCK, RMS_Utils.COLOR.TEXT)

    setTextBold(false)
    setTextColor(1, 1, 1, 1)
    setTextAlignment(RenderText.ALIGN_LEFT)
    setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_BASELINE)
end

---Opens the intervention of a clicked choice
-- @param table button choice clicked
function RMS_WorkshopInterventionsFrame:onClickAction(button)
    self.dialog:selectService(ACTIONS[RMS_Utils.getEnumKey(self.actionButtons, button)].service)
end

---Picks the option of a clicked column
-- @param table button column clicked
function RMS_WorkshopInterventionsFrame:onClickColumn(button)
    self.choice = self.choices[button.templateIndex]
    if self.hasStockShortage then
        self.stockQuote = nil
    end
    self.dialog:refresh()
end

---Picks the axle of a clicked card
-- @param table button axle card clicked
function RMS_WorkshopInterventionsFrame:onClickTyreCard(button)
    self.choice = self.tyreChoices[button.templateIndex]
    self.dialog:refresh()
end

---Picks every axle
function RMS_WorkshopInterventionsFrame:onClickTyreAll()
    self.choice = RMS_TyreWorkshop.ALL
    self.dialog:refresh()
end

---
function RMS_WorkshopInterventionsFrame:onClickTyreJob(button)
    self.secondChoice = self.tyreJobs[button.templateIndex]
    self.dialog:refresh()
end

---
function RMS_WorkshopInterventionsFrame:onClickSystem(button)
    local clicked, names = self.systemValues[button.templateIndex], {}
    for _, name in ipairs(RMS_Utils.getOverhaulSystemNames(self.secondChoice)) do
        if name ~= clicked then
            table.insert(names, name)
        end
    end
    if #names == #RMS_Utils.getOverhaulSystemNames(self.secondChoice) then
        table.insert(names, clicked)
    end
    self.secondChoice = table.concat(names, ",")
    self.dialog:refresh()
end

---Picks a part quality
-- @param table button quality card clicked
function RMS_WorkshopInterventionsFrame:onClickQuality(button)
    self.secondChoice = RealisticMechanicalSystems.PART_QUALITIES_ORDER[button.templateIndex]
    self.dialog:refresh()
end

---Opens the color picker of a zone
-- @param table button color button of the zone
function RMS_WorkshopInterventionsFrame:onClickColor(button)
    local zone, vehicle = button.colorZone, self.vehicle
    local choices = RMS_Bodywork.getColorChoices(vehicle, zone, self.bodyworkColors)
    local customChoice = RMS_Bodywork.getCustomColorChoice(vehicle, zone, self.bodyworkColors)
    local selection = self.bodyworkColors[zone]
    local currentIndex = type(selection) == "table" and selection.index or selection
    if currentIndex == nil or currentIndex == 0 then
        currentIndex = vehicle.configurations[zone]
    end
    local colors, defaultIndex = {}, nil
    for position, choice in ipairs(choices) do
        colors[position] = choice.item
        if choice.index == currentIndex then
            defaultIndex = position
        end
    end
    local customColor
    if type(selection) == "table" then
        customColor = { selection.color[1], selection.color[2], selection.color[3], ColorPickerDialog.MATERIAL_GLOSSY }
    elseif customChoice ~= nil and currentIndex == customChoice.index then
        local data = vehicle.configurationData[zone]
        if data ~= nil and data[currentIndex] ~= nil and RMS_Bodywork.isValidColor(data[currentIndex].color) then
            local color = data[currentIndex].color
            customColor = { color[1], color[2], color[3], ColorPickerDialog.MATERIAL_GLOSSY }
        end
    end
    ColorPickerDialog.show(function(_, selectedIndex, _, customColorData)
        if self.vehicle == vehicle and self.serviceKind == STATUS.BODYWORK then
            self:onColorPicked(zone, choices, selectedIndex, customColorData)
        end
    end, self, nil, colors, defaultIndex, nil, customColor, customChoice ~= nil, false, true)
end

---Applies the color picked for a zone, and drops the ones it rules out
-- @param string zone color configuration
-- @param table choices colors offered for the zone
-- @param integer? selectedIndex color picked
-- @param table? customColorData custom color picked
function RMS_WorkshopInterventionsFrame:onColorPicked(zone, choices, selectedIndex, customColorData)
    local vehicle = self.vehicle
    if customColorData ~= nil then
        local customChoice = RMS_Bodywork.getCustomColorChoice(vehicle, zone, self.bodyworkColors)
        local color = customColorData.customColor
        if customChoice == nil or color == nil or not RMS_Bodywork.isValidColor(color) then
            return
        end
        self.bodyworkColors[zone] = { index = customChoice.index, color = { color[1], color[2], color[3] } }
    elseif choices[selectedIndex] ~= nil then
        self.bodyworkColors[zone] = choices[selectedIndex].index
    else
        return
    end
    for _, otherZone in ipairs(RMS_Bodywork.getColorZones(vehicle)) do
        local other = self.bodyworkColors[otherZone]
        if otherZone ~= zone and other ~= nil and other ~= 0 then
            local isStillOffered = false
            if type(other) == "table" then
                local customChoice = RMS_Bodywork.getCustomColorChoice(vehicle, otherZone, self.bodyworkColors)
                isStillOffered = customChoice ~= nil and customChoice.index == other.index
            else
                for _, choice in ipairs(RMS_Bodywork.getColorChoices(vehicle, otherZone, self.bodyworkColors)) do
                    isStillOffered = isStillOffered or choice.index == other
                end
            end
            if not isStillOffered then
                self.bodyworkColors[otherZone] = 0
            end
        end
    end
    self.dialog:refresh()
end

---Starts the order; a remap costing time or warranty is confirmed
function RMS_WorkshopInterventionsFrame:onClickStart()
    local vehicle = self.vehicle
    if self.serviceKind == STATUS.REMAP and self.choice == RMS_EngineRemap.REMAP then
        local sentences = {}
        if not RealisticMechanicalSystems.getIsServiceInstant(STATUS.REMAP) then
            local duration = vehicle:getWorkshopDuration(STATUS.REMAP, self.choice, nil, self.workshopKind)
            table.insert(sentences, string.format(g_i18n:getText("rms_remap_confirm_format"), vehicle:getFullName(), RMS_Utils.describeDuration(duration)))
        end
        if self.remapOffer.warrantyActive then
            table.insert(sentences, g_i18n:getText("rms_remap_confirm_warranty"))
        end
        if #sentences > 0 then
            YesNoDialog.show(self.onRemapConfirm, self, table.concat(sentences, "\n"), g_i18n:getText("rms_remap_confirm_title"), nil, nil,
                DialogElement.TYPE_WARNING)
            return
        end
    end
    self:startOrder()
end

---Starts the remap once the player confirmed it
-- @param boolean yes true when the player confirmed
function RMS_WorkshopInterventionsFrame:onRemapConfirm(yes)
    if yes then
        self:startOrder()
    end
end

---Sends the open order and leaves it
function RMS_WorkshopInterventionsFrame:startOrder()
    if RMS_WorkshopOrders.start(self.vehicle, self.workshopKind, self.serviceKind, self.choice, self:getOptionTwo(self.choice),
        self.dialog.sellingPoint) then
        self.serviceKind, self.stockQuote = nil, nil
        self.dialog:refresh()
    end
end

---Button the page puts in the bar: the start of the open order, none without any
-- @return string? text text of the button, nil for none
-- @return boolean isDisabled true when the order cannot start
function RMS_WorkshopInterventionsFrame:getAction()
    if not self.startButton:getIsVisibleNonRec() then
        return nil, true
    end
    return g_i18n:getText("rms_order_start_text"), self.startButton:getIsDisabled()
end

---
function RMS_WorkshopInterventionsFrame:onAction()
    self:onClickStart()
end

---Leaves the open order for the choice list
-- @return boolean isHandled true when an order was left
function RMS_WorkshopInterventionsFrame:goBack()
    if self.serviceKind == nil and self.refusedService == nil then
        return false
    end
    self.serviceKind, self.refusedService = nil, nil
    self.stockQuote = nil
    self.dialog:refresh()
    return true
end

---Columns of rows the focus moves over: the choices, the order, then the start button
-- @return table columns columns of rows of elements
function RMS_WorkshopInterventionsFrame:getFocusColumns()
    local actions = {}
    for _, button in ipairs(self.actionButtons) do
        table.insert(actions, { button })
    end
    local systemGauges = { {}, {} }
    for index, card in ipairs(self.systemCards) do
        table.insert(systemGauges[math.ceil(index / SYSTEMS_PER_ROW)], card)
    end
    local order = { self.tableColumns, systemGauges[1], systemGauges[2], self.qualityCards }
    for _, card in ipairs(self.tyreCards) do
        table.insert(order, { card })
    end
    table.insert(order, { self.tyreAllButton })
    table.insert(order, self.tyreJobCards)
    for _, row in pairs(self.colorRows) do
        table.insert(order, { row:getDescendantByName("button") })
    end
    return { actions, order, { { self.startButton } } }
end

---Element the focus enters the page on: the selected column, when the order shows one
-- @return table? element column, nil for none
function RMS_WorkshopInterventionsFrame:getFocusEntry()
    for index, column in ipairs(self.tableColumns) do
        if column:getIsVisible() and self.choices[index] == self.choice then
            return column
        end
    end
    return nil
end
