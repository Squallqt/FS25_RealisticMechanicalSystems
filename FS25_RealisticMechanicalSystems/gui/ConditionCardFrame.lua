-- Copyright © 2026 Squallqt. All rights reserved.

---Condition card: the last report, system by system, and its age
RMS_ConditionCardFrame = {}

local RMS_ConditionCardFrame_mt = Class(RMS_ConditionCardFrame, FrameElement)

local LIST_HEIGHT = 175
local LIST_FULL_HEIGHT = 200

---Creates the card
-- @return table self instance of the card
function RMS_ConditionCardFrame.new()
    return FrameElement.new(nil, RMS_ConditionCardFrame_mt)
end

---Wires the callbacks and the condition list of a placed card
function RMS_ConditionCardFrame:initialize()
    -- a card cloned with its page still calls the card it was copied from
    self:setTarget(self, self:getRootElement().target)
    self.stateList:setDataSource(self)
    self.stateList:setDelegate(self)
    self.listParts = { self.systemsLayout, self.stateList, self.stateSliderBox, self.stateSlider }
    for _, element in ipairs(self.listParts) do
        element.rmsBaseHeight = element.size[2]
    end
end

---Keeps the vehicle the card reads, its systems folded when it changes
-- @param table vehicle vehicle
function RMS_ConditionCardFrame:setVehicle(vehicle)
    if vehicle ~= self.vehicle then
        self.openSystem = nil
    end
    self.vehicle = vehicle
end

---Writes the ring, the systems and the age of the reference report
function RMS_ConditionCardFrame:refresh()
    local vehicle = self.vehicle
    local reading = RMS_Utils.getInspectionReading(vehicle)
    self.reading = reading
    self.valueText:setText(reading.conditionLabel)
    self.valueText:setTextColor(unpack(reading.conditionTint))
    self.outdatedText:setVisible(reading.isOutdated)
    self.valueStack:invalidateLayout()

    local report = RealisticMechanicalSystems.getReferenceReport(vehicle)
    self.systemsLayout:setVisible(report ~= nil)
    self.systemsEmptyText:setVisible(report == nil)
    local footText = ""
    self.stateRows = {}
    if report ~= nil then
        self.stateRows, footText = RMS_Utils.getConditionRows(vehicle, report, report.stateThen.systems,
            RealisticMechanicalSystems.getIsFullReport(report), reading.isOutdated, self.openSystem)
    end
    self.footText:setText(footText)
    self.footRule:setVisible(footText ~= "")
    local grown = footText == "" and (LIST_FULL_HEIGHT - LIST_HEIGHT) / LIST_HEIGHT * self.stateList.rmsBaseHeight or 0
    for _, element in ipairs(self.listParts) do
        element:setSize(nil, element.rmsBaseHeight + grown)
    end
    RMS_Utils.reloadListTemplates(self.stateList)

    self.lastCheckValue:setText(reading.ageText)
    self.lastCheckValue:setTextColor(unpack(reading.isOutdated and RMS_Breakdowns.COLORS.WARNING or RMS_Utils.COLOR.TEXT_DIM))
    RMS_Utils.fitValuePills(self)
end

---Draws the condition ring, greyed out with a report out of date
function RMS_ConditionCardFrame:onDrawRing()
    RMS_ProgressRing.renderInArea(self.ringArea, self.reading.conditionRatio, self.reading.isOutdated and RMS_Utils.COLOR.TEXT_DIM or nil)
end

---
function RMS_ConditionCardFrame:getNumberOfItemsInSection()
    return #self.stateRows
end

---
function RMS_ConditionCardFrame:getCellTypeForItemInSection(_list, _section, index)
    local row = self.stateRows[index]
    return row ~= nil and row.kind or "system"
end

---
function RMS_ConditionCardFrame:populateCellForItemInSection(_list, _section, index, cell)
    RMS_Utils.populateConditionCell(cell, self.stateRows[index])
end

---Unfolds a system on its parts, or folds it back
-- @param table _list condition list
-- @param integer _section section
-- @param integer index row clicked
function RMS_ConditionCardFrame:onClickStateRow(_list, _section, index)
    local row = self.stateRows[index]
    if row.kind ~= "system" or not row.canOpen then
        return
    end
    self.openSystem = not row.isOpen and row.systemId or nil
    self:refresh()
    for rowIndex, stateRow in ipairs(self.stateRows) do
        if stateRow.kind == "system" and stateRow.systemId == row.systemId then
            self.stateList:setSelectedItem(1, rowIndex, false, true)
        end
    end
end
