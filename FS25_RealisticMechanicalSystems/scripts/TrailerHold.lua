-- Copyright © 2026 Squallqt. All rights reserved.

---Park brake and wheel chocks of a towed implement, each set and taken off by hand
RMS_TrailerHold = {}

RMS_TrailerHold.PART = { BRAKE = 1, CHOCKS = 2 }
RMS_TrailerHold.PART_NAMES = { "brake", "chocks" }

local BRAKE, CHOCKS = RMS_TrailerHold.PART.BRAKE, RMS_TrailerHold.PART.CHOCKS
local PART_NAMES = RMS_TrailerHold.PART_NAMES
local SOUND_NAMES = { "trailerBrake", "trailerChocks" }
local TOWED_JOINTS = { "trailer", "trailerLow", "trailerCar", "semitrailer", "semitrailerCar" }
local CRANK_WORDS = { "handbrake", "parkbrake", "handlebrake" }
local CRANK_ANIMATION = "rmsParkBrake"
local RATCHET = "metalHandleRotate"
local SAVE_KEY = "vehicles.vehicle(?).rmsTrailerHold#held"
local NOTHING_HELD = "none"
local CHECK_INTERVAL = 500 -- ms
local MAX_SPEED = 1 -- km/h
local GRAVITY = 9.81 -- m/s2
local PARK_SHARE = 0.18 -- share of its weight the park brake holds
local LOCK_SHARE = 10 -- share of its weight each locked wheel holds
local STILL_TIME = 3000 -- ms a loose implement stays awake without moving
local STILL_GAP = 0.002 -- m
local NOSE_GAP = 0.01 -- m its hitch moves in height while it settles on its stand
local SLIDER_RADIUS = 0.15 -- m
local SLIDER_TRAVEL = 0.15 -- m
local SLIDER_RISE = 0.02 -- m the most it lifts a hitch
local SLIDER_MARGIN = 1.5 -- load it lifts at that height, against the one of the stand
local SLIDER_MIN_SHARE, SLIDER_MAX_SHARE = 0.02, 0.7 -- share of its weight an implement rests on its stand
local SLIDER_DAMPING = 0.55 -- share of the critical one
local SLIDER_MASS = 0.05 -- t
local SLIDER_TYRE = { 8, 70, 1.4 } -- stiffness of a wheel of the game, the slider only grips as the implement rolls
local MASS_GAP = 0.05 -- share of its mass
local SLOPE_REACH = 3 -- m ahead and behind
local RUT_REACH = 1 -- m rolled before the slope is read again
local TOOL_GAP = 0.05 -- m
local FIRM_GROUND = CollisionFlag.TERRAIN + CollisionFlag.TERRAIN_DELTA + CollisionFlag.STATIC_OBJECT
local WHOLE_ANIMATION = 9999999 -- ms
local MAIN_RADIUS = 0.9 -- share of the radius of the largest wheel
local BRAKE_GAP = 0.35 -- m ahead of the wheel
local DRAWBAR_GAP = 0.5 -- m behind the hitch
local DRAWBAR_RISE = 0.15 -- m
local CHOCK_DROP = 0.35 -- share of the radius under the axle
local CHOCK_RADIUS = 0.543 -- m, radius of the wheel the chock of the game is drawn for

-- implements loaded since the last frame, whose hitches are not all made yet
local fresh = {}
-- implements left alone with nothing to hold them, on the server
local rolling = {}
-- implements held behind a machine, and the time it has been moving without a driver (ms)
local dragged = {}
local checkTimer = 0
local wasActive = RMS_Config.TRAILER_HOLD.ENABLED

---Tells whether the park brakes and the chocks are set by hand in this game
-- @return boolean isActive false with the setting off or another mod attaching by hand
function RMS_TrailerHold.getIsActive()
    return RMS_Config.TRAILER_HOLD.ENABLED and not RMS_Hitch.getIsHandledByOtherMod()
end

---Tells whether the park brake and the chocks of a vehicle are up to the players
-- @param table vehicle vehicle
-- @return boolean isHandled false for one the game holds by itself
local function getIsHandled(vehicle)
    local spec = vehicle.spec_rmsTrailerHold
    return spec ~= nil and spec.has[CHOCKS] and RMS_TrailerHold.getIsActive() and not RMS_Hitch.getIsLeftToGame(vehicle)
        and not vehicle.spec_attachable.isAdditionalAttachment and not spec.isCarried
end

---Tells whether no machine is at the head of the hitch of a vehicle
-- @param table vehicle vehicle
-- @return boolean isLoose true for one standing alone or behind another one that does
local function getIsLoose(vehicle)
    local head = vehicle
    while head.getAttacherVehicle ~= nil and head:getAttacherVehicle() ~= nil do
        head = head:getAttacherVehicle()
    end
    return head.spec_motorized == nil
end

---Calls a function for a vehicle and for everything it carries that has a park brake or chocks
-- @param table vehicle vehicle
-- @param function callback function given each vehicle
local function forEachBehind(vehicle, callback)
    local spec = vehicle.spec_rmsTrailerHold
    if spec ~= nil and spec.has[CHOCKS] then
        callback(vehicle)
    end
    for _, implement in ipairs(vehicle.getAttachedImplements ~= nil and vehicle:getAttachedImplements() or {}) do
        if implement.object ~= nil then
            forEachBehind(implement.object, callback)
        end
    end
end

---Calls a function for every chock of a vehicle
-- @param table vehicle vehicle
-- @param function callback function given each chock of the game
local function forEachChock(vehicle, callback)
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        for _, chock in ipairs(wheel.wheelChocks) do
            callback(chock)
        end
    end
end

---Tells whether the folding of a vehicle leaves room for its chocks
-- @param table vehicle vehicle
-- @return boolean isAllowed false while the game keeps every one stowed
local function getAreChocksAllowed(vehicle)
    local isAllowed = false
    forEachChock(vehicle, function(chock)
        isAllowed = isAllowed or vehicle:getIsWheelChockAllowed(chock)
    end)
    return isAllowed
end

---Tells whether a vehicle rests on its tools
-- @param table vehicle vehicle
-- @return boolean isGrounded false for one on its wheels and its stand alone
local function getIsGrounded(vehicle)
    if vehicle.spec_conveyorBelt ~= nil then
        return true
    elseif vehicle.spec_groundReference == nil or vehicle.spec_cultivator == nil and vehicle.spec_plow == nil
        and vehicle.spec_sowingMachine == nil and vehicle.spec_weeder == nil and vehicle.spec_roller == nil then
        return false
    end
    for _, reference in ipairs(vehicle.spec_groundReference.groundReferenceNodes) do
        -- the game counts one as raised as soon as it is detached
        local x, y, z = getWorldTranslation(reference.node)
        if getTerrainHeightAtWorldPos(g_terrainNode, x, y, z) + reference.threshold + TOOL_GAP > y then
            return true
        end
    end
    return false
end

---Tells whether something holds a vehicle no machine is hitched to
-- @param table vehicle vehicle
-- @return boolean isHeld false when it rolls away on a slope
local function getIsHeld(vehicle)
    local spec = vehicle.spec_rmsTrailerHold
    return not spec.has[BRAKE] or spec.held[BRAKE] or spec.held[CHOCKS] or spec.hasAir or not spec.isSettled or getIsGrounded(vehicle)
end

---Returns the brake pedal that holds a share of the weight of a vehicle
-- @param table vehicle vehicle
-- @param float share share of its weight
-- @return float? pedal brake pedal, nil while the game releases its brakes
local function getWeightPedal(vehicle, share)
    local force, mass = RealisticMechanicalSystems.getOwnBrakingForce(vehicle, 1, true), vehicle:getTotalMass(true)
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        -- a slope does not pull on the mass of a wheel in the physics
        mass = mass - wheel:getMass()
    end
    return force > 0 and share * GRAVITY * math.max(mass, 0) / force or nil
end

---Returns the share of its weight that keeps a loose vehicle from rolling
-- @param table vehicle vehicle
-- @return float share share of its weight
local function getRollingShare(vehicle)
    local resistance = RMS_Config.SYSTEMS.ENGINE.DRIVE_RESISTANCE
    local hard = RealisticMechanicalSystems.getGroundHardness(vehicle)
    return resistance.TOWED * hard + resistance.FIELD * (1 - hard)
end

---Returns the brake pedal a vehicle brakes with
-- @param table vehicle vehicle
-- @param float brakePedal brake pedal the game asks for
-- @return float pedal brake pedal, over 1 on one parked at rest
local function getPedal(vehicle, brakePedal)
    if not getIsHandled(vehicle) then
        return brakePedal
    elseif getIsLoose(vehicle) then
        if getIsHeld(vehicle) then
            -- the pedal the game parks a detached implement with
            return math.max(brakePedal, vehicle:getBrakeForce())
        end
        return getWeightPedal(vehicle, getRollingShare(vehicle)) or brakePedal
    end
    return vehicle.spec_rmsTrailerHold.held[BRAKE] and math.max(brakePedal, getWeightPedal(vehicle, PARK_SHARE) or 0) or brakePedal
end

---Brakes a vehicle by what holds it
-- @param table vehicle vehicle
-- @param function superFunc original function
-- @param float brakePedal brake pedal the game asks for
-- @param any ... further arguments of the game's function
function RMS_TrailerHold.brake(vehicle, superFunc, brakePedal, ...)
    local spec = vehicle.spec_rmsTrailerHold
    if spec == nil then
        superFunc(vehicle, brakePedal, ...)
        return
    end
    local pedal, isAskedAnew = getPedal(vehicle, brakePedal), spec.askedPedal ~= brakePedal
    local isKept = pedal == vehicle.spec_wheels.brakePedal
    spec.askedPedal, spec.hasOwnPedal = brakePedal, pedal ~= brakePedal
    superFunc(vehicle, pedal, ...)
    -- the game hands a pedal on only when the one of this vehicle changes
    if isKept and isAskedAnew then
        SpecializationUtil.raiseEvent(vehicle, "onBrake", pedal)
    end
end

---
function RMS_TrailerHold.onBrake(vehicle, superFunc, brakePedal)
    local spec = vehicle.spec_rmsTrailerHold
    -- what a held vehicle carries keeps the pedal the game asks for
    superFunc(vehicle, spec ~= nil and spec.hasOwnPedal and spec.askedPedal or brakePedal)
end

---Applies the force that blocks a chocked wheel, whatever its brake
-- @param table physics physics of the wheel
-- @param float? _ force of its brake
-- @param float? torque torque, nil for the one it has
local function updateLockedWheel(physics, _, torque)
    local brakeFactor, autoHoldBrakeFactor = physics.brakeFactor, physics.autoHoldBrakeFactor
    physics.brakeFactor, physics.autoHoldBrakeFactor = 1, 1
    WheelPhysics.updatePhysics(physics, physics.wheel.vehicle.spec_rmsTrailerHold.lockForce, torque)
    physics.brakeFactor, physics.autoHoldBrakeFactor = brakeFactor, autoHoldBrakeFactor
end

---Applies the force of the brake of a wheel, nothing more holding it at rest
-- @param table physics physics of the wheel
-- @param float? brakeForce force of its brake
-- @param float? torque torque, nil for the one it has
local function updateLooseWheel(physics, brakeForce, torque)
    local autoHoldBrakeFactor = physics.autoHoldBrakeFactor
    physics.autoHoldBrakeFactor = 0
    WheelPhysics.updatePhysics(physics, brakeForce, torque)
    physics.autoHoldBrakeFactor = autoHoldBrakeFactor
end

---Blocks the wheels of a chocked vehicle, frees those of a loose one, or gives them back to the game, on the server
-- @param table vehicle vehicle
local function gripWheels(vehicle)
    local spec = vehicle.spec_rmsTrailerHold
    local updateWheel = rolling[vehicle] and updateLooseWheel or nil
    if spec.held[CHOCKS] and getIsHandled(vehicle) then
        updateWheel = updateLockedWheel
    end
    if updateWheel == spec.updateWheel then
        return
    end
    spec.updateWheel = updateWheel
    local wheels, radius = vehicle.spec_wheels.wheels, 0
    for _, wheel in ipairs(wheels) do
        radius = math.max(radius, wheel.physics.radius)
    end
    spec.lockForce = LOCK_SHARE * GRAVITY * vehicle:getTotalMass(true) * radius
    for _, wheel in ipairs(wheels) do
        wheel.physics.updatePhysics = updateWheel
        wheel:setBrakePedal(wheel.brakePedal)
    end
end

---Returns the share of its weight a loose vehicle rests on its stand
-- @param table vehicle vehicle
-- @return float share share its wheels do not carry
local function getStandShare(vehicle)
    local carried = 0
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        carried = carried + math.max(wheel.physics:getTireLoad(), 0)
    end
    return math.clamp(1 - carried / vehicle:getTotalMass(true), SLIDER_MIN_SHARE, SLIDER_MAX_SHARE)
end

---Makes, sizes again or takes away the unseen wheel that carries the hitch of a loose vehicle, the foot of its stand holding it like an anchor
-- @param table vehicle vehicle
-- @param float mass mass of the vehicle (t), 0 to take it away
local function setSlider(vehicle, mass)
    local slider = vehicle.spec_rmsTrailerHold.slider
    local node, x, y, z = slider.node, slider.x, slider.y, slider.z
    local carried = slider.share * mass
    local spring = SLIDER_MARGIN * GRAVITY * carried / SLIDER_RISE
    local damper = SLIDER_DAMPING * 2 * math.sqrt(spring * carried)
    slider.mass = mass
    slider.shape = createWheelShape(node, x, y, z, SLIDER_RADIUS, SLIDER_TRAVEL, spring, damper, damper, 1, damper, damper, 1, SLIDER_MASS,
        WheelPhysics.COLLISION_GROUP, mass > 0 and bit32.band(WheelPhysics.COLLISION_MASK, bit32.bnot(CollisionFlag.TERRAIN_DISPLACEMENT)) or 0,
        slider.shape)
    if mass > 0 then
        local stiffness, stiffnessSide, stiffnessLoad = unpack(SLIDER_TYRE)
        setWheelShapeForcePoint(node, slider.shape, x, y, z)
        setWheelShapeSteeringCenter(node, slider.shape, x, y, z)
        setWheelShapeDirection(node, slider.shape, slider.downX, slider.downY, slider.downZ, slider.axleX, slider.axleY, slider.axleZ)
        WheelPhysics.setDisplacementAllowed({ vehicle = vehicle, wheel = slider, wheelShape = slider.shape }, false)
        setWheelShapeTireFriction(node, slider.shape, stiffness, stiffnessSide, stiffnessLoad, getRollingShare(vehicle))
    end
end

---Tells whether the hitch of a loose vehicle lies still on its stand
-- @param table vehicle vehicle
-- @param float height height of its hitch above the ground (m)
-- @return boolean isSettled false while it still goes down or its stand moves
local function getIsHitchSettled(vehicle, height)
    local spec = vehicle.spec_rmsTrailerHold
    local lastHeight = spec.hitchHeight
    spec.hitchHeight = height
    for _, support in ipairs(vehicle.spec_attachable.supportAnimations) do
        if vehicle:getIsAnimationPlaying(support.animationName) then
            return false
        end
    end
    return lastHeight ~= nil and math.abs(height - lastHeight) < NOSE_GAP
end

---Tells whether a loose vehicle stands on a slope it rolls down
-- @param table vehicle vehicle
-- @return boolean isSteep true for one the ground does not hold
local function getIsSteep(vehicle)
    local x, _, z = getWorldTranslation(vehicle.rootNode)
    local aheadX, _, aheadZ = localDirectionToWorld(vehicle.rootNode, 0, 0, SLOPE_REACH)
    local fall = getTerrainHeightAtWorldPos(g_terrainNode, x + aheadX, 0, z + aheadZ)
        - getTerrainHeightAtWorldPos(g_terrainNode, x - aheadX, 0, z - aheadZ)
    return math.abs(fall) > 2 * SLOPE_REACH * getRollingShare(vehicle)
end

---Takes the wheels of a vehicle out of the ruts they stand in, as the game does for its workers, or puts them back, on the server
-- @param table vehicle vehicle
-- @param boolean isOut true to take them out
local function setOutOfRuts(vehicle, isOut)
    local spec = vehicle.spec_rmsTrailerHold
    if spec.isOutOfRuts == isOut then
        return
    end
    spec.isOutOfRuts = isOut
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        wheel.physics:setDisplacementCollisionEnabled(not isOut)
    end
end

---Carries the hitch of a loose vehicle on its unseen wheel, on the server
-- @param table vehicle vehicle
local function carryHitch(vehicle)
    local spec, mass = vehicle.spec_rmsTrailerHold, vehicle:getTotalMass(true)
    local slider, hitch = spec.slider, spec.hitch
    if slider ~= nil and slider.mass > 0 then
        if math.abs(mass - slider.mass) > MASS_GAP * slider.mass then
            setSlider(vehicle, mass)
        end
        return
    elseif hitch == nil or vehicle:getAttacherVehicle() ~= nil then
        return
    end
    local worldX, worldY, worldZ = getWorldTranslation(hitch.node)
    local height = worldY - RMS_Hose.getGroundHeight(worldX, worldY, worldZ, 0, FIRM_GROUND)
    if not getIsHitchSettled(vehicle, height) then
        return
    end
    local node = hitch.rootNode
    local x, y, z = localToLocal(hitch.node, node, 0, 0, 0)
    local downX, downY, downZ = localDirectionToLocal(vehicle.rootNode, node, 0, -1, 0)
    local axleX, axleY, axleZ = localDirectionToLocal(vehicle.rootNode, node, 1, 0, 0)
    local _, upright = localDirectionToWorld(vehicle.rootNode, 0, 1, 0)
    local drop = height * upright - SLIDER_RADIUS - SLIDER_TRAVEL + SLIDER_RISE
    spec.slider = { shape = slider ~= nil and slider.shape or 0, share = getStandShare(vehicle), node = node,
        x = x + downX * drop, y = y + downY * drop, z = z + downZ * drop,
        downX = downX, downY = downY, downZ = downZ, axleX = axleX, axleY = axleY, axleZ = axleZ }
    setSlider(vehicle, mass)
end

---Brakes a vehicle again by what holds it, and follows it while it rolls alone or is dragged
-- @param table vehicle vehicle
local function follow(vehicle)
    local spec = vehicle.spec_rmsTrailerHold
    local isHandled, isLoose = getIsHandled(vehicle), getIsLoose(vehicle)
    local isDragged = isHandled and not isLoose and (spec.held[BRAKE] or spec.held[CHOCKS])
    dragged[vehicle] = isDragged and (dragged[vehicle] or 0) or nil
    if not vehicle.isServer then
        return
    end
    local wasRolling = rolling[vehicle]
    rolling[vehicle] = isHandled and isLoose and not getIsHeld(vehicle) or nil
    gripWheels(vehicle)
    if not vehicle.isAddedToPhysics then
        return
    end
    if not rolling[vehicle] then
        setOutOfRuts(vehicle, false)
        if spec.slider ~= nil and spec.slider.mass > 0 then
            setSlider(vehicle, 0)
        end
    else
        -- the game reads the ground under the wheels of a hitched implement only
        for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
            wheel.physics:updateContact()
        end
    end
    vehicle:brake(spec.askedPedal)
    if rolling[vehicle] and not wasRolling then
        spec.rest, spec.hitchHeight = nil, nil
        vehicle:wakeUp()
    end
end

---Follows a loose vehicle and keeps it awake as long as it moves, the game putting to sleep one that gathers speed slowly, on the server
-- @param table vehicle vehicle
local function roll(vehicle)
    local spec = vehicle.spec_rmsTrailerHold
    local x, y, z = getWorldTranslation(vehicle.rootNode)
    local rest = spec.rest
    if rest == nil or MathUtil.vector2Length(x - spec.rutX, z - spec.rutZ) > RUT_REACH then
        spec.rutX, spec.rutZ = x, z
        setOutOfRuts(vehicle, spec.isOutOfRuts or getIsSteep(vehicle))
    end
    if rest == nil or MathUtil.vector3Length(x - rest.x, y - rest.y, z - rest.z) > STILL_GAP then
        rest = { x = x, y = y, z = z, time = 0 }
        spec.rest = rest
    else
        rest.time = rest.time + CHECK_INTERVAL
    end
    if rest.time < STILL_TIME then
        vehicle:wakeUp()
    else
        setOutOfRuts(vehicle, false)
        if getIsSleeping(vehicle.rootNode) then
            return
        end
    end
    follow(vehicle)
    if rolling[vehicle] then
        carryHitch(vehicle)
    end
end

---Turns the drawn crank of a vehicle as its park brake is, or as its stand when the game holds it
-- @param table vehicle vehicle
-- @param boolean isTurning true to show it turning
local function turnCrank(vehicle, isTurning)
    local spec = vehicle.spec_rmsTrailerHold
    local crank = spec.crank
    if crank == nil then
        return
    end
    local isApplied = vehicle:getAttacherVehicle() == nil
    if getIsHandled(vehicle) then
        isApplied = spec.held[BRAKE]
    end
    local start = nil
    if isTurning and not vehicle:getIsAnimationPlaying(CRANK_ANIMATION) then
        start = isApplied and crank.first or crank.last
    end
    vehicle:playAnimation(CRANK_ANIMATION, isApplied and 1 or -1, start, true, false)
    if not isTurning then
        AnimatedVehicle.updateAnimationByName(vehicle, CRANK_ANIMATION, WHOLE_ANIMATION, true)
    end
end

---Shows the chocks of a vehicle as they are
-- @param table vehicle vehicle
local function showChocks(vehicle)
    local isAttached = vehicle:getAttacherVehicle() ~= nil
    forEachChock(vehicle, function(chock)
        chock:update(isAttached)
    end)
end

---Shows a vehicle as it is held and brakes it again, its stand turning its park brake only when the game holds it
-- @param table vehicle vehicle
local function reset(vehicle)
    local crank = vehicle.spec_rmsTrailerHold.crank
    if crank ~= nil then
        for name, value in pairs(getIsHandled(vehicle) and crank.rest or crank.whole) do
            crank.stand[name] = value
        end
        AnimatedVehicle.findCurrentPartIndex(crank.stand)
    end
    showChocks(vehicle)
    turnCrank(vehicle, false)
    follow(vehicle)
end

---Returns the point of a vehicle a part is set at, the nearest of a player
-- @param table vehicle vehicle
-- @param integer part one of RMS_TrailerHold.PART
-- @param entityId playerNode node of the player
-- @return integer index index of the point
local function getPointIndex(vehicle, part, playerNode)
    local closest, reach = 1, math.huge
    for index, node in ipairs(vehicle.spec_rmsTrailerHold.nodes[part]) do
        local distance = calcDistanceFrom(node, playerNode)
        if distance < reach then
            closest, reach = index, distance
        end
    end
    return closest
end

---Sets the park brake and the chocks of a vehicle as the server gives them, with the sound of the gesture that changed one
-- @param table vehicle vehicle
-- @param boolean isBraked true with the park brake on
-- @param boolean isChocked true with the chocks at the wheel
-- @param integer gesture part a player set or took off by hand, 0 for a state the game set
-- @param integer pointIndex index of the point of the gesture
function RMS_TrailerHold.applyState(vehicle, isBraked, isChocked, gesture, pointIndex)
    local spec = vehicle.spec_rmsTrailerHold
    local held = spec.held
    local isBrakeMoved = held[BRAKE] ~= isBraked
    held[BRAKE], held[CHOCKS] = isBraked, isChocked
    showChocks(vehicle)
    if isBrakeMoved then
        turnCrank(vehicle, true)
    end
    follow(vehicle)
    if gesture ~= 0 and vehicle.isClient then
        RMS_Hitch.playSound(vehicle, SOUND_NAMES[gesture] .. (held[gesture] and "On" or "Off"),
            getWorldTranslation(spec.nodes[gesture][pointIndex]))
    end
    RMS_HitchAim.refresh()
end

---Sets the park brake and the chocks of a vehicle on the server and tells the players
-- @param table vehicle vehicle
-- @param boolean isBraked true with the park brake on
-- @param boolean isChocked true with the chocks at the wheel
-- @param integer? gesture part a player set or took off by hand
-- @param integer? pointIndex index of the point of the gesture
local function share(vehicle, isBraked, isChocked, gesture, pointIndex)
    local held = vehicle.spec_rmsTrailerHold.held
    if held[BRAKE] ~= isBraked or held[CHOCKS] ~= isChocked then
        gesture, pointIndex = gesture or 0, pointIndex or 0
        g_server:broadcastEvent(RMS_TrailerHoldEvent.new(vehicle, isBraked, isChocked, gesture, pointIndex), nil, nil, vehicle)
        RMS_TrailerHold.applyState(vehicle, isBraked, isChocked, gesture, pointIndex)
    end
end

---Takes the chocks its folding stows off a vehicle, on the server
-- @param table vehicle vehicle
local function stowByFolding(vehicle)
    local held = vehicle.spec_rmsTrailerHold.held
    if held[CHOCKS] and getIsHandled(vehicle) and not getAreChocksAllowed(vehicle) then
        share(vehicle, held[BRAKE], false)
    end
end

---Returns the state of a vehicle whose parts are all set or all off
-- @param table vehicle vehicle
-- @param boolean isHeld true for all set
-- @return boolean isBraked true with the park brake on
-- @return boolean isChocked true with the chocks at the wheel
local function getEvenState(vehicle, isHeld)
    local has = vehicle.spec_rmsTrailerHold.has
    return isHeld and has[BRAKE], isHeld and has[CHOCKS] and getAreChocksAllowed(vehicle)
end

---Tells whether a part of a vehicle can be set or taken off by hand
-- @param table vehicle vehicle
-- @param integer part one of RMS_TrailerHold.PART
-- @return boolean isReachable false on one that moves, or with its chocks kept stowed by its folding
local function getIsReachable(vehicle, part)
    return getIsHandled(vehicle) and vehicle.spec_rmsTrailerHold.has[part] and vehicle:getLastSpeed() < MAX_SPEED
        and (part ~= CHOCKS or getAreChocksAllowed(vehicle))
end

---Returns the points a player on foot sets or takes off the park brake and the chocks of a vehicle at
-- @param table vehicle vehicle
-- @param entityId playerNode node of the player
-- @return table points part, index and node of its point, whether it is set and whether it is as it should be, for each part
function RMS_TrailerHold.getPoints(vehicle, playerNode)
    local points = {}
    for part in ipairs(PART_NAMES) do
        if getIsReachable(vehicle, part) then
            local spec, index = vehicle.spec_rmsTrailerHold, getPointIndex(vehicle, part, playerNode)
            table.insert(points, { part = part, index = index, node = spec.nodes[part][index], isHeld = spec.held[part],
                isDone = spec.held[part] == getIsLoose(vehicle) })
        end
    end
    return points
end

---Sets or takes off a part of a vehicle a player asks for, on the server
-- @param table vehicle vehicle
-- @param integer part one of RMS_TrailerHold.PART
-- @param boolean isHeld true to set it
-- @param integer pointIndex index of the point he sets it at
function RMS_TrailerHold.request(vehicle, part, isHeld, pointIndex)
    if getIsReachable(vehicle, part) then
        local state = table.clone(vehicle.spec_rmsTrailerHold.held)
        state[part] = isHeld
        share(vehicle, state[BRAKE], state[CHOCKS], part, pointIndex)
    end
end

---Takes off everything that holds the implements of a machine, on the server
-- @param table rootVehicle machine at the head of the hitch
function RMS_TrailerHold.releaseChain(rootVehicle)
    for vehicle in pairs(dragged) do
        if vehicle.rootVehicle == rootVehicle then
            share(vehicle, false, false)
        end
    end
end

---Tells whether an implement is held behind a machine
-- @return boolean isAny false when every hitched implement is free
function RMS_TrailerHold.getIsAnyDragged()
    return next(dragged) ~= nil
end

---Returns the warning of a driver who pulls away with an implement held
-- @param table rootVehicle machine driven
-- @return string? warning l10n key, nil when every implement is free
function RMS_TrailerHold.getDriveWarning(rootVehicle)
    local warning = nil
    for vehicle in pairs(dragged) do
        if vehicle.rootVehicle == rootVehicle then
            if vehicle.spec_rmsTrailerHold.held[CHOCKS] then
                return "rms_trailerHold_chocks_first"
            end
            warning = "rms_trailerHold_brake_first"
        end
    end
    return warning
end

---Returns whether a chock is stowed
-- @param table chock chock of the game
-- @param boolean? isStowed what the game asks for, nil to leave it as it is
-- @return boolean? isStowed true for a stowed chock, nil to leave it as it is
function RMS_TrailerHold.getIsStowed(chock, isStowed)
    local vehicle = chock.wheel.vehicle
    if getIsHandled(vehicle) then
        return not vehicle.spec_rmsTrailerHold.held[CHOCKS]
    end
    return chock.rmsAdded or isStowed
end

---Stands the frame of an added chock up at the hub of its wheel, the way it rolls
-- @param table chock chock of the game
function RMS_TrailerHold.standUp(chock)
    if not chock.rmsAdded then
        return
    end
    local mount, wheel = chock.wheel.node, chock.wheel.rmsWheel
    local rootNode = wheel.vehicle.rootNode
    local axleX, axleY, axleZ = localDirectionToWorld(wheel.driveNode, 1, 0, 0)
    local upX, upY, upZ = localDirectionToWorld(rootNode, 0, 1, 0)
    local x, y, z = MathUtil.crossProduct(axleX, axleY, axleZ, upX, upY, upZ)
    if MathUtil.dotProduct(x, y, z, localDirectionToWorld(rootNode, 0, 0, 1)) < 0 then
        x, y, z = -x, -y, -z
    end
    setWorldTranslation(mount, getWorldTranslation(wheel.driveNode))
    setWorldDirection(mount, x, y, z, upX, upY, upZ)
end

---Gives every vehicle the state it starts with once the setting has changed
function RMS_TrailerHold.refresh()
    if RMS_TrailerHold.getIsActive() == wasActive then
        return
    end
    wasActive = not wasActive
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        local spec = vehicle.spec_rmsTrailerHold
        if spec ~= nil and spec.has[CHOCKS] then
            spec.held[BRAKE], spec.held[CHOCKS] = getEvenState(vehicle, getIsLoose(vehicle))
            reset(vehicle)
        end
    end
    RMS_HitchAim.refresh()
end

---Ends the loading of a vehicle once the hitches of a savegame are made, on the server
-- @param table vehicle vehicle
local function settle(vehicle)
    local spec = vehicle.spec_rmsTrailerHold
    spec.isSettled = true
    if not spec.isSaved and getIsHandled(vehicle) then
        share(vehicle, getEvenState(vehicle, getIsLoose(vehicle)))
    end
    stowByFolding(vehicle)
    reset(vehicle)
end

---Called on every frame
-- @param float dt time since the last frame (ms)
function RMS_TrailerHold.update(dt)
    if not g_currentMission:getIsServer() then
        return
    end
    if next(fresh) ~= nil then
        local vehicles = fresh
        fresh, wasActive = {}, RMS_TrailerHold.getIsActive()
        for vehicle in pairs(vehicles) do
            settle(vehicle)
        end
    end
    checkTimer = checkTimer + dt
    if checkTimer < CHECK_INTERVAL then
        return
    end
    checkTimer = 0
    for vehicle in pairs(rolling) do
        if vehicle.isAddedToPhysics then
            roll(vehicle)
        end
    end
    for vehicle, time in pairs(dragged) do
        local rootVehicle = vehicle.rootVehicle
        dragged[vehicle] = RMS_Hitch.getIsDriverless(rootVehicle) and time + CHECK_INTERVAL or 0
        if rootVehicle:getIsAIActive() or dragged[vehicle] >= RMS_Hitch.DRIVERLESS_TIME then
            share(vehicle, false, false)
        else
            -- its load changes what its park brake asks of the pedal
            follow(vehicle)
        end
    end
end

---Tells what holds an attached implement
-- @param table vehicle implement
-- @return table parts name of each part it has and whether it is set
function RMS_TrailerHold.readParts(vehicle)
    local parts = {}
    for part, name in ipairs(getIsHandled(vehicle) and PART_NAMES or {}) do
        if vehicle.spec_rmsTrailerHold.has[part] then
            table.insert(parts, { name = name, isHeld = vehicle.spec_rmsTrailerHold.held[part] })
        end
    end
    return parts
end

---
function RMS_TrailerHold.startDetachProcess(vehicle, superFunc, noEventSend, ...)
    local spec = vehicle.spec_rmsTrailerHold
    if spec ~= nil then
        spec.isDetachedByHand = not vehicle.rootVehicle:getIsAIActive()
        spec.isDetachedHere = spec.isDetachedHere or not noEventSend
    end
    return superFunc(vehicle, noEventSend, ...)
end

---Tells whether an input attacher joint is made to be towed by
-- @param table joint input attacher joint
-- @return boolean isTowed true for a drawbar or a semi-trailer
local function getIsTowedJoint(joint)
    for _, name in ipairs(TOWED_JOINTS) do
        if joint.jointType == AttacherJoints.jointTypeNameToInt[name] then
            return true
        end
    end
    return false
end

---Returns the joint made to be towed a vehicle hitches by
-- @param table vehicle vehicle
-- @return table? hitch input attacher joint of a trailed implement or a trailer, nil for any other
-- @return table? carJoint input attacher joint of a car trailer
local function getTowedJoint(vehicle)
    local hitch, carJoint = nil, nil
    for _, joint in ipairs(vehicle.spec_attachable.inputAttacherJoints) do
        if hitch == nil and getIsTowedJoint(joint) and joint.allowsDetaching ~= false then
            hitch = joint
        end
        if joint.jointType == AttacherJoints.JOINTTYPE_TRAILERCAR then
            carJoint = carJoint or joint
        end
    end
    return hitch, carJoint
end

---Returns the first and the last wheel on the left of the chassis of a vehicle
-- @param table vehicle vehicle
-- @return table front first wheel
-- @return table rear last wheel
local function getChassisWheels(vehicle)
    local largest = 0
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        largest = math.max(largest, wheel.physics.radius)
    end
    local bestRank, front, rear, frontZ, rearZ = -1, nil, nil, 0, 0
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local physics = wheel.physics
        local x, _, z = localToLocal(wheel.driveNode, vehicle.rootNode, 0, 0, 0)
        -- the game gives a wheel of a track a steering it never uses
        local isSteered = not vehicle.spec_rmsTrailerHold.trackWheels[wheel]
            and (physics.versatileYRot or physics.rotSpeed ~= 0 or wheel.steering.steeringAxleScale ~= 0)
        -- a small gauge wheel or one of a folding wing may hang in the air
        local rank = (x > 0 and 8 or 0) + (physics.radius >= largest * MAIN_RADIUS and 4 or 0) + (isSteered and 0 or 2)
            + (wheel.node == vehicle.rootNode and 1 or 0)
        if rank > bestRank then
            bestRank, front, rear, frontZ, rearZ = rank, wheel, wheel, z, z
        elseif rank == bestRank then
            if z > frontZ then
                front, frontZ = wheel, z
            elseif z < rearZ then
                rear, rearZ = wheel, z
            end
        end
    end
    return front, rear
end

---Adds a chock to a wheel, alike the one its maker drew there, else the one of the game
-- @param table vehicle vehicle
-- @param table wheel wheel
-- @param boolean isAhead true for the one turned the other way
local function addChock(vehicle, wheel, isAhead)
    local spec = vehicle.spec_wheels
    local xmlObject = WheelXMLObject.new(vehicle.xmlFile, Wheels.CONFIG_XML_PATH, spec.wheelConfigurationId,
        string.format(".wheels.wheel(%d)", wheel.wheelIndex - 1), spec.configurationIndexToParentConfigIndex)
    -- the game places a chock in the frame of the wheel, which some vehicles draw turned or tilted
    local mount, repr = createTransformGroup("rmsTrailerHoldChock"), createTransformGroup("rmsTrailerHoldChockRepr")
    link(wheel.node, mount)
    link(mount, repr)
    local chock = WheelChock.new(setmetatable({ node = mount, driveNode = mount, repr = repr, rmsWheel = wheel }, { __index = wheel }))
    chock.rmsAdded, chock.rmsIsAhead = true, isAhead
    if chock:loadFromXML(xmlObject, ".wheelChock(0)") then
        table.insert(wheel.wheelChocks, chock)
    end
    xmlObject:delete()
end

---Completes the pair of chocks of a vehicle
-- @param table vehicle vehicle
-- @param table frontWheel wheel chocked ahead on a vehicle drawn without any
-- @param table rearWheel wheel chocked behind on a vehicle drawn without any
local function completeChocks(vehicle, frontWheel, rearWheel)
    local drawn = {}
    forEachChock(vehicle, function(chock)
        table.insert(drawn, chock)
    end)
    if #drawn == 0 then
        addChock(vehicle, rearWheel, false)
        addChock(vehicle, frontWheel, true)
    elseif #drawn == 1 then
        addChock(vehicle, drawn[1].wheel, not drawn[1].isInverted)
    end
end

---Creates a point a player looks at
-- @param entityId parent node it follows
-- @param float x x (local)
-- @param float y y (local)
-- @param float z z (local)
-- @return entityId node node of the point
local function createPoint(parent, x, y, z)
    local node = createTransformGroup("rmsTrailerHoldPoint")
    link(parent, node)
    setTranslation(node, x, y, z)
    return node
end

---Returns the place of the outer side of a wheel
-- @param table wheel wheel
-- @return float x x (component of the wheel)
-- @return float y y of the axle
-- @return float z z of the axle
local function getOuterSide(wheel)
    local x, y, z = localToLocal(wheel.driveNode, wheel.node, 0, 0, 0)
    return x + (x > 0 and 0.5 or -0.5) * wheel.physics.width, y, z
end

---Returns the entries of a list that turn the park brake, or the others
-- @param table list parts of an animation, forwards or backwards
-- @param table nodes true for each node of the park brake
-- @param boolean isCrank true for those that turn it
-- @return table parts parts kept
local function pickParts(list, nodes, isCrank)
    local parts = {}
    for _, part in ipairs(list) do
        if (nodes[part.animationValues[1].node] ~= nil) == isCrank then
            table.insert(parts, part)
        end
    end
    return parts
end

---Returns the curves of a keyframe animation that turn the park brake, or the others
-- @param table? curves curve by node, nil for an animation made of parts
-- @param table nodes true for each node of the park brake
-- @param boolean isCrank true for those that turn it
-- @return table? picked curves kept
-- @return float lastTime end of the last one (ms)
local function pickCurves(curves, nodes, isCrank)
    local picked, lastTime = curves ~= nil and {} or nil, 0
    for node, curve in pairs(curves or {}) do
        if (nodes[node] ~= nil) == isCrank then
            picked[node], lastTime = curve, math.max(lastTime, curve.maxTime)
        end
    end
    return picked, lastTime
end

---Returns the park brake nodes an animation of a vehicle turns
-- @param table vehicle vehicle
-- @param string key key of the animation
-- @return table nodes true for each node of the park brake
-- @return entityId? first first of them, nil without one
-- @return float startTime time the first one starts to turn (ms)
-- @return float endTime time the last one ends (ms)
local function getCrankNodes(vehicle, key)
    local xmlFile, nodes, first, startTime, endTime = vehicle.xmlFile, {}, nil, math.huge, 0
    xmlFile:iterate(key .. ".part", function(_, partKey)
        local name = string.lower(xmlFile:getString(partKey .. "#node") or "")
        for _, word in ipairs(CRANK_WORDS) do
            local node = string.find(name, word, 1, true) ~= nil
                and xmlFile:getValue(partKey .. "#node", nil, vehicle.components, vehicle.i3dMappings) or nil
            if node ~= nil then
                local partStart = (xmlFile:getValue(partKey .. "#startTime") or xmlFile:getValue(partKey .. "#time") or 0) * 1000
                local duration = (xmlFile:getValue(partKey .. "#duration") or 0) * 1000
                nodes[node], first = true, first or node
                startTime = math.min(startTime, partStart)
                endTime = math.max(endTime, (xmlFile:getValue(partKey .. "#endTime") or 0) * 1000, partStart + duration)
            end
        end
    end)
    return nodes, first, startTime, endTime
end

---Gives the drawn park brake of a vehicle an animation of its own, and its stand one that leaves it alone
-- @param table vehicle vehicle
-- @return entityId? node node of the park brake, nil when its stand turns none
local function loadCrank(vehicle)
    local spec, crankNode = vehicle.spec_rmsTrailerHold, nil
    if vehicle.spec_animatedVehicle == nil then
        return nil
    end
    local animations = vehicle.spec_animatedVehicle.animations
    vehicle.xmlFile:iterate("vehicle.animations.animation", function(_, key)
        local name = vehicle.xmlFile:getValue(key .. "#name")
        local stand = nil
        for _, support in ipairs(vehicle.spec_attachable.supportAnimations) do
            stand = support.animationName == name and animations[name] or stand
        end
        if stand == nil or spec.crank ~= nil then
            return
        end
        local nodes, first, startTime, endTime = getCrankNodes(vehicle, key)
        local animation = {}
        if first == nil or not vehicle:loadAnimation(vehicle.xmlFile, key, animation) then
            return
        end
        if animation.samples ~= nil then
            g_soundManager:deleteSamples(animation.samples)
            animation.samples = {}
        end
        animation.name = CRANK_ANIMATION
        animation.parts, animation.partsReverse = pickParts(animation.parts, nodes, true), pickParts(animation.partsReverse, nodes, true)
        animation.curvesByNode = pickCurves(animation.curvesByNode, nodes, true)
        animations[CRANK_ANIMATION] = animation

        local whole = { parts = stand.parts, partsReverse = stand.partsReverse, curvesByNode = stand.curvesByNode, samples = stand.samples,
            duration = stand.duration }
        local rest = { parts = pickParts(stand.parts, nodes, false), partsReverse = pickParts(stand.partsReverse, nodes, false),
            duration = stand.duration }
        if stand.isKeyframe then
            rest.curvesByNode, rest.duration = pickCurves(stand.curvesByNode, nodes, false)
        end
        local restStart, restEnd = stand.isKeyframe and 0 or math.huge, stand.isKeyframe and rest.duration or 0
        for _, part in ipairs(rest.parts) do
            restStart, restEnd = math.min(restStart, part.startTime), math.max(restEnd, part.startTime + part.duration)
        end
        if stand.samples ~= nil then
            rest.samples = {}
            for _, sample in ipairs(stand.samples) do
                -- a ratchet heard while the stand is still is the one of the park brake
                local isCrank = nodes[sample.linkNode] ~= nil
                    or sample.templateName == RATCHET and (sample.startTime < restStart or sample.startTime > restEnd)
                if not isCrank then
                    table.insert(rest.samples, sample)
                end
            end
        end
        spec.crank = { stand = stand, whole = whole, rest = rest, first = startTime / animation.duration, last = endTime / animation.duration }
        crankNode = first
    end)
    return crankNode
end

---
function RMS_TrailerHold.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Attachable, specializations) and SpecializationUtil.hasSpecialization(Wheels, specializations)
end

---
function RMS_TrailerHold.initSpecialization()
    Vehicle.xmlSchemaSavegame:register(XMLValueType.STRING, SAVE_KEY, "Park brake and chocks set on an implement")
end

---
function RMS_TrailerHold.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "onLoadWheelChockFromXML", RMS_TrailerHold.onLoadWheelChockFromXML)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "removeFromPhysics", RMS_TrailerHold.removeFromPhysics)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "loadCrawlerFromConfigFile", RMS_TrailerHold.loadCrawlerFromConfigFile)
end

---
function RMS_TrailerHold.registerEventListeners(vehicleType)
    for _, name in ipairs({ "onPreLoad", "onLoad", "onLoadFinished", "onPreDelete", "onDelete", "onPostAttach", "onPostDetach",
        "onFoldTimeChanged", "onReadStream", "onWriteStream" }) do
        SpecializationUtil.registerEventListener(vehicleType, name, RMS_TrailerHold)
    end
end

---
function RMS_TrailerHold:onPreLoad(savegame)
    local spec = self.spec_rmsTrailerHold
    spec.has, spec.held, spec.nodes, spec.askedPedal, spec.trackWheels = { false, false }, { false, false }, {}, 1, {}
    spec.isOutOfRuts = false
end

---
function RMS_TrailerHold:onLoad(savegame)
    local spec, attachable = self.spec_rmsTrailerHold, self.spec_attachable
    if self.spec_motorized ~= nil or #self.spec_wheels.wheels == 0 or self.propertyState == VehiclePropertyState.SHOP_CONFIG then
        return
    end
    local hitch, carJoint = getTowedJoint(self)
    local isTowed = hitch ~= nil
    local isChocked = false
    forEachChock(self, function()
        isChocked = true
    end)
    spec.hitch, spec.isTowed = hitch, isTowed
    spec.has[BRAKE] = isTowed and math.max(attachable.brakeForce, attachable.maxBrakeForce) > 0
    spec.has[CHOCKS] = spec.has[BRAKE] or isChocked and not isTowed
    if not spec.has[CHOCKS] then
        return
    end

    local front, rear = getChassisWheels(self)
    -- a track is chocked at both of its ends
    completeChocks(self, spec.trackWheels[rear] and front or rear, rear)
    spec.nodes[CHOCKS] = {}
    for _, wheel in ipairs(self.spec_wheels.wheels) do
        if #wheel.wheelChocks > 0 then
            local x, y, z = getOuterSide(wheel)
            table.insert(spec.nodes[CHOCKS], createPoint(wheel.node, x, y - wheel.physics.radius * CHOCK_DROP, z))
        end
    end
    if spec.has[BRAKE] then
        local node = loadCrank(self)
        if node == nil and carJoint ~= nil then
            local x, y, z = localToLocal(carJoint.node, carJoint.rootNode, 0, 0, 0)
            node = createPoint(carJoint.rootNode, x, y + DRAWBAR_RISE, z - DRAWBAR_GAP)
        elseif node == nil then
            local x, y, z = getOuterSide(front)
            node = createPoint(front.node, x, y, z + front.physics.radius + BRAKE_GAP)
        end
        spec.nodes[BRAKE] = { node }
    end

    local saved = RMS_TrailerHold.getIsActive() and savegame ~= nil and not savegame.resetVehicles
        and savegame.xmlFile:getValue(savegame.key .. ".rmsTrailerHold#held") or nil
    spec.isSaved = saved ~= nil
    local names = saved ~= nil and string.split(saved, " ") or PART_NAMES
    for part, name in ipairs(PART_NAMES) do
        spec.held[part] = spec.has[part] and table.hasElement(names, name)
    end
end

---
function RMS_TrailerHold:onLoadFinished(savegame)
    local spec = self.spec_rmsTrailerHold
    if not spec.has[CHOCKS] then
        return
    end
    -- the game loads the hoses after the vehicle itself
    spec.hasAir = RMS_Hitch.getHasHose(self, RMS_Hitch.FAMILY.AIR)
    if self.isServer then
        fresh[self] = true
    end
end

---
function RMS_TrailerHold:onPreDelete()
    local crank = self.spec_rmsTrailerHold.crank
    -- the game deletes the sounds its stand has
    if crank ~= nil then
        crank.stand.samples = crank.whole.samples
    end
end

---
function RMS_TrailerHold:onDelete()
    fresh[self], rolling[self], dragged[self] = nil, nil, nil
end

---
function RMS_TrailerHold:onLoadWheelChockFromXML(superFunc, wheelChock, xmlObject, key)
    superFunc(self, wheelChock, xmlObject, key)
    if wheelChock.rmsAdded then
        wheelChock.isInverted, wheelChock.parkingNode = wheelChock.rmsIsAhead, nil
        if #wheelChock.wheel.wheelChocks == 0 or wheelChock.wheel.wheelChocks[1].rmsAdded then
            local scale = math.min(wheelChock.wheel.physics.radius / CHOCK_RADIUS, 1)
            wheelChock.scale = { scale, scale, scale }
        end
    end
end

---
function RMS_TrailerHold:loadCrawlerFromConfigFile(superFunc, crawler, ...)
    -- the game lists a track once its model is loaded, too late to choose the wheel to chock
    for _, wheelData in ipairs(crawler.wheels) do
        self.spec_rmsTrailerHold.trackWheels[wheelData.wheel] = true
    end
    return superFunc(self, crawler, ...)
end

---
function RMS_TrailerHold:removeFromPhysics(superFunc)
    -- its wheels go with its physics
    self.spec_rmsTrailerHold.slider, self.spec_rmsTrailerHold.hitchHeight = nil, nil
    return superFunc(self)
end

---
function RMS_TrailerHold:onPostAttach(attacherVehicle, inputJointDescIndex, jointDescIndex, loadFromSavegame)
    local spec = self.spec_rmsTrailerHold
    local joint = self:getInputAttacherJointByJointDescIndex(inputJointDescIndex)
    spec.isDetachedByHand, spec.isDetachedHere = nil, nil
    -- a header hung on its harvester is no trailer, a trailer on a toolbar still is one
    spec.isCarried = spec.isTowed and joint.allowsLowering and not getIsTowedJoint(joint)
    if spec.isCarried then
        reset(self)
    end
    forEachBehind(self, function(vehicle)
        if loadFromSavegame and self.isServer then
            fresh[vehicle] = true
        end
        follow(vehicle)
    end)
end

---
function RMS_TrailerHold:onPostDetach()
    local spec = self.spec_rmsTrailerHold
    local isByHand, isHere, wasCarried = spec.isDetachedByHand, spec.isDetachedHere, spec.isCarried
    spec.isDetachedByHand, spec.isDetachedHere, spec.isCarried = nil, nil, nil
    if self.isDeleting or self.isDeleted then
        return
    end
    -- a trailer left to the game is held by its brake, a weight with a hitch holds nothing
    local isAnyHeld, isAnyFree = not getIsHandled(self) and self:getBrakeForce() > 0, false
    forEachBehind(self, function(vehicle)
        if self.isServer and (not isByHand or wasCarried and vehicle == self) and getIsHandled(vehicle) then
            share(vehicle, getEvenState(vehicle, true))
        end
        follow(vehicle)
        if getIsHandled(vehicle) then
            local isHeld = getIsHeld(vehicle)
            isAnyHeld, isAnyFree = isAnyHeld or isHeld, isAnyFree or not isHeld
        end
    end)
    if wasCarried then
        reset(self)
    elseif isByHand and isHere and isAnyFree and not isAnyHeld then
        g_currentMission:showBlinkingWarning(g_i18n:getText("rms_trailerHold_loose"), RMS_Hitch.WARNING_DURATION)
    end
end

---
function RMS_TrailerHold:onFoldTimeChanged(foldAnimTime)
    if self.isServer and self.spec_rmsTrailerHold.isSettled then
        stowByFolding(self)
    end
end

---
function RMS_TrailerHold:saveToXMLFile(xmlFile, key, usedModNames)
    if not getIsHandled(self) then
        return
    end
    local held = self.spec_rmsTrailerHold.held
    local isBraked, isChocked = getEvenState(self, getIsLoose(self))
    if held[BRAKE] ~= isBraked or held[CHOCKS] ~= isChocked then
        local names = {}
        for part, name in ipairs(PART_NAMES) do
            if held[part] then
                table.insert(names, name)
            end
        end
        xmlFile:setValue(key .. "#held", #names > 0 and table.concat(names, " ") or NOTHING_HELD)
    end
end

---
function RMS_TrailerHold:onWriteStream(streamId, connection)
    for part in ipairs(PART_NAMES) do
        streamWriteBool(streamId, self.spec_rmsTrailerHold.held[part])
    end
end

---
function RMS_TrailerHold:onReadStream(streamId, connection)
    local spec = self.spec_rmsTrailerHold
    for part in ipairs(PART_NAMES) do
        spec.held[part] = streamReadBool(streamId)
    end
    spec.isSettled = true
    if spec.has[CHOCKS] then
        reset(self)
    end
end

AttacherJoints.onBrake = Utils.overwrittenFunction(AttacherJoints.onBrake, RMS_TrailerHold.onBrake)
Attachable.startDetachProcess = Utils.overwrittenFunction(Attachable.startDetachProcess, RMS_TrailerHold.startDetachProcess)
