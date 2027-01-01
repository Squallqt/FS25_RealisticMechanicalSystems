-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying what a tyre inflator does, to which tyre and on whose air
RMS_TyreInflatorEvent = {}
local RMS_TyreInflatorEvent_mt = Class(RMS_TyreInflatorEvent, Event)

InitEventClass(RMS_TyreInflatorEvent, "RMS_TyreInflatorEvent")

local WORK_BITS, TYRE_BITS = 2, 3

---Tells whether a work moves the air of a tyre
-- @param integer work RMS_TyreInflator.WORK
-- @return boolean isStart true to inflate or to let air out
local function isStart(work)
    return work == RMS_TyreInflator.WORK.INFLATE or work == RMS_TyreInflator.WORK.DEFLATE
end

---Writes what an inflator does
-- @param integer streamId stream id
-- @param integer work RMS_TyreInflator.WORK
-- @param table? source vehicle the hose hangs from
-- @param integer? outlet index of its outlet
-- @param table? vehicle vehicle of the tyre at work
-- @param string? partKey key of its tyre part in RMS_TyreWear
-- @param integer? tyreIndex tyre of the part
-- @param integer number number of the last work
-- @param string? refusal l10n key of what ends the work or refuses it
function RMS_TyreInflatorEvent.writeState(streamId, work, source, outlet, vehicle, partKey, tyreIndex, number, refusal)
    streamWriteUIntN(streamId, work, WORK_BITS)
    RMS_AirLine.writeOutlet(streamId, source, outlet)
    if streamWriteBool(streamId, vehicle ~= nil) then
        NetworkUtil.writeNodeObject(streamId, vehicle)
        streamWriteString(streamId, partKey)
        streamWriteUIntN(streamId, tyreIndex, TYRE_BITS)
    end
    streamWriteInt32(streamId, number)
    streamWriteBool(streamId, refusal ~= nil)
    if refusal ~= nil then
        streamWriteString(streamId, refusal)
    end
end

---Reads what an inflator does
-- @param integer streamId stream id
-- @param table? inflator tyre inflator
-- @param function apply takes what it does, as writeState does
function RMS_TyreInflatorEvent.readState(streamId, inflator, apply)
    local work = streamReadUIntN(streamId, WORK_BITS)
    local sourceId, outlet = RMS_AirLine.readOutlet(streamId)
    local vehicleId, partKey, tyreIndex = 0, nil, nil
    if streamReadBool(streamId) then
        vehicleId, partKey, tyreIndex = NetworkUtil.readNodeObjectId(streamId), streamReadString(streamId), streamReadUIntN(streamId, TYRE_BITS)
    end
    local number = streamReadInt32(streamId)
    local refusal = streamReadBool(streamId) and streamReadString(streamId) or nil
    RMS_Utils.applyOnceLoaded(inflator, { sourceId, vehicleId }, function()
        local source, vehicle = NetworkUtil.getObject(sourceId), NetworkUtil.getObject(vehicleId)
        if work == RMS_TyreInflator.WORK.INFLATE and source == nil then
            -- refused without a tyre
            vehicle = nil
        end
        apply(work, source, source ~= nil and outlet or nil, vehicle, partKey, tyreIndex, number, refusal)
    end)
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
    RMS_TyreInflatorEvent.readState(streamId, self.inflator, function(...)
        self.state = table.pack(...)
        self:run(connection)
    end)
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
        local state, WORK = self.state, RMS_TyreInflator.WORK
        if RMS_AirLine.getIsTaken(inflator, state[2], state[3]) then
            -- another hose was there first: this one comes off, for the player who sent it too
            state[1], state[2], state[3], state[4], connection = WORK.NONE, nil, nil, nil, nil
        elseif isStart(state[1]) then
            local isRefused, refusal = inflator:getRMSTyreRefusal(state[1], state[4], state[5], state[6])
            if isRefused then
                connection:sendEvent(RMS_TyreInflatorEvent.new(inflator, WORK.DONE, state[2], state[3], nil, nil, nil, state[7], refusal))
                return
            end
            -- the player who asked for it waits for it too
            connection = nil
        end
        g_server:broadcastEvent(RMS_TyreInflatorEvent.new(inflator, table.unpack(state, 1, state.n)), nil, connection, inflator)
    end
    inflator:setRMSTyreInflatorState(table.unpack(self.state, 1, self.state.n))
end

---Sends what an inflator does through the server to every player
-- @param table inflator tyre inflator
-- @param integer work RMS_TyreInflator.WORK
-- @param any ... the rest of what it does, as writeState takes it
function RMS_TyreInflatorEvent.send(inflator, work, ...)
    if g_server ~= nil or not isStart(work) then
        inflator:setRMSTyreInflatorState(work, ...)
    end
    if g_server ~= nil then
        g_server:broadcastEvent(RMS_TyreInflatorEvent.new(inflator, work, ...), nil, nil, inflator)
    else
        g_client:getServerConnection():sendEvent(RMS_TyreInflatorEvent.new(inflator, work, ...))
    end
end
