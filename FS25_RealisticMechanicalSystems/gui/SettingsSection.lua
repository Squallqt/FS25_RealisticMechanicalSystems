-- Copyright © 2026 Squallqt. All rights reserved.

---Settings tab of the fleet menu
RMS_SettingsSection = {}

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
    return not (values.dealerIgnoresHours and values.mobileIgnoresHours and values.ownIgnoresHours)
end

---Tells whether the wear of the tyres is up to RMS
-- @return boolean isNeeded false while another mod wears them
local function hasTyreWear()
    return not RMS_TyreWear.getIsWornByOtherMod()
end

---Tells whether attaching by hand is up to RMS
-- @return boolean isNeeded false while another mod attaches by hand
local function hasHitch()
    return not RMS_Hitch.getIsHandledByOtherMod()
end

local SETTINGS = {
    { row = "rmsDebugWindow", key = "debugWindow", isPersonal = true },
    { row = "rmsDebugLog", key = "debugLog", field = "DETAILED_LOG" },
    { row = "rmsServiceWear", key = "serviceIntervalHours", group = "MACHINE", field = "SERVICE_INTERVAL_HOURS",
        hours = listHours({ { 1, 20, 1 }, { 22, 50, 2 }, { 55, 100, 5 }, { 200, 1000, 100 } }) },
    { row = "rmsConditionWear", key = "lifeMeterHours", group = "MACHINE", field = "LIFE_METER_HOURS",
        hours = listHours({ { 40, 200, 10 }, { 220, 500, 20 }, { 550, 1000, 50 }, { 2000, 10000, 1000 }, { 20000, 50000, 10000 } }) },
    { row = "rmsToolPowerEnabled", key = "toolPowerEnabled", group = "MACHINE", field = "REALISTIC_TOOL_POWER" },
    { row = "rmsTyreWearEnabled", key = "tyreWearEnabled", group = "TYRES", field = "ENABLED",
        isNeeded = hasTyreWear, lockReason = "rms_tyreWear_locked" },
    { row = "rmsHitchOnFoot", key = "hitchOnFoot", group = "HITCH", field = "ON_FOOT",
        isNeeded = hasHitch, lockReason = "rms_hitch_locked" },
    { row = "rmsManualCouplings", key = "manualCouplings", group = "HITCH", field = "MANUAL_COUPLINGS",
        isNeeded = hasHitch, lockReason = "rms_hitch_locked" },
    { row = "rmsHoseByHose", key = "hoseByHose", group = "HITCH", field = "HOSE_BY_HOSE",
        isNeeded = hasHitch, lockReason = "rms_hitch_locked" },
    { row = "rmsTrailerHoldEnabled", key = "trailerHoldEnabled", group = "TRAILER_HOLD", field = "ENABLED",
        isNeeded = hasHitch, lockReason = "rms_hitch_locked" },
    { row = "rmsExhaustSmokeEnabled", key = "exhaustSmokeEnabled", group = "EXHAUST", field = "ENABLED", isPlayerSetting = true },
    { row = "rmsInstantInspection", key = "inspectsAtOnce", group = "SERVICES", field = "IMMEDIATE_INSPECTION" },
    { row = "rmsInstantMaintenanceRepair", key = "instantMaintenanceRepair", group = "SERVICES", field = "IMMEDIATE_MAINTENANCE_REPAIR" },
    { row = "rmsInstantOverhaul", key = "instantOverhaul", group = "SERVICES", field = "IMMEDIATE_OVERHAUL" },
    { row = "rmsInstantRefill", key = "instantRefill", group = "SERVICES", field = "IMMEDIATE_REFILL" },
    { row = "rmsInstantTyres", key = "instantTyres", group = "SERVICES", field = "IMMEDIATE_TYRES" },
    { row = "rmsInstantBodywork", key = "instantBodywork", group = "SERVICES", field = "IMMEDIATE_BODYWORK" },
    { row = "rmsInstantRemap", key = "instantRemap", group = "SERVICES", field = "IMMEDIATE_REMAP" },
    { row = "rmsMobileWorkshopRestrictions", key = "mobileHasLimits", group = "WORKSHOPS",
        field = "MOBILE_LIMITS_ENABLED" },
    { row = "rmsDealerWorkshopAvailable", key = "dealerIgnoresHours", group = "WORKSHOPS", field = "DEALER_ALWAYS_OPEN" },
    { row = "rmsMobileWorkshopAvailable", key = "mobileIgnoresHours", group = "WORKSHOPS", field = "MOBILE_ALWAYS_OPEN" },
    { row = "rmsOwnWorkshopAvailable", key = "ownIgnoresHours", group = "WORKSHOPS", field = "OWN_ALWAYS_OPEN" },
    { row = "rmsWorkshopOpenHour", key = "opensAtHour", group = "WORKSHOPS", field = "OPENING_HOUR", hours = CLOCK_HOURS, isClock = true,
        isNeeded = hasWorkshopHours, lockReason = "rms_workshopHours_locked" },
    { row = "rmsWorkshopCloseHour", key = "closesAtHour", group = "WORKSHOPS", field = "CLOSING_HOUR", hours = CLOCK_HOURS, isClock = true,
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
    return setting.hours[state]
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
    local padlock = row:getDescendantByName("rowPadlock")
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
    local pending = RMS_SettingsSection.pending
    for option, setting in pairs(page.rmsSettings) do
        local reason
        if not isAdmin and not setting.isPlayerSetting then
            reason = "rms_setup_admin_required"
        elseif setting.isNeeded ~= nil and not setting.isNeeded(pending) then
            reason = setting.lockReason
        end
        setRowLock(option, reason)
    end
end

---Writes the oil change hours of each era in the service wear tooltip
-- @param table page settings frame
local function updateServiceTooltip(page)
    local hours = RMS_SettingsSection.pending.serviceIntervalHours
    local eraHours = {}
    -- eras run oldest first, the text lists them newest first, the recent one being the setting itself
    local eras = RMS_Config.SERVICE_HOURS_BY_YEAR
    for i = #eras - 1, 1, -1 do
        table.insert(eraHours, RMS_Utils.formatIntervalHours(RMS_Utils.getServiceIntervalHours(eras[i].engine, hours)))
    end
    page.serviceWearTooltip:setText(string.format(g_i18n:getText("rms_serviceSpacing_tooltip"), unpack(eraHours)))
end

---Keeps the opening hour before the closing one, moving the other
-- @param table page settings frame
-- @param string pickedKey key of the hour the player changed
local function keepWorkshopHoursOrdered(page, pickedKey)
    local pending = RMS_SettingsSection.pending
    if pending.opensAtHour < pending.closesAtHour then
        return
    end

    if pickedKey == "opensAtHour" then
        pending.opensAtHour = math.min(pending.opensAtHour, 22)
        pending.closesAtHour = pending.opensAtHour + 1
    else
        pending.closesAtHour = math.max(pending.closesAtHour, 1)
        pending.opensAtHour = pending.closesAtHour - 1
    end
    -- the clock rows start at 0:00
    page.rmsWorkshopOpenHour:setState(pending.opensAtHour + 1)
    page.rmsWorkshopCloseHour:setState(pending.closesAtHour + 1)
end

---Binds the rows of the layout to their settings, once with the frame
-- @param table page settings frame
function RMS_SettingsSection.initializeControls(page)
    page.rmsSettings = {}
    for _, setting in ipairs(SETTINGS) do
        local option = page[setting.row]
        page.rmsSettings[option] = setting
        if setting.hours ~= nil then
            local texts = {}
            for state, hours in ipairs(setting.hours) do
                texts[state] = setting.isClock and string.format("%02d:00", hours) or RMS_Utils.formatHours(hours)
            end
            option:setTexts(texts)
        end
    end
end

---Shows the settings tab, opening an editing session
-- @param table page settings frame
function RMS_SettingsSection.show(page)
    if RMS_SettingsSection.pending == nil then
        RMS_SettingsSection.saved = readSettings()
        RMS_SettingsSection.pending = readSettings()
    end

    local pending = RMS_SettingsSection.pending
    for option, setting in pairs(page.rmsSettings) do
        if setting.hours ~= nil then
            option:setState(getClosestState(setting, pending[setting.key]))
        else
            option:setIsChecked(pending[setting.key] and (setting.isNeeded == nil or setting.isNeeded(pending)), true)
            -- the game never moves the switch of a locked row
            option:update(0)
        end
    end

    updateServiceTooltip(page)
    page.debugWindowTooltip:setText(string.format(g_i18n:getText("rms_debugWindow_tooltip"),
        RMS_Utils.getPrimaryKeyboardInputText("RMS_TOGGLE_DEBUG_WINDOW", "Alt Gr + F5")))
    updateRowLocks(page)
    InGameMenuSettingsFrame.updateAlternatingElements(nil, page.settingRows)
end

---Ends the editing session without applying it
function RMS_SettingsSection.reset()
    RMS_SettingsSection.saved = nil
    RMS_SettingsSection.pending = nil
end

---Ends the editing session, applying the changed settings
function RMS_SettingsSection.applyChanges()
    local saved, edited = RMS_SettingsSection.saved, RMS_SettingsSection.pending
    RMS_SettingsSection.reset()
    if edited == nil then
        return
    end

    -- changed group, or key of a setting outside any group
    local changed = {}
    local isShared, isPlayerChanged = false, false
    for _, setting in ipairs(SETTINGS) do
        local value = edited[setting.key]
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
        RMS_DebugWindow.setOpen(edited.debugWindow)
    end
    if changed.SERVICES then
        RealisticMechanicalSystems.finishInstantServices()
    end
    if changed.WORKSHOPS then
        RMS_Main:forceWorkshopUpdate(true)
    end
    if changed.DRIVETRAIN then
        RMS_Drivetrain.refreshAllParkBrakePedals()
    end
    if changed.TYRES then
        RMS_TyreWear.refreshAll()
    end
    if changed.HITCH then
        RMS_Hitch.refreshAll()
    end
    if changed.TRAILER_HOLD then
        RMS_TrailerHold.refresh()
    end
    if isShared then
        RMS_SettingsSyncEvent.share()
    end
end


---Stores the value given to a row
-- @param integer state state of the option
-- @param table option option element of the row
function RMS_FleetPage:onClickRmsOption(state, option)
    local setting = self.rmsSettings[option]
    local pending = RMS_SettingsSection.pending
    if setting.hours ~= nil then
        pending[setting.key] = getStepValue(setting, state)
    else
        pending[setting.key] = option:getIsChecked()
    end

    if setting.key == "opensAtHour" or setting.key == "closesAtHour" then
        keepWorkshopHoursOrdered(self, setting.key)
    elseif setting.key == "serviceIntervalHours" then
        updateServiceTooltip(self)
    end
    updateRowLocks(self)
end

---
function RMS_FleetPage:onClickLockedIcon()
end

---
function RMS_FleetPage:onFocusLockedIcon(icon)
    self.settingRows:scrollToMakeElementVisible(icon)
end
