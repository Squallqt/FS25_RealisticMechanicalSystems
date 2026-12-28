-- Copyright © 2026 Squallqt. All rights reserved.

---Event ordering a job on the tyres or tracks of a trailer or an implement
RMS_TyreFitEvent = {}
local RMS_TyreFitEvent_mt = Class(RMS_TyreFitEvent, Event)

InitEventClass(RMS_TyreFitEvent, "RMS_TyreFitEvent")

---Create instance of Event class
-- @return table self instance of class event
function RMS_TyreFitEvent.emptyNew()
    return Event.new(RMS_TyreFitEvent_mt)
end

---Create new instance of event
-- @param table vehicle trailer or implement
-- @param string choice choice of RMS_TyreWorkshop.getChoices
-- @param string workshopKind workshop
-- @param string job RMS_TyreWorkshop.JOB
-- @return table self instance of event
function RMS_TyreFitEvent.new(vehicle, choice, workshopKind, job)
    local self = RMS_TyreFitEvent.emptyNew()
    self.vehicle = vehicle
    self.choice = choice
    self.workshopKind = workshopKind
    self.job = job
    return self
end

---
function RMS_TyreFitEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteString(streamId, self.choice)
    streamWriteString(streamId, self.workshopKind)
    streamWriteString(streamId, self.job)
end

---
function RMS_TyreFitEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.choice = streamReadString(streamId)
    self.workshopKind = streamReadString(streamId)
    self.job = streamReadString(streamId)
    self:run(connection)
end

---
function RMS_TyreFitEvent:run(connection)
    if self.vehicle == nil or not self.vehicle:getIsSynchronized() then
        return
    end
    local farm = g_farmManager:getFarmByUserId(g_currentMission.userManager:getUserIdByConnection(connection))
    if farm ~= nil and farm.farmId == self.vehicle:getOwnerFarmId() then
        RMS_TyreWorkshop.refit(self.vehicle, self.choice, self.workshopKind, self.job)
    end
end

---Orders a job on tyres or tracks, through the server
-- @param table vehicle trailer or implement
-- @param string choice choice of RMS_TyreWorkshop.getChoices
-- @param string workshopKind workshop
-- @param string job RMS_TyreWorkshop.JOB
function RMS_TyreFitEvent.request(vehicle, choice, workshopKind, job)
    if g_server ~= nil then
        RMS_TyreWorkshop.refit(vehicle, choice, workshopKind, job)
    else
        g_client:getServerConnection():sendEvent(RMS_TyreFitEvent.new(vehicle, choice, workshopKind, job))
    end
end
