-- Copyright © 2026 Squallqt. All rights reserved.

---Event sending the service state of a vehicle from the server to the clients
RMS_WorkshopStatusEvent = {}
local RMS_WorkshopStatusEvent_mt = Class(RMS_WorkshopStatusEvent, Event)

InitEventClass(RMS_WorkshopStatusEvent, "RMS_WorkshopStatusEvent")


---Create instance of Event class
-- @return table self instance of class event
function RMS_WorkshopStatusEvent.emptyNew()
    return Event.new(RMS_WorkshopStatusEvent_mt)
end


---Create new instance of event from the current service state of the vehicle
-- @param table vehicle vehicle
-- @param string notificationText text of the notification, none if empty
-- @param table? addedEntry log entry added with the state
-- @return table self instance of event
function RMS_WorkshopStatusEvent.new(vehicle, notificationText, addedEntry)
    local self = RMS_WorkshopStatusEvent.emptyNew()
    self.vehicle = vehicle
    self.notificationText = notificationText
    self.serializedLogEntry = addedEntry ~= nil and RMS_Utils.serializeMaintenanceLogEntry(addedEntry) or ""

    local spec = vehicle.spec_RealisticMechanicalSystems
    self.currentState = spec.currentState
    self.progressStepIndex = spec.serviceStepsDone
    self.progressTotalTime = spec.serviceWorkTime
    self.progressElapsedTime = spec.serviceWorkDone
    return self
end


---
function RMS_WorkshopStatusEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteString(streamId, self.notificationText)
    streamWriteString(streamId, self.currentState)
    streamWriteInt32(streamId, math.floor(RealisticMechanicalSystems.toFiniteNumber(self.progressStepIndex, 0, 0)))
    streamWriteFloat32(streamId, RealisticMechanicalSystems.toFiniteNumber(self.progressTotalTime, 0, 0))
    streamWriteFloat32(streamId, RealisticMechanicalSystems.toFiniteNumber(self.progressElapsedTime, 0, 0))
    streamWriteString(streamId, self.serializedLogEntry)
end


---
function RMS_WorkshopStatusEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.notificationText = streamReadString(streamId)
    self.currentState = streamReadString(streamId)
    self.progressStepIndex = streamReadInt32(streamId)
    self.progressTotalTime = streamReadFloat32(streamId)
    self.progressElapsedTime = streamReadFloat32(streamId)
    self.serializedLogEntry = streamReadString(streamId)
    self:run(connection)
end


---
function RMS_WorkshopStatusEvent:run(connection)
    if self.vehicle ~= nil and self.vehicle:getIsSynchronized() then
        local spec = self.vehicle.spec_RealisticMechanicalSystems
        local previousState = spec.currentState
        spec.currentState = self.currentState
        spec.serviceStepTime = RMS_Thermal.getWorldTimeMS()
        spec.serviceStepsDone = self.progressStepIndex
        spec.serviceWorkTime = self.progressTotalTime
        spec.serviceWorkDone = self.progressElapsedTime
        if spec.currentState == RealisticMechanicalSystems.STATUS.READY then
            RMS_Bodywork.syncPreview(self.vehicle)
        end
        if spec.currentState ~= previousState then
            g_messageCenter:publish(MessageType.RMS_VEHICLE_SERVICE_CHANGED, self.vehicle)
        end

        if self.serializedLogEntry ~= "" then
            RMS_LogEntrySyncEvent.storeEntry(self.vehicle, self.serializedLogEntry)
        end

        self.vehicle:updateFaultEffects()

        if self.notificationText ~= "" and g_currentMission:getFarmId() == self.vehicle.ownerFarmId then
            g_currentMission.hud:addSideNotification({1, 1, 1, 1}, self.notificationText)
            RMS_SoundManager.playSample(RMS_Main.samples.serviceDone2D)
        end
    end
end


---Broadcast the status change from the server to the clients of the vehicle
-- @param table vehicle vehicle
-- @param string? notificationText text of the notification
-- @param table? addedEntry log entry added with the state
function RMS_WorkshopStatusEvent.send(vehicle, notificationText, addedEntry)
    g_server:broadcastEvent(RMS_WorkshopStatusEvent.new(vehicle, notificationText or "", addedEntry), nil, nil, vehicle)
end
