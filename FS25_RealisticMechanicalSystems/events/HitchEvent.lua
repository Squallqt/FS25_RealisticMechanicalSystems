-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying the couplings of an implement: its families and couplers from the server, one coupling from a player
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
-- @param integer? gesture family whose shaft, top link or coupler a player moved by hand
-- @param table coupled true for each family whose coupler of its own is joined, by family
-- @param integer hoses one of RMS_Hitch.HOSES
-- @return table self instance of event
function RMS_HitchEvent.new(vehicle, plugged, gesture, coupled, hoses)
    local self = RMS_HitchEvent.emptyNew()
    self.vehicle = vehicle
    self.plugged = plugged
    self.gesture = gesture or 0
    self.coupled = coupled
    self.hoses = hoses
    return self
end

---Create new instance of the event a player asks one coupling with
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true to plug it
-- @param boolean isCoupler true for the coupler of its own of the family
-- @return table self instance of event
function RMS_HitchEvent.newRequest(vehicle, family, isPlugged, isCoupler)
    local self = RMS_HitchEvent.emptyNew()
    self.vehicle = vehicle
    self.family = family
    self.isPlugged = isPlugged
    self.isCoupler = isCoupler
    return self
end

---
function RMS_HitchEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    if connection:getIsServer() then
        streamWriteUIntN(streamId, self.family, 3)
        streamWriteBool(streamId, self.isPlugged)
        streamWriteBool(streamId, self.isCoupler)
    else
        RMS_Hitch.writeState(streamId, self.plugged, self.coupled)
        streamWriteUIntN(streamId, self.gesture, 3)
        streamWriteUIntN(streamId, self.hoses, 2)
    end
end

---
function RMS_HitchEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    if connection:getIsServer() then
        self.plugged, self.coupled = RMS_Hitch.readState(streamId)
        self.gesture = streamReadUIntN(streamId, 3)
        self.hoses = streamReadUIntN(streamId, 2)
    else
        self.family = streamReadUIntN(streamId, 3)
        self.isPlugged = streamReadBool(streamId)
        self.isCoupler = streamReadBool(streamId)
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
        RMS_Hitch.applyState(vehicle, self.plugged, self.gesture, self.coupled, self.hoses)
    else
        RMS_Hitch.requestPlugged(vehicle, self.family, self.isPlugged, self.isCoupler)
    end
end

---Plugs or unplugs a shaft, a top link or a coupler on the server, or asks the server for it
-- @param table vehicle implement
-- @param integer family family
-- @param boolean isPlugged true to plug it
-- @param boolean isCoupler true for the coupler of its own of the family
function RMS_HitchEvent.send(vehicle, family, isPlugged, isCoupler)
    if g_server ~= nil then
        RMS_Hitch.requestPlugged(vehicle, family, isPlugged, isCoupler)
    else
        g_client:getServerConnection():sendEvent(RMS_HitchEvent.newRequest(vehicle, family, isPlugged, isCoupler))
    end
end
