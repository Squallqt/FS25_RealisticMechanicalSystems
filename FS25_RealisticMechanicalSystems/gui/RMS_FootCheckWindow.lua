-- Copyright © 2026 Squallqt. All rights reserved.

---Check on foot: fluids, cleaning, greasing and a verdict
RMS_FootCheckWindow = {}

local RMS_FootCheckWindow_mt = Class(RMS_FootCheckWindow, MessageDialog)

local OK, NOT_DUE = "rms_footcheck_ok", "rms_footcheck_status_not_required"
local LONG_OVERDUE_INTERVALS = 1.5

-- statuses by severity: watch, worse, serious, stop
local SEVERITY = {}
for severity, statuses in ipairs({
    { "rms_footcheck_status_slightly_low", "rms_footcheck_status_slightly_dirty", "rms_footcheck_status_grease_due",
        "rms_footcheck_status_change_overdue" },
    { "rms_footcheck_status_low", "rms_footcheck_status_dirty", "rms_footcheck_status_grease_late", "rms_footcheck_status_change_long_overdue" },
    { "rms_footcheck_status_heavily_clogged", "rms_footcheck_status_replacement_due" },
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
    if severity >= 4 then
        return RMS_Breakdowns.COLORS.CRITICAL
    elseif severity >= 1 then
        return RMS_Breakdowns.COLORS.WARNING
    end
    return RMS_Utils.COLOR.HIGHLIGHT
end

---Creates a row with its point in order
-- @param string titleKey l10n key of the title
-- @param string title title shown
-- @param string icon profile of the icon
-- @return table row row of a list
local function newRow(titleKey, title, icon)
    return { titleKey = titleKey, title = title, icon = icon, statusKey = OK, value = g_i18n:getText(OK) }
end

---Builds a row for each fluid circuit of a machine, at its level
-- @param table vehicle vehicle
-- @return table rows rows of the fluid list
function RMS_FootCheckWindow.buildFluidRows(vehicle)
    local rows = {}
    for _, circuit in ipairs(RMS_Fluids.CIRCUIT_ORDER) do
        if RMS_Fluids.hasCircuit(vehicle, circuit) then
            local row = newRow(RMS_Fluids.getCircuitTextKey(nil, circuit), g_i18n:getText(RMS_Fluids.getCircuitTextKey(vehicle, circuit)),
                RMS_Fluids.CIRCUITS[circuit].icon)
            row.circuit, row.target, row.level = circuit, circuit, RMS_Fluids.getLevel(vehicle, circuit)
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
            local row = newRow(point.titleKey, g_i18n:getText(point.titleKey), point.icon)
            row.target = point.target
            table.insert(rows, row)
        end
    end
    return rows
end

---What the check finds: a status per point, lines under them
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
    return setmetatable({ vehicle = vehicle, spec = vehicle.spec_RealisticMechanicalSystems, rows = points, lines = {} }, Report_mt)
end

---Gives a point a status, unless it already has a more severe one
-- @param string target point of the row
-- @param string status l10n key of the status
function Report:mark(target, status)
    local row = self.rows[target]
    if row ~= nil and getSeverity(status) >= getSeverity(row.statusKey) then
        row.statusKey, row.value = status, g_i18n:getText(status)
    end
end

---Writes a line under the points, once
-- @param string textKey l10n key of the line
-- @param any ... values of the format of the line
function Report:note(textKey, ...)
    local text = select("#", ...) > 0 and string.format(g_i18n:getText(textKey), ...) or g_i18n:getText(textKey)
    for _, line in ipairs(self.lines) do
        if line == text then
            return
        end
    end
    table.insert(self.lines, text)
end

---Reads the level of every fluid against the marks of its gauge
-- @param table fluidRows rows of the fluid list
function Report:readFluidLevels(fluidRows)
    local C = RMS_Config.FLUIDS
    local isLow = false
    for _, row in ipairs(fluidRows) do
        local level = row.level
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
            self:note(level <= C.LEVEL_VERY_LOW and "rms_footcheck_hint_fluid_very_low" or "rms_footcheck_hint_fluid_low", row.title)
            isLow = true
        end
    end
    if isLow then
        self:note("rms_footcheck_hint_fluid_top_up")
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
            self:note("rms_footcheck_hint_service_" .. clock.key)
        end
    end
end

---Reads what the stage of each fault shows on foot
function Report:readBreakdowns()
    local hasUnidentified = false
    for id, breakdown in pairs(self.vehicle:getMachineFaults()) do
        local definition = RMS_Breakdowns.DEFINITIONS[id]
        local hints = RealisticMechanicalSystems.getBreakdownFieldHints(id, breakdown)
        -- a filter has its own row
        if #hints > 0 and not breakdown.isVisible and definition.isPartFault and RMS_Consumables.getFilterOfBreakdown(id) == nil then
            hasUnidentified = true
        end
        local variant = RMS_Utils.getBreakdownNameVariant(self.vehicle, definition)
        for _, hint in ipairs(hints) do
            self:note(variant ~= nil and hint.variantAdditional ~= nil and hint.variantAdditional[variant] or hint.additional)
        end
    end
    if hasUnidentified then
        self:note("rms_footcheck_hint_unidentified")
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
        self:note("rms_footcheck_hint_radiator_clogging_stage4")
    elseif clogging >= 0.60 then
        self:mark("radiator", "rms_footcheck_status_heavily_clogged")
        self:note("rms_footcheck_hint_radiator_clogging_stage3")
    elseif clogging >= 0.35 then
        self:mark("radiator", "rms_footcheck_status_dirty")
        self:note("rms_footcheck_hint_radiator_clogging_stage2")
    elseif clogging > 0.15 then
        self:mark("radiator", "rms_footcheck_status_slightly_dirty")
        self:note("rms_footcheck_hint_radiator_clogging_stage1")
    end

    local filterStage = RMS_Consumables.getAirFilterBlowOutStage(self.spec)
    if filterStage > 0 then
        self:note("rms_footcheck_hint_air_filter_clogging_stage" .. filterStage)
        self:mark("airfilter", AIR_FILTER_STATUS[filterStage])
    end
    local isRadiatorDirty, isFilterDirty = clogging >= 0.35, filterStage >= 2
    if isRadiatorDirty and isFilterDirty then
        self:note("rms_blower_action")
    elseif isRadiatorDirty then
        self:note("rms_blower_action_radiator")
    elseif isFilterDirty then
        self:note("rms_blower_action_air_filter")
    end
    if RMS_Consumables.getIsAirFilterWornOut(self.spec) then
        self.isAirFilterReplacementDue = true
        self:note("rms_footcheck_hint_air_filter_blowout_limit", RMS_Utils.formatAirFilterServiceHours(self.vehicle))
        self:mark("airfilter", "rms_footcheck_status_replacement_due")
    end
end

---Rates the greasing, late once its delay has begun
function Report:readLubrication()
    if not self.spec.needsGreasing then
        return
    end

    local total, duePoints = RMS_Greasing.getTotalPoints(self.vehicle), RMS_Greasing.getDuePoints(self.vehicle)
    self.rows.lubrication.greasing = { total = total, greased = total - duePoints }
    if duePoints == 0 then
        return
    end
    self:mark("lubrication", RMS_Greasing.getStatus(self.vehicle) == "late" and "rms_footcheck_status_grease_late"
        or "rms_footcheck_status_grease_due")
    self:note("rms_footcheck_hint_grease_due", duePoints)
end

---Returns the worst severity, and a warning off the air filter
-- @return integer worst worst severity, 0 to 4
-- @return boolean isOtherWarned true when a point other than the air filter warns
function Report:getWorst()
    local worst, isOtherWarned = 0, false
    for target, row in pairs(self.rows) do
        local severity = getSeverity(row.statusKey)
        worst = math.max(worst, severity)
        isOtherWarned = isOtherWarned or target ~= "airfilter" and severity >= 1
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
    for _, list in ipairs({ self.fluidGaugeList, self.fieldCareList }) do
        list:setDataSource(self)
        list:setDelegate(self)
    end
    self.technicalFluidsCardPadding = self.technicalFluidsCard.size[2] - self.fluidGaugeList.size[2]
    self.fieldCareCardPadding = self.fieldCareCard.size[2] - self.fieldCareList.size[2]
end

---Opens the check on a machine
-- @param table vehicle vehicle
function RMS_FootCheckWindow.show(vehicle)
    local self = RMS_FootCheckWindow.INSTANCE
    self.vehicle = vehicle
    self:writeScreen()
    g_gui:showDialog("RMS_FootCheckWindow")
end

---Checks the machine, then writes its points, lines and verdict
function RMS_FootCheckWindow:writeScreen()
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

    local bullets = {}
    for _, line in ipairs(report.lines) do
        table.insert(bullets, "\194\183  " .. line)
    end
    local hasLines = #bullets > 0
    self.remarksText:setText(table.concat(bullets, "\n"))
    self.additionalScroll:setVisible(hasLines)
    self.additionalSliderBox:setVisible(hasLines)
    self.noFindingsText:setVisible(not hasLines)

    self.fluidGaugeList:reloadData()
    self.technicalFluidsCard:setSize(nil, self.fluidGaugeList.contentSize + self.technicalFluidsCardPadding)
    RMS_Utils.reloadListTemplates(self.fieldCareList)
    self.fieldCareCard:setSize(nil, self.fieldCareList.contentSize + self.fieldCareCardPadding)

    self:updateIdentity()
    self:updateVerdict(report)
end

---Writes the machine, its hours, its odometer and its next service
function RMS_FootCheckWindow:updateIdentity()
    local vehicle = self.vehicle
    local nextService = vehicle:getNextService()
    self.identityElement:setText(table.concat({ vehicle:getFullName(), RMS_Utils.formatHours(RMS_Utils.getHourMeter(vehicle)),
        "ODO " .. RMS_Utils.formatOdometerKilometers(RMS_Utils.getOdometerKilometers(vehicle)),
        nextService ~= nil and RMS_Utils.formatNextService(vehicle, nextService) or nil }, "  \194\183  "))
    self.headerTextLayout:setSize(math.max(self.dialogTitleElement.size[1], self.identityElement.size[1]), nil)
    self.headerTextLayout:invalidateLayout()
    self.headerLayout:invalidateLayout()
end

---Writes the go or no go the check comes down to
-- @param table report report of the check
function RMS_FootCheckWindow:updateVerdict(report)
    local worst, isOtherWarned = report:getWorst()
    local name = worst >= 4 and "stop" or worst >= 1 and "watch" or "ok"
    local message = g_i18n:getText("rms_footcheck_verdict_" .. name .. "_message")
    if name == "watch" and report.isAirFilterReplacementDue and #report.lines == 1 and not isOtherWarned then
        message = string.format(g_i18n:getText("rms_footcheck_verdict_air_filter_service_message"),
            RMS_Utils.formatAirFilterServiceHours(self.vehicle))
    end
    local color = getSeverityColor(worst)
    self.verdictTitle:setText(g_i18n:getText("rms_footcheck_verdict_" .. name .. "_title"))
    self.verdictTitle:setTextColor(unpack(color))
    self.verdictMessage:setText(message)
    self.verdictBadgeText:setText(worst == 0 and "OK" or "!")
    self.verdictBadge.color = { unpack(color) }
end

---
function RMS_FootCheckWindow:getNumberOfItemsInSection(list)
    return list == self.fluidGaugeList and #self.fluidLines or #self.fieldCareData
end

---
function RMS_FootCheckWindow:populateCellForItemInSection(list, _section, index, cell)
    local isFluid = list == self.fluidGaugeList
    local row = isFluid and self.fluidLines[index] or self.fieldCareData[index]
    cell:getAttribute("inspectionIcon"):applyProfile(row.icon, true)
    local title = cell:getAttribute("checkTitle")
    title:setTextColor(unpack(RMS_Utils.COLOR.TEXT))
    if isFluid then
        title:setText(row.title)
        for _, name in ipairs(GAUGE_PARTS) do
            cell:getAttribute(name):setVisible(true)
        end
        RMS_Utils.setLevelGauge(cell:getAttribute("inspectionGaugeFill"), cell:getAttribute("inspectionGaugeUnder"),
            cell:getAttribute("inspectionGaugeTrack").size[1], row.level)
    else
        local value = cell:getAttribute("checkValue")
        RMS_Utils.fitRowValue(title, cell:getAttribute("inspectionValuePill"), value, row.title, row.value)
        local color = row.statusKey == NOT_DUE and RMS_Breakdowns.COLORS.DEFAULT or getSeverityColor(getSeverity(row.statusKey))
        value:setTextColor(unpack(color))
        local greasing = row.greasing
        if greasing ~= nil then
            local count, segments = cell:getAttribute("inspectionCount"), cell:getAttribute("inspectionSegments")
            count:setText(string.format("%d / %d", greasing.greased, greasing.total))
            count:setPosition(title.position[1] + title:getTextWidth() + 8 * g_pixelSizeScaledX, count.position[2])
            segments.rmsGreasing = greasing
            segments.rmsRestColor = { color[1], color[2], color[3], 0.35 }
        end
    end
end

---
function RMS_FootCheckWindow:getCellTypeForItemInSection(list, _section, index)
    if list == self.fluidGaugeList then
        return "fluidGaugeRowTemplate"
    end
    -- the list also asks for row 0, where a section header would go
    local row = self.fieldCareData[index]
    return row ~= nil and row.greasing ~= nil and "fieldCareGreasingRowTemplate" or "fieldCareRowTemplate"
end

---Draws one segment per grease point of the machine, the greased lit
-- @param table element segments element
function RMS_FootCheckWindow:onDrawGreasingSegments(element)
    local greasing = element.rmsGreasing
    RMS_Utils.drawSegments(element.absPosition[1], element.absPosition[2], element.absSize[1], element.absSize[2], greasing.total,
        greasing.greased, RMS_Utils.COLOR.HIGHLIGHT, element.rmsRestColor, RMS_Utils.getSegmentGap(greasing.total, 2) * g_pixelSizeScaledX)
end

---
function RMS_FootCheckWindow:onClickBack()
    self:close()
end
