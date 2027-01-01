-- Copyright © 2026 Squallqt. All rights reserved.

---Readings of RMS on the screens and the lamps of a cab, through the dashboards of the game
RMS_CabDisplays = {}

local MAX_VOLTAGE = 30 -- V
local TRACTION_VOLTAGES = { ["50v"] = true, ["400v"] = true, ["800v"] = true }

---Returns the voltage of the circuit to one decimal, as the dashboard shows it
-- @param table vehicle vehicle
-- @return float voltage voltage (V)
local function readVoltage(vehicle)
    return math.floor(RMS_Electrical.getCircuitVoltage(vehicle) * 10 + 0.5) / 10
end

local VALUES = {
    { name = "lamp", idle = false, read = function(vehicle, dashboard)
        local color = RMS_Hud.readShownLamps(vehicle)[dashboard.rmsLamp] or "OFF"
        return color ~= "OFF" and (dashboard.rmsLampColor == nil or dashboard.rmsLampColor == color)
    end },
    { name = "fourWheelDrive", idle = false, needsPower = true, read = function(vehicle)
        return RMS_Drivetrain.getIsAvailable(vehicle) and RMS_Drivetrain.getHasCenterDifferential(vehicle)
            and RMS_Drivetrain.getIsFrontAxleDriven(vehicle)
    end },
    { name = "differentialLock", idle = false, needsPower = true, read = function(vehicle)
        return RMS_Drivetrain.getIsAvailable(vehicle) and RMS_Drivetrain.getState(vehicle).diffLockEngaged
    end },
    { name = "parkBrakeEngaged", idle = false, needsPower = true, read = RMS_Drivetrain.getIsParkBrakeEngaged },
    { name = "gearboxOilTemperature", idle = 0, needsPower = true, max = RMS_Config.THERMAL.OIL_GAUGE_MAX, read = function(vehicle)
        return RMS_Hud.getHasReading(vehicle, "transmission")
            and RMS_Hud.getGearboxOilTemperature(vehicle.spec_RealisticMechanicalSystems) or 0
    end },
    { name = "circuitVoltage", idle = 0, needsPower = true, max = MAX_VOLTAGE, read = readVoltage }
}

---Reads the lamp a dashboard of the XML asks for
-- @param table _ vehicle
-- @param table xmlFile XML file of the dashboard
-- @param string key path of the dashboard
-- @param table dashboard dashboard being loaded
-- @return boolean isLoaded false when RMS has no such lamp
local function loadLamp(_, xmlFile, key, dashboard)
    local name = xmlFile:getValue(key .. "#rmsLamp")
    dashboard.rmsLamp, dashboard.rmsLampColor = RMS_Api.LAMPS[name], xmlFile:getValue(key .. "#rmsLampColor")
    if dashboard.rmsLamp == nil then
        Logging.xmlWarning(xmlFile, "Unknown rmsLamp '%s' for dashboard '%s'", name, key)
        return false
    end
    return true
end

---Tells whether a dashboard writes figures
-- @param table dashboard dashboard
-- @return boolean isText true for figures, false for a needle, a bar or a lamp
local function getIsText(dashboard)
    return dashboard.displayTypeIndex == Dashboard.TYPES.TEXT
end

---Returns the lowest value of a needle or a bar, a figure having none
-- @param table _ vehicle
-- @param table dashboard dashboard
-- @return float? value value, nil for a figure
local function getMinValue(_, dashboard)
    return not getIsText(dashboard) and 0 or nil
end

---Gives the figures a cab writes for its battery the voltage of RMS, every other dashboard keeping its own value
-- @param table vehicle vehicle
-- @param table valueType value of the game or of DashboardLive
-- @param function getIsBattery tells whether a dashboard shows the battery of the circuit
local function showVoltage(vehicle, valueType, getIsBattery)
    local getOwnValue = valueType.getSourceValue
    valueType:setValue(vehicle, function(_, dashboard)
        if getIsText(dashboard) and getIsBattery(dashboard) and not vehicle.spec_RealisticMechanicalSystems.isUntracked then
            return readVoltage(vehicle)
        end
        return getOwnValue(valueType, dashboard)
    end)
end

local BATTERY_VALUES = {
    ["motorized.battery"] = function() return true end,
    ["dbl.base"] = function(dashboard)
        return string.lower(dashboard.dblCommand or "") == "battery" and not TRACTION_VOLTAGES[dashboard.dblOption]
    end
}

---Registers the values of RMS and their attributes for the XML files of vehicles and shared screens
-- @param table schema vehicle XML schema
function RMS_CabDisplays.registerXMLPaths(schema)
    local names = {}
    for _, value in ipairs(VALUES) do
        table.insert(names, value.name)
    end
    Dashboard.registerDashboardXMLPaths(schema, "vehicle.rms.dashboards", names)
    Dashboard.addDelayedRegistrationFunc(schema, function(cSchema, cKey)
        cSchema:register(XMLValueType.STRING, cKey .. "#rmsLamp", "Lamp of RMS")
        cSchema:register(XMLValueType.STRING, cKey .. "#rmsLampColor", "Only colour the dashboard lights for, any without it")
    end)
end

---Adds the values of RMS to those the dashboards of a vehicle may show
-- @param table vehicle vehicle
function RMS_CabDisplays.register(vehicle)
    for _, valueType in ipairs(vehicle.spec_dashboard.dashboardValueTypes) do
        local getIsBattery = BATTERY_VALUES[valueType.fullName]
        if getIsBattery ~= nil then
            showVoltage(vehicle, valueType, getIsBattery)
        end
        if valueType.fullName == "motorized.battery" then
            local gameMax = valueType:getMaxValue()
            valueType:setRange(0, function(_, dashboard)
                return getIsText(dashboard) and MAX_VOLTAGE or gameMax
            end)
        end
    end
    for _, value in ipairs(VALUES) do
        local valueType = DashboardValueType.new("rms", value.name)
        valueType:setValue(vehicle, function(_, dashboard)
            if vehicle.spec_RealisticMechanicalSystems.isUntracked or value.needsPower
                and not RMS_Hud.getIsPowered(vehicle:getMotorState(), RMS_Electrical.getIsUnpowered(vehicle)) then
                return value.idle
            end
            return value.read(vehicle, dashboard)
        end)
        if value.max ~= nil then
            valueType:setRange(getMinValue, value.max)
        elseif value.name == "lamp" then
            valueType:setAdditionalFunctions(loadLamp)
        end
        vehicle:registerDashboardValueType(valueType)
    end
end
