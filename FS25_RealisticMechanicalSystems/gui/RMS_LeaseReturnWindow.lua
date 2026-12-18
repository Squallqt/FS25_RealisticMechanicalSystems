-- Copyright © 2026 Squallqt. All rights reserved.

---Dialog confirming the return of a leased machine, with its cost
RMS_LeaseReturnWindow = {}

local RMS_LeaseReturnWindow_mt = Class(RMS_LeaseReturnWindow, YesNoDialog)

---Formats an amount of money with its sign
-- @param float amount amount of money
-- @return string text formatted amount
local function formatAmount(amount)
    local text = g_i18n:formatMoney(math.abs(amount), 0, true, false)
    if amount == 0 then
        return text
    end
    return (amount > 0 and "+" or "-") .. text
end

---Colours an amount: credited, charged or none
-- @param table element text element of the amount
-- @param float amount amount of money
local function setAmountColor(element, amount)
    local COLOR = RMS_Utils.COLOR
    element:setTextColor(unpack(amount > 0 and COLOR.HIGHLIGHT or amount < 0 and COLOR.ALERT or COLOR.TEXT_DIM))
end

---Creates the dialog
-- @return table self instance of the dialog
function RMS_LeaseReturnWindow.new()
    return YesNoDialog.new(nil, RMS_LeaseReturnWindow_mt)
end

---
function RMS_LeaseReturnWindow:onCreate()
    RMS_LeaseReturnWindow:superClass().onCreate(self)
    self.returnList:setDataSource(self)
    self.returnList:setDelegate(self)
end

---Asks to confirm the return
-- @param table vehicle leased vehicle
-- @param function callback called with the answer
-- @param table? target target of the callback
-- @param any args argument passed to the callback
function RMS_LeaseReturnWindow.show(vehicle, callback, target, args)
    local self = RMS_LeaseReturnWindow.INSTANCE
    self:setVehicle(vehicle)
    self:setCallback(callback, target, args)
    g_gui:showDialog("RMS_LeaseReturnWindow")
end

---Writes the machine and the cost of its return, line by line
-- @param table vehicle leased vehicle
function RMS_LeaseReturnWindow:setVehicle(vehicle)
    self.returnedMachineImage:setImageFilename(vehicle:getImageFilename())
    self.returnedMachineName:setText(vehicle:getFullName())
    self.headerTextLayout:setSize(math.max(self.dialogTitleElement.size[1], self.returnedMachineName.size[1]), nil)
    self.headerTextLayout:invalidateLayout()
    self.headerLayout:invalidateLayout()

    local breakdown = RMS_Leasing.getReturnBill(vehicle)
    self.returnLines = {}
    for _, row in ipairs(breakdown.rows) do
        table.insert(self.returnLines, { label = g_i18n:getText(row.label), amount = MathUtil.round(row.value) })
    end
    local total = MathUtil.round(breakdown.display.total)
    RMS_Utils.fitValuePill(self.totalAmountPill, self.returnTotal, nil, formatAmount(total))
    setAmountColor(self.returnTotal, total)
    self.returnList:reloadData()
end

---
function RMS_LeaseReturnWindow:getNumberOfItemsInSection()
    return #self.returnLines
end

---
function RMS_LeaseReturnWindow:populateCellForItemInSection(_list, _section, index, cell)
    local row = self.returnLines[index]
    local value = cell:getAttribute("returnAmount")
    RMS_Utils.fitRowValue(cell:getAttribute("returnLabel"), cell:getAttribute("costValuePill"), value, row.label, formatAmount(row.amount))
    setAmountColor(value, row.amount)
end
