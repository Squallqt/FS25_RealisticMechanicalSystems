-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying where a player sends the hitch of an implement, or that he stops it on its way, which the game keeps on his own machine
RMS_HitchHeightEvent = {}
local RMS_HitchHeightEvent_mt = Class(RMS_HitchHeightEvent, Event)

InitEventClass(RMS_HitchHeightEvent, "RMS_HitchHeightEvent")

---Create instance of Event class
-- @return table self instance of class event
function RMS_HitchHeightEvent.emptyNew()
    return Event.new(RMS_HitchHeightEvent_mt)
end

---Create new instance of event
-- @param table vehicle implement
-- @param integer move one of RMS_Hitch.HEIGHT
-- @return table self instance of event
function RMS_HitchHeightEvent.new(vehicle, move)
    local self = RMS_HitchHeightEvent.emptyNew()
    self.vehicle = vehicle
    self.height = move
    return self
end

---
function RMS_HitchHeightEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteUIntN(streamId, self.height, 2)
end

---
function RMS_HitchHeightEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.height = streamReadUIntN(streamId, 2)
    self:run(connection)
end

---
function RMS_HitchHeightEvent:run(connection)
    local vehicle = self.vehicle
    if vehicle == nil or not vehicle:getIsSynchronized() or not RMS_Hitch.setHeightTarget(vehicle, self.height) then
        return
    end
    if not connection:getIsServer() then
        g_server:broadcastEvent(RMS_HitchHeightEvent.new(vehicle, self.height), nil, connection, vehicle)
    end
end

---Tells the other machines where a player sent the hitch of an implement
-- @param table vehicle implement
-- @param integer move one of RMS_Hitch.HEIGHT
function RMS_HitchHeightEvent.send(vehicle, move)
    if g_server ~= nil then
        g_server:broadcastEvent(RMS_HitchHeightEvent.new(vehicle, move), nil, nil, vehicle)
    else
        g_client:getServerConnection():sendEvent(RMS_HitchHeightEvent.new(vehicle, move))
    end
end
