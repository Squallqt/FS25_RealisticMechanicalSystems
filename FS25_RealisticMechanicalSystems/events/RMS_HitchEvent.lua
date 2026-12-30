-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying the couplings of an implement: the whole state from the server, one coupling from a player
RMS_HitchEvent = {}
local RMS_HitchEvent_mt = Class(RMS_HitchEvent, Event)

InitEventClass(RMS_HitchEvent, "RMS_HitchEvent")

---Create instance of Event class
-- @return table self instance of class event
function RMS_HitchEvent.emptyNew()
    return Event.new(RMS_HitchEvent_mt)
end

---Create new instance of event
-- @param table vehicle implement
-- @param table plugged true for each plugged family, by family
-- @param integer? gesture family a player moved by hand
-- @return table self instance of event
function RMS_HitchEvent.new(vehicle, plugged, gesture)
    local self = RMS_HitchEvent.emptyNew()
    self.vehicle = vehicle
    self.plugged = plugged
    self.gesture = gesture or 0
    return self
end

---Create new instance of the event a player asks one coupling with
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true to plug it
-- @return table self instance of event
function RMS_HitchEvent.newRequest(vehicle, family, isPlugged)
    local self = RMS_HitchEvent.emptyNew()
    self.vehicle = vehicle
    self.family = family
    self.isPlugged = isPlugged
    return self
end

---
function RMS_HitchEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    if connection:getIsServer() then
        streamWriteUIntN(streamId, self.family, 3)
        streamWriteBool(streamId, self.isPlugged)
    else
        RMS_Hitch.writeState(streamId, self.plugged)
        streamWriteUIntN(streamId, self.gesture, 3)
    end
end

---
function RMS_HitchEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    if connection:getIsServer() then
        self.plugged = RMS_Hitch.readState(streamId)
        self.gesture = streamReadUIntN(streamId, 3)
    else
        self.family = streamReadUIntN(streamId, 3)
        self.isPlugged = streamReadBool(streamId)
    end
    self:run(connection)
end

---
function RMS_HitchEvent:run(connection)
    local vehicle = self.vehicle
    if vehicle == nil or not vehicle:getIsSynchronized() then
        return
    end
    if connection:getIsServer() then
        RMS_Hitch.applyState(vehicle, self.plugged, self.gesture)
    else
        RMS_Hitch.requestPlugged(vehicle, self.family, self.isPlugged)
    end
end

---Plugs or unplugs a coupling on the server, or asks the server for it
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true to plug it
function RMS_HitchEvent.send(vehicle, family, isPlugged)
    if g_server ~= nil then
        RMS_Hitch.requestPlugged(vehicle, family, isPlugged)
    else
        g_client:getServerConnection():sendEvent(RMS_HitchEvent.newRequest(vehicle, family, isPlugged))
    end
end
