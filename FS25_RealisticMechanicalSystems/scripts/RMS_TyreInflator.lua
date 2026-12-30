-- Copyright © 2026 Squallqt. All rights reserved.

---Tyre inflator with its gauge, that inflates on the air of its hose and lets air out too
RMS_TyreInflator = {}

local specName = "spec_" .. g_currentModName .. ".rmsTyreInflator"
local modDirectory = g_currentModDirectory

RMS_TyreInflator.WORK = { NONE = 0, INFLATE = 1, DEFLATE = 2, DONE = 3 }

local WORK = RMS_TyreInflator.WORK
local WARNING_DURATION = 2200 -- ms
local PRESSURE_STEP = 0.05 -- bar, half of what its gauge reads
local GAUGE_TOP, GAUGE_TURN, GAUGE_SPEED = 4, math.rad(270), 4 -- bar, turn of its needle, bar/s
local VALVE_OPEN = math.rad(90)
local MS_PER_SECOND = 1000
local LIMIT = RMS_Config.TYRES.AIR.INFLATOR_LIMIT -- bar
local ACTIONS = { [WORK.INFLATE] = "ACTIVATE_HANDTOOL", [WORK.DEFLATE] = "ACTIVATE_HANDTOOL_SECONDARY" }
local KEY_TEXTS = { [WORK.INFLATE] = "rms_inflator_inflate", [WORK.DEFLATE] = "rms_inflator_deflate" }
local STATE_KEYS = { [WORK.INFLATE] = "rms_inflator_inflating", [WORK.DEFLATE] = "rms_inflator_deflating" }

source(modDirectory .. "events/RMS_TyreInflatorEvent.lua")

---Shows a warning to the local player, its figure being the limit of the inflator
-- @param string textKey l10n key of the warning
local function warn(textKey)
    g_currentMission:showBlinkingWarning(string.format(g_i18n:getText(textKey), RMS_TyreWorkshop.formatPressure(LIMIT)), WARNING_DURATION)
end

---Returns why the inflator does nothing to a tyre
-- @param table spec inflator specialization
-- @param integer work RMS_TyreInflator.WORK asked for
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return string? refusal l10n key of the reason, nil when it works
local function getRefusal(spec, work, vehicle, part, tyre)
    if tyre.isRuined or tyre.leak == RMS_TyreAir.LEAK.STONE then
        return "rms_inflator_lost"
    elseif work == WORK.DEFLATE then
        return nil
    elseif RMS_TyreAir.getPressure(vehicle, part, tyre) > LIMIT - PRESSURE_STEP then
        return "rms_inflator_limit"
    end
    return spec.line:getRefusal()
end

---Returns the free air that goes through the open valve
-- @param table spec inflator specialization, at work
-- @param float pressure pressure of the tyre (bar)
-- @return float flow flow (l/min), 0 without air to give
local function getFlow(spec, pressure)
    if spec.work == WORK.DEFLATE then
        return RMS_TyrePressure.getPurgeFlow(spec.tyre.volume)
    end
    spec.sourceFlow = spec.line:getFlow(pressure)
    return spec.sourceFlow * math.clamp((LIMIT - pressure) / (LIMIT - RMS_Config.TYRES.AIR.LIMITER_START), 0, 1)
end

---Returns the pressure the gauge reads
-- @param table spec inflator specialization
-- @param float pressure pressure of the tyre (bar)
-- @return float shown pressure (bar), up to the one of the limiter with the valve open
local function getShownPressure(spec, pressure)
    local C = RMS_Config.TYRES.AIR
    if spec.work == WORK.NONE then
        return pressure
    elseif spec.work == WORK.DEFLATE then
        return pressure * C.GAUGE_OUTFLOW
    end
    -- pressure before the valve of the tyre
    local ratio, after, before = C.CRITICAL_RATIO, pressure + C.ATMOSPHERE, spec.flow / spec.valveFlow
    if after > ratio * before then
        local a, b = (1 - ratio) ^ 2 - ratio ^ 2, ratio * after
        before = (math.sqrt(b ^ 2 + a * (after ^ 2 + (before * (1 - ratio)) ^ 2)) - b) / a
    end
    return math.clamp(before - C.ATMOSPHERE, pressure, math.max(pressure, LIMIT))
end

---Tells whether a tyre still stands at the end of the hose
-- @param table vehicle vehicle
-- @param table tyre tyre of RMS_TyreWear
-- @param table player player carrying the inflator
-- @return boolean isInReach false for a player who left it, or a vehicle gone
local function getIsInReach(vehicle, tyre, player)
    return not vehicle.isDeleted
        and calcDistanceFrom(tyre.visualPart.node, player.rootNode) < RMS_TyreAim.REACH + tyre.visualWheel.radius
end

---Sends what the inflator does through the server to every player
-- @param table inflator tyre inflator
-- @param integer work RMS_TyreInflator.WORK
-- @param table? source vehicle the hose hangs from, nil without a hose
-- @param integer? outlet index of its outlet
-- @param table? vehicle vehicle of the tyre at work
-- @param table? part tyre part of RMS_TyreWear
-- @param table? tyre tyre of the part
local function share(inflator, work, source, outlet, vehicle, part, tyre)
    local tyreIndex = tyre ~= nil and table.find(part.tyres, tyre) or nil
    RMS_TyreInflatorEvent.send(inflator, work, source, outlet, vehicle, part ~= nil and part.key or nil, tyreIndex,
        inflator[specName].number)
end

---Turns the needle of the gauge to a pressure, at its own speed
-- @param table spec inflator specialization
-- @param float pressure pressure (bar)
-- @param float dt time since the last frame (ms)
local function turnNeedle(spec, pressure, dt)
    local step = GAUGE_SPEED * dt / MS_PER_SECOND
    local shown = spec.shownPressure + math.clamp(math.min(pressure, GAUGE_TOP) - spec.shownPressure, -step, step)
    if shown ~= spec.shownPressure then
        spec.shownPressure = shown
        setRotation(spec.needle, 0, 0, -GAUGE_TURN * shown / GAUGE_TOP)
    end
end

---
function RMS_TyreInflator.prerequisitesPresent(specializations)
    return true
end

---
function RMS_TyreInflator.registerFunctions(handToolType)
    for _, name in ipairs({ "setRMSTyreInflatorState", "getRMSTyreAtWork", "leaveRMSTyre", "writeRMSTyreWork" }) do
        SpecializationUtil.registerFunction(handToolType, name, RMS_TyreInflator[name])
    end
end

---
function RMS_TyreInflator.registerEventListeners(handToolType)
    for _, name in ipairs({ "onLoad", "onDelete", "onUpdate", "onWriteStream", "onReadStream", "onHeldEnd", "onCarryingPlayerEnteredVehicle",
        "onRegisterActionEvents" }) do
        SpecializationUtil.registerEventListener(handToolType, name, RMS_TyreInflator)
    end
end

---
function RMS_TyreInflator:onLoad(xmlFile, baseDirectory)
    local spec = self[specName]
    spec.work, spec.eventIds = WORK.NONE, {}
    spec.shownPressure, spec.flow, spec.sourceFlow, spec.number = 0, 0, 0, 0
    local components, mappings = self.components, self.i3dMappings
    spec.needle = I3DUtil.indexToObject(components, "needle", mappings)
    spec.valve = I3DUtil.indexToObject(components, "valveHandle", mappings)
    spec.line = RMS_AirLine.new(self, I3DUtil.indexToObject(components, "hoseCoupler", mappings),
        I3DUtil.indexToObject(components, "brakeHead", mappings))

    if self.isClient then
        local soundsFile = loadXMLFile("rmsTyreInflatorSounds", modDirectory .. "sounds/rms_sounds.xml")
        for field, name in pairs({ inflateSample = "inflatorFlow", deflateSample = "inflatorPurge" }) do
            spec[field] = g_soundManager:loadSampleFromXML(soundsFile, "sounds", name, modDirectory, self.components, 0, AudioGroup.VEHICLE,
                self.i3dMappings, self)
        end
        delete(soundsFile)
    end
end

---
function RMS_TyreInflator:onDelete()
    local spec = self[specName]
    if spec.line ~= nil then
        spec.line:delete()
    end
    if self.isClient then
        g_soundManager:deleteSamples({ spec.inflateSample, spec.deflateSample })
    end
end

---
function RMS_TyreInflator:onWriteStream(streamId, connection)
    local spec = self[specName]
    RMS_TyreInflatorEvent.writeState(streamId, spec.work, spec.line.source, spec.line.outletIndex, spec.vehicle,
        spec.part ~= nil and spec.part.key or nil, spec.tyre ~= nil and table.find(spec.part.tyres, spec.tyre) or nil, spec.number)
end

---
function RMS_TyreInflator:onReadStream(streamId, connection)
    RMS_TyreInflatorEvent.readState(streamId, self, function(...)
        self:setRMSTyreInflatorState(...)
    end)
end

---Keeps what the inflator does, its hose hanging from the source
-- @param integer work RMS_TyreInflator.WORK, DONE to end the work of that number and no other
-- @param table? source vehicle the hose hangs from, nil without a hose
-- @param integer? outletIndex index of its outlet
-- @param table? vehicle vehicle of the tyre at work
-- @param string? partKey key of its tyre part in RMS_TyreWear
-- @param integer? tyreIndex tyre of the part
-- @param integer? number number of the last work, nil when it is known
function RMS_TyreInflator:setRMSTyreInflatorState(work, source, outletIndex, vehicle, partKey, tyreIndex, number)
    local spec = self[specName]
    local part = vehicle ~= nil and vehicle.spec_rmsTyreWear.partsByKey[partKey] or nil
    local tyre = part ~= nil and part.tyres[tyreIndex] or nil
    if work == WORK.DONE and (spec.work == WORK.NONE or number ~= spec.number) then
        -- the player has closed the valve or gone on to another work since
        return
    elseif work == WORK.DONE or tyre == nil then
        work, vehicle, part, tyre = WORK.NONE, nil, nil, nil
    end
    spec.line:plug(source, outletIndex)
    if self.isServer and spec.work ~= WORK.NONE and work ~= spec.work and not spec.vehicle.isDeleted then
        -- its pressure goes by steps to the players until then
        RMS_TyreWear.share(spec.vehicle)
    end
    if work ~= WORK.NONE then
        spec.kept = nil
    elseif spec.work ~= WORK.NONE then
        spec.kept = { vehicle = spec.vehicle, part = spec.part, tyre = spec.tyre }
    end
    spec.work, spec.vehicle, spec.part, spec.tyre, spec.number = work, vehicle, part, tyre, number or spec.number
    spec.valveFlow = tyre ~= nil and RMS_TyrePressure.getValveFlow(tyre.volume) or nil
    setRotation(spec.valve, 0, work ~= WORK.NONE and VALVE_OPEN or 0, 0)
    if self.isClient then
        RMS_SoundManager.setSamplePlaying(spec.inflateSample, work == WORK.INFLATE)
        RMS_SoundManager.setSamplePlaying(spec.deflateSample, work == WORK.DEFLATE)
    end
end

---Returns the tyre the inflator is on, the one at work or the last one
-- @return table? vehicle vehicle, nil without any
-- @return table? part tyre part of RMS_TyreWear
-- @return table? tyre tyre of the part
-- @return boolean isKept true for the last one, its valve closed
function RMS_TyreInflator:getRMSTyreAtWork()
    local spec = self[specName]
    local place = spec.kept or spec
    return place.vehicle, place.part, place.tyre, spec.kept ~= nil
end

---Takes the inflator off the last tyre
function RMS_TyreInflator:leaveRMSTyre()
    self[specName].kept = nil
end

---Writes on the card of a tyre what the inflator does to it
-- @param table reading reading of RMS_TyreWorkshop.readPart
function RMS_TyreInflator:writeRMSTyreWork(reading)
    local spec, air = self[specName], reading.air
    if spec.work == WORK.NONE then
        return
    end
    reading.workState, reading.workDetail = g_i18n:getText(STATE_KEYS[spec.work]), g_i18n:getText("rms_inflator_read")
    air.pressure, air.text = spec.shownPressure, RMS_TyreWorkshop.formatPressure(spec.shownPressure)
    air.name, air.level = "", 0
    air.effect, air.detail, air.advice = nil, nil, nil
end

---Starts a work on the tyre looked at or says why it does not, else plugs the hose on the outlet looked at or takes it off
-- @param table inflator tyre inflator
-- @param table player player carrying it
-- @param integer work RMS_TyreInflator.WORK the key asks for
local function start(inflator, player, work)
    local spec = inflator[specName]
    local vehicle, part, tyre = RMS_TyreAim.getTyre()
    if tyre == nil then
        local source, outletIndex = spec.line:findOutlet(player)
        if work == WORK.INFLATE and source ~= nil then
            if spec.line:getIsPlugged(source, outletIndex) then
                source, outletIndex = nil, nil
            end
            share(inflator, WORK.NONE, source, outletIndex)
        end
        return
    end
    local refusal = getRefusal(spec, work, vehicle, part, tyre)
    if refusal ~= nil then
        warn(refusal)
    elseif work == WORK.INFLATE or RMS_TyreAir.getPressure(vehicle, part, tyre) > 0 then
        spec.number = spec.number + 1
        share(inflator, work, spec.line.source, spec.line.outletIndex, vehicle, part, tyre)
    end
end

---Closes the valve once the tyre is out of reach or its air is gone
-- @param table inflator tyre inflator
-- @param table player player carrying it
local function followWork(inflator, player)
    local spec = inflator[specName]
    if getIsInReach(spec.vehicle, spec.tyre, player) then
        if spec.work == WORK.DEFLATE or spec.sourceFlow > 0 then
            return
        end
        warn(spec.line:getRefusal())
    end
    share(inflator, WORK.NONE, spec.line.source, spec.line.outletIndex)
end

---Offers what the keys do to the open valve, else to the tyre looked at, or to the outlet looked at
-- @param table spec inflator specialization
-- @param table player player carrying it
-- @param float dt time since the last frame (ms)
local function offer(spec, player, dt)
    if #spec.eventIds == 0 then
        return
    end
    local _, _, tyre = RMS_TyreAim.getTyre()
    local isOpen = spec.work ~= WORK.NONE
    local outletText = not isOpen and tyre == nil and spec.line:getOffer(player, dt) or nil
    for work, eventId in ipairs(spec.eventIds) do
        local text = work == WORK.INFLATE and outletText or nil
        if isOpen then
            text = work == spec.work and "rms_inflator_close" or nil
        elseif tyre ~= nil then
            text = KEY_TEXTS[work]
        end
        g_inputBinding:setActionEventActive(eventId, text ~= nil)
        if text ~= nil then
            g_inputBinding:setActionEventText(eventId, g_i18n:getText(text))
        end
    end
end

---Moves the air of the tyre at work, the server sending it to the players and ending the work once nothing goes through any more
-- @param table inflator tyre inflator
-- @param float dt time since the last frame (ms)
local function moveAir(inflator, dt)
    local spec = inflator[specName]
    local pressure, volume = RMS_TyreAir.getPressure(spec.vehicle, spec.part, spec.tyre), spec.tyre.volume
    spec.flow = getFlow(spec, pressure)
    local reach = RMS_TyrePressure.getRate(volume, spec.flow) * dt / MS_PER_SECOND * g_currentMission:getEffectiveTimeScale()
    local source, isInflating = spec.line.source, spec.work == WORK.INFLATE
    local change = isInflating and math.clamp(LIMIT - pressure, 0, reach) or -math.min(pressure, reach)
    if inflator.isServer and isInflating and source.drawRMSAir ~= nil then
        change = source:drawRMSAir(change * volume, pressure) / volume
    end
    if change ~= 0 then
        local move = inflator.isServer and RMS_TyreAir.addAir or RMS_TyreAir.foreseeAir
        move(spec.vehicle, spec.part, spec.tyre, change)
    end
    local left = isInflating and LIMIT - PRESSURE_STEP - pressure - change or pressure + change
    if left <= 0 and inflator.isServer then
        share(inflator, WORK.DONE, source, spec.line.outletIndex)
    end
end

---Returns the pressure its gauge reads, of the tyre at work, of the one the player looks at or of the last one at work
-- @param table spec inflator specialization
-- @param table? player player of this game carrying it, nil for another one
-- @return float pressure pressure (bar)
local function readGauge(spec, player)
    local vehicle, part, tyre = spec.vehicle, spec.part, spec.tyre
    if tyre == nil and player ~= nil then
        vehicle, part, tyre = RMS_TyreAim.getTyre()
        if tyre == nil and spec.kept ~= nil then
            vehicle, part, tyre = spec.kept.vehicle, spec.kept.part, spec.kept.tyre
        end
    end
    return tyre ~= nil and not vehicle.isDeleted and getShownPressure(spec, RMS_TyreAir.getPressure(vehicle, part, tyre)) or 0
end

---
function RMS_TyreInflator:onUpdate(dt)
    local spec, player = self[specName], RMS_Utils.getLocalCarrier(self)
    if spec.work ~= WORK.NONE and not spec.vehicle.isDeleted and (spec.line.source == nil or not spec.line.source.isDeleted) then
        moveAir(self, dt)
    end
    if player ~= nil and self:getIsHeld() then
        if spec.work ~= WORK.NONE then
            followWork(self, player)
        elseif spec.kept ~= nil and not getIsInReach(spec.kept.vehicle, spec.kept.tyre, player) then
            self:leaveRMSTyre()
        end
        if spec.line.source ~= nil and spec.line:follow() then
            share(self, WORK.NONE)
        end
        offer(spec, player, dt)
    end
    if self.isClient then
        turnNeedle(spec, readGauge(spec, player), dt)
        spec.line:update()
    end
end

---
function RMS_TyreInflator:onRegisterActionEvents()
    if not self:getIsActiveForInput(true) then
        return
    end

    local eventIds = self[specName].eventIds
    for work, action in ipairs(ACTIONS) do
        local _, eventId = self:addActionEvent(action, self, RMS_TyreInflator.onAction, false, true, false, false, nil)
        g_inputBinding:setActionEventTextPriority(eventId, work == WORK.INFLATE and GS_PRIO_VERY_HIGH or GS_PRIO_HIGH)
        eventIds[work] = eventId
    end
end

---
function RMS_TyreInflator:onAction(actionName)
    local spec, player = self[specName], RMS_Utils.getLocalCarrier(self)
    local work = table.find(ACTIONS, actionName)
    if player == nil then
        return
    elseif spec.work == WORK.NONE then
        start(self, player, work)
    elseif spec.work == work then
        share(self, WORK.NONE, spec.line.source, spec.line.outletIndex)
    end
end

---Stops an inflator and takes its hose off, after the states it still waits for
-- @param table inflator tyre inflator
local function putAway(inflator)
    RMS_Utils.applyOnceLoaded(inflator, {}, function()
        inflator:setRMSTyreInflatorState(WORK.NONE)
        inflator:leaveRMSTyre()
    end)
end

---
function RMS_TyreInflator:onHeldEnd()
    putAway(self)
end

---
function RMS_TyreInflator:onCarryingPlayerEnteredVehicle()
    putAway(self)
end
