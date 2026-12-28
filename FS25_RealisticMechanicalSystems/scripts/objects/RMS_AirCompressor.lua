-- Copyright © 2026 Squallqt. All rights reserved.

---Air compressor on wheels, whose tank feeds the hose of a hand tool and whose motor fills it again
RMS_AirCompressor = {}

local savegameName = g_currentModName .. ".rmsAirCompressor"
local specName = "spec_" .. savegameName

local PRESSURE_BITS, PRESSURE_UNITS = 7, 10 -- tenths of a bar
local GAUGE_TOP, GAUGE_TURN = 12.41, math.rad(270) -- bar, rad
local MS_PER_SECOND = 1000
local LEAST_PUSH = 0.1 -- bar over the tyre, less leaves it the air of the pump alone

---Shows the pressure of the tank on its gauge, and the motor running or not
-- @param table compressor air compressor
-- @param boolean? isLoading true while it loads, a motor then running having started before
local function show(compressor, isLoading)
    local spec = compressor[specName]
    if compressor.isClient then
        setRotation(spec.needle, 0, 0, -GAUGE_TURN * spec.pressure / GAUGE_TOP)
        if spec.isRunning ~= spec.wasRunning then
            spec.wasRunning = spec.isRunning
            local samples = spec.samples
            g_soundManager:stopSamples(samples)
            if spec.isRunning then
                if isLoading then
                    RMS_SoundManager.playSample(samples.work)
                else
                    RMS_SoundManager.playSample(samples.start)
                    RMS_SoundManager.playSample(samples.work, samples.start)
                end
                g_animationManager:startAnimations(spec.animationNodes)
            else
                RMS_SoundManager.playSample(samples.stop)
                g_animationManager:stopAnimations(spec.animationNodes)
            end
        end
    end
end

---Gives the tank a pressure and starts or stops the motor as its switch does, on the server
-- @param table compressor air compressor
-- @param float pressure pressure (bar)
local function setPressure(compressor, pressure)
    local spec, C = compressor[specName], RMS_Config.TYRES.AIR.TANK
    local isRunning = spec.isRunning
    if pressure <= C.low then
        isRunning = true
    elseif pressure >= C.high then
        isRunning = false
    end
    local isShown = isRunning ~= spec.isRunning
        or MathUtil.round(pressure * PRESSURE_UNITS) ~= MathUtil.round(spec.pressure * PRESSURE_UNITS)
    spec.pressure, spec.isRunning = math.clamp(pressure, 0, C.high), isRunning
    if isShown then
        compressor:raiseDirtyFlags(spec.dirtyFlag)
        show(compressor)
    end
end

---
function RMS_AirCompressor.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(PushHandTool, specializations)
end

---
function RMS_AirCompressor.initSpecialization()
    local schema, key = Vehicle.xmlSchema, "vehicle.rmsAirCompressor"
    schema:setXMLSpecializationType("RMSAirCompressor")
    schema:register(XMLValueType.NODE_INDEX, key .. "#outlet", "Outlet the hose of a hand tool plugs on")
    schema:register(XMLValueType.NODE_INDEX, key .. "#needle", "Needle of the gauge of the tank")
    AnimationManager.registerAnimationNodesXMLPaths(schema, key .. ".animationNodes")
    for _, name in ipairs({ "start", "work", "stop" }) do
        SoundManager.registerSampleXMLPaths(schema, key .. ".sounds", name)
    end
    schema:setXMLSpecializationType()
    local savegameKey = "vehicles.vehicle(?)." .. savegameName
    Vehicle.xmlSchemaSavegame:register(XMLValueType.FLOAT, savegameKey .. "#pressure", "Pressure of the tank, in bar")
    Vehicle.xmlSchemaSavegame:register(XMLValueType.BOOL, savegameKey .. "#isRunning", "Whether the motor fills the tank")
end

---
function RMS_AirCompressor.registerFunctions(vehicleType)
    SpecializationUtil.registerFunction(vehicleType, "getRMSAirOutlet", RMS_AirCompressor.getRMSAirOutlet)
    SpecializationUtil.registerFunction(vehicleType, "getRMSAirFlow", RMS_AirCompressor.getRMSAirFlow)
    SpecializationUtil.registerFunction(vehicleType, "drawRMSAir", RMS_AirCompressor.drawRMSAir)
end

---
function RMS_AirCompressor.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "showInfo", RMS_AirCompressor.showInfo)
end

---
function RMS_AirCompressor.registerEventListeners(vehicleType)
    for _, name in ipairs({ "onLoad", "onDelete", "onUpdate", "onReadStream", "onWriteStream", "onReadUpdateStream", "onWriteUpdateStream" }) do
        SpecializationUtil.registerEventListener(vehicleType, name, RMS_AirCompressor)
    end
end

---
function RMS_AirCompressor:onLoad(savegame)
    local spec, key = self[specName], "vehicle.rmsAirCompressor"
    spec.outlet = self.xmlFile:getValue(key .. "#outlet", nil, self.components, self.i3dMappings)
    spec.needle = self.xmlFile:getValue(key .. "#needle", nil, self.components, self.i3dMappings)
    spec.pressure, spec.isRunning, spec.wasRunning = RMS_Config.TYRES.AIR.TANK.high, false, false
    if savegame ~= nil then
        local savegameKey = savegame.key .. "." .. savegameName
        spec.pressure = savegame.xmlFile:getValue(savegameKey .. "#pressure", spec.pressure)
        spec.isRunning = savegame.xmlFile:getValue(savegameKey .. "#isRunning", spec.isRunning)
    end
    spec.dirtyFlag = self:getNextDirtyFlag()
    if self.isClient then
        spec.animationNodes = g_animationManager:loadAnimations(self.xmlFile, key .. ".animationNodes", self.components, self, self.i3dMappings)
        spec.samples = {}
        for name, loops in pairs({ start = 1, work = 0, stop = 1 }) do
            spec.samples[name] = g_soundManager:loadSampleFromXML(self.xmlFile, key .. ".sounds", name, self.baseDirectory, self.components,
                loops, AudioGroup.VEHICLE, self.i3dMappings, self)
        end
    end
    show(self, true)
end

---
function RMS_AirCompressor:onDelete()
    local spec = self[specName]
    if spec.samples ~= nil then
        g_soundManager:deleteSamples(spec.samples)
        g_animationManager:deleteAnimations(spec.animationNodes)
    end
end

---
function RMS_AirCompressor:saveToXMLFile(xmlFile, key, usedModNames)
    xmlFile:setValue(key .. "#pressure", self[specName].pressure)
    xmlFile:setValue(key .. "#isRunning", self[specName].isRunning)
end

---Returns the outlet the hose of a hand tool plugs on
-- @return entityId node node
function RMS_AirCompressor:getRMSAirOutlet()
    return self[specName].outlet
end

---Returns the free air it gives
-- @param float pressure pressure it goes to (bar)
-- @return float flow flow (l/min), the one of its pump once the tank is down to that pressure
function RMS_AirCompressor:getRMSAirFlow(pressure)
    local C = RMS_Config.TYRES.AIR
    return self[specName].pressure - pressure > LEAST_PUSH and C.COMPRESSOR_FLOW or C.TANK.flow
end

---Takes air from the tank, on the server
-- @param float air air asked for (bar l)
-- @param float pressure pressure it goes to (bar)
-- @return float given air given (bar l), none once the tank is down to that pressure
function RMS_AirCompressor:drawRMSAir(air, pressure)
    local spec, volume = self[specName], RMS_Config.TYRES.AIR.TANK.volume
    local given = math.min(air, math.max(spec.pressure - pressure, 0) * volume)
    setPressure(self, spec.pressure - given / volume)
    self:raiseActive()
    return given
end

---
function RMS_AirCompressor:onUpdate(dt)
    local spec = self[specName]
    if self.isServer and spec.isRunning then
        local C = RMS_Config.TYRES.AIR.TANK
        local elapsed = dt / MS_PER_SECOND * g_currentMission:getEffectiveTimeScale()
        setPressure(self, spec.pressure + RMS_TyrePressure.getRate(C.volume, C.flow) * elapsed)
        self:raiseActive()
    end
end

---Writes the pressure of the tank and whether the motor runs
-- @param table spec compressor specialization
-- @param integer streamId stream id
local function writeState(spec, streamId)
    streamWriteUIntN(streamId, MathUtil.round(spec.pressure * PRESSURE_UNITS), PRESSURE_BITS)
    streamWriteBool(streamId, spec.isRunning)
end

---Reads the pressure of the tank and whether the motor runs
-- @param table compressor air compressor
-- @param integer streamId stream id
-- @param boolean? isLoading true for a player who joins
local function readState(compressor, streamId, isLoading)
    local spec = compressor[specName]
    spec.pressure, spec.isRunning = streamReadUIntN(streamId, PRESSURE_BITS) / PRESSURE_UNITS, streamReadBool(streamId)
    show(compressor, isLoading)
end

---
function RMS_AirCompressor:onWriteStream(streamId, connection)
    writeState(self[specName], streamId)
end

---
function RMS_AirCompressor:onReadStream(streamId, connection)
    readState(self, streamId, true)
end

---
function RMS_AirCompressor:onWriteUpdateStream(streamId, connection, dirtyMask)
    if not connection:getIsServer()
        and streamWriteBool(streamId, bit32.band(dirtyMask, self[specName].dirtyFlag) ~= 0) then
        writeState(self[specName], streamId)
    end
end

---
function RMS_AirCompressor:onReadUpdateStream(streamId, timestamp, connection)
    if connection:getIsServer() and streamReadBool(streamId) then
        readState(self, streamId)
    end
end

---
function RMS_AirCompressor:showInfo(superFunc, box)
    superFunc(self, box)
    box:addLine(g_i18n:getText("rms_compressor_pressure"), string.format("%s %s", RMS_TyreWorkshop.formatPressure(self[specName].pressure),
        g_i18n:getText("rms_tyre_air_unit")))
end
