-- Copyright © 2026 Squallqt. All rights reserved.

---Event asking the server to check the workshop stock or to start a service
RMS_ServiceRequestEvent = {}
local RMS_ServiceRequestEvent_mt = Class(RMS_ServiceRequestEvent, Event)
local networkUtil = NetworkUtil

InitEventClass(RMS_ServiceRequestEvent, "RMS_ServiceRequestEvent")


---Create instance of Event class
-- @return table self instance of class event
function RMS_ServiceRequestEvent.emptyNew()
    return Event.new(RMS_ServiceRequestEvent_mt)
end


---Create new instance of event
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string workshopKind workshop the service is ordered from
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param table? sellingPoint selling point of the workshop
-- @param integer? stockRequestId id of a stock check, nil to start the service
-- @return table self instance of event
function RMS_ServiceRequestEvent.new(vehicle, serviceKind, workshopKind, firstChoice, secondChoice, sellingPoint, stockRequestId)
    local self = RMS_ServiceRequestEvent.emptyNew()
    self.vehicle = vehicle
    self.serviceKind = serviceKind
    self.workshopKind = workshopKind
    self.firstChoice = firstChoice
    self.secondChoice = secondChoice
    self.workshopObject = sellingPoint ~= nil and RMS_FluidWorkshop.getSellingPointObject(sellingPoint) or nil
    self.stockRequestId = stockRequestId
    return self
end


---
function RMS_ServiceRequestEvent:writeStream(streamId, connection)
    networkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteString(streamId, self.serviceKind)
    streamWriteString(streamId, self.workshopKind)
    streamWriteString(streamId, self.firstChoice or "")
    streamWriteString(streamId, self.secondChoice or "")
    if streamWriteBool(streamId, self.workshopObject ~= nil) then
        networkUtil.writeNodeObject(streamId, self.workshopObject)
    end
    if streamWriteBool(streamId, self.stockRequestId ~= nil) then
        streamWriteUInt32(streamId, self.stockRequestId)
    end
end


---
function RMS_ServiceRequestEvent:readStream(streamId, connection)
    self.vehicle = networkUtil.readNodeObject(streamId)
    self.serviceKind = streamReadString(streamId)
    self.workshopKind = streamReadString(streamId)
    self.firstChoice = streamReadString(streamId)
    self.secondChoice = streamReadString(streamId)
    if streamReadBool(streamId) then
        self.workshopObject = networkUtil.readNodeObject(streamId)
    end
    if streamReadBool(streamId) then
        self.stockRequestId = streamReadUInt32(streamId)
    end

    -- Empty strings represent absent options
    if self.firstChoice == "" then self.firstChoice = nil end
    if self.secondChoice == "" then self.secondChoice = nil end

    self:run(connection)
end


---
function RMS_ServiceRequestEvent:run(connection)
    if self.vehicle ~= nil and self.vehicle:getIsSynchronized() then
        local userId = g_currentMission.userManager:getUserIdByConnection(connection)
        local farm = g_farmManager:getFarmByUserId(userId)
        if farm == nil or farm.farmId ~= self.vehicle:getOwnerFarmId() then
            return
        end

        local sellingPoint = self.workshopObject ~= nil and RMS_FluidWorkshop.getObjectSellingPoint(self.workshopObject) or nil
        if self.stockRequestId ~= nil then
            local requirements = RMS_FluidWorkshop.getTransactionRequirements(self.vehicle,
                self.serviceKind, self.workshopKind, self.firstChoice, self.secondChoice)
            local shortages = RMS_FluidWorkshop.getStockShortages(self.vehicle, sellingPoint, self.workshopKind,
                { { serviceKind = self.serviceKind, requirements = requirements } })
            connection:sendEvent(RMS_ServiceResultEvent.new(nil, self.stockRequestId, shortages, requirements))
            return
        end

        if self.vehicle.spec_RealisticMechanicalSystems.currentState ~= RealisticMechanicalSystems.STATUS.READY
            or not RMS_Main:getIsWorkshopOpen(self.workshopKind) then
            return
        end

        local started, result = RMS_FluidWorkshop.tryStartService(
            self.vehicle,
            sellingPoint,
            self.serviceKind,
            self.workshopKind,
            self.firstChoice,
            self.secondChoice,
            farm.farmId
        )
        if started then
            RMS_WorkshopStatusEvent.send(self.vehicle)
        else
            connection:sendEvent(RMS_ServiceResultEvent.new(result))
        end
    end
end


---Sends a stock check or a service request to the server
-- @param table vehicle vehicle
-- @param string serviceKind RealisticMechanicalSystems.STATUS of the service
-- @param string workshopKind workshop the service is ordered from
-- @param string? firstChoice first option of the service
-- @param string? secondChoice second option of the service
-- @param table? sellingPoint selling point of the workshop
-- @param integer? stockRequestId id of a stock check, nil to start the service
function RMS_ServiceRequestEvent.send(vehicle, serviceKind, workshopKind, firstChoice, secondChoice, sellingPoint, stockRequestId)
    g_client:getServerConnection():sendEvent(RMS_ServiceRequestEvent.new(vehicle, serviceKind, workshopKind,
        firstChoice, secondChoice, sellingPoint, stockRequestId))
end
