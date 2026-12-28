-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying a clamp asked of the server, or the state of the cables it gives back
RMS_CableClampEvent = {}
local RMS_CableClampEvent_mt = Class(RMS_CableClampEvent, Event)

InitEventClass(RMS_CableClampEvent, "RMS_CableClampEvent")

---Create instance of Event class
-- @return table self instance of class event
function RMS_CableClampEvent.emptyNew()
    return Event.new(RMS_CableClampEvent_mt)
end

---Create new instance of event
-- @param table cables jumper cables
-- @param string change change of the cables, empty in a request
-- @param table? target machine clamped or unclamped
-- @param table? machineA machine on the left pair of clamps
-- @param table? machineB machine on the right pair of clamps
-- @return table self instance of event
function RMS_CableClampEvent.new(cables, change, target, machineA, machineB)
    local self = RMS_CableClampEvent.emptyNew()
    self.cables = cables
    self.change = change
    self.target = target
    self.machineA = machineA
    self.machineB = machineB
    return self
end

---
function RMS_CableClampEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.cables)
    streamWriteString(streamId, self.change)
    NetworkUtil.writeNodeObject(streamId, self.target)
    NetworkUtil.writeNodeObject(streamId, self.machineA)
    NetworkUtil.writeNodeObject(streamId, self.machineB)
end

---
function RMS_CableClampEvent:readStream(streamId, connection)
    self.cables = NetworkUtil.readNodeObject(streamId)
    self.change = streamReadString(streamId)
    local objectIds = {}
    for index = 1, 3 do
        objectIds[index] = NetworkUtil.readNodeObjectId(streamId)
    end
    RMS_Utils.applyOnceLoaded(self.cables, objectIds, function()
        self.target, self.machineA = NetworkUtil.getObject(objectIds[1]), NetworkUtil.getObject(objectIds[2])
        self.machineB = NetworkUtil.getObject(objectIds[3])
        self:run(connection)
    end)
end

---
function RMS_CableClampEvent:run(connection)
    local cables = self.cables
    if cables == nil or not cables:getIsSynchronized() then
        return
    end

    if not connection:getIsServer() then
        local player = g_currentMission.connectionsToPlayer[connection]
        if player ~= nil and cables:getCarryingPlayer() == player then
            cables:clampRMSJumperCables(self.target)
        end
        return
    end
    cables:setRMSJumperCablesState(self.change, self.target, self.machineA, self.machineB)
end

---Asks the server to clamp or unclamp a machine
-- @param table cables jumper cables
-- @param table target machine aimed at
function RMS_CableClampEvent.sendRequest(cables, target)
    g_client:getServerConnection():sendEvent(RMS_CableClampEvent.new(cables, "", target))
end

---Gives every player the state of the cables
-- @param table cables jumper cables
-- @param string change change of the cables
-- @param table? target machine clamped or unclamped
-- @param table? machineA machine on the left pair of clamps
-- @param table? machineB machine on the right pair of clamps
function RMS_CableClampEvent.broadcastState(cables, change, target, machineA, machineB)
    g_server:broadcastEvent(RMS_CableClampEvent.new(cables, change, target, machineA, machineB), nil, nil, cables)
end
