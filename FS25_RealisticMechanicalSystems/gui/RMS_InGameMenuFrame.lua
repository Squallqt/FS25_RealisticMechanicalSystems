-- Copyright © 2026 Squallqt. All rights reserved.

---Fleet and settings page of the in-game menu
RMS_InGameMenuFrame = {}
RMS_InGameMenuFrame.MOD_DIR = g_currentModDirectory
RMS_InGameMenuFrame.PAGE_NAME = "pageRMSFleet"
RMS_InGameMenuFrame.REFRESH_INTERVAL_MS = 5000
RMS_InGameMenuFrame.MAP_ZOOM_DEFAULT = 7
RMS_InGameMenuFrame.MAP_ZOOM_MIN = 1
RMS_InGameMenuFrame.MAP_ZOOM_MAX = RMS_InGameMenuFrame.MAP_ZOOM_DEFAULT * 4
RMS_InGameMenuFrame.MAP_ZOOM_STEP = 1.25
RMS_InGameMenuFrame.SCREEN_EDGE_SLIDER_MARGIN_X = 0
RMS_InGameMenuFrame.MENU_BUTTON_COUNT = 7
RMS_InGameMenuFrame.SUB_CATEGORY = {
    ACTIVE = 1,
    SERVICE = 2,
    SETTINGS = 3
}
RMS_InGameMenuFrame.SORT = {
    DEADLINE = 1,
    NAME = 2,
    HOURS = 3
}
RMS_InGameMenuFrame.URGENCY = {
    NONE = 0,
    SOON = 1,
    OVERDUE = 2
}
RMS_InGameMenuFrame.DEADLINE = {
    DAYS = 1,
    BALES = 2,
    WORKSHOP = 3,
    NONE = 4
}
RMS_InGameMenuFrame.GREASING_VISIBLE_ROWS = 6

local SUB_CATEGORY = RMS_InGameMenuFrame.SUB_CATEGORY
local SORT = RMS_InGameMenuFrame.SORT
local URGENCY = RMS_InGameMenuFrame.URGENCY
local DEADLINE = RMS_InGameMenuFrame.DEADLINE
local SORT_TEXT_KEYS = {"rms_fleet_sort_deadline", "rms_fleet_sort_name", "rms_fleet_sort_hours"}
local TRACKED_SORTS = {SORT.DEADLINE, SORT.NAME, SORT.HOURS}
local UNTRACKED_SORTS = {SORT.NAME, SORT.HOURS}
local COLOR_LATE_TRACK = {0.102, 0.0103, 0.0103, 1.0}
local GREASING_STATE = {
    done = { value = "rms_grease_hud_done", banner = "rms_fleet_greasing_done" },
    due = { value = "rms_inspection_status_grease_due", banner = "rms_inspection_status_grease_due" },
    late = { value = "rms_inspection_status_grease_late", banner = "rms_report_wear_lubrication" }
}
-- each footer button of the page: its input, its text, its method
local MENU_BUTTONS = {
    levelUp = { "MENU_BACK", nil, "onClickBack" },
    nextPage = { "MENU_PAGE_NEXT", "ui_ingameMenuNext", "onPageNext" },
    prevPage = { "MENU_PAGE_PREV", "ui_ingameMenuPrev", "onPagePrevious" },
    enterVehicle = { "MENU_EXTRA_2", "button_enterVehicle", "onTryEnterVehicle" },
    sellVehicle = { "MENU_CANCEL", "ui_sellItem", "onSellSelectedVehicle" },
    maintenanceLog = { "MENU_ACTIVATE", "rms_ws_label_maintenance_log", "onShowMaintenanceLog" },
    exclusion = { "MENU_EXTRA_1", nil, "onToggleExclusion" }
}

local RMS_InGameMenuFrame_mt = Class(RMS_InGameMenuFrame, TabbedMenuFrameElement)

---Returns the colour of an urgency
-- @param integer urgency RMS_InGameMenuFrame.URGENCY
-- @return table color rgba color
local function getUrgencyColor(urgency)
    if urgency == URGENCY.OVERDUE then
        return RMS_Utils.COLOR.ALERT
    elseif urgency == URGENCY.SOON then
        return RMS_Breakdowns.COLORS.WARNING
    end
    return RMS_Utils.COLOR.HIGHLIGHT
end

---Formats a service's progress through its hours and its months
-- @param table schedule service schedule
-- @return string text progress
local function formatServiceProgress(schedule)
    return string.format(g_i18n:getText("rms_service_either"),
        g_i18n:formatNumber(schedule.used, 1) .. " / " .. RMS_Utils.formatHours(schedule.interval),
        g_i18n:formatNumber(schedule.monthsRun, 0) .. " / " .. RMS_Utils.formatMonths(schedule.months))
end

---Returns what every logged service of the machine cost
-- @param table vehicle vehicle
-- @return float cost total cost
local function getTotalCost(vehicle)
    local totalCost = 0
    for _, entry in ipairs(vehicle.spec_RealisticMechanicalSystems.maintenanceLog) do
        totalCost = totalCost + entry.price
    end
    return totalCost
end

---Returns the price of the running service
-- @param table vehicle vehicle
-- @return float price price, 0 when unknown
local function getCommittedCost(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local price = spec.pendingServicePrice
    if price ~= nil and price > 0 then
        return price
    end

    if spec.currentState == RealisticMechanicalSystems.STATUS.REFILL then
        return RMS_FluidWorkshop.getTransactionPrice(vehicle, spec.currentState, spec.workshopType,
            spec.serviceOptionOne, spec.serviceOptionTwo) or 0
    end
    return vehicle:getServicePrice(spec.currentState, spec.serviceOptionOne, spec.serviceOptionTwo)
end

---Tells whether the fleet lists a vehicle of the farm
-- @param table vehicle vehicle
-- @param integer farmId farm of the player
-- @return boolean canDisplay true when the fleet lists it
local function canDisplayVehicle(vehicle, farmId)
    return g_currentMission.accessHandler:canPlayerAccess(vehicle)
        and vehicle:getOwnerFarmId() == farmId
        and vehicle:getShowInVehiclesOverview()
        and g_storeManager:getItemByXMLFilename(vehicle.configFileName) ~= nil
end

---Returns the colour of a greasing state
-- @param string state "done", "due" or "late"
-- @return table color rgba color
local function getGreasingColor(state)
    if state == "late" then
        return RMS_Utils.COLOR.ALERT
    elseif state == "due" then
        return RMS_Breakdowns.COLORS.WARNING
    end
    return RMS_Utils.COLOR.HIGHLIGHT
end

---Formats the interval of a greasing tier
-- @param table tier greasing tier
-- @return string text interval
local function formatTierPeriod(tier)
    if tier.unit == "months" then
        return tier.interval == 1 and g_i18n:getText("rms_fleet_greasing_period_month")
            or string.format(g_i18n:getText("rms_fleet_greasing_period_months"), tier.interval)
    elseif tier.unit == "bales" then
        return string.format(g_i18n:getText("rms_fleet_greasing_period_bales"), tier.interval)
    elseif tier.interval > 1 then
        return string.format(g_i18n:getText("rms_fleet_greasing_period_days"), tier.interval)
    end
    return g_i18n:getText("rms_fleet_greasing_period_day")
end

---Formats how late a greasing tier is
-- @param table tier greasing tier
-- @param float delay delay in the unit of the tier
-- @return string text delay
local function formatTierDelay(tier, delay)
    local count = math.ceil(delay)
    if tier.unit == "months" then
        return string.format(g_i18n:getText("rms_fleet_months_late"), count)
    elseif tier.unit == "bales" then
        return string.format(g_i18n:getText("rms_fleet_bales_late"), count)
    end
    return string.format(g_i18n:getText(count == 1 and "rms_fleet_day_late" or "rms_fleet_days_late"), count)
end

---Formats the countdown to the next greasing
-- @param string? amount time until next greasing
-- @return string text time left or the daily interval
local function formatGreasingCountdown(amount)
    return amount ~= nil and string.format(g_i18n:getText("rms_fleet_greasing_in"), amount)
        or g_i18n:getText("rms_fleet_greasing_period_day")
end

---Returns an amount of a greasing interval as a deadline, rounded up
-- @param table tier greasing tier
-- @param float amount amount in the unit of the tier
-- @return integer kind RMS_InGameMenuFrame.DEADLINE
-- @return integer deadline days, or bales for an interval in bales
local function getTierDeadline(tier, amount)
    local count = math.ceil(amount)
    if tier.unit == "bales" then
        return DEADLINE.BALES, count
    elseif tier.unit == "months" then
        return DEADLINE.DAYS, count * g_currentMission.environment.daysPerPeriod
    end
    return DEADLINE.DAYS, count
end

---Returns when the greasing of a row falls due, below zero once late
-- @param table greasing greasing reading
-- @return integer kind RMS_InGameMenuFrame.DEADLINE
-- @return integer deadline days, or bales when only bales count
local function getGreasingDeadline(greasing)
    if greasing.due > 0 then
        local kind, late = getTierDeadline(greasing.latest, greasing.latest.late)
        return kind, -late
    end

    local kind, deadline = DEADLINE.NONE, 0
    -- an implement greased only daily falls due at its daily interval
    for _, tier in pairs(next(greasing.nextByUnit) ~= nil and greasing.nextByUnit or { greasing.frequent }) do
        local tierKind, left = getTierDeadline(tier, math.max(tier.interval - tier.elapsed, 0))
        if tierKind < kind or tierKind == kind and left < deadline then
            kind, deadline = tierKind, left
        end
    end
    return kind, deadline
end

---Returns the line of the power a tool asks of its tractor, empty without any
-- @param table storeItem store item of the tool
-- @param table vehicle tool
-- @return string text line of the power
local function getNeededPowerText(storeItem, vehicle)
    local neededPower = storeItem.specs.neededPower
    local configured = neededPower.config[vehicle.configurations.powerConsumer]
    local minPower = configured or neededPower.base or 0
    if minPower == 0 then
        return ""
    end

    local maxPower = configured == nil and neededPower.maxPower or minPower
    local minValue = g_i18n:getPower(minPower)
    local maxValue = g_i18n:getPower(maxPower)
    local value = string.format(g_i18n:getText("shop_maxPowerValueSingle"), MathUtil.round(minValue))
    if minValue ~= maxValue then
        value = string.format(g_i18n:getText("shop_maxPowerValueRange"), MathUtil.round(minValue), MathUtil.round(maxValue))
    end
    return string.format("%s %s", g_i18n:getText("shop_neededPower"), value)
end

---Returns the urgency of a greasing
-- @param table greasing greasing reading
-- @return integer urgency RMS_InGameMenuFrame.URGENCY
local function getGreasingUrgency(greasing)
    if greasing.due > 0 then
        return greasing.state == "late" and URGENCY.OVERDUE or URGENCY.SOON
    end
    return greasing.progress >= RMS_Config.MACHINE.DUE_SOON_RATIO and URGENCY.SOON or URGENCY.NONE
end

---Fills a row from a greasing
-- @param table row fleet row
-- @param table greasing greasing reading
local function showGreasing(row, greasing)
    row.urgency = getGreasingUrgency(greasing)
    row.label = g_i18n:getText("rms_grease_hud_title")
    row.condition, row.conditionColor = g_i18n:getText(GREASING_STATE[greasing.state].value), getGreasingColor(greasing.state)
    row.status = greasing.due > 0 and string.format(g_i18n:getText("rms_grease_gun_points"), greasing.due)
        or formatGreasingCountdown(RMS_Greasing.formatNext(greasing))
    row.deadlineKind, row.deadline = getGreasingDeadline(greasing)
end

---Fills a row from the next service
-- @param table row fleet row
-- @param table schedule service schedule
local function showService(row, schedule)
    row.urgency = schedule.overdue and URGENCY.OVERDUE
        or schedule.progress >= RMS_Config.MACHINE.DUE_SOON_RATIO and URGENCY.SOON or URGENCY.NONE
    row.status = formatServiceProgress(schedule)
    row.deadlineKind = DEADLINE.DAYS
    row.deadline = math.min((schedule.interval - schedule.used) / RMS_Config.GREASING.DAY_HOURS,
        (schedule.months - schedule.monthsRun) * g_currentMission.environment.daysPerPeriod)
    if schedule.overdue then
        row.label = g_i18n:getText(RealisticMechanicalSystems.STATUS.MAINTENANCE)
        row.condition, row.conditionColor = g_i18n:getText("rms_fleet_overdue_label"), RMS_Utils.COLOR.ALERT
    end
end

---Builds the fleet row of a vehicle
-- @param table vehicle vehicle
-- @param boolean isTracked true when RMS tracks the vehicle
-- @return table row fleet row
local function buildRow(vehicle, isTracked)
    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    local category = g_storeManager:getCategoryByName(storeItem.categoryName)
    local row = {
        vehicle = vehicle,
        isTracked = isTracked,
        isServicing = false,
        name = vehicle:getFullName(),
        image = storeItem.imageFilename,
        categoryName = category.name,
        categoryTitle = category.title,
        categoryImage = category.image,
        categoryOrder = category.orderId,
        hours = RMS_Utils.getHourMeter(vehicle),
        label = "",
        status = "",
        urgency = URGENCY.NONE,
        deadlineKind = DEADLINE.NONE,
        deadline = 0
    }

    if not isTracked then
        local implementSpec = vehicle.spec_rmsImplementGreasing
        if implementSpec ~= nil and implementSpec.isVehicleNeedLubricate then
            row.isImplement, row.greasing = true, RMS_Greasing.read(vehicle)
            showGreasing(row, row.greasing)
        else
            row.status = g_i18n:getText(RealisticMechanicalSystems.getExclusionReason(vehicle))
        end
        return row
    end

    local reading = RMS_Utils.getInspectionReading(vehicle)
    row.label, row.condition, row.conditionColor = g_i18n:getText("rms_fleet_check"), reading.conditionText, reading.conditionColor
    row.isServicing = vehicle:isUnderService()
    row.schedule = vehicle:getServiceSchedule()

    if row.isServicing then
        local duration = vehicle:getServiceDuration()
        row.status = string.format("%s · %s", RMS_Utils.formatServiceState(vehicle:getCurrentStatus()), RMS_Utils.formatDuration(duration))
        row.deadlineKind, row.deadline = DEADLINE.WORKSHOP, duration
        return row
    end

    if row.schedule ~= nil then
        showService(row, row.schedule)
    end
    row.serviceStatus, row.serviceUrgency = row.status, row.urgency

    -- grease points to do come before a service only nearing its interval
    local greasing = RMS_Greasing.read(vehicle)
    local greasingUrgency = getGreasingUrgency(greasing)
    if greasingUrgency > row.urgency or greasingUrgency == URGENCY.SOON and row.urgency == URGENCY.SOON and greasing.due > 0 then
        showGreasing(row, greasing)
    end

    return row
end

---Tells whether a row sorts before another in a sort mode
-- @param integer sortMode RMS_InGameMenuFrame.SORT
-- @param table a first row
-- @param table b second row
-- @return boolean isBefore true when a sorts before b
local function isRowBefore(sortMode, a, b)
    if sortMode == SORT.DEADLINE and a.urgency ~= b.urgency then
        return a.urgency > b.urgency
    elseif sortMode == SORT.DEADLINE and a.deadlineKind ~= b.deadlineKind then
        return a.deadlineKind < b.deadlineKind
    elseif sortMode == SORT.DEADLINE and a.deadline ~= b.deadline then
        return a.deadline < b.deadline
    elseif sortMode == SORT.HOURS and a.hours ~= b.hours then
        return a.hours > b.hours
    end

    local nameA, nameB = string.lower(a.name), string.lower(b.name)
    if nameA ~= nameB then
        return nameA < nameB
    end
    return tostring(a.vehicle.uniqueId) < tostring(b.vehicle.uniqueId)
end

---Loads the frame layout and returns the frame
-- @return table frame fleet frame
function RMS_InGameMenuFrame.register()
    local frame = RMS_InGameMenuFrame.new()
    local filename = RMS_InGameMenuFrame.MOD_DIR .. "gui/RMS_InGameMenuFrame.xml"
    g_gui:loadGui(filename, "rmsInGameMenuFleetFrame", frame, false)
    RMS_Utils.registerScreenFocus(frame)
    return frame
end

---Create instance of RMS_InGameMenuFrame
-- @return table self instance of the frame
function RMS_InGameMenuFrame.new()
    local self = TabbedMenuFrameElement.new(nil, RMS_InGameMenuFrame_mt)
    self.subCategoryState = SUB_CATEGORY.ACTIVE
    self.vehicleMapZoom = RMS_InGameMenuFrame.MAP_ZOOM_DEFAULT
    return self
end

---Refreshes the balance box
function RMS_InGameMenuFrame:updateBalanceDisplay()
    RMS_Utils.setBalance(self.moneyBox, self.moneyBoxBg, self.balanceElement)
end

---Builds the footer actions, wires the tabs and lists, then fills the page
function RMS_InGameMenuFrame:initialize()
    RMS_InGameMenuFrame:superClass().initialize(self)

    self.backButtonInfo = { inputAction = InputAction.MENU_BACK }
    for name, button in pairs(MENU_BUTTONS) do
        self[name .. "ButtonInfo"] = { inputAction = InputAction[button[1]], text = button[2] ~= nil and g_i18n:getText(button[2]) or nil,
            callback = function() self[button[3]](self) end }
    end

    for index, tab in ipairs(self.subCategoryTabs) do
        tab.getIsSelected = function()
            return index == self.subCategoryState
        end
        RMS_Utils.mirrorSelectionToChildren(tab)
    end
    self.subCategoryPaging:setTexts({"1", "2", "3"})
    self.subCategoryPaging:setState(self.subCategoryState, false)
    self.subCategoryBox:invalidateLayout()

    self.greasingTiers = {}
    for _, list in ipairs({self.categoryList, self.machineList, self.greasingList}) do
        list:setDataSource(self)
        list:setDelegate(self)
    end
    self.conditionCard:initialize()
    self.factRows = RMS_Utils.cloneTemplate(self.factRowTemplate, 4)
    self.serviceRows = RMS_Utils.cloneTemplate(self.serviceRowTemplate, 5)
    self.wearExtraValue:setTextColor(unpack(RMS_Utils.COLOR.ALERT))
    self.wearExtraBar.color = RMS_Utils.COLOR.ALERT

    self.locationButton.getIsSelected = function()
        return self.showMap
    end
    RMS_Utils.mirrorSelectionToChildren(self.locationButton)
    RMS_Utils.centerActionContent(self.locationButton)

    self.pillValueColor = {unpack(self.serviceRows[1]:getDescendantByName("value").textColor)}
    self.serviceFootValue:setTextColor(unpack(RMS_Utils.COLOR.TEXT_DIM))

    RMS_SettingsPage.initializeControls(self)
    self.settingsContainer:setVisible(false)
    self:setMenuButtonInfo({self.backButtonInfo, self.prevPageButtonInfo, self.nextPageButtonInfo})
end

---Tells whether the navigator shows a view opened from another one
-- @return boolean isNested true for a view opened from another one
function RMS_InGameMenuFrame:getIsNestedView()
    return self.subCategoryState == SUB_CATEGORY.ACTIVE and (self.isUntrackedView or not self.isCategoryView)
end

---Shows a main tab from its first view, the last one being the settings page
-- @param integer state RMS_InGameMenuFrame.SUB_CATEGORY
function RMS_InGameMenuFrame:updateSubCategoryPages(state)
    local isSettings = state == SUB_CATEGORY.SETTINGS

    self.subCategoryState = state
    self.subCategoryPaging:setState(state, false)
    self.isUntrackedView = false
    self.isCategoryView = state == SUB_CATEGORY.ACTIVE
    self.focusedCategory = nil
    self.categoryName = nil
    self.selectedVehicle = nil
    self.showMap = false

    self.fleetPage:setVisible(not isSettings)
    self.settingsContainer:setVisible(isSettings)
    if isSettings then
        RMS_SettingsPage.show(self)
    end

    self:reloadRows()
    self:focusNavigator()
    RMS_Utils.resetScrollingTexts(isSettings and self.settingsContainer or self.fleetPage)
end

---Keeps the settings slider at the native screen edge
function RMS_InGameMenuFrame:updateScreenEdgeSliders()
    local sliderBox = self.settingsSliderBox
    local width, height = sliderBox.absSize[1], sliderBox.absSize[2]
    if self.settingsSliderWidth == width and self.settingsSliderHeight == height then
        return
    end

    self.settingsSliderWidth, self.settingsSliderHeight = width, height
    sliderBox:setAbsolutePosition(1 - width - RMS_InGameMenuFrame.SCREEN_EDGE_SLIDER_MARGIN_X, 0.5 - height * 0.5)
    for _, child in ipairs(sliderBox.elements) do
        child:updateAbsolutePosition()
    end
end

---Called on frame open
function RMS_InGameMenuFrame:onFrameOpen()
    self.subCategoryBox:invalidateLayout()
    self.subCategoryPaging:setSize(self.subCategoryBox.maxFlowSize + 140 * g_pixelSizeScaledX)
    self.vehicleMap:setIngameMap(g_currentMission.hud:getIngameMap())

    RMS_InGameMenuFrame:superClass().onFrameOpen(self)

    self.isFrameOpen = true
    self.refreshTimerMs = RMS_InGameMenuFrame.REFRESH_INTERVAL_MS
    g_messageCenter:subscribe(MessageType.VEHICLE_ADDED, self.onFleetChanged, self)
    g_messageCenter:subscribe(MessageType.VEHICLE_REMOVED, self.onFleetChanged, self)
    self:updateSubCategoryPages(self.subCategoryState)
    self:updateScreenEdgeSliders()
end

---Called on frame close, applying the changed settings
function RMS_InGameMenuFrame:onFrameClose()
    self.isFrameOpen = false
    g_messageCenter:unsubscribe(MessageType.VEHICLE_ADDED, self)
    g_messageCenter:unsubscribe(MessageType.VEHICLE_REMOVED, self)
    RMS_SettingsPage.applyChanges()
    RMS_InGameMenuFrame:superClass().onFrameClose(self)
end

---Reloads the rows on the next update
function RMS_InGameMenuFrame:onFleetChanged()
    self.refreshTimerMs = 0
end

---Called on update, reloading the rows on their interval
-- @param float dt time since the last frame (ms)
function RMS_InGameMenuFrame:update(dt)
    RMS_InGameMenuFrame:superClass().update(self, dt)
    self:updateScreenEdgeSliders()

    if self.subCategoryState == SUB_CATEGORY.SETTINGS then
        return
    end

    self.refreshTimerMs = self.refreshTimerMs - dt
    if self.refreshTimerMs <= 0 then
        self.refreshTimerMs = RMS_InGameMenuFrame.REFRESH_INTERVAL_MS
        self:reloadRows()
    end
end

---Rebuilds the rows of every section from the live fleet and refreshes the page
function RMS_InGameMenuFrame:reloadRows()
    local farmId = g_currentMission:getFarmId()
    local overdue, soon = 0, 0

    self.trackedRows, self.servicingRows, self.untrackedRows = {}, {}, {}
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if canDisplayVehicle(vehicle, farmId) then
            local spec = vehicle.spec_RealisticMechanicalSystems
            local row = buildRow(vehicle, spec ~= nil and not spec.isExcludedVehicle)

            if not row.isTracked and not row.isImplement then
                table.insert(self.untrackedRows, row)
            else
                table.insert(self.trackedRows, row)
                if row.isServicing then
                    table.insert(self.servicingRows, row)
                elseif row.urgency == URGENCY.OVERDUE then
                    overdue = overdue + 1
                elseif row.urgency == URGENCY.SOON then
                    soon = soon + 1
                end
            end
        end
    end

    self:updateBalanceDisplay()
    self:updatePulse(overdue, soon, #self.servicingRows)

    if self.subCategoryState ~= SUB_CATEGORY.SETTINGS then
        self:refreshNavigator()
        self:refreshDossier()
        self:updateFocusLinks()
    end
    self:updateActionButtons()
end

---Writes the three counters of the fleet
-- @param integer overdue number of machines overdue
-- @param integer soon number of machines due soon
-- @param integer servicing number of machines in service
function RMS_InGameMenuFrame:updatePulse(overdue, soon, servicing)
    local counts = {overdue, soon, servicing}
    local colors = {RMS_Utils.COLOR.ALERT, RMS_Breakdowns.COLORS.WARNING, RMS_Utils.COLOR.HIGHLIGHT}

    for index, element in ipairs(self.pulseValues) do
        element:setText(tostring(counts[index]))
        element:setTextColor(unpack(counts[index] > 0 and colors[index] or RMS_Utils.COLOR.TEXT_DIM))
    end
    self.pulseLayout:invalidateLayout()
end

---Returns the rows of the section on screen
-- @return table rows fleet rows
function RMS_InGameMenuFrame:getSectionRows()
    if self.subCategoryState == SUB_CATEGORY.SERVICE then
        return self.servicingRows
    end
    return self.isUntrackedView and self.untrackedRows or self.trackedRows
end

---Groups the rows by store category, each with its counts and most urgent row
-- @param table rows fleet rows
-- @return table categories categories in store order
local function groupCategories(rows)
    local categories, byName = {}, {}

    for _, row in ipairs(rows) do
        local category = byName[row.categoryName]
        if category == nil then
            category = {
                name = row.categoryName,
                title = row.categoryTitle,
                image = row.categoryImage,
                order = row.categoryOrder,
                count = 0,
                overdue = 0,
                soon = 0,
                top = row
            }
            byName[row.categoryName] = category
            table.insert(categories, category)
        end

        category.count = category.count + 1
        if row.urgency == URGENCY.OVERDUE then
            category.overdue = category.overdue + 1
        elseif row.urgency == URGENCY.SOON then
            category.soon = category.soon + 1
        end
        if isRowBefore(SORT.DEADLINE, row, category.top) then
            category.top = row
        end
    end

    table.sort(categories, function(a, b)
        return a.order < b.order
    end)
    return categories
end

---Rebuilds the navigator card, keeping its selection
function RMS_InGameMenuFrame:refreshNavigator()
    local rows = self:getSectionRows()
    local isFleet = self.subCategoryState == SUB_CATEGORY.ACTIVE
    local title = g_i18n:getText(self:getSectionTitleKey())
    local count = #rows

    self.categories = isFleet and groupCategories(rows) or {}
    self.topRow = rows[1]
    for _, row in ipairs(rows) do
        if isRowBefore(SORT.DEADLINE, row, self.topRow) then
            self.topRow = row
        end
    end

    local category = self:getCategory(self.categoryName)
    if self.categoryName ~= nil and category == nil then
        self.categoryName = nil
        self.isCategoryView = true
    end
    local isCategoryView = isFleet and self.isCategoryView

    self.sortModes = self.isUntrackedView and UNTRACKED_SORTS or TRACKED_SORTS
    if self.sortSelector.rmsSortModes ~= self.sortModes then
        local texts = {}
        for _, mode in ipairs(self.sortModes) do
            table.insert(texts, g_i18n:getText(SORT_TEXT_KEYS[mode]))
        end
        self.sortSelector.rmsSortModes = self.sortModes
        self.sortSelector:setTexts(texts)
        self.sortMode = self.sortModes[1]
        self.sortSelector:setState(1, false)
    end

    self.machineRows = {}
    if not isCategoryView then
        for _, row in ipairs(rows) do
            if category == nil or row.categoryName == category.name then
                table.insert(self.machineRows, row)
            end
        end
        table.sort(self.machineRows, function(a, b)
            return isRowBefore(self.sortMode, a, b)
        end)

        if category ~= nil then
            title, count = category.title, #self.machineRows
        elseif isFleet then
            title = g_i18n:getText(self:getAllMachinesTextKey())
        end
    end

    self.navTitle:setText(string.format("%s · %d", title, count))

    self.categoryBlock:setVisible(isCategoryView and count > 0)
    self.sortRow:setVisible(not isCategoryView and count > 0)
    self.machineBlock:setVisible(not isCategoryView and count > 0)
    self.navEmptyText:setVisible(count == 0)
    self.navEmptyText:setText(g_i18n:getText(self:getEmptyTextKey()))
    local isNested = self:getIsNestedView()
    self.viewButton:setVisible(isFleet and not isNested and #self.untrackedRows > 0)
    self.viewButton:setText(string.format("%s · %d", g_i18n:getText("rms_ingame_menu_section_other"), #self.untrackedRows))
    RMS_Utils.centerActionContent(self.viewButton)
    self.backButton:setVisible(isNested)
    self.backButton:setText(g_i18n:getText(self.isUntrackedView and not isCategoryView and "rms_ingame_menu_section_other" or "rms_ingame_menu_section_active"))
    RMS_Utils.centerActionContent(self.backButton)

    if count == 0 then
        self.selectedVehicle = nil
        return
    end

    local list = isCategoryView and self.categoryList or self.machineList
    self.isRefreshing = true
    list:setSoundSuppressed(true)
    list:reloadData()
    list:setSelectedItem(1, isCategoryView and self:getFocusedCategoryIndex() or self:getSelectedMachineIndex(), false, true)
    list:setSoundSuppressed(false)
    self.isRefreshing = false
end

---Returns the l10n key of the title of the section on screen
-- @return string key l10n key
function RMS_InGameMenuFrame:getSectionTitleKey()
    if self.subCategoryState == SUB_CATEGORY.SERVICE then
        return "rms_ingame_menu_section_service"
    end
    return self.isUntrackedView and "rms_ingame_menu_section_other" or "rms_ingame_menu_section_active"
end

---Returns the l10n key of the message an empty section shows
-- @return string key l10n key
function RMS_InGameMenuFrame:getEmptyTextKey()
    if self.subCategoryState == SUB_CATEGORY.SERVICE then
        return "rms_ingame_menu_empty_service"
    end
    return self.isUntrackedView and "rms_ingame_menu_empty_other" or "rms_ingame_menu_empty_active"
end

---Returns the l10n key of the entry listing every machine of the pool on screen
-- @return string key l10n key
function RMS_InGameMenuFrame:getAllMachinesTextKey()
    return self.isUntrackedView and "rms_fleet_all_untracked" or "rms_fleet_all"
end

---Returns a category of the section on screen
-- @param string? name name of the category
-- @return table? category category, nil when the section has none of that name
function RMS_InGameMenuFrame:getCategory(name)
    for _, category in ipairs(self.categories) do
        if category.name == name then
            return category
        end
    end
    return nil
end

---Returns the list index of the highlighted category
-- @return integer index row of the category list
function RMS_InGameMenuFrame:getFocusedCategoryIndex()
    for index, category in ipairs(self.categories) do
        if category.name == self.focusedCategory then
            return index + 1
        end
    end

    self.focusedCategory = nil
    return 1
end

---Returns the list index of the selected machine
-- @return integer index row of the machine list
function RMS_InGameMenuFrame:getSelectedMachineIndex()
    for index, row in ipairs(self.machineRows) do
        if row.vehicle == self.selectedVehicle then
            return index
        end
    end

    self.selectedVehicle = self.machineRows[1].vehicle
    return 1
end

---Chains the focus over what the view shows
function RMS_InGameMenuFrame:updateFocusLinks()
    local column, side = {}, {}
    for _, element in ipairs({self.sortSelector, self.categoryList, self.machineList, self.viewButton, self.backButton}) do
        if element:getIsVisible() then
            table.insert(column, element)
        end
    end
    local stateList = self.conditionCard.stateList
    for _, element in ipairs({self.locationButton, stateList, self.logButton, self.greasingList}) do
        if element:getIsVisible() and element:getHandleFocus() then
            table.insert(side, element)
        end
    end

    local list = self.categoryList:getIsVisible() and self.categoryList or self.machineList
    self.navigatorFocus = list:getIsVisible() and list or column[1] or self.subCategoryPaging

    for index, element in ipairs(column) do
        FocusManager:linkElements(element, FocusManager.TOP, column[index - 1])
        FocusManager:linkElements(element, FocusManager.BOTTOM, column[index + 1])
        FocusManager:linkElements(element, FocusManager.LEFT, nil)
        FocusManager:linkElements(element, FocusManager.RIGHT, side[1])
    end
    for index, element in ipairs(side) do
        FocusManager:linkElements(element, FocusManager.TOP, self.navigatorFocus)
        FocusManager:linkElements(element, FocusManager.BOTTOM, self.navigatorFocus)
        FocusManager:linkElements(element, FocusManager.LEFT, side[index - 1] or self.navigatorFocus)
        FocusManager:linkElements(element, FocusManager.RIGHT, side[index + 1])
    end

    if stateList:getIsVisible() then
        FocusManager:linkElements(stateList, FocusManager.TOP, self.logButton:getIsVisible() and self.logButton or nil)
        FocusManager:linkElements(stateList, FocusManager.BOTTOM, nil)
    end

    if self.vehicleMap:getIsVisible() then
        FocusManager:linkElements(self.mapZoomInButton, FocusManager.TOP, self.navigatorFocus)
        FocusManager:linkElements(self.mapZoomInButton, FocusManager.BOTTOM, self.mapZoomOutButton)
        FocusManager:linkElements(self.mapZoomOutButton, FocusManager.TOP, self.mapZoomInButton)
        FocusManager:linkElements(self.mapZoomOutButton, FocusManager.BOTTOM, self.locationButton)
        for _, element in ipairs({self.mapZoomInButton, self.mapZoomOutButton}) do
            FocusManager:linkElements(element, FocusManager.LEFT, self.navigatorFocus)
            FocusManager:linkElements(element, FocusManager.RIGHT, side[2])
        end
        FocusManager:linkElements(self.locationButton, FocusManager.TOP, self.mapZoomOutButton)
    end

    local focused = FocusManager:getFocusedElement()
    if focused == nil or focused == self.subCategoryPaging or not focused:getIsVisible() or not focused:getHandleFocus() then
        self:focusNavigator()
    end
end

---Gives the focus back to the navigator
function RMS_InGameMenuFrame:focusNavigator()
    if self.isFrameOpen and self.subCategoryState ~= SUB_CATEGORY.SETTINGS then
        FocusManager:setFocus(self.navigatorFocus)
    end
end

---Number of rows of a list
-- @param table list category list or machine list
-- @param integer _section section
-- @return integer count number of rows
function RMS_InGameMenuFrame:getNumberOfItemsInSection(list, _section)
    if list == self.categoryList then
        return #self.categories + 1
    elseif list == self.greasingList then
        return #self.greasingTiers
    end
    return #self.machineRows
end

---Template of a row of a list
-- @param table list category list or machine list
-- @param integer _section section
-- @param integer index row
-- @return string cellType name of the template
function RMS_InGameMenuFrame:getCellTypeForItemInSection(list, _section, index)
    if list == self.categoryList then
        return index == 1 and "all" or "category"
    elseif list == self.greasingList then
        return "greasing"
    end
    return "machine"
end

---Sets the picture of a cell when it changes
-- @param table element picture element
-- @param string filename file of the picture
local function setCellImage(element, filename)
    if element.rmsImageFilename ~= filename then
        element.rmsImageFilename = filename
        element:setImageFilename(filename)
    end
end

---Fills a row of a list
-- @param table list category list or machine list
-- @param integer _section section
-- @param integer index row
-- @param table cell cell to fill
function RMS_InGameMenuFrame:populateCellForItemInSection(list, _section, index, cell)
    if list == self.greasingList then
        local tier = self.greasingTiers[index]
        local value = tier.unit == "day" and tier.interval == 1 and g_i18n:getText("rms_grease_hud_done")
            or formatGreasingCountdown(RMS_Utils.formatGreasingLeft(tier))
        if tier.due > 0 then
            value = string.format(g_i18n:getText("rms_fleet_greasing_to_do"), tier.due)
        end
        RMS_Utils.writeRow(cell, formatTierPeriod(tier), value)
        cell:getDescendantByName("value"):setTextColor(unpack(getGreasingColor(tier.due == 0 and "done" or tier.late > 0 and "late" or "due")))
        return
    end
    if list == self.machineList then
        local row = self.machineRows[index]
        local conditionElement = cell:getAttribute("condition")
        local statusElement = cell:getAttribute("status")

        setCellImage(cell:getAttribute("picture"), row.image)
        cell:getAttribute("title"):setText(row.name)
        cell:getAttribute("label"):setText(row.label)
        conditionElement:setText(row.condition or "")
        conditionElement:setTextColor(unpack(row.conditionColor or RMS_Utils.COLOR.TEXT))
        statusElement:setText(row.status)
        statusElement:setTextColor(unpack((row.isTracked or row.isImplement) and getUrgencyColor(row.urgency) or RMS_Utils.COLOR.TEXT_DIM))
        return
    end

    if index == 1 then
        cell:getAttribute("title"):setText(g_i18n:getText(self:getAllMachinesTextKey()))
        cell:getAttribute("count"):setText(tostring(#self:getSectionRows()))
        return
    end

    local category = self.categories[index - 1]
    local noteElement = cell:getAttribute("note")

    setCellImage(cell:getAttribute("picture"), category.image)
    cell:getAttribute("title"):setText(category.title)
    cell:getAttribute("count"):setText(tostring(category.count))
    noteElement:setVisible(category.overdue > 0 or category.soon > 0)
    if category.overdue > 0 then
        noteElement:setText(string.format(g_i18n:getText("rms_fleet_overdue_count"), category.overdue))
        noteElement:setTextColor(unpack(RMS_Utils.COLOR.ALERT))
    elseif category.soon > 0 then
        noteElement:setText(string.format(g_i18n:getText("rms_fleet_due_soon_count"), category.soon))
        noteElement:setTextColor(unpack(RMS_Breakdowns.COLORS.WARNING))
    end
    cell:getAttribute("texts"):invalidateLayout()
end

---Follows the highlight: a category shows its most urgent machine
-- @param table list list whose selection changed
-- @param integer _section section
-- @param integer index row selected
function RMS_InGameMenuFrame:onListSelectionChanged(list, _section, index)
    if self.isRefreshing or list == self.greasingList then
        return
    end

    if list == self.categoryList then
        local category = self.categories[index - 1]
        self.focusedCategory = category ~= nil and category.name or nil
    else
        local row = self.machineRows[index]
        self.selectedVehicle = row ~= nil and row.vehicle or nil
    end

    self:refreshDossier()
    self:updateFocusLinks()
    self:updateActionButtons()
end

---Opens the list of a category, or of the whole section from the first entry
-- @param table _list category list
-- @param integer _section section
-- @param integer index row clicked
function RMS_InGameMenuFrame:onClickCategory(_list, _section, index)
    local category = self.categories[index - 1]
    local top = category ~= nil and category.top or self.topRow

    self.focusedCategory = category ~= nil and category.name or nil
    self.categoryName = self.focusedCategory
    self.selectedVehicle = top.vehicle
    self.isCategoryView = false
    self:reloadRows()
    self:focusNavigator()
end

---Goes up one level
function RMS_InGameMenuFrame:onClickBack()
    if self.isCategoryView then
        self.isUntrackedView = false
        self.focusedCategory = nil
    else
        self.focusedCategory = self.categoryName
    end

    self.isCategoryView = true
    self.categoryName = nil
    self.selectedVehicle = nil
    self.showMap = false
    self:reloadRows()
    self:focusNavigator()
end

---Opens the machines RMS does not track
function RMS_InGameMenuFrame:onClickView()
    self.isUntrackedView = true
    self.focusedCategory = nil
    self.selectedVehicle = nil
    self.showMap = false
    self:reloadRows()
    self:focusNavigator()
end

---Sorts the machine list by the chosen mode
-- @param integer state state of the sort selector
function RMS_InGameMenuFrame:onSortChanged(state)
    self.sortMode = self.sortModes[state]
    self:reloadRows()
end

---Shows the fleet tab
function RMS_InGameMenuFrame:onClickFleetSection()
    self:updateSubCategoryPages(SUB_CATEGORY.ACTIVE)
end

---Shows the running services tab
function RMS_InGameMenuFrame:onClickServiceSection()
    self:updateSubCategoryPages(SUB_CATEGORY.SERVICE)
end

---Shows the settings tab
function RMS_InGameMenuFrame:onClickSettingsSection()
    self:updateSubCategoryPages(SUB_CATEGORY.SETTINGS)
end

---Cycles forward through the three main tabs
function RMS_InGameMenuFrame:onPageNext()
    self:updateSubCategoryPages(self.subCategoryState % 3 + 1)
end

---Cycles backward through the three main tabs
function RMS_InGameMenuFrame:onPagePrevious()
    self:updateSubCategoryPages((self.subCategoryState + 1) % 3 + 1)
end

---Returns the row the right side shows
-- @return table? row fleet row, nil for none
function RMS_InGameMenuFrame:getDisplayedRow()
    if #self:getSectionRows() == 0 then
        return nil
    end

    if self.subCategoryState == SUB_CATEGORY.ACTIVE and self.isCategoryView then
        local category = self:getCategory(self.focusedCategory)
        return category ~= nil and category.top or self.topRow
    end

    for _, row in ipairs(self.machineRows) do
        if row.vehicle == self.selectedVehicle then
            return row
        end
    end
    return nil
end

---Shows the cards matching the displayed machine and fills them
function RMS_InGameMenuFrame:refreshDossier()
    local row = self:getDisplayedRow()

    local hasDossier = row ~= nil and (row.isTracked or row.isImplement == true)
    self.identityCard:setVisible(row ~= nil)
    self.dossierColumn:setVisible(hasDossier)
    self.untrackedCard:setVisible(row ~= nil and not hasDossier)
    self.emptyCard:setVisible(row == nil)
    self.cardRow:invalidateLayout()

    if row == nil then
        self.identityVehicle = nil
        self.emptyTitle:setText(g_i18n:getText(self:getEmptyTextKey()))
        return
    end

    self:updateIdentity(row)
    if hasDossier then
        self.conditionCard:setVisible(row.isTracked)
        self.greasingCard:setVisible(not row.isTracked)
        self.serviceCard:setVisible(row.isTracked)
        self.wearCard:setVisible(not row.isTracked)
        self.logButton:setVisible(row.isTracked)
        self.bannerIcons[3]:setVisible(not row.isTracked)
    end
    if row.isTracked then
        self.conditionCard:setVehicle(row.vehicle)
        self.conditionCard:refresh()
        self:updateService(row)
    elseif hasDossier then
        self:updateImplementDossier(row)
    end
end

---Fills the identity card: what the machine is, its reliability and its figures
-- @param table row fleet row
function RMS_InGameMenuFrame:updateIdentity(row)
    local vehicle = row.vehicle
    if self.identityVehicle ~= vehicle then
        local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
        local brand = g_brandManager:getBrandByIndex(vehicle:getBrand())

        self.identityVehicle = vehicle
        self.showMap = false
        self.brandText:setText(brand ~= nil and brand.name ~= "NONE" and brand.title or "")
        self.modelText:setText(vehicle:getName())
        self.vehicleImage:setImageFilename(row.image)

        StoreItemUtil.loadSpecsFromXML(storeItem)
        local detail = Motorized.getSpecValuePower(storeItem, vehicle) or Vehicle.getSpecValueWorkingWidth(storeItem, vehicle)
        self.categoryText:setText(detail ~= nil and string.format("%s · %s", row.categoryTitle, detail) or row.categoryTitle)
        self.neededPowerText:setText(getNeededPowerText(storeItem, vehicle))

        self.ratingTiles:setVisible(row.isTracked)
        self.greasingTiles:setVisible(row.isImplement == true)
        self.reasonTile:setVisible(not row.isTracked and not row.isImplement)
        if row.isTracked then
            local reliability = RealisticMechanicalSystems.getBrandReliability(vehicle, nil)
            self.reliabilityValue:setText(RMS_Utils.formatReliability(reliability))
            self.serviceAccessValue:setText(RMS_Utils.formatServiceAccess(vehicle, storeItem))
        elseif row.isImplement then
            local tier = row.greasing.frequent
            self.greasingPointsValue:setText(tostring(row.greasing.total))
            self.greasingIntervalLabel:setText(g_i18n:getText(#row.greasing.tiers > 1 and "rms_fleet_greasing_most_frequent"
                or "rms_ingame_menu_header_interval"))
            self.greasingIntervalValue:setText(tier.unit == "day" and tier.interval == 1 and formatTierPeriod(tier)
                or RMS_Utils.formatGreasingAmount(tier, tier.interval))
        end
    end

    self.vehicleImage:setVisible(not self.showMap)
    self.vehicleMap:setVisible(self.showMap)
    if self.showMap then
        local x, _, z = getWorldTranslation(vehicle.rootNode)
        self.vehicleMap:setCenterToWorldPosition(x, z)
        self.vehicleMap:setMapZoom(self.vehicleMapZoom)
        self.vehicleMap:setMapAlpha(1)
    end
    self:updateMapZoomControls()

    if not row.isTracked and not row.isImplement then
        self.reasonValue:setText(row.status)
    end
    RMS_Utils.writeVehicleFacts(self.factRows, vehicle, row.isTracked, false)
end

---Fills the banner and the two cards of an implement: greasing and wear
-- @param table row fleet row of the implement
function RMS_InGameMenuFrame:updateImplementDossier(row)
    local vehicle, greasing = row.vehicle, row.greasing
    local color = getGreasingColor(greasing.state)

    self.bannerIcons[1]:setVisible(false)
    self.bannerIcons[2]:setVisible(false)
    self.bannerTitle:setText(g_i18n:getText(GREASING_STATE[greasing.state].banner))
    local nextAmount = RMS_Greasing.formatNext(greasing)
    local nextText = formatGreasingCountdown(nextAmount)
    local detail = nextText
    if greasing.due > 0 then
        detail = string.format(g_i18n:getText("rms_fleet_greasing_to_do"), greasing.due)
        if greasing.latest.late > 0 then
            detail = string.format("%s · %s", detail, formatTierDelay(greasing.latest, greasing.latest.late))
        end
    elseif nextAmount ~= nil then
        detail = string.format("%s · %s", g_i18n:getText("rms_fleet_greasing_next"), nextText)
    end
    self.bannerDetail:setText(detail)
    self.bannerDetail:setTextColor(unpack(color))
    self.bannerAccent:setImageColor(nil, unpack(color))
    self.bannerIcons[3]:setImageColor(nil, unpack(color))

    self.greasingRingArcColor = color
    self.greasingRingColor = greasing.state == "late" and COLOR_LATE_TRACK or RMS_Utils.COLOR.RING_TRACK
    self.greasingValue:setText(string.format("%d / %d", greasing.total - greasing.due, greasing.total))
    self.greasingValue:setTextColor(unpack(color))
    self.greasingState:setText(g_i18n:getText("rms_grease_hud_greased"))
    self.greasingState:setTextColor(unpack(color))
    self.greasingTiers = greasing.tiers
    self.greasingList:setHandleFocus(#self.greasingTiers > RMS_InGameMenuFrame.GREASING_VISIBLE_ROWS)
    self.greasingList:reloadData()
    if self.greasingVehicle ~= vehicle then
        self.greasingVehicle = vehicle
        self.greasingList:setSelectedItem(1, 1, false, true)
    end
    RMS_Utils.fitValuePill(self.greasingFootPill, self.greasingFootValue, "center",
        greasing.due > 0 and g_i18n:getText("rms_fleet_greasing_now") or nextText)
    self.greasingFootValue:setTextColor(unpack(greasing.due > 0 and color or self.pillValueColor))

    self:updateImplementWear(vehicle, greasing)
end

---Shows the implement's condition and the wear added by late greasing
-- @param table vehicle implement
-- @param table greasing current greasing reading
function RMS_InGameMenuFrame:updateImplementWear(vehicle, greasing)
    self.wearCondition = math.clamp(1 - vehicle:getDamageAmount(), 0, 1)
    self.wearValue:setText(string.format("%.0f%%", self.wearCondition * 100))

    local factor = RMS_Greasing.getWearFactor(vehicle)
    local hasExtraWear = factor > 1
    self.wearNormalReading:setVisible(not hasExtraWear)
    self.wearExtraReading:setVisible(hasExtraWear)
    if hasExtraWear then
        local extra = (factor - 1) * 100
        local decimals = extra < 0.5 and 3 or 0
        self.wearExtraValue:setText("+" .. g_i18n:formatNumber(MathUtil.round(extra, decimals), decimals) .. " %")
        local labelX = self.wearExtraValue.position[1] + self.wearExtraValue:getTextWidth() + GuiUtils.getNormalizedXValue("6px")
        self.wearExtraLabel:setPosition(labelX)
        self.wearExtraLabel:setSize(self.wearChart.position[1] + self.wearChart.size[1] - labelX)

        local chartWidth = self.wearChart.size[1]
        local normalWidth = chartWidth / factor
        self.wearBaseBar:setSize(normalWidth)
        self.wearNormalBar:setSize(normalWidth)
        self.wearExtraBar:setPosition(normalWidth)
        self.wearExtraBar:setSize(chartWidth - normalWidth)
        self.wearBarGuide:setPosition(normalWidth - self.wearBarGuide.size[1])
    else
        self.wearNormalStatus:setText(g_i18n:getText(GREASING_STATE[greasing.state].banner))
    end
    RMS_Utils.fitValuePill(self.wearFootPill, self.wearFootValue, "center", g_i18n:formatMoney(vehicle:getRepairPrice(), 0, true, false))
end

---Draws the implement's remaining condition
function RMS_InGameMenuFrame:onDrawWearRing()
    RMS_ProgressRing.renderInArea(self.wearRingArea, self.wearCondition)
end

---Draws the share of the implement's grease points greased
function RMS_InGameMenuFrame:onDrawGreasingRing()
    local row = self:getDisplayedRow()
    if row ~= nil and row.isImplement then
        RMS_ProgressRing.renderInArea(self.greasingRingArea, 1 - row.greasing.due / row.greasing.total, self.greasingRingArcColor,
            self.greasingRingColor)
    end
end

---Fills the banner and the second card: next maintenance or running work
-- @param table row fleet row
function RMS_InGameMenuFrame:updateService(row)
    local vehicle = row.vehicle
    local spec = vehicle.spec_RealisticMechanicalSystems
    local overhaulCount = string.format("%d", vehicle:getPerformedServiceCount(RealisticMechanicalSystems.STATUS.OVERHAUL))
    local totalCost = g_i18n:formatMoney(getTotalCost(vehicle), 0, true, false)
    local color = getUrgencyColor(row.serviceUrgency)
    local rows, foot

    local breakdownCount = 0
    for _, breakdown in pairs(vehicle:getActiveBreakdowns()) do
        if breakdown.isVisible then
            breakdownCount = breakdownCount + 1
        end
    end
    local breakdowns = {"rms_ws_section_breakdowns", tostring(breakdownCount), breakdownCount > 0 and RMS_Utils.COLOR.ALERT or nil}

    self.bannerIcons[1]:setVisible(not row.isServicing)
    self.bannerIcons[2]:setVisible(row.isServicing)
    self.serviceTrackColor = nil

    if row.isServicing then
        local duration = RMS_Utils.formatDuration(vehicle:getServiceDuration())
        local procedure = RMS_Utils.formatServiceState(spec.currentState)
        local isKnownWorkshop = RMS_Utils.getKeyByValue(RealisticMechanicalSystems.WORKSHOP, spec.workshopType) ~= nil
        local totalTime = spec.pendingProgressTotalTime
        local progress = totalTime > 0 and math.clamp(spec.pendingProgressElapsedTime / totalTime, 0, 1) or 0

        self.bannerTitle:setText(procedure)
        self.bannerDetail:setText(isKnownWorkshop and string.format("%s · %s", g_i18n:getText(spec.workshopType), duration) or duration)
        self.bannerDetail:setTextColor(unpack(RMS_Utils.COLOR.TEXT_DIM))
        self.serviceCardTitle:setText(g_i18n:getText("rms_ingame_menu_header_procedure"))
        self.serviceValue:setText(string.format("%d%%", math.floor(progress * 100)))
        self.serviceRingRatio = progress
        rows = {
            {"rms_ws_label_committed_cost", g_i18n:formatMoney(getCommittedCost(vehicle), 0, true, false)},
            breakdowns,
            {"rms_ws_label_overhaul_count", overhaulCount},
            {"rms_ingame_menu_header_cost", totalCost}
        }
        foot = {"rms_ws_label_finish_time", RMS_Utils.formatFinishTime(vehicle:getServiceFinishTime())}
    else
        self.bannerTitle:setText(RMS_Utils.formatMaintenanceLevel(vehicle, vehicle:getDueMaintenanceType()))
        self.bannerDetail:setText(RMS_Utils.formatServiceReason(vehicle, row.schedule) .. " · " .. row.serviceStatus)
        self.bannerDetail:setTextColor(unpack(color))
        local schedule = row.schedule
        self.serviceCardTitle:setText(g_i18n:getText(row.serviceUrgency == URGENCY.OVERDUE and "rms_fleet_overdue_label" or "rms_fleet_next_service"))
        self.serviceValue:setText(schedule ~= nil and RMS_Utils.formatServiceAmount(schedule) or "")
        self.serviceRingRatio = math.clamp(1 - (row.schedule ~= nil and row.schedule.progress or 0), 0, 1)
        self.serviceTrackColor = row.serviceUrgency == URGENCY.OVERDUE and color or nil
        rows = {
            breakdowns,
            {"rms_ws_label_overhaul_count", overhaulCount},
            {"rms_ingame_menu_header_cost", totalCost},
            {"rms_ingame_menu_header_interval", RMS_Utils.formatServiceDeadline(row.schedule, true)}
        }
        if RMS_Greasing.getTiers(vehicle) ~= nil then
            local greasing = RMS_Greasing.read(vehicle)
            table.insert(rows, {"rms_grease_hud_title", greasing.due > 0 and string.format(g_i18n:getText("rms_fleet_greasing_to_do"), greasing.due)
                or g_i18n:getText("rms_grease_hud_done"), getGreasingColor(greasing.state)})
        end
        foot = {"rms_ws_label_last_maintenance", RMS_Utils.formatTimeAgo(vehicle:getLastMaintenanceDate())}
    end

    self.serviceRingColor = color
    self.serviceValue:setTextColor(unpack(color))
    self.bannerAccent:setImageColor(nil, unpack(color))
    for _, icon in ipairs(self.bannerIcons) do
        icon:setImageColor(nil, unpack(color))
    end

    for index, serviceRow in ipairs(self.serviceRows) do
        local entry = rows[index]
        serviceRow:setVisible(entry ~= nil)
        if entry ~= nil then
            RMS_Utils.writeRow(serviceRow, g_i18n:getText(entry[1]), entry[2])
            serviceRow:getDescendantByName("value"):setTextColor(unpack(entry[3] or self.pillValueColor))
        end
    end
    self.serviceFootLabel:setText(g_i18n:getText(foot[1]))
    RMS_Utils.fitValuePill(self.serviceFootPill, self.serviceFootValue, "center", foot[2])
end

---Draws the service ring in the colour of its urgency
function RMS_InGameMenuFrame:onDrawServiceRing()
    RMS_ProgressRing.renderInArea(self.serviceRingArea, self.serviceRingRatio, self.serviceRingColor, self.serviceTrackColor)
end

---Swaps the picture of the machine for the map centered on it, and back
function RMS_InGameMenuFrame:onClickLocation()
    self.showMap = not self.showMap
    self.vehicleMapZoom = RMS_InGameMenuFrame.MAP_ZOOM_DEFAULT
    self:refreshDossier()
    self:updateFocusLinks()
end

---Keeps the two zoom buttons in step with the zoom range
function RMS_InGameMenuFrame:updateMapZoomControls()
    self.mapZoomInButton:setDisabled(self.vehicleMapZoom >= RMS_InGameMenuFrame.MAP_ZOOM_MAX)
    self.mapZoomOutButton:setDisabled(self.vehicleMapZoom <= RMS_InGameMenuFrame.MAP_ZOOM_MIN)
end

---Zooms the map of the machine by one step
-- @param integer direction positive to zoom in, negative to zoom out
function RMS_InGameMenuFrame:changeMapZoom(direction)
    self.vehicleMapZoom = math.clamp(self.vehicleMapZoom * RMS_InGameMenuFrame.MAP_ZOOM_STEP ^ direction,
        RMS_InGameMenuFrame.MAP_ZOOM_MIN, RMS_InGameMenuFrame.MAP_ZOOM_MAX)
    self.vehicleMap:setMapZoom(self.vehicleMapZoom)
    self:updateMapZoomControls()
end

---Zooms the map in
function RMS_InGameMenuFrame:onClickMapZoomIn()
    self:changeMapZoom(1)
end

---Zooms the map out
function RMS_InGameMenuFrame:onClickMapZoomOut()
    self:changeMapZoom(-1)
end

---Zooms the map with the wheel while the mouse is over it
-- @param float posX mouse x (screen)
-- @param float posY mouse y (screen)
-- @param boolean isDown true when a button went down
-- @param boolean isUp true when a button went up
-- @param integer button mouse button
-- @param boolean eventUsed true when the event was used already
-- @return boolean eventUsed true when the event is used
function RMS_InGameMenuFrame:mouseEvent(posX, posY, isDown, isUp, button, eventUsed)
    local map = self.vehicleMap
    if not eventUsed and isDown and self.isFrameOpen and map:getIsVisible()
        and GuiUtils.checkOverlayOverlap(posX, posY, map.absPosition[1], map.absPosition[2], map.absSize[1], map.absSize[2]) then
        if Input.isMouseButtonPressed(Input.MOUSE_BUTTON_WHEEL_UP) then
            self:changeMapZoom(1)
            return true
        elseif Input.isMouseButtonPressed(Input.MOUSE_BUTTON_WHEEL_DOWN) then
            self:changeMapZoom(-1)
            return true
        end
    end

    return RMS_InGameMenuFrame:superClass().mouseEvent(self, posX, posY, isDown, isUp, button, eventUsed)
end

---Returns the machine the footer actions apply to
-- @return table? vehicle vehicle, nil for none
function RMS_InGameMenuFrame:getSelectedVehicle()
    if self.subCategoryState == SUB_CATEGORY.SETTINGS or (self.subCategoryState == SUB_CATEGORY.ACTIVE and self.isCategoryView) then
        return nil
    end

    local row = self:getDisplayedRow()
    return row ~= nil and row.vehicle or nil
end

---Returns the specialization holding the exclusion of a machine or of an implement with grease points
-- @param table vehicle vehicle
-- @return table? spec specialization, nil when RMS has nothing to leave out
local function getExclusionSpec(vehicle)
    if vehicle.spec_rmsImplementGreasing ~= nil and RMS_Greasing.getTiers(vehicle) == nil then
        return nil
    end
    return RMS_Greasing.getSpec(vehicle)
end

---Builds the footer buttons for the selected machine
function RMS_InGameMenuFrame:updateActionButtons()
    local buttons = {self:getIsNestedView() and self.levelUpButtonInfo or self.backButtonInfo,
        self.prevPageButtonInfo, self.nextPageButtonInfo}
    local vehicle = self:getSelectedVehicle()

    if vehicle ~= nil then
        local spec = vehicle.spec_RealisticMechanicalSystems
        local isTracked = spec ~= nil and not spec.isExcludedVehicle
        local isServicing = isTracked and vehicle:isUnderService()

        if not isServicing then
            -- only an enterable machine has the method
            if vehicle.getIsEnterableFromMenu ~= nil then
                self.enterVehicleButtonInfo.disabled = not vehicle:getIsEnterableFromMenu()
                table.insert(buttons, self.enterVehicleButtonInfo)
            end
            self.sellVehicleButtonInfo.text = g_i18n:getText(vehicle.propertyState == VehiclePropertyState.LEASED and "ui_returnThis" or "ui_sellItem")
            table.insert(buttons, self.sellVehicleButtonInfo)
        end
        if isTracked then
            table.insert(buttons, self.maintenanceLogButtonInfo)
        end
        local exclusionSpec = getExclusionSpec(vehicle)
        if exclusionSpec ~= nil then
            local isExcluding = not exclusionSpec.isExcludedVehicle
            self.exclusionButtonInfo.text = g_i18n:getText(isExcluding and "rms_ingame_menu_exclude" or "rms_ingame_menu_include")
            self.exclusionButtonInfo.disabled = not RealisticMechanicalSystems.getCanSetUserExclusion(vehicle, isExcluding)
            table.insert(buttons, self.exclusionButtonInfo)
        end
    end

    self:setMenuButtonInfo(buttons)
    self:setMenuButtonInfoDirty()
end

---Includes the selected machine or implement in RMS or excludes it, through the server
function RMS_InGameMenuFrame:onToggleExclusion()
    local vehicle = self:getSelectedVehicle()
    local spec = vehicle ~= nil and getExclusionSpec(vehicle) or nil
    if spec == nil or not RealisticMechanicalSystems.getCanSetUserExclusion(vehicle, not spec.isExcludedVehicle) then
        return
    end

    RMS_VehicleExclusionEvent.request(vehicle, not spec.isExcludedVehicle)
    self:reloadRows()
end

---Enters the selected machine
function RMS_InGameMenuFrame:onTryEnterVehicle()
    local vehicle = self:getSelectedVehicle()
    -- only an enterable machine has the method, and a frozen player stays
    local canEnter = vehicle ~= nil and vehicle.getIsEnterableFromMenu ~= nil and vehicle:getIsEnterableFromMenu()
    if canEnter and not g_currentMission.isPlayerFrozen then
        g_gui:showGui("")
        g_localPlayer:requestToEnterVehicle(vehicle)
    end
end

---Sells or returns the selected machine through the shop
function RMS_InGameMenuFrame:onSellSelectedVehicle()
    local vehicle = self:getSelectedVehicle()
    if vehicle == nil then
        return
    end

    local storeItem = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local isTracked = spec ~= nil and not spec.isExcludedVehicle
    if isTracked and vehicle:isUnderService() then
        return
    end

    g_shopController:sell(storeItem, vehicle)
end

---Opens the maintenance log of the displayed machine
function RMS_InGameMenuFrame:onShowMaintenanceLog()
    local row = self:getDisplayedRow()
    if row == nil or not row.isTracked then
        return
    end

    if #RMS_Utils.getVisibleLogEntries(row.vehicle) > 0 then
        RMS_WorkshopDialog.show(row.vehicle)
    else
        InfoDialog.show(g_i18n:getText("rms_ws_no_log_empty_message"))
    end
end
