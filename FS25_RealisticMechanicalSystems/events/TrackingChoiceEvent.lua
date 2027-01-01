-- Copyright © 2026 Squallqt. All rights reserved.

---Event asking for and sharing whether a player left a vehicle out of RMS
RMS_TrackingChoiceEvent = {}
local RMS_TrackingChoiceEvent_mt = Class(RMS_TrackingChoiceEvent, Event)

InitEventClass(RMS_TrackingChoiceEvent, "RMS_TrackingChoiceEvent")


---Create instance of Event class
-- @return table self instance of class event
function RMS_TrackingChoiceEvent.emptyNew()
    return Event.new(RMS_TrackingChoiceEvent_mt)
end


---Create new instance of event
-- @param table vehicle vehicle
-- @param boolean playerExclusion true to leave the vehicle out
-- @return table self instance of event
function RMS_TrackingChoiceEvent.new(vehicle, playerExclusion)
    local self = RMS_TrackingChoiceEvent.emptyNew()
    self.vehicle = vehicle
    self.playerExclusion = playerExclusion
    return self
end


---
function RMS_TrackingChoiceEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteBool(streamId, self.playerExclusion)
end


---
function RMS_TrackingChoiceEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.playerExclusion = streamReadBool(streamId)
    self:run(connection)
end


---
function RMS_TrackingChoiceEvent:run(connection)
    local vehicle = self.vehicle
    if vehicle == nil or not vehicle:getIsSynchronized() then
        return
    end

    if connection:getIsServer() then
        vehicle:setRMSUserExcluded(self.playerExclusion)
    elseif RealisticMechanicalSystems.getCanSetUserExclusion(vehicle, self.playerExclusion, connection) then
        vehicle:setRMSUserExcluded(self.playerExclusion)
    end
end


---Broadcast the exclusion flag from the server to the clients of the vehicle
-- @param table vehicle vehicle
-- @param boolean playerExclusion true when the vehicle is left out
function RMS_TrackingChoiceEvent.sendToClients(vehicle, playerExclusion)
    g_server:broadcastEvent(RMS_TrackingChoiceEvent.new(vehicle, playerExclusion), nil, nil, vehicle)
end


---Asks for a new exclusion flag, through the server
-- @param table vehicle vehicle
-- @param boolean playerExclusion true to leave the vehicle out
function RMS_TrackingChoiceEvent.request(vehicle, playerExclusion)
    if g_server ~= nil then
        vehicle:setRMSUserExcluded(playerExclusion)
    else
        g_client:getServerConnection():sendEvent(RMS_TrackingChoiceEvent.new(vehicle, playerExclusion))
    end
end
