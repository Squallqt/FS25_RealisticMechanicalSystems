-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying what an air blower does, at which machine and on whose air
RMS_AirBlowerEvent = {}
local RMS_AirBlowerEvent_mt = Class(RMS_AirBlowerEvent, Event)

InitEventClass(RMS_AirBlowerEvent, "RMS_AirBlowerEvent")

---Writes what a blower does
-- @param integer streamId stream id
-- @param boolean isBlowing true while the blower blows
-- @param table? target machine blown at, nil for none
-- @param float distance distance to the machine (m)
-- @param table? source vehicle the hose hangs from
-- @param integer? outletIndex index of its outlet
function RMS_AirBlowerEvent.writeState(streamId, isBlowing, target, distance, source, outletIndex)
    streamWriteBool(streamId, isBlowing)
    NetworkUtil.writeNodeObject(streamId, target)
    streamWriteFloat32(streamId, distance)
    RMS_AirLine.writeOutlet(streamId, source, outletIndex)
end

---Reads what a blower does
-- @param integer streamId stream id
-- @param table? blower air blower
-- @param function apply takes what it does, as writeState does
function RMS_AirBlowerEvent.readState(streamId, blower, apply)
    local isBlowing, targetId, distance = streamReadBool(streamId), NetworkUtil.readNodeObjectId(streamId), streamReadFloat32(streamId)
    local sourceId, outletIndex = RMS_AirLine.readOutlet(streamId)
    RMS_Utils.applyOnceLoaded(blower, { targetId, sourceId }, function()
        local source = NetworkUtil.getObject(sourceId)
        apply(isBlowing, NetworkUtil.getObject(targetId), distance, source, source ~= nil and outletIndex or nil)
    end)
end

---Create instance of Event class
-- @return table self instance of class event
function RMS_AirBlowerEvent.emptyNew()
    return Event.new(RMS_AirBlowerEvent_mt)
end

---Create new instance of event
-- @param table blower air blower
-- @param any ... what it does, as writeState takes it
-- @return table self instance of event
function RMS_AirBlowerEvent.new(blower, ...)
    local self = RMS_AirBlowerEvent.emptyNew()
    self.blower = blower
    self.state = table.pack(...)
    return self
end

---
function RMS_AirBlowerEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.blower)
    RMS_AirBlowerEvent.writeState(streamId, table.unpack(self.state, 1, self.state.n))
end

---
function RMS_AirBlowerEvent:readStream(streamId, connection)
    self.blower = NetworkUtil.readNodeObject(streamId)
    RMS_AirBlowerEvent.readState(streamId, self.blower, function(...)
        self.state = table.pack(...)
        self:run(connection)
    end)
end

---
function RMS_AirBlowerEvent:run(connection)
    local blower, state = self.blower, self.state
    if blower == nil or not blower:getIsSynchronized() then
        return
    end

    if not connection:getIsServer() then
        local player = g_currentMission.connectionsToPlayer[connection]
        if player == nil or blower:getCarryingPlayer() ~= player then
            return
        end
        if RMS_AirLine.getIsTaken(blower, state[4], state[5]) then
            -- another hose was there first: this one comes off, for the player who sent it too
            state, connection = table.pack(false, nil, 0), nil
        end
        g_server:broadcastEvent(RMS_AirBlowerEvent.new(blower, table.unpack(state, 1, state.n)), nil, connection, blower)
    end
    blower:setRMSAirBlowerState(table.unpack(state, 1, state.n))
end

---Sends what a blower does through the server to every player
-- @param table blower air blower
-- @param any ... what it does, as writeState takes it
function RMS_AirBlowerEvent.send(blower, ...)
    blower:setRMSAirBlowerState(...)
    if g_server ~= nil then
        g_server:broadcastEvent(RMS_AirBlowerEvent.new(blower, ...), nil, nil, blower)
    else
        g_client:getServerConnection():sendEvent(RMS_AirBlowerEvent.new(blower, ...))
    end
end
