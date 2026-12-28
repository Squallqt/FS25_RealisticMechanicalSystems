-- Copyright © 2026 Squallqt. All rights reserved.

---Event running a console command on the server, then bringing its answer back
RMS_ConsoleCommandEvent = {}
local RMS_ConsoleCommandEvent_mt = Class(RMS_ConsoleCommandEvent, Event)

InitEventClass(RMS_ConsoleCommandEvent, "RMS_ConsoleCommandEvent")

---Create instance of Event class
-- @return table self instance of class event
function RMS_ConsoleCommandEvent.emptyNew()
    return Event.new(RMS_ConsoleCommandEvent_mt)
end


---Create new instance of event
-- @param string text words typed after the command, or the answer
-- @param string? commandName command, nil for an answer
-- @param table? vehicle vehicle the command acts on, nil for an answer
-- @return table self instance of event
function RMS_ConsoleCommandEvent.new(text, commandName, vehicle)
    local self = RMS_ConsoleCommandEvent.emptyNew()
    self.text = text
    self.commandName = commandName
    self.vehicle = vehicle
    return self
end


---
function RMS_ConsoleCommandEvent:writeStream(streamId, connection)
    streamWriteString(streamId, self.text)
    if streamWriteBool(streamId, self.commandName ~= nil) then
        streamWriteString(streamId, self.commandName)
        NetworkUtil.writeNodeObject(streamId, self.vehicle)
    end
end


---
function RMS_ConsoleCommandEvent:readStream(streamId, connection)
    self.text = streamReadString(streamId)
    if streamReadBool(streamId) then
        self.commandName = streamReadString(streamId)
        self.vehicle = NetworkUtil.readNodeObject(streamId)
    end
    self:run(connection)
end


---
function RMS_ConsoleCommandEvent:run(connection)
    if connection:getIsServer() then
        print(self.text)
    elseif self.vehicle ~= nil and RMS_Utils.getIsAdminConnection(connection) then
        local answer = RealisticMechanicalSystems.Console.execute(self.commandName, self.vehicle, self.text)
        connection:sendEvent(RMS_ConsoleCommandEvent.new(answer))
    end
end
