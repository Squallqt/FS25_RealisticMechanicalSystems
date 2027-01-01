-- Copyright © 2026 Squallqt. All rights reserved.

---Hoses carried by players, drawn from their machine to the hand
RMS_HitchHand = {}

local SLIP_REACH = 1.2 -- m past the length of a hose
local WARNING_MARGIN = 0.5 -- m before a hose slips out of the hand
local HAND_HEIGHT = 0.6 -- m above the root node of a player
local EYE_OFFSET = { 0.24, -0.3, -0.6 } -- m from the camera of the player who carries
local LINK_EYE_OFFSET = { 0.35, -0.5, -1 } -- m from that camera, for the hose of a link
local SPACING = 0.022 -- m between the plugs of one handful
local REACH_SHARE = 0.97 -- share of the length of a hose its drawn end stays within
local WARNING_INTERVAL = 500 -- ms

local held = {}
local warningTimer = WARNING_INTERVAL

---Returns the place of a carried hose among those carried
-- @param table vehicle implement
-- @param table hose hose of the game
-- @return integer? index index of its entry, nil for a hose nobody carries
local function find(vehicle, hose)
    for index, entry in ipairs(held) do
        if entry.vehicle == vehicle and entry.hose == hose then
            return index
        end
    end
    return nil
end

---Shows a hose in a hand: its end free of any socket, its plug on it
-- @param table entry carried hose
local function show(entry)
    local hose, vehicle = entry.hose, entry.vehicle
    entry.node = createTransformGroup("rmsHeldHose")
    link(getRootNode(), entry.node)
    if entry.link ~= nil then
        ObjectChangeUtil.setObjectChanges(hose.objectChanges, true, vehicle, vehicle.setMovingToolDirty)
        return
    end
    local adapterName = hose.adapterName or "DEFAULT"
    local adapter, reference = nil, nil
    if adapterName ~= "NONE" then
        adapter, reference = g_connectionHoseManager:getClonedAdapterNode(hose.type, adapterName, vehicle.customEnvironment)
    end
    if adapter ~= nil then
        if hose.adapterMaterial ~= nil then
            hose.adapterMaterial:apply(adapter, "connector_color_mat")
        end
        link(entry.node, adapter)
    end
    hose.targetNode = reference or entry.node
    hose.endStraightening, hose.endStraighteningDirection = hose.endStraighteningBase, hose.endStraighteningDirectionBase
    setVisibility(hose.visibilityNode, true)
    setShaderParameter(hose.hoseNode, "cv0", 0, 0, -hose.startStraightening, 1, false)
    ObjectChangeUtil.setObjectChanges(hose.objectChanges, true, vehicle, vehicle.setMovingToolDirty)
end

---Puts a hose a player carries in his hand, shown from the next frame
-- @param table vehicle implement
-- @param table hose hose of the game
-- @param integer userId user id of the player
-- @param table? link link of a hose that goes to another machine than the one ahead
function RMS_HitchHand.hold(vehicle, hose, userId, link)
    if find(vehicle, hose) ~= nil then
        return
    end
    local isLink = link ~= nil
    table.insert(held, { vehicle = vehicle, hose = hose, userId = userId, link = link, startNode = isLink and getParent(hose.node) or hose.hoseNode,
        length = isLink and link.length or hose.length })
end

---Takes a hose out of the hand that carries it, hidden until the game lays it on a socket
-- @param table vehicle implement
-- @param table hose hose of the game
function RMS_HitchHand.release(vehicle, hose)
    local index = find(vehicle, hose)
    if index == nil then
        return
    end
    local entry = table.remove(held, index)
    if entry.node == nil then
        return
    elseif entry.link ~= nil then
        vehicle:disconnectCustomHoseNode(hose, entry.link.target)
    else
        setVisibility(hose.visibilityNode, false)
        ObjectChangeUtil.setObjectChanges(hose.objectChanges, false, vehicle, vehicle.setMovingToolDirty)
        hose.targetNode = nil
    end
    delete(entry.node)
end

---Takes every hose of an implement out of the hands that carry them
-- @param table vehicle implement
function RMS_HitchHand.releaseAll(vehicle)
    for index = #held, 1, -1 do
        if held[index].vehicle == vehicle then
            RMS_HitchHand.release(vehicle, held[index].hose)
        end
    end
end

---Returns the hoses a player carries
-- @param integer userId user id of the player
-- @return table hoses implement and hose of each one
function RMS_HitchHand.getHeld(userId)
    local hoses = {}
    for _, entry in ipairs(held) do
        if entry.userId == userId then
            table.insert(hoses, entry)
        end
    end
    return hoses
end

---Stows every hose a player carries, on the server
function RMS_HitchHand.stowAll()
    local vehicles = {}
    for _, entry in ipairs(held) do
        vehicles[entry.vehicle] = true
    end
    for vehicle in pairs(vehicles) do
        RMS_Hitch.stowHeld(vehicle)
    end
end

---Returns where the hand that carries a hose is
-- @param table player player who carries
-- @param boolean isLink true for the hose of a link
-- @return float x x (world)
-- @return float y y (world)
-- @return float z z (world)
-- @return float sideX x of the direction the plugs of a handful are laid along (world)
-- @return float sideY y (world)
-- @return float sideZ z (world)
local function getHandPlace(player, isLink)
    if player == g_localPlayer and player.camera.isFirstPerson then
        local camera = getCamera()
        local x, y, z = localToWorld(camera, unpack(isLink and LINK_EYE_OFFSET or EYE_OFFSET))
        return x, y, z, localDirectionToWorld(camera, 1, 0, 0)
    end
    local model = player.graphicsComponent.model
    local x, y, z
    if model ~= nil and model.thirdPersonRightHandNode ~= nil then
        x, y, z = getWorldTranslation(model.thirdPersonRightHandNode)
    else
        x, y, z = localToWorld(player.rootNode, 0, HAND_HEIGHT, 0)
    end
    return x, y, z, localDirectionToWorld(player.rootNode, 1, 0, 0)
end

---Draws a carried hose from the implement to the hand, its end kept within its length
-- @param table entry carried hose
-- @param table hand x, y and z of the hand, then of the direction the plugs of a handful are laid along (world)
-- @param float rank place of its plug across the handful, 0 for the middle
local function follow(entry, hand, rank)
    local hose = entry.hose
    local x, y, z = hand[1] + hand[4] * rank * SPACING, hand[2] + hand[5] * rank * SPACING, hand[3] + hand[6] * rank * SPACING
    local startX, startY, startZ = getWorldTranslation(entry.startNode)
    local dx, dy, dz = x - startX, y - startY, z - startZ
    local distance = math.max(MathUtil.vector3Length(dx, dy, dz), 0.01)
    local reach = entry.length * REACH_SHARE
    if distance > reach then
        x, y, z = startX + dx / distance * reach, startY + dy / distance * reach, startZ + dz / distance * reach
    end
    setWorldTranslation(entry.node, x, y, z)
    -- the plug points away from the implement, nearly level
    setDirection(entry.node, dx / distance, dy / distance * 0.3 + 0.05, dz / distance, 0, 1, 0)
    if entry.link ~= nil then
        entry.vehicle:updateCustomHoseNode(hose, entry)
    else
        entry.vehicle:updateConnectionHose(hose, 0)
    end
end

---Tells how far past where a carried hose slips out of his hand its player stands
-- @param table entry carried hose
-- @param table player player who carries
-- @return float excess distance past that place (m), negative before it
local function getExcess(entry, player)
    local hose = entry.hose
    local distance
    if entry.link ~= nil then
        distance = math.min(RMS_HitchAim.getFlatDistance(entry.startNode, player.rootNode),
            RMS_HitchAim.getFlatDistance(entry.link.stowNode, player.rootNode))
    else
        distance = math.min(calcDistanceFrom(hose.hoseNode, player.rootNode), calcDistanceFrom(RMS_Hitch.getStowNode(hose), player.rootNode))
    end
    -- its length and an arm, and never nearer than its pictograms on the implement are reached from
    return distance - math.max(entry.length + SLIP_REACH, RMS_HitchAim.REACH)
end

---Follows the carried hoses: drawn, and stowed once their player has left, sits in a machine or walks too far
-- @param float dt time since the last frame (ms)
function RMS_HitchHand.update(dt)
    if #held == 0 then
        return
    end
    local isServer = g_currentMission:getIsServer()
    local counts, gone, slipped, isTaut = {}, {}, {}, false
    for _, entry in ipairs(held) do
        counts[entry.userId] = (counts[entry.userId] or 0) + 1
    end
    local ranks, hands = {}, {}
    for _, entry in ipairs(held) do
        local player = g_currentMission.playerSystem:getPlayerByUserId(entry.userId)
        ranks[entry.userId] = (ranks[entry.userId] or 0) + 1
        if isServer and (player == nil or player:getIsInVehicle()) then
            table.insert(gone, entry)
        elseif player ~= nil then
            if entry.vehicle.isClient then
                -- a hose stays stowed for a player who joins until he has the one who carries it
                if entry.node == nil then
                    show(entry)
                end
                hands[entry.userId] = hands[entry.userId] or { getHandPlace(player, entry.link ~= nil) }
                follow(entry, hands[entry.userId], ranks[entry.userId] - (counts[entry.userId] + 1) / 2)
            end
            if player == g_localPlayer and not entry.isLeaving then
                local excess = getExcess(entry, player)
                isTaut = isTaut or excess > -WARNING_MARGIN
                if excess > 0 then
                    entry.isLeaving = true
                    table.insert(slipped, entry)
                end
            end
        end
    end
    for _, entry in ipairs(gone) do
        RMS_Hitch.stowHeld(entry.vehicle, entry.userId)
    end
    for _, entry in ipairs(slipped) do
        if entry.link ~= nil then
            RMS_HitchLinkEvent.sendRequest(entry.vehicle, entry.link.index, RMS_Hitch.ACTION.STOW)
        else
            RMS_HitchHoseEvent.sendRequest(entry.vehicle, RMS_Hitch.ACTION.STOW, 0, entry.hose.index, 0)
        end
    end

    warningTimer = warningTimer + dt
    if isTaut and warningTimer >= WARNING_INTERVAL then
        warningTimer = 0
        g_currentMission:showBlinkingWarning(g_i18n:getText("rms_hitch_hose_taut"), WARNING_INTERVAL * 2)
    end
end
