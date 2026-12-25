-- Copyright © 2026 Squallqt. All rights reserved.

---Dialog of the work a workshop does on the tyres and tracks of a trailer or an implement
RMS_TyreWindow = {}

local RMS_TyreWindow_mt = Class(RMS_TyreWindow, MessageDialog)

local QUOTE_WIDTH, QUOTE_LIST = 372, 296 -- px

---Creates the dialog
-- @return table self instance of the dialog
function RMS_TyreWindow.new()
    return MessageDialog.new(nil, RMS_TyreWindow_mt)
end

---
function RMS_TyreWindow:onCreate()
    RMS_TyreWindow:superClass().onCreate(self)
    self.quoteUnitX = self.quoteList.size[1] / QUOTE_WIDTH
    RMS_TyrePanel.buildCards(self)
    self.quoteList:setDataSource(self)
    self.quoteList:setDelegate(self)
end

---Opens the dialog on a trailer or an implement
-- @param table vehicle trailer or implement
-- @param string workshopKind workshop that works on its tyres
function RMS_TyreWindow.show(vehicle, workshopKind)
    local self = RMS_TyreWindow.INSTANCE
    self.vehicle, self.workshopKind = vehicle, workshopKind
    self.choice = RMS_TyreWorkshop.getDefaultChoice(vehicle)
    self.job = RMS_TyreWorkshop.getDefaultJob(vehicle, self.choice)
    self.quoteLines = {}
    self:writeScreen()
    g_gui:showDialog("RMS_TyreWindow")
end

---
function RMS_TyreWindow:onOpen()
    RMS_TyreWindow:superClass().onOpen(self)
    g_messageCenter:subscribe(MessageType.RMS_VEHICLE_RESALE_CHANGED, self.onTyresChanged, self)
    g_messageCenter:subscribe(MessageType.MONEY_CHANGED, self.writeScreen, self)
end

---
function RMS_TyreWindow:onClose()
    g_messageCenter:unsubscribeAll(self)
    RMS_TyreWindow:superClass().onClose(self)
end

---Writes the screen again once its vehicle has new tyres
-- @param table vehicle vehicle
function RMS_TyreWindow:onTyresChanged(vehicle)
    if vehicle == self.vehicle then
        self:writeScreen()
    end
end

---Writes the vehicle, its axles, the job done on them and their quote
function RMS_TyreWindow:writeScreen()
    self.dialogTitleElement:setText(RMS_TyreWorkshop.getTitle(self.vehicle))
    self.identityElement:setText(self.vehicle:getFullName())
    self.headerTextLayout:setSize(math.max(self.dialogTitleElement.size[1], self.identityElement.size[1]), nil)
    self.headerTextLayout:invalidateLayout()
    self.headerLayout:invalidateLayout()
    self:writeOrder()
end

---Writes the axles, the job done on them and their quote
function RMS_TyreWindow:writeOrder()
    local vehicle, workshopKind, JOB = self.vehicle, self.workshopKind, RMS_TyreWorkshop.JOB
    if not RMS_TyreWorkshop.getIsJobUseful(vehicle, self.choice, self.job) then
        self.job = RMS_TyreWorkshop.getDefaultJob(vehicle, self.choice)
    end
    RMS_TyrePanel.writeOrder(self, vehicle, self.choice, self.job, function(choice, job)
        return RMS_TyreWorkshop.getRefitPrice(vehicle, choice, workshopKind, job)
    end)
    local groups = {}
    local callOut = RealisticMechanicalSystems.getCallOutPrice(workshopKind)
    local price = callOut
    for _, line in ipairs(RMS_TyreWorkshop.getPriceLines(vehicle, self.choice, workshopKind, self.job)) do
        table.insert(groups, RMS_TyreWorkshop.getQuoteGroup(line))
        price = price + line.price
    end
    if callOut > 0 then
        table.insert(groups, { label = g_i18n:getText("rms_garage_quote_call_out"), price = callOut, lines = {} })
    end
    local height
    self.quoteLines, height = RMS_FluidWorkshop.getQuoteRows(groups)
    self.quoteSliderBox:setVisible(height > QUOTE_LIST)
    RMS_Utils.reloadListTemplates(self.quoteList)

    self.totalAmount:setText(g_i18n:formatMoney(price, 0, true, false))
    local isTooDear = g_currentMission:getMoney() < price
    local isRefit = self.job == JOB.NEW or self.job == JOB.USED
    for _, button in ipairs({ self.startButton, self.refitButton }) do
        button:setText(g_i18n:getText(isRefit and "rms_tyre_refit_action" or "rms_order_start_text"))
        button:setDisabled(isTooDear)
    end
end

---
function RMS_TyreWindow:getNumberOfItemsInSection()
    return #self.quoteLines
end

---
function RMS_TyreWindow:getCellTypeForItemInSection(_list, _section, index)
    return RMS_FluidWorkshop.getQuoteCellType(self.quoteLines[index])
end

---
function RMS_TyreWindow:populateCellForItemInSection(_list, _section, index, cell)
    RMS_FluidWorkshop.populateQuoteCell(cell, self.quoteLines[index], self.quoteUnitX, QUOTE_WIDTH)
end

---
function RMS_TyreWindow:onDrawTyreVehicle(element)
    RMS_TyrePanel.drawOrderVehicle(element, self.tyreView)
end

---Draws both sides of an axle
-- @param table element element of the drawing, in its card
function RMS_TyreWindow:onDrawTyreSides(element)
    RMS_TyrePanel.drawOrderSides(element)
end

---Picks the axle of a clicked card
-- @param table button axle card clicked
function RMS_TyreWindow:onClickTyreCard(button)
    self.choice = self.tyreChoices[button.templateIndex]
    self:writeOrder()
end

---Picks every axle
function RMS_TyreWindow:onClickTyreAll()
    self.choice = RMS_TyreWorkshop.ALL
    self:writeOrder()
end

---
function RMS_TyreWindow:onClickTyreJob(button)
    self.job = self.tyreJobs[button.templateIndex]
    self:writeOrder()
end

---
function RMS_TyreWindow:onClickStart()
    RMS_TyreFitEvent.request(self.vehicle, self.choice, self.workshopKind, self.job)
    self:close()
end

---
function RMS_TyreWindow:onClickBack()
    self:close()
end
