-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying a diagnostic PC command and the server's reply
RMS_DiagnosticRequestEvent = {}
local RMS_DiagnosticRequestEvent_mt = Class(RMS_DiagnosticRequestEvent, Event)
InitEventClass(RMS_DiagnosticRequestEvent, "RMS_DiagnosticRequestEvent")

local SHARED_ERRORS = {
    access = "rms_charger_error_access",
    moving = "rms_charger_error_moving",
    power = "rms_battery_isolator_open",
    current = "rms_diagnostic_no_current",
    battery = "rms_diagnostic_battery_empty",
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
-- @param table? target machine to plug into or the command acts on, nil to renew and in a reply
-- @param integer action RMS_DiagnosticTool.ACTION
-- @param string? result reply of the server, "ok", a result of the clearing or an error code
-- @param string? argument controller whose codes to clear (nil for all), component to switch, SCAN_IF_NEEDED, or PLUG_AND_SCAN to scan once plugged
-- @param table? plugged machine the PC showed the cable in when asked to plug, nil for none
-- @return table self instance of event
function RMS_DiagnosticRequestEvent.new(tool, target, action, result, argument, plugged)
    local self = RMS_DiagnosticRequestEvent.emptyNew()
    self.tool = tool
    self.target = target
    self.action = action
    self.result = result or ""
    self.argument = argument or ""
    self.plugged = plugged
    return self
end

---
function RMS_DiagnosticRequestEvent:writeStream(streamId)
    NetworkUtil.writeNodeObject(streamId, self.tool)
    NetworkUtil.writeNodeObject(streamId, self.target)
    streamWriteUIntN(streamId, self.action, 4)
    streamWriteString(streamId, self.result)
    streamWriteString(streamId, self.argument)
    if self.action == RMS_DiagnosticTool.ACTION.PLUG then
        NetworkUtil.writeNodeObject(streamId, self.plugged)
    end
end

---
function RMS_DiagnosticRequestEvent:readStream(streamId, connection)
    self.tool = NetworkUtil.readNodeObject(streamId)
    self.target = NetworkUtil.readNodeObject(streamId)
    self.action = streamReadUIntN(streamId, 4)
    self.result = streamReadString(streamId)
    self.argument = streamReadString(streamId)
    if self.action == RMS_DiagnosticTool.ACTION.PLUG then
        self.plugged = NetworkUtil.readNodeObject(streamId)
    end
    self:run(connection)
end

---Runs the command on the server and answers, or shows the reply in the PC on the client
-- @param Connection connection connection the event comes from
function RMS_DiagnosticRequestEvent:run(connection)
    if connection:getIsServer() then
        if self.result == "cleared" or self.result == "empty" then
            RMS_DiagnosticScreen.INSTANCE:showMessage(g_i18n:getText("rms_diagnostic_clear_" .. self.result), true)
        elseif self.result == "ok" and self.action == RMS_DiagnosticTool.ACTION.PLUG then
            RMS_DiagnosticScreen.INSTANCE:confirmPlug()
        elseif self.result ~= "" and self.result ~= "ok" then
            if self.action == RMS_DiagnosticTool.ACTION.PLUG then
                RMS_DiagnosticScreen.INSTANCE:cancelPlugWait()
            end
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
        elseif self.action ~= action.PLUG and self.action ~= action.RENEW
            and self.target ~= RMS_DiagnosticTool.getTarget(self.tool) then
            -- a command acts only on the machine the player saw, another player may have plugged the PC elsewhere since
            result = "unplugged"
        elseif self.action == action.SCAN then
            result = RMS_DiagnosticTool.startScan(self.tool, self.argument == RMS_DiagnosticTool.SCAN_IF_NEEDED)
        elseif self.action == action.RENEW then
            result = RMS_DiagnosticTool.renewLicence(self.tool)
        elseif self.action == action.READ then
            result = RMS_DiagnosticTool.readMemory(self.tool)
        elseif self.action == action.CLEAR then
            result = RMS_DiagnosticTool.clearCodes(self.tool, self.argument ~= "" and self.argument or nil)
        elseif self.action == action.REGENERATE then
            result = RMS_DiagnosticTool.startRegeneration(self.tool)
        elseif self.action == action.STOP_REGENERATION then
            result = RMS_DiagnosticTool.stopRegeneration(self.tool)
        elseif self.action == action.ACTIVATE or self.action == action.DEACTIVATE then
            result = RMS_DiagnosticTool.actuate(self.tool, self.argument, self.action == action.ACTIVATE)
        elseif self.action == action.PLUG and self.plugged ~= RMS_DiagnosticTool.getTarget(self.tool) then
            -- the cable moved since the PC asked, another player having plugged it elsewhere
            result = "moved"
        elseif self.target ~= nil and self.tool:getIsSynchronized() and self.target:getIsSynchronized() then
            local isPlugged = RMS_DiagnosticTool.getTarget(self.tool) == self.target
            result = RMS_DiagnosticTool.plug(self.tool, self.target)
            if result == "ok" and self.argument == RMS_DiagnosticTool.PLUG_AND_SCAN and RMS_DiagnosticTool.getIsPowered(self.target) then
                -- the machine already plugged keeps a scan running or done
                RMS_DiagnosticTool.startScan(self.tool, isPlugged)
            end
        end
    end
    connection:sendEvent(RMS_DiagnosticRequestEvent.new(self.tool, nil, self.action, result))
end

---Sends a command of the PC to the server
-- @param table tool diagnostic trolley
-- @param table? target machine to plug into
-- @param integer action RMS_DiagnosticTool.ACTION
-- @param string? argument controller whose codes to clear (nil for all), component to switch, SCAN_IF_NEEDED, or PLUG_AND_SCAN to scan once plugged
-- @param table? plugged machine the PC showed the cable in when asked to plug, nil for none
function RMS_DiagnosticRequestEvent.send(tool, target, action, argument, plugged)
    g_client:getServerConnection():sendEvent(RMS_DiagnosticRequestEvent.new(tool, target, action, nil, argument, plugged))
end
