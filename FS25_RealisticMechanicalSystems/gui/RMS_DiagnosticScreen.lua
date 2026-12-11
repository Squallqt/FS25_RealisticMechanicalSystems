-- Copyright © 2026 Squallqt. All rights reserved.

---Screen of the diagnostic PC: connection, scan, measurement, maintenance data, symptom, actuation and controller maintenance pages
RMS_DiagnosticScreen = {}
RMS_DiagnosticScreen.PAGE = { CONNECTION = 1, SCAN = 2, MEASUREMENTS = 3, MAINTENANCE = 4, ECU_MAINTENANCE = 5, ACTUATION = 6, SYMPTOMS = 7 }

local RMS_DiagnosticScreen_mt = Class(RMS_DiagnosticScreen, MessageDialog)
local PAGE = RMS_DiagnosticScreen.PAGE

local REFRESH_MS = 250
local DETAIL_FIELDS = 6
local DETAIL_TAB = { FREEZE = 1, HELP = 2, TROUBLESHOOTING = 3 }
local FREEZE_LABELS = { "rms_diagnostic_freeze_date", "rms_diagnostic_freeze_time", "rms_diagnostic_freeze_service_hours",
    "rms_diagnostic_freeze_engine_speed", "rms_diagnostic_freeze_engine_load", "rms_diagnostic_spn_110", "rms_diagnostic_freeze_speed",
    "rms_diagnostic_spn_100", "rms_diagnostic_spn_9119" }
local REGENERATION_LABELS = { "rms_diagnostic_regeneration_progress", "rms_diagnostic_spn_524135", "rms_diagnostic_regeneration_ash",
    "rms_diagnostic_freeze_engine_speed", "rms_diagnostic_spn_110" }
local MACHINE_STATE_COLORS = { ok = "rms_diagColorGreenDark", plugged = "rms_diagColorGreenDark", moving = "rms_diagColorRed" }
local shownTexts = setmetatable({}, { __mode = "k" })

---Sets a text only when it changes; every setText lays it out again
-- @param table element text element
-- @param string text text
local function setText(element, text)
    if shownTexts[element] ~= text then
        shownTexts[element] = text
        element:setText(text)
    end
end

---Writes the values the controllers read, each in its unit
local FORMATS = {
    rpm = function(rpm) return string.format("%s %s", g_i18n:formatNumber(rpm, 0), g_i18n:getText("unit_rpmShort")) end,
    percent = function(percent) return string.format("%s %%", g_i18n:formatNumber(percent, 0)) end,
    temperature = function(temperature) return g_i18n:formatTemperature(temperature, 0) end,
    pressure = function(pressure) return string.format("%s %s", g_i18n:formatNumber(pressure / 100, 2), g_i18n:getText("rms_unit_bar")) end,
    speed = function(speed) return string.format("%s %s", g_i18n:formatNumber(g_i18n:getSpeed(speed), 0), g_i18n:getSpeedMeasuringUnit()) end,
    hours = function(hours) return RMS_Utils.formatHours(hours) end,
    voltage = function(voltage) return string.format("%s %s", g_i18n:formatNumber(voltage, 1), g_i18n:getText("rms_unit_volt")) end,
    level = function(isLow) return g_i18n:getText(isLow and "rms_inspection_status_low" or "rms_inspection_ok") end
}

---Returns a colour of the PC's palette, declared in its GUI profiles
-- @param string name name of the colour preset
-- @return table color red, green, blue and alpha
local function getPaletteColor(name)
    return GuiUtils.getColorArray(g_gui.presets[name])
end

---Create instance of RMS_DiagnosticScreen
-- @return table self instance of the screen
function RMS_DiagnosticScreen.new()
    return MessageDialog.new(nil, RMS_DiagnosticScreen_mt)
end

---Opens the PC of a trolley, on the scan page when it is plugged
-- @param table tool diagnostic trolley
function RMS_DiagnosticScreen.show(tool)
    local screen = RMS_DiagnosticScreen.INSTANCE
    screen.tool = tool
    screen.page = RMS_DiagnosticTool.getTarget(tool) ~= nil and PAGE.SCAN or PAGE.CONNECTION
    g_gui:showDialog("RMS_DiagnosticScreen")
end

---Returns the category, brand and name of a machine as a path
-- @param table vehicle vehicle
-- @return string path path of the machine
local function getMachinePath(vehicle)
    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    local parts = {}
    if storeItem ~= nil then
        local category = g_storeManager:getCategoryByName(storeItem.categoryName)
        if category ~= nil then
            table.insert(parts, utf8ToUpper(category.title))
        end
        local brand = g_brandManager:getBrandByIndex(storeItem.brandIndex)
        if brand ~= nil and brand.title ~= nil then
            table.insert(parts, utf8ToUpper(brand.title))
        end
    end
    table.insert(parts, vehicle:getName())
    return "> " .. table.concat(parts, "   > ")
end

---Returns the farm machines in reach of the trolley, nearest first
-- @param table tool diagnostic trolley
-- @return table machines vehicle, distance and reason of each machine
local function getMachines(tool)
    local target = RMS_DiagnosticTool.getTarget(tool)
    local machines = {}
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        local spec = vehicle.spec_RealisticMechanicalSystems
        if spec ~= nil and not spec.isExcludedVehicle and vehicle:getOwnerFarmId() == tool:getOwnerFarmId() then
            local distance = RMS_BatteryCharger.getDistanceToMachine(tool, vehicle)
            if distance <= RMS_BatteryCharger.MAX_DISTANCE then
                local reason = vehicle == target and "plugged" or RMS_DiagnosticTool.validate(tool, vehicle)
                if reason ~= "unavailable" and reason ~= "access" and reason ~= "distance" then
                    table.insert(machines, { vehicle = vehicle, distance = distance, reason = reason })
                end
            end
        end
    end
    table.sort(machines, function(a, b) return a.distance < b.distance end)
    return machines
end

---Returns the parameter and failure mode of a code, as a sentence
-- @param table entry fault entry of the code
-- @return string text sentence
local function getCodeText(entry)
    if entry.spn == nil then
        return g_i18n:getText("rms_diagnostic_uncoded")
    end
    return string.format("%s. %s.", RMS_DiagnosticTool.getSpnName(entry.spn), g_i18n:getText("rms_diagnostic_fmi_" .. entry.fmi))
end

---Returns the controller and code rows of the scan, and how many controllers answered
-- @param table tool diagnostic trolley
-- @param table target machine plugged into
-- @param table controllers controllers of the machine
-- @return table rows rows of the code list
-- @return integer answered number of controllers that answered
-- @return integer total number of controllers
local function getScanRows(tool, target, controllers)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local SCAN = RMS_DiagnosticTool.SCAN
    local rows = {}
    if spec.scanState ~= SCAN.RUNNING and spec.scanState ~= SCAN.DONE then
        return rows, 0, 0
    end
    local entries = {}
    for _, entry in ipairs(RMS_FaultMemory.getEntries(target)) do
        entries[entry.ecu] = entries[entry.ecu] or {}
        table.insert(entries[entry.ecu], entry)
    end
    for _, fault in ipairs(spec.scanFaults) do
        local entry = RMS_DiagnosticTool.getFaultEntry(target, fault.breakdownId, fault.isCritical)
        entry.isActive = true
        local ecu = entry.ecu or "DASHBOARD"
        entries[ecu] = entries[ecu] or {}
        table.insert(entries[ecu], entry)
    end
    local answered = spec.scanState == SCAN.DONE and #controllers
        or math.floor(RMS_DiagnosticTool.getScanProgress(tool) * #controllers)
    for index, ecu in ipairs(controllers) do
        local codes = index <= answered and entries[ecu] or {}
        local row = { ecu = ecu, codes = codes, isAnswered = index <= answered, isQuerying = index == answered + 1 }
        table.insert(rows, row)
        for _, entry in ipairs(codes) do
            row.hasActive = row.hasActive or entry.isActive
            row.hasStored = row.hasStored or entry.count ~= nil
            table.insert(rows, { entry = entry })
        end
    end
    return rows, answered, #controllers
end

---Returns a text that changes when the rows of a list change
-- @param table rows rows of a list
-- @return string signature signature of the rows
local function getRowsSignature(rows)
    local parts = {}
    for _, row in ipairs(rows) do
        table.insert(parts, row.entry ~= nil and (row.entry.breakdownId .. tostring(row.entry.fmi) .. tostring(row.entry.isActive) .. tostring(row.entry.count))
            or string.format("%s%d%s%s", row.ecu or row.vehicle and row.vehicle.id or "", row.codes and #row.codes or 0,
                tostring(row.isAnswered or row.reason), tostring(row.isQuerying or row.distanceText)))
    end
    return table.concat(parts, "|")
end

---Returns the detail fields of a code and the note under them
-- @param table target machine plugged into
-- @param table entry fault entry of the code
-- @param boolean isLicenceValid true while the licence runs
-- @param table? troubleshooting troubleshooting of the code
-- @return table fields label and value of each field
-- @return string? note note under the fields, nil for none
local function getDetailFields(target, entry, isLicenceValid, troubleshooting)
    local fields = {}
    local definition = RMS_Breakdowns.BreakdownRegistry[entry.breakdownId]
    if entry.spn == nil then
        table.insert(fields, { g_i18n:getText("rms_diagnostic_system_label"), g_i18n:getText(RMS_Utils.getSystemLabel(target, definition.system)) })
        return fields, g_i18n:getText("rms_diagnostic_note_uncoded")
    end
    table.insert(fields, { g_i18n:getText("rms_diagnostic_ecu_label"), g_i18n:getText("rms_diagnostic_ecu_" .. string.lower(entry.ecu)) })
    table.insert(fields, { string.format(g_i18n:getText("rms_diagnostic_spn_label"), entry.spn), RMS_DiagnosticTool.getSpnName(entry.spn) })
    table.insert(fields, { string.format(g_i18n:getText("rms_diagnostic_fmi_label"), entry.fmi), g_i18n:getText("rms_diagnostic_fmi_" .. entry.fmi) })
    if entry.breakdownId == RMS_AdBlue.FAULT_ID then
        return fields, g_i18n:getText("rms_diagnostic_note_adblue")
    end
    if not isLicenceValid then
        return fields, g_i18n:getText("rms_diagnostic_note_no_licence")
    end
    local hasParts = troubleshooting == nil or #troubleshooting.parts > 0
    local inspectionNote = hasParts and g_i18n:getText("rms_diagnostic_note_inspection") or nil
    if definition == nil then
        return fields, inspectionNote
    end
    local systemName = g_i18n:getText(RMS_Utils.getSystemLabel(target, definition.system))
    if not RealisticMechanicalSystems.getBreakdownNeedsDiagnosticTool(entry.breakdownId) then
        table.insert(fields, { g_i18n:getText("rms_diagnostic_system_label"), systemName })
        return fields, inspectionNote
    end
    local operation = RMS_Config.MAINTENANCE.REPAIR_OPERATIONS[entry.breakdownId]
    local hours = RealisticMechanicalSystems.getRepairLabourHours(target, entry.breakdownId, RealisticMechanicalSystems.REPAIR_TYPES.MEDIUM)
    table.insert(fields, { g_i18n:getText("rms_diagnostic_part_label"), g_i18n:getText(RMS_Utils.getBreakdownPartKey(target, definition)) })
    table.insert(fields, { g_i18n:getText("rms_diagnostic_repair_time_label"), RMS_Utils.formatDuration(hours) })
    table.insert(fields, { g_i18n:getText("rms_diagnostic_where_label"),
        g_i18n:getText(operation.category == "highVoltage" and "rms_diagnostic_where_high_voltage" or "rms_diagnostic_where_diagnostic") })
    return fields, nil
end

---Returns the values a controller froze when a code last became active, in the order of their labels
-- @param table freeze frozen data of the code
-- @return table values text of each value, the oil pressure and the pack temperature missing from a freeze without them
local function getFreezeValues(freeze)
    local date = { day = freeze.day, month = freeze.period, year = freeze.year }
    return {
        RMS_Utils.formatMaintenanceLogDate({ date = date }),
        string.format("%02d:%02d", math.floor(freeze.minute / 60), freeze.minute % 60),
        FORMATS.hours(freeze.hours),
        FORMATS.rpm(freeze.rpm),
        FORMATS.percent(freeze.load),
        FORMATS.temperature(freeze.coolant),
        FORMATS.speed(freeze.speed),
        freeze.oilPressure ~= nil and FORMATS.pressure(freeze.oilPressure) or nil,
        freeze.battery ~= nil and FORMATS.temperature(freeze.battery) or nil
    }
end

---Returns the lines of a troubleshooting, each step under its title
-- @param table troubleshooting troubleshooting of a code or a symptom
-- @return table rows title, or label and value, of each line
local function getTroubleshootingRows(troubleshooting)
    local rows, step = {}, 0
    ---Adds the title of a step that has lines
    -- @param string textKey l10n key of the title
    -- @param table lines lines of the step
    local function addTitle(textKey, lines)
        if #lines > 0 then
            step = step + 1
            table.insert(rows, { title = string.format(g_i18n:getText(textKey), step) })
        end
    end

    addTitle("rms_diagnostic_troubleshooting_check", troubleshooting.checks)
    for _, check in ipairs(troubleshooting.checks) do
        local value = g_i18n:getText(check.action)
        if check.value ~= nil then
            value = FORMATS[check.unit](check.value)
            if check.isFrozen then
                value = string.format("%s · %s", g_i18n:getText("rms_diagnostic_freeze"), value)
            end
        end
        table.insert(rows, { label = g_i18n:getText(check.label), value = value })
    end
    addTitle("rms_diagnostic_troubleshooting_test", troubleshooting.tests)
    for _, part in ipairs(troubleshooting.tests) do
        table.insert(rows, { label = g_i18n:getText(part.label),
            value = g_i18n:getText(part.isFound and "rms_diagnostic_troubleshooting_found" or "rms_diagnostic_menu_actuation"), isFound = part.isFound })
    end
    addTitle("rms_diagnostic_troubleshooting_inspect", troubleshooting.parts)
    local types = RealisticMechanicalSystems.INSPECTION_TYPES
    for _, part in ipairs(troubleshooting.parts) do
        local value = g_i18n:getText("rms_diagnostic_troubleshooting_found")
        if not part.isFound then
            value = string.format("%s · %s", g_i18n:getText("rms_spec_state_inspection"),
                g_i18n:getText(part.needsTool and types.STANDARD or types.VISUAL))
        end
        table.insert(rows, { label = g_i18n:getText(part.label), value = value, isFound = part.isFound })
    end
    return rows
end

---Writes the troubleshooting of the selected code
-- @param table troubleshooting troubleshooting of the code
function RMS_DiagnosticScreen:showTroubleshooting(troubleshooting)
    local rows = getTroubleshootingRows(troubleshooting)
    for index, element in ipairs(self.troubleshootingRows) do
        local row = rows[index]
        element:setVisible(row ~= nil)
        if row ~= nil then
            element:getDescendantByName("background"):setVisible(row.title ~= nil)
            setText(element:getDescendantByName("title"), row.title or "")
            setText(element:getDescendantByName("label"), row.label or "")
            local value = element:getDescendantByName("value")
            setText(value, row.value or "")
            value:setTextColor(unpack(getPaletteColor(row.isFound and "rms_diagColorRed" or "rms_diagColorTextGrey")))
        end
    end
    if #rows ~= self.troubleshootingCount then
        self.troubleshootingCount = #rows
        self.troubleshootingLayout:invalidateLayout()
    end
end

---Shows the frozen data, the help or the troubleshooting of the selected code beside the list
function RMS_DiagnosticScreen:updateDetail()
    local index = self.codeList.selectedIndex
    local row = self.rows[index]
    if row ~= nil and row.entry == nil then
        row = #row.codes > 0 and self.rows[index + 1] or nil
    end
    local entry = row ~= nil and row.entry or nil
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    self.detailPanel:setVisible(entry ~= nil and target ~= nil)
    if entry == nil or target == nil then
        return
    end
    self.detailIcon:setImageSlice(nil, entry.isActive and "rms_Diagnostic.faultActive" or "rms_Diagnostic.faultInactive")
    setText(self.detailCode, entry.spn ~= nil and string.format("SPN %d    FMI %d", entry.spn, entry.fmi)
        or g_i18n:getText("rms_diagnostic_uncoded_title"))
    setText(self.detailText, getCodeText(entry))
    local isLicenceValid = RMS_DiagnosticTool.getIsLicenceValid(self.tool)
    local troubleshooting = RMS_DiagnosticTool.getTroubleshooting(target, entry)
    local isTroubleshootingShown = isLicenceValid and troubleshooting ~= nil
    local tab = self.detailTab
    if tab == DETAIL_TAB.FREEZE and entry.freeze == nil or tab == DETAIL_TAB.TROUBLESHOOTING and not isTroubleshootingShown then
        tab = DETAIL_TAB.HELP
    end
    self.freezeTab:setVisible(entry.freeze ~= nil)
    self.freezeTab:setSelected(tab == DETAIL_TAB.FREEZE)
    self.helpTab:setSelected(tab == DETAIL_TAB.HELP)
    self.troubleshootingTab:setVisible(isTroubleshootingShown)
    self.troubleshootingTab:setSelected(tab == DETAIL_TAB.TROUBLESHOOTING)
    self.freezeLayout:setVisible(tab == DETAIL_TAB.FREEZE)
    self.helpLayout:setVisible(tab == DETAIL_TAB.HELP)
    self.troubleshootingLayout:setVisible(tab == DETAIL_TAB.TROUBLESHOOTING)
    if tab == DETAIL_TAB.FREEZE then
        local values = getFreezeValues(entry.freeze)
        local shown = 0
        for fieldIndex, fieldRow in ipairs(self.freezeFields) do
            fieldRow:setVisible(values[fieldIndex] ~= nil)
            if values[fieldIndex] ~= nil then
                shown = shown + 1
                fieldRow:getDescendantByName("background"):setVisible(shown % 2 == 0)
                setText(fieldRow:getDescendantByName("value"), values[fieldIndex])
            end
        end
        self.freezeLayout:invalidateLayout()
        self.detailNoteLine:setVisible(false)
        self.detailNote:setVisible(false)
        return
    end
    if tab == DETAIL_TAB.TROUBLESHOOTING then
        self:showTroubleshooting(troubleshooting)
        self.detailNoteLine:setVisible(false)
        self.detailNote:setVisible(false)
        return
    end
    local fields, note = getDetailFields(target, entry, isLicenceValid, troubleshooting)
    for fieldIndex, fieldRow in ipairs(self.detailFields) do
        local field = fields[fieldIndex]
        fieldRow:setVisible(field ~= nil)
        if field ~= nil then
            setText(fieldRow:getDescendantByName("label"), field[1])
            setText(fieldRow:getDescendantByName("value"), field[2])
        end
    end
    self.detailNoteLine:setVisible(note ~= nil)
    self.detailNote:setVisible(note ~= nil)
    setText(self.detailNote, note or "")
end

---Returns the voltage of a machine as the header of the PC writes it
-- @param table target machine plugged into
-- @return string text voltage
local function getVoltageText(target)
    return string.format(g_i18n:getText("rms_diagnostic_voltage"), g_i18n:formatNumber(target.spec_RealisticMechanicalSystems.systemVoltageV, 1))
end

---Returns why the controllers of a machine do not answer, as the header of the PC writes it
-- @param table target machine plugged into
-- @return string text reason
local function getPowerText(target)
    return g_i18n:getText(RMS_DiagnosticTool.getPowerFault(target) == "power" and "rms_battery_isolator_open" or "rms_diagnostic_no_current")
end

---Writes the scan page: state, voltage, codes and buttons
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshScanPage(target)
    local spec = self.tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local SCAN = RMS_DiagnosticTool.SCAN
    -- a finished scan or a cleared memory reads again the controllers that answer
    local memory = target.spec_RealisticMechanicalSystems.faultMemory
    if self.controllersTarget ~= target or self.controllersScanState ~= spec.scanState or self.controllersMemory ~= memory then
        self.controllersTarget, self.controllersScanState, self.controllersMemory = target, spec.scanState, memory
        self.controllers = RMS_DiagnosticTool.getControllers(target)
    end
    local isPowered = RMS_DiagnosticTool.getIsPowered(target)
    local rows, answered, total = {}, 0, 0
    if isPowered then
        rows, answered, total = getScanRows(self.tool, target, self.controllers)
    end
    local voltage = getVoltageText(target)
    if not isPowered then
        setText(self.headerText, getPowerText(target))
        setText(self.headerValue, voltage)
    elseif spec.scanState == SCAN.RUNNING then
        setText(self.headerText, string.format(g_i18n:getText("rms_diagnostic_scan_running"), answered, total))
        setText(self.headerValue, voltage)
    elseif spec.scanState == SCAN.DONE then
        setText(self.headerText, g_i18n:getText("rms_diagnostic_scan_done"))
        setText(self.headerValue, string.format(g_i18n:getText("rms_diagnostic_detected"), total, total) .. "      " .. voltage)
    else
        setText(self.headerText, g_i18n:getText(spec.scanState == SCAN.INTERRUPTED and "rms_diagnostic_scan_interrupted" or "rms_diagnostic_scan_idle"))
        setText(self.headerValue, voltage)
    end

    local signature = getRowsSignature(rows)
    if signature ~= self.rowsSignature then
        self.rowsSignature = signature
        self.rows = rows
        RMS_Utils.reloadListTemplates(self.codeList)
    end
    local hasRows = #rows > 0
    self.codeList:setVisible(hasRows)
    self.emptyIcon:setVisible(not hasRows)
    self.emptyText:setVisible(not hasRows)
    self.legendLine:setVisible(hasRows)
    self.legend:setVisible(hasRows)
    setText(self.scanButton, g_i18n:getText(spec.scanState == SCAN.NONE and "rms_diagnostic_scan_start" or "rms_diagnostic_scan_again"))
    self.scanButton:setVisible(spec.scanState ~= SCAN.RUNNING)
    self.scanButton:setDisabled(not isPowered)
    self.clearButton:setVisible(spec.scanState == SCAN.DONE and RMS_FaultMemory.hasEntries(target))
    self.clearButton:setDisabled(not isPowered)
    self:updateDetail()
end

---Returns the controllers of a machine that measure something live, in scan order
-- @param table target machine plugged into
-- @return table controllers controllers
local function getMeasuredControllers(target)
    local controllers = {}
    for _, ecu in ipairs(RMS_DiagnosticTool.getControllers(target)) do
        if #RMS_DiagnosticTool.getMeasurements(target, ecu) > 0 then
            table.insert(controllers, ecu)
        end
    end
    return controllers
end

---Writes the measurement page: the controllers and the live values of the selected one
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshMeasurementPage(target)
    local isPowered = RMS_DiagnosticTool.getIsPowered(target)
    setText(self.headerText, isPowered and g_i18n:getText("rms_diagnostic_measurements_hint") or getPowerText(target))
    setText(self.headerValue, getVoltageText(target))
    self.controllerList:setVisible(isPowered)
    self.controllerSlider:setVisible(isPowered)
    -- a hidden list keeps its selection, even past its last row
    if isPowered and self.measuredTarget ~= target then
        self.measuredTarget, self.measuredControllers = target, getMeasuredControllers(target)
        self.controllerList:reloadData()
    end
    local ecu = self.measuredControllers[self.controllerList.selectedIndex]
    self.measurementPanel:setVisible(isPowered and ecu ~= nil)
    if not isPowered or ecu == nil then
        return
    end
    setText(self.measurementTitle, g_i18n:getText("rms_diagnostic_ecu_" .. string.lower(ecu)))
    local measurements = RMS_DiagnosticTool.getMeasurements(target, ecu)
    for index, row in ipairs(self.measurementRows) do
        local measurement = measurements[index]
        row:setVisible(measurement ~= nil)
        if measurement ~= nil then
            row:getDescendantByName("background"):setVisible(index % 2 == 0)
            setText(row:getDescendantByName("label"), utf8ToUpper(measurement.name))
            setText(row:getDescendantByName("value"), FORMATS[measurement.unit](measurement.value))
        end
    end
    if #measurements ~= self.measurementCount then
        self.measurementCount = #measurements
        self.measurementLayout:invalidateLayout()
    end
end

---Returns the maintenance levels of a machine, each with what is left to the oils it is the first to change
-- @param table target machine plugged into
-- @param boolean isPowered true when the battery isolator is closed
-- @param table? schedule next service, nil without power
-- @return table rows level, name, deadline, overdue and recommended of each level
local function getMaintenanceRows(target, isPowered, schedule)
    local rows = {}
    for _, level in ipairs(target:getMaintenanceTypes()) do
        local reading = target:readMaintenanceLevel(level)
        local row = { level = level, name = RMS_Utils.formatMaintenanceLevel(target, level),
            isRecommended = schedule ~= nil and schedule.maintenanceType == level, isOverdue = false }
        if reading == nil then
            row.deadline = string.format(g_i18n:getText("rms_ws_levels_interval"), RMS_Utils.formatHours(target:getMaintenanceLevelInterval(level)))
        elseif isPowered then
            row.deadline, row.isOverdue = RMS_Utils.formatServiceDeadline(reading), reading.overdue
        else
            row.deadline = string.format(g_i18n:getText("rms_ws_levels_interval"), RMS_Utils.formatServiceDeadline(reading, true))
        end
        table.insert(rows, row)
    end
    return rows
end

---Returns the label and value of each thing a maintenance level does to a machine
-- @param table target machine plugged into
-- @param string level maintenance level
-- @return table fields label and value of each field
local function getMaintenanceFields(target, level)
    local reading = target:readMaintenanceLevel(level)
    local interval = reading ~= nil and RMS_Utils.formatServiceDeadline(reading, true)
        or RMS_Utils.formatHours(target:getMaintenanceLevelInterval(level))
    local fields = { { g_i18n:getText("rms_ingame_menu_header_interval"), interval } }
    for _, row in ipairs(RMS_WorkshopOrders.getMaintenanceRows(target)) do
        local value, kind = row.getCell(level)
        if row.circuit ~= nil and RMS_Fluids.getMaintenanceMode(level, row.circuit) == "replace" then
            value = string.format("%s · %s %s", value, RMS_FluidWorkshop.formatLiters(RMS_Fluids.getCapacity(target, row.circuit)),
                g_i18n:getText("unit_literShort"))
            if row.circuit == "engineOil" then
                value = string.format("%s · %s", value, table.concat(RMS_Fluids.getEngineOilGrades(target), " / "))
            end
        elseif row.detail ~= nil and kind > 0 then
            value = string.format("%s · %s", value, g_i18n:getText(row.detail))
        end
        table.insert(fields, { row.text or g_i18n:getText(row.name), value })
    end
    return fields
end

---Writes the maintenance data page: the levels of the machine and what the selected one does
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshMaintenancePage(target)
    local isPowered = RMS_DiagnosticTool.getIsPowered(target)
    local isLicenceValid = RMS_DiagnosticTool.getIsLicenceValid(self.tool)
    local schedule = isPowered and target:getServiceSchedule() or nil
    if not isLicenceValid then
        setText(self.headerText, g_i18n:getText("rms_diagnostic_licence_expired"))
    elseif schedule ~= nil then
        setText(self.headerText, g_i18n:getText("rms_ws_levels_recommended_for"))
    else
        setText(self.headerText, isPowered and g_i18n:getText("rms_diagnostic_menu_maintenance") or getPowerText(target))
    end
    local voltage = getVoltageText(target)
    setText(self.headerValue, isLicenceValid and schedule ~= nil and string.format("%s · %s      %s",
        RMS_Utils.formatMaintenanceLevel(target, schedule.maintenanceType), RMS_Utils.formatServiceDeadline(schedule), voltage) or voltage)
    self.maintenanceList:setVisible(isLicenceValid)
    self.maintenanceSlider:setVisible(isLicenceValid)
    if not isLicenceValid then
        self.maintenancePanel:setVisible(false)
        return
    end

    local rows = getMaintenanceRows(target, isPowered, schedule)
    local parts = {}
    for _, row in ipairs(rows) do
        table.insert(parts, string.format("%s%s%s%s", row.level, row.deadline, tostring(row.isOverdue), tostring(row.isRecommended)))
    end
    local signature = table.concat(parts, "|")
    local isNewTarget = self.maintenanceTarget ~= target
    if isNewTarget or signature ~= self.maintenanceSignature then
        self.maintenanceTarget, self.maintenanceSignature, self.maintenanceRows = target, signature, rows
        self.maintenanceList:reloadData()
        for index, row in ipairs(rows) do
            if isNewTarget and row.isRecommended then
                self.maintenanceList:setSelectedItem(1, index, false, true)
            end
        end
    end
    local selected = self.maintenanceRows[self.maintenanceList.selectedIndex]
    self.maintenancePanel:setVisible(selected ~= nil)
    if selected == nil then
        return
    end
    setText(self.maintenanceTitle, selected.name)
    local fields = getMaintenanceFields(target, selected.level)
    for index, fieldRow in ipairs(self.maintenanceFields) do
        local field = fields[index]
        fieldRow:setVisible(field ~= nil)
        if field ~= nil then
            fieldRow:getDescendantByName("background"):setVisible(index % 2 == 0)
            setText(fieldRow:getDescendantByName("label"), utf8ToUpper(field[1]))
            setText(fieldRow:getDescendantByName("value"), field[2])
        end
    end
    if #fields ~= self.maintenanceFieldCount then
        self.maintenanceFieldCount = #fields
        self.maintenanceLayout:invalidateLayout()
    end
    local note = g_i18n:getText("rms_ws_levels_every_level")
    if RMS_Fluids.getNeedsLowAshOil(target) then
        note = note .. "\n" .. string.format(g_i18n:getText("rms_diagnostic_maintenance_oil_grade"),
            table.concat(RMS_Fluids.getEngineOilGrades(target), " / "))
    end
    setText(self.maintenanceNote, note)
end

---Returns the values the engine controller shows during a regeneration of the particulate filter, in the order of their labels
-- @param table target machine plugged into
-- @return table values text of each value
local function getRegenerationValues(target)
    local spec = target.spec_RealisticMechanicalSystems
    return {
        FORMATS.percent(RMS_DiagnosticTool.getRegenerationProgress(target) * 100),
        FORMATS.percent(spec.fuelState.particulateFilterLevel * 100),
        FORMATS.percent(spec.fuelState.particulateFilterAsh * 100),
        FORMATS.rpm(RMS_DiagnosticTool.getEngineSpeed(target)),
        FORMATS.temperature(spec.engineTemperature)
    }
end

---Writes the controller maintenance page: the actions of the engine controller and the regeneration of the particulate filter
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshEcuMaintenancePage(target)
    local isPowered = RMS_DiagnosticTool.getIsPowered(target)
    local state = RMS_DiagnosticTool.getRegenerationState(target)
    setText(self.headerText, isPowered and g_i18n:getText("rms_diagnostic_regeneration_state_" .. state) or getPowerText(target))
    setText(self.headerValue, getVoltageText(target))
    self.actionList:setVisible(isPowered)
    self.actionSlider:setVisible(isPowered)
    self.regenerationPanel:setVisible(isPowered)
    self.regenerationStartButton:setVisible(isPowered)
    self.regenerationStopButton:setVisible(isPowered)
    if not isPowered then
        return
    end
    for index, value in ipairs(getRegenerationValues(target)) do
        setText(self.regenerationRows[index]:getDescendantByName("value"), value)
    end
    local steps = { g_i18n:getText("rms_diagnostic_regeneration_step_stop") }
    if RMS_DiagnosticTool.getHasGearbox(target) then
        table.insert(steps, g_i18n:getText("rms_diagnostic_regeneration_step_neutral"))
    end
    table.insert(steps, g_i18n:getText("rms_diagnostic_regeneration_step_engine"))
    table.insert(steps, string.format(g_i18n:getText("rms_diagnostic_regeneration_step_coolant"),
        g_i18n:formatTemperature(RMS_Config.EXHAUST.PARTICULATE_FILTER.FORCED_REGENERATION_COOLANT, 0)))
    for index, step in ipairs(steps) do
        steps[index] = string.format("%d. %s", index, step)
    end
    setText(self.regenerationSteps, table.concat(steps, "\n"))
    self.regenerationStartButton:setDisabled(state ~= "ready")
    self.regenerationStopButton:setDisabled(state ~= "running")
end

---Writes the actuation page: the components of the machine and the test of the selected one
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshActuationPage(target)
    local isPowered = RMS_DiagnosticTool.getIsPowered(target)
    setText(self.headerText, isPowered and g_i18n:getText("rms_diagnostic_actuation_hint") or getPowerText(target))
    setText(self.headerValue, getVoltageText(target))
    self.componentList:setVisible(isPowered)
    self.componentSlider:setVisible(isPowered)
    self.actuationPanel:setVisible(isPowered)
    self.deactivateButton:setVisible(isPowered)
    self.activateButton:setVisible(isPowered)
    local actuation = self.actuations[self.componentList.selectedIndex]
    if not isPowered or actuation == nil then
        return
    end
    local definition = actuation.definition
    local name = RMS_Utils.getBreakdownPartName(definition.breakdownId, target)
    setText(self.actuationTitle, name)
    local condition = definition.isEngineOff and "rms_diagnostic_actuation_condition_engine_off"
        or definition.isEngineOn and "rms_diagnostic_actuation_condition_engine_on" or "rms_diagnostic_actuation_condition_stopped"
    setText(self.actuationInstruction, g_i18n:getText("rms_diagnostic_actuation_instruction") .. "\n\n" .. g_i18n:getText(condition))
    local test = self.tool[RMS_DiagnosticTool.SPEC_TABLE_NAME].actuation
    local isTested = test ~= nil and test.index == actuation.index
    local labels = { name, g_i18n:getText("rms_diagnostic_actuation_test_state") }
    local states = { isTested and test.isOn, isTested }
    for index, row in ipairs(self.actuationRows) do
        setText(row:getDescendantByName("label"), utf8ToUpper(labels[index]))
        setText(row:getDescendantByName("value"), g_i18n:getText(states[index] and "rms_diagnostic_actuation_on" or "rms_diagnostic_actuation_off"))
    end
    self.deactivateButton:setDisabled(not isTested)
end

---Writes the symptom page: the symptoms of the machine and the troubleshooting of the selected one, read without power too
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshSymptomPage(target)
    local isLicenceValid = RMS_DiagnosticTool.getIsLicenceValid(self.tool)
    if not isLicenceValid then
        setText(self.headerText, g_i18n:getText("rms_diagnostic_licence_expired"))
    else
        setText(self.headerText, RMS_DiagnosticTool.getIsPowered(target) and g_i18n:getText("rms_diagnostic_symptoms_hint")
            or getPowerText(target))
    end
    setText(self.headerValue, getVoltageText(target))
    self.symptomList:setVisible(isLicenceValid)
    self.symptomSlider:setVisible(isLicenceValid)
    local symptom = self.symptoms[self.symptomList.selectedIndex]
    self.symptomPanel:setVisible(isLicenceValid and symptom ~= nil)
    if not isLicenceValid or symptom == nil then
        return
    end
    setText(self.symptomTitle, g_i18n:getText("rms_diagnostic_symptom_" .. symptom.definition.name))
    local rows = getTroubleshootingRows(RMS_DiagnosticTool.getSymptomTroubleshooting(target, symptom.definition))
    local parts = {}
    for _, row in ipairs(rows) do
        table.insert(parts, string.format("%s%s%s%s", row.title or "", row.label or "", row.value or "", tostring(row.isFound)))
    end
    local signature = table.concat(parts, "|")
    if signature ~= self.guideSignature or symptom.definition ~= self.guideSymptom then
        self.guideSignature, self.guideRows = signature, rows
        RMS_Utils.reloadListTemplates(self.guideList)
    end
    if symptom.definition ~= self.guideSymptom then
        self.guideSymptom = symptom.definition
        self.guideList:setSelectedItem(1, 1, false, true)
    end
end

---Writes the connection page: machines in reach and the reach
function RMS_DiagnosticScreen:refreshConnectionPage()
    local machines = getMachines(self.tool)
    for _, machine in ipairs(machines) do
        machine.distanceText = g_i18n:formatNumber(machine.distance, 1) .. " m"
    end
    local signature = getRowsSignature(machines)
    if signature ~= self.machinesSignature then
        local selected = self.machines[self.machineList.selectedIndex]
        self.machinesSignature = signature
        self.machines = machines
        self.machineList:reloadData()
        for index, machine in ipairs(machines) do
            if selected ~= nil and machine.vehicle == selected.vehicle then
                self.machineList:setSelectedItem(1, index, false, true)
            end
        end
    end
    self.machineList:setVisible(#machines > 0)
    self.machineEmptyText:setVisible(#machines == 0)
    setText(self.headerText, g_i18n:getText("rms_diagnostic_connection_hint"))
    setText(self.headerValue, string.format(g_i18n:getText("rms_diagnostic_reach"),
        g_i18n:formatNumber(RMS_BatteryCharger.MAX_DISTANCE, 0) .. " m"))
end

---Refreshes the whole screen from the trolley
function RMS_DiagnosticScreen:refresh()
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    if target == nil then
        self.page = PAGE.CONNECTION
    end
    local hasFilter = target ~= nil and target.spec_RealisticMechanicalSystems.hasParticulateFilter
    if self.page == PAGE.ECU_MAINTENANCE and not hasFilter then
        self.page = PAGE.SCAN
    end
    if self.listsTarget ~= target then
        self.listsTarget = target
        self.actuations = target ~= nil and RMS_DiagnosticTool.getActuations(target) or {}
        self.symptoms = target ~= nil and RMS_DiagnosticTool.getSymptoms(target) or {}
        self.componentList:reloadData()
        self.symptomList:reloadData()
    end
    local hasActuations = #self.actuations > 0
    if self.page == PAGE.ACTUATION and not hasActuations then
        self.page = PAGE.SCAN
    end
    local hasSymptoms = #self.symptoms > 0
    if self.page == PAGE.SYMPTOMS and not hasSymptoms then
        self.page = PAGE.SCAN
    end
    self.connectionPage:setVisible(self.page == PAGE.CONNECTION)
    self.scanPage:setVisible(self.page == PAGE.SCAN)
    self.measurementPage:setVisible(self.page == PAGE.MEASUREMENTS)
    self.maintenancePage:setVisible(self.page == PAGE.MAINTENANCE)
    self.ecuMaintenancePage:setVisible(self.page == PAGE.ECU_MAINTENANCE)
    self.actuationPage:setVisible(self.page == PAGE.ACTUATION)
    self.symptomPage:setVisible(self.page == PAGE.SYMPTOMS)
    self.menuConnectionButton:setSelected(self.page == PAGE.CONNECTION)
    self.menuScanButton:setSelected(self.page == PAGE.SCAN)
    self.menuScanButton:setDisabled(target == nil)
    self.menuMeasurementButton:setSelected(self.page == PAGE.MEASUREMENTS)
    self.menuMeasurementButton:setDisabled(target == nil)
    self.menuMaintenanceButton:setSelected(self.page == PAGE.MAINTENANCE)
    self.menuMaintenanceButton:setDisabled(target == nil)
    self.menuSymptomButton:setSelected(self.page == PAGE.SYMPTOMS)
    self.menuSymptomButton:setDisabled(not hasSymptoms)
    self.menuActuationButton:setVisible(hasActuations)
    self.menuActuationButton:setSelected(self.page == PAGE.ACTUATION)
    self.menuEcuMaintenanceButton:setVisible(hasFilter)
    self.menuEcuMaintenanceButton:setSelected(self.page == PAGE.ECU_MAINTENANCE)
    -- the controller maintenance takes the place of the actuation entry on a machine without components to switch
    self.menuEcuMaintenanceButton:setPosition(self.menuEcuMaintenanceButton.position[1],
        hasActuations and self.ecuMaintenanceMenuY or self.menuActuationButton.position[2])

    if target == nil or self.page == PAGE.CONNECTION then
        self:refreshConnectionPage()
    elseif self.page == PAGE.SCAN then
        self:refreshScanPage(target)
    elseif self.page == PAGE.MEASUREMENTS then
        self:refreshMeasurementPage(target)
    elseif self.page == PAGE.MAINTENANCE then
        self:refreshMaintenancePage(target)
    elseif self.page == PAGE.ECU_MAINTENANCE then
        self:refreshEcuMaintenancePage(target)
    elseif self.page == PAGE.SYMPTOMS then
        self:refreshSymptomPage(target)
    else
        self:refreshActuationPage(target)
    end

    local selected = self.machines[self.machineList.selectedIndex]
    local shown = target or self.page == PAGE.CONNECTION and selected ~= nil and selected.vehicle or nil
    setText(self.pathText, shown ~= nil and getMachinePath(shown) or "")
    setText(self.connectButton, g_i18n:getText(target ~= nil and "rms_diagnostic_disconnect" or "rms_diagnostic_connect"))
    self.connectButton:setDisabled(target == nil and (selected == nil or selected.reason ~= "ok"))

    local isLicenceValid = RMS_DiagnosticTool.getIsLicenceValid(self.tool)
    if isLicenceValid then
        local period, year = RMS_DiagnosticTool.getLicenceEnd(self.tool)
        setText(self.licenceText, string.format(g_i18n:getText("rms_diagnostic_licence_end"), g_i18n:formatPeriod(period), year))
    else
        setText(self.licenceText, g_i18n:getText("rms_diagnostic_licence_expired"))
    end
    self.renewButton:setVisible(not isLicenceValid)
    setText(self.renewButton, string.format(g_i18n:getText("rms_diagnostic_licence_renew"),
        g_i18n:formatMoney(RMS_DiagnosticTool.getLicencePrice(), 0, true, true)))
    local environment = g_currentMission.environment
    setText(self.timeText, string.format("%02d:%02d", environment.currentHour, environment.currentMinute))
    local focusKey = self.page .. tostring(isLicenceValid) .. tostring(self.codeList:getIsVisible()) .. tostring(self.helpTab:getIsVisible())
        .. tostring(self.freezeTab:getIsVisible()) .. tostring(self.troubleshootingTab:getIsVisible())
        .. tostring(self.controllerList:getIsVisible()) .. tostring(self.maintenanceList:getIsVisible())
        .. tostring(self.menuEcuMaintenanceButton:getIsVisible()) .. tostring(self.actionList:getIsVisible())
        .. tostring(self.menuActuationButton:getIsVisible()) .. tostring(self.componentList:getIsVisible())
        .. tostring(self.menuSymptomButton:getIsDisabled()) .. tostring(self.symptomList:getIsVisible())
    if focusKey ~= self.focusKey then
        self.focusKey = focusKey
        self:updateFocusLinks()
    end
end

---Links the focus over the menu, the page and the buttons
function RMS_DiagnosticScreen:updateFocusLinks()
    if self.dialogPanel:getIsVisible() then
        FocusManager:linkElements(self.dialogAcceptButton, FocusManager.RIGHT, self.dialogCancelButton)
        FocusManager:linkElements(self.dialogCancelButton, FocusManager.LEFT, self.dialogAcceptButton)
        return
    end
    local columns = { { { self.menuConnectionButton }, { self.menuScanButton }, { self.menuMeasurementButton }, { self.menuMaintenanceButton } } }
    if not self.menuSymptomButton:getIsDisabled() then
        table.insert(columns[1], { self.menuSymptomButton })
    end
    if self.menuActuationButton:getIsVisible() then
        table.insert(columns[1], { self.menuActuationButton })
    end
    if self.menuEcuMaintenanceButton:getIsVisible() then
        table.insert(columns[1], { self.menuEcuMaintenanceButton })
    end
    local list, fallback = self.machineList, self.menuConnectionButton
    if self.page == PAGE.CONNECTION then
        table.insert(columns, { { self.machineList } })
    elseif self.page == PAGE.SCAN then
        table.insert(columns, { { self.codeList } })
        table.insert(columns, { { self.freezeTab, self.helpTab, self.troubleshootingTab }, { self.scanButton, self.clearButton } })
        list, fallback = self.codeList, self.scanButton
    elseif self.page == PAGE.MEASUREMENTS then
        table.insert(columns, { { self.controllerList } })
        list, fallback = self.controllerList, self.menuMeasurementButton
    elseif self.page == PAGE.ECU_MAINTENANCE then
        table.insert(columns, { { self.actionList } })
        table.insert(columns, { { self.regenerationStartButton, self.regenerationStopButton } })
        list, fallback = self.actionList, self.menuEcuMaintenanceButton
    elseif self.page == PAGE.ACTUATION then
        table.insert(columns, { { self.componentList } })
        table.insert(columns, { { self.deactivateButton, self.activateButton } })
        list, fallback = self.componentList, self.menuActuationButton
    elseif self.page == PAGE.SYMPTOMS then
        table.insert(columns, { { self.symptomList } })
        table.insert(columns, { { self.guideList } })
        list, fallback = self.symptomList, self.menuSymptomButton
    else
        table.insert(columns, { { self.maintenanceList } })
        list, fallback = self.maintenanceList, self.menuMaintenanceButton
    end
    if self.renewButton:getIsVisible() then
        table.insert(columns, { { self.renewButton } })
    end
    self.focusEntry = RMS_Utils.linkFocusColumns(self.connectButton, columns, list:getIsVisible() and list or fallback)
    FocusManager:linkElements(self.connectButton, FocusManager.BOTTOM, self.focusEntry)
    RMS_Utils.keepFocusShown(self.focusEntry)
end

---Closes the screen once the trolley is gone, refreshes it on its interval
-- @param float dt time since the last frame (ms)
function RMS_DiagnosticScreen:update(dt)
    RMS_DiagnosticScreen:superClass().update(self, dt)
    if not RMS_BatteryCharger.getIsAlive(self.tool) then
        self:close()
        return
    end
    self.refreshTimer = self.refreshTimer - dt
    if self.refreshTimer <= 0 then
        self.refreshTimer = REFRESH_MS
        self:refresh()
    end
end

---Returns the number of rows of a list
-- @param table list machine, code, controller, maintenance, action, component, symptom or guide list
-- @param integer section section
-- @return integer count number of rows
function RMS_DiagnosticScreen:getNumberOfItemsInSection(list, section)
    if list == self.symptomList then
        return #self.symptoms
    elseif list == self.guideList then
        return #self.guideRows
    elseif list == self.machineList then
        return #self.machines
    elseif list == self.maintenanceList then
        return #self.maintenanceRows
    elseif list == self.actionList then
        return 1
    elseif list == self.componentList then
        return #self.actuations
    end
    return list == self.controllerList and #self.measuredControllers or #self.rows
end

---Template of a row of a list
-- @param table list machine, code, controller, maintenance, action, component, symptom or guide list
-- @param integer section section
-- @param integer index row
-- @return string cellType name of the template
function RMS_DiagnosticScreen:getCellTypeForItemInSection(list, section, index)
    if list == self.symptomList then
        return "symptomRow"
    elseif list == self.guideList then
        local row = self.guideRows[index]
        return row ~= nil and row.title ~= nil and "guideTitleRow" or "guideLineRow"
    elseif list == self.machineList then
        return "machineRow"
    elseif list == self.controllerList then
        return "controllerRow"
    elseif list == self.maintenanceList then
        return "maintenanceRow"
    elseif list == self.actionList then
        return "actionRow"
    elseif list == self.componentList then
        return "componentRow"
    end
    local row = self.rows[index]
    return row ~= nil and row.entry ~= nil and "codeRow" or "systemRow"
end

---
function RMS_DiagnosticScreen:populateCellForItemInSection(list, section, index, cell)
    if list == self.guideList then
        local row = self.guideRows[index]
        if row.title ~= nil then
            cell:getAttribute("guideTitle"):setText(row.title)
            return
        end
        cell:getAttribute("guideLabel"):setText(row.label)
        local value = cell:getAttribute("guideValue")
        value:setText(row.value)
        value:setTextColor(unpack(getPaletteColor(row.isFound and "rms_diagColorRed" or "rms_diagColorTextGrey")))
        return
    end
    -- a row covers the bottom edge of the row above, so each row draws its line at the top
    cell:getAttribute("rowLine"):setVisible(index > 1)
    cell:getAttribute("rowEndLine"):setVisible(index == self:getNumberOfItemsInSection(list, section))
    if list == self.machineList then
        local machine = self.machines[index]
        cell:getAttribute("machineName"):setText(machine.vehicle:getFullName())
        cell:getAttribute("machineDistance"):setText(machine.distanceText)
        local state = cell:getAttribute("machineState")
        state:setText(g_i18n:getText("rms_diagnostic_state_" .. machine.reason))
        state:setTextColor(unpack(getPaletteColor(MACHINE_STATE_COLORS[machine.reason] or "rms_diagColorTextGrey")))
        return
    end
    if list == self.actionList then
        cell:getAttribute("actionName"):setText(g_i18n:getText("rms_diagnostic_regeneration"))
        return
    end
    if list == self.symptomList then
        local symptom = self.symptoms[index]
        cell:getAttribute("symptomName"):setText(g_i18n:getText("rms_diagnostic_symptom_" .. symptom.definition.name))
        local ecu = cell:getAttribute("symptomEcu")
        ecu:setText(g_i18n:getText("rms_diagnostic_ecu_" .. string.lower(symptom.ecu)))
        ecu:setTextColor(unpack(getPaletteColor("rms_diagColorTextGrey")))
        return
    end
    if list == self.componentList then
        local actuation = self.actuations[index]
        cell:getAttribute("componentName"):setText(RMS_Utils.getBreakdownPartName(actuation.definition.breakdownId, self.listsTarget))
        local ecu = cell:getAttribute("componentEcu")
        ecu:setText(g_i18n:getText("rms_diagnostic_ecu_" .. string.lower(actuation.ecu)))
        ecu:setTextColor(unpack(getPaletteColor("rms_diagColorTextGrey")))
        return
    end
    if list == self.controllerList then
        cell:getAttribute("controllerName"):setText(g_i18n:getText("rms_diagnostic_ecu_" .. string.lower(self.measuredControllers[index])))
        return
    end
    if list == self.maintenanceList then
        local row = self.maintenanceRows[index]
        cell:getAttribute("maintenanceName"):setText(row.name)
        local badge = cell:getAttribute("maintenanceBadge")
        badge:setVisible(row.isRecommended)
        badge:setTextColor(unpack(getPaletteColor("rms_diagColorGreenDark")))
        local deadline = cell:getAttribute("maintenanceDeadline")
        deadline:setText(row.deadline)
        deadline:setTextColor(unpack(getPaletteColor(row.isOverdue and "rms_diagColorRed" or "rms_diagColorTextGrey")))
        return
    end
    local row = self.rows[index]
    local entry = row.entry
    if entry ~= nil then
        cell:getAttribute("codeIcon"):setImageSlice(nil, entry.isActive and "rms_Diagnostic.faultActive" or "rms_Diagnostic.faultInactive")
        cell:getAttribute("codeNumber"):setText(entry.spn ~= nil and string.format("%d.%02d", entry.spn, entry.fmi) or "")
        cell:getAttribute("codeCount"):setText(entry.count ~= nil and "x" .. entry.count or "")
        cell:getAttribute("codeText"):setText(getCodeText(entry))
        return
    end
    cell:getAttribute("systemName"):setText(g_i18n:getText("rms_diagnostic_ecu_" .. string.lower(row.ecu)))
    local hasCodes = #row.codes > 0
    local state = cell:getAttribute("systemState")
    state:setVisible(not hasCodes)
    state:setText(g_i18n:getText(row.isAnswered and "rms_diagnostic_no_fault"
        or row.isQuerying and "rms_diagnostic_querying" or "rms_diagnostic_waiting"))
    state:setTextColor(unpack(getPaletteColor(row.isAnswered and "rms_diagColorGreenDark" or "rms_diagColorTextGrey")))
    local warning = cell:getAttribute("systemWarning")
    warning:setVisible(hasCodes)
    warning:setImageSlice(nil, row.hasActive and "rms_Diagnostic.warning" or "rms_Diagnostic.warningInactive")
    cell:getAttribute("systemCount"):setVisible(hasCodes)
    cell:getAttribute("systemCount"):setText("x" .. #row.codes)
    local trash = cell:getAttribute("systemTrash")
    trash:setVisible(row.hasStored == true)
    trash.onClickCallback = function()
        self:askClear(row.ecu)
    end
end

---Shows the detail of the selected code, or refreshes the page of the other lists
-- @param table list list whose selection changed
-- @param integer section section
-- @param integer index row selected
function RMS_DiagnosticScreen:onListSelectionChanged(list, section, index)
    if list == self.codeList then
        self:updateDetail()
    else
        self.refreshTimer = 0
    end
end

---Refreshes the screen at once on a click on a machine
-- @param table list machine list
-- @param integer section section
-- @param integer index row clicked
function RMS_DiagnosticScreen:onClickMachine(list, section, index)
    self.refreshTimer = 0
end

---Plugs the PC into the selected machine, or unplugs it
function RMS_DiagnosticScreen:onClickConnect()
    local action = RMS_DiagnosticTool.ACTION
    if RMS_DiagnosticTool.getTarget(self.tool) ~= nil then
        RMS_DiagnosticRequestEvent.send(self.tool, nil, action.UNPLUG)
        return
    end
    local selected = self.machines[self.machineList.selectedIndex]
    if selected ~= nil and selected.reason == "ok" then
        RMS_DiagnosticRequestEvent.send(self.tool, selected.vehicle, action.PLUG)
        self.page = PAGE.SCAN
        self.refreshTimer = 0
    end
end

---Renews the expired licence of the software, at its yearly price
function RMS_DiagnosticScreen:onClickRenew()
    RMS_DiagnosticRequestEvent.send(self.tool, nil, RMS_DiagnosticTool.ACTION.RENEW)
end

---Starts a scan of the machine the PC is plugged into
function RMS_DiagnosticScreen:onClickScan()
    RMS_DiagnosticRequestEvent.send(self.tool, nil, RMS_DiagnosticTool.ACTION.SCAN)
end

---
function RMS_DiagnosticScreen:onClickFreezeTab()
    self.detailTab = DETAIL_TAB.FREEZE
    self:updateDetail()
end

---
function RMS_DiagnosticScreen:onClickHelpTab()
    self.detailTab = DETAIL_TAB.HELP
    self:updateDetail()
end

---
function RMS_DiagnosticScreen:onClickTroubleshootingTab()
    self.detailTab = DETAIL_TAB.TROUBLESHOOTING
    self:updateDetail()
end

---Shows the warning of the PC over the screen, with its answer buttons
-- @param string text text of the warning
-- @param string? ecu controller whose codes the warning clears, "" for all, nil for a plain message
function RMS_DiagnosticScreen:showDialog(text, ecu)
    self.dialogEcu = ecu
    setText(self.dialogText, text)
    self.dialogCancelButton:setVisible(ecu ~= nil)
    self.dialogButtons:invalidateLayout()
    self.dialogPanel:setVisible(true)
    self.focusKey = nil
    self:updateFocusLinks()
    FocusManager:setFocus(self.dialogAcceptButton)
end

---Asks before clearing the inactive codes of a controller, or of all
-- @param string? ecu controller, nil for all
function RMS_DiagnosticScreen:askClear(ecu)
    self:showDialog(g_i18n:getText(ecu ~= nil and "rms_diagnostic_clear_warning" or "rms_diagnostic_clear_warning_all"), ecu or "")
end

---Shows a reply of the PC in its warning
-- @param string text text of the reply
function RMS_DiagnosticScreen:showMessage(text)
    self:showDialog(text, nil)
end

---
function RMS_DiagnosticScreen:onClickClearAll()
    self:askClear(nil)
end

---
function RMS_DiagnosticScreen:onClickDialogAccept()
    if self.dialogEcu ~= nil then
        RMS_DiagnosticRequestEvent.send(self.tool, nil, RMS_DiagnosticTool.ACTION.CLEAR, self.dialogEcu ~= "" and self.dialogEcu or nil)
    end
    self:onClickDialogCancel()
end

---
function RMS_DiagnosticScreen:onClickDialogShade()
    -- a button without a click callback lets the clicks through to the screen under the warning
end

---
function RMS_DiagnosticScreen:onClickDialogCancel()
    self.dialogEcu = nil
    self.dialogPanel:setVisible(false)
    self.focusKey = nil
    self:updateFocusLinks()
    FocusManager:setFocus(self.focusEntry)
end

---Shows the connection page
function RMS_DiagnosticScreen:onClickConnectionPage()
    self.page = PAGE.CONNECTION
    self.refreshTimer = 0
end

---Shows the scan page
function RMS_DiagnosticScreen:onClickScanPage()
    self.page = PAGE.SCAN
    self.refreshTimer = 0
end

---Shows the measurement page
function RMS_DiagnosticScreen:onClickMeasurementPage()
    self.page = PAGE.MEASUREMENTS
    self.refreshTimer = 0
end

---Shows the maintenance data page
function RMS_DiagnosticScreen:onClickMaintenancePage()
    self.page = PAGE.MAINTENANCE
    self.refreshTimer = 0
end

---Shows the controller maintenance page
function RMS_DiagnosticScreen:onClickEcuMaintenancePage()
    self.page = PAGE.ECU_MAINTENANCE
    self.refreshTimer = 0
end

---Shows the symptom page
function RMS_DiagnosticScreen:onClickSymptomPage()
    self.page = PAGE.SYMPTOMS
    self.refreshTimer = 0
end

---Shows the actuation page
function RMS_DiagnosticScreen:onClickActuationPage()
    self.page = PAGE.ACTUATION
    self.refreshTimer = 0
end

---Sends the command that switches the selected component on or off
-- @param boolean isOn true to switch it on
function RMS_DiagnosticScreen:sendActuation(isOn)
    local actuation = self.actuations[self.componentList.selectedIndex]
    if actuation ~= nil then
        RMS_DiagnosticRequestEvent.send(self.tool, nil, isOn and RMS_DiagnosticTool.ACTION.ACTIVATE or RMS_DiagnosticTool.ACTION.DEACTIVATE,
            actuation.definition.id)
    end
end

---Switches the selected component on
function RMS_DiagnosticScreen:onClickActivate()
    self:sendActuation(true)
end

---Switches the selected component off
function RMS_DiagnosticScreen:onClickDeactivate()
    self:sendActuation(false)
end

---Starts the regeneration of the particulate filter of the plugged machine
function RMS_DiagnosticScreen:onClickStartRegeneration()
    RMS_DiagnosticRequestEvent.send(self.tool, nil, RMS_DiagnosticTool.ACTION.REGENERATE)
end

---Stops the regeneration of the particulate filter of the plugged machine
function RMS_DiagnosticScreen:onClickStopRegeneration()
    RMS_DiagnosticRequestEvent.send(self.tool, nil, RMS_DiagnosticTool.ACTION.STOP_REGENERATION)
end

---Closes the PC
function RMS_DiagnosticScreen:onClickBack()
    self:close()
end

---
function RMS_DiagnosticScreen:inputEvent(action, value, eventUsed)
    if action == InputAction.MENU_BACK then
        if self.dialogPanel:getIsVisible() then
            self:onClickDialogCancel()
        else
            self:close()
        end
        return true
    end
    return RMS_DiagnosticScreen:superClass().inputEvent(self, action, value, eventUsed)
end

---
function RMS_DiagnosticScreen:onCreate()
    self.machineList:setDataSource(self)
    self.machineList:setDelegate(self)
    self.codeList:setDataSource(self)
    self.codeList:setDelegate(self)
    self.controllerList:setDataSource(self)
    self.controllerList:setDelegate(self)
    self.maintenanceList:setDataSource(self)
    self.maintenanceList:setDelegate(self)
    self.actionList:setDataSource(self)
    self.actionList:setDelegate(self)
    self.componentList:setDataSource(self)
    self.componentList:setDelegate(self)
    self.symptomList:setDataSource(self)
    self.symptomList:setDelegate(self)
    self.guideList:setDataSource(self)
    self.guideList:setDelegate(self)
    self.actuationRows = RMS_Utils.cloneTemplate(self.actuationRowTemplate, 2)
    for index, row in ipairs(self.actuationRows) do
        row:getDescendantByName("background"):setVisible(index % 2 == 0)
    end
    self.ecuMaintenanceMenuY = self.menuEcuMaintenanceButton.position[2]
    self.regenerationRows = RMS_Utils.cloneTemplate(self.regenerationRowTemplate, #REGENERATION_LABELS)
    for index, row in ipairs(self.regenerationRows) do
        row:getDescendantByName("background"):setVisible(index % 2 == 0)
        row:getDescendantByName("label"):setText(utf8ToUpper(g_i18n:getText(REGENERATION_LABELS[index])))
    end
    self.maintenanceFields = RMS_Utils.cloneTemplate(self.maintenanceFieldTemplate, RMS_WorkshopOrders.getMaxMaintenanceRows() + 1)
    self.measurementRows = RMS_Utils.cloneTemplate(self.measurementRowTemplate, RMS_DiagnosticTool.getMaxMeasurements())
    self.detailFields = RMS_Utils.cloneTemplate(self.detailFieldTemplate, DETAIL_FIELDS)
    self.troubleshootingRows = RMS_Utils.cloneTemplate(self.troubleshootingRowTemplate, RMS_DiagnosticTool.getMaxTroubleshootingRows())
    self.detailTab = DETAIL_TAB.FREEZE
    self.freezeFields = RMS_Utils.cloneTemplate(self.freezeRowTemplate, #FREEZE_LABELS)
    for index, row in ipairs(self.freezeFields) do
        row:getDescendantByName("label"):setText(utf8ToUpper(g_i18n:getText(FREEZE_LABELS[index])))
    end
end

---
function RMS_DiagnosticScreen:onOpen()
    RMS_DiagnosticScreen:superClass().onOpen(self)
    self.machines, self.rows, self.measuredControllers, self.maintenanceRows = {}, {}, {}, {}
    self.machinesSignature, self.rowsSignature, self.maintenanceSignature = nil, nil, nil
    self.controllersTarget, self.measuredTarget, self.measurementCount, self.focusKey = nil, nil, nil, nil
    self.maintenanceTarget, self.maintenanceFieldCount, self.troubleshootingCount = nil, nil, nil
    self.listsTarget, self.actuations, self.symptoms = nil, {}, {}
    self.guideRows, self.guideSignature, self.guideSymptom = {}, nil, nil
    self.dialogEcu = nil
    self.dialogPanel:setVisible(false)
    self.actionList:reloadData()
    self.componentList:reloadData()
    self.symptomList:reloadData()
    self.guideList:reloadData()
    self.refreshTimer = REFRESH_MS
    self:refresh()
    FocusManager:setFocus(self.focusEntry)
end

---Blurs the game behind the PC
-- @return float x left of the area (screen)
-- @return float y bottom of the area (screen)
-- @return float width width of the area (screen)
-- @return float height height of the area (screen)
function RMS_DiagnosticScreen:getBlurArea()
    return 0, 0, 1, 1
end
