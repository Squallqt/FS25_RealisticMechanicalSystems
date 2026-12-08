-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying a diagnostic PC command and the server's reply
RMS_DiagnosticRequestEvent = {}
local RMS_DiagnosticRequestEvent_mt = Class(RMS_DiagnosticRequestEvent, Event)
InitEventClass(RMS_DiagnosticRequestEvent, "RMS_DiagnosticRequestEvent")

local SHARED_ERRORS = {
    access = "rms_charger_error_access",
    moving = "rms_charger_error_moving",
    power = "rms_battery_isolator_open",
    money = "shop_messageNotEnoughMoneyToBuy",
    regeneration_not_needed = "rms_diagnostic_regeneration_state_not_needed",
    regeneration_automatic = "rms_diagnostic_regeneration_state_automatic",
    regeneration_blocked = "rms_diagnostic_regeneration_state_blocked",
    unavailable = "rms_charger_error_unavailable"
}

---Create instance of Event class
-- @return table self instance of class event
function RMS_DiagnosticRequestEvent.emptyNew()
    return Event.new(RMS_DiagnosticRequestEvent_mt)
end

---Create new instance of event
-- @param table tool diagnostic trolley
-- @param table? target machine to plug into, nil for the other actions and in a reply
-- @param integer action RMS_DiagnosticTool.ACTION
-- @param string? result reply of the server, "ok", a result of the clearing or an error code
-- @param string? ecu controller whose codes to clear, nil for all
-- @return table self instance of event
function RMS_DiagnosticRequestEvent.new(tool, target, action, result, ecu)
    local self = RMS_DiagnosticRequestEvent.emptyNew()
    self.tool = tool
    self.target = target
    self.action = action
    self.result = result or ""
    self.ecu = ecu or ""
    return self
end

---
function RMS_DiagnosticRequestEvent:writeStream(streamId)
    NetworkUtil.writeNodeObject(streamId, self.tool)
    NetworkUtil.writeNodeObject(streamId, self.target)
    streamWriteUIntN(streamId, self.action, 3)
    streamWriteString(streamId, self.result)
    streamWriteString(streamId, self.ecu)
end

---
function RMS_DiagnosticRequestEvent:readStream(streamId, connection)
    self.tool = NetworkUtil.readNodeObject(streamId)
    self.target = NetworkUtil.readNodeObject(streamId)
    self.action = streamReadUIntN(streamId, 3)
    self.result = streamReadString(streamId)
    self.ecu = streamReadString(streamId)
    self:run(connection)
end

---Runs the command on the server and answers, or shows the reply in the PC on the client
-- @param Connection connection connection the event comes from
function RMS_DiagnosticRequestEvent:run(connection)
    if connection:getIsServer() then
        if self.result == "cleared" or self.result == "empty" then
            RMS_DiagnosticScreen.INSTANCE:showMessage(g_i18n:getText("rms_diagnostic_clear_" .. self.result))
        elseif self.result ~= "" and self.result ~= "ok" then
            RMS_DiagnosticScreen.INSTANCE:showMessage(g_i18n:getText(SHARED_ERRORS[self.result] or ("rms_diagnostic_error_" .. self.result)))
        end
        return
    end
    local action = RMS_DiagnosticTool.ACTION
    local requester = RMS_FluidTransfer.getRequesterContext(connection)
    local result = "unavailable"
    if self.tool ~= nil and entityExists(self.tool.rootNode)
        and requester ~= nil and entityExists(requester.player.rootNode) then
        local player = requester.player
        local cx, cy, cz = getWorldTranslation(self.tool.rootNode)
        local px, py, pz = getWorldTranslation(player.rootNode)
        if requester.farmId == FarmManager.SPECTATOR_FARM_ID or self.tool:getOwnerFarmId() ~= requester.farmId then
            result = "access"
        elseif player:getIsInVehicle()
            or MathUtil.vector3Length(cx - px, cy - py, cz - pz) > RMS_BatteryCharger.MAX_DISTANCE then
            result = "player_distance"
        elseif self.action == action.UNPLUG then
            RMS_DiagnosticTool.unplug(self.tool)
            result = "ok"
        elseif self.action == action.SCAN then
            result = RMS_DiagnosticTool.startScan(self.tool)
        elseif self.action == action.RENEW then
            result = RMS_DiagnosticTool.renewLicence(self.tool)
        elseif self.action == action.CLEAR then
            result = RMS_DiagnosticTool.clearCodes(self.tool, self.ecu ~= "" and self.ecu or nil)
        elseif self.action == action.REGENERATE then
            result = RMS_DiagnosticTool.startRegeneration(self.tool)
        elseif self.action == action.STOP_REGENERATION then
            result = RMS_DiagnosticTool.stopRegeneration(self.tool)
        elseif self.target ~= nil and self.tool:getIsSynchronized() and self.target:getIsSynchronized() then
            result = RMS_DiagnosticTool.plug(self.tool, self.target)
            if result == "ok" and RMS_DiagnosticTool.getIsPowered(self.target) then
                RMS_DiagnosticTool.startScan(self.tool)
            end
        end
    end
    connection:sendEvent(RMS_DiagnosticRequestEvent.new(self.tool, nil, self.action, result))
end

---Sends a command of the PC to the server
-- @param table tool diagnostic trolley
-- @param table? target machine to plug into
-- @param integer action RMS_DiagnosticTool.ACTION
-- @param string? ecu controller whose codes to clear, nil for all
function RMS_DiagnosticRequestEvent.send(tool, target, action, ecu)
    g_client:getServerConnection():sendEvent(RMS_DiagnosticRequestEvent.new(tool, target, action, nil, ecu))
end
