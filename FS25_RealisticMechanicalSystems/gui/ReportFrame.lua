-- Copyright © 2026 Squallqt. All rights reserved.

---Inspection report of a log entry, shown in the record page
RMS_ReportFrame = {}
local RMS_ReportFrame_mt = Class(RMS_ReportFrame, FrameElement)

local WEAR_NORMAL_PERCENT = 10
local WEAR_HIGH_PERCENT = 30
local WEAR_CAUSE_MIN_PERCENT = 1
local WEAR_CAUSES_SHOWN = 3
local ASSESSMENT_ROWS = 3
local SPEC_ROWS = 9
local SUMMARY_FIGURES = {
    { label = "rms_garage_label_condition", figure = "condition" },
    { label = "rms_garage_label_service", figure = "service" },
    { label = "rms_sheet_detected_breakdowns_title", figure = "breakdowns" }
}
local WEAR_CAUSE_TEXTS = {
    sf = "rms_sheet_wear_service_overdue",
    mlf = "rms_sheet_wear_engine_overload",
    cmf = "rms_sheet_wear_cold_engine",
    hmf = "rms_sheet_wear_engine_overheat",
    ohf = "rms_sheet_wear_engine_overheat",
    lf = "rms_sheet_wear_lugging",
    pof = "rms_sheet_wear_pull_overload",
    dwf = "rms_sheet_wear_drivetrain_windup",
    ctf = "rms_sheet_wear_cold_oil",
    hotf = "rms_sheet_wear_transmission_overheat",
    hlf = "rms_sheet_wear_heavy_lift",
    of = "rms_sheet_wear_hydraulic_use",
    cof = "rms_sheet_wear_cold_hydraulic_oil",
    hof = "rms_sheet_wear_hot_hydraulic_oil",
    vf = "rms_sheet_wear_vibration",
    hfbf = "rms_sheet_wear_hydraulic_filter_bypass",
    tfbf = "rms_sheet_wear_transmission_filter_bypass",
    wef = "rms_sheet_wear_wet_weather",
    shf = "rms_sheet_wear_starter_heat",
    slf = "rms_sheet_wear_steering",
    bmf = "rms_sheet_wear_braking",
    pbf = "rms_sheet_wear_park_brake",
    tif = "rms_sheet_wear_terrain_impact",
    fdf = "rms_sheet_wear_low_fuel",
    ffbf = "rms_sheet_wear_fuel_filter_bypass",
    cff = "rms_sheet_wear_cold_fuel",
    hpf = "rms_sheet_wear_full_injection",
    ddf = "rms_sheet_wear_deep_discharge",
    bhf = "rms_sheet_wear_battery_heat",
    lubf = "rms_sheet_wear_lubrication",
    plf = "rms_sheet_wear_pto_overload",
    pef = "rms_sheet_wear_pto_engagement",
    prf = "rms_sheet_wear_pto_shaft_angle",
    hef = "rms_sheet_wear_harvest_overload",
    hgf = "rms_sheet_wear_harvest_flow",
    hsf = "rms_sheet_wear_harvest_straw",
    hstf = "rms_sheet_wear_harvest_stones",
    hrf = "rms_sheet_wear_harvest_rice",
    hwf = "rms_sheet_wear_harvest_wet",
    hdef = "rms_sheet_wear_header_starts",
    hdlf = "rms_sheet_wear_lubrication"
}
RMS_ReportFrame.POWER_MIN_PERCENT = 90
RMS_ReportFrame.HYDRAULIC_FLOW_MIN_PERCENT = 85
RMS_ReportFrame.BATTERY_CAPACITY_MIN_PERCENT = 80
RMS_ReportFrame.ALTERNATOR_MIN_PERCENT = 90
RMS_ReportFrame.TRACTION_BATTERY_MIN_PERCENT = 70
RMS_ReportFrame.CONSUMPTION_MAX_PERCENT = 110
RMS_ReportFrame.BATTERY_CHARGE_SCALE = { IDEAL = 100, HIGH = 75, MID = 50, LOW = 25 }
RMS_ReportFrame.OVERHAUL_HOURS = 8000
RMS_ReportFrame.SHEET_SCALE = { IDEAL = 99, HIGH = 90, MID = 70, LOW = 30 }
local LOW_GRADE_SUPPLIES = "MAINTENANCE_DEFECTIVE_SUPPLIES"

---Formats a number with one decimal and the decimal separator of the language
-- @param float value value
-- @return string text formatted value
local function formatTenth(value)
    return (string.format("%.1f", value):gsub("%.", g_i18n.decimalSeparator))
end

---Formats a percentage with one decimal
-- @param float percent percentage
-- @return string text formatted percentage
local function writePercent(percent)
    return formatTenth(percent) .. " %"
end

---Returns the value an effect had in the report, nil without it
-- @param table effectsThen effects recorded in the report
-- @param string effectKey effect
-- @return float? value value of the effect
local function getRecorded(effectsThen, effectKey)
    local effect = effectsThen[effectKey]
    if type(effect) == "table" then
        return effect.value
    end
    return nil
end

---Returns the share of its health an effect left, between 0 and 1
-- @param table effectsThen effects recorded in the report
-- @param string effectKey effect
-- @return float health share of health, 0 to 1
local function getHealth(effectsThen, effectKey)
    return math.clamp(1 + (getRecorded(effectsThen, effectKey) or 0), 0, 1)
end

---Returns the text naming a system of the vehicle
-- @param table vehicle vehicle
-- @param string systemId key of the system
-- @return string text name of the system
local function getSystemName(vehicle, systemId)
    return g_i18n:getText(RMS_Utils.getSystemLabel(vehicle, RMS_Utils.getSystemTextById(RealisticMechanicalSystems.SYSTEMS, systemId)))
end

---Joins part names in alphabetical order
-- @param table names set of names
-- @return string text names joined
local function joinNames(names)
    local list = {}
    for name in pairs(names) do
        table.insert(list, name)
    end
    table.sort(list)
    return table.concat(list, ", ")
end

---Returns the text key and the share of the gearbox state in the report
-- @param table vehicle vehicle
-- @param table effectsThen effects recorded in the report
-- @return string textKey l10n key of the state
-- @return float share share of the state
local function readGearbox(vehicle, effectsThen)
    ---Returns the value of an effect once it takes the row out of its best colour
    -- @param string effectKey effect
    -- @return float? value value of the effect, nil under it
    local function getShown(effectKey)
        local value = getRecorded(effectsThen, effectKey)
        return value ~= nil and (1 - value) * 100 < RMS_ReportFrame.SHEET_SCALE.IDEAL and value or nil
    end

    local failed = "rms_sheet_transmission_failed"
    local value = getShown("TRANSMISSION_SLIP_SYMPTOM")
    if value ~= nil then
        return value >= 1 and failed or "rms_sheet_transmission_slipping", 1 - value
    end
    value = getRecorded(effectsThen, "GEAR_SHIFT_FAILURE_ODDS")
    if value ~= nil then
        return value >= 1 and failed or "rms_sheet_transmission_shifting_impaired", 1 - value
    end
    value = getRecorded(effectsThen, "GEAR_REJECTION_ODDS")
    if value ~= nil then
        return value <= 3 and failed or "rms_sheet_transmission_gear_rejection", value / 20
    end
    -- a stepless gearbox has no gear to engage late
    value = getShown("POWERSHIFT_ENGAGEMENT_LAG_AND_HARSH_SYMPTOM")
    if value ~= nil and not RMS_Utils.hasSteplessGearbox(vehicle) then
        return value >= 1 and failed or "rms_sheet_transmission_shift_delay", 1 - value
    end
    value = getShown("CVT_SLIP_SYMPTOM")
    if value ~= nil then
        return value >= 1 and failed or "rms_sheet_transmission_cvt_slipping", 1 - value
    end
    value = getShown("CVT_MAX_RATIO_CHANGE")
    if value ~= nil then
        return value >= 0.8 and failed or "rms_sheet_transmission_cvt_ratio_limited", 1 - value
    end
    value = getRecorded(effectsThen, "CVT_PRESSURE_DROP_ODDS")
    if value ~= nil then
        return value <= 0.1 and failed or "rms_sheet_transmission_cvt_pressure_instability", value / 2
    end
    return RealisticMechanicalSystems.STATES.EXCELLENT, 1
end

---Writes the advice of a report, in the order the player acts on it
-- @param table vehicle vehicle
-- @param table stateThen condition data of the report
-- @param table findings findings of the breakdowns
-- @param boolean isComplete true for a complete report
-- @return table advice lines of advice
function RMS_ReportFrame.getRecommendations(vehicle, stateThen, findings, isComplete)
    local advice = {}
    ---Adds a line of advice
    -- @param string key l10n key of the line
    -- @param any ... values of the format of the line
    local function advise(key, ...)
        local line = g_i18n:getText(key)
        table.insert(advice, select("#", ...) > 0 and string.format(line, ...) or line)
    end

    local condition = stateThen.condition
    local overhaul = 1 - RMS_ReportFrame.OVERHAUL_HOURS / RMS_Config.MACHINE.MACHINE_LIFE_HOURS
    local serviceState = RMS_Utils.getServiceStanding(stateThen.serviceProgress)
    if serviceState == "OVERDUE" then
        advise("rms_sheet_recommendation_service_urgent")
    elseif serviceState == "DUE_SOON" then
        advise("rms_sheet_recommendation_service_due")
    end
    if findings.activeCount > 0 then
        advise("rms_sheet_recommendation_repair_active_breakdowns")
    end
    if next(findings.poorParts) ~= nil then
        advise("rms_sheet_recommendation_defective_parts", joinNames(findings.poorParts))
    end
    if next(findings.quickFixParts) ~= nil then
        advise("rms_sheet_recommendation_quick_fix", joinNames(findings.quickFixParts))
    end
    if condition < overhaul then
        advise("rms_sheet_recommendation_overhaul")
    end
    if isComplete and stateThen.wearExcess ~= nil and stateThen.wearExcess * 100 > WEAR_HIGH_PERCENT then
        advise("rms_sheet_recommendation_operating_conditions")
    end
    if isComplete and findings.hasPoorConsumables then
        advise("rms_sheet_recommendation_repeat_maintenance")
    end

    if condition > overhaul then
        local systems, weakestKey, weakest = stateThen.systems, nil, overhaul
        for _, systemTitle in ipairs(RealisticMechanicalSystems.SYSTEMS_ORDER) do
            local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, systemTitle)
            local system = systems[systemId]
            if system ~= nil and system.enabled ~= false and system.condition < weakest then
                weakestKey, weakest = systemId, system.condition
            end
        end
        if weakestKey ~= nil then
            advise("rms_sheet_recommendation_system_overhaul", getSystemName(vehicle, weakestKey))
        end

        local riskiestKey, highest = nil, 0
        if isComplete then
            for _, partId in ipairs(RealisticMechanicalSystems.MAJOR_SERVICE_CHECKS) do
                local wear = stateThen.partWear[partId]
                if wear ~= nil and RMS_Utils.getIsPartWorn(partId, wear) then
                    local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, RMS_Breakdowns.DEFINITIONS[partId].system)
                    local system = systems[systemId]
                    local ratio = RMS_Utils.getPartRiskRatio(partId, wear)
                    if system ~= nil and system.condition >= overhaul and ratio > highest then
                        riskiestKey, highest = systemId, ratio
                    end
                end
            end
        end
        if riskiestKey ~= nil then
            advise("rms_sheet_recommendation_system_preventive_maintenance", getSystemName(vehicle, riskiestKey),
                RMS_Utils.formatIntervalHours(vehicle:getMaintenanceLevelInterval(RealisticMechanicalSystems.MAINTENANCE_LEVELS.PREVENTIVE)))
        end
    end

    if advice[1] == nil then
        advise("rms_sheet_recommendation_all_ok")
    end
    return advice
end

---Creates the frame
-- @return table self instance of the frame
function RMS_ReportFrame.new()
    return FrameElement.new(nil, RMS_ReportFrame_mt)
end

---Wires the note lists and clones the rows of each card
function RMS_ReportFrame:initialize()
    for _, list in ipairs({ self.findingList, self.adviceList }) do
        list:setDataSource(self)
    end
    self.assessmentRows = RMS_Utils.cloneTemplate(self.assessmentRowTemplate, ASSESSMENT_ROWS)
    self.wearCauseRows = RMS_Utils.cloneTemplate(self.wearCauseRowTemplate, WEAR_CAUSES_SHOWN)
    self.systemGauges = RMS_Utils.cloneTemplate(self.systemRowTemplate, #RealisticMechanicalSystems.SYSTEMS_ORDER)
    self.specRows = RMS_Utils.cloneTemplate(self.specRowTemplate, SPEC_ROWS)
    self.summaryFigures = {}
    for index, figure in ipairs(RMS_Utils.cloneTemplate(self.summaryFigureTemplate, #SUMMARY_FIGURES)) do
        figure:getDescendantByName("label"):setText(g_i18n:getText(SUMMARY_FIGURES[index].label))
        self.summaryFigures[SUMMARY_FIGURES[index].figure] = figure:getDescendantByName("value")
    end
end

---Writes the report of a log entry
-- @param table vehicle vehicle
-- @param table entry log entry
function RMS_ReportFrame:setReport(vehicle, entry)
    self.vehicle = vehicle
    self.shownEntry = entry
    self.isFullReport = RealisticMechanicalSystems.getIsFullReport(entry)
    self:writeScreen()
    RMS_Utils.resetScrollingTexts(self)
end

---Builds the technical sheet against the factory figures
-- @param table vehicle vehicle
-- @param table stateThen condition data of the report
-- @return table rows rows of the sheet
function RMS_ReportFrame.buildVehicleSpecs(vehicle, stateThen)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local effects, rating = stateThen.effectsThen, spec.electricalRating
    local isElectric = spec.isElectricMachine
    local rows = {}

    ---Adds a row of a figure against its factory value
    -- @param string key l10n key of the row
    -- @param float nominal factory value
    -- @param float share share of the factory value left
    -- @param string? unit unit, nil for a power
    -- @param boolean isPublic true when every report reads it
    -- @param float? minPercent percentage under which the figure is out of tolerance
    local function addFigure(key, nominal, share, unit, isPublic, minPercent)
        table.insert(rows, { key = key, kind = "pair", current = nominal * share, nominal = nominal, ratio = share, unit = unit,
            isPublic = isPublic, minPercent = minPercent })
    end
    ---Adds a row of a share
    -- @param string key l10n key of the row
    -- @param float share share
    -- @param boolean? isPublic true when every report reads it
    -- @param float? minPercent percentage under which the share is out of tolerance
    local function addShare(key, share, isPublic, minPercent)
        table.insert(rows, { key = key, kind = "ratio", ratio = share, isPublic = isPublic, minPercent = minPercent })
    end

    addFigure("rms_sheet_system_condition_power", vehicle:getMotor().peakMotorPower * RMS_Fluids.KW_TO_HP,
        math.max(1 + (getRecorded(effects, "ENGINE_TORQUE_CHANGE") or 0), 0), nil, true, RMS_ReportFrame.POWER_MIN_PERCENT)
    addShare("rms_sheet_system_condition_brakes", 1 + (getRecorded(effects, "BRAKE_FORCE_CHANGE") or 0), true)

    local batteryChargeKey, batteryCapacityKey = "rms_sheet_vehicle_spec_battery_charge", "rms_sheet_vehicle_spec_battery_capacity"
    if isElectric then
        batteryChargeKey = "rms_sheet_vehicle_spec_auxiliary_battery_charge"
        batteryCapacityKey = "rms_sheet_vehicle_spec_auxiliary_battery_capacity"
    elseif spec.electricalRating.seriesBatteries > 1 then
        batteryChargeKey = "rms_sheet_vehicle_spec_battery_24v_charge"
        batteryCapacityKey = "rms_sheet_vehicle_spec_battery_24v_capacity"
    end
    table.insert(rows, { key = batteryChargeKey, kind = "ratio", ratio = stateThen.batteryCharge, isPublic = true,
        isMeasured = true, scale = RMS_ReportFrame.BATTERY_CHARGE_SCALE })

    local gearboxText, gearboxShare = readGearbox(vehicle, effects)
    table.insert(rows, { key = "rms_sheet_system_condition_transmission", kind = "text", textKey = gearboxText,
        ratio = math.clamp(gearboxShare, 0, 1) })
    addShare("rms_sheet_system_condition_cooling", math.min(getHealth(effects, "THERMOSTAT_HEALTH_CHANGE"),
        getHealth(effects, "RADIATOR_HEALTH_CHANGE"), getHealth(effects, "FAN_CLUTCH_CHANGE")))
    table.insert(rows, { key = isElectric and "rms_sheet_system_condition_energy_consumption" or "rms_sheet_system_condition_consumption",
        kind = "ratio", ratio = 1 + (getRecorded(effects, "FUEL_CONSUMPTION_CHANGE") or 0), isConsumption = true })
    if RMS_Breakdowns.DEFINITIONS.HYDRAULIC_PUMP_WEAR.fitsMachine(vehicle) then
        addShare("rms_sheet_system_condition_hydraulic", 1 + (getRecorded(effects, "HYDRAULIC_SPEED_CHANGE") or 0), false,
            RMS_ReportFrame.HYDRAULIC_FLOW_MIN_PERCENT)
    end

    if isElectric then
        local capacityShare = RMS_ElectricDrive.getCapacityShare(math.clamp(stateThen.systems.fuel.condition, 0, 1),
            getRecorded(effects, "TRACTION_BATTERY_CAPACITY_CHANGE") or 0)
        addFigure("rms_sheet_vehicle_spec_traction_battery_capacity", spec.tractionBatteryNominalCapacity, capacityShare, "kWh", true,
            RMS_ReportFrame.TRACTION_BATTERY_MIN_PERCENT)
    else
        addFigure("rms_sheet_vehicle_spec_max_alternator_current", rating.alternatorA, getHealth(effects, "ALTERNATOR_HEALTH_CHANGE"),
            "A", false, RMS_ReportFrame.ALTERNATOR_MIN_PERCENT)
    end
    addFigure(batteryCapacityKey, rating.ratedCapacityAh, getHealth(effects, "BATTERY_HEALTH_CHANGE"), "Ah", false,
        RMS_ReportFrame.BATTERY_CAPACITY_MIN_PERCENT)

    return rows
end

---Lists the breakdowns found, worst first, with what the advice reads
-- @return table findings findings the advice reads
-- @return integer shownCount number of breakdowns shown
function RMS_ReportFrame:collectBreakdowns()
    local breakdowns = self.shownEntry.stateThen.faultsThen
    local findings = { activeCount = 0, poorParts = {}, quickFixParts = {}, hasPoorConsumables = false }
    local shownCount = 0

    local ids = {}
    for id in pairs(breakdowns) do
        table.insert(ids, id)
    end
    table.sort(ids, function(a, b)
        local stageA, stageB = breakdowns[a].stage, breakdowns[b].stage
        if stageA == stageB then
            return a < b
        end
        return stageA > stageB
    end)

    local sources = RealisticMechanicalSystems.FAULT_ORIGINS
    for _, id in ipairs(ids) do
        local breakdown, definition = breakdowns[id], RMS_Breakdowns.DEFINITIONS[id]
        findings.hasPoorConsumables = findings.hasPoorConsumables or id == LOW_GRADE_SUPPLIES
        if breakdown.isVisible and definition.isPartFault then
            shownCount = shownCount + 1
            local partName = RMS_Utils.getBreakdownPartName(id, self.vehicle)
            local isActive = breakdown.isActive
            if isActive then
                findings.activeCount = findings.activeCount + 1
            elseif breakdown.source == sources.DEFECTIVE_PARTS then
                findings.poorParts[partName] = true
            elseif breakdown.source == sources.MAKESHIFT then
                findings.quickFixParts[partName] = true
            end
            local severityLabel, descriptionText = RMS_Utils.getBreakdownTexts(self.vehicle, id, breakdown)
            table.insert(self.findingLines, { title = partName, severity = severityLabel, text = descriptionText, stage = breakdown.stage,
                isActive = isActive })
        end
    end
    return findings, shownCount
end

---Rebuilds every section of the report from the stored log entry
function RMS_ReportFrame:writeScreen()
    local vehicle, entry = self.vehicle, self.shownEntry
    local stateThen = entry.stateThen
    local spec = vehicle.spec_RealisticMechanicalSystems

    self.reportHeading:setText(g_i18n:getText("rms_sheet_header_title") .. " #" .. entry.id - 1, nil, nil, true)
    self.reportVehicleImage:setImageFilename(vehicle:getImageFilename())

    self.reportSubtitle:setText(table.concat({
        vehicle:getFullName(),
        RMS_Utils.formatMaintenanceLogDate(entry),
        string.format("%s (%s)", g_i18n:getText(entry.type),
            RMS_Utils.formatServiceOption(vehicle, entry.type, entry.firstChoice)),
        g_i18n:getText(entry.location),
        string.format("%d %s", stateThen.age, g_i18n:getText("rms_garage_age_unit")),
        RMS_Utils.formatLogHours(stateThen),
        "ODO " .. RMS_Utils.formatOdometerKilometers(stateThen.odometerKilometers)
    }, " · "), nil, nil, true)

    local figures = self.summaryFigures
    figures.condition:setText(RMS_Utils.describeCondition(stateThen.condition, self.isFullReport))
    figures.condition:setTextColor(RMS_Utils.getConditionTint(stateThen.condition, self.isFullReport))
    figures.service:setText(g_i18n:getText(RealisticMechanicalSystems.STATES[RMS_Utils.getServiceStanding(stateThen.serviceProgress)]))
    figures.service:setTextColor(RMS_Utils.getServiceColor(stateThen.serviceProgress))

    local riskTier
    for systemId in pairs(stateThen.systems) do
        local tier = RMS_Utils.getBreakdownRiskTier(RMS_Utils.getSystemRiskRatio(vehicle, systemId, stateThen.partWear))
        if tier ~= nil and (riskTier == nil or tier > riskTier) then
            riskTier = tier
        end
    end
    self.assessmentLines = {
        {'rms_garage_label_reliability', RMS_Utils.describeReliability(spec.reliability), {RMS_Utils.getReliabilityColor(spec.reliability)}},
        {'rms_garage_label_service_access', RMS_Utils.formatServiceAccess(vehicle), {RMS_Utils.getServiceAccessColor(vehicle)}},
        {'rms_sheet_breakdown_risk_title', RMS_Utils.formatBreakdownRisk(riskTier),
            riskTier ~= nil and {RMS_Utils.getReverseScaleColor(riskTier, 1, 1, 2, 2, false)} or RMS_Utils.COLOR.TEXT_DIM}
    }

    self.systemStateLines = {}
    for _, systemTextKey in ipairs(RealisticMechanicalSystems.SYSTEMS_ORDER) do
        local systemId = RMS_Utils.getSystemId(RealisticMechanicalSystems.SYSTEMS, systemTextKey)
        local system = stateThen.systems[systemId]
        if system ~= nil and system.enabled ~= false
            and RealisticMechanicalSystems.getIsSystemFollowed(vehicle.spec_RealisticMechanicalSystems, systemId) then
            local ratio = RMS_Utils.getSystemRiskRatio(vehicle, systemId, stateThen.partWear)
            table.insert(self.systemStateLines, {systemTextKey, math.clamp(system.condition, 0, 1), RMS_Utils.getBreakdownRiskTier(ratio)})
        end
    end

    self.sheetLines = RMS_ReportFrame.buildVehicleSpecs(vehicle, stateThen)

    self.findingLines = {}
    local findings, shownCount = self:collectBreakdowns()
    figures.breakdowns:setText(tostring(shownCount))
    if self.isFullReport then
        self:addWornPartRows()
    end
    self.breakdownsCardTitle:setText(g_i18n:getText(self.isFullReport and "rms_sheet_breakdowns_worn_title"
        or "rms_sheet_detected_breakdowns_title"))
    if self.findingLines[1] == nil then
        table.insert(self.findingLines, {title = g_i18n:getText(self.isFullReport and "rms_sheet_no_breakdowns_worn"
            or "rms_record_inspection_desc_no_breakdowns"), text = "", severity = ""})
    end

    self.adviceLines = RMS_ReportFrame.getRecommendations(vehicle, stateThen, findings, self.isFullReport)

    self:renderAssessmentRows()
    self:renderWear()
    self:renderSystemRows()
    self:renderSpecRows()
    for _, list in ipairs({ self.findingList, self.adviceList }) do
        list:reloadData()
    end

    RMS_Utils.fitValuePills(self)
end

---Columns of rows the focus moves over: the breakdown list and the recommendation list
-- @return table columns columns of rows of elements
function RMS_ReportFrame:getFocusColumns()
    return { { { self.findingList } }, { { self.adviceList } } }
end

---
function RMS_ReportFrame:getNumberOfItemsInSection(list, section)
    if list == self.adviceList then
        return #self.adviceLines
    end
    return #self.findingLines
end

---
function RMS_ReportFrame:populateCellForItemInSection(list, section, index, cell)
    if list == self.adviceList then
        self:writeAdviceCell(index, cell)
    else
        self:writeFindingCell(index, cell)
    end
end

---Paints the inspection assessment
function RMS_ReportFrame:renderAssessmentRows()
    for index, row in ipairs(self.assessmentRows) do
        local data = self.assessmentLines[index]
        local isAvailable = data[1] ~= "rms_sheet_breakdown_risk_title" or self.isFullReport
        local valueText = isAvailable and data[2] or g_i18n:getText("rms_sheet_state_not_available")
        row:getDescendantByName("label"):setTextColor(unpack(isAvailable and RMS_Utils.COLOR.TEXT or RMS_Utils.COLOR.TEXT_DIM))
        row:getDescendantByName("value"):setTextColor(unpack(isAvailable and data[3] or RMS_Utils.COLOR.TEXT_DIM))
        RMS_Utils.writeRow(row, g_i18n:getText(data[1]), valueText)
    end
end

---Returns the colour of an extra wear in percent
-- @param float percent extra wear (%)
-- @return float r red
-- @return float g green
-- @return float b blue
-- @return float a alpha
local function getWearColor(percent)
    return RMS_Utils.getReverseScaleColor(percent, WEAR_NORMAL_PERCENT, WEAR_NORMAL_PERCENT, WEAR_HIGH_PERCENT, 100, false)
end

---Writes the extra wear of the machine and its three main causes
function RMS_ReportFrame:renderWear()
    local data = self.shownEntry.stateThen
    self.wearBlock:setVisible(data.wearExcess ~= nil)
    if data.wearExcess == nil then
        return
    end

    local shares = {}
    for alias, share in pairs(data.wearCauses) do
        local key = WEAR_CAUSE_TEXTS[alias]
        if key ~= nil then
            shares[key] = (shares[key] or 0) + share * 100
        end
    end
    local causes = {}
    for key, percent in pairs(shares) do
        if percent >= WEAR_CAUSE_MIN_PERCENT then
            table.insert(causes, { key = key, percent = percent })
        end
    end
    table.sort(causes, function(a, b)
        if a.percent ~= b.percent then
            return a.percent > b.percent
        end
        return a.key < b.key
    end)

    local percent = data.wearExcess * 100
    if percent < WEAR_NORMAL_PERCENT then
        self.wearValue:setText(g_i18n:getText("rms_sheet_wear_normal"))
    else
        -- Round before the native integer formatter truncates
        self.wearValue:setText(string.format(g_i18n:getText("rms_sheet_wear_percent"), g_i18n:formatNumber(MathUtil.round(percent), 0)))
    end
    self.wearValue:setTextColor(getWearColor(percent))

    for index, row in ipairs(self.wearCauseRows) do
        local cause = causes[index]
        local labelElement, valueElement = row:getDescendantByName("label"), row:getDescendantByName("value")
        labelElement:setVisible(cause ~= nil or index == 1)
        valueElement:setVisible(cause ~= nil)
        if cause ~= nil then
            labelElement:setText(g_i18n:getText(cause.key))
            valueElement:setText(string.format(g_i18n:getText("rms_sheet_wear_percent"), g_i18n:formatNumber(cause.percent, 1)))
            if cause.percent >= WEAR_NORMAL_PERCENT then
                valueElement:setTextColor(getWearColor(cause.percent))
            else
                valueElement:setTextColor(unpack(RMS_Utils.COLOR.TEXT))
            end
        end
    end
    if #causes == 0 then
        self.wearCauseRows[1]:getDescendantByName("label"):setText(g_i18n:getText("rms_sheet_wear_no_cause"))
    end
end

---Paints one gauge per enabled system
function RMS_ReportFrame:renderSystemRows()
    for index, row in ipairs(self.systemGauges) do
        local data = self.systemStateLines[index]
        row:setVisible(data ~= nil)

        if data ~= nil then
            local nameElement, valueElement, riskText = row:getDescendantByName("name"), row:getDescendantByName("value"),
                row:getDescendantByName("risk")
            local condition = data[2]
            local percent = condition * 100
            local riskTier = data[3]
            nameElement:setText(g_i18n:getText(RMS_Utils.getSystemLabel(self.vehicle, data[1])))

            if self.isFullReport then
                valueElement:setText(writePercent(percent))
                riskText:setText(RMS_Utils.formatBreakdownRisk(riskTier))
                if riskTier ~= nil then
                    riskText:setTextColor(RMS_Utils.getReverseScaleColor(riskTier, 1, 1, 2, 2, false))
                else
                    riskText:setTextColor(unpack(RMS_Utils.COLOR.TEXT_DIM))
                end
                valueElement:setTextColor(RMS_Utils.getScaleColor(percent, 95, 80, 60, 40, true))
            else
                valueElement:setText(RMS_Utils.describeCondition(condition, false))
                valueElement:setTextColor(RMS_Utils.getConditionTint(condition, false))
                riskText:setText(g_i18n:getText("rms_sheet_state_not_available"))
                riskText:setTextColor(unpack(RMS_Utils.COLOR.TEXT_DIM))
            end
        end
    end

    self.systemGauges[1].parent:invalidateLayout()
end

---Paints what the machine still delivers against its factory figures
function RMS_ReportFrame:renderSpecRows()
    local isComplete = self.isFullReport
    local conditionNames = {}
    for tier, name in ipairs(RMS_Utils.CONDITION_STATE_NAMES) do
        conditionNames[tier] = g_i18n:getText(RealisticMechanicalSystems.STATES[name])
    end

    for index, row in ipairs(self.specRows) do
        local figure = self.sheetLines[index]
        row:setVisible(figure ~= nil)
        if figure ~= nil then
            local labelElement, valueElement = row:getDescendantByName("label"), row:getDescendantByName("value")
            local isRead = isComplete or figure.isPublic
            local valueText = g_i18n:getText("rms_sheet_state_not_available")
            labelElement:setTextColor(unpack(isRead and RMS_Utils.COLOR.TEXT or RMS_Utils.COLOR.TEXT_DIM))
            if not isRead then
                valueElement:setTextColor(unpack(RMS_Utils.COLOR.TEXT_DIM))
            elseif figure.isConsumption then
                local percent = math.max(figure.ratio, 0) * 100
                local limit = RMS_ReportFrame.CONSUMPTION_MAX_PERCENT
                valueText = writePercent(percent)
                valueElement:setTextColor(RMS_Utils.getReverseScaleColor(percent, limit, limit, limit, limit, isComplete))
            else
                local percent = math.clamp(figure.ratio, 0, 1) * 100
                local steps = figure.scale or RMS_ReportFrame.SHEET_SCALE
                if figure.minPercent ~= nil then
                    local limit = figure.minPercent
                    steps = { IDEAL = limit, HIGH = limit, MID = limit, LOW = limit }
                end
                if figure.kind == "pair" and figure.unit == nil then
                    valueText = RMS_Utils.formatPower(figure.current) .. " | " .. RMS_Utils.formatPower(figure.nominal)
                elseif figure.kind == "pair" then
                    valueText = string.format("%s | %s %s", formatTenth(figure.current), formatTenth(figure.nominal), figure.unit)
                elseif figure.kind == "text" then
                    valueText = g_i18n:getText(figure.textKey)
                elseif isComplete or figure.isMeasured then
                    valueText = writePercent(percent)
                else
                    valueText = RMS_Utils.getScaleLabel(percent, steps.IDEAL, steps.HIGH, steps.MID, steps.LOW, unpack(conditionNames))
                end
                valueElement:setTextColor(RMS_Utils.getScaleColor(percent, steps.IDEAL, steps.HIGH, steps.MID, steps.LOW,
                    isComplete and figure.minPercent == nil))
            end
            RMS_Utils.fitRowText(labelElement, valueElement, g_i18n:getText(figure.key), valueText)
        end
    end

    self.specRows[1].parent:invalidateLayout()
end

---Adds the worn parts of a complete report under the breakdowns
-- @return integer count number of worn parts added
function RMS_ReportFrame:addWornPartRows()
    local color = { RMS_Utils.getReverseScaleColor(3, 1, 1, 2, 3, false) }
    local entries = RMS_Utils.getWornPartEntries(self.vehicle, self.shownEntry.stateThen, RMS_Utils.WORN_PARTS_SHOWN)
    for _, entry in ipairs(entries) do
        table.insert(self.findingLines, { title = entry.title, severity = entry.severity, text = entry.text, color = color })
    end
    return #entries
end

---Fills one detected breakdown or worn part
-- @param integer index row
-- @param table cell cell to fill
function RMS_ReportFrame:writeFindingCell(index, cell)
    RMS_Utils.applyScrollSpeed(cell)
    local data = self.findingLines[index]
    local stageColor = data.color or (data.isActive == false and RMS_Utils.COLOR.TEXT_DIM or RMS_Utils.COLOR.STAGE[data.stage or 1])
    local severityElement = cell:getAttribute("reportBreakdownsSeverity")
    local hasSeverity = data.severity ~= ""
    local description = data.text
    local isEmptyState = not hasSeverity and description == ""

    local titleElement = cell:getAttribute("reportBreakdownsTitle")
    local emptyTitleElement = cell:getAttribute("reportBreakdownsEmptyTitle")
    local textElement = cell:getAttribute("reportBreakdownsText")

    cell:getAttribute("reportBreakdownsIcon"):setImageColor(nil, unpack(stageColor))
    titleElement:setVisible(not isEmptyState)
    titleElement:setText(data.title)
    emptyTitleElement:setVisible(isEmptyState)
    emptyTitleElement:setText(data.title)
    severityElement:setVisible(hasSeverity)
    severityElement:setText(data.severity)
    severityElement:setTextColor(unpack(stageColor))
    textElement:setText(description)
end

---Fills one recommendation with its prebuilt line
-- @param integer index row
-- @param table cell cell to fill
function RMS_ReportFrame:writeAdviceCell(index, cell)
    RMS_Utils.applyScrollSpeed(cell)
    cell:getAttribute("adviceText"):setText(self.adviceLines[index])
end
