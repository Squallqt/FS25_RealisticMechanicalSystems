-- Copyright © 2026 Squallqt. All rights reserved.

---Air line of a hand tool: its hose, that the player plugs on the brakes of a tractor or on a compressor
RMS_AirLine = {}
local RMS_AirLine_mt = Class(RMS_AirLine)

local modDirectory = g_currentModDirectory

local FITTINGS_FILENAME = modDirectory .. "objects/tyreInflator/tyreInflator.i3d"
local OUTLET_REACH, OUTLET_DEPTH = 3, 0.7 -- m, m behind what the player looks at
local OUTLET_VIEW, OUTLET_AIM = math.cos(math.rad(25)), math.cos(math.rad(8)) -- looked towards, looked straight at
local OUTLET_INTERVAL = 100 -- ms
local OUTLET_BITS = 3
local VEHICLE_RANGE = 15 -- m
local REACH_WARNING, REACH_WARNING_DURATION = 2.5, 100 -- m left, ms

local lines = {} -- by hand tool

---Returns where a vehicle gives air: the red heads of its trailer brakes, or the outlet of a compressor
-- @param table vehicle vehicle
-- @return table outlets node of each, and the hose target of the game for a red head
local function getOutlets(vehicle)
    if vehicle.getRMSAirOutlet ~= nil then
        return { { node = vehicle:getRMSAirOutlet() } }
    end
    local outlets = {}
    for _, target in ipairs(vehicle.spec_connectionHoses ~= nil and vehicle.spec_connectionHoses.targetNodes or {}) do
        if string.lower(target.type) == "airdoublered" then
            table.insert(outlets, { node = g_connectionHoseManager:getSocketTarget(target.socket, target.node), target = target })
        end
    end
    return outlets
end

---Tells whether a vehicle may give air: a compressor, or a machine with an engine and what it tows
-- @param table vehicle vehicle
-- @return boolean givesAir false for a trailer left alone
local function getGivesAir(vehicle)
    return vehicle.getRMSAirOutlet ~= nil or vehicle.rootVehicle.getIsMotorStarted ~= nil
end

---Shows the head of the hose on the brakes of a tractor, but while a trailer hooked there has its own
-- @param table line air line, its hose hanging from a tractor
local function showHead(line)
    local target = line.outlet.target
    local isFree = target.connectedObject == nil
    if isFree ~= getVisibility(line.head) then
        setVisibility(line.head, isFree)
        if isFree then
            g_connectionHoseManager:openSocket(target.socket)
        end
    end
end

---Hangs the hose from its outlet, its head on the brakes of a tractor
-- @param table line air line
local function hangHose(line)
    local node, target = line.outlet.node, line.outlet.target
    if target ~= nil then
        line.head = clone(line.headNode, false, false, false)
        link(node, line.head)
        setTranslation(line.head, 0, 0, 0)
        setRotation(line.head, 0, 0, 0)
        setVisibility(line.head, false)
        showHead(line)
        node = getChildAt(line.head, 0)
    end
    if line.hose == nil then
        line.hose = RMS_AirHose.new()
    end
    line.hose:connect(node, getChildAt(line.coupler, 0), target == nil, line.tool)
    setVisibility(line.coupler, true)
    RMS_SoundManager.playSampleAt(line.plugSample, line.outlet.node)
end

---Takes the hose down, its head gone already with a vehicle sold
-- @param table line air line
local function takeHoseDown(line)
    line.hose:disconnect()
    if line.head ~= nil and entityExists(line.head) then
        delete(line.head)
        if line.outlet.target.connectedObject == nil then
            g_connectionHoseManager:closeSocket(line.outlet.target.socket)
        end
    end
    line.head = nil
    setVisibility(line.coupler, false)
    RMS_SoundManager.playSampleAt(line.unplugSample, line.outlet.node)
end

---Creates the air line of a hand tool
-- @param table tool hand tool
-- @param entityId coupler coupler of the hose on the tool, its inlet under it, or an empty node where it goes
-- @param entityId? headNode head to clone on the brakes of a tractor, nil for a tool whose file has neither
-- @param entityId? aimNode node the tool aims at a machine with, nil for a tool that does not
-- @return table self instance of the air line
function RMS_AirLine.new(tool, coupler, headNode, aimNode)
    local self = setmetatable({}, RMS_AirLine_mt)
    self.tool, self.aimNode, self.outletTime = tool, aimNode, 0
    lines[tool] = self
    if tool.isClient then
        if headNode == nil then
            local file, request = g_i3DManager:loadSharedI3DFile(FITTINGS_FILENAME, false, false)
            local place, inflator = coupler, getChildAt(file, 0)
            coupler, headNode = getChild(getChild(inflator, "graphics"), "hoseCoupler"), getChild(inflator, "brakeHead")
            link(place, coupler)
            link(place, headNode)
            delete(file)
            self.request = request
        end
        self.coupler, self.headNode = coupler, headNode
        setVisibility(coupler, false)

        local soundsFile = loadXMLFile("rmsAirLineSounds", modDirectory .. "sounds/rms_sounds.xml")
        for field, name in pairs({ plugSample = "airHosePlug", unplugSample = "airHoseUnplug" }) do
            self[field] = g_soundManager:loadSampleFromXML(soundsFile, "sounds", name, modDirectory, getRootNode(), 1, AudioGroup.VEHICLE,
                nil, tool)
        end
        delete(soundsFile)
    end
    return self
end

---Deletes the air line, its hose taken down
function RMS_AirLine:delete()
    lines[self.tool] = nil
    if self.tool.isClient then
        if self.source ~= nil then
            takeHoseDown(self)
        end
        if self.hose ~= nil then
            self.hose:delete()
        end
        g_soundManager:deleteSamples({ self.plugSample, self.unplugSample })
        if self.request ~= nil then
            g_i3DManager:releaseSharedI3DFile(self.request)
        end
    end
end

---Hangs the hose from an outlet, or takes it off
-- @param table? source vehicle of the outlet, nil to take it off
-- @param integer? outletIndex index of the outlet
function RMS_AirLine:plug(source, outletIndex)
    if self:getIsPlugged(source, outletIndex) then
        return
    end
    if self.tool.isClient and self.source ~= nil then
        takeHoseDown(self)
    end
    self.source, self.outletIndex = source, outletIndex
    self.outlet = source ~= nil and getOutlets(source)[outletIndex] or nil
    if self.tool.isClient and source ~= nil then
        hangHose(self)
    end
end

---Tells whether the hose hangs from an outlet
-- @param table? source vehicle of the outlet
-- @param integer? outletIndex index of the outlet
-- @return boolean isPlugged true for its own outlet, or for none without a hose
function RMS_AirLine:getIsPlugged(source, outletIndex)
    return source == self.source and outletIndex == self.outletIndex
end

---Tells whether the hose of another hand tool hangs from an outlet
-- @param table tool hand tool
-- @param table? source vehicle of the outlet
-- @param integer? outletIndex index of the outlet
-- @return boolean isTaken true once another hose hangs there
function RMS_AirLine.getIsTaken(tool, source, outletIndex)
    for other, line in pairs(lines) do
        if source ~= nil and other ~= tool and line:getIsPlugged(source, outletIndex) then
            return true
        end
    end
    return false
end

---Returns the outlet a player stands by and looks towards: a free one with air, or the one the hose hangs from
-- @param table player player
-- @return table? source vehicle of the outlet, nil without any
-- @return integer? outletIndex index of the outlet
function RMS_AirLine:findOutlet(player)
    local x, y, z, dx, dy, dz = player.targeter:getLastLookRay()
    if x == nil then
        return nil
    end
    -- bodywork or a wheel may stand before it
    local hit = player.targeter.closestTargetsByKey[PlayerInputComponent]
    local nearest, source, outletIndex = math.min(OUTLET_REACH, hit ~= nil and hit.distance + OUTLET_DEPTH or OUTLET_REACH), nil, nil
    local isAimedAt = false
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if vehicle.rootNode ~= nil and calcDistanceFrom(vehicle.rootNode, player.rootNode) < VEHICLE_RANGE
            and g_currentMission.accessHandler:canPlayerAccess(vehicle, player) then
            for index, outlet in ipairs(getOutlets(vehicle)) do
                local outletX, outletY, outletZ = getWorldTranslation(outlet.node)
                local distance = MathUtil.vector3Length(outletX - x, outletY - y, outletZ - z)
                local ahead = (outletX - x) * dx + (outletY - y) * dy + (outletZ - z) * dz
                if distance < nearest and ahead > distance * OUTLET_VIEW and (self:getIsPlugged(vehicle, index)
                    or getGivesAir(vehicle) and not RMS_AirLine.getIsTaken(self.tool, vehicle, index)) then
                    nearest, source, outletIndex = distance, vehicle, index
                    isAimedAt = ahead > distance * OUTLET_AIM and self:getIsPlugged(vehicle, index)
                end
            end
        end
    end
    if source ~= nil and self.source ~= nil and self.aimNode ~= nil and not isAimedAt then
        local machine = RMS_Utils.raycastMachine(self.aimNode)
        if machine ~= nil and machine ~= source then
            return nil
        end
    end
    return source, outletIndex
end

---Returns what the key does to the outlet a player looks at
-- @param table player player
-- @param float dt time since the last frame (ms)
-- @return string? textKey l10n key, nil without an outlet
function RMS_AirLine:getOffer(player, dt)
    self.outletTime = self.outletTime + dt
    if self.outletTime >= OUTLET_INTERVAL then
        self.outletTime = 0
        local source, outletIndex = self:findOutlet(player)
        self.offer = source ~= nil and (self:getIsPlugged(source, outletIndex) and "rms_hose_unplug" or "rms_hose_plug") or nil
    end
    return self.offer
end

---Returns the free air its source gives
-- @param float pressure pressure it goes to (bar)
-- @return float flow flow (l/min), 0 while the engine that feeds the brakes stands still
function RMS_AirLine:getFlow(pressure)
    local source = self.source
    if source.getRMSAirFlow ~= nil then
        return source:getRMSAirFlow(pressure)
    end
    local engine = source.rootVehicle
    return engine.getIsMotorStarted ~= nil and engine:getIsMotorStarted() and RMS_Config.TYRES.AIR.TRACTOR_FLOW or 0
end

---Returns why it gives no air
-- @return string? refusal l10n key of the reason, nil when it does
function RMS_AirLine:getRefusal()
    if self.source == nil or not getGivesAir(self.source) then
        return "rms_hose_missing"
    end
    return self:getFlow(0) == 0 and "rms_hose_engine_off" or nil
end

---Warns the player of the length left on the hose
-- @return boolean isPastEnd true for the hose to come off, its source gone too
function RMS_AirLine:follow()
    local left = self.source.isDeleted and -1 or RMS_Config.TYRES.AIR.HOSE_LENGTH - self.hose:getReach()
    if left >= 0 and left < REACH_WARNING and not g_gui:getIsGuiVisible() then
        g_currentMission:showBlinkingWarning(string.format(g_i18n:getText("rms_hose_reach"), left), REACH_WARNING_DURATION, "rmsAirHoseReach")
    end
    return left < 0
end

---Shows or hides the head on the brakes of a tractor as a trailer is hooked there or not
function RMS_AirLine:update()
    if self.head ~= nil and not self.source.isDeleted then
        showHead(self)
    end
end

---Writes an outlet
-- @param integer streamId stream id
-- @param table? source vehicle of the outlet, nil for none
-- @param integer? outletIndex index of the outlet
function RMS_AirLine.writeOutlet(streamId, source, outletIndex)
    if streamWriteBool(streamId, source ~= nil) then
        NetworkUtil.writeNodeObject(streamId, source)
        streamWriteUIntN(streamId, outletIndex, OUTLET_BITS)
    end
end

---Reads an outlet, a vehicle this game does not have yet left out
-- @param integer streamId stream id
-- @return table? source vehicle of the outlet, nil for none
-- @return integer? outletIndex index of the outlet
function RMS_AirLine.readOutlet(streamId)
    if not streamReadBool(streamId) then
        return nil, nil
    end
    local source, outletIndex = NetworkUtil.readNodeObject(streamId), streamReadUIntN(streamId, OUTLET_BITS)
    return source, source ~= nil and outletIndex or nil
end
