-- Copyright © 2026 Squallqt. All rights reserved.

---Settings tab of the fleet menu
RMS_SettingsPage = {}

---Lists the hours of ranges given as {first, last, step}
-- @param table ranges ranges of hours
-- @return table hours hours in order
local function listHours(ranges)
    local hours = {}
    for _, range in ipairs(ranges) do
        for value = range[1], range[2], range[3] do
            table.insert(hours, value)
        end
    end
    return hours
end

local CLOCK_HOURS = listHours({ { 0, 23, 1 } })

---Tells whether a workshop type still keeps opening hours
-- @param table values setting values by key
-- @return boolean hasHours true while a workshop type keeps opening hours
local function hasWorkshopHours(values)
    return not (values.dealerAlwaysAvailable and values.mobileAlwaysAvailable and values.ownAlwaysAvailable)
end

local SETTINGS = {
    { row = "rmsDebugWindow", key = "debugWindow", isPersonal = true },
    { row = "rmsDebugLog", key = "debugLog", field = "DEBUG" },
    { row = "rmsServiceWear", key = "baseServiceWear", group = "CORE", field = "BASE_SERVICE_WEAR", intervalWear = 0.5,
        hours = listHours({ { 1, 20, 1 }, { 22, 50, 2 }, { 55, 100, 5 }, { 200, 1000, 100 } }) },
    { row = "rmsConditionWear", key = "baseSystemsWear", group = "CORE", field = "BASE_SYSTEMS_WEAR", intervalWear = 1,
        hours = listHours({ { 40, 200, 10 }, { 220, 500, 20 }, { 550, 1000, 50 }, { 2000, 10000, 1000 }, { 20000, 50000, 10000 } }) },
    { row = "rmsExhaustSmokeEnabled", key = "exhaustSmokeEnabled", group = "EXHAUST", field = "ENABLED", isPlayerSetting = true },
    { row = "rmsInstantInspection", key = "instantInspection", group = "MAINTENANCE", field = "INSTANT_INSPECTION" },
    { row = "rmsInstantMaintenanceRepair", key = "instantMaintenanceRepair", group = "MAINTENANCE", field = "INSTANT_MAINTENANCE_REPAIR" },
    { row = "rmsInstantBodywork", key = "instantBodywork", group = "MAINTENANCE", field = "INSTANT_BODYWORK" },
    { row = "rmsInstantOverhaul", key = "instantOverhaul", group = "MAINTENANCE", field = "INSTANT_OVERHAUL" },
    { row = "rmsInstantRemap", key = "instantRemap", group = "MAINTENANCE", field = "INSTANT_REMAP" },
    { row = "rmsMobileWorkshopRestrictions", key = "mobileWorkshopRestrictionsEnabled", group = "WORKSHOP",
        field = "MOBILE_WORKSHOP_RESTRICTIONS_ENABLED" },
    { row = "rmsDealerWorkshopAvailable", key = "dealerAlwaysAvailable", group = "WORKSHOP", field = "DEALER_ALWAYS_AVAILABLE" },
    { row = "rmsMobileWorkshopAvailable", key = "mobileAlwaysAvailable", group = "WORKSHOP", field = "MOBILE_ALWAYS_AVAILABLE" },
    { row = "rmsOwnWorkshopAvailable", key = "ownAlwaysAvailable", group = "WORKSHOP", field = "OWN_ALWAYS_AVAILABLE" },
    { row = "rmsWorkshopOpenHour", key = "openHour", group = "WORKSHOP", field = "OPEN_HOUR", hours = CLOCK_HOURS,
        isNeeded = hasWorkshopHours, lockReason = "rms_workshopHours_locked" },
    { row = "rmsWorkshopCloseHour", key = "closeHour", group = "WORKSHOP", field = "CLOSE_HOUR", hours = CLOCK_HOURS,
        isNeeded = hasWorkshopHours, lockReason = "rms_workshopHours_locked" },
    { row = "rmsDrivetrainEnabled", key = "drivetrainEnabled", group = "DRIVETRAIN", field = "ENABLED" },
    { row = "rmsDrivetrainParkBrakeEnabled", key = "drivetrainParkBrakeEnabled", group = "DRIVETRAIN", field = "PARKBRAKE_ENABLED" }
}

---Returns the current value of every setting by its key
-- @return table values setting values by key
local function readSettings()
    local values = { debugWindow = RMS_DebugWindow.getIsOpen() }
    for _, setting in ipairs(SETTINGS) do
        if setting.field ~= nil then
            values[setting.key] = RMS_Config.getSettingTable(setting)[setting.field]
        end
    end
    return values
end

---Returns the setting value of a step of a row
-- @param table setting setting of the row
-- @param integer state step of the row
-- @return float value setting value
local function getStepValue(setting, state)
    local hours = setting.hours[state]
    return setting.intervalWear ~= nil and setting.intervalWear / hours or hours
end

---Returns the step of a row nearest to a setting value
-- @param table setting setting of the row
-- @param float value setting value
-- @return integer state step of the row
local function getClosestState(setting, value)
    local closest, distance = 1, math.huge
    for state in ipairs(setting.hours) do
        local stepDistance = math.abs(getStepValue(setting, state) - value)
        if stepDistance < distance then
            closest, distance = state, stepDistance
        end
    end
    return closest
end

---Tells whether the local player may change the shared settings
-- @return boolean isAdmin true when the player may change them
local function getIsAdmin()
    local mission = g_currentMission
    return mission:getIsServer() or mission.isMasterUser
end

---Locks a row behind its padlock, or unlocks it
-- @param table option option element of the row
-- @param string? reason l10n key of the reason, nil to unlock
local function setRowLock(option, reason)
    local row = option.parent
    local padlock = row:getDescendantByName("iconDisabled")
    -- disabling a row disables its children, padlock included
    row:setDisabled(reason ~= nil)
    padlock:setDisabled(reason == nil)
    if reason ~= nil then
        padlock:getDescendantByName("reason"):setText(g_i18n:getText(reason))
    end
end

---Locks the rows the player may not change, or that depend on another
-- @param table page settings frame
local function updateRowLocks(page)
    local isAdmin = getIsAdmin()
    local pending = RMS_SettingsPage.pending
    for option, setting in pairs(page.rmsSettings) do
        local reason
        if not isAdmin and not setting.isPlayerSetting then
            reason = "rms_settings_admin_required"
        elseif setting.isNeeded ~= nil and not setting.isNeeded(pending) then
            reason = setting.lockReason
        end
        setRowLock(option, reason)
    end
end

---Writes the oil change hours of each era in the service wear tooltip
-- @param table page settings frame
local function updateServiceTooltip(page)
    local option = page.rmsServiceWear
    local hours = page.rmsSettings[option].intervalWear / RMS_SettingsPage.pending.baseServiceWear
    local eraHours = {}
    -- eras run oldest first, the text lists them newest first
    local eras = RMS_Config.ENGINE_OIL_HOURS_BY_YEAR
    for i = #eras, 1, -1 do
        table.insert(eraHours, RMS_Utils.formatHours(hours * eras[i].hours / RMS_Config.SERVICE_REFERENCE_HOURS))
    end
    option:getDescendantByName("ignore"):setText(string.format(g_i18n:getText("rms_serviceInterval_tooltip"), unpack(eraHours)))
end

---Keeps the opening hour before the closing one, moving the other
-- @param table page settings frame
-- @param string pickedKey key of the hour the player changed
local function keepWorkshopHoursOrdered(page, pickedKey)
    local pending = RMS_SettingsPage.pending
    if pending.openHour < pending.closeHour then
        return
    end

    if pickedKey == "openHour" then
        pending.openHour = math.min(pending.openHour, 22)
        pending.closeHour = pending.openHour + 1
    else
        pending.closeHour = math.max(pending.closeHour, 1)
        pending.openHour = pending.closeHour - 1
    end
    -- the clock rows start at 0:00
    page.rmsWorkshopOpenHour:setState(pending.openHour + 1)
    page.rmsWorkshopCloseHour:setState(pending.closeHour + 1)
end

---Binds the rows of the layout to their settings, once with the frame
-- @param table page settings frame
function RMS_SettingsPage.initializeControls(page)
    page.rmsSettings = {}
    for _, setting in ipairs(SETTINGS) do
        local option = page[setting.row]
        page.rmsSettings[option] = setting
        if setting.hours ~= nil then
            local texts = {}
            for state, hours in ipairs(setting.hours) do
                texts[state] = setting.intervalWear ~= nil and RMS_Utils.formatHours(hours) or string.format("%02d:00", hours)
            end
            option:setTexts(texts)
        end
    end
end

---Shows the settings tab, opening an editing session
-- @param table page settings frame
function RMS_SettingsPage.show(page)
    if RMS_SettingsPage.pending == nil then
        RMS_SettingsPage.saved = readSettings()
        RMS_SettingsPage.pending = readSettings()
    end

    local pending = RMS_SettingsPage.pending
    for option, setting in pairs(page.rmsSettings) do
        if setting.hours ~= nil then
            option:setState(getClosestState(setting, pending[setting.key]))
        else
            option:setIsChecked(pending[setting.key], true)
        end
    end

    updateServiceTooltip(page)
    page.rmsDebugWindow:getDescendantByName("ignore"):setText(string.format(g_i18n:getText("rms_debugWindow_tooltip"),
        RMS_Utils.getPrimaryKeyboardInputText("RMS_TOGGLE_DEBUG_WINDOW", "Alt Gr + F5")))
    updateRowLocks(page)
    InGameMenuSettingsFrame.updateAlternatingElements(nil, page.settingsLayout)
end

---Ends the editing session without applying it
function RMS_SettingsPage.reset()
    RMS_SettingsPage.saved = nil
    RMS_SettingsPage.pending = nil
end

---Ends the editing session, applying the changed settings
function RMS_SettingsPage.applyChanges()
    local saved, pending = RMS_SettingsPage.saved, RMS_SettingsPage.pending
    RMS_SettingsPage.reset()
    if pending == nil then
        return
    end

    -- changed group, or key of a setting outside any group
    local changed = {}
    local isShared, isPlayerChanged = false, false
    for _, setting in ipairs(SETTINGS) do
        local value = pending[setting.key]
        if value ~= saved[setting.key] then
            if setting.field ~= nil then
                RMS_Config.getSettingTable(setting)[setting.field] = value
            end
            changed[setting.group or setting.key] = true
            isShared = isShared or not (setting.isPersonal or setting.isPlayerSetting)
            isPlayerChanged = isPlayerChanged or setting.isPlayerSetting == true
        end
    end

    if isPlayerChanged then
        RMS_Config.savePlayerSettings()
    end

    if changed.debugWindow then
        RMS_DebugWindow.setOpen(pending.debugWindow, true)
    end
    if changed.MAINTENANCE then
        RealisticMechanicalSystems.finishInstantServices()
    end
    if changed.WORKSHOP then
        RMS_Main:forceWorkshopUpdate(true)
    end
    if changed.DRIVETRAIN then
        RMS_Drivetrain.refreshAllParkBrakePedals()
        RMS_Drivetrain.claimFromOtherMod()
    end
    if isShared then
        RMS_SettingsSyncEvent.share()
    end
end


---Stores the value given to a row
-- @param integer state state of the option
-- @param table option option element of the row
function RMS_InGameMenuFrame:onClickRmsOption(state, option)
    local setting = self.rmsSettings[option]
    local pending = RMS_SettingsPage.pending
    if setting.hours ~= nil then
        pending[setting.key] = getStepValue(setting, state)
    else
        pending[setting.key] = option:getIsChecked()
    end

    if setting.key == "openHour" or setting.key == "closeHour" then
        keepWorkshopHoursOrdered(self, setting.key)
    elseif setting.key == "baseServiceWear" then
        updateServiceTooltip(self)
    end
    updateRowLocks(self)
end

---Called on click on a padlock, which only shows the reason
function RMS_InGameMenuFrame:onClickLockedIcon()
end

---Keeps the focused padlock in view
-- @param table icon padlock focused
function RMS_InGameMenuFrame:onFocusLockedIcon(icon)
    self.settingsLayout:scrollToMakeElementVisible(icon)
end
