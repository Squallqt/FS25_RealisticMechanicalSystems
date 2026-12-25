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

---Reads what a blower does, a vehicle this game does not have yet left out
-- @param integer streamId stream id
-- @return boolean isBlowing true while the blower blows
-- @return table? target machine blown at, nil for none
-- @return float distance distance to the machine (m)
-- @return table? source vehicle the hose hangs from
-- @return integer? outletIndex index of its outlet
function RMS_AirBlowerEvent.readState(streamId)
    local isBlowing, target, distance = streamReadBool(streamId), NetworkUtil.readNodeObject(streamId), streamReadFloat32(streamId)
    return isBlowing, target, distance, RMS_AirLine.readOutlet(streamId)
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
    self.state = table.pack(RMS_AirBlowerEvent.readState(streamId))
    self:run(connection)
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
