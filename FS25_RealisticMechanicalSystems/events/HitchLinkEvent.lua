-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying a hose that links two machines of a hitch: where the server has it, what a player asks of it
RMS_HitchLinkEvent = {}
local RMS_HitchLinkEvent_mt = Class(RMS_HitchLinkEvent, Event)

InitEventClass(RMS_HitchLinkEvent, "RMS_HitchLinkEvent")

---Create instance of Event class
-- @return table self instance of class event
function RMS_HitchLinkEvent.emptyNew()
    return Event.new(RMS_HitchLinkEvent_mt)
end

---Create new instance of the event the server sets a hose with
-- @param table vehicle vehicle the hose belongs to
-- @param integer index index of the hose among those of its own of the vehicle
-- @param boolean isJoined true once plugged
-- @param integer holderId user id of the player who carries it, 0 for none
-- @param boolean isGesture true for a hose a player has just plugged or unplugged by hand
-- @return table self instance of event
function RMS_HitchLinkEvent.new(vehicle, index, isJoined, holderId, isGesture)
    local self = RMS_HitchLinkEvent.emptyNew()
    self.vehicle = vehicle
    self.index = index
    self.isJoined = isJoined
    self.holderId = holderId
    self.isGesture = isGesture
    return self
end

---Create new instance of the event a player asks for a hose with
-- @param table vehicle vehicle the hose belongs to
-- @param integer index index of the hose among those of its own of the vehicle
-- @param integer action one of RMS_Hitch.ACTION
-- @return table self instance of event
function RMS_HitchLinkEvent.newRequest(vehicle, index, action)
    local self = RMS_HitchLinkEvent.emptyNew()
    self.vehicle = vehicle
    self.index = index
    self.action = action
    return self
end

---
function RMS_HitchLinkEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteUInt8(streamId, self.index)
    if connection:getIsServer() then
        streamWriteUIntN(streamId, self.action, 3)
    else
        streamWriteBool(streamId, self.isJoined)
        streamWriteBool(streamId, self.isGesture)
        if streamWriteBool(streamId, self.holderId ~= 0) then
            User.streamWriteUserId(streamId, self.holderId)
        end
    end
end

---
function RMS_HitchLinkEvent:readStream(streamId, connection)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.index = streamReadUInt8(streamId)
    if connection:getIsServer() then
        self.isJoined = streamReadBool(streamId)
        self.isGesture = streamReadBool(streamId)
        self.holderId = streamReadBool(streamId) and User.streamReadUserId(streamId) or 0
    else
        self.action = streamReadUIntN(streamId, 3)
    end
    self:run(connection)
end

---
function RMS_HitchLinkEvent:run(connection)
    local vehicle = self.vehicle
    if vehicle == nil or not vehicle:getIsSynchronized() then
        return
    end
    if connection:getIsServer() then
        RMS_HitchLink.set(vehicle, self.index, self.isJoined, self.holderId, self.isGesture)
    else
        local player = g_currentMission.playerSystem:getPlayerByConnection(connection)
        if player ~= nil then
            RMS_HitchLink.request(vehicle, player, self.index, self.action)
        end
    end
end

---Takes, stows, plugs or unplugs a hose on the server, or asks the server for it
-- @param table vehicle vehicle the hose belongs to
-- @param integer index index of the hose among those of its own of the vehicle
-- @param integer action one of RMS_Hitch.ACTION
function RMS_HitchLinkEvent.sendRequest(vehicle, index, action)
    if g_server ~= nil then
        RMS_HitchLink.request(vehicle, g_localPlayer, index, action)
    else
        g_client:getServerConnection():sendEvent(RMS_HitchLinkEvent.newRequest(vehicle, index, action))
    end
end
