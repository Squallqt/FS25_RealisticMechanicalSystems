-- Copyright © 2026 Squallqt. All rights reserved.

---Screen of the diagnostic PC of a trolley
RMS_DiagnosticScreen = {}
RMS_DiagnosticScreen.PAGE = { HOME = 1, BROWSER = 2, SYSTEMS = 3, SCAN = 4, FUNCTIONS = 5, CODES = 6, MEASUREMENTS = 7, ACTUATION = 8,
    ECU_MAINTENANCE = 9, MAINTENANCE = 10, SYMPTOMS = 11, REPORT = 12, VEHICLE_DATA = 13, SPECIAL = 14 }

local RMS_DiagnosticScreen_mt = Class(RMS_DiagnosticScreen, MessageDialog)
local PAGE = RMS_DiagnosticScreen.PAGE

local REFRESH_MS = 250
local PLUG_SYNC_MS = 2000
local DETAIL_FIELDS = 6
local TILE_COLUMNS = 3
local DETAIL_TAB = { FREEZE = 1, HELP = 2, TROUBLESHOOTING = 3 }
local DATA_TAB = { TECHNICAL = 1, REPAIR = 2 }
local FREEZE_LABELS = { "rms_diagnostic_freeze_date", "rms_diagnostic_freeze_time", "rms_diagnostic_freeze_service_hours",
    "rms_diagnostic_freeze_engine_speed", "rms_diagnostic_freeze_engine_load", "rms_diagnostic_spn_110", "rms_diagnostic_freeze_speed",
    "rms_diagnostic_spn_100", "rms_diagnostic_spn_9119" }
local REGENERATION_LABELS = { "rms_diagnostic_regeneration_progress", "rms_diagnostic_spn_524135", "rms_diagnostic_regeneration_ash",
    "rms_diagnostic_freeze_engine_speed", "rms_diagnostic_spn_110", "rms_diagnostic_gear_position", "rms_diagnostic_freeze_speed" }
local MACHINE_STATE_COLORS = { ok = "rms_diagColorGreenDark", plugged = "rms_diagColorGreenDark", moving = "rms_diagColorRed" }
local CATEGORIES = { "tractor", "harvest", "implement" }
local MAIN_SYSTEMS = { ENGINE = true, TRANSMISSION = true, BRAKES = true, TRACTOR = true, INVERTER = true, TRACTION_BATTERY = true }
local MEASUREMENT_GROUPS = { pressure = "pressure", temperature = "temperature", rpm = "angular", voltage = "voltage", percent = "percent",
    level = "level", speed = "speed", hours = "time" }
local GROUP_ORDER = { "pressure", "temperature", "angular", "voltage", "percent", "level", "speed", "time" }
local TARGET_PAGES = { [PAGE.SCAN] = true, [PAGE.FUNCTIONS] = true, [PAGE.CODES] = true, [PAGE.MEASUREMENTS] = true, [PAGE.ACTUATION] = true,
    [PAGE.ECU_MAINTENANCE] = true, [PAGE.MAINTENANCE] = true, [PAGE.SYMPTOMS] = true, [PAGE.REPORT] = true, [PAGE.VEHICLE_DATA] = true }
local MENU_PAGES = { [PAGE.MAINTENANCE] = true, [PAGE.SYMPTOMS] = true, [PAGE.REPORT] = true, [PAGE.VEHICLE_DATA] = true }
local FUNCTION_TILES = { { "tileReadButton", "rms_diagnostic_tile_read" }, { "tileClearButton", "rms_diagnostic_tile_clear" },
    { "tileMeasurementButton", "rms_diagnostic_menu_measurements" }, { "tileActuationButton", "rms_diagnostic_menu_actuation" },
    { "tileMaintenanceButton", "rms_diagnostic_menu_ecu_maintenance" } }
local FOLDED_LETTERS = "àa áa âa ãa äa åa æae çc èe ée êe ëe ìi íi îi ïi ñn òo óo ôo õo öo øo ùu úu ûu üu ýy ÿy œoe ßss ąa ćc ęe łl ńn śs źz żz "
    .. "čc ďd ěe ňn řr šs ťt ůu žz ğg ıi şs őo űu ăa țt șs ţt ёе ảa ạa ằa ắa ẳa ẵa ặa ầa ấa ẩa ẫa ậa đd ẻe ẽe ẹe ềe ếe ểe ễe ệe ỉi ĩi ịi "
    .. "ỏo ọo ồo ốo ổo ỗo ộo ơo ờo ớo ởo ỡo ợo ủu ũu ụu ưu ừu ứu ửu ữu ựu ỳy ỷy ỹy"
local FOLDED = {}
for letter, plain in string.gmatch(FOLDED_LETTERS, "([\194-\244][\128-\191]+)(%S+)") do
    FOLDED[letter] = plain
end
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
    rpm = function(rpm) return string.format("%s %s", g_i18n:formatNumber(rpm, 0), g_i18n:getText("rms_unit_rpm")) end,
    percent = function(percent) return string.format("%s %%", g_i18n:formatNumber(percent, 0)) end,
    temperature = function(temperature)
        return string.format("%s %s", g_i18n:formatNumber(g_i18n:getTemperature(temperature), 0), g_i18n:getTemperatureUnit())
    end,
    pressure = function(pressure) return string.format("%s %s", g_i18n:formatNumber(pressure / 100, 2), g_i18n:getText("rms_unit_bar")) end,
    speed = function(speed) return string.format("%s %s", g_i18n:formatNumber(g_i18n:getSpeed(speed), 0), g_i18n:getSpeedMeasuringUnit()) end,
    hours = function(hours) return RMS_Utils.formatHours(hours) end,
    voltage = function(voltage) return string.format("%s %s", g_i18n:formatNumber(voltage, 1), g_i18n:getText("rms_unit_volt")) end,
    level = function(isLow) return g_i18n:getText(isLow and "rms_footcheck_status_low" or "rms_footcheck_ok") end
}

---Returns a text in lower case without its accents, as the search of the PC compares it
-- @param string text text
-- @return string folded folded text
local function foldText(text)
    return (string.gsub(utf8ToLower(text), "[\194-\244][\128-\191]+", FOLDED))
end

---Scrolls a column of the PC one height up or down, its selection kept
-- @param table list list of the column
-- @param integer direction -1 up, 1 down
local function scrollColumn(list, direction)
    list:smoothScrollTo(list.viewOffset + direction * list.absSize[list.lengthAxis])
end

---Greys the arrows of a column that cannot scroll their way
-- @param table list list of the column
-- @param table upButton arrow up
-- @param table downButton arrow down
local function updateColumnArrows(list, upButton, downButton)
    upButton:setDisabled(list.viewOffset <= 0)
    downButton:setDisabled(list.viewOffset >= list.contentSize - list.absSize[list.lengthAxis])
end

---Returns a colour of the PC's palette, declared in its GUI profiles
-- @param string name name of the colour preset
-- @return table color red, green, blue and alpha
local function getPaletteColor(name)
    return GuiUtils.getColorArray(g_gui.presets[name])
end

---Returns the name the PC gives a controller
-- @param string ecu controller
-- @return string name name of the controller
local function getEcuName(ecu)
    return g_i18n:getText("rms_diagnostic_ecu_" .. string.lower(ecu))
end

---Create instance of RMS_DiagnosticScreen
-- @return table self instance of the screen
function RMS_DiagnosticScreen.new()
    return MessageDialog.new(nil, RMS_DiagnosticScreen_mt)
end

---Opens the PC of a trolley, on the page it was left or on the scan it was closed during
-- @param table tool diagnostic trolley
function RMS_DiagnosticScreen.show(tool)
    local screen = RMS_DiagnosticScreen.INSTANCE
    screen.tool = tool
    local target = RMS_DiagnosticTool.getTarget(tool)
    local state, scanTarget = screen.minimized[tool], screen.closedOnScan[tool]
    screen.minimized[tool], screen.closedOnScan[tool] = nil, nil
    screen.restored = state ~= nil and state.target == target and state or nil
    screen.page = target ~= nil and scanTarget == target and PAGE.SCAN or PAGE.HOME
    screen.browsedVehicle = target
    screen.ecu = nil
    g_gui:showDialog("RMS_DiagnosticScreen")
end

---Returns the store item of a machine
-- @param table vehicle vehicle
-- @return table? storeItem store item
local function getStoreItem(vehicle)
    return g_storeManager:getItemByXMLFilename(vehicle.configFileName)
end

---Returns the family of machines the PC files a machine under
-- @param table vehicle vehicle
-- @return string category "tractor", "harvest" or "implement"
local function getCategory(vehicle)
    local categoryName = RMS_Drivetrain.getMainCategory(vehicle)
    if RMS_Fluids.TRACTOR_CATEGORIES[categoryName] then
        return "tractor"
    end
    local profile = RMS_Fluids.CATEGORY_PROFILES[categoryName]
    return profile ~= nil and string.find(profile, "HARVESTER", 1, true) ~= nil and "harvest" or "implement"
end

---Returns the brand of a machine as the PC writes it
-- @param table vehicle vehicle
-- @return string brand brand title in capitals
local function getBrandTitle(vehicle)
    local storeItem = getStoreItem(vehicle)
    local brand = storeItem ~= nil and g_brandManager:getBrandByIndex(storeItem.brandIndex) or nil
    return brand ~= nil and brand.title ~= nil and utf8ToUpper(brand.title) or ""
end

---Returns the path of the navigation bar
-- @param string? category family of machines
-- @param table? vehicle machine
-- @param string? ecu controller
-- @return string path path
local function getPath(category, vehicle, ecu)
    local parts = {}
    if category ~= nil then
        table.insert(parts, utf8ToUpper(g_i18n:getText("rms_diagnostic_category_" .. category)))
    end
    if vehicle ~= nil then
        table.insert(parts, getBrandTitle(vehicle))
        table.insert(parts, vehicle:getName())
    end
    if ecu ~= nil then
        table.insert(parts, getEcuName(ecu))
    end
    return #parts > 0 and "> " .. table.concat(parts, "   > ") or ""
end

---Returns the farm machines in reach of the trolley, nearest first
-- @param table tool diagnostic trolley
-- @return table machines vehicle, distance and reason of each machine
local function getMachines(tool)
    local target = RMS_DiagnosticTool.getTarget(tool)
    local machines = {}
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        local spec = vehicle.spec_RealisticMechanicalSystems
        if spec ~= nil and not spec.isUntracked and vehicle:getOwnerFarmId() == tool:getOwnerFarmId() then
            local distance = RMS_BatteryCharger.getDistanceToMachine(tool, vehicle)
            if distance <= RMS_BatteryCharger.MAX_DISTANCE then
                local reason = vehicle == target and "plugged" or RMS_DiagnosticTool.validate(tool, vehicle)
                if reason ~= "unavailable" and reason ~= "access" and reason ~= "distance" then
                    table.insert(machines, { vehicle = vehicle, distance = distance, reason = reason, category = getCategory(vehicle),
                        brand = getBrandTitle(vehicle) })
                end
            end
        end
    end
    table.sort(machines, function(a, b) return a.distance < b.distance end)
    return machines
end

---Returns the scans and clearings in the record of a machine, the newest first
-- @param table target machine plugged into
-- @return table entries log entries
local function getReportEntries(target)
    local log = target.spec_RealisticMechanicalSystems.serviceRecords
    local entries = {}
    for index = #log, 1, -1 do
        local entry = log[index]
        if entry.type == RealisticMechanicalSystems.LOG_DIAGNOSTIC_READING or entry.type == RealisticMechanicalSystems.LOG_DIAGNOSTIC_CLEAR then
            table.insert(entries, entry)
        end
    end
    return entries
end

---Tells whether a controller of a machine regenerates its particulate filter at the PC
-- @param table vehicle machine
-- @param string ecu controller
-- @return boolean hasRegeneration true when it does
local function getHasRegeneration(vehicle, ecu)
    return ecu == "ENGINE" and vehicle.spec_RealisticMechanicalSystems.hasParticulateFilter == true
end

---Returns the special functions of a machine, controller by controller
-- @param table vehicle machine
-- @return table functions controller, name, icon and component of each function, no component for the regeneration
local function getSpecialFunctions(vehicle)
    local actuations = RMS_DiagnosticTool.getActuations(vehicle)
    local functions = {}
    for _, ecu in ipairs(RMS_DiagnosticTool.getControllers(vehicle)) do
        local prefix = getEcuName(ecu) .. " - "
        for _, actuation in ipairs(actuations) do
            if actuation.ecu == ecu then
                table.insert(functions, { ecu = ecu, actuation = actuation, icon = "rms_Diagnostic.monitor",
                    name = prefix .. g_i18n:getText("rms_diagnostic_menu_actuation") .. " - "
                        .. RMS_Utils.getBreakdownPartName(actuation.definition.faultId, vehicle) })
            end
        end
        if getHasRegeneration(vehicle, ecu) then
            table.insert(functions, { ecu = ecu, icon = "rms_Diagnostic.oilCan",
                name = prefix .. g_i18n:getText("rms_diagnostic_menu_ecu_maintenance") .. " - " .. g_i18n:getText("rms_diagnostic_regeneration") })
        end
    end
    return functions
end

---Returns the engine oil grades of a machine, the thicker ones first with the temperature they ask for
-- @param table vehicle machine
-- @return string text grades
local function getEngineOilGradeText(vehicle)
    local thick, thin = {}, {}
    for _, grade in ipairs(RMS_Fluids.getEngineOilGrades(vehicle)) do
        if tonumber(string.match(grade, "^(%d+)W")) >= RMS_Config.FLUIDS.REFERENCE_WINTER_GRADE then
            table.insert(thick, string.format(g_i18n:getText("rms_diagnostic_data_viscosity_cold"), grade))
        else
            table.insert(thin, grade)
        end
    end
    for _, grade in ipairs(thin) do
        table.insert(thick, grade)
    end
    return table.concat(thick, " / ")
end

---Returns the fluids of a machine with their capacity, grades and suited products
-- @param table vehicle machine
-- @return table types name and label and value rows of each fluid
local function getTechnicalTypes(vehicle)
    local productKeys = {}
    for productKey in pairs(RMS_Fluids.PRODUCTS) do
        table.insert(productKeys, productKey)
    end
    table.sort(productKeys)
    local circuits = RMS_Fluids.getSumpCircuits(vehicle)
    table.insert(circuits, "adBlue")
    local types = {}
    for _, circuit in ipairs(circuits) do
        local capacity = RMS_Fluids.getCapacity(vehicle, circuit)
        if capacity > 0 then
            local rows = { { g_i18n:getText("rms_diagnostic_data_capacity"),
                RMS_FluidWorkshop.formatLiters(capacity) .. " " .. g_i18n:getText("unit_literShort") } }
            if circuit == "crankcaseOil" then
                table.insert(rows, { g_i18n:getText("rms_diagnostic_data_viscosity"), getEngineOilGradeText(vehicle) })
                if RMS_Fluids.getNeedsLowAshOil(vehicle) then
                    table.insert(rows, { g_i18n:getText("rms_diagnostic_data_quality"), g_i18n:getText("rms_diagnostic_data_low_ash") })
                end
            end
            for _, productKey in ipairs(productKeys) do
                if RMS_Fluids.getIsProductCompatible(productKey, circuit) and RMS_Fluids.getIsProductSuited(vehicle, productKey, circuit) then
                    table.insert(rows, { g_i18n:getText("rms_diagnostic_data_product"), RMS_Fluids.getProductTitle(productKey) })
                end
            end
            for _, row in ipairs(rows) do
                row[1] = utf8ToUpper(row[1])
            end
            table.insert(types, { name = g_i18n:getText(RMS_Fluids.getCircuitTextKey(vehicle, circuit)), rows = rows })
        end
    end
    return types
end

---Returns the systems of a machine with the standard repair hours of their parts
-- @param table vehicle machine
-- @return table types name and part and labour rows of each system
local function getRepairTimeTypes(vehicle)
    local operations = RMS_Config.SERVICES.REPAIR_OPERATIONS
    local types = {}
    for _, system in ipairs(RealisticMechanicalSystems.SYSTEMS_ORDER) do
        local rows = {}
        for id, definition in pairs(RMS_Breakdowns.DEFINITIONS) do
            if definition.system == system and definition.isPartFault and operations[id] ~= nil and definition.fitsMachine(vehicle) then
                local hours = RealisticMechanicalSystems.getRepairLabourHours(vehicle, id, RealisticMechanicalSystems.REPAIR_METHODS.MEDIUM)
                table.insert(rows, { RMS_Utils.getBreakdownPartName(id, vehicle), RMS_Utils.formatLabourHours(hours) })
            end
        end
        if #rows > 0 then
            table.sort(rows, function(a, b) return foldText(a[1]) < foldText(b[1]) end)
            table.insert(types, { name = g_i18n:getText(RMS_Utils.getSystemLabel(vehicle, system)), rows = rows })
        end
    end
    return types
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

---Returns the codes of each controller and the faults a scan found without a code
-- @param table tool diagnostic trolley
-- @param table target machine plugged into
-- @param boolean? isScan true for the codes as the scan read them, a code stored since waiting for the next scan
-- @return table entries fault entries of each controller
local function getControllerEntries(tool, target, isScan)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local entries = {}
    local memory = RMS_FaultMemory.getEntries(target)
    if isScan then
        local stored = {}
        for _, entry in ipairs(memory) do
            stored[string.format("%s %d %d", entry.ecu, entry.spn, entry.fmi)] = entry
        end
        memory = {}
        for _, code in ipairs(spec.scanCodes) do
            -- a code cleared since the scan is gone
            local entry = stored[string.format("%s %d %d", code.ecu, code.spn, code.fmi)]
            if entry ~= nil then
                local scanned = {}
                for key, value in pairs(entry) do
                    scanned[key] = value
                end
                scanned.isActive, scanned.count = code.isActive, code.count
                table.insert(memory, scanned)
            end
        end
    end
    for _, entry in ipairs(memory) do
        entries[entry.ecu] = entries[entry.ecu] or {}
        table.insert(entries[entry.ecu], entry)
    end
    if spec.scanState == RMS_DiagnosticTool.SCAN.RUNNING or spec.scanState == RMS_DiagnosticTool.SCAN.DONE then
        for _, fault in ipairs(spec.scanFaults) do
            local entry = RMS_DiagnosticTool.getFaultEntry(target, fault.faultId, fault.isCritical)
            entry.isActive = true
            local ecu = entry.ecu or "DASHBOARD"
            entries[ecu] = entries[ecu] or {}
            table.insert(entries[ecu], entry)
        end
    end
    return entries
end

---Returns the controller and code rows of the scan, and how many controllers answered
-- @param table tool diagnostic trolley
-- @param table target machine plugged into
-- @param table controllers controllers of the machine
-- @param table collapsed controllers whose codes are hidden
-- @param function isOnScreen tells whether a controller is listed, from its name
-- @return table rows rows of the code list
-- @return integer answered number of controllers that answered
-- @return integer total number of controllers
local function getScanRows(tool, target, controllers, collapsed, isOnScreen)
    local spec = tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local SCAN = RMS_DiagnosticTool.SCAN
    local rows = {}
    if spec.scanState ~= SCAN.RUNNING and spec.scanState ~= SCAN.DONE then
        return rows, 0, 0
    end
    local entries = getControllerEntries(tool, target, true)
    local answered = spec.scanState == SCAN.DONE and #controllers
        or math.floor(RMS_DiagnosticTool.getScanProgress(tool) * #controllers)
    for index, ecu in ipairs(controllers) do
        if isOnScreen(getEcuName(ecu)) then
            local codes = index <= answered and entries[ecu] or {}
            local row = { ecu = ecu, codes = codes, isAnswered = index <= answered, isQuerying = index == answered + 1,
                isCollapsed = collapsed[ecu] == true }
            table.insert(rows, row)
            for _, entry in ipairs(codes) do
                row.hasActive = row.hasActive or entry.isActive
                row.hasStored = row.hasStored or entry.count ~= nil
                if not row.isCollapsed then
                    table.insert(rows, { entry = entry, ecu = ecu })
                end
            end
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
        local entry = row.entry
        if entry ~= nil then
            table.insert(parts, string.format("%s.%s.%s.%s.%s", tostring(entry.spn), tostring(entry.fmi), tostring(entry.count),
                tostring(entry.isActive), tostring(entry.faultId)))
        else
            table.insert(parts, string.format("%s%s%s%s%s%s%s", tostring(row.ecu), tostring(row.isAnswered), tostring(row.isQuerying),
                tostring(row.vehicle), tostring(row.reason), tostring(row.distanceText), tostring(row.isCollapsed)))
        end
    end
    return table.concat(parts, "|")
end

---Returns the label and value of each field of the help of a code, and the note under them
-- @param table target machine plugged into
-- @param table entry fault entry of the code
-- @param boolean isLicenceValid true while the licence runs
-- @param table? troubleshooting troubleshooting of the code
-- @return table fields label and value of each field
-- @return string? note note under the fields
local function getDetailFields(target, entry, isLicenceValid, troubleshooting)
    local fields = {}
    local definition = RMS_Breakdowns.DEFINITIONS[entry.faultId]
    if entry.spn == nil then
        table.insert(fields, { g_i18n:getText("rms_diagnostic_system_label"), g_i18n:getText(RMS_Utils.getSystemLabel(target, definition.system)) })
        local breakdown = target:getMachineFaults()[entry.faultId]
        local isFound = breakdown ~= nil and breakdown.isVisible
        return fields, not isFound and g_i18n:getText("rms_diagnostic_note_uncoded") or nil
    end
    table.insert(fields, { g_i18n:getText("rms_diagnostic_ecu_label"), getEcuName(entry.ecu) })
    table.insert(fields, { string.format(g_i18n:getText("rms_diagnostic_spn_label"), entry.spn), RMS_DiagnosticTool.getSpnName(entry.spn) })
    table.insert(fields, { string.format(g_i18n:getText("rms_diagnostic_fmi_label"), entry.fmi), g_i18n:getText("rms_diagnostic_fmi_" .. entry.fmi) })
    if entry.faultId == RMS_AdBlue.FAULT_ID then
        return fields, g_i18n:getText("rms_diagnostic_note_adblue")
    end
    if not isLicenceValid then
        return fields, g_i18n:getText("rms_diagnostic_note_no_licence")
    end
    local needsInspection = troubleshooting == nil or #troubleshooting.parts > 0
    for _, parts in ipairs(troubleshooting ~= nil and { troubleshooting.tests, troubleshooting.parts } or {}) do
        for _, part in ipairs(parts) do
            needsInspection = needsInspection and not part.isFound
        end
    end
    local inspectionNote = needsInspection and g_i18n:getText("rms_diagnostic_note_inspection") or nil
    if definition == nil then
        return fields, inspectionNote
    end
    local systemTitle = g_i18n:getText(RMS_Utils.getSystemLabel(target, definition.system))
    if not RealisticMechanicalSystems.getBreakdownNeedsDiagnosticTool(entry.faultId) then
        table.insert(fields, { g_i18n:getText("rms_diagnostic_system_label"), systemTitle })
        return fields, inspectionNote
    end
    local operation = RMS_Config.SERVICES.REPAIR_OPERATIONS[entry.faultId]
    local hours = RealisticMechanicalSystems.getRepairLabourHours(target, entry.faultId, RealisticMechanicalSystems.REPAIR_METHODS.MEDIUM)
    table.insert(fields, { g_i18n:getText("rms_diagnostic_part_label"), g_i18n:getText(RMS_Utils.getBreakdownPartKey(target, definition)) })
    table.insert(fields, { g_i18n:getText("rms_diagnostic_repair_time_label"), RMS_Utils.formatLabourHours(hours) })
    table.insert(fields, { g_i18n:getText("rms_diagnostic_where_label"),
        g_i18n:getText(operation.category == "highVoltage" and "rms_diagnostic_where_high_voltage" or "rms_diagnostic_where_diagnostic") })
    return fields, g_i18n:getText("rms_diagnostic_note_located")
end

---Returns the values a controller froze when a code last became active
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

---Returns the steps of a troubleshooting, one part or value each, numbered in order
-- @param table troubleshooting troubleshooting of a code or a symptom
-- @return table rows label, value and found state of each step
local function getTroubleshootingRows(troubleshooting)
    local rows = {}
    local stepText = g_i18n:getText("rms_diagnostic_step")
    ---Adds a numbered step
    -- @param string label part or value the step looks at
    -- @param string value what to do or what is read
    -- @param boolean? isFound true when the step found the fault
    local function addStep(label, value, isFound)
        table.insert(rows, { label = string.format(stepText, #rows + 1, label), value = value, isFound = isFound })
    end

    for _, check in ipairs(troubleshooting.checks) do
        local value = g_i18n:getText(check.action)
        if check.value ~= nil then
            value = FORMATS[check.unit](check.value)
            if check.isFrozen then
                value = string.format("%s · %s", g_i18n:getText("rms_diagnostic_freeze"), value)
            end
        end
        addStep(g_i18n:getText(check.label), value)
    end
    for _, part in ipairs(troubleshooting.tests) do
        addStep(g_i18n:getText(part.label),
            g_i18n:getText(part.isFound and "rms_diagnostic_troubleshooting_found" or "rms_diagnostic_menu_actuation"), part.isFound)
    end
    local types = RealisticMechanicalSystems.INSPECTION_LEVELS
    for _, part in ipairs(troubleshooting.parts) do
        local value = g_i18n:getText("rms_diagnostic_troubleshooting_found")
        if not part.isFound then
            value = string.format("%s · %s", g_i18n:getText("rms_machine_state_inspection"),
                g_i18n:getText(part.needsTool and types.STANDARD or types.VISUAL))
        end
        addStep(g_i18n:getText(part.label), value, part.isFound)
    end
    return rows
end

---Returns the voltage of a machine as the header of the PC writes it
-- @param table target machine plugged into
-- @return string text voltage
local function getVoltageText(target)
    return string.format(g_i18n:getText("rms_diagnostic_voltage"), g_i18n:formatNumber(RMS_Electrical.getCircuitVoltage(target), 1))
end

local POWER_FAULT_TEXTS = { power = "rms_battery_isolator_open", current = "rms_diagnostic_no_current", battery = "rms_diagnostic_battery_empty" }

---Returns why the controllers of a machine do not answer
-- @param table target machine plugged into
-- @return string text reason
local function getPowerText(target)
    return g_i18n:getText(POWER_FAULT_TEXTS[RMS_DiagnosticTool.getPowerFault(target)])
end

---Shows the header line or the title of a page
-- @param string? text header text, nil for a title
-- @param string? value header value
-- @param string? title title, nil for a header
-- @param string? icon slice of the title icon
function RMS_DiagnosticScreen:setHeader(text, value, title, icon)
    self.headerText:setVisible(title == nil)
    self.headerValue:setVisible(title == nil)
    self.titleIcon:setVisible(title ~= nil)
    self.titleText:setVisible(title ~= nil)
    if title ~= nil then
        setText(self.titleText, utf8ToUpper(title))
        self.titleIcon:setImageSlice(nil, icon)
    else
        setText(self.headerText, text or "")
        setText(self.headerValue, value or "")
    end
end

---Tells whether a line contains the text searched on the page
-- @param string name text of the line
-- @return boolean isSearched true when it contains it, or nothing is searched
function RMS_DiagnosticScreen:getIsSearched(name)
    return self.searchText == "" or string.find(foldText(name), self.searchText, 1, true) ~= nil
end

---Shows the buttons of the action bar, stacked from the top
-- @param table buttons buttons to show, in order
-- @param boolean? hasHelp true to show the help icon under them, the report button coming last
function RMS_DiagnosticScreen:setActions(buttons, hasHelp)
    local shown = {}
    for _, button in ipairs(buttons) do
        shown[button] = true
    end
    local slot = 1
    for _, button in ipairs(self.actionButtons) do
        button:setVisible(shown[button] == true)
        if shown[button] then
            button:setPosition(nil, self.actionSlots[slot])
            slot = slot + 1
        end
    end
    self.actionHelpIcon:setVisible(hasHelp == true)
    if hasHelp then
        self.actionHelpIcon:setPosition(nil, self.actionSlots[slot] + self.actionDecorOffset)
        slot = slot + 1
    end
    self.actionReportButton:setPosition(nil, self.actionSlots[slot])
    self.shownActions = buttons
end

---Writes the home page: the families of machines in reach
-- @param table machines machines in reach
function RMS_DiagnosticScreen:refreshHomePage(machines)
    local has = {}
    for _, machine in ipairs(machines) do
        has[machine.category] = true
    end
    self.categoryTractorButton:setDisabled(not has.tractor)
    self.categoryHarvestButton:setDisabled(not has.harvest)
    self.categoryImplementButton:setDisabled(not has.implement)
    self.homeEmptyText:setVisible(#machines == 0)
end

---Writes the vehicle browser: the brands and the models in reach of the chosen family
-- @param table machines machines in reach
function RMS_DiagnosticScreen:refreshBrowserPage(machines)
    local brands, isListed = {}, {}
    for _, machine in ipairs(machines) do
        if machine.category == self.category and not isListed[machine.brand] then
            isListed[machine.brand] = true
            table.insert(brands, machine.brand)
        end
    end
    table.sort(brands)
    table.insert(brands, 1, utf8ToUpper(g_i18n:getText("rms_diagnostic_all")))
    local brandSignature = table.concat(brands, "|")
    -- a reload keeps the row of the list, the brand is kept by the screen
    local brand = self.brand
    if brandSignature ~= self.familiesSignature then
        self.familiesSignature, self.families = brandSignature, brands
        self.familyList:reloadData()
    end
    local brandIndex = 1
    for index = 2, #self.families do
        if self.families[index] == brand then
            brandIndex = index
        end
    end
    brand = brandIndex > 1 and brand or nil
    self.brand = brand
    if self.familyList.selectedIndex ~= brandIndex then
        self.familyList:setSelectedItem(1, brandIndex, false, true)
    end
    local models = {}
    local total = 0
    for _, machine in ipairs(machines) do
        if machine.category == self.category then
            total = total + 1
            if (brand == nil or machine.brand == brand) and self:getIsSearched(machine.vehicle:getFullName()) then
                machine.distanceText = g_i18n:formatNumber(machine.distance, 1) .. " m"
                table.insert(models, machine)
            end
        end
    end
    local signature = getRowsSignature(models)
    if signature ~= self.modelsSignature then
        self.modelsSignature, self.models = signature, models
        self.modelList:reloadData()
    end
    self:setHeader(string.format(g_i18n:getText("rms_diagnostic_model_hint"), #models, total),
        string.format(g_i18n:getText("rms_diagnostic_reach"), g_i18n:formatNumber(RMS_BatteryCharger.MAX_DISTANCE, 0) .. " m"))
end

---Writes the system selection: the controllers of the browsed machine
-- @param table? target machine plugged into
function RMS_DiagnosticScreen:refreshSystemsPage(target)
    local vehicle = self.browsedVehicle
    if self.systemsVehicle ~= vehicle then
        self.systemsVehicle, self.foundControllers = vehicle, RMS_DiagnosticTool.getControllers(vehicle)
    end
    local systemsType = self.systemsType
    local isMainOnly = systemsType == 2
    local systems = {}
    for _, ecu in ipairs(self.foundControllers) do
        if (not isMainOnly or MAIN_SYSTEMS[ecu]) and self:getIsSearched(getEcuName(ecu)) then
            table.insert(systems, ecu)
        end
    end
    local signature = tostring(vehicle) .. systemsType .. table.concat(systems, "|")
    if signature ~= self.systemsSignature then
        self.systemsSignature, self.systems = signature, systems
        self.systemList:reloadData()
        self.typeList:reloadData()
    end
    self.systemsType = systemsType
    if self.typeList.selectedIndex ~= self.systemsType then
        self.typeList:setSelectedItem(1, self.systemsType, false, true)
    end
    local value = target == vehicle and getVoltageText(target)
        or string.format(g_i18n:getText("rms_diagnostic_reach"), g_i18n:formatNumber(RMS_BatteryCharger.MAX_DISTANCE, 0) .. " m")
    self:setHeader(string.format(g_i18n:getText("rms_diagnostic_system_hint"), #self.systems, #self.foundControllers), value)
end

---Writes the special functions of the browsed machine
-- @param table? target machine plugged into
function RMS_DiagnosticScreen:refreshSpecialPage(target)
    local vehicle = self.browsedVehicle
    if self.specialVehicle ~= vehicle then
        self.specialVehicle, self.specialFunctions = vehicle, getSpecialFunctions(vehicle)
    end
    local isMainOnly = self.systemsType == 2
    local rows, names = {}, {}
    for _, specialFunction in ipairs(self.specialFunctions) do
        if (not isMainOnly or MAIN_SYSTEMS[specialFunction.ecu]) and self:getIsSearched(specialFunction.name) then
            table.insert(rows, specialFunction)
            table.insert(names, specialFunction.name)
        end
    end
    local signature = tostring(vehicle) .. self.systemsType .. table.concat(names, "|")
    if signature ~= self.specialSignature then
        self.specialSignature, self.specialRows = signature, rows
        self.specialList:reloadData()
        self.specialTypeList:reloadData()
    end
    if self.specialTypeList.selectedIndex ~= self.systemsType then
        self.specialTypeList:setSelectedItem(1, self.systemsType, false, true)
    end
    self.actionConnectButton:setDisabled(self:getSelectedSystem() == nil)
    local value = target == vehicle and getVoltageText(target)
        or string.format(g_i18n:getText("rms_diagnostic_reach"), g_i18n:formatNumber(RMS_BatteryCharger.MAX_DISTANCE, 0) .. " m")
    self:setHeader(string.format(g_i18n:getText("rms_diagnostic_special_hint"), #rows, #self.specialFunctions), value)
end

---Writes the scan page and its progress window
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshScanPage(target)
    local spec = self.tool[RMS_DiagnosticTool.SPEC_TABLE_NAME]
    local SCAN = RMS_DiagnosticTool.SCAN
    -- the controllers that answer change with the scan and the memory
    local memory = target.spec_RealisticMechanicalSystems.faultMemory
    if self.controllersTarget ~= target or self.controllersScanState ~= spec.scanState or self.controllersMemory ~= memory then
        self.controllersTarget, self.controllersScanState, self.controllersMemory = target, spec.scanState, memory
        self.controllers = RMS_DiagnosticTool.getControllers(target)
    end
    local isPowered = RMS_DiagnosticTool.getIsPowered(target)
    local rows, answered, total = {}, 0, 0
    if isPowered then
        rows, answered, total = getScanRows(self.tool, target, self.controllers, self.collapsed, function(name)
            return self:getIsSearched(name)
        end)
    end
    local voltage = getVoltageText(target)
    if not isPowered then
        self:setHeader(getPowerText(target), voltage)
    elseif spec.scanState == SCAN.RUNNING then
        self:setHeader(string.format(g_i18n:getText("rms_diagnostic_scan_running"), answered, total), voltage)
    elseif spec.scanState == SCAN.DONE then
        self:setHeader(g_i18n:getText("rms_diagnostic_scan_done_hint"),
            string.format(g_i18n:getText("rms_diagnostic_detected"), total, total) .. "      " .. voltage)
    else
        self:setHeader(g_i18n:getText(spec.scanState == SCAN.INTERRUPTED and "rms_diagnostic_scan_interrupted" or "rms_diagnostic_scan_idle"), voltage)
    end

    local signature = tostring(target) .. tostring(RMS_DiagnosticTool.getIsLicenceValid(self.tool)) .. getRowsSignature(rows)
    if signature ~= self.rowsSignature then
        self.rowsSignature = signature
        self.rows = rows
        RMS_Utils.reloadListTemplates(self.codeList)
    end
    local hasRows = total > 0
    self.codeList:setVisible(hasRows)
    self.emptyIcon:setVisible(not hasRows)
    self.emptyText:setVisible(not hasRows)
    self.legendLine:setVisible(hasRows)
    self.legend:setVisible(hasRows)
    local isAllCollapsed = next(self.collapsed) ~= nil
    setText(self.collapseButton, g_i18n:getText(isAllCollapsed and "rms_diagnostic_expand_all" or "rms_diagnostic_collapse_all"))
    self.collapseIcon:setImageSlice(nil, isAllCollapsed and "rms_Diagnostic.boxPlus" or "rms_Diagnostic.boxMinus")
    self.actionRefreshButton:setDisabled(not isPowered or spec.scanState == SCAN.RUNNING)
    self.actionTrashButton:setDisabled(not isPowered or spec.scanState ~= SCAN.DONE or not RMS_FaultMemory.hasEntries(target))
    self.actionConnectButton:setDisabled(self:getSelectedSystem() == nil)

    local isScanning = isPowered and spec.scanState == SCAN.RUNNING and not self.dialogPanel:getIsVisible()
    self.progressPanel:setVisible(isScanning)
    if isScanning then
        local progress = RMS_DiagnosticTool.getScanProgress(self.tool)
        self.progressFill:setSize(math.max(self.progressFillWidth * progress, g_pixelSizeX), nil)
        setText(self.scanPercent, string.format("%d %%", math.floor(progress * 100)))
    end
end

---Returns the controller of the selected row of a selection page
-- @return string? ecu controller
function RMS_DiagnosticScreen:getSelectedSystem()
    if self.page == PAGE.SYSTEMS then
        return self.systems[self.systemList.selectedIndex]
    end
    local row
    if self.page == PAGE.SCAN then
        row = self.rows[self.codeList.selectedIndex]
    elseif self.page == PAGE.SPECIAL then
        row = self.specialRows[self.specialList.selectedIndex]
    end
    return row ~= nil and row.ecu or nil
end

---Writes the function tiles of the connected controller, only those it has
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshFunctionsPage(target)
    local ecu = self.ecu
    local hasActuations = false
    for _, actuation in ipairs(self.actuations) do
        hasActuations = hasActuations or actuation.ecu == ecu
    end
    local has = { true, true, #RMS_DiagnosticTool.getMeasurements(target, ecu) > 0, hasActuations, getHasRegeneration(target, ecu) }
    local count = 0
    self.tiles = {}
    for index, tile in ipairs(FUNCTION_TILES) do
        local button = self[tile[1]]
        local isOnScreen = has[index] and self:getIsSearched(g_i18n:getText(tile[2]))
        button:setVisible(isOnScreen)
        if isOnScreen then
            count = count + 1
            button:setPosition(self.tileSlots[count][1], self.tileSlots[count][2])
            table.insert(self.tiles, button)
        end
    end
    local isPowered = RMS_DiagnosticTool.getIsPowered(target)
    self:setHeader(isPowered and g_i18n:getText("rms_diagnostic_action_hint") or getPowerText(target), getVoltageText(target))
end

---Shows the frozen data, the help or the troubleshooting of the selected code
-- @param table target machine plugged into
-- @param table entry fault entry of the code
function RMS_DiagnosticScreen:updateDetail(target, entry)
    self.detailIcon:setImageSlice(nil, entry.isActive and "rms_Diagnostic.faultActive" or "rms_Diagnostic.faultInactive")
    setText(self.detailCode, entry.spn ~= nil and string.format("%d.%02d", entry.spn, entry.fmi) or g_i18n:getText("rms_diagnostic_uncoded_title"))
    setText(self.detailCount, entry.count ~= nil and "x" .. entry.count or "")
    setText(self.detailText, getCodeText(entry))
    local isLicenceValid = RMS_DiagnosticTool.getIsLicenceValid(self.tool)
    local troubleshooting = RMS_DiagnosticTool.getTroubleshooting(target, entry)
    local isTroubleshootingShown = isLicenceValid and troubleshooting ~= nil
    local tab = self.detailTab
    if tab == DETAIL_TAB.FREEZE and entry.freeze == nil or tab == DETAIL_TAB.TROUBLESHOOTING and not isTroubleshootingShown then
        tab = DETAIL_TAB.HELP
    end
    self.freezeTab:setDisabled(entry.freeze == nil)
    self.freezeTab:setSelected(tab == DETAIL_TAB.FREEZE)
    self.helpTab:setSelected(tab == DETAIL_TAB.HELP)
    self.troubleshootingTab:setDisabled(not isTroubleshootingShown)
    self.troubleshootingTab:setSelected(tab == DETAIL_TAB.TROUBLESHOOTING)
    self.freezeLayout:setVisible(tab == DETAIL_TAB.FREEZE)
    self.helpLayout:setVisible(tab == DETAIL_TAB.HELP)
    self.troubleshootingLayout:setVisible(tab == DETAIL_TAB.TROUBLESHOOTING)
    self.detailNoteLine:setVisible(false)
    self.detailNote:setVisible(false)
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
        return
    end
    if tab == DETAIL_TAB.TROUBLESHOOTING then
        local rows = getTroubleshootingRows(troubleshooting)
        for index, element in ipairs(self.troubleshootingRows) do
            local row = rows[index]
            element:setVisible(row ~= nil)
            if row ~= nil then
                element:getDescendantByName("background"):setVisible(index % 2 == 0)
                setText(element:getDescendantByName("label"), row.label)
                local value = element:getDescendantByName("value")
                setText(value, row.value)
                value:setTextColor(unpack(getPaletteColor(row.isFound and "rms_diagColorRed" or "rms_diagColorTextGrey")))
            end
        end
        if #rows ~= self.troubleshootingCount then
            self.troubleshootingCount = #rows
            self.troubleshootingLayout:invalidateLayout()
        end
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
    self.helpLayout:invalidateLayout()
    self.detailNoteLine:setVisible(note ~= nil)
    self.detailNote:setVisible(note ~= nil)
    setText(self.detailNote, note or "")
end

---Writes the fault code reading of the connected controller
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshCodesPage(target)
    if not RMS_DiagnosticTool.getIsPowered(target) then
        self.codesListPanel:setVisible(false)
        self.detailPanel:setVisible(false)
        self:setHeader(getPowerText(target), getVoltageText(target))
        self.actionTrashButton:setDisabled(true)
        return
    end
    local entries = getControllerEntries(self.tool, target)[self.ecu] or {}
    local rows = {}
    for _, entry in ipairs(entries) do
        table.insert(rows, { entry = entry, ecu = self.ecu })
    end
    local signature = tostring(target) .. tostring(self.ecu) .. tostring(RMS_DiagnosticTool.getIsLicenceValid(self.tool)) .. getRowsSignature(rows)
    if signature ~= self.ecuRowsSignature then
        local selected = self.ecuRows[self.ecuCodeList.selectedIndex] or self.pendingCode
        self.pendingCode = nil
        self.ecuRowsSignature, self.ecuRows = signature, rows
        self.ecuCodeList:reloadData()
        -- the open code stays open while it is in memory
        if selected ~= nil then
            local found = nil
            for index, ecuRow in ipairs(rows) do
                if ecuRow.ecu == selected.ecu and ecuRow.entry.spn == selected.entry.spn and ecuRow.entry.fmi == selected.entry.fmi
                    and ecuRow.entry.faultId == selected.entry.faultId then
                    found = index
                end
            end
            if found ~= nil then
                self.ecuCodeList:setSelectedItem(1, found, false, true)
            else
                self.isCodeDetail = false
            end
        end
    end
    local row = self.isCodeDetail and self.ecuRows[self.ecuCodeList.selectedIndex] or nil
    self.isCodeDetail = row ~= nil
    self.codesListPanel:setVisible(row == nil)
    self.detailPanel:setVisible(row ~= nil)
    self:setHeader(nil, nil, g_i18n:getText(row ~= nil and "rms_diagnostic_tile_read" or "rms_diagnostic_diagnosis"), "rms_Diagnostic.stethoscope")
    setText(self.codesCountText, utf8ToUpper(string.format(g_i18n:getText("rms_diagnostic_codes_stored"), #rows)))
    if row ~= nil then
        self:updateDetail(target, row.entry)
    end
    local hasStored = false
    for _, ecuRow in ipairs(rows) do
        hasStored = hasStored or ecuRow.entry.count ~= nil
    end
    self.actionTrashButton:setDisabled(not hasStored)
end

---Returns the groups of the measurements of a controller, all first
-- @param table measurements measurements of the controller
-- @return table groups key of each group, nil for all
local function getMeasurementGroups(measurements)
    local present = {}
    for _, measurement in ipairs(measurements) do
        present[MEASUREMENT_GROUPS[measurement.unit]] = true
    end
    local groups = { false }
    for _, group in ipairs(GROUP_ORDER) do
        if present[group] then
            table.insert(groups, group)
        end
    end
    return groups
end

---Writes the measurement selection or the live values
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshMeasurementPage(target)
    local measurements = RMS_DiagnosticTool.getMeasurements(target, self.ecu)
    local selection = self.measureSelection[self.ecu]
    if selection == nil then
        selection = {}
        for _, measurement in ipairs(measurements) do
            selection[measurement.name] = true
        end
        self.measureSelection[self.ecu] = selection
    end
    local isDisplay = self.isMeasureDisplay
    self.measureSelectPanel:setVisible(not isDisplay)
    self.measurementLayout:setVisible(isDisplay)
    local title = g_i18n:getText("rms_diagnostic_menu_measurements")
    self:setHeader(nil, nil, isDisplay and title or title .. " \\ " .. g_i18n:getText("rms_diagnostic_measurement_selection"), "rms_Diagnostic.gauge")
    if not RMS_DiagnosticTool.getIsPowered(target) then
        self:setHeader(getPowerText(target), getVoltageText(target))
        self.measureSelectPanel:setVisible(false)
        self.measurementLayout:setVisible(false)
        return
    end
    if isDisplay then
        local shown = 0
        for _, row in ipairs(self.measurementRows) do
            row:setVisible(false)
        end
        for _, measurement in ipairs(measurements) do
            if selection[measurement.name] then
                shown = shown + 1
                local row = self.measurementRows[shown]
                row:setVisible(true)
                row:getDescendantByName("background"):setVisible(shown % 2 == 0)
                setText(row:getDescendantByName("label"), utf8ToUpper(measurement.name))
                setText(row:getDescendantByName("value"), FORMATS[measurement.unit](measurement.value))
            end
        end
        if shown ~= self.measurementCount then
            self.measurementCount = shown
            self.measurementLayout:invalidateLayout()
        end
        return
    end
    local unticked = self.groupUnticked[self.ecu]
    if unticked == nil then
        unticked = {}
        self.groupUnticked[self.ecu] = unticked
    end
    local groups = getMeasurementGroups(measurements)
    local ticks = {}
    for index = 2, #groups do
        table.insert(ticks, groups[index] .. tostring(unticked[groups[index]] == nil))
    end
    local groupSignature = self.ecu .. "|" .. table.concat(ticks, "|")
    if groupSignature ~= self.groupsSignature then
        self.groupsSignature, self.groups = groupSignature, groups
        self.groupList:reloadData()
    end
    local shown, names, selected = {}, {}, 0
    for _, measurement in ipairs(measurements) do
        if selection[measurement.name] then
            selected = selected + 1
        end
        if unticked[MEASUREMENT_GROUPS[measurement.unit]] == nil and self:getIsSearched(measurement.name) then
            table.insert(shown, measurement)
            table.insert(names, measurement.name .. tostring(selection[measurement.name]))
        end
    end
    local signature = table.concat(names, "|")
    if signature ~= self.measureSignature then
        self.measureSignature, self.measureRows = signature, shown
        self.measureList:reloadData()
    end
    setText(self.measureCountText, string.format(g_i18n:getText("rms_diagnostic_measurement_hint"), #measurements, selected))
    self.selectAllCheck:setImageSlice(nil, selected == #measurements and "rms_Diagnostic.checkboxOn" or "rms_Diagnostic.checkboxOff")
    self.actionDisplayButton:setDisabled(selected == 0)
end

---Returns the components of the connected controller the PC can switch
-- @return table actuations actuations of the controller
function RMS_DiagnosticScreen:getControllerActuations()
    local actuations = {}
    for _, actuation in ipairs(self.actuations) do
        if actuation.ecu == self.ecu then
            table.insert(actuations, actuation)
        end
    end
    return actuations
end

---Writes the components of the controller or the test of the chosen one
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshActuationPage(target)
    local actuations = self:getControllerActuations()
    if self.componentsEcu ~= self.ecu or #actuations ~= #self.controllerActuations then
        self.componentsEcu, self.controllerActuations = self.ecu, actuations
        self.componentList:reloadData()
        for position, actuation in ipairs(actuations) do
            if actuation.index == self.pendingComponent then
                self.componentList:setSelectedItem(1, position, false, true)
            end
        end
        self.pendingComponent = nil
    end
    local actuation = self.isActuationOpen and self.controllerActuations[self.componentList.selectedIndex] or nil
    self.isActuationOpen = actuation ~= nil
    self.componentList:setVisible(actuation == nil)
    self.actuationPanel:setVisible(actuation ~= nil)
    local title = g_i18n:getText("rms_diagnostic_menu_actuation")
    if actuation == nil then
        self:setHeader(nil, nil, title, "rms_Diagnostic.monitor")
        return
    end
    local definition = actuation.definition
    local name = RMS_Utils.getBreakdownPartName(definition.faultId, target)
    self:setHeader(nil, nil, string.format("%s \\ %s \\ %s", title, getEcuName(self.ecu), name), "rms_Diagnostic.monitor")
    local isPowered = RMS_DiagnosticTool.getIsPowered(target)
    local condition = definition.isEngineOff and "rms_diagnostic_actuation_condition_engine_off"
        or definition.isEngineOn and "rms_diagnostic_actuation_condition_engine_on" or "rms_diagnostic_actuation_condition_stopped"
    local instruction = utf8ToUpper(g_i18n:getText("rms_diagnostic_actuation_instruction")) .. "\n" .. g_i18n:getText(condition)
    setText(self.actuationInstruction, isPowered and instruction or getPowerText(target))
    local test = self.tool[RMS_DiagnosticTool.SPEC_TABLE_NAME].actuation
    local isTested = test ~= nil and test.index == actuation.index
    local labels = { name, g_i18n:getText("rms_diagnostic_actuation_test_state") }
    local states = { isTested and test.isOn, isTested }
    for index, row in ipairs(self.actuationRows) do
        setText(row:getDescendantByName("label"), utf8ToUpper(labels[index]))
        setText(row:getDescendantByName("value"), utf8ToUpper(g_i18n:getText(states[index] and "rms_diagnostic_actuation_on" or "rms_diagnostic_actuation_off")))
    end
    self.activateButton:setDisabled(not isPowered)
    self.deactivateButton:setDisabled(not isPowered or not isTested)
end

---Returns each value of a regeneration and whether it stops the start
-- @param table target machine plugged into
-- @return table values text and alarm slice of each value, nil for a value the machine does not have
local function getRegenerationValues(target)
    local spec = target.spec_RealisticMechanicalSystems
    local blockers = RMS_DiagnosticTool.getRegenerationBlockers(target)
    local values = {
        { FORMATS.percent(RMS_DiagnosticTool.getRegenerationProgress(target) * 100) },
        { FORMATS.percent(spec.fuelReading.particulateFilterLevel * 100) },
        { FORMATS.percent(spec.fuelReading.particulateFilterAsh * 100) },
        { FORMATS.rpm(RMS_DiagnosticTool.getEngineSpeed(target)), blockers.engine and "rms_Diagnostic.bell" or nil },
        { FORMATS.temperature(spec.coolantTemp), blockers.cold and "rms_Diagnostic.warningInactive" or nil },
        nil,
        { FORMATS.speed(math.abs(target:getLastSpeed())), blockers.moving and "rms_Diagnostic.warningInactive" or nil }
    }
    if RMS_DiagnosticTool.getHasGearbox(target) then
        values[6] = { g_i18n:getText(blockers.gear and "rms_diagnostic_gear_engaged" or "rms_diagnostic_gear_neutral"),
            blockers.gear and "rms_Diagnostic.warningInactive" or nil }
    end
    return values
end

---Writes the controller maintenance page or the regeneration
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshEcuMaintenancePage(target)
    local isOpen = self.isRegenerationOpen
    self.actionList:setVisible(not isOpen)
    self.regenerationPanel:setVisible(isOpen)
    local title = g_i18n:getText("rms_diagnostic_menu_ecu_maintenance")
    if not isOpen then
        self:setHeader(nil, nil, title, "rms_Diagnostic.oilCan")
        return
    end
    self:setHeader(nil, nil, title .. " \\ " .. g_i18n:getText("rms_diagnostic_regeneration"), "rms_Diagnostic.oilCan")
    local isPowered = RMS_DiagnosticTool.getIsPowered(target)
    local state = RMS_DiagnosticTool.getRegenerationState(target)
    local steps = { g_i18n:getText("rms_diagnostic_regeneration_step_stop") }
    if RMS_DiagnosticTool.getHasGearbox(target) then
        table.insert(steps, g_i18n:getText("rms_diagnostic_regeneration_step_neutral"))
    end
    table.insert(steps, g_i18n:getText("rms_diagnostic_regeneration_step_engine"))
    table.insert(steps, string.format(g_i18n:getText("rms_diagnostic_regeneration_step_coolant"),
        FORMATS.temperature(RMS_Config.EXHAUST.PARTICULATE_FILTER.FORCED_REGENERATION_COOLANT)))
    for index, step in ipairs(steps) do
        steps[index] = "- " .. utf8ToUpper(step)
    end
    table.insert(steps, "")
    table.insert(steps, isPowered and g_i18n:getText("rms_diagnostic_regeneration_state_" .. state) or getPowerText(target))
    setText(self.regenerationSteps, table.concat(steps, "\n"))
    local values = isPowered and getRegenerationValues(target) or {}
    local shown = 0
    for index, row in ipairs(self.regenerationRows) do
        local value = values[index]
        row:setVisible(value ~= nil)
        if value ~= nil then
            shown = shown + 1
            row:getDescendantByName("background"):setVisible(shown % 2 == 0)
            setText(row:getDescendantByName("value"), value[1])
            local alarm = row:getDescendantByName("alarm")
            alarm:setVisible(value[2] ~= nil)
            if value[2] ~= nil then
                alarm:setImageSlice(nil, value[2])
            end
        end
    end
    if shown ~= self.regenerationCount then
        self.regenerationCount = shown
        self.regenerationLayout:invalidateLayout()
    end
    self.actionCheckButton:setDisabled(not isPowered or state ~= "ready")
    self.actionCrossButton:setDisabled(not isPowered or state ~= "running")
end

---Formats the hours and the months a service clock ran, each on its limit
-- @param table reading clock reading
-- @return string text progress
local function formatClockProgress(reading)
    return string.format("%s / %s \194\183 %s / %s", g_i18n:formatNumber(reading.used, 1), RMS_Utils.formatIntervalHours(reading.interval),
        g_i18n:formatNumber(reading.monthsRun, 0), RMS_Utils.formatMonths(reading.months))
end

---Returns the maintenance levels of a machine with how far each has run
-- @param table target machine plugged into
-- @param boolean isPowered true when the battery isolator is closed
-- @param table? nextService next service, nil without power
-- @return table rows level, name, progress, overdue and recommended of each level
local function getMaintenanceRows(target, isPowered, nextService)
    local rows = {}
    for _, level in ipairs(target:getMaintenanceTypes()) do
        local reading = target:readMaintenanceLevel(level)
        local row = { level = level, name = RMS_Utils.formatMaintenanceLevel(target, level),
            isRecommended = nextService ~= nil and nextService.maintenanceLevel == level, isOverdue = false }
        if reading == nil then
            row.progress = string.format(g_i18n:getText("rms_garage_levels_interval"), RMS_Utils.formatIntervalHours(target:getMaintenanceLevelInterval(level)))
        elseif isPowered then
            row.progress, row.isOverdue = formatClockProgress(reading), reading.overdue
        else
            row.progress = string.format(g_i18n:getText("rms_garage_levels_interval"), RMS_Utils.formatServiceInterval(reading.interval, reading.months))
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
    local interval = reading ~= nil and RMS_Utils.formatServiceInterval(reading.interval, reading.months)
        or RMS_Utils.formatIntervalHours(target:getMaintenanceLevelInterval(level))
    local fields = { { g_i18n:getText("rms_page_header_interval"), interval } }
    for _, row in ipairs(RMS_WorkshopOrders.getMaintenanceRows(target)) do
        local value, kind = row.getCell(level)
        if row.circuit ~= nil and RMS_Fluids.getMaintenanceMode(target, level, row.circuit) == "replace" then
            value = string.format("%s · %s %s", value, RMS_FluidWorkshop.formatLiters(RMS_Fluids.getCapacity(target, row.circuit)),
                g_i18n:getText("unit_literShort"))
            if row.circuit == "crankcaseOil" then
                value = string.format("%s · %s", value, getEngineOilGradeText(target))
            end
        elseif row.detail ~= nil and kind > 0 then
            value = string.format("%s · %s", value, g_i18n:getText(row.detail))
        end
        table.insert(fields, { row.text or g_i18n:getText(row.name), value })
    end
    return fields
end

---Writes the maintenance sheets of the machine and the selected one
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshMaintenancePage(target)
    local isPowered = RMS_DiagnosticTool.getIsPowered(target)
    local isLicenceValid = RMS_DiagnosticTool.getIsLicenceValid(self.tool)
    local nextService = isPowered and target:getNextService() or nil
    self:setHeader(isLicenceValid and string.format(g_i18n:getText("rms_diagnostic_machine_type"), target:getFullName())
        or g_i18n:getText("rms_diagnostic_licence_expired"), "")
    self.maintenanceList:setVisible(isLicenceValid)
    if not isLicenceValid then
        self.maintenancePanel:setVisible(false)
        return
    end
    local rows = getMaintenanceRows(target, isPowered, nextService)
    local parts = {}
    for _, row in ipairs(rows) do
        table.insert(parts, string.format("%s%s%s%s", row.level, row.progress, tostring(row.isOverdue), tostring(row.isRecommended)))
    end
    local signature = table.concat(parts, "|")
    local isNewTarget = self.maintenanceTarget ~= target
    if isNewTarget or signature ~= self.maintenanceSignature then
        self.maintenanceTarget, self.maintenanceSignature, self.maintenanceRows = target, signature, rows
        self.maintenanceList:reloadData()
        if self.pendingMaintenance ~= nil then
            self.maintenanceList:setSelectedItem(1, self.pendingMaintenance, false, true)
            self.pendingMaintenance = nil
        else
            for index, row in ipairs(rows) do
                if isNewTarget and row.isRecommended then
                    self.maintenanceList:setSelectedItem(1, index, false, true)
                end
            end
        end
    end
    local selected = self.maintenanceRows[self.maintenanceList.selectedIndex]
    self.maintenancePanel:setVisible(selected ~= nil)
    if selected == nil then
        return
    end
    setText(self.maintenanceTitle, selected.name)
    local fields = {}
    for _, field in ipairs(getMaintenanceFields(target, selected.level)) do
        if self:getIsSearched(field[1] .. " " .. field[2]) then
            table.insert(fields, field)
        end
    end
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
    local notes = {}
    if nextService ~= nil then
        table.insert(notes, string.format(g_i18n:getText("rms_diagnostic_next_service"), RMS_Utils.formatNextService(target, nextService)))
    end
    table.insert(notes, g_i18n:getText("rms_garage_levels_every_level"))
    if RMS_Fluids.getNeedsLowAshOil(target) then
        table.insert(notes, string.format(g_i18n:getText("rms_diagnostic_maintenance_oil_grade"),
            table.concat(RMS_Fluids.getEngineOilGrades(target), " / ")))
    elseif RMS_Fluids.hasCircuit(target, "crankcaseOil") then
        table.insert(notes, g_i18n:getText("rms_diagnostic_maintenance_oil_cold"))
    end
    setText(self.maintenanceNote, table.concat(notes, "\n"))
end

---Writes the fluids or the repair times of the machine and of the selected type
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshVehicleDataPage(target)
    local isLicenceValid = RMS_DiagnosticTool.getIsLicenceValid(self.tool)
    self:setHeader("", "")
    self.technicalTab:setSelected(self.dataTab == DATA_TAB.TECHNICAL)
    self.repairTimesTab:setSelected(self.dataTab == DATA_TAB.REPAIR)
    setText(self.vehicleDataType, isLicenceValid and string.format(g_i18n:getText("rms_diagnostic_machine_type"), target:getFullName())
        or g_i18n:getText("rms_diagnostic_licence_expired"))
    self.dataTypeList:setVisible(isLicenceValid)
    self.dataList:setVisible(isLicenceValid)
    if not isLicenceValid then
        return
    end
    local typesKey = tostring(target) .. self.dataTab
    if typesKey ~= self.dataTypesKey then
        self.dataTypesKey = typesKey
        self.dataTypes = self.dataTab == DATA_TAB.TECHNICAL and getTechnicalTypes(target) or getRepairTimeTypes(target)
        self.dataTypeList:reloadData()
        if #self.dataTypes > 0 then
            self.dataTypeList:setSelectedItem(1, math.min(self.pendingDataType or 1, #self.dataTypes), false, true)
        end
        self.pendingDataType = nil
    end
    local selected = self.dataTypes[self.dataTypeList.selectedIndex]
    local rows, parts = {}, { tostring(selected) }
    for _, row in ipairs(selected ~= nil and selected.rows or {}) do
        if self:getIsSearched(row[1] .. " " .. row[2]) then
            table.insert(rows, row)
            table.insert(parts, row[1] .. row[2])
        end
    end
    local signature = table.concat(parts, "|")
    if signature ~= self.dataSignature then
        self.dataSignature, self.dataRows = signature, rows
        self.dataList:reloadData()
    end
end

---Writes the symptoms of the machine and the steps of the selected one
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshSymptomPage(target)
    local isLicenceValid = RMS_DiagnosticTool.getIsLicenceValid(self.tool)
    if not isLicenceValid then
        self:setHeader(g_i18n:getText("rms_diagnostic_licence_expired"), getVoltageText(target))
    else
        self:setHeader(RMS_DiagnosticTool.getIsPowered(target) and g_i18n:getText("rms_diagnostic_symptoms_hint") or getPowerText(target),
            getVoltageText(target))
    end
    local rows, names = {}, {}
    for _, symptom in ipairs(self.symptoms) do
        local name = g_i18n:getText("rms_diagnostic_symptom_" .. symptom.definition.name)
        if self:getIsSearched(name) then
            table.insert(rows, symptom)
            table.insert(names, name .. symptom.ecu)
        end
    end
    local symptomsSignature = table.concat(names, "|")
    if symptomsSignature ~= self.symptomsSignature then
        self.symptomsSignature, self.symptomRows = symptomsSignature, rows
        self.symptomList:reloadData()
        if self.pendingSymptom ~= nil then
            self.symptomList:setSelectedItem(1, self.pendingSymptom, false, true)
            self.pendingSymptom = nil
        end
    end
    self.symptomList:setVisible(isLicenceValid)
    self.symptomSlider:setVisible(isLicenceValid and self.symptomListSlider.needsSlider)
    local symptom = self.symptomRows[self.symptomList.selectedIndex]
    self.symptomPanel:setVisible(isLicenceValid and symptom ~= nil)
    if not isLicenceValid or symptom == nil then
        return
    end
    setText(self.symptomTitle, g_i18n:getText("rms_diagnostic_symptom_" .. symptom.definition.name))
    local rows = getTroubleshootingRows(RMS_DiagnosticTool.getSymptomTroubleshooting(target, symptom.definition))
    local parts = {}
    for _, row in ipairs(rows) do
        table.insert(parts, string.format("%s%s%s", row.label, row.value, tostring(row.isFound)))
    end
    local signature = table.concat(parts, "|")
    if signature ~= self.guideSignature or symptom.definition ~= self.guideSymptom then
        self.guideSignature, self.guideRows = signature, rows
        self.guideList:reloadData()
    end
    if symptom.definition ~= self.guideSymptom then
        self.guideSymptom = symptom.definition
        self.guideList:setSelectedItem(1, 1, false, true)
    end
end

---Writes the report preview, one code a row
-- @param table target machine plugged into
function RMS_DiagnosticScreen:refreshReportPage(target)
    self:setHeader(nil, nil, g_i18n:getText("rms_diagnostic_report"), "rms_Diagnostic.report")
    local entries = self.reportEntries
    local signature = tostring(target) .. #entries .. tostring(entries[1].id)
    if signature ~= self.reportSignature then
        local rows = {}
        for _, entry in ipairs(entries) do
            local codes = RMS_DiagnosticTool.getReadingCodes(target, entry)
            if #codes == 0 then
                codes = { g_i18n:getText("rms_diagnostic_no_fault") }
            end
            for index, code in ipairs(codes) do
                table.insert(rows, { entry = index == 1 and entry or nil, code = code })
            end
        end
        self.reportSignature, self.reportRows = signature, rows
        self.reportList:reloadData()
    end
end

---Returns the page the screen can show, the asked one when it can
-- @param table? target machine plugged into
-- @return integer page page to show
function RMS_DiagnosticScreen:getValidPage(target)
    local page = self.page
    if TARGET_PAGES[page] and (target == nil or self.plugVehicle ~= nil) then
        page = self.browsedVehicle ~= nil and PAGE.SYSTEMS or PAGE.HOME
    end
    if (page == PAGE.SYSTEMS or page == PAGE.SCAN or page == PAGE.SPECIAL)
        and (self.browsedVehicle == nil or not RMS_BatteryCharger.getIsAlive(self.browsedVehicle)) then
        page = PAGE.HOME
    end
    if page == PAGE.BROWSER and self.category == nil then
        page = PAGE.HOME
    end
    if self.ecu == nil and (page == PAGE.FUNCTIONS or page == PAGE.CODES or page == PAGE.MEASUREMENTS or page == PAGE.ACTUATION
        or page == PAGE.ECU_MAINTENANCE) then
        page = target ~= nil and PAGE.SCAN or PAGE.HOME
    end
    if page == PAGE.SYMPTOMS and #self.symptoms == 0 or page == PAGE.REPORT and #self.reportEntries == 0 then
        page = target ~= nil and PAGE.SCAN or PAGE.HOME
    end
    return page
end

---Refreshes the whole screen from the trolley
function RMS_DiagnosticScreen:refresh()
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    self.shownTarget = target
    if target ~= self.ecuTarget then
        self.ecuTarget, self.ecu = target, nil
    end
    if target ~= nil and self.browsedVehicle == nil then
        self.browsedVehicle = target
        self.category = getCategory(target)
    end
    if self.listsTarget ~= target then
        self.listsTarget = target
        -- a controller of the same name on another machine has other components
        self.componentsEcu, self.symptomsSignature = nil, nil
        self.actuations = target ~= nil and RMS_DiagnosticTool.getActuations(target) or {}
        self.symptoms = target ~= nil and RMS_DiagnosticTool.getSymptoms(target) or {}
    end
    if self.measuresTarget ~= target then
        -- another machine has other sensors
        self.measuresTarget, self.measureSelection, self.groupUnticked = target, {}, {}
    end
    local log = target ~= nil and target.spec_RealisticMechanicalSystems.serviceRecords or nil
    if log ~= self.reportLog or log ~= nil and #log ~= self.reportLogCount then
        self.reportLog, self.reportLogCount = log, log ~= nil and #log or nil
        self.reportEntries = target ~= nil and getReportEntries(target) or {}
    end
    local plugged = self.plugVehicle
    if plugged ~= nil and target == plugged then
        self.browsedVehicle, self.category, self.systemsVehicle = plugged, getCategory(plugged), nil
        self.page = self.pendingPage
        self:cancelPlugWait()
    elseif plugged ~= nil and self.plugConfirmTime ~= nil and g_currentMission.time - self.plugConfirmTime >= PLUG_SYNC_MS then
        -- the cable left the machine before the PC saw it there
        self:cancelPlugWait()
    end
    if self.dialogAction ~= nil and target ~= self.dialogTarget then
        self:onClickDialogCancel()
    end
    local isPlugging = self.plugVehicle ~= nil
    self.page = self:getValidPage(target)
    local page = self.page
    if page ~= self.searchPage then
        self.searchPage = page
        for _, field in pairs(self.searchFields) do
            if field.text ~= "" then
                field:setText("")
            end
        end
    end
    local searchField = self.searchFields[page]
    self.searchText = searchField ~= nil and foldText(searchField.text) or ""
    local isTargetPage = TARGET_PAGES[page] and target ~= nil
    local isHome = page == PAGE.HOME
    for name, shown in pairs({ homePage = isHome, browserPage = page == PAGE.BROWSER, systemsPage = page == PAGE.SYSTEMS,
        scanPage = page == PAGE.SCAN and target ~= nil, functionsPage = page == PAGE.FUNCTIONS and isTargetPage,
        codesPage = page == PAGE.CODES and isTargetPage, measurementPage = page == PAGE.MEASUREMENTS and isTargetPage,
        actuationPage = page == PAGE.ACTUATION and isTargetPage, ecuMaintenancePage = page == PAGE.ECU_MAINTENANCE and isTargetPage,
        maintenancePage = page == PAGE.MAINTENANCE and isTargetPage, symptomPage = page == PAGE.SYMPTOMS and isTargetPage,
        reportPage = page == PAGE.REPORT and isTargetPage, vehicleDataPage = page == PAGE.VEHICLE_DATA and isTargetPage,
        specialPage = page == PAGE.SPECIAL }) do
        self[name]:setVisible(shown)
    end
    self.menuPanel:setVisible(not isHome)
    self.actionBar:setVisible(not isHome)
    self.headerLine:setVisible(not isHome)
    self.navColumn:setVisible(page == PAGE.SYSTEMS or page == PAGE.SCAN or page == PAGE.SPECIAL)
    self.navSystemsButton:setSelected(page == PAGE.SYSTEMS)
    self.navScanButton:setSelected(page == PAGE.SCAN)
    self.navSpecialButton:setSelected(page == PAGE.SPECIAL)
    self.menuHeaderButton:setDisabled(isPlugging)
    self.menuMaintenanceButton:setDisabled(target == nil or isPlugging)
    self.menuMaintenanceButton:setSelected(page == PAGE.MAINTENANCE)
    self.menuVehicleDataButton:setDisabled(target == nil or isPlugging)
    self.menuVehicleDataButton:setSelected(page == PAGE.VEHICLE_DATA and self.dataTab == DATA_TAB.TECHNICAL)
    self.menuRepairTimesButton:setDisabled(target == nil or isPlugging)
    self.menuRepairTimesButton:setSelected(page == PAGE.VEHICLE_DATA and self.dataTab == DATA_TAB.REPAIR)
    self.menuSymptomButton:setDisabled(#self.symptoms == 0 or isPlugging)
    self.menuSymptomButton:setSelected(page == PAGE.SYMPTOMS)
    self.progressPanel:setVisible(false)
    if isHome then
        self:setHeader("", "")
        self.headerText:setVisible(false)
        self.headerValue:setVisible(false)
    end

    local actions, hasHelp = {}, false
    if isHome then
        self:refreshHomePage(getMachines(self.tool))
    elseif page == PAGE.BROWSER then
        self:refreshBrowserPage(getMachines(self.tool))
        actions = { self.actionBackButton }
    elseif page == PAGE.SYSTEMS then
        self:refreshSystemsPage(target)
        actions = { self.actionBackButton }
    elseif page == PAGE.SPECIAL then
        self:refreshSpecialPage(target)
        actions = { self.actionBackButton, self.actionConnectButton }
    elseif target == nil then
        self:setHeader("", "")
    elseif page == PAGE.SCAN then
        actions = { self.actionRefreshButton, self.actionTrashButton, self.actionConnectButton }
        self:refreshScanPage(target)
    elseif page == PAGE.FUNCTIONS then
        actions = { self.actionBackButton }
        self:refreshFunctionsPage(target)
    elseif page == PAGE.CODES then
        actions = { self.actionBackButton, self.actionTrashButton }
        self:refreshCodesPage(target)
    elseif page == PAGE.MEASUREMENTS then
        actions = self.isMeasureDisplay and { self.actionBackButton } or { self.actionBackButton, self.actionDisplayButton }
        self:refreshMeasurementPage(target)
    elseif page == PAGE.ACTUATION then
        actions, hasHelp = { self.actionBackButton }, true
        self:refreshActuationPage(target)
    elseif page == PAGE.ECU_MAINTENANCE then
        actions = self.isRegenerationOpen and { self.actionBackButton, self.actionCheckButton, self.actionCrossButton } or { self.actionBackButton }
        hasHelp = self.isRegenerationOpen
        self:refreshEcuMaintenancePage(target)
    elseif page == PAGE.MAINTENANCE then
        actions = { self.actionBackButton }
        self:refreshMaintenancePage(target)
    elseif page == PAGE.SYMPTOMS then
        actions = { self.actionBackButton }
        self:refreshSymptomPage(target)
    elseif page == PAGE.REPORT then
        actions = { self.actionBackButton }
        self:refreshReportPage(target)
    elseif page == PAGE.VEHICLE_DATA then
        actions = { self.actionBackButton }
        self:refreshVehicleDataPage(target)
    end
    self:setActions(actions, hasHelp)
    local hasReport = #self.reportEntries > 0
    self.reportButton:setDisabled(not hasReport)
    self.actionReportButton:setDisabled(not hasReport)
    self.keyboardButton:setDisabled(searchField == nil or not searchField:getIsVisible())
    for field, hint in pairs(self.searchHints) do
        hint:setVisible(field.text == "")
    end
    updateColumnArrows(self.familyList, self.familyUpButton, self.familyDownButton)
    updateColumnArrows(self.typeList, self.typeUpButton, self.typeDownButton)
    updateColumnArrows(self.specialTypeList, self.specialTypeUpButton, self.specialTypeDownButton)
    updateColumnArrows(self.groupList, self.groupUpButton, self.groupDownButton)
    updateColumnArrows(self.dataTypeList, self.dataTypeUpButton, self.dataTypeDownButton)

    local pathEcu = (page == PAGE.FUNCTIONS or page == PAGE.CODES or page == PAGE.MEASUREMENTS or page == PAGE.ACTUATION
        or page == PAGE.ECU_MAINTENANCE) and self.ecu or nil
    local pathVehicle = isTargetPage and target or page ~= PAGE.HOME and page ~= PAGE.BROWSER and self.browsedVehicle or nil
    setText(self.pathText, isHome and "" or getPath(pathVehicle ~= nil and getCategory(pathVehicle) or self.category, pathVehicle, pathEcu))
    self.backButton:setDisabled(isHome)
    local isSelection = self:getIsSystemSelection()
    local isConnected = not isSelection and self.ecu ~= nil and target ~= nil
    self.connectButton:setVisible(not isHome and page ~= PAGE.BROWSER)
    setText(self.connectButton, g_i18n:getText(isConnected and "rms_diagnostic_disconnect" or "rms_diagnostic_connect"))
    self.connectButton:setDisabled(isPlugging or isSelection and self:getSelectedSystem() == nil or not isSelection and not isConnected)
    self.autoButton:setVisible(isHome)
    self.manualTag:setVisible(isHome)
    self.manualText:setVisible(isHome)
    self.cableIcon:setImageColor(nil, unpack(getPaletteColor(target ~= nil and "rms_diagColorGreen" or "rms_diagColorLine")))

    local licenceDays = RMS_DiagnosticTool.getLicenceDays(self.tool)
    local isLicenceValid = licenceDays > 0
    setText(self.licenceText, isLicenceValid and string.format(g_i18n:getText("rms_diagnostic_licence_days"), licenceDays)
        or g_i18n:getText("rms_diagnostic_licence_expired"))
    self.renewButton:setVisible(not isLicenceValid)
    setText(self.renewButton, string.format(g_i18n:getText("rms_diagnostic_licence_renew"),
        g_i18n:formatMoney(RMS_DiagnosticTool.getLicencePrice(), 0, true, true)))
    local environment = g_currentMission.environment
    setText(self.timeText, string.format("%02d:%02d", environment.currentHour, environment.currentMinute))

    local tileIds = {}
    for _, tile in ipairs(self.tiles or {}) do
        table.insert(tileIds, tile.id)
    end
    local focusParts = { page, tostring(isLicenceValid), tostring(self.isCodeDetail), tostring(self.isMeasureDisplay),
        tostring(self.isActuationOpen), tostring(self.isRegenerationOpen), tostring(target ~= nil), tostring(#self.symptoms > 0),
        tostring(self.freezeTab:getIsDisabled()), tostring(self.troubleshootingTab:getIsDisabled()), table.concat(tileIds, ","),
        tostring(hasReport), tostring(self.keyboardButton:getIsDisabled()), tostring(self.connectButton:getIsDisabled()),
        tostring(self.progressPanel:getIsVisible()),
        tostring(#self.models > 0), tostring(#self.systems > 0), tostring(#self.rows > 0), tostring(#self.measureRows > 0),
        tostring(#self.maintenanceRows > 0), tostring(#self.symptomRows > 0), tostring(#self.dataTypes > 0), tostring(#self.dataRows > 0),
        tostring(#self.specialRows > 0) }
    for _, button in ipairs(actions) do
        table.insert(focusParts, tostring(button))
    end
    local focusKey = table.concat(focusParts, "|")
    if focusKey ~= self.focusKey then
        self.focusKey = focusKey
        self:updateFocusLinks()
    end
    self:hideButtonFocus()
end

---Hides the focus of a button the mouse does not point at, the focus manager keeping it for the keys
function RMS_DiagnosticScreen:hideButtonFocus()
    local focused = FocusManager:getFocusedElement()
    if self.isMouseUsed and focused ~= nil and focused.typeName == "Button" and not focused.inputEntered
        and not self.dialogPanel:getIsVisible() then
        FocusManager:unsetFocus(focused)
    end
end

---Links the focus over the menu, the page and the action bar
function RMS_DiagnosticScreen:updateFocusLinks()
    if self.dialogPanel:getIsVisible() then
        FocusManager:linkElements(self.dialogAcceptButton, FocusManager.RIGHT, self.dialogCancelButton)
        FocusManager:linkElements(self.dialogCancelButton, FocusManager.LEFT, self.dialogAcceptButton)
        return
    end
    if self.progressPanel:getIsVisible() then
        -- the detection window holds the controller as its shade holds the mouse
        for _, direction in ipairs({ FocusManager.TOP, FocusManager.BOTTOM, FocusManager.LEFT, FocusManager.RIGHT }) do
            FocusManager:linkElements(self.progressShade, direction, self.progressShade)
        end
        self.focusEntry = self.progressShade
        FocusManager:setFocus(self.progressShade)
        return
    end
    local page = self.page
    local columns = {}
    local preferred
    if page == PAGE.HOME then
        columns = { { { self.categoryTractorButton, self.categoryHarvestButton, self.categoryImplementButton } } }
        preferred = self.categoryTractorButton
    else
        local menu = { { self.menuHeaderButton } }
        for _, button in ipairs({ self.menuMaintenanceButton, self.menuVehicleDataButton, self.menuSymptomButton, self.menuRepairTimesButton }) do
            if not button:getIsDisabled() then
                table.insert(menu, { button })
            end
        end
        table.insert(columns, menu)
        if page == PAGE.SYSTEMS or page == PAGE.SCAN or page == PAGE.SPECIAL then
            table.insert(columns, { { self.navSystemsButton }, { self.navScanButton }, { self.navSpecialButton } })
        end
        local content = {}
        if page == PAGE.BROWSER then
            table.insert(columns, { { self.familyList } })
            content, preferred = { { self.browserSearch }, { self.modelList } }, self.modelList
        elseif page == PAGE.SYSTEMS then
            table.insert(columns, { { self.typeList } })
            content, preferred = { { self.systemsSearch }, { self.systemList } }, self.systemList
        elseif page == PAGE.SPECIAL then
            table.insert(columns, { { self.specialTypeList } })
            content, preferred = { { self.specialSearch }, { self.specialList } }, self.specialList
        elseif page == PAGE.SCAN then
            content, preferred = { { self.collapseButton, self.scanSearch }, { self.codeList } }, self.codeList
        elseif page == PAGE.FUNCTIONS then
            content = { { self.functionsSearch } }
            for index = 1, #(self.tiles or {}), TILE_COLUMNS do
                local line = {}
                for offset = 0, TILE_COLUMNS - 1 do
                    table.insert(line, self.tiles[index + offset])
                end
                table.insert(content, line)
            end
            preferred = self.tiles ~= nil and self.tiles[1] or nil
        elseif page == PAGE.CODES then
            if self.isCodeDetail then
                content = { { self.freezeTab, self.helpTab, self.troubleshootingTab } }
                preferred = self.helpTab
            else
                content, preferred = { { self.ecuCodeList } }, self.ecuCodeList
            end
        elseif page == PAGE.MEASUREMENTS then
            if not self.isMeasureDisplay then
                table.insert(columns, { { self.groupList } })
                content, preferred = { { self.measureSearch }, { self.selectAllButton }, { self.measureList } }, self.measureList
            end
        elseif page == PAGE.ACTUATION then
            if self.isActuationOpen then
                content, preferred = { { self.deactivateButton, self.activateButton } }, self.activateButton
            else
                content, preferred = { { self.componentList } }, self.componentList
            end
        elseif page == PAGE.ECU_MAINTENANCE then
            if not self.isRegenerationOpen then
                content, preferred = { { self.actionList } }, self.actionList
            end
        elseif page == PAGE.MAINTENANCE then
            table.insert(columns, { { self.maintenanceList } })
            content, preferred = { { self.maintenanceSearch } }, self.maintenanceList
        elseif page == PAGE.SYMPTOMS then
            table.insert(columns, { { self.symptomSearch }, { self.symptomList } })
            content, preferred = { { self.guideList } }, self.symptomList
        elseif page == PAGE.REPORT then
            content, preferred = { { self.reportList } }, self.reportList
        elseif page == PAGE.VEHICLE_DATA then
            table.insert(columns, { { self.technicalTab }, { self.dataTypeList } })
            content, preferred = { { self.repairTimesTab }, { self.vehicleDataSearch }, { self.dataList } }, self.dataTypeList
        end
        if #content > 0 then
            table.insert(columns, content)
        end
        local actions = {}
        for _, button in ipairs(self.shownActions or {}) do
            table.insert(actions, { button })
        end
        if not self.actionReportButton:getIsDisabled() then
            table.insert(actions, { self.actionReportButton })
        end
        if #actions > 0 then
            table.insert(columns, actions)
        end
        preferred = preferred or self.menuHeaderButton
    end
    if self.renewButton:getIsVisible() then
        table.insert(columns, { { self.renewButton } })
    end
    local top = page == PAGE.HOME and self.autoButton or self.connectButton:getIsVisible() and self.connectButton or self.homeButton
    self.focusEntry = RMS_Utils.linkFocusColumns(top, columns, preferred)
    FocusManager:linkElements(top, FocusManager.BOTTOM, self.focusEntry)
    local tools = {}
    for _, button in ipairs({ self.reportButton, self.keyboardButton, self.minimizeButton }) do
        if not button:getIsDisabled() then
            table.insert(tools, button)
        end
    end
    for index, button in ipairs(tools) do
        FocusManager:linkElements(button, FocusManager.LEFT, tools[index - 1])
        FocusManager:linkElements(button, FocusManager.RIGHT, tools[index + 1])
        FocusManager:linkElements(button, FocusManager.TOP, nil)
        FocusManager:linkElements(button, FocusManager.BOTTOM, self.focusEntry)
    end
    FocusManager:linkElements(top, FocusManager.TOP, tools[#tools])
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

---
function RMS_DiagnosticScreen:getNumberOfItemsInSection(list, section)
    local counts = {
        [self.familyList] = #self.families, [self.modelList] = #self.models, [self.typeList] = 2, [self.systemList] = #self.systems,
        [self.codeList] = #self.rows, [self.ecuCodeList] = #self.ecuRows, [self.groupList] = #self.groups,
        [self.measureList] = #self.measureRows, [self.componentList] = #self.controllerActuations, [self.actionList] = 1,
        [self.maintenanceList] = #self.maintenanceRows, [self.symptomList] = #self.symptomRows, [self.guideList] = #self.guideRows,
        [self.reportList] = #self.reportRows, [self.dataTypeList] = #self.dataTypes, [self.dataList] = #self.dataRows,
        [self.specialTypeList] = 2, [self.specialList] = #self.specialRows
    }
    return counts[list] or 0
end

---
function RMS_DiagnosticScreen:getCellTypeForItemInSection(list, section, index)
    if list == self.codeList then
        local row = self.rows[index]
        return row ~= nil and row.entry ~= nil and "codeRow" or "systemRow"
    end
    local cellTypes = {
        [self.familyList] = "familyRow", [self.modelList] = "modelRow", [self.typeList] = "typeRow", [self.systemList] = "systemSelectRow",
        [self.ecuCodeList] = "ecuCodeRow", [self.groupList] = "groupRow", [self.measureList] = "measureRow",
        [self.componentList] = "componentRow", [self.actionList] = "actionRow", [self.maintenanceList] = "maintenanceRow",
        [self.symptomList] = "symptomRow", [self.guideList] = "guideLineRow", [self.reportList] = "reportRow",
        [self.dataTypeList] = "dataTypeRow", [self.dataList] = "dataRow", [self.specialTypeList] = "typeRow", [self.specialList] = "specialRow"
    }
    return cellTypes[list]
end

---Writes a code row of the scan or of a controller's fault code reading
-- @param table cell row
-- @param table row row with its entry and controller
-- @param boolean hasHelp true when the row has the help button
function RMS_DiagnosticScreen:populateCodeRow(cell, row, hasHelp)
    local entry = row.entry
    cell:getAttribute("codeIcon"):setImageSlice(nil, entry.isActive and "rms_Diagnostic.faultActive" or "rms_Diagnostic.faultInactive")
    cell:getAttribute("codeNumber"):setText(entry.spn ~= nil and string.format("%d.%02d", entry.spn, entry.fmi) or "")
    cell:getAttribute("codeCount"):setText(entry.count ~= nil and "x" .. entry.count or "")
    cell:getAttribute("codeText"):setText(getCodeText(entry))
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    local hasTroubleshooting = target ~= nil and RMS_DiagnosticTool.getIsLicenceValid(self.tool)
        and RMS_DiagnosticTool.getTroubleshooting(target, entry) ~= nil
    local info = cell:getAttribute("codeInfoButton")
    info:setVisible(entry.freeze ~= nil)
    info.onClickCallback = function()
        self:openCode(row, DETAIL_TAB.FREEZE)
    end
    local troubleshooting = cell:getAttribute("codeTroubleshootingButton")
    troubleshooting:setVisible(hasTroubleshooting)
    troubleshooting.onClickCallback = function()
        self:openCode(row, DETAIL_TAB.TROUBLESHOOTING)
    end
    if hasHelp then
        cell:getAttribute("codeHelpButton").onClickCallback = function()
            self:openCode(row, DETAIL_TAB.HELP)
        end
    end
end

---
function RMS_DiagnosticScreen:populateCellForItemInSection(list, section, index, cell)
    local rowLine = cell:getAttribute("rowLine")
    if rowLine ~= nil then
        -- a row covers the bottom edge of the row above
        rowLine:setVisible(index > 1)
    end
    cell:getAttribute("rowEndLine"):setVisible(index == self:getNumberOfItemsInSection(list, section))
    if list == self.familyList then
        cell:getAttribute("familyName"):setText(self.families[index])
    elseif list == self.modelList then
        local machine = self.models[index]
        cell:getAttribute("machineName"):setText(machine.vehicle:getFullName())
        cell:getAttribute("machineDistance"):setText(machine.distanceText)
        local state = cell:getAttribute("machineState")
        state:setText(g_i18n:getText("rms_diagnostic_state_" .. machine.reason))
        state:setTextColor(unpack(getPaletteColor(MACHINE_STATE_COLORS[machine.reason] or "rms_diagColorTextGrey")))
    elseif list == self.typeList or list == self.specialTypeList then
        cell:getAttribute("typeName"):setText(utf8ToUpper(g_i18n:getText(index == 1 and "rms_diagnostic_all" or "rms_diagnostic_main_systems")))
        cell:getAttribute("typeCheck"):setImageSlice(nil, index == self.systemsType and "rms_Diagnostic.checkboxOn"
            or "rms_Diagnostic.checkboxOff")
    elseif list == self.systemList then
        cell:getAttribute("systemSelectName"):setText(getEcuName(self.systems[index]))
    elseif list == self.specialList then
        local specialFunction = self.specialRows[index]
        cell:getAttribute("specialIcon"):setImageSlice(nil, specialFunction.icon)
        cell:getAttribute("specialName"):setText(specialFunction.name)
    elseif list == self.dataTypeList then
        cell:getAttribute("dataTypeName"):setText(self.dataTypes[index].name)
    elseif list == self.dataList then
        local row = self.dataRows[index]
        cell:getAttribute("dataLabel"):setText(row[1])
        cell:getAttribute("dataValue"):setText(row[2])
    elseif list == self.ecuCodeList then
        self:populateCodeRow(cell, self.ecuRows[index], true)
    elseif list == self.groupList then
        local group = self.groups[index]
        cell:getAttribute("groupName"):setText(group and g_i18n:getText("rms_diagnostic_group_" .. group)
            or utf8ToUpper(g_i18n:getText("rms_diagnostic_all")))
        local unticked = self.groupUnticked[self.ecu]
        local isTicked = group and unticked[group] == nil or not group and next(unticked) == nil
        cell:getAttribute("groupCheck"):setImageSlice(nil, isTicked and "rms_Diagnostic.checkboxOn" or "rms_Diagnostic.checkboxOff")
    elseif list == self.measureList then
        local measurement = self.measureRows[index]
        local isSelected = self.measureSelection[self.ecu][measurement.name] == true
        cell:getAttribute("measureName"):setText(utf8ToUpper(measurement.name))
        cell:getAttribute("measureCheck"):setImageSlice(nil, isSelected and "rms_Diagnostic.checkboxOn" or "rms_Diagnostic.checkboxOff")
    elseif list == self.componentList then
        local actuation = self.controllerActuations[index]
        cell:getAttribute("componentName"):setText(utf8ToUpper(RMS_Utils.getBreakdownPartName(actuation.definition.faultId, self.listsTarget)))
    elseif list == self.actionList then
        cell:getAttribute("actionName"):setText(utf8ToUpper(g_i18n:getText("rms_diagnostic_regeneration")))
    elseif list == self.maintenanceList then
        local row = self.maintenanceRows[index]
        cell:getAttribute("maintenanceName"):setText(row.name)
        local progress = cell:getAttribute("maintenanceProgress")
        progress:setText(row.isRecommended and string.format("%s · %s", row.progress, g_i18n:getText("rms_machine_state_recommended")) or row.progress)
        progress:setTextColor(unpack(getPaletteColor(row.isOverdue and "rms_diagColorRed" or "rms_diagColorTextGrey")))
    elseif list == self.symptomList then
        local symptom = self.symptomRows[index]
        cell:getAttribute("symptomName"):setText(g_i18n:getText("rms_diagnostic_symptom_" .. symptom.definition.name))
        cell:getAttribute("symptomEcu"):setText(getEcuName(symptom.ecu))
    elseif list == self.guideList then
        local row = self.guideRows[index]
        cell:getAttribute("guideLabel"):setText(row.label)
        local value = cell:getAttribute("guideValue")
        value:setText(row.value)
        value:setTextColor(unpack(getPaletteColor(row.isFound and "rms_diagColorRed" or "rms_diagColorTextGrey")))
    elseif list == self.reportList then
        local row = self.reportRows[index]
        local entry = row.entry
        cell:getAttribute("reportDate"):setText(entry ~= nil and RMS_Utils.formatMaintenanceLogDate(entry) or "")
        cell:getAttribute("reportHours"):setText(entry ~= nil and RMS_Utils.formatLogHours(entry.stateThen) or "")
        cell:getAttribute("reportHeading"):setText(entry ~= nil and (RMS_Utils.getLogTypePresentation(entry)) or "")
        cell:getAttribute("reportCodes"):setText(row.code)
    elseif list == self.codeList then
        local row = self.rows[index]
        if row.entry ~= nil then
            self:populateCodeRow(cell, row, false)
            return
        end
        cell:getAttribute("systemTitle"):setText(getEcuName(row.ecu))
        local hasCodes = #row.codes > 0
        local box = cell:getAttribute("systemBox")
        box:setVisible(hasCodes)
        box.onClickCallback = function()
            self.collapsed[row.ecu] = not self.collapsed[row.ecu] or nil
            self.refreshTimer = 0
        end
        cell:getDescendantByName("systemBoxIcon"):setImageSlice(nil, row.isCollapsed and "rms_Diagnostic.boxPlus" or "rms_Diagnostic.boxMinus")
        local state = cell:getAttribute("systemState")
        state:setVisible(not hasCodes)
        state:setText(g_i18n:getText(row.isAnswered and "rms_diagnostic_no_fault"
            or row.isQuerying and "rms_diagnostic_querying" or "rms_diagnostic_waiting"))
        state:setTextColor(unpack(getPaletteColor(row.isAnswered and "rms_diagColorGreenDark" or "rms_diagColorTextGrey")))
        local warning = cell:getAttribute("systemWarning")
        warning:setVisible(hasCodes)
        warning:setImageSlice(nil, row.hasActive and "rms_Diagnostic.warning" or "rms_Diagnostic.warningInactive")
        cell:getAttribute("systemEcuData"):setVisible(hasCodes)
        cell:getAttribute("systemCount"):setVisible(hasCodes)
        cell:getAttribute("systemCount"):setText("x" .. #row.codes)
        local trash = cell:getAttribute("systemTrash")
        trash:setVisible(row.hasStored == true)
        trash.onClickCallback = function()
            self:askClear(row.ecu)
        end
    end
end

---
function RMS_DiagnosticScreen:onListSelectionChanged(list, section, index)
    if list == self.familyList then
        self.brand = index > 1 and self.families[index] or nil
    elseif list == self.typeList or list == self.specialTypeList then
        self.systemsType = index
    end
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickModel(list, section, index)
    local machine = self.models[index]
    if machine == nil then
        return
    end
    if machine.reason == "plugged" then
        self.browsedVehicle = machine.vehicle
        self.systemsVehicle = nil
        self:showPage(PAGE.SYSTEMS)
    else
        self:askPlug(machine, PAGE.SYSTEMS)
    end
end

---
function RMS_DiagnosticScreen:onClickScanRow(list, section, index)
    local row = self.rows[index]
    if row ~= nil and row.entry ~= nil then
        self:openCode(row, DETAIL_TAB.HELP)
    end
end

---
function RMS_DiagnosticScreen:onClickEcuCode(list, section, index)
    self.isCodeDetail = true
    self.refreshTimer = 0
end

---Opens the fault code reading of a code's controller on the detail of the code
-- @param table row row with its entry and controller
-- @param integer tab DETAIL_TAB shown first
function RMS_DiagnosticScreen:openCode(row, tab)
    self.codeReturnPage = self.page == PAGE.SCAN and PAGE.SCAN or nil
    self.ecu = row.ecu
    self.detailTab = tab
    self.isCodeDetail = false
    self:showPage(PAGE.CODES)
    self:readMemory()
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    if target ~= nil then
        self:refreshCodesPage(target)
        for index, ecuRow in ipairs(self.ecuRows) do
            if ecuRow.entry.spn == row.entry.spn and ecuRow.entry.fmi == row.entry.fmi and ecuRow.entry.faultId == row.entry.faultId then
                self.ecuCodeList:setSelectedItem(1, index, false, true)
                self.isCodeDetail = true
            end
        end
    end
end

---
function RMS_DiagnosticScreen:onClickMeasureRow(list, section, index)
    local measurement = self.measureRows[index]
    if measurement ~= nil then
        local selection = self.measureSelection[self.ecu]
        selection[measurement.name] = not selection[measurement.name] or nil
        self.refreshTimer = 0
    end
end

---
function RMS_DiagnosticScreen:onClickGroupRow(list, section, index)
    local unticked = self.groupUnticked[self.ecu]
    local group = self.groups[index]
    if group then
        unticked[group] = not unticked[group] or nil
    elseif next(unticked) ~= nil then
        self.groupUnticked[self.ecu] = {}
    else
        for groupIndex = 2, #self.groups do
            unticked[self.groups[groupIndex]] = true
        end
    end
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickSelectAllMeasurements()
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    if target == nil then
        return
    end
    local measurements = RMS_DiagnosticTool.getMeasurements(target, self.ecu)
    local selection = self.measureSelection[self.ecu]
    local isAll = true
    for _, measurement in ipairs(measurements) do
        isAll = isAll and selection[measurement.name] == true
    end
    for _, measurement in ipairs(measurements) do
        selection[measurement.name] = not isAll or nil
    end
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickDisplayMeasurements()
    self.isMeasureDisplay = true
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickComponent(list, section, index)
    self.isActuationOpen = true
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickRegenerationEntry(list, section, index)
    self.isRegenerationOpen = true
    self.refreshTimer = 0
end

---Shows a page at once, giving up the page a plugging was to open
-- @param integer page PAGE to show
function RMS_DiagnosticScreen:showPage(page)
    self:cancelPlugWait()
    self.page = page
    self.refreshTimer = 0
end

---Gives up the page a plugging was to open
function RMS_DiagnosticScreen:cancelPlugWait()
    self.plugVehicle, self.pendingPage, self.plugConfirmTime = nil, nil, nil
end

---Called when the server has plugged the PC into the machine asked
function RMS_DiagnosticScreen:confirmPlug()
    if self.plugVehicle ~= nil then
        self.plugConfirmTime = g_currentMission.time
    end
end

---Opens the vehicle browser on a family of machines
-- @param string category family of machines
function RMS_DiagnosticScreen:openCategory(category)
    self.category, self.brand = category, nil
    self.familiesSignature = nil
    self:showPage(PAGE.BROWSER)
end

---
function RMS_DiagnosticScreen:onClickCategoryTractor()
    self:openCategory(CATEGORIES[1])
end

---
function RMS_DiagnosticScreen:onClickCategoryHarvest()
    self:openCategory(CATEGORIES[2])
end

---
function RMS_DiagnosticScreen:onClickCategoryImplement()
    self:openCategory(CATEGORIES[3])
end

---Plugs the PC into a machine and opens a page once it is plugged
-- @param table vehicle machine
-- @param integer page PAGE to open once plugged
function RMS_DiagnosticScreen:plug(vehicle, page)
    self.plugVehicle, self.pendingPage = vehicle, page
    self.collapsed = {}
    RMS_DiagnosticRequestEvent.send(self.tool, vehicle, RMS_DiagnosticTool.ACTION.PLUG, page == PAGE.SCAN and RMS_DiagnosticTool.PLUG_AND_SCAN or nil,
        RMS_DiagnosticTool.getTarget(self.tool))
end

---Asks before plugging the PC into a machine in reach, or says why it may not be plugged
-- @param table machine machine in reach, with why the PC can or cannot be plugged into it
-- @param integer page PAGE to open once plugged
function RMS_DiagnosticScreen:askPlug(machine, page)
    local vehicle = machine.vehicle
    if machine.reason ~= "ok" then
        self:showMessage(vehicle:getFullName() .. "\n" .. g_i18n:getText("rms_diagnostic_state_" .. machine.reason), true)
        return
    end
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    local text = target ~= nil and string.format(g_i18n:getText("rms_diagnostic_plug_move"), target:getFullName(), vehicle:getFullName())
        or string.format(g_i18n:getText("rms_diagnostic_plug_confirm"), vehicle:getFullName())
    self:showDialog(text, function()
        self:plug(vehicle, page)
    end, true)
end

---
function RMS_DiagnosticScreen:onClickAuto()
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    if target ~= nil then
        self.browsedVehicle, self.category = target, getCategory(target)
        self:showPage(PAGE.SCAN)
        self:startScanIfNeeded(target)
        return
    end
    local machines = getMachines(self.tool)
    for _, machine in ipairs(machines) do
        if machine.reason == "ok" then
            self:askPlug(machine, PAGE.SCAN)
            return
        end
    end
    if machines[1] ~= nil then
        self:askPlug(machines[1], PAGE.SCAN)
    else
        self:showMessage(g_i18n:getText("rms_diagnostic_no_machine"), true)
    end
end

---
function RMS_DiagnosticScreen:onClickConnectSystem()
    local ecu = self:getSelectedSystem()
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    -- the scan lists the machine plugged at the last refresh
    local vehicle = self.page == PAGE.SCAN and self.shownTarget or self.browsedVehicle
    if ecu == nil or vehicle == nil then
        return
    end
    if target ~= vehicle then
        self:showMessage(g_i18n:getText("rms_diagnostic_error_unplugged"))
        return
    end
    local specialFunction = self.page == PAGE.SPECIAL and self.specialRows[self.specialList.selectedIndex] or nil
    if ecu ~= self.ecu or specialFunction ~= nil then
        self:releaseActuation(specialFunction ~= nil and specialFunction.actuation ~= nil and specialFunction.actuation.index or nil)
    end
    self.isCodeDetail, self.isMeasureDisplay, self.isActuationOpen, self.isRegenerationOpen = false, false, false, false
    self.functionsReturnPage = self.page
    self.ecuTarget, self.ecu = target, ecu
    if specialFunction == nil then
        self:showPage(PAGE.FUNCTIONS)
    elseif specialFunction.actuation ~= nil then
        -- the shortcut before may have opened the same controller
        self.componentsEcu, self.pendingComponent, self.isActuationOpen = nil, specialFunction.actuation.index, true
        self:showPage(PAGE.ACTUATION)
    else
        self.isRegenerationOpen = true
        self:showPage(PAGE.ECU_MAINTENANCE)
    end
end

---Tells whether the button of the navigation bar connects to a controller
-- @return boolean isSelection true when it connects, false when it disconnects
function RMS_DiagnosticScreen:getIsSystemSelection()
    return self.page == PAGE.SYSTEMS or self.page == PAGE.SCAN or self.page == PAGE.SPECIAL
end

---
function RMS_DiagnosticScreen:onClickConnect()
    if self:getIsSystemSelection() then
        self:onClickConnectSystem()
    elseif self.ecu ~= nil then
        self:onClickDisconnectSystem()
    end
end

---Gives the component the PC is testing back to its controller, unless it is the one kept
-- @param integer? keptIndex component whose test goes on
function RMS_DiagnosticScreen:releaseActuation(keptIndex)
    local test = self.tool[RMS_DiagnosticTool.SPEC_TABLE_NAME].actuation
    if test == nil or test.index == keptIndex then
        return
    end
    for _, actuation in ipairs(self.actuations) do
        if actuation.index == test.index then
            RMS_DiagnosticRequestEvent.send(self.tool, self.shownTarget, RMS_DiagnosticTool.ACTION.DEACTIVATE, actuation.definition.id)
        end
    end
end

---Ends the dialogue with the connected controller, the cable staying plugged
function RMS_DiagnosticScreen:onClickDisconnectSystem()
    self:releaseActuation()
    local page = self.page
    self.ecu = nil
    self.isCodeDetail, self.isMeasureDisplay, self.isActuationOpen, self.isRegenerationOpen = false, false, false, false
    if page == PAGE.FUNCTIONS or page == PAGE.CODES or page == PAGE.MEASUREMENTS or page == PAGE.ACTUATION or page == PAGE.ECU_MAINTENANCE then
        self:showPage(self.functionsReturnPage or PAGE.SCAN)
    end
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickNavBack()
    self:cancelPlugWait()
    local page = self.page
    if page == PAGE.CODES and self.isCodeDetail then
        self.isCodeDetail = false
        self.page = self.codeReturnPage or page
        self.codeReturnPage = nil
    elseif page == PAGE.MEASUREMENTS and self.isMeasureDisplay then
        self.isMeasureDisplay = false
    elseif page == PAGE.ACTUATION and self.isActuationOpen then
        self.isActuationOpen = false
    elseif page == PAGE.ECU_MAINTENANCE and self.isRegenerationOpen then
        self.isRegenerationOpen = false
    elseif page == PAGE.CODES or page == PAGE.MEASUREMENTS or page == PAGE.ACTUATION or page == PAGE.ECU_MAINTENANCE then
        self.page = PAGE.FUNCTIONS
    elseif page == PAGE.FUNCTIONS then
        self.page = self.functionsReturnPage or PAGE.SYSTEMS
    elseif page == PAGE.SCAN or page == PAGE.SPECIAL then
        self.page = PAGE.SYSTEMS
    elseif page == PAGE.SYSTEMS then
        self.page = PAGE.BROWSER
    elseif MENU_PAGES[page] then
        self.page = self.returnPage or PAGE.SCAN
    else
        self.page = PAGE.HOME
    end
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickHome()
    self:showPage(PAGE.HOME)
end

---
function RMS_DiagnosticScreen:onClickMenuHeader()
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    self:showPage(self.ecu ~= nil and target ~= nil and PAGE.FUNCTIONS or self.browsedVehicle ~= nil and PAGE.SYSTEMS or PAGE.HOME)
end

---
function RMS_DiagnosticScreen:onClickSystemsPage()
    self:showPage(PAGE.SYSTEMS)
end

---
function RMS_DiagnosticScreen:onClickSpecialPage()
    self:showPage(PAGE.SPECIAL)
end

---
function RMS_DiagnosticScreen:onClickScanPage()
    local target = RMS_DiagnosticTool.getTarget(self.tool)
    if self.browsedVehicle ~= nil and target ~= self.browsedVehicle then
        self:showMessage(g_i18n:getText("rms_diagnostic_error_unplugged"))
        return
    end
    self:showPage(PAGE.SCAN)
    if target ~= nil then
        self:startScanIfNeeded(target)
    end
end

---Starts the scan of the plugged machine when it never ran or was interrupted
-- @param table target machine plugged into
function RMS_DiagnosticScreen:startScanIfNeeded(target)
    local SCAN = RMS_DiagnosticTool.SCAN
    local state = self.tool[RMS_DiagnosticTool.SPEC_TABLE_NAME].scanState
    if (state == SCAN.NONE or state == SCAN.INTERRUPTED) and RMS_DiagnosticTool.getIsPowered(target) then
        RMS_DiagnosticRequestEvent.send(self.tool, target, RMS_DiagnosticTool.ACTION.SCAN, RMS_DiagnosticTool.SCAN_IF_NEEDED)
    end
end

---
function RMS_DiagnosticScreen:onClickCollapseAll()
    if next(self.collapsed) ~= nil then
        self.collapsed = {}
    else
        for _, ecu in ipairs(self.controllers or {}) do
            self.collapsed[ecu] = true
        end
    end
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickTileRead()
    self.isCodeDetail, self.codeReturnPage = false, nil
    self:showPage(PAGE.CODES)
    self:readMemory()
end

---Asks the connected controller of the shown machine for what it reads now
function RMS_DiagnosticScreen:readMemory()
    if self.shownTarget ~= nil and RMS_DiagnosticTool.getIsPowered(self.shownTarget) then
        RMS_DiagnosticRequestEvent.send(self.tool, self.shownTarget, RMS_DiagnosticTool.ACTION.READ, self.ecu)
    end
end

---
function RMS_DiagnosticScreen:onClickTileClear()
    self:askClear(self.ecu)
end

---Opens a page of the diagnostics menu, remembering the page it is opened from
-- @param integer page PAGE to open
function RMS_DiagnosticScreen:openMenuPage(page)
    if not MENU_PAGES[self.page] then
        self.returnPage = self.page
    end
    self:showPage(page)
end

---
function RMS_DiagnosticScreen:onClickMaintenancePage()
    self:openMenuPage(PAGE.MAINTENANCE)
end

---Opens the vehicle data on one of its tabs
-- @param integer tab DATA_TAB shown
function RMS_DiagnosticScreen:openVehicleData(tab)
    self.dataTab = tab
    self:openMenuPage(PAGE.VEHICLE_DATA)
end

---
function RMS_DiagnosticScreen:onClickVehicleDataPage()
    self:openVehicleData(DATA_TAB.TECHNICAL)
end

---
function RMS_DiagnosticScreen:onClickRepairTimesPage()
    self:openVehicleData(DATA_TAB.REPAIR)
end

---
function RMS_DiagnosticScreen:onClickTechnicalTab()
    self.dataTab = DATA_TAB.TECHNICAL
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickRepairTimesTab()
    self.dataTab = DATA_TAB.REPAIR
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickSymptomPage()
    self:openMenuPage(PAGE.SYMPTOMS)
end

---
function RMS_DiagnosticScreen:onClickMeasurementPage()
    self.isMeasureDisplay = false
    self:showPage(PAGE.MEASUREMENTS)
end

---
function RMS_DiagnosticScreen:onClickActuationPage()
    self.isActuationOpen = false
    self:showPage(PAGE.ACTUATION)
end

---
function RMS_DiagnosticScreen:onClickEcuMaintenancePage()
    self.isRegenerationOpen = false
    self:showPage(PAGE.ECU_MAINTENANCE)
end

---
function RMS_DiagnosticScreen:onClickRenew()
    RMS_DiagnosticRequestEvent.send(self.tool, nil, RMS_DiagnosticTool.ACTION.RENEW)
end

---
function RMS_DiagnosticScreen:onClickScan()
    RMS_DiagnosticRequestEvent.send(self.tool, self.shownTarget, RMS_DiagnosticTool.ACTION.SCAN)
end

---
function RMS_DiagnosticScreen:onClickClearAction()
    self:askClear(self.page == PAGE.CODES and self.ecu or nil)
end

---
function RMS_DiagnosticScreen:onClickFreezeTab()
    self.detailTab = DETAIL_TAB.FREEZE
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickHelpTab()
    self.detailTab = DETAIL_TAB.HELP
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickTroubleshootingTab()
    self.detailTab = DETAIL_TAB.TROUBLESHOOTING
    self.refreshTimer = 0
end

---Shows the warning or the information window of the PC
-- @param string text text of the window
-- @param function? action what ACCEPT does, nil for a plain message
-- @param boolean? isInformation true for an information instead of a warning
function RMS_DiagnosticScreen:showDialog(text, action, isInformation)
    self.dialogAction = action
    self.dialogTarget = RMS_DiagnosticTool.getTarget(self.tool)
    setText(self.dialogText, text)
    setText(self.dialogTitle, g_i18n:getText(isInformation and "rms_diagnostic_information" or "rms_diagnostic_warning"))
    self.dialogIcon:setImageSlice(nil, isInformation and "rms_Diagnostic.dialogInfo" or "rms_Diagnostic.dialogWarning")
    self.dialogCancelButton:setVisible(action ~= nil)
    self.dialogButtons:invalidateLayout()
    self.progressPanel:setVisible(false)
    self.dialogPanel:setVisible(true)
    self.focusKey = nil
    self:updateFocusLinks()
    FocusManager:setFocus(self.dialogAcceptButton)
end

---Asks before clearing the inactive codes of a controller, or of all
-- @param string? ecu controller, nil for all
function RMS_DiagnosticScreen:askClear(ecu)
    local target = self.shownTarget
    if RMS_DiagnosticTool.getTarget(self.tool) ~= target then
        return
    end
    self:showDialog(g_i18n:getText(ecu ~= nil and "rms_diagnostic_clear_warning" or "rms_diagnostic_clear_warning_all"), function()
        RMS_DiagnosticRequestEvent.send(self.tool, target, RMS_DiagnosticTool.ACTION.CLEAR, ecu)
    end)
end

---Shows a reply of the PC
-- @param string text text of the reply
-- @param boolean? isInformation true for an information instead of a warning
function RMS_DiagnosticScreen:showMessage(text, isInformation)
    self:showDialog(text, nil, isInformation)
end

---
function RMS_DiagnosticScreen:onClickDialogAccept()
    local action, target = self.dialogAction, self.dialogTarget
    -- the reply of the server opens its own window
    self:onClickDialogCancel()
    if action ~= nil and RMS_DiagnosticTool.getTarget(self.tool) == target then
        action()
    end
end

---
function RMS_DiagnosticScreen:onClickDialogShade()
    -- a button without a callback lets the clicks through
end

---
function RMS_DiagnosticScreen:onClickDialogCancel()
    self.dialogAction = nil
    self.dialogPanel:setVisible(false)
    self.focusKey = nil
    self:updateFocusLinks()
    FocusManager:setFocus(self.focusEntry)
    self.refreshTimer = 0
end

---Sends the command that switches the open component on or off
-- @param boolean isOn true to switch it on
function RMS_DiagnosticScreen:sendActuation(isOn)
    local actuation = self.controllerActuations[self.componentList.selectedIndex]
    if actuation ~= nil then
        RMS_DiagnosticRequestEvent.send(self.tool, self.shownTarget, isOn and RMS_DiagnosticTool.ACTION.ACTIVATE or RMS_DiagnosticTool.ACTION.DEACTIVATE,
            actuation.definition.id)
    end
end

---
function RMS_DiagnosticScreen:onClickActivate()
    self:sendActuation(true)
end

---
function RMS_DiagnosticScreen:onClickDeactivate()
    self:sendActuation(false)
end

---
function RMS_DiagnosticScreen:onClickStartRegeneration()
    RMS_DiagnosticRequestEvent.send(self.tool, self.shownTarget, RMS_DiagnosticTool.ACTION.REGENERATE)
end

---
function RMS_DiagnosticScreen:onClickStopRegeneration()
    RMS_DiagnosticRequestEvent.send(self.tool, self.shownTarget, RMS_DiagnosticTool.ACTION.STOP_REGENERATION)
end

---
function RMS_DiagnosticScreen:onClickReport()
    self:openMenuPage(PAGE.REPORT)
end

---
function RMS_DiagnosticScreen:onClickKeyboard()
    local field = self.searchFields[self.page]
    if field ~= nil and field:getIsVisible() then
        FocusManager:setFocus(field)
        field:onFocusActivate()
    end
end

---
function RMS_DiagnosticScreen:onSearchChanged()
    self.refreshTimer = 0
end

---
function RMS_DiagnosticScreen:onClickFamilyUp()
    scrollColumn(self.familyList, -1)
end

---
function RMS_DiagnosticScreen:onClickFamilyDown()
    scrollColumn(self.familyList, 1)
end

---
function RMS_DiagnosticScreen:onClickTypeUp()
    scrollColumn(self.typeList, -1)
end

---
function RMS_DiagnosticScreen:onClickTypeDown()
    scrollColumn(self.typeList, 1)
end

---
function RMS_DiagnosticScreen:onClickSpecialTypeUp()
    scrollColumn(self.specialTypeList, -1)
end

---
function RMS_DiagnosticScreen:onClickSpecialTypeDown()
    scrollColumn(self.specialTypeList, 1)
end

---
function RMS_DiagnosticScreen:onClickDataTypeUp()
    scrollColumn(self.dataTypeList, -1)
end

---
function RMS_DiagnosticScreen:onClickDataTypeDown()
    scrollColumn(self.dataTypeList, 1)
end

---
function RMS_DiagnosticScreen:onClickGroupUp()
    scrollColumn(self.groupList, -1)
end

---
function RMS_DiagnosticScreen:onClickGroupDown()
    scrollColumn(self.groupList, 1)
end

---
function RMS_DiagnosticScreen:onClickMinimize()
    local searchField = self.searchFields[self.page]
    local actuation = self.isActuationOpen and self.controllerActuations[self.componentList.selectedIndex] or nil
    self.minimized[self.tool] = { target = self.shownTarget, page = self.page, ecu = self.ecu, browsedVehicle = self.browsedVehicle,
        category = self.category, code = self.isCodeDetail and self.ecuRows[self.ecuCodeList.selectedIndex] or nil,
        detailTab = self.detailTab, isMeasureDisplay = self.isMeasureDisplay, measureSelection = self.measureSelection,
        groupUnticked = self.groupUnticked, component = actuation ~= nil and actuation.index or nil,
        isRegenerationOpen = self.isRegenerationOpen, symptom = self.page == PAGE.SYMPTOMS and self.symptomList.selectedIndex or nil,
        maintenance = self.page == PAGE.MAINTENANCE and self.maintenanceList.selectedIndex or nil, returnPage = self.returnPage,
        brand = self.brand, systemsType = self.systemsType, dataTab = self.dataTab,
        dataType = self.page == PAGE.VEHICLE_DATA and self.dataTypeList.selectedIndex or nil,
        codeReturnPage = self.codeReturnPage, functionsReturnPage = self.functionsReturnPage, collapsed = self.collapsed,
        searchText = searchField ~= nil and searchField.text or "" }
    self:close()
end

---
function RMS_DiagnosticScreen:onClickBack()
    if self.shownTarget ~= nil and self.tool[RMS_DiagnosticTool.SPEC_TABLE_NAME].scanState == RMS_DiagnosticTool.SCAN.RUNNING then
        self.closedOnScan[self.tool] = self.shownTarget
    end
    self:close()
end

---
function RMS_DiagnosticScreen:inputEvent(action, value, eventUsed)
    if action == InputAction.MENU_BACK then
        if self.dialogPanel:getIsVisible() then
            self:onClickDialogCancel()
        else
            self:onClickMinimize()
        end
        return true
    end
    -- the axes report every frame, at rest too
    if math.abs(value) > math.max(g_analogStickHTolerance, g_analogStickVTolerance) then
        self.isMouseUsed = false
        local focused = FocusManager:getFocusedElement()
        if focused ~= nil and not focused:getIsFocused() and focused:canReceiveFocus() then
            focused:onFocusEnter()
        end
    end
    return RMS_DiagnosticScreen:superClass().inputEvent(self, action, value, eventUsed)
end

---
function RMS_DiagnosticScreen:mouseEvent(posX, posY, isDown, isUp, button, eventUsed)
    eventUsed = RMS_DiagnosticScreen:superClass().mouseEvent(self, posX, posY, isDown, isUp, button, eventUsed)
    -- the first position may come from the cursor being shown
    if self.mouseX ~= nil and (posX ~= self.mouseX or posY ~= self.mouseY) then
        self.isMouseUsed = true
        self:hideButtonFocus()
    end
    self.mouseX, self.mouseY = posX, posY
    return eventUsed
end

---Returns the lists of the screen
-- @return table lists lists
function RMS_DiagnosticScreen:getLists()
    return { self.familyList, self.modelList, self.typeList, self.systemList, self.specialTypeList, self.specialList, self.codeList,
        self.ecuCodeList, self.groupList, self.measureList, self.componentList, self.actionList, self.maintenanceList, self.dataTypeList,
        self.dataList, self.symptomList, self.guideList, self.reportList }
end

---
function RMS_DiagnosticScreen:onCreate()
    for _, list in ipairs(self:getLists()) do
        list:setDataSource(self)
        list:setDelegate(self)
    end
    self.minimized = setmetatable({}, { __mode = "k" })
    self.closedOnScan = setmetatable({}, { __mode = "k" })
    self.searchFields = { [PAGE.BROWSER] = self.browserSearch, [PAGE.SYSTEMS] = self.systemsSearch, [PAGE.SCAN] = self.scanSearch,
        [PAGE.FUNCTIONS] = self.functionsSearch, [PAGE.MEASUREMENTS] = self.measureSearch, [PAGE.MAINTENANCE] = self.maintenanceSearch,
        [PAGE.SYMPTOMS] = self.symptomSearch, [PAGE.VEHICLE_DATA] = self.vehicleDataSearch, [PAGE.SPECIAL] = self.specialSearch }
    self.searchHints = {}
    for _, field in pairs(self.searchFields) do
        self.searchHints[field] = self[field.id .. "Hint"]
    end
    self.actionButtons = { self.actionBackButton, self.actionRefreshButton, self.actionTrashButton, self.actionConnectButton,
        self.actionDisplayButton, self.actionCheckButton, self.actionCrossButton }
    for _, button in ipairs({ self.menuSystemDataButton, self.menuDiagramsButton, self.menuReleasesButton, self.menuGuidesButton,
        self.navManualButton, self.categoryIsobusButton }) do
        button:setDisabled(true)
    end
    self.tileSlots = {}
    for _, tile in ipairs({ self.tileReadButton, self.tileClearButton, self.tileMeasurementButton, self.tileActuationButton,
        self.tileMaintenanceButton }) do
        table.insert(self.tileSlots, { tile.position[1], tile.position[2] })
    end
    self.actionSlots = {}
    for _, button in ipairs(self.actionButtons) do
        table.insert(self.actionSlots, button.position[2])
    end
    self.actionDecorOffset = self.actionHelpIcon.position[2] - self.actionBackButton.position[2]
    self.progressFillWidth = self.progressFill.size[1]
    self.actuationRows = RMS_Utils.cloneTemplate(self.actuationRowTemplate, 2)
    for index, row in ipairs(self.actuationRows) do
        row:getDescendantByName("background"):setVisible(index % 2 == 0)
    end
    self.regenerationRows = RMS_Utils.cloneTemplate(self.regenerationRowTemplate, #REGENERATION_LABELS)
    self.regenerationLayout = self.regenerationRows[1].parent
    self.conditionUnderline:setSize(self.initialConditionsTitle:getTextWidth(), nil)
    for index, row in ipairs(self.regenerationRows) do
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
    self.families, self.models, self.systems, self.foundControllers, self.rows, self.ecuRows = {}, {}, {}, {}, {}, {}
    self.groups, self.measureRows, self.controllerActuations, self.maintenanceRows = {}, {}, {}, {}
    self.guideRows, self.actuations, self.symptoms, self.symptomRows, self.reportRows, self.reportEntries = {}, {}, {}, {}, {}, {}
    self.specialFunctions, self.specialRows, self.dataTypes, self.dataRows = {}, {}, {}, {}
    self.specialVehicle, self.specialSignature, self.dataTypesKey, self.dataSignature, self.pendingDataType = nil, nil, nil, nil, nil
    self.dataTab = DATA_TAB.TECHNICAL
    self.familiesSignature, self.modelsSignature, self.rowsSignature, self.ecuRowsSignature = nil, nil, nil, nil
    self.groupsSignature, self.measureSignature, self.maintenanceSignature, self.guideSignature = nil, nil, nil, nil
    self.systemsVehicle, self.systemsSignature, self.componentsEcu, self.guideSymptom, self.listsTarget = nil, nil, nil, nil, nil
    self.controllersTarget, self.measurementCount, self.regenerationCount, self.focusKey = nil, nil, nil, nil
    self.maintenanceTarget, self.maintenanceFieldCount, self.troubleshootingCount = nil, nil, nil
    self.symptomsSignature, self.reportSignature, self.measuresTarget, self.searchPage, self.reportLog = nil, nil, nil, nil, nil
    self.pendingCode, self.pendingComponent, self.pendingSymptom, self.pendingMaintenance, self.groupUnticked = nil, nil, nil, nil, {}
    self.isCodeDetail, self.isMeasureDisplay, self.isActuationOpen, self.isRegenerationOpen = false, false, false, false
    self.collapsed, self.measureSelection, self.returnPage, self.codeReturnPage, self.tiles = {}, {}, nil, nil, nil
    self.functionsReturnPage = nil
    self.plugVehicle, self.pendingPage, self.plugConfirmTime, self.dialogTarget, self.ecuTarget = nil, nil, nil, nil, nil
    self.category = self.browsedVehicle ~= nil and getCategory(self.browsedVehicle) or nil
    -- a reload reports the row of the former selection
    for _, list in ipairs(self:getLists()) do
        list:reloadData()
    end
    self.brand, self.systemsType = nil, 1
    local state = self.restored
    self.restored = nil
    if state ~= nil then
        -- a PC left comes back on the same machine as it was
        self.page, self.ecu, self.ecuTarget, self.browsedVehicle, self.category = state.page, state.ecu, state.target, state.browsedVehicle, state.category
        self.isCodeDetail, self.pendingCode, self.detailTab = state.code ~= nil, state.code, state.detailTab
        self.isMeasureDisplay, self.measuresTarget, self.measureSelection, self.groupUnticked = state.isMeasureDisplay, state.target,
            state.measureSelection, state.groupUnticked
        self.isActuationOpen, self.pendingComponent = state.component ~= nil, state.component
        self.isRegenerationOpen, self.pendingSymptom, self.pendingMaintenance = state.isRegenerationOpen, state.symptom, state.maintenance
        self.returnPage, self.codeReturnPage, self.functionsReturnPage = state.returnPage, state.codeReturnPage, state.functionsReturnPage
        self.collapsed, self.searchPage, self.brand, self.systemsType = state.collapsed, state.page, state.brand, state.systemsType
        self.dataTab, self.pendingDataType = state.dataTab, state.dataType
        local searchField = self.searchFields[state.page]
        if searchField ~= nil then
            searchField:setText(state.searchText)
        end
    end
    self.dialogAction = nil
    self.dialogPanel:setVisible(false)
    self.progressPanel:setVisible(false)
    self.mouseX, self.mouseY = nil, nil
    self.refreshTimer = REFRESH_MS
    self:refresh()
    FocusManager:setFocus(self.focusEntry)
    self:hideButtonFocus()
end

---Blurs the game behind the PC
-- @return float x left of the area (screen)
-- @return float y bottom of the area (screen)
-- @return float width width of the area (screen)
-- @return float height height of the area (screen)
function RMS_DiagnosticScreen:getBlurArea()
    return 0, 0, 1, 1
end
