-- Copyright © 2026 Squallqt. All rights reserved.

---Event asking the server to plug a tyre, then giving the plugs left in the kit
RMS_PlugKitEvent = {}
local RMS_PlugKitEvent_mt = Class(RMS_PlugKitEvent, Event)

InitEventClass(RMS_PlugKitEvent, "RMS_PlugKitEvent")

local COUNT_BITS, TYRE_BITS = 4, 3

---Create instance of Event class
-- @return table self instance of class event
function RMS_PlugKitEvent.emptyNew()
    return Event.new(RMS_PlugKitEvent_mt)
end

---Create new instance of event
-- @param table kit plug kit
-- @param integer? plugs plugs left, nil in a request
-- @param table? vehicle vehicle of the tyre to plug
-- @param string? partKey key of its tyre part in RMS_TyreWear
-- @param integer? tyreIndex tyre of the part
-- @return table self instance of event
function RMS_PlugKitEvent.new(kit, plugs, vehicle, partKey, tyreIndex)
    local self = RMS_PlugKitEvent.emptyNew()
    self.kit = kit
    self.plugs = plugs
    self.vehicle = vehicle
    self.partKey = partKey
    self.tyreIndex = tyreIndex
    return self
end

---
function RMS_PlugKitEvent:writeStream(streamId, connection)
    NetworkUtil.writeNodeObject(streamId, self.kit)
    if streamWriteBool(streamId, self.plugs ~= nil) then
        streamWriteUIntN(streamId, self.plugs, COUNT_BITS)
    else
        NetworkUtil.writeNodeObject(streamId, self.vehicle)
        streamWriteString(streamId, self.partKey)
        streamWriteUIntN(streamId, self.tyreIndex, TYRE_BITS)
    end
end

---
function RMS_PlugKitEvent:readStream(streamId, connection)
    self.kit = NetworkUtil.readNodeObject(streamId)
    if streamReadBool(streamId) then
        self.plugs = streamReadUIntN(streamId, COUNT_BITS)
    else
        self.vehicle = NetworkUtil.readNodeObject(streamId)
        self.partKey = streamReadString(streamId)
        self.tyreIndex = streamReadUIntN(streamId, TYRE_BITS)
    end
    self:run(connection)
end

---
function RMS_PlugKitEvent:run(connection)
    if self.kit == nil then
        return
    end

    if self.plugs ~= nil then
        self.kit:setRMSPlugs(self.plugs)
    elseif self.vehicle ~= nil then
        local requester = RMS_FluidTransfer.getRequesterContext(connection)
        if requester ~= nil then
            RMS_PlugKit.plug(self.kit, requester.player, self.vehicle, self.partKey, self.tyreIndex)
        end
    end
end

---Asks the server to plug a tyre
-- @param table kit plug kit
-- @param table vehicle vehicle
-- @param string partKey key of the tyre part in RMS_TyreWear
-- @param integer tyreIndex tyre of the part
function RMS_PlugKitEvent.sendRequest(kit, vehicle, partKey, tyreIndex)
    g_client:getServerConnection():sendEvent(RMS_PlugKitEvent.new(kit, nil, vehicle, partKey, tyreIndex))
end

---Gives the players the plugs left in a kit
-- @param table kit plug kit
-- @param integer plugs plugs left
function RMS_PlugKitEvent.broadcastPlugs(kit, plugs)
    g_server:broadcastEvent(RMS_PlugKitEvent.new(kit, plugs))
end
