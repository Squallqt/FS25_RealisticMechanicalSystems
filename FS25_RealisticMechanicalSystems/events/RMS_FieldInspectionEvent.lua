-- Copyright © 2026 Squallqt. All rights reserved.

---Event telling which player inspects a vehicle on foot, the server for a machine, every player for the sound of a tool
RMS_FieldInspectionEvent = {}
local RMS_FieldInspectionEvent_mt = Class(RMS_FieldInspectionEvent, Event)

InitEventClass(RMS_FieldInspectionEvent, "RMS_FieldInspectionEvent")

---Create instance of Event class
-- @return table self instance of class event
function RMS_FieldInspectionEvent.emptyNew()
    return Event.new(RMS_FieldInspectionEvent_mt)
end

---Create new instance of event
-- @param table vehicle vehicle
-- @param boolean isActive true while the player inspects it
-- @return table self instance of event
function RMS_FieldInspectionEvent.new(vehicle, isActive)
    local self = RMS_FieldInspectionEvent.emptyNew()
    self.vehicle = vehicle
    self.isActive = isActive
    return self
end

---
function RMS_FieldInspectionEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteBool(streamId, self.isActive)
end

---
function RMS_FieldInspectionEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.isActive = streamReadBool(streamId)
    self:run(connection)
end

---
function RMS_FieldInspectionEvent:run(connection)
    local vehicle = self.vehicle
    if vehicle == nil or not vehicle:getIsSynchronized() then
        return
    end

    if vehicle.spec_RealisticMechanicalSystems == nil then
        RMS_ToolCheckSound.setChecking(vehicle, self.isActive)
        if not connection:getIsServer() then
            g_server:broadcastEvent(self, false, connection)
        end
        return
    end

    local player = g_currentMission.connectionsToPlayer[connection]
    if player ~= nil then
        vehicle:setFieldInspectionPlayerActive(player, self.isActive)
    end
end

---Sends the inspection state through the server
-- @param table vehicle vehicle
-- @param boolean isActive true while the player inspects it
function RMS_FieldInspectionEvent.send(vehicle, isActive)
    local isTool = vehicle.spec_RealisticMechanicalSystems == nil
    if isTool then
        RMS_ToolCheckSound.setChecking(vehicle, isActive)
    end
    if g_server == nil then
        g_client:getServerConnection():sendEvent(RMS_FieldInspectionEvent.new(vehicle, isActive))
    elseif isTool then
        g_server:broadcastEvent(RMS_FieldInspectionEvent.new(vehicle, isActive))
    else
        vehicle:setFieldInspectionPlayerActive(g_localPlayer, isActive)
    end
end
