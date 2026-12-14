-- Copyright © 2026 Squallqt. All rights reserved.

---Workshop of a vehicle: header, tabs, and one frame per page
RMS_WorkshopDialog = {}

local RMS_WorkshopDialog_mt = Class(RMS_WorkshopDialog, MessageDialog)

RMS_WorkshopDialog.TAB = {
    SUMMARY = 1,
    DIAGNOSTIC = 2,
    INTERVENTIONS = 3,
    RECORD = 4
}

RMS_WorkshopDialog.REFRESH_INTERVAL_MS = 5000

local SHORTCUT_SERVICES = { "INSPECTION", "MAINTENANCE", "REPAIR", "OVERHAUL", "REFILL", "BODYWORK", "REMAP" }

---Resale value quoted here, the dealer paying its direct sale bonus
-- @param table self workshop dialog
-- @return float? value resale value, nil when the machine is not owned
local function getResaleValue(self)
    return RMS_Utils.getResaleValue(self.vehicle, self.workshopType == RealisticMechanicalSystems.WORKSHOP.DEALER)
end

---Returns why the workshop of the dialog cannot read the controllers of the machine
-- @param table self workshop dialog
-- @return string? refusal RESULT of the missing PC, nil when it reads them
local function getDiagnosticRefusal(self)
    return RMS_FluidWorkshop.getDiagnosticToolRefusal(self.vehicle, self.workshopType, self.sellingPoint)
end

---Creates the dialog
-- @return table self instance of the dialog
function RMS_WorkshopDialog.new()
    return MessageDialog.new(nil, RMS_WorkshopDialog_mt)
end

---Opens the workshop on a vehicle
-- @param table vehicle vehicle
-- @param string? workshopType workshop the vehicle stands in, nil for its record only
-- @param string? serviceType service to open on the interventions page
function RMS_WorkshopDialog.show(vehicle, workshopType, serviceType)
    local self = RMS_WorkshopDialog.INSTANCE
    self.vehicle = vehicle
    self.workshopType = workshopType
    self.sellingPoint = workshopType ~= nil and g_workshopScreen.owner or nil
    for _, page in ipairs(self.pages) do
        page:setVehicle(vehicle, workshopType)
    end
    if workshopType == nil then
        self.currentTab = RMS_WorkshopDialog.TAB.RECORD
    elseif serviceType ~= nil then
        self.currentTab = RMS_WorkshopDialog.TAB.INTERVENTIONS
        self.pages[RMS_WorkshopDialog.TAB.INTERVENTIONS]:selectService(serviceType)
    else
        self.currentTab = RMS_WorkshopDialog.TAB.SUMMARY
    end
    g_gui:showDialog("RMS_WorkshopDialog")
end

---Hands the pages their dialog and puts their elements in its focus
function RMS_WorkshopDialog:onCreate()
    for _, page in ipairs(self.pages) do
        page:initialize(self)
    end
    RMS_Utils.registerScreenFocus(self)
    for _, tab in ipairs(self.tabs) do
        RMS_Utils.mirrorSelectionToChildren(tab)
    end
    local tabTexts = {}
    for index in ipairs(self.tabs) do
        table.insert(tabTexts, tostring(index))
    end
    self.tabPaging:setTexts(tabTexts)
    RMS_Utils.applyScrollSpeed(self.dialogElement)
end

---Watches the vehicle and the money while the dialog is open
function RMS_WorkshopDialog:onOpen()
    RMS_WorkshopDialog:superClass().onOpen(self)
    self.tabBox:invalidateLayout()
    self.tabPaging:setSize(self.tabBox.maxFlowSize + 140 * g_pixelSizeScaledX)
    g_messageCenter:subscribe(MessageType.MONEY_CHANGED, self.refresh, self)
    g_messageCenter:subscribe(MessageType.RMS_WORKSHOP_CHANGE_STATUS, self.refresh, self)
    self:refresh()
    FocusManager:setFocus(self.focusEntry)
end

---Lets the vehicle go and shows the money spent
function RMS_WorkshopDialog:onClose()
    g_messageCenter:unsubscribeAll(self)
    for _, page in ipairs(self.pages) do
        page:setVehicle(nil, nil)
    end
    g_currentMission:showMoneyChange(MoneyType.VEHICLE_RUNNING_COSTS)
    g_currentMission:showMoneyChange(MoneyType.SHOP_VEHICLE_BUY)
    g_currentMission:showMoneyChange(MoneyType.SHOP_VEHICLE_SELL)
    RMS_WorkshopDialog:superClass().onClose(self)
end

---Refreshes the pages on a change of the status, the invoice or the resale value
-- @param float dt time since the last frame (ms)
function RMS_WorkshopDialog:update(dt)
    RMS_WorkshopDialog:superClass().update(self, dt)
    self.valueTimerMs = self.valueTimerMs - dt
    local isValueDue = self.valueTimerMs <= 0
    if isValueDue then
        self.valueTimerMs = RMS_WorkshopDialog.REFRESH_INTERVAL_MS
    end
    if self.vehicle:getCurrentStatus() ~= self.observedStatus
        or self.vehicle.spec_RealisticMechanicalSystems.pendingServiceInvoice ~= self.observedInvoice
        or isValueDue and (getResaleValue(self) ~= self.observedResaleValue or getDiagnosticRefusal(self) ~= self.observedDiagnosticRefusal) then
        self:refresh()
    end
end

---Updates the order which received a server stock reply
-- @param integer requestId id of the stock check
-- @param table shortages liters missing by circuit
function RMS_WorkshopDialog:onStockQuote(requestId, shortages)
    self.pages[RMS_WorkshopDialog.TAB.INTERVENTIONS]:onStockQuote(requestId, shortages)
end

---Writes the workshop state into the header and every page
function RMS_WorkshopDialog:refresh()
    local vehicle, STATUS = self.vehicle, RealisticMechanicalSystems.STATUS
    local spec = vehicle.spec_RealisticMechanicalSystems
    self.observedStatus = vehicle:getCurrentStatus()
    self.observedResaleValue = getResaleValue(self)
    self.observedDiagnosticRefusal = getDiagnosticRefusal(self)
    self.valueTimerMs = RMS_WorkshopDialog.REFRESH_INTERVAL_MS
    -- a client may get the invoice of a started service after its status
    self.observedInvoice = spec.pendingServiceInvoice

    RMS_Utils.setBalance(self.moneyBox, self.moneyBoxBg, self.balanceElement)

    local isRecord = self.workshopType == nil
    local isOpen = not isRecord and RMS_Main:isWorkshopTypeOpen(self.workshopType)
    local isUnderService = spec.currentState ~= STATUS.READY
    local statusText = g_i18n:getText(isOpen and "rms_ws_status_open" or "rms_ws_status_closed")
    if isUnderService then
        statusText = string.format(g_i18n:getText("rms_ws_status_in_progress_format"), RMS_Utils.formatServiceState(spec.currentState),
            RMS_Utils.formatFinishTime(vehicle:getServiceFinishTime()))
    end
    if not isRecord then
        statusText = statusText .. " · " .. g_i18n:getText(self.workshopType)
    end
    local state = {
        statusText = statusText,
        statusColor = isOpen and RMS_Utils.COLOR.TEXT or RMS_Utils.COLOR.TEXT_DIM,
        isOpen = isOpen,
        isUnderService = isUnderService
    }
    self.state = state
    for index, page in ipairs(self.pages) do
        if not isRecord or index == RMS_WorkshopDialog.TAB.RECORD then
            page:refresh(state)
        end
    end

    for index, tab in ipairs(self.tabs) do
        tab:setDisabled(isRecord and index ~= RMS_WorkshopDialog.TAB.RECORD)
    end
    self.tabPaging:setDisabled(isRecord)
    self:setTab(self.currentTab)
end

---Shows a page and links the focus over it
-- @param integer tabIndex RMS_WorkshopDialog.TAB
function RMS_WorkshopDialog:setTab(tabIndex)
    self.currentTab = tabIndex
    for index, page in ipairs(self.pages) do
        page:setVisible(index == tabIndex)
        self.tabs[index]:setSelected(index == tabIndex)
    end
    RMS_Utils.resetScrollingTexts(self.pages[tabIndex])
    self.tabPaging:setState(tabIndex, false)
    self:updateButtons()
    self:updateFocusLinks()
end

---Shows the intervention shortcuts, or the action of the page
function RMS_WorkshopDialog:updateButtons()
    local actionText, isActionDisabled = self.pages[self.currentTab]:getAction()
    local isRecord = self.workshopType == nil
    -- one activate key: the dealer tops up, the tuner remaps elsewhere
    local offers = { REFILL = not isRecord and RMS_FluidWorkshop.getIsTopUpOffered(self.workshopType),
        REMAP = not isRecord and not RMS_FluidWorkshop.getIsTopUpOffered(self.workshopType) }
    self.cancelServiceButton:setVisible(self.state.isUnderService)
    for index, button in ipairs(self.shortcuts) do
        button:setVisible(actionText == nil and not isRecord and not self.state.isUnderService
            and offers[SHORTCUT_SERVICES[index]] ~= false)
        button:setDisabled(not self.state.isOpen)
    end
    self.pageActionButton:setVisible(actionText ~= nil)
    if actionText ~= nil then
        self.pageActionButton:setText(actionText)
        self.pageActionButton:setDisabled(isActionDisabled)
    end
    RMS_Utils.showButtonSeparators(self.buttonBox)
end

---Runs the action of the page on screen
function RMS_WorkshopDialog:onClickPageAction()
    self.pages[self.currentTab]:onAction()
end

---Links the focus over the page on screen, under the tab selector
function RMS_WorkshopDialog:updateFocusLinks()
    local page = self.pages[self.currentTab]
    self.focusEntry = RMS_Utils.linkFocusColumns(self.tabPaging, page:getFocusColumns(), page:getFocusEntry())
    RMS_Utils.keepFocusShown(self.focusEntry)
end

---Shows the page of a clicked tab
-- @param table button tab clicked
function RMS_WorkshopDialog:onClickTab(button)
    for index, tab in ipairs(self.tabs) do
        if tab == button then
            self:setTab(index)
        end
    end
end

---Shows the page the pager landed on
function RMS_WorkshopDialog:onTabPagingChanged()
    self:setTab(self.tabPaging:getState())
end

---Opens the intervention of a shortcut
-- @param table button shortcut clicked
function RMS_WorkshopDialog:onClickShortcut(button)
    for index, shortcut in ipairs(self.shortcuts) do
        if shortcut == button then
            self:selectService(RealisticMechanicalSystems.STATUS[SHORTCUT_SERVICES[index]])
        end
    end
end

---Opens an intervention on the interventions page
-- @param string serviceType RealisticMechanicalSystems.STATUS of the service
function RMS_WorkshopDialog:selectService(serviceType)
    self.pages[RMS_WorkshopDialog.TAB.INTERVENTIONS]:selectService(serviceType)
    self.currentTab = RMS_WorkshopDialog.TAB.INTERVENTIONS
    self:refresh()
end

---Asks the player to confirm cancelling the running service
function RMS_WorkshopDialog:onClickCancelService()
    local state = self.vehicle.spec_RealisticMechanicalSystems.currentState
    local title = string.format(g_i18n:getText("rms_ws_cancel_confirm_title"), RMS_Utils.formatServiceState(state))
    YesNoDialog.show(self.onCancelServiceConfirm, self, g_i18n:getText("rms_ws_cancel_confirm_text"), title)
end

---Cancels the running service once the player confirmed it
-- @param boolean yes true when the player confirmed
function RMS_WorkshopDialog:onCancelServiceConfirm(yes)
    if not yes then
        return
    end
    if g_server ~= nil then
        self.vehicle:cancelService()
    else
        RMS_CancelServiceEvent.send(self.vehicle)
    end
    self:refresh()
end

---Leaves the view the page shows, or the workshop from its first view
function RMS_WorkshopDialog:onClickBack()
    if not self.pages[self.currentTab]:goBack() then
        self:close()
    end
end
