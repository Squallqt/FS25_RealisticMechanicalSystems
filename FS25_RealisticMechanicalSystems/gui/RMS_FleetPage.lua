-- Copyright © 2026 Squallqt. All rights reserved.

---Fleet and settings page of the in-game menu
RMS_FleetPage = {}
RMS_FleetPage.MOD_DIR = g_currentModDirectory
RMS_FleetPage.PAGE_NAME = "pageRMSFleet"
RMS_FleetPage.REFRESH_DELAY_MS = 5000
RMS_FleetPage.MAP_ZOOM_DEFAULT = 7
RMS_FleetPage.MAP_ZOOM_MIN = 1
RMS_FleetPage.MAP_ZOOM_MAX = RMS_FleetPage.MAP_ZOOM_DEFAULT * 4
RMS_FleetPage.MAP_ZOOM_STEP = 1.25
RMS_FleetPage.SCREEN_EDGE_SLIDER_MARGIN_X = 0
RMS_FleetPage.MENU_BUTTON_COUNT = 7
RMS_FleetPage.SUB_CATEGORY = {
    ACTIVE = 1,
    SERVICE = 2,
    SETTINGS = 3
}
RMS_FleetPage.SORT = {
    DEADLINE = 1,
    NAME = 2,
    HOURS = 3
}
RMS_FleetPage.URGENCY = {
    NONE = 0,
    SOON = 1,
    OVERDUE = 2
}
RMS_FleetPage.DEADLINE = {
    DAYS = 1,
    BALES = 2,
    WORKSHOP = 3,
    NONE = 4
}
RMS_FleetPage.GREASING_VISIBLE_ROWS = 6

local SUB_CATEGORY = RMS_FleetPage.SUB_CATEGORY
local SORT = RMS_FleetPage.SORT
local URGENCY = RMS_FleetPage.URGENCY
local DEADLINE = RMS_FleetPage.DEADLINE
local SERVICE_URGENCY = { UP_TO_DATE = URGENCY.NONE, DUE_SOON = URGENCY.SOON, OVERDUE = URGENCY.OVERDUE }
local SORT_TEXT_KEYS = {"rms_fleet_sort_deadline", "rms_fleet_sort_name", "rms_fleet_sort_hours"}
local TRACKED_SORTS = {SORT.DEADLINE, SORT.NAME, SORT.HOURS}
local UNTRACKED_SORTS = {SORT.NAME, SORT.HOURS}
local COLOR_LATE_TRACK = {0.102, 0.0103, 0.0103, 1.0}
local GREASING_STATE = {
    done = { value = "rms_grease_hud_done", banner = "rms_fleet_greasing_done" },
    due = { value = "rms_footcheck_status_grease_due", banner = "rms_footcheck_status_grease_due" },
    late = { value = "rms_footcheck_status_grease_late", banner = "rms_sheet_wear_lubrication" }
}
local PIN = {
    WIDTH = 313,
    HEIGHT = 167,
    CENTER_X = 156.5,
    HALF_LENGTH = 94.5,
    MIN_GREASED_LENGTH = 4,
    SLEEVE_Y = 67,
    SURFACE_Y = 75,
    HEAD_HEIGHT = 9,
    MAX_PLAY = 5.5,
    DRY_EXPONENT = 0.7,
    SCRATCH_LEVELS = 8,
    SCRATCH_EXPONENT = 0.65,
    DUST_LEVELS = 5,
    UPPER_GLOW_Y = 69,
    LOWER_GLOW_Y = 119,
    GLOW_HALF_WIDTH = { 20, 94 },
    GLOW_HALF_HEIGHT = { 24, 47 },
    GLOW_OFFSET = { 94.5, 52 },
    GLOW_ALPHA = { 0.53, 1 }
}
local PIN_LOOKS = { done = "Done", due = "Due", late = "Late" }
-- each footer button of the page: its input, its text, its method
local MENU_BUTTONS = {
    levelUp = { "MENU_BACK", nil, "onClickBack" },
    nextPage = { "MENU_PAGE_NEXT", "ui_ingameMenuNext", "onPageNext" },
    prevPage = { "MENU_PAGE_PREV", "ui_ingameMenuPrev", "onPagePrevious" },
    boardMachine = { "MENU_EXTRA_2", "button_enterVehicle", "onBoardMachine" },
    sellMachine = { "MENU_CANCEL", "ui_sellItem", "onSellMachine" },
    serviceRecord = { "MENU_ACTIVATE", "rms_garage_label_maintenance_log", "onShowServiceRecord" },
    exclusion = { "MENU_EXTRA_1", nil, "onToggleExclusion" }
}

local RMS_FleetPage_mt = Class(RMS_FleetPage, TabbedMenuFrameElement)

---Returns the colour of an urgency
-- @param integer urgency RMS_FleetPage.URGENCY
-- @return table color rgba color
local function getUrgencyColor(urgency)
    if urgency == URGENCY.OVERDUE then
        return RMS_Utils.COLOR.ALERT
    elseif urgency == URGENCY.SOON then
        return RMS_Breakdowns.COLORS.WARNING
    end
    return RMS_Utils.COLOR.HIGHLIGHT
end

---Returns what every logged service of the machine cost
-- @param table vehicle vehicle
-- @return float cost total cost
local function getTotalCost(vehicle)
    local totalCost = 0
    for _, entry in ipairs(vehicle.spec_RealisticMechanicalSystems.serviceRecords) do
        totalCost = totalCost + entry.price
    end
    return totalCost
end

---Returns the price of the running service
-- @param table vehicle vehicle
-- @return float price price, 0 when unknown
local function getCommittedCost(vehicle)
    local spec = vehicle.spec_RealisticMechanicalSystems
    local price = spec.agreedPrice
    if price ~= nil and price > 0 then
        return price
    end

    if spec.currentState == RealisticMechanicalSystems.STATUS.REFILL then
        return RMS_FluidWorkshop.getTransactionPrice(vehicle, spec.currentState, spec.workshopKind,
            spec.serviceChoice, spec.serviceDetail) or 0
    end
    return vehicle:getWorkshopPrice(spec.currentState, spec.serviceChoice, spec.serviceDetail)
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
-- @return integer kind RMS_FleetPage.DEADLINE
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
-- @return integer kind RMS_FleetPage.DEADLINE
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
-- @return integer urgency RMS_FleetPage.URGENCY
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
    row.condition, row.conditionTint = g_i18n:getText(GREASING_STATE[greasing.state].value), getGreasingColor(greasing.state)
    row.status = greasing.due > 0 and string.format(g_i18n:getText("rms_greaser_points"), greasing.due)
        or formatGreasingCountdown(RMS_Greasing.formatNext(greasing))
    row.deadlineKind, row.deadline = getGreasingDeadline(greasing)
end

---Fills a row from the next service
-- @param table row fleet row
-- @param table nextService next service
local function showService(row, nextService)
    row.urgency = SERVICE_URGENCY[RMS_Utils.getServiceStanding(1 - nextService.shareLeft)]
    row.status = RMS_Utils.formatNextService(row.vehicle, nextService, true)
    row.deadlineKind = DEADLINE.DAYS
    row.deadline = nextService.monthsLeft * g_currentMission.environment.daysPerPeriod
    if nextService.isOverdue then
        row.label = g_i18n:getText(RealisticMechanicalSystems.STATUS.MAINTENANCE)
        row.condition, row.conditionTint = g_i18n:getText("rms_fleet_overdue_label"), RMS_Utils.COLOR.ALERT
    end
end

---Builds the fleet row of a vehicle
-- @param table vehicle vehicle
-- @param boolean isTracked true when RMS tracks the vehicle
-- @return table row fleet row
local function buildRow(vehicle, isTracked)
    local item = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    local category = g_storeManager:getCategoryByName(item.categoryName)
    local row = {
        vehicle = vehicle,
        isTracked = isTracked,
        isServicing = false,
        name = vehicle:getFullName(),
        image = item.imageFilename,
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
        if implementSpec ~= nil and implementSpec.needsGreasing then
            row.isImplement, row.greasing = true, RMS_Greasing.read(vehicle)
            showGreasing(row, row.greasing)
        else
            row.status = g_i18n:getText(RealisticMechanicalSystems.getExclusionReason(vehicle))
        end
        return row
    end

    local reading = RMS_Utils.getInspectionReading(vehicle)
    row.label, row.condition, row.conditionTint = g_i18n:getText("rms_fleet_check"), reading.conditionLabel, reading.conditionTint
    row.isServicing = vehicle:getIsInWorkshop()
    row.nextService = vehicle:getNextService()

    if row.isServicing then
        local duration = vehicle:getWorkshopDuration()
        row.status = string.format("%s · %s", RMS_Utils.formatServiceState(vehicle:getWorkshopStatus()), RMS_Utils.describeDuration(duration))
        row.deadlineKind, row.deadline = DEADLINE.WORKSHOP, duration
        return row
    end

    if row.nextService ~= nil then
        showService(row, row.nextService)
    end
    row.serviceUrgency = row.urgency

    -- grease points to do come before a service only nearing its interval
    local greasing = RMS_Greasing.read(vehicle)
    local greasingUrgency = getGreasingUrgency(greasing)
    if greasingUrgency > row.urgency or greasingUrgency == URGENCY.SOON and row.urgency == URGENCY.SOON and greasing.due > 0 then
        showGreasing(row, greasing)
    end

    return row
end

---Tells whether a row sorts before another in a sort mode
-- @param integer sortMode RMS_FleetPage.SORT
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
function RMS_FleetPage.register()
    local frame = RMS_FleetPage.new()
    local filename = RMS_FleetPage.MOD_DIR .. "gui/RMS_FleetPage.xml"
    g_gui:loadGui(filename, "rmsFleetPageLayout", frame, false)
    RMS_Utils.registerScreenFocus(frame)
    return frame
end

---Create instance of RMS_FleetPage
-- @return table self instance of the frame
function RMS_FleetPage.new()
    local self = TabbedMenuFrameElement.new(nil, RMS_FleetPage_mt)
    self.shownSection = SUB_CATEGORY.ACTIVE
    self.vehicleMapZoom = RMS_FleetPage.MAP_ZOOM_DEFAULT
    return self
end

---Refreshes the balance box
function RMS_FleetPage:showBalance()
    RMS_Utils.setBalance(self.balancePanel, self.balancePanelBack, self.balanceAmount)
end

---Lays the tabs out, their pager as wide as they are
-- @param table page fleet page
local function fitTabBox(page)
    local tabBox = page.subCategoryBox
    tabBox:invalidateLayout()
    page.subCategoryPaging:setSize(tabBox.maxFlowSize + 140 * g_pixelSizeScaledX)
end

---Builds the footer actions, wires the tabs and lists, then fills the page
function RMS_FleetPage:initialize()
    RMS_FleetPage:superClass().initialize(self)

    self.backButtonInfo = { inputAction = InputAction.MENU_BACK }
    for name, button in pairs(MENU_BUTTONS) do
        self[name .. "ButtonInfo"] = { inputAction = InputAction[button[1]], text = button[2] ~= nil and g_i18n:getText(button[2]) or nil,
            callback = function() self[button[3]](self) end }
    end

    local tabTexts = {}
    for section, tab in ipairs(self.subCategoryTabs) do
        tab.getIsSelected = function()
            return section == self.shownSection
        end
        RMS_Utils.mirrorSelectionToChildren(tab)
        table.insert(tabTexts, tostring(section))
    end
    self.subCategoryPaging:setTexts(tabTexts)
    self.subCategoryPaging:setState(self.shownSection, false)
    fitTabBox(self)

    self.greasingTiers = {}
    for _, list in ipairs({self.categoryList, self.machineList, self.greasingList}) do
        list:setDataSource(self)
        list:setDelegate(self)
    end
    self.conditionCard:initialize()
    self.factRows = RMS_Utils.cloneTemplate(self.factRowTemplate, 4)
    self.countdownRows = RMS_Utils.cloneTemplate(self.serviceRowTemplate, 5)

    self.locationButton.getIsSelected = function()
        return self.showMap
    end
    RMS_Utils.mirrorSelectionToChildren(self.locationButton)
    RMS_Utils.centerActionContent(self.locationButton)

    self.pillValueColor = {unpack(self.countdownRows[1]:getDescendantByName("value").textColor)}
    self.serviceFootValue:setTextColor(unpack(RMS_Utils.COLOR.TEXT_DIM))

    RMS_SettingsSection.initializeControls(self)
    self.settingsContainer:setVisible(false)
    self:setMenuButtonInfo({self.backButtonInfo, self.prevPageButtonInfo, self.nextPageButtonInfo})
end

---Tells whether the navigator shows a view opened from another one
-- @return boolean isNested true for a view opened from another one
function RMS_FleetPage:getIsNestedView()
    return self.shownSection == SUB_CATEGORY.ACTIVE and (self.isUntrackedView or not self.isCategoryView)
end

---Shows a main tab from its first view, the last one being the settings page
-- @param integer state RMS_FleetPage.SUB_CATEGORY
function RMS_FleetPage:updateSubCategoryPages(state)
    local isSettings = state == SUB_CATEGORY.SETTINGS

    self.shownSection = state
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
        RMS_SettingsSection.show(self)
    end

    self:rebuildFleetRows()
    self:focusNavigator()
    RMS_Utils.resetScrollingTexts(isSettings and self.settingsContainer or self.fleetPage)
end

---Keeps the settings slider at the native screen edge
function RMS_FleetPage:placeSettingsSlider()
    local sliderBox = self.settingsSliderBox
    local width, height = sliderBox.absSize[1], sliderBox.absSize[2]
    if self.settingsSliderWidth == width and self.settingsSliderHeight == height then
        return
    end

    self.settingsSliderWidth, self.settingsSliderHeight = width, height
    sliderBox:setAbsolutePosition(1 - width - RMS_FleetPage.SCREEN_EDGE_SLIDER_MARGIN_X, 0.5 - height * 0.5)
    for _, part in ipairs(sliderBox.elements) do
        part:updateAbsolutePosition()
    end
end

---Called on frame open
function RMS_FleetPage:onFrameOpen()
    fitTabBox(self)
    self.vehicleMap:setIngameMap(g_currentMission.hud:getIngameMap())

    RMS_FleetPage:superClass().onFrameOpen(self)

    self.isFrameOpen = true
    self.refreshDelay = RMS_FleetPage.REFRESH_DELAY_MS
    g_messageCenter:subscribe(MessageType.VEHICLE_ADDED, self.onFleetChanged, self)
    g_messageCenter:subscribe(MessageType.VEHICLE_REMOVED, self.onFleetChanged, self)
    self:updateSubCategoryPages(self.shownSection)
    self:placeSettingsSlider()
end

---Called on frame close, applying the changed settings
function RMS_FleetPage:onFrameClose()
    self.isFrameOpen = false
    g_messageCenter:unsubscribe(MessageType.VEHICLE_ADDED, self)
    g_messageCenter:unsubscribe(MessageType.VEHICLE_REMOVED, self)
    RMS_SettingsSection.applyChanges()
    RMS_FleetPage:superClass().onFrameClose(self)
end

---Reloads the rows on the next update
function RMS_FleetPage:onFleetChanged()
    self.refreshDelay = 0
end

---Called on update, reloading the rows on their interval
-- @param float dt time since the last frame (ms)
function RMS_FleetPage:update(dt)
    RMS_FleetPage:superClass().update(self, dt)
    self:placeSettingsSlider()

    if self.shownSection == SUB_CATEGORY.SETTINGS then
        return
    end

    self.refreshDelay = self.refreshDelay - dt
    if self.refreshDelay <= 0 then
        self.refreshDelay = RMS_FleetPage.REFRESH_DELAY_MS
        self:rebuildFleetRows()
    end
end

---Rebuilds the rows of every section from the live fleet and refreshes the page
function RMS_FleetPage:rebuildFleetRows()
    local farmId = g_currentMission:getFarmId()
    local overdue, soon = 0, 0

    self.trackedRows, self.servicingRows, self.untrackedRows = {}, {}, {}
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if canDisplayVehicle(vehicle, farmId) then
            local spec = vehicle.spec_RealisticMechanicalSystems
            local row = buildRow(vehicle, spec ~= nil and not spec.isUntracked)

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

    self:showBalance()
    self:updatePulse(overdue, soon, #self.servicingRows)

    if self.shownSection ~= SUB_CATEGORY.SETTINGS then
        self:refreshNavigator()
        self:refreshDossier()
        self:updateFocusLinks()
    end
    self:refreshFooterButtons()
end

---Writes the three counters of the fleet
-- @param integer overdue number of machines overdue
-- @param integer soon number of machines due soon
-- @param integer servicing number of machines in service
function RMS_FleetPage:updatePulse(overdue, soon, servicing)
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
function RMS_FleetPage:getSectionRows()
    if self.shownSection == SUB_CATEGORY.SERVICE then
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
function RMS_FleetPage:refreshNavigator()
    local rows = self:getSectionRows()
    local isFleet = self.shownSection == SUB_CATEGORY.ACTIVE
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
    self.viewButton:setText(string.format("%s · %d", g_i18n:getText("rms_page_section_other"), #self.untrackedRows))
    RMS_Utils.centerActionContent(self.viewButton)
    self.backButton:setVisible(isNested)
    self.backButton:setText(g_i18n:getText(self.isUntrackedView and not isCategoryView and "rms_page_section_other" or "rms_page_section_active"))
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
function RMS_FleetPage:getSectionTitleKey()
    if self.shownSection == SUB_CATEGORY.SERVICE then
        return "rms_page_section_service"
    end
    return self.isUntrackedView and "rms_page_section_other" or "rms_page_section_active"
end

---Returns the l10n key of the message an empty section shows
-- @return string key l10n key
function RMS_FleetPage:getEmptyTextKey()
    if self.shownSection == SUB_CATEGORY.SERVICE then
        return "rms_page_empty_service"
    end
    return self.isUntrackedView and "rms_page_empty_other" or "rms_page_empty_active"
end

---Returns the l10n key of the entry listing every machine of the pool on screen
-- @return string key l10n key
function RMS_FleetPage:getAllMachinesTextKey()
    return self.isUntrackedView and "rms_fleet_all_untracked" or "rms_fleet_all"
end

---Returns a category of the section on screen
-- @param string? name name of the category
-- @return table? category category, nil when the section has none of that name
function RMS_FleetPage:getCategory(name)
    for _, category in ipairs(self.categories) do
        if category.name == name then
            return category
        end
    end
    return nil
end

---Returns the list index of the highlighted category
-- @return integer index row of the category list
function RMS_FleetPage:getFocusedCategoryIndex()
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
function RMS_FleetPage:getSelectedMachineIndex()
    for index, row in ipairs(self.machineRows) do
        if row.vehicle == self.selectedVehicle then
            return index
        end
    end

    self.selectedVehicle = self.machineRows[1].vehicle
    return 1
end

---Chains the focus over what the view shows
function RMS_FleetPage:updateFocusLinks()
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
function RMS_FleetPage:focusNavigator()
    if self.isFrameOpen and self.shownSection ~= SUB_CATEGORY.SETTINGS then
        FocusManager:setFocus(self.navigatorFocus)
    end
end

---
function RMS_FleetPage:getNumberOfItemsInSection(list, _section)
    if list == self.categoryList then
        return #self.categories + 1
    elseif list == self.greasingList then
        return #self.greasingTiers
    end
    return #self.machineRows
end

---
function RMS_FleetPage:getCellTypeForItemInSection(list, _section, index)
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

---
function RMS_FleetPage:populateCellForItemInSection(list, _section, index, cell)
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
        conditionElement:setTextColor(unpack(row.conditionTint or RMS_Utils.COLOR.TEXT))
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

---
function RMS_FleetPage:onListSelectionChanged(list, _section, index)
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
    self:refreshFooterButtons()
end

---Opens the list of a category, or of the whole section from the first entry
-- @param table _list category list
-- @param integer _section section
-- @param integer index row clicked
function RMS_FleetPage:onClickCategory(_list, _section, index)
    local category = self.categories[index - 1]
    local top = category ~= nil and category.top or self.topRow

    self.focusedCategory = category ~= nil and category.name or nil
    self.categoryName = self.focusedCategory
    self.selectedVehicle = top.vehicle
    self.isCategoryView = false
    self:rebuildFleetRows()
    self:focusNavigator()
end

---
function RMS_FleetPage:onClickBack()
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
    self:rebuildFleetRows()
    self:focusNavigator()
end

---Opens the machines RMS does not track
function RMS_FleetPage:onClickView()
    self.isUntrackedView = true
    self.focusedCategory = nil
    self.selectedVehicle = nil
    self.showMap = false
    self:rebuildFleetRows()
    self:focusNavigator()
end

---Sorts the machine list by the chosen mode
-- @param integer state state of the sort selector
function RMS_FleetPage:onSortChanged(state)
    self.sortMode = self.sortModes[state]
    self:rebuildFleetRows()
end

---Shows the fleet tab
function RMS_FleetPage:onClickFleetSection()
    self:updateSubCategoryPages(SUB_CATEGORY.ACTIVE)
end

---Shows the running services tab
function RMS_FleetPage:onShowWorkshopSection()
    self:updateSubCategoryPages(SUB_CATEGORY.SERVICE)
end

---Shows the settings tab
function RMS_FleetPage:onShowSettingsSection()
    self:updateSubCategoryPages(SUB_CATEGORY.SETTINGS)
end

---Cycles forward through the three main tabs
function RMS_FleetPage:onPageNext()
    self:updateSubCategoryPages(self.shownSection % 3 + 1)
end

---Cycles backward through the three main tabs
function RMS_FleetPage:onPagePrevious()
    self:updateSubCategoryPages((self.shownSection + 1) % 3 + 1)
end

---Returns the row the right side shows
-- @return table? row fleet row, nil for none
function RMS_FleetPage:getDisplayedRow()
    if #self:getSectionRows() == 0 then
        return nil
    end

    if self.shownSection == SUB_CATEGORY.ACTIVE and self.isCategoryView then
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
function RMS_FleetPage:refreshDossier()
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
function RMS_FleetPage:updateIdentity(row)
    local vehicle = row.vehicle
    if self.identityVehicle ~= vehicle then
        local item = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
        local brand = g_brandManager:getBrandByIndex(vehicle:getBrand())

        self.identityVehicle = vehicle
        self.showMap = false
        self.brandText:setText(brand ~= nil and brand.name ~= "NONE" and brand.title or "")
        self.modelText:setText(vehicle:getName())
        self.vehicleImage:setImageFilename(row.image)

        StoreItemUtil.loadSpecsFromXML(item)
        local detail = Motorized.getSpecValuePower(item, vehicle) or Vehicle.getSpecValueWorkingWidth(item, vehicle)
        self.categoryText:setText(detail ~= nil and string.format("%s · %s", row.categoryTitle, detail) or row.categoryTitle)
        self.neededPowerText:setText(getNeededPowerText(item, vehicle))

        self.ratingTiles:setVisible(row.isTracked)
        self.greasingTiles:setVisible(row.isImplement == true)
        self.reasonTile:setVisible(not row.isTracked and not row.isImplement)
        if row.isTracked then
            local reliability = RealisticMechanicalSystems.getMakeReliability(vehicle, nil)
            self.reliabilityValue:setText(RMS_Utils.describeReliability(reliability))
            self.serviceAccessValue:setText(RMS_Utils.formatServiceAccess(vehicle, item))
        elseif row.isImplement then
            local tier = row.greasing.frequent
            self.greasingPointsValue:setText(tostring(row.greasing.total))
            self.greasingIntervalLabel:setText(g_i18n:getText(#row.greasing.tiers > 1 and "rms_fleet_greasing_most_frequent"
                or "rms_page_header_interval"))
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
function RMS_FleetPage:updateImplementDossier(row)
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
    self.greasingList:setHandleFocus(#self.greasingTiers > RMS_FleetPage.GREASING_VISIBLE_ROWS)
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

---Returns how fast an implement wears, in words
-- @param boolean isWornOut true at 0 % of condition
-- @param float factor wear factor of the greasing
-- @param string state greasing state, "done", "due" or "late"
-- @return string text wear rate
local function getWearRateText(isWornOut, factor, state)
    if isWornOut then
        return g_i18n:getText("rms_fleet_wear_worn_out")
    elseif factor >= 1.5 then
        local decimals = MathUtil.round(factor, 1) < 2 and 1 or 0
        return string.format(g_i18n:getText("rms_fleet_wear_faster"), g_i18n:formatNumber(MathUtil.round(factor, decimals), decimals))
    elseif state == "late" then
        return g_i18n:getText("rms_fleet_wear_slightly_faster")
    end
    return g_i18n:getText(state == "due" and "rms_footcheck_status_grease_due" or "rms_fleet_wear_normal")
end

---Shows the implement's condition, its greased pin and how fast it wears
-- @param table vehicle implement
-- @param table greasing current greasing reading
function RMS_FleetPage:updateImplementWear(vehicle, greasing)
    self.wearCondition = math.clamp(1 - vehicle:getDamageAmount(), 0, 1)
    local percent = MathUtil.round(self.wearCondition * 100)
    self.wearValue:setText(string.format("%d%%", percent))

    local factor = RMS_Greasing.getWearFactor(vehicle)
    self:updatePinDrawing(greasing, factor)
    self.wearRate:setText(getWearRateText(percent == 0, factor, greasing.state))
    self.wearRate:setTextColor(unpack(percent == 0 and RMS_Utils.COLOR.ALERT or getGreasingColor(greasing.state)))
    RMS_Utils.fitValuePill(self.wearFootPill, self.wearFootValue, "center", g_i18n:formatMoney(vehicle:getRepairPrice(), 0, true, false))
end

---Updates the pin drawing from the greasing and the implement's condition
-- @param table greasing current greasing reading
-- @param float factor wear factor of the greasing
function RMS_FleetPage:updatePinDrawing(greasing, factor)
    local isLate = greasing.state == "late"
    local look = greasing.state == "done" and getGreasingUrgency(greasing) == URGENCY.SOON and "Soon" or PIN_LOOKS[greasing.state]
    local unitX, unitY = self.pinDrawing.size[1] / PIN.WIDTH, self.pinDrawing.size[2] / PIN.HEIGHT
    local wear = 1 - self.wearCondition
    local surfaceY = PIN.SURFACE_Y + PIN.MAX_PLAY * wear
    local dryShare = (math.log(factor) / math.log(RMS_Config.GREASING.DRY_WEAR_FACTOR)) ^ PIN.DRY_EXPONENT
    local greasedLength = PIN.HALF_LENGTH * (1 - dryShare)
    local hasGrease = greasedLength > PIN.MIN_GREASED_LENGTH

    for index, film in ipairs(self.pinFilms) do
        film:setVisible(hasGrease)
        film:setImageSlice(nil, "rms_GreasePin.film" .. look)
        film:setPosition((PIN.CENTER_X - greasedLength) * unitX)
        -- the play opens above the pin, which hides the lower film
        film:setSize(2 * greasedLength * unitX, index == 1 and (surfaceY - PIN.SLEEVE_Y) * unitY or nil)
    end
    for _, beads in ipairs(self.pinBeads) do
        beads:setVisible(not isLate)
        if not isLate then
            beads:setImageSlice(nil, "rms_GreasePin.beads" .. look)
        end
    end
    self.pinGreaser:setImageSlice(nil, "rms_GreasePin.greaser" .. (hasGrease and look or "Dry"))

    self.pinAxle:setPosition(nil, -(surfaceY - PIN.HEAD_HEIGHT) * unitY)
    self.pinSurface:setPosition(nil, -surfaceY * unitY)
    local scratchLevel = MathUtil.round(PIN.SCRATCH_LEVELS * wear ^ PIN.SCRATCH_EXPONENT)
    self.pinScratches:setVisible(scratchLevel > 0)
    if scratchLevel > 0 then
        self.pinScratches:setImageSlice(nil, "rms_GreasePin.scratches" .. scratchLevel)
    end

    self.pinGlow:setVisible(isLate)
    self.pinHeat:setVisible(isLate)
    self.pinDust[1]:setVisible(isLate)
    self.pinDust[2]:setVisible(isLate)
    if isLate then
        local dustLevel = math.max(MathUtil.round(PIN.DUST_LEVELS * dryShare), 1)
        self.pinDust[1]:setImageSlice(nil, "rms_GreasePin.dustLeft" .. dustLevel)
        self.pinDust[2]:setImageSlice(nil, "rms_GreasePin.dustRight" .. dustLevel)

        local halfWidth = MathUtil.lerp(PIN.GLOW_HALF_WIDTH[1], PIN.GLOW_HALF_WIDTH[2], dryShare)
        local halfHeight = MathUtil.lerp(PIN.GLOW_HALF_HEIGHT[1], PIN.GLOW_HALF_HEIGHT[2], dryShare)
        local offset = MathUtil.lerp(PIN.GLOW_OFFSET[1], PIN.GLOW_OFFSET[2], dryShare)
        local alpha = MathUtil.lerp(PIN.GLOW_ALPHA[1], PIN.GLOW_ALPHA[2], dryShare)
        -- one glow at each end of the two films, again on the pin, cut at its edges
        for index, glow in ipairs(self.pinGlows) do
            local x = PIN.CENTER_X + (index % 2 == 0 and offset or -offset) - halfWidth
            local y = (index <= 2 and PIN.UPPER_GLOW_Y or PIN.LOWER_GLOW_Y) - halfHeight
            local heat = self.pinHeats[index]
            glow:setPosition(x * unitX, -y * unitY)
            heat:setPosition((x - PIN.CENTER_X + PIN.HALF_LENGTH) * unitX, (surfaceY - y) * unitY)
            glow:setSize(2 * halfWidth * unitX, 2 * halfHeight * unitY)
            heat:setSize(2 * halfWidth * unitX, 2 * halfHeight * unitY)
            glow:setImageColor(nil, nil, nil, nil, alpha)
            heat:setImageColor(nil, nil, nil, nil, alpha)
        end
    end
end

---Draws the implement's remaining condition
function RMS_FleetPage:onDrawWearRing()
    RMS_ProgressRing.renderInArea(self.wearRingArea, self.wearCondition)
end

---Draws the share of the implement's grease points greased
function RMS_FleetPage:onDrawGreasingRing()
    local row = self:getDisplayedRow()
    if row ~= nil and row.isImplement then
        RMS_ProgressRing.renderInArea(self.greasingRingArea, 1 - row.greasing.due / row.greasing.total, self.greasingRingArcColor,
            self.greasingRingColor)
    end
end

---Fills the banner and the second card: next maintenance or running work
-- @param table row fleet row
function RMS_FleetPage:updateService(row)
    local vehicle = row.vehicle
    local spec = vehicle.spec_RealisticMechanicalSystems
    local overhaulCount = string.format("%d", vehicle:getPerformedServiceCount(RealisticMechanicalSystems.STATUS.OVERHAUL))
    local totalCost = g_i18n:formatMoney(getTotalCost(vehicle), 0, true, false)
    local color = getUrgencyColor(row.serviceUrgency)
    local rows, foot

    local knownFaultCount = 0
    for _, breakdown in pairs(vehicle:getMachineFaults()) do
        if breakdown.isVisible then
            knownFaultCount = knownFaultCount + 1
        end
    end
    local breakdowns = {"rms_garage_section_breakdowns", tostring(knownFaultCount), knownFaultCount > 0 and RMS_Utils.COLOR.ALERT or nil}

    self.bannerIcons[1]:setVisible(not row.isServicing)
    self.bannerIcons[2]:setVisible(row.isServicing)
    self.serviceTrackColor = nil

    if row.isServicing then
        local duration = RMS_Utils.describeDuration(vehicle:getWorkshopDuration())
        local procedure = RMS_Utils.formatServiceState(spec.currentState)
        local isKnownWorkshop = RMS_Utils.getEnumKey(RealisticMechanicalSystems.WORKSHOP, spec.workshopKind) ~= nil
        local totalTime = spec.serviceWorkTime
        local progress = totalTime > 0 and math.clamp(spec.serviceWorkDone / totalTime, 0, 1) or 0

        self.bannerTitle:setText(procedure)
        self.bannerDetail:setText(isKnownWorkshop and string.format("%s · %s", g_i18n:getText(spec.workshopKind), duration) or duration)
        self.bannerDetail:setTextColor(unpack(RMS_Utils.COLOR.TEXT_DIM))
        self.serviceCardTitle:setText(g_i18n:getText("rms_page_header_procedure"))
        RMS_Utils.writeServiceRing(self.serviceValueStack, nil)
        self.countdownValue:setText(string.format("%d%%", math.floor(progress * 100)))
        self.countdownValue:setVisible(true)
        self.serviceValueStack:invalidateLayout()
        self.serviceRingRatio = progress
        rows = {
            {"rms_garage_label_committed_cost", g_i18n:formatMoney(getCommittedCost(vehicle), 0, true, false)},
            breakdowns,
            {"rms_garage_label_overhaul_count", overhaulCount},
            {"rms_page_header_cost", totalCost}
        }
        foot = {"rms_garage_label_finish_time", RMS_Utils.describeFinish(vehicle:getWorkshopFinishTime())}
    else
        local nextService = row.nextService
        self.bannerTitle:setText(nextService ~= nil and RMS_Utils.formatMaintenanceLevel(vehicle, nextService.maintenanceLevel) or "")
        self.bannerDetail:setText(nextService ~= nil and RMS_Utils.formatServiceTime(nextService) or "")
        self.bannerDetail:setTextColor(unpack(color))
        self.serviceCardTitle:setText(g_i18n:getText(row.serviceUrgency == URGENCY.OVERDUE and "rms_fleet_overdue_label" or "rms_fleet_next_service"))
        RMS_Utils.writeServiceRing(self.serviceValueStack, nextService)
        self.serviceRingRatio = nextService ~= nil and math.clamp(nextService.shareLeft, 0, 1) or 0
        self.serviceTrackColor = row.serviceUrgency == URGENCY.OVERDUE and color or nil
        rows = {
            breakdowns,
            {"rms_garage_label_overhaul_count", overhaulCount},
            {"rms_page_header_cost", totalCost},
            {"rms_page_header_interval", nextService ~= nil and RMS_Utils.formatServiceInterval(nextService.interval, nextService.months) or ""}
        }
        if RMS_Greasing.getTiers(vehicle) ~= nil then
            local greasing = RMS_Greasing.read(vehicle)
            table.insert(rows, {"rms_grease_hud_title", greasing.due > 0 and string.format(g_i18n:getText("rms_fleet_greasing_to_do"), greasing.due)
                or g_i18n:getText("rms_grease_hud_done"), getGreasingColor(greasing.state)})
        end
        foot = {"rms_garage_label_last_maintenance", RMS_Utils.describeTimeAgo(vehicle:getNewestMaintenanceDate())}
    end

    self.serviceRingColor = color
    self.countdownValue:setTextColor(unpack(color))
    self.bannerAccent:setImageColor(nil, unpack(color))
    for _, icon in ipairs(self.bannerIcons) do
        icon:setImageColor(nil, unpack(color))
    end

    for index, serviceRow in ipairs(self.countdownRows) do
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
function RMS_FleetPage:onDrawServiceRing()
    RMS_ProgressRing.renderInArea(self.serviceRingArea, self.serviceRingRatio, self.serviceRingColor, self.serviceTrackColor)
end

---Swaps the picture of the machine for the map centered on it, and back
function RMS_FleetPage:onClickLocation()
    self.showMap = not self.showMap
    self.vehicleMapZoom = RMS_FleetPage.MAP_ZOOM_DEFAULT
    self:refreshDossier()
    self:updateFocusLinks()
end

---Keeps the two zoom buttons in step with the zoom range
function RMS_FleetPage:updateMapZoomControls()
    self.mapZoomInButton:setDisabled(self.vehicleMapZoom >= RMS_FleetPage.MAP_ZOOM_MAX)
    self.mapZoomOutButton:setDisabled(self.vehicleMapZoom <= RMS_FleetPage.MAP_ZOOM_MIN)
end

---Zooms the map of the machine by one step
-- @param integer direction positive to zoom in, negative to zoom out
function RMS_FleetPage:changeMapZoom(direction)
    self.vehicleMapZoom = math.clamp(self.vehicleMapZoom * RMS_FleetPage.MAP_ZOOM_STEP ^ direction,
        RMS_FleetPage.MAP_ZOOM_MIN, RMS_FleetPage.MAP_ZOOM_MAX)
    self.vehicleMap:setMapZoom(self.vehicleMapZoom)
    self:updateMapZoomControls()
end

---Zooms the map in
function RMS_FleetPage:onClickMapZoomIn()
    self:changeMapZoom(1)
end

---Zooms the map out
function RMS_FleetPage:onClickMapZoomOut()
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
function RMS_FleetPage:mouseEvent(posX, posY, isDown, isUp, button, eventUsed)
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

    return RMS_FleetPage:superClass().mouseEvent(self, posX, posY, isDown, isUp, button, eventUsed)
end

---Returns the machine the footer actions apply to
-- @return table? vehicle vehicle, nil for none
function RMS_FleetPage:getFooterMachine()
    if self.shownSection == SUB_CATEGORY.SETTINGS or (self.shownSection == SUB_CATEGORY.ACTIVE and self.isCategoryView) then
        return nil
    end

    local row = self:getDisplayedRow()
    if row == nil then
        return nil
    end
    return row.vehicle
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

---Shows the footer buttons at once
-- @param table page fleet page
-- @param table buttons buttons of the footer
local function showFooterButtons(page, buttons)
    page:setMenuButtonInfo(buttons)
    page:setMenuButtonInfoDirty()
end

---Builds the footer buttons for the selected machine
function RMS_FleetPage:refreshFooterButtons()
    local buttons = {self:getIsNestedView() and self.levelUpButtonInfo or self.backButtonInfo,
        self.prevPageButtonInfo, self.nextPageButtonInfo}
    local vehicle = self:getFooterMachine()

    if vehicle ~= nil then
        local spec = vehicle.spec_RealisticMechanicalSystems
        local isTracked = spec ~= nil and not spec.isUntracked

        if not RMS_Leasing.getIsInService(vehicle) then
            -- only an enterable machine has the method
            if vehicle.getIsEnterableFromMenu ~= nil then
                self.boardMachineButtonInfo.disabled = not vehicle:getIsEnterableFromMenu()
                table.insert(buttons, self.boardMachineButtonInfo)
            end
            self.sellMachineButtonInfo.text = g_i18n:getText(vehicle.propertyState == VehiclePropertyState.LEASED and "ui_returnThis" or "ui_sellItem")
            table.insert(buttons, self.sellMachineButtonInfo)
        end
        if isTracked then
            table.insert(buttons, self.serviceRecordButtonInfo)
        end
        local exclusionSpec = getExclusionSpec(vehicle)
        if exclusionSpec ~= nil then
            local isExcluding = not exclusionSpec.isUntracked
            self.exclusionButtonInfo.text = g_i18n:getText(isExcluding and "rms_page_exclude" or "rms_page_include")
            self.exclusionButtonInfo.disabled = not RealisticMechanicalSystems.getCanSetUserExclusion(vehicle, isExcluding)
            table.insert(buttons, self.exclusionButtonInfo)
        end
    end

    showFooterButtons(self, buttons)
end

---Includes the selected machine or implement in RMS or excludes it, through the server
function RMS_FleetPage:onToggleExclusion()
    local vehicle = self:getFooterMachine()
    local spec = vehicle ~= nil and getExclusionSpec(vehicle) or nil
    if spec == nil or not RealisticMechanicalSystems.getCanSetUserExclusion(vehicle, not spec.isUntracked) then
        return
    end

    RMS_TrackingChoiceEvent.request(vehicle, not spec.isUntracked)
    self:rebuildFleetRows()
end

---Enters the selected machine
function RMS_FleetPage:onBoardMachine()
    local vehicle = self:getFooterMachine()
    -- only an enterable machine has the method, and a frozen player stays
    local canEnter = vehicle ~= nil and vehicle.getIsEnterableFromMenu ~= nil and vehicle:getIsEnterableFromMenu()
    if canEnter and not g_currentMission.isPlayerFrozen then
        g_gui:showGui("")
        g_localPlayer:requestToEnterVehicle(vehicle)
    end
end

---Sells or returns the selected machine through the shop
function RMS_FleetPage:onSellMachine()
    local vehicle = self:getFooterMachine()
    if vehicle == nil then
        return
    end

    local item = g_storeManager:getItemByXMLFilename(vehicle.configFileName)
    g_shopController:sell(item, vehicle)
end

---Opens the maintenance log of the displayed machine
function RMS_FleetPage:onShowServiceRecord()
    local row = self:getDisplayedRow()
    if row == nil or not row.isTracked then
        return
    end

    if #RMS_Utils.getVisibleLogEntries(row.vehicle) > 0 then
        RMS_WorkshopWindow.show(row.vehicle)
    else
        InfoDialog.show(g_i18n:getText("rms_garage_no_log_empty_message"))
    end
end
