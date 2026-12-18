-- Copyright © 2026 Squallqt. All rights reserved.

---Workshop of a vehicle: header, tabs, and one frame per page
RMS_WorkshopWindow = {}

local RMS_WorkshopWindow_mt = Class(RMS_WorkshopWindow, MessageDialog)

RMS_WorkshopWindow.TAB = {
    SUMMARY = 1,
    DIAGNOSTIC = 2,
    INTERVENTIONS = 3,
    RECORD = 4
}

RMS_WorkshopWindow.REFRESH_DELAY_MS = 5000

local SHORTCUT_SERVICES = { "INSPECTION", "MAINTENANCE", "REPAIR", "OVERHAUL", "REFILL", "BODYWORK", "REMAP" }

---Resale value quoted here, the dealer paying its direct sale bonus
-- @param table self workshop dialog
-- @return float? value resale value, nil when the machine is not owned
local function getResaleValue(self)
    return RMS_Utils.getResaleValue(self.vehicle, self.workshopKind == RealisticMechanicalSystems.WORKSHOP.DEALER)
end

---Returns why the workshop of the dialog cannot read the controllers of the machine
-- @param table self workshop dialog
-- @return string? refusal RESULT of the missing PC, nil when it reads them
local function getDiagnosticRefusal(self)
    return RMS_FluidWorkshop.getDiagnosticToolRefusal(self.vehicle, self.workshopKind, self.sellingPoint)
end

---Creates the dialog
-- @return table self instance of the dialog
function RMS_WorkshopWindow.new()
    return MessageDialog.new(nil, RMS_WorkshopWindow_mt)
end

---Opens the workshop on a vehicle
-- @param table vehicle vehicle
-- @param string? workshopKind workshop the vehicle stands in, nil for its record only
-- @param string? serviceKind service to open on the interventions page
function RMS_WorkshopWindow.show(vehicle, workshopKind, serviceKind)
    local self = RMS_WorkshopWindow.INSTANCE
    self.vehicle = vehicle
    self.workshopKind = workshopKind
    self.sellingPoint = workshopKind ~= nil and g_workshopScreen.owner or nil
    for _, page in ipairs(self.pages) do
        page:setVehicle(vehicle, workshopKind)
    end
    if workshopKind == nil then
        self.currentTab = RMS_WorkshopWindow.TAB.RECORD
    elseif serviceKind ~= nil then
        self.currentTab = RMS_WorkshopWindow.TAB.INTERVENTIONS
        self.pages[RMS_WorkshopWindow.TAB.INTERVENTIONS]:selectService(serviceKind)
    else
        self.currentTab = RMS_WorkshopWindow.TAB.SUMMARY
    end
    g_gui:showDialog("RMS_WorkshopWindow")
end

---
function RMS_WorkshopWindow:onCreate()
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

---
function RMS_WorkshopWindow:onOpen()
    RMS_WorkshopWindow:superClass().onOpen(self)
    self.tabBox:invalidateLayout()
    self.tabPaging:setSize(self.tabBox.maxFlowSize + 140 * g_pixelSizeScaledX)
    g_messageCenter:subscribe(MessageType.MONEY_CHANGED, self.refresh, self)
    g_messageCenter:subscribe(MessageType.RMS_WORKSHOP_HOURS_CHANGED, self.refresh, self)
    self:refresh()
    FocusManager:setFocus(self.focusEntry)
end

---
function RMS_WorkshopWindow:onClose()
    g_messageCenter:unsubscribeAll(self)
    for _, page in ipairs(self.pages) do
        page:setVehicle(nil, nil)
    end
    for _, moneyType in ipairs({ MoneyType.VEHICLE_RUNNING_COSTS, MoneyType.SHOP_VEHICLE_BUY, MoneyType.SHOP_VEHICLE_SELL }) do
        g_currentMission:showMoneyChange(moneyType)
    end
    RMS_WorkshopWindow:superClass().onClose(self)
end

---Refreshes the pages on a change of the status, the invoice or the resale value
-- @param float dt time since the last frame (ms)
function RMS_WorkshopWindow:update(dt)
    RMS_WorkshopWindow:superClass().update(self, dt)
    self.valueTimerMs = self.valueTimerMs - dt
    local isValueDue = self.valueTimerMs <= 0
    if isValueDue then
        self.valueTimerMs = RMS_WorkshopWindow.REFRESH_DELAY_MS
    end
    if self.vehicle:getWorkshopStatus() ~= self.observedStatus
        or self.vehicle.spec_RealisticMechanicalSystems.pendingServiceInvoice ~= self.observedInvoice
        or isValueDue and (getResaleValue(self) ~= self.observedResaleValue or getDiagnosticRefusal(self) ~= self.observedDiagnosticRefusal) then
        self:refresh()
    end
end

---Updates the order which received a server stock reply
-- @param integer requestId id of the stock check
-- @param table shortages liters missing by circuit
function RMS_WorkshopWindow:onStockQuote(requestId, shortages)
    self.pages[RMS_WorkshopWindow.TAB.INTERVENTIONS]:onStockQuote(requestId, shortages)
end

---Writes the workshop state into the header and every page
function RMS_WorkshopWindow:refresh()
    local vehicle, STATUS = self.vehicle, RealisticMechanicalSystems.STATUS
    local spec = vehicle.spec_RealisticMechanicalSystems
    self.observedStatus = vehicle:getWorkshopStatus()
    self.observedResaleValue = getResaleValue(self)
    self.observedDiagnosticRefusal = getDiagnosticRefusal(self)
    self.valueTimerMs = RMS_WorkshopWindow.REFRESH_DELAY_MS
    -- a client may get the invoice of a started service after its status
    self.observedInvoice = spec.pendingServiceInvoice

    RMS_Utils.setBalance(self.balancePanel, self.balancePanelBack, self.balanceAmount)

    local isRecord = self.workshopKind == nil
    local isOpen = not isRecord and RMS_Main:getIsWorkshopOpen(self.workshopKind)
    local isInWorkshop = spec.currentState ~= STATUS.READY
    local statusText = g_i18n:getText(isOpen and "rms_garage_status_open" or "rms_garage_status_closed")
    if isInWorkshop then
        statusText = string.format(g_i18n:getText("rms_garage_status_in_progress_format"), RMS_Utils.formatServiceState(spec.currentState),
            RMS_Utils.describeFinish(vehicle:getWorkshopFinishTime()))
    end
    if not isRecord then
        statusText = statusText .. " · " .. g_i18n:getText(self.workshopKind)
    end
    local state = {
        statusText = statusText,
        statusColor = isOpen and RMS_Utils.COLOR.TEXT or RMS_Utils.COLOR.TEXT_DIM,
        isOpen = isOpen,
        isInWorkshop = isInWorkshop
    }
    self.state = state
    for index, page in ipairs(self.pages) do
        if not isRecord or index == RMS_WorkshopWindow.TAB.RECORD then
            page:refresh(state)
        end
    end

    for index, tab in ipairs(self.tabs) do
        tab:setDisabled(isRecord and index ~= RMS_WorkshopWindow.TAB.RECORD)
    end
    self.tabPaging:setDisabled(isRecord)
    self:setTab(self.currentTab)
end

---Shows a page and links the focus over it
-- @param integer tabIndex RMS_WorkshopWindow.TAB
function RMS_WorkshopWindow:setTab(tabIndex)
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
function RMS_WorkshopWindow:updateButtons()
    local actionText, isActionDisabled = self.pages[self.currentTab]:getAction()
    local isRecord = self.workshopKind == nil
    -- one activate key: the dealer tops up, the tuner remaps elsewhere
    local offers = { REFILL = not isRecord and RMS_FluidWorkshop.getIsTopUpOffered(self.workshopKind),
        REMAP = not isRecord and not RMS_FluidWorkshop.getIsTopUpOffered(self.workshopKind) }
    self.abortServiceButton:setVisible(self.state.isInWorkshop)
    for index, button in ipairs(self.shortcuts) do
        button:setVisible(actionText == nil and not isRecord and not self.state.isInWorkshop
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
function RMS_WorkshopWindow:onClickPageAction()
    self.pages[self.currentTab]:onAction()
end

---Links the focus over the page on screen, under the tab selector
function RMS_WorkshopWindow:updateFocusLinks()
    local page = self.pages[self.currentTab]
    self.focusEntry = RMS_Utils.linkFocusColumns(self.tabPaging, page:getFocusColumns(), page:getFocusEntry())
    RMS_Utils.keepFocusShown(self.focusEntry)
end

---Shows the page of a clicked tab
-- @param table button tab clicked
function RMS_WorkshopWindow:onClickTab(button)
    for index, tab in ipairs(self.tabs) do
        if tab == button then
            self:setTab(index)
        end
    end
end

---Shows the page the pager landed on
function RMS_WorkshopWindow:onTabPagingChanged()
    self:setTab(self.tabPaging:getState())
end

---Opens the intervention of a shortcut
-- @param table button shortcut clicked
function RMS_WorkshopWindow:onClickShortcut(button)
    for index, shortcut in ipairs(self.shortcuts) do
        if shortcut == button then
            self:selectService(RealisticMechanicalSystems.STATUS[SHORTCUT_SERVICES[index]])
        end
    end
end

---Opens an intervention on the interventions page
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
function RMS_WorkshopWindow:selectService(serviceKind)
    self.pages[RMS_WorkshopWindow.TAB.INTERVENTIONS]:selectService(serviceKind)
    self.currentTab = RMS_WorkshopWindow.TAB.INTERVENTIONS
    self:refresh()
end

---Asks the player to confirm cancelling the running service
function RMS_WorkshopWindow:onClickAbortService()
    local state = self.vehicle.spec_RealisticMechanicalSystems.currentState
    local title = string.format(g_i18n:getText("rms_garage_cancel_confirm_title"), RMS_Utils.formatServiceState(state))
    YesNoDialog.show(self.onAbortAnswered, self, g_i18n:getText("rms_garage_cancel_confirm_text"), title)
end

---Cancels the running service once the player confirmed it
-- @param boolean yes true when the player confirmed
function RMS_WorkshopWindow:onAbortAnswered(yes)
    if not yes then
        return
    end
    if g_server ~= nil then
        self.vehicle:abortWorkshopService()
    else
        RMS_CancelServiceEvent.send(self.vehicle)
    end
    self:refresh()
end

---
function RMS_WorkshopWindow:onClickBack()
    if not self.pages[self.currentTab]:goBack() then
        self:close()
    end
end
