-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying the park brake and the chocks of an implement to the players, and what a player asks of one to the server
RMS_TrailerHoldEvent = {}
local RMS_TrailerHoldEvent_mt = Class(RMS_TrailerHoldEvent, Event)

InitEventClass(RMS_TrailerHoldEvent, "RMS_TrailerHoldEvent")

---Creates an empty event, filled by readStream
-- @return table self instance of class event
function RMS_TrailerHoldEvent.emptyNew()
    return Event.new(RMS_TrailerHoldEvent_mt)
end

---Creates an event holding the state of an implement
-- @param table vehicle implement
-- @param boolean isBraked true with the park brake on
-- @param boolean isChocked true with the chocks at the wheel
-- @param integer gesture part a player set or took off by hand, 0 for none
-- @param integer pointIndex index of the point of the gesture
-- @return table self instance of event
function RMS_TrailerHoldEvent.new(vehicle, isBraked, isChocked, gesture, pointIndex)
    local self = RMS_TrailerHoldEvent.emptyNew()
    self.vehicle = vehicle
    self.isBraked = isBraked
    self.isChocked = isChocked
    self.gesture = gesture
    self.pointIndex = pointIndex
    return self
end

---Creates an event holding what a player asks for
-- @param table vehicle implement
-- @param integer part one of RMS_TrailerHold.PART
-- @param boolean isHeld true to set it
-- @param integer pointIndex index of the point he sets it at
-- @return table self instance of event
function RMS_TrailerHoldEvent.newRequest(vehicle, part, isHeld, pointIndex)
    local self = RMS_TrailerHoldEvent.emptyNew()
    self.vehicle = vehicle
    self.part = part
    self.isHeld = isHeld
    self.pointIndex = pointIndex
    return self
end

---
function RMS_TrailerHoldEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    if connection:getIsServer() then
        streamWriteUIntN(streamId, self.part, 2)
        streamWriteBool(streamId, self.isHeld)
    else
        streamWriteBool(streamId, self.isBraked)
        streamWriteBool(streamId, self.isChocked)
        streamWriteUIntN(streamId, self.gesture, 2)
    end
    streamWriteUInt8(streamId, self.pointIndex)
end

---
function RMS_TrailerHoldEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    if connection:getIsServer() then
        self.isBraked = streamReadBool(streamId)
        self.isChocked = streamReadBool(streamId)
        self.gesture = streamReadUIntN(streamId, 2)
    else
        self.part = streamReadUIntN(streamId, 2)
        self.isHeld = streamReadBool(streamId)
    end
    self.pointIndex = streamReadUInt8(streamId)
    self:run(connection)
end

---
function RMS_TrailerHoldEvent:run(connection)
    local vehicle = self.vehicle
    if vehicle == nil or not vehicle:getIsSynchronized() then
        return
    end
    if connection:getIsServer() then
        RMS_TrailerHold.applyState(vehicle, self.isBraked, self.isChocked, self.gesture, self.pointIndex)
    else
        RMS_TrailerHold.request(vehicle, self.part, self.isHeld, self.pointIndex)
    end
end

---Sets or takes off the park brake or the chocks of an implement on the server, or asks the server for it
-- @param table vehicle implement
-- @param integer part one of RMS_TrailerHold.PART
-- @param boolean isHeld true to set it
-- @param integer pointIndex index of the point he sets it at
function RMS_TrailerHoldEvent.send(vehicle, part, isHeld, pointIndex)
    if g_server ~= nil then
        RMS_TrailerHold.request(vehicle, part, isHeld, pointIndex)
    else
        g_client:getServerConnection():sendEvent(RMS_TrailerHoldEvent.newRequest(vehicle, part, isHeld, pointIndex))
    end
end
