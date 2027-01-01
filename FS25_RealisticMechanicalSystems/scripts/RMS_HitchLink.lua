-- Copyright © 2026 Squallqt. All rights reserved.

---Hoses of their own two machines of a hitch join without being attached to each other, plugged by hand
RMS_HitchLink = {}

local TRANSFER_WORD = "slurry"
local TRANSFER_REFUSAL = "rms_hitch_missing_transfer"

local links = {}
local NONE = {}

---Returns the links a vehicle is one of the two machines of
-- @param table vehicle vehicle
-- @return table entries links
local function getEntries(vehicle)
    return vehicle.spec_rmsHitch ~= nil and vehicle.spec_rmsHitch.links or NONE
end

---Returns the link of a hose
-- @param table vehicle vehicle the hose belongs to
-- @param integer index index of the hose among those of its own of the vehicle
-- @return table? link link, nil until the game has both machines in a hitch
local function find(vehicle, index)
    for _, link in ipairs(getEntries(vehicle)) do
        if link.vehicle == vehicle and link.index == index then
            return link
        end
    end
    return nil
end

---Tells whether the hose of a link is on the other machine
-- @param table link link
-- @return boolean isJoined true once plugged
function RMS_HitchLink.getIsJoined(link)
    return link.vehicle.spec_rmsHitch.linked[link.index] == true
end

---Returns the player who carries the hose of a link
-- @param table link link
-- @return integer? userId user id of the player, nil for a hose nobody carries
function RMS_HitchLink.getHolder(link)
    return link.vehicle.spec_rmsHitch.linkHolders[link.index]
end

---Returns the links whose hose belongs to a vehicle
-- @param table vehicle vehicle
-- @return table found links
function RMS_HitchLink.getLinks(vehicle)
    local found = {}
    for _, link in ipairs(getEntries(vehicle)) do
        if link.vehicle == vehicle then
            table.insert(found, link)
        end
    end
    return found
end

---Returns the plugged links of a vehicle, whichever of the two machines it is
-- @param table vehicle vehicle
-- @return table found links
function RMS_HitchLink.getPluggedLinks(vehicle)
    local found = {}
    for _, link in ipairs(getEntries(vehicle)) do
        if RMS_HitchLink.getIsJoined(link) then
            table.insert(found, link)
        end
    end
    return found
end

---Tells whether the hose of a link of a vehicle is off
-- @param table vehicle vehicle the hoses belong to
-- @return boolean hasOff true with one stowed or in a hand
function RMS_HitchLink.getHasOff(vehicle)
    for _, link in ipairs(getEntries(vehicle)) do
        if link.vehicle == vehicle and not RMS_HitchLink.getIsJoined(link) then
            return true
        end
    end
    return false
end

---Tells whether a machine fed through a link gets no oil
-- @param table vehicle vehicle
-- @return boolean isDry true while its hose is off, or the machine that feeds it gets none
function RMS_HitchLink.getIsDry(vehicle)
    for _, link in ipairs(getEntries(vehicle)) do
        if link.fed == vehicle and not (RMS_HitchLink.getIsJoined(link) and RMS_Hitch.getIsLive(link.feeder, RMS_Hitch.FAMILY.HYDRAULIC)) then
            return true
        end
    end
    return false
end

---Tells whether the game draws a hose of its own only once it is joined
-- @param table hose hose of its own of the game
-- @return boolean isBundle true for one that cannot be shown in a hand
local function getIsBundle(hose)
    for _, change in ipairs(hose.objectChanges) do
        for _, value in ipairs(change.values) do
            if value.name == "visibility" and value.active ~= nil and value.active[1] and value.inactive ~= nil and not value.inactive[1] then
                return true
            end
        end
    end
    return false
end

---Returns the family of a hose of its own that links two machines
-- @param table hose hose of its own of the game
-- @return integer family family
local function getFamily(hose)
    if string.find(string.lower(hose.type), TRANSFER_WORD, 1, true) ~= nil then
        return RMS_Hitch.FAMILY.TRANSFER
    end
    return RMS_Hitch.getCustomFamily(hose.type)
end

---Creates the link of a hose, its two ends shown unplugged
-- @param table vehicle vehicle the hose belongs to
-- @param integer index index of the hose among those of its own of the vehicle
-- @param table hose hose of its own of the game
-- @param table object other machine
-- @param table target socket of its own of the other machine
-- @return table entry link
local function create(vehicle, index, hose, object, target)
    local entry = { vehicle = vehicle, index = index, hose = hose, object = object, target = target, family = getFamily(hose),
        isBundle = getIsBundle(hose), length = MathUtil.vector3Length(unpack(hose.startTranslation)) }
    -- the hitch of the other machine may show its end as joined
    vehicle:disconnectCustomHoseNode(hose, target)
    entry.stowNode = createTransformGroup("rmsLinkStow")
    link(getParent(hose.node), entry.stowNode)
    setTranslation(entry.stowNode, getTranslation(hose.node))
    if entry.family == RMS_Hitch.FAMILY.HYDRAULIC then
        -- a machine without a hydraulic hose for the one it is attached to gets its oil through the link
        if not RMS_Hitch.getHasHose(object, entry.family) then
            entry.fed, entry.feeder = object, vehicle
        elseif not RMS_Hitch.getHasHose(vehicle, entry.family) then
            entry.fed, entry.feeder = vehicle, object
        end
    end
    return entry
end

---Tells whether a hose is plugged as soon as the game has both machines in a hitch
-- @param table vehicle vehicle the hose belongs to
-- @param integer index index of the hose among those of its own of the vehicle
-- @param table object other machine
-- @return boolean isJoined true for one saved plugged, or with the couplings not plugged by hand
local function getStartsJoined(vehicle, index, object)
    local spec = vehicle.spec_rmsHitch
    if spec.isFromSavegame and object.spec_rmsHitch.isFromSavegame and (spec.savedLinks == nil or spec.savedLinks[index]) then
        return true
    end
    return RMS_Hitch.getIsAuto(vehicle)
end

---Follows a hose of its own the game joins between two machines of a hitch
-- @param table hose hose of its own of the game
-- @param table target socket of its own of the other machine
-- @return boolean isJoined true when the game may join it
function RMS_HitchLink.follow(hose, target)
    local vehicle, object = hose.objectChangesTarget, target.objectChangesTarget
    if RMS_Hitch.getIsHandledByOtherMod() or RMS_Hitch.getIsLeftToGame(vehicle) or RMS_Hitch.getIsLeftToGame(object) then
        return true
    end
    local spec = vehicle.spec_rmsHitch
    local index = table.find(vehicle.spec_connectionHoses.customHoses, hose)
    if find(vehicle, index) == nil then
        local entry = create(vehicle, index, hose, object, target)
        table.insert(links, entry)
        table.insert(spec.links, entry)
        table.insert(object.spec_rmsHitch.links, entry)
        if vehicle.isServer then
            spec.linked[index] = getStartsJoined(vehicle, index, object)
            g_server:broadcastEvent(RMS_HitchLinkEvent.new(vehicle, index, spec.linked[index], 0, false), nil, nil, vehicle)
        elseif spec.linkHolders[index] ~= nil then
            RMS_HitchHand.hold(vehicle, hose, spec.linkHolders[index], entry)
        end
        RMS_Hitch.refreshLacking(vehicle)
        RMS_HitchAim.refresh()
    end
    return spec.linked[index] == true
end

---Plugs, stows or puts in the hand of a player the hose of a link, the way the server gives it
-- @param table vehicle vehicle the hose belongs to
-- @param integer index index of the hose among those of its own of the vehicle
-- @param boolean isJoined true once plugged
-- @param integer holderId user id of the player who carries the hose, 0 for none
-- @param boolean isGesture true for a hose a player has just plugged or unplugged by hand, heard at its socket
function RMS_HitchLink.set(vehicle, index, isJoined, holderId, isGesture)
    local spec = vehicle.spec_rmsHitch
    spec.linked[index], spec.linkHolders[index] = isJoined, holderId ~= 0 and holderId or nil
    local entry = find(vehicle, index)
    -- a player may be told before his own game has both machines attached
    if entry == nil then
        return
    end

    local hose, target = entry.hose, entry.target
    RMS_HitchHand.release(vehicle, hose)
    if isJoined and not hose.isActive then
        vehicle:connectCustomHoseNode(hose, target, entry.object)
    elseif not isJoined and hose.isActive then
        vehicle:disconnectCustomHoseNode(hose, target)
    end
    if holderId ~= 0 then
        RMS_HitchHand.hold(vehicle, hose, holderId, entry)
    end
    RMS_Hitch.refreshLacking(vehicle)
    if isGesture and vehicle.isClient then
        RMS_Hitch.playGesture(vehicle, entry.family, isJoined, getWorldTranslation(target.node))
    end
    RMS_HitchAim.refresh()
end

---Sets a link on the server and tells the players
-- @param table entry link
-- @param boolean isJoined true to plug its hose
-- @param integer? holderId user id of the player who carries the hose, nil for none
-- @param boolean? isGesture true for a hose a player has just plugged or unplugged by hand
local function share(entry, isJoined, holderId, isGesture)
    g_server:broadcastEvent(RMS_HitchLinkEvent.new(entry.vehicle, entry.index, isJoined, holderId or 0, isGesture == true), nil, nil, entry.vehicle)
    RMS_HitchLink.set(entry.vehicle, entry.index, isJoined, holderId or 0, isGesture == true)
end

---Takes, stows, plugs or unplugs the hose of a link a player asks for, on the server
-- @param table vehicle vehicle the hose belongs to
-- @param table player player who asks
-- @param integer index index of the hose among those of its own of the vehicle
-- @param integer action one of RMS_Hitch.ACTION
function RMS_HitchLink.request(vehicle, player, index, action)
    local entry = find(vehicle, index)
    if entry == nil or vehicle.spec_attachable.detachingInProgress or entry.object.spec_attachable.detachingInProgress then
        return
    end
    local ACTION = RMS_Hitch.ACTION
    local userId = player.userId
    local isJoined, holderId = RMS_HitchLink.getIsJoined(entry), RMS_HitchLink.getHolder(entry)
    local isCarrying = #RMS_HitchHand.getHeld(userId) > 0
    if action == ACTION.TAKE and not entry.isBundle and not isJoined and holderId == nil and not isCarrying then
        share(entry, false, userId)
    elseif action == ACTION.STOW and holderId == userId then
        share(entry, false)
    elseif action == ACTION.PLUG and not isJoined and (entry.isBundle or holderId == userId) then
        share(entry, true, nil, true)
    elseif action == ACTION.UNPLUG and isJoined and (entry.isBundle or not isCarrying) then
        share(entry, false, not entry.isBundle and userId or nil, true)
    end
end

---Plugs the hose of every link of a vehicle, on the server
-- @param table vehicle vehicle the hoses belong to
function RMS_HitchLink.joinAll(vehicle)
    for _, entry in ipairs(RMS_HitchLink.getLinks(vehicle)) do
        if not RMS_HitchLink.getIsJoined(entry) then
            share(entry, true)
        end
    end
end

---Stows the hoses of the links of a vehicle players carry, on the server
-- @param table vehicle vehicle the hoses belong to
-- @param integer? userId user id of the only player whose hose is stowed, nil for every player
function RMS_HitchLink.stowHeld(vehicle, userId)
    for _, entry in ipairs(RMS_HitchLink.getLinks(vehicle)) do
        local holderId = RMS_HitchLink.getHolder(entry)
        if holderId ~= nil and (userId == nil or holderId == userId) then
            share(entry, false)
        end
    end
end

---Forgets a link, its hose stowed
-- @param table entry link
local function forget(entry)
    local vehicle, index = entry.vehicle, entry.index
    local spec = vehicle.spec_rmsHitch
    table.removeElement(links, entry)
    table.removeElement(spec.links, entry)
    table.removeElement(entry.object.spec_rmsHitch.links, entry)
    RMS_HitchHand.release(vehicle, entry.hose)
    if entry.hose.isActive then
        vehicle:disconnectCustomHoseNode(entry.hose, entry.target)
    end
    delete(entry.stowNode)
    spec.linked[index], spec.linkHolders[index] = nil, nil
    RMS_Hitch.refreshLacking(vehicle)
    RMS_HitchAim.refresh()
end

---Forgets the links of a vehicle being detached or deleted
-- @param table vehicle vehicle
function RMS_HitchLink.forgetAll(vehicle)
    local entries = getEntries(vehicle)
    for place = #entries, 1, -1 do
        forget(entries[place])
    end
end

---Shows the sockets of the links of a vehicle as their hoses are, its hitch having drawn them joined
-- @param table vehicle vehicle
function RMS_HitchLink.showSockets(vehicle)
    for _, entry in ipairs(getEntries(vehicle)) do
        local owner = entry.target.objectChangesTarget
        ObjectChangeUtil.setObjectChanges(entry.target.objectChanges, RMS_HitchLink.getIsJoined(entry), owner, owner.setMovingToolDirty)
    end
end

---Forgets the links whose two machines have left their common hitch, and stops the folding of a machine that gets no oil
function RMS_HitchLink.update()
    for place = #links, 1, -1 do
        local entry = links[place]
        local foldable = entry.fed ~= nil and entry.fed.isServer and entry.fed.spec_foldable or nil
        if entry.vehicle.rootVehicle ~= entry.object.rootVehicle then
            forget(entry)
        elseif foldable ~= nil and foldable.foldMoveDirection ~= 0 and foldable.requiresPower and RMS_HitchLink.getIsDry(entry.fed) then
            entry.fed:setFoldState(0, false)
        end
    end
end

---Returns the plugged links of a vehicle as a savegame keeps them
-- @param table vehicle vehicle the hoses belong to
-- @return string? saved index of each plugged hose, nil without a link
function RMS_HitchLink.getSaved(vehicle)
    local found, joined = RMS_HitchLink.getLinks(vehicle), {}
    for _, entry in ipairs(found) do
        if RMS_HitchLink.getIsJoined(entry) then
            table.insert(joined, entry.index)
        end
    end
    if #found == 0 then
        return nil
    end
    return #joined > 0 and table.concat(joined, " ") or "-"
end

---Writes the links of a vehicle for a player who joins
-- @param table vehicle vehicle the hoses belong to
-- @param integer streamId stream id
function RMS_HitchLink.writeStream(vehicle, streamId)
    local found = RMS_HitchLink.getLinks(vehicle)
    streamWriteUInt8(streamId, #found)
    for _, entry in ipairs(found) do
        local holderId = RMS_HitchLink.getHolder(entry)
        streamWriteUInt8(streamId, entry.index)
        streamWriteBool(streamId, RMS_HitchLink.getIsJoined(entry))
        if streamWriteBool(streamId, holderId ~= nil) then
            User.streamWriteUserId(streamId, holderId)
        end
    end
end

---Reads the links of a vehicle, for a player who joins
-- @param table vehicle vehicle the hoses belong to
-- @param integer streamId stream id
function RMS_HitchLink.readStream(vehicle, streamId)
    for _ = 1, streamReadUInt8(streamId) do
        local index = streamReadUInt8(streamId)
        local isJoined = streamReadBool(streamId)
        local holderId = streamReadBool(streamId) and User.streamReadUserId(streamId) or 0
        RMS_HitchLink.set(vehicle, index, isJoined, holderId, false)
    end
end

---Tells whether a node belongs to a machine
-- @param table vehicle machine
-- @param entityId node node
-- @return boolean isOwn true for a component of the machine or a node below one
local function getIsNodeOf(vehicle, node)
    while node ~= 0 do
        for _, component in ipairs(vehicle.components) do
            if component.node == node then
                return true
            end
        end
        node = getParent(node)
    end
    return false
end

---Tells whether a tank is cut from a node it fills through: one on a machine whose transfer hose is off
-- @param table tank tank
-- @param entityId? node node
-- @return boolean isCut true while nothing comes through it
local function getIsNodeCut(tank, node)
    for _, entry in ipairs(getEntries(tank)) do
        if entry.family == RMS_Hitch.FAMILY.TRANSFER and not RMS_HitchLink.getIsJoined(entry) and node ~= nil and entityExists(node)
            and getIsNodeOf(entry.vehicle == tank and entry.object or entry.vehicle, node) then
            return true
        end
    end
    return false
end

---Tells whether a tank stands in a fill trigger by nodes it is cut from alone
-- @param table trigger fill trigger
-- @param table vehicle tank
-- @return boolean isCut true while nothing comes from that trigger
local function getIsFillCut(trigger, vehicle)
    local nodes = #getEntries(vehicle) > 0 and trigger.vehicleToFillUnitIndices[vehicle] or nil
    if nodes == nil then
        return false
    end
    for node in pairs(nodes) do
        if not getIsNodeCut(vehicle, node) then
            return false
        end
    end
    return true
end

---Tells whether a tank stands in a load trigger by nodes it is cut from alone
-- @param table trigger load trigger
-- @param table? vehicle tank
-- @param integer? fillUnitIndex fill unit of the tank
-- @return boolean isCut true while nothing comes from that trigger
local function getIsLoadCut(trigger, vehicle, fillUnitIndex)
    if vehicle == nil or #getEntries(vehicle) == 0 then
        return false
    end
    local isCut = false
    for node, fillable in pairs(trigger.fillableObjects) do
        if fillable.object == vehicle and fillable.fillUnitIndex == fillUnitIndex then
            if not getIsNodeCut(vehicle, node) then
                return false
            end
            isCut = true
        end
    end
    return isCut
end

---Tells the driver of a machine, on the server, that nothing goes through a hose left off
-- @param table vehicle machine that fills or empties
local function tellDriver(vehicle)
    local connection = vehicle:getOwnerConnection()
    local player = connection ~= nil and g_currentMission.playerSystem:getPlayerByConnection(connection) or nil
    if player ~= nil then
        RMS_Hitch.tell(player, TRANSFER_REFUSAL)
    end
end

---
function RMS_HitchLink.fillVehicle(trigger, superFunc, vehicle, delta, dt)
    if getIsFillCut(trigger, vehicle) then
        -- the game stops the filling at once
        tellDriver(vehicle)
        return 0
    end
    return superFunc(trigger, vehicle, delta, dt)
end

---
function RMS_HitchLink.runFill(activatable, superFunc)
    local vehicle = activatable.vehicle
    local fillTrigger = vehicle.spec_fillUnit.fillTrigger
    if not fillTrigger.isFilling then
        for _, trigger in ipairs(fillTrigger.triggers) do
            -- the game fills from the first one with something to give
            if trigger:getIsActivatable(vehicle) then
                if getIsFillCut(trigger, vehicle) then
                    RMS_Hitch.warnAtWheel(vehicle, TRANSFER_REFUSAL)
                    return
                end
                break
            end
        end
    end
    superFunc(activatable)
end

---Tells the driver of a tank a load trigger is about to fill through nodes it is cut from alone
-- @param table trigger load trigger
-- @return boolean isRefused true when the trigger may not fill it
local function refuseLoading(trigger)
    local isRefused = not trigger.isLoading and getIsLoadCut(trigger, trigger.validFillableObject, trigger.validFillableFillUnitIndex)
    if isRefused then
        RMS_Hitch.warnAtWheel(trigger.validFillableObject, TRANSFER_REFUSAL)
    end
    return isRefused
end

---
function RMS_HitchLink.toggleLoading(trigger, superFunc)
    if not refuseLoading(trigger) then
        superFunc(trigger)
    end
end

---
function RMS_HitchLink.onFillTypeSelection(trigger, superFunc, fillType)
    -- the hose may come off while the player chooses a product
    if not refuseLoading(trigger) then
        superFunc(trigger, fillType)
    end
end

---
function RMS_HitchLink.updateLoadTrigger(trigger, superFunc, dt)
    if trigger.isServer and trigger.isLoading and getIsLoadCut(trigger, trigger.currentFillableObject, trigger.fillUnitIndex) then
        tellDriver(trigger.currentFillableObject)
        trigger:setIsLoading(false)
    end
    superFunc(trigger, dt)
end

---Tells whether a discharge node reaches a tank by a node the tank is cut from
-- @param table? dischargeNode discharge node
-- @return boolean isCut true while nothing may go through
local function getIsDischargeCut(dischargeNode)
    return dischargeNode ~= nil and dischargeNode.dischargeObject ~= nil
        and getIsNodeCut(dischargeNode.dischargeObject, dischargeNode.dischargeShape)
end

---
function RMS_HitchLink.getCanDischargeToObject(vehicle, superFunc, dischargeNode)
    return not getIsDischargeCut(dischargeNode) and superFunc(vehicle, dischargeNode)
end

---
function RMS_HitchLink.getDischargeNodeAutomaticDischarge(vehicle, superFunc, dischargeNode)
    return not getIsDischargeCut(dischargeNode) and superFunc(vehicle, dischargeNode)
end

---
function RMS_HitchLink.getMovingToolMoveValue(vehicle, superFunc, movingTool)
    -- the server moves an arm by the last input a player sent, whatever came off since
    if movingTool.requiresPower and RMS_HitchLink.getIsDry(vehicle) then
        return 0
    end
    return superFunc(vehicle, movingTool)
end

---
function RMS_HitchLink.onDischargeTick(vehicle)
    -- a discharge cut on its way does not start again by itself with the hose back on
    if #links > 0 and vehicle.isServer and vehicle:getDischargeState() == Dischargeable.DISCHARGE_STATE_OBJECT
        and getIsDischargeCut(vehicle:getCurrentDischargeNode()) then
        tellDriver(vehicle)
        vehicle:setDischargeState(Dischargeable.DISCHARGE_STATE_OFF)
    end
end

---
function RMS_HitchLink.getDischargeNotAllowedWarning(vehicle, superFunc, dischargeNode)
    if getIsDischargeCut(dischargeNode) then
        return g_i18n:getText(TRANSFER_REFUSAL)
    end
    return superFunc(vehicle, dischargeNode)
end

FillTrigger.fillVehicle = Utils.overwrittenFunction(FillTrigger.fillVehicle, RMS_HitchLink.fillVehicle)
FillActivatable.run = Utils.overwrittenFunction(FillActivatable.run, RMS_HitchLink.runFill)
LoadTrigger.toggleLoading = Utils.overwrittenFunction(LoadTrigger.toggleLoading, RMS_HitchLink.toggleLoading)
LoadTrigger.onFillTypeSelection = Utils.overwrittenFunction(LoadTrigger.onFillTypeSelection, RMS_HitchLink.onFillTypeSelection)
LoadTrigger.update = Utils.overwrittenFunction(LoadTrigger.update, RMS_HitchLink.updateLoadTrigger)
Dischargeable.getCanDischargeToObject = Utils.overwrittenFunction(Dischargeable.getCanDischargeToObject, RMS_HitchLink.getCanDischargeToObject)
Dischargeable.getDischargeNodeAutomaticDischarge = Utils.overwrittenFunction(Dischargeable.getDischargeNodeAutomaticDischarge,
    RMS_HitchLink.getDischargeNodeAutomaticDischarge)
Cylindered.getMovingToolMoveValue = Utils.overwrittenFunction(Cylindered.getMovingToolMoveValue, RMS_HitchLink.getMovingToolMoveValue)
Dischargeable.onUpdateTick = Utils.prependedFunction(Dischargeable.onUpdateTick, RMS_HitchLink.onDischargeTick)
Dischargeable.getDischargeNotAllowedWarning = Utils.overwrittenFunction(Dischargeable.getDischargeNotAllowedWarning,
    RMS_HitchLink.getDischargeNotAllowedWarning)
