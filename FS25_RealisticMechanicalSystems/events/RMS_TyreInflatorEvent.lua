-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying what a tyre inflator does, to which tyre and on whose air
RMS_TyreInflatorEvent = {}
local RMS_TyreInflatorEvent_mt = Class(RMS_TyreInflatorEvent, Event)

InitEventClass(RMS_TyreInflatorEvent, "RMS_TyreInflatorEvent")

local WORK_BITS, TYRE_BITS = 2, 3
local GOAL_BITS, GOAL_UNITS = 7, 10 -- tenths of a bar

---Writes what an inflator does
-- @param integer streamId stream id
-- @param integer work RMS_TyreInflator.WORK
-- @param table? source vehicle the hose hangs from
-- @param integer? outlet index of its outlet
-- @param float? goal pressure the work stops at (bar)
-- @param table? vehicle vehicle of the tyre at work
-- @param string? partKey key of its tyre part in RMS_TyreWear
-- @param integer? tyreIndex tyre of the part
-- @param integer number number of the last work
function RMS_TyreInflatorEvent.writeState(streamId, work, source, outlet, goal, vehicle, partKey, tyreIndex, number)
    streamWriteUIntN(streamId, work, WORK_BITS)
    RMS_AirLine.writeOutlet(streamId, source, outlet)
    if streamWriteBool(streamId, vehicle ~= nil) then
        streamWriteUIntN(streamId, MathUtil.round(goal * GOAL_UNITS), GOAL_BITS)
        NetworkUtil.writeNodeObject(streamId, vehicle)
        streamWriteString(streamId, partKey)
        streamWriteUIntN(streamId, tyreIndex, TYRE_BITS)
    end
    streamWriteInt32(streamId, number)
end

---Reads what an inflator does, a vehicle this game does not have yet left out
-- @param integer streamId stream id
-- @return integer work RMS_TyreInflator.WORK
-- @return table? source vehicle the hose hangs from
-- @return integer? outlet index of its outlet
-- @return float? goal pressure the work stops at (bar)
-- @return table? vehicle vehicle of the tyre at work
-- @return string? partKey key of its tyre part in RMS_TyreWear
-- @return integer? tyreIndex tyre of the part
-- @return integer number number of the last work
function RMS_TyreInflatorEvent.readState(streamId)
    local work = streamReadUIntN(streamId, WORK_BITS)
    local source, outlet = RMS_AirLine.readOutlet(streamId)
    local goal, vehicle, partKey, tyreIndex = nil, nil, nil, nil
    if streamReadBool(streamId) then
        goal = streamReadUIntN(streamId, GOAL_BITS) / GOAL_UNITS
        vehicle, partKey, tyreIndex = NetworkUtil.readNodeObject(streamId), streamReadString(streamId), streamReadUIntN(streamId, TYRE_BITS)
    end
    local WORK = RMS_TyreInflator.WORK
    if work ~= WORK.DONE and (vehicle == nil or work == WORK.INFLATE and source == nil) then
        work, vehicle = WORK.NONE, nil
    end
    return work, source, outlet, goal, vehicle, partKey, tyreIndex, streamReadInt32(streamId)
end

---Create instance of Event class
-- @return table self instance of class event
function RMS_TyreInflatorEvent.emptyNew()
    return Event.new(RMS_TyreInflatorEvent_mt)
end

---Create new instance of event
-- @param table inflator tyre inflator
-- @param any ... what it does, as writeState takes it
-- @return table self instance of event
function RMS_TyreInflatorEvent.new(inflator, ...)
    local self = RMS_TyreInflatorEvent.emptyNew()
    self.inflator = inflator
    self.state = table.pack(...)
    return self
end

---
function RMS_TyreInflatorEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.inflator)
    RMS_TyreInflatorEvent.writeState(streamId, table.unpack(self.state, 1, self.state.n))
end

---
function RMS_TyreInflatorEvent:readStream(streamId, connection)
    self.inflator = NetworkUtil.readNodeObject(streamId)
    self.state = table.pack(RMS_TyreInflatorEvent.readState(streamId))
    self:run(connection)
end

---
function RMS_TyreInflatorEvent:run(connection)
    local inflator = self.inflator
    if inflator == nil or not inflator:getIsSynchronized() then
        return
    end

    if not connection:getIsServer() then
        local player = g_currentMission.connectionsToPlayer[connection]
        if player == nil or inflator:getCarryingPlayer() ~= player then
            return
        end
        local state = self.state
        if RMS_AirLine.getIsTaken(inflator, state[2], state[3]) then
            -- another hose was there first: this one comes off, for the player who sent it too
            state[1], state[2], state[3], state[5], connection = RMS_TyreInflator.WORK.NONE, nil, nil, nil, nil
        end
        g_server:broadcastEvent(RMS_TyreInflatorEvent.new(inflator, table.unpack(state, 1, state.n)), nil, connection, inflator)
    end
    inflator:setRMSTyreInflatorState(table.unpack(self.state, 1, self.state.n))
end

---Sends what an inflator does through the server to every player
-- @param table inflator tyre inflator
-- @param any ... what it does, as writeState takes it
function RMS_TyreInflatorEvent.send(inflator, ...)
    inflator:setRMSTyreInflatorState(...)
    if g_server ~= nil then
        g_server:broadcastEvent(RMS_TyreInflatorEvent.new(inflator, ...), nil, nil, inflator)
    else
        g_client:getServerConnection():sendEvent(RMS_TyreInflatorEvent.new(inflator, ...))
    end
end
