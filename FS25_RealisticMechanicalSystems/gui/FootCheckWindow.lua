-- Copyright © 2026 Squallqt. All rights reserved.

---Check on foot: a machine or an implement on a stage lit by its points, a verdict with its remarks, and the detail of each point
RMS_FootCheckWindow = {}

local RMS_FootCheckWindow_mt = Class(RMS_FootCheckWindow, MessageDialog)

local OK, NOT_DUE = "rms_footcheck_ok", "rms_footcheck_status_not_required"
local LONG_OVERDUE_INTERVALS = 1.5
local WATCH, SERIOUS, STOP = 1, 3, 4
-- colour of a line: advice, watch, settle now
local ADVICE, ORANGE, RED = 0, 1, 2

-- statuses by severity: watch, worse, serious, stop
local SEVERITY = {}
for severity, statuses in ipairs({
    { "rms_footcheck_status_slightly_low", "rms_footcheck_status_slightly_dirty", "rms_footcheck_status_grease_due",
        "rms_footcheck_status_change_overdue", "rms_footcheck_status_tyre_worn" },
    { "rms_footcheck_status_low", "rms_footcheck_status_dirty", "rms_footcheck_status_grease_late", "rms_footcheck_status_change_long_overdue" },
    { "rms_footcheck_status_heavily_clogged", "rms_footcheck_status_replacement_due", "rms_footcheck_status_tyre_cracked",
        "rms_footcheck_status_tyre_smooth", "rms_fleet_wear_worn_out" },
    { "rms_footcheck_status_very_low", "rms_footcheck_status_critically_low", "rms_footcheck_status_critically_clogged" }
}) do
    for _, status in ipairs(statuses) do
        SEVERITY[status] = severity
    end
end

local CARE_POINTS = {
    { target = "airfilter", titleKey = "rms_footcheck_air_filter", icon = "rms_workshopFluidIconAirFilter", isFuelled = true },
    { target = "radiator", titleKey = "rms_footcheck_radiator", icon = "rms_workshopFluidIconRadiator" },
    { target = "lubrication", titleKey = "rms_grease_hud_title", icon = "rms_workshopFluidIconLubrication" }
}

local AIR_FILTER_STATUS = { "rms_footcheck_status_slightly_dirty", "rms_footcheck_status_dirty", "rms_footcheck_status_heavily_clogged" }

local TYRE_ROOM = 302 -- px
local MACHINE_GAP, TOOL_GAP = 2, 4 -- px, between the segments of a greasing gauge
local HALO_ALPHA = 0.4

local GAUGE_PARTS = { "inspectionGaugeTrack", "inspectionGaugeZone", "inspectionGaugeMinMark", "inspectionGaugeMaxMark",
    "inspectionGaugeMinLabel", "inspectionGaugeMaxLabel" }

---Returns the severity of a status, 0 when it is fine
-- @param string status l10n key of the status
-- @return integer severity severity, 0 to 4
local function getSeverity(status)
    return SEVERITY[status] or 0
end

---Returns the colour of a severity
-- @param integer severity severity, 0 to 4
-- @return table color rgba color
local function getSeverityColor(severity)
    if severity >= STOP then
        return RMS_Breakdowns.COLORS.CRITICAL
    elseif severity >= WATCH then
        return RMS_Breakdowns.COLORS.WARNING
    end
    return RMS_Utils.COLOR.HIGHLIGHT
end

---Returns a colour of the stage and of the remarks
-- @param integer level ORANGE, RED, or none for a point in order
-- @return table color rgba color
local function getLevelColor(level)
    if level == RED then
        return RMS_Utils.COLOR.ALERT
    end
    return level == ORANGE and RMS_Breakdowns.COLORS.WARNING or RMS_Utils.COLOR.HIGHLIGHT
end

---Creates a point in order
-- @param any target point
-- @return table point point of a report
local function newPoint(target)
    return { target = target, severity = 0, level = 0 }
end

---Creates a row with its point in order
-- @param string target point of the row
-- @param string title title shown
-- @param string icon profile of the icon
-- @return table row row of a list
local function newRow(target, title, icon)
    local row = newPoint(target)
    row.title, row.icon, row.statusKey, row.value = title, icon, OK, g_i18n:getText(OK)
    return row
end

---Builds a row for each fluid circuit of a machine, at its level
-- @param table vehicle vehicle
-- @return table rows rows of the fluid list
function RMS_FootCheckWindow.buildFluidRows(vehicle)
    local rows = {}
    for _, circuit in ipairs(RMS_Fluids.CIRCUIT_ORDER) do
        if RMS_Fluids.hasCircuit(vehicle, circuit) then
            local row = newRow(circuit, g_i18n:getText(RMS_Fluids.getCircuitTextKey(vehicle, circuit)), RMS_Fluids.CIRCUITS[circuit].icon)
            row.fluidLevel = RMS_Fluids.getLevel(vehicle, circuit)
            table.insert(rows, row)
        end
    end
    return rows
end

---Builds a row for each cleaning and greasing point of a machine
-- @param table vehicle vehicle
-- @return table rows rows of the care list
function RMS_FootCheckWindow.buildFieldCareRows(vehicle)
    local isElectric = vehicle.spec_RealisticMechanicalSystems.isElectricMachine
    local rows = {}
    for _, point in ipairs(CARE_POINTS) do
        if not (point.isFuelled and isElectric) then
            table.insert(rows, newRow(point.target, g_i18n:getText(point.titleKey), point.icon))
        end
    end
    return rows
end

---What the check finds: a severity and a level per point, and lines about them
local Report = {}
local Report_mt = { __index = Report }

---Starts a report on the rows of the dialog
-- @param table vehicle vehicle
-- @param table fluidRows rows of the fluid list
-- @param table careRows rows of the care list
-- @return table self instance of the report
function Report.new(vehicle, fluidRows, careRows)
    local points = {}
    for _, list in ipairs({ fluidRows, careRows }) do
        for _, point in ipairs(list) do
            points[point.target] = point
        end
    end
    return setmetatable({ vehicle = vehicle, spec = RMS_Greasing.getSpec(vehicle), points = points, lines = {} }, Report_mt)
end

---Rates a point, unless it already has a more severe rating
-- @param any target point
-- @param integer severity severity, 0 to 4
-- @param boolean? isRed true for a point to settle now, always from STOP on
-- @return boolean isRated true when the rating is taken
function Report:rate(target, severity, isRed)
    local point = self.points[target]
    if point == nil or severity < point.severity then
        return false
    end
    point.severity = severity
    point.level = (isRed or severity >= STOP) and RED or severity >= WATCH and ORANGE or 0
    return true
end

---Gives a point a status, unless it already has a more severe one
-- @param string target point of the row
-- @param string status l10n key of the status
-- @param boolean? isRed true for a point to settle now
function Report:mark(target, status, isRed)
    if self:rate(target, getSeverity(status), isRed) then
        local row = self.points[target]
        row.statusKey, row.value = status, g_i18n:getText(status)
    end
end

---Writes a line about the points, once
-- @param integer level ADVICE, ORANGE or RED
-- @param string textKey l10n key of the line
-- @param any ... values of the format of the line
function Report:note(level, textKey, ...)
    local text = select("#", ...) > 0 and string.format(g_i18n:getText(textKey), ...) or g_i18n:getText(textKey)
    for _, line in ipairs(self.lines) do
        if line.text == text then
            line.level = math.max(line.level, level)
            return
        end
    end
    table.insert(self.lines, { text = text, level = level })
end

---Returns the points in order, and the levels of all from the one to settle first
-- @return integer orderCount points in order
-- @return table levels level of each point
function Report:getLevels()
    local orderCount, levels = 0, {}
    for _, point in pairs(self.points) do
        orderCount = orderCount + (point.severity == 0 and 1 or 0)
        table.insert(levels, point.level)
    end
    table.sort(levels, function(a, b) return a > b end)
    return orderCount, levels
end

---Returns the lines, those to settle now first and the advice last
-- @return table lines text and level of each line
function Report:getLines()
    local lines = {}
    for _, level in ipairs({ RED, ORANGE, ADVICE }) do
        for _, line in ipairs(self.lines) do
            if line.level == level then
                table.insert(lines, line)
            end
        end
    end
    return lines
end

---Reads the level of every fluid against the marks of its gauge
-- @param table fluidRows rows of the fluid list
function Report:readFluidLevels(fluidRows)
    local C = RMS_Config.FLUIDS
    local isLow = false
    for _, row in ipairs(fluidRows) do
        local level = row.fluidLevel
        local status
        if level <= C.LEVEL_CRITICALLY_LOW then
            status = "rms_footcheck_status_critically_low"
        elseif level <= C.LEVEL_VERY_LOW then
            status = "rms_footcheck_status_very_low"
        elseif level <= C.LEVEL_LOW then
            status = "rms_footcheck_status_low"
        elseif level < C.LEVEL_MIN_MARK then
            status = "rms_footcheck_status_slightly_low"
        end
        if status ~= nil then
            self:mark(row.target, status)
            local isVeryLow = level <= C.LEVEL_VERY_LOW
            self:note(isVeryLow and RED or ORANGE, isVeryLow and "rms_footcheck_hint_fluid_very_low" or "rms_footcheck_hint_fluid_low",
                row.title)
            isLow = true
        end
    end
    if isLow then
        self:note(ADVICE, "rms_footcheck_hint_fluid_top_up")
    end
end

---Marks the fluids whose service clock ran past its interval
function Report:readServiceClocks()
    for _, clock in ipairs(self.vehicle:getServiceClocks()) do
        local reading = self.vehicle:readServiceClock(clock)
        if reading.overdue then
            for _, circuit in ipairs(clock.circuits) do
                self:mark(circuit, reading.progress >= LONG_OVERDUE_INTERVALS
                    and "rms_footcheck_status_change_long_overdue" or "rms_footcheck_status_change_overdue")
            end
            self:note(ORANGE, "rms_footcheck_hint_service_" .. clock.key)
        end
    end
end

---Rates what the stage of each fault shows on foot, and writes it
function Report:readBreakdowns()
    self.points.breakdowns = newPoint("breakdowns")
    local hasUnidentified = false
    for id, breakdown in pairs(self.vehicle:getMachineFaults()) do
        local definition = RMS_Breakdowns.DEFINITIONS[id]
        local hints = RealisticMechanicalSystems.getBreakdownFieldHints(id, breakdown)
        if #hints > 0 and not (definition.getIsCovered ~= nil and definition.getIsCovered(self.vehicle)) then
            hasUnidentified = hasUnidentified or not breakdown.isVisible
            for _, hint in ipairs(hints) do
                self:rate("breakdowns", hint.stopsUse and STOP or WATCH)
                self:note(hint.stopsUse and RED or ORANGE, hint.textKey, RMS_Utils.getBreakdownPartName(id, self.vehicle))
            end
        end
    end
    if hasUnidentified then
        self:note(ADVICE, "rms_footcheck_hint_unidentified")
    end
end

---Rates the radiator and the air filter a blow-out cleans
function Report:readClogging()
    if not self.spec.blowOutApplies then
        return
    end

    local clogging = self.spec.radiatorDirt
    if clogging >= 0.85 then
        self:mark("radiator", "rms_footcheck_status_critically_clogged")
        self:note(RED, "rms_footcheck_hint_radiator_clogging_stage4")
    elseif clogging >= 0.60 then
        self:mark("radiator", "rms_footcheck_status_heavily_clogged")
        self:note(ORANGE, "rms_footcheck_hint_radiator_clogging_stage3")
    elseif clogging >= 0.35 then
        self:mark("radiator", "rms_footcheck_status_dirty")
        self:note(ORANGE, "rms_footcheck_hint_radiator_clogging_stage2")
    elseif clogging > 0.15 then
        self:mark("radiator", "rms_footcheck_status_slightly_dirty")
        self:note(ORANGE, "rms_footcheck_hint_radiator_clogging_stage1")
    end

    local filterStage = RMS_Consumables.getAirFilterBlowOutStage(self.spec)
    if filterStage > 0 then
        self:note(ORANGE, "rms_footcheck_hint_air_filter_clogging_stage" .. filterStage)
        self:mark("airfilter", AIR_FILTER_STATUS[filterStage])
    end
    local isRadiatorDirty, isFilterDirty = clogging >= 0.35, filterStage >= 2
    if isRadiatorDirty and isFilterDirty then
        self:note(ADVICE, "rms_blower_action")
    elseif isRadiatorDirty then
        self:note(ADVICE, "rms_blower_action_radiator")
    elseif isFilterDirty then
        self:note(ADVICE, "rms_blower_action_air_filter")
    end
    if RMS_Consumables.getIsAirFilterWornOut(self.spec) then
        self.isAirFilterReplacementDue = true
        self:note(ORANGE, "rms_footcheck_hint_air_filter_blowout_limit", RMS_Utils.formatAirFilterServiceHours(self.vehicle))
        self:mark("airfilter", "rms_footcheck_status_replacement_due")
    end
end

---Rates the greasing, late once its delay has begun
function Report:readLubrication()
    if not self.spec.needsGreasing then
        return
    end

    local total, duePoints = RMS_Greasing.getTotalPoints(self.vehicle), RMS_Greasing.getDuePoints(self.vehicle)
    self.points.lubrication.greasing = { total = total, greased = total - duePoints }
    if duePoints == 0 then
        return
    end
    local isLate = RMS_Greasing.getStatus(self.vehicle) == "late"
    self:mark("lubrication", isLate and "rms_footcheck_status_grease_late" or "rms_footcheck_status_grease_due", isLate)
    self:note(isLate and RED or ORANGE, "rms_footcheck_hint_grease_due", duePoints)
end

---Reports the slip clutch of a header seized by standing, its greasing due
function Report:readSlipClutch()
    if RMS_Greasing.getIsLimiterSeized(self.vehicle) then
        self:mark("lubrication", "rms_footcheck_status_grease_due")
        self:note(ORANGE, "rms_footcheck_hint_slip_clutch_seized", g_i18n:getText("rms_fault_part_header_slip_clutch"))
    end
end

---Reports an implement worn out
-- @param table wear reading of RMS_Greasing.readWear
function Report:readWear(wear)
    if wear.percent == 0 then
        self:mark("wear", "rms_fleet_wear_worn_out", true)
        self:note(RED, "rms_footcheck_hint_worn_out")
    end
end

---Rates each tyre and track of the cards, and writes their lines
-- @param table axles readings of RMS_TyreWorkshop.readAxles
function Report:readTyres(axles)
    for _, axle in ipairs(axles) do
        for _, side in ipairs(RMS_TyreWorkshop.SIDES) do
            local reading = axle[side]
            if reading ~= nil then
                self.points[reading] = newPoint(reading)
                self:rate(reading, getSeverity(reading.status), reading.isDue)
                if reading.air ~= nil then
                    local isRed = reading.air.level == RED
                    self:rate(reading, reading.isFlat and STOP or isRed and SERIOUS or reading.air.level, isRed)
                end
            end
        end
    end
    RMS_TyreWorkshop.noteRemarks(self.vehicle, axles, function(level, ...)
        self:note(level, ...)
    end)
end

---Returns the worst severity, and a warning off the air filter
-- @return integer worst worst severity, 0 to 4
-- @return boolean isOtherWarned true when a point other than the air filter warns
function Report:getWorst()
    local worst, isOtherWarned = 0, false
    for target, point in pairs(self.points) do
        worst = math.max(worst, point.severity)
        isOtherWarned = isOtherWarned or target ~= "airfilter" and point.severity >= WATCH
    end
    return worst, isOtherWarned
end

---Creates the dialog
-- @return table self instance of the dialog
function RMS_FootCheckWindow.new()
    return MessageDialog.new(nil, RMS_FootCheckWindow_mt)
end

---
function RMS_FootCheckWindow:onCreate()
    RMS_FootCheckWindow:superClass().onCreate(self)
    self.fluidLines, self.fieldCareData, self.greasingTiers = {}, {}, {}
    for _, list in ipairs({ self.fluidGaugeList, self.fieldCareList, self.toolGreasingList }) do
        list:setDataSource(self)
        list:setDelegate(self)
    end
    self.remarkRows = { self.remarkRow }
    self.toolGreasingRoom = { self.toolGreasingBlock.size[1], self.toolWearBlock.position[1] + self.toolWearBlock.size[1]
        - self.toolGreasingBlock.position[1] }
end

---
function RMS_FootCheckWindow:delete()
    RMS_ProgressRing.deleteStage(self.stage)
    self.stage = nil
    RMS_FootCheckWindow:superClass().delete(self)
end

---Opens the check on a machine, a trailer or an implement
-- @param table vehicle vehicle
function RMS_FootCheckWindow.show(vehicle)
    local self = RMS_FootCheckWindow.INSTANCE
    self.vehicle = vehicle
    self:writeScreen()
    g_gui:showDialog("RMS_FootCheckWindow")
end

---Checks the vehicle, then writes its points, lines and verdict
function RMS_FootCheckWindow:writeScreen()
    local vehicle = self.vehicle
    self.isTool = vehicle.spec_RealisticMechanicalSystems == nil
    self.machineCards:setVisible(not self.isTool)
    self.toolCards:setVisible(self.isTool)
    local report = self.isTool and self:readTool() or self:readMachine()
    self.axles = RMS_TyreWorkshop.readAxles(vehicle)
    self.tyreView = #self.axles > 0 and RMS_TyrePanel.readView(vehicle) or nil
    report:readTyres(self.axles)
    self:placeTyres()

    self.heroPicture:setImageFilename(vehicle:getImageFilename())
    self:writeRemarks(report:getLines())
    self:updateIdentity()
    self:updateVerdict(report)
end

---Writes the remarks, each with the colour of its point, and the bar of a list taller than its room
-- @param table lines lines of Report:getLines
function RMS_FootCheckWindow:writeRemarks(lines)
    local list = self.remarksList
    for index = 1, math.max(#lines, #self.remarkRows) do
        local line, row = lines[index], self.remarkRows[index]
        if row == nil then
            row = self.remarkRow:clone(list)
            self.remarkRows[index] = row
        end
        row:setVisible(line ~= nil)
        if line ~= nil then
            local dot, text = row.elements[1], row.elements[2]
            dot:setVisible(line.level ~= ADVICE)
            dot:setImageColor(nil, unpack(getLevelColor(line.level)))
            text:setText(line.text)
            row:setSize(nil, text.size[2])
        end
    end
    list:invalidateLayout()
    list:scrollTo(0, false)
    list:raiseSliderUpdateEvent()
    self.remarksSliderBox:setVisible(list:getNeedsScrolling())
    self.noFindingsText:setVisible(#lines == 0)
end

---Checks a machine and writes its two cards: fluids, cleaning and greasing with its pin
-- @return table report report of the check
function RMS_FootCheckWindow:readMachine()
    local vehicle = self.vehicle
    local spec = vehicle.spec_RealisticMechanicalSystems
    self.fluidLines = RMS_FootCheckWindow.buildFluidRows(vehicle)
    self.fieldCareData = RMS_FootCheckWindow.buildFieldCareRows(vehicle)

    local report = Report.new(vehicle, self.fluidLines, self.fieldCareData)
    if not spec.blowOutApplies then
        report:mark("radiator", NOT_DUE)
        report:mark("airfilter", NOT_DUE)
    end
    if spec.needsGreasing == false then
        report:mark("lubrication", NOT_DUE)
    end
    report:readFluidLevels(self.fluidLines)
    report:readServiceClocks()
    report:readBreakdowns()
    report:readClogging()
    report:readLubrication()

    for _, list in ipairs({ self.fluidGaugeList, self.fieldCareList }) do
        self:stretchRows(list, list.size[2])
    end
    self.fluidGaugeList:reloadData()
    RMS_Utils.reloadListTemplates(self.fieldCareList)
    self:writeMachinePin()
    return report
end

---Draws the greased pin of a machine, without a scratch as only an inspection tells its wear, and writes the greasing it calls
function RMS_FootCheckWindow:writeMachinePin()
    local greasing = RMS_Greasing.read(self.vehicle)
    local text, color = g_i18n:getText(NOT_DUE), RMS_Greasing.getColor(greasing.state)
    if greasing.state == "late" then
        text = RMS_Greasing.formatDelay(greasing.latest)
    elseif greasing.due > 0 then
        text = string.format(g_i18n:getText("rms_fleet_greasing_to_do"), greasing.due)
    elseif greasing.total > 0 then
        text = RMS_Greasing.formatCountdown(RMS_Greasing.formatNext(greasing))
    else
        color = RMS_Breakdowns.COLORS.DEFAULT
    end
    self.machinePin:write(greasing, 1, RMS_Greasing.getWearFactor(self.vehicle), text, color)
end

---Checks a trailer or an implement and writes its two cards: greasing and wear
-- @return table report report of the check
function RMS_FootCheckWindow:readTool()
    local vehicle = self.vehicle
    local hasWear, greasing = vehicle.getDamageAmount ~= nil, RMS_Greasing.read(vehicle)
    local report = Report.new(vehicle, {}, { newPoint("lubrication"), hasWear and newPoint("wear") or nil })
    report:readLubrication()
    report:readSlipClutch()

    self.toolWearBlock:setVisible(hasWear)
    if hasWear then
        local wear = RMS_Greasing.readWear(vehicle)
        report:readWear(wear)
        self.toolCondition:setText(string.format("%s  %d%%", g_i18n:getText("rms_garage_label_condition"), wear.percent))
        self.toolCondition:setTextColor(unpack(wear.percent == 0 and wear.color or RMS_Utils.COLOR.HIGHLIGHT))
        self.toolWearPin:write(greasing, wear.condition, wear.factor, wear.rateText, wear.color)
    end
    self:writeToolGreasing(greasing, self.toolGreasingRoom[hasWear and 1 or 2])
    return report
end

---Writes the greasing card of an implement, a row for each interval
-- @param table greasing reading of RMS_Greasing.read
-- @param float width width of the card, that takes the room of a missing wear card (screen)
function RMS_FootCheckWindow:writeToolGreasing(greasing, width)
    local list = self.toolGreasingList
    self.greasingTiers = greasing.tiers
    self.toolGreasingCard:setSize(width, nil)
    self.noGreasingText:setSize(width, nil)
    self.toolGreasingLine:setSize(width - self.toolGreasingLine.position[1], nil)
    self.toolGreasingCount:setText(greasing.total > 0 and string.format("%d / %d", greasing.total - greasing.due, greasing.total) or "")
    self.noGreasingText:setVisible(greasing.total == 0)

    local height = self:getRowsHeight(list)
    self.toolGreasingSliderBox:setVisible(height > list.size[2])
    self:stretchRows(list, math.max(height, list.size[2]))
    list:reloadData()
    if greasing.total > 0 then
        list:setSelectedItem(1, 1, false, true)
    end
end

---Returns the height the XML gives to a row, that its background keeps in the template
-- @param table template template of the row
-- @return float height height (screen)
local function getDeclaredHeight(template)
    return template.elements[1].size[2]
end

---Returns the template of a row, the list reads the height of the row from it
-- @param table list list of the row
-- @param integer index index of the row
-- @return table template template of the row
function RMS_FootCheckWindow:getRowTemplate(list, index)
    return list.cellDatabase[self:getCellTypeForItemInSection(list, 1, index)]
end

---Returns the height of the rows of a list as the XML declares them
-- @param table list list
-- @return float height height (screen)
function RMS_FootCheckWindow:getRowsHeight(list)
    local count = self:getNumberOfItemsInSection(list)
    local height = math.max(count - 1, 0) * list.listItemSpacing
    for index = 1, count do
        height = height + getDeclaredHeight(self:getRowTemplate(list, index))
    end
    return height
end

---Stretches the rows of a list to a height
-- @param table list list
-- @param float height height of the rows together (screen)
function RMS_FootCheckWindow:stretchRows(list, height)
    local extra = (height - self:getRowsHeight(list)) / math.max(self:getNumberOfItemsInSection(list), 1)
    for _, template in pairs(list.cellDatabase) do
        template.size[2] = getDeclaredHeight(template) + extra
    end
end

---Gives a row the height of its template, its content kept in the middle
-- @param table cell row
-- @param table template template of the row
local function stretchRow(cell, template)
    local height = template.size[2]
    local shift = GuiUtils.alignValueToScreenPixels((height - getDeclaredHeight(template)) / 2, false)
    cell:setSize(nil, height)
    cell.elements[1]:setSize(nil, height)
    for index = 2, #cell.elements do
        cell.elements[index]:setPosition(nil, template.elements[index].position[2] - shift)
    end
end

---Shows the tyres and tracks, or closes their room on a vehicle without tyre wear
function RMS_FootCheckWindow:placeTyres()
    local isShown = #self.axles > 0
    self.tyreBlock:setVisible(isShown)
    if isShown then
        self.tyreTitle:setText(RMS_TyreWorkshop.getTitle(self.vehicle))
        local legend = g_i18n:getText("rms_tyre_legend")
        self.tyreLegend:setText(self.vehicle.spec_rmsTyreWear.hasAir and legend .. "  ·  " .. g_i18n:getText("rms_tyre_legend_air") or legend)
    end
    self.fullHeight = self.fullHeight or self.dialogElement.size[2]
    self.dialogElement:setSize(nil, self.fullHeight - (isShown and 0 or TYRE_ROOM * g_pixelSizeScaledY))
end

---Writes the make or the category, the model and its hours, then the odometer and next service of a machine or the age of an implement
function RMS_FootCheckWindow:updateIdentity()
    local vehicle = self.vehicle
    local maker = ""
    if self.isTool then
        local item = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
        maker = item ~= nil and g_storeManager:getCategoryByName(item.categoryName).title or ""
    else
        local brand = g_brandManager:getBrandByIndex(vehicle:getBrand())
        maker = brand ~= nil and brand.name ~= "NONE" and brand.title or ""
    end
    self.makerText:setText(maker)
    self.modelText:setText(vehicle:getName())
    self.hoursText:setText(RMS_Utils.formatHours(RMS_Utils.getHourMeter(vehicle)))
    self.odometerLabel:setVisible(not self.isTool)
    self.ageIcon:setVisible(self.isTool)
    self.distanceText:setText(self.isTool and RMS_Utils.formatMonths(vehicle.age)
        or RMS_Utils.formatOdometerKilometers(RMS_Utils.getOdometerKilometers(vehicle)))
    local nextService = not self.isTool and vehicle:getNextService() or nil
    self.serviceRow:setVisible(nextService ~= nil)
    if nextService ~= nil then
        self.serviceText:setText(RMS_Utils.formatNextService(vehicle, nextService))
    end
    self.identityStack:invalidateLayout()
end

---Writes the go or no go the check comes down to, the points in order and the stage they light
-- @param table report report of the check
function RMS_FootCheckWindow:updateVerdict(report)
    local worst, isOtherWarned = report:getWorst()
    local name = worst >= STOP and "stop" or worst >= WATCH and "watch" or "ok"
    local message = g_i18n:getText((self.isTool and "rms_footcheck_verdict_tool_" or "rms_footcheck_verdict_") .. name .. "_message")
    if name == "watch" and report.isAirFilterReplacementDue and #report.lines == 1 and not isOtherWarned then
        message = string.format(g_i18n:getText("rms_footcheck_verdict_air_filter_service_message"),
            RMS_Utils.formatAirFilterServiceHours(self.vehicle))
    end
    local color = getSeverityColor(worst)
    self.verdictTitle:setText(g_i18n:getText("rms_footcheck_verdict_" .. name .. "_title"))
    self.verdictTitle:setTextColor(unpack(color))
    self.verdictMessage:setText(message)
    self.heroHalo:setImageColor(nil, color[1], color[2], color[3], HALO_ALPHA)
    self.heroEdge:setImageColor(nil, color[1], color[2], color[3])

    local orderCount, levels = report:getLevels()
    self.pointCount:setText(string.format("%d / %d", orderCount, #levels))
    local colors = {}
    for index, level in ipairs(levels) do
        colors[index] = getLevelColor(level)
    end
    RMS_ProgressRing.deleteStage(self.stage)
    self.stage = RMS_ProgressRing.layStage(colors)
end

---
function RMS_FootCheckWindow:getNumberOfItemsInSection(list)
    if list == self.toolGreasingList then
        return #self.greasingTiers
    end
    return list == self.fluidGaugeList and #self.fluidLines or #self.fieldCareData
end

---Writes the points of a row greased out of all, a segment for each
-- @param table cell row
-- @param integer total points of the row
-- @param integer greased points greased
-- @param table color rgba color of the points to grease
local function writeSegments(cell, total, greased, color)
    local segments = cell:getAttribute("inspectionSegments")
    segments.rmsGreasing = { total = total, greased = greased }
    segments.rmsRestColor = { color[1], color[2], color[3], 0.35 }
end

---Writes an interval of the greasing of an implement
-- @param table cell row
-- @param table tier interval of RMS_Greasing.read
local function writeTier(cell, tier)
    local value, status = cell:getAttribute("checkValue"), RMS_Greasing.getTierStatus(tier)
    local color = RMS_Greasing.getColor(status)
    RMS_Utils.fitRowValue(cell:getAttribute("checkTitle"), cell:getAttribute("inspectionValuePill"), value, RMS_Greasing.formatPeriod(tier),
        status == "late" and RMS_Greasing.formatDelay(tier) or RMS_Greasing.formatTier(tier))
    value:setTextColor(unpack(color))
    writeSegments(cell, tier.points, tier.points - tier.due, color)
end

---
function RMS_FootCheckWindow:populateCellForItemInSection(list, _section, index, cell)
    if list == self.toolGreasingList then
        stretchRow(cell, self:getRowTemplate(list, index))
        writeTier(cell, self.greasingTiers[index])
        return
    end
    local isFluid = list == self.fluidGaugeList
    local row = isFluid and self.fluidLines[index] or self.fieldCareData[index]
    stretchRow(cell, self:getRowTemplate(list, index))
    cell:getAttribute("inspectionIcon"):applyProfile(row.icon, true)
    local title = cell:getAttribute("checkTitle")
    title:setTextColor(unpack(RMS_Utils.COLOR.TEXT))
    if isFluid then
        title:setText(row.title)
        for _, name in ipairs(GAUGE_PARTS) do
            cell:getAttribute(name):setVisible(true)
        end
        RMS_Utils.setLevelGauge(cell:getAttribute("inspectionGaugeFill"), cell:getAttribute("inspectionGaugeUnder"),
            cell:getAttribute("inspectionGaugeTrack").size[1], row.fluidLevel)
    else
        local value = cell:getAttribute("checkValue")
        RMS_Utils.fitRowValue(title, cell:getAttribute("inspectionValuePill"), value, row.title, row.value)
        local color = row.statusKey == NOT_DUE and RMS_Breakdowns.COLORS.DEFAULT
            or row.severity >= STOP and RMS_Breakdowns.COLORS.CRITICAL or getLevelColor(row.level)
        value:setTextColor(unpack(color))
        local greasing = row.greasing
        if greasing ~= nil then
            local count = cell:getAttribute("inspectionCount")
            count:setText(string.format("%d / %d", greasing.greased, greasing.total))
            count:setPosition(title.position[1] + title:getTextWidth() + 8 * g_pixelSizeScaledX, count.position[2])
            writeSegments(cell, greasing.total, greasing.greased, color)
        end
    end
end

---
function RMS_FootCheckWindow:getCellTypeForItemInSection(list, _section, index)
    if list == self.fluidGaugeList then
        return "fluidGaugeRowTemplate"
    elseif list == self.toolGreasingList then
        return "toolGreasingRowTemplate"
    end
    -- the list also asks for row 0, where a section header would go
    local row = self.fieldCareData[index]
    return row ~= nil and row.greasing ~= nil and "fieldCareGreasingRowTemplate" or "fieldCareRowTemplate"
end

---
function RMS_FootCheckWindow:onDrawStageBack(element)
    RMS_ProgressRing.renderStage(element, self.stage, false)
end

---
function RMS_FootCheckWindow:onDrawStageFront(element)
    RMS_ProgressRing.renderStage(element, self.stage, true)
end

---
function RMS_FootCheckWindow:onDrawTyres(element)
    RMS_TyrePanel.drawAxles(element.absPosition[1], element.absPosition[2], element.absSize[1], element.absSize[2], self.tyreView, self.axles)
end

---Returns the area an element is cut to when drawn, by the lists and frames around it
-- @param table? element gui element
-- @return float? clipX1 left (screen), nil when nothing cuts
-- @return float? clipY1 bottom (screen)
-- @return float? clipX2 right (screen)
-- @return float? clipY2 top (screen)
local function getClipArea(element)
    if element ~= nil then
        return element:getClipArea(getClipArea(element.parent))
    end
end

---
function RMS_FootCheckWindow:onDrawGreasingSegments(element)
    local greasing = element.rmsGreasing
    local gap = RMS_Utils.getSegmentGap(greasing.total, self.isTool and TOOL_GAP or MACHINE_GAP)
    RMS_Utils.drawSegments(element.absPosition[1], element.absPosition[2], element.absSize[1], element.absSize[2], greasing.total,
        greasing.greased, RMS_Utils.COLOR.HIGHLIGHT, element.rmsRestColor, gap * g_pixelSizeScaledX, getClipArea(element))
end

---
function RMS_FootCheckWindow:onClickBack()
    self:close()
end
