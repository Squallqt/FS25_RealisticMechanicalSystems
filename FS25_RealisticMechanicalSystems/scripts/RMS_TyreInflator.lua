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
local STATE_KEYS = { [WORK.INFLATE] = "rms_inflator_inflating", [WORK.DEFLATE] = "rms_inflator_deflating" }

source(modDirectory .. "events/RMS_TyreInflatorEvent.lua")

---Returns a time to wait
-- @param integer seconds seconds
-- @return string text time in minutes and seconds
local function formatTime(seconds)
    if seconds < 60 then
        return string.format(g_i18n:getText("rms_inflator_seconds"), seconds)
    end
    return string.format(g_i18n:getText("rms_inflator_minutes"), math.floor(seconds / 60), seconds % 60)
end

---Shows a warning to the local player, its figure being the limit of the inflator
-- @param string textKey l10n key of the warning
local function warn(textKey)
    g_currentMission:showBlinkingWarning(string.format(g_i18n:getText(textKey), RMS_TyreWorkshop.formatPressure(LIMIT)), WARNING_DURATION)
end

---Returns the pressure a work stops at by itself: the one of roads or the lowest one of fields, then as far as the inflator goes
-- @param integer work RMS_TyreInflator.WORK
-- @param float pressure pressure of the tyre as the work starts (bar)
-- @param table tyre tyre of RMS_TyreWear
-- @return float goal pressure (bar)
local function getGoal(work, pressure, tyre)
    if work == WORK.INFLATE then
        local goal = math.min(tyre.roadPressure, LIMIT)
        return pressure < goal - PRESSURE_STEP and goal or LIMIT
    end
    local goal = tyre.fieldPressures[1]
    return pressure > goal + PRESSURE_STEP and goal or 0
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

---Returns how fast the inflator moves the pressure of a tyre
-- @param table spec inflator specialization, at work
-- @return float rate rate in game time (bar/s), 0 without air to give
local function getRate(spec)
    local volume = spec.tyre.volume
    if spec.work == WORK.INFLATE then
        return RMS_TyrePressure.getRate(volume, spec.line:getFlow(RMS_TyreAir.getPressure(spec.vehicle, spec.part, spec.tyre)))
    end
    return RMS_TyrePressure.getRate(volume, RMS_TyrePressure.getPurgeFlow(volume))
end

---Tells whether the tyre at work still stands at the end of the hose
-- @param table spec inflator specialization
-- @param table player player carrying the inflator
-- @return boolean isInReach false for a player who left it, or a vehicle gone
local function getIsInReach(spec, player)
    return not spec.vehicle.isDeleted
        and calcDistanceFrom(spec.tyre.visualPart.node, player.rootNode) < RMS_TyreAim.REACH + spec.tyre.visualWheel.radius
end

---Sends what the inflator does through the server to every player
-- @param table inflator tyre inflator
-- @param integer work RMS_TyreInflator.WORK
-- @param table? source vehicle the hose hangs from, nil without a hose
-- @param integer? outlet index of its outlet
-- @param float? goal pressure the work stops at (bar), nil without work
-- @param table? vehicle vehicle of the tyre at work
-- @param table? part tyre part of RMS_TyreWear
-- @param table? tyre tyre of the part
local function share(inflator, work, source, outlet, goal, vehicle, part, tyre)
    local tyreIndex = tyre ~= nil and table.find(part.tyres, tyre) or nil
    RMS_TyreInflatorEvent.send(inflator, work, source, outlet, goal, vehicle, part ~= nil and part.key or nil, tyreIndex,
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
    for _, name in ipairs({ "setRMSTyreInflatorState", "getRMSTyreAtWork", "writeRMSTyreWork" }) do
        SpecializationUtil.registerFunction(handToolType, name, RMS_TyreInflator[name])
    end
end

---
function RMS_TyreInflator.registerEventListeners(handToolType)
    for _, name in ipairs({ "onLoad", "onDelete", "onUpdate", "onWriteStream", "onReadStream", "onHeldStart", "onHeldEnd",
        "onCarryingPlayerEnteredVehicle", "onRegisterActionEvents" }) do
        SpecializationUtil.registerEventListener(handToolType, name, RMS_TyreInflator)
    end
end

---
function RMS_TyreInflator:onLoad(xmlFile, baseDirectory)
    local spec = self[specName]
    spec.work, spec.askedWork, spec.keysDown, spec.eventIds = WORK.NONE, WORK.NONE, {}, {}
    spec.shownPressure, spec.number = 0, 0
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
    RMS_TyreInflatorEvent.writeState(streamId, spec.work, spec.line.source, spec.line.outletIndex, spec.goal, spec.vehicle,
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
-- @param float? goal pressure the work stops at (bar), nil without work
-- @param table? vehicle vehicle of the tyre at work
-- @param string? partKey key of its tyre part in RMS_TyreWear
-- @param integer? tyreIndex tyre of the part
-- @param integer? number number of the last work, nil when it is known
function RMS_TyreInflator:setRMSTyreInflatorState(work, source, outletIndex, goal, vehicle, partKey, tyreIndex, number)
    local spec = self[specName]
    local part = vehicle ~= nil and vehicle.spec_rmsTyreWear.partsByKey[partKey] or nil
    local tyre = part ~= nil and part.tyres[tyreIndex] or nil
    if work == WORK.DONE and (spec.work == WORK.NONE or number ~= spec.number) then
        -- the player has let go or gone on to another work since
        return
    elseif work == WORK.DONE or tyre == nil then
        work, goal, vehicle, part, tyre = WORK.NONE, nil, nil, nil, nil
    end
    spec.line:plug(source, outletIndex)
    if self.isServer and spec.work ~= WORK.NONE and work ~= spec.work and not spec.vehicle.isDeleted then
        -- its pressure goes by steps to the players until then
        RMS_TyreWear.share(spec.vehicle)
    end
    spec.work, spec.goal, spec.vehicle, spec.part, spec.tyre, spec.number = work, goal, vehicle, part, tyre, number or spec.number
    setRotation(spec.valve, 0, work ~= WORK.NONE and VALVE_OPEN or 0, 0)
    if self.isClient then
        RMS_SoundManager.setSamplePlaying(spec.inflateSample, work == WORK.INFLATE)
        RMS_SoundManager.setSamplePlaying(spec.deflateSample, work == WORK.DEFLATE)
    end
end

---Returns the tyre the inflator is at work on, that stays the one shown wherever the player looks
-- @return table? vehicle vehicle, nil while it does nothing
-- @return table? part tyre part of RMS_TyreWear
-- @return table? tyre tyre of the part
function RMS_TyreInflator:getRMSTyreAtWork()
    local spec = self[specName]
    return spec.vehicle, spec.part, spec.tyre
end

---Writes on the card of a tyre what the inflator does to it
-- @param table reading reading of RMS_TyreWorkshop.readPart
function RMS_TyreInflator:writeRMSTyreWork(reading)
    local spec = self[specName]
    if spec.work == WORK.NONE then
        return
    end
    reading.workState = g_i18n:getText(STATE_KEYS[spec.work])
    local rate = getRate(spec) * g_currentMission:getEffectiveTimeScale()
    local left = math.abs(spec.goal - RMS_TyreAir.getPressure(spec.vehicle, spec.part, spec.tyre))
    if rate > 0 then
        reading.workDetail = string.format(g_i18n:getText("rms_inflator_time_left"), formatTime(math.ceil(left / rate)))
    end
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
    local refusal, pressure = getRefusal(spec, work, vehicle, part, tyre), RMS_TyreAir.getPressure(vehicle, part, tyre)
    if refusal ~= nil then
        warn(refusal)
    elseif work == WORK.INFLATE or pressure > 0 then
        spec.number = spec.number + 1
        share(inflator, work, spec.line.source, spec.line.outletIndex, getGoal(work, pressure, tyre), vehicle, part, tyre)
    end
end

---Starts what a key asks for as it goes down, inflating when one stands for both, and ends the work as it comes up
-- @param table inflator tyre inflator
-- @param table player player carrying it
local function followKeys(inflator, player)
    local spec = inflator[specName]
    local asked = spec.keysDown[ACTIONS[WORK.INFLATE]] and WORK.INFLATE or spec.keysDown[ACTIONS[WORK.DEFLATE]] and WORK.DEFLATE or WORK.NONE
    if asked == spec.askedWork then
        return
    end
    if spec.askedWork ~= WORK.NONE then
        share(inflator, WORK.NONE, spec.line.source, spec.line.outletIndex)
    end
    spec.askedWork = asked
    if asked ~= WORK.NONE then
        start(inflator, player, asked)
    end
end

---Ends the work once the tyre is out of reach or its air is gone
-- @param table inflator tyre inflator
-- @param table player player carrying it
local function followWork(inflator, player)
    local spec = inflator[specName]
    if getIsInReach(spec, player) then
        if getRate(spec) > 0 then
            return
        end
        warn(spec.line:getRefusal())
    end
    share(inflator, WORK.NONE, spec.line.source, spec.line.outletIndex)
end

---Offers what the keys do to the tyre looked at, or to the outlet looked at
-- @param table spec inflator specialization
-- @param table player player carrying it
-- @param float dt time since the last frame (ms)
local function offer(spec, player, dt)
    if #spec.eventIds == 0 then
        return
    end
    local _, _, tyre = RMS_TyreAim.getTyre()
    local text = tyre ~= nil and "rms_inflator_inflate" or spec.line:getOffer(player, dt)
    for work, action in pairs(ACTIONS) do
        local isOffered = tyre ~= nil or work == WORK.INFLATE and text ~= nil
        -- a key down is followed until it comes up
        g_inputBinding:setActionEventActive(spec.eventIds[work], isOffered or spec.keysDown[action] == true)
    end
    if text ~= nil then
        g_inputBinding:setActionEventText(spec.eventIds[WORK.INFLATE], g_i18n:getText(text))
    end
    RMS_HeldKeys.set(ACTIONS[WORK.INFLATE], tyre ~= nil)
end

---Moves the air of the tyre at work, the server sending it to the players and ending the work at its goal
-- @param table inflator tyre inflator
-- @param float dt time since the last frame (ms)
local function moveAir(inflator, dt)
    local spec = inflator[specName]
    local reach = getRate(spec) * dt / MS_PER_SECOND * g_currentMission:getEffectiveTimeScale()
    local pressure = RMS_TyreAir.getPressure(spec.vehicle, spec.part, spec.tyre)
    local left = spec.goal - pressure
    local change = spec.work == WORK.INFLATE and math.clamp(left, 0, reach) or math.clamp(left, -reach, 0)
    local isReached = math.abs(change) < reach
    local source = spec.line.source
    if inflator.isServer and spec.work == WORK.INFLATE and source.drawRMSAir ~= nil then
        local air = change * spec.tyre.volume
        local given = source:drawRMSAir(air, pressure)
        isReached, change = isReached and given == air, given / spec.tyre.volume
    end
    if change ~= 0 then
        local move = inflator.isServer and RMS_TyreAir.addAir or RMS_TyreAir.foreseeAir
        move(spec.vehicle, spec.part, spec.tyre, change)
    end
    if isReached and inflator.isServer then
        share(inflator, WORK.DONE, source, spec.line.outletIndex)
    end
end

---Returns the pressure its gauge reads, of the tyre at work or of the one the player looks at
-- @param table spec inflator specialization
-- @param table? player player of this game carrying it, nil for another one
-- @return float pressure pressure (bar)
local function readGauge(spec, player)
    local vehicle, part, tyre = spec.vehicle, spec.part, spec.tyre
    if tyre == nil and player ~= nil then
        vehicle, part, tyre = RMS_TyreAim.getTyre()
    end
    return tyre ~= nil and not vehicle.isDeleted and RMS_TyreAir.getPressure(vehicle, part, tyre) or 0
end

---
function RMS_TyreInflator:onUpdate(dt)
    local spec, player = self[specName], RMS_Utils.getLocalCarrier(self)
    if player ~= nil and self:getIsHeld() then
        followKeys(self, player)
        if spec.work ~= WORK.NONE then
            followWork(self, player)
        end
        if spec.line.source ~= nil and spec.line:follow() then
            share(self, WORK.NONE)
        end
        offer(spec, player, dt)
    end
    if spec.work ~= WORK.NONE and not spec.vehicle.isDeleted and (spec.line.source == nil or not spec.line.source.isDeleted) then
        moveAir(self, dt)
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
        local _, eventId = self:addActionEvent(action, self, RMS_TyreInflator.onAction, true, true, false, false, nil)
        g_inputBinding:setActionEventTextPriority(eventId, work == WORK.INFLATE and GS_PRIO_VERY_HIGH or GS_PRIO_HIGH)
        eventIds[work] = eventId
    end
    g_inputBinding:setActionEventText(eventIds[WORK.DEFLATE], g_i18n:getText("rms_inflator_deflate"))
end

---
function RMS_TyreInflator:onAction(actionName, inputValue)
    self[specName].keysDown[actionName] = inputValue > 0
end

---
function RMS_TyreInflator:onHeldStart()
    if RMS_Utils.getLocalCarrier(self) ~= nil then
        RMS_HeldKeys.set(ACTIONS[WORK.DEFLATE], true)
    end
end

---Stops an inflator and takes its hose off, after the states it still waits for
-- @param table inflator tyre inflator
local function putAway(inflator)
    RMS_Utils.applyOnceLoaded(inflator, {}, function()
        inflator:setRMSTyreInflatorState(WORK.NONE)
    end)
end

---
function RMS_TyreInflator:onHeldEnd()
    local spec = self[specName]
    spec.keysDown, spec.askedWork = {}, WORK.NONE
    if RMS_Utils.getLocalCarrier(self) ~= nil then
        RMS_HeldKeys.set(ACTIONS[WORK.INFLATE], false)
        RMS_HeldKeys.set(ACTIONS[WORK.DEFLATE], false)
    end
    putAway(self)
end

---
function RMS_TyreInflator:onCarryingPlayerEnteredVehicle()
    putAway(self)
end
