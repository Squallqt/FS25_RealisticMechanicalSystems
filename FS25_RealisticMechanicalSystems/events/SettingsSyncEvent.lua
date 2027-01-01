-- Copyright © 2026 Squallqt. All rights reserved.

---Event carrying the shared settings between the server and the clients
RMS_SettingsSyncEvent = {}
local RMS_SettingsSyncEvent_mt = Class(RMS_SettingsSyncEvent, Event)

InitEventClass(RMS_SettingsSyncEvent, "RMS_SettingsSyncEvent")

---Creates an empty event, filled by readStream
-- @return table self instance of class event
function RMS_SettingsSyncEvent.emptyNew()
    return Event.new(RMS_SettingsSyncEvent_mt)
end

---Creates an event holding the current shared settings
-- @return table self instance of event
function RMS_SettingsSyncEvent.new()
    local self = RMS_SettingsSyncEvent.emptyNew()
    self.values = {}
    for index, setting in ipairs(RMS_Config.SHARED_SETTINGS) do
        self.values[index] = RMS_Config.getSettingTable(setting)[setting.field]
    end
    return self
end

---
function RMS_SettingsSyncEvent:writeStream(streamId, connection)
    for index, setting in ipairs(RMS_Config.SHARED_SETTINGS) do
        if setting.isDecimal then
            streamWriteFloat32(streamId, self.values[index])
        else
            streamWriteBool(streamId, self.values[index])
        end
    end
end

---
function RMS_SettingsSyncEvent:readStream(streamId, connection)
    self.values = {}
    for index, setting in ipairs(RMS_Config.SHARED_SETTINGS) do
        if setting.isDecimal then
            self.values[index] = streamReadFloat32(streamId)
        else
            self.values[index] = streamReadBool(streamId)
        end
    end
    self:run(connection)
end

---Writes the received settings and refreshes what depends on them once one has changed
-- @param table event settings event received
local function applySettings(event)
    local hasChanged, hasHitchChanged = false, false
    for index, setting in ipairs(RMS_Config.SHARED_SETTINGS) do
        local values = RMS_Config.getSettingTable(setting)
        local isChanged = values[setting.field] ~= event.values[index]
        hasChanged = hasChanged or isChanged
        hasHitchChanged = hasHitchChanged or isChanged and setting.group == "HITCH"
        values[setting.field] = event.values[index]
    end
    if not hasChanged then
        return
    end
    RealisticMechanicalSystems.finishInstantServices()
    RMS_Drivetrain.refreshAllParkBrakePedals()
    RMS_TyreWear.refreshAll()
    if hasHitchChanged then
        RMS_Hitch.refreshAll()
    end
    RMS_TrailerHold.refresh()
    RMS_Main:forceWorkshopUpdate(true)
end

---
function RMS_SettingsSyncEvent:run(connection)
    if not connection:getIsServer() then
        if not RMS_Utils.getIsAdminConnection(connection) then
            return
        end

        applySettings(self)
        -- the sender too, another admin may have changed the settings before it
        g_server:broadcastEvent(RMS_SettingsSyncEvent.new())
    else
        applySettings(self)
    end
end

---Saves the settings on the server and shares them with the other side
function RMS_SettingsSyncEvent.share()
    if g_currentMission:getIsServer() then
        RMS_Config.saveToXMLFile()
        g_server:broadcastEvent(RMS_SettingsSyncEvent.new())
    else
        g_client:getServerConnection():sendEvent(RMS_SettingsSyncEvent.new())
    end
end
