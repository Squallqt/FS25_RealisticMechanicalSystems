-- Copyright © 2026 Squallqt. All rights reserved.

---Event holding or freeing the second eye of a tow bar
RMS_TowBarEvent = {}
local RMS_TowBarEvent_mt = Class(RMS_TowBarEvent, Event)

InitEventClass(RMS_TowBarEvent, "RMS_TowBarEvent")

---Create instance of Event class
-- @return table self instance of class event
function RMS_TowBarEvent.emptyNew()
    return Event.new(RMS_TowBarEvent_mt)
end

---Create new instance of event
-- @param table bar tow bar
-- @param table vehicle vehicle holding the second eye
-- @param integer jointIndex attacher joint index of that vehicle
-- @param integer inputIndex eye index of the bar
-- @param boolean isLocked true when the eye is held
-- @return table self instance of event
function RMS_TowBarEvent.new(bar, vehicle, jointIndex, inputIndex, isLocked)
    local self = RMS_TowBarEvent.emptyNew()
    self.bar = bar
    self.vehicle = vehicle
    self.jointIndex = jointIndex
    self.inputIndex = inputIndex
    self.isLocked = isLocked
    return self
end

---Writes event data to a stream
-- @param integer streamId stream id
-- @param Connection connection connection the event goes to
function RMS_TowBarEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.bar)
    NetworkUtil.writeNodeObject(streamId, self.vehicle)
    streamWriteUIntN(streamId, self.jointIndex, 7)
    streamWriteUIntN(streamId, self.inputIndex, 4)
    streamWriteBool(streamId, self.isLocked)
end

---Reads event data from a stream
-- @param integer streamId stream id
-- @param Connection connection connection the event comes from
function RMS_TowBarEvent:readStream(streamId, connection)
    self.bar = NetworkUtil.readNodeObject(streamId)
    self.vehicle = NetworkUtil.readNodeObject(streamId)
    self.jointIndex = streamReadUIntN(streamId, 7)
    self.inputIndex = streamReadUIntN(streamId, 4)
    self.isLocked = streamReadBool(streamId)
    self:run(connection)
end

---Run action on receiving side
-- @param Connection connection connection the event comes from
function RMS_TowBarEvent:run(connection)
    local bar = self.bar
    if bar == nil or not bar:getIsSynchronized() or self.vehicle == nil then
        return
    end
    if not self.isLocked then
        RMS_TowBar.unlock(bar, false, true)
    elseif connection:getIsServer() then
        RMS_TowBar.lock(bar, self.vehicle, self.jointIndex, self.inputIndex, true)
    end
end

---Frees the second eye of a bar on the server, or asks the server for it
-- @param table bar tow bar
function RMS_TowBarEvent.sendUnlock(bar)
    if g_server ~= nil then
        RMS_TowBar.unlock(bar, false, true)
    else
        local link = bar[RMS_TowBar.SPEC_TABLE_NAME].link
        g_client:getServerConnection():sendEvent(RMS_TowBarEvent.new(bar, link.vehicle, link.jointDescIndex, link.inputJointDescIndex, false))
    end
end
