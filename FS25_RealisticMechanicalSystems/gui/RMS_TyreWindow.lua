-- Copyright © 2026 Squallqt. All rights reserved.

---Dialog that replaces the tyres and tracks of a trailer or an implement at a workshop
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
    self.tyreCards = RMS_Utils.cloneTemplate(self.tyreCardTemplate, RMS_TyrePanel.MAX_CARDS)
    for _, card in ipairs(self.tyreCards) do
        RMS_Utils.mirrorSelectionToChildren(card)
    end
    RMS_Utils.insetCardBackground(self.tyreAllButton)
    RMS_Utils.mirrorSelectionToChildren(self.tyreAllButton)
    self.quoteList:setDataSource(self)
    self.quoteList:setDelegate(self)
end

---Opens the dialog on a trailer or an implement
-- @param table vehicle trailer or implement
-- @param string workshopKind workshop that replaces its tyres
function RMS_TyreWindow.show(vehicle, workshopKind)
    local self = RMS_TyreWindow.INSTANCE
    self.vehicle, self.workshopKind = vehicle, workshopKind
    self.choice = RMS_TyreWorkshop.getDefaultChoice(vehicle)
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

---Writes the vehicle, the axles to refit and their quote
function RMS_TyreWindow:writeScreen()
    self.dialogTitleElement:setText(RMS_TyreWorkshop.getTitle(self.vehicle))
    self.identityElement:setText(self.vehicle:getFullName())
    self.headerTextLayout:setSize(math.max(self.dialogTitleElement.size[1], self.identityElement.size[1]), nil)
    self.headerTextLayout:invalidateLayout()
    self.headerLayout:invalidateLayout()
    self:writeOrder()
end

---Writes the axles to refit and their quote
function RMS_TyreWindow:writeOrder()
    local vehicle, workshopKind = self.vehicle, self.workshopKind
    RMS_TyrePanel.writeOrder(self, vehicle, self.choice, function(choice)
        return RMS_TyreWorkshop.getRefitPrice(vehicle, choice, workshopKind)
    end)
    local groups = {}
    local callOut = RealisticMechanicalSystems.getCallOutPrice(workshopKind)
    local price = callOut
    for _, line in ipairs(RMS_TyreWorkshop.getPriceLines(vehicle, self.choice, workshopKind)) do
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
    self.startButton:setDisabled(isTooDear)
    self.refitButton:setDisabled(isTooDear)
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

---Draws the vehicle from above, the axles to refit lit
-- @param table element element of the vehicle
function RMS_TyreWindow:onDrawTyreVehicle(element)
    RMS_TyrePanel.drawOrderVehicle(element, self.tyreView, self.choice)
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

---Orders the new tyres and tracks
function RMS_TyreWindow:onClickStart()
    RMS_TyreFitEvent.request(self.vehicle, self.choice, self.workshopKind)
    self:close()
end

---
function RMS_TyreWindow:onClickBack()
    self:close()
end
