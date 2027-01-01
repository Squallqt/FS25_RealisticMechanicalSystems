-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying the answer of the server to a stock check, or the refusal of a service
RMS_ServiceResultEvent = {}
local RMS_ServiceResultEvent_mt = Class(RMS_ServiceResultEvent, Event)

InitEventClass(RMS_ServiceResultEvent, "RMS_ServiceResultEvent")

---Create instance of Event class
-- @return table self instance of class event
function RMS_ServiceResultEvent.emptyNew()
    return Event.new(RMS_ServiceResultEvent_mt)
end

---Create new instance of event
-- @param string? result RMS_FluidWorkshop.RESULT of a refused service
-- @param integer? stockRequestId id of the stock check answered
-- @param table? shortages liters missing by circuit, for a stock check
-- @param table? requirements fluid requirements of the order the shortages were counted on, for a stock check
-- @return table self instance of event
function RMS_ServiceResultEvent.new(result, stockRequestId, shortages, requirements)
    local self = RMS_ServiceResultEvent.emptyNew()
    self.result = result
    self.stockRequestId = stockRequestId
    self.shortages = shortages
    self.requirements = requirements
    return self
end

---
function RMS_ServiceResultEvent:writeStream(streamId, connection)
    if streamWriteBool(streamId, self.stockRequestId ~= nil) then
        streamWriteUInt32(streamId, self.stockRequestId)
        for _, circuit in ipairs(RMS_Fluids.CIRCUIT_ORDER) do
            local liters = self.shortages[circuit]
            if streamWriteBool(streamId, liters ~= nil) then
                streamWriteFloat32(streamId, liters)
            end
        end
        streamWriteUInt8(streamId, #self.requirements)
        for _, requirement in ipairs(self.requirements) do
            streamWriteString(streamId, requirement.circuit)
            streamWriteString(streamId, requirement.mode)
            streamWriteFloat32(streamId, requirement.liters)
            streamWriteUInt8(streamId, #requirement.listedFaults)
            for _, faultId in ipairs(requirement.listedFaults) do
                streamWriteString(streamId, faultId)
            end
        end
    else
        streamWriteString(streamId, self.result or RMS_FluidWorkshop.RESULT.INVALID)
    end
end

---
function RMS_ServiceResultEvent:readStream(streamId, connection)
    if streamReadBool(streamId) then
        self.stockRequestId = streamReadUInt32(streamId)
        self.shortages = {}
        for _, circuit in ipairs(RMS_Fluids.CIRCUIT_ORDER) do
            if streamReadBool(streamId) then
                self.shortages[circuit] = streamReadFloat32(streamId)
            end
        end
        self.requirements = {}
        for index = 1, streamReadUInt8(streamId) do
            local requirement = { circuit = streamReadString(streamId), mode = streamReadString(streamId),
                liters = streamReadFloat32(streamId), listedFaults = {} }
            for faultIndex = 1, streamReadUInt8(streamId) do
                requirement.listedFaults[faultIndex] = streamReadString(streamId)
            end
            self.requirements[index] = requirement
        end
    else
        self.result = streamReadString(streamId)
    end
    self:run(connection)
end

---
function RMS_ServiceResultEvent:run(connection)
    if self.stockRequestId ~= nil then
        local dialog = RMS_WorkshopWindow.INSTANCE
        if dialog ~= nil then
            dialog:onStockQuote(self.stockRequestId, self.shortages, self.requirements)
        end
    else
        RMS_FluidWorkshop.showResult(self.result)
    end
end
