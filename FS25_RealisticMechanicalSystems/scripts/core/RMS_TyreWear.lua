-- Copyright © 2026 Squallqt. All rights reserved.

---Wear of the tyres and tracks of machines, trailers and implements
RMS_TyreWear = {}

local SAVEGAME_KEY = "vehicles.vehicle(?).rmsTyreWear.wheelSet(?)"
local MAX_WEAR = 2
local WEAR_SYNC_STEP = 0.01
local RADIUS_STEP = 1 -- mm
local AXLE_GAP = 0.35 -- m
local GROUND_REACH = 0.1 -- m, height over the ground a support wheel still rolls at
local UPRIGHT = 0.7 -- share of the axle of a wheel that points up, past which it lies flat
local KMH_PER_MS = 3.6
local UTILITY_SIZE, UTILITY_RIM = "^_?%d+x%d", 0.18 -- size in inches, m
local KEY_KINDS = { "w", "c", "s" } -- wheel, crawler, support wheel
local TYRE_COUNT_BITS, TREAD_BITS = 3, 7
local SHARES = { "roadShare", "slipShare", "loadShare", "pressureShare" }
local SAVED_VALUES = { "wear", "roadShare", "slipShare", "loadShare", "pressureShare", "fittedAge", "usedTread", "restLoad", "fullLoad", "fullSource" }
local SAVED_TYRE_VALUES = { "pressure", "lostPressure", "leak", "leakRate", "leakStart" }
local SAVED_TYRE_STATES = { "isRuined", "isPlugged", "isApart" }

---
function RMS_TyreWear.prerequisitesPresent(specializations)
    return SpecializationUtil.hasSpecialization(Wheels, specializations)
end

---
function RMS_TyreWear.initSpecialization()
    local schema = Vehicle.xmlSchemaSavegame
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#configuration", "Wheel configuration of the set")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#wear", "Wear of each tyre and track, 1 calling its replacement")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#roadShare", "Share of the wear of each tyre and track taken on roads")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#slipShare", "Share of the wear of each tyre and track its slip added")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#loadShare", "Share of the wear of each tyre and track its overload added")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#pressureShare", "Share of the wear of each tyre its lack of air added")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#fittedAge", "Age of the vehicle when each tyre and track was fitted, in months")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#restLoad", "Load of each wheel at rest, in tons")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#fullLoad", "Heaviest load of each wheel on roads, in tons")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#fullSource", "Where the load of each wheel on roads comes from, the best last")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#refLoad", "Old name of fullLoad")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#loadSource", "Old name of fullSource")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#pressure", "Pressure of each tyre, when its leak started if it has one, in bar")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#lostPressure", "Pressure each tyre lost while its load on roads is not known, in bar")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#leak", "Leak of each tyre, 1 and 2 for a hole, 3 for a cut")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#leakRate", "Pressure the leak of each tyre takes in an hour of the game, in bar")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#leakStart", "World time the leak of each tyre counts from, in milliseconds")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#isRuined", "1 for each tyre driven flat")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#isPlugged", "1 for each tyre with a plug")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#isApart", "1 for each tyre with its own air on a wheel set from the cab")
    schema:register(XMLValueType.STRING, SAVEGAME_KEY .. "#usedTread", "Tread left on the used tyres offered for the axle of each tyre, in percent")
end

---
function RMS_TyreWear.registerEventListeners(vehicleType)
    for _, name in ipairs({ "onLoad", "onLoadFinished", "onPreDelete", "onUpdateTick", "onReadStream", "onWriteStream", "onReadUpdateStream",
        "onWriteUpdateStream", "onSaleItemSet", "onPostAttachImplement", "onPostDetachImplement" }) do
        SpecializationUtil.registerEventListener(vehicleType, name, RMS_TyreWear)
    end
end

---
function RMS_TyreWear.registerOverwrittenFunctions(vehicleType)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "getSellPrice", RMS_TyreWear.getSellPrice)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "periodChanged", RMS_TyreWear.periodChanged)
    SpecializationUtil.registerOverwrittenFunction(vehicleType, "vtpApplyPressure", RMS_TyreAir.applyCabPressure)
end

---
function RMS_TyreWear.periodChanged(vehicle, superFunc)
    superFunc(vehicle)
    if vehicle.isServer and RMS_TyreWear.getIsFollowed(vehicle) then
        RMS_TyreAir.loseMonth(vehicle)
        RMS_TyreWear.share(vehicle)
    else
        RMS_TyreWear.refresh(vehicle)
    end
end

---
function RMS_TyreWear.getSellPrice(vehicle, superFunc)
    local price = superFunc(vehicle)
    -- a machine has its own value
    if vehicle.spec_RealisticMechanicalSystems ~= nil then
        return price
    end
    local deduction = RMS_TyreWorkshop.getResaleDeduction(vehicle)
    return deduction > 0 and math.max(price - deduction, math.min(price, vehicle:getPrice() * RMS_Config.MACHINE.RESALE.MIN_SHARE)) or price
end

---Tells whether a player left the vehicle out of RMS
-- @param table vehicle vehicle
-- @return boolean isLeftOut true when left out
local function getIsLeftOut(vehicle)
    local owner = vehicle.spec_RealisticMechanicalSystems or vehicle.spec_rmsImplementGreasing
    return owner ~= nil and owner.isUntracked == true
end

---Tells whether another mod already wears the tyres, RMS then leaving them to it
-- @return boolean isWorn true when it does
function RMS_TyreWear.getIsWornByOtherMod()
    return g_modIsLoaded["FS25_useYourTyres"] == true
end

---Tells whether RMS wears tyres and tracks in this game
-- @return boolean isActive false with the setting off or another mod wearing them
function RMS_TyreWear.getIsActive()
    return RMS_Config.TYRES.ENABLED and not RMS_TyreWear.getIsWornByOtherMod()
end

---Tells whether RMS wears the tyres and tracks of a vehicle
-- @param table vehicle vehicle
-- @return boolean isFollowed true when it does
function RMS_TyreWear.getIsFollowed(vehicle)
    local spec = vehicle.spec_rmsTyreWear
    return spec ~= nil and #spec.parts > 0 and RMS_TyreWear.getIsActive() and not getIsLeftOut(vehicle)
end

---Tells whether a vehicle is towed or carried
-- @param table vehicle vehicle
-- @return boolean isTowed true without an engine to drive it, the one of an implement only working
local function getIsTowed(vehicle)
    return vehicle.spec_RealisticMechanicalSystems == nil and (vehicle.spec_motorized == nil or vehicle.spec_attachable ~= nil)
end

---Returns the visual wheels of a wheel that carry a tyre
-- @param table wheel wheel
-- @return table tyres visual wheel and tyre of each
local function getTyres(wheel)
    local tyres = {}
    for _, visualWheel in ipairs(wheel.visualWheels) do
        for _, visualPart in ipairs(visualWheel.visualParts) do
            if visualPart:isa(WheelVisualPartTire) and visualPart.node ~= nil then
                table.insert(tyres, { visualWheel = visualWheel, visualPart = visualPart })
            end
        end
    end
    return tyres
end

---Tells whether every tyre of a wheel wears
-- @param table tyres tyres of the wheel
-- @return boolean isWearable false with none, or once a steel one carries on beside the others
local function getIsWearable(tyres)
    for _, tyre in ipairs(tyres) do
        if not RMS_TyreLook.getIsWearable(tyre.visualPart) then
            return false
        end
    end
    return #tyres > 0
end

local wheelsByPath

---Returns what the wheel list of the game says of a tyre
-- @param string? path file of the tyre
-- @return table? entry entry of the list, nil for a tyre it does not have
local function getListedWheel(path)
    if wheelsByPath == nil then
        wheelsByPath = {}
        for _, wheel in ipairs(g_wheelManager.wheels) do
            wheelsByPath[string.lower(wheel.path)] = wheel
        end
    end
    return path ~= nil and wheelsByPath[string.lower(path)] or nil
end

---Returns the make, model and size folders of a tyre file
-- @param string? path file of the tyre
-- @return string? make folder of the make
-- @return string? model folder of the model
-- @return string? size name of the file
local function splitTyrePath(path)
    return string.match(path or "", "([^/]+)/([^/]+)/([^/]+)%.xml$")
end

---Returns the kind of a tyre, from its category else from its friction type
-- @param table vehicle vehicle
-- @param string? typeName friction type of its wheel, nil for a support wheel
-- @param string? path file of the tyre
-- @return string? kind kind of tyre, nil for a wheel without rubber
local function getTyreKind(vehicle, typeName, path)
    if typeName == "METALSPIKES" then
        return nil
    end
    local entry, kind = getListedWheel(path), nil
    for category in string.gmatch(entry ~= nil and entry.category or "", "%S+") do
        kind = kind or RMS_Config.TYRES.KINDS[category]
    end
    if kind == "TRACTOR" and typeName == "STREET" then
        return "INDUSTRIAL"
    elseif kind ~= nil then
        return kind
    elseif getIsTowed(vehicle) then
        return "TRAILER"
    elseif RMS_Drivetrain.getIsRoadVehicleCategory(vehicle) then
        return "ROAD"
    elseif typeName == "MUD" then
        return "TRACTOR"
    end
    return typeName == "STREET" and "INDUSTRIAL" or "BLOCK"
end

---Returns the tread height a size of tyre has new, whatever its model
-- @param string kind kind of tyre
-- @param float radius radius (m)
-- @param float width width (m)
-- @return float height height (mm)
local function getUsualHeight(kind, radius, width)
    local C = RMS_Config.TYRES
    local line = C.LUG_LINES[kind]
    if line ~= nil then
        return line.base + line.radius * radius + line.width * width
    elseif kind == "ROAD" then
        return radius >= C.TRUCK_RADIUS and C.HEIGHTS.TRUCK or C.HEIGHTS.CAR
    end
    return C.HEIGHTS[kind]
end

---Returns the share of the tread left when a tyre or track calls its replacement
-- @param string kind kind of tyre or track
-- @param float? height tread height new (mm)
-- @param boolean isTowed true under a trailer or implement
-- @return float share share of the tread
local function getWornShare(kind, height, isTowed)
    local C = RMS_Config.TYRES
    if height == nil or kind == "TRAILER" or kind == "STEEL_TRACK" or isTowed then
        return C.WORN_SHARE
    elseif kind == "INDUSTRIAL" or kind == "ROAD" then
        return math.min(C.ROAD_MIN / height, C.WORN_SHARE)
    elseif kind == "RUBBER_TRACK" then
        return C.LUG_MIN / height
    end
    -- a tread too low to be lugs, as on a ribbed front tyre, keeps the share alone
    return height >= 2 * C.LUG_MIN and math.max(C.WORN_SHARE, C.LUG_MIN / height) or C.WORN_SHARE
end

---Returns the load a size of tyre may carry, whatever its model
-- @param table visualWheel visual wheel of the tyre
-- @param string kind kind of tyre
-- @return float load load at 10 km/h (t)
local function getSizeLoad(visualWheel, kind)
    local C = RMS_Config.TYRES
    local law = (C.LUG_LINES[kind] ~= nil or kind == "BLOCK") and C.LOADS.LUG or C.LOADS.LOW
    return law.scale * visualWheel.radius ^ law.radius * visualWheel.width ^ law.width
end

---Tells whether a tyre is one of a quad or of a utility vehicle
-- @param table tyre visual wheel, tyre and shape of its tread
-- @param string kind kind of tyre
-- @return boolean isUtility true for a tyre the game lists so, or one sized in inches on a small rim it lists with those of cars or apart
local function getIsUtilityTyre(tyre, kind)
    local path = tyre.visualWheel.externalXMLFilename
    local entry = getListedWheel(path)
    local category = entry ~= nil and entry.category or ""
    if string.find(category, "ATV", 1, true) ~= nil then
        return true
    end
    local _, _, size = splitTyrePath(path)
    return (kind == "ROAD" or category == "MISC") and string.find(size or "", UTILITY_SIZE) ~= nil and tyre.shape.rim < UTILITY_RIM
end

---Returns the law a tyre of a road or utility vehicle carries its load by, whatever its size
-- @param table vehicle vehicle
-- @param table tyre visual wheel, tyre and shape of its tread
-- @param string kind kind of tyre
-- @return string? law TRUCK or UTILITY, a law of RMS_TyreLoadData, nil for the tyre of a car and any other kind
local function getRoadLaw(vehicle, tyre, kind)
    if not getIsTowed(vehicle) and getIsUtilityTyre(tyre, kind) then
        return "UTILITY"
    elseif kind ~= "ROAD" then
        return nil
    end
    local entry = getListedWheel(tyre.visualWheel.externalXMLFilename)
    -- a tyre the game does not know is the one its vehicle calls for
    local isTruckTyre = entry ~= nil and string.find(entry.category, "TRUCK", 1, true) ~= nil
        or entry == nil and RMS_Drivetrain.getMainCategory(vehicle) == "TRUCKS"
    return isTruckTyre and "TRUCK" or nil
end

---Returns a wheel with the grip its file gives it
-- @param table wheel wheel
-- @return table entry wheel, its grip and what RMS set on it
local function newWheelEntry(wheel)
    return { wheel = wheel, frictionScale = wheel.physics.frictionScale, gripShare = 1, lostHeight = 0 }
end

---Returns a tyre or track, new
-- @param string key name in the savegame
-- @param string kind kind of tyre or track
-- @param float? height tread height new (mm)
-- @param boolean isTowed true under a trailer or implement
-- @return table part tyre or track
local function newPart(key, kind, height, isTowed)
    return { key = key, kind = kind, height = height, wornShare = getWornShare(kind, height, isTowed), wheels = {}, tyres = {},
        wear = 0, roadShare = 0, slipShare = 0, loadShare = 0, pressureShare = 0, fittedAge = 0, sentWear = 0, drop = 0, rise = 0,
        fullSource = RMS_TyreAir.LOAD_SOURCE.GUESS }
end

---Returns where a wheel stands on the vehicle
-- @param table vehicle vehicle
-- @param entityId node node of the wheel
-- @return float z place along the vehicle (m), forward positive
-- @return float x place across the vehicle (m), left positive
local function getWheelPlace(vehicle, node)
    local x, _, z = localToLocal(node, vehicle.rootNode, 0, 0, 0)
    return z, x
end

---Tells whether a track is a rubber belt
-- @param table crawler crawler of the game
-- @return boolean isRubber false for one of steel links, rigid ones never scrolling
local function getIsRubberTrack(crawler)
    local isSteel = #crawler.scrollerNodes == 0
    for _, scroller in ipairs(crawler.scrollerNodes) do
        for _, node in pairs(scroller.nodes) do
            local variation = getMaterialCustomShaderVariation(getMaterial(node, 0)) or ""
            if string.startsWith(variation, "motionPathRubber") then
                return true
            end
            isSteel = isSteel or string.startsWith(variation, "motionPath")
        end
    end
    return not isSteel
end

---Returns the crawlers of a vehicle, those that share a wheel together
-- @param table vehicle vehicle
-- @return table groups crawlers and wheels of each track, from the lowest wheel index
local function groupCrawlers(vehicle)
    local groupByWheel, isGroup = {}, {}
    for _, crawler in ipairs(vehicle.spec_crawlers ~= nil and vehicle.spec_crawlers.crawlers or {}) do
        local group = { crawlers = { crawler }, wheels = {} }
        for _, entry in ipairs(crawler.wheels) do
            local other = groupByWheel[entry.wheel]
            if other == nil then
                groupByWheel[entry.wheel] = group
                table.insert(group.wheels, entry.wheel)
            elseif other ~= group then
                for _, wheel in ipairs(other.wheels) do
                    groupByWheel[wheel] = group
                    table.insert(group.wheels, wheel)
                end
                for _, otherCrawler in ipairs(other.crawlers) do
                    table.insert(group.crawlers, otherCrawler)
                end
                isGroup[other] = nil
            end
        end
        isGroup[group] = #group.wheels > 0 or nil
    end

    -- the game lists the crawlers as their models load, in any order
    local groups = table.toList(isGroup)
    for _, group in ipairs(groups) do
        table.sort(group.wheels, function(a, b)
            return a.wheelIndex < b.wheelIndex
        end)
        table.sort(group.crawlers, function(a, b)
            if a.filename ~= b.filename then
                return a.filename < b.filename
            end
            return a.isLeft and not b.isLeft
        end)
    end
    return groups
end

---Returns the tracks of a vehicle and the wheels they turn on
-- @param table vehicle vehicle
-- @return table tracks tracks
-- @return table coveredKinds kind of the track by wheel
local function buildTracks(vehicle)
    local C = RMS_Config.TYRES
    local tracks, coveredKinds = {}, {}
    for _, group in ipairs(groupCrawlers(vehicle)) do
        local isRubber = false
        for _, crawler in ipairs(group.crawlers) do
            isRubber = isRubber or getIsRubberTrack(crawler)
        end
        local kind, place, side, radius = isRubber and "RUBBER_TRACK" or "STEEL_TRACK", 0, 0, 0
        local wheels, crawlers, sides = {}, {}, {}
        for _, wheel in ipairs(group.wheels) do
            coveredKinds[wheel] = kind
            table.insert(wheels, newWheelEntry(wheel))
            local z, x = getWheelPlace(vehicle, wheel.driveNode)
            place, side, radius = place + z, side + x, math.max(radius, wheel.physics.radiusOriginal)
        end
        for _, crawler in ipairs(group.crawlers) do
            table.insert(crawlers, { crawler = crawler, shape = RMS_TyreLook.getTrackShape(crawler, isRubber) })
            sides[crawler.isLeft] = true
        end
        local height = C.HEIGHTS[kind] * (isRubber and math.min(radius / C.TRACK_RADIUS, 1) or 1)
        local part = newPart("c" .. group.wheels[1].wheelIndex, kind, height, false)
        part.crawlers, part.isTrack, part.wheels, part.usualHeight = crawlers, true, wheels, height
        part.beltCount = table.size(sides)
        part.place, part.side = place / #wheels, side / #wheels
        part.shape = crawlers[1].shape
        table.insert(tracks, part)
    end
    return tracks, coveredKinds
end

local treadsByName

---Returns the tread data of a tyre, whatever the case its file is written in
-- @param table visualWheel visual wheel of the tyre
-- @return table? tread tread of the model in RMS_TyreTreadData, nil for a model it does not have
-- @return string? size size of the tyre in RMS_TyreTreadData
-- @return string? model folder of the model
local function getTread(visualWheel)
    if treadsByName == nil then
        treadsByName = {}
        for make, models in pairs(RMS_TyreTreadData.tyres) do
            for model, tread in pairs(models) do
                local sizes = {}
                for size in pairs(tread.sizes) do
                    sizes[string.lower(size)] = size
                end
                treadsByName[string.lower(make .. "/" .. model)] = { tread = tread, model = model, sizes = sizes }
            end
        end
    end
    local make, model, size = splitTyrePath(visualWheel.externalXMLFilename)
    local entry = make ~= nil and treadsByName[string.lower(make .. "/" .. model)] or nil
    if entry == nil then
        return nil, size, model
    end
    return entry.tread, entry.sizes[string.lower(size)], entry.model
end

---Returns the tread height a tyre has new
-- @param table visualWheel visual wheel of the tyre
-- @param string kind kind of tyre
-- @return float height height (mm)
local function getNewHeight(visualWheel, kind)
    local tread, size = getTread(visualWheel)
    local sizes = tread ~= nil and size ~= nil and tread.sizes[size] or nil
    return sizes ~= nil and sizes[1] or getUsualHeight(kind, visualWheel.radius, visualWheel.width)
end

---Returns tyres as one part, each with its own tread
-- @param table vehicle vehicle
-- @param string key name in the savegame
-- @param table tyres tyres of a wheel
-- @param string? typeName friction type of the wheel, nil for a support wheel
-- @return table? part part, nil without rubber that wears
local function newTyrePart(vehicle, key, tyres, typeName)
    local kind = getIsWearable(tyres) and getTyreKind(vehicle, typeName, tyres[1].visualWheel.externalXMLFilename) or nil
    if kind == nil then
        return nil
    end
    -- twin tyres wear together, each from the tread of its own model and size
    for _, tyre in ipairs(tyres) do
        local tread, size = getTread(tyre.visualWheel)
        tyre.height = getNewHeight(tyre.visualWheel, kind)
        tyre.wornShare = getWornShare(kind, tyre.height, getIsTowed(vehicle))
        tyre.shape = RMS_TyreLook.getTyreShape(tread, size, tyre.height, tyre.visualWheel)
    end
    local _, _, model = getTread(tyres[1].visualWheel)
    local part = newPart(key, kind, tyres[1].height, getIsTowed(vehicle))
    part.shape, part.tyres, part.model = tyres[1].shape, tyres, model
    -- twin tyres are replaced together, once the first of them is due
    part.firstDueTyre = tyres[1]
    for _, tyre in ipairs(tyres) do
        if tyre.wornShare > part.firstDueTyre.wornShare then
            part.firstDueTyre = tyre
        end
    end
    part.wornShare = part.firstDueTyre.wornShare
    return part
end

---Returns the tyres of a wheel as one part, the twin ones with it
-- @param table vehicle vehicle
-- @param table wheel wheel
-- @param string? trackKind kind of the track over it, nil without one
-- @return table? part part, nil for a wheel without a tyre that wears
local function buildTyre(vehicle, wheel, trackKind)
    if trackKind == "RUBBER_TRACK" then
        return nil
    end
    local part = newTyrePart(vehicle, "w" .. wheel.wheelIndex, getTyres(wheel), WheelsUtil.getTireTypeName(wheel.physics.tireType))
    if part == nil then
        return nil
    end
    part.usualHeight = getUsualHeight(part.kind, wheel.physics.radiusOriginal, wheel.physics.width)
    part.place, part.side = getWheelPlace(vehicle, wheel.driveNode)
    part.wheels[1], part.isCovered = newWheelEntry(wheel), trackKind ~= nil
    part.hasAir = not part.isCovered and vehicle.spec_motorbike == nil
    if part.hasAir then
        wheel.physics.rmsPart, wheel.physics.rmsSquash, wheel.physics.rmsLaidSquash = part, 0, 0
    end
    part.allowedLoad, part.isRoadOnly = 0, part.kind == "ROAD" and RMS_Drivetrain.getIsRoadVehicleCategory(vehicle)
    for _, tyre in ipairs(part.tyres) do
        local roadLaw = getRoadLaw(vehicle, tyre, part.kind)
        tyre.isTruckTyre, part.isRoadOnly = roadLaw == "TRUCK", part.isRoadOnly or roadLaw == "UTILITY"
        tyre.loadTable = RMS_TyrePressure.getLoadTable(tyre.visualWheel, part.kind, roadLaw, getSizeLoad(tyre.visualWheel, part.kind))
        tyre.volume, tyre.fieldPressures = RMS_TyrePressure.getVolume(tyre.visualWheel), {}
        part.allowedLoad = part.allowedLoad + tyre.loadTable.top
    end
    part.isPulling = part.hasAir and not part.isRoadOnly and not getIsTowed(vehicle) and not RMS_Drivetrain.getIsRoadVehicleCategory(vehicle)
    return part
end

---Returns the nodes the animations of a vehicle show and hide
-- @param table vehicle vehicle
-- @return table nodes true by node
local function getSwitchedNodes(vehicle)
    local nodes = {}
    for _, animation in pairs(vehicle.spec_animatedVehicle ~= nil and vehicle.spec_animatedVehicle.animations or {}) do
        for _, part in ipairs(animation.parts) do
            for _, value in ipairs(part.animationValues) do
                if value.name == "visibility" or value.name == "visibilityInter" then
                    nodes[value.node] = true
                end
            end
        end
    end
    return nodes
end

---Tells whether a vehicle has a wheel, and whether an animation puts it away
-- @param table vehicle vehicle
-- @param entityId node node of the wheel
-- @param table switchedNodes nodes of getSwitchedNodes
-- @return boolean isFitted false for a wheel its configuration hides
-- @return boolean isSwitched true when an animation shows and hides it
local function readDrawnWheel(vehicle, node, switchedNodes)
    local isComponent = {}
    for _, component in ipairs(vehicle.components) do
        isComponent[component.node] = true
    end
    local isShown = true
    while node ~= 0 and not isComponent[node] do
        if switchedNodes[node] then
            return true, true
        end
        isShown = isShown and getVisibility(node)
        node = getParent(node)
    end
    return isShown, false
end

---Returns the support wheels of a vehicle, its packer tyres with them, that the game draws without physics
-- @param table vehicle vehicle
-- @return table parts tyres, a lone wheel lying flat left out: the spare one
local function buildSupports(vehicle)
    local parts, firstDrawings = {}, {}
    local visualWheels, switchedNodes = vehicle.spec_wheels.dynamicallyLoadedWheels, getSwitchedNodes(vehicle)
    -- wheels with physics an animation puts away are drawn again where they stay: those drawings are no wheel of their own
    local arePutAway = false
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local _, isSwitched = readDrawnWheel(vehicle, wheel.driveNode, switchedNodes)
        arePutAway = arePutAway or isSwitched
    end
    for index, visualWheel in ipairs(visualWheels) do
        local isFitted, isSwitched = readDrawnWheel(vehicle, visualWheel.node, switchedNodes)
        local isItsOwn = isFitted and not (isSwitched and arePutAway)
        local part = isItsOwn and newTyrePart(vehicle, "s" .. index, getTyres({ visualWheels = { visualWheel } }), nil) or nil
        if part ~= nil then
            local node = part.tyres[1].visualPart.node
            local _, axleY = localDirectionToLocal(node, vehicle.rootNode, 1, 0, 0)
            part.isSupport, part.position = true, "support"
            part.usualHeight = getUsualHeight(part.kind, visualWheel.radius, visualWheel.width)
            part.place, part.side = getWheelPlace(vehicle, node)
            if isSwitched then
                -- two drawings of a wheel, at work and folded, where both may cross
                local name = (visualWheel.externalXMLFilename or "") .. (visualWheel.isLeft and "left" or "right")
                local first = firstDrawings[name]
                if first ~= nil then
                    part.tyres[1].isCopy = true
                    table.insert(first.tyres, part.tyres[1])
                    table.insert(parts, first)
                end
                firstDrawings[name] = first == nil and part or nil
            elseif #visualWheels > 1 or math.abs(axleY) < UPRIGHT then
                table.insert(parts, part)
            end
        end
    end
    for _, part in pairs(firstDrawings) do
        table.insert(parts, part)
    end
    return parts
end

---Returns the place where the front tyres and tracks end and the rear ones start, at the widest gap
-- @param table vehicle vehicle
-- @param table parts tyres and tracks, those that never wear too
-- @return float? place place along the vehicle (m), nil when they all stand together
local function getAxleSplit(vehicle, parts)
    table.sort(parts, function(a, b)
        return a.place > b.place
    end)
    local widest, second, split, radius = 0, 0, nil, 0
    for index, part in ipairs(parts) do
        radius = math.max(radius, part.wheels[1].wheel.physics.radiusOriginal)
        local gap = index > 1 and parts[index - 1].place - part.place or 0
        if gap > widest then
            widest, second, split = gap, widest, part.place + gap / 2
        else
            second = math.max(second, gap)
        end
    end
    if getIsTowed(vehicle) then
        -- past two axles, those of a bogie stand close, or evenly apart
        return widest > (second > AXLE_GAP and radius * 4 or radius) and second < widest * 0.8 and split or nil
    end
    return widest > radius and split or nil
end

---Numbers the axles from front to rear, the tyres under a steel track left out, the support wheels together after the last one
-- @param table parts tyres and tracks, from front to rear, support wheels last
-- @return integer count number of axles, support wheels left out
local function numberAxles(parts)
    local count, place = 0, nil
    for _, part in ipairs(parts) do
        if part.isSupport then
            part.axle = count + 1
        elseif not part.isCovered then
            if place == nil or place - part.place > AXLE_GAP then
                count, place = count + 1, part.place
            end
            part.axle = count
        end
    end
    return count
end

---Lists the tyres and tracks of a vehicle and groups them front and rear, then by axle
-- @param table vehicle vehicle
local function buildParts(vehicle)
    local spec = vehicle.spec_rmsTyreWear
    local tracks, coveredKinds = buildTracks(vehicle)
    spec.parts, spec.groups = tracks, {}
    local standing = {}
    for _, wheel in ipairs(vehicle.spec_wheels.wheels) do
        local part = buildTyre(vehicle, wheel, coveredKinds[wheel])
        if part ~= nil then
            table.insert(spec.parts, part)
        elseif coveredKinds[wheel] == nil and #getTyres(wheel) > 0 then
            local place = getWheelPlace(vehicle, wheel.driveNode)
            table.insert(standing, { place = place, wheels = { { wheel = wheel } } })
        end
    end
    for _, part in ipairs(spec.parts) do
        table.insert(standing, part)
    end
    for _, part in ipairs(buildSupports(vehicle)) do
        table.insert(spec.parts, part)
    end
    spec.partsByKey = {}
    for _, part in ipairs(spec.parts) do
        spec.partsByKey[part.key] = part
    end
    table.sort(spec.parts, function(a, b)
        if a.isSupport ~= b.isSupport then
            return b.isSupport == true
        elseif a.place ~= b.place then
            return a.place > b.place
        end
        return a.key < b.key
    end)

    spec.axleCount, spec.hasAir = numberAxles(spec.parts), false
    RMS_TyreAir.pairWheels(spec.parts)
    RMS_TyreAir.findSupports(vehicle)
    for _, part in ipairs(spec.parts) do
        spec.hasAir = spec.hasAir or part.hasAir == true
    end
    local split = getAxleSplit(vehicle, standing)
    local groups = {}
    for _, part in ipairs(spec.parts) do
        part.position = part.position or split == nil and "single" or part.place < split and "rear" or "front"
        local name = part.position .. (part.isTrack and "Track" or "Tyre")
        local group = groups[name]
        if group == nil then
            group = { name = name, position = part.position, isTrack = part.isTrack == true, parts = {}, axles = {} }
            groups[name] = group
            table.insert(spec.groups, group)
        end
        local axle = group.axles[#group.axles]
        if axle == nil or axle[1].axle ~= part.axle then
            axle = {}
            table.insert(group.axles, axle)
        end
        table.insert(axle, part)
        table.insert(group.parts, part)
    end
end

---Returns the wear of a tyre or track in a normal use: over an hour of field work, or over a distance
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @return float? hourWear wear of an hour rolled in a field, in hours of real work, nil for a part counted by its distance
-- @return float? distanceWear wear of a real kilometre, nil for a part counted by its hours
local function getWearRates(vehicle, part)
    local C = RMS_Config.TYRES
    local profile = not getIsTowed(vehicle) and RMS_Fluids.getProfileName(vehicle) or "TOWED"
    local factor = part.isCovered and C.COVERED_WEAR or 1
    if C.DISTANCES[profile] ~= nil and not part.isTrack then
        return nil, factor / C.DISTANCES[profile]
    end

    local lives = C.LIVES[part.kind] or C.LIVES[profile] or C.LIVES.HARVEST
    if profile == "TRACTOR" and C.LIVES[part.kind] == nil then
        lives = RMS_Fluids.getEnginePower(vehicle) > C.LARGE_TRACTOR_POWER and C.LIVES.LARGE_TRACTOR or C.LIVES.SMALL_TRACTOR
    end
    local position = part.position == "front" and "front" or "rear"
    local modelWear = C.MODEL_WEAR[part.model or ""]
    if modelWear ~= nil then
        factor = factor * modelWear[position]
    end
    if part.height ~= nil and part.usualHeight ~= nil then
        factor = factor * part.usualHeight * (1 - getWornShare(part.kind, part.usualHeight, false)) / (part.height * (1 - part.wornShare))
    end
    local roadShare = lives.roadShare or C.ROAD_SHARE
    return factor / (lives[position] * C.RUNNING_SHARE * (1 - roadShare + roadShare * C.ROAD_WEAR)), nil
end

---Returns the hours of the hour meter a tyre or track lasts in a normal use
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @return float hours hours until its replacement
local function getLifeHours(vehicle, part)
    local C = RMS_Config.TYRES
    local workHours = RMS_Utils.getWorkHours(1, vehicle.spec_rmsTyreWear.categoryName)
    if part.distanceWear ~= nil then
        return 1 / (part.distanceWear * C.HOURLY_DISTANCE * workHours)
    end
    return 1 / (part.hourWear * C.RUNNING_SHARE * (1 - C.ROAD_SHARE + C.ROAD_SHARE * C.ROAD_WEAR) * workHours)
end

---Returns how many lives of a tyre or track the hours of the vehicle stand for in a normal use
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @return float lives lives spent
local function getLivesOfHours(vehicle, part)
    return vehicle:getOperatingTime() / 3600000 / getLifeHours(vehicle, part)
end

---Returns the age of the rubber of a used tyre, by the hours its wear stands for in a normal use
-- @param table vehicle vehicle
-- @param table part tyre
-- @param float wear wear
-- @return integer age age (months), a month at least and never one that cracks it
function RMS_TyreWear.getUsedAge(vehicle, part, wear)
    local C, spec = RMS_Config.MACHINE.RESALE, vehicle.spec_rmsTyreWear
    local profile = not getIsTowed(vehicle) and RMS_Fluids.getProfileName(vehicle) or ""
    local hours = wear * getLifeHours(vehicle, part) * RMS_Utils.getWorkHours(1, spec.categoryName)
    local years = hours / C.CLASSES[C.PROFILE_CLASSES[profile] or "TRACTOR"].hoursPerYear
    return math.clamp(math.floor(years * Environment.PERIODS_IN_YEAR), 1, spec.crackAge - 1)
end

---Returns the wear of a tyre or track on an average vehicle of the same hours, replaced at any time once a life has run
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @return float wear wear
function RMS_TyreWear.getUsualWear(vehicle, part)
    return math.min(getLivesOfHours(vehicle, part), 0.5)
end

---Returns the ages the rubber of a tyre or track starts to crack at and calls its replacement at
-- @param table vehicle vehicle
-- @return integer crackAge age of the first cracks (months)
-- @return integer ageLimit age of the replacement (months)
local function getAgeLimits(vehicle)
    local C = RMS_Config.TYRES
    if not getIsTowed(vehicle) and RMS_Drivetrain.getHarvestKind(vehicle) ~= nil then
        return C.HARVEST_CRACK_AGE, C.HARVEST_AGE_LIMIT
    end
    return C.CRACK_AGE, C.AGE_LIMIT
end

---Returns the share of the cracks the age of a tyre or track gives its rubber
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @return float share share, 1 once its age calls its replacement
local function getCrackShare(vehicle, part)
    if part.kind == "STEEL_TRACK" then
        return 0
    end
    local spec = vehicle.spec_rmsTyreWear
    return math.clamp((vehicle.age - part.fittedAge - spec.crackAge + 1) / (spec.ageLimit - spec.crackAge + 1), 0, 1)
end

---Tells whether the rubber of a tyre or track is cracked by its age
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @return boolean isCracked true past its age
function RMS_TyreWear.getIsCracked(vehicle, part)
    return part.kind ~= "STEEL_TRACK" and vehicle.age - part.fittedAge >= vehicle.spec_rmsTyreWear.ageLimit
end

---Returns the share of the tread of a tyre or track gone
-- @param table part tyre or track
-- @return float share share, 1 when smooth
function RMS_TyreWear.getTreadLost(part)
    return math.min(part.wear * (1 - part.wornShare), 1)
end

---Returns the wear of a tyre or track, of one of its twin tyres against its own limit
-- @param table part tyre or track
-- @param table? tyre tyre of the part, the one due first when nil
-- @return float wear wear, 1 at the limit
function RMS_TyreWear.getWear(part, tyre)
    return tyre ~= nil and part.wear * (1 - part.wornShare) / (1 - tyre.wornShare) or part.wear
end

---Returns how close a tyre or track is to its replacement, cracked rubber calling it
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @param table? tyre tyre of the part, the one due first when nil
-- @return float share share, 1 when due
function RMS_TyreWear.getReplacementShare(vehicle, part, tyre)
    local wear = RMS_TyreWear.getWear(part, tyre)
    return RMS_TyreWear.getIsCracked(vehicle, part) and math.max(wear, 1) or wear
end

---Returns the share of its grip a tyre or track keeps off the roads
-- @param table part tyre or track
-- @return float share share, all of it for a support wheel, that drives nothing
function RMS_TyreWear.getGripShare(part)
    if part.isSupport then
        return 1
    end
    local C = RMS_Config.TYRES.GRIP
    local loss = math.clamp((RMS_TyreWear.getTreadLost(part) - C.start) / (C.finish - C.start), 0, 1)
    return 1 - loss * (1 - C.share)
end

---Returns the hours of the hour meter a tyre or track has left in a normal use
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @param table? tyre tyre of the part, the one due first when nil
-- @return float hours hours, 0 once its replacement is due
function RMS_TyreWear.getHoursLeft(vehicle, part, tyre)
    local lifeHours = getLifeHours(vehicle, part)
    if tyre ~= nil then
        lifeHours = lifeHours * (1 - tyre.wornShare) / (1 - part.wornShare)
    end
    return math.max(1 - RMS_TyreWear.getReplacementShare(vehicle, part, tyre), 0) * lifeHours
end

---Returns the share of the wear of a tyre or track the roads make in a normal use
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @return float share share, none for a support wheel, whose ground the game does not tell
local function getUsualRoadShare(vehicle, part)
    local C = RMS_Config.TYRES
    if part.isSupport then
        return 0
    elseif part.distanceWear ~= nil then
        return getIsTowed(vehicle) and C.ROAD_DISTANCE_SHARE or 1
    end
    return C.ROAD_SHARE * C.ROAD_WEAR / (1 - C.ROAD_SHARE + C.ROAD_SHARE * C.ROAD_WEAR)
end

---Gives the tyres and tracks the wear of the past of the vehicle, replaced in time by its owner
-- @param table vehicle vehicle
-- @param boolean isSaved true for a vehicle of a savegame, whose odometer counted its distance, false for one bought used
local function seedWear(vehicle, isSaved)
    local spec = vehicle.spec_rmsTyreWear
    local kilometers = isSaved and RMS_Utils.getOdometerKilometers(vehicle) or nil
    local workHours = RMS_Utils.getWorkHours(1, spec.categoryName)
    spec.isUnseeded = false
    for _, part in ipairs(spec.parts) do
        local lives = kilometers ~= nil and part.distanceWear ~= nil and kilometers * workHours * part.distanceWear
            or getLivesOfHours(vehicle, part)
        part.wear = lives - math.floor(lives)
        local months = lives > 0 and vehicle.age * part.wear / lives or vehicle.age
        -- rubber replaced by its age takes its wear with it
        if part.kind ~= "STEEL_TRACK" and months >= spec.ageLimit then
            part.wear = part.wear * (months % spec.ageLimit) / months
            months = months % spec.ageLimit
        end
        part.fittedAge = math.floor(vehicle.age - months)
        part.roadShare = getUsualRoadShare(vehicle, part)
    end
end

---Tells whether a wheel stands on a road
-- @param table physics physics of the wheel
-- @return boolean isOnRoad true on a road
local function getIsOnRoad(physics)
    return not physics.hasSnowContact and WheelsUtil.getGroundType(physics.densityType ~= FieldGroundType.NONE,
        physics.contact ~= WheelContactType.GROUND, physics.groundDepth) == WheelsUtil.GROUND_ROAD
end

---Sets the grip a wheel keeps, sent to the physics once it changes
-- @param table entry wheel entry
-- @param float share share of its grip
local function setGripShare(entry, share)
    if math.abs(entry.gripShare - share) < 0.005 then
        return
    end
    entry.gripShare = share
    entry.wheel.physics.frictionScale = entry.frictionScale * share
    entry.wheel.physics.isFrictionDirty = true
end

---Has Variable Tire Pressure squash a wheel again, from its new radius
-- @param table vehicle vehicle
-- @param table physics physics of the wheel
local function setPressureBaseRadius(vehicle, physics)
    local pressure = vehicle.spec_variableTirePressure
    if pressure == nil then
        return
    end
    local groups = pressure._vtpTractorGroups or {}
    local front, rear = groups.front or {}, groups.rear or {}
    for _, list in ipairs({ pressure._wheelPhys or {}, front.wheelPhys or {}, rear.wheelPhys or {} }) do
        for _, item in ipairs(list) do
            if item.physics == physics then
                item.r0 = physics.radiusOriginal
            end
        end
    end
    pressure._lastPhysicsDeltaW = nil
end

---Lowers the radius of a wheel by the tread gone, past a step
-- @param table entry wheel entry
-- @param float lostHeight tread gone (mm)
local function setLostHeight(entry, lostHeight)
    if math.abs(entry.lostHeight - lostHeight) < RADIUS_STEP and (lostHeight > 0 or entry.lostHeight == 0) then
        return
    end
    local drop = (lostHeight - entry.lostHeight) / 1000 -- m
    entry.lostHeight = lostHeight
    local physics = entry.wheel.physics
    physics.radiusOriginal = physics.radiusOriginal - drop
    physics.radius = physics.radius - drop
    physics.isPositionDirty = true
    setPressureBaseRadius(entry.wheel.vehicle, physics)
end

---Keeps a vehicle awake until its wheels are weighed, on the server: once parked it would sleep before
-- @param table vehicle vehicle
local function keepAwake(vehicle)
    local spec = vehicle.spec_rmsTyreWear
    if vehicle.isServer and spec.hasAir and not spec.isRestWeighed and RMS_TyreWear.getIsFollowed(vehicle) then
        vehicle:raiseActive()
    end
end

---Gives the tyres and tracks the radius, the grip and the look of their wear, those of new ones on a vehicle left out
-- @param table vehicle vehicle
function RMS_TyreWear.refresh(vehicle)
    local spec = vehicle.spec_rmsTyreWear
    if spec == nil then
        return
    end
    local isFollowed = RMS_TyreWear.getIsFollowed(vehicle)
    RMS_TyreAir.takeFromCab(vehicle, isFollowed)
    for _, part in ipairs(spec.parts) do
        local treadLost = isFollowed and RMS_TyreWear.getTreadLost(part) or 0
        if not part.isCovered then
            for _, entry in ipairs(part.wheels) do
                setLostHeight(entry, treadLost * (part.shape ~= nil and part.shape.height * 1000 or part.height or 0))
                if vehicle.isServer and not isFollowed then
                    setGripShare(entry, 1)
                end
            end
            RMS_TyreLook.apply(part, treadLost, isFollowed and getCrackShare(vehicle, part) or 0)
        end
    end
    RMS_TyreAir.refresh(vehicle, isFollowed)
    keepAwake(vehicle)
end

---Returns how fast a wheel wears its tyre or track against normal work, 0 on snow and while it does not roll
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @param table physics physics of the wheel
-- @param boolean isOnRoad true on a road
-- @return float factor factor of the wear
-- @return float speed speed of the tread (m/s)
-- @return float slipFactor part of the factor its slip makes
-- @return float loadFactor part of the factor its overload makes
-- @return float pressureFactor part of the factor its lack of air makes
local function getWheelWearFactor(vehicle, part, physics, isOnRoad)
    local C = RMS_Config.TYRES
    local node, shape = physics.wheel.node, physics.wheelShape
    local groundSpeed = math.abs(vehicle.lastSpeedReal * 1000)
    local speed = math.max(math.abs(getWheelShapeAxleSpeed(node, shape) * physics.radius), groundSpeed)
    if speed < C.ROLLING_SPEED then
        return 0, 0, 1, 1, 1
    elseif physics.hasSnowContact then
        return 0, speed, 1, 1, 1
    end
    local slip = math.min(math.abs((getWheelShapeSlip(node, shape))), 1)
    local slipFactor, loadFactor, pressureFactor = math.max(slip / C.NORMAL_SLIP, 1), 1, 1
    if part.allowedLoad ~= nil and not part.isCovered then
        local overload, lack = 1, 1
        if part.hasAir then
            -- its slip counts apart
            overload, lack = RMS_TyreAir.getWearRatios(vehicle, part, groundSpeed * KMH_PER_MS)
        end
        overload = math.max(physics:getTireLoad() / part.allowedLoad, overload, 1)
        -- the worst of both strains the casing, not their sum
        if lack > overload then
            pressureFactor = lack ^ C.OVERLOAD_EXPONENT
        else
            loadFactor = overload ^ C.OVERLOAD_EXPONENT
        end
    end
    local roadFactor = isOnRoad and part.hourWear ~= nil and C.ROAD_WEAR or 1
    return slipFactor * loadFactor * pressureFactor * roadFactor, speed, slipFactor, loadFactor, pressureFactor
end

---Returns a share of the wear once some more is added
-- @param float share share so far
-- @param float wear wear so far
-- @param float addedShare share of the wear added
-- @param float added wear added
-- @return float share share
local function mixShare(share, wear, addedShare, added)
    return (share * wear + addedShare * added) / (wear + added)
end

---Returns the wear of a tyre or track counted in hours of the hour meter, up to its tread gone
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @param float wear wear in hours of real work
-- @return float wear wear
local function getAddedWear(vehicle, part, wear)
    return math.min(wear * RMS_Utils.getWorkHours(1, vehicle.spec_rmsTyreWear.categoryName), math.max(1 / (1 - part.wornShare) - part.wear, 0))
end

---Tells whether a support wheel rolls on the ground, the game giving it no contact
-- @param table vehicle vehicle
-- @param table part support wheel
-- @return boolean isRolling false while the tool is raised, folded or standing, and on snow
local function getIsSupportRolling(vehicle, part)
    if math.abs(vehicle.lastSpeedReal * 1000) < RMS_Config.TYRES.ROLLING_SPEED then
        return false
    end
    for _, tyre in ipairs(part.tyres) do
        local node = tyre.visualPart.node
        local _, axleY = localDirectionToWorld(node, 1, 0, 0)
        local x, y, z = getWorldTranslation(node)
        if getEffectiveVisibility(node) and math.abs(axleY) < UPRIGHT
            and y - tyre.visualWheel.radius < getTerrainHeightAtWorldPos(g_terrainNode, x, 0, z) + GROUND_REACH then
            return g_currentMission.snowSystem:getSnowHeightAtArea(x, z, x + 0.1, z + 0.1, x + 0.1, z) == 0
        end
    end
    return false
end

---Wears a support wheel by the way it rolled since the last step
-- @param table vehicle vehicle
-- @param table part support wheel
-- @param float elapsed time since the last step (ms)
-- @param boolean isWearing false on a machine lent for a contract
local function advanceSupport(vehicle, part, elapsed, isWearing)
    local isRolling = getIsSupportRolling(vehicle, part)
    part.wearFactor = isRolling and 1 or 0
    if not isRolling or not isWearing then
        return
    end
    local wear = getAddedWear(vehicle, part, part.hourWear ~= nil and part.hourWear * elapsed / 3600000
        or part.distanceWear * math.abs(vehicle.lastSpeedReal) * elapsed / 1000)
    if wear > 0 then
        part.roadShare = mixShare(part.roadShare, part.wear, 0, wear)
        part.wear = part.wear + wear
    end
end

---Wears a tyre or track by what its wheels did since the last step
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @param float elapsed time since the last step (ms)
-- @param boolean isWearing false on a machine lent for a contract
local function advancePart(vehicle, part, elapsed, isWearing)
    local gripShare = RMS_TyreWear.getGripShare(part)
    local factorSum, distanceSum, roadSum, slipSum, loadSum, pressureSum, rolled, count = 0, 0, 0, 0, 0, 0, 0, 0
    for _, entry in ipairs(part.wheels) do
        local physics = entry.wheel.physics
        if physics.wheelShapeCreated and physics.hasGroundContact then
            local isOnRoad = getIsOnRoad(physics)
            local factor, speed, slipFactor, loadFactor, pressureFactor = getWheelWearFactor(vehicle, part, physics, isOnRoad)
            factorSum, distanceSum = factorSum + factor, distanceSum + factor * speed * elapsed / 1000000
            roadSum, count, rolled = roadSum + (isOnRoad and factor or 0), count + 1, math.max(rolled, speed * elapsed / 1000000)
            slipSum, loadSum = slipSum + factor * (1 - 1 / slipFactor), loadSum + factor * (1 - 1 / loadFactor)
            pressureSum = pressureSum + factor * (1 - 1 / pressureFactor)
            if not part.isCovered then
                -- pressure changes the grip of machines that pull alone, in fields alone
                local isPulling = part.isPulling and physics.densityType ~= FieldGroundType.NONE
                setGripShare(entry, isOnRoad and 1 or gripShare * (isPulling and RMS_TyreAir.getGripShare(vehicle, part) or 1))
            end
        end
    end
    part.wearFactor = count > 0 and factorSum / count or 0
    if part.hasAir and rolled > 0 then
        RMS_TyreAir.ruinFlat(vehicle, part)
    end
    if rolled == 0 or not isWearing then
        return
    end
    if part.hasAir then
        local C = RMS_Config.TYRES
        local meterHours = part.distanceWear ~= nil and rolled / C.HOURLY_DISTANCE or elapsed / 3600000 / C.RUNNING_SHARE
        RMS_TyreAir.drawPunctures(vehicle, part, meterHours)
    end

    local wear = getAddedWear(vehicle, part, part.hourWear ~= nil and part.hourWear * part.wearFactor * elapsed / 3600000
        or part.distanceWear * distanceSum / count)
    if wear > 0 then
        part.roadShare = mixShare(part.roadShare, part.wear, roadSum / factorSum, wear)
        part.slipShare = mixShare(part.slipShare, part.wear, slipSum / factorSum, wear)
        part.loadShare = mixShare(part.loadShare, part.wear, loadSum / factorSum, wear)
        part.pressureShare = mixShare(part.pressureShare, part.wear, pressureSum / factorSum, wear)
        part.wear = part.wear + wear
    end
end

---
function RMS_TyreWear:onUpdateTick(dt)
    local spec = self.spec_rmsTyreWear
    if not self.isServer or #spec.parts == 0 then
        return
    end
    if spec.isUnseeded then
        seedWear(self, false)
        RMS_TyreWear.share(self)
    end
    keepAwake(self)
    spec.elapsed = spec.elapsed + dt
    if spec.elapsed < RMS_Config.TYRES.STEP_MS then
        return
    end
    local elapsed = spec.elapsed
    spec.elapsed = 0
    if not RMS_TyreWear.getIsFollowed(self) then
        return
    end

    RMS_TyreAir.advance(self, elapsed)
    local isWearing = self.propertyState ~= VehiclePropertyState.MISSION
    local hasMoved = false
    for _, part in ipairs(spec.parts) do
        if part.isSupport then
            advanceSupport(self, part, elapsed, isWearing)
        else
            advancePart(self, part, elapsed, isWearing)
        end
        hasMoved = hasMoved or math.abs(part.wear - part.sentWear) >= WEAR_SYNC_STEP
    end
    if hasMoved then
        RMS_TyreWear.share(self)
    end
end

---Shows the wear and the air of the tyres of a vehicle and sends them to the players, on the server
-- @param table vehicle vehicle
function RMS_TyreWear.share(vehicle)
    local spec = vehicle.spec_rmsTyreWear
    for _, part in ipairs(spec.parts) do
        part.sentWear = part.wear
        for _, tyre in ipairs(part.hasAir and part.tyres or {}) do
            tyre.sentPressure = RMS_TyreAir.getPressure(vehicle, part, tyre)
        end
    end
    RMS_TyreWear.refresh(vehicle)
    vehicle:raiseDirtyFlags(spec.dirtyFlag)
end

---Fits a tyre or track, new or used
-- @param table vehicle vehicle
-- @param table part tyre or track
-- @param table? offer wear and age (months) of a used one, nil for a new one
function RMS_TyreWear.renew(vehicle, part, offer)
    part.wear, part.roadShare, part.slipShare, part.loadShare, part.pressureShare, part.fittedAge = 0, 0, 0, 0, 0, vehicle.age
    if offer ~= nil then
        part.wear, part.roadShare, part.fittedAge = offer.wear, getUsualRoadShare(vehicle, part), vehicle.age - offer.age
    end
    if part.hasAir then
        RMS_TyreAir.renew(vehicle, part)
    end
end

---Returns the name of the wheel configuration fitted
-- @param table vehicle vehicle
-- @return string name name in the savegame, empty for a vehicle with a single set
local function getConfigurationName(vehicle)
    local item = vehicle.spec_wheels.configItem
    return item ~= nil and item.saveId or ""
end

---Gives a wheel the air it had in a savegame
-- @param table part tyre part
-- @param table set wheel set of the savegame
local function mountAir(part, set)
    part.restLoad, part.fullLoad = set.restLoad[part.key], set.fullLoad[part.key]
    part.fullSource = part.fullLoad ~= nil and set.fullSource[part.key] or RMS_TyreAir.LOAD_SOURCE.GUESS
    for index, tyre in ipairs(part.tyres) do
        local key = part.key .. "." .. index
        for _, name in ipairs(SAVED_TYRE_VALUES) do
            tyre[name] = set[name][key]
        end
        tyre.leak = tyre.leakRate ~= nil and tyre.leak or nil
        for _, name in ipairs(SAVED_TYRE_STATES) do
            tyre[name] = set[name][key] == 1
        end
    end
end

---Puts the saved wheel sets on the vehicle: the fitted one takes its wear back, one never seen is new
-- @param table vehicle vehicle
local function mountSavedSet(vehicle)
    local spec = vehicle.spec_rmsTyreWear
    local name = getConfigurationName(vehicle)
    local fittedSet, lastSet = spec.savedSets[name], spec.savedSets[spec.lastSetName]
    spec.isUnseeded, spec.isRestWeighed = next(spec.savedSets) == nil, true
    local weighedParts = {}
    for _, part in ipairs(spec.parts) do
        RMS_TyreWear.renew(vehicle, part)
        -- support wheels stay on the tool whatever its wheels
        local set = part.isSupport and lastSet or fittedSet
        part.usedTread = set ~= nil and set.usedTread[part.key] or nil
        if set ~= nil then
            part.wear = math.clamp(set.wear[part.key] or 0, 0, 1 / (1 - part.wornShare))
            for _, name in ipairs(SHARES) do
                part[name] = math.clamp(set[name][part.key] or 0, 0, 1)
            end
            part.fittedAge = set.fittedAge[part.key] or vehicle.age
            if part.hasAir then
                mountAir(part, set)
            end
        end
        if part.hasAir and part.restLoad ~= nil then
            table.insert(weighedParts, part)
        end
        spec.isRestWeighed = spec.isRestWeighed and (not part.hasAir or part.restLoad ~= nil)
    end
    RMS_TyreAir.rate(vehicle, weighedParts)
    if vehicle.isServer then
        RMS_TyreWorkshop.drawUsedOffers(vehicle)
    end
    spec.savedSets[name] = nil
end

---Takes the loads a savegame has under their old names, kept only for the set fitted on a machine without a bogie: the others are weighed again. The
-- tyres of a trailer then lose the pressure those loads gave them, but for a tyre with a hole, an empty or a lost one and one apart from the cab
-- @param table vehicle vehicle
-- @param string name wheel configuration of the set
-- @param table set saved values of the set
-- @param string loads heaviest load of each wheel on roads
-- @param string sources where these loads came from
local function takeOldLoads(vehicle, name, set, loads, sources)
    local spec = vehicle.spec_rmsTyreWear
    local isKept = not getIsTowed(vehicle) and name == getConfigurationName(vehicle)
    for _, support in ipairs(spec.supports) do
        isKept = isKept and support.axleCount == 1
    end
    if isKept then
        set.fullLoad, set.fullSource = RMS_Utils.numbersFromText(loads), RMS_Utils.numbersFromText(sources)
        return
    end
    set.restLoad = {}
    for key, pressure in pairs(spec.isTrailed and set.pressure or {}) do
        if pressure > 0 and set.leak[key] == nil and set.isRuined[key] ~= 1 and set.isApart[key] ~= 1 then
            set.pressure[key] = nil
        end
    end
end

---Reads the wheel sets of a savegame
-- @param table vehicle vehicle
-- @param table xmlFile savegame file
-- @param string key key of the specialization
-- @return table sets saved values of each tyre and track, by wheel configuration
-- @return string lastName name of the set fitted when saved
local function readSavedSets(vehicle, xmlFile, key)
    local sets, lastName = {}, nil
    xmlFile:iterate(key .. ".wheelSet", function(_, setKey)
        local name = xmlFile:getValue(setKey .. "#configuration", "")
        lastName = lastName or name
        sets[name] = {}
        for _, names in ipairs({ SAVED_VALUES, SAVED_TYRE_VALUES, SAVED_TYRE_STATES }) do
            for _, valueName in ipairs(names) do
                sets[name][valueName] = RMS_Utils.numbersFromText(xmlFile:getValue(setKey .. "#" .. valueName, ""))
            end
        end
        local oldSources = xmlFile:getValue(setKey .. "#loadSource")
        if oldSources ~= nil then
            takeOldLoads(vehicle, name, sets[name], xmlFile:getValue(setKey .. "#refLoad", ""), oldSources)
        end
    end)
    return sets, lastName or ""
end

---
function RMS_TyreWear:onLoad(savegame)
    local spec = self.spec_rmsTyreWear
    spec.parts, spec.partsByKey, spec.groups, spec.supports, spec.savedSets, spec.lastSetName = {}, {}, {}, {}, {}, ""
    spec.elapsed, spec.restLoads, spec.wheelsLeft, spec.drawnPressures = 0, {}, {}, {}
    spec.isUnseeded = true
    spec.dirtyFlag = self:getNextDirtyFlag()
    if self.vtpApplyPressure ~= nil and self.vtpIsMotorRunning == nil then
        -- Variable Tire Pressure asks for it before each setting but leaves it to others
        self.vtpIsMotorRunning = RMS_TyreAir.getIsCabRunning
    end
end

---
function RMS_TyreWear:onLoadFinished(savegame)
    local spec = self.spec_rmsTyreWear
    -- a towed vehicle counts its distance on the same scale, whatever the life of its family
    spec.categoryName = not getIsTowed(self) and RMS_Fluids.getVehicleCategory(self) or nil
    spec.crackAge, spec.ageLimit = getAgeLimits(self)
    spec.topSpeed = not getIsTowed(self) and MathUtil.round(self:getMotor():getMaximumForwardSpeed() * KMH_PER_MS) or nil
    RMS_TyreAir.wrapFriction()
    buildParts(self)
    for _, part in ipairs(spec.parts) do
        part.hourWear, part.distanceWear = getWearRates(self, part)
    end
    if savegame ~= nil then
        spec.savedSets, spec.lastSetName = readSavedSets(self, savegame.xmlFile, savegame.key .. ".rmsTyreWear")
    end
    mountSavedSet(self)
    if self.isServer and savegame ~= nil and spec.isUnseeded then
        seedWear(self, true)
    end
    if RMS_TyreWear.getIsFollowed(self) then
        RMS_TyreAir.settle(self)
    end
    RMS_TyreWear.refresh(self)
end

---
function RMS_TyreWear:onPreDelete()
    RMS_TyreAir.release(self)
end

---
function RMS_TyreWear:onPostAttachImplement(object, inputJointDescIndex, jointDescIndex, loadFromSavegame)
    RMS_TyreAir.freeAxle(self)
    if not loadFromSavegame then
        RMS_TyreAir.onToolChanged(self)
    end
end

---
function RMS_TyreWear:onPostDetachImplement(implementIndex)
    RMS_TyreAir.onToolChanged(self)
end

---
function RMS_TyreWear:onSaleItemSet(saleItem)
    if not self.isServer or saleItem.rmsState == nil then
        return
    end
    local xmlFile = XMLFile.wrap(loadXMLFileFromMemory("rmsSaleTyres", saleItem.rmsState), Vehicle.xmlSchemaSavegame)
    self.spec_rmsTyreWear.savedSets, self.spec_rmsTyreWear.lastSetName = readSavedSets(self, xmlFile, RMS_TyreWear.SALE_STATE_KEY)
    xmlFile:delete()
    -- the dealer hands it over with its tyres repaired and inflated, still to be weighed
    for _, set in pairs(self.spec_rmsTyreWear.savedSets) do
        set.restLoad, set.fullLoad, set.fullSource = {}, {}, {}
        for _, names in ipairs({ SAVED_TYRE_VALUES, SAVED_TYRE_STATES }) do
            for _, name in ipairs(names) do
                set[name] = {}
            end
        end
    end
    -- the wheels may still be loading, the set then waits for them
    if #self.spec_rmsTyreWear.parts > 0 then
        mountSavedSet(self)
        RMS_TyreWear.share(self)
    end
end

RMS_TyreWear.SALE_STATE_KEY = "vehicles.vehicle(0).rmsTyreWear"

---Writes a wheel set
-- @param table xmlFile savegame file
-- @param string key key of the set
-- @param string name wheel configuration
-- @param table set saved values by tyre and track
local function writeSet(xmlFile, key, name, set)
    xmlFile:setValue(key .. "#configuration", name)
    for valueName, values in pairs(set) do
        if next(values) ~= nil then
            xmlFile:setValue(key .. "#" .. valueName, RMS_Utils.numbersToText(values))
        end
    end
end

---
function RMS_TyreWear:saveToXMLFile(xmlFile, key, usedModNames)
    local spec = self.spec_rmsTyreWear
    if #spec.parts == 0 or spec.isUnseeded then
        return
    end
    local fitted = {}
    for _, name in ipairs(SAVED_VALUES) do
        fitted[name] = {}
        for _, part in ipairs(spec.parts) do
            -- a load of roads only guessed is guessed again
            fitted[name][part.key] = (name ~= "fullLoad" or part.fullSource > RMS_TyreAir.LOAD_SOURCE.GUESS) and part[name] or nil
        end
    end
    for _, names in ipairs({ SAVED_TYRE_VALUES, SAVED_TYRE_STATES }) do
        for _, name in ipairs(names) do
            fitted[name] = {}
            for _, part in ipairs(spec.parts) do
                for index, tyre in ipairs(part.hasAir and part.tyres or {}) do
                    local value = RMS_TyreAir.getSavedAir(self, part, tyre)[name]
                    fitted[name][part.key .. "." .. index] = value == true and 1 or value ~= false and value or nil
                end
            end
        end
    end
    writeSet(xmlFile, key .. ".wheelSet(0)", getConfigurationName(self), fitted)
    local index = 1
    for name, set in pairs(spec.savedSets) do
        writeSet(xmlFile, string.format("%s.wheelSet(%d)", key, index), name, set)
        index = index + 1
    end
end

---
function RMS_TyreWear:onWriteStream(streamId, connection)
    local parts = self.spec_rmsTyreWear.parts
    streamWriteUInt8(streamId, #parts)
    for _, part in ipairs(parts) do
        streamWriteUIntN(streamId, RMS_Utils.getEnumKey(KEY_KINDS, string.sub(part.key, 1, 1)), 2)
        streamWriteUInt8(streamId, tonumber(string.sub(part.key, 2)))
        streamWriteUInt16(streamId, MathUtil.round(part.wear / MAX_WEAR * 65535))
        streamWriteUInt8(streamId, MathUtil.round(part.roadShare * 255))
        streamWriteUInt8(streamId, MathUtil.round(part.slipShare * 255))
        streamWriteUInt8(streamId, MathUtil.round(part.loadShare * 255))
        streamWriteUInt8(streamId, MathUtil.round(part.pressureShare * 255))
        streamWriteInt16(streamId, part.fittedAge)
        streamWriteUIntN(streamId, part.usedTread or 0, TREAD_BITS)
        streamWriteUIntN(streamId, part.hasAir and #part.tyres or 0, TYRE_COUNT_BITS)
        if part.hasAir then
            RMS_TyreAir.write(streamId, self, part)
        end
    end
end

---
function RMS_TyreWear:onReadStream(streamId, connection)
    local partsByKey = self.spec_rmsTyreWear.partsByKey
    local isRefitted = false
    for _ = 1, streamReadUInt8(streamId) do
        local key = (KEY_KINDS[streamReadUIntN(streamId, 2)] or "") .. streamReadUInt8(streamId)
        local wear = streamReadUInt16(streamId) / 65535 * MAX_WEAR
        local roadShare, slipShare, loadShare = streamReadUInt8(streamId) / 255, streamReadUInt8(streamId) / 255, streamReadUInt8(streamId) / 255
        local pressureShare = streamReadUInt8(streamId) / 255
        local fittedAge, usedTread = streamReadInt16(streamId), streamReadUIntN(streamId, TREAD_BITS)
        local part = partsByKey[key]
        if part ~= nil then
            isRefitted = isRefitted or wear < part.wear or fittedAge ~= part.fittedAge
            part.wear, part.roadShare, part.slipShare, part.loadShare, part.fittedAge = wear, roadShare, slipShare, loadShare, fittedAge
            part.pressureShare, part.usedTread = pressureShare, usedTread > 0 and usedTread or nil
        end
        local tyreCount = streamReadUIntN(streamId, TYRE_COUNT_BITS)
        if tyreCount > 0 then
            RMS_TyreAir.read(streamId, part, tyreCount)
        end
    end
    RMS_TyreWear.refresh(self)
    if isRefitted then
        g_messageCenter:publish(MessageType.RMS_VEHICLE_RESALE_CHANGED, self)
    end
end

---
function RMS_TyreWear:onWriteUpdateStream(streamId, connection, dirtyMask)
    if not connection:getIsServer()
        and streamWriteBool(streamId, bit32.band(dirtyMask, self.spec_rmsTyreWear.dirtyFlag) ~= 0) then
        RMS_TyreWear.onWriteStream(self, streamId, connection)
    end
end

---
function RMS_TyreWear:onReadUpdateStream(streamId, timestamp, connection)
    if connection:getIsServer() and streamReadBool(streamId) then
        RMS_TyreWear.onReadStream(self, streamId, connection)
    end
end

---Shows the wear of every vehicle again, once the setting changed
function RMS_TyreWear.refreshAll()
    for _, vehicle in pairs(g_currentMission.vehicleSystem.vehicles) do
        RMS_TyreWear.refresh(vehicle)
    end
end
