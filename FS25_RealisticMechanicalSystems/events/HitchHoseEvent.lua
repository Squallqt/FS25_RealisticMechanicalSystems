-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying a hose of an implement: where the server lays it or the one it hands on, what a player asks, why the server refuses
RMS_HitchHoseEvent = {}
local RMS_HitchHoseEvent_mt = Class(RMS_HitchHoseEvent, Event)

InitEventClass(RMS_HitchHoseEvent, "RMS_HitchHoseEvent")

local KIND = { HOSE = 0, REFUSAL = 1, RELAY = 2 }

---Create instance of Event class
-- @return table self instance of class event
function RMS_HitchHoseEvent.emptyNew()
    return Event.new(RMS_HitchHoseEvent_mt)
end

---Create new instance of the event the server lays a hose with
-- @param table vehicle implement
-- @param integer hoseIndex index of the hose among those of the implement
-- @param integer targetIndex index of the socket among those of the machine, 0 off any socket
-- @param integer holderId user id of the player who carries it, 0 for none
-- @param boolean isGesture true for a hose a player has just plugged or unplugged by hand
-- @return table self instance of event
function RMS_HitchHoseEvent.new(vehicle, hoseIndex, targetIndex, holderId, isGesture)
    local self = RMS_HitchHoseEvent.emptyNew()
    self.vehicle = vehicle
    self.hoseIndex = hoseIndex
    self.targetIndex = targetIndex
    self.holderId = holderId
    self.isGesture = isGesture
    return self
end

---Create new instance of the event a player asks for hoses with
-- @param table vehicle implement
-- @param integer action one of RMS_Hitch.ACTION
-- @param integer family family of the hoses, 0 when a single hose tells it
-- @param integer hoseIndex index of the only hose asked for, 0 for every hose of the family
-- @param integer targetIndex index of the socket a single hose is plugged into, 0 for the first one free
-- @return table self instance of event
function RMS_HitchHoseEvent.newRequest(vehicle, action, family, hoseIndex, targetIndex)
    local self = RMS_HitchHoseEvent.emptyNew()
    self.vehicle = vehicle
    self.action = action
    self.family = family
    self.hoseIndex = hoseIndex
    self.targetIndex = targetIndex
    return self
end

---Create new instance of the event the server tells with where a hose an implement hands on is laid
-- @param table vehicle implement
-- @param integer relayIndex index of the node it hands the hose on by
-- @param integer targetIndex index of the socket among those of the machine
-- @return table self instance of event
function RMS_HitchHoseEvent.newRelay(vehicle, relayIndex, targetIndex)
    local self = RMS_HitchHoseEvent.emptyNew()
    self.vehicle = vehicle
    self.relayIndex = relayIndex
    self.targetIndex = targetIndex
    return self
end

---Create new instance of the event the server refuses a gesture with
-- @param integer refusal index of the reason in RMS_Hitch.REFUSALS
-- @return table self instance of event
function RMS_HitchHoseEvent.newRefusal(refusal)
    local self = RMS_HitchHoseEvent.emptyNew()
    self.refusal = refusal
    return self
end

---
function RMS_HitchHoseEvent:writeStream(streamId, connection)
    if connection:getIsServer() then
        NetworkUtil.writeNodeObject(streamId, self.vehicle)
        streamWriteUIntN(streamId, self.action, 3)
        streamWriteUIntN(streamId, self.family, 3)
        streamWriteUInt8(streamId, self.hoseIndex)
        streamWriteUInt8(streamId, self.targetIndex)
    elseif self.refusal ~= nil then
        streamWriteUIntN(streamId, KIND.REFUSAL, 2)
        streamWriteUIntN(streamId, self.refusal, 3)
    elseif self.relayIndex ~= nil then
        streamWriteUIntN(streamId, KIND.RELAY, 2)
        NetworkUtil.writeNodeObject(streamId, self.vehicle)
        streamWriteUInt8(streamId, self.relayIndex)
        streamWriteUInt8(streamId, self.targetIndex)
    else
        streamWriteUIntN(streamId, KIND.HOSE, 2)
        NetworkUtil.writeNodeObject(streamId, self.vehicle)
        streamWriteUInt8(streamId, self.hoseIndex)
        streamWriteUInt8(streamId, self.targetIndex)
        streamWriteBool(streamId, self.isGesture)
        if streamWriteBool(streamId, self.holderId ~= 0) then
            User.streamWriteUserId(streamId, self.holderId)
        end
    end
end

---
function RMS_HitchHoseEvent:readStream(streamId, connection)
    if not connection:getIsServer() then
        self.vehicle = NetworkUtil.readNodeObject(streamId)
        self.action = streamReadUIntN(streamId, 3)
        self.family = streamReadUIntN(streamId, 3)
        self.hoseIndex = streamReadUInt8(streamId)
        self.targetIndex = streamReadUInt8(streamId)
    else
        local kind = streamReadUIntN(streamId, 2)
        if kind == KIND.REFUSAL then
            self.refusal = streamReadUIntN(streamId, 3)
        elseif kind == KIND.RELAY then
            self.vehicle = NetworkUtil.readNodeObject(streamId)
            self.relayIndex = streamReadUInt8(streamId)
            self.targetIndex = streamReadUInt8(streamId)
        else
            self.vehicle = NetworkUtil.readNodeObject(streamId)
            self.hoseIndex = streamReadUInt8(streamId)
            self.targetIndex = streamReadUInt8(streamId)
            self.isGesture = streamReadBool(streamId)
            self.holderId = streamReadBool(streamId) and User.streamReadUserId(streamId) or 0
        end
    end
    self:run(connection)
end

---
function RMS_HitchHoseEvent:run(connection)
    if self.refusal ~= nil then
        g_currentMission:showBlinkingWarning(g_i18n:getText(RMS_Hitch.REFUSALS[self.refusal]), RMS_Hitch.WARNING_DURATION)
        return
    end
    local vehicle = self.vehicle
    if vehicle == nil or not vehicle:getIsSynchronized() then
        return
    end
    if self.relayIndex ~= nil then
        RMS_Hitch.setRelay(vehicle, self.relayIndex, self.targetIndex)
    elseif connection:getIsServer() then
        RMS_Hitch.setHose(vehicle, self.hoseIndex, self.targetIndex, self.holderId, self.isGesture)
    else
        local player = g_currentMission.playerSystem:getPlayerByConnection(connection)
        if player ~= nil then
            RMS_Hitch.requestHose(vehicle, player, self.action, self.family, self.hoseIndex, self.targetIndex)
        end
    end
end

---Takes, stows, plugs or unplugs hoses on the server, or asks the server for it
-- @param table vehicle implement
-- @param integer action one of RMS_Hitch.ACTION
-- @param integer family family of the hoses, 0 when a single hose tells it
-- @param integer hoseIndex index of the only hose asked for, 0 for every hose of the family
-- @param integer targetIndex index of the socket a single hose is plugged into, 0 for the first one free
function RMS_HitchHoseEvent.sendRequest(vehicle, action, family, hoseIndex, targetIndex)
    if g_server ~= nil then
        RMS_Hitch.requestHose(vehicle, g_localPlayer, action, family, hoseIndex, targetIndex)
    else
        g_client:getServerConnection():sendEvent(RMS_HitchHoseEvent.newRequest(vehicle, action, family, hoseIndex, targetIndex))
    end
end
