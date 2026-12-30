-- Copyright © 2026 Squallqt. All rights reserved.

---Hitch and coupling points a player on foot sees around him, and the one he looks at
RMS_HitchAim = {}

local INTERVAL = 250 -- ms
local VEHICLE_RANGE = 30 -- m
local RANGE = 7 -- m
local REACH = 3.2 -- m
local NEAR = 2 -- m
local AIM_RADIUS = 0.07 -- share of the screen height
local SIGHT_MARGIN = 0.75 -- m
local SIZE = { NEAR = 60, FAR = 30, LOOKED = 72 } -- reference pixels
local FAR_ALPHA = 0.5
local SPACING = 1.08 -- share of the size of two pictograms
local SPREAD_PASSES = 4
local RING_SHARE = 1.19 -- share of the pictogram the ring of a held key is drawn at
local NAME_SIZE = 17 -- reference pixels
local ACTION_SIZE = 15 -- reference pixels
local KEY_HEIGHT = 24 -- reference pixels
local KEY_GAP = 6 -- reference pixels
local TEXT_DROP = 0.36 -- share of a text size from its middle down to its baseline
local BLINK_TIME = 8000 -- ms
local BLINK_PERIOD = 360 -- ms
local ACTION = { ATTACH = 1, DETACH = 2, COUPLING = 3 }

local points, shown, timer = {}, {}, INTERVAL
local looked, held = nil, { time = 0, isConsumed = false }
local blink = { couplings = {}, endTime = 0 }
local overlays, glyph
local eventId
local sight = {}

---Creates the overlays from the loaded atlas
function RMS_HitchAim.createOverlays()
    overlays = {}
    for _, name in ipairs({ "threePoint", "hook", "pto", "hydraulic", "electric", "air", "topLink", "ring" }) do
        overlays[name] = g_overlayManager:createOverlay("rms_Hitch." .. name, 0, 0, 0, 0)
    end
    glyph = InputGlyphElement.new(g_inputDisplayManager, KEY_HEIGHT * g_pixelSizeScaledX, KEY_HEIGHT * g_pixelSizeScaledY)
    g_messageCenter:subscribe(MessageType.INPUT_MODE_CHANGED, RMS_HitchAim.readKey, RMS_HitchAim)
end

---Reads the key or the button of the points again
function RMS_HitchAim.readKey()
    glyph:setAction(InputAction.ATTACH)
end

---Deletes the overlays
function RMS_HitchAim.deleteOverlays()
    if overlays ~= nil then
        for _, overlay in pairs(overlays) do
            overlay:delete()
        end
        glyph:delete()
        g_messageCenter:unsubscribeAll(RMS_HitchAim)
        overlays, glyph = nil, nil
    end
end

---Searches the points again at the next frame
function RMS_HitchAim.refresh()
    timer = INTERVAL
end

---Forgets the points and the key held on one
function RMS_HitchAim.clear()
    if #points > 0 or looked ~= nil then
        points, shown, looked = {}, {}, nil
        held.time, held.isConsumed = 0, false
        RMS_HeldKeys.set(InputAction.ATTACH, false)
    end
end

---Tells whether the player looks at a point
-- @return boolean isLooking true when he does
function RMS_HitchAim.getIsLooking()
    return looked ~= nil
end

---
function sight:onHit(object)
    if getHasTrigger(object) then
        return true
    end
    self.isMet = true
    return false
end

---Tells whether a machine or a building stands between the eyes of the player and a place
-- @param table eyes x, y and z of the eyes (world)
-- @param float x place x (world)
-- @param float y place y (world)
-- @param float z place z (world)
-- @return boolean isHidden true when something stands before it
local function getIsHidden(eyes, x, y, z)
    local dx, dy, dz = x - eyes[1], y - eyes[2], z - eyes[3]
    local distance = MathUtil.vector3Length(dx, dy, dz)
    if distance <= SIGHT_MARGIN then
        return false
    end
    sight.isMet = false
    raycastAll(eyes[1], eyes[2], eyes[3], dx / distance, dy / distance, dz / distance, distance - SIGHT_MARGIN, "onHit", sight,
        RMS_Utils.WALL_MASK)
    return sight.isMet
end

---Adds the hitch and the couplings of an attached implement
-- @param table found points found
-- @param table vehicle implement
local function addCouplings(found, vehicle)
    local attacherVehicle, implement = RMS_Hitch.getHitch(vehicle)
    if implement == nil or RMS_Hitch.getIsLeftToGame(vehicle) then
        return
    end
    local joint = attacherVehicle:getAttacherJointByJointDescIndex(implement.jointDescIndex)
    local attachable = vehicle.spec_attachable
    -- a wagon of a train or a weight the game attaches by itself is never detached by hand
    if attachable.attacherJoint.allowsDetaching ~= false and not attachable.isAdditionalAttachment then
        table.insert(found, { vehicle = vehicle, node = joint.jointTransform, action = ACTION.DETACH, isDone = true, isHeld = true,
            picto = joint.jointType == AttacherJoints.JOINTTYPE_IMPLEMENT and "threePoint" or "hook", name = "rms_hitch_hitch" })
    end
    if not RMS_Hitch.getIsManual() then
        return
    end
    local needs = RMS_Hitch.getNeeds(vehicle, implement.inputJointDescIndex, attacherVehicle, implement.jointDescIndex)
    for family, name in ipairs(RMS_Hitch.FAMILY_NAMES) do
        if needs[family] then
            table.insert(found, { vehicle = vehicle, action = ACTION.COUPLING, family = family, picto = name, name = "rms_hitch_" .. name,
                node = RMS_Hitch.getCouplingNode(vehicle, attacherVehicle, implement, family) or joint.jointTransform,
                isDone = RMS_Hitch.getIsConnected(vehicle, family), isHeld = RMS_Hitch.getIsHeld(vehicle, family) })
        end
    end
end

---Tells whether an input attacher joint faces an attacher joint as the attach key of the game asks
-- @param table input input attacher joint of the game's list
-- @param table joint attacher joint
-- @return boolean isFacing true within the angle of the game
local function getIsFacing(input, joint)
    local axis = input.inputAttacherJoint.attachAngleLimitAxis
    local dx, dy, dz = localDirectionToLocal(input.node, joint.jointTransform, axis == 1 and 1 or 0, axis == 2 and 1 or 0,
        (axis == 1 or axis == 2) and 0 or 1)
    return (axis == 1 and dx or axis == 2 and dy or dz) > AttacherJoints.MAX_ATTACH_ANGLE
end

---Returns the implement standing ready at a free attacher joint, by the tests the attach key of the game makes: the game
-- itself names one implement for a whole machine and what it carries, the one at the joint the player stands at is asked here
-- @param table vehicle machine holding the attacher joint
-- @param table joint attacher joint
-- @return table? input input attacher joint of the game's list, nil without an implement in reach
local function findAttachable(vehicle, joint)
    local x, y, z = getWorldTranslation(joint.jointTransform)
    local closest, reach = nil, AttacherJoints.MAX_ATTACH_DISTANCE_SQ
    for _, input in ipairs(g_currentMission.vehicleSystem.inputAttacherJoints) do
        local candidate = input.vehicle
        if input.jointType == joint.jointType and candidate:getIsInputAttacherActive(input.inputAttacherJoint)
            and (candidate:getActiveInputAttacherJointDescIndex() == nil or candidate:getAllowMultipleAttachments()) then
            local inputX, inputY, inputZ = getWorldTranslation(input.node)
            local distance = MathUtil.vector2LengthSq(x - inputX, z - inputZ)
            if distance < reach and (y - inputY) ^ 2 < AttacherJoints.MAX_ATTACH_DISTANCE_SQ * 4 and getIsFacing(input, joint)
                and AttacherJoints.getAttacherJointCompatibility(vehicle, joint, candidate, input.inputAttacherJoint) then
                closest, reach = input, distance
            end
        end
    end
    return closest
end

---Adds the free attacher joints of a machine near a place an implement stands ready at
-- @param table found points found
-- @param table vehicle machine
-- @param entityId node node of the place
local function addAttach(found, vehicle, node)
    for jointDescIndex, joint in ipairs(vehicle.spec_attacherJoints.attacherJoints) do
        if joint.jointIndex == 0 and calcDistanceFrom(joint.jointTransform, node) < RANGE and vehicle:getIsAttachingAllowed(joint) then
            local input = findAttachable(vehicle, joint)
            if input ~= nil and not RMS_Hitch.getIsLeftToGame(input.vehicle) then
                table.insert(found, { vehicle = input.vehicle, node = joint.jointTransform, action = ACTION.ATTACH, isDone = false,
                    picto = joint.jointType == AttacherJoints.JOINTTYPE_IMPLEMENT and "threePoint" or "hook", name = "rms_hitch_hitch",
                    info = { attacherVehicle = vehicle, attacherVehicleJointDescIndex = jointDescIndex, attachable = input.vehicle,
                        attachableJointDescIndex = input.jointIndex } })
            end
        end
    end
end

---Returns where a point stands on the screen
-- @param table point point
-- @return float? x x (screen), nil behind the camera or out of the screen
-- @return float? y y (screen)
local function getScreenPlace(point)
    local x, y, z = project(getWorldTranslation(point.node))
    if z > 1 or x < 0 or x > 1 or y < 0 or y > 1 then
        return nil
    end
    return x, y
end

---Sizes the pictogram of a point by its distance
-- @param table point point
local function size(point)
    local share = math.clamp((point.distance - NEAR) / (RANGE - NEAR), 0, 1)
    point.size = MathUtil.lerp(SIZE.NEAR, SIZE.FAR, share)
    point.alpha = MathUtil.lerp(1, FAR_ALPHA, share)
end

---Moves the pictograms too close on the screen apart without crossing, each keeping its shift until the next search
-- @param table found points found
local function spread(found)
    local laid = {}
    for _, point in ipairs(found) do
        point.shiftX, point.shiftY = 0, 0
        local x, y = getScreenPlace(point)
        if x ~= nil then
            point.x, point.y = x, y
            size(point)
            table.insert(laid, point)
        end
    end
    for _ = 1, SPREAD_PASSES do
        local isSpread = true
        for first = 1, #laid - 1 do
            for second = first + 1, #laid do
                local a, b = laid[first], laid[second]
                local dx = (b.x + b.shiftX - a.x - a.shiftX) / g_pixelSizeScaledX
                local dy = (b.y + b.shiftY - a.y - a.shiftY) / g_pixelSizeScaledY
                local gap, room = MathUtil.vector2Length(dx, dy), (a.size + b.size) / 2 * SPACING
                if gap < room then
                    -- two points on one place move apart sideways
                    if gap < 0.001 then
                        dx, dy, gap = 1, 0, 1
                    end
                    local push = (room - gap) / 2 / gap
                    a.shiftX, a.shiftY = a.shiftX - dx * push * g_pixelSizeScaledX, a.shiftY - dy * push * g_pixelSizeScaledY
                    b.shiftX, b.shiftY = b.shiftX + dx * push * g_pixelSizeScaledX, b.shiftY + dy * push * g_pixelSizeScaledY
                    isSpread = false
                end
            end
        end
        if isSpread then
            break
        end
    end
end

---Searches the points around a player, the nearest last, the ones a machine hides from him left out
-- @param table player player
-- @return table found points found
local function search(player)
    local found = {}
    if not RMS_Hitch.getIsOnFoot() and not RMS_Hitch.getIsManual() then
        return found
    end
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        if vehicle.rootNode ~= nil and not vehicle.isDeleted and calcDistanceFrom(vehicle.rootNode, player.rootNode) < VEHICLE_RANGE
            and g_currentMission.accessHandler:canPlayerAccess(vehicle, player) and not vehicle.rootVehicle:getIsAIActive() then
            addCouplings(found, vehicle)
            if vehicle.spec_attacherJoints ~= nil then
                addAttach(found, vehicle, player.rootNode)
            end
        end
    end

    local eyes = { player.targeter:getLastLookRay() }
    for index = #found, 1, -1 do
        local point = found[index]
        local x, y, z = getWorldTranslation(point.node)
        point.distance = calcDistanceFrom(point.node, player.rootNode)
        if eyes[1] == nil or point.distance > RANGE or getIsHidden(eyes, x, y, z) then
            table.remove(found, index)
        end
    end
    table.sort(found, function(a, b) return a.distance > b.distance end)
    spread(found)
    return found
end

---Tells whether two points stand for the same hitch or coupling
-- @param table? first point
-- @param table? second point
-- @return boolean isSame true for the same one
local function getIsSame(first, second)
    return first ~= nil and second ~= nil and first.vehicle == second.vehicle and first.action == second.action
        and first.family == second.family
end

---Returns the text of the key of a point
-- @param table point point
-- @return string text text
local function getActionText(point)
    if point.action == ACTION.ATTACH then
        return g_i18n:getText("action_attach")
    elseif point.action == ACTION.DETACH then
        return g_i18n:getText("action_detach")
    end
    return g_i18n:getText(point.isHeld and "rms_hitch_unplug" or "rms_hitch_plug")
end

---Attaches the implement standing ready at an attacher joint, as the key of the game does from the seat
-- @param table player player
-- @param table info attach info of the game
local function attach(player, info)
    local isAllowed, warning = info.attachable:isAttachAllowed(player.farmId, info.attacherVehicle)
    if not isAllowed then
        if warning ~= nil then
            g_currentMission:showBlinkingWarning(warning, RMS_Hitch.WARNING_DURATION)
        end
    elseif g_server ~= nil then
        info.attacherVehicle:attachImplementFromInfo(info)
    else
        g_client:getServerConnection():sendEvent(VehicleAttachRequestEvent.new(info))
    end
end

---Blinks the pictograms of the couplings that refuse a detach
-- @param table couplings implement and family of each coupling still plugged
function RMS_HitchAim.blink(couplings)
    blink.couplings, blink.endTime = couplings, g_time + BLINK_TIME
end

---Tells whether the pictogram of a point is hidden by its blinking
-- @param table point point
-- @return boolean isHidden true while it is
local function getIsBlinkedOff(point)
    if g_time >= blink.endTime or math.floor(g_time / BLINK_PERIOD) % 2 ~= 0 or not point.isHeld then
        return false
    end
    for _, coupling in ipairs(blink.couplings) do
        if coupling.vehicle == point.vehicle and coupling.family == point.family then
            return true
        end
    end
    return false
end

---Detaches an implement as the key of the game does from the seat, or tells what is still plugged and blinks it
-- @param table vehicle implement
local function detach(vehicle)
    local isAllowed, gameWarning, isShown = vehicle:isDetachAllowed()
    local couplings = RMS_Hitch.getPluggedCouplings(vehicle)
    if not isAllowed then
        if isShown == nil or isShown then
            g_currentMission:showBlinkingWarning(gameWarning or vehicle:getAttacherVehicle().spec_attacherJoints.texts.detachNotAllowed,
                RMS_Hitch.WARNING_DURATION)
        end
    elseif #couplings > 0 then
        RMS_HitchAim.blink(couplings)
        g_currentMission:showBlinkingWarning(RMS_Hitch.getDetachWarning(couplings), RMS_Hitch.WARNING_DURATION)
    else
        vehicle:startDetachProcess()
    end
end

---Runs the key on the point looked at: a press attaches or detaches, a hold plugs or unplugs
-- @param table inputComponent input component of the player
-- @param string _ input action
-- @param float inputValue input value
local function onInput(inputComponent, _, inputValue)
    if inputValue == 0 then
        held.time, held.isConsumed = 0, false
        return
    end
    local point = looked
    if point == nil or held.isConsumed then
        return
    end
    if point.action ~= ACTION.COUPLING then
        held.isConsumed = true
        if point.action == ACTION.ATTACH then
            attach(inputComponent.player, point.info)
        else
            detach(point.vehicle)
        end
        return
    end

    local refusal = RMS_Hitch.getGestureRefusal(point.vehicle, point.family)
    if refusal ~= nil then
        held.isConsumed = true
        g_currentMission:showBlinkingWarning(g_i18n:getText(refusal), RMS_Hitch.WARNING_DURATION)
        return
    end
    held.time = held.time + g_currentDt
    if held.time >= RMS_OnFootKeys.HOLD_TIME then
        held.time, held.isConsumed = 0, true
        if not point.isHeld and RMS_Hitch.getIsShort(point.vehicle, point.family) then
            g_currentMission:showBlinkingWarning(g_i18n:getText("rms_hitch_no_socket"), RMS_Hitch.WARNING_DURATION)
        end
        RMS_HitchEvent.send(point.vehicle, point.family, not point.isHeld)
    end
end

---Registers the key of the points
-- @param table inputComponent input component of the player
function RMS_HitchAim.registerActionEvents(inputComponent)
    local _
    _, eventId = g_inputBinding:registerActionEvent(InputAction.ATTACH, inputComponent, onInput, true, true, true, true, nil, true)
    g_inputBinding:setActionEventActive(eventId, false)
    g_inputBinding:setActionEventTextPriority(eventId, GS_PRIO_VERY_HIGH)
end

---Lays the points on the screen with their size
-- @param table player player
-- @return table laid points on the screen, the nearest of the player last
local function layOut(player)
    local laid = {}
    for _, point in ipairs(points) do
        if entityExists(point.node) then
            local x, y = getScreenPlace(point)
            if x ~= nil then
                point.x, point.y = x + point.shiftX, y + point.shiftY
                point.distance = calcDistanceFrom(point.node, player.rootNode)
                size(point)
                table.insert(laid, point)
            end
        end
    end
    return laid
end

---Returns the point the player looks at: within reach, the nearest to the middle of the screen
-- @return table? point point, nil without one
local function getLooked()
    local closest, closestGap = nil, AIM_RADIUS
    for _, point in ipairs(shown) do
        local gap = MathUtil.vector2Length((point.x - 0.5) * g_screenAspectRatio, point.y - 0.5)
        if point.distance <= REACH and gap < closestGap then
            closest, closestGap = point, gap
        end
    end
    return closest
end

---Follows the points around the player, the one he looks at and its key
-- @param table player player
-- @param float dt time since the last frame (ms)
-- @param boolean canAct false while the player does something else
function RMS_HitchAim.update(player, dt, canAct)
    if not canAct or RMS_Hitch.getIsHandledByOtherMod() then
        RMS_HitchAim.clear()
        g_inputBinding:setActionEventActive(eventId, false)
        return
    end
    timer = timer + dt
    if timer >= INTERVAL then
        timer = 0
        points = search(player)
    end

    shown = layOut(player)
    local point = getLooked()
    if not getIsSame(point, looked) then
        held.time = 0
        if point ~= nil then
            RMS_HitchAim.readKey()
        end
    end
    looked = point

    -- the key stays read until its release once it has done its work
    local isActive = point ~= nil or held.isConsumed
    g_inputBinding:setActionEventActive(eventId, isActive)
    if not isActive then
        held.time = 0
    end
    RMS_HeldKeys.set(InputAction.ATTACH, point ~= nil and point.action == ACTION.COUPLING)
    if point ~= nil then
        g_inputBinding:setActionEventText(eventId, getActionText(point))
    end
end

---Writes a text with its shadow
-- @param float x x (screen)
-- @param float y baseline (screen)
-- @param float size size (screen)
-- @param string text text
local function writeShadowed(x, y, size, text)
    setTextColor(0, 0, 0, 0.75)
    renderText(x + g_pixelSizeScaledX, y - g_pixelSizeScaledY, size, text)
    setTextColor(1, 1, 1, 1)
    renderText(x, y, size, text)
end

---Draws the name of the point looked at and its key above its pictogram, clear of the warnings of the game under the middle of
-- the screen
-- @param table point point
-- @param float top top of its pictogram (screen)
local function drawLabel(point, top)
    local nameSize, actionSize = NAME_SIZE * g_pixelSizeScaledY, ACTION_SIZE * g_pixelSizeScaledY
    local keyHeight = KEY_HEIGHT * g_pixelSizeScaledY
    local keyBottom = top + keyHeight * 0.4
    local nameY = keyBottom + keyHeight * 1.3
    setTextAlignment(RenderText.ALIGN_CENTER)
    setTextBold(true)
    writeShadowed(point.x, nameY, nameSize, g_i18n:getText(point.name))
    setTextBold(false)

    local keyWidth = glyph:getGlyphWidth() + KEY_GAP * g_pixelSizeScaledX
    local actionText = getActionText(point)
    local left = point.x - (keyWidth + getTextWidth(actionSize, actionText)) / 2
    glyph:setPosition(left, keyBottom)
    glyph:draw()
    setTextAlignment(RenderText.ALIGN_LEFT)
    writeShadowed(left + keyWidth, keyBottom + keyHeight / 2 - actionSize * TEXT_DROP, actionSize, actionText)
end

---Draws the pictograms of the points, their ring telling what is left to plug, and the name and key of the one looked at
function RMS_HitchAim.draw()
    -- the points are followed on foot alone
    if g_localPlayer == nil or g_localPlayer:getIsInVehicle() then
        RMS_HitchAim.clear()
    end
    if #shown == 0 or g_gui:getIsGuiVisible() then
        return
    end

    local todo, done = RMS_Breakdowns.COLORS.WARNING, HUD.COLOR.ACTIVE
    for _, point in ipairs(shown) do
        local isLooked = point == looked
        local size = isLooked and SIZE.LOOKED or point.size
        local width, height = size * g_pixelSizeScaledX, size * g_pixelSizeScaledY
        local left, bottom = point.x - width / 2, point.y - height / 2
        local alpha = isLooked and 1 or point.alpha
        if not getIsBlinkedOff(point) then
            local picto = overlays[point.picto]
            picto:setDimension(width, height)
            picto:setPosition(left, bottom)
            picto:setColor(1, 1, 1, alpha)
            picto:render()

            local color = point.isDone and done or todo
            local ring = overlays.ring
            ring:setDimension(width, height)
            ring:setPosition(left, bottom)
            if isLooked then
                ring:setColor(1, 1, 1, 1)
            else
                ring:setColor(color[1], color[2], color[3], alpha)
            end
            ring:render()
        end
        if isLooked then
            if held.time > 0 then
                RMS_ProgressRing.render(point.x, point.y, width * RING_SHARE, height * RING_SHARE, held.time / RMS_OnFootKeys.HOLD_TIME,
                    point.isHeld and todo or done, RMS_Utils.COLOR.RING_TRACK)
            end
            drawLabel(point, bottom + height)
        end
    end
    setTextAlignment(RenderText.ALIGN_LEFT)
    setTextColor(1, 1, 1, 1)
end
