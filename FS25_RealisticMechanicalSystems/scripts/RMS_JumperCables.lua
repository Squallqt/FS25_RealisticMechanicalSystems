-- Copyright © 2026 Squallqt. All rights reserved.

---Jumper cables bridging the battery of a machine to another's
RMS_JumperCables = {}

local specName = "spec_" .. g_currentModName .. ".rmsJumperCables"
local modDirectory = g_currentModDirectory

RMS_JumperCables.WARNING_DURATION = 2200
RMS_JumperCables.REACH_WARNING = 2 -- m left
RMS_JumperCables.REACH_WARNING_DURATION = 250 -- ms, past the next look at the length left, for it not to blink
RMS_JumperCables.LOOK_INTERVAL = 100 -- ms, between two looks at the machine aimed at and at the length left
RMS_JumperCables.HAND_HEIGHT = 1 -- m
RMS_JumperCables.LEAVING = 1 -- m a machine goes, however slowly, before the clamps left at its foot take the others off it
RMS_JumperCables.GROUND_FILENAME = modDirectory .. "objects/jumperCables/clampsOnGround.i3d"
RMS_JumperCables.REFUSALS = { OUT_OF_REACH = "clampsTooFar", ELECTRIC_DONOR = "jumperElectricDonor", VOLTAGE = "jumperVoltage" }

---Returns the machine a machine is linked to by cables
-- @param table machine machine
-- @return table? linked machine linked, nil for none
local function getPowerLink(machine)
    local connection = machine.spec_RealisticMechanicalSystems.linkedPowerSource
    return type(connection) == "table" and connection.object or connection
end

---Tells whether two machines are linked to each other
-- @param table? machineA first machine
-- @param table? machineB second machine
-- @return boolean isLinked true when they are linked to each other
local function getAreLinked(machineA, machineB)
    if machineA == nil or machineB == nil then
        return false
    end
    machineA, machineB = machineA:getRootVehicle(), machineB:getRootVehicle()
    return machineA ~= machineB and getPowerLink(machineA) == machineB and getPowerLink(machineB) == machineA
end

---Returns the end of the cable between its red and its black strand, and where each of them comes in it
-- @param entityId parent node the end goes under
-- @param table tails end of each strand, its z axis along the cable
-- @param integer way 1 for an end the cable leaves, -1 for one it comes to
-- @return table cableEnd node and strands of the end
local function createCableEnd(parent, tails, way)
    local node = createTransformGroup("cableEnd")
    link(parent, node)
    local redX, redY, redZ = localToLocal(tails[1], parent, 0, 0, 0)
    local blackX, blackY, blackZ = localToLocal(tails[2], parent, 0, 0, 0)
    setTranslation(node, (redX + blackX) / 2, (redY + blackY) / 2, (redZ + blackZ) / 2)
    local redDirX, redDirY, redDirZ = localDirectionToLocal(tails[1], parent, 0, 0, way)
    local blackDirX, blackDirY, blackDirZ = localDirectionToLocal(tails[2], parent, 0, 0, way)
    setDirection(node, redDirX + blackDirX, redDirY + blackDirY, redDirZ + blackDirZ, 0, 1, 0)

    local strands = {}
    for index, tail in ipairs(tails) do
        local x, y, z = localToLocal(tail, node, 0, 0, 0)
        local dx, dy, dz = localDirectionToLocal(tail, node, 0, 0, way)
        strands[index] = { x = x, y = y, z = z, dx = dx, dy = dy, dz = dz }
    end
    return { node = node, strands = strands }
end

---Takes the clamps off a machine or off the ground
-- @param table? placed clamps placed there, nil for none
local function removeClamps(placed)
    if placed ~= nil then
        RMS_Utils.deleteNodes(placed.nodes)
    end
end

---Puts an end of the cable under a machine by its battery, its clamps out of sight in there
-- @param table machine clamped machine
-- @param integer way 1 for the cable to leave it, -1 for it to come to it
-- @return table placed nodes, machine and cable end
local function placeUnderMachine(machine, way)
    local posts, nodes, tails = RMS_BatteryPosts.get(machine), {}, {}
    for index, place in ipairs(posts.places) do
        nodes[index], tails[index] = RMS_BatteryPosts.createNode(place, posts.side), createTransformGroup("strandEnd")
        link(nodes[index], tails[index])
        setRotation(tails[index], math.pi, 0, 0)
    end
    local cableEnd = createCableEnd(nodes[1], tails, way)
    cableEnd.machine = machine
    return { nodes = nodes, machine = machine, cableEnd = cableEnd }
end

---Puts both free clamps on the ground at the foot of the battery of a machine, for cables put away with their other pair on it
-- @param table machine clamped machine
-- @return table placed nodes and cable end
local function placeOnGround(machine)
    local x, y, z, dx, dz = RMS_BatteryPosts.getFoot(machine)
    local file = g_i3DManager:loadI3DFile(RMS_JumperCables.GROUND_FILENAME, false, false)
    local node = getChildAt(file, 0)
    link(getRootNode(), node)
    delete(file)
    setTranslation(node, x, y, z)
    setDirection(node, dx, 0, dz, 0, 1, 0)
    local blackClamp, redClamp = getChildAt(node, 0), getChildAt(node, 1)
    return { nodes = { node }, cableEnd = createCableEnd(node, { getChildAt(redClamp, 1), getChildAt(blackClamp, 1) }, -1) }
end

---Shows the clamps in hand or on the ground, those put on a machine being out of sight, and the cable between them
-- @param table cables jumper cables
local function showCables(cables)
    local spec = cables[specName]
    setVisibility(spec.firstClamps, spec.machineA == nil)
    setVisibility(spec.secondClamps, spec.machineB == nil)
    for _, pair in ipairs(spec.pairs) do
        setVisibility(pair.coil, spec.machineA == nil and spec.machineB == nil)
    end
    if not cables.isClient then
        return
    end

    local first, second = spec.machineA or spec.machineB, nil
    if spec.machineA ~= nil and spec.machineB ~= nil then
        second = spec.machineB
    end
    local isHeld = second == nil and cables:getIsHeld()
    if first == spec.shownFirst and second == spec.shownSecond and isHeld == spec.isShownHeld then
        return
    end
    spec.shownFirst, spec.shownSecond, spec.isShownHeld = first, second, isHeld
    if spec.hose ~= nil then
        spec.hose:disconnect()
    end
    removeClamps(spec.placedFirst)
    removeClamps(spec.placedSecond)
    spec.placedFirst, spec.placedSecond = nil, nil
    if first == nil then
        return
    end

    spec.placedFirst = placeUnderMachine(first, 1)
    local inlet
    if second ~= nil then
        spec.placedSecond = placeUnderMachine(second, -1)
        inlet = spec.placedSecond.cableEnd
    elseif isHeld then
        inlet = spec.pairs[spec.machineA == nil and 1 or 2].cableEnd
        inlet.tool = cables
    else
        spec.placedSecond = placeOnGround(first)
        inlet = spec.placedSecond.cableEnd
    end
    if spec.hose == nil then
        spec.hose = RMS_Hose.new(RMS_Hose.KINDS.JUMPER)
    end
    spec.hose:connect(spec.placedFirst.cableEnd, inlet)
end

---Shows a warning to the local player
-- @param string textKey l10n key of the warning
-- @param any ... values of the format of the warning
local function warn(textKey, ...)
    g_currentMission:showBlinkingWarning(string.format(g_i18n:getText(textKey), ...), RMS_JumperCables.WARNING_DURATION)
end

---Puts the left clamp pair back on the cables
-- @param table spec cables specialization
local function putLeftPairBack(spec)
    link(spec.leftPairParent, spec.firstClamps)
    setTranslation(spec.firstClamps, unpack(spec.leftPairTranslation))
    setRotation(spec.firstClamps, unpack(spec.leftPairRotation))
end

---Plays the clamps put on or taken off, at the cables or at a clamped machine once these are put away
-- @param table cables jumper cables
-- @param table? sample sample
-- @param table? machine clamped machine
local function playClamps(cables, sample, machine)
    local node = cables[specName].raycastNode
    if machine ~= nil and not machine.isDeleted and not getEffectiveVisibility(node) then
        node = machine.rootNode
    end
    RMS_SoundManager.playSampleAt(sample, node)
end

---Sends a state of the cables to every player, the server included
-- @param table cables jumper cables
-- @param string state change of the cables
-- @param table? target machine clamped or unclamped
local function tell(cables, state, target)
    local spec = cables[specName]
    RMS_CableClampEvent.broadcastState(cables, state, target, spec.machineA, spec.machineB)
    if cables.isClient then
        cables:setRMSJumperCablesState(state, target, spec.machineA, spec.machineB)
    end
end

---Unlinks the clamped machines
-- @param table cables jumper cables
local function unclamp(cables)
    local spec = cables[specName]
    if getAreLinked(spec.machineA, spec.machineB) then
        spec.machineA:getRootVehicle():disconnectPowerSource(spec.machineB)
    end
    spec.machineA, spec.machineB = nil, nil
end

---Returns the length left on the cables from the hand of their carrier to the battery of a machine
-- @param table cables jumper cables in hand
-- @param table machine machine
-- @return float left length left (m), under 0 past their end
local function getLengthLeft(cables, machine)
    local x, y, z = getWorldTranslation(cables:getCarryingPlayer().rootNode)
    return RMS_Hose.KINDS.JUMPER.length
        - RMS_BatteryPosts.getLengthTo(machine, x, y + RMS_JumperCables.HAND_HEIGHT, z, RMS_JumperCables.HAND_HEIGHT)
end

---Returns the machine the carrier may clamp or unclamp
-- @param table cables jumper cables in hand
-- @return table? machine machine aimed at from the side of its battery, nil without any in reach
local function findMachine(cables)
    local machine = RMS_BatteryPosts.findMachine(cables:getCarryingPlayer())
    return machine ~= nil and getLengthLeft(cables, machine) >= 0 and machine or nil
end

---Tells whether a machine is gone from where it stood when the cables clamped to it were put away
-- @param table cables jumper cables
-- @param table machine clamped machine
-- @return boolean isGone true once it is
local function getIsGone(cables, machine)
    local spec, x, _, z = cables[specName], getWorldTranslation(machine.rootNode)
    if cables:getIsHeld() then
        spec.standing = nil
        return false
    elseif spec.standing == nil or spec.standing.machine ~= machine then
        spec.standing = { machine = machine, x = x, z = z }
    end
    return MathUtil.vector2Length(x - spec.standing.x, z - spec.standing.z) > RMS_JumperCables.LEAVING
end

---Warns the carrier of the length left on cables clamped to one machine, the clamps coming off past their end
-- @param table cables jumper cables in hand
-- @param table machine clamped machine
local function updateReach(cables, machine)
    local left = -1
    if not machine.isDeleted then
        left = getLengthLeft(cables, machine)
    end

    if left < 0 then
        if cables.isServer then
            unclamp(cables)
            tell(cables, "clampsTakenOff", not machine.isDeleted and machine or nil)
        end
    elseif left < RMS_JumperCables.REACH_WARNING and RMS_Utils.getLocalCarrier(cables) ~= nil and not g_gui:getIsGuiVisible() then
        g_currentMission:showBlinkingWarning(string.format(g_i18n:getText("rms_cables_reach"), left),
            RMS_JumperCables.REACH_WARNING_DURATION, "rmsJumperCablesReach")
    end
end

---
function RMS_JumperCables.prerequisitesPresent(specializations)
    return true
end

---
function RMS_JumperCables.registerFunctions(handToolType)
    SpecializationUtil.registerFunction(handToolType, "clampRMSJumperCables", RMS_JumperCables.clampRMSJumperCables)
    SpecializationUtil.registerFunction(handToolType, "setRMSJumperCablesState", RMS_JumperCables.setRMSJumperCablesState)
end

---
function RMS_JumperCables.registerOverwrittenFunctions(handToolType)
    SpecializationUtil.registerOverwrittenFunction(handToolType, "attachToolToHand", RMS_JumperCables.attachToolToHand)
    SpecializationUtil.registerOverwrittenFunction(handToolType, "attachToolToCamera", RMS_JumperCables.putLeftPairBackFirst)
    SpecializationUtil.registerOverwrittenFunction(handToolType, "detachTool", RMS_JumperCables.putLeftPairBackFirst)
end

---
function RMS_JumperCables.registerEventListeners(handToolType)
    for _, name in ipairs({ "onLoad", "onDelete", "onUpdate", "onWriteStream", "onReadStream", "onHeldStart", "onHeldEnd",
        "onHandToolHolderChanged", "onRegisterActionEvents" }) do
        SpecializationUtil.registerEventListener(handToolType, name, RMS_JumperCables)
    end
end

---
function RMS_JumperCables:onLoad(xmlFile, baseDirectory)
    local spec = self[specName]
    ---Returns a node of the cables by its mapping
    -- @param string name i3d mapping
    -- @return entityId? node node
    local function node(name)
        return I3DUtil.indexToObject(self.components, name, self.i3dMappings)
    end
    spec.raycastNode = node("raycastNode")
    spec.heldGraphics, spec.storedGraphics = node("heldGraphics"), node("storedGraphics")
    setVisibility(spec.storedGraphics, false)
    spec.firstClamps, spec.secondClamps, spec.leftHandNode = node("firstClamps"), node("secondClamps"), node("leftHandNode")
    spec.leftPairParent = getParent(spec.firstClamps)
    spec.leftPairTranslation = { getTranslation(spec.firstClamps) }
    spec.leftPairRotation = { getRotation(spec.firstClamps) }
    spec.pairs = {}
    for index, name in ipairs({ "first", "second" }) do
        local tails = { node(name .. "RedEnd"), node(name .. "BlackEnd") }
        spec.pairs[index] = { coil = node(name .. "Coil"), cableEnd = createCableEnd(node(name .. "Clamps"), tails, -1) }
    end
    spec.machineA, spec.machineB = nil, nil
    spec.lookTime, spec.reachTime = 0, 0
    showCables(self)

    if self.isClient then
        local soundsFile = loadXMLFile("rmsJumperCablesSounds", modDirectory .. "sounds/rms_sounds.xml")
        spec.connectSample = g_soundManager:loadSampleFromXML(soundsFile, "sounds", "clampFastened", modDirectory, getRootNode(),
            1, AudioGroup.VEHICLE, nil, self)
        spec.disconnectSample = g_soundManager:loadSampleFromXML(soundsFile, "sounds", "clampReleased", modDirectory, getRootNode(),
            1, AudioGroup.VEHICLE, nil, self)
        delete(soundsFile)
    end
end

---
function RMS_JumperCables:onDelete()
    local spec = self[specName]
    -- also before onLoad when the game is left during loading
    if spec.pairs ~= nil then
        putLeftPairBack(spec)
        if spec.hose ~= nil then
            spec.hose:delete()
        end
        removeClamps(spec.placedFirst)
        removeClamps(spec.placedSecond)
    end
    if self.isServer then
        unclamp(self)
    end
    if self.isClient then
        g_soundManager:deleteSample(spec.connectSample)
        g_soundManager:deleteSample(spec.disconnectSample)
    end
end

---
function RMS_JumperCables:onWriteStream(streamId, connection)
    local spec = self[specName]
    NetworkUtil.writeNodeObject(streamId, spec.machineA)
    NetworkUtil.writeNodeObject(streamId, spec.machineB)
end

---
function RMS_JumperCables:onReadStream(streamId, connection)
    local idA, idB = NetworkUtil.readNodeObjectId(streamId), NetworkUtil.readNodeObjectId(streamId)
    RMS_Utils.applyOnceLoaded(self, { idA, idB }, function()
        local spec = self[specName]
        spec.machineA, spec.machineB = NetworkUtil.getObject(idA), NetworkUtil.getObject(idB)
        showCables(self)
        self:raiseActive()
    end)
end

---Holds the left clamp pair in the left hand of the character
-- @param function superFunc original function
-- @return boolean isAttached true once attached
function RMS_JumperCables:attachToolToHand(superFunc)
    local spec = self[specName]
    putLeftPairBack(spec)
    local isAttached = superFunc(self)
    local leftHand = self:getCarryingPlayer().graphicsComponent.model.thirdPersonLeftHandNode
    if isAttached and leftHand ~= nil then
        HandToolUtil.linkAndTransformRelativeToParent(spec.firstClamps, spec.leftHandNode, leftHand)
    end
    return isAttached
end

---Gives the left clamp pair back before the game moves the cables
-- @param function superFunc original function
-- @return any result what the game's function returns
function RMS_JumperCables:putLeftPairBackFirst(superFunc)
    putLeftPairBack(self[specName])
    return superFunc(self)
end

---Shows the stored or held cables, unclamping them once stored
-- @param table? holder new holder
-- @param table? lastHolder previous holder
function RMS_JumperCables:onHandToolHolderChanged(holder, lastHolder)
    local spec = self[specName]
    local isStored = holder ~= nil and holder:isa(HandToolHolder)
    setVisibility(spec.heldGraphics, not isStored)
    setVisibility(spec.storedGraphics, isStored)

    if isStored and self.isServer and (spec.machineA ~= nil or spec.machineB ~= nil) then
        unclamp(self)
        tell(self, "clampsTakenOff", nil)
    end
end

---
function RMS_JumperCables:onHeldStart()
    local spec = self[specName]
    showCables(self)
    if RMS_Utils.getLocalCarrier(self) ~= nil and spec.machineA ~= nil and spec.machineB ~= nil then
        warn("rms_cables_both_already_connected", spec.machineA:getFullName(), spec.machineB:getFullName())
    end
end

---
function RMS_JumperCables:onHeldEnd()
    showCables(self)
end

---Registers the key clamping a machine
function RMS_JumperCables:onRegisterActionEvents()
    if not self:getIsActiveForInput(true) then
        return
    end

    local spec = self[specName]
    local _, eventId = self:addActionEvent(InputAction.ACTIVATE_HANDTOOL, self, RMS_JumperCables.onAction, false, true, false, true, nil)
    g_inputBinding:setActionEventTextPriority(eventId, GS_PRIO_VERY_HIGH)
    g_inputBinding:setActionEventText(eventId, g_i18n:getText("rms_cables_action"))
    spec.actionEventId = eventId
end

---
function RMS_JumperCables:onAction(actionName, inputValue)
    local machine = findMachine(self)
    if machine == nil and RMS_BatteryPosts.findMachine(self:getCarryingPlayer()) ~= nil then
        warn("rms_cables_battery_too_far")
        return
    elseif machine == nil then
        machine = RMS_Utils.raycastMachine(self[specName].raycastNode)
        if machine ~= nil and not machine.spec_RealisticMechanicalSystems.isUntracked then
            g_currentMission:showBlinkingWarning(RMS_BatteryPosts.getSideText(machine), RMS_JumperCables.WARNING_DURATION)
        end
        return
    end
    if self.isServer then
        self:clampRMSJumperCables(machine)
    else
        RMS_CableClampEvent.sendRequest(self, machine)
    end
end

---Clamps a machine on the server: the first one, then a second fit to it
-- @param table? machine machine aimed at
function RMS_JumperCables:clampRMSJumperCables(machine)
    local spec = self[specName]
    local state
    if machine == nil then
        state = "clampsRefused"
    elseif machine == spec.machineA or machine == spec.machineB then
        -- unless these cables link both machines, the link of this one is that of other cables
        if getAreLinked(spec.machineA, spec.machineB) then
            spec.machineA:disconnectPowerSource()
        end
        if machine == spec.machineA then
            spec.machineA = nil
        else
            spec.machineB = nil
        end
        state = "clampsTakenOff"
    elseif spec.machineA == nil and spec.machineB == nil then
        spec.machineA = machine
        state = "clampsStarted"
    elseif spec.machineA ~= nil and spec.machineB ~= nil then
        state = "clampsBothUsed"
    else
        local first = spec.machineA or spec.machineB
        local isFit, reason = RMS_Electrical.getCanPairMachines(first, machine)
        if not isFit then
            state = RMS_JumperCables.REFUSALS[reason] or "clampsRefused"
        else
            first:connectPowerSource(machine)
            if spec.machineA == nil then
                spec.machineA = machine
            else
                spec.machineB = machine
            end
            state = "clampsJoined"
        end
    end
    tell(self, state, machine)
    -- the server watches the clamped machines, whoever carries the cables
    self:raiseActive()
end

---Shows and plays a state of the cables, told to their carrier
-- @param string state change of the cables
-- @param table? target machine clamped or unclamped
-- @param table? machineA machine on the left pair of clamps
-- @param table? machineB machine on the right pair of clamps
function RMS_JumperCables:setRMSJumperCablesState(state, target, machineA, machineB)
    local spec = self[specName]
    spec.machineA, spec.machineB = machineA, machineB
    showCables(self)

    if state == "clampsStarted" or state == "clampsJoined" then
        playClamps(self, spec.connectSample, target)
    elseif state == "clampsTakenOff" or state == "clampsPulledOff" then
        playClamps(self, spec.disconnectSample, target)
    end
    if RMS_Utils.getLocalCarrier(self) == nil then
        return
    end

    if (state == "clampsStarted" or state == "clampsJoined") and target ~= nil then
        warn("rms_cables_connected", target:getFullName())
    elseif state == "clampsTakenOff" and target ~= nil then
        warn("rms_cables_disconnected", target:getFullName())
    elseif state == "clampsPulledOff" then
        warn("rms_cables_auto_disconnected")
    elseif state == "clampsTooFar" then
        warn("rms_cables_is_too_far", target:getFullName(), (machineA or machineB):getFullName())
    elseif state == "clampsBothUsed" then
        warn("rms_cables_both_already_connected", machineA:getFullName(), machineB:getFullName())
    elseif state == "jumperElectricDonor" then
        warn("rms_cables_electric_donor")
    elseif state == "jumperVoltage" then
        warn("rms_cables_voltage_mismatch")
    elseif state == "clampsRefused" then
        warn("rms_cables_impossible_to_connect")
    end
end

---
function RMS_JumperCables:onUpdate(dt)
    local spec = self[specName]
    local player = RMS_Utils.getLocalCarrier(self)
    if player ~= nil and self:getIsHeld() and spec.actionEventId ~= nil then
        spec.lookTime = spec.lookTime + dt
        if spec.lookTime >= RMS_JumperCables.LOOK_INTERVAL then
            spec.lookTime = 0
            local machine = findMachine(self)
            local textKey = machine == nil and "rms_cables_action"
                or (machine == spec.machineA or machine == spec.machineB) and "rms_cables_disconnect" or "rms_cables_connect"
            g_inputBinding:setActionEventText(spec.actionEventId, g_i18n:getText(textKey))
        end
    end

    if self.isServer and spec.machineA ~= nil and spec.machineB ~= nil and not getAreLinked(spec.machineA, spec.machineB) then
        local machine = spec.machineA.isDeleted and spec.machineB or spec.machineA
        spec.machineA, spec.machineB = nil, nil
        tell(self, "clampsPulledOff", not machine.isDeleted and machine or nil)
    end

    local machine = spec.machineA or spec.machineB
    if machine ~= nil then
        self:raiseActive()
        if (spec.machineA == nil or spec.machineB == nil) and (self.isServer or player ~= nil) then
            spec.reachTime = spec.reachTime + dt
            if self.isServer and not machine.isDeleted
                and (math.abs(machine:getLastSpeed()) > RMS_Electrical.CABLE_PULL_SPEED or getIsGone(self, machine)) then
                spec.machineA, spec.machineB, spec.standing = nil, nil, nil
                tell(self, "clampsPulledOff", machine)
            elseif machine.isDeleted or self:getIsHeld() and spec.reachTime >= RMS_JumperCables.LOOK_INTERVAL then
                spec.reachTime = 0
                updateReach(self, machine)
            end
        end
    end
end
