-- Copyright © 2026 Squallqt. All rights reserved.

---Tyre inflator with its gauge, a valve or a trigger, that inflates on the air of its hose and lets air out too
RMS_TyreInflator = {}

local specName = "spec_" .. g_currentModName .. ".rmsTyreInflator"
local XML_KEY = "handTool.rmsTyreInflator"
local modDirectory = g_currentModDirectory

RMS_TyreInflator.WORK = { NONE = 0, INFLATE = 1, DEFLATE = 2, DONE = 3 }

local WORK = RMS_TyreInflator.WORK
local WARNING_DURATION = 2200 -- ms
local PRESSURE_STEP = 0.05 -- bar, half of what its gauge reads
local GAUGE_TURN = math.rad(270)
local MS_PER_SECOND = 1000
local WHIP_WAY_OUT, WHIP_FALL = 0.45, 1.2 -- m, share of its length
local WHIP_ASIDE = 0.04 -- share of its length
local WHIP_ABOVE_FLOOR, SHORTEST_WHIP = 0.03, 0.2 -- m
local WHIP_SWING_TIME, WIDEST_SWING = 90, 0.5 -- ms, share of its length
local LIMIT = RMS_Config.TYRES.AIR.INFLATOR_LIMIT -- bar
local ACTIONS = { [WORK.INFLATE] = "ACTIVATE_HANDTOOL", [WORK.DEFLATE] = "ACTIVATE_HANDTOOL_SECONDARY" }
local KEY_TEXTS = { [WORK.INFLATE] = "rms_inflator_inflate", [WORK.DEFLATE] = "rms_inflator_deflate" }
local STATE_KEYS = { [WORK.INFLATE] = "rms_inflator_inflating", [WORK.DEFLATE] = "rms_inflator_deflating" }

source(modDirectory .. "events/RMS_TyreInflatorEvent.lua")

---Shows a warning to the local player
-- @param string textKey l10n key of the warning
-- @param float? limit pressure of its figure (bar), the one of the limiter by default
local function warn(textKey, limit)
    g_currentMission:showBlinkingWarning(string.format(g_i18n:getText(textKey), RMS_TyreWorkshop.formatPressure(limit or LIMIT)), WARNING_DURATION)
end

---Returns the pressure the inflator goes up to, the one of its limiter or of the air it is given
-- @param table spec inflator specialization, its hose on a source
-- @return float top pressure (bar)
local function getTop(spec)
    return spec.hasLimiter and LIMIT or spec.line:getPressure()
end

---Tells whether a tyre holds more than the gauge of a kit may take
-- @param table spec inflator specialization
-- @param float pressure pressure of the tyre (bar)
-- @return boolean isBeyondGauge false for a gun
local function getIsBeyondGauge(spec, pressure)
    return spec.hasLimiter and pressure > spec.gaugeTop
end

---Tells whether the inflator does nothing to a tyre, and why
-- @param table spec inflator specialization
-- @param integer work RMS_TyreInflator.WORK asked for
-- @param table vehicle vehicle
-- @param table part tyre part of RMS_TyreWear
-- @param table tyre tyre of the part
-- @return boolean isRefused true when it does nothing
-- @return string? refusal l10n key of the reason, nil for a tyre already empty
local function getRefusal(spec, work, vehicle, part, tyre)
    if tyre.isRuined or tyre.leak == RMS_TyreAir.LEAK.STONE then
        return true, "rms_inflator_lost"
    end
    local pressure = RMS_TyreAir.getPressure(vehicle, part, tyre)
    if work == WORK.DEFLATE then
        if getIsBeyondGauge(spec, pressure) then
            return true, "rms_inflator_limit"
        end
        return pressure <= 0, nil
    elseif spec.hasLimiter and pressure > LIMIT - PRESSURE_STEP then
        return true, "rms_inflator_limit"
    end
    local refusal = spec.line:getRefusal()
    if refusal == nil and pressure > getTop(spec) - PRESSURE_STEP then
        refusal = "rms_inflator_source_reached"
    end
    return refusal ~= nil, refusal
end

---Says why the inflator does nothing to a tyre
-- @param table spec inflator specialization
-- @param string? refusal l10n key of the reason
-- @param integer work RMS_TyreInflator.WORK asked for
local function warnRefusal(spec, refusal, work)
    if refusal ~= nil then
        warn(refusal, work == WORK.DEFLATE and spec.gaugeTop or nil)
    end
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
    if spec.hasLimiter then
        return spec.sourceFlow * math.clamp((LIMIT - pressure) / (LIMIT - RMS_Config.TYRES.AIR.LIMITER_START), 0, 1)
    end
    return math.min(spec.sourceFlow, RMS_TyrePressure.getHoseFlow(pressure, getTop(spec)))
end

---Returns the pressure the gauge reads
-- @param table spec inflator specialization
-- @param float pressure pressure of the tyre (bar)
-- @return float shown pressure (bar), up to the one the inflator goes to with the valve open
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
    return math.clamp(before - C.ATMOSPHERE, pressure, math.max(pressure, getTop(spec)))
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
-- @param string? refusal l10n key of what ends the work
local function share(inflator, work, source, outlet, vehicle, part, tyre, refusal)
    local tyreIndex = tyre ~= nil and table.find(part.tyres, tyre) or nil
    RMS_TyreInflatorEvent.send(inflator, work, source, outlet, vehicle, part ~= nil and part.key or nil, tyreIndex,
        inflator[specName].number, refusal)
end

---Turns the needle of the gauge to a pressure, at its own speed
-- @param table spec inflator specialization
-- @param float pressure pressure (bar)
-- @param float dt time since the last frame (ms)
local function turnNeedle(spec, pressure, dt)
    local step = spec.gaugeTop * dt / MS_PER_SECOND
    local shown = spec.shownPressure + math.clamp(math.min(pressure, spec.gaugeTop) - spec.shownPressure, -step, step)
    if shown ~= spec.shownPressure then
        spec.shownPressure = shown
        setRotation(spec.needle, 0, 0, -GAUGE_TURN * shown / spec.gaugeTop)
    end
end

---Shows the whip hanging from the gun, or wound on the compressor the gun is stored on
-- @param table whip whip of the gun
-- @param boolean isHeld true for a gun in hand
local function showWhip(whip, isHeld)
    setVisibility(whip.held, isHeld)
    setVisibility(whip.stored, not isHeld)
    whip.endX, whip.endZ = nil, nil
end

---Lets the whip hang from the gun, its end behind the moves of the player
-- @param table whip whip of the gun
-- @param entityId body node of the player, on the floor
-- @param float dt time since the last frame (ms)
local function hangWhip(whip, body, dt)
    local tube = whip.tube
    local x, y, z = getWorldTranslation(tube)
    local _, floor, _ = getWorldTranslation(body)
    local length = math.clamp(y - floor - WHIP_ABOVE_FLOOR, SHORTEST_WHIP, whip.length)
    local outX, _, outZ = localDirectionToWorld(tube, 0, 0, 1)
    local restX, restZ = x + outX * length * WHIP_ASIDE, z + outZ * length * WHIP_ASIDE
    local late = math.exp(-dt / WHIP_SWING_TIME)
    local swingX, swingZ = ((whip.endX or restX) - restX) * late, ((whip.endZ or restZ) - restZ) * late
    local swing, widest = MathUtil.vector2Length(swingX, swingZ), length * WIDEST_SWING
    if swing > widest then
        swingX, swingZ, swing = swingX * widest / swing, swingZ * widest / swing, widest
    end
    local drop = math.sqrt(length ^ 2 - swing ^ 2)
    whip.endX, whip.endZ = restX + swingX, restZ + swingZ

    local dx, dy, dz = worldDirectionToLocal(tube, whip.endX - x, -drop, whip.endZ - z)
    local fallX, fallY, fallZ = worldDirectionToLocal(tube, swingX, -drop, swingZ)
    -- cv0 and cv4 only give the directions of the ends
    setShaderParameter(tube, "cv0", dx, dy, dz - 2 * WHIP_WAY_OUT, 0, false)
    setShaderParameter(tube, "cv3", dx, dy, dz, 0, false)
    setShaderParameter(tube, "cv4", 2 * WHIP_FALL * fallX, 2 * WHIP_FALL * fallY, 2 * WHIP_FALL * fallZ, 0, false)
    setWorldTranslation(whip.chuck, whip.endX, y - drop, whip.endZ)
    I3DUtil.setWorldDirection(whip.chuck, swingX, -drop, swingZ, localDirectionToWorld(body, 0, 0, 1))
end

---
function RMS_TyreInflator.prerequisitesPresent(specializations)
    return true
end

---
function RMS_TyreInflator.registerXMLPaths(schema)
    schema:setXMLSpecializationType("RMSTyreInflator")
    schema:register(XMLValueType.FLOAT, XML_KEY .. "#gaugeTop", "Top of its gauge, in bar")
    schema:register(XMLValueType.BOOL, XML_KEY .. "#hasLimiter", "Whether its limiter closes before the top of the source", false)
    schema:register(XMLValueType.BOOL, XML_KEY .. "#hasTrigger", "Whether the air goes through as long as the key is held, else until the next click", false)
    schema:register(XMLValueType.VECTOR_ROT, XML_KEY .. "#inflateRotation", "Rotation of the valve while it inflates")
    schema:register(XMLValueType.VECTOR_ROT, XML_KEY .. "#deflateRotation", "Rotation of the valve while it lets air out")
    schema:register(XMLValueType.FLOAT, XML_KEY .. "#whipLength", "Length its whip hangs by in hand, in m, for a gun with one")
    schema:setXMLSpecializationType()
end

---
function RMS_TyreInflator.registerFunctions(handToolType)
    for _, name in ipairs({ "setRMSTyreInflatorState", "getRMSTyreRefusal", "getRMSTyreAtWork", "leaveRMSTyre", "writeRMSTyreWork" }) do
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
    spec.work, spec.eventIds = WORK.NONE, {}
    spec.shownPressure, spec.flow, spec.sourceFlow, spec.number = 0, 0, 0, 0
    spec.gaugeTop = xmlFile:getValue(XML_KEY .. "#gaugeTop")
    spec.hasLimiter, spec.hasTrigger = xmlFile:getValue(XML_KEY .. "#hasLimiter", false), xmlFile:getValue(XML_KEY .. "#hasTrigger", false)
    spec.valveRotations = { [WORK.NONE] = { 0, 0, 0 }, [WORK.INFLATE] = xmlFile:getValue(XML_KEY .. "#inflateRotation", nil, true),
        [WORK.DEFLATE] = xmlFile:getValue(XML_KEY .. "#deflateRotation", nil, true) }
    local components, mappings = self.components, self.i3dMappings
    spec.needle = I3DUtil.indexToObject(components, "needle", mappings)
    spec.valve = I3DUtil.indexToObject(components, "valveHandle", mappings)
    spec.line = RMS_AirLine.new(self, I3DUtil.indexToObject(components, "hoseCoupler", mappings),
        mappings.brakeHead ~= nil and mappings.brakeHead.nodeId or nil)
    local whipLength = xmlFile:getValue(XML_KEY .. "#whipLength")
    if whipLength ~= nil then
        spec.whip = { length = whipLength }
        for field, name in pairs({ stored = "hoseStored", held = "hoseHeld", tube = "hoseTube", chuck = "hoseChuck" }) do
            spec.whip[field] = I3DUtil.indexToObject(components, name, mappings)
        end
        showWhip(spec.whip, false)
    end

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
-- @param string? refusal l10n key of what ends the work or refuses it, told to its player
function RMS_TyreInflator:setRMSTyreInflatorState(work, source, outletIndex, vehicle, partKey, tyreIndex, number, refusal)
    local spec = self[specName]
    local part = vehicle ~= nil and vehicle.spec_rmsTyreWear.partsByKey[partKey] or nil
    local tyre = part ~= nil and part.tyres[tyreIndex] or nil
    if work == WORK.DONE and number ~= spec.number then
        -- the player has gone on to another work since
        return
    end
    if refusal ~= nil and RMS_Utils.getLocalCarrier(self) ~= nil then
        warnRefusal(spec, refusal, spec.askedWork)
    end
    if work == WORK.DONE and spec.work == WORK.NONE then
        spec.isAsking = false
        return
    elseif (work == WORK.INFLATE or work == WORK.DEFLATE) and not self.isServer and RMS_Utils.getLocalCarrier(self) ~= nil
        and not (spec.isAsking and number == spec.number) then
        -- the player let go before the server granted it
        return
    end
    spec.isAsking = false
    if work == WORK.DONE or tyre == nil then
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
    setRotation(spec.valve, unpack(spec.valveRotations[work]))
    if self.isClient then
        RMS_SoundManager.setSamplePlaying(spec.inflateSample, work == WORK.INFLATE)
        RMS_SoundManager.setSamplePlaying(spec.deflateSample, work == WORK.DEFLATE)
    end
end

---Tells whether the inflator does nothing to a tyre a player asks for, and why, on the server
-- @param integer work RMS_TyreInflator.WORK asked for
-- @param table? vehicle vehicle, nil once it or the source of the air is gone
-- @param string partKey key of its tyre part in RMS_TyreWear
-- @param integer tyreIndex tyre of the part
-- @return boolean isRefused true when it does nothing
-- @return string? refusal l10n key of the reason, nil without any to tell
function RMS_TyreInflator:getRMSTyreRefusal(work, vehicle, partKey, tyreIndex)
    local part = vehicle ~= nil and vehicle.spec_rmsTyreWear.partsByKey[partKey] or nil
    local tyre = part ~= nil and part.tyres[tyreIndex] or nil
    if tyre == nil then
        return true, nil
    end
    return getRefusal(self[specName], work, vehicle, part, tyre)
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
    reading.workState = g_i18n:getText(STATE_KEYS[spec.work])
    reading.workDetail = g_i18n:getText(spec.hasTrigger and "rms_inflator_release" or "rms_inflator_read")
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
    local isRefused, refusal = getRefusal(spec, work, vehicle, part, tyre)
    -- a client reads rounded pressures: its server judges the work, an inflation once its hose is plugged
    local isAsking = g_server == nil and (work == WORK.DEFLATE or spec.line.source ~= nil)
    if isRefused and not isAsking then
        warnRefusal(spec, refusal, work)
        return
    end
    spec.number = spec.number + 1
    spec.askedWork, spec.isAsking = work, isAsking
    share(inflator, work, spec.line.source, spec.line.outletIndex, vehicle, part, tyre)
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

---Returns the work a key has set off, the server granting it yet or not
-- @param table spec inflator specialization
-- @return integer work RMS_TyreInflator.WORK
local function getKeyWork(spec)
    return spec.isAsking and spec.askedWork or spec.work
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
    local openWork = getKeyWork(spec)
    local isOpen = openWork ~= WORK.NONE
    local outletText = not isOpen and tyre == nil and spec.line:getOffer(player, dt) or nil
    for work, eventId in ipairs(spec.eventIds) do
        local text = work == WORK.INFLATE and outletText or nil
        if spec.hasTrigger then
            RMS_HeldKeys.set(ACTIONS[work], text == nil)
        end
        if isOpen then
            text = work == openWork and (spec.hasTrigger and KEY_TEXTS[work] or "rms_inflator_close") or nil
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
    if inflator.isServer and spec.work == WORK.DEFLATE and getIsBeyondGauge(spec, pressure) then
        -- someone else has inflated it since
        share(inflator, WORK.DONE, spec.line.source, spec.line.outletIndex, nil, nil, nil, "rms_inflator_limit")
        return
    end
    spec.flow = getFlow(spec, pressure)
    local reach = RMS_TyrePressure.getRate(volume, spec.flow) * dt / MS_PER_SECOND * g_currentMission:getEffectiveTimeScale()
    local source, isInflating = spec.line.source, spec.work == WORK.INFLATE
    local change = isInflating and math.clamp(getTop(spec) - pressure, 0, reach) or -math.min(pressure, reach)
    if inflator.isServer and isInflating and source.drawRMSAir ~= nil then
        change = source:drawRMSAir(change * volume, pressure, volume) / volume
    end
    if change ~= 0 then
        local move = inflator.isServer and RMS_TyreAir.addAir or RMS_TyreAir.foreseeAir
        move(spec.vehicle, spec.part, spec.tyre, change)
    end
    local left = isInflating and getTop(spec) - PRESSURE_STEP - pressure - change or pressure + change
    if left <= 0 and inflator.isServer then
        share(inflator, WORK.DONE, source, spec.line.outletIndex, nil, nil, nil,
            isInflating and not spec.hasLimiter and "rms_inflator_source_reached" or nil)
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
        if spec.whip ~= nil and self:getIsHeld() then
            hangWhip(spec.whip, self:getCarryingPlayer().graphicsComponent.graphicsRootNode, dt)
        end
    end
end

---
function RMS_TyreInflator:onRegisterActionEvents()
    if not self:getIsActiveForInput(true) then
        return
    end

    local spec = self[specName]
    for work, action in ipairs(ACTIONS) do
        local _, eventId = self:addActionEvent(action, self, RMS_TyreInflator.onAction, spec.hasTrigger, true, false, false, nil)
        g_inputBinding:setActionEventTextPriority(eventId, work == WORK.INFLATE and GS_PRIO_VERY_HIGH or GS_PRIO_HIGH)
        spec.eventIds[work] = eventId
    end
end

---
function RMS_TyreInflator:onAction(actionName, inputValue)
    local spec, player = self[specName], RMS_Utils.getLocalCarrier(self)
    local work, isLetGo = table.find(ACTIONS, actionName), inputValue == 0
    if player == nil then
        return
    elseif getKeyWork(spec) == work and isLetGo == spec.hasTrigger then
        share(self, WORK.NONE, spec.line.source, spec.line.outletIndex)
    elseif getKeyWork(spec) == WORK.NONE and not isLetGo then
        start(self, player, work)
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
function RMS_TyreInflator:onHeldStart()
    local whip = self[specName].whip
    if whip ~= nil then
        showWhip(whip, true)
    end
end

---
function RMS_TyreInflator:onHeldEnd()
    local whip = self[specName].whip
    if whip ~= nil then
        showWhip(whip, false)
    end
    if self[specName].hasTrigger and RMS_Utils.getLocalCarrier(self) ~= nil then
        for _, action in ipairs(ACTIONS) do
            RMS_HeldKeys.set(action, false)
        end
    end
    putAway(self)
end

---
function RMS_TyreInflator:onCarryingPlayerEnteredVehicle()
    putAway(self)
end
